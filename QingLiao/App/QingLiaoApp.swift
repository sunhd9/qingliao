import SwiftUI

@main
struct QingLiaoApp: App {

    init() {
        let info = AppInfo.current()
        LogRing.shared.append(
            category: "app",
            message: "启动 \(info.versionLine) · \(info.bundleID)"
        )
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(AppContainer.shared)
        }
    }
}
