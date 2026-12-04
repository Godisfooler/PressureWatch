import Foundation

/// 周报 / 月度报告 —— 把一段时间的压力、睡眠与习惯汇总成一份可以分享的结论。
///
/// 对标 StressWatch 的「每周报告」：不只是一张曲线图，而是给出评级、
/// 与上期的对比、最好/最差的一天，以及可以立刻执行的建议。
struct StressReport: Identifiable {

    enum Period: String, CaseIterable, Identifiable {
        case week
        case month

        var id: String { rawValue }

        var title: String {
            switch self {
            case .week:  return "本周报告"
            case .month: return "近 30 天报告"
            }
        }

        var shortTitle: String {
            switch self {
            case .week:  return "周报"
            case .month: return "月报"
            }
        }

        var days: Int {
            switch self {
            case .week:  return 7
            case .month: return 30
            }
        }
    }

    enum Grade: String {
        case excellent, good, fair, strain

        var title: String {
            switch self {
            case .excellent: return "状态出色"
            case .good:      return "节奏不错"
            case .fair:      return "略有压力"
            case .strain:    return "需要休整"
            }
        }

        var symbol: String {
            switch self {
            case .excellent: return "checkmark.seal.fill"
            case .good:      return "hand.thumbsup.fill"
            case .fair:      return "exclamationmark.circle.fill"
            case .strain:    return "exclamationmark.triangle.fill"
            }
        }

        var comment: String {
            switch self {
            case .excellent: return "身体恢复得很好，交感与副交感切换顺畅。"
            case .good:      return "整体平稳，个别时段有小幅压力波动。"
            case .fair:      return "压力有抬头的趋势，注意给自己留恢复窗口。"
            case .strain:    return "持续高压，身体已经在提示你放慢一点。"
            }
        }

        static func from(avgScore: Double) -> Grade {
            if avgScore < 30 { return .excellent }
            if avgScore < 45 { return .good }
            if avgScore < 62 { return .fair }
            return .strain
        }
    }

    struct DayScore: Identifiable, Hashable {
        let id = UUID()
        let date: Date
        let score: Double
    }

    let id = UUID()
    let period: Period
    let start: Date
    let end: Date

    let sampleCount: Int
    let recordedDays: Int
    let avgScore: Double
    let peakScore: Double
    let peakDate: Date?
    /// 放松样本占比（压力 ≤ 35）。
    let calmShare: Double
    /// 过载样本占比（压力 ≥ 70）。
    let overloadShare: Double
    let overloadCount: Int

    let avgHRV: Double
    let avgRestingHR: Double
    let avgSleepHours: Double
    let avgSteps: Double
    let habitCompletion: Double

    let previousAvgScore: Double?
    let grade: Grade
    let bestDay: DayScore?
    let worstDay: DayScore?
    let highlights: [String]
    let advice: [String]

    /// 与上期相比的压力变化（负数 = 更放松）。
    var scoreDelta: Double? {
        guard let prev = previousAvgScore else { return nil }
        return avgScore - prev
    }

    var deltaText: String? {
        guard let d = scoreDelta else { return nil }
        if abs(d) < 1 { return "与上期基本持平" }
        return d < 0
            ? "比上期低 \(Int(abs(d).rounded())) 分，更放松了"
            : "比上期高 \(Int(d.rounded())) 分，压力在累积"
    }

    // MARK: - 生成

    static func make(
        period: Period,
        samples: [StressSample],
        healthDays: [HealthDay],
        habits: [HabitEntry],
        baseline: StressBaseline,
        now: Date = Date()
    ) -> StressReport {
        let calendar = Calendar.current
        let end = now
        let start = calendar.date(byAdding: .day, value: -period.days, to: end) ?? end
        let prevStart = calendar.date(byAdding: .day, value: -period.days * 2, to: end) ?? start

        let current = samples.filter { $0.timestamp >= start && $0.timestamp <= end }
            .sorted { $0.timestamp < $1.timestamp }
        let previous = samples.filter { $0.timestamp >= prevStart && $0.timestamp < start }

        let avgScore = mean(current.map { $0.score })
        let prevAvg: Double? = previous.isEmpty ? nil : mean(previous.map { $0.score })

        let peakSample = current.max { $0.score < $1.score }

        let calmCount = current.filter { $0.score <= 35 }.count
        let overloadCount = current.filter { $0.score >= 70 }.count
        let total = max(1, current.count)

        // 按天聚合，找出最放松与最紧绷的一天
        var dayBuckets: [Date: [Double]] = [:]
        for s in current {
            let key = calendar.startOfDay(for: s.timestamp)
            dayBuckets[key, default: []].append(s.score)
        }
        let dayScores = dayBuckets
            .map { DayScore(date: $0.key, score: mean($0.value)) }
            .filter { $0.score > 0 }
            .sorted { $0.date < $1.date }

        let best = dayScores.min { $0.score < $1.score }
        let worst = dayScores.max { $0.score < $1.score }

        // 健康数据
        let recentDays = healthDays.filter { $0.date >= start }
        let avgSleep = mean(recentDays.compactMap { $0.sleepHours }.filter { $0 > 0 })
        let avgSteps = mean(recentDays.compactMap { $0.steps }.filter { $0 > 0 })

        // HRV / 静息心率：优先用本期样本，回退到健康数据
        let avgHRV = current.isEmpty
            ? mean(recentDays.compactMap { $0.hrv }.filter { $0 > 0 })
            : mean(current.map { $0.hrv })
        let avgRHR = current.isEmpty
            ? mean(recentDays.compactMap { $0.restingHR }.filter { $0 > 0 })
            : mean(current.map { $0.restingHR })

        let habitRate = computeHabitCompletion(days: period.days, habits: habits, healthDays: healthDays)

        let grade = Grade.from(avgScore: avgScore)

        var highlights: [String] = []
        if !current.isEmpty {
            highlights.append("本期平均压力 \(Int(avgScore.rounded())) 分，最高 \(Int((peakSample?.score ?? avgScore).rounded())) 分")
        }
        if let best {
            highlights.append("最放松的是\(dayLabel(best.date))，日均 \(Int(best.score.rounded())) 分")
        }
        if avgSleep > 0 {
            highlights.append(String(format: "平均睡眠 %.1f 小时", avgSleep))
        }
        if avgHRV > 0 {
            let diff = avgHRV - baseline.hrvMean
            let desc = abs(diff) < 1 ? "与基线持平" : (diff > 0 ? "高于基线 \(Int(abs(diff).rounded())) ms" : "低于基线 \(Int(abs(diff).rounded())) ms")
            highlights.append("HRV 均值 \(Int(avgHRV.rounded())) ms，\(desc)")
        }
        if habitRate > 0 {
            highlights.append("习惯达成率 \(Int((habitRate * 100).rounded()))%")
        }

        var advice: [String] = []
        if overloadCount >= 3 {
            advice.append("本期出现 \(overloadCount) 次压力过载，建议在高压时段之间主动插入 3 分钟呼吸练习。")
        }
        if avgSleep > 0 && avgSleep < 7 {
            advice.append("平均睡眠只有 \(String(format: "%.1f", avgSleep)) 小时，先把入睡时间提前 30 分钟，比补觉更有效。")
        }
        if avgSteps > 0 && avgSteps < 6000 {
            advice.append("日均 \(Int(avgSteps.rounded())) 步偏少，午后散步 15 分钟能明显改善夜间 HRV。")
        }
        if habitRate > 0 && habitRate < 0.6 {
            advice.append("习惯达成率偏低，先只盯住喝水与呼吸练习这两项，别一次改太多。")
        }
        if let d = prevAvg, avgScore > d + 5 {
            advice.append("压力比上期上升 \(Int((avgScore - d).rounded())) 分，检查一下最近的咖啡因与加班节奏。")
        }
        if advice.isEmpty {
            advice.append("保持现在的节奏，继续每天固定时间查看一次趋势即可。")
        }

        return StressReport(
            period: period,
            start: start,
            end: end,
            sampleCount: current.count,
            recordedDays: dayScores.count,
            avgScore: avgScore,
            peakScore: peakSample?.score ?? avgScore,
            peakDate: peakSample?.timestamp,
            calmShare: Double(calmCount) / Double(total),
            overloadShare: Double(overloadCount) / Double(total),
            overloadCount: overloadCount,
            avgHRV: avgHRV,
            avgRestingHR: avgRHR,
            avgSleepHours: avgSleep,
            avgSteps: avgSteps,
            habitCompletion: habitRate,
            previousAvgScore: prevAvg,
            grade: grade,
            bestDay: best,
            worstDay: worst,
            highlights: highlights,
            advice: advice
        )
    }

    // MARK: - 工具

    /// 习惯达成率：每天各习惯是否接近目标，再对天数取平均。
    private static func computeHabitCompletion(days: Int, habits: [HabitEntry], healthDays: [HealthDay]) -> Double {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let activeTypes = HabitType.allCases.filter { $0.dailyGoal > 0 }

        var rates: [Double] = []
        for offset in 0..<days {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { continue }
            let next = calendar.date(byAdding: .day, value: 1, to: day) ?? day
            let dayHabits = habits.filter { $0.date >= day && $0.date < next }
            let health = healthDays.first { calendar.isDate($0.date, inSameDayAs: day) }

            var hit = 0
            for type in activeTypes {
                var value = dayHabits.filter { $0.type == type }.reduce(0) { $0 + $1.value }
                // 用 HealthKit 数据补齐几个关键习惯
                if let health {
                    switch type {
                    case .steps:     value = max(value, health.steps ?? 0)
                    case .sleep:     value = max(value, health.sleepHours ?? 0)
                    case .breathing: value = max(value, health.mindfulMinutes ?? 0)
                    default:         break
                    }
                }
                if value >= type.dailyGoal * 0.8 { hit += 1 }
            }
            rates.append(Double(hit) / Double(activeTypes.count))
        }
        return rates.isEmpty ? 0 : mean(rates)
    }

    private static func mean(_ values: [Double]) -> Double {
        guard !values.isEmpty else { return 0 }
        return values.reduce(0, +) / Double(values.count)
    }

    private static func dayLabel(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M 月 d 日"
        return f.string(from: date)
    }
}
