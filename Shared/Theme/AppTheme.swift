import Foundation
import SwiftUI

extension Color {
    /// 用十六进制初始化 Color（如 0x34C759），跨平台可用（iOS / watchOS）。
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

/// 统一的主题色板。使用函数而非 UIKit，保证 iOS / watchOS 共享编译。
enum AppTheme {
    static let accent = Color(hex: 0x7D5FFF)

    static func background(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x0E1014) : Color(hex: 0xF2F4F8)
    }

    static func card(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x1A1D24) : Color.white
    }

    static func primaryText(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white : Color(hex: 0x1A1D24)
    }

    static func secondaryText(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x989AA5) : Color(hex: 0x6B6E7A)
    }
}
