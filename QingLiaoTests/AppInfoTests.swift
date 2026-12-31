import XCTest
@testable import QingLiao

final class AppInfoTests: XCTestCase {

    func testReadsAllFieldsFromInfoDictionary() {
        let info = AppInfo(infoDictionary: [
            "CFBundleDisplayName": "轻聊",
            "CFBundleShortVersionString": "0.1.0",
            "CFBundleVersion": "12",
            "GitSHA": "abc1234",
            "CFBundleIdentifier": "com.qingliao.roleplay"
        ])

        XCTAssertEqual(info.displayName, "轻聊")
        XCTAssertEqual(info.version, "0.1.0")
        XCTAssertEqual(info.build, "12")
        XCTAssertEqual(info.gitSHA, "abc1234")
        XCTAssertEqual(info.bundleID, "com.qingliao.roleplay")
        XCTAssertEqual(info.versionLine, "0.1.0 (build 12) · abc1234")
    }

    func testMissingFieldsFallBackToSafeDefaults() {
        let info = AppInfo(infoDictionary: [:], fallbackBundleID: "com.example.fallback")

        XCTAssertEqual(info.displayName, "轻聊")
        XCTAssertEqual(info.version, AppInfo.unknown)
        XCTAssertEqual(info.build, AppInfo.unknown)
        XCTAssertEqual(info.gitSHA, "local")
        XCTAssertEqual(info.bundleID, "com.example.fallback")
    }

    func testUnresolvedBuildPlaceholdersAreReplaced() {
        let info = AppInfo(infoDictionary: [
            "GitSHA": "$(GIT_SHA)",
            "CFBundleShortVersionString": "   ",
            "CFBundleIdentifier": "com.qingliao.roleplay"
        ])

        XCTAssertEqual(info.gitSHA, "local", "未解析的构建变量不能原样展示在界面")
        XCTAssertEqual(info.version, AppInfo.unknown, "空白值应回退为占位符")
    }

    func testDisplayNameFallsBackToBundleName() {
        let info = AppInfo(infoDictionary: ["CFBundleName": "QingLiao"])
        XCTAssertEqual(info.displayName, "QingLiao")
    }
}
