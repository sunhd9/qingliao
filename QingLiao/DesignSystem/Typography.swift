import SwiftUI

// 字体阶梯（docs/DESIGN.md §3）。全部使用系统语义字体样式，保证 Dynamic Type；
// 字重只用 Regular / Semibold / Bold，禁止 .medium。
enum QLFont {
    static let pageTitle = Font.largeTitle.weight(.bold)
    static let inlineTitle = Font.headline
    static let sectionTitle = Font.title3.weight(.semibold)
    static let cardTitle = Font.headline
    static let body = Font.body
    static let speaker = Font.subheadline.weight(.semibold)
    static let secondaryBody = Font.subheadline
    static let meta = Font.footnote
    static let pill = Font.footnote.weight(.semibold)
    static let tiny = Font.caption
    static let tiny2 = Font.caption2
    static let monoMeta = Font.system(.footnote, design: .monospaced)
}
