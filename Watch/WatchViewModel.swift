import Foundation
import SwiftUI
import WatchKit

/// Watch 端视图模型 —— 计算当前压力并驱动过载震动提醒。
@MainActor
final class WatchViewModel: ObservableObject {
    @Published var current: StressResult?
    @Published var samples: [StressSample] = []

    private let haptic = WKInterfaceDevice.current()

    init() {
        load()
    }

    func load() {
        samples = MockDataProvider.generateSamples(days: 7)
        if let last = samples.last {
            let baseline = StressBaseline.from(samples: samples)
            current = StressEngine.evaluate(hrv: last.hrv, restingHR: last.restingHR, baseline: baseline)
            // 模拟「过载提醒」：若当前为压力过载，触发一次震动
            if current?.level == .overload {
                triggerOverloadHaptic()
            }
        }
    }

    /// 刷新：模拟一次新的读数。
    func refresh() {
        load()
    }

    private func triggerOverloadHaptic() {
        haptic.play(.notification)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            self.haptic.play(.notification)
        }
    }
}
