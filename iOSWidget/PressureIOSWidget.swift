import WidgetKit
import SwiftUI

/// iOS 桌面小组件 —— 对标 StressWatch 的手机桌面小组件。
/// 显示压力分数 + 泡泡 + HRV，支持小/中/大三种尺寸。
@main
struct PressureIOSWidget: Widget {
    let kind: String = "PressureIOSWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: IOSPressureTimelineProvider()) { entry in
            IOSPressureWidgetView(entry: entry)
        }
        .configurationDisplayName("压力泡泡")
        .description("桌面即看当前压力状态与 HRV")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct IOSPressureEntry: TimelineEntry {
    let date: Date
    let result: StressResult
}

struct IOSPressureTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> IOSPressureEntry {
        IOSPressureEntry(date: Date(), result: sample())
    }

    func getSnapshot(in context: Context, completion: @escaping (IOSPressureEntry) -> Void) {
        completion(IOSPressureEntry(date: Date(), result: sample()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<IOSPressureEntry>) -> Void) {
        let now = Date()
        let result = sample()
        var entries: [IOSPressureEntry] = []
        for i in 0..<24 {
            let date = Calendar.current.date(byAdding: .hour, value: i, to: now)!
            entries.append(IOSPressureEntry(date: date, result: result))
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    private func sample() -> StressResult {
        let samples = MockDataProvider.generateSamples(days: 2)
        let baseline = StressBaseline.from(samples: samples)
        let s = samples.last!
        return StressEngine.evaluate(hrv: s.hrv, restingHR: s.restingHR, baseline: baseline)
    }
}

struct IOSPressureWidgetView: View {
    var entry: IOSPressureEntry
    @Environment(\.widgetFamily) var family

    var body: some View {
        switch family {
        case .systemSmall: smallView
        case .systemMedium: mediumView
        default: largeView
        }
    }

    private var smallView: some View {
        VStack(spacing: 8) {
            HStack {
                Text("压力").font(.caption).foregroundColor(.secondary)
                Spacer()
            }
            Spacer()
            StressBubble(level: entry.result.level, size: 56)
            Text("\(Int(entry.result.score))")
                .font(.title2.weight(.bold))
                .foregroundColor(entry.result.level.color)
            Text(entry.result.level.title)
                .font(.caption2)
                .foregroundColor(.secondary)
            Spacer()
        }
        .padding()
    }

    private var mediumView: some View {
        HStack(spacing: 16) {
            StressBubble(level: entry.result.level, size: 90)
            VStack(alignment: .leading, spacing: 6) {
                Text("当前压力").font(.caption).foregroundColor(.secondary)
                Text("\(Int(entry.result.score))")
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .foregroundColor(entry.result.level.color)
                Text(entry.result.level.title).font(.subheadline)
                Spacer()
                HStack(spacing: 14) {
                    Label("\(Int(entry.result.hrv)) ms", systemImage: "waveform.path.ecg")
                    Label("\(Int(entry.result.restingHR)) bpm", systemImage: "heart.fill")
                }
                .font(.caption2)
                .foregroundColor(.secondary)
            }
            Spacer()
        }
        .padding()
    }

    private var largeView: some View {
        VStack(spacing: 14) {
            HStack {
                VStack(alignment: .leading) {
                    Text("压力泡泡").font(.headline)
                    Text(entry.result.level.message).font(.caption).foregroundColor(.secondary)
                }
                Spacer()
            }
            Spacer()
            StressBubble(level: entry.result.level, size: 120)
            Spacer()
            HStack(spacing: 20) {
                VStack { Text("\(Int(entry.result.score))").font(.title.weight(.bold)); Text("压力分").font(.caption2).foregroundColor(.secondary) }
                VStack { Text("\(Int(entry.result.hrv))").font(.title.weight(.bold)); Text("HRV").font(.caption2).foregroundColor(.secondary) }
                VStack { Text("\(Int(entry.result.restingHR))").font(.title.weight(.bold)); Text("心率").font(.caption2).foregroundColor(.secondary) }
            }
        }
        .padding()
    }
}
