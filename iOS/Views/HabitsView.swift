import SwiftUI
import Charts

/// 习惯追踪页 —— 各类习惯的 7 日柱状图 + 今日合计 + 记录入口。
struct HabitsView: View {
    @ObservedObject var vm: StressViewModel
    @Environment(\.colorScheme) private var scheme
    @State private var showingAdd = false

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                header
                ForEach(HabitType.allCases) { type in
                    habitSection(type)
                }
                Spacer(minLength: 20)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
        }
        .background(AppTheme.background(for: scheme).ignoresSafeArea())
        .sheet(isPresented: $showingAdd) { AddHabitSheet(vm: vm) }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text("习惯追踪")
                    .font(.largeTitle.bold())
                    .foregroundColor(AppTheme.primaryText(for: scheme))
                Text("小习惯，慢慢来")
                    .font(.subheadline)
                    .foregroundColor(AppTheme.secondaryText(for: scheme))
            }
            Spacer()
            Button { showingAdd = true } label: {
                Image(systemName: "plus.circle.fill")
                    .font(.title2)
                    .foregroundColor(AppTheme.accent)
            }
        }
    }

    private func habitSection(_ type: HabitType) -> some View {
        let entries = last7Days(for: type)
        let color = Color(hex: type.colorHex)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(type.emoji).font(.title2)
                VStack(alignment: .leading, spacing: 2) {
                    Text(type.title)
                        .font(.headline)
                        .foregroundColor(AppTheme.primaryText(for: scheme))
                    Text("目标 \(Int(type.dailyGoal)) \(type.unit)/天")
                        .font(.caption)
                        .foregroundColor(AppTheme.secondaryText(for: scheme))
                }
                Spacer()
                Text("今日 \(Int(vm.todayTotal(for: type)))")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(color)
            }

            Chart {
                ForEach(Array(entries.enumerated()), id: \.offset) { _, entry in
                    BarMark(
                        x: .value("日期", entry.label),
                        y: .value("数值", entry.value)
                    )
                    .foregroundStyle(color.opacity(0.8))
                    .cornerRadius(5)
                }
                RuleMark(y: .value("目标", type.dailyGoal))
                    .foregroundStyle(.orange.opacity(0.6))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
            }
            .frame(height: 110)
            .chartYAxis { AxisMarks(position: .leading) }
        }
        .padding(16)
        .background(AppTheme.card(for: scheme))
        .cornerRadius(18)
    }

    /// 过去 7 天该习惯的合计（含今日）。
    private func last7Days(for type: HabitType) -> [(label: String, value: Double, date: Date)] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        return (0..<7).reversed().map { offset in
            let day = calendar.date(byAdding: .day, value: -offset, to: today) ?? today
            let next = calendar.date(byAdding: .day, value: 1, to: day) ?? day
            let total = vm.habits
                .filter { $0.type == type && $0.date >= day && $0.date < next }
                .reduce(0) { $0 + $1.value }
            let label = offset == 0 ? "今" : "\(calendar.component(.day, from: day))"
            return (label, total, day)
        }
    }
}
