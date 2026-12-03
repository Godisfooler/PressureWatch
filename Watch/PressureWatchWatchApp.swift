import SwiftUI

@main
struct PressureWatchWatchApp: App {
    @StateObject private var vm = WatchViewModel()

    var body: some Scene {
        WindowGroup {
            WatchContentView()
                .environmentObject(vm)
        }
    }
}
