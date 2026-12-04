import WidgetKit
import SwiftUI

/// 压力表盘小组件入口。支持圆形 / 矩形 / 角标三种表盘复杂功能。
@main
struct PressureWatchWidget: Widget {
    let kind: String = "PressureWatchWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PressureTimelineProvider()) { entry in
            PressureWidgetView(entry: entry)
        }
        .configurationDisplayName("压力监测")
        .description("抬腕即看当前压力状态")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryCorner])
    }
}

/// 时间线条目。
struct PressureEntry: TimelineEntry {
    let date: Date
    let result: StressResult
}

/// 时间线 Provider —— 每 30 分钟刷新一次。
struct PressureTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> PressureEntry {
        PressureEntry(date: Date(), result: sampleResult())
    }

    func getSnapshot(in context: Context, completion: @escaping (PressureEntry) -> Void) {
        completion(PressureEntry(date: Date(), result: sampleResult()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PressureEntry>) -> Void) {
        let now = Date()
        var entries: [PressureEntry] = []
        // 优先读主 App 写入的共享快照（真实数据），无快照时降级模拟
        let result: StressResult
        if let s = SharedDataStore.loadSnapshot() {
            result = StressResult(score: s.score, level: s.level, hrv: s.hrv,
                                  restingHR: s.restingHR, hrvZ: s.hrvZ, hrZ: s.hrZ)
        } else {
            result = sampleResult()
        }
        // 每 30 分钟一个条目，30 分钟后重新加载快照
        for hourOffset in 0..<48 {
            let date = Calendar.current.date(byAdding: .minute, value: hourOffset * 30, to: now) ?? now
            entries.append(PressureEntry(date: date, result: result))
        }
        let reload = Calendar.current.date(byAdding: .minute, value: 30, to: now) ?? now
        completion(Timeline(entries: entries, policy: .after(reload)))
    }

    private func sampleResult() -> StressResult {
        let samples = MockDataProvider.generateSamples(days: 2)
        let baseline = StressBaseline.from(samples: samples)
        guard let s = samples.last else {
            return StressEngine.evaluate(hrv: baseline.hrvMean, restingHR: baseline.hrMean, baseline: baseline)
        }
        return StressEngine.evaluate(hrv: s.hrv, restingHR: s.restingHR, baseline: baseline)
    }
}
