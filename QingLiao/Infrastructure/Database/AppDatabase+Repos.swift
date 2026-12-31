import Foundation
import GRDB

// MARK: - app_meta

extension AppDatabase {
    func metaValue(_ key: String) -> String? {
        (try? queue.read { db in
            try String.fetchOne(db, sql: "SELECT value FROM app_meta WHERE key = ?", arguments: [key])
        }) ?? nil
    }

    func setMeta(_ key: String, value: String) {
        try? queue.write { db in
            try db.execute(sql: "INSERT OR REPLACE INTO app_meta(key, value) VALUES (?, ?)", arguments: [key, value])
        }
    }

    func dateMeta(_ key: String) -> Date? {
        guard let raw = metaValue(key), let seconds = Double(raw) else { return nil }
        return Date(timeIntervalSince1970: seconds)
    }

    func setDateMeta(_ key: String, date: Date) {
        setMeta(key, value: String(date.timeIntervalSince1970))
    }
}

// MARK: - providers 与模型

extension AppDatabase {
    func providers() -> [ProviderRow] {
        (try? queue.read { db in
            try Row.fetchAll(db, sql: "SELECT * FROM providers ORDER BY created_at ASC, id ASC").map(AppDatabase.providerRow)
        }) ?? []
    }

    func provider(id: String) -> ProviderRow? {
        (try? queue.read { db in
            try Row.fetchOne(db, sql: "SELECT * FROM providers WHERE id = ?", arguments: [id]).map(AppDatabase.providerRow)
        }) ?? nil
    }

    func saveProvider(_ p: ProviderRow) {
        try? queue.write { db in
            try db.execute(sql: """
                INSERT INTO providers(id, name, base_url, keychain_account, send_stream_options, send_temperature, send_top_p, send_penalties, created_at, updated_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(id) DO UPDATE SET
                    name = excluded.name, base_url = excluded.base_url, keychain_account = excluded.keychain_account,
                    send_stream_options = excluded.send_stream_options, send_temperature = excluded.send_temperature,
                    send_top_p = excluded.send_top_p, send_penalties = excluded.send_penalties, updated_at = excluded.updated_at
                """, arguments: [
                    p.id, p.name, p.baseURL, p.keychainAccount,
                    p.sendStreamOptions ? 1 : 0, p.sendTemperature ? 1 : 0, p.sendTopP ? 1 : 0, p.sendPenalties ? 1 : 0,
                    p.createdAt.timeIntervalSince1970, p.updatedAt.timeIntervalSince1970
                ])
        }
    }

    func deleteProvider(id: String) {
        try? queue.write { db in
            try db.execute(sql: "DELETE FROM model_configs WHERE provider_id = ?", arguments: [id])
            try db.execute(sql: "DELETE FROM providers WHERE id = ?", arguments: [id])
        }
    }

    func modelConfigs(providerID: String? = nil) -> [ModelConfigRow] {
        (try? queue.read { db -> [ModelConfigRow] in
            let rows: [Row]
            if let providerID {
                rows = try Row.fetchAll(db, sql: "SELECT * FROM model_configs WHERE provider_id = ? ORDER BY is_favorite DESC, COALESCE(last_used_at, 0) DESC, model_id ASC", arguments: [providerID])
            } else {
                rows = try Row.fetchAll(db, sql: "SELECT * FROM model_configs ORDER BY is_favorite DESC, COALESCE(last_used_at, 0) DESC, model_id ASC")
            }
            return rows.map(AppDatabase.modelRow)
        }) ?? []
    }

    func modelConfig(id: String) -> ModelConfigRow? {
        (try? queue.read { db in
            try Row.fetchOne(db, sql: "SELECT * FROM model_configs WHERE id = ?", arguments: [id]).map(AppDatabase.modelRow)
        }) ?? nil
    }

    func saveModelConfig(_ m: ModelConfigRow) {
        try? queue.write { db in
            try db.execute(sql: """
                INSERT INTO model_configs(id, provider_id, model_id, display_name, context_window, max_output_tokens, temperature, top_p,
                    presence_penalty, frequency_penalty, seed, sampling_preset, estimate_ratio, is_favorite, last_used_at,
                    input_price, output_price, cache_price, currency, source, created_at, updated_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(id) DO UPDATE SET
                    provider_id = excluded.provider_id, model_id = excluded.model_id, display_name = excluded.display_name,
                    context_window = excluded.context_window, max_output_tokens = excluded.max_output_tokens,
                    temperature = excluded.temperature, top_p = excluded.top_p, presence_penalty = excluded.presence_penalty,
                    frequency_penalty = excluded.frequency_penalty, seed = excluded.seed, sampling_preset = excluded.sampling_preset,
                    is_favorite = excluded.is_favorite, input_price = excluded.input_price, output_price = excluded.output_price,
                    cache_price = excluded.cache_price, currency = excluded.currency, source = excluded.source, updated_at = excluded.updated_at
                """, arguments: [
                    m.id, m.providerID, m.modelID, m.displayName, m.contextWindow, m.maxOutputTokens,
                    m.temperature, m.topP, m.presencePenalty, m.frequencyPenalty, m.seed, m.samplingPreset,
                    m.estimateRatio, m.isFavorite ? 1 : 0, m.lastUsedAt?.timeIntervalSince1970,
                    m.inputPrice, m.outputPrice, m.cachePrice, m.currency, m.source,
                    m.createdAt.timeIntervalSince1970, m.updatedAt.timeIntervalSince1970
                ])
        }
    }

    func deleteModelConfig(id: String) {
        try? queue.write { db in
            try db.execute(sql: "DELETE FROM model_configs WHERE id = ?", arguments: [id])
        }
    }

    func markModelUsed(id: String, at date: Date = Date()) {
        try? queue.write { db in
            try db.execute(sql: "UPDATE model_configs SET last_used_at = ? WHERE id = ?", arguments: [date.timeIntervalSince1970, id])
        }
    }

    func setModelFavorite(id: String, isFavorite: Bool) {
        try? queue.write { db in
            try db.execute(sql: "UPDATE model_configs SET is_favorite = ?, updated_at = ? WHERE id = ?", arguments: [isFavorite ? 1 : 0, Date().timeIntervalSince1970, id])
        }
    }
}

// MARK: - 故事卡

extension AppDatabase {
    func storyCards() -> [StoryCardRow] {
        (try? queue.read { db in
            try Row.fetchAll(db, sql: "SELECT * FROM story_cards ORDER BY created_at ASC, id ASC").map(AppDatabase.storyCardRow)
        }) ?? []
    }

    func storyCard(id: String) -> StoryCardRow? {
        (try? queue.read { db in
            try Row.fetchOne(db, sql: "SELECT * FROM story_cards WHERE id = ?", arguments: [id]).map(AppDatabase.storyCardRow)
        }) ?? nil
    }

    /// 内置卡种子：按固定 id 覆盖内容（不影响已冻结的会话快照）。
    func upsertBuiltinStoryCard(card: StoryCard, rawMarkdown: String) {
        guard let parsed = try? JSONEncoder().encode(card), let json = String(data: parsed, encoding: .utf8) else { return }
        let now = Date().timeIntervalSince1970
        try? queue.write { db in
            try db.execute(sql: """
                INSERT INTO story_cards(id, spec_version, title, author, raw_markdown, parsed_json, created_at, updated_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(id) DO UPDATE SET
                    spec_version = excluded.spec_version, title = excluded.title, author = excluded.author,
                    raw_markdown = excluded.raw_markdown, parsed_json = excluded.parsed_json, updated_at = excluded.updated_at
                """, arguments: [card.id, card.spec, card.title, card.author, rawMarkdown, json, now, now])
        }
    }
}

// MARK: - 预设

extension AppDatabase {
    func presets() -> [Preset] {
        (try? queue.read { db in
            try Row.fetchAll(db, sql: "SELECT * FROM presets ORDER BY is_builtin DESC, sort_order ASC, created_at ASC").map(AppDatabase.presetRow)
        }) ?? []
    }

    func savePreset(_ preset: Preset) {
        try? queue.write { db in
            try db.execute(sql: """
                INSERT INTO presets(id, title, content, category, is_builtin, builtin_key, enabled_global, sort_order, created_at, updated_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(id) DO UPDATE SET
                    title = excluded.title, content = excluded.content, category = excluded.category,
                    enabled_global = excluded.enabled_global, sort_order = excluded.sort_order, updated_at = excluded.updated_at
                """, arguments: [
                    preset.id, preset.title, preset.content, preset.category, preset.isBuiltin ? 1 : 0, preset.builtinKey,
                    preset.enabledGlobally ? 1 : 0, preset.sortOrder,
                    preset.createdAt.timeIntervalSince1970, preset.updatedAt.timeIntervalSince1970
                ])
        }
    }

    func setPresetEnabled(id: String, enabled: Bool) {
        try? queue.write { db in
            try db.execute(sql: "UPDATE presets SET enabled_global = ?, updated_at = ? WHERE id = ?", arguments: [enabled ? 1 : 0, Date().timeIntervalSince1970, id])
        }
    }

    func deletePreset(id: String) {
        try? queue.write { db in
            try db.execute(sql: "DELETE FROM story_preset_overrides WHERE preset_id = ?", arguments: [id])
            try db.execute(sql: "DELETE FROM presets WHERE id = ? AND is_builtin = 0", arguments: [id])
        }
    }
}

// MARK: - 会话与消息

extension AppDatabase {
    func conversations(storyCardID: String? = nil) -> [ConversationRow] {
        (try? queue.read { db -> [ConversationRow] in
            let rows: [Row]
            if let storyCardID {
                rows = try Row.fetchAll(db, sql: "SELECT * FROM conversations WHERE deleted_at IS NULL AND story_card_id = ? ORDER BY COALESCE(last_message_at, updated_at) DESC", arguments: [storyCardID])
            } else {
                rows = try Row.fetchAll(db, sql: "SELECT * FROM conversations WHERE deleted_at IS NULL ORDER BY COALESCE(last_message_at, updated_at) DESC")
            }
            return rows.map(AppDatabase.conversationRow)
        }) ?? []
    }

    func conversation(id: String) -> ConversationRow? {
        (try? queue.read { db in
            try Row.fetchOne(db, sql: "SELECT * FROM conversations WHERE id = ?", arguments: [id]).map(AppDatabase.conversationRow)
        }) ?? nil
    }

    /// 创建会话与开场消息（同一事务）。
    func insertConversation(_ conversation: ConversationRow, openingMessages: [MessageRow]) {
        try? queue.write { db in
            try db.execute(sql: """
                INSERT INTO conversations(id, story_card_id, story_snapshot_json, title, opening_id, current_provider_id, current_model_id,
                    cast_json, active_speaker_id, next_seq, generation_override_json, draft_text, draft_updated_at, user_name, user_identity,
                    deleted_at, created_at, updated_at, last_message_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, NULL, ?, ?, ?)
                """, arguments: [
                    conversation.id, conversation.storyCardID, conversation.storySnapshotJSON, conversation.title,
                    conversation.openingID, conversation.currentProviderID, conversation.currentModelID,
                    conversation.castJSON, conversation.activeSpeakerID, conversation.nextSeq,
                    conversation.generationOverrideJSON, conversation.draftText, conversation.draftUpdatedAt?.timeIntervalSince1970,
                    conversation.userName, conversation.userIdentity,
                    conversation.createdAt.timeIntervalSince1970, conversation.updatedAt.timeIntervalSince1970,
                    conversation.lastMessageAt?.timeIntervalSince1970
                ])
            for message in openingMessages {
                try AppDatabase.insertMessage(message, in: db)
            }
        }
    }

    func updateConversationDraft(id: String, draft: String, at date: Date = Date()) {
        let value: String? = draft.isEmpty ? nil : draft
        try? queue.write { db in
            try db.execute(sql: "UPDATE conversations SET draft_text = ?, draft_updated_at = ? WHERE id = ?", arguments: [value, date.timeIntervalSince1970, id])
        }
    }

    func updateConversationModel(id: String, providerID: String, modelID: String) {
        try? queue.write { db in
            try db.execute(sql: "UPDATE conversations SET current_provider_id = ?, current_model_id = ?, updated_at = ? WHERE id = ?", arguments: [providerID, modelID, Date().timeIntervalSince1970, id])
        }
    }

    func updateConversationTitle(id: String, title: String) {
        try? queue.write { db in
            try db.execute(sql: "UPDATE conversations SET title = ?, updated_at = ? WHERE id = ?", arguments: [title, Date().timeIntervalSince1970, id])
        }
    }

    func updateConversationAfterMessage(id: String, nextSeq: Int, at date: Date = Date()) {
        try? queue.write { db in
            try db.execute(sql: "UPDATE conversations SET next_seq = ?, updated_at = ?, last_message_at = ? WHERE id = ?", arguments: [nextSeq, date.timeIntervalSince1970, date.timeIntervalSince1970, id])
        }
    }

    func deleteConversation(id: String) {
        try? queue.write { db in
            try db.execute(sql: "DELETE FROM message_variants WHERE conversation_id = ?", arguments: [id])
            try db.execute(sql: "DELETE FROM messages WHERE conversation_id = ?", arguments: [id])
            try db.execute(sql: "DELETE FROM snapshots WHERE conversation_id = ?", arguments: [id])
            try db.execute(sql: "UPDATE usage_events SET conversation_id = NULL, message_id = NULL WHERE conversation_id = ?", arguments: [id])
            try db.execute(sql: "DELETE FROM conversations WHERE id = ?", arguments: [id])
        }
    }

    func messages(conversationID: String) -> [MessageRow] {
        (try? queue.read { db in
            try Row.fetchAll(db, sql: "SELECT * FROM messages WHERE conversation_id = ? ORDER BY seq ASC", arguments: [conversationID]).map(AppDatabase.messageRow)
        }) ?? []
    }

    func insertMessage(_ message: MessageRow, conversationID: String? = nil) {
        try? queue.write { db in
            try AppDatabase.insertMessage(message, in: db)
        }
        _ = conversationID
    }

    static func insertMessage(_ message: MessageRow, in db: Database) throws {
        try db.execute(sql: """
            INSERT INTO messages(id, conversation_id, seq, role, speaker_id, content, reasoning, status, finish_reason, prompt_fingerprint, preset_library_version, bookmarked_at, created_at, updated_at)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """, arguments: [
                message.id, message.conversationID, message.seq, message.role, message.speakerID, message.content,
                message.reasoning, message.status, message.finishReason, message.promptFingerprint, message.presetLibraryVersion,
                message.bookmarkedAt?.timeIntervalSince1970,
                message.createdAt.timeIntervalSince1970, message.updatedAt.timeIntervalSince1970
            ])
    }

    func updateMessage(_ message: MessageRow) {
        try? queue.write { db in
            try db.execute(sql: """
                UPDATE messages SET content = ?, reasoning = ?, status = ?, finish_reason = ?, prompt_fingerprint = ?, preset_library_version = ?, updated_at = ?
                WHERE id = ?
                """, arguments: [
                    message.content, message.reasoning, message.status, message.finishReason, message.promptFingerprint,
                    message.presetLibraryVersion, message.updatedAt.timeIntervalSince1970, message.id
                ])
        }
    }

    func deleteMessage(id: String) {
        try? queue.write { db in
            try db.execute(sql: "DELETE FROM messages WHERE id = ?", arguments: [id])
        }
    }

    func insertVariant(_ variant: MessageVariantRow) {
        try? queue.write { db in
            try db.execute(sql: """
                INSERT INTO message_variants(id, message_id, conversation_id, content, reasoning, finish_reason, model_id, prompt_fingerprint, created_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
                """, arguments: [
                    variant.id, variant.messageID, variant.conversationID, variant.content, variant.reasoning,
                    variant.finishReason, variant.modelID, variant.promptFingerprint, variant.createdAt.timeIntervalSince1970
                ])
        }
    }

    func deleteVariant(id: String) {
        try? queue.write { db in
            try db.execute(sql: "DELETE FROM message_variants WHERE id = ?", arguments: [id])
        }
    }

    func variants(messageID: String) -> [MessageVariantRow] {
        (try? queue.read { db in
            try Row.fetchAll(db, sql: "SELECT * FROM message_variants WHERE message_id = ? ORDER BY created_at ASC", arguments: [messageID]).map { row in
                MessageVariantRow(
                    id: row["id"] as? String ?? "",
                    messageID: row["message_id"] as? String ?? "",
                    conversationID: row["conversation_id"] as? String ?? "",
                    content: row["content"] as? String ?? "",
                    reasoning: row["reasoning"] as? String,
                    finishReason: row["finish_reason"] as? String,
                    modelID: row["model_id"] as? String,
                    promptFingerprint: row["prompt_fingerprint"] as? String,
                    createdAt: Date(timeIntervalSince1970: row["created_at"] as? Double ?? 0)
                )
            }
        }) ?? []
    }
}

// MARK: - 用量

extension AppDatabase {
    func insertUsage(_ event: UsageEventRow) {
        try? queue.write { db in
            try db.execute(sql: """
                INSERT INTO usage_events(id, conversation_id, message_id, kind, provider_id, model_id, prompt_tokens, completion_tokens, cached_tokens,
                    total_tokens, usage_source, currency, input_price, output_price, cache_price, cost_total, latency_ms, finish_reason, created_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """, arguments: [
                    event.id, event.conversationID, event.messageID, event.kind, event.providerID, event.modelID,
                    event.promptTokens, event.completionTokens, event.cachedTokens, event.totalTokens, event.usageSource,
                    event.currency, event.inputPrice, event.outputPrice, event.cachePrice, event.costTotal,
                    event.latencyMS, event.finishReason, event.createdAt.timeIntervalSince1970
                ])
        }
    }

    func usageEvents(conversationID: String) -> [UsageEventRow] {
        (try? queue.read { db in
            try Row.fetchAll(db, sql: "SELECT * FROM usage_events WHERE conversation_id = ? ORDER BY created_at ASC", arguments: [conversationID]).map(AppDatabase.usageRow)
        }) ?? []
    }
}

// MARK: - 诊断摘要

extension AppDatabase {
    struct Summary {
        var schemaVersion: String
        var databaseSize: String
        var counts: String
        var lastBackupAt: Date?
        var lastMigrationBackupAt: Date?
    }

    func summary() -> Summary {
        let version = (try? queue.read { db in try SchemaMigrator.schemaVersion(of: db) }) ?? 0
        var sizeText = "—"
        if let attributes = try? FileManager.default.attributesOfItem(atPath: url.path), let size = attributes[.size] as? NSNumber {
            sizeText = ByteCountFormatter.string(fromByteCount: size.int64Value, countStyle: .file)
        }
        let counts = (try? queue.read { db -> String in
            let cards = try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM story_cards") ?? 0
            let conversations = try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM conversations WHERE deleted_at IS NULL") ?? 0
            let messages = try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM messages") ?? 0
            let presets = try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM presets WHERE is_builtin = 0") ?? 0
            return "故事卡 \(cards) · 会话 \(conversations) · 消息 \(messages) · 自定义预设 \(presets)"
        }) ?? "—"
        return Summary(
            schemaVersion: "\(version)",
            databaseSize: sizeText,
            counts: counts,
            lastBackupAt: dateMeta(AppDatabase.keyLastBackupAt),
            lastMigrationBackupAt: dateMeta(AppDatabase.keyLastMigrationBackupAt)
        )
    }
}

// MARK: - Row 映射

extension AppDatabase {
    static func providerRow(_ row: Row) -> ProviderRow {
        ProviderRow(
            id: row["id"] as? String ?? "",
            name: row["name"] as? String ?? "",
            baseURL: row["base_url"] as? String ?? "",
            keychainAccount: row["keychain_account"] as? String,
            sendStreamOptions: (row.int("send_stream_options") ?? 1) != 0,
            sendTemperature: (row.int("send_temperature") ?? 1) != 0,
            sendTopP: (row.int("send_top_p") ?? 1) != 0,
            sendPenalties: (row.int("send_penalties") ?? 1) != 0,
            createdAt: Date(timeIntervalSince1970: row["created_at"] as? Double ?? 0),
            updatedAt: Date(timeIntervalSince1970: row["updated_at"] as? Double ?? 0)
        )
    }

    static func modelRow(_ row: Row) -> ModelConfigRow {
        ModelConfigRow(
            id: row["id"] as? String ?? "",
            providerID: row["provider_id"] as? String ?? "",
            modelID: row["model_id"] as? String ?? "",
            displayName: row["display_name"] as? String ?? "",
            contextWindow: row.int("context_window") ?? 32_768,
            maxOutputTokens: row.int("max_output_tokens") ?? 2_048,
            temperature: row["temperature"] as? Double,
            topP: row["top_p"] as? Double,
            presencePenalty: row["presence_penalty"] as? Double,
            frequencyPenalty: row["frequency_penalty"] as? Double,
            seed: row.int("seed"),
            samplingPreset: row["sampling_preset"] as? String ?? SamplingPreset.modelDefault.rawValue,
            estimateRatio: row["estimate_ratio"] as? Double ?? 1.0,
            isFavorite: (row.int("is_favorite") ?? 0) != 0,
            lastUsedAt: (row["last_used_at"] as? Double).map { Date(timeIntervalSince1970: $0) },
            inputPrice: row["input_price"] as? Double,
            outputPrice: row["output_price"] as? Double,
            cachePrice: row["cache_price"] as? Double,
            currency: row["currency"] as? String ?? "CNY",
            source: row["source"] as? String ?? "remote",
            createdAt: Date(timeIntervalSince1970: row["created_at"] as? Double ?? 0),
            updatedAt: Date(timeIntervalSince1970: row["updated_at"] as? Double ?? 0)
        )
    }

    static func storyCardRow(_ row: Row) -> StoryCardRow {
        StoryCardRow(
            id: row["id"] as? String ?? "",
            specVersion: row["spec_version"] as? String ?? "",
            title: row["title"] as? String ?? "",
            author: row["author"] as? String ?? "",
            rawMarkdown: row["raw_markdown"] as? String ?? "",
            parsedJSON: row["parsed_json"] as? String ?? "{}",
            createdAt: Date(timeIntervalSince1970: row["created_at"] as? Double ?? 0),
            updatedAt: Date(timeIntervalSince1970: row["updated_at"] as? Double ?? 0)
        )
    }

    static func presetRow(_ row: Row) -> Preset {
        Preset(
            id: row["id"] as? String ?? "",
            title: row["title"] as? String ?? "",
            content: row["content"] as? String ?? "",
            category: row["category"] as? String ?? "",
            isBuiltin: (row.int("is_builtin") ?? 0) != 0,
            builtinKey: row["builtin_key"] as? String,
            enabledGlobally: (row.int("enabled_global") ?? 1) != 0,
            sortOrder: row.int("sort_order") ?? 0,
            createdAt: Date(timeIntervalSince1970: row["created_at"] as? Double ?? 0),
            updatedAt: Date(timeIntervalSince1970: row["updated_at"] as? Double ?? 0)
        )
    }

    static func conversationRow(_ row: Row) -> ConversationRow {
        ConversationRow(
            id: row["id"] as? String ?? "",
            storyCardID: row["story_card_id"] as? String,
            storySnapshotJSON: row["story_snapshot_json"] as? String,
            title: row["title"] as? String ?? "",
            openingID: row["opening_id"] as? String,
            currentProviderID: row["current_provider_id"] as? String ?? "",
            currentModelID: row["current_model_id"] as? String ?? "",
            castJSON: row["cast_json"] as? String ?? "[]",
            activeSpeakerID: row["active_speaker_id"] as? String ?? "",
            nextSeq: row.int("next_seq") ?? 1,
            generationOverrideJSON: row["generation_override_json"] as? String,
            draftText: row["draft_text"] as? String,
            draftUpdatedAt: (row["draft_updated_at"] as? Double).map { Date(timeIntervalSince1970: $0) },
            userName: row["user_name"] as? String,
            userIdentity: row["user_identity"] as? String,
            createdAt: Date(timeIntervalSince1970: row["created_at"] as? Double ?? 0),
            updatedAt: Date(timeIntervalSince1970: row["updated_at"] as? Double ?? 0),
            lastMessageAt: (row["last_message_at"] as? Double).map { Date(timeIntervalSince1970: $0) }
        )
    }

    static func messageRow(_ row: Row) -> MessageRow {
        MessageRow(
            id: row["id"] as? String ?? "",
            conversationID: row["conversation_id"] as? String ?? "",
            seq: row.int("seq") ?? 0,
            role: row["role"] as? String ?? "user",
            speakerID: row["speaker_id"] as? String ?? "user",
            content: row["content"] as? String ?? "",
            reasoning: row["reasoning"] as? String,
            status: row["status"] as? String ?? "completed",
            finishReason: row["finish_reason"] as? String,
            promptFingerprint: row["prompt_fingerprint"] as? String,
            presetLibraryVersion: row.int("preset_library_version"),
            bookmarkedAt: (row["bookmarked_at"] as? Double).map { Date(timeIntervalSince1970: $0) },
            createdAt: Date(timeIntervalSince1970: row["created_at"] as? Double ?? 0),
            updatedAt: Date(timeIntervalSince1970: row["updated_at"] as? Double ?? 0)
        )
    }

    static func usageRow(_ row: Row) -> UsageEventRow {
        UsageEventRow(
            id: row["id"] as? String ?? "",
            conversationID: row["conversation_id"] as? String,
            messageID: row["message_id"] as? String,
            kind: row["kind"] as? String ?? "chat",
            providerID: row["provider_id"] as? String,
            modelID: row["model_id"] as? String,
            promptTokens: row.int("prompt_tokens") ?? 0,
            completionTokens: row.int("completion_tokens") ?? 0,
            cachedTokens: row.int("cached_tokens") ?? 0,
            totalTokens: row.int("total_tokens") ?? 0,
            usageSource: row["usage_source"] as? String ?? "estimate",
            currency: row["currency"] as? String,
            inputPrice: row["input_price"] as? Double,
            outputPrice: row["output_price"] as? Double,
            cachePrice: row["cache_price"] as? Double,
            costTotal: row["cost_total"] as? Double,
            latencyMS: row.int("latency_ms"),
            finishReason: row["finish_reason"] as? String,
            createdAt: Date(timeIntervalSince1970: row["created_at"] as? Double ?? 0)
        )
    }
}

// MARK: - Row 取值助手（GRDB 的 SQLite INTEGER 读出为 Int64，不能用 `as? Int` 直接转）

extension Row {
    /// 读取 INTEGER 列并转成 Int；NULL 或类型不符时返回 nil。
    func int(_ column: String) -> Int? {
        if let value = self[column] as? Int { return value }
        if let value = self[column] as? Int64 { return Int(value) }
        if let value = self[column] as? Double { return Int(value) }
        if let value = self[column] as? NSNumber { return value.intValue }
        return nil
    }
}
