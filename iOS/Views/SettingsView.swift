import SwiftUI
import UIKit
import UserNotifications

/// 设置页 —— 个人资料、健康目标、压力预警、Live Activity、数据管理。
struct SettingsView: View {
    @ObservedObject var vm: StressViewModel
    @Environment(\.colorScheme) private var scheme
    @Environment(\.presentationMode) private var presentation
    @State private var showExport = false
    @State private var showReport = false
    @State private var showImport = false
    @State private var exportURL: URL?
    @State private var showToast: String?
    @State private var authText: String = "未知"

    var body: some View {
        NavigationStack {
            List {
                profileSection
                goalSection
                healthSection
                alertSection
                displaySection
                dataSection
                aboutSection
            }
            .navigationTitle("设置")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("完成") { presentation.wrappedValue.dismiss() }
                }
            }
            .sheet(isPresented: $showExport) {
                if let url = exportURL {
                    ShareSheet(items: [url])
                }
            }
            .sheet(isPresented: $showReport) {
                WeeklyReportView(vm: vm)
            }
            .sheet(isPresented: $showImport) {
                ImportHealthView(vm: vm)
            }
            .overlay(alignment: .bottom) {
                if let toast = showToast {
                    Text(toast)
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(.black.opacity(0.75))
                        .foregroundColor(.white)
                        .cornerRadius(20)
                        .padding(.bottom, 30)
                        .transition(.opacity)
                        .task {
                            try? await Task.sleep(nanoseconds: 2_000_000_000)
                            showToast = nil
                        }
                }
            }
            .animation(.easeInOut, value: showToast)
            .task {
                await refreshAuthText()
                await vm.refreshDiagnostics()
            }
        }
    }

    // MARK: - 个人资料

    private var profileSection: some View {
        Section("个人资料") {
            Stepper(value: Binding(
                get: { vm.profile.age },
                set: { v in vm.updateProfile { $0.age = v } }
            ), in: 10...100) {
                Label("实际年龄", systemImage: "person.fill")
                Spacer()
                Text("\(vm.profile.age) 岁").foregroundColor(.secondary)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label("身高", systemImage: "ruler")
                    Spacer()
                    Text("\(Int(vm.profile.heightCm)) cm").foregroundColor(.secondary)
                }
                Slider(value: Binding(
                    get: { vm.profile.heightCm },
                    set: { v in vm.updateProfile { $0.heightCm = v } }
                ), in: 120...220, step: 1)
            }
            .padding(.vertical, 4)

            Picker("生理性别", selection: Binding(
                get: { vm.profile.biologicalSex },
                set: { v in vm.updateProfile { $0.biologicalSex = v } }
            )) {
                Text("女").tag("女")
                Text("男").tag("男")
                Text("未设置").tag("未设置")
            }
        }
    }

    // MARK: - 每日目标

    private var goalSection: some View {
        Section("每日目标") {
            Stepper(value: Binding(
                get: { vm.profile.stepGoal },
                set: { v in vm.updateProfile { $0.stepGoal = v } }
            ), in: 1000...30000, step: 1000) {
                Label("步数", systemImage: "figure.walk")
                Spacer()
                Text("\(Int(vm.profile.stepGoal)) 步").foregroundColor(.secondary)
            }
            Stepper(value: Binding(
                get: { vm.profile.waterGoal },
                set: { v in vm.updateProfile { $0.waterGoal = v } }
            ), in: 1...20) {
                Label("喝水", systemImage: "drop.fill")
                Spacer()
                Text("\(Int(vm.profile.waterGoal)) 杯").foregroundColor(.secondary)
            }
            Stepper(value: Binding(
                get: { vm.profile.streakThreshold },
                set: { v in vm.updateProfile { $0.streakThreshold = v } }
            ), in: 35...75, step: 5) {
                Label("连续达标阈值", systemImage: "flame.fill")
                Spacer()
                Text("低于 \(vm.profile.streakThreshold) 分").foregroundColor(.secondary)
            }
        }
    }

    // MARK: - 健康数据

    private var healthSection: some View {
        Section {
            HStack {
                Label("数据来源", systemImage: "square.stack.3d.up")
                Spacer()
                Text(vm.dataSourceLabel)
                    .font(.subheadline)
                    .foregroundColor(vm.usingRealData ? .green : .orange)
            }

            HStack {
                Text("HRV")
                Spacer()
                Text("\(vm.diagHRVDays) 天").foregroundColor(.secondary)
            }
            HStack {
                Text("静息心率")
                Spacer()
                Text("\(vm.diagRHRDays) 天").foregroundColor(.secondary)
            }
            HStack {
                Text("心率样本")
                Spacer()
                Text("\(vm.diagHRCount) 条").foregroundColor(.secondary)
            }
            HStack {
                Text("已导入读数")
                Spacer()
                Text("\(vm.diagImportedCount) 条").foregroundColor(.secondary)
            }

            Button {
                Task { await vm.requestHealthAccess() }
            } label: {
                HStack {
                    Label("请求健康授权", systemImage: "key.fill")
                    if vm.isRequestingAuth {
                        Spacer()
                        ProgressView()
                    }
                }
            }
            .disabled(vm.isRequestingAuth)

            Button {
                showImport = true
            } label: {
                Label("导入健康数据（无需授权）", systemImage: "square.and.arrow.down")
            }

            Button {
                Task { await vm.load() }
            } label: {
                Label("立即刷新数据", systemImage: "arrow.triangle.2.circlepath")
            }

            if let message = vm.authMessage {
                Text(message)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } header: {
            Text("健康数据")
        } footer: {
            Text("免费 Apple ID 侧载的 App 拿不到 HealthKit 权限，系统不会弹出授权面板。这种情况下用「导入健康数据」：健康 App → 头像 → 导出所有健康数据，解压后在文件 App 里选 导出.xml，效果与直连一样。")
        }
    }

    // MARK: - 压力预警

    private var alertSection: some View {
        Section {
            Toggle(isOn: Binding(
                get: { vm.profile.remindersEnabled },
                set: { v in
                    vm.updateProfile { $0.remindersEnabled = v }
                    Task {
                        let ok = await StressAlertCenter.shared.setRemindersEnabled(v)
                        await refreshAuthText()
                        if v && !ok { showToast = "通知权限被关闭，请到系统设置中开启" }
                    }
                }
            )) {
                Label("压力预警", systemImage: "bell.badge.fill")
            }

            if vm.profile.remindersEnabled {
                Stepper(value: Binding(
                    get: { vm.profile.alertThreshold },
                    set: { v in vm.updateProfile { $0.alertThreshold = v } }
                ), in: 55...95, step: 5) {
                    Label("触发阈值", systemImage: "slider.horizontal.3")
                    Spacer()
                    Text("\(vm.profile.alertThreshold) 分").foregroundColor(.secondary)
                }

                Stepper(value: Binding(
                    get: { vm.profile.alertDailyLimit },
                    set: { v in vm.updateProfile { $0.alertDailyLimit = v } }
                ), in: 1...6) {
                    Label("每日上限", systemImage: "number.circle")
                    Spacer()
                    Text("\(vm.profile.alertDailyLimit) 次").foregroundColor(.secondary)
                }

                HStack {
                    Label("免打扰", systemImage: "moon.zzz.fill")
                    Spacer()
                    Picker("", selection: Binding(
                        get: { vm.profile.quietStartHour },
                        set: { v in vm.updateProfile { $0.quietStartHour = v } }
                    )) {
                        ForEach(0..<24, id: \.self) { h in Text(hourText(h)).tag(h) }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)

                    Text("—").foregroundColor(.secondary)

                    Picker("", selection: Binding(
                        get: { vm.profile.quietEndHour },
                        set: { v in vm.updateProfile { $0.quietEndHour = v } }
                    )) {
                        ForEach(0..<24, id: \.self) { h in Text(hourText(h)).tag(h) }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }

                Toggle(isOn: Binding(
                    get: { vm.profile.suggestBreathingOnHigh },
                    set: { v in vm.updateProfile { $0.suggestBreathingOnHigh = v } }
                )) {
                    Label("高压时建议呼吸练习", systemImage: "wind")
                }

                HStack {
                    Label("今日已提醒", systemImage: "checkmark.circle")
                    Spacer()
                    Text("\(SharedDataStore.alertCountToday()) / \(vm.profile.alertDailyLimit) 次")
                        .foregroundColor(.secondary)
                }

                Button {
                    StressAlertCenter.shared.openSystemSettings()
                } label: {
                    HStack {
                        Label("系统通知权限", systemImage: "gearshape")
                        Spacer()
                        Text(authText).foregroundColor(.secondary)
                    }
                }
            }
        } header: {
            Text("压力预警")
        } footer: {
            Text("压力达到阈值时会发一条本地通知，免打扰时段与每日上限内不会重复打扰。所有判断都在本机完成。")
        }
    }

    // MARK: - 显示

    private var displaySection: some View {
        Section {
            Toggle(isOn: Binding(
                get: { vm.profile.liveActivityEnabled },
                set: { v in
                    vm.updateProfile { $0.liveActivityEnabled = v }
                    if !v {
                        StressLiveActivity.shared.end()
                    } else if let result = vm.currentResult {
                        StressLiveActivity.shared.sync(result: result, forecast: vm.forecast.first?.score, enabled: true)
                    }
                }
            )) {
                Label("锁屏实时压力", systemImage: "rectangle.on.rectangle")
            }

            Toggle(isOn: Binding(
                get: { vm.profile.hapticEnabled },
                set: { v in vm.updateProfile { $0.hapticEnabled = v } }
            )) {
                Label("手表震动提醒", systemImage: "waveform")
            }
        } header: {
            Text("显示与提醒")
        } footer: {
            Text("开启后，压力会常驻锁屏与灵动岛，抬眼看一眼就知道身体状态。")
        }
    }

    // MARK: - 数据管理

    private var dataSection: some View {
        Section("数据管理") {
            Button {
                showReport = true
            } label: {
                Label("查看周报 / 月报", systemImage: "doc.text.magnifyingglass")
            }

            Button {
                if let url = DataExporter.exportCSV(vm: vm) {
                    exportURL = url
                    showExport = true
                } else {
                    showToast = "导出失败，请重试"
                }
            } label: {
                Label("导出健康数据 (CSV)", systemImage: "square.and.arrow.up")
            }

            Button(role: .destructive) {
                SharedDataStore.saveHabits([])
                vm.habits = []
                showToast = "已清除习惯记录"
            } label: {
                Label("清除习惯记录", systemImage: "trash")
            }
        }
    }

    // MARK: - 关于

    private var aboutSection: some View {
        Section {
            HStack {
                Text("版本")
                Spacer()
                Text("1.1").foregroundColor(.secondary)
            }
            Text("本 App 是健康参考工具，不构成医疗诊断。所有健康数据仅在本机处理，不上传服务器。")
                .font(.caption)
                .foregroundColor(.secondary)
        } header: {
            Text("关于")
        }
    }

    // MARK: - 工具

    private func hourText(_ h: Int) -> String {
        String(format: "%02d:00", h)
    }

    @MainActor
    private func refreshAuthText() async {
        let status = await StressAlertCenter.shared.authorizationStatus()
        switch status {
        case .authorized, .provisional, .ephemeral: authText = "已允许"
        case .denied: authText = "已拒绝"
        case .notDetermined: authText = "未询问"
        @unknown default: authText = "未知"
        }
    }
}

/// 系统分享面板（导出 CSV / 报告图片用）。
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
