import SwiftUI
import Charts

/// 趋势页 —— 压力曲线 + HRV + 月历热力图 + 日内节律 + 指标相关性。
///
/// 这一页对应 StressWatch 里最「值钱」的部分：不是看今天多少分，
/// 而是看清自己的压力节律、和哪些生活方式真正相关。
struct TrendsView: View {
    @ObservedObject var vm: StressViewModel
    @Environment(\.colorScheme) private var scheme

    @State private var monthOffset = 0

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                header

                Picker("周期", selection: $vm.selectedPeriod) {
                    ForEach(TrendPeriod.allCases) { period in
                        Text(period.rawValue).tag(period)
                    }
                }
                .pickerStyle(.segmented)

                pressureChart
                hrvChart
                calendarHeatmap
                hourlyRhythm
                weekdayRhythm
                if !vm.correlations.isEmpty {
                    correlationCard
                }
                summaryCards
                Spacer(minLength: 20)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
        }
        .background(AppTheme.background(for: scheme).ignoresSafeArea())
    }

    // MARK: - 头部

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text("压力趋势")
                    .font(.largeTitle.bold())
                    .foregroundColor(AppTheme.primaryText(for: scheme))
                Text("看清压力的变化节奏")
                    .font(.subheadline)
                    .foregroundColor(AppTheme.secondaryText(for: scheme))
            }
            Spacer()
        }
    }

    // MARK: - 压力曲线

    private var pressureChart: some View {
        let forecast = vm.selectedPeriod == .day ? vm.forecast : []
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("压力分数走势")
                    .font(.headline)
                    .foregroundColor(AppTheme.primaryText(for: scheme))
                Spacer()
                if !forecast.isEmpty {
                    HStack(spacing: 4) {
                        Capsule().fill(AppTheme.accent.opacity(0.5)).frame(width: 14, height: 2)
                        Text("预测")
                            .font(.caption2)
                            .foregroundColor(AppTheme.secondaryText(for: scheme))
                    }
                }
            }

            Chart {
                ForEach(vm.trendPoints) { point in
                    if let score = point.score {
                        AreaMark(
                            x: .value("时间", point.date),
                            y: .value("压力", score)
                        )
                        .foregroundStyle(
                            LinearGradient(
                                colors: [point.level?.color.opacity(0.32) ?? .clear, .clear],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        LineMark(
                            x: .value("时间", point.date),
                            y: .value("压力", score)
                        )
                        .foregroundStyle(point.level?.color ?? .gray)
                        .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .symbol(Circle().strokeBorder(lineWidth: 2))
                        .symbolSize(30)
                    }
                }

                // 预测段：虚线延伸
                ForEach(Array(forecast.enumerated()), id: \.offset) { _, point in
                    LineMark(
                        x: .value("时间", point.date),
                        y: .value("压力", point.score),
                        series: .value("类型", "预测")
                    )
                    .foregroundStyle(AppTheme.accent.opacity(0.65))
                    .lineStyle(StrokeStyle(lineWidth: 2, dash: [4, 4]))
                    PointMark(
                        x: .value("时间", point.date),
                        y: .value("压力", point.score)
                    )
                    .foregroundStyle(AppTheme.accent.opacity(0.7))
                }
            }
            .frame(height: 220)
            .chartYScale(domain: 0...100)
            .chartYAxis {
                AxisMarks(position: .leading, values: [0, 25, 50, 75, 100]) { _ in
                    AxisGridLine().foregroundStyle(.gray.opacity(0.2))
                    AxisValueLabel().foregroundStyle(.secondary)
                }
            }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 6)) { _ in
                    AxisValueLabel().foregroundStyle(.secondary)
                }
            }
        }
        .padding(16)
        .background(AppTheme.card(for: scheme))
        .cornerRadius(20)
    }

    // MARK: - HRV

    private var hrvChart: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("HRV 变化（ms）")
                .font(.headline)
                .foregroundColor(AppTheme.primaryText(for: scheme))

            let recent = Array(vm.samples.suffix(periodSampleCount))
            Chart {
                ForEach(recent) { sample in
                    LineMark(
                        x: .value("时间", sample.timestamp),
                        y: .value("HRV", sample.hrv)
                    )
                    .foregroundStyle(.green)
                    .lineStyle(StrokeStyle(lineWidth: 2))
                }
                RuleMark(y: .value("基线", vm.baseline.hrvMean))
                    .foregroundStyle(.orange.opacity(0.7))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .annotation(position: .top, alignment: .leading) {
                        Text("基线 \(Int(vm.baseline.hrvMean))")
                            .font(.caption2)
                            .foregroundColor(.orange)
                    }
            }
            .frame(height: 180)
        }
        .padding(16)
        .background(AppTheme.card(for: scheme))
        .cornerRadius(20)
    }

    // MARK: - 月历热力图

    private var calendarHeatmap: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("压力日历")
                    .font(.headline)
                    .foregroundColor(AppTheme.primaryText(for: scheme))
                Spacer()
                Button {
                    monthOffset -= 1
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.caption.weight(.semibold))
                }
                .disabled(monthOffset <= -11)

                Text(monthTitle)
                    .font(.subheadline.weight(.medium))
                    .foregroundColor(AppTheme.primaryText(for: scheme))
                    .frame(minWidth: 92)

                Button {
                    monthOffset += 1
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                }
                .disabled(monthOffset >= 0)
            }
            .foregroundColor(AppTheme.accent)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                ForEach(["一", "二", "三", "四", "五", "六", "日"], id: \.self) { d in
                    Text(d)
                        .font(.caption2)
                        .foregroundColor(AppTheme.secondaryText(for: scheme))
                }
                ForEach(calendarCells) { cell in
                    if let date = cell.date {
                        VStack(spacing: 0) {
                            RoundedRectangle(cornerRadius: 6)
                                .fill(cell.color.opacity(cell.score == nil ? 0.10 : 0.85))
                                .aspectRatio(1, contentMode: .fit)
                                .overlay(
                                    Text("\(Calendar.current.component(.day, from: date))")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundColor(cell.score == nil ? AppTheme.secondaryText(for: scheme) : .white)
                                )
                        }
                    } else {
                        Color.clear.aspectRatio(1, contentMode: .fit)
                    }
                }
            }

            HStack(spacing: 12) {
                ForEach(StressLevel.allCases) { level in
                    HStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 3).fill(level.color).frame(width: 10, height: 10)
                        Text(level.title).font(.caption2).foregroundColor(.secondary)
                    }
                }
            }
        }
        .padding(16)
        .background(AppTheme.card(for: scheme))
        .cornerRadius(20)
    }

    private struct CalendarCell: Identifiable {
        let id: Int
        let date: Date?
        let score: Double?
        var color: Color {
            guard let score else { return .gray }
            return StressLevel.from(score: score).color
        }
    }

    private var monthTitle: String {
        let calendar = Calendar.current
        let anchor = calendar.date(byAdding: .month, value: monthOffset, to: Date()) ?? Date()
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy 年 M 月"
        return f.string(from: anchor)
    }

    /// 生成「周一起始」的月历格子，前置补空格。
    private var calendarCells: [CalendarCell] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let anchor = calendar.date(byAdding: .month, value: monthOffset, to: today) ?? today
        let comps = calendar.dateComponents([.year, .month], from: anchor)
        guard let firstOfMonth = calendar.date(from: comps),
              let range = calendar.range(of: .day, in: .month, for: firstOfMonth) else { return [] }

        let firstWeekday = calendar.component(.weekday, from: firstOfMonth) // 1 = 周日
        let leading = (firstWeekday + 5) % 7   // 周一为 0

        var cells: [CalendarCell] = []
        var index = 0
        for _ in 0..<leading {
            cells.append(CalendarCell(id: index, date: nil, score: nil))
            index += 1
        }
        for day in range {
            let date = calendar.date(byAdding: .day, value: day - 1, to: firstOfMonth) ?? firstOfMonth
            let daySamples = vm.samples.filter { calendar.isDate($0.timestamp, inSameDayAs: date) }
            let score: Double? = daySamples.isEmpty
                ? nil
                : daySamples.reduce(0) { $0 + $1.score } / Double(daySamples.count)
            cells.append(CalendarCell(id: index, date: date, score: score))
            index += 1
        }
        return cells
    }

    // MARK: - 日内节律

    private var hourlyRhythm: some View {
        let profile = vm.hourlyProfile
        let peak = PatternAnalyzer.peakHours(profile, limit: 1).first
        let calm = PatternAnalyzer.calmHours(profile, limit: 1).first

        return VStack(alignment: .leading, spacing: 12) {
            Text("一天里什么时候最紧绷")
                .font(.headline)
                .foregroundColor(AppTheme.primaryText(for: scheme))

            Chart {
                ForEach(profile) { stat in
                    BarMark(
                        x: .value("小时", stat.hour),
                        y: .value("平均压力", stat.avgScore)
                    )
                    .foregroundStyle(stat.level.color.opacity(stat.samples > 0 ? 0.85 : 0.15))
                    .cornerRadius(3)
                }
                if let peak {
                    RuleMark(x: .value("峰值", peak.hour))
                        .foregroundStyle(.orange.opacity(0.5))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
            }
            .frame(height: 150)
            .chartYScale(domain: 0...100)
            .chartXAxis {
                AxisMarks(values: [0, 6, 12, 18, 23]) { value in
                    AxisValueLabel {
                        if let h = value.as(Int.self) { Text("\(h)时").font(.caption2) }
                    }
                    .foregroundStyle(.secondary)
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: [0, 50, 100]) { _ in
                    AxisGridLine().foregroundStyle(.gray.opacity(0.18))
                    AxisValueLabel().foregroundStyle(.secondary)
                }
            }

            if let peak, let calm {
                VStack(alignment: .leading, spacing: 4) {
                    Text("最容易紧绷：\(peak.hour)：00 - \(peak.hour + 1)：00（平均 \(Int(peak.avgScore.rounded())) 分）")
                        .font(.caption)
                        .foregroundColor(.orange)
                    Text("最放松：\(calm.hour)：00 - \(calm.hour + 1)：00（平均 \(Int(calm.avgScore.rounded())) 分）")
                        .font(.caption)
                        .foregroundColor(.green)
                }
            }
        }
        .padding(16)
        .background(AppTheme.card(for: scheme))
        .cornerRadius(20)
    }

    // MARK: - 周内节律

    private var weekdayRhythm: some View {
        let profile = vm.weekdayProfile
        // 以周一开头显示
        let ordered = [2, 3, 4, 5, 6, 7, 1].compactMap { w in profile.first { $0.weekday == w } }

        return VStack(alignment: .leading, spacing: 12) {
            Text("一周里的压力分布")
                .font(.headline)
                .foregroundColor(AppTheme.primaryText(for: scheme))

            Chart {
                ForEach(ordered) { stat in
                    BarMark(
                        x: .value("星期", stat.label),
                        y: .value("平均压力", stat.avgScore)
                    )
                    .foregroundStyle(StressLevel.from(score: stat.avgScore).color.opacity(0.85))
                    .cornerRadius(5)
                }
            }
            .frame(height: 130)
            .chartYScale(domain: 0...100)
            .chartYAxis {
                AxisMarks(position: .leading, values: [0, 50, 100]) { _ in
                    AxisGridLine().foregroundStyle(.gray.opacity(0.18))
                    AxisValueLabel().foregroundStyle(.secondary)
                }
            }
        }
        .padding(16)
        .background(AppTheme.card(for: scheme))
        .cornerRadius(20)
    }

    // MARK: - 相关性

    private var correlationCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("什么在影响你的压力")
                .font(.headline)
                .foregroundColor(AppTheme.primaryText(for: scheme))

            ForEach(vm.correlations.prefix(4)) { item in
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(item.title)
                            .font(.subheadline.weight(.medium))
                            .foregroundColor(AppTheme.primaryText(for: scheme))
                        Spacer()
                        Text("\(item.strengthText) \(item.percentText)")
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(abs(item.r) >= 0.4 ? .orange : AppTheme.secondaryText(for: scheme))
                    }
                    Text(item.explanation)
                        .font(.caption)
                        .foregroundColor(AppTheme.secondaryText(for: scheme))
                        .fixedSize(horizontal: false, vertical: true)
                }
                if item.id != vm.correlations.prefix(4).last?.id {
                    Divider()
                }
            }

            Text("相关性只说明同步变化，不代表因果；样本基于最近 90 天。")
                .font(.caption2)
                .foregroundColor(AppTheme.secondaryText(for: scheme))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppTheme.card(for: scheme))
        .cornerRadius(20)
    }

    // MARK: - 摘要

    private var summaryCards: some View {
        let relevant = Array(vm.samples.suffix(periodSampleCount))
        let avg = relevant.isEmpty ? 0 : relevant.reduce(0) { $0 + $1.score } / Double(relevant.count)
        let overload = relevant.filter { $0.level == .overload }.count
        return HStack(spacing: 12) {
            SummaryCard(title: "平均压力", value: "\(Int(avg))", unit: "分", color: .purple)
            SummaryCard(title: "过载次数", value: "\(overload)", unit: "次", color: .red)
            SummaryCard(title: "平均 HRV", value: "\(Int(vm.baseline.hrvMean))", unit: "ms", color: .green)
        }
    }

    private var periodSampleCount: Int {
        switch vm.selectedPeriod {
        case .day:   return 24
        case .week:  return 24 * 7
        case .month: return 24 * 30
        case .year:  return vm.samples.count
        }
    }
}

struct SummaryCard: View {
    let title: String
    let value: String
    let unit: String
    let color: Color
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundColor(AppTheme.secondaryText(for: scheme))
            HStack(alignment: .lastTextBaseline, spacing: 2) {
                Text(value)
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundColor(color)
                Text(unit)
                    .font(.caption2)
                    .foregroundColor(AppTheme.secondaryText(for: scheme))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(AppTheme.card(for: scheme))
        .cornerRadius(16)
    }
}
