import SwiftUI

/// 关于页：版本/build/短 sha 与 CI 注入值一致（O4），并说明隐私与许可。
struct AboutView: View {
    let appInfo: AppInfo

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text(appInfo.displayName)
                        .font(QLFont.pageTitle)
                        .foregroundStyle(Color.ink)
                    Text("本地优先的 AI 角色扮演对话")
                        .font(QLFont.secondaryBody)
                        .foregroundStyle(Color.inkSecondary)
                    Text(appInfo.versionLine)
                        .font(QLFont.meta)
                        .foregroundStyle(Color.inkSecondary)
                        .padding(.top, Space.xxs)
                }
                .padding(.vertical, Space.xs)
            }
            .listRowBackground(Color.clear)

            Section {
                InfoRow(title: "版本", value: appInfo.version, monospaced: true)
                InfoRow(title: "Build", value: appInfo.build, monospaced: true)
                InfoRow(title: "Git SHA", value: appInfo.gitSHA, monospaced: true)
                InfoRow(title: "Bundle ID", value: appInfo.bundleID, monospaced: true)
            } header: {
                Text("版本信息")
            }

            Section {
                Text("所有故事、对话与设置只保存在本机；无账号、无遥测。API Key 仅保存在系统钥匙串中，不写入数据库、备份或日志。")
                    .font(QLFont.secondaryBody)
                    .foregroundStyle(Color.ink)
            } header: {
                Text("隐私")
            }

            Section {
                InfoRow(title: "许可证", value: "MIT License")
            } header: {
                Text("许可")
            } footer: {
                Text("Copyright (c) 2026 QingLiao contributors")
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.canvasParchment)
        .navigationTitle("关于")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NavigationStack {
        AboutView(appInfo: AppInfo.current())
    }
}
