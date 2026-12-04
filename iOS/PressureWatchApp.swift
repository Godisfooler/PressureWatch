import SwiftUI

@main
struct PressureWatchApp: App {
    @StateObject private var vm = StressViewModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(vm)
                .task {
                    await vm.load()
                    // 首次进入时准备本地通知（压力预警），失败不影响主流程
                    await StressAlertCenter.shared.prepare()
                }
        }
    }
}
