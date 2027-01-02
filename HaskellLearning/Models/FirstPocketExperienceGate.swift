import Foundation

/// Outcome of the first-pocket beat. Persisted so the second launch never reopens the flow.
public enum FirstPocketExperienceChoice: String, Equatable, Sendable, CaseIterable {
    /// Never coded — keep chapter 1 from the first section.
    case beginnerStart = "beginner"
    /// Coded before — mark pure-function intros complete and resume at lazy evaluation.
    case codedSkipKnown = "coded-skip-known"
    /// Coded before but wants the full chapter 1 path.
    case codedFromStart = "coded-from-start"
    /// Explicit skip; no section keys written.
    case skipped = "skipped"
}

/// Pure rules for the phase 1.3 first-pocket experience.
///
/// Reuses the 1.1 lazy-sharing pocket; does not invent a second unpack story. Upgrade users with any
/// study artifact are migrated to “already completed” without rewriting progress.
public enum FirstPocketExperienceGate {
    public static let completedStorageKey = "haskell.firstPocketExperienceCompleted"
    public static let choiceStorageKey = "haskell.firstPocketExperienceChoice"

    /// One sentence before the first tap — nothing more.
    public static let introSentence = "先拆开这个待算小包，看看两个 x 会怎样。"

    public static let codingPrompt = "写过代码吗？"
    public static let codingYesTitle = "写过"
    public static let codingYesDetail = "可以跳过已经懂的纯函数入门"
    public static let codingNoTitle = "还没写过"
    public static let codingNoDetail = "从第一章第一小节慢慢来"
    public static let skipKnownTitle = "跳过已懂的入门"
    public static let skipKnownDetail = "勾掉前两小节，直接落到惰性求值"
    public static let keepIntroTitle = "还是从头看"
    public static let keepIntroDetail = "纯函数入门也走一遍"
    public static let skipAllTitle = "跳过"

    /// Chapter 1 intros a programmer can skip after saying they’ve coded.
    public static let skippableIntroSectionIds: [String] = [
        "ch01-pure-functional",
        "ch01-pure-functional-part2"
    ]

    public static let resumeSectionId = "ch01-lazy-evaluation"
    public static let resumeChapterId = 1

    public static func hasExistingStudyProgress(
        completedSectionKeys: Set<String>,
        completedChapterIds: Set<Int>,
        quizAnswerCount: Int,
        solvedCheckpointCount: Int,
        completedExerciseCount: Int,
        solvedTypedHoleCount: Int,
        dailyCompletedTaskCount: Int,
        practiceRecordCount: Int,
        flashcardReviewCount: Int,
        studyActiveDayCount: Int,
        lastReadSectionCount: Int,
        courseChapterId: Int,
        activeChapterId: Int
    ) -> Bool {
        if !completedSectionKeys.isEmpty { return true }
        if !completedChapterIds.isEmpty { return true }
        if quizAnswerCount > 0 { return true }
        if solvedCheckpointCount > 0 { return true }
        if completedExerciseCount > 0 { return true }
        if solvedTypedHoleCount > 0 { return true }
        if dailyCompletedTaskCount > 0 { return true }
        if practiceRecordCount > 0 { return true }
        if flashcardReviewCount > 0 { return true }
        if studyActiveDayCount > 0 { return true }
        if lastReadSectionCount > 0 { return true }
        // Fresh installs persist dailyChapterId = 1; only later chapters count as prior study.
        if courseChapterId > 1 { return true }
        if activeChapterId > 1 { return true }
        return false
    }

    public static func shouldPresent(
        completedFlag: Bool,
        forceDebug: Bool,
        skipDebug: Bool
    ) -> Bool {
        if skipDebug { return false }
        if forceDebug { return true }
        return !completedFlag
    }
}
