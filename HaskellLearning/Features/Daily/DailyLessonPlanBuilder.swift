import Foundation

// MARK: - Daily Lesson Deterministic Plan Builder

extension DailyLessonPlan {
    /// Deterministically computes today's 3-step micro-lesson without mutating store state.
    @MainActor
    public static func build(
        repository: CurriculumRepository,
        store: AppStateStore,
        preferredChapterId: Int? = nil,
        now: Date = Date()
    ) -> DailyLessonPlan? {
        guard !repository.chapters.isEmpty else { return nil }

        let dateKey = AppStateStore.todayDateKey(now: now)
        let daySeed = Calendar.current.ordinality(of: .day, in: .year, for: now) ?? 1
        let todayCompleted = store.dailyCompletedTasksByDate[dateKey] ?? []

        // 1. Resolve target chapter deterministically
        let chapter = resolveTargetChapter(
            repository: repository,
            store: store,
            preferredChapterId: preferredChapterId,
            dateKey: dateKey,
            todayCompleted: todayCompleted,
            daySeed: daySeed
        )

        // 2. Task 1: Reading slice (keeps today's already-completed section stable if finished today)
        let readingTask = buildReadingTask(
            chapter: chapter,
            store: store,
            todayCompleted: todayCompleted,
            daySeed: daySeed
        )

        // 3. Task 2: Interactive practice (alternates short 3–5 step Reduction & Typed Hole)
        let practiceTask = buildPracticeTask(
            chapter: chapter,
            repository: repository,
            store: store,
            daySeed: daySeed
        )

        // 4. Task 3: Optional inline quick reference card (Hackage signature or FP Pattern contrast)
        let referenceTask = buildReferenceTask(
            chapter: chapter,
            repository: repository,
            daySeed: daySeed
        )

        return DailyLessonPlan(
            dateKey: dateKey,
            targetChapter: chapter,
            readingTask: readingTask,
            practiceTask: practiceTask,
            referenceTask: referenceTask
        )
    }

    /// Pure deterministic computation of tomorrow's next uncompleted `(chapter, section)` slice.
    @MainActor
    public static func nextTomorrowSlice(
        repository: CurriculumRepository,
        store: AppStateStore,
        after plan: DailyLessonPlan
    ) -> DailyTomorrowSlice? {
        guard !repository.chapters.isEmpty else { return nil }

        let currentChapter = plan.targetChapter
        let currentSectionId = plan.readingTask.section.id
        let currentSections = currentChapter.sections

        if !store.isChapterCompleted(currentChapter.id),
           let currentIdx = currentSections.firstIndex(where: { $0.id == currentSectionId }) {
            let remainingIndices = currentSections.indices.dropFirst(currentIdx + 1)
            if let nextIdx = remainingIndices.first(where: { idx in
                !store.isSectionCompleted(chapterId: currentChapter.id, sectionId: currentSections[idx].id)
            }) {
                return DailyTomorrowSlice(
                    chapter: currentChapter,
                    section: currentSections[nextIdx],
                    sectionIndex: nextIdx + 1,
                    totalSections: max(currentSections.count, 1)
                )
            }
            if let earlierIdx = currentSections.indices.prefix(currentIdx).first(where: { idx in
                !store.isSectionCompleted(chapterId: currentChapter.id, sectionId: currentSections[idx].id)
            }) {
                return DailyTomorrowSlice(
                    chapter: currentChapter,
                    section: currentSections[earlierIdx],
                    sectionIndex: earlierIdx + 1,
                    totalSections: max(currentSections.count, 1)
                )
            }
        }

        let chapters = repository.chapters
        let startChapterIdx = chapters.firstIndex(where: { $0.id == currentChapter.id }) ?? 0
        if let candidate = nextUnfinishedChapter(after: currentChapter.id, repository: repository, store: store),
           let nextIdx = candidate.sections.firstIndex(where: {
               !store.isSectionCompleted(chapterId: candidate.id, sectionId: $0.id)
           }) {
            return DailyTomorrowSlice(
                chapter: candidate,
                section: candidate.sections[nextIdx],
                sectionIndex: nextIdx + 1,
                totalSections: candidate.sections.count
            )
        }

        let nextChapter = chapters[(startChapterIdx + 1) % chapters.count]
        if let firstSec = nextChapter.sections.first {
            return DailyTomorrowSlice(
                chapter: nextChapter,
                section: firstSec,
                sectionIndex: 1,
                totalSections: nextChapter.sections.count
            )
        }
        return nil
    }

    /// A chapter leaves the course once it is marked complete or every section in it is done.
    @MainActor
    private static func isFinished(_ chapter: Chapter, store: AppStateStore) -> Bool {
        store.isChapterCompleted(chapter.id) || chapter.sections.allSatisfy {
            store.isSectionCompleted(chapterId: chapter.id, sectionId: $0.id)
        }
    }

    /// First unfinished chapter after `chapterId`, wrapping around to earlier ones that were skipped.
    @MainActor
    private static func nextUnfinishedChapter(
        after chapterId: Int,
        repository: CurriculumRepository,
        store: AppStateStore
    ) -> Chapter? {
        let chapters = repository.chapters
        let start = chapters.firstIndex { $0.id == chapterId } ?? 0
        return (1...chapters.count).lazy
            .map { chapters[(start + $0) % chapters.count] }
            .first { !$0.sections.isEmpty && !isFinished($0, store: store) }
    }

    @MainActor
    private static func resolveTargetChapter(
        repository: CurriculumRepository,
        store: AppStateStore,
        preferredChapterId: Int?,
        dateKey: String,
        todayCompleted: [String],
        daySeed: Int
    ) -> Chapter {
        if let preferredChapterId, let explicit = repository.chapter(id: preferredChapterId) {
            return explicit
        }

        let courseChapterId = store.course.chapterId
        if let current = repository.chapter(id: courseChapterId) {
            let isPinnedToday = store.course.pinnedDateKey == dateKey
            let hasTodayProgress = todayCompleted.contains { DailyTaskId.chapterId($0) == current.id }
            if isPinnedToday || hasTodayProgress || !isFinished(current, store: store) {
                return current
            }
        }

        if let next = nextUnfinishedChapter(after: courseChapterId, repository: repository, store: store) {
            return next
        }

        // Everything is finished: rotate through the chapters by day of year.
        return repository.chapters[abs(daySeed - 1) % repository.chapters.count]
    }

    @MainActor
    private static func buildReadingTask(
        chapter: Chapter,
        store: AppStateStore,
        todayCompleted: [String],
        daySeed: Int
    ) -> DailyReadingTask {
        let canonicalPrefix = "daily-read-\(chapter.id)-"
        let legacyPrefix = "daily::reading::ch\(chapter.id)::"
        let completedTodaySectionId: String? = {
            if let hit = todayCompleted.first(where: { $0.hasPrefix(canonicalPrefix) }) {
                return String(hit.dropFirst(canonicalPrefix.count))
            }
            if let legacyHit = todayCompleted.first(where: { $0.hasPrefix(legacyPrefix) }) {
                return String(legacyHit.dropFirst(legacyPrefix.count))
            }
            return nil
        }()

        let sections = chapter.sections
        let chosenIndex: Int = {
            if let completedId = completedTodaySectionId,
               let idx = sections.firstIndex(where: { $0.id == completedId }) {
                return idx
            }
            if let uncompletedIdx = sections.firstIndex(where: {
                !store.isSectionCompleted(chapterId: chapter.id, sectionId: $0.id)
            }) {
                return uncompletedIdx
            }
            if let lastId = store.lastReadSectionId(for: chapter.id),
               let idx = sections.firstIndex(where: { $0.id == lastId }) {
                return idx
            }
            return 0
        }()

        let chosenSection: ChapterSection
        if sections.indices.contains(chosenIndex) {
            chosenSection = sections[chosenIndex]
        } else {
            chosenSection = ChapterSection(
                id: "overview",
                heading: chapter.title,
                lead: chapter.subtitle,
                content: [chapter.summary]
            )
        }

        var paragraphs: [String] = []
        if let lead = chosenSection.lead?.trimmingCharacters(in: .whitespacesAndNewlines), !lead.isEmpty {
            paragraphs.append(lead)
        }
        for para in chosenSection.content {
            let trimmed = para.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                paragraphs.append(trimmed)
            }
        }
        if paragraphs.isEmpty && !chapter.summary.isEmpty {
            paragraphs.append(chapter.summary)
        }

        let previewLimit = min(paragraphs.count, 3)
        let previewParagraphs = Array(paragraphs.prefix(previewLimit))
        let extraParagraphs = paragraphs.count > previewLimit
            ? Array(paragraphs.dropFirst(previewLimit))
            : []

        let keySnippet = chosenSection.code ?? chosenSection.extraCodes?.first

        let takeawayQuiz: QuizQuestion? = {
            guard !chapter.quizzes.isEmpty else { return nil }
            if let sliceAligned = chapter.quizzes.first(where: { $0.sectionId == chosenSection.id }) {
                return sliceAligned
            }
            let quizIndex = abs(chosenIndex + daySeed) % chapter.quizzes.count
            return chapter.quizzes[quizIndex]
        }()

        let selectedExercisePair: (exercise: ChapterExercise, index: Int)? = {
            guard !chapter.exercises.isEmpty else { return nil }
            let exIdx = abs(chosenIndex) % chapter.exercises.count
            return (chapter.exercises[exIdx], exIdx)
        }()

        var notes: [String] = []
        if let sectionPoints = chosenSection.keyPoints, !sectionPoints.isEmpty {
            notes = Array(sectionPoints.prefix(2))
        } else if let chapterTakeaways = chapter.takeaways, !chapterTakeaways.isEmpty {
            notes = Array(chapterTakeaways.prefix(2))
        } else if !chapter.learningGoals.isEmpty {
            notes = Array(chapter.learningGoals.prefix(2))
        }

        return DailyReadingTask(
            taskId: AppStateStore.dailyReadingTaskId(chapterId: chapter.id, sectionId: chosenSection.id),
            chapter: chapter,
            section: chosenSection,
            sectionIndex: chosenIndex + 1,
            totalSections: max(sections.count, 1),
            previewParagraphs: previewParagraphs,
            extraParagraphs: extraParagraphs,
            keySnippet: keySnippet,
            pitfall: chosenSection.pitfall,
            derivation: chosenSection.derivation,
            imperativeContrast: chosenSection.imperativeContrast,
            takeawayQuiz: takeawayQuiz,
            exercise: selectedExercisePair?.exercise,
            exerciseIndex: selectedExercisePair?.index,
            takeawayNotes: notes
        )
    }

    @MainActor
    private static func buildPracticeTask(
        chapter: Chapter,
        repository: CurriculumRepository,
        store: AppStateStore,
        daySeed: Int
    ) -> DailyPracticeTask {
        let scenario = resolveReductionScenario(for: chapter, repository: repository, daySeed: daySeed)
        let variant = scenario.flatMap { selectShortReductionVariant(from: $0) }
        let hole = resolveTypedHole(for: chapter, repository: repository, store: store, daySeed: daySeed)

        let preferredAlternate: DailyPracticeKind = ((chapter.id + daySeed) % 2 == 0) ? .reduction : .typedHole
        let defaultKind: DailyPracticeKind = {
            switch preferredAlternate {
            case .reduction:
                return (scenario != nil && variant != nil) ? .reduction : (hole != nil ? .typedHole : .reduction)
            case .typedHole:
                return hole != nil ? .typedHole : .reduction
            }
        }()

        return DailyPracticeTask(
            taskId: "daily::practice::ch\(chapter.id)",
            defaultKind: defaultKind,
            reductionScenario: scenario,
            reductionVariant: variant,
            typedHole: hole
        )
    }

    @MainActor
    private static func resolveReductionScenario(
        for chapter: Chapter,
        repository: CurriculumRepository,
        daySeed: Int
    ) -> ReductionScenario? {
        if let explicitId = chapter.relatedReduction,
           let direct = repository.reductionScenario(id: explicitId),
           !direct.variants.isEmpty {
            return direct
        }

        if let knowledge = repository.knowledge(forChapter: chapter.id) {
            for candidateId in knowledge.relatedReductionIds {
                if let hit = repository.reductionScenario(id: candidateId), !hit.variants.isEmpty {
                    return hit
                }
            }
        }

        let sameChapter = repository.reductionScenarios.filter {
            $0.relatedChapterId == chapter.id && !$0.variants.isEmpty
        }
        if !sameChapter.isEmpty {
            return sameChapter[abs(daySeed) % sameChapter.count]
        }

        // Nearest chapter fallback sorted deterministically
        let validScenarios = repository.reductionScenarios.filter { !$0.variants.isEmpty }
        if let nearest = validScenarios.min(by: { lhs, rhs in
            let dl = abs(lhs.relatedChapterId - chapter.id)
            let dr = abs(rhs.relatedChapterId - chapter.id)
            if dl != dr { return dl < dr }
            return lhs.id < rhs.id
        }) {
            return nearest
        }
        return nil
    }

    /// Selects the shortest valid reduction variant (>= 2 states, preferring 2–5 states)
    /// so Daily Step 2 stays a punchy ~2-minute interactive drill.
    private static func selectShortReductionVariant(from scenario: ReductionScenario) -> ReductionVariant? {
        let nonEmpty = scenario.variants.filter { $0.steps.count >= 2 }
        guard !nonEmpty.isEmpty else { return scenario.variants.first }

        let compactBand = nonEmpty.filter { (2...5).contains($0.steps.count) }
        if let shortestCompact = compactBand.min(by: { $0.steps.count < $1.steps.count }) {
            return shortestCompact
        }
        return nonEmpty.min(by: { $0.steps.count < $1.steps.count })
    }

    @MainActor
    private static func resolveTypedHole(
        for chapter: Chapter,
        repository: CurriculumRepository,
        store: AppStateStore,
        daySeed: Int
    ) -> TypedHoleChallenge? {
        let allHoles = repository.typeclassGraph.typedHoles
        guard !allHoles.isEmpty else { return nil }

        var relatedTypeclasses: Set<String> = []
        if let knowledge = repository.knowledge(forChapter: chapter.id) {
            relatedTypeclasses.formUnion(knowledge.relatedTypeclassIds)
        }
        for node in repository.typeclassGraph.nodes where node.chapterId == chapter.id {
            relatedTypeclasses.insert(node.id)
        }

        let chapterMatched = allHoles.filter { hole in
            guard let tc = hole.relatedTypeclass else { return false }
            return relatedTypeclasses.contains(tc)
        }

        if !chapterMatched.isEmpty {
            let unsolved = chapterMatched.filter { !store.solvedTypedHoleIds.contains($0.id) }
            let pool = unsolved.isEmpty ? chapterMatched : unsolved
            return pool[abs(daySeed + chapter.id) % pool.count]
        }

        let unsolvedAll = allHoles.filter { !store.solvedTypedHoleIds.contains($0.id) }
        let pool = unsolvedAll.isEmpty ? allHoles : unsolvedAll
        return pool[abs(daySeed + chapter.id) % pool.count]
    }

    @MainActor
    private static func buildReferenceTask(
        chapter: Chapter,
        repository: CurriculumRepository,
        daySeed: Int
    ) -> DailyReferenceTask {
        let matchedSignatures = repository.hackageSignatures(for: chapter.hackageRefs)
        let signature: HackageSignature? = {
            if !matchedSignatures.isEmpty {
                return matchedSignatures[abs(daySeed) % matchedSignatures.count]
            }
            guard !repository.hackageSignatures.isEmpty else { return nil }
            return repository.hackageSignatures[abs(chapter.id + daySeed) % repository.hackageSignatures.count]
        }()

        let matchedPatterns = repository.fpPatterns.filter { $0.relatedChapterIds.contains(chapter.id) }
        let pattern: FPPatternItem? = {
            if !matchedPatterns.isEmpty {
                return matchedPatterns[abs(daySeed) % matchedPatterns.count]
            }
            guard !repository.fpPatterns.isEmpty else { return nil }
            return repository.fpPatterns[abs(chapter.id + daySeed) % repository.fpPatterns.count]
        }()

        let preferred: DailyReferenceKind = ((chapter.id + daySeed) % 2 == 0) ? .hackage : .pattern
        let defaultKind: DailyReferenceKind = {
            switch preferred {
            case .hackage:
                return signature != nil ? .hackage : (pattern != nil ? .pattern : .hackage)
            case .pattern:
                return pattern != nil ? .pattern : .hackage
            }
        }()

        return DailyReferenceTask(
            taskId: "daily::reference::ch\(chapter.id)",
            defaultKind: defaultKind,
            hackageSignature: signature,
            fpPattern: pattern
        )
    }
}
