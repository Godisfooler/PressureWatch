import Foundation
#if os(iOS)
import ActivityKit
#endif

/// Live Activity 控制器 —— 在锁屏和灵动岛常驻显示当前压力。
///
/// 关闭开关、数据源切换或 App 主动结束时都会正确收尾，
/// 避免后台留下一个永远不刷新的「幽灵活动」。
@available(iOS 16.2, *)
@MainActor
final class StressLiveActivity {

    static let shared = StressLiveActivity()

    private var activity: Activity<PressureActivityAttributes>?
    private var lastUpdate = Date.distantPast
    /// 请求失败后（例如侧载 IPA 没有 widget extension），本次运行不再重试。
    private var didFail = false

    /// 系统是否允许 Live Activity（用户在设置里可关闭）。
    var isSupported: Bool {
        ActivityAuthorizationInfo().areActivitiesEnabled
    }

    /// 按当前压力结果同步活动状态。`enabled == false` 时直接结束。
    func sync(result: StressResult, forecast: Double?, enabled: Bool) {
        guard enabled, isSupported, !didFail else {
            if !enabled { end() }
            return
        }

        let state = PressureActivityAttributes.ContentState(
            score: result.score,
            levelValue: result.level.rawValue,
            hrv: result.hrv,
            restingHR: result.restingHR,
            forecastScore: forecast ?? 0,
            updatedAt: Date()
        )

        if let activity {
            // 一分钟内不重复推送，避免无意义刷新
            guard Date().timeIntervalSince(lastUpdate) > 60 else { return }
            lastUpdate = Date()
            Task {
                await activity.update(
                    ActivityContent(state: state, staleDate: Date().addingTimeInterval(900))
                )
            }
            return
        }

        // 已有遗留活动（例如上次异常退出）时不再重复创建
        guard Activity<PressureActivityAttributes>.activities.isEmpty else {
            activity = Activity<PressureActivityAttributes>.activities.first
            return
        }

        do {
            activity = try Activity.request(
                attributes: PressureActivityAttributes(startedAt: Date()),
                content: ActivityContent(state: state, staleDate: Date().addingTimeInterval(900)),
                pushType: nil
            )
            lastUpdate = Date()
        } catch {
            // 没有 widget extension（例如侧载 IPA）时会走到这里，之后不再重试
            didFail = true
            activity = nil
        }
    }

    /// 结束活动（用户关掉开关 / 没有数据时）。
    func end() {
        guard let activity else { return }
        self.activity = nil
        Task {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    /// 当前是否有活动在跑。
    var isRunning: Bool { activity != nil }
}
