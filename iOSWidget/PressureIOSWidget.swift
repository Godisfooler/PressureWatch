import WidgetKit
import SwiftUI

/// iOS 桌面小组件 —— 对标 StressWatch 的手机桌面小组件。
/// 显示压力分数 + 泡泡 + HRV，支持小/中/大三种尺寸。
struct PressureIOSWidget: Widget {
    let kind: String = "PressureIOSWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: IOSPressureTimelineProvider()) { entry in
            IOSPressureWidgetView(entry: entry)
        }
        .configurationDisplayName("压力泡泡")
        .description("桌面与锁屏即看当前压力状态与 HRV")
        .supportedFamilies([
            .systemSmall, .systemMedium, .systemLarge,
            .accessoryCircular, .accessoryRectangular, .accessoryInline
        ])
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
        // 与主 App 共享同一份压力快照（真实数据）；无快照时降级模拟。
        let result: StressResult
        if let snapshot = SharedDataStore.loadSnapshot() {
            result = StressResult(score: snapshot.score, level: snapshot.level,
                                  hrv: snapshot.hrv, restingHR: snapshot.restingHR,
                                  hrvZ: snapshot.hrvZ, hrZ: snapshot.hrZ)
        } else {
            result = sample()
        }
        var entries: [IOSPressureEntry] = []
        for i in 0..<24 {
            let date = Calendar.current.date(byAdding: .hour, value: i, to: now) ?? now
            entries.append(IOSPressureEntry(date: date, result: result))
        }
        // 每 30 分钟刷新一次，让主 App 有机会写入更新的快照
        let policy: TimelineReloadPolicy = .after(Calendar.current.date(byAdding: .minute, value: 30, to: now) ?? now)
        completion(Timeline(entries: entries, policy: policy))
    }

    private func sample() -> StressResult {
        let samples = MockDataProvider.generateSamples(days: 2)
        let baseline = StressBaseline.from(samples: samples)
        guard let s = samples.last else {
            return StressEngine.evaluate(hrv: baseline.hrvMean, restingHR: baseline.hrMean, baseline: baseline)
        }
        return StressEngine.evaluate(hrv: s.hrv, restingHR: s.restingHR, baseline: baseline)
    }
}

struct IOSPressureWidgetView: View {
    var entry: IOSPressureEntry
    @Environment(\.widgetFamily) var family

    var body: some View {
        switch family {
        case .systemSmall:
            smallView.containerBackground(for: .widget) { Color(.systemBackground) }
        case .systemMedium:
            mediumView.containerBackground(for: .widget) { Color(.systemBackground) }
        case .systemLarge:
            largeView.containerBackground(for: .widget) { Color(.systemBackground) }
        case .accessoryCircular:
            accessoryCircular
        case .accessoryRectangular:
            accessoryRectangular
        case .accessoryInline:
            Text("压力 \(Int(entry.result.score)) · \(entry.result.level.title)")
        default:
            mediumView.containerBackground(for: .widget) { Color(.systemBackground) }
        }
    }

    /// 锁屏圆形小部件 —— 一眼看到压力分。
    private var accessoryCircular: some View {
        Gauge(value: min(max(entry.result.score, 0), 100), in: 0...100) {
            Text("压")
        } currentValueLabel: {
            Text("\(Int(entry.result.score))")
                .font(.system(size: 15, weight: .bold, design: .rounded))
        }
        .gaugeStyle(.accessoryCircular)
        .tint(entry.result.level.color)
    }

    /// 锁屏条形小部件 —— 分数 + 等级 + HRV。
    private var accessoryRectangular: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: "waveform.path.ecg")
                    .font(.caption2)
                Text("压力 \(Int(entry.result.score))")
                    .font(.headline)
            }
            Text(entry.result.level.title)
                .font(.caption2)
            Text("HRV \(Int(entry.result.hrv)) ms · 心率 \(Int(entry.result.restingHR))")
                .font(.caption2)
                .opacity(0.75)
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
