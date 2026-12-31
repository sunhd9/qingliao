import XCTest
@testable import QingLiao

final class LogRingTests: XCTestCase {

    private let utc = TimeZone(identifier: "UTC")!

    // MARK: - 脱敏

    func testSanitizerRedactsAuthorizationHeader() {
        let output = LogSanitizer.sanitize("Authorization: Bearer sk-test-123456")
        XCTAssertFalse(output.contains("sk-test-123456"), output)
        XCTAssertTrue(output.contains("Authorization: [REDACTED]"), output)
    }

    func testSanitizerRedactsBareBearerToken() {
        let output = LogSanitizer.sanitize("header Bearer abcDEF123456 was sent")
        XCTAssertFalse(output.contains("abcDEF123456"), output)
        XCTAssertTrue(output.contains("Bearer [REDACTED]"), output)
    }

    func testSanitizerRedactsSkKeys() {
        let output = LogSanitizer.sanitize("used sk-test and sk-proj-ABCDEF123456 to call /models")
        XCTAssertFalse(output.contains("sk-test"), output)
        XCTAssertFalse(output.contains("sk-proj"), output)
        XCTAssertEqual(output.components(separatedBy: "[REDACTED_KEY]").count - 1, 2, output)
    }

    func testSanitizerRedactsKeyValuePairsAndQueryParameters() {
        let output = LogSanitizer.sanitize("GET /v1?api_key=secret123&x=1 api_key=abc987 password: hunter2 token: t0ken access_token=zzz999")
        XCTAssertFalse(output.contains("secret123"), output)
        XCTAssertFalse(output.contains("abc987"), output)
        XCTAssertFalse(output.contains("hunter2"), output)
        XCTAssertFalse(output.contains("t0ken"), output)
        XCTAssertFalse(output.contains("zzz999"), output)
    }

    func testSanitizerRedactsXApiKeyHeaderAndJWT() {
        let jwt = "eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.SflKxwRJSMeKKF2QT4fwpMeJf36POk6yJV_adQssw5c"
        let output = LogSanitizer.sanitize("x-api-key: my-secret-value jwt=\(jwt)")
        XCTAssertFalse(output.contains("my-secret-value"), output)
        XCTAssertFalse(output.contains("eyJhbGciOiJIUzI1NiJ9"), output)
        XCTAssertTrue(output.contains("[REDACTED_JWT]"), output)
    }

    // MARK: - 日志环

    func testDefaultCapacityIs200() {
        XCTAssertEqual(LogRing.defaultCapacity, 200)
    }

    func testRingKeepsOnlyMostRecentEvents() {
        let ring = LogRing(capacity: 3, timeZone: utc)
        for index in 0..<5 {
            ring.append(category: "test", message: "event-\(index)")
        }
        XCTAssertEqual(ring.events.map(\.message), ["event-2", "event-3", "event-4"])
        XCTAssertEqual(ring.count, 3)
    }

    func testRingDefaultCapacityTrimsTo200() {
        let ring = LogRing(timeZone: utc)
        for index in 0..<205 {
            ring.append(category: "test", message: "e\(index)")
        }
        XCTAssertEqual(ring.count, 200)
        XCTAssertEqual(ring.events.first?.message, "e5")
        XCTAssertEqual(ring.events.last?.message, "e204")
    }

    func testAppendSanitizesBeforeStoringAndFormatting() {
        let ring = LogRing(timeZone: utc)
        ring.append(category: "http", level: .error, message: "Authorization: Bearer sk-test failed")
        XCTAssertEqual(ring.events.count, 1)
        XCTAssertFalse(ring.events[0].message.contains("sk-test"))
        XCTAssertFalse(ring.formattedText().contains("sk-test"))
    }

    func testAppendClipsOverlongMessages() {
        let ring = LogRing(timeZone: utc)
        let longMessage = String(repeating: "字", count: 1000)
        ring.append(category: "chat", message: longMessage)
        XCTAssertEqual(ring.events[0].message.count, LogRing.maxMessageLength + 1)
        XCTAssertTrue(ring.events[0].message.hasSuffix("…"))
    }

    // MARK: - 格式化（固定时钟，O10）

    func testFormattedTextUsesInjectedClockAndTimeZone() {
        let ring = LogRing(capacity: 10, timeZone: utc)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = utc
        let date = calendar.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 12, minute: 3, second: 21))!
        ring.append(category: "chat", message: "ok", date: date)

        let text = ring.formattedText(limit: 50)
        XCTAssertEqual(text, "12:03:21  chat  ok")
    }

    func testFormattedTextAddsLevelPrefixForNonInfoLevels() {
        let ring = LogRing(capacity: 10, timeZone: utc)
        let date = Date(timeIntervalSince1970: 0)
        ring.append(category: "http", level: .warning, message: "retry", date: date)
        ring.append(category: "http", level: .error, message: "failed", date: date)

        let lines = ring.formattedText(limit: 10).components(separatedBy: "\n")
        XCTAssertEqual(lines[0], "00:00:00  http  [warn] retry")
        XCTAssertEqual(lines[1], "00:00:00  http  [error] failed")
    }

    func testFormattedTextLimitReturnsMostRecentLines() {
        let ring = LogRing(capacity: 10, timeZone: utc)
        let date = Date(timeIntervalSince1970: 0)
        for index in 0..<5 {
            ring.append(category: "c", message: "m\(index)", date: date)
        }
        let lines = ring.formattedText(limit: 2).components(separatedBy: "\n")
        XCTAssertEqual(lines.count, 2)
        XCTAssertTrue(lines[0].hasSuffix("m3"))
        XCTAssertTrue(lines[1].hasSuffix("m4"))
    }

    func testClearRemovesAllEvents() {
        let ring = LogRing(timeZone: utc)
        ring.append(category: "c", message: "m")
        ring.clear()
        XCTAssertTrue(ring.events.isEmpty)
        XCTAssertEqual(ring.formattedText(), "")
    }
}
