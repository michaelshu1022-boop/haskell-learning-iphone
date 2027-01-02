import SwiftUI
import WidgetKit

@main
struct HaskellLearningWidgetBundle: WidgetBundle {
    var body: some Widget {
        DailyHaskellCardWidget()
        TodayPocketWidget()
        TodayPocketControlsBridge.widgets()
        #if canImport(ActivityKit) && os(iOS)
        StudySessionLiveActivity()
        #endif
    }
}
