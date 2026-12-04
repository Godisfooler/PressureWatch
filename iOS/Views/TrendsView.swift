import SwiftUI
import Charts

/// 趋势页 —— 压力分数曲线 + HRV 曲线 + 周期切换 + 统计摘要。
struct TrendsView: View {
    @ObservedObject var vm: StressViewModel
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                header
                Picker("周期", selection: $vm.selectedPeriod) {
                    ForEach(TrendPeriod.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)

                pressureChart
                hrvChart
                monthHeatmap
                summaryCards
                Spacer(minLength: 20)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
        }
        .background(AppTheme.background(for: scheme).ignoresSafeArea())
    }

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

    private var pressureChart: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("压力分数走势")
                .font(.headline)
                .foregroundColor(AppTheme.primaryText(for: scheme))

            Chart {
                ForEach(vm.trendPoints) { point in
                    if let score = point.score {
                        AreaMark(
                            x: .value("时间", point.date),
                            y: .value("压力", score)
                        )
                        .foregroundStyle(
                            LinearGradient(
                                colors: [point.level?.color.opacity(0.35) ?? .clear, .clear],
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
            }
            .frame(height: 220)
            .chartYScale(domain: 0...100)
            .chartYAxis {
                AxisMarks(position: .leading, values: [0, 25, 50, 75, 100]) { value in
                    AxisGridLine().foregroundStyle(.gray.opacity(0.2))
                    AxisValueLabel().foregroundStyle(.secondary)
                }
            }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 6)) { _ in
                    AxisValueLabel()
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(16)
        .background(AppTheme.card(for: scheme))
        .cornerRadius(20)
    }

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

    /// 月度压力方块图（对标 StressWatch 的日历热力图）。
    private var monthHeatmap: some View {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let days = (0..<30).compactMap { offset -> (Date, Double)? in
            guard let date = calendar.date(byAdding: .day, value: -offset, to: today) else { return nil }
            let daySamples = vm.samples.filter { calendar.isDate($0.timestamp, inSameDayAs: date) }
            guard !daySamples.isEmpty else { return nil }
            let avg = daySamples.reduce(0) { $0 + $1.score } / Double(daySamples.count)
            return (date, avg)
        }

        return VStack(alignment: .leading, spacing: 12) {
            Text("压力日历（近 30 天）")
                .font(.headline)
                .foregroundColor(AppTheme.primaryText(for: scheme))

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                ForEach(days, id: \.0) { date, score in
                    let level = StressLevel.from(score: score)
                    VStack(spacing: 2) {
                        RoundedRectangle(cornerRadius: 5)
                            .fill(level.color.opacity(0.85))
                            .aspectRatio(1, contentMode: .fit)
                            .overlay(
                                Text("\(calendar.component(.day, from: date))")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundColor(.white)
                            )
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
