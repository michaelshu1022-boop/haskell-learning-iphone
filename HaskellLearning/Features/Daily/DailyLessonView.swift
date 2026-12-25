import Foundation
import SwiftUI

// MARK: - Daily Lesson Pure Value Models

/// Ordered stages inside the 5–8 minute Craft × Duolingo guided daily micro-session.
public enum DailyLessonStep: Int, CaseIterable, Identifiable, Hashable, Sendable {
    case reading = 0
    case practice = 1
    case reference = 2
    case result = 3

    public var id: Int { rawValue }

    public var stepNumber: Int { rawValue + 1 }

    public var title: String {
        switch self {
        case .reading: return "精读小节"
        case .practice: return "动手微练习"
        case .reference: return "速查对照卡"
        case .result: return "今日总结"
        }
    }

    public var shortTitle: String {
        switch self {
        case .reading: return "精读"
        case .practice: return "练习"
        case .reference: return "速查"
        case .result: return "完成"
        }
    }

    public var iconKind: DuolingoTactileIconKind {
        switch self {
        case .reading: return .reader
        case .practice: return .reduction
        case .reference: return .reference
        case .result: return .daily
        }
    }

    public var isTaskStep: Bool {
        self != .result
    }

    public var stepIdentifier: String {
        switch self {
        case .reading: return "reading"
        case .practice: return "practice"
        case .reference: return "reference"
        case .result: return "result"
        }
    }

    public static func from(stepIdentifier raw: String?) -> DailyLessonStep? {
        guard let normalized = raw?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased(),
              !normalized.isEmpty else {
            return nil
        }
        switch normalized {
        case "reading", "read":
            return .reading
        case "practice", "exercise":
            return .practice
        case "reference", "ref":
            return .reference
        case "result", "done", "complete", "completed":
            return .result
        default:
            return nil
        }
    }
}

/// Interactive practice modality for Step 2 (alternates cleanly by chapter/day and supports quick toggle).
public enum DailyPracticeKind: String, CaseIterable, Identifiable, Hashable, Sendable {
    case reduction
    case typedHole

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .reduction: return "短归约"
        case .typedHole: return "Typed Hole"
        }
    }

    public var iconKind: DuolingoTactileIconKind {
        switch self {
        case .reduction: return .reduction
        case .typedHole: return .graph
        }
    }
}

/// Inline reference card modality for optional Step 3.
public enum DailyReferenceKind: String, CaseIterable, Identifiable, Hashable, Sendable {
    case hackage
    case pattern

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .hackage: return "Hackage 签名"
        case .pattern: return "工程模式对照"
        }
    }
}

// MARK: - Honest Per-Slice Daily Pacing Metrics (5–8 Minute Budget)

public extension ChapterSection {
    /// Raw reading duration in minutes matching `scripts/verify_daily_pacing.py`
    /// (`prose_chars / 340.0 + code_lines * 0.08`).
    var dailyRawReadingMinutes: Double {
        var proseChars = (lead?.count ?? 0)
        proseChars += content.reduce(0) { $0 + $1.count }
        if let keyPoints {
            proseChars += keyPoints.reduce(0) { $0 + $1.count }
        }
        if let pitfall {
            proseChars += pitfall.title.count + pitfall.body.count
        }
        if let imperativeContrast {
            proseChars += imperativeContrast.insight.count
        }
        if let derivation {
            proseChars += derivation.steps.reduce(0) { $0 + $1.note.count }
        }

        var codeLines = 0
        if let code {
            codeLines += Self.dailyCountCodeLines(code.code)
            proseChars += code.description.count
        }
        if let extraCodes {
            for snippet in extraCodes {
                codeLines += Self.dailyCountCodeLines(snippet.code)
                proseChars += snippet.description.count
            }
        }

        return Double(proseChars) / 340.0 + Double(codeLines) * 0.08
    }

    /// Raw Step 1 duration in minutes (prose + code reading plus 0.8 min checkpoint quiz).
    var dailyRawStep1Minutes: Double {
        dailyRawReadingMinutes + 0.8
    }

    /// Honest rounded Step 1 reading + quick-quiz duration clamped to 2–5 minutes.
    var dailyEstimatedReadingMinutes: Int {
        min(max(Int(dailyRawStep1Minutes.rounded()), 2), 5)
    }

    private static func dailyCountCodeLines(_ text: String) -> Int {
        guard !text.isEmpty else { return 0 }
        var count = 0
        text.enumerateLines { _, _ in
            count += 1
        }
        return count
    }
}

public struct DailyReadingTask: Equatable, Sendable {
    public let taskId: String
    public let chapter: Chapter
    public let section: ChapterSection
    public let sectionIndex: Int
    public let totalSections: Int
    public let previewParagraphs: [String]
    public let extraParagraphs: [String]
    public let keySnippet: CodeSnippet?
    public let pitfall: PitfallCallout?
    public let derivation: SectionDerivation?
    public let imperativeContrast: ImperativeContrast?
    public let takeawayQuiz: QuizQuestion?
    public let exercise: ChapterExercise?
    public let exerciseIndex: Int?
    public let takeawayNotes: [String]

    public var quiz: QuizQuestion? { takeawayQuiz }

    public var rawEstimatedMinutes: Double {
        section.dailyRawStep1Minutes
    }

    public var estimatedMinutes: Int {
        section.dailyEstimatedReadingMinutes
    }

    public var exerciseCheckpointId: String? {
        guard let exerciseIndex else { return nil }
        return "exercise-\(chapter.id)-\(exerciseIndex)"
    }

    public init(
        taskId: String,
        chapter: Chapter,
        section: ChapterSection,
        sectionIndex: Int,
        totalSections: Int,
        previewParagraphs: [String],
        extraParagraphs: [String],
        keySnippet: CodeSnippet?,
        pitfall: PitfallCallout? = nil,
        derivation: SectionDerivation? = nil,
        imperativeContrast: ImperativeContrast? = nil,
        takeawayQuiz: QuizQuestion?,
        exercise: ChapterExercise? = nil,
        exerciseIndex: Int? = nil,
        takeawayNotes: [String]
    ) {
        self.taskId = taskId
        self.chapter = chapter
        self.section = section
        self.sectionIndex = sectionIndex
        self.totalSections = totalSections
        self.previewParagraphs = previewParagraphs
        self.extraParagraphs = extraParagraphs
        self.keySnippet = keySnippet
        self.pitfall = pitfall
        self.derivation = derivation
        self.imperativeContrast = imperativeContrast
        self.takeawayQuiz = takeawayQuiz
        self.exercise = exercise
        self.exerciseIndex = exerciseIndex
        self.takeawayNotes = takeawayNotes
    }
}

/// Preview descriptor for tomorrow's next uncompleted reading slice shown on the Result screen.
public struct DailyTomorrowSlice: Equatable, Sendable {
    public let chapter: Chapter
    public let section: ChapterSection
    public let sectionIndex: Int
    public let totalSections: Int

    public init(
        chapter: Chapter,
        section: ChapterSection,
        sectionIndex: Int,
        totalSections: Int
    ) {
        self.chapter = chapter
        self.section = section
        self.sectionIndex = sectionIndex
        self.totalSections = totalSections
    }

    /// Raw estimated total duration matching `verify_daily_pacing.py` (`read_min + 2.8`).
    public var rawEstimatedMinutes: Double {
        section.dailyRawReadingMinutes + 2.8
    }

    /// Honest rounded 5–8 minute total duration for tomorrow's micro-lesson slice.
    public var estimatedTotalMinutes: Int {
        min(max(section.dailyEstimatedReadingMinutes + 3, 5), 8)
    }
}

public struct DailyPracticeTask: Equatable, Sendable {
    public let taskId: String
    public let defaultKind: DailyPracticeKind
    public let reductionScenario: ReductionScenario?
    public let reductionVariant: ReductionVariant?
    public let typedHole: TypedHoleChallenge?

    public init(
        taskId: String,
        defaultKind: DailyPracticeKind,
        reductionScenario: ReductionScenario?,
        reductionVariant: ReductionVariant?,
        typedHole: TypedHoleChallenge?
    ) {
        self.taskId = taskId
        self.defaultKind = defaultKind
        self.reductionScenario = reductionScenario
        self.reductionVariant = reductionVariant
        self.typedHole = typedHole
    }

    public var canSwitchModality: Bool {
        reductionScenario != nil && reductionVariant != nil && typedHole != nil
    }

    public func effectiveKind(preferred: DailyPracticeKind?) -> DailyPracticeKind {
        let candidate = preferred ?? defaultKind
        switch candidate {
        case .reduction:
            if reductionScenario != nil && reductionVariant != nil { return .reduction }
            return typedHole != nil ? .typedHole : .reduction
        case .typedHole:
            if typedHole != nil { return .typedHole }
            return .reduction
        }
    }

    public var primaryTitle: String {
        switch effectiveKind(preferred: nil) {
        case .reduction:
            return reductionScenario?.shortTitle ?? reductionScenario?.title ?? "等式归约步进"
        case .typedHole:
            return typedHole?.title ?? "Typed Hole 类型推导"
        }
    }

    public var primarySubtitle: String {
        switch effectiveKind(preferred: nil) {
        case .reduction:
            let stepCount = max((reductionVariant?.steps.count ?? 1) - 1, 1)
            return "\(stepCount) 步等式归约 · \(reductionVariant?.shortLabel ?? "短路径")"
        case .typedHole:
            if let tc = typedHole?.relatedTypeclass, !tc.isEmpty {
                return "\(tc) · GHC 类型统一推导"
            }
            return "GHC Typed Hole 类型推导"
        }
    }

    public var activeIconKind: DuolingoTactileIconKind {
        effectiveKind(preferred: nil).iconKind
    }

    /// Raw estimated practice duration in minutes (`1.5` min for short <= 5-state reduction or Typed Hole, `2.5` min for longer).
    public var rawEstimatedMinutes: Double {
        switch effectiveKind(preferred: nil) {
        case .reduction:
            let stepCount = reductionVariant?.steps.count ?? 4
            return stepCount <= 5 ? 1.5 : 2.5
        case .typedHole:
            return 1.5
        }
    }

    /// Honest integer practice duration (`2` min for <= 5-state reduction or Typed Hole, `3` min for longer).
    public var estimatedMinutes: Int {
        switch effectiveKind(preferred: nil) {
        case .reduction:
            let stepCount = reductionVariant?.steps.count ?? 4
            return stepCount <= 5 ? 2 : 3
        case .typedHole:
            return 2
        }
    }
}

public struct DailyReferenceTask: Equatable, Sendable {
    public let taskId: String
    public let defaultKind: DailyReferenceKind
    public let hackageSignature: HackageSignature?
    public let fpPattern: FPPatternItem?

    public init(
        taskId: String,
        defaultKind: DailyReferenceKind,
        hackageSignature: HackageSignature?,
        fpPattern: FPPatternItem?
    ) {
        self.taskId = taskId
        self.defaultKind = defaultKind
        self.hackageSignature = hackageSignature
        self.fpPattern = fpPattern
    }

    public var canSwitchModality: Bool {
        hackageSignature != nil && fpPattern != nil
    }

    public func effectiveKind(preferred: DailyReferenceKind?) -> DailyReferenceKind {
        let candidate = preferred ?? defaultKind
        switch candidate {
        case .hackage:
            if hackageSignature != nil { return .hackage }
            return fpPattern != nil ? .pattern : .hackage
        case .pattern:
            if fpPattern != nil { return .pattern }
            return .hackage
        }
    }

    public var primaryTitle: String {
        switch effectiveKind(preferred: nil) {
        case .hackage:
            if let sig = hackageSignature {
                return "\(sig.name) · \(sig.module)"
            }
            return "核心类型签名速查"
        case .pattern:
            if let pat = fpPattern {
                return "模式 \(pat.num) · \(pat.title)"
            }
            return "工程模式对照卡"
        }
    }

    public var primarySubtitle: String {
        switch effectiveKind(preferred: nil) {
        case .hackage:
            return hackageSignature?.signature ?? "精选 Hackage 签名与用法"
        case .pattern:
            return fpPattern?.summary ?? "反模式 vs 地道纯函数式写法"
        }
    }

    public var rawEstimatedMinutes: Double { 0.5 }

    public var estimatedMinutes: Int { 1 }
}

/// Deterministic pure daily micro-lesson plan derived from `CurriculumRepository` and `AppStateStore`.
public struct DailyLessonPlan: Equatable, Sendable {
    public let dateKey: String
    public let targetChapter: Chapter
    public let readingTask: DailyReadingTask
    public let practiceTask: DailyPracticeTask
    public let referenceTask: DailyReferenceTask

    public init(
        dateKey: String,
        targetChapter: Chapter,
        readingTask: DailyReadingTask,
        practiceTask: DailyPracticeTask,
        referenceTask: DailyReferenceTask
    ) {
        self.dateKey = dateKey
        self.targetChapter = targetChapter
        self.readingTask = readingTask
        self.practiceTask = practiceTask
        self.referenceTask = referenceTask
    }

    public var chapter: Chapter { targetChapter }

    /// Raw estimated session minutes (`read_min + 0.8 quiz + practice + 0.5 ref`), matching `verify_daily_pacing.py`.
    public var rawEstimatedMinutes: Double {
        readingTask.rawEstimatedMinutes + practiceTask.rawEstimatedMinutes + referenceTask.rawEstimatedMinutes
    }

    /// Honest rounded 5–8 minute total daily session estimate derived from the three active steps.
    public var estimatedTotalMinutes: Int {
        min(
            max(
                readingTask.estimatedMinutes + practiceTask.estimatedMinutes + referenceTask.estimatedMinutes,
                5
            ),
            8
        )
    }

    public var allTaskIds: [String] {
        [readingTask.taskId, practiceTask.taskId, referenceTask.taskId]
    }

    public func taskId(for step: DailyLessonStep) -> String? {
        switch step {
        case .reading: return readingTask.taskId
        case .practice: return practiceTask.taskId
        case .reference: return referenceTask.taskId
        case .result: return nil
        }
    }

    public func firstUnfinishedStep(completedTaskIds: Set<String>) -> DailyLessonStep {
        if !completedTaskIds.contains(readingTask.taskId) {
            return .reading
        }
        if !completedTaskIds.contains(practiceTask.taskId) {
            return .practice
        }
        if !completedTaskIds.contains(referenceTask.taskId) {
            return .reference
        }
        return .result
    }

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
        let todayCompleted = store.todayCompletedTaskIds(now: now)

        // 1. Resolve target chapter deterministically
        let chapter = resolveTargetChapter(
            repository: repository,
            store: store,
            preferredChapterId: preferredChapterId,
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

        if let currentIdx = currentSections.firstIndex(where: { $0.id == currentSectionId }) {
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
        for offset in 1...chapters.count {
            let candidate = chapters[(startChapterIdx + offset) % chapters.count]
            guard !candidate.sections.isEmpty else { continue }
            if let uncompletedIdx = candidate.sections.firstIndex(where: {
                !store.isSectionCompleted(chapterId: candidate.id, sectionId: $0.id)
            }) {
                return DailyTomorrowSlice(
                    chapter: candidate,
                    section: candidate.sections[uncompletedIdx],
                    sectionIndex: uncompletedIdx + 1,
                    totalSections: candidate.sections.count
                )
            }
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

    @MainActor
    private static func resolveTargetChapter(
        repository: CurriculumRepository,
        store: AppStateStore,
        preferredChapterId: Int?,
        todayCompleted: Set<String>,
        daySeed: Int
    ) -> Chapter {
        if let preferredChapterId, let explicit = repository.chapter(id: preferredChapterId) {
            return explicit
        }

        // Prefer the active chapter if it isn't fully completed yet or already has a completed task today.
        if let active = repository.chapter(id: store.activeChapterId) {
            let legacyPrefix = "::ch\(active.id)"
            let canonicalReadPrefix = "daily-read-\(active.id)-"
            let hasTodayProgress = todayCompleted.contains {
                $0.contains(legacyPrefix) || $0.hasPrefix(canonicalReadPrefix)
            }
            let hasUnfinishedSection = active.sections.contains {
                !store.isSectionCompleted(chapterId: active.id, sectionId: $0.id)
            }
            if hasTodayProgress || (!store.isChapterCompleted(active.id) && hasUnfinishedSection) {
                return active
            }
        }

        // Next, find the earliest chapter not yet marked completed.
        if let nextUnfinished = repository.chapters.first(where: { ch in
            !store.isChapterCompleted(ch.id)
        }) {
            return nextUnfinished
        }

        // If all 20 chapters are completed, rotate cleanly across the 20 chapters by day of year.
        let idx = abs(daySeed - 1) % repository.chapters.count
        return repository.chapters[idx]
    }

    @MainActor
    private static func buildReadingTask(
        chapter: Chapter,
        store: AppStateStore,
        todayCompleted: Set<String>,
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

// MARK: - Active Session Launch Sheet Payload

private struct DailySessionPresentation: Identifiable, Equatable {
    let id: UUID
    let initialStep: DailyLessonStep
    let preferredChapterId: Int?

    init(
        id: UUID = UUID(),
        initialStep: DailyLessonStep,
        preferredChapterId: Int?
    ) {
        self.id = id
        self.initialStep = initialStep
        self.preferredChapterId = preferredChapterId
    }
}

// MARK: - Daily Lesson Home View (Mobile Learning Hub)

public struct DailyLessonHomeView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    public let launchRequest: DailyLessonLaunchRequest?
    public let onConsumeLaunchRequest: (UUID) -> Void
    public let onOpenChapterInReader: (Int, String?) -> Void
    public let onOpenStudioTab: (AppMode) -> Void

    @State private var selectedChapterOverride: Int? = nil
    @State private var activeSession: DailySessionPresentation? = nil
    @State private var activeSessionStep: DailyLessonStep? = nil
    @State private var showReviewSheet: Bool = false
    @State private var activeReviewCardId: String? = nil
    @State private var activeReviewChapterId: Int? = nil
    @State private var lastHandledLaunchRequestId: UUID? = nil

    public init(
        launchRequest: DailyLessonLaunchRequest? = nil,
        onConsumeLaunchRequest: @escaping (UUID) -> Void = { _ in },
        onOpenChapterInReader: @escaping (Int, String?) -> Void = { _, _ in },
        onOpenStudioTab: @escaping (AppMode) -> Void = { _ in }
    ) {
        self.launchRequest = launchRequest
        self.onConsumeLaunchRequest = onConsumeLaunchRequest
        self.onOpenChapterInReader = onOpenChapterInReader
        self.onOpenStudioTab = onOpenStudioTab
    }

    private var isRegularWidth: Bool {
        horizontalSizeClass == .regular
    }

    private var isCompactLandscape: Bool {
        !isRegularWidth && verticalSizeClass == .compact
    }

    private var activePlan: DailyLessonPlan? {
        DailyLessonPlan.build(
            repository: repository,
            store: store,
            preferredChapterId: selectedChapterOverride
        )
    }

    private var todayCompletedIds: Set<String> {
        store.todayCompletedTaskIds()
    }

    private var dailyPrimaryInk: Color {
        Color(hex: 0x3A2400)
    }

    private var compactReviewPresented: Binding<Bool> {
        Binding(
            get: { showReviewSheet && !isRegularWidth },
            set: { presented in
                if !presented {
                    showReviewSheet = false
                    activeReviewCardId = nil
                    activeReviewChapterId = nil
                }
            }
        )
    }

    private var regularReviewPresented: Binding<Bool> {
        Binding(
            get: { showReviewSheet && isRegularWidth },
            set: { presented in
                if !presented {
                    showReviewSheet = false
                    activeReviewCardId = nil
                    activeReviewChapterId = nil
                }
            }
        )
    }

    public var body: some View {
        Group {
            if let plan = activePlan {
                homeScrollContent(plan: plan)
            } else {
                loadingPlaceholder
            }
        }
        .background(palette.canvas.ignoresSafeArea())
        .task {
            await repository.ensureCoreSecondaryLoaded()
            handleLaunchRequestIfNeeded(launchRequest)
        }
        .onAppear {
            handleLaunchRequestIfNeeded(launchRequest)
        }
        .onChange(of: repository.isCoreLoaded) { _, loaded in
            if loaded {
                handleLaunchRequestIfNeeded(launchRequest)
            }
        }
        .onChange(of: launchRequest?.id) { _, _ in
            handleLaunchRequestIfNeeded(launchRequest)
        }
        .fullScreenCover(item: $activeSession) { presentation in
            if let sessionPlan = DailyLessonPlan.build(
                repository: repository,
                store: store,
                preferredChapterId: presentation.preferredChapterId ?? selectedChapterOverride
            ) {
                DailyLessonSessionView(
                    plan: sessionPlan,
                    initialStep: presentation.initialStep,
                    onClose: {
                        activeSession = nil
                        activeSessionStep = nil
                    },
                    onOpenChapterInReader: { chapterId, sectionId in
                        activeSession = nil
                        activeSessionStep = nil
                        onOpenChapterInReader(chapterId, sectionId)
                    },
                    onOpenStudioTab: { mode in
                        activeSession = nil
                        activeSessionStep = nil
                        onOpenStudioTab(mode)
                    },
                    onStepChanged: { step in
                        activeSessionStep = step
                    }
                )
                .environment(store)
                .environment(repository)
                .environment(\.editorialPalette, palette)
                .environment(\.studioFontScale, fontScale)
                .preferredColorScheme(store.readerAppearance.preferredColorScheme)
                .tint(palette.accent)
            }
        }
        .fullScreenCover(isPresented: compactReviewPresented) {
            reviewPresentationContent
        }
        .sheet(isPresented: regularReviewPresented) {
            reviewPresentationContent
                .presentationDragIndicator(.visible)
        }
    }

    private var reviewPresentationContent: some View {
        DailyReviewView(
            preferredChapterId: activeReviewChapterId ?? activePlan?.targetChapter.id,
            preferredCardId: activeReviewCardId,
            onOpenChapterInReader: { chapterId in
                showReviewSheet = false
                activeReviewCardId = nil
                onOpenChapterInReader(chapterId, nil)
            },
            onDismiss: {
                showReviewSheet = false
                activeReviewCardId = nil
            }
        )
        .environment(store)
        .environment(repository)
        .environment(\.editorialPalette, palette)
        .environment(\.studioFontScale, fontScale)
        .preferredColorScheme(store.readerAppearance.preferredColorScheme)
        .tint(palette.accent)
    }

    private var loadingPlaceholder: some View {
        VStack(spacing: 14) {
            DuolingoTactileIconView(kind: .daily, isActive: true, isDark: palette.isDark, size: 48)
            Text("围巾袋熊正在给你摆今日日课…")
                .font(EditorialFonts.scaledCardTitle(fontScale))
                .foregroundStyle(palette.secondaryInk)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func homeScrollContent(plan: DailyLessonPlan) -> some View {
        let completedSet = todayCompletedIds
        let completedCount = store.todayCompletedCount(among: plan.allTaskIds)
        let firstUnfinished = plan.firstUnfinishedStep(completedTaskIds: completedSet)

        return VStack(spacing: 0) {
            ScrollView {
                Group {
                    if isCompactLandscape {
                        HStack(alignment: .top, spacing: 12) {
                            VStack(alignment: .leading, spacing: 10) {
                                homeHeader(plan: plan, compactLandscape: true)

                                todayProgressCard(
                                    plan: plan,
                                    completedCount: completedCount,
                                    compactLandscape: true
                                )
                            }
                            .frame(maxWidth: .infinity, alignment: .topLeading)

                            VStack(alignment: .leading, spacing: 10) {
                                reviewEntryCard(plan: plan, compactLandscape: true)

                                todayPathSection(
                                    plan: plan,
                                    completedSet: completedSet,
                                    firstUnfinished: firstUnfinished,
                                    compactLandscape: true
                                )

                                studioQuickLinksCard(plan: plan)
                            }
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                        }
                        .padding(.horizontal, 14)
                        .padding(.top, 8)
                        .padding(.bottom, 24)
                    } else {
                        VStack(alignment: .leading, spacing: 12) {
                            homeHeader(plan: plan, compactLandscape: false)

                            todayProgressCard(
                                plan: plan,
                                completedCount: completedCount,
                                compactLandscape: false
                            )

                            reviewEntryCard(plan: plan, compactLandscape: false)

                            todayPathSection(
                                plan: plan,
                                completedSet: completedSet,
                                firstUnfinished: firstUnfinished,
                                compactLandscape: false
                            )

                            studioQuickLinksCard(plan: plan)
                        }
                        .dailyAdaptiveColumn(isRegular: isRegularWidth)
                        .padding(.horizontal, 16)
                        .padding(.top, 10)
                        .padding(.bottom, 28)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()

            // Pinned primary CTA bar strictly below the clipped ScrollView and above CompactDuolingoTabBar
            VStack(spacing: 0) {
                HairlineDivider(structural: true)

                primaryDailyCTAButton(
                    plan: plan,
                    completedCount: completedCount,
                    firstUnfinished: firstUnfinished,
                    compactLandscape: isCompactLandscape
                )
                .dailyAdaptiveColumn(isRegular: isRegularWidth)
                .padding(.horizontal, isCompactLandscape ? 14 : 16)
                .padding(.vertical, isCompactLandscape ? 6 : 8)
            }
            .fixedSize(horizontal: false, vertical: true)
            .background(palette.elevatedSurface)
            .zIndex(2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func homeHeader(plan: DailyLessonPlan, compactLandscape: Bool) -> some View {
        HStack(alignment: .center, spacing: compactLandscape ? 10 : 12) {
            DuolingoTactileIconView(
                kind: .daily,
                isActive: true,
                isDark: palette.isDark,
                size: compactLandscape ? 34 : 40
            )

            VStack(alignment: .leading, spacing: 2) {
                Text("今日微课 · 约 \(plan.estimatedTotalMinutes) 分钟")
                    .font(
                        EditorialFonts.scaled(
                            compactLandscape ? 10.5 : 11.5,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        )
                    )
                    .monospacedDigit()
                    .foregroundStyle(DuolingoTactileIconKind.daily.foregroundAccent(isDark: palette.isDark))
                    .lineLimit(1)

                Text("第 \(plan.targetChapter.formattedNumber) 章 · \(plan.targetChapter.title)")
                    .font(
                        EditorialFonts.scaled(
                            compactLandscape ? 16 : 18.5,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .bold, bold: .bold),
                            design: .serif,
                            scale: fontScale
                        )
                    )
                    .foregroundStyle(palette.ink)
                    .lineLimit(compactLandscape ? 1 : 2)
                    .fixedSize(horizontal: false, vertical: !compactLandscape)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            chapterPickerMenu(currentChapter: plan.targetChapter)
        }
    }

    private func chapterPickerMenu(currentChapter: Chapter) -> some View {
        Menu {
            if selectedChapterOverride != nil {
                Button("恢复推荐章节") {
                    StudioHaptics.selection()
                    selectedChapterOverride = nil
                }
                Divider()
            }
            ForEach(repository.chapters) { chapter in
                Button {
                    StudioHaptics.selection()
                    selectedChapterOverride = chapter.id
                } label: {
                    let doneMark = store.isChapterCompleted(chapter.id) ? " ✓" : ""
                    Text("第 \(chapter.formattedNumber) 章 · \(chapter.title)\(doneMark)")
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text("换章")
                    .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption2.weight(.semibold))
            }
            .foregroundStyle(palette.secondaryInk)
            .padding(.horizontal, 10)
            .frame(minHeight: EditorialMetrics.minTapTarget)
            .background(
                Capsule(style: .continuous)
                    .fill(palette.folio)
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(palette.hairline, lineWidth: 0.75)
                    )
            )
            .contentShape(Rectangle())
        }
        .accessibilityLabel("切换今日日课章节，当前第 \(currentChapter.formattedNumber) 章")
        .accessibilityIdentifier("dailyChapterPickerButton")
    }

    private func todayProgressCard(
        plan: DailyLessonPlan,
        completedCount: Int,
        compactLandscape: Bool = false
    ) -> some View {
        let fraction = CGFloat(min(max(completedCount, 0), 3)) / 3.0
        let streakDays = store.currentStudyStreakDays
        let rhythmDays = store.recentSevenDayRhythm()
        let progressSpring = EditorialMotion.resolve(
            .spring(response: 0.42, dampingFraction: 0.78),
            reduceMotion: reduceMotion
        )
        let statusLine = CompanionVoice.dailyGreeting(
            streakDays: streakDays,
            completedSteps: completedCount,
            totalSteps: 3,
            chapterId: plan.targetChapter.id
        )

        return VStack(alignment: .leading, spacing: compactLandscape ? 7 : 9) {
            HStack(alignment: .center, spacing: compactLandscape ? 10 : 12) {
                // Circular tactile progress ring
                ZStack {
                    Circle()
                        .stroke(
                            palette.isDark ? Color.white.opacity(0.10) : palette.hairline.opacity(0.9),
                            lineWidth: compactLandscape ? 5.5 : 6.0
                        )

                    Circle()
                        .trim(from: 0, to: max(fraction, 0.03))
                        .stroke(
                            completedCount >= 3
                                ? palette.jade
                                : DuolingoTactileIconKind.daily.faceColor,
                            style: StrokeStyle(lineWidth: compactLandscape ? 5.5 : 6.0, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .animation(progressSpring, value: fraction)

                    VStack(spacing: 0) {
                        Text("\(completedCount)/3")
                            .font(EditorialFonts.scaledCode(compactLandscape ? 12 : 13, weight: .bold, scale: fontScale).monospacedDigit())
                            .foregroundStyle(palette.ink)
                            .contentTransition(.numericText())
                            .animation(progressSpring, value: completedCount)
                    }
                }
                .frame(width: compactLandscape ? 42 : 48, height: compactLandscape ? 42 : 48)
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text("今日 \(completedCount) / 3 项")
                            .font(
                                EditorialFonts.scaled(
                                    compactLandscape ? 14.5 : 15.5,
                                    weight: EditorialFonts.weight(for: legibilityWeight, regular: .bold, bold: .bold),
                                    scale: fontScale
                                )
                            )
                            .foregroundStyle(palette.ink)
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .animation(progressSpring, value: completedCount)

                        if completedCount >= 3 {
                            Text("全通关")
                                .font(EditorialFonts.scaled(10.5, weight: .bold, scale: fontScale))
                                .foregroundStyle(palette.jade)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(palette.jadeTint)
                                )
                        }

                        Spacer(minLength: 4)
                    }

                    Text(statusLine)
                        .font(EditorialFonts.scaled(compactLandscape ? 11.5 : 12.5, scale: fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .lineLimit(compactLandscape ? 1 : 2)
                        .fixedSize(horizontal: false, vertical: !compactLandscape)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            // Sleek Duolingo tactile progress bar
            DailyProgressPillBar(
                progress: fraction,
                isComplete: completedCount >= 3
            )

            // Calm streak chip paired directly with the light 7-day rhythm strip (Zero XP / Zero Leagues)
            HStack(alignment: .center, spacing: 8) {
                studyStreakChip(days: streakDays)
                Spacer(minLength: 4)
                StudySevenDayRhythmStrip(days: rhythmDays, compact: compactLandscape)
            }

            HairlineDivider()

            // 20-Chapter Mastery Color-Dot Matrix (Zero XP / Zero Leagues)
            DailyChapterMasteryMatrixView(
                chapters: repository.chapters,
                activeChapterId: plan.targetChapter.id,
                completedChapterIds: store.completedChapterIds,
                bookmarkedChapterIds: store.bookmarkedChapterIds,
                completedSectionKeys: store.completedSectionKeys,
                isCompactLandscape: compactLandscape,
                onSelectChapter: { chapterId in
                    StudioHaptics.selection()
                    selectedChapterOverride = chapterId
                }
            )
        }
        .padding(compactLandscape ? 10 : 12)
        .craftTactileCard(
            palette: palette,
            cornerRadius: StudioRadius.lg,
            bevelColor: DuolingoTactileIconKind.daily.lipColor.opacity(palette.isDark ? 0.36 : 0.24)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dailyProgressCard")
    }

    private func studyStreakChip(days: Int) -> some View {
        let isActiveStreak = days > 0
        let label = isActiveStreak ? "连学 \(days) 天" : "开启第 1 天"
        let iconName = isActiveStreak ? "sparkles" : "calendar"

        return HStack(spacing: 4) {
            Image(systemName: iconName)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(
                    isActiveStreak
                        ? DuolingoTactileIconKind.daily.foregroundAccent(isDark: palette.isDark)
                        : palette.secondaryInk
                )
                .accessibilityHidden(true)

            Text(label)
                .font(EditorialFonts.scaled(11, weight: .semibold, scale: fontScale).monospacedDigit())
                .foregroundStyle(
                    isActiveStreak
                        ? DuolingoTactileIconKind.daily.foregroundAccent(isDark: palette.isDark)
                        : palette.secondaryInk
                )
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background(
            Capsule(style: .continuous)
                .fill(
                    isActiveStreak
                        ? DuolingoTactileIconKind.daily.tintFill(isDark: palette.isDark)
                        : palette.folio
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(
                            isActiveStreak
                                ? DuolingoTactileIconKind.daily.lipColor.opacity(palette.isDark ? 0.42 : 0.28)
                                : palette.hairline,
                            lineWidth: 0.75
                        )
                )
        )
        .accessibilityLabel(label)
        .accessibilityIdentifier("dailyStudyStreakChip")
    }

    private func reviewEntryCard(plan: DailyLessonPlan, compactLandscape: Bool = false) -> some View {
        let reviewSnapshot = store.dailyReviewSnapshot(
            chapters: repository.chapters,
            flashcards: repository.flashcards,
            preferredChapterId: plan.targetChapter.id
        )
        let dueCount = reviewSnapshot.flashcardCount
        let unmasteredCount = reviewSnapshot.checkpointCount
        let hasItems = reviewSnapshot.totalCount > 0

        return HStack(alignment: .center, spacing: compactLandscape ? 10 : 12) {
            DuolingoTactileIconView(
                kind: .reduction,
                isActive: hasItems,
                isDark: palette.isDark,
                size: compactLandscape ? 32 : 34
            )

            VStack(alignment: .leading, spacing: 2.5) {
                HStack(spacing: 6) {
                    Text("概念复习")
                        .font(
                            EditorialFonts.scaled(
                                compactLandscape ? 14 : 15,
                                weight: EditorialFonts.weight(for: legibilityWeight, regular: .bold, bold: .bold),
                                scale: fontScale
                            )
                        )
                        .foregroundStyle(palette.ink)

                    Text("间隔记忆")
                        .font(EditorialFonts.scaled(10.5, weight: .semibold, scale: fontScale))
                        .foregroundStyle(DuolingoTactileIconKind.reduction.foregroundAccent(isDark: palette.isDark))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            Capsule(style: .continuous)
                                .fill(DuolingoTactileIconKind.reduction.tintFill(isDark: palette.isDark))
                        )
                }

                Text(
                    hasItems
                        ? "到期闪卡 \(dueCount) 张 · 待巩固检查点 \(unmasteredCount) 道"
                        : "眼下 0 张到期！随时点进来热身几张"
                )
                    .font(EditorialFonts.scaled(compactLandscape ? 11.5 : 12.5, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                StudioHaptics.impact()
                activeReviewCardId = nil
                activeReviewChapterId = plan.targetChapter.id
                showReviewSheet = true
            } label: {
                Text(hasItems ? "走，去刷卡" : "随便刷几张")
                    .font(EditorialFonts.scaled(12.5, weight: .bold, scale: fontScale))
                    .lineLimit(1)
            }
            .buttonStyle(
                DuolingoTactileButtonStyle(
                    kind: .reduction,
                    foregroundColor: .white,
                    cornerRadius: 11,
                    lipHeight: 2.5,
                    compact: true
                )
            )
            .accessibilityIdentifier("dailyReviewEntryButton")
        }
        .padding(compactLandscape ? 11 : 12)
        .craftTactileCard(
            palette: palette,
            cornerRadius: StudioRadius.md,
            bevelColor: DuolingoTactileIconKind.reduction.lipColor.opacity(palette.isDark ? 0.32 : 0.20)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dailyReviewEntryCard")
    }

    private func todayPathSection(
        plan: DailyLessonPlan,
        completedSet: Set<String>,
        firstUnfinished: DailyLessonStep,
        compactLandscape: Bool = false
    ) -> some View {
        let step1Done = completedSet.contains(plan.readingTask.taskId)
        let step2Done = completedSet.contains(plan.practiceTask.taskId)
        let step3Done = completedSet.contains(plan.referenceTask.taskId)

        return VStack(alignment: .leading, spacing: 8) {
            EditorialSectionHeader(title: "今日三步小闯关")

            VStack(spacing: 8) {
                dailyPathRowCard(
                    stepNumber: 1,
                    eyebrow: "精读切片 · 约 \(plan.readingTask.estimatedMinutes) 分钟",
                    title: plan.readingTask.section.heading,
                    subtitle: "第 \(plan.targetChapter.formattedNumber) 章第 \(plan.readingTask.sectionIndex)/\(plan.readingTask.totalSections) 节 · 含随堂要点检查",
                    iconKind: .reader,
                    isCompleted: step1Done,
                    isCurrentFocus: firstUnfinished == .reading,
                    compactLandscape: compactLandscape,
                    accessibilityId: "dailyTaskCard_reading"
                ) {
                    launchSession(at: .reading, chapterId: plan.targetChapter.id)
                }

                dailyPathRowCard(
                    stepNumber: 2,
                    eyebrow: "动手微练习 · 约 \(plan.practiceTask.estimatedMinutes) 分钟",
                    title: plan.practiceTask.primaryTitle,
                    subtitle: plan.practiceTask.primarySubtitle,
                    iconKind: plan.practiceTask.activeIconKind,
                    isCompleted: step2Done,
                    isCurrentFocus: firstUnfinished == .practice,
                    compactLandscape: compactLandscape,
                    accessibilityId: "dailyTaskCard_practice"
                ) {
                    launchSession(at: .practice, chapterId: plan.targetChapter.id)
                }

                dailyPathRowCard(
                    stepNumber: 3,
                    eyebrow: "速查对照卡（可选）· 约 \(plan.referenceTask.estimatedMinutes) 分钟",
                    title: plan.referenceTask.primaryTitle,
                    subtitle: plan.referenceTask.primarySubtitle,
                    iconKind: .reference,
                    isCompleted: step3Done,
                    isCurrentFocus: firstUnfinished == .reference,
                    compactLandscape: compactLandscape,
                    accessibilityId: "dailyTaskCard_reference"
                ) {
                    launchSession(at: .reference, chapterId: plan.targetChapter.id)
                }
            }
        }
    }

    private func dailyPathRowCard(
        stepNumber: Int,
        eyebrow: String,
        title: String,
        subtitle: String,
        iconKind: DuolingoTactileIconKind,
        isCompleted: Bool,
        isCurrentFocus: Bool,
        compactLandscape: Bool = false,
        accessibilityId: String,
        action: @escaping () -> Void
    ) -> some View {
        let bevel: Color? = {
            if isCompleted {
                return palette.jade.opacity(palette.isDark ? 0.36 : 0.24)
            }
            if isCurrentFocus {
                return iconKind.lipColor.opacity(palette.isDark ? 0.42 : 0.28)
            }
            return nil
        }()

        return Button {
            StudioHaptics.impact()
            action()
        } label: {
            HStack(alignment: .center, spacing: compactLandscape ? 10 : 12) {
                DuolingoTactileIconView(
                    kind: iconKind,
                    isActive: isCompleted || isCurrentFocus,
                    isDark: palette.isDark,
                    size: compactLandscape ? 32 : 34
                )

                VStack(alignment: .leading, spacing: 2.5) {
                    HStack(spacing: 6) {
                        Text("步骤 \(stepNumber)")
                            .font(EditorialFonts.scaledCode(10.5, weight: .bold, scale: fontScale).monospacedDigit())
                            .foregroundStyle(isCompleted ? palette.jade : iconKind.foregroundAccent(isDark: palette.isDark))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(isCompleted ? palette.jadeTint : iconKind.tintFill(isDark: palette.isDark))
                            )

                        Text(eyebrow)
                            .font(EditorialFonts.scaled(11, weight: .medium, scale: fontScale))
                            .foregroundStyle(palette.mutedInk)
                            .lineLimit(1)
                    }

                    EditorialInlineText(
                        title,
                        font: EditorialFonts.scaled(
                            compactLandscape ? 14 : 14.5,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        ),
                        color: palette.ink,
                        codePointSize: 13,
                        lineSpacing: 1.5,
                        lineLimit: 1,
                        showCodeBackground: false
                    )

                    Text(subtitle)
                        .font(EditorialFonts.scaled(12, scale: fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if isCompleted {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(palette.jade)
                        .accessibilityHidden(true)
                } else {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(isCurrentFocus ? iconKind.foregroundAccent(isDark: palette.isDark) : palette.mutedInk)
                        .accessibilityHidden(true)
                }
            }
            .padding(compactLandscape ? 10 : 12)
            .frame(minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
            .craftTactileCard(
                palette: palette,
                cornerRadius: StudioRadius.md,
                bevelColor: bevel
            )
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.985, pressedOpacity: 0.94))
        .accessibilityLabel("步骤 \(stepNumber)，\(title)，\(isCompleted ? "已完成" : "待开始")")
        .accessibilityIdentifier(accessibilityId)
    }

    private func primaryDailyCTAButton(
        plan: DailyLessonPlan,
        completedCount: Int,
        firstUnfinished: DailyLessonStep,
        compactLandscape: Bool = false
    ) -> some View {
        let ctaTitle = CompanionVoice.dailyPrimaryCTA(
            completedSteps: completedCount,
            totalSteps: 3
        )

        return Button {
            StudioHaptics.impact()
            launchSession(at: firstUnfinished, chapterId: plan.targetChapter.id)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: completedCount >= 3 ? "checkmark.seal.fill" : "play.fill")
                    .font(.subheadline.weight(.bold))
                    .accessibilityHidden(true)
                Text(ctaTitle)
                    .font(
                        EditorialFonts.scaled(
                            compactLandscape ? 14.5 : 15.5,
                            weight: .bold,
                            scale: fontScale
                        )
                    )
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(
            DuolingoTactileButtonStyle(
                kind: .daily,
                foregroundColor: dailyPrimaryInk,
                cornerRadius: compactLandscape ? 12 : 14,
                lipHeight: compactLandscape ? 2.5 : 3.5,
                compact: compactLandscape
            )
        )
        .accessibilityIdentifier("dailyPrimaryCTAButton")
    }

    private func studioQuickLinksCard(plan: DailyLessonPlan) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("想逛远点？去完整工坊")
                .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
                .foregroundStyle(palette.mutedInk)

            HStack(spacing: 8) {
                studioQuickLinkChip(
                    title: "精读本章",
                    iconKind: .reader,
                    accessibilityId: "dailyOpenFullReader"
                ) {
                    onOpenChapterInReader(plan.targetChapter.id, plan.readingTask.section.id)
                }

                studioQuickLinkChip(
                    title: "归约工坊",
                    iconKind: .reduction,
                    accessibilityId: "dailyOpenFullReduction"
                ) {
                    if let scenario = plan.practiceTask.reductionScenario {
                        store.jumpToReduction(scenario.id)
                    }
                    onOpenStudioTab(.reduction)
                }

                studioQuickLinkChip(
                    title: "类型图谱",
                    iconKind: .graph,
                    accessibilityId: "dailyOpenFullTypeclass"
                ) {
                    onOpenStudioTab(.typeclass)
                }
            }
        }
        .padding(.top, 2)
    }

    private func studioQuickLinkChip(
        title: String,
        iconKind: DuolingoTactileIconKind,
        accessibilityId: String,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            StudioHaptics.selection()
            action()
        } label: {
            HStack(spacing: 6) {
                DuolingoTactileIconView(
                    kind: iconKind,
                    isActive: true,
                    isDark: palette.isDark,
                    size: 20
                )
                Text(title)
                    .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
            .padding(.horizontal, 8)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(palette.folio)
                    .overlay(
                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                            .strokeBorder(palette.hairline, lineWidth: 0.75)
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.97, pressedOpacity: 0.88))
        .accessibilityIdentifier(accessibilityId)
    }

    private func launchSession(at step: DailyLessonStep, chapterId: Int) {
        activeSessionStep = step
        activeSession = DailySessionPresentation(
            initialStep: step,
            preferredChapterId: chapterId
        )
    }

    private func handleLaunchRequestIfNeeded(_ request: DailyLessonLaunchRequest?) {
        guard let request, repository.isCoreLoaded else { return }
        guard lastHandledLaunchRequestId != request.id else { return }
        lastHandledLaunchRequestId = request.id
        if let preferred = request.preferredChapterId {
            selectedChapterOverride = preferred
        }

        let normalizedCardId: String? = {
            guard let raw = request.preferredCardId?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !raw.isEmpty else {
                return nil
            }
            return raw
        }()

        if request.openReviewDirectly || normalizedCardId != nil {
            let hadActiveSession = activeSession != nil
            activeSession = nil
            activeSessionStep = nil
            activeReviewChapterId = request.preferredChapterId ?? selectedChapterOverride ?? activePlan?.targetChapter.id
            activeReviewCardId = normalizedCardId
            onConsumeLaunchRequest(request.id)
            if hadActiveSession {
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 350_000_000)
                    showReviewSheet = true
                }
            } else {
                showReviewSheet = true
            }
            return
        }

        if let plan = DailyLessonPlan.build(
            repository: repository,
            store: store,
            preferredChapterId: request.preferredChapterId ?? selectedChapterOverride
        ) {
            let requestedStep = DailyLessonStep.from(stepIdentifier: request.preferredStep)
            let targetStep = requestedStep ?? plan.firstUnfinishedStep(completedTaskIds: store.todayCompletedTaskIds())
            let hadReviewSheet = showReviewSheet
            showReviewSheet = false
            activeReviewCardId = nil
            activeReviewChapterId = nil

            let alreadyShowingSameTarget =
                activeSession != nil &&
                activeSession?.preferredChapterId == plan.targetChapter.id &&
                (activeSessionStep ?? activeSession?.initialStep) == targetStep

            if !alreadyShowingSameTarget {
                if hadReviewSheet {
                    Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 350_000_000)
                        launchSession(at: targetStep, chapterId: plan.targetChapter.id)
                    }
                } else {
                    launchSession(at: targetStep, chapterId: plan.targetChapter.id)
                }
            }
        }
        onConsumeLaunchRequest(request.id)
    }
}

// MARK: - Guided Daily Micro-Session View

public struct DailyLessonSessionView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    public let plan: DailyLessonPlan
    public let initialStep: DailyLessonStep
    public let onClose: () -> Void
    public let onOpenChapterInReader: (Int, String?) -> Void
    public let onOpenStudioTab: (AppMode) -> Void
    public let onStepChanged: ((DailyLessonStep) -> Void)?

    @State private var currentStep: DailyLessonStep
    @State private var celebrationPresented: Bool = false
    @State private var celebrationKind: StudioCelebrationKind = .verification
    @State private var celebrationTitle: String = ""
    @State private var celebrationSubtitle: String? = nil
    @State private var showReviewInSession: Bool = false
    @State private var showChapterCompletionPrompt: Bool = false
    @State private var didFinishDailyLiveActivity: Bool = false

    public init(
        plan: DailyLessonPlan,
        initialStep: DailyLessonStep = .reading,
        onClose: @escaping () -> Void,
        onOpenChapterInReader: @escaping (Int, String?) -> Void,
        onOpenStudioTab: @escaping (AppMode) -> Void,
        onStepChanged: ((DailyLessonStep) -> Void)? = nil
    ) {
        self.plan = plan
        self.initialStep = initialStep
        self.onClose = onClose
        self.onOpenChapterInReader = onOpenChapterInReader
        self.onOpenStudioTab = onOpenStudioTab
        self.onStepChanged = onStepChanged
        self._currentStep = State(initialValue: initialStep)
    }

    private var isRegularWidth: Bool {
        horizontalSizeClass == .regular
    }

    private var compactSessionReviewPresented: Binding<Bool> {
        Binding(
            get: { showReviewInSession && !isRegularWidth },
            set: { presented in
                if !presented { showReviewInSession = false }
            }
        )
    }

    private var regularSessionReviewPresented: Binding<Bool> {
        Binding(
            get: { showReviewInSession && isRegularWidth },
            set: { presented in
                if !presented { showReviewInSession = false }
            }
        )
    }

    private var areAllChapterSectionsCompleted: Bool {
        let allIds = plan.targetChapter.sections.map(\.id)
        guard !allIds.isEmpty else { return false }
        return store.completedSectionCount(for: plan.targetChapter.id, sectionIds: allIds) >= allIds.count
    }

    public var body: some View {
        VStack(spacing: 0) {
            sessionTopBar

            HairlineDivider()

            if showChapterCompletionPrompt && currentStep != .result && !store.isChapterCompleted(plan.targetChapter.id) {
                chapterCompletionPromptBanner
                HairlineDivider()
            }

            Group {
                switch currentStep {
                case .reading:
                    DailyReadingStepView(
                        task: plan.readingTask,
                        onOpenInReader: {
                            onOpenChapterInReader(plan.targetChapter.id, plan.readingTask.section.id)
                        },
                        onCelebration: { kind, title, subtitle in
                            triggerCelebration(kind: kind, title: title, subtitle: subtitle)
                        },
                        onComplete: {
                            store.markSectionCompleted(
                                chapterId: plan.targetChapter.id,
                                sectionId: plan.readingTask.section.id
                            )
                            store.markDailyTaskCompleted(plan.readingTask.taskId)
                            let autoCompletedChapter = store.syncChapterCompletionIfAllSectionsCompleted(
                                chapterId: plan.targetChapter.id,
                                chapterTitle: plan.targetChapter.title,
                                sectionIds: plan.targetChapter.sections.map(\.id)
                            )
                            if autoCompletedChapter {
                                showChapterCompletionPrompt = false
                                let completeToast = CompanionVoice.chapterCompleteToast(
                                    chapterNumber: plan.targetChapter.formattedNumber
                                )
                                triggerCelebration(
                                    kind: .chapterComplete,
                                    title: "第 \(plan.targetChapter.formattedNumber) 章通关！",
                                    subtitle: plan.targetChapter.title
                                )
                                store.showHud(
                                    icon: "checkmark.seal.fill",
                                    message: completeToast,
                                    badge: "通关",
                                    tone: .jade
                                )
                            } else {
                                if areAllChapterSectionsCompleted && !store.isChapterCompleted(plan.targetChapter.id) {
                                    showChapterCompletionPrompt = true
                                }
                                let sectionToast = CompanionVoice.sectionCheckedToast(key: plan.readingTask.taskId)
                                triggerCelebration(
                                    kind: .verification,
                                    title: "精读切片拿下！",
                                    subtitle: "第 \(plan.targetChapter.formattedNumber) 章进度已同步"
                                )
                                store.showHud(
                                    icon: "checkmark.circle.fill",
                                    message: sectionToast,
                                    badge: "1/3",
                                    tone: .jade
                                )
                            }
                            advanceStep(to: .practice)
                        }
                    )
                case .practice:
                    DailyPracticeStepView(
                        task: plan.practiceTask,
                        onOpenFullStudio: { mode in
                            if mode == .reduction, let scenario = plan.practiceTask.reductionScenario {
                                store.jumpToReduction(scenario.id)
                            } else if mode == .typeclass, let hole = plan.practiceTask.typedHole {
                                store.jumpToTypedHole(hole.id)
                            }
                            onOpenStudioTab(mode)
                        },
                        onCelebration: { kind, title, subtitle in
                            triggerCelebration(kind: kind, title: title, subtitle: subtitle)
                        },
                        onComplete: {
                            store.markDailyTaskCompleted(plan.practiceTask.taskId)
                            advanceStep(to: .reference)
                        }
                    )
                case .reference:
                    DailyReferenceStepView(
                        task: plan.referenceTask,
                        onOpenFullReference: { mode in
                            if mode == .hackage, let sig = plan.referenceTask.hackageSignature {
                                store.jumpToHackageCurated(id: sig.id)
                            } else if mode == .patterns, let pat = plan.referenceTask.fpPattern {
                                store.jumpToPattern(pat.id)
                            }
                            onOpenStudioTab(mode)
                        },
                        onComplete: {
                            store.markDailyTaskCompleted(plan.referenceTask.taskId)
                            store.showHud(
                                icon: "sparkles",
                                message: "今日三步全通关！围巾袋熊为你鼓掌",
                                badge: "3/3",
                                tone: .jade
                            )
                            advanceStep(to: .result)
                        },
                        onSkipToResult: {
                            advanceStep(to: .result)
                        }
                    )
                case .result:
                    DailyLessonResultView(
                        plan: plan,
                        onEnterChapterReader: {
                            onOpenChapterInReader(plan.targetChapter.id, plan.readingTask.section.id)
                        },
                        onReturnHome: {
                            onClose()
                        },
                        onRevisitStep: { step in
                            advanceStep(to: step)
                        },
                        onOpenReview: {
                            showReviewInSession = true
                        },
                        onMarkChapterCompleted: {
                            markTargetChapterCompleted()
                        }
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(palette.canvas.ignoresSafeArea())
        .studioCelebrationOverlay(
            isPresented: $celebrationPresented,
            kind: celebrationKind,
            title: celebrationTitle,
            subtitle: celebrationSubtitle
        )
        .fullScreenCover(isPresented: compactSessionReviewPresented) {
            sessionReviewPresentationContent
        }
        .sheet(isPresented: regularSessionReviewPresented) {
            sessionReviewPresentationContent
                .presentationDragIndicator(.visible)
        }
        .onAppear {
            onStepChanged?(currentStep)
            syncLiveActivity(for: currentStep)
        }
        .onChange(of: currentStep) { _, newStep in
            onStepChanged?(newStep)
            syncLiveActivity(for: newStep)
        }
        .onChange(of: store.liveActivitiesEnabled) { _, enabled in
            if enabled && currentStep != .result {
                syncLiveActivity(for: currentStep)
            }
        }
        .onChange(of: store.todayCompletedCount(among: plan.allTaskIds)) { _, _ in
            if currentStep != .result {
                syncLiveActivity(for: currentStep)
            }
        }
    }

    private var sessionReviewPresentationContent: some View {
        DailyReviewView(
            preferredChapterId: plan.targetChapter.id,
            preferredCardId: nil,
            onOpenChapterInReader: { chapterId in
                showReviewInSession = false
                onOpenChapterInReader(chapterId, nil)
            },
            onDismiss: {
                showReviewInSession = false
            }
        )
        .environment(store)
        .environment(repository)
        .environment(\.editorialPalette, palette)
        .environment(\.studioFontScale, fontScale)
        .preferredColorScheme(store.readerAppearance.preferredColorScheme)
        .tint(palette.accent)
    }

    private var chapterCompletionPromptBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.seal.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(palette.jade)
                .accessibilityHidden(true)

            Text("第 \(plan.targetChapter.formattedNumber) 章小节全勾完啦！要不要盖个通关章？")
                .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                .foregroundStyle(palette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                markTargetChapterCompleted()
            } label: {
                Text("盖章精读")
                    .font(EditorialFonts.scaled(12, weight: .bold, scale: fontScale))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        Capsule(style: .continuous)
                            .fill(palette.jade)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("dailyBannerMarkChapterCompletedButton")

            Button {
                StudioHaptics.selection()
                showChapterCompletionPrompt = false
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.mutedInk)
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("稍后再标记")
        }
        .dailyAdaptiveColumn(isRegular: isRegularWidth)
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .background(palette.jadeTint)
    }

    private func markTargetChapterCompleted() {
        if !store.isChapterCompleted(plan.targetChapter.id) {
            store.toggleChapterCompleted(plan.targetChapter.id, chapterTitle: plan.targetChapter.title)
        }
        store.recordStudyActivity()
        showChapterCompletionPrompt = false
        StudioHaptics.success()
        let completeToast = CompanionVoice.chapterCompleteToast(chapterNumber: plan.targetChapter.formattedNumber)
        triggerCelebration(
            kind: .chapterComplete,
            title: "第 \(plan.targetChapter.formattedNumber) 章通关！",
            subtitle: plan.targetChapter.title
        )
        store.showHud(
            icon: "checkmark.seal.fill",
            message: completeToast,
            badge: "通关",
            tone: .jade
        )
    }

    private var sessionTopBar: some View {
        let completedSet = store.todayCompletedTaskIds()
        let completedCount = store.todayCompletedCount(among: plan.allTaskIds)
        let taskSteps: [DailyLessonStep] = [.reading, .practice, .reference]
        let progressSpring = EditorialMotion.resolve(
            .spring(response: 0.42, dampingFraction: 0.78),
            reduceMotion: reduceMotion
        )

        return HStack(spacing: 12) {
            Button {
                StudioHaptics.selection()
                onClose()
            } label: {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(palette.secondaryInk)
                    .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.92, pressedOpacity: 0.72))
            .accessibilityLabel("退出今日日课")
            .accessibilityIdentifier("dailySessionCloseButton")

            HStack(spacing: 6) {
                ForEach(taskSteps) { step in
                    let isDone = plan.taskId(for: step).map { completedSet.contains($0) } ?? false
                    let isCurrent = (currentStep == step)
                    let fillScale: CGFloat = isDone ? 1.0 : (isCurrent ? 0.62 : 0.001)
                    let isFilled = isDone || isCurrent
                    let barHeight: CGFloat = isCurrent ? 10 : 8
                    Button {
                        StudioHaptics.selection()
                        advanceStep(to: step)
                    } label: {
                        ZStack(alignment: .leading) {
                            Capsule(style: .continuous)
                                .fill(palette.isDark ? Color.white.opacity(0.12) : palette.hairline.opacity(1.25))

                            Capsule(style: .continuous)
                                .fill(isDone ? palette.jade : step.iconKind.faceColor)
                                .overlay(alignment: .top) {
                                    Capsule(style: .continuous)
                                        .fill(Color.white.opacity(palette.isDark ? 0.28 : 0.38))
                                        .frame(height: 2.5)
                                        .padding(.horizontal, 5)
                                        .padding(.top, 1.5)
                                }
                                .scaleEffect(x: fillScale, y: 1.0, anchor: .leading)
                                .opacity(isFilled ? 1.0 : 0.0)
                                .animation(progressSpring, value: fillScale)
                        }
                        .clipShape(Capsule(style: .continuous))
                        .frame(height: barHeight)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("步骤 \(step.stepNumber)：\(step.title)，\(isDone ? "已完成" : (isCurrent ? "进行中" : "未完成"))")
                }
            }
            .frame(maxWidth: .infinity)

            Text("\(completedCount)/3")
                .font(EditorialFonts.scaledCode(12.5, weight: .bold, scale: fontScale).monospacedDigit())
                .foregroundStyle(completedCount >= 3 ? palette.jade : palette.secondaryInk)
                .contentTransition(.numericText())
                .animation(progressSpring, value: completedCount)
                .frame(minWidth: 36, alignment: .trailing)
        }
        .dailyAdaptiveColumn(isRegular: isRegularWidth)
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .background(palette.elevatedSurface)
    }

    private func advanceStep(to target: DailyLessonStep) {
        guard currentStep != target else { return }
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            currentStep = target
        }
    }

    private func syncLiveActivity(for step: DailyLessonStep) {
        let totalCount = max(plan.allTaskIds.count, 3)
        let completedCount = store.todayCompletedCount(among: plan.allTaskIds)
        let streakDays = store.currentStudyStreakDays

        if step == .result {
            guard !didFinishDailyLiveActivity else { return }
            didFinishDailyLiveActivity = true
            StudySessionActivityController.shared.finishDailySession(
                chapterId: plan.targetChapter.id,
                chapterTitle: plan.targetChapter.title,
                completedCount: completedCount,
                totalCount: totalCount,
                streakDays: streakDays,
                enabled: store.liveActivitiesEnabled
            )
            return
        }

        didFinishDailyLiveActivity = false
        StudySessionActivityController.shared.startOrUpdateDailySession(
            chapterId: plan.targetChapter.id,
            chapterTitle: plan.targetChapter.title,
            stepShortTitle: step.shortTitle,
            stepIdentifier: step.stepIdentifier,
            completedCount: completedCount,
            totalCount: totalCount,
            headline: liveActivityHeadline(for: step),
            streakDays: streakDays,
            enabled: store.liveActivitiesEnabled
        )
    }

    private func liveActivityHeadline(for step: DailyLessonStep) -> String {
        let raw: String
        switch step {
        case .reading:
            raw = plan.readingTask.section.heading
        case .practice:
            raw = plan.practiceTask.primaryTitle
        case .reference:
            raw = plan.referenceTask.primaryTitle
        case .result:
            raw = "今日三步全拿下！"
        }
        let cleaned = raw
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "`", with: "")
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? plan.targetChapter.title : cleaned
    }

    private func triggerCelebration(kind: StudioCelebrationKind, title: String, subtitle: String?) {
        celebrationKind = kind
        celebrationTitle = title
        celebrationSubtitle = subtitle
        if celebrationPresented {
            celebrationPresented = false
            Task { @MainActor in
                celebrationPresented = true
            }
        } else {
            celebrationPresented = true
        }
    }
}

// MARK: - Daily Lesson Result View (Celebration & Mastery Summary)

public struct DailyLessonResultView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    public let plan: DailyLessonPlan
    public let onEnterChapterReader: () -> Void
    public let onReturnHome: () -> Void
    public let onRevisitStep: (DailyLessonStep) -> Void
    public let onOpenReview: (() -> Void)?
    public let onMarkChapterCompleted: (() -> Void)?

    @State private var didAnnounceResult: Bool = false
    @State private var showFallbackReviewSheet: Bool = false

    public init(
        plan: DailyLessonPlan,
        onEnterChapterReader: @escaping () -> Void,
        onReturnHome: @escaping () -> Void,
        onRevisitStep: @escaping (DailyLessonStep) -> Void = { _ in },
        onOpenReview: (() -> Void)? = nil,
        onMarkChapterCompleted: (() -> Void)? = nil
    ) {
        self.plan = plan
        self.onEnterChapterReader = onEnterChapterReader
        self.onReturnHome = onReturnHome
        self.onRevisitStep = onRevisitStep
        self.onOpenReview = onOpenReview
        self.onMarkChapterCompleted = onMarkChapterCompleted
    }

    private var isRegularWidth: Bool {
        horizontalSizeClass == .regular
    }

    private var dailyPrimaryInk: Color {
        Color(hex: 0x3A2400)
    }

    private var shouldPromptChapterCompletion: Bool {
        let allIds = plan.targetChapter.sections.map(\.id)
        guard !allIds.isEmpty else { return false }
        return store.completedSectionCount(for: plan.targetChapter.id, sectionIds: allIds) >= allIds.count
            && !store.isChapterCompleted(plan.targetChapter.id)
    }

    public var body: some View {
        let completedSet = store.todayCompletedTaskIds()
        let completedCount = store.todayCompletedCount(among: plan.allTaskIds)
        let isFullComplete = completedCount >= 3
        let streakDays = store.currentStudyStreakDays
        let tomorrowSlice = DailyLessonPlan.nextTomorrowSlice(
            repository: repository,
            store: store,
            after: plan
        )
        let reviewSnapshot = store.dailyReviewSnapshot(
            chapters: repository.chapters,
            flashcards: repository.flashcards,
            preferredChapterId: plan.targetChapter.id
        )
        let dueCount = reviewSnapshot.flashcardCount
        let unmasteredCount = reviewSnapshot.checkpointCount
        let hasReviewItems = reviewSnapshot.totalCount > 0
        let rhythmDays = store.recentSevenDayRhythm()

        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 16) {
                    // Celebration Seal & Headline
                    VStack(spacing: 10) {
                        if isFullComplete {
                            StudioChapterCompleteSealLottie(size: 74, isPlaying: !reduceMotion)
                        } else {
                            StudioVerificationLottieBadge(size: 58, isPlaying: !reduceMotion)
                        }

                        Text(CompanionVoice.dailyResultTitle(isFullComplete: isFullComplete, streakDays: streakDays))
                            .font(
                                EditorialFonts.scaled(
                                    23,
                                    weight: .bold,
                                    design: .serif,
                                    scale: fontScale
                                )
                            )
                            .foregroundStyle(palette.ink)
                            .multilineTextAlignment(.center)

                        Text(
                            CompanionVoice.dailyResultSubtitle(
                                isFullComplete: isFullComplete,
                                chapterNumber: plan.targetChapter.formattedNumber
                            )
                        )
                        .font(EditorialFonts.scaledFootnote(fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .multilineTextAlignment(.center)

                        // Calm updated streak chip paired beside the light 7-day rhythm strip (Zero XP / Zero Leagues)
                        HStack(alignment: .center, spacing: 10) {
                            HStack(spacing: 5) {
                                Image(systemName: streakDays > 0 ? "sparkles" : "calendar")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(DuolingoTactileIconKind.daily.foregroundAccent(isDark: palette.isDark))
                                    .accessibilityHidden(true)
                                Text(streakDays > 0 ? "连学 \(streakDays) 天" : "开启第 1 天")
                                    .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale).monospacedDigit())
                                    .foregroundStyle(DuolingoTactileIconKind.daily.foregroundAccent(isDark: palette.isDark))
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(DuolingoTactileIconKind.daily.tintFill(isDark: palette.isDark))
                                    .overlay(
                                        Capsule(style: .continuous)
                                            .strokeBorder(
                                                DuolingoTactileIconKind.daily.lipColor.opacity(palette.isDark ? 0.40 : 0.25),
                                                lineWidth: 0.75
                                            )
                                    )
                            )
                            .accessibilityIdentifier("dailyResultStreakBadge")

                            StudySevenDayRhythmStrip(days: rhythmDays, compact: false)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 12)

                    // Inline Chapter Completion Prompt when all sections of current chapter are checked off
                    if shouldPromptChapterCompletion {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 8) {
                                Image(systemName: "checkmark.seal.fill")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(palette.jade)
                                Text("第 \(plan.targetChapter.formattedNumber) 章小节全勾完啦！给本章盖个通关章吧")
                                    .font(EditorialFonts.scaled(13.5, weight: .bold, scale: fontScale))
                                    .foregroundStyle(palette.ink)
                                    .fixedSize(horizontal: false, vertical: true)
                            }

                            Button {
                                if let onMarkChapterCompleted {
                                    onMarkChapterCompleted()
                                } else {
                                    if !store.isChapterCompleted(plan.targetChapter.id) {
                                        store.toggleChapterCompleted(
                                            plan.targetChapter.id,
                                            chapterTitle: plan.targetChapter.title
                                        )
                                    }
                                    store.recordStudyActivity()
                                    StudioHaptics.success()
                                    store.showHud(
                                        icon: "checkmark.seal.fill",
                                        message: CompanionVoice.chapterCompleteToast(chapterNumber: plan.targetChapter.formattedNumber),
                                        badge: "通关",
                                        tone: .jade
                                    )
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.caption.weight(.bold))
                                    Text("盖章：第 \(plan.targetChapter.formattedNumber) 章已精读")
                                        .font(EditorialFonts.scaled(13.5, weight: .bold, scale: fontScale))
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(
                                DuolingoTactileButtonStyle(
                                    kind: .reduction,
                                    foregroundColor: .white,
                                    cornerRadius: 12,
                                    lipHeight: 3,
                                    compact: true
                                )
                            )
                            .accessibilityIdentifier("dailyResultMarkChapterCompletedButton")
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                                .fill(palette.jadeTint)
                                .overlay(
                                    RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                                        .strokeBorder(palette.jade.opacity(0.35), lineWidth: 1)
                                )
                        )
                    }

                    // Completed Tasks Summary Card
                    VStack(alignment: .leading, spacing: 12) {
                        Text("今日战利品清单")
                            .font(
                                EditorialFonts.scaled(
                                    13,
                                    weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                    scale: fontScale
                                )
                            )
                            .foregroundStyle(palette.secondaryInk)

                        resultTaskRow(
                            step: .reading,
                            title: plan.readingTask.section.heading,
                            isDone: completedSet.contains(plan.readingTask.taskId)
                        )
                        HairlineDivider()
                        resultTaskRow(
                            step: .practice,
                            title: plan.practiceTask.primaryTitle,
                            isDone: completedSet.contains(plan.practiceTask.taskId)
                        )
                        HairlineDivider()
                        resultTaskRow(
                            step: .reference,
                            title: plan.referenceTask.primaryTitle,
                            isDone: completedSet.contains(plan.referenceTask.taskId)
                        )
                    }
                    .padding(16)
                    .craftTactileCard(
                        palette: palette,
                        cornerRadius: StudioRadius.lg,
                        bevelColor: palette.jade.opacity(palette.isDark ? 0.36 : 0.24)
                    )

                    // Tomorrow's Next Uncompleted Reading Slice Preview
                    if let tomorrow = tomorrowSlice {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 6) {
                                Image(systemName: "sunrise.fill")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(DuolingoTactileIconKind.reader.foregroundAccent(isDark: palette.isDark))
                                    .accessibilityHidden(true)
                                Text("明天切片 · 约 \(tomorrow.estimatedTotalMinutes) 分钟")
                                    .font(
                                        EditorialFonts.scaled(
                                            13,
                                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .bold, bold: .bold),
                                            scale: fontScale
                                        )
                                    )
                                    .monospacedDigit()
                                    .foregroundStyle(DuolingoTactileIconKind.reader.foregroundAccent(isDark: palette.isDark))

                                Spacer(minLength: 6)

                                Text("第 \(tomorrow.chapter.formattedNumber) 章 · \(tomorrow.sectionIndex)/\(tomorrow.totalSections) 节")
                                    .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
                                    .foregroundStyle(palette.mutedInk)
                            }

                            Text(tomorrow.section.heading)
                                .font(
                                    EditorialFonts.scaled(
                                        15.5,
                                        weight: .bold,
                                        design: .serif,
                                        scale: fontScale
                                    )
                                )
                                .foregroundStyle(palette.ink)
                                .fixedSize(horizontal: false, vertical: true)

                            Text("《\(tomorrow.chapter.title)》· 明天约 \(tomorrow.estimatedTotalMinutes) 分钟，咱们接着把函数式直觉养得更顺手！")
                                .font(EditorialFonts.scaledFootnote(fontScale))
                                .foregroundStyle(palette.secondaryInk)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .craftTactileCard(
                            palette: palette,
                            cornerRadius: StudioRadius.lg,
                            bevelColor: DuolingoTactileIconKind.reader.lipColor.opacity(palette.isDark ? 0.30 : 0.18)
                        )
                        .accessibilityIdentifier("dailyResultTomorrowSliceCard")
                    }

                    // Review Suggestion Card (paired cleanly with ONE primary bottom Duolingo CTA)
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 7) {
                            DuolingoTactileIconView(
                                kind: .reduction,
                                isActive: hasReviewItems,
                                isDark: palette.isDark,
                                size: 24
                            )
                            Text(hasReviewItems ? "趁热打铁 · 今日待复习" : "顺手热身 · 概念复习")
                                .font(
                                    EditorialFonts.scaled(
                                        13.5,
                                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .bold, bold: .bold),
                                        scale: fontScale
                                    )
                                )
                                .foregroundStyle(palette.ink)

                            Spacer(minLength: 4)

                            if hasReviewItems {
                                Text("\(reviewSnapshot.totalCount) 项待刷")
                                    .font(EditorialFonts.scaledCode(11, weight: .bold, scale: fontScale).monospacedDigit())
                                    .foregroundStyle(palette.verified)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(
                                        Capsule(style: .continuous)
                                            .fill(palette.verifiedTint)
                                    )
                            }
                        }

                        Text(
                            hasReviewItems
                                ? "眼下有 \(dueCount) 张到期概念卡、\(unmasteredCount) 个待巩固检查点，点下方按钮 2 分钟就能顺手巩固！"
                                : "眼下没有到期卡，记忆库干干净净；想随便翻几张旧卡热身也随时欢迎！"
                        )
                        .font(EditorialFonts.scaled(13.5, scale: fontScale).monospacedDigit())
                        .foregroundStyle(palette.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)

                        if !hasReviewItems {
                            Button {
                                StudioHaptics.selection()
                                if let onOpenReview {
                                    onOpenReview()
                                } else {
                                    showFallbackReviewSheet = true
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "rectangle.stack")
                                        .font(.caption.weight(.semibold))
                                        .accessibilityHidden(true)
                                    Text("随便翻几张旧卡热身")
                                        .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                                    Image(systemName: "chevron.right")
                                        .font(.caption2.weight(.bold))
                                        .accessibilityHidden(true)
                                }
                                .foregroundStyle(palette.accent)
                                .frame(minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("dailyResultReviewButton")
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .craftTactileCard(
                        palette: palette,
                        cornerRadius: StudioRadius.lg,
                        bevelColor: DuolingoTactileIconKind.reduction.lipColor.opacity(palette.isDark ? 0.32 : 0.20)
                    )
                    .accessibilityIdentifier("dailyResultReviewSuggestionCard")

                    // Updated 20-Chapter Mastery Matrix
                    VStack(alignment: .leading, spacing: 10) {
                        DailyChapterMasteryMatrixView(
                            chapters: repository.chapters,
                            activeChapterId: plan.targetChapter.id,
                            completedChapterIds: store.completedChapterIds,
                            bookmarkedChapterIds: store.bookmarkedChapterIds,
                            completedSectionKeys: store.completedSectionKeys,
                            onSelectChapter: nil
                        )
                    }
                    .padding(16)
                    .craftTactileCard(palette: palette, cornerRadius: StudioRadius.lg)
                }
                .dailyAdaptiveColumn(isRegular: isRegularWidth)
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
            }

            // Pinned Bottom Action Bar (strictly ONE clear primary Duolingo tactile CTA, 0 overlap)
            VStack(spacing: 0) {
                HairlineDivider(structural: true)

                VStack(spacing: 6) {
                    if hasReviewItems {
                        Button {
                            StudioHaptics.impact()
                            if let onOpenReview {
                                onOpenReview()
                            } else {
                                showFallbackReviewSheet = true
                            }
                        } label: {
                            HStack(spacing: 7) {
                                Image(systemName: "rectangle.stack.fill")
                                    .font(.caption.weight(.bold))
                                    .accessibilityHidden(true)
                                Text("顺手复习（\(reviewSnapshot.totalCount) 项）")
                                    .font(EditorialFonts.scaled(15, weight: .bold, scale: fontScale).monospacedDigit())
                                Image(systemName: "arrow.right")
                                    .font(.caption.weight(.bold))
                                    .accessibilityHidden(true)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(
                            DuolingoTactileButtonStyle(
                                kind: .reduction,
                                foregroundColor: .white,
                                cornerRadius: 14,
                                lipHeight: 3.5
                            )
                        )
                        .accessibilityIdentifier("dailyResultReviewButton")

                        HStack(spacing: 12) {
                            Button {
                                StudioHaptics.selection()
                                onEnterChapterReader()
                            } label: {
                                Text("进精读看全文")
                                    .font(EditorialFonts.scaled(14, weight: .semibold, scale: fontScale))
                                    .foregroundStyle(palette.accent)
                                    .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.98, pressedOpacity: 0.78))
                            .accessibilityIdentifier("dailyResultEnterReaderButton")

                            Button {
                                StudioHaptics.selection()
                                onReturnHome()
                            } label: {
                                Text("先歇会儿 · 回主页")
                                    .font(EditorialFonts.scaled(14, weight: .semibold, scale: fontScale))
                                    .foregroundStyle(palette.secondaryInk)
                                    .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.98, pressedOpacity: 0.78))
                            .accessibilityIdentifier("dailyResultReturnHomeButton")
                        }
                    } else {
                        Button {
                            StudioHaptics.impact()
                            onEnterChapterReader()
                        } label: {
                            HStack(spacing: 7) {
                                Text("意犹未尽？进精读看全文")
                                    .font(EditorialFonts.scaled(15, weight: .bold, scale: fontScale))
                                Image(systemName: "arrow.right")
                                    .font(.caption.weight(.bold))
                                    .accessibilityHidden(true)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(
                            DuolingoTactileButtonStyle(
                                kind: .daily,
                                foregroundColor: dailyPrimaryInk,
                                cornerRadius: 14,
                                lipHeight: 3.5
                            )
                        )
                        .accessibilityIdentifier("dailyResultEnterReaderButton")

                        Button {
                            StudioHaptics.selection()
                            onReturnHome()
                        } label: {
                            Text("先歇会儿 · 回今日主页")
                                .font(EditorialFonts.scaled(14.5, weight: .semibold, scale: fontScale))
                                .foregroundStyle(palette.secondaryInk)
                                .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.98, pressedOpacity: 0.78))
                        .accessibilityIdentifier("dailyResultReturnHomeButton")
                    }
                }
                .dailyAdaptiveColumn(isRegular: isRegularWidth)
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 8)
            }
            .background(palette.elevatedSurface.ignoresSafeArea(edges: .bottom))
        }
        .sheet(isPresented: $showFallbackReviewSheet) {
            DailyReviewView(
                preferredChapterId: plan.targetChapter.id,
                preferredCardId: nil,
                onOpenChapterInReader: { _ in
                    showFallbackReviewSheet = false
                    onEnterChapterReader()
                },
                onDismiss: {
                    showFallbackReviewSheet = false
                }
            )
            .environment(store)
            .environment(repository)
            .environment(\.editorialPalette, palette)
            .environment(\.studioFontScale, fontScale)
            .preferredColorScheme(store.readerAppearance.preferredColorScheme)
            .tint(palette.accent)
        }
        .onAppear {
            guard !didAnnounceResult else { return }
            didAnnounceResult = true
            StudioHaptics.success()
            store.showHud(
                icon: isFullComplete ? "checkmark.seal.fill" : "checkmark.circle.fill",
                message: isFullComplete ? "今日三步全拿下！" : "先记一功！今日进度已存好",
                badge: "\(completedCount)/3",
                tone: .jade
            )
        }
    }

    private func resultTaskRow(step: DailyLessonStep, title: String, isDone: Bool) -> some View {
        Button {
            StudioHaptics.selection()
            onRevisitStep(step)
        } label: {
            HStack(spacing: 10) {
                DuolingoTactileIconView(
                    kind: step.iconKind,
                    isActive: isDone,
                    isDark: palette.isDark,
                    size: 26
                )

                VStack(alignment: .leading, spacing: 2) {
                    Text(step.title)
                        .font(EditorialFonts.scaled(11.5, weight: .semibold, scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                    Text(title)
                        .font(EditorialFonts.scaled(14, weight: .semibold, scale: fontScale))
                        .foregroundStyle(palette.ink)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if isDone {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.body)
                        .foregroundStyle(palette.jade)
                } else {
                    Text("去拿下")
                        .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
                        .foregroundStyle(palette.accent)
                }
            }
            .frame(minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Step 1: Inline Micro-Reading Slice + Craft Callouts + Mastery Gate

private struct DailyReadingStepView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    let task: DailyReadingTask
    let onOpenInReader: () -> Void
    let onCelebration: (StudioCelebrationKind, String, String?) -> Void
    let onComplete: () -> Void

    @State private var showExtraParagraphs: Bool = false
    @State private var showPitfallCodeContrast: Bool = false
    @State private var showDerivation: Bool = false
    @State private var showImperativeContrast: Bool = false
    @State private var showBonusExercise: Bool = false
    @State private var showExerciseHint: Bool = false
    @State private var showExerciseSolution: Bool = false
    @State private var selectedOptionIndex: Int? = nil
    @State private var exerciseVerified: Bool = false
    @State private var takeawayConfirmed: Bool = false
    @State private var wrongShakeCount: CGFloat = 0
    @State private var gateNudgeActive: Bool = false
    @State private var showDockExplanation: Bool = false

    private static let optionLabels: [String] = ["A", "B", "C", "D", "E", "F"]
    private static let masteryGateAnchorId: String = "dailyReadingMasteryGateAnchor"

    private var isRegularWidth: Bool {
        horizontalSizeClass == .regular
    }

    private var isQuizPassed: Bool {
        guard let quiz = task.takeawayQuiz else { return false }
        return selectedOptionIndex == quiz.correctIndex || store.isCheckpointSolved(quiz.id)
    }

    private var isExercisePassed: Bool {
        guard let exercise = task.exercise, let checkpointId = task.exerciseCheckpointId else { return false }
        return exerciseVerified || store.isCheckpointSolved(checkpointId) || store.isExerciseCompleted(exercise.id)
    }

    private var isCheckSatisfied: Bool {
        if task.takeawayQuiz != nil {
            return isQuizPassed
        }
        if task.exercise != nil {
            return isExercisePassed
        }
        if !task.takeawayNotes.isEmpty {
            return takeawayConfirmed
        }
        return true
    }

    var body: some View {
        ScrollViewReader { scrollProxy in
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        // Header eyebrow & section title
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 8) {
                                Text("步骤 1 · 精读切片")
                                    .font(EditorialFonts.scaled(11.5, weight: .bold, scale: fontScale))
                                    .foregroundStyle(DuolingoTactileIconKind.reader.foregroundAccent(isDark: palette.isDark))
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background(
                                        Capsule(style: .continuous)
                                            .fill(DuolingoTactileIconKind.reader.tintFill(isDark: palette.isDark))
                                    )

                                Text("第 \(task.chapter.formattedNumber) 章 · \(task.sectionIndex)/\(task.totalSections) 节 · 约 \(task.estimatedMinutes) 分钟")
                                    .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale).monospacedDigit())
                                    .foregroundStyle(palette.mutedInk)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                            }

                            Text(task.section.heading)
                                .font(
                                    EditorialFonts.scaled(
                                        22,
                                        weight: .bold,
                                        design: .serif,
                                        scale: fontScale
                                    )
                                )
                                .foregroundStyle(palette.ink)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        // Monograph prose slice (strictly Craft paper-clean, zero cartoon skin over prose!)
                        VStack(alignment: .leading, spacing: 12) {
                            ForEach(Array(task.previewParagraphs.enumerated()), id: \.offset) { _, paragraph in
                                EditorialInlineText(
                                    paragraph,
                                    font: EditorialFonts.readerBody(scale: fontScale),
                                    color: palette.ink,
                                    codePointSize: fontScale.codePointSize,
                                    lineSpacing: fontScale.lineSpacing
                                )
                            }

                            if !task.extraParagraphs.isEmpty {
                                if showExtraParagraphs {
                                    ForEach(Array(task.extraParagraphs.enumerated()), id: \.offset) { _, paragraph in
                                        EditorialInlineText(
                                            paragraph,
                                            font: EditorialFonts.readerBody(scale: fontScale),
                                            color: palette.ink,
                                            codePointSize: fontScale.codePointSize,
                                            lineSpacing: fontScale.lineSpacing
                                        )
                                    }
                                }

                                Button {
                                    StudioHaptics.selection()
                                    EditorialMotion.perform(EditorialMotion.disclosure, reduceMotion: reduceMotion) {
                                        showExtraParagraphs.toggle()
                                    }
                                } label: {
                                    HStack(spacing: 6) {
                                        Text(showExtraParagraphs ? "收起展开段落" : "展开本节其余 \(task.extraParagraphs.count) 段")
                                            .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                                            .foregroundStyle(palette.accent)
                                        EditorialDisclosureChevron(isExpanded: showExtraParagraphs, tint: palette.accent)
                                    }
                                    .frame(minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        // Key code snippet via CodePlateView (soft-wraps cleanly on Compact iPhone)
                        if let snippet = task.keySnippet {
                            CodePlateView(
                                snippet: snippet,
                                showLineNumbers: true
                            )
                        }

                        // Calm Craft Pitfall Callout + optional collapsible wrong/right code contrast
                        if let pitfall = task.pitfall {
                            pitfallSectionView(pitfall)
                        }

                        // Calm Craft Equational Derivation Disclosure
                        if let derivation = task.derivation, !derivation.steps.isEmpty {
                            derivationDisclosureCard(derivation)
                        }

                        // Calm Craft Imperative vs Haskell Contrast Disclosure
                        if let contrast = task.imperativeContrast {
                            imperativeContrastDisclosureCard(contrast)
                        }

                        // Primary Inline Mastery Check (Quiz or fallback takeaways)
                        takeawayCheckCard

                        // Chapter Exercise Micro-Challenge Card (serves as mastery gate when chapter has no quiz)
                        if let exercise = task.exercise, let exerciseIndex = task.exerciseIndex {
                            exerciseChallengeCard(
                                exercise: exercise,
                                index: exerciseIndex,
                                isMasteryGate: task.takeawayQuiz == nil
                            )
                            .id(task.takeawayQuiz == nil ? Self.masteryGateAnchorId : "dailyReadingExerciseCard")
                        }

                        // Subtle optional link to full chapter reader
                        Button {
                            StudioHaptics.selection()
                            onOpenInReader()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "book.pages")
                                    .font(.caption.weight(.semibold))
                                Text("想看上下文？打开完整精读章节")
                                    .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                                Image(systemName: "arrow.up.right")
                                    .font(.caption2.weight(.bold))
                            }
                            .foregroundStyle(palette.secondaryInk)
                            .frame(minHeight: EditorialMetrics.minTapTarget)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    .dailyAdaptiveColumn(isRegular: isRegularWidth)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 16)
                }

                // Pinned Signature Duolingo Bottom Feedback Dock & Mastery-Gated Tactile CTA
                readingBottomFeedbackDock(scrollProxy: scrollProxy)
            }
        }
        .onAppear {
            if let quiz = task.takeawayQuiz {
                if let saved = store.quizAnswers[quiz.id] {
                    selectedOptionIndex = saved
                } else if store.isCheckpointSolved(quiz.id) {
                    selectedOptionIndex = quiz.correctIndex
                }
            }
            if let exercise = task.exercise, let checkpointId = task.exerciseCheckpointId {
                exerciseVerified = store.isCheckpointSolved(checkpointId) || store.isExerciseCompleted(exercise.id)
            }
        }
    }

    @ViewBuilder
    private func readingBottomFeedbackDock(scrollProxy: ScrollViewProxy) -> some View {
        let quiz = task.takeawayQuiz
        let hasWrongSelection = quiz != nil && selectedOptionIndex != nil && !isQuizPassed
        let hasCorrectQuiz = quiz != nil && isQuizPassed
        let dockTint: Color = {
            if hasCorrectQuiz { return palette.verifiedTint }
            if hasWrongSelection { return palette.vermilionTint }
            return Color.clear
        }()
        let topBorderColor: Color = {
            if hasCorrectQuiz { return palette.verified.opacity(0.38) }
            if hasWrongSelection { return palette.vermilion.opacity(0.42) }
            return palette.hairline
        }()

        VStack(spacing: 0) {
            Rectangle()
                .fill(topBorderColor)
                .frame(height: (hasCorrectQuiz || hasWrongSelection) ? 1.5 : 0.75)

            VStack(alignment: .leading, spacing: 10) {
                if let quiz, hasCorrectQuiz {
                    let feedback = CompanionVoice.quizSuccess(
                        key: quiz.id,
                        context: "核心直觉抓得稳稳的！"
                    )
                    let trimmedExplanation = quiz.explanation.trimmingCharacters(in: .whitespacesAndNewlines)
                    let needsExpandToggle = trimmedExplanation.count > 36

                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .center, spacing: 9) {
                            StudioVerificationLottieBadge(size: 28, isPlaying: !reduceMotion)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(feedback.title)
                                    .font(EditorialFonts.scaled(14.5, weight: .bold, scale: fontScale))
                                    .foregroundStyle(palette.verified)
                                    .lineLimit(1)

                                if !trimmedExplanation.isEmpty {
                                    EditorialInlineText(
                                        trimmedExplanation,
                                        font: EditorialFonts.scaled(12.5, scale: fontScale),
                                        color: palette.ink,
                                        codePointSize: 12,
                                        lineSpacing: 2.5,
                                        lineLimit: showDockExplanation ? nil : 1
                                    )
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        if needsExpandToggle {
                            Button {
                                StudioHaptics.selection()
                                EditorialMotion.perform(EditorialMotion.disclosure, reduceMotion: reduceMotion) {
                                    showDockExplanation.toggle()
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    Text(showDockExplanation ? "收起完整解析" : "展开完整解析")
                                        .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
                                        .foregroundStyle(palette.verified)
                                    EditorialDisclosureChevron(isExpanded: showDockExplanation, tint: palette.verified)
                                }
                                .frame(minHeight: 30, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("dailyReadingDockExplanationToggle")
                        }
                    }
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                } else if let quiz, let chosen = selectedOptionIndex, hasWrongSelection {
                    let nudge = CompanionVoice.quizMiss(key: "\(quiz.id)-\(chosen)")
                    let hintLine = quiz.hint.trimmingCharacters(in: .whitespacesAndNewlines)
                    let trimmedExplanation = quiz.explanation.trimmingCharacters(in: .whitespacesAndNewlines)
                    let shortNudge = hintLine.isEmpty ? nudge.hint : "提示：\(hintLine)"

                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .top, spacing: 9) {
                            Image(systemName: "xmark.circle.fill")
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(palette.vermilion)
                                .padding(.top, 1)
                                .accessibilityHidden(true)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(nudge.headline)
                                    .font(EditorialFonts.scaled(14.5, weight: .bold, scale: fontScale))
                                    .foregroundStyle(palette.vermilion)
                                    .lineLimit(1)

                                EditorialInlineText(
                                    shortNudge,
                                    font: EditorialFonts.scaled(12.5, scale: fontScale),
                                    color: palette.ink,
                                    codePointSize: 12,
                                    lineSpacing: 2.5,
                                    lineLimit: showDockExplanation ? nil : 2
                                )
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        if !trimmedExplanation.isEmpty {
                            Button {
                                StudioHaptics.selection()
                                EditorialMotion.perform(EditorialMotion.disclosure, reduceMotion: reduceMotion) {
                                    showDockExplanation.toggle()
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    Text(showDockExplanation ? "收起解析" : "为什么？")
                                        .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
                                        .foregroundStyle(palette.vermilion)
                                    EditorialDisclosureChevron(isExpanded: showDockExplanation, tint: palette.vermilion)
                                }
                                .frame(minHeight: 30, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("dailyReadingDockWhyToggle")

                            if showDockExplanation {
                                EditorialInlineText(
                                    trimmedExplanation,
                                    font: EditorialFonts.scaled(12.5, scale: fontScale),
                                    color: palette.secondaryInk,
                                    codePointSize: 12,
                                    lineSpacing: 3
                                )
                                .padding(.top, 2)
                            }
                        }
                    }
                    .modifier(EditorialShakeEffect(animatableData: wrongShakeCount))
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                }

                if isCheckSatisfied {
                    Button {
                        StudioHaptics.success()
                        onComplete()
                    } label: {
                        HStack(spacing: 7) {
                            Text("解锁！冲下一关")
                                .font(EditorialFonts.scaled(15, weight: .bold, scale: fontScale))
                            Image(systemName: "arrow.right")
                                .font(.caption.weight(.bold))
                                .accessibilityHidden(true)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(
                        DuolingoTactileButtonStyle(
                            kind: hasCorrectQuiz ? .reduction : .reader,
                            foregroundColor: .white,
                            cornerRadius: 14,
                            lipHeight: 3.5
                        )
                    )
                    .accessibilityIdentifier("dailyReadingCompleteButton")
                } else {
                    Button {
                        StudioHaptics.selection()
                        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                            scrollProxy.scrollTo(Self.masteryGateAnchorId, anchor: .center)
                        }
                        triggerGateNudge()
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "lock.fill")
                                .font(.caption.weight(.bold))
                                .accessibilityHidden(true)
                            Text("先答对上面这题再放行")
                                .font(EditorialFonts.scaled(14.5, weight: .semibold, scale: fontScale))
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(
                        DuolingoTactileButtonStyle(
                            faceColor: palette.folio,
                            lipColor: palette.hairline,
                            foregroundColor: palette.secondaryInk,
                            cornerRadius: 14,
                            lipHeight: 3
                        )
                    )
                    .accessibilityIdentifier("dailyReadingLockedGateButton")
                }
            }
            .dailyAdaptiveColumn(isRegular: isRegularWidth)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .background {
            ZStack {
                palette.elevatedSurface
                dockTint
            }
            .ignoresSafeArea(edges: .bottom)
        }
        .animation(
            EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
            value: hasCorrectQuiz
        )
        .animation(
            EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
            value: hasWrongSelection
        )
    }

    private func triggerGateNudge() {
        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
            gateNudgeActive = true
        }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 650_000_000)
            EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                gateNudgeActive = false
            }
        }
    }

    // MARK: Calm Craft Collapsible Blocks (Pitfall / Derivation / Imperative Contrast)

    @ViewBuilder
    private func pitfallSectionView(_ pitfall: PitfallCallout) -> some View {
        let wrongCode = pitfall.wrongCode?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let rightCode = pitfall.rightCode?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let hasCodeContrast = !wrongCode.isEmpty || !rightCode.isEmpty

        VStack(alignment: .leading, spacing: 10) {
            CompactInlineFeedbackCallout(
                tone: .warning,
                shortMessage: pitfall.title,
                whyTitle: "为什么？展开避坑说明",
                detailedExplanation: pitfall.body,
                initiallyExpanded: false
            )

            if hasCodeContrast {
                VStack(alignment: .leading, spacing: 10) {
                    Button {
                        StudioHaptics.selection()
                        EditorialMotion.perform(EditorialMotion.disclosure, reduceMotion: reduceMotion) {
                            showPitfallCodeContrast.toggle()
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "chevron.left.forwardslash.chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(palette.warn)
                            Text(showPitfallCodeContrast ? "收起反例与正解对照" : "展开反例 vs 正解代码对照")
                                .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                                .foregroundStyle(palette.ink)
                            Spacer(minLength: 4)
                            EditorialDisclosureChevron(isExpanded: showPitfallCodeContrast, tint: palette.warn)
                        }
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if showPitfallCodeContrast {
                        VStack(alignment: .leading, spacing: 10) {
                            if !wrongCode.isEmpty {
                                CodePlateView(
                                    title: "常见误写（反例）",
                                    code: wrongCode,
                                    showLineNumbers: false,
                                    railColor: palette.vermilion
                                )
                            }
                            if !rightCode.isEmpty {
                                CodePlateView(
                                    title: "推荐写法（正解）",
                                    code: rightCode,
                                    showLineNumbers: false,
                                    railColor: palette.jade
                                )
                            }
                        }
                    }
                }
                .padding(.horizontal, 13)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                        .fill(palette.folio)
                        .overlay(
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .strokeBorder(palette.hairline, lineWidth: 0.75)
                        )
                )
            }
        }
    }

    @ViewBuilder
    private func derivationDisclosureCard(_ derivation: SectionDerivation) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                StudioHaptics.selection()
                EditorialMotion.perform(EditorialMotion.disclosure, reduceMotion: reduceMotion) {
                    showDerivation.toggle()
                }
            } label: {
                HStack(alignment: .center, spacing: 8) {
                    Image(systemName: "equal.square")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.accent)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(showDerivation ? "收起等式推导（\(derivation.steps.count) 步）" : "展开等式推导（\(derivation.steps.count) 步）")
                            .font(EditorialFonts.scaled(13.5, weight: .semibold, scale: fontScale))
                            .foregroundStyle(palette.ink)

                        if !derivation.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Text(derivation.title)
                                .font(EditorialFonts.scaled(12, scale: fontScale))
                                .foregroundStyle(palette.secondaryInk)
                                .lineLimit(2)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    EditorialDisclosureChevron(isExpanded: showDerivation, tint: palette.accent)
                }
                .frame(minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showDerivation {
                HairlineDivider()

                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(derivation.steps.enumerated()), id: \.offset) { idx, step in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text(idx == 0 ? "起" : "=")
                                    .font(EditorialFonts.scaledCode(11.5, weight: .bold, scale: fontScale))
                                    .foregroundStyle(idx == 0 ? palette.secondaryInk : palette.accent)
                                    .frame(width: 18, alignment: .center)

                                Text(HaskellSyntaxHighlighter.highlight(step.expression))
                                    .font(EditorialFonts.scaledCode(13.5, weight: .medium, scale: fontScale))
                                    .lineSpacing(4)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                    .fill(palette.codeWell)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                            .strokeBorder(palette.hairline, lineWidth: 0.6)
                                    )
                            )

                            if !step.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                EditorialInlineText(
                                    step.note,
                                    font: EditorialFonts.scaled(12.5, scale: fontScale),
                                    color: palette.secondaryInk,
                                    codePointSize: 12,
                                    lineSpacing: 2.5
                                )
                                .padding(.leading, 4)
                            }
                        }
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .fill(palette.folio)
                .overlay(
                    RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                        .strokeBorder(palette.hairline, lineWidth: 0.75)
                )
        )
        .accessibilityIdentifier("dailyReadingDerivationCard")
    }

    @ViewBuilder
    private func imperativeContrastDisclosureCard(_ contrast: ImperativeContrast) -> some View {
        let imperativeHeader = contrast.imperativeLabel?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
            ? (contrast.imperativeLabel ?? "命令式写法")
            : "命令式写法"

        VStack(alignment: .leading, spacing: 10) {
            Button {
                StudioHaptics.selection()
                EditorialMotion.perform(EditorialMotion.disclosure, reduceMotion: reduceMotion) {
                    showImperativeContrast.toggle()
                }
            } label: {
                HStack(alignment: .center, spacing: 8) {
                    Image(systemName: "arrow.left.arrow.right.square")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.accent)
                        .accessibilityHidden(true)

                    Text(showImperativeContrast ? "收起命令式 vs Haskell 对照：\(contrast.title)" : "展开命令式 vs Haskell 对照：\(contrast.title)")
                        .font(EditorialFonts.scaled(13.5, weight: .semibold, scale: fontScale))
                        .foregroundStyle(palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    EditorialDisclosureChevron(isExpanded: showImperativeContrast, tint: palette.accent)
                }
                .frame(minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showImperativeContrast {
                HairlineDivider()

                VStack(alignment: .leading, spacing: 10) {
                    CodePlateView(
                        title: imperativeHeader,
                        code: contrast.imperative,
                        languageLabel: imperativeHeader,
                        showLineNumbers: false,
                        railColor: palette.vermilion
                    )

                    CodePlateView(
                        title: "Haskell 纯函数式",
                        code: contrast.haskell,
                        languageLabel: "Haskell",
                        showLineNumbers: false,
                        railColor: palette.jade
                    )

                    if !contrast.insight.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        HStack(alignment: .top, spacing: 8) {
                            Rectangle()
                                .fill(palette.accent)
                                .frame(width: 2.5)
                                .clipShape(Capsule())

                            EditorialInlineText(
                                contrast.insight,
                                font: EditorialFonts.scaled(13.5, scale: fontScale),
                                color: palette.secondaryInk,
                                codePointSize: 12.5,
                                lineSpacing: 3
                            )
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 2)
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .fill(palette.folio)
                .overlay(
                    RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                        .strokeBorder(palette.hairline, lineWidth: 0.75)
                )
        )
        .accessibilityIdentifier("dailyReadingImperativeContrastCard")
    }

    // MARK: Inline Quiz / Takeaway Mastery Gate Card

    @ViewBuilder
    private var takeawayCheckCard: some View {
        if let quiz = task.takeawayQuiz {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 6) {
                    Image(systemName: isQuizPassed ? "checkmark.seal.fill" : "checkmark.bubble.fill")
                        .font(.subheadline)
                        .foregroundStyle(isQuizPassed ? palette.verified : DuolingoTactileIconKind.reader.foregroundAccent(isDark: palette.isDark))
                    Text("随堂小检验")
                        .font(EditorialFonts.scaled(13, weight: .bold, scale: fontScale))
                        .foregroundStyle(isQuizPassed ? palette.verified : DuolingoTactileIconKind.reader.foregroundAccent(isDark: palette.isDark))

                    Spacer(minLength: 4)

                    Text(isQuizPassed ? "已解锁下一步" : "必过检查点")
                        .font(EditorialFonts.scaled(10.5, weight: .bold, scale: fontScale))
                        .foregroundStyle(isQuizPassed ? palette.verified : DuolingoTactileIconKind.reader.foregroundAccent(isDark: palette.isDark))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(isQuizPassed ? palette.verifiedTint : DuolingoTactileIconKind.reader.tintFill(isDark: palette.isDark))
                        )
                }

                EditorialInlineText(
                    quiz.question,
                    font: EditorialFonts.scaled(
                        15,
                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                        scale: fontScale
                    ),
                    color: palette.ink,
                    codePointSize: 13.5,
                    lineSpacing: 3
                )

                VStack(spacing: 8) {
                    ForEach(Array(quiz.options.enumerated()), id: \.offset) { idx, optionText in
                        let isChosen = selectedOptionIndex == idx
                        let isCorrect = idx == quiz.correctIndex
                        let borderColor: Color = {
                            guard isChosen else { return palette.hairline }
                            return isCorrect ? palette.verified : palette.vermilion
                        }()
                        let fillColor: Color = {
                            guard isChosen else { return palette.canvas }
                            return isCorrect ? palette.verifiedTint : palette.vermilionTint
                        }()

                        Button {
                            EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                                selectedOptionIndex = idx
                                showDockExplanation = false
                            }
                            store.recordQuizAnswer(idx, for: quiz.id, isCorrect: isCorrect)
                            if isCorrect {
                                store.markCheckpointSolved(quiz.id)
                                StudioHaptics.success()
                                let feedback = CompanionVoice.quizSuccess(
                                    key: quiz.id,
                                    context: "第 \(task.chapter.formattedNumber) 章随堂检验已拿下"
                                )
                                onCelebration(
                                    .verification,
                                    feedback.title,
                                    feedback.subtitle
                                )
                                store.showHud(
                                    icon: "checkmark.circle.fill",
                                    message: feedback.toast,
                                    badge: feedback.badge,
                                    tone: .jade
                                )
                            } else {
                                StudioHaptics.softError()
                                if !reduceMotion {
                                    withAnimation(EditorialMotion.gentleShake) {
                                        wrongShakeCount += 1
                                    }
                                }
                            }
                        } label: {
                            HStack(alignment: .top, spacing: 10) {
                                Text(idx < Self.optionLabels.count ? Self.optionLabels[idx] : "\(idx + 1)")
                                    .font(EditorialFonts.scaledCode(12, weight: .bold, scale: fontScale))
                                    .foregroundStyle(isChosen ? (isCorrect ? palette.verified : palette.vermilion) : palette.secondaryInk)
                                    .frame(width: 24, height: 24)
                                    .background(
                                        Circle()
                                            .fill(palette.folio)
                                            .overlay(Circle().strokeBorder(borderColor, lineWidth: 1))
                                    )

                                EditorialInlineText(
                                    optionText,
                                    font: EditorialFonts.scaled(14, scale: fontScale),
                                    color: palette.ink,
                                    codePointSize: 13,
                                    lineSpacing: 2.5
                                )
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .frame(minHeight: EditorialMetrics.minTapTarget)
                            .background(
                                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                    .fill(fillColor)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                            .strokeBorder(borderColor, lineWidth: isChosen ? 1.3 : 0.75)
                                    )
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .modifier(EditorialShakeEffect(animatableData: wrongShakeCount))
            }
            .padding(15)
            .craftTactileCard(
                palette: palette,
                cornerRadius: StudioRadius.md,
                bevelColor: gateNudgeActive
                    ? DuolingoTactileIconKind.reader.faceColor.opacity(0.65)
                    : (isQuizPassed ? palette.verified.opacity(0.32) : nil)
            )
            .id(Self.masteryGateAnchorId)
        } else if task.exercise == nil && !task.takeawayNotes.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("本节核心要点")
                    .font(EditorialFonts.scaled(13, weight: .bold, scale: fontScale))
                    .foregroundStyle(DuolingoTactileIconKind.reader.foregroundAccent(isDark: palette.isDark))

                ForEach(task.takeawayNotes, id: \.self) { note in
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "sparkle")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(palette.accent)
                            .padding(.top, 4)
                        EditorialInlineText(
                            note,
                            font: EditorialFonts.scaled(14, scale: fontScale),
                            color: palette.ink,
                            codePointSize: 13,
                            lineSpacing: 3
                        )
                    }
                }

                Button {
                    StudioHaptics.success()
                    takeawayConfirmed = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: takeawayConfirmed ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(takeawayConfirmed ? palette.verified : palette.secondaryInk)
                        Text(takeawayConfirmed ? "已确认掌握本节要点" : "我已理解上述要点")
                            .font(EditorialFonts.scaled(13.5, weight: .semibold, scale: fontScale))
                            .foregroundStyle(takeawayConfirmed ? palette.verified : palette.ink)
                    }
                    .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(15)
            .craftTactileCard(
                palette: palette,
                cornerRadius: StudioRadius.md,
                bevelColor: gateNudgeActive ? DuolingoTactileIconKind.reader.faceColor.opacity(0.65) : nil
            )
            .id(Self.masteryGateAnchorId)
        }
    }

    // MARK: Inline Chapter Exercise Micro-Challenge Card

    @ViewBuilder
    private func exerciseChallengeCard(
        exercise: ChapterExercise,
        index: Int,
        isMasteryGate: Bool
    ) -> some View {
        let verified = isExercisePassed
        let checkpointId = task.exerciseCheckpointId ?? "exercise-\(task.chapter.id)-\(index)"
        let trimmedHint = exercise.hint.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSolution = exercise.solution.trimmingCharacters(in: .whitespacesAndNewlines)
        let isExpanded = isMasteryGate || showBonusExercise

        VStack(alignment: .leading, spacing: 12) {
            if isMasteryGate {
                HStack(alignment: .center, spacing: 8) {
                    if verified {
                        StudioVerificationLottieBadge(size: 22, isPlaying: !reduceMotion)
                    } else {
                        Image(systemName: "pencil.and.outline")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.accent)
                    }

                    Text("精练习题微挑战")
                        .font(EditorialFonts.scaled(13, weight: .bold, scale: fontScale))
                        .foregroundStyle(verified ? palette.verified : palette.accent)

                    Text("第 \(index + 1)/\(max(task.chapter.exercises.count, 1)) 题")
                        .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale).monospacedDigit())
                        .foregroundStyle(palette.mutedInk)

                    Spacer(minLength: 4)

                    if verified {
                        Text("已验证")
                            .font(EditorialFonts.scaled(10.5, weight: .bold, scale: fontScale))
                            .foregroundStyle(palette.verified)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(palette.verifiedTint)
                            )
                    } else {
                        Text("必过检验")
                            .font(EditorialFonts.scaled(10.5, weight: .bold, scale: fontScale))
                            .foregroundStyle(DuolingoTactileIconKind.reader.foregroundAccent(isDark: palette.isDark))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(DuolingoTactileIconKind.reader.tintFill(isDark: palette.isDark))
                            )
                    }
                }
            } else {
                Button {
                    StudioHaptics.selection()
                    EditorialMotion.perform(EditorialMotion.disclosure, reduceMotion: reduceMotion) {
                        showBonusExercise.toggle()
                    }
                } label: {
                    HStack(alignment: .center, spacing: 8) {
                        if verified {
                            StudioVerificationLottieBadge(size: 22, isPlaying: !reduceMotion)
                        } else {
                            Image(systemName: "pencil.and.outline")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(palette.accent)
                                .accessibilityHidden(true)
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            Text("加餐小练（可选 · +1 分钟）")
                                .font(EditorialFonts.scaled(13, weight: .bold, scale: fontScale))
                                .foregroundStyle(verified ? palette.verified : palette.ink)
                                .lineLimit(1)
                                .minimumScaleFactor(0.9)

                            Text("第 \(index + 1)/\(max(task.chapter.exercises.count, 1)) 题 · 不影响今日 5–8 分钟通关")
                                .font(EditorialFonts.scaled(11.5, scale: fontScale).monospacedDigit())
                                .foregroundStyle(palette.mutedInk)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        if verified {
                            Text("已验证")
                                .font(EditorialFonts.scaled(10.5, weight: .bold, scale: fontScale))
                                .foregroundStyle(palette.verified)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2.5)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(palette.verifiedTint)
                                )
                        }

                        EditorialDisclosureChevron(
                            isExpanded: showBonusExercise,
                            tint: verified ? palette.verified : palette.accent
                        )
                    }
                    .frame(minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(showBonusExercise ? "收起加餐小练" : "展开加餐小练（可选 · +1 分钟）")
                .accessibilityIdentifier("dailyReadingBonusExerciseToggle")
            }

            if isExpanded {
                if !isMasteryGate {
                    HairlineDivider()
                }

                EditorialInlineText(
                    exercise.prompt,
                    font: EditorialFonts.scaled(
                        14.5,
                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .semibold),
                        scale: fontScale
                    ),
                    color: palette.ink,
                    codePointSize: 13,
                    lineSpacing: 3.5
                )

                // Collapsible hint & solution disclosures (Craft calm paper style)
                VStack(alignment: .leading, spacing: 6) {
                    if !trimmedHint.isEmpty {
                        Button {
                            StudioHaptics.selection()
                            EditorialMotion.perform(EditorialMotion.disclosure, reduceMotion: reduceMotion) {
                                showExerciseHint.toggle()
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "lightbulb")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(palette.accent)
                                Text(showExerciseHint ? "收起提示" : "查看提示")
                                    .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                                    .foregroundStyle(palette.accent)
                                EditorialDisclosureChevron(isExpanded: showExerciseHint, tint: palette.accent)
                                Spacer(minLength: 0)
                            }
                            .frame(minHeight: EditorialMetrics.minTapTarget)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if showExerciseHint {
                            EditorialInlineText(
                                trimmedHint,
                                font: EditorialFonts.scaled(13, scale: fontScale),
                                color: palette.secondaryInk,
                                codePointSize: 12.5,
                                lineSpacing: 3
                            )
                            .padding(11)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                    .fill(palette.canvas)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                            .strokeBorder(palette.hairline, lineWidth: 0.75)
                                    )
                            )
                        }
                    }

                    if !trimmedSolution.isEmpty {
                        Button {
                            StudioHaptics.selection()
                            EditorialMotion.perform(EditorialMotion.disclosure, reduceMotion: reduceMotion) {
                                showExerciseSolution.toggle()
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "doc.text.magnifyingglass")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(palette.secondaryInk)
                                Text(showExerciseSolution ? "收起参考解答" : "核对参考解答")
                                    .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                                    .foregroundStyle(palette.secondaryInk)
                                EditorialDisclosureChevron(isExpanded: showExerciseSolution, tint: palette.secondaryInk)
                                Spacer(minLength: 0)
                            }
                            .frame(minHeight: EditorialMetrics.minTapTarget)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if showExerciseSolution {
                            CodePlateView(
                                title: "参考解答",
                                code: trimmedSolution,
                                showLineNumbers: false,
                                railColor: palette.jade
                            )
                        }
                    }
                }

                Button {
                    exerciseVerified = true
                    store.markCheckpointSolved(checkpointId)
                    store.markExerciseCompleted(exercise.id)
                    StudioHaptics.success()
                    let feedback = CompanionVoice.exerciseSuccess(
                        key: exercise.id,
                        context: "第 \(task.chapter.formattedNumber) 章微挑战已攻克"
                    )
                    onCelebration(
                        .verification,
                        feedback.title,
                        feedback.subtitle
                    )
                    store.showHud(
                        icon: "checkmark.circle.fill",
                        message: feedback.toast,
                        badge: feedback.badge,
                        tone: .jade
                    )
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: verified ? "checkmark.circle.fill" : "checkmark.shield")
                            .font(.caption.weight(.bold))
                            .accessibilityHidden(true)
                        Text(verified ? "已拿下这道微挑战" : "我搞定啦！点我打卡")
                            .font(EditorialFonts.scaled(13.5, weight: .bold, scale: fontScale))
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(
                    DuolingoTactileButtonStyle(
                        kind: verified ? .reduction : .reader,
                        foregroundColor: .white,
                        cornerRadius: 12,
                        lipHeight: 3,
                        compact: true
                    )
                )
                .accessibilityIdentifier("dailyReadingVerifyExerciseButton")
            }
        }
        .padding(isMasteryGate || showBonusExercise ? 15 : 13)
        .craftTactileCard(
            palette: palette,
            cornerRadius: StudioRadius.md,
            bevelColor: (isMasteryGate && gateNudgeActive)
                ? DuolingoTactileIconKind.reader.faceColor.opacity(0.65)
                : (verified ? palette.verified.opacity(0.32) : nil)
        )
        .accessibilityIdentifier("dailyReadingExerciseChallengeCard")
    }
}

// MARK: - Step 2: Inline Interactive Practice (Short Reduction OR Typed Hole)

private struct DailyPracticeStepView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    let task: DailyPracticeTask
    let onOpenFullStudio: (AppMode) -> Void
    let onCelebration: (StudioCelebrationKind, String, String?) -> Void
    let onComplete: () -> Void

    @State private var selectedKind: DailyPracticeKind
    // Reduction stepper state
    @State private var reductionStepIndex: Int = 0
    @State private var reductionSolved: Bool = false
    // Typed Hole state
    @State private var selectedCandidateId: String? = nil
    @State private var verifiedCandidateId: String? = nil
    @State private var holeSolved: Bool = false
    @State private var showConstraints: Bool = false
    @State private var wrongHoleShake: CGFloat = 0

    init(
        task: DailyPracticeTask,
        onOpenFullStudio: @escaping (AppMode) -> Void,
        onCelebration: @escaping (StudioCelebrationKind, String, String?) -> Void,
        onComplete: @escaping () -> Void
    ) {
        self.task = task
        self.onOpenFullStudio = onOpenFullStudio
        self.onCelebration = onCelebration
        self.onComplete = onComplete
        self._selectedKind = State(initialValue: task.effectiveKind(preferred: nil))
    }

    private var activeKind: DailyPracticeKind {
        task.effectiveKind(preferred: selectedKind)
    }

    private var isPracticeSolved: Bool {
        switch activeKind {
        case .reduction:
            guard let variant = task.reductionVariant, !variant.steps.isEmpty else {
                return true
            }
            return reductionSolved
        case .typedHole:
            guard task.typedHole != nil else {
                return true
            }
            return holeSolved
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    practiceHeader

                    switch activeKind {
                    case .reduction:
                        if let scenario = task.reductionScenario, let variant = task.reductionVariant {
                            inlineReductionBody(scenario: scenario, variant: variant)
                        } else {
                            fallbackEmptyPractice
                        }
                    case .typedHole:
                        if let hole = task.typedHole {
                            inlineTypedHoleBody(hole: hole)
                        } else {
                            fallbackEmptyPractice
                        }
                    }

                    // Optional non-intrusive link to full studio workspace
                    Button {
                        StudioHaptics.selection()
                        onOpenFullStudio(activeKind == .reduction ? .reduction : .typeclass)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: activeKind == .reduction ? "arrow.triangle.branch" : "point.3.connected.trianglepath.dotted")
                                .font(.caption.weight(.semibold))
                            Text(activeKind == .reduction ? "打开完整归约实验室" : "打开完整 Typed Holes 工坊")
                                .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                            Image(systemName: "arrow.up.right")
                                .font(.caption2.weight(.bold))
                        }
                        .foregroundStyle(palette.secondaryInk)
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .dailyAdaptiveColumn(isRegular: horizontalSizeClass == .regular)
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
            }

            // ONE prominent tactile primary CTA at the bottom
            pinnedPracticeBottomBar
        }
    }

    private var practiceHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("步骤 2 · 动手微练习")
                    .font(EditorialFonts.scaled(11.5, weight: .bold, scale: fontScale))
                    .foregroundStyle(activeKind.iconKind.foregroundAccent(isDark: palette.isDark))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(
                        Capsule(style: .continuous)
                            .fill(activeKind.iconKind.tintFill(isDark: palette.isDark))
                    )

                Spacer(minLength: 4)

                if task.canSwitchModality {
                    HStack(spacing: 4) {
                        ForEach(DailyPracticeKind.allCases) { kind in
                            let isSelected = activeKind == kind
                            Button {
                                StudioHaptics.selection()
                                EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                                    selectedKind = kind
                                }
                            } label: {
                                Text(kind.title)
                                    .font(EditorialFonts.scaled(11.5, weight: isSelected ? .bold : .medium, scale: fontScale))
                                    .foregroundStyle(isSelected ? kind.iconKind.foregroundAccent(isDark: palette.isDark) : palette.secondaryInk)
                                    .padding(.horizontal, 10)
                                    .frame(minHeight: 34)
                                    .background(
                                        Capsule(style: .continuous)
                                            .fill(isSelected ? kind.iconKind.tintFill(isDark: palette.isDark) : palette.folio)
                                    )
                            }
                            .buttonStyle(.plain)
                            .frame(minHeight: EditorialMetrics.minTapTarget)
                            .contentShape(Rectangle())
                        }
                    }
                }
            }
        }
    }

    // MARK: Inline Short Reduction (3–5 Steps)

    private func inlineReductionBody(scenario: ReductionScenario, variant: ReductionVariant) -> some View {
        let steps = variant.steps
        let safeIndex = min(max(reductionStepIndex, 0), max(steps.count - 1, 0))
        let isNormalForm = safeIndex >= max(steps.count - 1, 0)

        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(scenario.title)
                    .font(EditorialFonts.scaled(20, weight: .bold, design: .serif, scale: fontScale))
                    .foregroundStyle(palette.ink)
                    .fixedSize(horizontal: false, vertical: true)

                Text("\(variant.label) · 共 \(max(steps.count - 1, 1)) 步归约 · 约 \(task.estimatedMinutes) 分钟")
                    .font(EditorialFonts.scaledFootnote(fontScale).monospacedDigit())
                    .foregroundStyle(palette.secondaryInk)
            }

            // Step progress chips
            HStack(spacing: 6) {
                ForEach(0..<steps.count, id: \.self) { idx in
                    Capsule(style: .continuous)
                        .fill(
                            idx < safeIndex
                                ? palette.jade
                                : (idx == safeIndex ? DuolingoTactileIconKind.reduction.faceColor : palette.hairline)
                        )
                        .frame(height: 6)
                        .frame(maxWidth: .infinity)
                }
            }

            if steps.indices.contains(safeIndex) {
                let step = steps[safeIndex]

                // Sculpted Expression Stage Card
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        HStack(spacing: 6) {
                            if isNormalForm || reductionSolved {
                                StudioNormalFormSealLottie(size: 20, isPlaying: !reduceMotion)
                            }
                            Text(isNormalForm ? "范式 (Normal Form)" : "第 \(safeIndex + 1) / \(steps.count) 态")
                                .font(EditorialFonts.scaledCode(11.5, weight: .bold, scale: fontScale).monospacedDigit())
                                .foregroundStyle(isNormalForm ? palette.jade : DuolingoTactileIconKind.reduction.foregroundAccent(isDark: palette.isDark))
                        }

                        Spacer(minLength: 8)

                        Text(step.rule)
                            .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(palette.codeHeader)
                            )
                            .lineLimit(1)
                    }

                    // Active expression with highlighted redex
                    VStack(alignment: .leading, spacing: 8) {
                        reductionExpressionText(step: step, isNormalForm: isNormalForm)
                            .font(EditorialFonts.scaledCode(15, weight: .medium, scale: fontScale))
                            .lineSpacing(5)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                            .background(
                                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                    .fill(palette.codeWell)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                            .strokeBorder(
                                                isNormalForm ? palette.jade.opacity(0.45) : palette.hairline,
                                                lineWidth: isNormalForm ? 1.2 : 0.75
                                            )
                                    )
                            )

                        EditorialInlineText(
                            step.explanation,
                            font: EditorialFonts.scaled(14, scale: fontScale),
                            color: palette.secondaryInk,
                            codePointSize: 13,
                            lineSpacing: 3.5
                        )
                    }

                    if let heap = step.heapNote, !heap.isEmpty {
                        CompactInlineFeedbackCallout(
                            tone: .info,
                            shortMessage: "堆与 Thunk 状态：\(heap)",
                            initiallyExpanded: false
                        )
                    }
                }
                .padding(16)
                .craftTactileCard(
                    palette: palette,
                    cornerRadius: StudioRadius.md,
                    bevelColor: (isNormalForm ? palette.jade : DuolingoTactileIconKind.reduction.lipColor).opacity(palette.isDark ? 0.38 : 0.24)
                )

                if safeIndex > 0 {
                    Button {
                        StudioHaptics.selection()
                        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                            reductionStepIndex = max(0, safeIndex - 1)
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.uturn.backward")
                                .font(.caption.weight(.semibold))
                            Text("退回上一步瞄一眼")
                                .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                        }
                        .foregroundStyle(palette.secondaryInk)
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                    }
                    .buttonStyle(.plain)
                }

                if isNormalForm {
                    let nfFeedback = CompanionVoice.reductionNormalForm(key: scenario.id)
                    CompactInlineFeedbackCallout(
                        tone: .verified,
                        shortMessage: "\(nfFeedback.title) \(nfFeedback.subtitle)",
                        whyTitle: "本例核心洞察",
                        detailedExplanation: variant.summary.isEmpty ? scenario.tagline : variant.summary,
                        initiallyExpanded: false
                    )
                }
            }
        }
    }

    private func reductionExpressionText(step: ReductionStep, isNormalForm: Bool) -> Text {
        var combined = HaskellSyntaxHighlighter.highlight(step.before)
        if !step.redex.isEmpty {
            var redexAttr = AttributedString(step.redex)
            redexAttr.foregroundColor = isNormalForm ? palette.jade : palette.vermilion
            redexAttr.backgroundColor = isNormalForm
                ? palette.jadeTint.opacity(0.85)
                : palette.vermilionTint.opacity(0.95)
            redexAttr.font = EditorialFonts.scaledCode(15, weight: .bold, scale: fontScale)
            combined.append(redexAttr)
        }
        combined.append(HaskellSyntaxHighlighter.highlight(step.after))
        return Text(combined)
    }

    // MARK: Inline Typed Hole Challenge

    private func inlineTypedHoleBody(hole: TypedHoleChallenge) -> some View {
        let verifiedCandidate = verifiedCandidateId.flatMap { id in
            hole.candidates.first(where: { $0.id == id })
        }

        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                EditorialInlineText(
                    hole.title,
                    font: EditorialFonts.scaled(20, weight: .bold, design: .serif, scale: fontScale),
                    color: palette.ink,
                    codePointSize: 18,
                    lineSpacing: 3,
                    showCodeBackground: false
                )

                Text("\(hole.conceptTag) · 约 \(task.estimatedMinutes) 分钟")
                    .font(EditorialFonts.scaledFootnote(fontScale).monospacedDigit())
                    .foregroundStyle(palette.secondaryInk)
            }

            // Hole Expression Plate
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Text("GHC 推断空洞类型")
                        .font(EditorialFonts.scaled(11.5, weight: .bold, scale: fontScale))
                        .foregroundStyle(DuolingoTactileIconKind.graph.foregroundAccent(isDark: palette.isDark))
                    Spacer(minLength: 6)
                    if let tc = hole.relatedTypeclass {
                        Text(tc)
                            .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale))
                            .foregroundStyle(palette.secondaryInk)
                    }
                }

                typedHoleExpressionText(hole: hole)
                    .font(EditorialFonts.scaledCode(14.5, weight: .medium, scale: fontScale))
                    .lineSpacing(5)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(13)
                    .background(
                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                            .fill(palette.codeWell)
                    )

                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("_ ::")
                        .font(EditorialFonts.scaledCode(13, weight: .bold, scale: fontScale))
                        .foregroundStyle(DuolingoTactileIconKind.graph.foregroundAccent(isDark: palette.isDark))
                    Text(HaskellSyntaxHighlighter.highlight(hole.inferredHoleType))
                        .font(EditorialFonts.scaledCode(13, weight: .medium, scale: fontScale))
                        .fixedSize(horizontal: false, vertical: true)
                }

                if !hole.unificationSteps.isEmpty {
                    Button {
                        StudioHaptics.selection()
                        EditorialMotion.perform(EditorialMotion.disclosure, reduceMotion: reduceMotion) {
                            showConstraints.toggle()
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text(showConstraints ? "收起约束推导" : "查看类型约束推导（\(hole.unificationSteps.count) 步）")
                                .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                                .foregroundStyle(palette.accent)
                            EditorialDisclosureChevron(isExpanded: showConstraints, tint: palette.accent)
                            Spacer(minLength: 0)
                        }
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if showConstraints {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(hole.unificationSteps) { uStep in
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("\(uStep.step). \(uStep.source) · \(uStep.constraint)")
                                        .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale))
                                        .foregroundStyle(palette.ink)
                                    EditorialInlineText(
                                        uStep.detail,
                                        font: EditorialFonts.scaled(12.5, scale: fontScale),
                                        color: palette.secondaryInk,
                                        codePointSize: 12,
                                        lineSpacing: 2.5
                                    )
                                }
                            }
                        }
                        .padding(.top, 2)
                    }
                }
            }
            .padding(15)
            .craftTactileCard(palette: palette, cornerRadius: StudioRadius.md)

            // Candidate Cards
            VStack(alignment: .leading, spacing: 8) {
                Text("挑一块拼图塞进空洞 `_`，让类型严丝合缝")
                    .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)

                VStack(spacing: 9) {
                    ForEach(hole.candidates) { candidate in
                        let isSelected = selectedCandidateId == candidate.id
                        let isVerified = verifiedCandidateId == candidate.id
                        let borderColor: Color = {
                            if isVerified {
                                return candidate.isValid ? palette.verified : palette.vermilion
                            }
                            return isSelected
                                ? DuolingoTactileIconKind.graph.faceColor
                                : palette.hairline
                        }()
                        let bgColor: Color = {
                            if isVerified {
                                return candidate.isValid ? palette.verifiedTint : palette.vermilionTint
                            }
                            return isSelected
                                ? DuolingoTactileIconKind.graph.tintFill(isDark: palette.isDark)
                                : palette.folio
                        }()

                        Button {
                            StudioHaptics.selection()
                            selectedCandidateId = candidate.id
                            if verifiedCandidateId != nil && !holeSolved {
                                verifiedCandidateId = nil
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(HaskellSyntaxHighlighter.highlight(candidate.code))
                                        .font(EditorialFonts.scaledCode(14.5, weight: .semibold, scale: fontScale))
                                        .fixedSize(horizontal: false, vertical: true)
                                    Spacer(minLength: 8)
                                    if isVerified {
                                        Image(systemName: candidate.isValid ? "checkmark.circle.fill" : "xmark.circle.fill")
                                            .foregroundStyle(candidate.isValid ? palette.verified : palette.vermilion)
                                    } else if isSelected {
                                        Image(systemName: "record.circle.fill")
                                            .foregroundStyle(DuolingoTactileIconKind.graph.foregroundAccent(isDark: palette.isDark))
                                    }
                                }

                                Text(candidate.typeSignature)
                                    .font(EditorialFonts.scaledCode(12, weight: .regular, scale: fontScale))
                                    .foregroundStyle(palette.secondaryInk)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(13)
                            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                    .fill(bgColor)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                            .strokeBorder(borderColor, lineWidth: (isSelected || isVerified) ? 1.4 : 0.75)
                                    )
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .modifier(EditorialShakeEffect(animatableData: wrongHoleShake))
            }

            // Conversational inline feedback via CompactInlineFeedbackCallout
            if let checked = verifiedCandidate {
                if checked.isValid {
                    let feedback = CompanionVoice.typedHoleSuccess(
                        key: hole.id,
                        typeText: hole.inferredHoleType
                    )
                    let evalSuffix = checked.evalResult.map { "求值结果：\($0)" } ?? feedback.subtitle
                    CompactInlineFeedbackCallout(
                        tone: .verified,
                        shortMessage: "\(feedback.title) \(evalSuffix)",
                        whyTitle: "为什么成立？",
                        detailedExplanation: checked.explanation,
                        initiallyExpanded: false
                    )
                } else {
                    let nudge = CompanionVoice.typedHoleMiss(key: "\(hole.id)-\(checked.id)")
                    let detailText: String = {
                        if let err = checked.ghcError, !err.isEmpty {
                            return "\(checked.explanation)\n\nGHC 诊断：`\(err)`"
                        }
                        return checked.explanation
                    }()
                    CompactInlineFeedbackCallout(
                        tone: .error,
                        shortMessage: "\(nudge.headline) \(nudge.hint)",
                        whyTitle: "看看 GHC 怎么说",
                        detailedExplanation: detailText,
                        initiallyExpanded: false
                    )
                }
            }
        }
    }

    private func typedHoleExpressionText(hole: TypedHoleChallenge) -> Text {
        var combined = HaskellSyntaxHighlighter.highlight(hole.exprBefore)
        let filledCode: String = {
            if holeSolved,
               let id = verifiedCandidateId,
               let hit = hole.candidates.first(where: { $0.id == id }) {
                return hit.code
            }
            return hole.holeDisplay.isEmpty ? "_" : hole.holeDisplay
        }()
        var holeAttr = AttributedString(" \(filledCode) ")
        holeAttr.foregroundColor = holeSolved
            ? palette.verified
            : DuolingoTactileIconKind.graph.foregroundAccent(isDark: palette.isDark)
        holeAttr.backgroundColor = holeSolved
            ? palette.verifiedTint
            : DuolingoTactileIconKind.graph.tintFill(isDark: palette.isDark)
        holeAttr.font = EditorialFonts.scaledCode(14.5, weight: .bold, scale: fontScale)
        combined.append(holeAttr)
        combined.append(HaskellSyntaxHighlighter.highlight(hole.exprAfter))
        return Text(combined)
    }

    private var fallbackEmptyPractice: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("正在载入本章微练习…")
                .font(EditorialFonts.scaledCardTitle(fontScale))
                .foregroundStyle(palette.ink)
            Text("你也可以直接继续下一步速查对照卡。")
                .font(EditorialFonts.scaledFootnote(fontScale))
                .foregroundStyle(palette.secondaryInk)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .craftTactileCard(palette: palette, cornerRadius: StudioRadius.md)
    }

    // MARK: Single Pinned Primary Tactile CTA

    private var pinnedPracticeBottomBar: some View {
        VStack(spacing: 0) {
            HairlineDivider(structural: true)

            Group {
                switch activeKind {
                case .reduction:
                    reductionPrimaryCTA
                case .typedHole:
                    typedHolePrimaryCTA
                }
            }
            .dailyAdaptiveColumn(isRegular: horizontalSizeClass == .regular)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .background(palette.elevatedSurface.ignoresSafeArea(edges: .bottom))
    }

    @ViewBuilder
    private var reductionPrimaryCTA: some View {
        if let variant = task.reductionVariant, !variant.steps.isEmpty {
            let lastIdx = variant.steps.count - 1
            let isAtNormalForm = reductionStepIndex >= lastIdx && isPracticeSolved

            Button {
                if isAtNormalForm {
                    StudioHaptics.impact()
                    onComplete()
                } else {
                    let nextIdx = min(reductionStepIndex + 1, lastIdx)
                    EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                        reductionStepIndex = nextIdx
                    }
                    if nextIdx >= lastIdx {
                        reductionSolved = true
                        StudioHaptics.success()
                        let nfFeedback = CompanionVoice.reductionNormalForm(
                            key: task.reductionScenario?.id ?? task.taskId
                        )
                        onCelebration(.normalForm, nfFeedback.title, nfFeedback.subtitle)
                        store.showHud(
                            icon: "checkmark.seal.fill",
                            message: nfFeedback.toast,
                            badge: "2/3",
                            tone: .jade
                        )
                    } else {
                        StudioHaptics.selection()
                    }
                }
            } label: {
                HStack(spacing: 7) {
                    Text(
                        isAtNormalForm
                            ? "走起，看看速查对照"
                            : (lastIdx > 0 ? "拆这一步！（\(reductionStepIndex + 1)/\(lastIdx)）" : "验证最简范式")
                    )
                    .font(EditorialFonts.scaled(15, weight: .bold, scale: fontScale))
                    Image(systemName: isAtNormalForm ? "arrow.right" : "play.fill")
                        .font(.caption.weight(.bold))
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(
                DuolingoTactileButtonStyle(
                    kind: .reduction,
                    foregroundColor: .white,
                    cornerRadius: 14,
                    lipHeight: 3.5
                )
            )
            .accessibilityIdentifier("dailyPracticeReductionCTA")
        } else {
            Button {
                StudioHaptics.impact()
                onComplete()
            } label: {
                Text("继续下一步")
                    .font(EditorialFonts.scaled(15, weight: .bold, scale: fontScale))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(DuolingoTactileButtonStyle(kind: .reduction))
        }
    }

    @ViewBuilder
    private var typedHolePrimaryCTA: some View {
        if let hole = task.typedHole {
            let canProceed = holeSolved && isPracticeSolved
            Button {
                if canProceed {
                    StudioHaptics.impact()
                    onComplete()
                } else if let chosenId = selectedCandidateId,
                          let candidate = hole.candidates.first(where: { $0.id == chosenId }) {
                    verifiedCandidateId = chosenId
                    store.recordTypedHoleSelection(
                        holeId: hole.id,
                        candidateId: candidate.id,
                        isSolved: candidate.isValid
                    )
                    if candidate.isValid {
                        holeSolved = true
                        StudioHaptics.success()
                        let feedback = CompanionVoice.typedHoleSuccess(
                            key: hole.id,
                            typeText: hole.inferredHoleType
                        )
                        onCelebration(.verification, feedback.title, feedback.subtitle)
                        store.showHud(
                            icon: "checkmark.circle.fill",
                            message: feedback.toast,
                            badge: "2/3",
                            tone: .jade
                        )
                    } else {
                        StudioHaptics.softError()
                        if !reduceMotion {
                            withAnimation(EditorialMotion.gentleShake) {
                                wrongHoleShake += 1
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 7) {
                    Text(canProceed ? "走起，看看速查对照" : "塞进空洞试试看")
                        .font(EditorialFonts.scaled(15, weight: .bold, scale: fontScale))
                    Image(systemName: canProceed ? "arrow.right" : "checkmark")
                        .font(.caption.weight(.bold))
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(
                DuolingoTactileButtonStyle(
                    kind: canProceed ? .reduction : .graph,
                    foregroundColor: .white,
                    cornerRadius: 14,
                    lipHeight: 3.5
                )
            )
            .disabled(!canProceed && selectedCandidateId == nil)
            .accessibilityIdentifier("dailyPracticeTypedHoleCTA")
        } else {
            Button {
                StudioHaptics.impact()
                onComplete()
            } label: {
                Text("继续下一步")
                    .font(EditorialFonts.scaled(15, weight: .bold, scale: fontScale))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(DuolingoTactileButtonStyle(kind: .graph))
        }
    }
}

// MARK: - Step 3: Optional Inline Quick Reference Contrast Card

private struct DailyReferenceStepView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    let task: DailyReferenceTask
    let onOpenFullReference: (AppMode) -> Void
    let onComplete: () -> Void
    let onSkipToResult: () -> Void

    @State private var selectedKind: DailyReferenceKind

    init(
        task: DailyReferenceTask,
        onOpenFullReference: @escaping (AppMode) -> Void,
        onComplete: @escaping () -> Void,
        onSkipToResult: @escaping () -> Void
    ) {
        self.task = task
        self.onOpenFullReference = onOpenFullReference
        self.onComplete = onComplete
        self.onSkipToResult = onSkipToResult
        self._selectedKind = State(initialValue: task.effectiveKind(preferred: nil))
    }

    private var activeKind: DailyReferenceKind {
        task.effectiveKind(preferred: selectedKind)
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Header + optional toggle between Hackage signature & FP Pattern
                    HStack(spacing: 8) {
                        Text("步骤 3 · 速查对照卡（可选）")
                            .font(EditorialFonts.scaled(11.5, weight: .bold, scale: fontScale))
                            .foregroundStyle(DuolingoTactileIconKind.reference.foregroundAccent(isDark: palette.isDark))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(DuolingoTactileIconKind.reference.tintFill(isDark: palette.isDark))
                            )

                        Spacer(minLength: 4)

                        if task.canSwitchModality {
                            Button {
                                StudioHaptics.selection()
                                EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                                    selectedKind = (activeKind == .hackage) ? .pattern : .hackage
                                }
                            } label: {
                                Text(activeKind == .hackage ? "切换模式卡" : "切换签名卡")
                                    .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
                                    .foregroundStyle(palette.accent)
                                    .frame(minHeight: EditorialMetrics.minTapTarget)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    switch activeKind {
                    case .hackage:
                        if let sig = task.hackageSignature {
                            inlineHackageCard(signature: sig)
                        }
                    case .pattern:
                        if let pattern = task.fpPattern {
                            inlinePatternContrastCard(pattern: pattern)
                        }
                    }

                    Button {
                        StudioHaptics.selection()
                        onOpenFullReference(activeKind == .hackage ? .hackage : .patterns)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: activeKind == .hackage ? "books.vertical" : "square.stack.3d.up")
                                .font(.caption.weight(.semibold))
                            Text(activeKind == .hackage ? "在 Hackage 速查中展开更多" : "在实战模式中阅读全文")
                                .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                            Image(systemName: "arrow.up.right")
                                .font(.caption2.weight(.bold))
                        }
                        .foregroundStyle(palette.secondaryInk)
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                    }
                    .buttonStyle(.plain)
                }
                .dailyAdaptiveColumn(isRegular: horizontalSizeClass == .regular)
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
            }

            // Pinned bottom bar with primary tactile CTA + optional skip
            VStack(spacing: 6) {
                HairlineDivider(structural: true)

                VStack(spacing: 4) {
                    Button {
                        StudioHaptics.success()
                        onComplete()
                    } label: {
                        HStack(spacing: 7) {
                            Text("收进口袋！完成今日日课")
                                .font(EditorialFonts.scaled(15, weight: .bold, scale: fontScale))
                            Image(systemName: "checkmark")
                                .font(.caption.weight(.bold))
                                .accessibilityHidden(true)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(
                        DuolingoTactileButtonStyle(
                            kind: .reference,
                            foregroundColor: .white,
                            cornerRadius: 14,
                            lipHeight: 3.5
                        )
                    )
                    .accessibilityIdentifier("dailyReferenceCompleteButton")

                    Button {
                        StudioHaptics.selection()
                        onSkipToResult()
                    } label: {
                        Text("先跳过速查，直接看今日战绩")
                            .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .dailyAdaptiveColumn(isRegular: horizontalSizeClass == .regular)
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 6)
            }
            .background(palette.elevatedSurface.ignoresSafeArea(edges: .bottom))
        }
    }

    private func inlineHackageCard(signature: HackageSignature) -> some View {
        let isBookmarked = store.isHackageBookmarked(signature.id)

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(signature.name)
                        .font(EditorialFonts.scaledCode(20, weight: .bold, scale: fontScale))
                        .foregroundStyle(palette.ink)
                    Text("\(signature.module) · \(signature.category)")
                        .font(EditorialFonts.scaledFootnote(fontScale))
                        .foregroundStyle(palette.secondaryInk)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Button {
                    StudioHaptics.tap()
                    store.toggleHackageBookmark(signature.id)
                    let nowBookmarked = store.isHackageBookmarked(signature.id)
                    StudioBookmarkFeedback.showHud(
                        store: store,
                        isBookmarked: nowBookmarked,
                        addedMessage: "已把 \(signature.name) 装进收藏夹",
                        removedMessage: "已移出收藏：\(signature.name)"
                    )
                } label: {
                    Image(systemName: isBookmarked ? "bookmark.fill" : "bookmark")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(isBookmarked ? palette.vermilion : palette.secondaryInk)
                        .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isBookmarked ? "取消收藏 \(signature.name)" : "收藏 \(signature.name)")
            }

            CodePlateView(
                title: "类型签名",
                code: signature.signature,
                showLineNumbers: false
            )

            EditorialInlineText(
                signature.summary,
                font: EditorialFonts.readerBody(scale: fontScale),
                color: palette.ink,
                codePointSize: fontScale.codePointSize,
                lineSpacing: fontScale.lineSpacing
            )

            if let example = signature.example, !example.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                CodePlateView(
                    title: "简明示例",
                    code: example,
                    showLineNumbers: false
                )
            }

            if let pitfall = signature.pitfall, !pitfall.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                CompactInlineFeedbackCallout(
                    tone: .warning,
                    shortMessage: "实战注意点",
                    whyTitle: "展开说明",
                    detailedExplanation: pitfall,
                    initiallyExpanded: true
                )
            }
        }
        .padding(16)
        .craftTactileCard(
            palette: palette,
            cornerRadius: StudioRadius.lg,
            bevelColor: DuolingoTactileIconKind.reference.lipColor.opacity(palette.isDark ? 0.34 : 0.22)
        )
    }

    private func inlinePatternContrastCard(pattern: FPPatternItem) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("模式 \(pattern.num) · \(pattern.category)")
                    .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale))
                    .foregroundStyle(DuolingoTactileIconKind.reference.foregroundAccent(isDark: palette.isDark))

                Text(pattern.title)
                    .font(EditorialFonts.scaled(20, weight: .bold, design: .serif, scale: fontScale))
                    .foregroundStyle(palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }

            EditorialInlineText(
                pattern.summary,
                font: EditorialFonts.scaled(14.5, scale: fontScale),
                color: palette.secondaryInk,
                codePointSize: 13,
                lineSpacing: 3.5
            )

            if !pattern.antiPatternCode.isEmpty {
                CodePlateView(
                    title: "反模式（慎用）",
                    code: pattern.antiPatternCode,
                    showLineNumbers: false,
                    railColor: palette.vermilion
                )
            }

            if !pattern.idiomaticCode.isEmpty {
                CodePlateView(
                    title: "地道纯函数式写法",
                    code: pattern.idiomaticCode,
                    showLineNumbers: false,
                    railColor: palette.jade
                )
            }

            if !pattern.keyTakeaways.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(pattern.keyTakeaways.prefix(2)), id: \.self) { point in
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(palette.jade)
                                .padding(.top, 4)
                            EditorialInlineText(
                                point,
                                font: EditorialFonts.scaled(13.5, scale: fontScale),
                                color: palette.ink,
                                codePointSize: 12.5,
                                lineSpacing: 3
                            )
                        }
                    }
                }
            }
        }
        .padding(16)
        .craftTactileCard(
            palette: palette,
            cornerRadius: StudioRadius.lg,
            bevelColor: DuolingoTactileIconKind.reference.lipColor.opacity(palette.isDark ? 0.34 : 0.22)
        )
    }
}

// MARK: - Shared Craft × Duolingo Visual Subcomponents

private struct DailyProgressPillBar: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let progress: CGFloat
    let isComplete: Bool

    var body: some View {
        let clamped = min(max(progress, 0.0), 1.0)
        let fillColor = isComplete ? palette.jade : DuolingoTactileIconKind.daily.faceColor
        let visualScale = clamped > 0 ? max(clamped, 0.06) : 0.001

        ZStack(alignment: .leading) {
            Capsule(style: .continuous)
                .fill(palette.isDark ? Color.white.opacity(0.09) : palette.linen)

            Capsule(style: .continuous)
                .fill(fillColor)
                .overlay(alignment: .top) {
                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(palette.isDark ? 0.28 : 0.40))
                        .frame(height: 3)
                        .padding(.horizontal, 6)
                        .padding(.top, 2)
                }
                .scaleEffect(x: visualScale, y: 1.0, anchor: .leading)
                .opacity(clamped > 0 ? 1.0 : 0.0)
                .animation(
                    EditorialMotion.resolve(
                        .spring(response: 0.42, dampingFraction: 0.78),
                        reduceMotion: reduceMotion
                    ),
                    value: clamped
                )
        }
        .clipShape(Capsule(style: .continuous))
        .frame(height: 10)
        .accessibilityHidden(true)
    }
}

/// Compact, calm 7-day daily study rhythm strip (Zero XP / Zero Leagues).
private struct StudySevenDayRhythmStrip: View {
    @Environment(\.editorialPalette) private var palette

    let days: [StudyRhythmDay]
    var compact: Bool = false

    var body: some View {
        let dotSize: CGFloat = compact ? 16 : 18
        let activeCount = days.filter(\.isActive).count

        HStack(spacing: compact ? 3.5 : 4.5) {
            ForEach(days) { day in
                let fillColor: Color = {
                    if day.isActive {
                        return day.isToday ? palette.jade : palette.jade.opacity(palette.isDark ? 0.82 : 0.88)
                    }
                    if day.isToday {
                        return DuolingoTactileIconKind.daily.tintFill(isDark: palette.isDark)
                    }
                    return palette.isDark ? Color.white.opacity(0.09) : palette.linen
                }()
                let textColor: Color = {
                    if day.isActive { return .white }
                    if day.isToday {
                        return DuolingoTactileIconKind.daily.foregroundAccent(isDark: palette.isDark)
                    }
                    return palette.mutedInk
                }()
                let ringColor: Color = {
                    if day.isToday && !day.isActive {
                        return DuolingoTactileIconKind.daily.faceColor
                    }
                    if day.isToday && day.isActive {
                        return palette.jade.opacity(0.45)
                    }
                    return Color.clear
                }()

                ZStack {
                    Circle()
                        .fill(fillColor)
                        .overlay(
                            Circle()
                                .strokeBorder(ringColor, lineWidth: day.isToday ? 1.25 : 0)
                        )

                    Text(day.shortLabel)
                        .font(.system(size: compact ? 8.5 : 9.5, weight: (day.isActive || day.isToday) ? .bold : .medium))
                        .foregroundStyle(textColor)
                }
                .frame(width: dotSize, height: dotSize)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("近 7 天学习节奏，已打卡 \(activeCount) 天")
        .accessibilityIdentifier("dailySevenDayRhythmStrip")
    }
}

/// 20-chapter tactile mastery dot matrix powered exclusively by persisted chapter/section/bookmark progress
/// (strictly zero XP, zero leagues, zero achievements).
private struct DailyChapterMasteryMatrixView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    let chapters: [Chapter]
    let activeChapterId: Int
    let completedChapterIds: Set<Int>
    let bookmarkedChapterIds: Set<Int>
    let completedSectionKeys: Set<String>
    var isCompactLandscape: Bool = false
    let onSelectChapter: ((Int) -> Void)?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 5), count: 10)

    private func completedSectionCount(in chapter: Chapter) -> Int {
        var count = 0
        for sec in chapter.sections {
            let key = AppStateStore.sectionChecklistKey(chapterId: chapter.id, sectionId: sec.id)
            if completedSectionKeys.contains(key) {
                count += 1
            }
        }
        return count
    }

    private var totalCompletedSections: Int {
        guard !chapters.isEmpty else { return completedSectionKeys.count }
        var total = 0
        for chapter in chapters {
            total += completedSectionCount(in: chapter)
        }
        return total
    }

    var body: some View {
        let total = max(chapters.count, 20)
        let completedCount = completedChapterIds.count
        let progressedSections = totalCompletedSections

        VStack(alignment: .leading, spacing: isCompactLandscape ? 6 : 8) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("20 章掌握脉络")
                    .font(EditorialFonts.scaled(isCompactLandscape ? 11.5 : 12.5, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)

                Spacer(minLength: 4)

                Text("已推进 \(progressedSections) 节 · 已精读 \(completedCount) / \(total) 章")
                    .font(EditorialFonts.scaledCode(isCompactLandscape ? 10.5 : 11, weight: .semibold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(progressedSections > 0 || completedCount > 0 ? palette.accent : palette.secondaryInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
            }

            LazyVGrid(columns: columns, spacing: isCompactLandscape ? 5 : 6) {
                ForEach(chapters) { chapter in
                    chapterDot(for: chapter)
                }
            }

            HStack(spacing: 10) {
                legendItem(color: palette.jade, label: "已精读")
                legendItem(color: palette.accent, label: "已推进")
                legendItem(color: DuolingoTactileIconKind.daily.faceColor, label: "当前", isRing: true)
                legendItem(color: palette.vermilion, label: "已收藏", isRing: true)
            }
            .padding(.top, 1)
        }
    }

    @ViewBuilder
    private func chapterDot(for chapter: Chapter) -> some View {
        let isCompleted = completedChapterIds.contains(chapter.id)
        let isBookmarked = bookmarkedChapterIds.contains(chapter.id)
        let isActive = chapter.id == activeChapterId
        let doneSections = completedSectionCount(in: chapter)
        let hasStarted = doneSections > 0

        let dotFill: Color = {
            if isCompleted {
                return palette.jade
            }
            if hasStarted {
                return palette.accent
            }
            if isActive {
                return DuolingoTactileIconKind.daily.tintFill(isDark: palette.isDark)
            }
            return palette.isDark ? Color.white.opacity(0.11) : palette.linen
        }()

        let textColor: Color = {
            if isCompleted || hasStarted {
                return .white
            }
            if isActive {
                return DuolingoTactileIconKind.daily.foregroundAccent(isDark: palette.isDark)
            }
            return palette.mutedInk
        }()

        let borderColor: Color = {
            if isBookmarked {
                return palette.vermilion
            }
            if isActive {
                return hasStarted || isCompleted ? palette.ink.opacity(0.55) : DuolingoTactileIconKind.daily.faceColor
            }
            return Color.clear
        }()

        let borderWidth: CGFloat = isBookmarked ? 1.5 : (isActive ? 1.4 : 0)

        let dotView = ZStack {
            RoundedRectangle(cornerRadius: isCompactLandscape ? 6 : 7, style: .continuous)
                .fill(dotFill)
                .overlay(
                    RoundedRectangle(cornerRadius: isCompactLandscape ? 6 : 7, style: .continuous)
                        .strokeBorder(borderColor, lineWidth: borderWidth)
                )

            Text("\(chapter.id)")
                .font(.system(size: isCompactLandscape ? 9.5 : 10, weight: (isCompleted || hasStarted || isActive) ? .bold : .medium, design: .monospaced).monospacedDigit())
                .foregroundStyle(textColor)
        }
        .frame(height: isCompactLandscape ? 20 : 23)

        let stateLabel: String = {
            if isCompleted { return "已精读" }
            if hasStarted { return "已推进 \(doneSections) 节" }
            if isActive { return "当前日课" }
            return "未开始"
        }()

        if let onSelectChapter {
            Button {
                onSelectChapter(chapter.id)
            } label: {
                dotView
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("第 \(chapter.id) 章 \(chapter.title)，\(stateLabel)\(isBookmarked ? "，已收藏" : "")")
        } else {
            dotView
                .accessibilityLabel("第 \(chapter.id) 章，\(stateLabel)")
        }
    }

    private func legendItem(color: Color, label: String, isRing: Bool = false) -> some View {
        HStack(spacing: 4) {
            if isRing {
                Circle()
                    .strokeBorder(color, lineWidth: 1.5)
                    .frame(width: 8, height: 8)
            } else {
                Circle()
                    .fill(color)
                    .frame(width: 8, height: 8)
            }
            Text(label)
                .font(EditorialFonts.scaled(10.5, weight: .medium, scale: fontScale))
                .foregroundStyle(palette.mutedInk)
        }
    }
}

// MARK: - iPad Regular Adaptive Column Helper

private extension View {
    /// Caps reading and card columns cleanly at `780pt` centered on iPad Regular while keeping full-bleed on iPhone Compact.
    func dailyAdaptiveColumn(isRegular: Bool, maxWidth: CGFloat = 780) -> some View {
        self
            .frame(maxWidth: isRegular ? maxWidth : .infinity, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
    }
}
