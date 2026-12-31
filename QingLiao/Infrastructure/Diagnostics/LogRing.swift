import Foundation

enum LogLevel: String, Codable, Sendable {
    case info
    case warning
    case error
}

/// 一条日志事件：只在内存中保留，不落盘、不跨启动；message 在进入日志环前已脱敏并截断。
struct LogEvent: Identifiable, Equatable, Codable, Sendable {
    let id: UUID
    let date: Date
    let category: String
    let level: LogLevel
    let message: String
}

/// 日志脱敏（O2）：任何进入日志环或诊断文本的文本都必须先经过这里。
/// 覆盖：Authorization 头、Bearer 令牌、`sk-` 开头的 Key、JWT、`api_key=`/`token=`/`key=` 等键值、
/// URL 查询参数里的 Key、`x-api-key` 头。宁可多删，不可漏出。
enum LogSanitizer {
    private static let rules: [(regex: NSRegularExpression, template: String)] = {
        let rawRules: [(String, String)] = [
            (#"(?i)\bauthorization\s*[:=]\s*(?:bearer\s+)?[^\s,;]+"#, "Authorization: [REDACTED]"),
            (#"(?i)\bbearer\s+[A-Za-z0-9._\-]{3,}"#, "Bearer [REDACTED]"),
            (#"(?i)\bx-api-key\s*[:=]\s*[^\s,;]+"#, "x-api-key: [REDACTED]"),
            (#"\bsk-[A-Za-z0-9_\-]{4,}"#, "[REDACTED_KEY]"),
            (#"\beyJ[A-Za-z0-9_\-]{6,}\.[A-Za-z0-9_\-]{6,}\.[A-Za-z0-9_\-]{4,}"#, "[REDACTED_JWT]"),
            (#"(?i)\b(api[_-]?key|access[_-]?token|secret|password|passwd|token|key)\b(\s*[:=]\s*)[^\s,;&]+"#, "$1$2[REDACTED]"),
            (#"(?i)([?&](?:key|api_key|access_token|token)=)[^&\s]+"#, "$1[REDACTED]")
        ]
        return rawRules.compactMap { pattern, template in
            guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
            return (regex, template)
        }
    }()

    static func sanitize(_ text: String) -> String {
        var result = text
        for rule in rules {
            let range = NSRange(location: 0, length: (result as NSString).length)
            result = rule.regex.stringByReplacingMatches(
                in: result,
                options: [],
                range: range,
                withTemplate: rule.template
            )
        }
        return result
    }
}

/// 内存日志环（O2）：保留最近 `capacity`（默认 200）条事件，线程安全。
/// 约定：绝不写入 API Key、Authorization 头、完整 prompt、完整回复正文或用户消息内容。
final class LogRing: @unchecked Sendable {
    static let shared = LogRing()
    static let defaultCapacity = 200
    static let maxMessageLength = 400

    private let capacity: Int
    private let lock = NSLock()
    private var storage: [LogEvent] = []
    private let timeFormatter: DateFormatter

    init(capacity: Int = LogRing.defaultCapacity, timeZone: TimeZone = .current) {
        self.capacity = max(1, capacity)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.dateFormat = "HH:mm:ss"
        self.timeFormatter = formatter
    }

    func append(category: String, level: LogLevel = .info, message: String, date: Date = Date()) {
        let cleaned = LogRing.clip(LogSanitizer.sanitize(message))
        let event = LogEvent(id: UUID(), date: date, category: category, level: level, message: cleaned)

        lock.lock()
        storage.append(event)
        if storage.count > capacity {
            storage.removeFirst(storage.count - capacity)
        }
        lock.unlock()
    }

    /// 当前所有事件，按时间从旧到新。
    var events: [LogEvent] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }

    var count: Int {
        lock.lock()
        defer { lock.unlock() }
        return storage.count
    }

    func clear() {
        lock.lock()
        storage.removeAll()
        lock.unlock()
    }

    /// 每行格式：`12:03:21  chat  [error] 内容`（级别为 info 时不加前缀）。
    func format(_ events: [LogEvent]) -> String {
        lock.lock()
        defer { lock.unlock() }
        let lines = events.map { event in
            "\(timeFormatter.string(from: event.date))  \(event.category)  \(LogRing.levelPrefix(event.level))\(LogSanitizer.sanitize(event.message))"
        }
        return lines.joined(separator: "\n")
    }

    /// 最近 `limit` 条事件的纯文本。
    func formattedText(limit: Int = 50) -> String {
        let snapshot = events
        let safeLimit = max(0, limit)
        let recent = snapshot.count > safeLimit ? Array(snapshot.suffix(safeLimit)) : snapshot
        return format(recent)
    }

    private static func levelPrefix(_ level: LogLevel) -> String {
        switch level {
        case .info: return ""
        case .warning: return "[warn] "
        case .error: return "[error] "
        }
    }

    private static func clip(_ text: String) -> String {
        if text.count <= maxMessageLength { return text }
        return String(text.prefix(maxMessageLength)) + "…"
    }
}
