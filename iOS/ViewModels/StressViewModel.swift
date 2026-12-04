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
    /// 数据来自本地导入（健康导出文件 / 快捷指令），而不是 HealthKit。
    @Published var usingImportedData = false
    /// 正在请求授权（界面显示转圈，避免"点了没反应"的错觉）。
    @Published var isRequestingAuth = false
    /// 最近一次授权尝试的结果说明，直接展示给用户。
    @Published var authMessage: String?
    /// 诊断计数：读到多少天 / 多少条。
    @Published var diagHRVDays = 0
    @Published var diagRHRDays = 0
    @Published var diagHRCount = 0
    @Published var diagImportedCount = 0
    @Published var healthDays: [HealthDay] = []
    @Published var sleepSessions: [SleepSession] = []
    @Published var insights: [HealthInsight] = []
    @Published var healthStore = HealthKitStore.shared
    /// 用户设置（身高/年龄/目标等），持久化到共享容器。
    @Published var profile: UserProfile = SharedDataStore.loadProfile() {
        didSet { SharedDataStore.saveProfile(profile) }
    }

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
        case .week:  startDate = calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: now)) ?? now
        case .month: startDate = calendar.date(byAdding: .day, value: -29, to: calendar.startOfDay(for: now)) ?? now
        case .year:  startDate = calendar.date(byAdding: .month, value: -11, to: calendar.startOfDay(for: now)) ?? now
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
            case .week:  key = calendar.date(byAdding: .day, value: i, to: startDate) ?? startDate
            case .month: key = calendar.date(byAdding: .day, value: i, to: startDate) ?? startDate
            case .year:  key = calendar.date(byAdding: .month, value: i, to: startDate) ?? startDate
            }
            let values = grouped[key] ?? []
            let avg = values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
            return TrendPoint(date: key, score: avg, level: avg.map { StressLevel.from(score: $0) })
        }
    }

    // MARK: - 节律 / 预测 / 报告

    /// 未来 3 小时的压力预测（基于最近 6 小时线性外推）。
    var forecast: [ForecastPoint] {
        PatternAnalyzer.forecast(samples)
    }

    /// 连续达标天数（日均压力低于用户设定的阈值）。
    var streak: Int {
        PatternAnalyzer.currentStreak(samples: samples, threshold: Double(profile.streakThreshold))
    }

    /// 24 小时压力画像（取近 30 天，避免样本太稀疏）。
    var hourlyProfile: [HourProfile] {
        PatternAnalyzer.hourlyProfile(Array(samples.suffix(24 * 30)))
    }

    /// 周内节律（周一至周日）。
    var weekdayProfile: [WeekdayProfile] {
        PatternAnalyzer.weekdayProfile(Array(samples.suffix(24 * 60)))
    }

    /// 指标相关性（睡眠 / 步数 / 咖啡因 / 呼吸练习）。
    var correlations: [MetricCorrelation] {
        PatternAnalyzer.correlations(samples: samples, healthDays: healthDays, habits: habits)
    }

    /// 生成指定周期的报告。
    func makeReport(_ period: StressReport.Period) -> StressReport {
        StressReport.make(
            period: period,
            samples: samples,
            healthDays: healthDays,
            habits: habits,
            baseline: baseline
        )
    }

    /// 加载数据：优先读真实 HealthKit，数据不足时降级为演示数据。
    func load(forceMock: Bool = false) async {
        isLoading = true
        defer { isLoading = false }

        usingRealData = false
        usingImportedData = false

        if !forceMock {
            await healthStore.checkAuthorization()
            if healthStore.isAuthorized {
                usingRealData = await loadRealSamples()
            }
            // HealthKit 拿不到时（免费账号侧载根本不给授权），退到本地导入的数据
            if !usingRealData {
                usingRealData = loadImportedSamples()
                usingImportedData = usingRealData
            }
        }

        if !usingRealData {
            samples = MockDataProvider.generateSamples(days: 365)
            dataSourceLabel = "演示数据 · 授权后自动切换"
        }

        diagImportedCount = LocalSampleStore.count

        // 习惯：优先读持久化记录；首次使用时用演示数据打底并落盘，之后重启不丢
        let persisted = SharedDataStore.loadHabits()
        if persisted.isEmpty {
            habits = MockDataProvider.generateHabits(days: 30)
            SharedDataStore.saveHabits(habits)
        } else {
            habits = persisted
        }

        healthDays = await healthStore.readHealthDays(days: 90)

        if #available(iOS 15.0, *) {
            sleepSessions = await healthStore.readSleepSessions(days: 30)
        }

        // 用真实数据覆盖今日习惯值（步数/正念/睡眠），但只临时展示，不重复落盘
        if let today = healthDays.first {
            if let steps = today.steps, steps > 0 {
                habits.append(HabitEntry(type: .steps, value: steps))
            }
            if let mindful = today.mindfulMinutes, mindful > 0 {
                habits.append(HabitEntry(type: .breathing, value: mindful))
            }
            if let sleep = today.sleepHours, sleep > 0 {
                habits.append(HabitEntry(type: .sleep, value: sleep))
            }
        }

        // 写入压力快照，供 iOS 小组件 / Watch 直接读取，无需各自读 HealthKit
        if let result = currentResult {
            SharedDataStore.saveSnapshot(PressureSnapshot(from: result, usingRealData: usingRealData))

            // 压力预警：满足阈值 + 未被免打扰拦住时弹一条本地通知
            await StressAlertCenter.shared.evaluate(
                score: result.score,
                level: result.level,
                hrv: result.hrv,
                profile: profile
            )

            // 锁屏 / 灵动岛实时压力
            StressLiveActivity.shared.sync(
                result: result,
                forecast: forecast.first?.score,
                enabled: profile.liveActivityEnabled
            )
        }

        refreshInsights()
    }

    /// 读取真实 HealthKit 数据，成功返回 true。
    ///
    /// 两段拼接：365 天的日聚合负责长周期趋势与个人基线，最近 48 小时用**原始** HRV 样本，
    /// 这样「当前压力」和日内曲线反映的是刚刚的读数，而不是今天 0 点的日均值。
    /// 有细粒度样本的日期会替代当天的日均点，避免同一天出现两个重叠的点。
    private func loadRealSamples() async -> Bool {
        let calendar = Calendar.current

        let hrvDaily = await healthStore.readHRVDaily(days: 365)
        guard !hrvDaily.isEmpty else { return false }

        let rhrDaily = await healthStore.readRestingHRDaily(days: 365)
        let rhrMap = Dictionary(uniqueKeysWithValues: rhrDaily.map { (calendar.startOfDay(for: $0.date), $0.value) })
        let rhrMean = rhrDaily.isEmpty
            ? 65
            : rhrDaily.map { $0.value }.reduce(0, +) / Double(rhrDaily.count)

        let recent = await healthStore.readHRVSamples(days: 2)
        let recentDays = Set(recent.map { calendar.startOfDay(for: $0.date) })

        var readings: [(timestamp: Date, hrv: Double, restingHR: Double)] = []
        for d in hrvDaily {
            let day = calendar.startOfDay(for: d.date)
            if recentDays.contains(day) { continue }
            readings.append((timestamp: day, hrv: d.value, restingHR: rhrMap[day] ?? rhrMean))
        }
        for s in recent {
            let day = calendar.startOfDay(for: s.date)
            readings.append((timestamp: s.date, hrv: s.value, restingHR: rhrMap[day] ?? rhrMean))
        }
        readings.sort { $0.timestamp < $1.timestamp }

        // 3 条就够出分；基线不稳的情况由 StressBaseline 的标准差下限处理
        guard readings.count >= 3 else { return false }

        samples = StressEngine.evaluateAll(readings)
        dataSourceLabel = "真实健康数据 · Apple Watch"
        return true
    }

    /// 请求 HealthKit 授权并重新加载。
    ///
    /// 关键在于：requestAuthorization 不抛错 ≠ 用户同意了。缺少 HealthKit entitlement 时
    /// 它往往是静默返回，系统面板根本不出现。所以这里必须把「读到了多少」回显到界面，
    /// 否则用户看到的就是"点了没反应"。
    func enableHealthKit() async {
        await requestHealthAccess()
    }

    /// 请求健康授权，并把结果如实反馈（成功 / 失败原因 / 什么都没发生）。
    func requestHealthAccess() async {
        guard !isRequestingAuth else { return }
        isRequestingAuth = true
        authMessage = nil
        healthStore.authorizationError = nil
        healthStore.lastQueryError = nil

        await healthStore.requestAuthorization()
        await refreshDiagnostics()

        if let error = healthStore.authorizationError {
            authMessage = "授权失败：\(error)"
        } else if let queryError = healthStore.lastQueryError {
            authMessage = "读取被系统拒绝：\(queryError)"
        } else if diagHRVDays == 0 && diagRHRDays == 0 && diagHRCount == 0 {
            authMessage = "系统没有弹出授权面板，也没读到任何数据。免费 Apple ID 侧载的 App 拿不到 HealthKit 权限，这是苹果的账号限制，不是 App 的问题。请用下面的「导入健康数据」，一样能拿到真实的 HRV 与静息心率。"
        } else {
            authMessage = "已连接：HRV \(diagHRVDays) 天、静息心率 \(diagRHRDays) 天、心率 \(diagHRCount) 条"
        }

        await load()
        isRequestingAuth = false
    }

    /// 刷新诊断计数（设置页展示用）。
    func refreshDiagnostics() async {
        let hrv = await healthStore.readHRVDaily(days: 365)
        diagHRVDays = hrv.count
        let rhr = await healthStore.readRestingHRDaily(days: 365)
        diagRHRDays = rhr.count
        let hr = await healthStore.readHeartRateSamples(days: 7)
        diagHRCount = hr.count
        diagImportedCount = LocalSampleStore.count
    }

    // MARK: - 导入真实数据（不依赖 HealthKit 授权）

    /// 从「健康」App 导出的 export.xml 导入读数。返回给用户看的结果文案。
    func importHealthExport(url: URL) async -> String {
        let result = await Task.detached(priority: .userInitiated) {
            HealthExportParser.parse(url: url)
        }.value

        if let error = result.error, result.readings.isEmpty {
            return error
        }
        let added = LocalSampleStore.append(result.readings)
        await load()
        await refreshDiagnostics()

        if added == 0 {
            return "这些记录之前已经导入过了（共 \(result.hrvCount) 条 HRV、\(result.restingHRCount) 条静息心率）"
        }
        return "导入成功：新增 \(added) 条读数（HRV \(result.hrvCount) 条、静息心率 \(result.restingHRCount) 条）"
    }

    /// 清空已导入的读数。
    func clearImportedData() async {
        LocalSampleStore.clear()
        await load()
        await refreshDiagnostics()
    }

    /// 处理 pressurewatch://ingest?hrv=48&rhr=68&t=<Unix 时间戳>
    ///
    /// 快捷指令可以每天读一次 HealthKit（快捷指令自己是有权限的），把结果打开这个链接写进来，
    /// 等于在免费账号下实现了半自动的真实数据采集。
    func handleIncomingURL(_ url: URL) async {
        guard url.scheme?.lowercased() == "pressurewatch" else { return }
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        func number(_ name: String) -> Double? {
            guard let text = components?.queryItems?.first(where: { $0.name == name })?.value else { return nil }
            return Double(text)
        }
        let hrv = number("hrv")
        let rhr = number("rhr")
        guard hrv != nil || rhr != nil else { return }

        let stamp = number("t").map { Date(timeIntervalSince1970: $0) } ?? Date()
        LocalSampleStore.append([ImportedReading(timestamp: stamp, hrv: hrv, restingHR: rhr)])
        await load()
        await refreshDiagnostics()
    }

    /// 用本地导入的读数构造样本序列，条数不足 3 时返回 false 让调用方降级。
    private func loadImportedSamples() -> Bool {
        let items = LocalSampleStore.readings()
        let readings = LocalSampleStore.stressReadings(from: items)
        guard readings.count >= 3 else { return false }
        samples = StressEngine.evaluateAll(readings)
        dataSourceLabel = "导入的健康数据"
        diagImportedCount = items.count
        return true
    }

    /// 重新生成洞察。
    func refreshInsights() {
        insights = InsightEngine.insights(days: healthDays, pressure: currentResult, sleep: sleepSessions)
    }

    /// 身体年龄 —— 使用用户设置的实际年龄、身高，体重优先取 HealthKit 再回退到设置值。
    func bioAge() -> BioAgeResult {
        let recent = Array(healthDays.prefix(30))
        func avg(_ k: (HealthDay) -> Double?) -> Double? {
            let v = recent.compactMap(k).filter { $0 > 0 }
            return v.isEmpty ? nil : v.reduce(0, +) / Double(v.count)
        }
        let heightM = max(1.0, profile.heightCm / 100)
        let weight = avg({ $0.weight }) ?? profile.weightKg
        let bmi = weight.map { $0 / heightM / heightM }
        return InsightEngine.bioAge(age: profile.age, avgHRV: avg { $0.hrv },
                                    avgRestingHR: avg { $0.restingHR },
                                    avgSleepHours: avg { $0.sleepHours },
                                    bmi: bmi, avgBloodOxygen: avg { $0.bloodOxygen })
    }

    /// 新增一条习惯记录（用户点击 + 时调用），同时持久化。
    func addHabit(_ type: HabitType, value: Double, note: String? = nil) {
        let entry = HabitEntry(date: Date(), type: type, value: value, note: note)
        habits.append(entry)
        SharedDataStore.appendHabit(entry)
    }

    /// 更新设置并立即重算洞察。
    func updateProfile(_ block: (inout UserProfile) -> Void) {
        block(&profile)
        refreshInsights()
    }
}

/// 趋势图的单个点。score 为 nil 表示该时间段没有数据。
struct TrendPoint: Identifiable {
    let id = UUID()
    let date: Date
    let score: Double?
    let level: StressLevel?
}
