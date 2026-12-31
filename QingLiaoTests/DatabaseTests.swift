import XCTest
import GRDB
@testable import QingLiao

final class DatabaseTests: XCTestCase {

    func testInMemoryRepositoriesRoundTrip() throws {
        let db = try AppDatabase.inMemory()
        let now = Date()

        let provider = ProviderRow(
            id: "p1", name: "DeepSeek", baseURL: "https://api.deepseek.com/v1", keychainAccount: nil,
            sendStreamOptions: true, sendTemperature: true, sendTopP: true, sendPenalties: true,
            createdAt: now, updatedAt: now
        )
        db.saveProvider(provider)
        XCTAssertEqual(db.providers().count, 1)

        var model = ModelConfigRow(
            id: "m1", providerID: "p1", modelID: "deepseek-chat", displayName: "deepseek-chat",
            contextWindow: 32_768, maxOutputTokens: 2_048, temperature: nil, topP: nil,
            presencePenalty: nil, frequencyPenalty: nil, seed: nil, samplingPreset: "modelDefault",
            estimateRatio: 1.0, isFavorite: false, lastUsedAt: nil, inputPrice: nil, outputPrice: nil,
            cachePrice: nil, currency: "CNY", source: "remote", createdAt: now, updatedAt: now
        )
        db.saveModelConfig(model)
        model.isFavorite = true
        model.temperature = 0.9
        db.saveModelConfig(model)
        XCTAssertEqual(db.modelConfigs(providerID: "p1").first?.isFavorite, true)
        XCTAssertEqual(db.modelConfig(id: "m1")?.temperature, 0.9)

        // 会话 + 开场消息
        let conversationID = "c1"
        let conv = ConversationRow(
            id: conversationID, storyCardID: "mist-harbor-tea-house", storySnapshotJSON: "{}",
            title: "雾港茶馆 · 雨夜来客", openingID: "rain-night", currentProviderID: "p1", currentModelID: "m1",
            castJSON: "[\"chen\",\"aheng\"]", activeSpeakerID: "chen", nextSeq: 3,
            generationOverrideJSON: nil, draftText: nil, draftUpdatedAt: nil, userName: "沈砚", userIdentity: nil,
            createdAt: now, updatedAt: now, lastMessageAt: now
        )
        let openingMessages = [
            MessageRow(id: "o1", conversationID: conversationID, seq: 1, role: "assistant", speakerID: "narrator", content: "场景", reasoning: nil, status: "completed", finishReason: nil, promptFingerprint: nil, presetLibraryVersion: nil, bookmarkedAt: nil, createdAt: now, updatedAt: now),
            MessageRow(id: "o2", conversationID: conversationID, seq: 2, role: "assistant", speakerID: "chen", content: "“您坐。”", reasoning: nil, status: "completed", finishReason: nil, promptFingerprint: nil, presetLibraryVersion: nil, bookmarkedAt: nil, createdAt: now, updatedAt: now)
        ]
        db.insertConversation(conv, openingMessages: openingMessages)

        XCTAssertEqual(db.conversations(storyCardID: "mist-harbor-tea-house").count, 1)
        XCTAssertEqual(db.messages(conversationID: conversationID).map { $0.seq }, [1, 2])

        // 草稿
        db.updateConversationDraft(id: conversationID, draft: "写了一半")
        XCTAssertEqual(db.conversation(id: conversationID)?.draftText, "写了一半")
        db.updateConversationDraft(id: conversationID, draft: "")
        XCTAssertNil(db.conversation(id: conversationID)?.draftText)

        // 变体 + 用量
        db.insertVariant(MessageVariantRow(id: "v1", messageID: "o2", conversationID: conversationID, content: "旧回复", reasoning: nil, finishReason: "stop", modelID: "deepseek-chat", promptFingerprint: "fp", createdAt: now))
        XCTAssertEqual(db.variants(messageID: "o2").count, 1)

        let usage = UsageEventRow(
            id: "u1", conversationID: conversationID, messageID: "o2", kind: "chat", providerID: "p1", modelID: "deepseek-chat",
            promptTokens: 100, completionTokens: 20, cachedTokens: 10, totalTokens: 120, usageSource: "provider",
            currency: "CNY", inputPrice: 2, outputPrice: 8, cachePrice: nil, costTotal: 0.00034, latencyMS: 1200, finishReason: "stop", createdAt: now
        )
        db.insertUsage(usage)
        let events = db.usageEvents(conversationID: conversationID)
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events.first?.promptTokens, 100)

        // 删除服务商级联删除模型
        db.deleteProvider(id: "p1")
        XCTAssertTrue(db.providers().isEmpty)
        XCTAssertTrue(db.modelConfigs().isEmpty)
    }

    func testSummaryIncludesSchemaAndCounts() throws {
        let db = try AppDatabase.inMemory()
        let summary = db.summary()
        XCTAssertEqual(summary.schemaVersion, "\(AppDatabase.schemaVersion)")
        XCTAssertTrue(summary.counts.contains("故事卡"))
        XCTAssertNil(summary.lastBackupAt)
    }

    func testMigrationFailureRestoresBackup() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("qingliao-migrate-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let dbURL = root.appendingPathComponent("test.sqlite")
        let backups = root.appendingPathComponent("db-backups", isDirectory: true)

        let steps: [DatabaseMigrator.Step] = [
            DatabaseMigrator.Step(name: "v1") { db in
                try db.execute(sql: "CREATE TABLE items(id INTEGER PRIMARY KEY, name TEXT)")
                try db.execute(sql: "INSERT INTO items(name) VALUES ('alpha')")
            },
            DatabaseMigrator.Step(name: "v2-broken") { db in
                try db.execute(sql: "INSERT INTO items(name) VALUES ('beta')")
                try db.execute(sql: "INSERT INTO table_that_does_not_exist VALUES (1)")
            }
        ]

        // 全新库执行 v1：成功
        let first = try DatabaseMigrator.open(url: dbURL, backupsDirectory: backups, steps: [steps[0]])
        XCTAssertNil(first.migratedFrom)
        try first.queue.close()

        // 升级到 v2：失败 → 自动恢复 v1 副本，数据仍是 v1 的状态
        XCTAssertThrowsError(try DatabaseMigrator.open(url: dbURL, backupsDirectory: backups, steps: steps)) { error in
            let message = (error as? DatabaseMigrator.MigrationError)?.errorDescription ?? ""
            XCTAssertTrue(message.contains("已自动恢复"), "迁移失败应提示已恢复副本：\(message)")
        }

        let backupFiles = (try? FileManager.default.contentsOfDirectory(atPath: backups.path)) ?? []
        XCTAssertTrue(backupFiles.contains { $0.hasPrefix("v1-") }, "迁移前应写出 v1 副本：\(backupFiles)")

        // 再次以 v1 打开：没有待迁移 step，数据完整（alpha 在、beta 不在）
        let reopened = try DatabaseMigrator.open(url: dbURL, backupsDirectory: backups, steps: [steps[0]])
        let names: [String] = try reopened.queue.read { db in
            try String.fetchAll(db, sql: "SELECT name FROM items ORDER BY id")
        }
        XCTAssertEqual(names, ["alpha"], "失败的 v2 不应留下半截数据")
        try reopened.queue.close()
    }

    func testBackupContainsPreMigrationData() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("qingliao-migrate-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let dbURL = root.appendingPathComponent("test.sqlite")
        let backups = root.appendingPathComponent("db-backups", isDirectory: true)

        let steps: [DatabaseMigrator.Step] = [
            DatabaseMigrator.Step(name: "v1") { db in
                try db.execute(sql: "CREATE TABLE items(id INTEGER PRIMARY KEY, name TEXT)")
                try db.execute(sql: "INSERT INTO items(name) VALUES ('alpha')")
            },
            DatabaseMigrator.Step(name: "v2") { db in
                try db.execute(sql: "INSERT INTO items(name) VALUES ('beta')")
            }
        ]

        let first = try DatabaseMigrator.open(url: dbURL, backupsDirectory: backups, steps: [steps[0]])
        try first.queue.close()

        let second = try DatabaseMigrator.open(url: dbURL, backupsDirectory: backups, steps: steps)
        XCTAssertEqual(second.migratedFrom, 1)
        let names: [String] = try second.queue.read { db in
            try String.fetchAll(db, sql: "SELECT name FROM items ORDER BY id")
        }
        XCTAssertEqual(names, ["alpha", "beta"])
        try second.queue.close()
    }

    func testUsageCostCalculation() {
        let cost = UsageCost.cost(promptTokens: 1_000_000, cachedTokens: 200_000, completionTokens: 500_000, inputPrice: 2, outputPrice: 8, cachePrice: 1)
        // 未命中 800k * 2 + 命中 200k * 1 + 输出 500k * 8 = 1.6 + 0.2 + 4 = 5.8
        XCTAssertEqual(cost ?? 0, 5.8, accuracy: 0.0001)
        XCTAssertNil(UsageCost.cost(promptTokens: 10, cachedTokens: 0, completionTokens: 10, inputPrice: nil, outputPrice: 1, cachePrice: nil))
        XCTAssertEqual(UsageCost.format(5.8, currency: "CNY"), "¥5.80")
        XCTAssertEqual(UsageCost.format(0.00034, currency: "CNY"), "¥0.00034")
    }

    func testUsageSummaryAggregates() {
        let now = Date()
        let events = [
            UsageEventRow(id: "1", conversationID: "c", messageID: "m1", kind: "chat", providerID: "p", modelID: "m", promptTokens: 100, completionTokens: 20, cachedTokens: 0, totalTokens: 120, usageSource: "provider", currency: "CNY", inputPrice: 2, outputPrice: 8, cachePrice: nil, costTotal: 0.001, latencyMS: 1000, finishReason: "stop", createdAt: now),
            UsageEventRow(id: "2", conversationID: "c", messageID: "m2", kind: "chat", providerID: "p", modelID: "m", promptTokens: 120, completionTokens: 30, cachedTokens: 10, totalTokens: 150, usageSource: "estimate", currency: "CNY", inputPrice: 2, outputPrice: 8, cachePrice: nil, costTotal: nil, latencyMS: 900, finishReason: "stop", createdAt: now)
        ]
        let summary = UsageSummary.from(events)
        XCTAssertEqual(summary.callCount, 2)
        XCTAssertEqual(summary.promptTokens, 220)
        XCTAssertEqual(summary.completionTokens, 50)
        XCTAssertEqual(summary.totalTokens, 270)
        XCTAssertTrue(summary.hasEstimatedUsage)
        XCTAssertEqual(summary.estimatedCost ?? 0, 0.001, accuracy: 0.00001)
    }
}
