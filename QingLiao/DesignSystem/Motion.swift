import SwiftUI

// 动效统一常量（docs/DESIGN.md §5）：只用系统 easeOut，不用弹跳、脉冲或粒子。
enum Motion {
    static let pressDuration: Double = 0.12
    static let panelInDuration: Double = 0.18
    static let toastDuration: Double = 2.0
}

/// 统一按压效果：缩放 0.97 + 透明度 0.9；减弱动态效果时只保留透明度。
struct PressableButtonStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.97

    func makeBody(configuration: Configuration) -> some View {
        PressableButtonBody(configuration: configuration, pressedScale: pressedScale)
    }
}

private struct PressableButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let pressedScale: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? pressedScale : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(
                reduceMotion ? nil : .easeOut(duration: Motion.pressDuration),
                value: configuration.isPressed
            )
    }
}
