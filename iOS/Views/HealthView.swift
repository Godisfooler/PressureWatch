import SwiftUI
import Charts

/// 健康页 —— 对标 StressWatch 的「全新健康页」：身体年龄、心脏健康、卡路里、体重趋势一屏汇聚。
struct HealthView: View {
    @ObservedObject var vm: StressViewModel
    @State private var showAgePicker = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    dataSourceBanner
                    bioAgeCard

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                        metricCard(title: "HRV", value: fmt(vm.healthDays.first?.hrv, digits: 0), unit: "ms",
                                   icon: "waveform.path.ecg", color: .purple, trend: hrvTrend)
                        metricCard(title: "静息心率", value: fmt(vm.healthDays.first?.restingHR, digits: 0), unit: "bpm",
                                   icon: "heart.fill", color: .red, trend: rhrTrend)
                        metricCard(title: "血氧", value: fmt(vm.healthDays.first?.bloodOxygen, digits: 1), unit: "%",
                                   icon: "lungs.fill", color: .blue, trend: nil)
                        metricCard(title: "今日步数", value: fmt(vm.healthDays.first?.steps, digits: 0), unit: "步",
                                   icon: "figure.walk", color: .orange, trend: nil)
                        metricCard(title: "活动能量", value: fmt(vm.healthDays.first?.calories, digits: 0), unit: "kcal",
                                   icon: "flame.fill", color: .pink, trend: nil)
                        metricCard(title: "平均睡眠", value: fmt(vm.healthDays.first?.sleepHours, digits: 1), unit: "小时",
                                   icon: "moon.fill", color: .indigo, trend: nil)
                        metricCard(title: "体重", value: fmt(vm.healthDays.first?.weight, digits: 1), unit: "kg",
                                   icon: "scalemass.fill", color: .green, trend: nil)
                        metricCard(title: "呼吸频率", value: fmt(vm.healthDays.first?.respiratoryRate, digits: 0), unit: "次/分",
                                   icon: "wind", color: .teal, trend: nil)
                    }

                    weightTrendCard
                    heartRateZoneCard

                    if #available(iOS 15.0, *), !vm.sleepSessions.isEmpty {
                        sleepAnalysisCard
                    }
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("健康")
            .sheet(isPresented: $showAgePicker) {
                agePickerSheet
            }
            .task {
                if vm.healthDays.isEmpty { await vm.load() }
            }
        }
    }

    // MARK: - 数据源横幅

    private var dataSourceBanner: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: vm.usingRealData ? "checkmark.shield.fill" : "info.circle.fill")
                    .foregroundColor(vm.usingRealData ? .green : .orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text(vm.usingRealData ? "正在使用真实健康数据" : "当前为演示数据")
                        .font(.subheadline.weight(.semibold))
                    Text(dataSourceSubtitle)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer()
                if !vm.usingRealData {
                    Button {
                        Task { await vm.requestHealthAccess() }
                    } label: {
                        if vm.isRequestingAuth {
                            ProgressView()
                        } else {
                            Text("授权")
                        }
                    }
                    .font(.caption.weight(.semibold))
                    .buttonStyle(.borderedProminent)
                    .disabled(vm.isRequestingAuth)
                }
            }
            if let message = vm.authMessage {
                Text(message)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .background(Color(.secondarySystemBackground))
        .cornerRadius(14)
    }

    private var dataSourceSubtitle: String {
        if vm.usingImportedData {
            return "数据来自健康 App 导出文件，本地解析，共 \(vm.diagImportedCount) 条读数"
        }
        if vm.usingRealData {
            return "数据来自你的 iPhone / Apple Watch，本地处理"
        }
        return "去「设置 → 健康数据」请求授权，或直接导入健康数据"
    }

    // MARK: - 身体年龄

    private var bioAgeCard: some View {
        let result = vm.bioAge()
        return VStack(spacing: 12) {
            HStack {
                Label("身体年龄", systemImage: "figure.stand")
                    .font(.headline)
                Spacer()
                Button("实际年龄 \(vm.profile.age)") { showAgePicker = true }
                    .font(.caption)
                    .buttonStyle(.bordered)
            }

            HStack(alignment: .bottom, spacing: 6) {
                Text("\(result.bioAge)")
                    .font(.system(size: 56, weight: .bold, design: .rounded))
                    .foregroundColor(result.delta <= 0 ? .green : .orange)
                Text("岁")
                    .font(.title2)
                    .foregroundColor(.secondary)
                    .padding(.bottom, 10)

                Spacer()

                VStack(alignment: .trailing, spacing: 4) {
                    Text(result.delta <= 0 ? "\(result.delta)" : "+\(result.delta)")
                        .font(.title.weight(.bold))
                        .foregroundColor(result.delta <= 0 ? .green : .orange)
                    Text("比实际年龄")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

            Text(result.verdict)
                .font(.subheadline)
                .frame(maxWidth: .infinity, alignment: .leading)
                .foregroundColor(.secondary)
        }
        .padding(18)
        .background(
            LinearGradient(colors: [Color.purple.opacity(0.18), Color.blue.opacity(0.10)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        )
        .cornerRadius(18)
    }

    private var agePickerSheet: some View {
        NavigationStack {
            VStack {
                Text("选择你的实际年龄")
                    .font(.headline)
                Picker("年龄", selection: Binding(
                    get: { vm.profile.age },
                    set: { newAge in vm.updateProfile { $0.age = newAge } }
                )) {
                    ForEach(18...80, id: \.self) { Text("\($0) 岁").tag($0) }
                }
                .pickerStyle(.wheel)
                Spacer()
            }
            .padding()
            .navigationTitle("实际年龄")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { showAgePicker = false }
                }
            }
        }
        .presentationDetents([.medium])
    }

    // MARK: - 指标卡片

    private func metricCard(title: String, value: String, unit: String, icon: String,
                            color: Color, trend: String?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon).foregroundColor(color)
                Text(title).font(.caption).foregroundColor(.secondary)
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value.isEmpty ? "—" : value)
                    .font(.title2.weight(.semibold))
                Text(unit).font(.caption).foregroundColor(.secondary)
            }
            if let t = trend {
                Text(t).font(.caption2).foregroundColor(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color(.secondarySystemBackground))
        .cornerRadius(14)
    }

    // MARK: - 体重趋势

    private var weightTrendCard: some View {
        let points = vm.healthDays.reversed().compactMap { d -> (Date, Double)? in
            guard let w = d.weight else { return nil }
            return (d.date, w)
        }
        return VStack(alignment: .leading, spacing: 10) {
            Label("体重趋势", systemImage: "chart.line.uptrend.xyaxis")
                .font(.headline)
            if points.isEmpty {
                Text("暂无体重数据（需在健康 App 中记录）").font(.caption).foregroundColor(.secondary)
                    .frame(height: 80)
            } else {
                Chart(points, id: \.0) { date, weight in
                    LineMark(x: .value("日期", date), y: .value("体重", weight))
                        .foregroundStyle(.green)
                    PointMark(x: .value("日期", date), y: .value("体重", weight))
                        .foregroundStyle(.green)
                        .symbolSize(20)
                }
                .frame(height: 130)
                .chartYAxis(.automatic)
            }
        }
        .padding(16)
        .background(Color(.secondarySystemBackground))
        .cornerRadius(16)
    }

    // MARK: - 心率区间

    private var heartRateZoneCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("心脏健康", systemImage: "heart.circle")
                .font(.headline)
            HStack(spacing: 8) {
                ForEach([
                    ("静息", "60 以下", Color.blue),
                    ("燃脂", "60-100", Color.green),
                    ("有氧", "100-140", Color.orange),
                    ("无氧", "140+", Color.red)
                ], id: \.0) { item in
                    VStack(spacing: 4) {
                        Circle().fill(item.2.opacity(0.25)).frame(width: 12, height: 12)
                        Text(item.0).font(.caption2)
                        Text(item.1).font(.caption2).foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            Text("在「健康」App 中开启心率区间训练后，可查看详细分布。")
                .font(.caption2).foregroundColor(.secondary)
        }
        .padding(16)
        .background(Color(.secondarySystemBackground))
        .cornerRadius(16)
    }

    // MARK: - 睡眠分析

    @available(iOS 15.0, *)
    private var sleepAnalysisCard: some View {
        let last = vm.sleepSessions.last
        return VStack(alignment: .leading, spacing: 10) {
            Label("睡眠分析", systemImage: "bed.double.fill")
                .font(.headline)
            if let s = last {
                HStack {
                    VStack(alignment: .leading) {
                        Text(String(format: "%.1f", s.hours)).font(.title.weight(.bold))
                        Text("小时").font(.caption).foregroundColor(.secondary)
                    }
                    Spacer()
                    VStack {
                        Text("\(Int(s.efficiency * 100))%").font(.title3.weight(.semibold))
                        Text("效率").font(.caption2).foregroundColor(.secondary)
                    }
                }
                // 睡眠阶段堆叠条
                GeometryReader { geo in
                    let total = max(1, s.deepMinutes + s.remMinutes + s.coreMinutes + s.awakeMinutes)
                    HStack(spacing: 2) {
                        Color.indigo.frame(width: geo.size.width * s.deepMinutes / total)
                        Color.purple.frame(width: geo.size.width * s.remMinutes / total)
                        Color.blue.frame(width: geo.size.width * s.coreMinutes / total)
                        Color.orange.frame(width: geo.size.width * s.awakeMinutes / total)
                    }
                    .cornerRadius(6)
                }
                .frame(height: 12)
                HStack {
                    LegendDot(color: .indigo, label: "深睡 \(Int(s.deepMinutes))分")
                    LegendDot(color: .purple, label: "REM \(Int(s.remMinutes))分")
                    LegendDot(color: .blue, label: "浅睡 \(Int(s.coreMinutes))分")
                }
                .font(.caption2)
            }
        }
        .padding(16)
        .background(Color(.secondarySystemBackground))
        .cornerRadius(16)
    }

    // MARK: - 工具

    private func fmt(_ v: Double?, digits: Int) -> String {
        guard let v, v > 0 else { return "" }
        return String(format: "%.\(digits)f", v)
    }

    private var hrvTrend: String? {
        let vals = vm.healthDays.prefix(14).compactMap { $0.hrv }.filter { $0 > 0 }
        guard vals.count >= 2, let last = vals.last, last > 0 else { return nil }
        let change = (vals[0] - last) / last * 100
        return String(format: "近14天 %+.0f%%", change)
    }

    private var rhrTrend: String? {
        let vals = vm.healthDays.prefix(14).compactMap { $0.restingHR }.filter { $0 > 0 }
        guard vals.count >= 2, let last = vals.last, last > 0 else { return nil }
        let change = (vals[0] - last) / last * 100
        return String(format: "近14天 %+.0f%%", change)
    }
}

private struct LegendDot: View {
    let color: Color
    let label: String
    var body: some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(label).foregroundColor(.secondary)
        }
    }
}
