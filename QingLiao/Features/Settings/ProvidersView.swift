import SwiftUI

/// API 服务商列表（L1）：新增/编辑/删除、Key 状态、批量重填（R2）、进入模型列表。
struct ProvidersView: View {
    @EnvironmentObject private var container: AppContainer
    @State private var providers: [ProviderRow] = []
    @State private var editing: ProviderRow?
    @State private var showRefill = false

    private var unreadable: [ProviderRow] {
        providers.filter { container.keyState(for: $0) == .unreadable }
    }

    var body: some View {
        List {
            if providers.isEmpty {
                Section {
                    Text("还没有 API 服务商。点右上角 + 添加一个 OpenAI-compatible 地址（例如 https://api.deepseek.com/v1）。")
                        .font(QLFont.secondaryBody)
                        .foregroundStyle(Color.inkSecondary)
                }
            }

            if !unreadable.isEmpty {
                Section {
                    HStack(alignment: .top, spacing: Space.xs) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(QLFont.tiny)
                            .foregroundStyle(Color.warning)
                        VStack(alignment: .leading, spacing: Space.xxs) {
                            Text("有 \(unreadable.count) 个服务商的 Key 读不出来（常见于重新签名或换证书）。")
                                .font(QLFont.meta)
                                .foregroundStyle(Color.ink)
                            Button("批量重填 Key") { showRefill = true }
                                .font(QLFont.pill)
                                .foregroundStyle(Color.accent)
                        }
                    }
                }
            }

            Section {
                ForEach(providers) { provider in
                    NavigationLink {
                        ModelsView(provider: provider)
                    } label: {
                        providerRow(provider)
                    }
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) {
                            delete(provider)
                        } label: {
                            Label("删除", systemImage: "trash")
                        }
                        Button {
                            editing = provider
                        } label: {
                            Label("编辑", systemImage: "pencil")
                        }
                        .tint(Color.accent)
                    }
                }
            } header: {
                Text("服务商")
            } footer: {
                Text("Base URL 按你填写的原样使用（只去掉末尾 /），请填到版本路径，例如 https://api.deepseek.com/v1。API Key 只存在系统 Keychain。")
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.canvasParchment)
        .navigationTitle("API 与模型")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    editing = newProvider()
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("添加服务商")
            }
        }
        .sheet(item: $editing) { provider in
            ProviderEditSheet(provider: provider) { reload() }
                .environmentObject(container)
        }
        .sheet(isPresented: $showRefill) {
            RefillKeysSheet(providers: unreadable) { reload() }
                .environmentObject(container)
        }
        .onAppear { reload() }
    }

    private func providerRow(_ provider: ProviderRow) -> some View {
        let keyState = container.keyState(for: provider)
        let modelCount = container.database?.modelConfigs(providerID: provider.id).count ?? 0
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: Space.xs) {
                Text(provider.name.isEmpty ? "未命名服务商" : provider.name)
                    .font(QLFont.body)
                    .foregroundStyle(Color.ink)
                if keyState == .unreadable {
                    Text("Key 需重新填写").font(QLFont.tiny2).foregroundStyle(Color.warning)
                } else if keyState == .missing {
                    Text("未填 Key").font(QLFont.tiny2).foregroundStyle(Color.inkTertiary)
                }
            }
            Text(provider.baseURL)
                .font(QLFont.monoMeta)
                .foregroundStyle(Color.inkSecondary)
                .lineLimit(1)
                .truncationMode(.middle)
            Text("\(modelCount) 个模型")
                .font(QLFont.tiny)
                .foregroundStyle(Color.inkTertiary)
        }
        .padding(.vertical, 2)
    }

    private func newProvider() -> ProviderRow {
        let now = Date()
        return ProviderRow(
            id: UUID().uuidString,
            name: "",
            baseURL: "",
            keychainAccount: nil,
            sendStreamOptions: true,
            sendTemperature: true,
            sendTopP: true,
            sendPenalties: true,
            createdAt: now,
            updatedAt: now
        )
    }

    private func reload() {
        providers = container.database?.providers() ?? []
    }

    private func delete(_ provider: ProviderRow) {
        guard let db = container.database else { return }
        db.deleteProvider(id: provider.id)
        try? container.keychain.delete(account: provider.id)
        LogRing.shared.append(category: "db", message: "删除服务商 \(provider.name)")
        reload()
    }
}

/// 新增/编辑服务商：名称、Base URL、API Key、兼容开关、测试并拉取模型。
struct ProviderEditSheet: View {
    let provider: ProviderRow
    let onSaved: () -> Void

    @EnvironmentObject private var container: AppContainer
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var baseURL = ""
    @State private var apiKey = ""
    @State private var keyState: AppContainer.KeyState = .missing
    @State private var sendStreamOptions = true
    @State private var sendTemperature = true
    @State private var sendTopP = true
    @State private var sendPenalties = true
    @State private var statusText: String?
    @State private var statusIsError = false
    @State private var busy = false
    @State private var didLoad = false

    private var isNew: Bool { container.database?.provider(id: provider.id) == nil }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("显示名（例如 DeepSeek）", text: $name)
                    TextField("Base URL", text: $baseURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                } header: {
                    Text("服务商")
                } footer: {
                    Text("Base URL 填到版本路径，例如 https://api.deepseek.com/v1 ；本地 Ollama 可写 http://192.168.x.x:11434/v1 。不要填 /chat/completions。")
                }

                Section {
                    SecureField(keyPlaceholder, text: $apiKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("API Key")
                } footer: {
                    if keyState == .unreadable {
                        Text("之前保存的 Key 读不出来（可能因为重新签名）。请重新填写。")
                            .foregroundStyle(Color.warning)
                    } else if keyState == .ok {
                        Text("已保存 Key（留空则保持不变）。Key 只存在系统 Keychain，不写入数据库与备份。")
                    } else {
                        Text("本地服务（如 Ollama）可以留空。Key 只存在系统 Keychain。")
                    }
                }

                Section {
                    Toggle("发送 stream_options", isOn: $sendStreamOptions)
                    Toggle("发送 temperature", isOn: $sendTemperature)
                    Toggle("发送 top_p", isOn: $sendTopP)
                    Toggle("发送 presence / frequency penalty", isOn: $sendPenalties)
                } header: {
                    Text("兼容开关")
                } footer: {
                    Text("服务商因某个参数返回 400 时，关掉对应开关即可不再发送该字段。")
                }

                Section {
                    Button {
                        saveAndFetch()
                    } label: {
                        HStack(spacing: Space.xs) {
                            if busy { ProgressView() }
                            Text(busy ? "正在拉取模型…" : "测试并拉取模型")
                        }
                        .font(QLFont.body)
                    }
                    .disabled(busy)
                } footer: {
                    if let statusText {
                        Text(statusText).foregroundStyle(statusIsError ? Color.danger : Color.success)
                    } else {
                        Text("会先保存当前填写内容，再请求 /models；成功后新模型会出现在「模型」列表里。")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.canvasParchment)
            .navigationTitle(isNew ? "添加服务商" : "编辑服务商")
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

    private var keyPlaceholder: String {
        switch keyState {
        case .ok: return "已保存（留空不修改）"
        case .unreadable: return "重新填写 API Key"
        case .missing: return "sk-…（本地服务可留空）"
        }
    }

    private func load() {
        guard !didLoad else { return }
        didLoad = true
        name = provider.name
        baseURL = provider.baseURL
        sendStreamOptions = provider.sendStreamOptions
        sendTemperature = provider.sendTemperature
        sendTopP = provider.sendTopP
        sendPenalties = provider.sendPenalties
        keyState = container.keyState(for: provider)
    }

    @discardableResult
    private func save() -> Bool {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedURL = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            statusText = "请填写显示名"
            statusIsError = true
            return false
        }
        guard OpenAICompatibleClient.normalizeBaseURL(trimmedURL) != nil else {
            statusText = LLMError.invalidURL.userMessage
            statusIsError = true
            return false
        }
        guard let db = container.database else { return false }

        var updated = provider
        updated.name = trimmedName
        updated.baseURL = trimmedURL
        updated.sendStreamOptions = sendStreamOptions
        updated.sendTemperature = sendTemperature
        updated.sendTopP = sendTopP
        updated.sendPenalties = sendPenalties
        updated.updatedAt = Date()
        db.saveProvider(updated)

        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedKey.isEmpty {
            do {
                try container.saveAPIKey(trimmedKey, for: provider.id)
                apiKey = ""
                keyState = .ok
            } catch {
                statusText = "API Key 保存失败：\(error.localizedDescription)"
                statusIsError = true
                onSaved()
                return false
            }
        }
        keyState = container.keyState(for: updated)
        onSaved()
        return true
    }

    private func saveAndFetch() {
        guard save() else { return }
        guard let db = container.database, let saved = db.provider(id: provider.id) else { return }
        busy = true
        statusText = nil
        Task { @MainActor in
            do {
                let models = try await container.client.fetchModels(baseURL: saved.baseURL, apiKey: container.apiKey(for: saved))
                let existing = Set(db.modelConfigs(providerID: saved.id).map { $0.modelID })
                var added = 0
                for model in models where !existing.contains(model.id) {
                    let now = Date()
                    let config = ModelConfigRow(
                        id: UUID().uuidString,
                        providerID: saved.id,
                        modelID: model.id,
                        displayName: model.displayName,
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
                        source: "remote",
                        createdAt: now,
                        updatedAt: now
                    )
                    db.saveModelConfig(config)
                    added += 1
                }
                busy = false
                statusIsError = false
                statusText = models.isEmpty
                    ? "连接成功，但 /models 返回了空列表。可以回到列表手动添加模型 ID。"
                    : "成功拉取 \(models.count) 个模型（新增 \(added) 个）。返回上一页进入模型列表选择要用的模型。"
                LogRing.shared.append(category: "http", message: "拉取模型成功 · \(models.count) 个")
                onSaved()
            } catch let error as LLMError {
                busy = false
                statusIsError = true
                statusText = error.userMessage
                LogRing.shared.append(category: "http", level: .warning, message: "拉取模型失败 · \(error)")
            } catch {
                busy = false
                statusIsError = true
                statusText = "拉取模型失败：\(error.localizedDescription)"
            }
        }
    }
}

/// R2：批量重填读不出来的 Key。
struct RefillKeysSheet: View {
    let providers: [ProviderRow]
    let onDone: () -> Void

    @EnvironmentObject private var container: AppContainer
    @Environment(\.dismiss) private var dismiss
    @State private var keys: [String: String] = [:]
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(providers) { provider in
                        VStack(alignment: .leading, spacing: Space.xxs) {
                            Text(provider.name).font(QLFont.body).foregroundStyle(Color.ink)
                            SecureField("新的 API Key", text: Binding(
                                get: { keys[provider.id] ?? "" },
                                set: { keys[provider.id] = $0 }
                            ))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        }
                    }
                } header: {
                    Text("重新填写 Key")
                } footer: {
                    Text("留空的服务商保持不变。Key 只保存到系统 Keychain。")
                }
                if let errorText {
                    Section { Text(errorText).foregroundStyle(Color.danger) }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.canvasParchment)
            .navigationTitle("批量重填 Key")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") { saveAll() }
                }
            }
        }
    }

    private func saveAll() {
        var failed = 0
        for provider in providers {
            let value = (keys[provider.id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty else { continue }
            do {
                try container.saveAPIKey(value, for: provider.id)
            } catch {
                failed += 1
            }
        }
        if failed > 0 {
            errorText = "有 \(failed) 个 Key 保存失败，请重试。"
        } else {
            onDone()
            dismiss()
        }
    }
}
