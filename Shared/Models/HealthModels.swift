import Foundation

/// 心率样本（健康页心率区间用）。
struct HeartRateSample: Identifiable, Codable, Hashable {
    let id: UUID
    let timestamp: Date
    let bpm: Double
    init(id: UUID = UUID(), timestamp: Date = Date(), bpm: Double) {
        self.id = id; self.timestamp = timestamp; self.bpm = bpm
    }
}

/// 一次睡眠记录（从 HealthKit 睡眠分析读出的阶段拆解）。
struct SleepSession: Identifiable, Codable, Hashable {
    let id: UUID
    let start: Date
    let end: Date
    var hours: Double { max(0, end.timeIntervalSince(start) / 3600) }
    var deepMinutes: Double
    var remMinutes: Double
    var coreMinutes: Double
    var awakeMinutes: Double

    init(id: UUID = UUID(), start: Date, end: Date,
         deepMinutes: Double = 0, remMinutes: Double = 0,
         coreMinutes: Double = 0, awakeMinutes: Double = 0) {
        self.id = id; self.start = start; self.end = end
        self.deepMinutes = deepMinutes; self.remMinutes = remMinutes
        self.coreMinutes = coreMinutes; self.awakeMinutes = awakeMinutes
    }

    /// 睡眠效率：睡眠时长 / 在床时长。
    var efficiency: Double {
        let inBed = end.timeIntervalSince(start) / 60
        guard inBed > 0 else { return 0 }
        return min(1, (deepMinutes + remMinutes + coreMinutes) / inBed)
    }
}

/// 一天的健康指标聚合（健康页卡片用）。
struct HealthDay: Identifiable, Codable, Hashable {
    let id: UUID
    let date: Date
    var hrv: Double?
    var restingHR: Double?
    var heartRateAvg: Double?
    var bloodOxygen: Double?
    var steps: Double?
    var calories: Double?
    var sleepHours: Double?
    var weight: Double?
    var mindfulMinutes: Double?
    var respiratoryRate: Double?

    init(id: UUID = UUID(), date: Date) {
        self.id = id; self.date = date
    }
}

/// 身体年龄评估结果。
struct BioAgeResult: Codable, Hashable {
    let chronologicalAge: Int
    let bioAge: Int
    let delta: Int   // 负数 = 比实际年龄年轻

    var verdict: String {
        if delta <= -5 { return "状态很棒，身体比实际年龄年轻" }
        if delta < 0 { return "保持得不错，继续加油" }
        if delta == 0 { return "和实际年龄相当" }
        if delta <= 5 { return "略有透支，注意休息" }
        return "压力偏大，建议调整作息"
    }
}

/// 单条 AI 健康建议。
struct HealthInsight: Identifiable, Codable, Hashable {
    let id: UUID
    let category: String
    let title: String
    let detail: String
    let action: String
    let icon: String

    init(id: UUID = UUID(), category: String, title: String, detail: String, action: String, icon: String) {
        self.id = id; self.category = category; self.title = title
        self.detail = detail; self.action = action; self.icon = icon
    }
}
