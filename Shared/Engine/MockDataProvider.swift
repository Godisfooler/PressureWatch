import Foundation

/// 模拟数据提供者。
/// 生成带有「昼夜节律 + 工作日效应 + 随机波动」的 HRV / 静息心率序列，
/// 让四档压力、趋势图看起来接近真实使用场景。
/// 之后接 HealthKit 时，只需替换本文件的数据来源即可。
enum MockDataProvider {

    /// 生成过去 `days` 天、每小时一个采样点的压力数据。
    static func generateSamples(days: Int = 30) -> [StressSample] {
        var readings: [(Date, Double, Double)] = []
        let calendar = Calendar.current
        let now = Date()
        let baseHRV = 58.0   // 个人基线 HRV (ms)
        let baseHR = 61.0    // 个人基线静息心率 (bpm)

        for dayOffset in stride(from: days - 1, through: 0, by: -1) {
            guard let day = calendar.date(byAdding: .day, value: -dayOffset, to: now) else { continue }
            let startOfDay = calendar.startOfDay(for: day)
            let weekday = calendar.component(.weekday, from: startOfDay)
            let isWeekend = (weekday == 1 || weekday == 7)

            for hour in 0..<24 {
                guard let ts = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: startOfDay) else { continue }
                if ts > now { continue }

                // 昼夜节律：凌晨 HRV 高（恢复好），白天逐渐降低
                let circadian = cos(Double(hour - 3) / 24 * 2 * .pi) * 5

                // 工作日白天压力偏置
                var stressBias = 0.0
                if !isWeekend && hour >= 9 && hour <= 19 {
                    stressBias = -7
                }
                // 随机偶发压力事件（比如 5% 概率的加班夜）
                if Double.random(in: 0...1) < 0.05 {
                    stressBias -= Double.random(in: 8...18)
                }

                let noise = Double.random(in: -4...4)
                let hrv = max(20, baseHRV + circadian + stressBias + noise)
                let hr = max(45, baseHR - circadian * 0.25 - stressBias * 0.45 + Double.random(in: -2.5...2.5))

                readings.append((ts, hrv, hr))
            }
        }

        let tuples = readings.map { (timestamp: $0.0, hrv: $0.1, restingHR: $0.2) }
        return StressEngine.evaluateAll(tuples)
    }

    /// 生成今日的习惯记录。
    static func generateHabits(days: Int = 30) -> [HabitEntry] {
        var entries: [HabitEntry] = []
        let calendar = Calendar.current
        let now = Date()

        for dayOffset in stride(from: days - 1, through: 0, by: -1) {
            guard let day = calendar.date(byAdding: .day, value: -dayOffset, to: now) else { continue }
            let weekday = calendar.component(.weekday, from: day)
            let isWeekend = (weekday == 1 || weekday == 7)

            for type in HabitType.allCases {
                let value: Double
                switch type {
                case .sleep:
                    value = Double.random(in: 5.5...8.8) + (isWeekend ? 0.6 : 0)
                case .mood:
                    value = Double.random(in: 2...5)
                case .water:
                    value = Double.random(in: 3...10)
                case .caffeine:
                    value = Double.random(in: 0...3.5)
                case .breathing:
                    value = Double.random(in: 0...20)
                case .sunlight:
                    value = Double.random(in: 0...45)
                case .steps:
                    value = Double.random(in: 3000...12000)
                case .workout:
                    value = isWeekend ? Double.random(in: 0...60) : Double.random(in: 0...30)
                case .symptom:
                    value = Double.random(in: 0...2)
                }
                entries.append(HabitEntry(date: day, type: type, value: round(value * 10) / 10))
            }
        }
        return entries
    }
}
