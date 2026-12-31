import Foundation

/// 应用级依赖容器（L1）：数据库、Keychain、模型客户端、内置资源种子。
@MainActor
final class AppContainer: ObservableObject {
    static let shared = AppContainer()

    let database: AppDatabase?
    let startupError: String?
    let keychain: KeychainStore
    let client: OpenAICompatibleClient
    let appInfo: AppInfo

    private init() {
        let info = AppInfo.current()
        self.appInfo = info
        self.keychain = KeychainStore(service: info.bundleID)
        self.client = OpenAICompatibleClient()

        do {
            let url = try AppDatabase.defaultURL()
            let db = try AppDatabase(url: url)
            self.database = db
            self.startupError = nil
            AppContainer.seed(db: db)
        } catch {
            self.database = nil
            self.startupError = "\(error.localizedDescription)"
            LogRing.shared.append(category: "db", level: .error, message: "数据库打开失败：\(error.localizedDescription)")
        }
    }

    var db: AppDatabase? { database }

    // MARK: - 种子（内置预设 + 内置故事卡）

    nonisolated static func seed(db: AppDatabase) {
        // 内置预设：按 id 补齐；已存在则更新文案/顺序，但保留用户的全局开关。
        let builtinEntries = PresetLibrary.loadBuiltins()
        if builtinEntries.isEmpty {
            LogRing.shared.append(category: "db", level: .error, message: "内置预设资源缺失")
        }
        let now = Date()
        let existing = Dictionary(uniqueKeysWithValues: db.presets().map { ($0.id, $0) })
        for entry in builtinEntries {
            var preset = PresetLibrary.makePreset(from: entry, now: now)
            if let old = existing[preset.id] {
                preset.enabledGlobally = old.enabledGlobally
                preset.createdAt = old.createdAt
            }
            db.savePreset(preset)
        }
        // 内置故事卡：读取 Resources/DemoCards/*.md，解析成功则覆盖为只读种子。
        var seededCards = 0
        let urls = (Bundle.main.urls(forResourcesWithExtension: "md", subdirectory: nil) ?? [])
            .filter { $0.lastPathComponent.contains("mist-harbor") || $0.lastPathComponent.contains("rain-night") }
        for url in urls {
            guard let raw = try? String(contentsOf: url, encoding: .utf8) else { continue }
            let result = StoryCardParser.parse(markdown: raw)
            if let card = result.card, result.isValid {
                db.upsertBuiltinStoryCard(card: card, rawMarkdown: raw)
                seededCards += 1
            } else {
                let detail = result.issues.map { $0.line }.joined(separator: "；")
                LogRing.shared.append(category: "db", level: .error, message: "内置故事卡解析失败：\(detail)")
            }
        }
        db.setMeta(AppDatabase.keyPresetLibraryVersion, value: "\(PresetLibrary.version)")
        LogRing.shared.append(category: "db", message: "种子完成：预设 \(builtinEntries.count) 条，内置故事卡 \(seededCards) 张")
    }

    // MARK: - Keychain（R2：读失败单独区分，不静默、不降级存储）

    enum KeyState: Equatable {
        case ok
        case missing
        case unreadable
    }

    func keyState(for provider: ProviderRow) -> KeyState {
        // 本地服务（Ollama 等）允许无 Key；读不到条目按 missing 处理。
        do {
            guard let data = try keychain.data(account: provider.id) else { return .missing }
            let text = String(data: data, encoding: .utf8) ?? ""
            return text.isEmpty ? .missing : .ok
        } catch {
            return .unreadable
        }
    }

    func apiKey(for provider: ProviderRow) -> String? {
        guard let data = try? keychain.data(account: provider.id) else { return nil }
        guard let text = String(data: data, encoding: .utf8), !text.isEmpty else { return nil }
        return text
    }

    func saveAPIKey(_ key: String, for providerID: String) throws {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            try? keychain.delete(account: providerID)
        } else {
            try keychain.set(Data(trimmed.utf8), account: providerID)
        }
    }

    // MARK: - 诊断

    func diagnosticsDataSummary() -> DiagnosticsDataSummary {
        guard let database else { return DiagnosticsDataSummary.notEnabled }
        let summary = database.summary()
        return DiagnosticsDataSummary(
            schemaVersion: summary.schemaVersion,
            databaseSize: summary.databaseSize,
            counts: summary.counts,
            lastBackupAt: summary.lastBackupAt,
            lastMigrationBackupAt: summary.lastMigrationBackupAt
        )
    }

    var recentErrors: [String] {
        LogRing.shared.events
            .filter { $0.level == .error }
            .suffix(3)
            .map { "\($0.category)：\($0.message)" }
    }
}
