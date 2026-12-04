import SwiftUI

/// 仪表盘 —— 当前压力泡泡 + 分数环 + HRV/心率卡片 + 快捷习惯入口。
struct DashboardView: View {
    @ObservedObject var vm: StressViewModel
    @Environment(\.colorScheme) private var scheme
    @State private var showingAddHabit = false

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                header
                if let result = vm.currentResult {
                    bubbleSection(result: result)
                    metricsRow(result: result)
                    insightCard(result: result)
                }
                quickHabits
                Spacer(minLength: 20)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
        }
        .background(AppTheme.background(for: scheme).ignoresSafeArea())
        .sheet(isPresented: $showingAddHabit) {
            AddHabitSheet(vm: vm)
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text("压力仪表盘")
                    .font(.largeTitle.bold())
                    .foregroundColor(AppTheme.primaryText(for: scheme))
                Text("读懂身体的信号")
                    .font(.subheadline)
                    .foregroundColor(AppTheme.secondaryText(for: scheme))
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                Image(systemName: vm.usingRealData ? "waveform.path.ecg" : "waveform.path.ecg")
                    .font(.title2)
                    .foregroundColor(AppTheme.accent)
                Label(vm.usingRealData ? "真实数据" : "演示数据",
                      systemImage: vm.usingRealData ? "checkmark.circle.fill" : "info.circle")
                    .font(.caption2)
                    .foregroundColor(vm.usingRealData ? .green : .orange)
            }
        }
    }

    private func bubbleSection(result: StressResult) -> some View {
        VStack(spacing: 16) {
            StressBubble(level: result.level, size: 190)
            HStack(spacing: 28) {
                StressGauge(score: result.score, level: result.level, size: 116)
                VStack(alignment: .leading, spacing: 10) {
                    Text(result.level.message)
                        .font(.subheadline)
                        .foregroundColor(AppTheme.secondaryText(for: scheme))
                        .fixedSize(horizontal: false, vertical: true)
                    Text("更新于 \(relativeTime(vm.currentSample?.timestamp ?? Date()))")
                        .font(.caption)
                        .foregroundColor(AppTheme.secondaryText(for: scheme))
                }
            }
            .frame(maxWidth: .infinity)
        }
        .padding(20)
        .background(AppTheme.card(for: scheme))
        .cornerRadius(24)
        .shadow(color: .black.opacity(0.06), radius: 12, y: 4)
    }

    private func metricsRow(result: StressResult) -> some View {
        HStack(spacing: 14) {
            MetricCard(
                title: "HRV",
                value: String(format: "%.0f", result.hrv),
                unit: "ms",
                delta: result.hrvZ,
                higherIsBetter: true,
                color: .green
            )
            MetricCard(
                title: "静息心率",
                value: String(format: "%.0f", result.restingHR),
                unit: "bpm",
                delta: result.hrZ,
                higherIsBetter: false,
                color: .blue
            )
        }
    }

    private func insightCard(result: StressResult) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "sparkles")
                .foregroundColor(AppTheme.accent)
            Text("HRV \(result.hrvZ < 0 ? "低于" : "高于")基线 \(abs(result.hrvZ), specifier: "%.1f") 个标准差，心率 \(result.hrZ > 0 ? "高于" : "低于")基线 \(abs(result.hrZ), specifier: "%.1f") 个。")
                .font(.footnote)
                .foregroundColor(AppTheme.secondaryText(for: scheme))
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppTheme.card(for: scheme))
        .cornerRadius(16)
    }

    private var quickHabits: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("今日习惯")
                    .font(.headline)
                    .foregroundColor(AppTheme.primaryText(for: scheme))
                Spacer()
                Button { showingAddHabit = true } label: {
                    Image(systemName: "plus.circle.fill")
                        .foregroundColor(AppTheme.accent)
                }
            }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                ForEach(HabitType.allCases) { type in
                    HabitProgressCard(type: type, value: vm.todayTotal(for: type))
                }
            }
        }
    }

    private func relativeTime(_ date: Date) -> String {
        let mins = Int(Date().timeIntervalSince(date) / 60)
        if mins < 1 { return "刚刚" }
        if mins < 60 { return "\(mins) 分钟前" }
        return "\(mins / 60) 小时前"
    }
}

/// 单个指标卡片。
struct MetricCard: View {
    let title: String
    let value: String
    let unit: String
    let delta: Double
    let higherIsBetter: Bool
    let color: Color
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.caption)
                .foregroundColor(AppTheme.secondaryText(for: scheme))
            HStack(alignment: .lastTextBaseline, spacing: 4) {
                Text(value)
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundColor(AppTheme.primaryText(for: scheme))
                Text(unit)
                    .font(.caption)
                    .foregroundColor(AppTheme.secondaryText(for: scheme))
            }
            HStack(spacing: 4) {
                Image(systemName: delta >= 0 ? "arrow.up.right" : "arrow.down.right")
                Text(String(format: "%.1fσ %@", abs(delta), trendText))
                    .font(.caption2)
            }
            .foregroundColor(deltaColor)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppTheme.card(for: scheme))
        .cornerRadius(18)
    }

    private var trendText: String {
        let good = higherIsBetter ? delta >= 0 : delta <= 0
        return good ? "优于基线" : "低于基线"
    }

    private var deltaColor: Color {
        let good = higherIsBetter ? delta >= 0 : delta <= 0
        return good ? .green : .orange
    }
}

/// 习惯进度卡片。
struct HabitProgressCard: View {
    let type: HabitType
    let value: Double
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(type.emoji).font(.title2)
                Spacer()
                Text("\(Int(value))/\(Int(type.dailyGoal))")
                    .font(.caption)
                    .foregroundColor(AppTheme.secondaryText(for: scheme))
            }
            Text(type.title)
                .font(.subheadline.weight(.medium))
                .foregroundColor(AppTheme.primaryText(for: scheme))
            ProgressView(value: min(value / type.dailyGoal, 1))
                .tint(Color(hex: type.colorHex))
        }
        .padding(14)
        .background(AppTheme.card(for: scheme))
        .cornerRadius(16)
    }
}

/// 添加习惯记录弹窗。
struct AddHabitSheet: View {
    @ObservedObject var vm: StressViewModel
    @Environment(\.presentationMode) private var presentation
    @State private var selectedType: HabitType = .water
    @State private var value: Double = 1

    var body: some View {
        NavigationView {
            Form {
                Picker("习惯", selection: $selectedType) {
                    ForEach(HabitType.allCases) { type in
                        Text("\(type.emoji) \(type.title)").tag(type)
                    }
                }
                Stepper(value: $value, in: 0...24, step: 0.5) {
                    Text("数量：\(value, specifier: "%.1f") \(selectedType.unit)")
                }
            }
            .navigationTitle("记录习惯")
            .navigationBarItems(
                leading: Button("取消") { presentation.wrappedValue.dismiss() },
                trailing: Button("保存") {
                    vm.addHabit(selectedType, value: value)
                    presentation.wrappedValue.dismiss()
                }
            )
        }
    }
}
