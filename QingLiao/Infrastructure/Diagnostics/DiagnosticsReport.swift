import Foundation

/// 数据区摘要。L0 尚未接入数据库，全部为空；L1 起由数据库层填充，诊断页与诊断文本共用同一结构。
struct DiagnosticsDataSummary: Equatable, Sendable {
    var schemaVersion: String?
    var databaseSize: String?
    var counts: String?
    var lastBackupAt: Date?
    var lastMigrationBackupAt: Date?

    static let notEnabled = DiagnosticsDataSummary()
}

struct DiagnosticsSnapshot: Equatable, Sendable {
    var generatedAt: Date
    var app: AppInfo
    var device: DeviceEnvironment
    var appearance: String
    var keychain: KeychainSelfCheck
    var data: DiagnosticsDataSummary = .notEnabled
    var recentErrors: [String] = []
    var events: [LogEvent] = []
}

/// 生成可一键复制/粘贴的纯文本诊断信息（O1）。所有文本再经 LogSanitizer 兜底，确保不含 Key。
enum DiagnosticsReport {

    static func text(_ snapshot: DiagnosticsSnapshot, timeZone: TimeZone = .current) -> String {
        var lines: [String] = []

        lines.append("轻聊 诊断信息")
        lines.append("生成时间: \(dateText(snapshot.generatedAt, format: "yyyy-MM-dd HH:mm:ss", timeZone: timeZone))")
        lines.append("应用: \(snapshot.app.displayName) \(snapshot.app.versionLine)")
        lines.append("Bundle ID: \(snapshot.app.bundleID)")
        lines.append("系统: \(snapshot.device.osLine)")
        lines.append("外观: \(snapshot.appearance)")
        lines.append("Keychain 自检: \(snapshot.keychain.summary)")
        if let detail = snapshot.keychain.failureDetail {
            lines.append("Keychain 详情: \(LogSanitizer.sanitize(detail))")
        }

        if let schema = snapshot.data.schemaVersion {
            var line = "数据库: schema \(schema)"
            if let size = snapshot.data.databaseSize {
                line += " · \(size)"
            }
            lines.append(line)
        } else {
            lines.append("数据库: 尚未启用（L1 引入）")
        }
        if let counts = snapshot.data.counts {
            lines.append("数据计数: \(counts)")
        }
        if let lastBackup = snapshot.data.lastBackupAt {
            lines.append("上次备份: \(dateText(lastBackup, format: "yyyy-MM-dd HH:mm", timeZone: timeZone))")
        } else {
            lines.append("上次备份: 从未")
        }
        if let migrated = snapshot.data.lastMigrationBackupAt {
            lines.append("上次迁移副本: \(dateText(migrated, format: "yyyy-MM-dd HH:mm", timeZone: timeZone))")
        } else {
            lines.append("上次迁移副本: 无")
        }

        if snapshot.recentErrors.isEmpty {
            lines.append("最近错误: 无")
        } else {
            lines.append("最近错误:")
            for (index, error) in snapshot.recentErrors.prefix(3).enumerated() {
                lines.append("  \(index + 1). \(LogSanitizer.sanitize(error))")
            }
        }

        lines.append("最近事件:")
        if snapshot.events.isEmpty {
            lines.append("  （无）")
        } else {
            let formatter = makeFormatter("HH:mm:ss", timeZone: timeZone)
            for event in snapshot.events {
                let message = LogSanitizer.sanitize(event.message)
                lines.append("  \(formatter.string(from: event.date))  \(event.category)  \(levelPrefix(event.level))\(message)")
            }
        }

        return lines.joined(separator: "\n")
    }

    private static func levelPrefix(_ level: LogLevel) -> String {
        switch level {
        case .info: return ""
        case .warning: return "[warn] "
        case .error: return "[error] "
        }
    }

    private static func dateText(_ date: Date, format: String, timeZone: TimeZone) -> String {
        makeFormatter(format, timeZone: timeZone).string(from: date)
    }

    private static func makeFormatter(_ format: String, timeZone: TimeZone) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.dateFormat = format
        return formatter
    }
}
