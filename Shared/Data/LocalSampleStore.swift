import Foundation

/// 一条从「健康」App 导出文件、快捷指令或 URL Scheme 导入的读数。
///
/// 免费 Apple ID 侧载的 App 拿不到 HealthKit 授权（系统根本不会弹出授权面板，
/// 因为 App ID 上没有 HealthKit capability），所以必须有第二条通道：
/// 解析「健康」App 的导出 XML，或由快捷指令通过 pressurewatch://ingest 写进来。
/// 两条路都不经过 HealthKit，不需要任何 entitlement。
struct ImportedReading: Codable, Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var timestamp: Date
    var hrv: Double?        // HRV SDNN，毫秒
    var restingHR: Double?  // 静息心率，bpm
}

/// 导入读数的本地存储 —— 存成单独一个 JSON 文件，不占 App Group（免费账号也没有）。
enum LocalSampleStore {

    private static let fileName = "imported_readings.json"

    static var fileURL: URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return dir.appendingPathComponent(fileName)
    }

    static func readings() -> [ImportedReading] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        guard let items = try? JSONDecoder().decode([ImportedReading].self, from: data) else { return [] }
        return items.sorted { $0.timestamp < $1.timestamp }
    }

    static var count: Int { readings().count }

    static var latestTimestamp: Date? { readings().last?.timestamp }

    /// 首次导入和最后导入的时间范围，用于界面提示。
    static func timeRange() -> (first: Date, last: Date)? {
        let items = readings()
        guard let first = items.first, let last = items.last else { return nil }
        return (first.timestamp, last.timestamp)
    }

    /// 追加读数并去重。返回真正新增的条数。
    /// 去重键 = 时间戳（取整到秒）+ 指标类型，重复导入同一个文件不会翻倍。
    @discardableResult
    static func append(_ items: [ImportedReading]) -> Int {
        guard !items.isEmpty else { return 0 }
        var merged = readings()
        var keys = Set(merged.map { dedupKey($0) })
        var added = 0
        for item in items {
            let key = dedupKey(item)
            if keys.contains(key) { continue }
            keys.insert(key)
            merged.append(item)
            added += 1
        }
        if added > 0 {
            merged.sort { $0.timestamp < $1.timestamp }
            save(merged)
        }
        return added
    }

    static func clear() {
        try? FileManager.default.removeItem(at: fileURL)
    }

    private static func dedupKey(_ item: ImportedReading) -> String {
        let second = Int(item.timestamp.timeIntervalSince1970.rounded())
        let kind = item.hrv != nil ? "h" : "r"
        return "\(second)-\(kind)"
    }

    private static func save(_ items: [ImportedReading]) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = []
        guard let data = try? encoder.encode(items) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }

    // MARK: - 转成压力算法需要的三元组

    /// 把导入的零散读数拼成 (时间, HRV, 静息心率) 三元组。
    ///
    /// 健康导出的 HRV 与静息心率是两种独立记录，时间戳对不上。
    /// 这里给每个 HRV 点配「同一天的静息心率」，当天没有就用历史均值兜底，
    /// 与 HealthKitStore 里的处理保持一致，避免两套算法给出不同结果。
    static func stressReadings(from items: [ImportedReading]) -> [(timestamp: Date, hrv: Double, restingHR: Double)] {
        let calendar = Calendar.current
        let hrvPoints = items.filter { $0.hrv != nil }.sorted { $0.timestamp < $1.timestamp }
        guard !hrvPoints.isEmpty else { return [] }

        var rhrByDay: [Date: Double] = [:]
        var rhrValues: [Double] = []
        for item in items {
            guard let value = item.restingHR else { continue }
            rhrByDay[calendar.startOfDay(for: item.timestamp)] = value
            rhrValues.append(value)
        }
        let fallback = rhrValues.isEmpty
            ? 65
            : rhrValues.reduce(0, +) / Double(rhrValues.count)

        return hrvPoints.compactMap { item in
            guard let hrv = item.hrv else { return nil }
            let day = calendar.startOfDay(for: item.timestamp)
            return (timestamp: item.timestamp, hrv: hrv, restingHR: rhrByDay[day] ?? fallback)
        }
    }
}
