import Foundation
import SwiftUI

/// 压力等级 —— 对应 StressWatch 的四档身体压力。
/// rawValue 越大表示压力越高，方便做比较与排序。
enum StressLevel: Int, CaseIterable, Identifiable, Codable {
    case excellent = 0   // 状态优秀
    case normal = 1      // 状态正常
    case attention = 2   // 注意压力
    case overload = 3    // 压力过载

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .excellent: return "状态优秀"
        case .normal:    return "状态正常"
        case .attention: return "注意压力"
        case .overload:  return "压力过载"
        }
    }

    var emoji: String {
        switch self {
        case .excellent: return "🟢"
        case .normal:    return "🔵"
        case .attention: return "🟡"
        case .overload:  return "🔴"
        }
    }

    /// 主题色 —— 用于泡泡、仪表盘、图表。
    var color: Color {
        switch self {
        case .excellent: return Color(hex: 0x34C759)  // 绿
        case .normal:    return Color(hex: 0x0A84FF)  // 蓝
        case .attention: return Color(hex: 0xFF9F0A)  // 橙黄
        case .overload:  return Color(hex: 0xFF453A)  // 红
        }
    }

    var softColor: Color {
        switch self {
        case .excellent: return Color(hex: 0x34C759).opacity(0.25)
        case .normal:    return Color(hex: 0x0A84FF).opacity(0.25)
        case .attention: return Color(hex: 0xFF9F0A).opacity(0.25)
        case .overload:  return Color(hex: 0xFF453A).opacity(0.25)
        }
    }

    var message: String {
        switch self {
        case .excellent: return "身体状态很棒，保持住这个节奏。"
        case .normal:    return "一切在可控范围内，继续观察。"
        case .attention: return "HRV 偏低或心率偏高，注意休息一下。"
        case .overload:  return "压力较高，建议停下来深呼吸、补充水分。"
        }
    }

    /// 根据 0-100 的压力分数映射等级。
    static func from(score: Double) -> StressLevel {
        switch score {
        case ..<30:  return .excellent
        case ..<55:  return .normal
        case ..<78:  return .attention
        default:     return .overload
        }
    }
}
