import SwiftUI

// 语义色（界面层）与角色声音色（内容层）。
// 取值来自 docs/DESIGN.md §2，Light/Dark 成对定义在 Assets.xcassets 中。
// 业务层只允许通过这里的 token 取色：不写 Color(hex:) 字面量，也不直接写资源名。
extension Color {

    // MARK: - 语义色（界面层）

    static let canvas = Color("canvas")
    static let canvasParchment = Color("canvasParchment")
    static let panel = Color("panel")
    static let surface = Color("surface")
    static let surfaceRaised = Color("surfaceRaised")
    static let ink = Color("ink")
    static let inkSecondary = Color("inkSecondary")
    static let inkTertiary = Color("inkTertiary")
    static let accent = Color("accent")
    static let accentFill = Color("accentFill")
    static let accentSoft = Color("accentSoft")
    static let accentOn = Color("accentOn")
    static let hairline = Color("hairline")
    static let hairlineSoft = Color("hairlineSoft")
    static let danger = Color("danger")
    static let success = Color("success")
    static let warning = Color("warning")

    // MARK: - 角色声音色（仅内容层；L3 起由 VoiceColor 解析，不得用于按钮、链接、开关）

    static let voiceAmber = Color("voiceAmber")
    static let voiceRust = Color("voiceRust")
    static let voiceTeal = Color("voiceTeal")
    static let voiceIndigo = Color("voiceIndigo")
    static let voicePlum = Color("voicePlum")
    static let voiceMoss = Color("voiceMoss")
    static let voiceSlate = Color("voiceSlate")
    static let voiceRose = Color("voiceRose")
}
