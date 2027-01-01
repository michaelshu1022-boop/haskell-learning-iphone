import SwiftUI
import WidgetKit

/// Isolates iOS 18 Control Widget registration so the iOS 17 deployment target still compiles.
enum TodayPocketControlsBridge {
    @WidgetBundleBuilder
    static func widgets() -> some Widget {
        if #available(iOS 18.0, *) {
            TodayPocketControlWidget()
        }
    }
}
