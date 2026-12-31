import Foundation
import GRDB

// MARK: - 行模型（全部以 SQL 列名直读，不用 Codable Record，避免字段漂移）

struct ProviderRow: Identifiable, Equatable, Sendable {
    var id: String
    var name: String
    var baseURL: String
    var keychainAccount: String?
    var sendStreamOptions: Bool
    var sendTemperature: Bool
    var sendTopP: Bool
    var sendPenalties: Bool
    var createdAt: Date
    var updatedAt: Date
}

struct ModelConfigRow: Identifiable, Equatable, Sendable {
    var id: String
    var providerID: String
    var modelID: String
    var displayName: String
    var contextWindow: Int
    var maxOutputTokens: Int
    var temperature: Double?
    var topP: Double?
    var presencePenalty: Double?
    var frequencyPenalty: Double?
    var seed: Int?
    var samplingPreset: String
    var estimateRatio: Double
    var isFavorite: Bool
    var lastUsedAt: Date?
    var inputPrice: Double?
    var outputPrice: Double?
    var cachePrice: Double?
    var currency: String
    var source: String
    var createdAt: Date
    var updatedAt: Date

    var samplingSignature: String {
        let parts: [String] = [
            temperature.map { "t=\(String(format: "%.2f", $0))" } ?? "t=-",
            topP.map { "p=\(String(format: "%.2f", $0))" } ?? "p=-",
            presencePenalty.map { "pp=\(String(format: "%.2f", $0))" } ?? "pp=-",
            frequencyPenalty.map { "fp=\(String(format: "%.2f", $0))" } ?? "fp=-",
            seed.map { "s=\($0)" } ?? "s=-",
            "max=\(maxOutputTokens)",
            "ctx=\(contextWindow)"
        ]
        return parts.joined(separator: "&")
    }
}

struct StoryCardRow: Identifiable, Equatable, Sendable {
    var id: String
    var specVersion: String
    var title: String
    var author: String
    var rawMarkdown: String
    var parsedJSON: String
    var createdAt: Date
    var updatedAt: Date
}

struct ConversationRow: Identifiable, Equatable, Sendable {
    var id: String
    var storyCardID: String?
    var storySnapshotJSON: String?
    var title: String
    var openingID: String?
    var currentProviderID: String
    var currentModelID: String
    var castJSON: String
    var activeSpeakerID: String
    var nextSeq: Int
    var generationOverrideJSON: String?
    var draftText: String?
    var draftUpdatedAt: Date?
    var userName: String?
    var userIdentity: String?
    var createdAt: Date
    var updatedAt: Date
    var lastMessageAt: Date?
}

struct MessageRow: Identifiable, Equatable, Sendable {
    var id: String
    var conversationID: String
    var seq: Int
    var role: String          // "user" | "assistant"
    var speakerID: String     // "user" | "narrator" | character id
    var content: String
    var reasoning: String?
    var status: String        // completed | streaming | cancelled
    var finishReason: String?
    var promptFingerprint: String?
    var presetLibraryVersion: Int?
    var bookmarkedAt: Date?
    var createdAt: Date
    var updatedAt: Date

    var isUser: Bool { role == "user" }
    var isNarrator: Bool { speakerID == "narrator" }
}

struct MessageVariantRow: Identifiable, Equatable, Sendable {
    var id: String
    var messageID: String
    var conversationID: String
    var content: String
    var reasoning: String?
    var finishReason: String?
    var modelID: String?
    var promptFingerprint: String?
    var createdAt: Date
}

struct UsageEventRow: Identifiable, Equatable, Sendable {
    var id: String
    var conversationID: String?
    var messageID: String?
    var kind: String          // chat | summary
    var providerID: String?
    var modelID: String?
    var promptTokens: Int
    var completionTokens: Int
    var cachedTokens: Int
    var totalTokens: Int
    var usageSource: String
    var currency: String?
    var inputPrice: Double?
    var outputPrice: Double?
    var cachePrice: Double?
    var costTotal: Double?
    var latencyMS: Int?
    var finishReason: String?
    var createdAt: Date
}

// MARK: - 迁移与迁移前副本（O3）

enum DatabaseMigrator {
    struct Step {
        let name: String
        let up: (Database) throws -> Void
    }

    struct OpenResult {
        let queue: DatabaseQueue
        let migratedFrom: Int?
    }

    enum MigrationError: Error, LocalizedError {
        case stepFailed(step: String, version: Int, underlying: String, restored: Bool)

        var errorDescription: String? {
            switch self {
            case .stepFailed(let step, let version, let underlying, let restored):
                return "数据库迁移失败（v\(version) \(step)）：\(underlying)。" + (restored ? "已自动恢复到迁移前的副本。" : "")
            }
        }
    }

    static func schemaVersion(of db: Database) throws -> Int {
        try Int.fetchOne(db, sql: "PRAGMA user_version") ?? 0
    }

    /// 打开数据库并按 steps 迁移。已存在的旧库先落副本；任一步失败→用副本恢复并抛出。
    static func open(url: URL, backupsDirectory: URL, steps: [Step]) throws -> OpenResult {
        try FileManager.default.createDirectory(at: backupsDirectory, withIntermediateDirectories: true)
        var queue = try DatabaseQueue(path: url.path)
        let current = try queue.read { db in try schemaVersion(of: db) }
        let pending = steps.enumerated().filter { $0.offset + 1 > current }

        guard !pending.isEmpty else {
            return OpenResult(queue: queue, migratedFrom: nil)
        }

        var backupURL: URL?
        if current > 0 {
            let stamp = Int(Date().timeIntervalSince1970)
            let destination = backupsDirectory.appendingPathComponent("v\(current)-\(stamp).sqlite")
            let backupQueue = try DatabaseQueue(path: destination.path)
            try queue.backup(to: backupQueue)
            backupURL = destination
            try? queue.write { db in
                try db.execute(sql: "INSERT OR REPLACE INTO app_meta(key, value) VALUES ('last_migration_backup_at', ?)", arguments: [String(Date().timeIntervalSince1970)])
            }
        }

        for pair in pending {
            let version = pair.offset + 1
            let step = pair.element
            do {
                try queue.write { db in
                    try step.up(db)
                    try db.execute(sql: "PRAGMA user_version = \(version)")
                }
            } catch {
                var restored = false
                try? queue.close()
                if let backupURL {
                    restored = restore(backupURL: backupURL, to: url)
                }
                throw MigrationError.stepFailed(
                    step: step.name,
                    version: version,
                    underlying: "\(error)",
                    restored: restored
                )
            }
        }
        return OpenResult(queue: queue, migratedFrom: current > 0 ? current : nil)
    }

    @discardableResult
    static func restore(backupURL: URL, to dbURL: URL) -> Bool {
        let fm = FileManager.default
        do {
            if fm.fileExists(atPath: dbURL.path) { try fm.removeItem(at: dbURL) }
            for suffix in ["-wal", "-shm"] {
                let side = URL(fileURLWithPath: dbURL.path + suffix)
                if fm.fileExists(atPath: side.path) { try fm.removeItem(at: side) }
            }
            try fm.copyItem(at: backupURL, to: dbURL)
            return true
        } catch {
            return false
        }
    }
}

// MARK: - AppDatabase

final class AppDatabase: @unchecked Sendable {
    static let schemaVersion = 1
    static let keyPresetLibraryVersion = "preset_library_version"
    static let keyLastBackupAt = "last_backup_at"
    static let keyLastMigrationBackupAt = "last_migration_backup_at"

    let queue: DatabaseQueue
    let url: URL
    let backupsDirectory: URL
    let migratedFrom: Int?

    /// 打开（并按需迁移）指定路径的数据库。
    init(url: URL) throws {
        self.url = url
        let supportDir = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: supportDir, withIntermediateDirectories: true)
        self.backupsDirectory = supportDir.appendingPathComponent("db-backups", isDirectory: true)
        let result = try DatabaseMigrator.open(url: url, backupsDirectory: backupsDirectory, steps: AppDatabase.steps)
        self.queue = result.queue
        self.migratedFrom = result.migratedFrom
    }

    /// 默认位置：Application Support/QingLiao/qingliao.sqlite。
    static func defaultURL() throws -> URL {
        let base = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        return base.appendingPathComponent("QingLiao", isDirectory: true).appendingPathComponent("qingliao.sqlite")
    }

    /// 测试用内存库（不走迁移副本；直接建表）。
    static func inMemory() throws -> AppDatabase {
        try AppDatabase(url: URL(fileURLWithPath: ":memory:"), inMemory: true)
    }

    private init(url: URL, inMemory: Bool) throws {
        self.url = url
        self.backupsDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("qingliao-db-backups", isDirectory: true)
        let queue = try DatabaseQueue()
        try queue.write { db in
            for step in AppDatabase.steps { try step.up(db) }
            try db.execute(sql: "PRAGMA user_version = \(AppDatabase.schemaVersion)")
        }
        self.queue = queue
        self.migratedFrom = nil
    }

    // MARK: schema v1

    static let steps: [DatabaseMigrator.Step] = [
        DatabaseMigrator.Step(name: "schema-v1") { db in
            try db.execute(sql: schemaV1SQL)
        }
    ]

    private static let schemaV1SQL = """
    CREATE TABLE IF NOT EXISTS app_meta (
        key TEXT PRIMARY KEY,
        value TEXT
    );
    CREATE TABLE IF NOT EXISTS providers (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        base_url TEXT NOT NULL,
        keychain_account TEXT,
        send_stream_options INTEGER NOT NULL DEFAULT 1,
        send_temperature INTEGER NOT NULL DEFAULT 1,
        send_top_p INTEGER NOT NULL DEFAULT 1,
        send_penalties INTEGER NOT NULL DEFAULT 1,
        created_at REAL NOT NULL,
        updated_at REAL NOT NULL
    );
    CREATE TABLE IF NOT EXISTS model_configs (
        id TEXT PRIMARY KEY,
        provider_id TEXT NOT NULL,
        model_id TEXT NOT NULL,
        display_name TEXT NOT NULL,
        context_window INTEGER NOT NULL,
        max_output_tokens INTEGER NOT NULL,
        temperature REAL,
        top_p REAL,
        presence_penalty REAL,
        frequency_penalty REAL,
        seed INTEGER,
        sampling_preset TEXT NOT NULL DEFAULT 'modelDefault',
        estimate_ratio REAL NOT NULL DEFAULT 1.0,
        is_favorite INTEGER NOT NULL DEFAULT 0,
        last_used_at REAL,
        input_price REAL,
        output_price REAL,
        cache_price REAL,
        currency TEXT,
        source TEXT NOT NULL DEFAULT 'remote',
        created_at REAL NOT NULL,
        updated_at REAL NOT NULL
    );
    CREATE TABLE IF NOT EXISTS story_cards (
        id TEXT PRIMARY KEY,
        spec_version TEXT NOT NULL,
        title TEXT NOT NULL,
        author TEXT NOT NULL,
        raw_markdown TEXT NOT NULL,
        parsed_json TEXT NOT NULL,
        created_at REAL NOT NULL,
        updated_at REAL NOT NULL
    );
    CREATE TABLE IF NOT EXISTS presets (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        content TEXT NOT NULL,
        category TEXT NOT NULL DEFAULT '',
        is_builtin INTEGER NOT NULL DEFAULT 0,
        builtin_key TEXT,
        enabled_global INTEGER NOT NULL DEFAULT 1,
        sort_order INTEGER NOT NULL DEFAULT 0,
        created_at REAL NOT NULL,
        updated_at REAL NOT NULL
    );
    CREATE TABLE IF NOT EXISTS story_preset_overrides (
        story_card_id TEXT NOT NULL,
        preset_id TEXT NOT NULL,
        state TEXT NOT NULL,
        PRIMARY KEY (story_card_id, preset_id)
    );
    CREATE TABLE IF NOT EXISTS conversations (
        id TEXT PRIMARY KEY,
        story_card_id TEXT,
        story_snapshot_json TEXT,
        title TEXT NOT NULL,
        opening_id TEXT,
        current_provider_id TEXT NOT NULL DEFAULT '',
        current_model_id TEXT NOT NULL DEFAULT '',
        cast_json TEXT NOT NULL DEFAULT '[]',
        active_speaker_id TEXT NOT NULL DEFAULT '',
        next_seq INTEGER NOT NULL DEFAULT 1,
        generation_override_json TEXT,
        draft_text TEXT,
        draft_updated_at REAL,
        user_name TEXT,
        user_identity TEXT,
        deleted_at REAL,
        created_at REAL NOT NULL,
        updated_at REAL NOT NULL,
        last_message_at REAL
    );
    CREATE TABLE IF NOT EXISTS messages (
        id TEXT PRIMARY KEY,
        conversation_id TEXT NOT NULL,
        seq INTEGER NOT NULL,
        role TEXT NOT NULL,
        speaker_id TEXT NOT NULL,
        content TEXT NOT NULL DEFAULT '',
        reasoning TEXT,
        status TEXT NOT NULL DEFAULT 'completed',
        finish_reason TEXT,
        prompt_fingerprint TEXT,
        preset_library_version INTEGER,
        bookmarked_at REAL,
        created_at REAL NOT NULL,
        updated_at REAL NOT NULL,
        UNIQUE(conversation_id, seq)
    );
    CREATE INDEX IF NOT EXISTS idx_messages_conversation_seq ON messages(conversation_id, seq);
    CREATE TABLE IF NOT EXISTS message_variants (
        id TEXT PRIMARY KEY,
        message_id TEXT NOT NULL,
        conversation_id TEXT NOT NULL,
        content TEXT NOT NULL,
        reasoning TEXT,
        finish_reason TEXT,
        model_id TEXT,
        prompt_fingerprint TEXT,
        created_at REAL NOT NULL
    );
    CREATE INDEX IF NOT EXISTS idx_variants_message ON message_variants(message_id);
    CREATE TABLE IF NOT EXISTS usage_events (
        id TEXT PRIMARY KEY,
        conversation_id TEXT,
        message_id TEXT,
        kind TEXT NOT NULL,
        provider_id TEXT,
        model_id TEXT,
        prompt_tokens INTEGER NOT NULL DEFAULT 0,
        completion_tokens INTEGER NOT NULL DEFAULT 0,
        cached_tokens INTEGER NOT NULL DEFAULT 0,
        total_tokens INTEGER NOT NULL DEFAULT 0,
        usage_source TEXT NOT NULL DEFAULT 'estimate',
        currency TEXT,
        input_price REAL,
        output_price REAL,
        cache_price REAL,
        cost_total REAL,
        latency_ms INTEGER,
        finish_reason TEXT,
        created_at REAL NOT NULL
    );
    CREATE INDEX IF NOT EXISTS idx_usage_conversation ON usage_events(conversation_id);
    CREATE TABLE IF NOT EXISTS snapshots (
        id TEXT PRIMARY KEY,
        conversation_id TEXT NOT NULL,
        label TEXT NOT NULL,
        reason TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        created_at REAL NOT NULL
    );
    """
}
