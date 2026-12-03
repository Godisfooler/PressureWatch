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
        let samples = MockDataProvider.generateSamples(days: 2)
        let baseline = StressBaseline.from(samples: samples)

        // 生成未来 24 小时、每 30 分钟一个条目（用最新读数模拟，接 HealthKit 后可换成真实预测）
        for hourOffset in 0..<48 {
            let date = Calendar.current.date(byAdding: .minute, value: hourOffset * 30, to: now)!
            let s = samples.last!
            let result = StressEngine.evaluate(hrv: s.hrv, restingHR: s.restingHR, baseline: baseline)
            entries.append(PressureEntry(date: date, result: result))
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    private func sampleResult() -> StressResult {
        let samples = MockDataProvider.generateSamples(days: 2)
        let baseline = StressBaseline.from(samples: samples)
        let s = samples.last!
        return StressEngine.evaluate(hrv: s.hrv, restingHR: s.restingHR, baseline: baseline)
    }
}
