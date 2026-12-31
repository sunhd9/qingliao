import Foundation

/// 费用估算（仅当模型配置了单价时）。保存事件当时的单价快照；之后改价不追溯历史。
enum UsageCost {
    /// 单价含义：每 1M tokens 的价格（与模型配置一致）。缺少输入或输出价时返回 nil（界面显示“未设置单价”）。
    static func cost(
        promptTokens: Int,
        cachedTokens: Int,
        completionTokens: Int,
        inputPrice: Double?,
        outputPrice: Double?,
        cachePrice: Double?
    ) -> Double? {
        guard let inputPrice, let outputPrice else { return nil }
        let cached = max(0, min(cachedTokens, promptTokens))
        let uncached = max(0, promptTokens - cached)
        let cacheUnit = cachePrice ?? inputPrice
        let value = Double(uncached) / 1_000_000 * inputPrice
            + Double(cached) / 1_000_000 * cacheUnit
            + Double(completionTokens) / 1_000_000 * outputPrice
        return value
    }

    static func format(_ value: Double, currency: String?) -> String {
        let symbol: String
        switch (currency ?? "CNY").uppercased() {
        case "USD": symbol = "$"
        case "CNY", "RMB": symbol = "¥"
        case "EUR": symbol = "€"
        default: symbol = ""
        }
        if value == 0 { return "\(symbol)0" }
        if value < 0.01 { return String(format: "%@%.5f", symbol, value) }
        if value < 1 { return String(format: "%@%.4f", symbol, value) }
        return String(format: "%@%.2f", symbol, value)
    }
}

/// 会话级用量汇总（L1 简约视图）。
struct UsageSummary: Equatable, Sendable {
    var promptTokens: Int = 0
    var completionTokens: Int = 0
    var cachedTokens: Int = 0
    var totalTokens: Int = 0
    var estimatedCost: Double?
    var currency: String?
    var callCount: Int = 0
    var hasEstimatedUsage: Bool = false

    static func from(_ events: [UsageEventRow]) -> UsageSummary {
        var summary = UsageSummary()
        var costSum: Double = 0
        var anyCost = false
        for event in events where event.kind == "chat" {
            summary.promptTokens += event.promptTokens
            summary.completionTokens += event.completionTokens
            summary.cachedTokens += event.cachedTokens
            summary.totalTokens += event.totalTokens > 0 ? event.totalTokens : event.promptTokens + event.completionTokens
            summary.callCount += 1
            if event.usageSource == "estimate" { summary.hasEstimatedUsage = true }
            if let cost = event.costTotal {
                costSum += cost
                anyCost = true
                summary.currency = event.currency
            }
        }
        summary.estimatedCost = anyCost ? costSum : nil
        return summary
    }
}
