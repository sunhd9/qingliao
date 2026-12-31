import SwiftUI

/// 设置（L0 仅包含诊断与关于；API、预设、记忆、数据在后续级别加入）。
struct SettingsView: View {
    let appInfo: AppInfo

    var body: some View {
        List {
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
            } footer: {
                Text("轻聊 \(appInfo.versionLine)")
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.canvasParchment)
        .navigationTitle("设置")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NavigationStack {
        SettingsView(appInfo: AppInfo.current())
    }
}
