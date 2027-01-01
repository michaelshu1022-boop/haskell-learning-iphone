import Foundation

extension AppStateStore {
    public var shouldPresentFirstPocketExperience: Bool {
        FirstPocketExperienceGate.shouldPresent(
            completedFlag: firstPocketExperienceCompleted,
            forceDebug: debugForceFirstPocketExperience,
            skipDebug: debugSkipFirstPocketExperience
        )
    }

    public func markFirstPocketExperienceCompleted(choice: FirstPocketExperienceChoice) {
        firstPocketExperienceChoiceRaw = choice.rawValue
        if !firstPocketExperienceCompleted {
            firstPocketExperienceCompleted = true
        }
    }

    /// Loads the completed flag, or migrates upgrades that already have study artifacts.
    /// Never clears section keys, quizzes, course position, or other progress.
    func loadFirstPocketExperienceState(from defaults: UserDefaults) {
        if defaults.object(forKey: FirstPocketExperienceGate.completedStorageKey) != nil {
            firstPocketExperienceCompleted = defaults.bool(forKey: FirstPocketExperienceGate.completedStorageKey)
            firstPocketExperienceChoiceRaw = defaults.string(forKey: FirstPocketExperienceGate.choiceStorageKey) ?? ""
            return
        }

        let hasProgress = FirstPocketExperienceGate.hasExistingStudyProgress(
            completedSectionKeys: completedSectionKeys,
            completedChapterIds: completedChapterIds,
            quizAnswerCount: quizAnswers.count,
            solvedCheckpointCount: solvedCheckpointIds.count,
            completedExerciseCount: completedExerciseIds.count,
            solvedTypedHoleCount: solvedTypedHoleIds.count,
            dailyCompletedTaskCount: dailyCompletedTasksByDate.values.reduce(0) { $0 + $1.count },
            practiceRecordCount: course.practiceRecords.count,
            flashcardReviewCount: flashcardReviewRecords.count,
            studyActiveDayCount: studyActiveDateKeys.count,
            lastReadSectionCount: lastReadSectionIdByChapter.count,
            courseChapterId: course.chapterId,
            activeChapterId: activeChapterId
        )
        guard hasProgress else { return }

        firstPocketExperienceCompleted = true
        defaults.set(true, forKey: FirstPocketExperienceGate.completedStorageKey)
    }
}
