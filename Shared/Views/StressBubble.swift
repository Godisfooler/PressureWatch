import SwiftUI

/// 压力泡泡 —— 产品的情感化形象。颜色随压力等级变化，带轻微呼吸动画。
struct StressBubble: View {
    let level: StressLevel
    var size: CGFloat = 180
    @State private var isAnimating = false

    var body: some View {
        ZStack {
            // 外圈光晕
            Circle()
                .fill(level.softColor)
                .frame(width: size * 1.35, height: size * 1.35)
                .blur(radius: 18)

            // 主体泡泡
            Circle()
                .fill(
                    LinearGradient(
                        colors: [level.color.opacity(0.95), level.color.opacity(0.55)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: size, height: size)
                .overlay(
                    Circle()
                        .stroke(level.color.opacity(0.8), lineWidth: 1)
                )
                .overlay(
                    // 高光
                    Ellipse()
                        .fill(Color.white.opacity(0.35))
                        .frame(width: size * 0.38, height: size * 0.18)
                        .rotationEffect(.degrees(-25))
                        .offset(x: -size * 0.18, y: -size * 0.26)
                )
                .shadow(color: level.color.opacity(0.5), radius: 24, y: 8)
                .scaleEffect(isAnimating ? 1.04 : 1.0)

            // 表情
            VStack(spacing: 6) {
                Text(face)
                    .font(.system(size: size * 0.28))
                Text(level.title)
                    .font(.system(size: size * 0.10, weight: .semibold))
                    .foregroundColor(.white)
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) {
                isAnimating = true
            }
        }
        .accessibilityLabel("压力状态：\(level.title)")
    }

    private var face: String {
        switch level {
        case .excellent: return "😌"
        case .normal:    return "🙂"
        case .attention: return "😥"
        case .overload:  return "😣"
        }
    }
}
