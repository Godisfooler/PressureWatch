import WidgetKit
import SwiftUI

/// 表盘小组件的三种尺寸视图。
struct PressureWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: PressureEntry

    var body: some View {
        switch family {
        case .accessoryCircular:
            circularView
        case .accessoryRectangular:
            rectangularView
        case .accessoryCorner:
            cornerView
        default:
            circularView
        }
    }

    /// 圆形复杂功能：压力分数环 + 数字。
    private var circularView: some View {
        ZStack {
            AccessoryWidgetBackground()
            Gauge(value: entry.result.score, in: 0...100) {
                EmptyView()
            } currentValueLabel: {
                Text("\(Int(entry.result.score))")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundColor(entry.result.level.color)
            }
            .gaugeStyle(.accessoryCircular)
            .tint(entry.result.level.color)
        }
    }

    /// 矩形复杂功能：表情 + 等级 + 分数 + HRV。
    private var rectangularView: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Text(entry.result.level.emoji)
                Text(entry.result.level.title)
                    .font(.headline)
                    .foregroundColor(entry.result.level.color)
            }
            Text("压力分 \(Int(entry.result.score)) · HRV \(Int(entry.result.hrv))")
                .font(.caption2)
                .foregroundColor(.secondary)
        }
    }

    /// 角标复杂功能：小圆点 + 分数。
    private var cornerView: some View {
        ZStack {
            AccessoryWidgetBackground()
            Text("\(Int(entry.result.score))")
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundColor(entry.result.level.color)
                .widgetLabel {
                    Text(entry.result.level.title)
                }
        }
    }
}
