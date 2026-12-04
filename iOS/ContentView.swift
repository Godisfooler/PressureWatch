import SwiftUI

/// 主导航 —— 对标 StressWatch 的完整功能布局。
struct ContentView: View {
    @EnvironmentObject var vm: StressViewModel
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        TabView {
            DashboardView(vm: vm)
                .tabItem { Label("仪表盘", systemImage: "gauge.with.dots.needle.33percent") }

            TrendsView(vm: vm)
                .tabItem { Label("趋势", systemImage: "chart.xyaxis.line") }

            HealthView(vm: vm)
                .tabItem { Label("健康", systemImage: "heart.text.square") }

            AIInsightsView(vm: vm)
                .tabItem { Label("AI 教练", systemImage: "sparkles") }

            HabitsView(vm: vm)
                .tabItem { Label("习惯", systemImage: "checkmark.circle") }
        }
        .accentColor(AppTheme.accent)
    }
}
