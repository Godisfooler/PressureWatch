import Foundation

/// 习惯类型 —— 睡眠 / 情绪 / 喝水 / 咖啡因 / 呼吸练习。
enum HabitType: String, Codable, CaseIterable, Identifiable {
    case sleep
    case mood
    case water
    case caffeine
    case breathing
    case sunlight
    case steps
    case workout
    case symptom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sleep:     return "睡眠"
        case .mood:      return "情绪"
        case .water:     return "喝水"
        case .caffeine:  return "咖啡因"
        case .breathing: return "呼吸练习"
        case .sunlight:  return "晒太阳"
        case .steps:     return "步数"
        case .workout:   return "运动"
        case .symptom:   return "症状"
        }
    }

    var emoji: String {
        switch self {
        case .sleep:     return "😴"
        case .mood:      return "🙂"
        case .water:     return "💧"
        case .caffeine:  return "☕"
        case .breathing: return "🧘"
        case .sunlight:  return "☀️"
        case .steps:     return "👟"
        case .workout:   return "🏃"
        case .symptom:   return "🩺"
        }
    }

    var unit: String {
        switch self {
        case .sleep:     return "小时"
        case .mood:      return "分"
        case .water:     return "杯"
        case .caffeine:  return "杯"
        case .breathing: return "分钟"
        case .sunlight:  return "分钟"
        case .steps:     return "步"
        case .workout:   return "分钟"
        case .symptom:   return "次"
        }
    }

    var colorHex: UInt32 {
        switch self {
        case .sleep:     return 0x5E5CE6
        case .mood:      return 0xFF9F0A
        case .water:     return 0x0A84FF
        case .caffeine:  return 0xA28466
        case .breathing: return 0x30D158
        case .sunlight:  return 0xFFD60A
        case .steps:     return 0x32ADE6
        case .workout:   return 0xFF375F
        case .symptom:   return 0xBF5AF2
        }
    }

    /// 每日目标值（用于进度环）。
    var dailyGoal: Double {
        switch self {
        case .sleep:     return 8    // 8 小时
        case .mood:      return 4    // 情绪 4 分（满分 5）
        case .water:     return 8    // 8 杯水
        case .caffeine:  return 2    // 建议不超过 2 杯
        case .breathing: return 10   // 10 分钟
        case .sunlight:  return 20   // 20 分钟
        case .steps:     return 8000 // 8000 步
        case .workout:   return 30   // 30 分钟
        case .symptom:   return 0
        }
    }
}

/// 一条习惯记录。
struct HabitEntry: Identifiable, Codable, Hashable {
    let id: UUID
    let date: Date
    let type: HabitType
    let value: Double
    var note: String?

    init(id: UUID = UUID(), date: Date = Date(), type: HabitType, value: Double, note: String? = nil) {
        self.id = id
        self.date = date
        self.type = type
        self.value = value
        self.note = note
    }
}
