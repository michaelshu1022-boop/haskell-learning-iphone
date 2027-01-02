import Foundation

extension DailyLessonLaunchRequest {
    /// When true, today's practice is forced to the lazy-sharing pocket without rewriting `course.chapterId`.
    public var forceTodayPocket: Bool {
        source == SystemEntryLaunchSource.todayPocket
            || source.hasPrefix(SystemEntryLaunchSource.todayPocketPrefix)
    }
}

public enum SystemEntryLaunchSource {
    public static let todayPocket = "system-entry-pocket"
    public static let todayPocketPrefix = "system-entry-pocket"
    public static let hackageSearch = "system-entry-hackage"
}

extension AppStateStore {
    /// Opens today's sealed pocket practice for the current learning chapter.
    /// Does not call `course.selectChapter` / `course.advance`, and passes no preferred chapter.
    public func openTodayPocketUnpack(source: String = SystemEntryLaunchSource.todayPocket) {
        pendingForcePracticeVariantId = DailyLazySharingPocketGate.variantId
        triggerDailyLesson(
            preferredChapterId: nil,
            preferredCardId: nil,
            preferredStep: "practice",
            openReviewDirectly: false,
            source: source
        )
    }

    /// Opens Hackage search UI. Empty query focuses search without selecting a signature.
    public func openHackageFunctionSearch(query: String = "", source: String = SystemEntryLaunchSource.hackageSearch) {
        _ = source
        jumpToHackage(query: query.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// Practice override for system-entry pocket opens; cleared when the lesson session closes.
    public var pendingForcePracticeVariantId: String? {
        get { _pendingForcePracticeVariantId }
        set { _pendingForcePracticeVariantId = newValue }
    }
}
