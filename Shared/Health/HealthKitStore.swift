import Foundation
import HealthKit
import SwiftUI

/// HealthKit 查询错误的线程安全暂存。
///
/// HKSampleQuery 的回调在任意队列上执行，不能直接改 @MainActor 的 @Published 属性，
/// 用 Task 跳到主线程又会产生"错误还没落地就被读取"的时序问题。
/// 这里用一个独立的、非 actor 隔离的锁保护容器，回调里同步写入，await 返回后同步读出，
/// 顺序必然正确。
final class HealthQueryErrorLog: @unchecked Sendable {

    static let shared = HealthQueryErrorLog()

    private let lock = NSLock()
    private var text: String?

    var latest: String? {
        lock.lock()
        defer { lock.unlock() }
        return text
    }

    /// 只保留第一条：后续查询失败通常是同一个原因（例如缺 entitlement）的重复。
    func record(_ value: String) {
        lock.lock()
        if text == nil { text = value }
        lock.unlock()
    }

    func reset() {
        lock.lock()
        text = nil
        lock.unlock()
    }
}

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
    /// 最近一次 HealthKit 查询返回的错误原文。
    ///
    /// 这个字段是排障的关键：缺少 `com.apple.developer.healthkit` entitlement 时，
    /// `requestAuthorization` 往往一声不响地返回，系统授权面板根本不出现，
    /// 只有真正执行查询才会拿到 "Missing com.apple.developer.healthkit entitlement"。
    /// 以前查询把 error 参数丢掉了，所以界面毫无反应 —— 现在全部记下来。
    @Published var lastQueryError: String?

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
        if #available(iOS 15.0, *),
           let sleep = HKCategoryType.categoryType(forIdentifier: .sleepAnalysis) {
            types.insert(sleep)
        }
        if let cycle = HKCategoryType.categoryType(forIdentifier: .menstrualFlow) { types.insert(cycle) }
        #endif
        return types
    }

    /// 请求 HealthKit 授权。必须在 Info.plist 里声明 NSHealthShareUsageDescription。
    /// 注意：HealthKit 不公开"读权限是否已授予"，requestAuthorization 的 async 版本无返回值，
    /// 因此请求后通过实际能否读到数据来推断（见 checkAuthorization）。
    ///
    /// 返回 true 只代表"请求过程没抛错"，不代表用户同意了 —— 这一点必须由调用方
    /// 结合 `checkAuthorization` 的样本条数来判断，否则会出现"点完授权啥也没变"。
    @discardableResult
    func requestAuthorization() async -> Bool {
        authorizationError = nil
        lastQueryError = nil
        HealthQueryErrorLog.shared.reset()

        guard HKHealthStore.isHealthDataAvailable() else {
            authorizationError = "此设备不支持 HealthKit（需要 iPhone）"
            isAuthorized = false
            return false
        }
        do {
            try await store.requestAuthorization(toShare: [], read: Self.readTypes)
            // 授权结果由随后的实际读取决定
            await checkAuthorization()
            lastQueryError = HealthQueryErrorLog.shared.latest
            return true
        } catch {
            authorizationError = Self.friendlyMessage(for: error)
            isAuthorized = false
            return false
        }
    }

    /// 把 HealthKit 的英文错误翻译成能直接给用户看的说明。
    private static func friendlyText(_ text: String) -> String {
        if text.contains("entitlement") || text.contains("healthkit") || text.contains("HealthKit") {
            return "当前签名没有 HealthKit 权限（\(text)）。免费 Apple ID 侧载的 App 无法申请这项权限，系统不会弹出授权面板。请改用「导入健康数据」。"
        }
        return text
    }

    private static func friendlyMessage(for error: Error) -> String {
        friendlyText(error.localizedDescription)
    }

    /// 静默检查是否有可用的健康数据（不弹窗）。
    /// HealthKit 不暴露读授权状态；对未授权类型查询会返回空，因此用"能否读到数据"推断。
    func checkAuthorization() async {
        guard HKHealthStore.isHealthDataAvailable() else {
            isAuthorized = false
            authorizationError = "此设备不支持 HealthKit"
            return
        }
        lastQueryError = nil
        HealthQueryErrorLog.shared.reset()

        // 放宽到 30 天：偶尔几天没戴表，不应该被误判成「未授权」
        let hrv = await readHRVDaily(days: 30)
        if !hrv.isEmpty {
            isAuthorized = true
            authorizationError = nil
            lastQueryError = nil
            return
        }
        // HRV 为空时再看心率：戴过表但最近没触发 HRV 采样，也比"完全没数据"多一个判断依据
        let hr = await readHeartRateSamples(days: 7)
        isAuthorized = !hr.isEmpty

        lastQueryError = HealthQueryErrorLog.shared.latest

        if isAuthorized {
            authorizationError = "只读到心率数据，HRV 采样不足"
        } else if let queryError = lastQueryError {
            // 查询本身报错了（多半是缺 entitlement），把原文交出去，别用"请检查授权"糊过去
            authorizationError = Self.friendlyText(queryError)
        } else {
            authorizationError = "未读到健康数据：可能还没授权，或最近没有佩戴手表"
        }
    }

    // MARK: - HRV / 静息心率

    /// 读取过去 N 天的 HRV（SDNN，毫秒），按天聚合为日均值。
    func readHRVDaily(days: Int = 365) async -> [(date: Date, value: Double)] {
        guard let type = HKQuantityType.quantityType(forIdentifier: .heartRateVariabilitySDNN) else { return [] }
        let samples = await readQuantitySamples(type, days: days, unit: HKUnit.secondUnit(with: .milli))
        return aggregateByDay(samples)
    }

    /// 读取原始 HRV 样本（保留真实时间戳）。
    ///
    /// Apple Watch 的 HRV 是后台零星采集（Breathe、静息、随机测量），一天可能只有几次到几十次。
    /// 「当前压力」必须用最近一条原始样本，用日聚合会得到今天 0 点的均值，等于在展示昨天的状态。
    func readHRVSamples(days: Int = 2) async -> [(date: Date, value: Double)] {
        guard let type = HKQuantityType.quantityType(forIdentifier: .heartRateVariabilitySDNN) else { return [] }
        let samples = await readQuantitySamples(type, days: days, unit: HKUnit.secondUnit(with: .milli))
        return samples.map { (date: $0.startDate, value: $0.value) }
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

        // 顺序读取：本类为 @MainActor，async let 子任务不继承 actor 隔离，
        // 顺序 await 更稳妥（HealthKit 查询本身很快，无实质性能损失）。
        let hrvValues = await readHRVDaily(days: days)
        let rhrValues = await readRestingHRDaily(days: days)
        let stepValues = await readQuantityDaily(.stepCount, days: days, unit: .count())
        let calValues = await readQuantityDaily(.activeEnergyBurned, days: days, unit: .kilocalorie())
        let o2Values = await readQuantityDaily(.oxygenSaturation, days: days, unit: .percent())
        let weightValues = await readQuantityDaily(.bodyMass, days: days, unit: .gramUnit(with: .kilo))
        let respValues = await readQuantityDaily(.respiratoryRate, days: days, unit: HKUnit.count().unitDivided(by: HKUnit.minute()))
        let mindfulValues = await readMindfulDaily(days: days)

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

    // MARK: - 便捷：三端共享的真实压力结果

    /// 直接读取真实健康数据并计算当前压力结果。
    /// App / iOS 小组件 / Watch 三端共用，数据不足（未授权或样本太少）时返回 nil 让调用方降级。
    /// - Parameter days: 回溯天数，用于建立个人基线。
    func readCurrentStressResult(days: Int = 120) async -> StressResult? {
        let calendar = Calendar.current

        let hrvDaily = await readHRVDaily(days: days)
        guard !hrvDaily.isEmpty else { return nil }

        let rhrDaily = await readRestingHRDaily(days: days)
        let rhrMap = Dictionary(uniqueKeysWithValues: rhrDaily.map { (calendar.startOfDay(for: $0.date), $0.value) })
        // 静息心率缺失（某天没戴表）时用历史均值兜底，避免整天没有分数
        let rhrMean = rhrDaily.isEmpty
            ? 65
            : rhrDaily.map { $0.value }.reduce(0, +) / Double(rhrDaily.count)

        // 最近 48 小时的原始样本 —— 比日聚合更接近「现在」
        let recent = await readHRVSamples(days: 2)
        let recentDays = Set(recent.map { calendar.startOfDay(for: $0.date) })

        var readings: [(timestamp: Date, hrv: Double, restingHR: Double)] = []
        for d in hrvDaily {
            let day = calendar.startOfDay(for: d.date)
            if recentDays.contains(day) { continue }   // 有细粒度样本的日子，用原始点代替日均
            readings.append((timestamp: day, hrv: d.value, restingHR: rhrMap[day] ?? rhrMean))
        }
        for s in recent {
            let day = calendar.startOfDay(for: s.date)
            readings.append((timestamp: s.date, hrv: s.value, restingHR: rhrMap[day] ?? rhrMean))
        }
        readings.sort { $0.timestamp < $1.timestamp }

        // 3 条样本就能出分：基线不稳由 StressBaseline 的标准差下限兜底，
        // 不再要求「满 14 天」——否则刚戴表的两周只能看到演示数据。
        guard readings.count >= 3, let last = readings.last else { return nil }

        let samples = StressEngine.evaluateAll(readings)
        let baseline = StressBaseline.from(samples: samples)
        return StressEngine.evaluate(hrv: last.hrv, restingHR: last.restingHR, baseline: baseline)
    }

    // MARK: - 内部工具

    private func readQuantitySamples(_ type: HKQuantityType, days: Int, unit: HKUnit) async -> [(startDate: Date, value: Double)] {
        let calendar = Calendar.current
        let end = Date()
        guard let start = calendar.date(byAdding: .day, value: -days, to: end) else { return [] }
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        let sort = NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)

        return await withCheckedContinuation { (continuation: CheckedContinuation<[(startDate: Date, value: Double)], Never>) in
            let query = HKSampleQuery(sampleType: type, predicate: predicate,
                                      limit: HKObjectQueryNoLimit, sortDescriptors: [sort]) { _, samples, error in
                // 以前这里的 error 被直接丢掉，导致缺 entitlement 时完全无迹可寻
                if let error = error {
                    HealthQueryErrorLog.shared.record(error.localizedDescription)
                }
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
