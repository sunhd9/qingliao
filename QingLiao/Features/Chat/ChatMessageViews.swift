import SwiftUI
import UIKit

/// 用户消息：右对齐淡底气泡（不用角色声音色）。
struct UserMessageView: View {
    let text: String

    var body: some View {
        HStack {
            Spacer(minLength: 56)
            Text(text)
                .font(QLFont.body)
                .foregroundStyle(Color.ink)
                .lineSpacing(3)
                .padding(.horizontal, Space.sm)
                .padding(.vertical, Space.xs + 2)
                .background(Color.accentSoft, in: RoundedRectangle(cornerRadius: Radius.panel, style: .continuous))
                .textSelection(.enabled)
        }
    }
}

struct InterruptedTag: View {
    var body: some View {
        Text("已中断")
            .font(QLFont.tiny2.weight(.semibold))
            .foregroundStyle(Color.warning)
            .padding(.horizontal, Space.xxs + 2)
            .padding(.vertical, 1)
            .overlay(Capsule().strokeBorder(Color.warning.opacity(0.5), lineWidth: 0.5))
    }
}

/// 旁白：无说话人名字、无角色色，左侧细线 + 次级墨色。
struct NarrationMessageView: View {
    let text: String
    let interrupted: Bool

    var body: some View {
        HStack(alignment: .top, spacing: Space.xs) {
            RoundedRectangle(cornerRadius: 1)
                .fill(Color.hairline)
                .frame(width: 2)
            VStack(alignment: .leading, spacing: Space.xxs) {
                Text(text)
                    .font(QLFont.secondaryBody)
                    .foregroundStyle(Color.inkSecondary)
                    .lineSpacing(4)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if interrupted { InterruptedTag() }
            }
        }
        .padding(.leading, 2)
    }
}

/// 角色消息：说话人（声音色圆点 + 名字）在上，台词着角色声音色、叙述墨色。
struct CharacterMessageView: View {
    let speakerName: String
    let voice: Color
    let text: String
    let interrupted: Bool
    let footer: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xxs) {
            HStack(spacing: Space.xxs) {
                Circle()
                    .fill(voice)
                    .frame(width: 6, height: 6)
                    .accessibilityHidden(true)
                Text(speakerName)
                    .font(QLFont.speaker)
                    .foregroundStyle(voice)
            }
            VoiceColoredText(text: text, voice: voice)
            if interrupted || footer != nil {
                HStack(spacing: Space.xs) {
                    if interrupted { InterruptedTag() }
                    if let footer {
                        Text(footer)
                            .font(QLFont.tiny2)
                            .foregroundStyle(Color.inkTertiary)
                    }
                }
            }
        }
        .padding(.vertical, 2)
    }
}
