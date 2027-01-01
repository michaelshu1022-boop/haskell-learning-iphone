import Foundation

/// Keys eligible for iCloud KVS progress sync.
/// Intentionally excludes learning-chapter position and free-text notes.
public enum ProgressCloudSyncCatalog: Sendable {
    public enum Kind: String, Codable, Sendable {
        case completion
        case answer
        case reviewInterval
        case preference
    }

    public struct Entry: Sendable {
        public let localKey: String
        public let kind: Kind
        public let mergeStyle: MergeStyle

        public init(localKey: String, kind: Kind, mergeStyle: MergeStyle) {
            self.localKey = localKey
            self.kind = kind
            self.mergeStyle = mergeStyle
        }
    }

    public enum MergeStyle: String, Codable, Sendable {
        /// Whole local value is one record; newer `updatedAt` wins.
        case wholeValue
        /// Dictionary entries merge per key; newer entry wins.
        case dictionaryEntries
        /// Set-like JSON arrays merge as a timestamped id map; newer presence/absence wins.
        case identifierSet
    }

    /// Local stamp key for a synced UserDefaults key (never uploaded as personal data).
    public static func stampKey(for localKey: String) -> String {
        "haskell.icloud.updatedAt.\(localKey)"
    }

    /// Cloud KVS key for a local progress key.
    public static func cloudKey(for localKey: String) -> String {
        "hl.progress.v1.\(localKey)"
    }

    public static func mergeStyle(for localKey: String) -> MergeStyle? {
        entries.first(where: { $0.localKey == localKey })?.mergeStyle
    }

    public static func isIdentifierSetKey(_ localKey: String) -> Bool {
        mergeStyle(for: localKey) == .identifierSet
    }

    public static func isDictionaryEntriesKey(_ localKey: String) -> Bool {
        mergeStyle(for: localKey) == .dictionaryEntries
    }

    /// Chapter / course position and free-text — never synced.
    public static let excludedLocalKeys: Set<String> = [
        "haskell.activeChapterId",
        "haskell.dailyChapterId",
        "haskell.dailyChapterPinnedDateKey",
        "haskell.chapterNotes",
        "haskell.strudelStudioDraftJSON",
        "haskell.strudelStudioSlotsJSON",
    ]

    public static let entries: [Entry] = [
        // Completions (existing UserDefaults keys; no rename / migration)
        Entry(localKey: "haskell.completedChapterIds", kind: .completion, mergeStyle: .identifierSet),
        Entry(localKey: "haskell.completedExerciseIds", kind: .completion, mergeStyle: .identifierSet),
        Entry(localKey: "haskell.completedSectionKeys", kind: .completion, mergeStyle: .identifierSet),
        Entry(localKey: "haskell.solvedCheckpointIds", kind: .completion, mergeStyle: .identifierSet),
        Entry(localKey: "haskell.checkedTakeawayIds", kind: .completion, mergeStyle: .identifierSet),
        Entry(localKey: "haskell.solvedTypedHoleIds", kind: .completion, mergeStyle: .identifierSet),
        Entry(localKey: "haskell.unmasteredCheckpointIds", kind: .completion, mergeStyle: .identifierSet),
        Entry(localKey: "haskell.studyActiveDateKeys", kind: .completion, mergeStyle: .identifierSet),
        Entry(localKey: "haskell.dailyCompletedTasksByDate", kind: .completion, mergeStyle: .wholeValue),
        Entry(localKey: "haskell.dailyPracticeRecords", kind: .completion, mergeStyle: .wholeValue),
        Entry(localKey: "haskell.savedHighlightKeys", kind: .completion, mergeStyle: .identifierSet),
        Entry(localKey: FirstPocketExperienceGate.completedStorageKey, kind: .completion, mergeStyle: .wholeValue),

        // Answers
        Entry(localKey: "haskell.quizAnswers", kind: .answer, mergeStyle: .dictionaryEntries),
        Entry(localKey: "haskell.selectedTypedHoleCandidateById", kind: .answer, mergeStyle: .dictionaryEntries),

        // Review intervals
        Entry(localKey: "haskell.flashcardReviewRecords", kind: .reviewInterval, mergeStyle: .dictionaryEntries),

        // Preferences (no PII)
        Entry(localKey: "haskell.readerAppearance", kind: .preference, mergeStyle: .wholeValue),
        Entry(localKey: "haskell.readerFontScale", kind: .preference, mergeStyle: .wholeValue),
        Entry(localKey: "haskell.liveActivitiesEnabled", kind: .preference, mergeStyle: .wholeValue),
        Entry(localKey: FirstPocketExperienceGate.choiceStorageKey, kind: .preference, mergeStyle: .wholeValue),
        Entry(localKey: "haskell.bookmarkedChapterIds", kind: .preference, mergeStyle: .identifierSet),
        Entry(localKey: "haskell.bookmarkedHackageIds", kind: .preference, mergeStyle: .identifierSet),
        Entry(localKey: "haskell.lastReadSectionIdByChapter", kind: .preference, mergeStyle: .dictionaryEntries),
    ]

    public static var syncableLocalKeys: Set<String> {
        Set(entries.map(\.localKey))
    }
}
