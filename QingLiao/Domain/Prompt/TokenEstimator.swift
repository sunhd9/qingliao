import Foundation

/// 本地 token 估算（C2 基础版）。只用于预算与界面“估算”标注；服务商返回 usage 时以 usage 为准。
/// 规则故意保守：中文按 0.7 token/字、其他字符按 0.28 token/字符，再向上取整。
enum TokenEstimator {
    static func estimate(_ text: String) -> Int {
        guard !text.isEmpty else { return 0 }
        var cjk = 0
        var other = 0
        for scalar in text.unicodeScalars {
            if isCJK(scalar) { cjk += 1 } else { other += 1 }
        }
        let tokens = Double(cjk) * 0.7 + Double(other) * 0.28
        return max(1, Int(tokens.rounded(.up)))
    }

    static func isCJK(_ scalar: UnicodeScalar) -> Bool {
        switch scalar.value {
        case 0x4E00...0x9FFF, 0x3400...0x4DBF, 0x3000...0x303F, 0xFF00...0xFFEF, 0x2000...0x206F:
            return true
        default:
            return false
        }
    }

    /// 单条聊天消息的估算：正文 + 每条消息固定开销 4 token。
    static func estimate(messages: [ChatMessage]) -> Int {
        messages.reduce(0) { $0 + estimate($1.content) + 4 }
    }

    static func estimate(lines: [String]) -> Int {
        lines.reduce(0) { $0 + estimate($1) }
    }
}
