import Foundation
import UserNotifications
import UIKit

/// 压力预警中心 —— StressWatch 的「高压力提醒」。
///
/// 设计原则：
/// - 只在本机判断，不联网；
/// - 阈值、每日上限、免打扰时段都可由用户配置；
/// - 同一时段不重复轰炸，超出每日上限后当天自动静默；
/// - 顺带负责每天固定时间的「今日压力小结」。
@MainActor
final class StressAlertCenter {

    static let shared = StressAlertCenter()

    private let center = UNUserNotificationCenter.current()
    private var didPrepare = false

    private enum ID {
        static let dailyDigest = "stress.digest.daily"
        static let alertPrefix = "stress.alert"
    }

    // MARK: - 权限

    /// 首次启动时准备通知权限 + 注册每日小结。
    func prepare() async {
        guard !didPrepare else { return }
        didPrepare = true

        let settings = await center.notificationSettings()
        if settings.authorizationStatus == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
        }
        await refreshDailyDigest(enabled: SharedDataStore.loadProfile().remindersEnabled)
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    /// 用户手动开关时调用：重新请求权限并同步每日小结。
    func setRemindersEnabled(_ enabled: Bool) async -> Bool {
        if enabled {
            let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
            if !granted {
                let settings = await center.notificationSettings()
                if settings.authorizationStatus == .denied { return false }
            }
        }
        await refreshDailyDigest(enabled: enabled)
        return true
    }

    // MARK: - 高压力预警

    /// 每次拿到新的压力结果时调用，满足条件才真正弹通知。
    @discardableResult
    func evaluate(
        score: Double,
        level: StressLevel,
        hrv: Double,
        profile: UserProfile
    ) async -> Bool {
        guard profile.remindersEnabled else { return false }
        guard score >= Double(profile.alertThreshold) else { return false }
        guard !isQuietHour(profile) else { return false }
        guard SharedDataStore.registerAlert(limit: profile.alertDailyLimit) else { return false }

        let content = UNMutableNotificationContent()
        content.title = "压力已到 \(Int(score.rounded())) 分 · \(level.title)"
        content.body = profile.suggestBreathingOnHigh
            ? "HRV \(Int(hrv.rounded())) ms。花 1 分钟做一次深呼吸，或起身走两步，会比硬扛更划算。"
            : "HRV \(Int(hrv.rounded())) ms，注意给自己留一个恢复窗口。"
        content.sound = .default
        content.badge = 1

        let request = UNNotificationRequest(
            identifier: "\(ID.alertPrefix).\(Int(Date().timeIntervalSince1970))",
            content: content,
            trigger: nil   // 立即送达
        )
        do {
            try await center.add(request)
            return true
        } catch {
            return false
        }
    }

    /// 免打扰时段判断（支持跨午夜，例如 23 → 7）。
    func isQuietHour(_ profile: UserProfile, now: Date = Date()) -> Bool {
        let hour = Calendar.current.component(.hour, from: now)
        let start = profile.quietStartHour
        let end = profile.quietEndHour
        if start == end { return false }
        if start < end {
            return hour >= start && hour < end
        }
        // 跨午夜
        return hour >= start || hour < end
    }

    // MARK: - 每日小结

    /// 每晚固定时间提醒看今日压力曲线。
    func refreshDailyDigest(enabled: Bool, hour: Int = 21, minute: Int = 0) async {
        center.removePendingNotificationRequests(withIdentifiers: [ID.dailyDigest])
        guard enabled else { return }

        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }

        let content = UNMutableNotificationContent()
        content.title = "今天的压力小结"
        content.body = "看看今天的压力曲线，顺便记一笔今天的习惯。"
        content.sound = .default

        var components = DateComponents()
        components.hour = hour
        components.minute = minute
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        let request = UNNotificationRequest(identifier: ID.dailyDigest, content: content, trigger: trigger)
        try? await center.add(request)
    }

    /// 打开系统设置页，方便用户在被拒绝后手动开启。
    func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}
