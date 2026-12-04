import SwiftUI

/// 引导式呼吸练习 —— 对标 StressWatch 的呼吸放松功能。
/// 4-7-8 / 箱式呼吸节奏，用缩放的泡泡引导吸气-屏息-呼气，完成后记为习惯并持久化。
struct BreathingView: View {
    @ObservedObject var vm: StressViewModel
    @Environment(\.colorScheme) private var scheme
    @Environment(\.presentationMode) private var presentation

    enum Pattern: String, CaseIterable, Identifiable {
        case box = "箱式呼吸"      // 吸4-屏4-呼4-屏4
        case relax = "4-7-8 放松"  // 吸4-屏7-呼8

        var id: String { rawValue }
        var phases: [Phase] {
            switch self {
            case .box:
                return [.inhale(4), .hold(4), .exhale(4), .hold(4)]
            case .relax:
                return [.inhale(4), .hold(7), .exhale(8)]
            }
        }
        var subtitle: String {
            switch self {
            case .box: return "吸气4秒 · 屏息4秒 · 呼气4秒 · 屏息4秒"
            case .relax: return "吸气4秒 · 屏息7秒 · 呼气8秒，快速放松"
            }
        }
    }

    enum Phase {
        case inhale(Int), hold(Int), exhale(Int)

        var label: String {
            switch self {
            case .inhale: return "吸气"
            case .hold:   return "屏息"
            case .exhale: return "呼气"
            }
        }
        var seconds: Int {
            switch self {
            case .inhale(let s), .hold(let s), .exhale(let s): return s
            }
        }
        var scale: CGFloat {
            switch self {
            case .inhale: return 1.0
            case .hold:   return 1.0
            case .exhale: return 0.55
            }
        }
        var color: Color {
            switch self {
            case .inhale: return Color(hex: 0x30D158)
            case .hold:   return Color(hex: 0x0A84FF)
            case .exhale: return Color(hex: 0x7D5FFF)
            }
        }
    }

    @State private var pattern: Pattern = .box
    @State private var running = false
    @State private var phaseIndex = 0
    @State private var remaining = 4
    @State private var cyclesDone = 0
    @State private var timer: Timer?

    private var totalSeconds: Int { pattern.phases.reduce(0) { $0 + $1.seconds } }
    private var currentPhase: Phase { pattern.phases[phaseIndex % pattern.phases.count] }

    var body: some View {
        NavigationView {
            VStack(spacing: 24) {
                Picker("模式", selection: $pattern) {
                    ForEach(Pattern.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .disabled(running)

                Text(pattern.subtitle)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)

                Spacer(minLength: 10)

                // 引导泡泡
                ZStack {
                    Circle()
                        .fill(currentPhase.color.opacity(0.12))
                        .frame(width: 260, height: 260)
                    Circle()
                        .fill(
                            LinearGradient(colors: [currentPhase.color.opacity(0.9), currentPhase.color.opacity(0.5)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing)
                        )
                        .frame(width: 170, height: 170)
                        .scaleEffect(running ? currentPhase.scale : 0.8)
                        .animation(.easeInOut(duration: running ? Double(currentPhase.seconds) : 0.3), value: phaseIndex)
                        .animation(.easeInOut(duration: 0.3), value: running)
                    VStack(spacing: 4) {
                        Text(running ? currentPhase.label : "准备好了吗")
                            .font(.title2.weight(.semibold))
                            .foregroundColor(.white)
                        if running {
                            Text("\(remaining)")
                                .font(.system(size: 40, weight: .bold, design: .rounded))
                                .foregroundColor(.white)
                        }
                    }
                }

                Text("已完成 \(cyclesDone) 轮")
                    .font(.subheadline)
                    .foregroundColor(.secondary)

                Spacer(minLength: 10)

                Button {
                    running ? stopSession() : startSession()
                } label: {
                    Label(running ? "结束" : "开始练习",
                          systemImage: running ? "stop.circle.fill" : "play.circle.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(currentPhase.color)
                .padding(.horizontal)
            }
            .padding(.top)
            .navigationTitle("呼吸练习")
            .navigationBarItems(trailing: Button("关闭") { stopSession(); presentation.wrappedValue.dismiss() })
            .onDisappear { stopSession() }
        }
    }

    private func startSession() {
        phaseIndex = 0
        remaining = currentPhase.seconds
        cyclesDone = 0
        running = true
        scheduleTick()
    }

    private func stopSession() {
        timer?.invalidate()
        timer = nil
        if running && cyclesDone > 0 {
            // 记录练习时长（分钟），至少 1 分钟
            let minutes = max(1.0, Double(cyclesDone * totalSeconds) / 60.0)
            vm.addHabit(.breathing, value: minutes)
        }
        running = false
    }

    private func scheduleTick() {
        timer?.invalidate()
        // BreathingView 是 struct，不能用 [weak self]；@State 是引用包装，
        // Timer 闭包捕获的 self 副本修改状态时会写回同一份存储，行为正确。
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            self.tick()
        }
    }

    private func tick() {
        guard running else { return }
        remaining -= 1
        if remaining <= 0 {
            phaseIndex += 1
            if phaseIndex >= pattern.phases.count {
                phaseIndex = 0
                cyclesDone += 1
            }
            remaining = currentPhase.seconds
        }
    }
}
