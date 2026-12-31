import SwiftUI
import UIKit

/// 聊天页（L1：单角色沉浸对话）。布局与交互遵循 docs/DESIGN.md。
struct ChatView: View {
    @StateObject private var viewModel: ChatViewModel
    @EnvironmentObject private var container: AppContainer
    @Environment(\.scenePhase) private var scenePhase

    @State private var showUsage = false
    @State private var showPrompt = false
    @State private var showModelPicker = false
    @State private var headerCollapsed = false
    @State private var inputInsertion: InputInsertion?

    init(conversationID: String) {
        _viewModel = StateObject(wrappedValue: ChatViewModel(conversationID: conversationID))
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.canvasParchment.ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                messageList
                composer
            }

            if let toast = viewModel.toast {
                Text(toast)
                    .font(QLFont.pill)
                    .foregroundStyle(Color.accentOn)
                    .padding(.horizontal, Space.md)
                    .padding(.vertical, Space.xs)
                    .background(Color.ink.opacity(0.88), in: Capsule())
                    .padding(.bottom, 112)
                    .transition(.opacity)
                    .allowsHitTesting(false)
            }
        }
        .animation(.easeOut(duration: Motion.panelInDuration), value: viewModel.toast)
        .navigationTitle(viewModel.card?.title ?? "对话")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Color.canvasParchment, for: .navigationBar)
        .task { viewModel.loadIfNeeded() }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase != .active { viewModel.persistDraft() }
        }
        .sheet(isPresented: $showUsage) { UsageView(viewModel: viewModel) }
        .sheet(isPresented: $showPrompt) { PromptPreviewView(viewModel: viewModel) }
        .sheet(isPresented: $showModelPicker) { ModelPickerSheet(viewModel: viewModel) }
    }

    // MARK: - 当前发言者

    private var activeSpeakerID: String { viewModel.conversation?.activeSpeakerID ?? "" }

    private var activeSpeakerName: String {
        viewModel.card?.character(id: activeSpeakerID)?.name ?? "角色"
    }

    private var activeSpeakerIndex: Int {
        viewModel.card?.characters.firstIndex(where: { $0.id == activeSpeakerID }) ?? 0
    }

    private var voiceColor: Color {
        VoicePalette.color(for: viewModel.card?.character(id: activeSpeakerID), fallbackIndex: activeSpeakerIndex)
    }

    private var castIDs: [String] {
        guard let json = viewModel.conversation?.castJSON,
              let data = json.data(using: .utf8),
              let ids = try? JSONDecoder().decode([String].self, from: data) else { return [] }
        return ids
    }

    private var speakerLine: String {
        if castIDs.count > 1 {
            return "当前发言：\(activeSpeakerName) · 多角色切换在 L4 开放，本轮只由该角色回应"
        }
        return "当前角色：\(activeSpeakerName)"
    }

    // MARK: - 顶栏（可收起）

    private var topBar: some View {
        VStack(alignment: .leading, spacing: Space.xxs) {
            if !headerCollapsed {
                HStack(spacing: Space.xs) {
                    Button {
                        showModelPicker = true
                    } label: {
                        HStack(spacing: Space.xxs) {
                            Image(systemName: "cpu").font(QLFont.tiny)
                            Text(viewModel.modelConfig?.displayName ?? "未选择模型")
                                .font(QLFont.pill)
                                .lineLimit(1)
                            Image(systemName: "chevron.down")
                                .font(.system(size: 9, weight: .semibold))
                        }
                        .foregroundStyle(Color.ink)
                        .padding(.horizontal, Space.sm)
                        .frame(minHeight: 32)
                        .background(Color.surface, in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.hairline, lineWidth: 0.5))
                    }
                    .buttonStyle(PressableButtonStyle())
                    .accessibilityLabel("切换模型")

                    toolChip(title: "用量", systemImage: "chart.bar") { showUsage = true }
                    toolChip(title: "查看发送内容", systemImage: "doc.text.magnifyingglass") { showPrompt = true }
                    Spacer(minLength: 0)
                }

                HStack(spacing: Space.xxs) {
                    Circle().fill(voiceColor).frame(width: 6, height: 6)
                    Text(speakerLine)
                        .font(QLFont.tiny)
                        .foregroundStyle(Color.inkTertiary)
                        .lineLimit(1)
                }
                .padding(.top, 2)
            }
        }
        .padding(.horizontal, Space.md)
        .padding(.top, Space.xxs)
        .padding(.bottom, Space.xs)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.canvasParchment)
        .contentShape(Rectangle())
        .onTapGesture {
            if headerCollapsed {
                withAnimation(.easeOut(duration: Motion.panelInDuration)) { headerCollapsed = false }
            }
        }
    }

    private func toolChip(title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Space.xxs) {
                Image(systemName: systemImage).font(QLFont.tiny)
                Text(title).font(QLFont.pill).lineLimit(1)
            }
            .foregroundStyle(Color.ink)
            .padding(.horizontal, Space.sm)
            .frame(minHeight: 32)
            .background(Color.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.hairline, lineWidth: 0.5))
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(title)
    }

    // MARK: - 消息列表

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Space.md) {
                    if viewModel.messages.isEmpty && !viewModel.isStreaming {
                        Text("还没有消息。说点什么开始这个故事。")
                            .font(QLFont.meta)
                            .foregroundStyle(Color.inkTertiary)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.top, Space.xl)
                    }
                    ForEach(viewModel.messages) { message in
                        messageView(message)
                            .id(message.id)
                            .contextMenu { contextMenu(for: message) }
                    }
                    if viewModel.isStreaming {
                        streamingBubble.id("streaming")
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding(.horizontal, Space.md)
                .padding(.top, Space.xs)
                .padding(.bottom, Space.md)
            }
            .scrollDismissesKeyboard(.interactively)
            .simultaneousGesture(
                DragGesture(minimumDistance: 12).onEnded { value in
                    if value.translation.height < -36 {
                        if !headerCollapsed {
                            withAnimation(.easeOut(duration: Motion.panelInDuration)) { headerCollapsed = true }
                        }
                    } else if value.translation.height > 36 {
                        if headerCollapsed {
                            withAnimation(.easeOut(duration: Motion.panelInDuration)) { headerCollapsed = false }
                        }
                    }
                }
            )
            .overlay(alignment: .bottomTrailing) {
                if headerCollapsed {
                    Button {
                        withAnimation(.easeOut(duration: Motion.panelInDuration)) { headerCollapsed = false }
                        proxy.scrollTo("bottom", anchor: .bottom)
                    } label: {
                        HStack(spacing: Space.xxs) {
                            Image(systemName: "arrow.down").font(QLFont.tiny)
                            Text("回到最新").font(QLFont.pill)
                        }
                        .foregroundStyle(Color.ink)
                        .padding(.horizontal, Space.sm)
                        .frame(minHeight: 36)
                        .background(Color.surface, in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.hairline, lineWidth: 0.5))
                    }
                    .buttonStyle(PressableButtonStyle())
                    .padding(.trailing, Space.md)
                    .padding(.bottom, Space.sm)
                }
            }
            .onChange(of: viewModel.messages.count) { _, _ in
                if !headerCollapsed {
                    DispatchQueue.main.async {
                        proxy.scrollTo("bottom", anchor: .bottom)
                    }
                }
            }
            .onChange(of: viewModel.streamingText) { _, _ in
                if !headerCollapsed {
                    proxy.scrollTo("streaming", anchor: .bottom)
                }
            }
        }
    }

    @ViewBuilder
    private func messageView(_ message: MessageRow) -> some View {
        if message.isUser {
            UserMessageView(text: message.content)
        } else if message.isNarrator {
            NarrationMessageView(text: message.content, interrupted: message.status == "cancelled")
        } else {
            let character = viewModel.card?.character(id: message.speakerID)
            let index = viewModel.card?.characters.firstIndex(where: { $0.id == message.speakerID }) ?? 0
            CharacterMessageView(
                speakerName: character?.name ?? "角色",
                voice: VoicePalette.color(for: character, fallbackIndex: index),
                text: message.content,
                interrupted: message.status == "cancelled",
                footer: footerText(for: message)
            )
        }
    }

    private func footerText(for message: MessageRow) -> String? {
        guard let usage = viewModel.usageByMessage[message.id] else { return nil }
        var parts: [String] = ["\(usage.promptTokens) 入 / \(usage.completionTokens) 出 tok"]
        if usage.usageSource == "estimate" { parts.append("估算") }
        if let latency = usage.latencyMS {
            parts.append(String(format: "%.1fs", Double(latency) / 1000.0))
        }
        if let cost = usage.costTotal {
            parts.append(UsageCost.format(cost, currency: usage.currency))
        }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder
    private var streamingBubble: some View {
        VStack(alignment: .leading, spacing: Space.xxs) {
            HStack(spacing: Space.xxs) {
                Circle().fill(voiceColor).frame(width: 6, height: 6)
                Text(activeSpeakerName).font(QLFont.speaker).foregroundStyle(voiceColor)
                Text("正在输入…").font(QLFont.tiny2).foregroundStyle(Color.inkTertiary)
            }
            if !viewModel.streamingText.isEmpty {
                VoiceColoredText(text: viewModel.streamingText, voice: voiceColor)
            }
            if !viewModel.streamingReasoning.isEmpty {
                Text("思考中（不进入历史）")
                    .font(QLFont.tiny2)
                    .foregroundStyle(Color.inkTertiary)
                Text(viewModel.streamingReasoning)
                    .font(QLFont.tiny)
                    .foregroundStyle(Color.inkSecondary)
                    .lineLimit(4)
            }
        }
        .id("streaming")
    }

    @ViewBuilder
    private func contextMenu(for message: MessageRow) -> some View {
        Button {
            UIPasteboard.general.string = message.content
            viewModel.showToast("已复制")
        } label: {
            Label("复制", systemImage: "doc.on.doc")
        }
        if !message.isUser, message.id == viewModel.messages.last?.id, !viewModel.isStreaming {
            Button {
                viewModel.regenerateLast()
            } label: {
                Label("重新生成", systemImage: "arrow.clockwise")
            }
            Button {
                viewModel.continueLast()
            } label: {
                Label("继续", systemImage: "text.append")
            }
        }
    }

    // MARK: - 输入区

    private var composer: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Color.hairline).frame(height: 0.5)
            if let errorInfo = viewModel.errorInfo {
                errorBar(errorInfo)
            }
            QuickSymbolBar(
                canContinue: canContinue,
                onInsert: { symbol in inputInsertion = InputInsertion(text: symbol) },
                onContinue: { viewModel.continueLast() }
            )
            HStack(alignment: .bottom, spacing: Space.xs) {
                ZStack(alignment: .topLeading) {
                    if viewModel.inputText.isEmpty {
                        Text("说点什么…")
                            .font(QLFont.body)
                            .foregroundStyle(Color.inkTertiary)
                            .padding(.top, 8)
                            .padding(.leading, 9)
                            .allowsHitTesting(false)
                    }
                    ChatInputTextView(
                        text: $viewModel.inputText,
                        insertion: $inputInsertion,
                        onTextChange: { viewModel.updateInput($0) }
                    )
                    .frame(minHeight: 38, maxHeight: 128)
                }
                .padding(.horizontal, Space.xs)
                .padding(.vertical, 2)
                .background(Color.surface, in: RoundedRectangle(cornerRadius: Radius.panel, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: Radius.panel, style: .continuous)
                        .strokeBorder(Color.hairline, lineWidth: 0.5)
                )

                Button {
                    if viewModel.isStreaming {
                        viewModel.stop()
                    } else {
                        viewModel.send()
                    }
                } label: {
                    Image(systemName: viewModel.isStreaming ? "stop.fill" : "arrow.up")
                        .font(.body.weight(.bold))
                        .foregroundStyle(Color.accentOn)
                        .frame(width: 38, height: 38)
                        .background((viewModel.isStreaming || canSend) ? Color.accentFill : Color.hairline, in: Circle())
                }
                .buttonStyle(PressableButtonStyle())
                .disabled(!viewModel.isStreaming && !canSend)
                .accessibilityLabel(viewModel.isStreaming ? "停止生成" : "发送")
            }
            .padding(.horizontal, Space.sm)
            .padding(.vertical, Space.xs)
        }
        .background(Color.panel.ignoresSafeArea(edges: .bottom))
    }

    private var canSend: Bool {
        !viewModel.inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var canContinue: Bool {
        guard !viewModel.isStreaming, let last = viewModel.messages.last else { return false }
        return !last.isUser
    }

    private func errorBar(_ info: ChatErrorInfo) -> some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            HStack(alignment: .top, spacing: Space.xs) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(QLFont.tiny)
                    .foregroundStyle(Color.warning)
                Text(info.message)
                    .font(QLFont.meta)
                    .foregroundStyle(Color.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button {
                    viewModel.clearError()
                } label: {
                    Image(systemName: "xmark")
                        .font(QLFont.tiny)
                        .foregroundStyle(Color.inkSecondary)
                        .frame(width: 28, height: 28)
                }
                .accessibilityLabel("关闭错误提示")
            }
            HStack(spacing: Space.xs) {
                if info.canRetry {
                    smallButton("重试") { viewModel.retry() }
                }
                if info.canHalveContext {
                    smallButton("上下文上限减半并重试") { viewModel.halveContextAndRetry() }
                }
                if !info.canRetry {
                    smallButton("选择模型") { showModelPicker = true }
                }
            }
        }
        .padding(.horizontal, Space.md)
        .padding(.vertical, Space.xs)
        .background(Color.surface)
        .overlay(Rectangle().fill(Color.hairline).frame(height: 0.5), alignment: .bottom)
    }

    private func smallButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(QLFont.pill)
                .foregroundStyle(Color.accent)
                .padding(.horizontal, Space.sm)
                .frame(minHeight: 32)
                .background(Color.accentSoft, in: Capsule())
        }
        .buttonStyle(PressableButtonStyle())
    }
}

/// 切换本次会话使用的模型（L1 仅「切换」，默认最近使用的）。
struct ModelPickerSheet: View {
    @ObservedObject var viewModel: ChatViewModel
    @EnvironmentObject private var container: AppContainer
    @Environment(\.dismiss) private var dismiss
    @State private var models: [ModelConfigRow] = []

    var body: some View {
        NavigationStack {
            List {
                if models.isEmpty {
                    Text("还没有模型。请到「设置 → API 与模型」添加服务商并拉取模型。")
                        .font(QLFont.secondaryBody)
                        .foregroundStyle(Color.inkSecondary)
                } else {
                    Section {
                        ForEach(models) { config in
                            Button {
                                viewModel.switchModel(config)
                                dismiss()
                            } label: {
                                HStack(spacing: Space.xs) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(config.displayName)
                                            .font(QLFont.body)
                                            .foregroundStyle(Color.ink)
                                            .lineLimit(1)
                                        Text("上下文 \(config.contextWindow) · 输出 \(config.maxOutputTokens)")
                                            .font(QLFont.tiny)
                                            .foregroundStyle(Color.inkTertiary)
                                    }
                                    Spacer(minLength: 0)
                                    if viewModel.modelConfig?.id == config.id {
                                        Image(systemName: "checkmark")
                                            .font(QLFont.tiny)
                                            .foregroundStyle(Color.accent)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    } footer: {
                        Text("切换后下一轮生效；已经生成的回复不会改变。")
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Color.canvasParchment)
            .navigationTitle("切换模型")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
            .onAppear {
                models = container.database?.modelConfigs() ?? []
            }
        }
    }
}
