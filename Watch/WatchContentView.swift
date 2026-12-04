import SwiftUI

/// Watch 主界面 —— 大号压力泡泡 + 分数 + HRV/心率 + 刷新按钮。
struct WatchContentView: View {
    @EnvironmentObject var vm: WatchViewModel

    var body: some View {
        VStack(spacing: 10) {
            if let result = vm.current {
                StressBubble(level: result.level, size: 92)

                Text("\(Int(result.score))")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .foregroundColor(result.level.color)

                HStack(spacing: 10) {
                    VStack(spacing: 2) {
                        Text("HRV").font(.caption2).foregroundColor(.secondary)
                        Text("\(Int(result.hrv))").font(.system(size: 14, weight: .semibold))
                    }
                    Divider().frame(height: 20)
                    VStack(spacing: 2) {
                        Text("心率").font(.caption2).foregroundColor(.secondary)
                        Text("\(Int(result.restingHR))").font(.system(size: 14, weight: .semibold))
                    }
                }

                Button {
                    Task { await vm.refresh() }
                } label: {
                    Label("刷新", systemImage: "arrow.triangle.2.circlepath")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .tint(result.level.color)
            } else {
                ProgressView()
            }
        }
        .padding(.vertical, 8)
        .task { await vm.load() }
    }
}
