import SwiftUI

/// 根导航。L0 只有环境自检首页；L3 起替换为故事库。
struct RootView: View {
    var body: some View {
        NavigationStack {
            HomeView()
        }
    }
}

#Preview {
    RootView()
}
