import Foundation

/// 发送给 OpenAI-compatible 接口的最小消息结构。
struct ChatMessage: Codable, Equatable, Sendable {
    var role: String   // "system" | "user" | "assistant"
    var content: String
}

/// `/models` 返回的一个模型。
struct RemoteModel: Equatable, Sendable, Identifiable {
    let id: String
    var displayName: String { id }
}

/// 一次调用的 token 用量与来源（provider = 服务商返回；estimate = 本地估算）。
struct TokenUsage: Equatable, Sendable {
    var promptTokens: Int
    var completionTokens: Int
    var cachedTokens: Int
    var totalTokens: Int
    var source: String

    static let zero = TokenUsage(promptTokens: 0, completionTokens: 0, cachedTokens: 0, totalTokens: 0, source: "estimate")

    var total: Int { totalTokens > 0 ? totalTokens : promptTokens + completionTokens }
}

/// 流式事件。
enum StreamEvent: Equatable, Sendable {
    case delta(String)
    case reasoning(String)
    case usage(TokenUsage)
    case finished(reason: String?)
}

/// 面向用户的错误（中文人话 + 可执行动作）。
enum LLMError: Error, Equatable {
    case invalidURL
    case missingAPIKey
    case unauthorized(String)
    case forbidden(String)
    case notFound(String)
    case rateLimited(String)
    case badRequest(Int, String)
    case contextTooLong(String)
    case server(Int, String)
    case network(String)
    case decoding(String)
    case cancelled
    case emptyStream

    /// 中文人话说明。
    var userMessage: String {
        switch self {
        case .invalidURL:
            return "Base URL 不合法，请填写到版本路径，例如 https://api.deepseek.com/v1"
        case .missingAPIKey:
            return "这个服务商还没有填写 API Key。"
        case .unauthorized:
            return "认证失败（401）：API Key 无效、已过期或没有权限。"
        case .forbidden:
            return "访问被拒绝（403）：Key 没有访问该模型的权限，或账户受限。"
        case .notFound:
            return "地址或模型不存在（404）：请检查 Base URL 是否包含版本路径，以及模型 ID 是否正确。"
        case .rateLimited:
            return "请求太频繁或余额不足（429）：请稍后重试，并检查服务商余额。"
        case .badRequest(_, let body):
            let detail = LLMError.snippet(body)
            return detail.isEmpty ? "请求被拒绝（400）：参数不被该服务商支持。" : "请求被拒绝（400）：\(detail)"
        case .contextTooLong:
            return "上下文超限：这条对话已经超过模型的上下文窗口。"
        case .server(let status, _):
            return "服务商暂时出错（\(status)），请稍后再试。"
        case .network(let detail):
            return detail.isEmpty ? "网络错误：无法连接到服务商，请检查网络或 Base URL。" : "网络错误：\(detail)"
        case .decoding:
            return "服务商返回了无法解析的内容，请确认它是 OpenAI-compatible 的 /chat/completions 接口。"
        case .cancelled:
            return "已停止生成。"
        case .emptyStream:
            return "服务商没有返回任何内容，请重试或换一个模型。"
        }
    }

    var isCancelled: Bool {
        if case .cancelled = self { return true }
        return false
    }

    var isContextOverflow: Bool {
        if case .contextTooLong = self { return true }
        return false
    }

    static func snippet(_ body: String, limit: Int = 160) -> String {
        let cleaned = body.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.count <= limit { return cleaned }
        return String(cleaned.prefix(limit)) + "…"
    }
}

/// 一次聊天请求的参数（由调用方按模型配置与卡片建议值合并后传入）。
struct ChatCompletionRequest: Sendable {
    var baseURL: String
    var apiKey: String?
    var model: String
    var messages: [ChatMessage]
    var temperature: Double?
    var topP: Double?
    var maxTokens: Int?
    var presencePenalty: Double?
    var frequencyPenalty: Double?
    /// 是否带 `stream_options: { include_usage: true }`（服务商不支持时会自动降级重试一次）。
    var streamOptions: Bool = true
    /// 兼容开关：对应字段为 false 时不发送。
    var sendTemperature: Bool = true
    var sendTopP: Bool = true
    var sendPenalties: Bool = true
}

/// 采样档位（只是编辑模型配置时的快捷填充，最终值存到 model_configs 的列里）。
enum SamplingPreset: String, CaseIterable, Sendable {
    case modelDefault
    case balanced
    case creative
    case custom

    var title: String {
        switch self {
        case .modelDefault: return "跟随模型默认"
        case .balanced: return "平衡"
        case .creative: return "更有想象力"
        case .custom: return "自定义"
        }
    }

    /// (temperature, topP, presencePenalty, frequencyPenalty)；nil 表示不发送该字段。
    var values: (temperature: Double?, topP: Double?, presencePenalty: Double?, frequencyPenalty: Double?) {
        switch self {
        case .modelDefault: return (nil, nil, nil, nil)
        case .balanced: return (0.85, 0.95, 0.2, 0.3)
        case .creative: return (1.05, 0.95, 0.4, 0.4)
        case .custom: return (nil, nil, nil, nil)
        }
    }
}
