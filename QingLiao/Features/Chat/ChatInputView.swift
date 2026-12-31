import SwiftUI
import UIKit

/// 一次“插入到光标处”的请求（每个请求有唯一 id；子视图据此只执行一次）。
struct InputInsertion: Equatable {
    let id = UUID()
    let text: String
}

/// 聊天输入框：UITextView 包装，支持多行自适应、光标处插入（快捷符号）、选区替换、回车换行不发送。
struct ChatInputTextView: UIViewRepresentable {
    @Binding var text: String
    @Binding var insertion: InputInsertion?
    var onTextChange: (String) -> Void

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: ChatInputTextView
        var lastInsertionID: UUID?

        init(_ parent: ChatInputTextView) {
            self.parent = parent
        }

        func textViewDidChange(_ textView: UITextView) {
            let newText = textView.text ?? ""
            parent.text = newText
            parent.onTextChange(newText)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.delegate = context.coordinator
        view.font = UIFont.preferredFont(forTextStyle: .body)
        view.adjustsFontForContentSizeCategory = true
        view.backgroundColor = .clear
        view.textColor = UIColor.label
        view.isScrollEnabled = true
        view.textContainerInset = UIEdgeInsets(top: 8, left: 5, bottom: 8, right: 5)
        view.textContainer.lineFragmentPadding = 0
        view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return view
    }

    func updateUIView(_ uiView: UITextView, context: Context) {
        context.coordinator.parent = self

        if uiView.text != text {
            uiView.text = text
        }

        if let request = insertion, request.id != context.coordinator.lastInsertionID {
            context.coordinator.lastInsertionID = request.id
            if let range = uiView.selectedTextRange {
                uiView.replace(range, withText: request.text)
            } else {
                uiView.insertText(request.text)
            }
            let newText = uiView.text ?? ""
            DispatchQueue.main.async {
                self.text = newText
                self.onTextChange(newText)
            }
        }
    }
}

/// 快捷符号栏（L1 可用项）：动作星号、中文引号、全角括号、省略号、破折号、方括号、换行、OOC、继续。
struct QuickSymbolBar: View {
    let canContinue: Bool
    let onInsert: (String) -> Void
    let onContinue: () -> Void

    private let symbols: [(label: String, insertion: String)] = [
        ("*", "*"),
        ("“ ”", "“”"),
        ("（ ）", "（）"),
        ("……", "……"),
        ("——", "——"),
        ("【 】", "【】"),
        ("换行", "\n"),
        ("OOC", "（OOC：）")
    ]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Space.xs) {
                ForEach(symbols.indices, id: \.self) { index in
                    chip(title: symbols[index].label, enabled: true) {
                        onInsert(symbols[index].insertion)
                    }
                }
                chip(title: "继续", enabled: canContinue, action: onContinue)
            }
            .padding(.horizontal, Space.md)
            .padding(.vertical, Space.xxs)
        }
    }

    private func chip(title: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(QLFont.pill)
                .foregroundStyle(enabled ? Color.ink : Color.inkTertiary)
                .padding(.horizontal, Space.sm)
                .frame(minHeight: 32)
                .background(Color.surface, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.hairline, lineWidth: 0.5))
        }
        .buttonStyle(PressableButtonStyle())
        .disabled(!enabled)
        .accessibilityLabel(title)
    }
}
