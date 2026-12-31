import Foundation

/// 应用自身的版本与身份信息，全部来自 Info.plist。
/// CI 通过构建参数注入：MARKETING_VERSION（级别版本）、CURRENT_PROJECT_VERSION（run number）、GIT_SHA（短 sha）。
struct AppInfo: Equatable, Sendable {
    static let unknown = "—"
    static let localSHA = "local"

    let displayName: String
    let version: String
    let build: String
    let gitSHA: String
    let bundleID: String

    /// 形如 `0.1.0 (build 12) · abc1234`；首页、关于页、诊断页与交接核对共用同一口径。
    var versionLine: String {
        "\(version) (build \(build)) · \(gitSHA)"
    }

    init(displayName: String, version: String, build: String, gitSHA: String, bundleID: String) {
        self.displayName = displayName
        self.version = version
        self.build = build
        self.gitSHA = gitSHA
        self.bundleID = bundleID
    }

    init(infoDictionary: [String: Any], fallbackBundleID: String? = nil) {
        func text(_ key: String) -> String? {
            guard let raw = infoDictionary[key] as? String else { return nil }
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }

        let rawSHA = text("GitSHA") ?? AppInfo.localSHA
        let sha = rawSHA.contains("$(") ? AppInfo.localSHA : rawSHA

        self.init(
            displayName: text("CFBundleDisplayName") ?? text("CFBundleName") ?? "轻聊",
            version: text("CFBundleShortVersionString") ?? AppInfo.unknown,
            build: text("CFBundleVersion") ?? AppInfo.unknown,
            gitSHA: sha,
            bundleID: text("CFBundleIdentifier") ?? fallbackBundleID ?? AppInfo.unknown
        )
    }

    static func current(bundle: Bundle = .main) -> AppInfo {
        AppInfo(infoDictionary: bundle.infoDictionary ?? [:], fallbackBundleID: bundle.bundleIdentifier)
    }
}
