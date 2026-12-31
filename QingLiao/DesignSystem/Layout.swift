import SwiftUI

// 间距与圆角 token（docs/DESIGN.md §4）。
enum Space {
    static let xxs: CGFloat = 4
    static let xs: CGFloat = 8
    static let sm: CGFloat = 12
    static let md: CGFloat = 16
    static let lg: CGFloat = 20
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
    static let xxxl: CGFloat = 40
}

enum Radius {
    static let panel: CGFloat = 18
    static let thumb: CGFloat = 12
}

enum Layout {
    static let pageHorizontal: CGFloat = 16
    static let minTapSize: CGFloat = 44
    static let primaryButtonHeight: CGFloat = 48
}
