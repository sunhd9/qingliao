import Foundation

/// 系统与机型信息。只读 ProcessInfo / uname，不读 UIDevice，便于测试与在任意线程调用。
struct DeviceEnvironment: Equatable, Sendable {
    let systemName: String
    let systemVersion: String
    let model: String
    let modelIdentifier: String

    /// 形如 `iOS 27.0 · iPhone18,1`。
    var osLine: String {
        "\(systemName) \(systemVersion) · \(modelIdentifier)"
    }

    /// 形如 `iPhone · iPhone18,1`。
    var modelLine: String {
        "\(model) · \(modelIdentifier)"
    }

    static func current() -> DeviceEnvironment {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        let versionText = version.patchVersion > 0
            ? "\(version.majorVersion).\(version.minorVersion).\(version.patchVersion)"
            : "\(version.majorVersion).\(version.minorVersion)"
        let identifier = machineIdentifier()
        let model = identifier.hasPrefix("iPhone") ? "iPhone" : "iOS 设备"
        return DeviceEnvironment(
            systemName: "iOS",
            systemVersion: versionText,
            model: model,
            modelIdentifier: identifier
        )
    }

    /// 硬件标识（如 iPhone18,1）；模拟器上返回运行架构。不返回用户自定义的设备名称。
    static func machineIdentifier() -> String {
        var info = utsname()
        _ = uname(&info)
        let bytes: [Int8] = Mirror(reflecting: info.machine).children.compactMap { $0.value as? Int8 }
        let characters: [Character] = bytes
            .prefix(while: { $0 != 0 })
            .map { Character(UnicodeScalar(UInt8(bitPattern: $0))) }
        let identifier = String(characters).trimmingCharacters(in: .whitespacesAndNewlines)
        return identifier.isEmpty ? "unknown" : identifier
    }
}
