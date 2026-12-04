import SwiftUI
import UniformTypeIdentifiers

/// 导入健康数据 —— 绕开 HealthKit 授权的真实数据通道。
///
/// 免费 Apple ID 侧载的 App 无法获得 HealthKit capability，系统授权面板不会出现，
/// 但「健康」App 的导出文件是你自己的数据，跟 entitlement 无关，所以这条路一定通。
struct ImportHealthView: View {
    @ObservedObject var vm: StressViewModel
    @Environment(\.colorScheme) private var scheme
    @Environment(\.presentationMode) private var presentation

    @State private var showPicker = false
    @State private var message: String?
    @State private var isWorking = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    stepRow("1", "打开「健康」App，点右上角头像")
                    stepRow("2", "滑到最底部，点「导出所有健康数据」")
                    stepRow("3", "存到「文件」，点一下压缩包解压，得到导出.xml")
                    stepRow("4", "回到这里，选那个 xml 文件")
                } header: {
                    Text("从健康 App 导入")
                } footer: {
                    Text("导出文件含全部历史记录，可能上百 MB，解析要十几秒。只提取心率变异性与静息心率，其余数据不读取、不上传。")
                }

                Section {
                    Button {
                        showPicker = true
                    } label: {
                        HStack {
                            Label("选择导出.xml", systemImage: "doc.badge.plus")
                            if isWorking {
                                Spacer()
                                ProgressView()
                            }
                        }
                    }
                    .disabled(isWorking)

                    if vm.diagImportedCount > 0 {
                        Button(role: .destructive) {
                            Task {
                                await vm.clearImportedData()
                                message = "已清空导入的数据，界面回到演示数据"
                            }
                        } label: {
                            Label("清空已导入的 \(vm.diagImportedCount) 条读数", systemImage: "trash")
                        }
                    }
                } header: {
                    Text("导入")
                }

                Section {
                    Text("pressurewatch://ingest?hrv=48&rhr=68&t=1700000000")
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                    Text("快捷指令里用「获取健康样本」读 HRV 和静息心率，再用「打开 URL」打开上面这个链接，就能每天自动写入一条。t 是 Unix 时间戳，可以省略。")
                        .font(.caption)
                        .foregroundColor(.secondary)
                } header: {
                    Text("快捷指令自动导入")
                }

                if let message = message {
                    Section {
                        Text(message)
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .navigationTitle("导入健康数据")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("完成") { presentation.wrappedValue.dismiss() }
                }
            }
            .fileImporter(isPresented: $showPicker,
                          allowedContentTypes: [.xml, .zip],
                          allowsMultipleSelection: false) { result in
                handlePick(result)
            }
        }
    }

    private func stepRow(_ index: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(index)
                .font(.caption.weight(.bold))
                .foregroundColor(AppTheme.accent)
                .frame(width: 18, height: 18)
                .background(Circle().fill(AppTheme.accent.opacity(0.16)))
            Text(text)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func handlePick(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            if url.pathExtension.lowercased() == "zip" {
                message = "这是压缩包。先在「文件」App 里点它解压，再回来选解压出来的 导出.xml。"
                return
            }
            isWorking = true
            message = nil
            Task {
                let text = await vm.importHealthExport(url: url)
                message = text
                isWorking = false
            }
        case .failure(let error):
            message = "选择文件失败：\(error.localizedDescription)"
        }
    }
}
