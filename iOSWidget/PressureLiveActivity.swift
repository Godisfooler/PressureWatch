import WidgetKit
import SwiftUI
import ActivityKit

/// Live Activity —— 锁屏 / 灵动岛实时压力。
///
/// 对标 StressWatch 的「锁屏实时压力」：不用解锁，抬眼看一眼就知道
/// 身体现在处在什么状态，以及接下来一小时是往上还是往下走。
@available(iOS 16.2, *)
struct PressureLiveActivityWidget: Widget {

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PressureActivityAttributes.self) { context in
            PressureLockScreenView(state: context.state)
                .activityBackgroundTint(Color.black.opacity(0.42))
                .activitySystemActionForegroundColor(.white)

        } dynamicIsland: { context in
            let state = context.state
            let level = state.level

            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(level.color)
                            .frame(width: 9, height: 9)
                        Text(level.title)
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(level.color)
                    }
                }

                DynamicIslandExpandedRegion(.trailing) {
                    Text("\(Int(state.score.rounded()))")
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .foregroundColor(level.color)
                }

                DynamicIslandExpandedRegion(.center) {
                    Text("当前压力")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }

                DynamicIslandExpandedRegion(.bottom) {
                    HStack(spacing: 16) {
                        Label("\(Int(state.hrv.rounded())) ms", systemImage: "waveform.path.ecg")
                        Label("\(Int(state.restingHR.rounded())) bpm", systemImage: "heart.fill")
                        if state.forecastScore > 0 {
                            Label("1h 后 \(Int(state.forecastScore.rounded()))", systemImage: "arrow.up.right")
                        }
                        Spacer(minLength: 0)
                    }
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .padding(.top, 2)
                }

            } compactLeading: {
                Circle()
                    .fill(level.color)
                    .frame(width: 10, height: 10)

            } compactTrailing: {
                Text("\(Int(state.score.rounded()))")
                    .font(.caption2.weight(.bold))
                    .foregroundColor(level.color)

            } minimal: {
                Text("\(Int(state.score.rounded()))")
                    .font(.caption2.weight(.bold))
                    .foregroundColor(level.color)
            }
            .keylineTint(level.color)
        }
    }
}

/// 锁屏卡片。
@available(iOS 16.2, *)
struct PressureLockScreenView: View {
    let state: PressureActivityAttributes.ContentState

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .stroke(state.level.color.opacity(0.25), lineWidth: 6)
                    .frame(width: 54, height: 54)
                Circle()
                    .trim(from: 0, to: min(1, state.score / 100))
                    .stroke(state.level.color, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 54, height: 54)
                Text("\(Int(state.score.rounded()))")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(state.level.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.white)
                Text(state.level.message)
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.72))
                    .lineLimit(1)
                HStack(spacing: 12) {
                    Label("\(Int(state.hrv.rounded())) ms", systemImage: "waveform.path.ecg")
                    Label("\(Int(state.restingHR.rounded())) bpm", systemImage: "heart.fill")
                }
                .font(.caption2)
                .foregroundColor(.white.opacity(0.72))
            }

            Spacer(minLength: 0)

            VStack(alignment: .trailing, spacing: 3) {
                if state.forecastScore > 0 {
                    Text("1 小时后")
                        .font(.system(size: 9))
                        .foregroundColor(.white.opacity(0.6))
                    Text("\(Int(state.forecastScore.rounded()))")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundColor(StressLevel.from(score: state.forecastScore).color)
                }
                Text(state.updatedAt, style: .time)
                    .font(.system(size: 9))
                    .foregroundColor(.white.opacity(0.5))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}
