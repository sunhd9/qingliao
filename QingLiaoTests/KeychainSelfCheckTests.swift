import XCTest
@testable import QingLiao

private final class InMemoryKeychainStore: KeychainStoring {
    var storage: [String: Data] = [:]
    var setError: KeychainError?
    var readError: KeychainError?
    var deleteError: KeychainError?
    var storedDataOverride: Data?

    func set(_ data: Data, account: String) throws {
        if let setError { throw setError }
        storage[account] = storedDataOverride ?? data
    }

    func data(account: String) throws -> Data? {
        if let readError { throw readError }
        return storage[account]
    }

    func delete(account: String) throws {
        if let deleteError { throw deleteError }
        storage.removeValue(forKey: account)
    }
}

final class KeychainSelfCheckTests: XCTestCase {

    func testPassingStoreReportsPassAndLeavesNoProbe() {
        let store = InMemoryKeychainStore()
        let check = KeychainSelfChecker.run(store: store)

        XCTAssertTrue(check.passed)
        XCTAssertEqual(check.write, .pass)
        XCTAssertEqual(check.read, .pass)
        XCTAssertEqual(check.delete, .pass)
        XCTAssertNil(check.failureDetail)
        XCTAssertEqual(check.summary, "PASS（写入 PASS / 读取 PASS / 删除 PASS）")
        XCTAssertNil(store.storage[KeychainSelfChecker.probeAccount], "自检探针必须清理干净")
    }

    func testExistingProbeIsCleanedBeforeCheck() {
        let store = InMemoryKeychainStore()
        store.storage[KeychainSelfChecker.probeAccount] = Data("stale".utf8)
        let check = KeychainSelfChecker.run(store: store)

        XCTAssertTrue(check.passed)
        XCTAssertNil(store.storage[KeychainSelfChecker.probeAccount])
    }

    func testWriteFailureIsReportedAndFailsOverall() {
        let store = InMemoryKeychainStore()
        store.setError = .unexpectedStatus(-34018)
        let check = KeychainSelfChecker.run(store: store)

        XCTAssertFalse(check.passed)
        XCTAssertEqual(check.write.label, "FAIL")
        XCTAssertEqual(check.read.label, "FAIL")
        XCTAssertEqual(check.delete, .pass)
        XCTAssertTrue(check.failureDetail?.contains("写入失败") ?? false)
        XCTAssertTrue(check.failureDetail?.contains("-34018") ?? false)
        XCTAssertTrue(check.summary.hasPrefix("FAIL"))
    }

    func testReadReturningNilIsDistinguishedFromReadError() {
        let store = InMemoryKeychainStore()
        store.storedDataOverride = Data()
        store.readError = nil
        // 写入后读出空 Data，与写入内容不一致。
        let mismatch = KeychainSelfChecker.run(store: store)
        XCTAssertFalse(mismatch.passed)
        XCTAssertEqual(mismatch.write, .pass)
        XCTAssertEqual(mismatch.read.label, "FAIL")
        XCTAssertTrue(mismatch.failureDetail?.contains("不一致") ?? false)

        // 写入后立刻读不到（nil）：提示重签/访问组变化的可能原因（R2）。
        let disappearingStore = DisappearingKeychainStore()
        let missing = KeychainSelfChecker.run(store: disappearingStore)
        XCTAssertFalse(missing.passed)
        XCTAssertEqual(missing.read.label, "FAIL")
        XCTAssertTrue(missing.failureDetail?.contains("无条目") ?? false)
    }

    func testReadErrorAndDeleteErrorFailOverall() {
        let readStore = InMemoryKeychainStore()
        readStore.readError = .unexpectedStatus(-25300)
        let readCheck = KeychainSelfChecker.run(store: readStore)
        XCTAssertFalse(readCheck.passed)
        XCTAssertTrue(readCheck.failureDetail?.contains("读取失败：OSStatus -25300") ?? false)

        let deleteStore = InMemoryKeychainStore()
        deleteStore.deleteError = .dataConversionFailed
        let deleteCheck = KeychainSelfChecker.run(store: deleteStore)
        XCTAssertFalse(deleteCheck.passed)
        XCTAssertEqual(deleteCheck.write, .pass)
        XCTAssertEqual(deleteCheck.read, .pass)
        XCTAssertTrue(deleteCheck.failureDetail?.contains("删除失败") ?? false)
    }
}

/// 模拟“写入成功但随后读不到”的存储（例如重签后访问组变化）。
private final class DisappearingKeychainStore: KeychainStoring {
    func set(_ data: Data, account: String) throws {}
    func data(account: String) throws -> Data? { nil }
    func delete(account: String) throws {}
}
