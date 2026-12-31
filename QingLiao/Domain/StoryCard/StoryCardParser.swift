import Foundation
import CoreFoundation
import Yams

/// 校验问题：path 指向卡片字段，code 为稳定错误码，message 为中文说明。
struct StoryCardIssue: Equatable, Sendable, Identifiable {
    let path: String
    let code: String
    let message: String
    let isWarning: Bool

    var id: String { "\(path)|\(code)|\(isWarning)" }

    static func error(_ path: String, _ code: String, _ message: String) -> StoryCardIssue {
        StoryCardIssue(path: path, code: code, message: message, isWarning: false)
    }

    static func warning(_ path: String, _ code: String, _ message: String) -> StoryCardIssue {
        StoryCardIssue(path: path, code: code, message: message, isWarning: true)
    }

    var line: String {
        "\(isWarning ? "警告" : "错误") [\(code)] \(path.isEmpty ? "(根)" : path)：\(message)"
    }
}

struct StoryCardParseResult: Equatable, Sendable {
    var card: StoryCard?
    var issues: [StoryCardIssue]

    var errors: [StoryCardIssue] { issues.filter { !$0.isWarning } }
    var warnings: [StoryCardIssue] { issues.filter { $0.isWarning } }
    var isValid: Bool { card != nil && errors.isEmpty }
}

/// 把 Yams 的输出归一化为只含 map/array/scalar 的树，后续映射不依赖桥接类型。
private indirect enum YNode {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([YNode])
    case map([String: YNode])

    var stringValue: String? {
        if case .string(let value) = self { return value }
        return nil
    }

    var mapValue: [String: YNode]? {
        if case .map(let value) = self { return value }
        return nil
    }

    var arrayValue: [YNode]? {
        if case .array(let value) = self { return value }
        return nil
    }

    var numberValue: Double? {
        if case .number(let value) = self { return value }
        return nil
    }

    var boolValue: Bool? {
        if case .bool(let value) = self { return value }
        return nil
    }
}

/// storycard/v1 解析与校验（纯函数，可单元测试）。错误码见 docs/storycard-v1.md §6.2。
enum StoryCardParser {
    static let specValue = "storycard/v1"
    static let maxFileBytes = 2 * 1024 * 1024
    static let maxPromptCharacters = 80_000
    static let warnPromptCharacters = 30_000
    static let reservedIDs: Set<String> = ["user", "narrator", "system"]
    private static let idPattern = "^[a-z0-9][a-z0-9-]{1,47}$"
    private static let hexPattern = "^#[0-9A-Fa-f]{6}$"

    // MARK: - 入口

    static func parse(markdown: String) -> StoryCardParseResult {
        var issues: [StoryCardIssue] = []

        if markdown.utf8.count > maxFileBytes {
            return StoryCardParseResult(
                card: nil,
                issues: [.error("", "limit_exceeded", "文件超过 2 MB 上限，无法导入。")]
            )
        }

        var text = markdown
        if text.hasPrefix("\u{FEFF}") {
            text.removeFirst()
        }
        text = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")

        guard let sections = splitFrontmatter(text, issues: &issues) else {
            return StoryCardParseResult(card: nil, issues: issues)
        }

        let loaded: Any?
        do {
            loaded = try Yams.load(yaml: sections.yaml)
        } catch {
            issues.append(.error("(frontmatter)", "yaml_parse_error", "YAML 语法错误：\(error.localizedDescription)"))
            return StoryCardParseResult(card: nil, issues: issues)
        }

        guard let root = convert(loaded).mapValue else {
            issues.append(.error("(frontmatter)", "yaml_parse_error", "frontmatter 必须是一个映射（key: value）。"))
            return StoryCardParseResult(card: nil, issues: issues)
        }

        let card = buildCard(from: root, issues: &issues)
        if !issues.contains(where: { !$0.isWarning }) {
            return StoryCardParseResult(card: card, issues: issues)
        }
        // 有 Error 时整卡拒绝（不导入半截数据）。
        return StoryCardParseResult(card: nil, issues: issues)
    }

    // MARK: - 拆 frontmatter

    private static func splitFrontmatter(_ text: String, issues: inout [StoryCardIssue]) -> (yaml: String, body: String)? {
        let lines = text.components(separatedBy: "\n")
        var start = 0
        while start < lines.count && lines[start].trimmingCharacters(in: .whitespaces).isEmpty {
            start += 1
        }
        guard start < lines.count, lines[start].trimmingCharacters(in: .whitespaces) == "---" else {
            issues.append(.error("(frontmatter)", "missing_field", "文件必须以单独的 --- 开头，后面紧跟 YAML frontmatter。"))
            return nil
        }
        var end = start + 1
        while end < lines.count && lines[end].trimmingCharacters(in: .whitespaces) != "---" {
            end += 1
        }
        guard end < lines.count else {
            issues.append(.error("(frontmatter)", "yaml_parse_error", "frontmatter 缺少结束的 ---。"))
            return nil
        }
        let yaml = Array(lines[(start + 1)..<end]).joined(separator: "\n")
        let body = end + 1 < lines.count ? Array(lines[(end + 1)...]).joined(separator: "\n") : ""
        return (yaml, body)
    }

    // MARK: - Yams 输出归一化

    private static func convert(_ any: Any?) -> YNode {
        guard let any else { return .null }
        if any is NSNull { return .null }
        if let dict = any as? [String: Any] {
            var map: [String: YNode] = [:]
            for (key, value) in dict { map[key] = convert(value) }
            return .map(map)
        }
        if let dict = any as? [AnyHashable: Any] {
            var map: [String: YNode] = [:]
            for (key, value) in dict { map[String(describing: key)] = convert(value) }
            return .map(map)
        }
        if let array = any as? [Any] {
            return .array(array.map { convert($0) })
        }
        if let string = any as? String {
            return .string(string)
        }
        if let bool = any as? Bool {
            return .bool(bool)
        }
        if let int = any as? Int {
            return .number(Double(int))
        }
        if let double = any as? Double {
            return .number(double)
        }
        if let number = any as? NSNumber {
            if CFGetTypeID(number) == CFBooleanGetTypeID() {
                return .bool(number.boolValue)
            }
            return .number(number.doubleValue)
        }
        return .null
    }

    // MARK: - 取值助手

    private static func text(_ map: [String: YNode], _ key: String) -> String? {
        guard let node = map[key] else { return nil }
        if case .null = node { return nil }
        guard let value = node.stringValue else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func rawText(_ map: [String: YNode], _ key: String) -> String {
        guard let node = map[key], let value = node.stringValue else { return "" }
        return value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func stringArray(_ node: YNode?) -> [String]? {
        guard let node, let array = node.arrayValue else { return nil }
        var result: [String] = []
        for item in array {
            if let value = item.stringValue {
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { result.append(trimmed) }
            }
        }
        return result
    }

    private static func isValidID(_ value: String) -> Bool {
        guard !reservedIDs.contains(value) else { return false }
        return value.range(of: idPattern, options: .regularExpression) != nil
    }

    private static func isHexColor(_ value: String) -> Bool {
        value.range(of: hexPattern, options: .regularExpression) != nil
    }

    // MARK: - 映射整张卡

    private static func buildCard(from root: [String: YNode], issues: inout [StoryCardIssue]) -> StoryCard? {
        guard let spec = text(root, "spec") else {
            issues.append(.error("spec", "missing_field", "缺少必填字段 spec（应为 storycard/v1）。"))
            return nil
        }
        guard spec == specValue else {
            issues.append(.error("spec", "unsupported_spec", "不支持的规范版本“\(spec)”，只支持 storycard/v1。"))
            return nil
        }

        let id = text(root, "id") ?? ""
        if id.isEmpty {
            issues.append(.error("id", "missing_field", "缺少必填字段 id。"))
        } else if !isValidID(id) {
            issues.append(.error("id", "invalid_id", "id 只能用小写字母、数字、连字符（2–48 位），且不能使用保留词 user/narrator/system。"))
        }

        let title = text(root, "title") ?? ""
        if title.isEmpty {
            issues.append(.error("title", "missing_field", "缺少必填字段 title。"))
        } else if title.count > 60 {
            issues.append(.error("title", "limit_exceeded", "title 不能超过 60 个字符。"))
        }

        var card = StoryCard(id: id, title: title)
        card.subtitle = text(root, "subtitle") ?? ""
        card.author = text(root, "author") ?? ""
        card.version = text(root, "version") ?? "1.0.0"
        card.language = text(root, "language") ?? "zh-CN"

        let summary = rawText(root, "description")
        card.summary = summary
        if summary.count > 120 {
            issues.append(.warning("description", "limit_exceeded", "description 建议不超过 120 字（当前 \(summary.count) 字）。"))
        }

        if let rating = text(root, "content_rating") {
            if ["general", "teen", "mature"].contains(rating) {
                card.contentRating = rating
            } else {
                issues.append(.warning("content_rating", "invalid_enum", "content_rating 只能是 general / teen / mature，已按 general 处理。"))
            }
        }

        if let tags = stringArray(root["tags"]) {
            if tags.count > 8 {
                issues.append(.error("tags", "limit_exceeded", "tags 最多 8 个。"))
            }
            for (index, tag) in tags.enumerated() where tag.count > 12 {
                issues.append(.error("tags[\(index)]", "limit_exceeded", "标签“\(tag)”超过 12 个字符。"))
            }
            card.tags = tags
        }

        if let coverNode = root["cover"]?.mapValue {
            if let symbol = text(coverNode, "symbol") {
                card.cover.symbol = symbol
            }
            if let tint = text(coverNode, "tint") {
                if isHexColor(tint) {
                    card.cover.tint = tint
                } else {
                    issues.append(.warning("cover.tint", "invalid_hex_color", "cover.tint 应为 #RRGGBB，已忽略。"))
                }
            }
        }

        card.background = rawText(root, "background")
        card.styleGuide = rawText(root, "style_guide")

        // settings
        if let settingsNode = root["settings"]?.mapValue {
            if let speaker = text(settingsNode, "default_speaker") {
                card.settings.defaultSpeaker = speaker
            }
            if let length = text(settingsNode, "response_length") {
                if let parsed = StoryResponseLength(rawValue: length) {
                    card.settings.responseLength = parsed
                } else {
                    issues.append(.warning("settings.response_length", "invalid_enum", "response_length 只能是 short / medium / long，已按 medium 处理。"))
                }
            }
            if let depth = settingsNode["worldbook_scan_depth"]?.numberValue {
                let value = Int(depth)
                if depth == Double(value), (1...6).contains(value) {
                    card.settings.worldbookScanDepth = value
                } else {
                    issues.append(.warning("settings.worldbook_scan_depth", "invalid_enum", "worldbook_scan_depth 需为 1–6 的整数，已按 2 处理。"))
                }
            }
        }

        if let recommended = stringArray(root["recommended_presets"]) {
            card.recommendedPresets = recommended
        }

        // user_persona
        if let personaNode = root["user_persona"]?.mapValue {
            card.userPersona.name = text(personaNode, "name") ?? ""
            card.userPersona.identity = rawText(personaNode, "identity")
            card.userPersona.knownFacts = rawText(personaNode, "known_facts")
            if card.userPersona.identity.count > 300 {
                issues.append(.warning("user_persona.identity", "limit_exceeded", "user_persona.identity 建议不超过 300 字。"))
            }
        }

        // generation（可选采样建议）
        if let generationNode = root["generation"] {
            if case .null = generationNode {
                // 等价于未填写
            } else if let map = generationNode.mapValue {
                card.generation = parseGeneration(map, issues: &issues)
            } else {
                issues.append(.error("generation", "invalid_generation", "generation 必须是一个映射。"))
            }
        }

        // characters
        let characterIDs = parseCharacters(root, card: &card, issues: &issues)
        // worldbook
        parseWorldbook(root, card: &card, characterIDs: characterIDs, issues: &issues)
        // openings
        parseOpenings(root, card: &card, characterIDs: characterIDs, issues: &issues)

        // 引用检查：default_speaker 必须存在
        if let speaker = card.settings.defaultSpeaker, !characterIDs.contains(speaker) {
            issues.append(.error("settings.default_speaker", "invalid_reference", "default_speaker“\(speaker)”不是已定义的角色。"))
        }

        // 推荐预设里的未知项：这里只知道内置预设 key 列表由调用方校验；解析层不校验。

        // 总字符数
        let total = card.promptCharacterCount
        if total > maxPromptCharacters {
            issues.append(.error("", "limit_exceeded", "会进入提示词的文本合计 \(total) 字符，超过 80,000 上限。"))
        } else if total > warnPromptCharacters {
            issues.append(.warning("", "limit_exceeded", "会进入提示词的文本合计 \(total) 字符，超过 30,000，token 成本较高。"))
        }

        return card
    }

    private static func parseGeneration(_ map: [String: YNode], issues: inout [StoryCardIssue]) -> StoryGenerationAdvice? {
        var advice = StoryGenerationAdvice()
        var sawAny = false

        func double(_ key: String, _ range: ClosedRange<Double>) {
            guard let node = map[key] else { return }
            guard let value = node.numberValue else {
                issues.append(.error("generation.\(key)", "invalid_generation", "generation.\(key) 必须是数字。"))
                return
            }
            guard range.contains(value) else {
                issues.append(.error("generation.\(key)", "invalid_generation", "generation.\(key) 需在 \(range.lowerBound)–\(range.upperBound) 之间。"))
                return
            }
            sawAny = true
            switch key {
            case "temperature": advice.temperature = value
            case "top_p": advice.topP = value
            case "presence_penalty": advice.presencePenalty = value
            case "frequency_penalty": advice.frequencyPenalty = value
            default: break
            }
        }

        double("temperature", 0...2)
        double("top_p", 0...1)
        double("presence_penalty", -2...2)
        double("frequency_penalty", -2...2)

        if let node = map["max_tokens"] {
            if let value = node.numberValue, value == value.rounded(), (64...8192).contains(Int(value)) {
                advice.maxTokens = Int(value)
                sawAny = true
            } else {
                issues.append(.error("generation.max_tokens", "invalid_generation", "generation.max_tokens 需为 64–8192 的整数。"))
            }
        }

        let known: Set<String> = ["temperature", "top_p", "max_tokens", "presence_penalty", "frequency_penalty"]
        for key in map.keys where !known.contains(key) {
            issues.append(.warning("generation.\(key)", "invalid_generation", "未知的 generation 字段“\(key)”，已忽略。"))
        }
        return sawAny ? advice : nil
    }

    // MARK: - characters

    @discardableResult
    private static func parseCharacters(_ root: [String: YNode], card: inout StoryCard, issues: inout [StoryCardIssue]) -> Set<String> {
        var ids = Set<String>()
        guard let node = root["characters"] else {
            issues.append(.error("characters", "missing_field", "缺少必填字段 characters（至少 1 个角色）。"))
            return ids
        }
        guard let array = node.arrayValue else {
            issues.append(.error("characters", "missing_field", "characters 必须是列表。"))
            return ids
        }
        if array.isEmpty {
            issues.append(.error("characters", "missing_field", "至少需要 1 个角色。"))
            return ids
        }
        if array.count > 16 {
            issues.append(.error("characters", "limit_exceeded", "角色最多 16 个。"))
        }

        var parsed: [StoryCharacter] = []
        for (index, item) in array.enumerated() {
            let path = "characters[\(index)]"
            guard let map = item.mapValue else {
                issues.append(.error(path, "missing_field", "角色必须是映射。"))
                continue
            }
            let id = text(map, "id") ?? ""
            if id.isEmpty {
                issues.append(.error("\(path).id", "missing_field", "缺少角色 id。"))
            } else if !isValidID(id) {
                issues.append(.error("\(path).id", "invalid_id", "角色 id“\(id)”格式不合法（小写字母/数字/连字符，2–48 位，不能用保留词）。"))
            } else if ids.contains(id) {
                issues.append(.error("\(path).id", "duplicate_id", "角色 ID“\(id)”重复，请改成唯一 ID。"))
            } else {
                ids.insert(id)
            }

            let name = text(map, "name") ?? ""
            if name.isEmpty { issues.append(.error("\(path).name", "missing_field", "缺少角色 name。")) }
            let role = text(map, "role") ?? ""
            if role.isEmpty { issues.append(.error("\(path).role", "missing_field", "缺少角色 role。")) }
            let publicProfile = rawText(map, "public_profile")
            if publicProfile.isEmpty { issues.append(.error("\(path).public_profile", "missing_field", "缺少角色 public_profile。")) }
            let personality = rawText(map, "personality")
            if personality.isEmpty { issues.append(.error("\(path).personality", "missing_field", "缺少角色 personality。")) }
            let speechStyle = rawText(map, "speech_style")
            if speechStyle.isEmpty { issues.append(.error("\(path).speech_style", "missing_field", "缺少角色 speech_style。")) }

            var character = StoryCharacter(
                id: id,
                name: name,
                aliases: stringArray(map["aliases"]) ?? [],
                color: nil,
                role: role,
                publicProfile: publicProfile,
                personality: personality,
                speechStyle: speechStyle
            )
            for (aliasIndex, alias) in character.aliases.enumerated() where alias.count > 12 {
                issues.append(.warning("\(path).aliases[\(aliasIndex)]", "limit_exceeded", "别名“\(alias)”超过 12 个字符。"))
            }
            if let color = text(map, "color") {
                if isHexColor(color) {
                    character.color = color
                } else {
                    issues.append(.warning("\(path).color", "invalid_hex_color", "color 应为 #RRGGBB，已回退为自动声音色。"))
                }
            }
            character.background = rawText(map, "background")
            character.secret = rawText(map, "secret")
            character.knowledgeRules = rawText(map, "knowledge_rules")
            character.exampleDialogue = rawText(map, "example_dialogue")
            if character.exampleDialogue.count > 400 {
                issues.append(.warning("\(path).example_dialogue", "limit_exceeded", "example_dialogue 建议不超过 300 字。"))
            }

            if let relationships = map["relationships"]?.arrayValue {
                for (relIndex, relNode) in relationships.enumerated() {
                    let relPath = "\(path).relationships[\(relIndex)]"
                    guard let relMap = relNode.mapValue else {
                        issues.append(.error(relPath, "missing_field", "relationships 条目必须是映射。"))
                        continue
                    }
                    let target = text(relMap, "with") ?? ""
                    if target.isEmpty {
                        issues.append(.error("\(relPath).with", "missing_field", "缺少 with。"))
                    }
                    character.relationships.append(StoryRelationship(with: target, attitude: rawText(relMap, "attitude")))
                }
            }
            parsed.append(character)
        }

        // 关系引用检查（此时 ids 已完整）
        for (index, character) in parsed.enumerated() {
            for (relIndex, relationship) in character.relationships.enumerated() {
                if relationship.with == "user" { continue }
                if !ids.contains(relationship.with) {
                    issues.append(.error(
                        "characters[\(index)].relationships[\(relIndex)].with",
                        "invalid_reference",
                        "关系指向不存在的角色“\(relationship.with)”。"
                    ))
                }
            }
        }

        card.characters = parsed
        return ids
    }

    // MARK: - worldbook

    private static func parseWorldbook(_ root: [String: YNode], card: inout StoryCard, characterIDs: Set<String>, issues: inout [StoryCardIssue]) {
        guard let node = root["worldbook"], let array = node.arrayValue else { return }
        if array.count > 200 {
            issues.append(.error("worldbook", "limit_exceeded", "世界书最多 200 条。"))
        }
        var ids = Set<String>()
        var entries: [StoryWorldbookEntry] = []

        for (index, item) in array.enumerated() {
            let path = "worldbook[\(index)]"
            guard let map = item.mapValue else {
                issues.append(.error(path, "missing_field", "世界书条目必须是映射。"))
                continue
            }
            let id = text(map, "id") ?? ""
            if id.isEmpty {
                issues.append(.error("\(path).id", "missing_field", "缺少世界书条目 id。"))
            } else if !isValidID(id) {
                issues.append(.error("\(path).id", "invalid_id", "世界书 id“\(id)”格式不合法。"))
            } else if ids.contains(id) {
                issues.append(.error("\(path).id", "duplicate_id", "世界书 ID“\(id)”重复。"))
            } else {
                ids.insert(id)
            }

            let content = rawText(map, "content")
            if content.isEmpty {
                issues.append(.error("\(path).content", "missing_field", "缺少世界书 content。"))
            }

            var entry = StoryWorldbookEntry(id: id, content: content)
            entry.title = text(map, "title") ?? ""
            entry.keys = stringArray(map["keys"]) ?? []
            entry.excludeKeys = stringArray(map["exclude_keys"]) ?? []
            entry.constant = map["constant"]?.boolValue ?? false
            entry.visibleTo = stringArray(map["visible_to"]) ?? []

            if let priorityNode = map["priority"] {
                if let value = priorityNode.numberValue, value == value.rounded(), (0...100).contains(Int(value)) {
                    entry.priority = Int(value)
                } else {
                    issues.append(.error("\(path).priority", "limit_exceeded", "priority 需为 0–100 的整数。"))
                }
            }

            if let position = text(map, "position") {
                if let parsed = WorldbookPosition(rawValue: position) {
                    entry.position = parsed
                } else {
                    issues.append(.error("\(path).position", "invalid_enum", "position 只能是 setting 或 director。"))
                }
            }

            if !entry.constant && entry.keys.isEmpty {
                issues.append(.error("\(path).keys", "invalid_keywords", "非常驻世界书条目至少需要 1 个 keys。"))
            }
            if entry.keys.count > 12 {
                issues.append(.error("\(path).keys", "limit_exceeded", "keys 最多 12 个。"))
            }
            for (keyIndex, key) in entry.keys.enumerated() where key.count > 20 {
                issues.append(.warning("\(path).keys[\(keyIndex)]", "limit_exceeded", "关键词“\(key)”超过 20 个字符。"))
            }
            for target in entry.visibleTo where !characterIDs.contains(target) {
                issues.append(.error("\(path).visible_to", "invalid_reference", "visible_to 指向不存在的角色“\(target)”。"))
            }
            entries.append(entry)
        }
        card.worldbook = entries
    }

    // MARK: - openings

    private static func parseOpenings(_ root: [String: YNode], card: inout StoryCard, characterIDs: Set<String>, issues: inout [StoryCardIssue]) {
        guard let node = root["openings"] else {
            issues.append(.error("openings", "missing_field", "缺少必填字段 openings（至少 1 套开场）。"))
            return
        }
        guard let array = node.arrayValue else {
            issues.append(.error("openings", "missing_field", "openings 必须是列表。"))
            return
        }
        if array.isEmpty {
            issues.append(.error("openings", "missing_field", "至少需要 1 套开场。"))
            return
        }
        if array.count > 10 {
            issues.append(.error("openings", "limit_exceeded", "开场最多 10 套。"))
        }

        var ids = Set<String>()
        var openings: [StoryOpening] = []

        for (index, item) in array.enumerated() {
            let path = "openings[\(index)]"
            guard let map = item.mapValue else {
                issues.append(.error(path, "missing_field", "开场必须是映射。"))
                continue
            }
            let id = text(map, "id") ?? ""
            if id.isEmpty {
                issues.append(.error("\(path).id", "missing_field", "缺少开场 id。"))
            } else if !isValidID(id) {
                issues.append(.error("\(path).id", "invalid_id", "开场 id“\(id)”格式不合法。"))
            } else if ids.contains(id) {
                issues.append(.error("\(path).id", "duplicate_id", "开场 ID“\(id)”重复。"))
            } else {
                ids.insert(id)
            }

            var opening = StoryOpening(
                id: id,
                title: text(map, "title") ?? "",
                scene: StoryScene(time: "", location: "", present: []),
                messages: []
            )

            if let sceneMap = map["scene"]?.mapValue {
                let time = text(sceneMap, "time") ?? ""
                let location = text(sceneMap, "location") ?? ""
                let present = stringArray(sceneMap["present"]) ?? []
                if time.isEmpty { issues.append(.error("\(path).scene.time", "missing_field", "缺少 scene.time。")) }
                if location.isEmpty { issues.append(.error("\(path).scene.location", "missing_field", "缺少 scene.location。")) }
                if present.isEmpty {
                    issues.append(.error("\(path).scene.present", "missing_field", "scene.present 至少需要 1 个在场角色。"))
                }
                for target in present where !characterIDs.contains(target) {
                    issues.append(.error("\(path).scene.present", "invalid_reference", "present 指向不存在的角色“\(target)”。"))
                }
                opening.scene = StoryScene(
                    time: time,
                    location: location,
                    present: present,
                    facts: stringArray(sceneMap["facts"]) ?? [],
                    threads: stringArray(sceneMap["threads"]) ?? []
                )
            } else {
                issues.append(.error("\(path).scene", "missing_field", "缺少 scene。"))
            }

            let present = Set(opening.scene.present)
            if let messages = map["messages"]?.arrayValue {
                if messages.isEmpty {
                    issues.append(.error("\(path).messages", "empty_opening", "开场至少需要 1 条消息。"))
                }
                if messages.count > 20 {
                    issues.append(.error("\(path).messages", "limit_exceeded", "每套开场最多 20 条消息。"))
                }
                for (msgIndex, msgNode) in messages.enumerated() {
                    let msgPath = "\(path).messages[\(msgIndex)]"
                    guard let msgMap = msgNode.mapValue else {
                        issues.append(.error(msgPath, "missing_field", "开场消息必须是映射。"))
                        continue
                    }
                    let speaker = text(msgMap, "speaker") ?? ""
                    let content = rawText(msgMap, "content")
                    if content.isEmpty {
                        issues.append(.error("\(msgPath).content", "empty_opening", "开场消息内容为空。"))
                    }
                    if speaker == "narrator" {
                        // 旁白允许
                    } else if speaker.isEmpty {
                        issues.append(.error("\(msgPath).speaker", "missing_field", "缺少 speaker。"))
                    } else if !present.contains(speaker) {
                        issues.append(.error("\(msgPath).speaker", "invalid_reference", "开场消息 speaker“\(speaker)”不在场（present）或不存在。"))
                    }
                    opening.messages.append(StoryOpeningMessage(speaker: speaker, content: content))
                }
            } else {
                issues.append(.error("\(path).messages", "empty_opening", "缺少开场消息 messages。"))
            }

            if opening.messages.allSatisfy({ $0.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }), !opening.messages.isEmpty {
                issues.append(.error("\(path).messages", "empty_opening", "开场消息全部为空白。"))
            }
            openings.append(opening)
        }
        card.openings = openings
    }
}
