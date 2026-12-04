import SwiftUI

@main
struct PressureWatchApp: App {
    @StateObject private var vm = StressViewModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(vm)
                .onAppear { Task { await vm.load() } }
        }
    }
}
