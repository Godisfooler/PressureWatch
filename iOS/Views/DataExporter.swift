import Foundation

/// 健康数据导出 —— 把压力、HRV、睡眠等指标导出为 CSV。
enum DataExporter {
    @MainActor static func exportCSV(vm: StressViewModel) -> URL? {
        var lines: [String] = []
        lines.append("日期,压力分数,压力等级,HRV(ms),静息心率(bpm),血氧(%),步数,活动能量(kcal),睡眠(小时),体重(kg),呼吸频率,正念(分钟)")

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        let calendar = Calendar.current

        for day in vm.healthDays {
            let dateStr = formatter.string(from: day.date)
            // 找当天对应的压力样本，取平均
            let dayPressure = vm.samples.filter { calendar.isDate($0.timestamp, inSameDayAs: day.date) }
            let score = dayPressure.isEmpty ? "" : String(format: "%.0f", dayPressure.reduce(0) { $0 + $1.score } / Double(dayPressure.count))
            let level = dayPressure.last?.level.title ?? ""

            func cell(_ v: Double?, _ digits: Int = 0) -> String {
                guard let v else { return "" }
                return String(format: "%.\(digits)f", v)
            }

            lines.append([
                dateStr, score, level,
                cell(day.hrv), cell(day.restingHR), cell(day.bloodOxygen, 1),
                cell(day.steps), cell(day.calories), cell(day.sleepHours, 1),
                cell(day.weight, 1), cell(day.respiratoryRate, 1), cell(day.mindfulMinutes)
            ].joined(separator: ","))
        }

        let csv = lines.joined(separator: "\n")
        // 加 BOM，Excel/WPS 打开中文不乱码
        let content = "\u{FEFF}" + csv
        let fileName = "PressureWatch_健康数据_\(formatter.string(from: Date())).csv"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
        do {
            try content.write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }
}
