import SwiftUI

/// AI 健康教练 —— 对标 StressWatch 的 AI 助手：把数据翻译成能执行的建议。
struct AIInsightsView: View {
    @ObservedObject var vm: StressViewModel
    @State private var selectedCategory = "全部"
    @State private var addedToCalendar: Set<UUID> = []

    private var categories: [String] {
        ["全部"] + Array(Set(vm.insights.map { $0.category })).sorted()
    }

    private var filtered: [HealthInsight] {
        selectedCategory == "全部" ? vm.insights : vm.insights.filter { $0.category == selectedCategory }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // 头部
                    VStack(spacing: 8) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 40))
                            .foregroundStyle(LinearGradient(colors: [.purple, .blue], startPoint: .topLeading, endPoint: .bottomTrailing))
                        Text("AI 健康教练")
                            .font(.title2.weight(.bold))
                        Text("读懂你的数据，给出能执行的建议")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                    .padding(.top, 8)

                    // 分类筛选
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(categories, id: \.self) { cat in
                                Button(cat) {
                                    selectedCategory = cat
                                }
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(selectedCategory == cat ? Color.accentColor : Color(.secondarySystemBackground))
                                .foregroundColor(selectedCategory == cat ? .white : .primary)
                                .cornerRadius(20)
                            }
                        }
                    }

                    // 洞察卡片：全部开放
                    ForEach(filtered) { insight in
                        insightCard(insight)
                    }

                    if filtered.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "sparkles")
                                .font(.title2)
                                .foregroundColor(.secondary)
                            Text("这个分类暂时没有新建议")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 30)
                    }

                    // 免责声明
                    Text("AI 建议仅供参考，不构成医疗诊断。如身体不适请及时就医。")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.top, 8)
                }
                .padding()
            }
            .navigationTitle("AI 教练")
            .task {
                if vm.insights.isEmpty { await vm.load() }
            }
            .refreshable {
                vm.refreshInsights()
            }
        }
    }

    private func insightCard(_ insight: HealthInsight) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: insight.icon)
                    .font(.title3)
                    .foregroundColor(.accentColor)
                    .frame(width: 34, height: 34)
                    .background(Color.accentColor.opacity(0.12))
                    .cornerRadius(10)
                VStack(alignment: .leading, spacing: 2) {
                    Text(insight.category)
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(.accentColor)
                    Text(insight.title)
                        .font(.headline)
                }
                Spacer()
            }

            Text(insight.detail)
                .font(.subheadline)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Divider()

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "lightbulb.fill")
                    .foregroundColor(.orange)
                    .font(.caption)
                Text(insight.action)
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Spacer()
                Button {
                    addedToCalendar.insert(insight.id)
                } label: {
                    Label(addedToCalendar.contains(insight.id) ? "已加入日程" : "加入日程",
                          systemImage: addedToCalendar.contains(insight.id) ? "checkmark.circle.fill" : "calendar.badge.plus")
                        .font(.caption)
                }
                .disabled(addedToCalendar.contains(insight.id))
                .buttonStyle(.bordered)
            }
        }
        .padding(16)
        .background(Color(.secondarySystemBackground))
        .cornerRadius(16)
    }
}
