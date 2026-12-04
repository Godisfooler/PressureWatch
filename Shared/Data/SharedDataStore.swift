import Foundation

/// 用户偏好设置 —— 持久化，跨设备组件共享。
struct UserProfile: Codable, Hashable {
    var age: Int = 30
    var heightCm: Double = 170
    var biologicalSex: String = "未设置"   // 男 / 女 / 未设置
    var weightKg: Double? = nil            // nil 时优先用 HealthKit 体重
    var stepGoal: Double = 8000
    var waterGoal: Double = 8
    var remindersEnabled: Bool = true
    var hapticEnabled: Bool = true
    var healthKitEnabled: Bool = false

    // MARK: - 压力预警（StressWatch 的高级提醒设置）
    /// 触发预警的压力阈值（0-100）。
    var alertThreshold: Int = 75
    /// 每天的预警上限，超出后当天不再打扰。
    var alertDailyLimit: Int = 2
    /// 免打扰开始/结束小时（24 小时制），例如 23 → 7。
    var quietStartHour: Int = 23
    var quietEndHour: Int = 7
    /// 是否开启「高压力自动启动呼吸引导」提示。
    var suggestBreathingOnHigh: Bool = true
    /// 是否在锁屏 / 灵动岛显示实时压力（Live Activity）。
    var liveActivityEnabled: Bool = true
    /// 连续达标的目标阈值（日均压力低于此值算达标）。
    var streakThreshold: Int = 55

    static let `default` = UserProfile()
}

extension UserProfile {
    /// 容错解码：旧版本存档缺少新字段时用默认值补齐，避免用户设置整体丢失。
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        age = try c.decodeIfPresent(Int.self, forKey: .age) ?? 30
        heightCm = try c.decodeIfPresent(Double.self, forKey: .heightCm) ?? 170
        biologicalSex = try c.decodeIfPresent(String.self, forKey: .biologicalSex) ?? "未设置"
        weightKg = try c.decodeIfPresent(Double.self, forKey: .weightKg)
        stepGoal = try c.decodeIfPresent(Double.self, forKey: .stepGoal) ?? 8000
        waterGoal = try c.decodeIfPresent(Double.self, forKey: .waterGoal) ?? 8
        remindersEnabled = try c.decodeIfPresent(Bool.self, forKey: .remindersEnabled) ?? true
        hapticEnabled = try c.decodeIfPresent(Bool.self, forKey: .hapticEnabled) ?? true
        healthKitEnabled = try c.decodeIfPresent(Bool.self, forKey: .healthKitEnabled) ?? false
        alertThreshold = try c.decodeIfPresent(Int.self, forKey: .alertThreshold) ?? 75
        alertDailyLimit = try c.decodeIfPresent(Int.self, forKey: .alertDailyLimit) ?? 2
        quietStartHour = try c.decodeIfPresent(Int.self, forKey: .quietStartHour) ?? 23
        quietEndHour = try c.decodeIfPresent(Int.self, forKey: .quietEndHour) ?? 7
        suggestBreathingOnHigh = try c.decodeIfPresent(Bool.self, forKey: .suggestBreathingOnHigh) ?? true
        liveActivityEnabled = try c.decodeIfPresent(Bool.self, forKey: .liveActivityEnabled) ?? true
        streakThreshold = try c.decodeIfPresent(Int.self, forKey: .streakThreshold) ?? 55
    }
}

/// 压力快照 —— 由主 App 写入共享容器，iOS 小组件 / Watch 读取，避免重复读 HealthKit。
struct PressureSnapshot: Codable, Hashable {
    let score: Double
    let level: StressLevel
    let hrv: Double
    let restingHR: Double
    let hrvZ: Double
    let hrZ: Double
    let timestamp: Date
    let usingRealData: Bool

    init(from result: StressResult, usingRealData: Bool) {
        self.score = result.score
        self.level = result.level
        self.hrv = result.hrv
        self.restingHR = result.restingHR
        self.hrvZ = result.hrvZ
        self.hrZ = result.hrZ
        self.timestamp = Date()
        self.usingRealData = usingRealData
    }
}

/// 共享数据层 —— 基于 App Group 的 UserDefaults。
///
/// App 与小组件、Watch 通过同一个 App Group 容器读写，实现：
/// - 习惯记录、用户设置持久化（重启不丢）
/// - 压力快照跨组件共享（Widget/Watch 直接读，无需各自读 HealthKit）
/// 若 App Group 不可用（模拟器/未配置），自动降级到 standard，功能不受影响。
enum SharedDataStore {
    static let appGroupID = "group.com.example.pressurewatch"

    private static let defaults: UserDefaults = UserDefaults(suiteName: appGroupID) ?? .standard

    private enum Key {
        static let habits = "habits.v1"
        static let profile = "profile.v1"
        static let snapshot = "pressure.snapshot.v1"
        static let lastHapticDay = "haptic.lastday.v1"
        static let exportHistory = "export.history.v1"
        static let alertLog = "alert.log.v1"
    }

    // MARK: - 习惯记录

    static func loadHabits() -> [HabitEntry] {
        guard let data = defaults.data(forKey: Key.habits),
              let items = try? JSONDecoder().decode([HabitEntry].self, from: data) else { return [] }
        return items
    }

    static func saveHabits(_ items: [HabitEntry]) {
        // 只保留最近 90 天，避免数据无限膨胀
        let cutoff = Calendar.current.date(byAdding: .day, value: -90, to: Date()) ?? Date.distantPast
        let trimmed = items.filter { $0.date >= cutoff }
        if let data = try? JSONEncoder().encode(trimmed) {
            defaults.set(data, forKey: Key.habits)
        }
    }

    static func appendHabit(_ entry: HabitEntry) {
        var items = loadHabits()
        items.append(entry)
        saveHabits(items)
    }

    // MARK: - 用户设置

    static func loadProfile() -> UserProfile {
        guard let data = defaults.data(forKey: Key.profile),
              let p = try? JSONDecoder().decode(UserProfile.self, from: data) else { return .default }
        return p
    }

    static func saveProfile(_ profile: UserProfile) {
        if let data = try? JSONEncoder().encode(profile) {
            defaults.set(data, forKey: Key.profile)
        }
    }

    // MARK: - 压力快照（跨组件共享）

    static func loadSnapshot() -> PressureSnapshot? {
        guard let data = defaults.data(forKey: Key.snapshot),
              let s = try? JSONDecoder().decode(PressureSnapshot.self, from: data) else { return nil }
        return s
    }

    static func saveSnapshot(_ snapshot: PressureSnapshot) {
        if let data = try? JSONEncoder().encode(snapshot) {
            defaults.set(data, forKey: Key.snapshot)
        }
    }

    // MARK: - 预警节流（压力预警 / Watch 震动共用）

    /// 今天已经发过多少次预警。
    static func alertCountToday() -> Int {
        let start = Calendar.current.startOfDay(for: Date())
        return lock.withLock {
            alertLog().filter { $0 >= start }.count
        }
    }

    /// 记录一次预警，返回是否记录成功（超过每日上限则拒绝）。
    @discardableResult
    static func registerAlert(limit: Int) -> Bool {
        lock.withLock {
            let start = Calendar.current.startOfDay(for: Date())
            var log = alertLog().filter { $0 >= start }
            guard log.count < max(1, limit) else { return false }
            log.append(Date())
            if let data = try? JSONEncoder().encode(log) {
                defaults.set(data, forKey: Key.alertLog)
            }
            return true
        }
    }

    /// 最近一次压力预警的时间（用于展示与冷却判断）。
    static var lastAlertDate: Date? {
        alertLog().max()
    }

    private static let lock = NSLock()

    private static func alertLog() -> [Date] {
        guard let data = defaults.data(forKey: Key.alertLog),
              let list = try? JSONDecoder().decode([Date].self, from: data) else { return [] }
        return list
    }

    // MARK: - 震动提醒节流（Watch）

    /// 每天最多提醒一次，避免频繁打扰。返回是否允许本次提醒。
    static func shouldTriggerHapticToday() -> Bool {
        let today = Calendar.current.startOfDay(for: Date())
        if let last = defaults.object(forKey: Key.lastHapticDay) as? Date,
           Calendar.current.isDate(last, inSameDayAs: today) {
            return false
        }
        defaults.set(today, forKey: Key.lastHapticDay)
        return true
    }
}
