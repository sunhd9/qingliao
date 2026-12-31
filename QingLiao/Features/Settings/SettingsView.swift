import SwiftUI

/// 设置（L1）：API 与模型、提示词预设、诊断与日志、环境自检、关于。
struct SettingsView: View {
    let appInfo: AppInfo

    var body: some View {
        List {
            Section {
                NavigationLink {
                    ProvidersView()
                } label: {
                    Label("API 与模型", systemImage: "key.horizontal")
                }
                NavigationLink {
                    PresetsView()
                } label: {
                    Label("提示词预设", systemImage: "text.badge.checkmark")
                }
            } header: {
                Text("模型与提示词")
            } footer: {
                Text("服务商与模型只存在本机；API Key 只存在系统 Keychain，不写入数据库与备份。")
            }

            Section {
                NavigationLink {
                    DiagnosticsView(appInfo: appInfo)
                } label: {
                    Label("诊断与日志", systemImage: "stethoscope")
                }
                NavigationLink {
                    HomeView()
                } label: {
                    Label("环境自检", systemImage: "checkmark.shield")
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
