import Foundation
import SwiftUI

/// 趋势图的时间范围。
enum TrendPeriod: String, CaseIterable, Identifiable {
    case day = "日"
    case week = "周"
    case month = "月"
    case year = "年"
    var id: String { rawValue }
}

/// iOS 端的主视图模型。
@MainActor
final class StressViewModel: ObservableObject {
    @Published var samples: [StressSample] = []
    @Published var habits: [HabitEntry] = []
    @Published var selectedPeriod: TrendPeriod = .week
    @Published var isLoading = true

    /// 是否使用真实 HealthKit 数据（false = 演示数据）。
    @Published var usingRealData = false
    @Published var dataSourceLabel = "演示数据"
    @Published var healthDays: [HealthDay] = []
    @Published var sleepSessions: [SleepSession] = []
    @Published var insights: [HealthInsight] = []
    @Published var healthStore = HealthKitStore.shared

    /// 个人基线（由全部样本统计）。
    var baseline: StressBaseline {
        StressBaseline.from(samples: samples)
    }

    /// 最新一次采样（当前压力状态）。
    var currentSample: StressSample? { samples.last }

    /// 当前压力结果（含 z 分数等细节）。
    var currentResult: StressResult? {
        guard let s = currentSample else { return nil }
        return StressEngine.evaluate(hrv: s.hrv, restingHR: s.restingHR, baseline: baseline)
    }

    /// 今日样本。
    var todaySamples: [StressSample] {
        let start = Calendar.current.startOfDay(for: Date())
        return samples.filter { $0.timestamp >= start }
    }

    /// 今日各习惯的合计值。
    func todayTotal(for type: HabitType) -> Double {
        let start = Calendar.current.startOfDay(for: Date())
        return habits.filter { $0.type == type && $0.date >= start }.reduce(0) { $0 + $1.value }
    }

    /// 按当前时间段聚合趋势数据（取每个时间桶的平均压力分）。
    var trendPoints: [TrendPoint] {
        let calendar = Calendar.current
        let now = Date()
        let bucket: Calendar.Component
        let count: Int
        switch selectedPeriod {
        case .day:   bucket = .hour;  count = 24
        case .week:  bucket = .day;   count = 7
        case .month: bucket = .day;   count = 30
        case .year:  bucket = .month; count = 12
        }

        let startDate: Date
        switch selectedPeriod {
        case .day:   startDate = calendar.startOfDay(for: now)
        case .week:  startDate = calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: now))!
        case .month: startDate = calendar.date(byAdding: .day, value: -29, to: calendar.startOfDay(for: now))!
        case .year:  startDate = calendar.date(byAdding: .month, value: -11, to: calendar.startOfDay(for: now))!
        }

        let relevant = samples.filter { $0.timestamp >= startDate }
        var grouped: [Date: [Double]] = [:]
        for s in relevant {
            let key = calendar.dateInterval(of: bucket, for: s.timestamp)?.start ?? s.timestamp
            grouped[key, default: []].append(s.score)
        }

        return (0..<count).compactMap { i in
            let key: Date
            switch selectedPeriod {
            case .day:   key = calendar.date(bySettingHour: i, minute: 0, second: 0, of: now) ?? now
            case .week:  key = calendar.date(byAdding: .day, value: i, to: startDate)!
            case .month: key = calendar.date(byAdding: .day, value: i, to: startDate)!
            case .year:  key = calendar.date(byAdding: .month, value: i, to: startDate)!
            }
            let values = grouped[key] ?? []
            let avg = values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
            return TrendPoint(date: key, score: avg, level: avg.map { StressLevel.from(score: $0) })
        }
    }

    /// 加载数据：优先读真实 HealthKit，数据不足时降级为演示数据。
    func load(forceMock: Bool = false) async {
        isLoading = true
        if !forceMock {
            await healthStore.checkAuthorization()
            if healthStore.isAuthorized {
                let hrvDaily = await healthStore.readHRVDaily(days: 365)
                let rhrDaily = await healthStore.readRestingHRDaily(days: 365)

                // 同一天同时有 HRV 和静息心率才算有效样本（至少 14 天才启用真实数据）
                let hrvMap = Dictionary(uniqueKeysWithValues: hrvDaily.map { ($0.date, $0.value) })
                let rhrMap = Dictionary(uniqueKeysWithValues: rhrDaily.map { ($0.date, $0.value) })
                let commonDates = Set(hrvMap.keys).intersection(rhrMap.keys).sorted()

                if commonDates.count >= 14 {
                    let readings = commonDates.map {
                        (timestamp: $0, hrv: hrvMap[$0]!, restingHR: rhrMap[$0]!)
                    }
                    samples = StressEngine.evaluateAll(readings)
                    usingRealData = true
                    dataSourceLabel = "真实健康数据"
                }
            }
        }

        if !usingRealData {
            samples = MockDataProvider.generateSamples(days: 365)
            dataSourceLabel = "演示数据 · 授权后自动切换"
        }

        // 习惯数据：演示基底，真实的步数/正念从 HealthKit 覆盖
        habits = MockDataProvider.generateHabits(days: 30)
        healthDays = await healthStore.readHealthDays(days: 90)

        if #available(iOS 15.0, *) {
            sleepSessions = await healthStore.readSleepSessions(days: 30)
        }

        // 用真实数据覆盖今日习惯值
        if let today = healthDays.first {
            if let steps = today.steps, steps > 0 {
                habits.append(HabitEntry(type: .steps, value: steps))
            }
            if let mindful = today.mindfulMinutes, mindful > 0 {
                habits.append(HabitEntry(type: .breathing, value: mindful))
            }
        }

        refreshInsights()
        isLoading = false
    }

    /// 请求 HealthKit 授权并重新加载。
    func enableHealthKit() async {
        await healthStore.requestAuthorization()
        usingRealData = false
        await load()
    }

    /// 重新生成洞察。
    func refreshInsights() {
        insights = InsightEngine.insights(days: healthDays, pressure: currentResult, sleep: sleepSessions)
    }

    /// 身体年龄（用 Age 分组的默认 30，实际可让用户设置）。
    func bioAge(age: Int = 30) -> BioAgeResult {
        let recent = Array(healthDays.prefix(30))
        func avg(_ k: (HealthDay) -> Double?) -> Double? {
            let v = recent.compactMap(k).filter { $0 > 0 }
            return v.isEmpty ? nil : v.reduce(0, +) / Double(v.count)
        }
        var bmi: Double?
        if let w = avg({ $0.weight }) { bmi = w / 1.7 / 1.7 }  // 默认身高 1.7m
        return InsightEngine.bioAge(age: age, avgHRV: avg { $0.hrv },
                                    avgRestingHR: avg { $0.restingHR },
                                    avgSleepHours: avg { $0.sleepHours },
                                    bmi: bmi, avgBloodOxygen: avg { $0.bloodOxygen })
    }

    /// 新增一条习惯记录（用户点击 + 时调用）。
    func addHabit(_ type: HabitType, value: Double) {
        habits.append(HabitEntry(date: Date(), type: type, value: value))
    }
}

/// 趋势图的单个点。score 为 nil 表示该时间段没有数据。
struct TrendPoint: Identifiable {
    let id = UUID()
    let date: Date
    let score: Double?
    let level: StressLevel?
}
