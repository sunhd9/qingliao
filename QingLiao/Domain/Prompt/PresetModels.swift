import Foundation

/// 预设（内置与自定义共用一张表）。字段对应 docs/preset-library-v1.md §6。
struct Preset: Identifiable, Equatable, Sendable {
    var id: String            // "builtin.no_omniscience" / "custom.<uuid>"
    var title: String
    var content: String
    var category: String
    var isBuiltin: Bool
    var builtinKey: String?
    var enabledGlobally: Bool
    var sortOrder: Int
    var createdAt: Date
    var updatedAt: Date
}

/// 打包在 App 内的内置预设文件结构（Resources/Presets/builtin_presets.json）。
struct BuiltinPresetFile: Codable, Sendable {
    let version: Int
    let presets: [Entry]

    struct Entry: Codable, Sendable {
        let key: String
        let title: String
        let category: String
        let sort_order: Int
        let content: String
    }
}

/// 提示词固定文本与预设库工具（与 docs/preset-library-v1.md 对齐；改动必须 bump `PresetLibrary.version`）。
enum PresetLibrary {
    static let version = 1
    static let builtinIDPrefix = "builtin."
    static let customIDPrefix = "custom."

    /// 基础契约（不可关闭），永远位于系统提示词最前。
    static let baseContract = """
    你正在参与一场沉浸式角色扮演。你必须以当前指定发言者的身份回应，而不是以 AI 助手的身份。
    只输出本轮回应正文，不输出分析、说明、前言或后记。
    对白放在中文双引号“”内；叙述、动作、神态与心理写成普通段落。不要使用标题、列表、代码块、表格或表情符号。
    不要重复已出现的大段原文；用具体行动和对白推进故事。
    """

    static func finalInstruction(speakerName: String?) -> String {
        if let speakerName, !speakerName.isEmpty {
            return "现在只以「\(speakerName)」的身份回应。遵守以上所有预设与角色设定：不替用户行动，不使用该角色不可能知道的信息，只输出本轮正文。不要用套路化的总结或升华收尾。"
        }
        return "现在以旁白身份描写场景、环境与在场 NPC 的可见反应。不要替用户做决定，不要直接揭示未公开的秘密或角色内心，只输出本轮正文。不要用套路化的总结或升华收尾。"
    }

    static func responseLengthHint(_ length: StoryResponseLength) -> String {
        switch length {
        case .short: return "本轮篇幅：简短（约 1–2 段）。"
        case .medium: return "本轮篇幅：中等（约 2–4 段）。"
        case .long: return "本轮篇幅：较长（约 4–7 段）。"
        }
    }

    /// 读取内置预设；找不到资源时返回空数组（调用方应记录错误）。
    static func loadBuiltins(bundle: Bundle = .main) -> [BuiltinPresetFile.Entry] {
        guard let url = bundle.url(forResource: "builtin_presets", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(BuiltinPresetFile.self, from: data) else {
            return []
        }
        return file.presets.sorted { $0.sort_order < $1.sort_order }
    }

    static func builtinID(key: String) -> String { builtinIDPrefix + key }

    static func makePreset(from entry: BuiltinPresetFile.Entry, now: Date = Date()) -> Preset {
        Preset(
            id: builtinID(key: entry.key),
            title: entry.title,
            content: entry.content,
            category: entry.category,
            isBuiltin: true,
            builtinKey: entry.key,
            enabledGlobally: true,
            sortOrder: entry.sort_order,
            createdAt: now,
            updatedAt: now
        )
    }

    static func makeCustom(title: String, content: String, category: String, sortOrder: Int, now: Date = Date()) -> Preset {
        Preset(
            id: customIDPrefix + UUID().uuidString.lowercased(),
            title: title,
            content: content,
            category: category,
            isBuiltin: false,
            builtinKey: nil,
            enabledGlobally: true,
            sortOrder: sortOrder,
            createdAt: now,
            updatedAt: now
        )
    }

    /// 宏替换（只对自定义预设生效；内置不含宏，替换也无害）。未知宏原样保留。
    static func applyMacros(_ content: String, char: String, user: String, story: String) -> String {
        content
            .replacingOccurrences(of: "{{char}}", with: char)
            .replacingOccurrences(of: "{{user}}", with: user)
            .replacingOccurrences(of: "{{story}}", with: story)
    }

    /// 进入提示词的顺序：启用的内置（按 sortOrder）在前，启用的自定义（按 sortOrder）在后。
    static func enabledForPrompt(_ presets: [Preset]) -> [Preset] {
        let enabled = presets.filter { $0.enabledGlobally }
        let builtin = enabled.filter { $0.isBuiltin }.sorted { ($0.sortOrder, $0.id) < ($1.sortOrder, $1.id) }
        let custom = enabled.filter { !$0.isBuiltin }.sorted { ($0.sortOrder, $0.createdAt) < ($1.sortOrder, $1.createdAt) }
        return builtin + custom
    }

    /// 自定义预设排序：把 id 移到给定顺序（用于 UI 拖拽后重排）。
    static func reorderedCustom(_ customs: [Preset], moving id: String, to newIndex: Int) -> [Preset] {
        var ordered = customs
        guard let from = ordered.firstIndex(where: { $0.id == id }) else { return ordered }
        let item = ordered.remove(at: from)
        let clamped = max(0, min(newIndex, ordered.count))
        ordered.insert(item, at: clamped)
        for index in ordered.indices {
            ordered[index].sortOrder = index + 1
        }
        return ordered
    }
}
