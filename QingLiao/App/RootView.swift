import SwiftUI

/// 根导航（L1 起）：故事库。数据库不可用时给出明确错误页而不是白屏。
struct RootView: View {
    @EnvironmentObject private var container: AppContainer

    var body: some View {
        NavigationStack {
            if container.database != nil {
                StoryLibraryView()
            } else {
                ContentUnavailableView {
                    Label("数据库未能打开", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(container.startupError ?? "未知错误。请重启应用；若仍失败，请把此信息发回。")
                }
            }
        }
    }
}

#Preview {
    RootView()
        .environmentObject(AppContainer.shared)
}
