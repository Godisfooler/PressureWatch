import SwiftUI
import Charts

/// 仪表盘 —— 当前压力泡泡 + 分数环 + HRV/心率卡片 + 预测 + 快捷习惯入口。
struct DashboardView: View {
    @ObservedObject var vm: StressViewModel
    @Environment(\.colorScheme) private var scheme
    @State private var showingAddHabit = false
    @State private var showingBreathing = false
    @State private var showingReport = false
    @State private var showingSettings = false

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                header
                if let result = vm.currentResult {
                    bubbleSection(result: result)
                    metricsRow(result: result)
                    forecastCard
                    insightCard(result: result)
                }
                streakCard
                breathingEntry
                reportEntry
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
        .sheet(isPresented: $showingBreathing) {
            BreathingView(vm: vm)
        }
        .sheet(isPresented: $showingReport) {
            WeeklyReportView(vm: vm)
        }
        .sheet(isPresented: $showingSettings) {
            SettingsView(vm: vm)
        }
    }

    // MARK: - 头部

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
            VStack(alignment: .trailing, spacing: 6) {
                Button {
                    showingSettings = true
                } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.title3)
                        .foregroundColor(AppTheme.secondaryText(for: scheme))
                }
                Label(vm.usingRealData ? "真实数据" : "演示数据",
                      systemImage: vm.usingRealData ? "checkmark.circle.fill" : "info.circle")
                    .font(.caption2)
                    .foregroundColor(vm.usingRealData ? .green : .orange)
            }
        }
    }

    // MARK: - 当前状态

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

    // MARK: - 压力预测（接下来 3 小时）

    private var forecastCard: some View {
        let points = vm.forecast
        let current = vm.currentResult?.score ?? 0
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("压力预测", systemImage: "chart.line.uptrend.xyaxis")
                    .font(.headline)
                    .foregroundColor(AppTheme.primaryText(for: scheme))
                Spacer()
                if let first = points.first {
                    Text(trendText(current: current, next: first.score))
                        .font(.caption.weight(.semibold))
                        .foregroundColor(first.score > current + 3 ? .orange : (first.score < current - 3 ? .green : .secondary))
                }
            }

            if points.isEmpty {
                Text("样本还太少，多记录几次就能预测走向。")
                    .font(.caption)
                    .foregroundColor(AppTheme.secondaryText(for: scheme))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: 40)
            } else {
                Chart {
                    ForEach(points) { point in
                        BarMark(
                            x: .value("时间", point.date, unit: .hour),
                            y: .value("预测压力", point.score)
                        )
                        .foregroundStyle(point.level.color.opacity(0.75))
                        .cornerRadius(5)
                        .annotation(position: .top) {
                            Text("\(Int(point.score))")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundColor(AppTheme.secondaryText(for: scheme))
                        }
                    }
                    RuleMark(y: .value("当前", current))
                        .foregroundStyle(AppTheme.accent.opacity(0.6))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                }
                .frame(height: 110)
                .chartYScale(domain: 0...100)
                .chartXAxis {
                    AxisMarks(values: .stride(by: .hour)) { value in
                        AxisValueLabel(format: .dateTime.hour())
                            .foregroundStyle(.secondary)
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading, values: [0, 50, 100]) { _ in
                        AxisGridLine().foregroundStyle(.gray.opacity(0.18))
                        AxisValueLabel().foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(16)
        .background(AppTheme.card(for: scheme))
        .cornerRadius(20)
    }

    private func trendText(current: Double, next: Double) -> String {
        let diff = next - current
        if abs(diff) < 3 { return "接下来基本平稳" }
        return diff > 0 ? "1 小时内可能升 \(Int(diff)) 分" : "1 小时内预计降 \(Int(abs(diff))) 分"
    }

    // MARK: - 连续达标

    private var streakCard: some View {
        HStack(spacing: 14) {
            Image(systemName: vm.streak > 0 ? "flame.fill" : "leaf.fill")
                .font(.title2)
                .foregroundColor(.white)
                .frame(width: 44, height: 44)
                .background(
                    LinearGradient(
                        colors: vm.streak > 0
                            ? [Color(hex: 0xFF9F0A), Color(hex: 0xFF453A)]
                            : [Color(hex: 0x30D158), Color(hex: 0x0A84FF)],
                        startPoint: .topLeading, endPoint: .bottomTrailing)
                )
                .cornerRadius(12)

            VStack(alignment: .leading, spacing: 3) {
                Text(vm.streak > 0 ? "连续 \(vm.streak) 天保持放松" : "还没有连续达标记录")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(AppTheme.primaryText(for: scheme))
                Text("日均压力低于 \(vm.profile.streakThreshold) 分算达标，今天也保持住")
                    .font(.caption2)
                    .foregroundColor(AppTheme.secondaryText(for: scheme))
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(AppTheme.card(for: scheme))
        .cornerRadius(16)
    }

    // MARK: - 呼吸 / 报告入口

    private var breathingEntry: some View {
        Button {
            showingBreathing = true
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "wind")
                    .font(.title2)
                    .foregroundColor(.white)
                    .frame(width: 44, height: 44)
                    .background(LinearGradient(colors: [.green, .teal], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .cornerRadius(12)
                VStack(alignment: .leading, spacing: 4) {
                    Text("减压呼吸练习")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(AppTheme.primaryText(for: scheme))
                    Text("跟随泡泡节奏，1 分钟平复身心")
                        .font(.caption)
                        .foregroundColor(AppTheme.secondaryText(for: scheme))
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundColor(AppTheme.secondaryText(for: scheme))
            }
            .padding(14)
            .background(AppTheme.card(for: scheme))
            .cornerRadius(16)
        }
        .buttonStyle(.plain)
    }

    private var reportEntry: some View {
        let report = vm.makeReport(.week)
        return Button {
            showingReport = true
        } label: {
            HStack(spacing: 14) {
                Image(systemName: report.grade.symbol)
                    .font(.title2)
                    .foregroundColor(.white)
                    .frame(width: 44, height: 44)
                    .background(
                        LinearGradient(colors: [Color(hex: 0x7D5FFF), Color(hex: 0x4F8BFF)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                    )
                    .cornerRadius(12)

                VStack(alignment: .leading, spacing: 4) {
                    Text("本周压力报告")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(AppTheme.primaryText(for: scheme))
                    Text("\(report.grade.title) · 平均 \(Int(report.avgScore.rounded())) 分，可生成分享卡")
                        .font(.caption)
                        .foregroundColor(AppTheme.secondaryText(for: scheme))
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundColor(AppTheme.secondaryText(for: scheme))
            }
            .padding(14)
            .background(AppTheme.card(for: scheme))
            .cornerRadius(16)
        }
        .buttonStyle(.plain)
    }

    // MARK: - 今日习惯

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
            ProgressView(value: min(value / max(type.dailyGoal, 1), 1))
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
    @State private var moodNote = ""

    /// 情绪快捷选项：值 1-5，对应表情。
    private let moods: [(value: Double, emoji: String, label: String)] = [
        (1, "😞", "很差"), (2, "🙁", "较差"), (3, "😐", "一般"), (4, "🙂", "不错"), (5, "😄", "很好")
    ]

    var body: some View {
        NavigationView {
            Form {
                Picker("习惯", selection: $selectedType) {
                    ForEach(HabitType.allCases) { type in
                        Text("\(type.emoji) \(type.title)").tag(type)
                    }
                }

                // 情绪类型：显示表情快捷选择
                if selectedType == .mood {
                    Section("今天心情如何？") {
                        HStack(spacing: 12) {
                            ForEach(moods, id: \.value) { mood in
                                Button {
                                    value = mood.value
                                    moodNote = mood.label
                                } label: {
                                    VStack(spacing: 4) {
                                        Text(mood.emoji).font(.title2)
                                        Text(mood.label).font(.caption2)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(value == mood.value ? Color.accentColor.opacity(0.18) : Color.clear)
                                    .cornerRadius(10)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        TextField("备注（可选）", text: $moodNote)
                    }
                }

                if selectedType != .mood {
                    Stepper(value: $value, in: 0...max(24, selectedType.dailyGoal), step: 0.5) {
                        Text("数量：\(value, specifier: "%.1f") \(selectedType.unit)")
                    }
                }
            }
            .navigationTitle("记录习惯")
            .navigationBarItems(
                leading: Button("取消") { presentation.wrappedValue.dismiss() },
                trailing: Button("保存") {
                    vm.addHabit(selectedType, value: value, note: selectedType == .mood ? moodNote : nil)
                    presentation.wrappedValue.dismiss()
                }
            )
        }
    }
}
