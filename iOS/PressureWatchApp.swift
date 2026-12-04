import SwiftUI

@main
struct PressureWatchApp: App {
    @StateObject private var vm = StressViewModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(vm)
                // 快捷指令 / 其他 App 通过 pressurewatch://ingest 写入读数
                .onOpenURL { url in
                    Task { await vm.handleIncomingURL(url) }
                }
                .task {
                    await vm.load()
                    await vm.refreshDiagnostics()
                    // 首次进入时准备本地通知（压力预警），失败不影响主流程
                    await StressAlertCenter.shared.prepare()
                }
        }
    }
}
