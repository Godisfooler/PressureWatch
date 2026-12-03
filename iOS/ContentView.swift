import SwiftUI

/// 主导航 —— 三个 Tab：仪表盘 / 趋势 / 习惯。
struct ContentView: View {
    @EnvironmentObject var vm: StressViewModel
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        TabView {
            DashboardView(vm: vm)
                .tabItem { Label("仪表盘", systemImage: "gauge.with.dots.needle.33percent") }

            TrendsView(vm: vm)
                .tabItem { Label("趋势", systemImage: "chart.xyaxis.line") }

            HabitsView(vm: vm)
                .tabItem { Label("习惯", systemImage: "checkmark.circle") }
        }
        .accentColor(AppTheme.accent)
        .onAppear {
            if vm.isLoading { vm.load() }
        }
    }
}
