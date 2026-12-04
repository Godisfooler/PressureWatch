import Foundation
import HealthKit
import SwiftUI

/// 真实健康数据源 —— 通过 HealthKit 读取 iPhone / Apple Watch 采集的数据。
///
/// 所有读取都在用户授权后进行，数据不出设备（符合 StressWatch 的隐私承诺）。
/// 若用户拒绝授权或某类数据不存在，对应字段返回 nil，界面自动降级显示。
@MainActor
final class HealthKitStore: ObservableObject {

    static let shared = HealthKitStore()

    /// 当前授权状态（用于 UI 提示）。
    @Published var isAuthorized = false
    @Published var authorizationError: String?

    private let store = HKHealthStore()

    /// 需要读取的数据类型。
    static var readTypes: Set<HKObjectType> {
        var types: Set<HKObjectType> = []
        if let hrv = HKQuantityType.quantityType(forIdentifier: .heartRateVariabilitySDNN) { types.insert(hrv) }
        if let rhr = HKQuantityType.quantityType(forIdentifier: .restingHeartRate) { types.insert(rhr) }
        if let hr = HKQuantityType.quantityType(forIdentifier: .heartRate) { types.insert(hr) }
        if let o2 = HKQuantityType.quantityType(forIdentifier: .oxygenSaturation) { types.insert(o2) }
        if let steps = HKQuantityType.quantityType(forIdentifier: .stepCount) { types.insert(steps) }
        if let cal = HKQuantityType.quantityType(forIdentifier: .activeEnergyBurned) { types.insert(cal) }
        if let weight = HKQuantityType.quantityType(forIdentifier: .bodyMass) { types.insert(weight) }
        if let mindful = HKCategoryType.categoryType(forIdentifier: .mindfulSession) { types.insert(mindful) }
        if let resp = HKQuantityType.quantityType(forIdentifier: .respiratoryRate) { types.insert(resp) }
        #if os(iOS)
        if #available(iOS 15.0, *) {
            types.insert(HKCategoryType.categoryType(forIdentifier: .sleepAnalysis)!)
        }
        if let cycle = HKCategoryType.categoryType(forIdentifier: .menstrualFlow) { types.insert(cycle) }
        #endif
        return types
    }

    /// 请求 HealthKit 授权。必须在 Info.plist 里声明 NSHealthShareUsageDescription。
    func requestAuthorization() async {
        guard HKHealthStore.isHealthDataAvailable() else {
            authorizationError = "此设备不支持 HealthKit（需要 iPhone）"
            return
        }
        do {
            try await store.requestAuthorization(toShare: [], read: Self.readTypes)
            isAuthorized = true
            authorizationError = nil
        } catch {
            authorizationError = error.localizedDescription
            isAuthorized = false
        }
    }

    /// 静默检查是否已授权（不弹窗）。
    func checkAuthorization() async {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        // HealthKit 没有公开的"是否已读授权"API，尝试读取一次来触发状态检查。
        // 这里用最轻量的请求：读一条 HRV 样本。
        guard let type = HKQuantityType.quantityType(forIdentifier: .heartRateVariabilitySDNN) else { return }
        do {
            let result = try await store.requestAuthorization(toShare: [], read: [type])
            isAuthorized = result
        } catch {
            isAuthorized = false
        }
    }

    // MARK: - HRV / 静息心率

    /// 读取过去 N 天的 HRV（SDNN，毫秒），按天聚合为日均值。
    func readHRVDaily(days: Int = 365) async -> [(date: Date, value: Double)] {
        guard let type = HKQuantityType.quantityType(forIdentifier: .heartRateVariabilitySDNN) else { return [] }
        let samples = await readQuantitySamples(type, days: days, unit: HKUnit.secondUnit(with: .milli))
        return aggregateByDay(samples)
    }

    /// 读取过去 N 天的静息心率（bpm），按天聚合。
    func readRestingHRDaily(days: Int = 365) async -> [(date: Date, value: Double)] {
        guard let type = HKQuantityType.quantityType(forIdentifier: .restingHeartRate) else { return [] }
        let samples = await readQuantitySamples(type, days: days, unit: HKUnit.count().unitDivided(by: HKUnit.minute()))
        return aggregateByDay(samples)
    }

    /// 读取指定天数内的心率原始样本。
    func readHeartRateSamples(days: Int = 7) async -> [HeartRateSample] {
        guard let type = HKQuantityType.quantityType(forIdentifier: .heartRate) else { return [] }
        let samples = await readQuantitySamples(type, days: days, unit: HKUnit.count().unitDivided(by: HKUnit.minute()))
        return samples.map { HeartRateSample(timestamp: $0.startDate, bpm: $0.value) }
    }

    // MARK: - 睡眠

    #if os(iOS)
    /// 读取过去 N 天的睡眠记录，按「每晚」聚合。
    @available(iOS 15.0, *)
    func readSleepSessions(days: Int = 30) async -> [SleepSession] {
        guard let type = HKCategoryType.categoryType(forIdentifier: .sleepAnalysis) else { return [] }
        let calendar = Calendar.current
        let end = Date()
        guard let start = calendar.date(byAdding: .day, value: -days, to: end) else { return [] }
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        let sort = NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)

        let categories: [HKSample] = await withCheckedContinuation { continuation in
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: [sort]) { _, samples, _ in
                continuation.resume(returning: samples ?? [])
            }
            store.execute(query)
        }

        // 按「同一晚」分组：以起床日期为 key（中午 12 点前算同一晚）。
        var groups: [Date: [HKCategorySample]] = [:]
        for case let s as HKCategorySample in categories {
            let nightKey = calendar.startOfDay(for: s.endDate)
            groups[nightKey, default: []].append(s)
        }

        return groups.map { key, items in
            var deep = 0.0, rem = 0.0, core = 0.0, awake = 0.0
            var earliest = key, latest = key
            for s in items {
                let minutes = s.endDate.timeIntervalSince(s.startDate) / 60
                switch s.value {
                case HKCategoryValueSleepAnalysis.asleepDeep.rawValue: deep += minutes
                case HKCategoryValueSleepAnalysis.asleepREM.rawValue: rem += minutes
                case HKCategoryValueSleepAnalysis.asleepCore.rawValue: core += minutes
                case HKCategoryValueSleepAnalysis.awake.rawValue: awake += minutes
                default:
                    if #available(iOS 16.0, *) {
                        if s.value == HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue { core += minutes }
                    }
                }
                earliest = min(earliest, s.startDate)
                latest = max(latest, s.endDate)
            }
            return SleepSession(start: earliest, end: latest, deepMinutes: deep,
                                remMinutes: rem, coreMinutes: core, awakeMinutes: awake)
        }
        .sorted { $0.start < $1.start }
    }
    #endif

    // MARK: - 综合健康日数据

    /// 读取过去 N 天的全部健康指标，聚合为按天的快照。
    func readHealthDays(days: Int = 90) async -> [HealthDay] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())

        async let hrvs = readHRVDaily(days: days)
        async let rhrs = readRestingHRDaily(days: days)
        async let steps = readQuantityDaily(.stepCount, days: days, unit: .count())
        async let cals = readQuantityDaily(.activeEnergyBurned, days: days, unit: .kilocalorie())
        async let oxygens = readQuantityDaily(.oxygenSaturation, days: days, unit: .percent())
        async let weights = readQuantityDaily(.bodyMass, days: days, unit: .gramUnit(with: .kilo))
        async let respiratory = readQuantityDaily(.respiratoryRate, days: days, unit: HKUnit.count().unitDivided(by: HKUnit.minute()))
        async let mindfuls = readMindfulDaily(days: days)

        let hrvValues = await hrvs
        let rhrValues = await rhrs
        let stepValues = await steps
        let calValues = await cals
        let o2Values = await oxygens
        let weightValues = await weights
        let respValues = await respiratory
        let mindfulValues = await mindfuls

        let hrvMap = Dictionary(uniqueKeysWithValues: hrvValues.map { (calendar.startOfDay(for: $0.date), $0.value) })
        let rhrMap = Dictionary(uniqueKeysWithValues: rhrValues.map { (calendar.startOfDay(for: $0.date), $0.value) })
        let stepMap = Dictionary(uniqueKeysWithValues: stepValues.map { (calendar.startOfDay(for: $0.date), $0.value) })
        let calMap = Dictionary(uniqueKeysWithValues: calValues.map { (calendar.startOfDay(for: $0.date), $0.value) })
        let o2Map = Dictionary(uniqueKeysWithValues: o2Values.map { (calendar.startOfDay(for: $0.date), $0.value) })
        let weightMap = Dictionary(uniqueKeysWithValues: weightValues.map { (calendar.startOfDay(for: $0.date), $0.value) })
        let respMap = Dictionary(uniqueKeysWithValues: respValues.map { (calendar.startOfDay(for: $0.date), $0.value) })
        let mindfulMap = Dictionary(uniqueKeysWithValues: mindfulValues.map { (calendar.startOfDay(for: $0.date), $0.value) })

        #if os(iOS)
        var sleepMap: [Date: Double] = [:]
        if #available(iOS 15.0, *) {
            let sessions = await readSleepSessions(days: days)
            for s in sessions {
                let key = calendar.startOfDay(for: s.end)
                sleepMap[key] = (sleepMap[key] ?? 0) + s.hours
            }
        }
        #else
        let sleepMap: [Date: Double] = [:]
        #endif

        return (0..<days).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: -offset, to: today) else { return nil }
            let day = HealthDay(date: date)
            var d = day
            d.hrv = hrvMap[date]; d.restingHR = rhrMap[date]
            d.steps = stepMap[date]; d.calories = calMap[date]
            d.bloodOxygen = o2Map[date]; d.weight = weightMap[date]
            d.respiratoryRate = respMap[date]; d.mindfulMinutes = mindfulMap[date]
            d.sleepHours = sleepMap[date]
            return d
        }
    }

    // MARK: - 内部工具

    private func readQuantitySamples(_ type: HKQuantityType, days: Int, unit: HKUnit) async -> [(startDate: Date, value: Double)] {
        let calendar = Calendar.current
        let end = Date()
        guard let start = calendar.date(byAdding: .day, value: -days, to: end) else { return [] }
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        let sort = NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)

        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(sampleType: type, predicate: predicate,
                                      limit: HKObjectQueryNoLimit, sortDescriptors: [sort]) { _, samples, _ in
                let values = (samples as? [HKQuantitySample])?.map {
                    (startDate: $0.startDate, value: $0.quantity.doubleValue(for: unit))
                } ?? []
                continuation.resume(returning: values)
            }
            store.execute(query)
        }
    }

    private func readQuantityDaily(_ identifier: HKQuantityTypeIdentifier, days: Int, unit: HKUnit) async -> [(date: Date, value: Double)] {
        guard let type = HKQuantityType.quantityType(forIdentifier: identifier) else { return [] }
        let samples = await readQuantitySamples(type, days: days, unit: unit)
        return aggregateByDay(samples, sum: true)
    }

    private func readMindfulDaily(days: Int) async -> [(date: Date, value: Double)] {
        guard let type = HKCategoryType.categoryType(forIdentifier: .mindfulSession) else { return [] }
        let calendar = Calendar.current
        let end = Date()
        guard let start = calendar.date(byAdding: .day, value: -days, to: end) else { return [] }
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        let samples: [HKSample] = await withCheckedContinuation { continuation in
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, s, _ in
                continuation.resume(returning: s ?? [])
            }
            store.execute(query)
        }
        var grouped: [Date: Double] = [:]
        for s in samples {
            let key = calendar.startOfDay(for: s.startDate)
            grouped[key, default: 0] += s.endDate.timeIntervalSince(s.startDate) / 60
        }
        return grouped.map { (date: $0.key, value: $0.value) }
    }

    /// 按天聚合：默认取均值，sum=true 时求和（步数、卡路里等累加型指标）。
    private func aggregateByDay(_ samples: [(startDate: Date, value: Double)], sum: Bool = false) -> [(date: Date, value: Double)] {
        let calendar = Calendar.current
        var grouped: [Date: [Double]] = [:]
        for s in samples {
            let key = calendar.startOfDay(for: s.startDate)
            grouped[key, default: []].append(s.value)
        }
        return grouped.map { key, values in
            let v = sum ? values.reduce(0, +) : values.reduce(0, +) / Double(values.count)
            return (date: key, value: v)
        }.sorted { $0.date < $1.date }
    }
}
