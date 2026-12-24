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

public struct DailyReadingTask: Equatable, Sendable {
    public let taskId: String
    public let chapter: Chapter
    public let section: ChapterSection
    public let sectionIndex: Int
    public let totalSections: Int
    public let previewParagraphs: [String]
    public let extraParagraphs: [String]
    public let keySnippet: CodeSnippet?
    public let takeawayQuiz: QuizQuestion?
    public let takeawayNotes: [String]

    public init(
        taskId: String,
        chapter: Chapter,
        section: ChapterSection,
        sectionIndex: Int,
        totalSections: Int,
        previewParagraphs: [String],
        extraParagraphs: [String],
        keySnippet: CodeSnippet?,
        takeawayQuiz: QuizQuestion?,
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
        self.takeawayQuiz = takeawayQuiz
        self.takeawayNotes = takeawayNotes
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
            let prefix = "::ch\(active.id)"
            let hasTodayProgress = todayCompleted.contains { $0.contains(prefix) }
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
        let readingPrefix = "daily::reading::ch\(chapter.id)::"
        let completedTodaySectionId: String? = todayCompleted
            .first(where: { $0.hasPrefix(readingPrefix) })
            .map { String($0.dropFirst(readingPrefix.count)) }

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
            let quizIndex = abs(chosenIndex + daySeed) % chapter.quizzes.count
            return chapter.quizzes[quizIndex]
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
            taskId: "\(readingPrefix)\(chosenSection.id)",
            chapter: chapter,
            section: chosenSection,
            sectionIndex: chosenIndex + 1,
            totalSections: max(sections.count, 1),
            previewParagraphs: previewParagraphs,
            extraParagraphs: extraParagraphs,
            keySnippet: keySnippet,
            takeawayQuiz: takeawayQuiz,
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

    /// Selects the crispest 3–5 step variant from a scenario so daily practice fits a 2–3 min rhythm.
    private static func selectShortReductionVariant(from scenario: ReductionScenario) -> ReductionVariant? {
        let nonEmpty = scenario.variants.filter { $0.steps.count >= 2 }
        guard !nonEmpty.isEmpty else { return scenario.variants.first }

        // Prefer 4–6 states (i.e. 3–5 reduction transitions), closest to 5 states (4 steps).
        let idealBand = nonEmpty.filter { (4...6).contains($0.steps.count) }
        if let bestIdeal = idealBand.min(by: { abs($0.steps.count - 5) < abs($1.steps.count - 5) }) {
            return bestIdeal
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

    public let launchRequest: DailyLessonLaunchRequest?
    public let onConsumeLaunchRequest: (UUID) -> Void
    public let onOpenChapterInReader: (Int, String?) -> Void
    public let onOpenStudioTab: (AppMode) -> Void

    @State private var selectedChapterOverride: Int? = nil
    @State private var activeSession: DailySessionPresentation? = nil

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
                    },
                    onOpenChapterInReader: { chapterId, sectionId in
                        activeSession = nil
                        onOpenChapterInReader(chapterId, sectionId)
                    },
                    onOpenStudioTab: { mode in
                        activeSession = nil
                        onOpenStudioTab(mode)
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
    }

    private var loadingPlaceholder: some View {
        VStack(spacing: 14) {
            DuolingoTactileIconView(kind: .daily, isActive: true, isDark: palette.isDark, size: 48)
            Text("正在编排今日日课…")
                .font(EditorialFonts.scaledCardTitle(fontScale))
                .foregroundStyle(palette.secondaryInk)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func homeScrollContent(plan: DailyLessonPlan) -> some View {
        let completedSet = todayCompletedIds
        let completedCount = store.todayCompletedCount(among: plan.allTaskIds)
        let firstUnfinished = plan.firstUnfinishedStep(completedTaskIds: completedSet)

        return ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                homeHeader(plan: plan)

                todayProgressCard(
                    plan: plan,
                    completedCount: completedCount
                )

                todayPathSection(
                    plan: plan,
                    completedSet: completedSet,
                    firstUnfinished: firstUnfinished
                )

                primaryDailyCTAButton(
                    plan: plan,
                    completedCount: completedCount,
                    firstUnfinished: firstUnfinished
                )

                studioQuickLinksCard(plan: plan)
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 32)
        }
    }

    private func homeHeader(plan: DailyLessonPlan) -> some View {
        HStack(alignment: .center, spacing: 14) {
            DuolingoTactileIconView(
                kind: .daily,
                isActive: true,
                isDark: palette.isDark,
                size: 44
            )

            VStack(alignment: .leading, spacing: 3) {
                Text("今日微课 · 约 5–8 分钟")
                    .font(
                        EditorialFonts.scaled(
                            11.5,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        )
                    )
                    .foregroundStyle(DuolingoTactileIconKind.daily.foregroundAccent(isDark: palette.isDark))
                    .lineLimit(1)

                Text("第 \(plan.targetChapter.formattedNumber) 章 · \(plan.targetChapter.title)")
                    .font(
                        EditorialFonts.scaled(
                            19,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .bold, bold: .bold),
                            design: .serif,
                            scale: fontScale
                        )
                    )
                    .foregroundStyle(palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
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
        completedCount: Int
    ) -> some View {
        let fraction = CGFloat(min(max(completedCount, 0), 3)) / 3.0
        let statusLine: String = {
            switch completedCount {
            case 0: return "读一小节、做一道推导，稳步打磨函数式直觉"
            case 1: return "已完成起步精读，接着动手练一道短推导"
            case 2: return "核心任务已达标，再看一张速查卡即可收官"
            default: return "今日 3 项日课已圆满完成，随时可深入本章"
            }
        }()

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 14) {
                // Circular tactile progress ring
                ZStack {
                    Circle()
                        .stroke(
                            palette.isDark ? Color.white.opacity(0.10) : palette.hairline.opacity(0.9),
                            lineWidth: 6.5
                        )

                    Circle()
                        .trim(from: 0, to: max(fraction, 0.03))
                        .stroke(
                            completedCount >= 3
                                ? palette.jade
                                : DuolingoTactileIconKind.daily.faceColor,
                            style: StrokeStyle(lineWidth: 6.5, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .animation(
                            EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                            value: completedCount
                        )

                    VStack(spacing: 0) {
                        Text("\(completedCount)/3")
                            .font(EditorialFonts.scaledCode(13.5, weight: .bold, scale: fontScale).monospacedDigit())
                            .foregroundStyle(palette.ink)
                    }
                }
                .frame(width: 54, height: 54)
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text("今日 \(completedCount) / 3 项")
                            .font(
                                EditorialFonts.scaled(
                                    16.5,
                                    weight: EditorialFonts.weight(for: legibilityWeight, regular: .bold, bold: .bold),
                                    scale: fontScale
                                )
                            )
                            .foregroundStyle(palette.ink)
                            .monospacedDigit()

                        if completedCount >= 3 {
                            Text("已收官")
                                .font(EditorialFonts.scaled(10.5, weight: .bold, scale: fontScale))
                                .foregroundStyle(palette.jade)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2.5)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(palette.jadeTint)
                                )
                        }
                    }

                    Text(statusLine)
                        .font(EditorialFonts.scaledFootnote(fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            // Sleek Duolingo tactile progress bar
            DailyProgressPillBar(
                progress: fraction,
                isComplete: completedCount >= 3
            )

            HairlineDivider()

            // 20-Chapter Mastery Color-Dot Matrix (Zero XP / Zero Streaks / Zero Achievements)
            DailyChapterMasteryMatrixView(
                chapters: repository.chapters,
                activeChapterId: plan.targetChapter.id,
                completedChapterIds: store.completedChapterIds,
                bookmarkedChapterIds: store.bookmarkedChapterIds,
                completedSectionKeys: store.completedSectionKeys,
                onSelectChapter: { chapterId in
                    StudioHaptics.selection()
                    selectedChapterOverride = chapterId
                }
            )
        }
        .padding(16)
        .craftTactileCard(
            palette: palette,
            cornerRadius: StudioRadius.lg,
            bevelColor: DuolingoTactileIconKind.daily.lipColor.opacity(palette.isDark ? 0.36 : 0.24)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dailyProgressCard")
    }

    private func todayPathSection(
        plan: DailyLessonPlan,
        completedSet: Set<String>,
        firstUnfinished: DailyLessonStep
    ) -> some View {
        let step1Done = completedSet.contains(plan.readingTask.taskId)
        let step2Done = completedSet.contains(plan.practiceTask.taskId)
        let step3Done = completedSet.contains(plan.referenceTask.taskId)

        return VStack(alignment: .leading, spacing: 10) {
            EditorialSectionHeader(title: "今日三步路径")

            VStack(spacing: 10) {
                dailyPathRowCard(
                    stepNumber: 1,
                    eyebrow: "精读切片 · 约 2 分钟",
                    title: plan.readingTask.section.heading,
                    subtitle: "第 \(plan.targetChapter.formattedNumber) 章第 \(plan.readingTask.sectionIndex)/\(plan.readingTask.totalSections) 节 · 含随堂要点检查",
                    iconKind: .reader,
                    isCompleted: step1Done,
                    isCurrentFocus: firstUnfinished == .reading,
                    accessibilityId: "dailyTaskCard_reading"
                ) {
                    launchSession(at: .reading, chapterId: plan.targetChapter.id)
                }

                dailyPathRowCard(
                    stepNumber: 2,
                    eyebrow: "动手微练习 · 约 3 分钟",
                    title: plan.practiceTask.primaryTitle,
                    subtitle: plan.practiceTask.primarySubtitle,
                    iconKind: plan.practiceTask.activeIconKind,
                    isCompleted: step2Done,
                    isCurrentFocus: firstUnfinished == .practice,
                    accessibilityId: "dailyTaskCard_practice"
                ) {
                    launchSession(at: .practice, chapterId: plan.targetChapter.id)
                }

                dailyPathRowCard(
                    stepNumber: 3,
                    eyebrow: "速查对照卡（可选）· 约 1 分钟",
                    title: plan.referenceTask.primaryTitle,
                    subtitle: plan.referenceTask.primarySubtitle,
                    iconKind: .reference,
                    isCompleted: step3Done,
                    isCurrentFocus: firstUnfinished == .reference,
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
            HStack(alignment: .center, spacing: 12) {
                DuolingoTactileIconView(
                    kind: iconKind,
                    isActive: isCompleted || isCurrentFocus,
                    isDark: palette.isDark,
                    size: 36
                )

                VStack(alignment: .leading, spacing: 3) {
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
                            15,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        ),
                        color: palette.ink,
                        codePointSize: 13.5,
                        lineSpacing: 2,
                        lineLimit: 2,
                        showCodeBackground: false
                    )

                    Text(subtitle)
                        .font(EditorialFonts.scaled(12.5, scale: fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .lineLimit(2)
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
            .padding(14)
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
        firstUnfinished: DailyLessonStep
    ) -> some View {
        let ctaTitle: String = {
            switch completedCount {
            case 0: return "开始今日日课"
            case 1, 2: return "继续未完成任务（\(firstUnfinished.title)）"
            default: return "查看今日结果"
            }
        }()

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
                            15.5,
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
                cornerRadius: 15,
                lipHeight: 3.5
            )
        )
        .accessibilityIdentifier("dailyPrimaryCTAButton")
    }

    private func studioQuickLinksCard(plan: DailyLessonPlan) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("打开完整工作室")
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
        activeSession = DailySessionPresentation(
            initialStep: step,
            preferredChapterId: chapterId
        )
    }

    private func handleLaunchRequestIfNeeded(_ request: DailyLessonLaunchRequest?) {
        guard let request, repository.isCoreLoaded else { return }
        if let preferred = request.preferredChapterId {
            selectedChapterOverride = preferred
        }
        if let plan = DailyLessonPlan.build(
            repository: repository,
            store: store,
            preferredChapterId: request.preferredChapterId ?? selectedChapterOverride
        ) {
            let targetStep = plan.firstUnfinishedStep(completedTaskIds: store.todayCompletedTaskIds())
            launchSession(at: targetStep, chapterId: plan.targetChapter.id)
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

    public let plan: DailyLessonPlan
    public let initialStep: DailyLessonStep
    public let onClose: () -> Void
    public let onOpenChapterInReader: (Int, String?) -> Void
    public let onOpenStudioTab: (AppMode) -> Void

    @State private var currentStep: DailyLessonStep
    @State private var celebrationPresented: Bool = false
    @State private var celebrationKind: StudioCelebrationKind = .verification
    @State private var celebrationTitle: String = ""
    @State private var celebrationSubtitle: String? = nil

    public init(
        plan: DailyLessonPlan,
        initialStep: DailyLessonStep = .reading,
        onClose: @escaping () -> Void,
        onOpenChapterInReader: @escaping (Int, String?) -> Void,
        onOpenStudioTab: @escaping (AppMode) -> Void
    ) {
        self.plan = plan
        self.initialStep = initialStep
        self.onClose = onClose
        self.onOpenChapterInReader = onOpenChapterInReader
        self.onOpenStudioTab = onOpenStudioTab
        self._currentStep = State(initialValue: initialStep)
    }

    public var body: some View {
        VStack(spacing: 0) {
            sessionTopBar

            HairlineDivider()

            Group {
                switch currentStep {
                case .reading:
                    DailyReadingStepView(
                        task: plan.readingTask,
                        onOpenInReader: {
                            onOpenChapterInReader(plan.targetChapter.id, plan.readingTask.section.id)
                        },
                        onComplete: {
                            store.markSectionCompleted(
                                chapterId: plan.targetChapter.id,
                                sectionId: plan.readingTask.section.id
                            )
                            store.markDailyTaskCompleted(plan.readingTask.taskId)
                            triggerCelebration(
                                kind: .verification,
                                title: "精读切片完成",
                                subtitle: "第 \(plan.targetChapter.formattedNumber) 章进度已同步"
                            )
                            store.showHud(
                                icon: "checkmark.circle.fill",
                                message: "已完成精读切片",
                                badge: "1/3",
                                tone: .jade
                            )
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
                                message: "今日 3 项日课全部达成",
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
    }

    private var sessionTopBar: some View {
        let completedSet = store.todayCompletedTaskIds()
        let taskSteps: [DailyLessonStep] = [.reading, .practice, .reference]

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
                    Button {
                        StudioHaptics.selection()
                        advanceStep(to: step)
                    } label: {
                        Capsule(style: .continuous)
                            .fill(segmentColor(isDone: isDone, isCurrent: isCurrent, step: step))
                            .frame(height: isCurrent ? 10 : 8)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("步骤 \(step.stepNumber)：\(step.title)，\(isDone ? "已完成" : (isCurrent ? "进行中" : "未完成"))")
                }
            }
            .frame(maxWidth: .infinity)

            Text(currentStep == .result ? "收官" : "\(currentStep.stepNumber)/3")
                .font(EditorialFonts.scaledCode(12.5, weight: .bold, scale: fontScale).monospacedDigit())
                .foregroundStyle(currentStep == .result ? palette.jade : palette.secondaryInk)
                .frame(minWidth: 36, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .background(palette.elevatedSurface)
    }

    private func segmentColor(isDone: Bool, isCurrent: Bool, step: DailyLessonStep) -> Color {
        if isDone {
            return palette.jade
        }
        if isCurrent {
            return step.iconKind.faceColor
        }
        return palette.isDark ? Color.white.opacity(0.14) : palette.hairline.opacity(1.25)
    }

    private func advanceStep(to target: DailyLessonStep) {
        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
            currentStep = target
        }
    }

    private func triggerCelebration(kind: StudioCelebrationKind, title: String, subtitle: String?) {
        celebrationKind = kind
        celebrationTitle = title
        celebrationSubtitle = subtitle
        celebrationPresented = false
        Task { @MainActor in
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

    public let plan: DailyLessonPlan
    public let onEnterChapterReader: () -> Void
    public let onReturnHome: () -> Void
    public let onRevisitStep: (DailyLessonStep) -> Void

    @State private var didAnnounceResult: Bool = false

    public init(
        plan: DailyLessonPlan,
        onEnterChapterReader: @escaping () -> Void,
        onReturnHome: @escaping () -> Void,
        onRevisitStep: @escaping (DailyLessonStep) -> Void = { _ in }
    ) {
        self.plan = plan
        self.onEnterChapterReader = onEnterChapterReader
        self.onReturnHome = onReturnHome
        self.onRevisitStep = onRevisitStep
    }

    private var dailyPrimaryInk: Color {
        Color(hex: 0x3A2400)
    }

    public var body: some View {
        let completedSet = store.todayCompletedTaskIds()
        let completedCount = store.todayCompletedCount(among: plan.allTaskIds)
        let isFullComplete = completedCount >= 3

        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 18) {
                    // Celebration Seal & Headline
                    VStack(spacing: 10) {
                        if isFullComplete {
                            StudioChapterCompleteSealLottie(size: 74, isPlaying: !reduceMotion)
                        } else {
                            StudioVerificationLottieBadge(size: 58, isPlaying: !reduceMotion)
                        }

                        Text(isFullComplete ? "今日日课已达成" : "今日学习小步推进")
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

                        Text("已完成 \(completedCount) / 3 项 · 第 \(plan.targetChapter.formattedNumber) 章《\(plan.targetChapter.title)》")
                            .font(EditorialFonts.scaledFootnote(fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.top, 12)

                    // Completed Tasks Summary Card
                    VStack(alignment: .leading, spacing: 12) {
                        Text("今日完成清单")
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
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
            }

            // Pinned Bottom Action Bar (0 overlap)
            VStack(spacing: 10) {
                HairlineDivider(structural: true)

                VStack(spacing: 8) {
                    Button {
                        StudioHaptics.impact()
                        onEnterChapterReader()
                    } label: {
                        HStack(spacing: 7) {
                            Text("进入精读深入本章")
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
                        Text("返回今日日课")
                            .font(EditorialFonts.scaled(14.5, weight: .semibold, scale: fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.98, pressedOpacity: 0.78))
                    .accessibilityIdentifier("dailyResultReturnHomeButton")
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 10)
            }
            .background(palette.elevatedSurface.ignoresSafeArea(edges: .bottom))
        }
        .onAppear {
            guard !didAnnounceResult else { return }
            didAnnounceResult = true
            StudioHaptics.success()
            store.showHud(
                icon: isFullComplete ? "checkmark.seal.fill" : "checkmark.circle.fill",
                message: isFullComplete ? "今日日课已收官" : "已保存今日日课进度",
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
                    Text("去补做")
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

// MARK: - Step 1: Inline Micro-Reading Slice + Takeaway Check

private struct DailyReadingStepView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    let task: DailyReadingTask
    let onOpenInReader: () -> Void
    let onComplete: () -> Void

    @State private var showExtraParagraphs: Bool = false
    @State private var selectedOptionIndex: Int? = nil
    @State private var takeawayConfirmed: Bool = false
    @State private var wrongShakeCount: CGFloat = 0

    private static let optionLabels: [String] = ["A", "B", "C", "D", "E", "F"]

    private var isCheckSatisfied: Bool {
        if let quiz = task.takeawayQuiz {
            return selectedOptionIndex == quiz.correctIndex
        }
        return takeawayConfirmed
    }

    var body: some View {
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

                            Text("第 \(task.chapter.formattedNumber) 章 · \(task.sectionIndex)/\(task.totalSections) 节")
                                .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale).monospacedDigit())
                                .foregroundStyle(palette.mutedInk)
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

                    // Monograph prose slice (zero cartoon skin over prose!)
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

                    // Quick inline takeaway check
                    takeawayCheckCard

                    // Subtle optional link to full chapter reader
                    Button {
                        StudioHaptics.selection()
                        onOpenInReader()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "book.pages")
                                .font(.caption.weight(.semibold))
                            Text("打开完整精读章节")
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
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
            }

            // Pinned Bottom Tactile CTA Bar
            VStack(spacing: 0) {
                HairlineDivider(structural: true)

                Button {
                    StudioHaptics.success()
                    onComplete()
                } label: {
                    HStack(spacing: 7) {
                        Text(isCheckSatisfied ? "完成精读 · 进入动手练习" : "标记本节已读 · 进入下一步")
                            .font(EditorialFonts.scaled(15, weight: .bold, scale: fontScale))
                        Image(systemName: "arrow.right")
                            .font(.caption.weight(.bold))
                            .accessibilityHidden(true)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(
                    DuolingoTactileButtonStyle(
                        kind: .reader,
                        foregroundColor: .white,
                        cornerRadius: 14,
                        lipHeight: 3.5
                    )
                )
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .accessibilityIdentifier("dailyReadingCompleteButton")
            }
            .background(palette.elevatedSurface.ignoresSafeArea(edges: .bottom))
        }
        .onAppear {
            if let quiz = task.takeawayQuiz,
               let saved = store.quizAnswers[quiz.id] {
                selectedOptionIndex = saved
            }
        }
    }

    @ViewBuilder
    private var takeawayCheckCard: some View {
        if let quiz = task.takeawayQuiz {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.bubble.fill")
                        .font(.subheadline)
                        .foregroundStyle(DuolingoTactileIconKind.reader.foregroundAccent(isDark: palette.isDark))
                    Text("随堂小检验")
                        .font(EditorialFonts.scaled(13, weight: .bold, scale: fontScale))
                        .foregroundStyle(DuolingoTactileIconKind.reader.foregroundAccent(isDark: palette.isDark))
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
                            selectedOptionIndex = idx
                            store.recordQuizAnswer(idx, for: quiz.id, isCorrect: isCorrect)
                            if isCorrect {
                                StudioHaptics.success()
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

                if let chosen = selectedOptionIndex {
                    if chosen == quiz.correctIndex {
                        CompactInlineFeedbackCallout(
                            tone: .verified,
                            shortMessage: "回答正确，核心直觉已抓住！",
                            whyTitle: "为什么？",
                            detailedExplanation: quiz.explanation,
                            initiallyExpanded: false
                        )
                    } else {
                        CompactInlineFeedbackCallout(
                            tone: .error,
                            shortMessage: "再想想看：\(quiz.hint)",
                            whyTitle: "查看解析",
                            detailedExplanation: quiz.explanation,
                            initiallyExpanded: false
                        )
                    }
                }
            }
            .padding(15)
            .craftTactileCard(palette: palette, cornerRadius: StudioRadius.md)
        } else if !task.takeawayNotes.isEmpty {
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
            .craftTactileCard(palette: palette, cornerRadius: StudioRadius.md)
        }
    }
}

// MARK: - Step 2: Inline Interactive Practice (Short Reduction OR Typed Hole)

private struct DailyPracticeStepView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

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

                Text("\(variant.label) · 共 \(max(steps.count - 1, 1)) 步归约")
                    .font(EditorialFonts.scaledFootnote(fontScale))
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
                            Text("回看上一步")
                                .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                        }
                        .foregroundStyle(palette.secondaryInk)
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                    }
                    .buttonStyle(.plain)
                }

                if isNormalForm {
                    CompactInlineFeedbackCallout(
                        tone: .verified,
                        shortMessage: "已归约至范式！每一步都保持等式语义等价。",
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

                Text(hole.conceptTag)
                    .font(EditorialFonts.scaledFootnote(fontScale))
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
                Text("选择能与空洞 `_` 类型统一的表达式")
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
                    let evalSuffix = checked.evalResult.map { "求值结果：\($0)" } ?? "类型约束完全匹配。"
                    CompactInlineFeedbackCallout(
                        tone: .verified,
                        shortMessage: "类型统一成功！\(evalSuffix)",
                        whyTitle: "为什么成立？",
                        detailedExplanation: checked.explanation,
                        initiallyExpanded: false
                    )
                } else {
                    let detailText: String = {
                        if let err = checked.ghcError, !err.isEmpty {
                            return "\(checked.explanation)\n\nGHC 诊断：`\(err)`"
                        }
                        return checked.explanation
                    }()
                    CompactInlineFeedbackCallout(
                        tone: .error,
                        shortMessage: "这个候选和空洞类型不匹配，换一个试试看。",
                        whyTitle: "为什么不匹配？",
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
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .background(palette.elevatedSurface.ignoresSafeArea(edges: .bottom))
    }

    @ViewBuilder
    private var reductionPrimaryCTA: some View {
        if let variant = task.reductionVariant, !variant.steps.isEmpty {
            let lastIdx = variant.steps.count - 1
            let isAtNormalForm = reductionStepIndex >= lastIdx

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
                        onCelebration(.normalForm, "抵达范式 (NF)", "等式归约推导完成")
                        store.showHud(
                            icon: "checkmark.seal.fill",
                            message: "短归约已达范式",
                            badge: "2/3",
                            tone: .jade
                        )
                    } else {
                        StudioHaptics.selection()
                    }
                }
            } label: {
                HStack(spacing: 7) {
                    Text(isAtNormalForm ? "继续：速查对照卡" : "下一步归约（\(reductionStepIndex + 1)/\(lastIdx)）")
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
            Button {
                if holeSolved {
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
                        onCelebration(.verification, "类型统一通过", hole.inferredHoleType)
                        store.showHud(
                            icon: "checkmark.circle.fill",
                            message: "Typed Hole 推导通过",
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
                    Text(holeSolved ? "继续：速查对照卡" : "检验类型统一")
                        .font(EditorialFonts.scaled(15, weight: .bold, scale: fontScale))
                    Image(systemName: holeSolved ? "arrow.right" : "checkmark")
                        .font(.caption.weight(.bold))
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(
                DuolingoTactileButtonStyle(
                    kind: .graph,
                    foregroundColor: .white,
                    cornerRadius: 14,
                    lipHeight: 3.5
                )
            )
            .disabled(!holeSolved && selectedCandidateId == nil)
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
                            Text("收下这张速查卡 · 完成今日日课")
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
                        Text("跳过可选速查，查看今日结果")
                            .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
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
                        addedMessage: "已收藏 \(signature.name)",
                        removedMessage: "已取消收藏 \(signature.name)"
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

        GeometryReader { proxy in
            let fullWidth = max(proxy.size.width, 1)
            let fillWidth = max(clamped > 0 ? 16 : 0, fullWidth * clamped)

            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(palette.isDark ? Color.white.opacity(0.09) : palette.linen)

                if fillWidth > 0 {
                    Capsule(style: .continuous)
                        .fill(fillColor)
                        .overlay(alignment: .top) {
                            Capsule(style: .continuous)
                                .fill(Color.white.opacity(0.32))
                                .frame(height: 3)
                                .padding(.horizontal, 6)
                                .padding(.top, 2)
                        }
                        .frame(width: fillWidth)
                }
            }
            .animation(
                EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                value: clamped
            )
        }
        .frame(height: 11)
        .accessibilityHidden(true)
    }
}

/// 20-chapter tactile mastery dot matrix powered exclusively by persisted chapter/section/bookmark progress
/// (strictly zero XP, zero streaks, zero achievements).
private struct DailyChapterMasteryMatrixView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    let chapters: [Chapter]
    let activeChapterId: Int
    let completedChapterIds: Set<Int>
    let bookmarkedChapterIds: Set<Int>
    let completedSectionKeys: Set<String>
    let onSelectChapter: ((Int) -> Void)?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 10)

    private func chapterHasStartedSections(_ chapter: Chapter) -> Bool {
        for sec in chapter.sections {
            let key = AppStateStore.sectionChecklistKey(chapterId: chapter.id, sectionId: sec.id)
            if completedSectionKeys.contains(key) {
                return true
            }
        }
        return false
    }

    var body: some View {
        let total = max(chapters.count, 20)
        let completedCount = completedChapterIds.count

        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline) {
                Text("20 章掌握脉络")
                    .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.ink)

                Spacer(minLength: 8)

                Text("已精读 \(completedCount) / \(total)")
                    .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.secondaryInk)
            }

            LazyVGrid(columns: columns, spacing: 7) {
                ForEach(chapters) { chapter in
                    chapterDot(for: chapter)
                }
            }

            HStack(spacing: 12) {
                legendItem(color: palette.jade, label: "已完成")
                legendItem(color: DuolingoTactileIconKind.daily.faceColor, label: "进行中")
                legendItem(color: palette.vermilion, label: "已收藏", isRing: true)
            }
            .padding(.top, 2)
        }
    }

    @ViewBuilder
    private func chapterDot(for chapter: Chapter) -> some View {
        let isCompleted = completedChapterIds.contains(chapter.id)
        let isBookmarked = bookmarkedChapterIds.contains(chapter.id)
        let isActive = chapter.id == activeChapterId
        let hasStarted = chapterHasStartedSections(chapter)

        let dotFill: Color = {
            if isCompleted {
                return palette.jade
            }
            if isActive || hasStarted {
                return DuolingoTactileIconKind.daily.faceColor
            }
            return palette.isDark ? Color.white.opacity(0.11) : palette.linen
        }()

        let textColor: Color = {
            if isCompleted {
                return .white
            }
            if isActive || hasStarted {
                return Color(hex: 0x3A2400)
            }
            return palette.mutedInk
        }()

        let dotView = ZStack {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(dotFill)
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(
                            isBookmarked
                                ? palette.vermilion
                                : (isActive ? palette.ink.opacity(0.45) : Color.clear),
                            lineWidth: isBookmarked ? 1.5 : (isActive ? 1.2 : 0)
                        )
                )

            Text("\(chapter.id)")
                .font(.system(size: 10, weight: (isCompleted || isActive) ? .bold : .medium, design: .monospaced).monospacedDigit())
                .foregroundStyle(textColor)
        }
        .frame(height: 24)

        if let onSelectChapter {
            Button {
                onSelectChapter(chapter.id)
            } label: {
                dotView
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("第 \(chapter.id) 章 \(chapter.title)，\(isCompleted ? "已完成" : (hasStarted ? "进行中" : "未开始"))\(isBookmarked ? "，已收藏" : "")")
        } else {
            dotView
                .accessibilityLabel("第 \(chapter.id) 章，\(isCompleted ? "已完成" : (hasStarted ? "进行中" : "未开始"))")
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
