import SwiftUI
import UIKit

/// 周报 / 月报 —— 一段时间后回头看，比盯着今天的分数更有用。
///
/// 亮点：一键把报告渲染成图片，直接发给朋友或存进相册。
struct WeeklyReportView: View {
    @ObservedObject var vm: StressViewModel
    @Environment(\.colorScheme) private var scheme
    @Environment(\.presentationMode) private var presentation

    @State private var period: StressReport.Period = .week
    @State private var shareImage: UIImage?
    @State private var showShare = false

    private var report: StressReport { vm.makeReport(period) }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 18) {
                    Picker("周期", selection: $period) {
                        ForEach(StressReport.Period.allCases) { p in
                            Text(p.shortTitle).tag(p)
                        }
                    }
                    .pickerStyle(.segmented)

                    ReportCard(report: report)

                    metricsGrid

                    if !report.highlights.isEmpty {
                        sectionCard(title: "本期看点", icon: "sparkles") {
                            VStack(alignment: .leading, spacing: 8) {
                                ForEach(report.highlights, id: \.self) { line in
                                    bullet(line)
                                }
                            }
                        }
                    }

                    sectionCard(title: "给你的建议", icon: "lightbulb.fill") {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(report.advice, id: \.self) { line in
                                bullet(line)
                            }
                        }
                    }

                    if let best = report.bestDay, let worst = report.worstDay, best.date != worst.date {
                        sectionCard(title: "最好与最累的一天", icon: "calendar") {
                            VStack(spacing: 10) {
                                dayRow(title: "最放松", day: best, color: .green)
                                Divider()
                                dayRow(title: "最紧绷", day: worst, color: .orange)
                            }
                        }
                    }

                    Button {
                        renderAndShare()
                    } label: {
                        Label("生成分享图片", systemImage: "square.and.arrow.up")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(
                                LinearGradient(colors: [Color(hex: 0x7D5FFF), Color(hex: 0x4F8BFF)],
                                               startPoint: .leading, endPoint: .trailing)
                            )
                            .foregroundColor(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    Text("报告基于本机健康数据生成，仅作健康参考，不构成医疗诊断。")
                        .font(.caption2)
                        .foregroundColor(AppTheme.secondaryText(for: scheme))
                        .multilineTextAlignment(.center)
                        .padding(.top, 4)
                }
                .padding(20)
            }
            .background(AppTheme.background(for: scheme).ignoresSafeArea())
            .navigationTitle("压力报告")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarItems(trailing: Button("关闭") { presentation.wrappedValue.dismiss() })
            .sheet(isPresented: $showShare) {
                if let image = shareImage {
                    ShareSheet(items: [image])
                }
            }
        }
    }

    // MARK: - 子视图

    private var metricsGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
            miniMetric("平均睡眠", value: report.avgSleepHours > 0 ? String(format: "%.1f", report.avgSleepHours) : "—",
                       unit: "小时", color: .indigo)
            miniMetric("平均 HRV", value: report.avgHRV > 0 ? "\(Int(report.avgHRV.rounded()))" : "—",
                       unit: "ms", color: .green)
            miniMetric("日均步数", value: report.avgSteps > 0 ? "\(Int(report.avgSteps.rounded()))" : "—",
                       unit: "步", color: .orange)
            miniMetric("习惯达成", value: report.habitCompletion > 0 ? "\(Int((report.habitCompletion * 100).rounded()))" : "—",
                       unit: "%", color: .purple)
        }
    }

    private func miniMetric(_ title: String, value: String, unit: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundColor(AppTheme.secondaryText(for: scheme))
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundColor(color)
                Text(unit)
                    .font(.caption2)
                    .foregroundColor(AppTheme.secondaryText(for: scheme))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(AppTheme.card(for: scheme))
        .cornerRadius(16)
    }

    private func sectionCard<Content: View>(title: String, icon: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: icon)
                .font(.headline)
                .foregroundColor(AppTheme.primaryText(for: scheme))
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(AppTheme.card(for: scheme))
        .cornerRadius(18)
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Circle()
                .fill(AppTheme.accent)
                .frame(width: 5, height: 5)
                .padding(.top, 6)
            Text(text)
                .font(.subheadline)
                .foregroundColor(AppTheme.primaryText(for: scheme))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func dayRow(title: String, day: StressReport.DayScore, color: Color) -> some View {
        HStack {
            Text(title)
                .font(.subheadline)
                .foregroundColor(AppTheme.secondaryText(for: scheme))
            Spacer()
            Text(dayLabel(day.date))
                .font(.subheadline.weight(.medium))
                .foregroundColor(AppTheme.primaryText(for: scheme))
            Text("\(Int(day.score.rounded())) 分")
                .font(.subheadline.weight(.semibold))
                .foregroundColor(color)
        }
    }

    private func dayLabel(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M/d EEE"
        return f.string(from: date)
    }

    // MARK: - 分享

    @MainActor
    private func renderAndShare() {
        let renderer = ImageRenderer(content: ReportShareCard(report: report, profile: vm.profile).frame(width: 380))
        renderer.scale = 3
        if let image = renderer.uiImage {
            shareImage = image
            showShare = true
        }
    }
}

/// 报告主卡（页面上与分享图共用）。
struct ReportCard: View {
    let report: StressReport
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(report.period.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(AppTheme.secondaryText(for: scheme))
                Spacer()
                Text(rangeText)
                    .font(.caption2)
                    .foregroundColor(AppTheme.secondaryText(for: scheme))
            }

            HStack(alignment: .lastTextBaseline, spacing: 8) {
                Text("\(Int(report.avgScore.rounded()))")
                    .font(.system(size: 58, weight: .bold, design: .rounded))
                    .foregroundColor(gradeColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text("平均压力")
                        .font(.caption)
                        .foregroundColor(AppTheme.secondaryText(for: scheme))
                    Text(report.grade.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(gradeColor)
                }
                Spacer()
            }

            if let delta = report.deltaText {
                Label(delta, systemImage: (report.scoreDelta ?? 0) <= 0 ? "arrow.down.right.circle.fill" : "arrow.up.right.circle.fill")
                    .font(.caption)
                    .foregroundColor((report.scoreDelta ?? 0) <= 0 ? .green : .orange)
            }

            Text(report.grade.comment)
                .font(.subheadline)
                .foregroundColor(AppTheme.primaryText(for: scheme))
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 0) {
                statColumn("放松占比", "\(Int((report.calmShare * 100).rounded()))%")
                Divider().frame(height: 28)
                statColumn("过载次数", "\(report.overloadCount) 次")
                Divider().frame(height: 28)
                statColumn("有数据天数", "\(report.recordedDays) 天")
            }
            .padding(.top, 4)
        }
        .padding(18)
        .background(
            LinearGradient(
                colors: [gradeColor.opacity(0.16), gradeColor.opacity(0.04)],
                startPoint: .topLeading, endPoint: .bottomTrailing)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(gradeColor.opacity(0.22), lineWidth: 1)
        )
        .cornerRadius(22)
    }

    private var gradeColor: Color {
        switch report.grade {
        case .excellent: return Color(hex: 0x30D158)
        case .good:      return Color(hex: 0x0A84FF)
        case .fair:      return Color(hex: 0xFF9F0A)
        case .strain:    return Color(hex: 0xFF453A)
        }
    }

    private var rangeText: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M/d"
        return "\(f.string(from: report.start)) - \(f.string(from: report.end))"
    }

    private func statColumn(_ title: String, _ value: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundColor(AppTheme.primaryText(for: scheme))
            Text(title)
                .font(.caption2)
                .foregroundColor(AppTheme.secondaryText(for: scheme))
        }
        .frame(maxWidth: .infinity)
    }
}

/// 分享用的竖版海报（固定尺寸，渲染成图片后发出去）。
struct ReportShareCard: View {
    let report: StressReport
    let profile: UserProfile

    private var gradeColor: Color {
        switch report.grade {
        case .excellent: return Color(hex: 0x30D158)
        case .good:      return Color(hex: 0x0A84FF)
        case .fair:      return Color(hex: 0xFF9F0A)
        case .strain:    return Color(hex: 0xFF453A)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Image(systemName: "waveform.path.ecg")
                    .foregroundColor(.white)
                Text("压力表 · 报告")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.white.opacity(0.9))
                Spacer()
                Text(report.period.shortTitle)
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.white.opacity(0.7))
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(report.grade.title)
                    .font(.title2.weight(.bold))
                    .foregroundColor(.white)
                HStack(alignment: .lastTextBaseline, spacing: 6) {
                    Text("\(Int(report.avgScore.rounded()))")
                        .font(.system(size: 76, weight: .bold, design: .rounded))
                        .foregroundColor(gradeColor)
                    Text("平均压力")
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.7))
                        .padding(.bottom, 16)
                }
                if let delta = report.deltaText {
                    Text(delta)
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.8))
                }
            }

            HStack(spacing: 10) {
                shareStat("睡眠", report.avgSleepHours > 0 ? String(format: "%.1f h", report.avgSleepHours) : "—")
                shareStat("HRV", report.avgHRV > 0 ? "\(Int(report.avgHRV.rounded())) ms" : "—")
                shareStat("放松占比", "\(Int((report.calmShare * 100).rounded()))%")
            }

            VStack(alignment: .leading, spacing: 8) {
                ForEach(report.highlights.prefix(3), id: \.self) { line in
                    HStack(alignment: .top, spacing: 6) {
                        Circle().fill(gradeColor).frame(width: 4, height: 4).padding(.top, 6)
                        Text(line)
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.85))
                    }
                }
            }

            Spacer(minLength: 6)

            HStack {
                Text(report.grade.comment)
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.6))
                    .lineLimit(2)
                Spacer()
                Image(systemName: "heart.text.square.fill")
                    .foregroundColor(.white.opacity(0.35))
            }
        }
        .padding(22)
        .frame(height: 470, alignment: .top)
        .background(
            LinearGradient(
                colors: [Color(hex: 0x151726), Color(hex: 0x241E3A)],
                startPoint: .topLeading, endPoint: .bottomTrailing)
        )
        .cornerRadius(24)
    }

    private func shareStat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 9))
                .foregroundColor(.white.opacity(0.55))
            Text(value)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundColor(.white)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color.white.opacity(0.08))
        .cornerRadius(12)
    }
}
