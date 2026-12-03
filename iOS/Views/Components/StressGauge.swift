import SwiftUI

/// 环形压力仪表盘 —— 显示 0-100 的压力分数。
struct StressGauge: View {
    let score: Double
    let level: StressLevel
    var size: CGFloat = 120

    var body: some View {
        ZStack {
            Circle()
                .stroke(level.color.opacity(0.18), lineWidth: 10)

            Circle()
                .trim(from: 0, to: min(max(score / 100, 0), 1))
                .stroke(
                    level.color,
                    style: StrokeStyle(lineWidth: 10, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(.spring(response: 0.8, dampingFraction: 0.8), value: score)

            VStack(spacing: 0) {
                Text("\(Int(score))")
                    .font(.system(size: size * 0.30, weight: .bold, design: .rounded))
                    .foregroundColor(level.color)
                Text("压力分")
                    .font(.system(size: size * 0.11))
                    .foregroundColor(.secondary)
            }
        }
        .frame(width: size, height: size)
    }
}
