import Foundation

extension AppStateStore {
    /// Pull/merge iCloud progress into local defaults, then refresh in-memory progress.
    /// Never rewrites `course.chapterId` / `activeChapterId`.
    @discardableResult
    public func syncProgressWithiCloud() -> ProgressCloudSyncReport {
        syncProgressWithiCloud(coordinator: ProgressCloudSyncCoordinator.shared)
    }

    @discardableResult
    public func syncProgressWithiCloud(
        coordinator: ProgressCloudSyncCoordinator
    ) -> ProgressCloudSyncReport {
        let chapterBefore = course.chapterId
        let activeBefore = activeChapterId
        let report = coordinator.syncNow(defaults: persistenceDefaults)
        if !report.localKeysChanged.isEmpty {
            reloadSyncedProgressFromDefaults()
        }
        #if DEBUG
        assert(course.chapterId == chapterBefore, "iCloud sync must not rewrite learning chapter")
        assert(activeChapterId == activeBefore, "iCloud sync must not rewrite reader chapter")
        #endif
        _ = (chapterBefore, activeBefore)
        return report
    }

    /// Re-reads syncable progress keys from UserDefaults into memory.
    /// Skips chapter position keys by design.
    public func reloadSyncedProgressFromDefaults() {
        let defaults = persistenceDefaults

        if let completed: [Int] = Self.decodeJSON([Int].self, from: defaults, forKey: "haskell.completedChapterIds") {
            let set = Set(completed)
            if set != completedChapterIds {
                completedChapterIds = set
            }
        }
        if let bookmarks: [Int] = Self.decodeJSON([Int].self, from: defaults, forKey: "haskell.bookmarkedChapterIds") {
            let set = Set(bookmarks)
            if set != bookmarkedChapterIds {
                bookmarkedChapterIds = set
            }
        }
        if let answers: [String: Int] = Self.decodeJSON([String: Int].self, from: defaults, forKey: "haskell.quizAnswers") {
            if answers != quizAnswers {
                quizAnswers = answers
            }
        }
        if let checkpoints: [String] = Self.decodeJSON([String].self, from: defaults, forKey: "haskell.solvedCheckpointIds") {
            let set = Set(checkpoints)
            if set != solvedCheckpointIds {
                solvedCheckpointIds = set
            }
        }
        if let highlights: [String] = Self.decodeJSON([String].self, from: defaults, forKey: "haskell.savedHighlightKeys") {
            let set = Set(highlights)
            if set != savedHighlightKeys {
                savedHighlightKeys = set
            }
        }
        if let takeaways: [String] = Self.decodeJSON([String].self, from: defaults, forKey: "haskell.checkedTakeawayIds") {
            let set = Set(takeaways)
            if set != checkedTakeawayIds {
                checkedTakeawayIds = set
            }
        }
        if let rawLastSections: [String: String] = Self.decodeJSON(
            [String: String].self,
            from: defaults,
            forKey: "haskell.lastReadSectionIdByChapter"
        ) {
            var restored: [Int: String] = [:]
            for (key, value) in rawLastSections {
                if let intKey = Int(key), !value.isEmpty {
                    restored[intKey] = value
                }
            }
            if restored != lastReadSectionIdByChapter {
                lastReadSectionIdByChapter = restored
            }
        }
        if let hackageBookmarks: [String] = Self.decodeJSON(
            [String].self,
            from: defaults,
            forKey: "haskell.bookmarkedHackageIds"
        ) {
            let set = Set(hackageBookmarks)
            if set != bookmarkedHackageIds {
                bookmarkedHackageIds = set
            }
        }
        if let solvedHoles: [String] = Self.decodeJSON(
            [String].self,
            from: defaults,
            forKey: "haskell.solvedTypedHoleIds"
        ) {
            let set = Set(solvedHoles)
            if set != solvedTypedHoleIds {
                solvedTypedHoleIds = set
            }
        }
        if let selectedCandidates: [String: String] = Self.decodeJSON(
            [String: String].self,
            from: defaults,
            forKey: "haskell.selectedTypedHoleCandidateById"
        ) {
            if selectedCandidates != selectedTypedHoleCandidateById {
                selectedTypedHoleCandidateById = selectedCandidates
            }
        }
        if let exercises: [String] = Self.decodeJSON(
            [String].self,
            from: defaults,
            forKey: "haskell.completedExerciseIds"
        ) {
            let set = Set(exercises)
            if set != completedExerciseIds {
                completedExerciseIds = set
            }
        }
        if let sections: [String] = Self.decodeJSON(
            [String].self,
            from: defaults,
            forKey: "haskell.completedSectionKeys"
        ) {
            let set = Set(sections)
            if set != completedSectionKeys {
                completedSectionKeys = set
            }
        }
        if let dailyTasks: [String: [String]] = Self.decodeJSON(
            [String: [String]].self,
            from: defaults,
            forKey: "haskell.dailyCompletedTasksByDate"
        ) {
            let pruned = Self.prunedDailyCompletedTasks(dailyTasks, maxDays: 14)
            if pruned != dailyCompletedTasksByDate {
                dailyCompletedTasksByDate = pruned
            }
        }
        if let reviewRecords: [String: FlashcardReviewRecord] = Self.decodeJSON(
            [String: FlashcardReviewRecord].self,
            from: defaults,
            forKey: "haskell.flashcardReviewRecords"
        ) {
            if reviewRecords != flashcardReviewRecords {
                flashcardReviewRecords = reviewRecords
            }
        }
        if let unmastered: [String] = Self.decodeJSON(
            [String].self,
            from: defaults,
            forKey: "haskell.unmasteredCheckpointIds"
        ) {
            let set = Set(unmastered)
            if set != unmasteredCheckpointIds {
                unmasteredCheckpointIds = set
            }
        }
        if let studyDays: [String] = Self.decodeJSON(
            [String].self,
            from: defaults,
            forKey: "haskell.studyActiveDateKeys"
        ) {
            let normalized = Self.normalizedStudyActiveDateKeys(studyDays, maxDays: 365)
            if normalized != studyActiveDateKeys {
                studyActiveDateKeys = normalized
            }
        }

        if let rawAppearance = defaults.string(forKey: "haskell.readerAppearance") {
            let migrated = ReaderAppearance.fromStored(rawAppearance)
            if migrated != readerAppearance {
                readerAppearance = migrated
            }
        }
        if let rawScale = defaults.string(forKey: "haskell.readerFontScale") {
            let scale = ReaderFontScale.fromStored(rawScale)
            if scale != readerFontScale {
                readerFontScale = scale
            }
        }
        if defaults.object(forKey: "haskell.liveActivitiesEnabled") != nil {
            let enabled = defaults.bool(forKey: "haskell.liveActivitiesEnabled")
            if enabled != liveActivitiesEnabled {
                liveActivitiesEnabled = enabled
            }
        }
        if defaults.object(forKey: FirstPocketExperienceGate.completedStorageKey) != nil {
            let completed = defaults.bool(forKey: FirstPocketExperienceGate.completedStorageKey)
            if completed != firstPocketExperienceCompleted {
                firstPocketExperienceCompleted = completed
            }
            let choice = defaults.string(forKey: FirstPocketExperienceGate.choiceStorageKey) ?? ""
            if choice != firstPocketExperienceChoiceRaw {
                firstPocketExperienceChoiceRaw = choice
            }
        }

        course.reloadPracticeRecordsFromDefaults()
    }

    private static func decodeJSON<T: Decodable>(
        _ type: T.Type,
        from defaults: UserDefaults,
        forKey key: String
    ) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
