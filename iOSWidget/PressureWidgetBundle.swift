import WidgetKit
import SwiftUI

/// iOS 小组件入口 —— 一个 bundle 里同时提供桌面组件与 Live Activity。
@main
struct PressureWidgetBundle: WidgetBundle {
    var body: some Widget {
        PressureIOSWidget()
        if #available(iOS 16.2, *) {
            PressureLiveActivityWidget()
        }
    }
}
