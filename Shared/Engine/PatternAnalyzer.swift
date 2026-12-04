import Foundation

/// 一天中某个小时的统计。
struct HourProfile: Identifiable, Hashable {
    let hour: Int
    let avgScore: Double
    let samples: Int
    var id: Int { hour }

    var label: String { String(format: "%02d", hour) }
    var level: StressLevel { StressLevel.from(score: avgScore) }
}

/// 星期统计。
struct WeekdayProfile: Identifiable, Hashable {
    let weekday: Int          // 1 = 周日（Calendar 约定）
    let avgScore: Double
    let samples: Int
    var id: Int { weekday }

    var label: String {
        let names = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]
        return names[max(0, min(6, weekday - 1))]
    }
}

/// 两项指标之间的相关性。
struct MetricCorrelation: Identifiable, Hashable {
    let id: String
    let title: String
    /// 皮尔逊相关系数 -1...1
    let r: Double
    let n: Int
    let explanation: String

    var strengthText: String {
        let a = abs(r)
        let level: String
        if a >= 0.7 { level = "强" }
        else if a >= 0.4 { level = "中等" }
        else if a >= 0.2 { level = "偏弱" }
        else { level = "几乎无" }
        return "\(level)\(r >= 0 ? "正" : "负")相关"
    }

    var percentText: String { "\(Int((abs(r) * 100).rounded()))%" }
}

/// 压力预测点。
struct ForecastPoint: Identifiable, Hashable {
    let id = UUID()
    let date: Date
    let score: Double
    let level: StressLevel
}

/// 节律 / 相关性 / 预测 分析器（纯本地统计，不依赖网络）。
enum PatternAnalyzer {

    // MARK: - 日内节律

    /// 24 小时压力画像 —— 找出你一天中最容易紧绷的时段。
    static func hourlyProfile(_ samples: [StressSample]) -> [HourProfile] {
        let calendar = Calendar.current
        var buckets: [Int: [Double]] = [:]
        for s in samples {
            let h = calendar.component(.hour, from: s.timestamp)
            buckets[h, default: []].append(s.score)
        }
        return (0..<24).map { h in
            let values = buckets[h] ?? []
            return HourProfile(
                hour: h,
                avgScore: values.isEmpty ? 0 : values.reduce(0, +) / Double(values.count),
                samples: values.count
            )
        }
    }

    /// 压力最高的时段（要求该时段至少有 2 个样本，避免噪声）。
    static func peakHours(_ profile: [HourProfile], limit: Int = 2) -> [HourProfile] {
        profile
            .filter { $0.samples >= 2 }
            .sorted { $0.avgScore > $1.avgScore }
            .prefix(limit)
            .map { $0 }
    }

    /// 压力最低的时段（最放松）。
    static func calmHours(_ profile: [HourProfile], limit: Int = 2) -> [HourProfile] {
        profile
            .filter { $0.samples >= 2 }
            .sorted { $0.avgScore < $1.avgScore }
            .prefix(limit)
            .map { $0 }
    }

    // MARK: - 周内节律

    static func weekdayProfile(_ samples: [StressSample]) -> [WeekdayProfile] {
        let calendar = Calendar.current
        var buckets: [Int: [Double]] = [:]
        for s in samples {
            let w = calendar.component(.weekday, from: s.timestamp)
            buckets[w, default: []].append(s.score)
        }
        return (1...7).map { w in
            let values = buckets[w] ?? []
            return WeekdayProfile(
                weekday: w,
                avgScore: values.isEmpty ? 0 : values.reduce(0, +) / Double(values.count),
                samples: values.count
            )
        }
    }

    // MARK: - 相关性

    /// 计算压力与生活方式指标之间的相关性，只返回样本足够（≥ 5 天）的组合。
    static func correlations(
        samples: [StressSample],
        healthDays: [HealthDay],
        habits: [HabitEntry]
    ) -> [MetricCorrelation] {
        let calendar = Calendar.current

        var pressureByDay: [Date: [Double]] = [:]
        var hrvByDay: [Date: [Double]] = [:]
        for s in samples {
            let key = calendar.startOfDay(for: s.timestamp)
            pressureByDay[key, default: []].append(s.score)
            hrvByDay[key, default: []].append(s.hrv)
        }

        var sleepByDay: [Date: Double] = [:]
        var stepsByDay: [Date: Double] = [:]
        for d in healthDays {
            let key = calendar.startOfDay(for: d.date)
            if let s = d.sleepHours, s > 0 { sleepByDay[key] = s }
            if let st = d.steps, st > 0 { stepsByDay[key] = st }
        }

        var caffeineByDay: [Date: Double] = [:]
        var breathingByDay: [Date: Double] = [:]
        for h in habits {
            let key = calendar.startOfDay(for: h.date)
            switch h.type {
            case .caffeine:  caffeineByDay[key, default: 0] += h.value
            case .breathing: breathingByDay[key, default: 0] += h.value
            default: break
            }
        }

        func dayMean(_ dict: [Date: [Double]]) -> [Date: Double] {
            dict.mapValues { $0.reduce(0, +) / Double($0.count) }
        }

        let pressure = dayMean(pressureByDay)
        let hrv = dayMean(hrvByDay)

        var result: [MetricCorrelation] = []

        func add(_ id: String, _ title: String, _ a: [Date: Double], _ b: [Date: Double], _ positive: String, _ negative: String) {
            let keys = Set(a.keys).intersection(b.keys).sorted()
            guard keys.count >= 5 else { return }
            let xs = keys.map { a[$0]! }
            let ys = keys.map { b[$0]! }
            guard let r = pearson(xs, ys) else { return }
            let explanation = r >= 0 ? positive : negative
            result.append(MetricCorrelation(id: id, title: title, r: r, n: keys.count, explanation: explanation))
        }

        add("sleep_hrv", "睡眠 × HRV", sleepByDay, hrv,
            "睡得越久，第二天 HRV 越高 —— 睡眠是你最有效的恢复手段。",
            "睡眠时长和 HRV 在这段时间里没有呈现正相关，可能受其他因素干扰。")

        add("sleep_pressure", "睡眠 × 压力", sleepByDay, pressure,
            "睡眠越长压力越高，检查一下是不是「睡太多反而更累」的补偿性睡眠。",
            "睡得好，压力就低 —— 这是最值得优先守住的习惯。")

        add("steps_pressure", "步数 × 压力", stepsByDay, pressure,
            "活动量大的日子压力也偏高，可能是工作强度带着步数一起上去了。",
            "走得越多，压力越低 —— 散步对你确实有效。")

        add("caffeine_hrv", "咖啡因 × HRV", caffeineByDay, hrv,
            "咖啡因和 HRV 同向变化，暂时看不出明显抑制。",
            "咖啡因摄入越多，HRV 越低 —— 下午那杯可以试着换成无咖啡因。")

        add("breathing_pressure", "呼吸练习 × 压力", breathingByDay, pressure,
            "练习呼吸的日子压力反而更高，通常是因为你只在高压时才想起来练。",
            "做呼吸练习的日子压力更低，继续坚持。")

        return result.sorted { abs($0.r) > abs($1.r) }
    }

    // MARK: - 连续达标

    /// 连续多少天日均压力低于阈值（从今天往前数）。
    static func currentStreak(samples: [StressSample], threshold: Double = 55) -> Int {
        let calendar = Calendar.current
        var byDay: [Date: [Double]] = [:]
        for s in samples {
            let key = calendar.startOfDay(for: s.timestamp)
            byDay[key, default: []].append(s.score)
        }
        var streak = 0
        var cursor = calendar.startOfDay(for: Date())
        // 今天还没过完，若今天已达标也算一天
        for _ in 0..<365 {
            guard let values = byDay[cursor], !values.isEmpty else { break }
            let avg = values.reduce(0, +) / Double(values.count)
            if avg < threshold {
                streak += 1
                cursor = calendar.date(byAdding: .day, value: -1, to: cursor) ?? cursor
            } else {
                break
            }
        }
        return streak
    }

    // MARK: - 压力预测

    /// 用最近若干小时的样本做线性外推，预测接下来几小时的压力走向。
    static func forecast(_ samples: [StressSample], hours: Int = 3, now: Date = Date()) -> [ForecastPoint] {
        let windowStart = now.addingTimeInterval(-6 * 3600)
        let recent = samples.filter { $0.timestamp >= windowStart && $0.timestamp <= now }
            .sorted { $0.timestamp < $1.timestamp }
        guard recent.count >= 3 else { return [] }

        let base = recent[0].timestamp
        let xs = recent.map { $0.timestamp.timeIntervalSince(base) / 3600 }
        let ys = recent.map { $0.score }
        guard let (slope, intercept) = linearFit(xs: xs, ys: ys) else { return [] }

        let lastHours = (now.timeIntervalSince(base) / 3600)
        return (1...hours).compactMap { step in
            guard let date = Calendar.current.date(byAdding: .hour, value: step, to: now) else { return nil }
            let x = lastHours + Double(step)
            let predicted = max(0, min(100, slope * x + intercept))
            return ForecastPoint(date: date, score: predicted, level: StressLevel.from(score: predicted))
        }
    }

    // MARK: - 数学工具

    static func pearson(_ xs: [Double], _ ys: [Double]) -> Double? {
        guard xs.count == ys.count, xs.count >= 3 else { return nil }
        let n = Double(xs.count)
        let mx = xs.reduce(0, +) / n
        let my = ys.reduce(0, +) / n
        var num = 0.0, dx = 0.0, dy = 0.0
        for i in 0..<xs.count {
            let a = xs[i] - mx
            let b = ys[i] - my
            num += a * b
            dx += a * a
            dy += b * b
        }
        guard dx > 0, dy > 0 else { return nil }
        return num / sqrt(dx * dy)
    }

    static func linearFit(xs: [Double], ys: [Double]) -> (slope: Double, intercept: Double)? {
        guard xs.count == ys.count, xs.count >= 2 else { return nil }
        let n = Double(xs.count)
        let mx = xs.reduce(0, +) / n
        let my = ys.reduce(0, +) / n
        var num = 0.0, den = 0.0
        for i in 0..<xs.count {
            num += (xs[i] - mx) * (ys[i] - my)
            den += (xs[i] - mx) * (xs[i] - mx)
        }
        guard den > 0 else { return nil }
        let slope = num / den
        return (slope, my - slope * mx)
    }
}
