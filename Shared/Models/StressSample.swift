import Foundation

/// 一次压力采样点（HRV + 静息心率 + 计算出的压力结果）。
struct StressSample: Identifiable, Codable, Hashable {
    let id: UUID
    let timestamp: Date
    /// 心率变异性，单位毫秒（SDNN 或 RMSSD，取决于数据源）。
    let hrv: Double
    /// 静息心率，单位 bpm。
    let restingHR: Double
    /// 综合压力分数 0-100。
    let score: Double
    /// 压力等级。
    let level: StressLevel

    init(id: UUID = UUID(),
         timestamp: Date = Date(),
         hrv: Double,
         restingHR: Double,
         score: Double,
         level: StressLevel) {
        self.id = id
        self.timestamp = timestamp
        self.hrv = hrv
        self.restingHR = restingHR
        self.score = score
        self.level = level
    }
}

/// 个人基线 —— 由历史数据计算得到，用于个性化解读。
struct StressBaseline: Codable, Hashable {
    var hrvMean: Double
    var hrvSD: Double
    var hrMean: Double
    var hrSD: Double

    /// 用一批样本统计出个人基线（均值和标准差）。
    static func from(samples: [StressSample]) -> StressBaseline {
        let hrvs = samples.map { $0.hrv }
        let hrs = samples.map { $0.restingHR }
        let hrvMean = mean(hrvs)
        let hrMean = mean(hrs)
        // 样本很少时标准差会趋近 0，直接把 z 分数放大到失真（一次 5ms 的波动就变成 5σ）。
        // 因此给标准差设一个与均值挂钩的下限：刚戴表头几天也不会出现满屏极端分数。
        return StressBaseline(
            hrvMean: hrvMean,
            hrvSD: max(standardDeviation(hrvs), max(hrvMean * 0.10, 4.0)),
            hrMean: hrMean,
            hrSD: max(standardDeviation(hrs), max(hrMean * 0.06, 3.0))
        )
    }

    private static func mean(_ values: [Double]) -> Double {
        guard !values.isEmpty else { return 0 }
        return values.reduce(0, +) / Double(values.count)
    }

    private static func standardDeviation(_ values: [Double]) -> Double {
        guard values.count > 1 else { return 1 }
        let m = mean(values)
        let variance = values.reduce(0) { $0 + ($1 - m) * ($1 - m) } / Double(values.count - 1)
        return sqrt(variance)
    }
}

/// 压力引擎的输出结果。
struct StressResult: Codable, Hashable {
    let score: Double
    let level: StressLevel
    let hrv: Double
    let restingHR: Double
    /// HRV 相对基线的 z 分数（负 = 低于基线）。
    let hrvZ: Double
    /// 静息心率相对基线的 z 分数（正 = 高于基线）。
    let hrZ: Double
}
