import Foundation
import SwiftUI

/// 台词着色：只有成对中文双引号“”内的文本染角色声音色，其余按叙述渲染为墨色。
/// 未闭合的引号不做猜测，按叙述处理（docs/preset-library-v1.md §1）。
struct DialogueSegment: Equatable, Sendable {
    let text: String
    let isDialogue: Bool
}

enum DialogueParser {
    static func segments(in text: String) -> [DialogueSegment] {
        var result: [DialogueSegment] = []
        var buffer = ""
        var inQuote = false

        for character in text {
            if character == "“" {
                if !buffer.isEmpty {
                    result.append(DialogueSegment(text: buffer, isDialogue: false))
                    buffer = ""
                }
                buffer.append(character)
                inQuote = true
            } else if character == "”" {
                buffer.append(character)
                if inQuote {
                    result.append(DialogueSegment(text: buffer, isDialogue: true))
                    buffer = ""
                    inQuote = false
                }
            } else {
                buffer.append(character)
            }
        }
        if !buffer.isEmpty {
            result.append(DialogueSegment(text: buffer, isDialogue: false))
        }
        return result
    }
}

/// 把文本按台词/叙述着色的只读视图。每次 body 重新计算，纯函数、无状态。
struct VoiceColoredText: View {
    let text: String
    let voice: Color
    var narrationColor: Color = Color.ink
    var fontSize: Font = QLFont.body

    var body: some View {
        Text(attributed)
            .font(fontSize)
            .lineSpacing(4)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var attributed: AttributedString {
        var result = AttributedString()
        for segment in DialogueParser.segments(in: text) {
            var part = AttributedString(segment.text)
            part.foregroundColor = segment.isDialogue ? voice : narrationColor
            result.append(part)
        }
        return result
    }
}
