#if os(iOS)
import Foundation
import ActivityKit

/// Live Activity 的数据契约 —— 锁屏 / 灵动岛上的实时压力。
///
/// 只在 iOS 上编译（watchOS 不支持 ActivityKit），所以用 `#if os(iOS)` 包住，
/// 保证 Shared 目录被 Watch target 编译时不会报错。
@available(iOS 16.2, *)
struct PressureActivityAttributes: ActivityAttributes {

    struct ContentState: Codable, Hashable {
        /// 当前压力分 0-100。
        var score: Double
        /// StressLevel 的 rawValue（Int）。
        var levelValue: Int
        /// 当前 HRV（ms）。
        var hrv: Double
        /// 当前静息心率（bpm）。
        var restingHR: Double
        /// 未来 1 小时的预测分（可选，0 表示无预测）。
        var forecastScore: Double
        /// 数据更新时间。
        var updatedAt: Date

        var level: StressLevel { StressLevel(rawValue: levelValue) ?? .normal }
    }

    /// 会话开始时间。
    var startedAt: Date
}
#endif
