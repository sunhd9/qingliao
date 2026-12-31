import XCTest
@testable import QingLiao

private final class PassingKeychainStore: KeychainStoring {
    private var storage: [String: Data] = [:]
    func set(_ data: Data, account: String) throws { storage[account] = data }
    func data(account: String) throws -> Data? { storage[account] }
    func delete(account: String) throws { storage.removeValue(forKey: account) }
}

final class DiagnosticsReportTests: XCTestCase {

    private let utc = TimeZone(identifier: "UTC")!

    private func fixedDate() -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = utc
        return calendar.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 12, minute: 3, second: 21))!
    }

    private func makeAppInfo() -> AppInfo {
        AppInfo(infoDictionary: [
            "CFBundleDisplayName": "轻聊",
            "CFBundleShortVersionString": "0.1.0",
            "CFBundleVersion": "12",
            "GitSHA": "abc1234",
            "CFBundleIdentifier": "com.qingliao.roleplay"
        ])
    }

    func testReportContainsRequiredDiagnosticFields() {
        let date = fixedDate()
        let check = KeychainSelfChecker.run(store: PassingKeychainStore())
        let snapshot = DiagnosticsSnapshot(
            generatedAt: date,
            app: makeAppInfo(),
            device: DeviceEnvironment(systemName: "iOS", systemVersion: "27.0", model: "iPhone", modelIdentifier: "iPhone18,1"),
            appearance: "浅色",
            keychain: check
        )

        let text = DiagnosticsReport.text(snapshot, timeZone: utc)

        XCTAssertTrue(text.hasPrefix("轻聊 诊断信息"), text)
        XCTAssertTrue(text.contains("生成时间: 2026-12-28 12:03:21"), text)
        XCTAssertTrue(text.contains("应用: 轻聊 0.1.0 (build 12) · abc1234"), text)
        XCTAssertTrue(text.contains("Bundle ID: com.qingliao.roleplay"), text)
        XCTAssertTrue(text.contains("系统: iOS 27.0 · iPhone18,1"), text)
        XCTAssertTrue(text.contains("外观: 浅色"), text)
        XCTAssertTrue(text.contains("Keychain 自检: PASS（写入 PASS / 读取 PASS / 删除 PASS）"), text)
        XCTAssertTrue(text.contains("数据库: 尚未启用（L1 引入）"), text)
        XCTAssertTrue(text.contains("上次备份: 从未"), text)
        XCTAssertTrue(text.contains("最近错误: 无"), text)
    }

    func testReportNeverLeaksSecretsEvenFromRawEventsAndErrors() {
        let jwt = "eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.SflKxwRJSMeKKF2QT4fwpMeJf36POk6yJV_adQssw5c"
        let rawEvent = LogEvent(
            id: UUID(),
            date: fixedDate(),
            category: "http",
            level: .error,
            message: "Authorization: Bearer sk-test-leak api_key=verysecret123 \(jwt)"
        )
        let snapshot = DiagnosticsSnapshot(
            generatedAt: fixedDate(),
            app: makeAppInfo(),
            device: DeviceEnvironment(systemName: "iOS", systemVersion: "27.0", model: "iPhone", modelIdentifier: "iPhone18,1"),
            appearance: "深色",
            keychain: KeychainSelfChecker.run(store: PassingKeychainStore()),
            recentErrors: ["401 Authorization: Bearer sk-error-leak"],
            events: [rawEvent]
        )

        let text = DiagnosticsReport.text(snapshot, timeZone: utc)

        XCTAssertFalse(text.contains("sk-test-leak"), text)
        XCTAssertFalse(text.contains("sk-error-leak"), text)
        XCTAssertFalse(text.contains("verysecret123"), text)
        XCTAssertFalse(text.contains("eyJhbGciOiJIUzI1NiJ9"), text)
        XCTAssertTrue(text.contains("12:03:21  http  [error]"), text)
        XCTAssertTrue(text.contains("401 Authorization: [REDACTED]"), text)
    }

    func testFailedKeychainCheckAddsDetailLine() {
        let failing = KeychainSelfCheck(
            write: .fail("写入失败：OSStatus -34018"),
            read: .fail("读取失败：无条目"),
            delete: .pass
        )
        let snapshot = DiagnosticsSnapshot(
            generatedAt: fixedDate(),
            app: makeAppInfo(),
            device: DeviceEnvironment(systemName: "iOS", systemVersion: "27.0", model: "iPhone", modelIdentifier: "iPhone18,1"),
            appearance: "浅色",
            keychain: failing
        )

        let text = DiagnosticsReport.text(snapshot, timeZone: utc)
        XCTAssertTrue(text.contains("Keychain 自检: FAIL（写入 FAIL / 读取 FAIL / 删除 PASS）"), text)
        XCTAssertTrue(text.contains("Keychain 详情: 写入失败：OSStatus -34018；读取失败：无条目"), text)
    }

    func testDataSummaryWithValuesIsRendered() {
        var data = DiagnosticsDataSummary()
        data.schemaVersion = "3"
        data.databaseSize = "128 KB"
        data.counts = "故事卡 2 · 会话 1 · 消息 42"
        data.lastBackupAt = fixedDate()
        data.lastMigrationBackupAt = fixedDate()
        let snapshot = DiagnosticsSnapshot(
            generatedAt: fixedDate(),
            app: makeAppInfo(),
            device: DeviceEnvironment(systemName: "iOS", systemVersion: "27.0", model: "iPhone", modelIdentifier: "iPhone18,1"),
            appearance: "浅色",
            keychain: KeychainSelfChecker.run(store: PassingKeychainStore()),
            data: data
        )

        let text = DiagnosticsReport.text(snapshot, timeZone: utc)
        XCTAssertTrue(text.contains("数据库: schema 3 · 128 KB"), text)
        XCTAssertTrue(text.contains("数据计数: 故事卡 2 · 会话 1 · 消息 42"), text)
        XCTAssertTrue(text.contains("上次备份: 2026-12-28 12:03"), text)
        XCTAssertTrue(text.contains("上次迁移副本: 2026-12-28 12:03"), text)
    }
}
