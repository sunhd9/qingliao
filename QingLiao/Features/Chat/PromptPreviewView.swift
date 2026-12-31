import SwiftUI

/// 只读“查看发送内容”（L1）：展示下一次请求实际会发送的 system 分块与聊天历史。
/// 完整 Prompt 预览（世界书逐条状态、token 明细、采样来源）在 L2。
struct PromptPreviewView: View {
    @ObservedObject var viewModel: ChatViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if let prompt = viewModel.nextPrompt {
                    Section {
                        InfoRow(title: "预计输入（估算）", value: "约 \(prompt.budget.estimatedTotal) tok")
                        InfoRow(title: "稳定区长度", value: "\(prompt.stablePrefixCharacterCount) 字符（逐轮不变）")
                        InfoRow(title: "上下文 / 最大输出", value: "\(prompt.budget.contextWindow) / \(prompt.budget.maxOutputTokens)")
                        InfoRow(title: "启用预设", value: "\(viewModel.enabledPresets.count) 条")
                    } header: {
                        Text("下一次发送的提示词（预览）")
                    } footer: {
                        Text("这是只读预览：正文与真正发送的 system 逐字一致。实际 token 以服务商返回为准。")
                    }

                    Section {
                        ForEach(prompt.blocks) { block in
                            VStack(alignment: .leading, spacing: Space.xxs) {
                                Text("\(block.zone == .stable ? "稳定区" : "易变区") · \(block.title) · 约 \(block.tokens) tok")
                                    .font(QLFont.tiny)
                                    .foregroundStyle(Color.inkTertiary)
                                Text(block.content)
                                    .font(QLFont.monoMeta)
                                    .foregroundStyle(Color.ink)
                                    .textSelection(.enabled)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(.vertical, Space.xxs)
                        }
                    } header: {
                        Text("系统提示词（\(prompt.blocks.count) 块）")
                    }

                    let historyMessages = Array(prompt.messages.dropFirst())
                    Section {
                        if historyMessages.isEmpty {
                            Text("暂无历史消息")
                                .font(QLFont.secondaryBody)
                                .foregroundStyle(Color.inkSecondary)
                        } else {
                            ForEach(Array(historyMessages.enumerated()), id: \.offset) { _, message in
                                VStack(alignment: .leading, spacing: Space.xxs) {
                                    Text(message.role == "user" ? "user（用户）" : "assistant（角色/旁白合并块）")
                                        .font(QLFont.tiny)
                                        .foregroundStyle(Color.inkTertiary)
                                    Text(message.content)
                                        .font(QLFont.monoMeta)
                                        .foregroundStyle(Color.ink)
                                        .textSelection(.enabled)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .padding(.vertical, Space.xxs)
                            }
                        }
                    } header: {
                        Text("聊天历史（\(historyMessages.count) 条，严格交替）")
                    }
                } else {
                    Section {
                        Text("还没有可预览的提示词：请先选择模型。")
                            .font(QLFont.secondaryBody)
                            .foregroundStyle(Color.inkSecondary)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Color.canvasParchment)
            .navigationTitle("查看发送内容")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}

/// 会话用量简约视图（L1）：本次会话总览 + 按轮明细。完整用量页与校准在 L3。
struct UsageView: View {
    @ObservedObject var viewModel: ChatViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    InfoRow(title: "调用次数", value: "\(viewModel.usageSummary.callCount)")
                    InfoRow(title: "输入 tokens", value: "\(viewModel.usageSummary.promptTokens)")
                    InfoRow(title: "输出 tokens", value: "\(viewModel.usageSummary.completionTokens)")
                    InfoRow(title: "缓存命中", value: "\(viewModel.usageSummary.cachedTokens)")
                    InfoRow(title: "合计 tokens", value: "\(viewModel.usageSummary.totalTokens)")
                    InfoRow(title: "估算费用", value: costText)
                } header: {
                    Text("本次会话")
                } footer: {
                    Text("费用为单价估算，以服务商账单为准；服务商未返回 usage 时显示本地估算并标「估算」。被重新生成的消息，其花费仍计入总账。")
                }

                let assistantMessages = viewModel.messages.filter { !$0.isUser }
                Section {
                    if assistantMessages.isEmpty {
                        Text("还没有回复")
                            .font(QLFont.secondaryBody)
                            .foregroundStyle(Color.inkSecondary)
                    } else {
                        ForEach(assistantMessages) { message in
                            let usage = viewModel.usageByMessage[message.id]
                            VStack(alignment: .leading, spacing: 2) {
                                Text("第 \(message.seq) 条 · \(usage.map { "\($0.promptTokens) 入 / \($0.completionTokens) 出 tok" } ?? "无用量记录")")
                                    .font(QLFont.secondaryBody)
                                    .foregroundStyle(Color.ink)
                                HStack(spacing: Space.xs) {
                                    if let usage {
                                        if usage.usageSource == "estimate" {
                                            Text("估算").font(QLFont.tiny).foregroundStyle(Color.warning)
                                        }
                                        if let cached = usage.cachedTokens as Int?, cached > 0 {
                                            Text("缓存 \(cached)").font(QLFont.tiny).foregroundStyle(Color.inkTertiary)
                                        }
                                        if let latency = usage.latencyMS {
                                            Text(String(format: "%.1fs", Double(latency) / 1000.0))
                                                .font(QLFont.tiny)
                                                .foregroundStyle(Color.inkTertiary)
                                        }
                                        if let cost = usage.costTotal {
                                            Text(UsageCost.format(cost, currency: usage.currency))
                                                .font(QLFont.tiny)
                                                .foregroundStyle(Color.inkTertiary)
                                        }
                                    }
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                } header: {
                    Text("按轮明细")
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Color.canvasParchment)
            .navigationTitle("用量")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    private var costText: String {
        if let cost = viewModel.usageSummary.estimatedCost {
            return UsageCost.format(cost, currency: viewModel.usageSummary.currency) + "（估算）"
        }
        return "未设置单价"
    }
}
