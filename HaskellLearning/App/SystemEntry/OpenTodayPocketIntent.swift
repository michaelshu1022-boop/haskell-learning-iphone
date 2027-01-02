import AppIntents

/// Shortcuts / Siri entry: open today's sealed pocket without rewriting the learning chapter.
struct OpenTodayPocketIntent: AppIntent {
    static let title: LocalizedStringResource = "今天拆一个"
    static let description = IntentDescription("打开今日待算小包练习，不改动当前学习章节。")
    static let openAppWhenRun: Bool = true
    static let isDiscoverable: Bool = true

    init() {}

    func perform() async throws -> some IntentResult {
        SystemEntryPendingLaunch.requestTodayPocket()
        return .result()
    }
}
