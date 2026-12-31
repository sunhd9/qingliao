import SwiftUI
import UIKit

/// 某个服务商下的模型列表（L1）：搜索、星标、最近使用置顶、手动添加、进入模型配置。
struct ModelsView: View {
    let provider: ProviderRow
    @EnvironmentObject private var container: AppContainer
    @State private var models: [ModelConfigRow] = []
    @State private var query = ""
    @State private var editing: ModelConfigRow?
    @State private var manualModelID = ""

    private var filtered: [ModelConfigRow] {
        let keyword = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !keyword.isEmpty else { return models }
        return models.filter { $0.displayName.lowercased().contains(keyword) || $0.modelID.lowercased().contains(keyword) }
    }

    var body: some View {
        List {
            Section {
                HStack(spacing: Space.xs) {
                    TextField("手动添加模型 ID（如 deepseek-chat）", text: $manualModelID)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("添加") { addManual() }
                        .disabled(manualModelID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            } header: {
                Text("手动添加")
            } footer: {
                Text("/models 拉不到，或列表里没有想要的模型时使用；模型 ID 要与服务商文档一致。")
            }

            Section {
                if filtered.isEmpty {
                    Text(models.isEmpty
                         ? "这个服务商还没有模型。回到上一页点「测试并拉取模型」，或在上面手动添加。"
                         : "没有匹配的模型")
                        .font(QLFont.secondaryBody)
                        .foregroundStyle(Color.inkSecondary)
                }
                ForEach(filtered) { config in
                    Button {
                        editing = config
                    } label: {
                        modelRow(config)
                    }
                    .buttonStyle(.plain)
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) {
                            container.database?.deleteModelConfig(id: config.id)
                            reload()
                        } label: {
                            Label("删除", systemImage: "trash")
                        }
                        Button {
                            container.database?.setModelFavorite(id: config.id, isFavorite: !config.isFavorite)
                            reload()
                        } label: {
                            Label(config.isFavorite ? "取消星标" : "星标", systemImage: config.isFavorite ? "star.slash" : "star")
                        }
                        .tint(Color.accent)
                    }
                }
            } header: {
                Text("模型（\(models.count)）")
            } footer: {
                Text("点模型可配置上下文窗口、最大输出、采样参数与单价；左滑可星标。星标与最近使用的排在前面。")
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.canvasParchment)
        .navigationTitle(provider.name)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "搜索模型")
        .sheet(item: $editing) { config in
            ModelConfigEditSheet(config: config) { reload() }
                .environmentObject(container)
        }
        .onAppear { reload() }
    }

    private func modelRow(_ config: ModelConfigRow) -> some View {
        HStack(spacing: Space.xs) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: Space.xxs) {
                    if config.isFavorite {
                        Image(systemName: "star.fill")
                            .font(QLFont.tiny2)
                            .foregroundStyle(Color.warning)
                    }
                    Text(config.displayName)
                        .font(QLFont.body)
                        .foregroundStyle(Color.ink)
                        .lineLimit(1)
                }
                Text("上下文 \(config.contextWindow) · 输出 \(config.maxOutputTokens)" + (config.lastUsedAt == nil ? "" : " · 最近使用"))
                    .font(QLFont.tiny)
                    .foregroundStyle(Color.inkTertiary)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(QLFont.tiny)
                .foregroundStyle(Color.inkTertiary)
        }
    }

    private func reload() {
        models = container.database?.modelConfigs(providerID: provider.id) ?? []
    }

    private func addManual() {
        let id = manualModelID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty, let db = container.database else { return }
        if models.contains(where: { $0.modelID == id }) {
            manualModelID = ""
            return
        }
        let now = Date()
        let config = ModelConfigRow(
            id: UUID().uuidString,
            providerID: provider.id,
            modelID: id,
            displayName: id,
            contextWindow: 32_768,
            maxOutputTokens: 2_048,
            temperature: nil,
            topP: nil,
            presencePenalty: nil,
            frequencyPenalty: nil,
            seed: nil,
            samplingPreset: SamplingPreset.modelDefault.rawValue,
            estimateRatio: 1.0,
            isFavorite: false,
            lastUsedAt: nil,
            inputPrice: nil,
            outputPrice: nil,
            cachePrice: nil,
            currency: "CNY",
            source: "manual",
            createdAt: now,
            updatedAt: now
        )
        db.saveModelConfig(config)
        manualModelID = ""
        reload()
    }
}

/// 模型配置：上下文/输出、采样档位与参数、单价与币种。
struct ModelConfigEditSheet: View {
    let config: ModelConfigRow
    let onSaved: () -> Void

    @EnvironmentObject private var container: AppContainer
    @Environment(\.dismiss) private var dismiss

    @State private var displayName = ""
    @State private var contextWindow = ""
    @State private var maxOutput = ""
    @State private var samplingPreset: SamplingPreset = .modelDefault
    @State private var temperature = ""
    @State private var topP = ""
    @State private var presence = ""
    @State private var frequency = ""
    @State private var inputPrice = ""
    @State private var outputPrice = ""
    @State private var cachePrice = ""
    @State private var currency = "CNY"
    @State private var errorText: String?
    @State private var didLoad = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("显示名", text: $displayName)
                    TextField("模型 ID（只读）", text: .constant(config.modelID))
                        .foregroundStyle(Color.inkSecondary)
                } header: {
                    Text("模型")
                }

                Section {
                    TextField("上下文窗口（tokens）", text: $contextWindow)
                        .keyboardType(.numberPad)
                    TextField("最大输出（tokens）", text: $maxOutput)
                        .keyboardType(.numberPad)
                } header: {
                    Text("上下文")
                } footer: {
                    Text("上下文窗口决定预算与何时压缩（L5）；不确定时先用 32768。填得比真实值大时，服务端报“上下文超限”可一键减半重试。")
                }

                Section {
                    Picker("采样档位", selection: Binding(
                        get: { samplingPreset },
                        set: { applyPreset($0) }
                    )) {
                        ForEach(SamplingPreset.allCases, id: \.self) { preset in
                            Text(preset.title).tag(preset)
                        }
                    }
                    optionalField("temperature（0–2）", text: $temperature)
                    optionalField("top_p（0–1）", text: $topP)
                    optionalField("presence_penalty（-2–2）", text: $presence)
                    optionalField("frequency_penalty（-2–2）", text: $frequency)
                } header: {
                    Text("采样参数")
                } footer: {
                    Text("留空表示不发送该字段（用服务商默认）。故事卡自带的 generation 建议值优先于这里的值。")
                }

                Section {
                    optionalField("输入单价 / 百万 tokens", text: $inputPrice)
                    optionalField("输出单价 / 百万 tokens", text: $outputPrice)
                    optionalField("缓存命中单价 / 百万 tokens", text: $cachePrice)
                    Picker("币种", selection: $currency) {
                        Text("CNY（¥）").tag("CNY")
                        Text("USD（$）").tag("USD")
                    }
                } header: {
                    Text("费用估算（可选）")
                } footer: {
                    Text("只用于本地估算费用，不联网同步价格；不填则用量页显示“未设置单价”。")
                }

                if let errorText {
                    Section {
                        Text(errorText).foregroundStyle(Color.danger)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.canvasParchment)
            .navigationTitle("模型设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") {
                        if save() { dismiss() }
                    }
                }
            }
            .onAppear { load() }
        }
    }

    private func optionalField(_ title: String, text: Binding<String>) -> some View {
        TextField(title, text: text)
            .keyboardType(.numbersAndPunctuation)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
    }

    private static func text(_ value: Double?) -> String {
        guard let value else { return "" }
        if value == value.rounded() { return String(Int(value)) }
        return String(format: "%g", value)
    }

    private func load() {
        guard !didLoad else { return }
        didLoad = true
        displayName = config.displayName
        contextWindow = String(config.contextWindow)
        maxOutput = String(config.maxOutputTokens)
        samplingPreset = SamplingPreset(rawValue: config.samplingPreset) ?? .modelDefault
        temperature = Self.text(config.temperature)
        topP = Self.text(config.topP)
        presence = Self.text(config.presencePenalty)
        frequency = Self.text(config.frequencyPenalty)
        inputPrice = Self.text(config.inputPrice)
        outputPrice = Self.text(config.outputPrice)
        cachePrice = Self.text(config.cachePrice)
        currency = config.currency ?? "CNY"
    }

    private func applyPreset(_ preset: SamplingPreset) {
        samplingPreset = preset
        guard preset != .custom else { return }
        let values = preset.values
        temperature = Self.text(values.temperature)
        topP = Self.text(values.topP)
        presence = Self.text(values.presencePenalty)
        frequency = Self.text(values.frequencyPenalty)
    }

    private func parseDouble(_ text: String) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return Double(trimmed)
    }

    private func save() -> Bool {
        guard let db = container.database else { return false }
        let name = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            errorText = "显示名不能为空"
            return false
        }
        guard let context = Int(contextWindow.trimmingCharacters(in: .whitespacesAndNewlines)), (2048...2_000_000).contains(context) else {
            errorText = "上下文窗口需为 2048–2000000 的整数"
            return false
        }
        guard let output = Int(maxOutput.trimmingCharacters(in: .whitespacesAndNewlines)), (64...65_536).contains(output) else {
            errorText = "最大输出需为 64–65536 的整数"
            return false
        }
        let temp = parseDouble(temperature)
        if let temp, !(0...2).contains(temp) {
            errorText = "temperature 需在 0–2 之间"
            return false
        }
        let top = parseDouble(topP)
        if let top, !(0...1).contains(top) {
            errorText = "top_p 需在 0–1 之间"
            return false
        }
        let pres = parseDouble(presence)
        if let pres, !(-2...2).contains(pres) {
            errorText = "presence_penalty 需在 -2–2 之间"
            return false
        }
        let freq = parseDouble(frequency)
        if let freq, !(-2...2).contains(freq) {
            errorText = "frequency_penalty 需在 -2–2 之间"
            return false
        }
        let inPrice = parseDouble(inputPrice)
        let outPrice = parseDouble(outputPrice)
        let cache = parseDouble(cachePrice)
        if [inPrice, outPrice, cache].compactMap({ $0 }).contains(where: { $0 < 0 }) {
            errorText = "单价不能为负数"
            return false
        }

        var updated = config
        updated.displayName = name
        updated.contextWindow = context
        updated.maxOutputTokens = output
        updated.temperature = temp
        updated.topP = top
        updated.presencePenalty = pres
        updated.frequencyPenalty = freq
        updated.samplingPreset = samplingPreset.rawValue
        updated.inputPrice = inPrice
        updated.outputPrice = outPrice
        updated.cachePrice = cache
        updated.currency = currency
        updated.updatedAt = Date()
        db.saveModelConfig(updated)
        onSaved()
        return true
    }
}
