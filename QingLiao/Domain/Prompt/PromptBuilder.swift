import Foundation
import CryptoKit

/// 当前发言者：某个角色，或旁白。
enum SpeakerRef: Equatable, Sendable {
    case character(String)
    case narrator

    var id: String {
        switch self {
        case .character(let id): return id
        case .narrator: return "narrator"
        }
    }

    var isNarrator: Bool {
        if case .narrator = self { return true }
        return false
    }
}

/// 进入提示词的一条历史消息（seq 升序；只包含已完成/已停止且有正文的消息）。
struct PromptHistoryItem: Equatable, Sendable {
    let seq: Int
    /// "user" | "narrator" | 角色 ID
    let speaker: String
    let content: String

    var isUser: Bool { speaker == "user" }
}

enum PromptZone: String, Sendable, Equatable {
    case stable
    case mutable
}

struct PromptBlock: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let content: String
    let tokens: Int
    let zone: PromptZone
    let source: String
}

/// 世界书条目的本轮状态。
struct WorldbookHit: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    /// constant / hit / skipped / invisible
    let state: String
    let keys: [String]
}

struct PromptBudget: Equatable, Sendable {
    let contextWindow: Int
    let maxOutputTokens: Int
    let usable: Int
    let estimatedSystem: Int
    let estimatedHistory: Int

    var estimatedTotal: Int { estimatedSystem + estimatedHistory }
    var isOverBudget: Bool { estimatedTotal > usable }
}

struct BuiltPrompt: Equatable, Sendable {
    let system: String
    let messages: [ChatMessage]
    let blocks: [PromptBlock]
    let hits: [WorldbookHit]
    let budget: PromptBudget
    let fingerprint: String
    let stablePrefixCharacterCount: Int
    let enabledPresetIDs: [String]
}

struct PromptRequest: Sendable {
    let card: StoryCard
    let speaker: SpeakerRef
    /// 在场角色（含当前发言者）。
    let cast: [String]
    /// 历史消息（seq 升序；**不包含**本轮要生成的回复）。
    let history: [PromptHistoryItem]
    /// 全部预设（含未启用）；builder 只取启用的、按顺序拼装。
    let presets: [Preset]
    /// 会话级用户称呼/身份覆盖（空则用卡片 `user_persona`）。
    let userName: String?
    let userIdentity: String?
    let contextWindow: Int
    let maxOutputTokens: Int
    /// 继续生成：在历史后追加一句“接着写”的用户指令。
    let continueHint: Bool
    /// 指纹用：模型 ID 与采样参数签名（不含时间与 seq）。
    let modelID: String
    let samplingSignature: String

    init(
        card: StoryCard,
        speaker: SpeakerRef,
        cast: [String],
        history: [PromptHistoryItem],
        presets: [Preset],
        userName: String? = nil,
        userIdentity: String? = nil,
        contextWindow: Int = 32_768,
        maxOutputTokens: Int = 2_048,
        continueHint: Bool = false,
        modelID: String = "",
        samplingSignature: String = ""
    ) {
        self.card = card
        self.speaker = speaker
        self.cast = cast
        self.history = history
        self.presets = presets
        self.userName = userName
        self.userIdentity = userIdentity
        self.contextWindow = max(512, contextWindow)
        self.maxOutputTokens = max(64, maxOutputTokens)
        self.continueHint = continueHint
        self.modelID = modelID
        self.samplingSignature = samplingSignature
    }
}

/// 提示词组装（纯函数）：稳定区 → 易变区，唯一 system + 交替历史。
/// 规则来源：docs/qingliao-v1-plan.md §6、docs/preset-library-v1.md §2、docs/storycard-v1.md §4。
enum PromptBuilder {

    static func build(_ request: PromptRequest) -> BuiltPrompt {
        let card = request.card
        let speakerID = request.speaker.id
        let speakerCharacter = request.speaker.isNarrator ? nil : card.character(id: speakerID)
        let speakerName = displayName(for: request.speaker, card: card)

        let personaName = trimmed(request.userName) ?? card.userPersona.name
        let personaIdentity = trimmed(request.userIdentity) ?? card.userPersona.identity

        var blocks: [PromptBlock] = []
        var hits: [WorldbookHit] = []

        // [1] 基础契约
        blocks.append(PromptBlock(
            id: "base",
            title: "基础契约",
            content: PresetLibrary.baseContract,
            tokens: TokenEstimator.estimate(PresetLibrary.baseContract),
            zone: .stable,
            source: "基础契约"
        ))

        // [2] 故事设定
        let storyBlock = storyBlock(card: card, personaName: personaName, personaIdentity: personaIdentity)
        blocks.append(storyBlock)

        // [3] 当前发言者
        if let speakerCharacter {
            let block = characterBlock(speakerCharacter, card: card, personaName: personaName)
            blocks.append(block)
        }

        // [4] 同场其他角色（仅 name + role）
        let others = request.cast
            .filter { $0 != speakerID }
            .compactMap { card.character(id: $0) }
        if !others.isEmpty {
            let lines = others.map { "- \($0.name)（\($0.role)）" }
            let content = "## 其他在场角色（你只知道他们的名字与身份）\n" + lines.joined(separator: "\n")
            blocks.append(PromptBlock(
                id: "others",
                title: "其他在场角色",
                content: content,
                tokens: TokenEstimator.estimate(content),
                zone: .stable,
                source: "故事卡"
            ))
        }

        // 世界书：可见性过滤 → 常驻 / 命中
        let visible = card.worldbook.filter { entry in
            if entry.visibleTo.isEmpty { return true }
            if request.speaker.isNarrator { return false }
            return entry.visibleTo.contains(speakerID)
        }
        let invisible = card.worldbook.filter { entry in !visible.contains(where: { $0.id == entry.id }) }
        for entry in invisible {
            hits.append(WorldbookHit(id: entry.id, title: entry.title, state: "invisible", keys: entry.keys))
        }

        let constants = visible
            .filter { $0.constant }
            .enumerated()
            .sorted { lhs, rhs in
                lhs.element.priority != rhs.element.priority
                    ? lhs.element.priority > rhs.element.priority
                    : lhs.element.id < rhs.element.id
            }
            .map { $0.element }
        if !constants.isEmpty {
            let content = constants.map { entry in
                "### \(entry.title.isEmpty ? entry.id : entry.title)\n\(entry.content)"
            }.joined(separator: "\n\n")
            blocks.append(PromptBlock(
                id: "worldbook-constant",
                title: "常驻世界书",
                content: content,
                tokens: TokenEstimator.estimate(content),
                zone: .stable,
                source: "世界书（常驻 \(constants.count) 条）"
            ))
            for entry in constants {
                hits.append(WorldbookHit(id: entry.id, title: entry.title, state: "constant", keys: entry.keys))
            }
        }

        // [6] 已启用预设
        let enabled = PresetLibrary.enabledForPrompt(request.presets)
        var presetSections: [String] = []
        for preset in enabled {
            let body: String
            if preset.isBuiltin {
                body = preset.content
            } else {
                body = PresetLibrary.applyMacros(
                    preset.content,
                    char: speakerName,
                    user: personaName.isEmpty ? "你" : personaName,
                    story: card.title
                )
            }
            presetSections.append("## \(preset.title)\n\(body)")
        }
        if !presetSections.isEmpty {
            let content = presetSections.joined(separator: "\n\n")
            blocks.append(PromptBlock(
                id: "presets",
                title: "已启用预设",
                content: content,
                tokens: TokenEstimator.estimate(content),
                zone: .stable,
                source: enabled.map { $0.title }.joined(separator: "、")
            ))
        }

        // —— 稳定区结束 ——
        let stableText = blocks.map { $0.content }.joined(separator: "\n\n")
        let stableCharacterCount = stableText.count

        // [7] 命中的世界书（setting）/ [9]（director）—— 共用 20% 预算，只裁命中条目
        let hitCandidates = activatedWorldbook(card: card, visible: visible, history: request.history, speaker: request.speaker)
        let usable = max(0, request.contextWindow - request.maxOutputTokens - 64)
        // C4：20% 世界书预算只用于“命中条目”；常驻条目属于固定内容，不占这份预算。
        let worldbookBudget = Int(Double(usable) * 0.2)

        var accepted: [StoryWorldbookEntry] = []
        var skippedIDs = Set<String>()
        var usedTokens = 0
        for entry in hitCandidates { // 已按 priority 降序、声明顺序稳定
            let cost = TokenEstimator.estimate(entry.content) + TokenEstimator.estimate(entry.title)
            if usedTokens + cost <= worldbookBudget {
                accepted.append(entry)
                usedTokens += cost
            } else {
                skippedIDs.insert(entry.id)
            }
        }
        for entry in hitCandidates {
            if skippedIDs.contains(entry.id) {
                hits.append(WorldbookHit(id: entry.id, title: entry.title, state: "skipped", keys: entry.keys))
            } else {
                hits.append(WorldbookHit(id: entry.id, title: entry.title, state: "hit", keys: entry.keys))
            }
        }

        let settingEntries = accepted.filter { $0.position == .setting }
        if !settingEntries.isEmpty {
            let content = settingEntries.map { entry in
                "### \(entry.title.isEmpty ? entry.id : entry.title)\n\(entry.content)"
            }.joined(separator: "\n\n")
            blocks.append(PromptBlock(
                id: "worldbook-setting",
                title: "命中的世界书（场景）",
                content: content,
                tokens: TokenEstimator.estimate(content),
                zone: .mutable,
                source: "命中 \(settingEntries.count) 条"
            ))
        }

        // [8] 记忆：L1 无记忆（L5 接入）

        let directorEntries = accepted.filter { $0.position == .director }
        if !directorEntries.isEmpty {
            let content = directorEntries.map { entry in
                "### \(entry.title.isEmpty ? entry.id : entry.title)\n\(entry.content)"
            }.joined(separator: "\n\n")
            blocks.append(PromptBlock(
                id: "worldbook-director",
                title: "命中的世界书（导演）",
                content: content,
                tokens: TokenEstimator.estimate(content),
                zone: .mutable,
                source: "命中 \(directorEntries.count) 条"
            ))
        }

        // [10] 最终指令
        let instruction = PresetLibrary.finalInstruction(speakerName: request.speaker.isNarrator ? nil : speakerName)
        blocks.append(PromptBlock(
            id: "final",
            title: "最终指令",
            content: instruction,
            tokens: TokenEstimator.estimate(instruction),
            zone: .mutable,
            source: "系统"
        ))

        let system = blocks.map { $0.content }.joined(separator: "\n\n")

        // 历史消息：严格 user / assistant 交替；连续的角色/旁白消息合并为一个 assistant 块
        var messages: [ChatMessage] = [ChatMessage(role: "system", content: system)]
        for item in request.history.sorted(by: { $0.seq < $1.seq }) {
            if item.isUser {
                if let last = messages.last, last.role == "user" {
                    messages[messages.count - 1].content += "\n\n" + item.content
                } else {
                    messages.append(ChatMessage(role: "user", content: item.content))
                }
            } else {
                let name = historySpeakerName(item.speaker, card: card)
                let line = "\(name)：\(item.content)"
                if let last = messages.last, last.role == "assistant" {
                    messages[messages.count - 1].content += "\n\n" + line
                } else {
                    messages.append(ChatMessage(role: "assistant", content: line))
                }
            }
        }
        if request.continueHint {
            let hint = messages.last?.role == "assistant"
                ? "请从上一段停下的地方自然地继续往下写，不要重复已经写过的内容。"
                : "继续。"
            messages.append(ChatMessage(role: "user", content: hint))
        }

        // 预算
        let systemTokens = TokenEstimator.estimate(system)
        let historyTokens = TokenEstimator.estimate(messages: messages)
        let budget = PromptBudget(
            contextWindow: request.contextWindow,
            maxOutputTokens: request.maxOutputTokens,
            usable: usable,
            estimatedSystem: systemTokens,
            estimatedHistory: max(0, historyTokens - systemTokens)
        )

        // 指纹（O7）：system + 预设库版本 + 模型/采样 + cast + 发言者
        let fingerprint = makeFingerprint(
            system: system,
            modelID: request.modelID,
            samplingSignature: request.samplingSignature,
            cast: request.cast,
            speakerID: speakerID
        )

        return BuiltPrompt(
            system: system,
            messages: messages,
            blocks: blocks,
            hits: hits,
            budget: budget,
            fingerprint: fingerprint,
            stablePrefixCharacterCount: stableCharacterCount,
            enabledPresetIDs: enabled.map { $0.id }
        )
    }

    // MARK: - 区块文本

    private static func trimmed(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    static func displayName(for speaker: SpeakerRef, card: StoryCard) -> String {
        switch speaker {
        case .narrator:
            return "旁白"
        case .character(let id):
            return card.character(id: id)?.name ?? id
        }
    }

    private static func historySpeakerName(_ speaker: String, card: StoryCard) -> String {
        if speaker == "narrator" { return "旁白" }
        return card.character(id: speaker)?.name ?? speaker
    }

    private static func storyBlock(card: StoryCard, personaName: String, personaIdentity: String) -> PromptBlock {
        var lines: [String] = []
        lines.append("# 故事设定")
        lines.append("故事：《\(card.title)》" + (card.subtitle.isEmpty ? "" : " —— \(card.subtitle)"))
        if !card.background.isEmpty {
            lines.append("## 世界背景\n\(card.background)")
        }
        if !card.styleGuide.isEmpty {
            lines.append("## 文风要求\n\(card.styleGuide)")
        }
        var personaLines: [String] = []
        personaLines.append("名字：\(personaName.isEmpty ? "（未命名，用“你”指代）" : personaName)")
        if !personaIdentity.isEmpty { personaLines.append("身份：\(personaIdentity)") }
        if !card.userPersona.knownFacts.isEmpty { personaLines.append("用户自己知道、角色不一定知道的事：\(card.userPersona.knownFacts)") }
        lines.append("## 用户身份（这是用户的角色，绝不能替用户行动）\n" + personaLines.joined(separator: "\n"))
        lines.append(PresetLibrary.responseLengthHint(card.settings.responseLength))
        let content = lines.joined(separator: "\n\n")
        return PromptBlock(
            id: "story",
            title: "故事设定",
            content: content,
            tokens: TokenEstimator.estimate(content),
            zone: .stable,
            source: "故事卡"
        )
    }

    private static func characterBlock(_ character: StoryCharacter, card: StoryCard, personaName: String) -> PromptBlock {
        var lines: [String] = []
        lines.append("# 当前角色：\(character.name)（\(character.role)）")
        lines.append("## 公开设定\n\(character.publicProfile)")
        lines.append("## 性格\n\(character.personality)")
        lines.append("## 口吻\n\(character.speechStyle)")
        if !character.background.isEmpty {
            lines.append("## 经历\n\(character.background)")
        }
        if !character.secret.isEmpty {
            lines.append("## 秘密（只有你自己知道，绝不能让其他角色或旁白知道）\n\(character.secret)")
        }
        if !character.relationships.isEmpty {
            let relLines = character.relationships.map { rel -> String in
                let target: String
                if rel.with == "user" {
                    target = personaName.isEmpty ? "用户" : "用户（\(personaName)）"
                } else {
                    target = card.character(id: rel.with)?.name ?? rel.with
                }
                return "- 对 \(target)：\(rel.attitude)"
            }
            lines.append("## 人物关系\n" + relLines.joined(separator: "\n"))
        }
        if !character.knowledgeRules.isEmpty {
            lines.append("## 知识边界\n\(character.knowledgeRules)")
        }
        if !character.exampleDialogue.isEmpty {
            lines.append("## 示例对白（只学语气与节奏，不要照抄）\n\(character.exampleDialogue)")
        }
        let content = lines.joined(separator: "\n\n")
        return PromptBlock(
            id: "character",
            title: "当前角色",
            content: content,
            tokens: TokenEstimator.estimate(content),
            zone: .stable,
            source: "故事卡"
        )
    }

    // MARK: - 世界书激活

    private static func activatedWorldbook(
        card: StoryCard,
        visible: [StoryWorldbookEntry],
        history: [PromptHistoryItem],
        speaker: SpeakerRef
    ) -> [StoryWorldbookEntry] {
        let depth = max(1, min(6, card.settings.worldbookScanDepth))
        let scanItems = Array(history.suffix(depth + 1))
        let scanText = scanItems.map { $0.content }.joined(separator: "\n")
        let needle = scanText.lowercased()

        var indexed: [(entry: StoryWorldbookEntry, order: Int)] = []
        for (order, entry) in visible.enumerated() where !entry.constant {
            let matched = entry.keys.contains { key in
                !key.isEmpty && needle.contains(key.lowercased())
            }
            guard matched else { continue }
            let excluded = entry.excludeKeys.contains { key in
                !key.isEmpty && needle.contains(key.lowercased())
            }
            guard !excluded else { continue }
            indexed.append((entry, order))
        }
        indexed.sort { lhs, rhs in
            if lhs.entry.priority != rhs.entry.priority { return lhs.entry.priority > rhs.entry.priority }
            return lhs.order < rhs.order
        }
        return indexed.map { $0.entry }
    }

    // MARK: - 指纹

    static func makeFingerprint(system: String, modelID: String, samplingSignature: String, cast: [String], speakerID: String) -> String {
        let separator = "\n\u{001E}\n"
        let castSignature = cast.joined(separator: ",")
        let raw = [
            system,
            "presetLibraryVersion=\(PresetLibrary.version)",
            "model=\(modelID)",
            "sampling=\(samplingSignature)",
            "cast=\(castSignature)",
            "speaker=\(speakerID)"
        ].joined(separator: separator)
        let digest = SHA256.hash(data: Data(raw.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
