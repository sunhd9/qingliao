import SwiftUI

/// L0 首页：环境自检。证明签名链路、版本注入、Keychain 与诊断入口在真机可用。
struct HomeView: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var appInfo = AppInfo.current()
    @State private var device = DeviceEnvironment.current()
    @State private var keychainCheck: KeychainSelfCheck?
    @State private var didRunInitialCheck = false

    var body: some View {
        List {
            Section {
                InfoRow(title: "应用", value: appInfo.versionLine)
                InfoRow(title: "Bundle ID", value: appInfo.bundleID, monospaced: true)
                InfoRow(title: "系统", value: "\(device.systemName) \(device.systemVersion)")
                InfoRow(title: "机型", value: device.modelLine, monospaced: true)
                InfoRow(title: "外观", value: appearanceText)
            } header: {
                Text("环境自检")
            }

            Section {
                if let check = keychainCheck {
                    InfoRow(
                        title: "Keychain",
                        value: check.passed ? "PASS" : "FAIL",
                        tone: check.passed ? .success : .danger
                    )
                    Button {
                        runSelfCheck()
                    } label: {
                        Label("重新运行自检", systemImage: "arrow.clockwise")
                            .font(QLFont.body)
                    }
                } else {
                    InfoRow(title: "Keychain", value: "检测中…")
                }
            } header: {
                Text("Keychain 自检")
            } footer: {
                if let check = keychainCheck, let detail = check.failureDetail {
                    Text("\(check.summary) · \(detail)")
                        .foregroundStyle(Color.danger)
                } else {
                    Text("写入、读取并删除一条临时探针；不读取、不涉及任何 API Key。")
                }
            }

            Section {
                NavigationLink {
                    DiagnosticsView(appInfo: appInfo)
                } label: {
                    Label("诊断与日志", systemImage: "stethoscope")
                }
                NavigationLink {
                    AboutView(appInfo: appInfo)
                } label: {
                    Label("关于轻聊", systemImage: "info.circle")
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.canvasParchment)
        .navigationTitle("轻聊")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    SettingsView(appInfo: appInfo)
                } label: {
                    Image(systemName: "gearshape")
                }
                .accessibilityLabel("设置")
            }
        }
        .task {
            await runInitialSelfCheck()
        }
    }

    private var appearanceText: String {
        colorScheme == .dark ? "深色" : "浅色"
    }

    /// 首次进入时运行一次；通过 async 包装，避免 `.task` 闭包与主线程隔离产生歧义。
    private func runInitialSelfCheck() async {
        guard !didRunInitialCheck else { return }
        didRunInitialCheck = true
        runSelfCheck()
    }

    private func runSelfCheck() {
        let check = KeychainSelfChecker.run(store: KeychainStore())
        keychainCheck = check
        LogRing.shared.append(
            category: "keychain",
            level: check.passed ? .info : .error,
            message: "自检 \(check.summary)"
        )
    }
}

#Preview {
    NavigationStack {
        HomeView()
    }
}
