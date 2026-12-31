import Foundation

enum KeychainStepResult: Equatable, Sendable {
    case pass
    case fail(String)

    var label: String {
        switch self {
        case .pass: return "PASS"
        case .fail: return "FAIL"
        }
    }

    var isPass: Bool {
        self == .pass
    }

    var failureReason: String? {
        if case .fail(let reason) = self {
            return reason
        }
        return nil
    }
}

/// Keychain 自检结果（O1）：写入、读取、删除三步，只使用一条临时探针，不接触任何真实 Key。
struct KeychainSelfCheck: Equatable, Sendable {
    let write: KeychainStepResult
    let read: KeychainStepResult
    let delete: KeychainStepResult

    var passed: Bool {
        write.isPass && read.isPass && delete.isPass
    }

    /// 形如 `PASS（写入 PASS / 读取 PASS / 删除 PASS）`。
    var summary: String {
        let parts = ["写入 \(write.label)", "读取 \(read.label)", "删除 \(delete.label)"]
        return "\(passed ? "PASS" : "FAIL")（\(parts.joined(separator: " / "))）"
    }

    var failureDetail: String? {
        let reasons = [write.failureReason, read.failureReason, delete.failureReason].compactMap { $0 }
        return reasons.isEmpty ? nil : reasons.joined(separator: "；")
    }
}

enum KeychainSelfChecker {
    static let probeAccount = "diagnostics.selfcheck.probe"
    static let probePayload = Data("qingliao-keychain-probe-v1".utf8)

    static func run(store: KeychainStoring) -> KeychainSelfCheck {
        // 先清理可能残留的探针，避免上次异常退出影响判断。
        try? store.delete(account: probeAccount)

        let write: KeychainStepResult
        do {
            try store.set(probePayload, account: probeAccount)
            write = .pass
        } catch {
            write = .fail("写入失败：\(describe(error))")
        }

        let read: KeychainStepResult
        do {
            if let data = try store.data(account: probeAccount) {
                read = data == probePayload ? .pass : .fail("读取失败：内容与写入不一致")
            } else {
                read = .fail("读取失败：无条目（写入后立即丢失，可能由重新签名导致）")
            }
        } catch {
            read = .fail("读取失败：\(describe(error))")
        }

        let delete: KeychainStepResult
        do {
            try store.delete(account: probeAccount)
            delete = .pass
        } catch {
            delete = .fail("删除失败：\(describe(error))")
        }

        return KeychainSelfCheck(write: write, read: read, delete: delete)
    }

    private static func describe(_ error: Error) -> String {
        if let keychainError = error as? KeychainError {
            switch keychainError {
            case .unexpectedStatus(let status): return "OSStatus \(status)"
            case .dataConversionFailed: return "数据格式异常"
            }
        }
        return "\(error)"
    }
}
