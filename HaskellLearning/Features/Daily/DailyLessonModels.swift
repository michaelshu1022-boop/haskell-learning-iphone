import Foundation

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
extension DailyPracticeKind {
    public var title: String {
        switch self {
        case .reduction: return "短归约"
        case .typedHole: return "Typed Hole"
        case .predictOutput: return "先猜输出"
        case .orderSteps: return "排好序"
        }
    }

    public var iconKind: DuolingoTactileIconKind {
        switch self {
        case .reduction: return .reduction
        case .typedHole: return .graph
        case .predictOutput, .orderSteps: return .workshop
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
    public let sectionDrill: SectionDrill?

    public init(
        taskId: String,
        defaultKind: DailyPracticeKind,
        reductionScenario: ReductionScenario?,
        reductionVariant: ReductionVariant?,
        typedHole: TypedHoleChallenge?,
        sectionDrill: SectionDrill? = nil
    ) {
        self.taskId = taskId
        self.defaultKind = defaultKind
        self.reductionScenario = reductionScenario
        self.reductionVariant = reductionVariant
        self.typedHole = typedHole
        self.sectionDrill = sectionDrill
    }

    public var availableKinds: [DailyPracticeKind] {
        var kinds: [DailyPracticeKind] = []
        if reductionScenario != nil && reductionVariant != nil { kinds.append(.reduction) }
        if typedHole != nil { kinds.append(.typedHole) }
        if let drill = sectionDrill {
            kinds.append(drill.kind.practiceKind)
        }
        return kinds
    }

    public var canSwitchModality: Bool {
        availableKinds.count > 1
    }

    public func effectiveKind(preferred: DailyPracticeKind?) -> DailyPracticeKind {
        let candidate = preferred ?? defaultKind
        if availableKinds.contains(candidate) { return candidate }
        return availableKinds.first ?? .reduction
    }

    public var primaryTitle: String {
        switch effectiveKind(preferred: nil) {
        case .reduction:
            return reductionScenario?.shortTitle ?? reductionScenario?.title ?? "等式归约步进"
        case .typedHole:
            return typedHole?.title ?? "Typed Hole 类型推导"
        case .predictOutput:
            return sectionDrill?.title?.nilIfBlank ?? "先猜输出"
        case .orderSteps:
            return sectionDrill?.title?.nilIfBlank ?? "把步骤排好序"
        }
    }

    public var primarySubtitle: String {
        switch effectiveKind(preferred: nil) {
        case .reduction:
            guard let variant = reductionVariant else { return "等式归约" }
            return "\(variant.rewriteCount) 步等式归约 · \(variant.shortLabel)"
        case .typedHole:
            if let tc = typedHole?.relatedTypeclass, !tc.isEmpty {
                return "\(tc) · GHC 类型统一推导"
            }
            return "GHC Typed Hole 类型推导"
        case .predictOutput:
            return "对照本节代码，先猜会得到什么"
        case .orderSteps:
            let count = sectionDrill?.steps.count ?? 0
            return count > 0 ? "把 \(count) 步推导排成正确顺序" : "把推导步骤排成正确顺序"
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
        case .typedHole, .predictOutput:
            return 1.5
        case .orderSteps:
            let stepCount = sectionDrill?.steps.count ?? 4
            return stepCount <= 4 ? 1.5 : 2.0
        }
    }

    /// Honest integer practice duration (`2` min for <= 5-state reduction or Typed Hole, `3` min for longer).
    public var estimatedMinutes: Int {
        switch effectiveKind(preferred: nil) {
        case .reduction:
            let stepCount = reductionVariant?.steps.count ?? 4
            return stepCount <= 5 ? 2 : 3
        case .typedHole, .predictOutput:
            return 2
        case .orderSteps:
            let stepCount = sectionDrill?.steps.count ?? 4
            return stepCount <= 4 ? 2 : 3
        }
    }
}

private extension String {
    var nilIfBlank: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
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

    /// Rounded total for the three active steps. Nine minutes only when a long reduction meets a long section.
    public var estimatedTotalMinutes: Int {
        min(
            max(
                readingTask.estimatedMinutes + practiceTask.estimatedMinutes + referenceTask.estimatedMinutes,
                5
            ),
            9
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
}
