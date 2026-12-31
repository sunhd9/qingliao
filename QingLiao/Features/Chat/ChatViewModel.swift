import Foundation
import SwiftUI

/// 一条可展示的错误提示（含可执行动作）。
struct ChatErrorInfo: Identifiable, Equatable {
    let id = UUID()
    var message: String
    var canRetry: Bool = true
    var canHalveContext: Bool = false
}

/// 聊天页状态机：加载、发送、流式、停止、重试、重新生成、继续、草稿、用量。
@MainActor
final class ChatViewModel: ObservableObject {
    enum GenerateMode {
        case normal
        case regenerate
        case continueLast
    }

    let container: AppContainer
    let conversationID: String

    @Published var conversation: ConversationRow?
    @Published var card: StoryCard?
    @Published var messages: [MessageRow] = []
    @Published var streamingText: String = ""
    @Published var streamingReasoning: String = ""
    @Published var isStreaming: Bool = false
    @Published var inputText: String = ""
    @Published var errorInfo: ChatErrorInfo?
    @Published var modelConfig: ModelConfigRow?
    @Published var provider: ProviderRow?
    @Published var usageByMessage: [String: UsageEventRow] = [:]
    @Published var usageSummary: UsageSummary = UsageSummary()
    @Published var nextPrompt: BuiltPrompt?
    @Published var enabledPresets: [Preset] = []
    @Published var toast: String?

    private var streamTask: Task<Void, Never>?
    private var draftTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?
    private var didLoad = false

    init(container: AppContainer = .shared, conversationID: String) {
        self.container = container
        self.conversationID = conversationID
    }

    deinit {
        streamTask?.cancel()
        draftTask?.cancel()
        toastTask?.cancel()
    }

    // MARK: - 加载

    func loadIfNeeded() {
        guard !didLoad else { return }
        didLoad = true
        reloadAll()
    }

    func reloadAll() {
        guard let db = container.database else { return }
        conversation = db.conversation(id: conversationID)
        if let json = conversation?.storySnapshotJSON {
            card = try? JSONDecoder().decode(StoryCard.self, from: Data(json.utf8))
        }
        var loaded = db.messages(conversationID: conversationID)
        // 上次被杀进程时残留的 streaming 标记 → cancelled
        for index in loaded.indices where loaded[index].status == "streaming" {
            loaded[index].status = "cancelled"
            loaded[index].updatedAt = Date()
            db.updateMessage(loaded[index])
        }
        messages = loaded
        inputText = conversation?.draftText ?? ""
        modelConfig = conversation.flatMap { db.modelConfig(id: $0.currentModelID) }
        provider = conversation.flatMap { db.provider(id: $0.currentProviderID) }
        refreshUsage()
        refreshPromptPreview()
    }

    func refreshUsage() {
        guard let db = container.database else { return }
        let events = db.usageEvents(conversationID: conversationID)
        var byMessage: [String: UsageEventRow] = [:]
        for event in events where event.kind == "chat" {
            if let messageID = event.messageID { byMessage[messageID] = event }
        }
        usageByMessage = byMessage
        usageSummary = UsageSummary.from(events)
    }

    func refreshPromptPreview() {
        guard let db = container.database, let card, let conv = conversation else {
            nextPrompt = nil
            return
        }
        let allPresets = db.presets()
        enabledPresets = PresetLibrary.enabledForPrompt(allPresets)
        let built = makeBuiltPrompt(
            card: card,
            conv: conv,
            model: modelConfig,
            speaker: .character(conv.activeSpeakerID),
            history: historyItems(from: messages),
            continueHint: false,
            presets: allPresets
        )
        nextPrompt = built
    }

    // MARK: - 输入与草稿（F1）

    func updateInput(_ text: String) {
        inputText = text
        draftTask?.cancel()
        draftTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            self?.persistDraft()
        }
    }

    func persistDraft() {
        guard let db = container.database, var conv = conversation else { return }
        let current = conv.draftText ?? ""
        guard current != inputText else { return }
        db.updateConversationDraft(id: conv.id, draft: inputText)
        conv.draftText = inputText.isEmpty ? nil : inputText
        conversation = conv
    }

    // MARK: - 动作

    func send() {
        let text = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !isStreaming, !text.isEmpty else { return }
        guard let db = container.database, var conv = conversation, card != nil else { return }

        errorInfo = nil
        inputText = ""
        draftTask?.cancel()
        conv.draftText = nil
        db.updateConversationDraft(id: conv.id, draft: "", at: Date())

        let now = Date()
        let userMessage = MessageRow(
            id: UUID().uuidString,
            conversationID: conv.id,
            seq: conv.nextSeq,
            role: "user",
            speakerID: "user",
            content: text,
            reasoning: nil,
            status: "completed",
            finishReason: nil,
            promptFingerprint: nil,
            presetLibraryVersion: nil,
            bookmarkedAt: nil,
            createdAt: now,
            updatedAt: now
        )
        db.insertMessage(userMessage)
        conv.nextSeq += 1
        conv.updatedAt = now
        conv.lastMessageAt = now
        db.updateConversationAfterMessage(id: conv.id, nextSeq: conv.nextSeq, at: now)
        conversation = conv
        messages.append(userMessage)
        start(.normal)
    }

    func retry() {
        guard !isStreaming else { return }
        errorInfo = nil
        start(.normal)
    }

    func regenerateLast() {
        guard !isStreaming, let last = messages.last, !last.isUser else { return }
        errorInfo = nil
        start(.regenerate)
    }

    func continueLast() {
        guard !isStreaming, let last = messages.last, !last.isUser else { return }
        errorInfo = nil
        start(.continueLast)
    }

    func stop() {
        streamTask?.cancel()
    }

    func clearError() {
        errorInfo = nil
    }

    /// R6：上下文超限时把模型配置的上下文上限减半并重试（用户点击才会发）。
    func halveContextAndRetry() {
        guard let db = container.database, var model = modelConfig else { return }
        model.contextWindow = max(2048, model.contextWindow / 2)
        model.updatedAt = Date()
        db.saveModelConfig(model)
        modelConfig = model
        errorInfo = nil
        showToast("上下文上限已改为 \(model.contextWindow)，正在重试")
        start(.normal)
    }

    func switchModel(_ config: ModelConfigRow) {
        guard let db = container.database, var conv = conversation else { return }
        db.updateConversationModel(id: conv.id, providerID: config.providerID, modelID: config.id)
        db.markModelUsed(id: config.id)
        conv.currentProviderID = config.providerID
        conv.currentModelID = config.id
        conversation = conv
        modelConfig = config
        provider = db.provider(id: config.providerID)
        refreshPromptPreview()
        showToast("已切换到 \(config.displayName)")
    }

    func showToast(_ text: String) {
        toast = text
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Motion.toastDuration))
            guard !Task.isCancelled else { return }
            if self?.toast == text { self?.toast = nil }
        }
    }

    // MARK: - 提示词组装

    private func historyItems(from rows: [MessageRow]) -> [PromptHistoryItem] {
        rows
            .filter { !$0.content.isEmpty }
            .sorted { $0.seq < $1.seq }
            .map { PromptHistoryItem(seq: $0.seq, speaker: $0.isUser ? "user" : $0.speakerID, content: $0.content) }
    }

    private func cast(of conv: ConversationRow) -> [String] {
        if let data = conv.castJSON.data(using: .utf8),
           let ids = try? JSONDecoder().decode([String].self, from: data),
           !ids.isEmpty {
            return ids
        }
        return conv.activeSpeakerID.isEmpty ? [] : [conv.activeSpeakerID]
    }

    private func makeBuiltPrompt(
        card: StoryCard,
        conv: ConversationRow,
        model: ModelConfigRow?,
        speaker: SpeakerRef,
        history: [PromptHistoryItem],
        continueHint: Bool,
        presets: [Preset]
    ) -> BuiltPrompt {
        let request = PromptRequest(
            card: card,
            speaker: speaker,
            cast: cast(of: conv),
            history: history,
            presets: presets,
            userName: conv.userName,
            userIdentity: conv.userIdentity,
            contextWindow: model?.contextWindow ?? 32_768,
            maxOutputTokens: model?.maxOutputTokens ?? 2_048,
            continueHint: continueHint,
            modelID: model?.modelID ?? "",
            samplingSignature: model?.samplingSignature ?? ""
        )
        return PromptBuilder.build(request)
    }

    private func makeErrorInfo(_ error: LLMError) -> ChatErrorInfo {
        ChatErrorInfo(
            message: error.userMessage,
            canRetry: !error.isCancelled,
            canHalveContext: error.isContextOverflow
        )
    }

    // MARK: - 生成

    private func start(_ mode: GenerateMode) {
        guard !isStreaming else { return }
        streamTask = Task { [weak self] in
            await self?.run(mode)
        }
    }

    private func run(_ mode: GenerateMode) async {
        guard let db = container.database, let card, var conv = conversation else { return }
        guard let model = modelConfig, let providerRow = provider else {
            errorInfo = ChatErrorInfo(
                message: "还没有可用的模型。请到「设置 → API 与模型」添加服务商并选择模型。",
                canRetry: false,
                canHalveContext: false
            )
            return
        }

        let speaker: SpeakerRef = .character(conv.activeSpeakerID)
        var historyRows = messages
        var targetMessage: MessageRow?
        var oldVariantID: String?

        switch mode {
        case .normal:
            break
        case .regenerate:
            guard let last = messages.last, !last.isUser else { return }
            targetMessage = last
            historyRows.removeLast()
            let variant = MessageVariantRow(
                id: UUID().uuidString,
                messageID: last.id,
                conversationID: conv.id,
                content: last.content,
                reasoning: last.reasoning,
                finishReason: last.finishReason,
                modelID: model.modelID,
                promptFingerprint: last.promptFingerprint,
                createdAt: Date()
            )
            db.insertVariant(variant)
            oldVariantID = variant.id
        case .continueLast:
            guard let last = messages.last, !last.isUser else { return }
            targetMessage = last
        }

        let built = makeBuiltPrompt(
            card: card,
            conv: conv,
            model: model,
            speaker: speaker,
            history: historyItems(from: historyRows),
            continueHint: mode == .continueLast,
            presets: db.presets()
        )
        nextPrompt = built

        let advice = card.generation
        let request = ChatCompletionRequest(
            baseURL: providerRow.baseURL,
            apiKey: container.apiKey(for: providerRow),
            model: model.modelID,
            messages: built.messages,
            temperature: advice?.temperature ?? model.temperature,
            topP: advice?.topP ?? model.topP,
            maxTokens: advice?.maxTokens ?? model.maxOutputTokens,
            presencePenalty: advice?.presencePenalty ?? model.presencePenalty,
            frequencyPenalty: advice?.frequencyPenalty ?? model.frequencyPenalty,
            streamOptions: providerRow.sendStreamOptions,
            sendTemperature: providerRow.sendTemperature,
            sendTopP: providerRow.sendTopP,
            sendPenalties: providerRow.sendPenalties
        )

        isStreaming = true
        errorInfo = nil
        streamingText = ""
        streamingReasoning = ""
        let startedAt = Date()
        LogRing.shared.append(category: "chat", message: "请求开始 · \(model.modelID) · 约 \(built.budget.estimatedTotal) tok(估算) · 预设 \(built.enabledPresetIDs.count) 条")

        var usage: TokenUsage?
        var finishReason: String?
        var cancelled = false
        var failure: LLMError?

        do {
            for try await event in container.client.streamChat(request) {
                switch event {
                case .delta(let delta):
                    streamingText += delta
                case .reasoning(let reasoning):
                    streamingReasoning += reasoning
                case .usage(let value):
                    usage = value
                case .finished(let reason):
                    finishReason = reason
                }
            }
        } catch let error as LLMError {
            if error.isCancelled { cancelled = true } else { failure = error }
        } catch {
            if error is CancellationError || Task.isCancelled {
                cancelled = true
            } else {
                failure = LLMError.network(error.localizedDescription)
            }
        }

        let elapsedMS = max(0, Int(Date().timeIntervalSince(startedAt) * 1000))
        let finalText = streamingText
        let finalReasoning = streamingReasoning
        isStreaming = false
        streamingText = ""
        streamingReasoning = ""

        // 用量：服务商返回优先，否则本地估算并标 estimate（C2）
        let resolved: TokenUsage
        if let usage {
            resolved = usage
        } else if !finalText.isEmpty || cancelled || failure != nil {
            let promptEstimate = built.budget.estimatedSystem + built.budget.estimatedHistory
            let completionEstimate = TokenEstimator.estimate(finalText)
            resolved = TokenUsage(
                promptTokens: promptEstimate,
                completionTokens: completionEstimate,
                cachedTokens: 0,
                totalTokens: promptEstimate + completionEstimate,
                source: "estimate"
            )
        } else {
            resolved = TokenUsage.zero
        }

        let now = Date()
        let fingerprint = built.fingerprint

        func recordUsage(messageID: String?) {
            guard messageID != nil || !finalText.isEmpty else { return }
            let cost = UsageCost.cost(
                promptTokens: resolved.promptTokens,
                cachedTokens: resolved.cachedTokens,
                completionTokens: resolved.completionTokens,
                inputPrice: model.inputPrice,
                outputPrice: model.outputPrice,
                cachePrice: model.cachePrice
            )
            let event = UsageEventRow(
                id: UUID().uuidString,
                conversationID: conv.id,
                messageID: messageID,
                kind: "chat",
                providerID: providerRow.id,
                modelID: model.modelID,
                promptTokens: resolved.promptTokens,
                completionTokens: resolved.completionTokens,
                cachedTokens: resolved.cachedTokens,
                totalTokens: resolved.total,
                usageSource: resolved.source,
                currency: model.currency ?? "CNY",
                inputPrice: model.inputPrice,
                outputPrice: model.outputPrice,
                cachePrice: model.cachePrice,
                costTotal: cost,
                latencyMS: elapsedMS,
                finishReason: finishReason,
                createdAt: now
            )
            db.insertUsage(event)
        }

        switch mode {
        case .normal:
            if finalText.isEmpty {
                if let failure {
                    errorInfo = makeErrorInfo(failure)
                } else if cancelled {
                    showToast("已停止")
                } else {
                    errorInfo = ChatErrorInfo(message: LLMError.emptyStream.userMessage, canRetry: true, canHalveContext: false)
                }
                break
            }
            let message = MessageRow(
                id: UUID().uuidString,
                conversationID: conv.id,
                seq: conv.nextSeq,
                role: "assistant",
                speakerID: conv.activeSpeakerID,
                content: finalText,
                reasoning: finalReasoning.isEmpty ? nil : finalReasoning,
                status: cancelled || failure != nil ? "cancelled" : "completed",
                finishReason: finishReason,
                promptFingerprint: fingerprint,
                presetLibraryVersion: PresetLibrary.version,
                bookmarkedAt: nil,
                createdAt: now,
                updatedAt: now
            )
            db.insertMessage(message)
            conv.nextSeq += 1
            conv.updatedAt = now
            conv.lastMessageAt = now
            db.updateConversationAfterMessage(id: conv.id, nextSeq: conv.nextSeq, at: now)
            conversation = conv
            messages.append(message)
            recordUsage(messageID: message.id)
            db.markModelUsed(id: model.id, at: now)
            if let failure { errorInfo = makeErrorInfo(failure) }

        case .regenerate:
            guard var target = targetMessage else { break }
            if finalText.isEmpty {
                if let oldVariantID { db.deleteVariant(id: oldVariantID) }
                if let failure {
                    errorInfo = makeErrorInfo(failure)
                } else if cancelled {
                    showToast("已停止")
                }
                break
            }
            target.content = finalText
            target.reasoning = finalReasoning.isEmpty ? nil : finalReasoning
            target.status = cancelled || failure != nil ? "cancelled" : "completed"
            target.finishReason = finishReason
            target.promptFingerprint = fingerprint
            target.presetLibraryVersion = PresetLibrary.version
            target.updatedAt = now
            db.updateMessage(target)
            if let index = messages.firstIndex(where: { $0.id == target.id }) { messages[index] = target }
            recordUsage(messageID: target.id)
            db.markModelUsed(id: model.id, at: now)
            if let failure { errorInfo = makeErrorInfo(failure) }

        case .continueLast:
            guard var target = targetMessage else { break }
            if finalText.isEmpty {
                if let failure {
                    errorInfo = makeErrorInfo(failure)
                } else if cancelled {
                    showToast("已停止")
                }
                break
            }
            target.content += finalText
            if !finalReasoning.isEmpty {
                target.reasoning = (target.reasoning ?? "") + finalReasoning
            }
            target.status = cancelled || failure != nil ? "cancelled" : "completed"
            target.finishReason = finishReason
            target.updatedAt = now
            db.updateMessage(target)
            if let index = messages.firstIndex(where: { $0.id == target.id }) { messages[index] = target }
            recordUsage(messageID: target.id)
            db.markModelUsed(id: model.id, at: now)
            if let failure { errorInfo = makeErrorInfo(failure) }
        }

        LogRing.shared.append(
            category: "chat",
            level: (failure == nil && !cancelled) ? .info : .warning,
            message: "请求结束 · \(finishReason ?? "—") · \(resolved.promptTokens)/\(resolved.completionTokens) tok(\(resolved.source == "provider" ? "实测" : "估算")) · \(elapsedMS)ms"
        )
        refreshUsage()
        refreshPromptPreview()
    }
}
