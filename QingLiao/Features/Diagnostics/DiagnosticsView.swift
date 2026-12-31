import SwiftUI
import UIKit

/// 诊断页（O1/O2，L0 起）：版本、环境、Keychain 自检、数据摘要占位、最近错误与最近事件。
/// 后续级别只在此结构上追加字段，不另起新入口（设置 → 诊断）。
struct DiagnosticsView: View {
    let appInfo: AppInfo
    @Environment(\.colorScheme) private var colorScheme
    @State private var device = DeviceEnvironment.current()
    @State private var keychainCheck: KeychainSelfCheck?
    @State private var events: [LogEvent] = []
    @State private var copied = false
    @State private var copyTick = 0
    @State private var copyTask: Task<Void, Never>?
    @State private var didLoad = false
    @State private var dataSummary: DiagnosticsDataSummary = .notEnabled
    @State private var recentErrors: [String] = []

    private let maxVisibleEvents = 50

    var body: some View {
        List {
            Section {
                PrimaryButton(
                    title: copied ? "已复制" : "复制诊断信息",
                    systemImage: copied ? "checkmark" : "doc.on.doc"
                ) {
                    copyDiagnostics()
                }
                .listRowInsets(EdgeInsets(top: Space.sm, leading: 0, bottom: Space.sm, trailing: 0))
                .listRowBackground(Color.clear)
            } footer: {
                Text("诊断信息不包含 API Key、Authorization 头或对话正文，可直接粘贴发给开发者。")
            }

            Section {
                InfoRow(title: "版本", value: appInfo.versionLine)
                InfoRow(title: "Bundle ID", value: appInfo.bundleID, monospaced: true)
                InfoRow(title: "系统", value: device.osLine)
                InfoRow(title: "外观", value: appearanceText)
            } header: {
                Text("应用")
            }

            Section {
                InfoRow(title: "Schema 版本", value: dataSummary.schemaVersion.map { "v\($0)" } ?? "尚未启用")
                InfoRow(title: "数据库大小", value: dataSummary.databaseSize ?? "—")
                InfoRow(title: "内容计数", value: dataSummary.counts ?? "—")
                InfoRow(
                    title: "上次备份",
                    value: dataSummary.lastBackupAt.map { DiagnosticsView.backupFormatter.string(from: $0) } ?? "从未",
                    tone: dataSummary.lastBackupAt == nil ? .warning : nil
                )
                InfoRow(
                    title: "上次迁移副本",
                    value: dataSummary.lastMigrationBackupAt.map { DiagnosticsView.backupFormatter.string(from: $0) } ?? "无"
                )
            } header: {
                Text("数据")
            }

            Section {
                if let check = keychainCheck {
                    InfoRow(
                        title: "Keychain 自检",
                        value: check.passed ? "PASS" : "FAIL",
                        tone: check.passed ? .success : .danger
                    )
                    if let detail = check.failureDetail {
                        Text(detail)
                            .font(QLFont.meta)
                            .foregroundStyle(Color.danger)
                    }
                } else {
                    InfoRow(title: "Keychain 自检", value: "检测中…")
                }
            } header: {
                Text("安全")
            }

            Section {
                if recentErrors.isEmpty {
                    InfoRow(title: "最近错误", value: "无")
                } else {
                    ForEach(Array(recentErrors.enumerated()), id: \.offset) { _, error in
                        Text(error)
                            .font(QLFont.meta)
                            .foregroundStyle(Color.danger)
                    }
                }
            } header: {
                Text("最近错误")
            }

            Section {
                eventsPanel
            } header: {
                Text("最近事件")
            } footer: {
                Text("仅保留本次启动最近 \(LogRing.defaultCapacity) 条，不落盘；不含 API Key 与对话正文。")
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.canvasParchment)
        .navigationTitle("诊断")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.success, trigger: copyTick)
        .task {
            await initialLoad()
        }
        .refreshable {
            await reload()
        }
        .onDisappear {
            copyTask?.cancel()
        }
    }

    private var appearanceText: String {
        colorScheme == .dark ? "深色" : "浅色"
    }

    private func initialLoad() async {
        guard !didLoad else { return }
        didLoad = true
        refresh()
    }

    private func reload() async {
        refresh()
    }

    @ViewBuilder
    private var eventsPanel: some View {
        if events.isEmpty {
            Text("暂无事件")
                .font(QLFont.secondaryBody)
                .foregroundStyle(Color.inkSecondary)
        } else {
            ScrollView {
                Text(LogRing.shared.format(events))
                    .font(QLFont.monoMeta)
                    .foregroundStyle(Color.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding(Space.md)
            }
            .frame(minHeight: 140, maxHeight: 320)
            .background(Color.panel, in: RoundedRectangle(cornerRadius: Radius.panel, style: .continuous))
            .listRowInsets(EdgeInsets(top: Space.xs, leading: Space.md, bottom: Space.xs, trailing: Space.md))
            .listRowBackground(Color.clear)
        }
    }

    private func refresh() {
        device = DeviceEnvironment.current()
        keychainCheck = KeychainSelfChecker.run(store: KeychainStore())
        events = Array(LogRing.shared.events.suffix(maxVisibleEvents))
        dataSummary = AppContainer.shared.diagnosticsDataSummary()
        recentErrors = AppContainer.shared.recentErrors
    }

    private static let backupFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter
    }()

    private func copyDiagnostics() {
        let check = keychainCheck ?? KeychainSelfChecker.run(store: KeychainStore())
        let snapshot = DiagnosticsSnapshot(
            generatedAt: Date(),
            app: appInfo,
            device: device,
            appearance: appearanceText,
            keychain: check,
            data: dataSummary,
            recentErrors: recentErrors,
            events: events
        )
        UIPasteboard.general.string = DiagnosticsReport.text(snapshot)

        copied = true
        copyTick += 1
        LogRing.shared.append(category: "diagnostics", message: "已复制诊断信息（\(events.count) 条事件）")
        events = Array(LogRing.shared.events.suffix(maxVisibleEvents))

        copyTask?.cancel()
        copyTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(Motion.toastDuration))
            guard !Task.isCancelled else { return }
            copied = false
        }
    }
}

#Preview {
    NavigationStack {
        DiagnosticsView(appInfo: AppInfo.current())
    }
}
