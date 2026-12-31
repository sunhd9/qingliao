import SwiftUI

// 角色声音色：只染“角色台词/名字”等内容层，不用于按钮、链接、开关（docs/DESIGN.md）。
extension Color {
    /// 解析故事卡里的 `#RRGGBB` 颜色（只用于角色声音色；界面层仍只用语义 token）。
    init?(hex: String) {
        var value = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("#") { value.removeFirst() }
        guard value.count == 6, let number = UInt64(value, radix: 16) else { return nil }
        let red = Double((number & 0xFF0000) >> 16) / 255.0
        let green = Double((number & 0x00FF00) >> 8) / 255.0
        let blue = Double(number & 0x0000FF) / 255.0
        self.init(red: red, green: green, blue: blue)
    }
}

enum VoicePalette {
    /// 8 个角色声音色 token（浅/深色成对定义在 Assets 中）。
    static let tokens: [Color] = [
        .voiceAmber, .voiceTeal, .voiceRust, .voiceIndigo,
        .voiceMoss, .voicePlum, .voiceSlate, .voiceRose
    ]

    /// 卡片指定了合法颜色则用它，否则按角色在卡内的顺序回退到 Voice Palette。
    static func color(for character: StoryCharacter?, fallbackIndex: Int) -> Color {
        if let hex = character?.color, let custom = Color(hex: hex) {
            return custom
        }
        let index = ((fallbackIndex % tokens.count) + tokens.count) % tokens.count
        return tokens[index]
    }

    static func color(forSpeaker speakerID: String, card: StoryCard?) -> Color {
        guard let card, let index = card.characters.firstIndex(where: { $0.id == speakerID }) else {
            return tokens[0]
        }
        return color(for: card.characters[index], fallbackIndex: index)
    }
}
