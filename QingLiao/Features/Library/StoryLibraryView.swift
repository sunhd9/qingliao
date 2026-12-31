import SwiftUI

/// 首页（L1）：故事库。展示内置故事卡；点击进入详情并开始对话。
struct StoryLibraryView: View {
    @EnvironmentObject private var container: AppContainer
    @State private var rows: [StoryCardRow] = []
    @State private var cards: [String: StoryCard] = [:]
    @State private var conversationCounts: [String: Int] = [:]

    var body: some View {
        List {
            if rows.isEmpty {
                Section {
                    Text(container.database == nil ? "数据库未能打开。请到 设置 → 诊断 查看详情。" : "还没有故事卡。")
                        .font(QLFont.secondaryBody)
                        .foregroundStyle(Color.inkSecondary)
                }
            }
            ForEach(rows) { row in
                if let card = cards[row.id] {
                    NavigationLink {
                        StoryDetailView(cardRow: row, card: card)
                    } label: {
                        storyRow(card: card, conversationCount: conversationCounts[row.id] ?? 0)
                    }
                    .listRowBackground(Color.panel)
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.canvasParchment)
        .navigationTitle("轻聊")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    SettingsView(appInfo: container.appInfo)
                } label: {
                    Image(systemName: "gearshape")
                }
                .accessibilityLabel("设置")
            }
        }
        .onAppear { reload() }
    }

    private func storyRow(card: StoryCard, conversationCount: Int) -> some View {
        HStack(alignment: .top, spacing: Space.sm) {
            RoundedRectangle(cornerRadius: Radius.thumb, style: .continuous)
                .fill(tintColor(card.cover.tint).opacity(0.16))
                .frame(width: 44, height: 44)
                .overlay(
                    Image(systemName: card.cover.symbol)
                        .font(.title3)
                        .foregroundStyle(tintColor(card.cover.tint))
                )
            VStack(alignment: .leading, spacing: Space.xxs) {
                Text(card.title)
                    .font(QLFont.cardTitle)
                    .foregroundStyle(Color.ink)
                if !card.subtitle.isEmpty {
                    Text(card.subtitle)
                        .font(QLFont.meta)
                        .foregroundStyle(Color.inkSecondary)
                        .lineLimit(2)
                }
                HStack(spacing: Space.xs) {
                    Text("\(card.characters.count) 个角色 · \(card.openings.count) 套开场")
                        .font(QLFont.tiny)
                        .foregroundStyle(Color.inkTertiary)
                    if conversationCount > 0 {
                        Text("· \(conversationCount) 个对话")
                            .font(QLFont.tiny)
                            .foregroundStyle(Color.inkTertiary)
                    }
                }
                if !card.tags.isEmpty {
                    Text(card.tags.map { "#\($0)" }.joined(separator: "  "))
                        .font(QLFont.tiny)
                        .foregroundStyle(Color.inkTertiary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, Space.xxs)
    }

    private func tintColor(_ hex: String?) -> Color {
        if let hex, let color = Color(hex: hex) { return color }
        return Color.accent
    }

    private func reload() {
        guard let db = container.database else { return }
        rows = db.storyCards()
        var map: [String: StoryCard] = [:]
        for row in rows {
            if let card = try? JSONDecoder().decode(StoryCard.self, from: Data(row.parsedJSON.utf8)) {
                map[row.id] = card
            }
        }
        cards = map
        var counts: [String: Int] = [:]
        for conversation in db.conversations() {
            if let storyID = conversation.storyCardID {
                counts[storyID, default: 0] += 1
            }
        }
        conversationCounts = counts
    }
}

/// 故事详情（L1：内置卡只读；开始新对话 / 继续已有对话）。
struct StoryDetailView: View {
    let cardRow: StoryCardRow
    let card: StoryCard
    @EnvironmentObject private var container: AppContainer
    @State private var conversations: [ConversationRow] = []
    @State private var showNewConversation = false
    @State private var route: ConversationRoute?

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text(card.title)
                        .font(QLFont.sectionTitle)
                        .foregroundStyle(Color.ink)
                    if !card.subtitle.isEmpty {
                        Text(card.subtitle)
                            .font(QLFont.secondaryBody)
                            .foregroundStyle(Color.inkSecondary)
                    }
                    if !card.summary.isEmpty {
                        Text(card.summary)
                            .font(QLFont.secondaryBody)
                            .foregroundStyle(Color.ink)
                    }
                    if !card.author.isEmpty || !card.tags.isEmpty {
                        Text([card.author.isEmpty ? nil : "作者：\(card.author)", card.tags.map { "#\($0)" }.joined(separator: " ")].compactMap { $0 }.joined(separator: " · "))
                            .font(QLFont.tiny)
                            .foregroundStyle(Color.inkTertiary)
                    }
                }
                .padding(.vertical, Space.xxs)
            }

            Section {
                PrimaryButton(title: "开始新对话", systemImage: "bubble.left.and.bubble.right.fill") {
                    showNewConversation = true
                }
                .listRowInsets(EdgeInsets(top: Space.xs, leading: 0, bottom: Space.xs, trailing: 0))
                .listRowBackground(Color.clear)
            } footer: {
                Text("可选开场、修改你的称呼与身份、选择本次使用的模型。")
            }

            if !conversations.isEmpty {
                Section {
                    ForEach(conversations) { conversation in
                        Button {
                            route = ConversationRoute(id: conversation.id)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(conversation.title)
                                        .font(QLFont.body)
                                        .foregroundStyle(Color.ink)
                                        .lineLimit(1)
                                    Text(subtitle(for: conversation))
                                        .font(QLFont.tiny)
                                        .foregroundStyle(Color.inkTertiary)
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right")
                                    .font(QLFont.tiny)
                                    .foregroundStyle(Color.inkTertiary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                } header: {
                    Text("已有对话")
                }
            }

            Section {
                ForEach(card.characters) { character in
                    HStack(alignment: .top, spacing: Space.xs) {
                        let index = card.characters.firstIndex(where: { $0.id == character.id }) ?? 0
                        Circle()
                            .fill(VoicePalette.color(for: character, fallbackIndex: index))
                            .frame(width: 8, height: 8)
                            .padding(.top, 5)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(character.name)
                                .font(QLFont.body)
                                .foregroundStyle(Color.ink)
                            Text(character.role)
                                .font(QLFont.tiny)
                                .foregroundStyle(Color.inkSecondary)
                            if !character.secret.isEmpty {
                                Text("有秘密（只在本人发言时注入提示词）")
                                    .font(QLFont.tiny2)
                                    .foregroundStyle(Color.inkTertiary)
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
            } header: {
                Text("角色（\(card.characters.count)）")
            }

            if !card.worldbook.isEmpty {
                Section {
                    ForEach(card.worldbook) { entry in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: Space.xs) {
                                Text(entry.title.isEmpty ? entry.id : entry.title)
                                    .font(QLFont.body)
                                    .foregroundStyle(Color.ink)
                                if entry.constant {
                                    Text("常驻").font(QLFont.tiny2).foregroundStyle(Color.inkTertiary)
                                }
                                if !entry.visibleTo.isEmpty {
                                    Text("仅 \(entry.visibleTo.compactMap { card.character(id: $0)?.name ?? $0 }.joined(separator: "、")) 可见")
                                        .font(QLFont.tiny2)
                                        .foregroundStyle(Color.inkTertiary)
                                }
                            }
                            if !entry.keys.isEmpty {
                                Text("触发词：" + entry.keys.joined(separator: "、"))
                                    .font(QLFont.tiny)
                                    .foregroundStyle(Color.inkTertiary)
                                    .lineLimit(2)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                } header: {
                    Text("世界书（\(card.worldbook.count) 条）")
                } footer: {
                    Text("输入触发词时，对应条目才会进入提示词；带“仅…可见”的条目只对指定角色生效。")
                }
            }

            Section {
                ForEach(card.openings) { opening in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(opening.title.isEmpty ? opening.id : opening.title)
                            .font(QLFont.body)
                            .foregroundStyle(Color.ink)
                        Text("\(opening.scene.time) · \(opening.scene.location) · \(opening.messages.count) 条开场消息")
                            .font(QLFont.tiny)
                            .foregroundStyle(Color.inkTertiary)
                    }
                    .padding(.vertical, 2)
                }
            } header: {
                Text("开场（\(card.openings.count)）")
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.canvasParchment)
        .navigationTitle(card.title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { reloadConversations() }
        .sheet(isPresented: $showNewConversation) {
            NewConversationSheet(card: card) { conversationID in
                route = ConversationRoute(id: conversationID)
            }
            .environmentObject(container)
        }
        .navigationDestination(item: $route) { value in
            ChatView(conversationID: value.id)
        }
    }

    private func subtitle(for conversation: ConversationRow) -> String {
        let count = container.database?.messages(conversationID: conversation.id).count ?? 0
        let date = conversation.lastMessageAt ?? conversation.updatedAt
        return "\(count) 条消息 · \(Self.dateFormatter.string(from: date))"
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M 月 d 日 HH:mm"
        return formatter
    }()

    private func reloadConversations() {
        conversations = container.database?.conversations(storyCardID: card.id) ?? []
    }
}

struct ConversationRoute: Identifiable, Hashable {
    let id: String
}

/// 新建会话（F5 基础版，L1）：选开场、称呼/身份、模型 → 冻结故事卡快照并写入开场消息。
struct NewConversationSheet: View {
    let card: StoryCard
    let onCreated: (String) -> Void

    @EnvironmentObject private var container: AppContainer
    @Environment(\.dismiss) private var dismiss

    @State private var openingID: String = ""
    @State private var userName: String = ""
    @State private var userIdentity: String = ""
    @State private var models: [ModelConfigRow] = []
    @State private var selectedModelID: String = ""
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if card.openings.count <= 1 {
                        Text(card.openings.first.map { $0.title.isEmpty ? "默认开场" : $0.title } ?? "默认开场")
                            .foregroundStyle(Color.ink)
                    } else {
                        Picker("选择开场", selection: $openingID) {
                            ForEach(card.openings) { opening in
                                Text(opening.title.isEmpty ? opening.id : opening.title).tag(opening.id)
                            }
                        }
                    }
                } header: {
                    Text("开场")
                }

                Section {
                    TextField("你的称呼", text: $userName)
                    TextField("你的身份（可留空）", text: $userIdentity, axis: .vertical)
                        .lineLimit(2...4)
                } header: {
                    Text("你在这个故事里的角色")
                } footer: {
                    Text("角色会用这个名字称呼你；身份只是背景，AI 不会替你行动或说话。可留空使用卡片默认。")
                }

                Section {
                    if models.isEmpty {
                        Text("还没有模型。请先到「设置 → API 与模型」添加服务商并拉取模型。")
                            .font(QLFont.secondaryBody)
                            .foregroundStyle(Color.warning)
                    } else {
                        Picker("本次模型", selection: $selectedModelID) {
                            ForEach(models) { model in
                                Text(model.displayName).tag(model.id)
                            }
                        }
                    }
                } header: {
                    Text("模型")
                }

                if let errorText {
                    Section {
                        Text(errorText)
                            .font(QLFont.secondaryBody)
                            .foregroundStyle(Color.danger)
                    }
                }

                Section {
                    PrimaryButton(title: "开始") { createConversation() }
                        .disabled(models.isEmpty)
                        .listRowInsets(EdgeInsets(top: Space.xs, leading: 0, bottom: Space.xs, trailing: 0))
                        .listRowBackground(Color.clear)
                } footer: {
                    Text("开始时会冻结这张故事卡的内容；之后替换卡片不会影响这次对话。")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.canvasParchment)
            .navigationTitle("开始新对话")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                }
            }
            .onAppear { setup() }
        }
    }

    private func setup() {
        if openingID.isEmpty {
            openingID = card.openings.first?.id ?? ""
        }
        if userName.isEmpty && userIdentity.isEmpty {
            userName = card.userPersona.name
            userIdentity = card.userPersona.identity
        }
        if models.isEmpty {
            models = container.database?.modelConfigs() ?? []
            if selectedModelID.isEmpty || !models.contains(where: { $0.id == selectedModelID }) {
                selectedModelID = models.first?.id ?? ""
            }
        }
    }

    private func createConversation() {
        guard let db = container.database else {
            errorText = "数据库未就绪"
            return
        }
        guard let opening = card.openings.first(where: { $0.id == openingID }) ?? card.openings.first else {
            errorText = "故事卡没有可用开场"
            return
        }
        guard let model = models.first(where: { $0.id == selectedModelID }) else {
            errorText = "请选择一个模型"
            return
        }
        guard let snapshotData = try? JSONEncoder().encode(card),
              let snapshotJSON = String(data: snapshotData, encoding: .utf8) else {
            errorText = "故事卡快照生成失败"
            return
        }

        let conversationID = UUID().uuidString
        let now = Date()
        var seq = 1
        var openingMessages: [MessageRow] = []
        for openingMessage in opening.messages {
            openingMessages.append(MessageRow(
                id: UUID().uuidString,
                conversationID: conversationID,
                seq: seq,
                role: "assistant",
                speakerID: openingMessage.speaker,
                content: openingMessage.content,
                reasoning: nil,
                status: "completed",
                finishReason: nil,
                promptFingerprint: nil,
                presetLibraryVersion: nil,
                bookmarkedAt: nil,
                createdAt: now,
                updatedAt: now
            ))
            seq += 1
        }

        let activeSpeaker = card.initialSpeaker(for: opening)
        let title = opening.title.isEmpty ? card.title : "\(card.title) · \(opening.title)"
        let castJSON = (try? JSONEncoder().encode(opening.scene.present)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"

        let conversation = ConversationRow(
            id: conversationID,
            storyCardID: card.id,
            storySnapshotJSON: snapshotJSON,
            title: title,
            openingID: opening.id,
            currentProviderID: model.providerID,
            currentModelID: model.id,
            castJSON: castJSON,
            activeSpeakerID: activeSpeaker,
            nextSeq: seq,
            generationOverrideJSON: nil,
            draftText: nil,
            draftUpdatedAt: nil,
            userName: userName.trimmingCharacters(in: .whitespacesAndNewlines),
            userIdentity: userIdentity.trimmingCharacters(in: .whitespacesAndNewlines),
            createdAt: now,
            updatedAt: now,
            lastMessageAt: now
        )
        db.insertConversation(conversation, openingMessages: openingMessages)
        db.markModelUsed(id: model.id)
        LogRing.shared.append(category: "chat", message: "新建会话《\(title)》· 模型 \(model.displayName)")
        onCreated(conversationID)
        dismiss()
    }
}
