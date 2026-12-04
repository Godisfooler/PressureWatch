import Foundation
import SwiftUI
import WatchKit

/// Watch 端视图模型 —— 读取共享压力快照，驱动过载震动提醒（每天最多一次）。
@MainActor
final class WatchViewModel: ObservableObject {
    @Published var current: StressResult?
    @Published var samples: [StressSample] = []
    @Published var usingRealData = false

    private let haptic = WKInterfaceDevice.current()

    /// 加载由 WatchContentView 的 .task 驱动，避免 init 与视图重复调用。

    /// 加载：优先共享快照 → HealthKit 直读 → 演示数据。
    func load() async {
        if let snapshot = SharedDataStore.loadSnapshot() {
            current = StressResult(score: snapshot.score, level: snapshot.level,
                                   hrv: snapshot.hrv, restingHR: snapshot.restingHR,
                                   hrvZ: snapshot.hrvZ, hrZ: snapshot.hrZ)
            usingRealData = snapshot.usingRealData
        } else if let result = await HealthKitStore.shared.readCurrentStressResult(days: 120) {
            current = result
            usingRealData = true
        } else {
            samples = MockDataProvider.generateSamples(days: 7)
            if let last = samples.last {
                let baseline = StressBaseline.from(samples: samples)
                current = StressEngine.evaluate(hrv: last.hrv, restingHR: last.restingHR, baseline: baseline)
            }
            usingRealData = false
        }

        // 过载提醒：仅真实数据 + 用户开启 + 每天最多一次
        if current?.level == .overload && usingRealData {
            let profile = SharedDataStore.loadProfile()
            if profile.remindersEnabled && profile.hapticEnabled && SharedDataStore.shouldTriggerHapticToday() {
                triggerOverloadHaptic()
            }
        }
    }

    func refresh() async {
        await load()
    }

    private func triggerOverloadHaptic() {
        haptic.play(.notification)
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 400_000_000)
            haptic.play(.notification)
        }
    }
}
