import Foundation

// storycard/v1 的故事卡模型（docs/storycard-v1.md）。整张卡可 Codable 存入 story_cards.parsed_json 与会话快照。

struct StoryCover: Codable, Equatable, Sendable {
    var symbol: String = "book.closed.fill"
    var tint: String?
}

enum StoryResponseLength: String, Codable, Sendable {
    case short, medium, long
}

struct StorySettings: Codable, Equatable, Sendable {
    var defaultSpeaker: String?
    var responseLength: StoryResponseLength = .medium
    var worldbookScanDepth: Int = 2
}

struct StoryUserPersona: Codable, Equatable, Sendable {
    var name: String = ""
    var identity: String = ""
    var knownFacts: String = ""
}

/// 卡片自带的采样建议值（只是建议；L1 只在会话未覆盖时使用）。
struct StoryGenerationAdvice: Codable, Equatable, Sendable {
    var temperature: Double?
    var topP: Double?
    var maxTokens: Int?
    var presencePenalty: Double?
    var frequencyPenalty: Double?
}

struct StoryRelationship: Codable, Equatable, Sendable {
    var with: String
    var attitude: String
}

struct StoryCharacter: Codable, Equatable, Sendable, Identifiable {
    var id: String
    var name: String
    var aliases: [String] = []
    var color: String?
    var role: String
    var publicProfile: String
    var personality: String
    var speechStyle: String
    var background: String = ""
    var secret: String = ""
    var relationships: [StoryRelationship] = []
    var knowledgeRules: String = ""
    var exampleDialogue: String = ""
}

enum WorldbookPosition: String, Codable, Sendable {
    case setting, director
}

struct StoryWorldbookEntry: Codable, Equatable, Sendable, Identifiable {
    var id: String
    var title: String = ""
    var keys: [String] = []
    var excludeKeys: [String] = []
    var constant: Bool = false
    var priority: Int = 50
    var position: WorldbookPosition = .setting
    var visibleTo: [String] = []
    var content: String
}

struct StoryScene: Codable, Equatable, Sendable {
    var time: String
    var location: String
    var present: [String]
    var facts: [String] = []
    var threads: [String] = []
}

struct StoryOpeningMessage: Codable, Equatable, Sendable {
    /// "narrator" 或角色 ID。
    var speaker: String
    var content: String
}

struct StoryOpening: Codable, Equatable, Sendable, Identifiable {
    var id: String
    var title: String = ""
    var scene: StoryScene
    var messages: [StoryOpeningMessage]
}

struct StoryCard: Codable, Equatable, Sendable {
    var spec: String = "storycard/v1"
    var id: String
    var title: String
    var subtitle: String = ""
    var author: String = ""
    var version: String = "1.0.0"
    var language: String = "zh-CN"
    var contentRating: String = "general"
    var tags: [String] = []
    /// 对应 YAML 的 `description`（改名避免与 CustomStringConvertible 冲突）。
    var summary: String = ""
    var cover: StoryCover = StoryCover()
    var background: String = ""
    var styleGuide: String = ""
    var settings: StorySettings = StorySettings()
    var recommendedPresets: [String] = []
    var userPersona: StoryUserPersona = StoryUserPersona()
    var generation: StoryGenerationAdvice?
    var characters: [StoryCharacter] = []
    var worldbook: [StoryWorldbookEntry] = []
    var openings: [StoryOpening] = []

    func character(id: String) -> StoryCharacter? {
        characters.first { $0.id == id }
    }

    func opening(id: String) -> StoryOpening? {
        openings.first { $0.id == id }
    }

    var defaultOpening: StoryOpening? { openings.first }

    /// 卡片内所有会进入提示词的文本（用于 token 估算与超长校验）。
    var promptCharacterCount: Int {
        var total = title.count + subtitle.count + background.count + styleGuide.count
        total += userPersona.name.count + userPersona.identity.count + userPersona.knownFacts.count
        for c in characters {
            total += c.name.count + c.role.count + c.publicProfile.count + c.personality.count
            total += c.speechStyle.count + c.background.count + c.secret.count
            total += c.knowledgeRules.count + c.exampleDialogue.count
        }
        for w in worldbook { total += w.content.count }
        for o in openings { for m in o.messages { total += m.content.count } }
        return total
    }

    /// 初始发言者：开场最后说话的角色 → default_speaker → present[0]。
    func initialSpeaker(for opening: StoryOpening) -> String {
        let cast = Set(opening.scene.present)
        for message in opening.messages.reversed() where cast.contains(message.speaker) {
            return message.speaker
        }
        if let preferred = settings.defaultSpeaker, cast.contains(preferred) {
            return preferred
        }
        return opening.scene.present.first ?? characters.first?.id ?? ""
    }
}
