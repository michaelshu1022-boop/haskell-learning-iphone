import Foundation
#if canImport(ActivityKit)
import ActivityKit
#endif

// MARK: - Study Session Kind

/// Distinguishes mutually exclusive Live Activity sessions between Today's Daily Lesson and Flashcard Review.
public enum StudySessionKind: String, Codable, Hashable, Sendable {
    case daily
    case review
}

// MARK: - Shared Live Activity Attributes (App + Widget Extension)

/// Immutable session metadata paired with mutable `ContentState` for iOS Live Activities & Dynamic Island.
/// Compiles cleanly under both Swift 5.0 (main app target) and Swift 6.0 strict concurrency (widget extension target).
public struct StudySessionAttributes: Codable, Hashable, Sendable {
    public struct ContentState: Codable, Hashable, Sendable {
        public var sessionKind: StudySessionKind
        public var stepShortTitle: String
        public var stepIdentifier: String
        public var completedCount: Int
        public var totalCount: Int
        public var remainingReviewCount: Int
        public var headline: String
        public var streakDays: Int
        public var isCompleted: Bool
        public var deepLinkURLString: String
        public var updatedAt: Date

        public init(
            sessionKind: StudySessionKind,
            stepShortTitle: String,
            stepIdentifier: String,
            completedCount: Int,
            totalCount: Int,
            remainingReviewCount: Int = 0,
            headline: String,
            streakDays: Int = 0,
            isCompleted: Bool = false,
            deepLinkURLString: String,
            updatedAt: Date = Date()
        ) {
            self.sessionKind = sessionKind
            self.stepShortTitle = stepShortTitle
            self.stepIdentifier = stepIdentifier
            self.completedCount = completedCount
            self.totalCount = totalCount
            self.remainingReviewCount = remainingReviewCount
            self.headline = headline
            self.streakDays = streakDays
            self.isCompleted = isCompleted
            self.deepLinkURLString = deepLinkURLString
            self.updatedAt = updatedAt
        }

        public var deepLinkURL: URL? {
            URL(string: deepLinkURLString)
        }
    }

    public let sessionKind: StudySessionKind
    public let chapterId: Int
    public let chapterTitle: String
    public let startedAt: Date

    public init(
        sessionKind: StudySessionKind,
        chapterId: Int,
        chapterTitle: String,
        startedAt: Date = Date()
    ) {
        self.sessionKind = sessionKind
        self.chapterId = chapterId
        self.chapterTitle = chapterTitle
        self.startedAt = startedAt
    }

    public var formattedChapterNumber: String {
        String(format: "%02d", chapterId)
    }
}

#if canImport(ActivityKit)
extension StudySessionAttributes: ActivityAttributes {}
#endif
