import SwiftUI

// 基础组件（docs/DESIGN.md §4–§7）。业务层不重复写圆角、内边距与按压效果。

/// 状态语义：只用于成功/失败/提醒，不给普通文字上色。
enum StatusTone {
    case success
    case danger
    case warning
    case neutral

    var color: Color {
        switch self {
        case .success: return Color.success
        case .danger: return Color.danger
        case .warning: return Color.warning
        case .neutral: return Color.inkSecondary
        }
    }

    var symbol: String {
        switch self {
        case .success: return "checkmark.circle.fill"
        case .danger: return "xmark.octagon.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .neutral: return "circle.fill"
        }
    }
}

/// 主按钮：accentFill 胶囊、白字 17 Semibold、高 48。
struct PrimaryButton: View {
    let title: String
    var systemImage: String? = nil
    let action: () -> Void
    @Environment(\.isEnabled) private var environmentEnabled

    var body: some View {
        Button(action: action) {
            HStack(spacing: Space.xs) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(QLFont.speaker)
                        .accessibilityHidden(true)
                }
                Text(title)
                    .font(.body.weight(.semibold))
            }
            .foregroundStyle(environmentEnabled ? Color.accentOn : Color.inkTertiary)
            .frame(maxWidth: .infinity, minHeight: Layout.primaryButtonHeight)
            .padding(.horizontal, Space.lg)
            .background(environmentEnabled ? Color.accentFill : Color.hairline, in: Capsule())
        }
        .buttonStyle(PressableButtonStyle())
        .disabled(!environmentEnabled)
        .accessibilityLabel(title)
    }
}

/// 次按钮：surface + hairline 描边胶囊、ink 文字，至少 44pt 热区。
struct SecondaryButton: View {
    let title: String
    var systemImage: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Space.xs) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(QLFont.speaker)
                        .accessibilityHidden(true)
                }
                Text(title)
                    .font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(Color.ink)
            .frame(minHeight: Layout.minTapSize)
            .padding(.horizontal, Space.md)
            .background(Color.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.hairline, lineWidth: 0.5))
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(title)
    }
}

/// 状态徽标：符号 + 文字，不用彩色底，保证对比度。
struct StatusBadge: View {
    let text: String
    let tone: StatusTone

    var body: some View {
        HStack(spacing: Space.xxs) {
            Image(systemName: tone.symbol)
                .font(QLFont.tiny)
                .foregroundStyle(tone.color)
                .accessibilityHidden(true)
            Text(text)
                .font(QLFont.pill)
                .foregroundStyle(tone.color)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(accessibilityText))
    }

    private var accessibilityText: String {
        switch tone {
        case .success: return "通过 \(text)"
        case .danger: return "未通过 \(text)"
        case .warning: return "提醒 \(text)"
        case .neutral: return text
        }
    }
}

/// 键值信息行：标题 ink，值二级墨色右对齐；带 tone 时以状态徽标展示。
struct InfoRow: View {
    let title: String
    let value: String
    var tone: StatusTone? = nil
    var monospaced: Bool = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.sm) {
            Text(title)
                .font(QLFont.body)
                .foregroundStyle(Color.ink)
            Spacer(minLength: Space.sm)
            if let tone {
                StatusBadge(text: value, tone: tone)
            } else {
                Text(value)
                    .font(monospaced ? QLFont.monoMeta : QLFont.secondaryBody)
                    .foregroundStyle(Color.inkSecondary)
                    .multilineTextAlignment(.trailing)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
