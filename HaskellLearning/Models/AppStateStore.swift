import Foundation
import Observation
import SwiftUI
import UIKit

// MARK: - App Navigation Modes

public enum AppMode: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case reader
    case reduction
    case typeclass
    case hackage
    case patterns

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .reader: return "精读"
        case .reduction: return "归约步进"
        case .typeclass: return "类型类图谱"
        case .hackage: return "Hackage 速查"
        case .patterns: return "实战模式"
        }
    }

    public var shortTitle: String {
        switch self {
        case .reader: return "精读"
        case .reduction: return "归约"
        case .typeclass: return "图谱"
        case .hackage: return "Hackage"
        case .patterns: return "模式"
        }
    }

    public var subtitle: String {
        switch self {
        case .reader: return "20 章交互式纯函数式精读专著"
        case .reduction: return "Call-by-Need 等式规约与 Thunk 追踪"
        case .typeclass: return "代数层级图谱与 Typed Holes 推导"
        case .hackage: return "base 核心签名与现代生态索引"
        case .patterns: return "生产级纯函数式架构与反模式对比"
        }
    }

    public var systemImage: String {
        switch self {
        case .reader: return "book.closed"
        case .reduction: return "arrow.triangle.branch"
        case .typeclass: return "point.3.connected.trianglepath.dotted"
        case .hackage: return "books.vertical"
        case .patterns: return "square.stack.3d.up"
        }
    }
}

// MARK: - Shared Workspace Environment Keys & Active Mode Guard

private struct OwningWorkspaceModeKey: EnvironmentKey {
    static let defaultValue: AppMode? = nil
}

private struct StudioSidebarVisibleKey: EnvironmentKey {
    static let defaultValue: Bool = true
}

public extension EnvironmentValues {
    var owningWorkspaceMode: AppMode? {
        get { self[OwningWorkspaceModeKey.self] }
        set { self[OwningWorkspaceModeKey.self] = newValue }
    }

    var isStudioSidebarVisible: Bool {
        get { self[StudioSidebarVisibleKey.self] }
        set { self[StudioSidebarVisibleKey.self] = newValue }
    }
}

public struct WorkspaceActiveModeGuard: View {
    @Environment(AppStateStore.self) private var store: AppStateStore?
    private let owningMode: AppMode?
    private let onBecameInactive: () -> Void

    public init(owningMode: AppMode?, onBecameInactive: @escaping () -> Void) {
        self.owningMode = owningMode
        self.onBecameInactive = onBecameInactive
    }

    public var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                fireIfInactive(currentMode: store?.activeMode)
            }
            .onChange(of: store?.activeMode) { _, newMode in
                fireIfInactive(currentMode: newMode)
            }
    }

    private func fireIfInactive(currentMode: AppMode?) {
        guard let owningMode, let currentMode, currentMode != owningMode else { return }
        onBecameInactive()
    }
}

@MainActor
private final class StudioKeyboardResponderTracker {
    static let shared = StudioKeyboardResponderTracker()

    private(set) var isInstalled: Bool = false
    weak var activeTextResponder: UIResponder?
    var isSoftwareKeyboardVisible: Bool = false

    func installIfNeeded() {
        guard !isInstalled else { return }
        isInstalled = true

        let center = NotificationCenter.default
        center.addObserver(
            forName: UITextField.textDidBeginEditingNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            let responder = note.object as? UIResponder
            MainActor.assumeIsolated {
                self?.activeTextResponder = responder
            }
        }
        center.addObserver(
            forName: UITextField.textDidEndEditingNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            let responder = note.object as? UIResponder
            MainActor.assumeIsolated {
                if self?.activeTextResponder === responder {
                    self?.activeTextResponder = nil
                }
            }
        }
        center.addObserver(
            forName: UITextView.textDidBeginEditingNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            let responder = note.object as? UIResponder
            MainActor.assumeIsolated {
                self?.activeTextResponder = responder
            }
        }
        center.addObserver(
            forName: UITextView.textDidEndEditingNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            let responder = note.object as? UIResponder
            MainActor.assumeIsolated {
                if self?.activeTextResponder === responder {
                    self?.activeTextResponder = nil
                }
            }
        }
        center.addObserver(
            forName: UIResponder.keyboardWillShowNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.isSoftwareKeyboardVisible = true
            }
        }
        center.addObserver(
            forName: UIResponder.keyboardDidHideNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.isSoftwareKeyboardVisible = false
            }
        }
    }
}

@MainActor
public func dismissStudioKeyboard() {
    let tracker = StudioKeyboardResponderTracker.shared
    if !tracker.isInstalled {
        tracker.installIfNeeded()
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        return
    }
    if let responder = tracker.activeTextResponder {
        if responder.isFirstResponder {
            _ = responder.resignFirstResponder()
        }
        tracker.activeTextResponder = nil
        return
    }
    if tracker.isSoftwareKeyboardVisible {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

// MARK: - Reader Scroll Request Contract

public struct ReaderScrollRequest: Equatable, Sendable {
    public let chapterId: Int
    public let anchorId: String
    public let nonce: Int

    public init(chapterId: Int, anchorId: String, nonce: Int) {
        self.chapterId = chapterId
        self.anchorId = anchorId
        self.nonce = nonce
    }
}

// MARK: - Daily Lesson Launch Request Contract

public struct DailyLessonLaunchRequest: Equatable, Sendable, Identifiable {
    public let id: UUID
    public let preferredChapterId: Int?
    public let preferredCardId: String?
    public let preferredStep: String?
    public let openReviewDirectly: Bool
    public let source: String

    public init(
        id: UUID = UUID(),
        preferredChapterId: Int? = nil,
        preferredCardId: String? = nil,
        preferredStep: String? = nil,
        openReviewDirectly: Bool = false,
        source: String = "manual"
    ) {
        self.id = id
        self.preferredChapterId = preferredChapterId
        self.preferredCardId = preferredCardId
        self.preferredStep = preferredStep
        self.openReviewDirectly = openReviewDirectly
        self.source = source
    }
}

// MARK: - Typeclass Focus Request Contract

public struct TypeclassFocusRequest: Equatable, Sendable, Identifiable {
    public let id: UUID
    public let nodeId: String
    public let openCanvas: Bool

    public init(
        id: UUID = UUID(),
        nodeId: String,
        openCanvas: Bool = true
    ) {
        self.id = id
        self.nodeId = nodeId
        self.openCanvas = openCanvas
    }
}

// MARK: - Spaced Flashcard Review & Section Sync Value Models

public struct FlashcardReviewRecord: Codable, Hashable, Sendable {
    public let cardId: String
    public var dueDateKey: String
    public var intervalDays: Int
    public var reviewCount: Int
    public var lastRemembered: Bool

    public init(
        cardId: String,
        dueDateKey: String,
        intervalDays: Int,
        reviewCount: Int,
        lastRemembered: Bool
    ) {
        self.cardId = cardId
        self.dueDateKey = dueDateKey
        self.intervalDays = intervalDays
        self.reviewCount = reviewCount
        self.lastRemembered = lastRemembered
    }
}

public struct SectionCompletionOutcome: Equatable, Sendable {
    public let isNowCompleted: Bool
    public let syncedDailyTaskId: String?
    public let allSectionsCompleted: Bool
    public let chapterAlreadyCompleted: Bool

    public init(
        isNowCompleted: Bool,
        syncedDailyTaskId: String?,
        allSectionsCompleted: Bool,
        chapterAlreadyCompleted: Bool
    ) {
        self.isNowCompleted = isNowCompleted
        self.syncedDailyTaskId = syncedDailyTaskId
        self.allSectionsCompleted = allSectionsCompleted
        self.chapterAlreadyCompleted = chapterAlreadyCompleted
    }
}

public struct StudyRhythmDay: Identifiable, Equatable, Sendable {
    public let id: String
    public let shortLabel: String
    public let isActive: Bool
    public let isToday: Bool

    public init(
        id: String,
        shortLabel: String,
        isActive: Bool,
        isToday: Bool
    ) {
        self.id = id
        self.shortLabel = shortLabel
        self.isActive = isActive
        self.isToday = isToday
    }
}

// MARK: - Compact Cross-Module Return Origin Breadcrumb

public struct CompactReturnOrigin: Equatable, Sendable {
    public let sourceMode: AppMode
    public let destinationMode: AppMode
    public let label: String

    public init(sourceMode: AppMode, destinationMode: AppMode, label: String) {
        self.sourceMode = sourceMode
        self.destinationMode = destinationMode
        self.label = label
    }
}

// MARK: - Unified Daily Review Snapshot (Single Source of Truth)

public struct DailyReviewCheckpointEntry: Identifiable, Hashable, Sendable {
    public let id: String
    public let chapterId: Int
    public let chapterNumber: String
    public let chapterTitle: String
    public let stageLabel: String
    public let quiz: QuizQuestion
    public let isUnmasteredMistake: Bool
    public let isUnsolved: Bool

    public init(
        chapter: Chapter,
        quiz: QuizQuestion,
        isUnmasteredMistake: Bool,
        isUnsolved: Bool
    ) {
        self.id = quiz.id
        self.chapterId = chapter.id
        self.chapterNumber = chapter.formattedNumber
        self.chapterTitle = chapter.title
        self.stageLabel = chapter.stageLabel
        self.quiz = quiz
        self.isUnmasteredMistake = isUnmasteredMistake
        self.isUnsolved = isUnsolved
    }
}

public struct DailyReviewSnapshot: Equatable, Sendable {
    public let dueFlashcards: [FlashcardItem]
    public let dueCheckpoints: [DailyReviewCheckpointEntry]
    public let flashcardCount: Int
    public let checkpointCount: Int
    public let totalCount: Int
    public let totalDueFlashcardsInScope: Int

    public init(
        dueFlashcards: [FlashcardItem],
        dueCheckpoints: [DailyReviewCheckpointEntry],
        totalDueFlashcardsInScope: Int? = nil
    ) {
        self.dueFlashcards = dueFlashcards
        self.dueCheckpoints = dueCheckpoints
        self.flashcardCount = dueFlashcards.count
        self.checkpointCount = dueCheckpoints.count
        self.totalCount = dueFlashcards.count + dueCheckpoints.count
        self.totalDueFlashcardsInScope = totalDueFlashcardsInScope ?? dueFlashcards.count
    }

    public static let empty = DailyReviewSnapshot(
        dueFlashcards: [],
        dueCheckpoints: [],
        totalDueFlashcardsInScope: 0
    )
}

// MARK: - Cross-Column Workspace Selection Enums

public enum TypeclassSubmode: String, CaseIterable, Identifiable, Hashable, Sendable {
    case graph
    case typedHoles

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .graph: return "代数图谱"
        case .typedHoles: return "Typed Holes"
        }
    }
}

public enum ReductionSubmode: String, CaseIterable, Identifiable, Hashable, Sendable {
    case equational = "等式归约"
    case playgrounds = "交互工坊"

    public var id: String { rawValue }
    public var title: String { rawValue }

    public var systemImage: String {
        switch self {
        case .equational: return "arrow.triangle.branch"
        case .playgrounds: return "slider.horizontal.3"
        }
    }

    public static func fromLaunchArgument(_ raw: String) -> ReductionSubmode? {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "equational", "reduction", "steps":
            return .equational
        case "playgrounds", "playground", "labs", "studio":
            return .playgrounds
        default:
            return nil
        }
    }
}

public enum InteractivePlaygroundKind: String, CaseIterable, Identifiable, Hashable, Sendable {
    case cubeComposer = "cube"
    case ensoDataflow = "enso"
    case opticsLens = "optics_lens"
    case strudelRhythm = "strudel"
    case songStudio = "studio"

    /// Convenience alias for `songStudio` ("Strudel Studio").
    public static let strudelStudio: InteractivePlaygroundKind = .songStudio

    public var id: String { rawValue }

    public var indexNumber: String {
        switch self {
        case .cubeComposer: return "01"
        case .ensoDataflow: return "02"
        case .opticsLens: return "03"
        case .strudelRhythm: return "04"
        case .songStudio: return "05"
        }
    }

    public var title: String {
        switch self {
        case .cubeComposer: return "Cube Composer"
        case .ensoDataflow: return "Enso Dataflow"
        case .opticsLens: return "Optics / Lens"
        case .strudelRhythm: return "Strudel Rhythm"
        case .songStudio: return "Strudel Studio"
        }
    }

    public var subtitle: String {
        switch self {
        case .cubeComposer: return "高阶函数流水线拼装与中间状态"
        case .ensoDataflow: return "Maybe / Either 短路数据流管道"
        case .opticsLens: return "不可变嵌套记录焦点镜 · Lens / Prism / Traversal"
        case .strudelRhythm: return "纯函数循环变换与节奏工坊"
        case .songStudio: return "多乐器纯函数编曲台 · 自由创作整首曲目"
        }
    }

    public var shortLabel: String {
        switch self {
        case .cubeComposer: return "流水线"
        case .ensoDataflow: return "数据流"
        case .opticsLens: return "焦点镜"
        case .strudelRhythm: return "节拍环"
        case .songStudio: return "编曲台"
        }
    }

    public var iconName: String {
        switch self {
        case .cubeComposer: return "square.grid.3x1.below.line.grid.1x2"
        case .ensoDataflow: return "point.topleft.down.to.point.bottomright.curvepath"
        case .opticsLens: return "scope"
        case .strudelRhythm: return "metronome"
        case .songStudio: return "music.note.list"
        }
    }

    public var relatedChapterId: Int {
        switch self {
        case .cubeComposer: return 6
        case .ensoDataflow: return 12
        case .opticsLens: return 14
        case .strudelRhythm: return 7
        case .songStudio: return 7
        }
    }

    public static func fromLaunchArgument(_ raw: String) -> InteractivePlaygroundKind? {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "cube", "cubecomposer", "cube_composer", "pipeline", "fold":
            return .cubeComposer
        case "enso", "ensodataflow", "enso_dataflow", "dataflow", "luna", "monad", "micro":
            return .ensoDataflow
        case "lens", "optics", "optics_lens", "opticslens":
            return .opticsLens
        case "strudel", "strudelrhythm", "strudel_rhythm", "rhythm", "tidal":
            return .strudelRhythm
        case "studio", "songstudio", "song_studio", "strudelstudio", "strudel_studio", "song", "daw":
            return .songStudio
        default:
            return nil
        }
    }

    public static func fromRelatedLab(_ raw: String?) -> InteractivePlaygroundKind? {
        guard let raw else { return nil }
        return fromLaunchArgument(raw)
    }
}

public enum ReductFadingLevel: String, CaseIterable, Identifiable, Hashable, Sendable {
    case visual = "图形块"
    case hybrid = "混合"
    case code = "纯代码"

    public var id: String { rawValue }
    public var title: String { rawValue }

    public var systemImage: String {
        switch self {
        case .visual: return "square.on.square"
        case .hybrid: return "square.split.2x1"
        case .code: return "chevron.left.forwardslash.chevron.right"
        }
    }

    public static func fromLaunchArgument(_ raw: String) -> ReductFadingLevel? {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "visual", "blocks", "block":
            return .visual
        case "hybrid", "mixed":
            return .hybrid
        case "code", "text", "haskell":
            return .code
        default:
            return nil
        }
    }
}

public enum HackageBrowseScope: String, CaseIterable, Identifiable, Hashable, Sendable {
    case curated
    case indexSignatures
    case packages

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .curated: return "精选"
        case .indexSignatures: return "全量"
        case .packages: return "生态包"
        }
    }
}

// MARK: - Floating HUD Toast Models

public enum StudioHudTone: String, Hashable, Sendable {
    case neutral
    case accent
    case jade
    case vermilion
}

public struct StudioHudToast: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let icon: String
    public let message: String
    public let badge: String?
    public let tone: StudioHudTone

    public init(
        id: UUID = UUID(),
        icon: String,
        message: String,
        badge: String? = nil,
        tone: StudioHudTone = .neutral
    ) {
        self.id = id
        self.icon = icon
        self.message = message
        self.badge = badge
        self.tone = tone
    }
}

// MARK: - App State Store

@MainActor
@Observable
public final class AppStateStore {
    // MARK: Persistence Keys
    // Legacy keys from previous versions (e.g. flashcard/gamification/achievement keys) remain untouched in UserDefaults and are safely ignored.
    private enum StorageKey {
        static let readerAppearance = "haskell.readerAppearance"
        static let readerFontScale = "haskell.readerFontScale"
        static let legacyReaderTheme = "haskell.readerTheme"
        static let completedChapters = "haskell.completedChapterIds"
        static let chapterNotes = "haskell.chapterNotes"
        static let bookmarkedChapters = "haskell.bookmarkedChapterIds"
        static let quizAnswers = "haskell.quizAnswers"
        static let activeChapterId = "haskell.activeChapterId"
        static let solvedCheckpointIds = "haskell.solvedCheckpointIds"
        static let savedHighlightKeys = "haskell.savedHighlightKeys"
        static let checkedTakeawayIds = "haskell.checkedTakeawayIds"
        static let lastReadSectionIdByChapter = "haskell.lastReadSectionIdByChapter"
        static let bookmarkedHackageIds = "haskell.bookmarkedHackageIds"
        static let solvedTypedHoleIds = "haskell.solvedTypedHoleIds"
        static let selectedTypedHoleCandidateById = "haskell.selectedTypedHoleCandidateById"
        static let strudelStudioDraftJSON = "haskell.strudelStudioDraftJSON"
        static let strudelStudioSlotsJSON = "haskell.strudelStudioSlotsJSON"
        static let completedExerciseIds = "haskell.completedExerciseIds"
        static let completedSectionKeys = "haskell.completedSectionKeys"
        static let dailyCompletedTasksByDate = "haskell.dailyCompletedTasksByDate"
        static let flashcardReviewRecords = "haskell.flashcardReviewRecords"
        static let unmasteredCheckpointIds = "haskell.unmasteredCheckpointIds"
        static let studyActiveDateKeys = "haskell.studyActiveDateKeys"
        static let liveActivitiesEnabled = "haskell.liveActivitiesEnabled"
    }

    @ObservationIgnored private let defaults: UserDefaults
    /// Exposed for progress sync / tests. Prefer store APIs for mutations.
    public var persistenceDefaults: UserDefaults { defaults }
    /// Daily course position, independent of the chapter open in the reader.
    public let course: DailyCourseProgress
    @ObservationIgnored private var hudDismissTask: Task<Void, Never>?
    @ObservationIgnored private var pendingSaveTasks: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var pendingSaveCommits: [String: () -> Void] = [:]
    @ObservationIgnored private var saveGenerationByKey: [String: UInt64] = [:]
    @ObservationIgnored private var readerScrollRequestNonce: Int = 0

    // MARK: Root Navigation & Workspace State
    public var activeMode: AppMode = .reader
    public var initialHideSidebar: Bool = false
    public var isFocusReadingMode: Bool = false
    public var isCompactDoodleModeActive: Bool = false
    public var isAppearancePopoverPresented: Bool = false
    public var isReaderActivelyScrolling: Bool = false
    public var readerScrollRequest: ReaderScrollRequest? = nil
    public var dailySessionLaunchRequest: DailyLessonLaunchRequest? = nil
    public var typeclassFocusRequest: TypeclassFocusRequest? = nil
    public var compactReturnOrigin: CompactReturnOrigin? = nil
    public var pendingScrollSectionId: String? = nil
    public var prefersReductionPredictMode: Bool = false

    // MARK: QA / Simulator Launch Flags (Populated only under #if DEBUG)
    public var debugShowAppearancePopover: Bool = false
    public var debugOpenTypeclassSheet: Bool = false
    public var debugReductionPredictMode: Bool = false
    public var debugScrollToCheckpoint: Bool = false
    public var debugShowHudDemo: Bool = false
    /// DEBUG only: force today's practice variant id (e.g. "let-sharing").
    public var debugForceDailyPracticeVariantId: String? = nil
    /// One-shot practice variant override for system entry「今天拆一个」(Release-safe).
    @ObservationIgnored public var _pendingForcePracticeVariantId: String? = nil
    /// DEBUG only: present the first-pocket cover even after completion.
    public var debugForceFirstPocketExperience: Bool = false
    /// DEBUG only: never present the first-pocket cover (regression launches).
    public var debugSkipFirstPocketExperience: Bool = false
    #if DEBUG
    public var debugShowPixelEasterEgg: Bool = false
    public var debugPixelEasterEggScene: String? = nil
    public var debugPixelEasterEggOffset: Double? = nil
    #endif

    // MARK: Reader State
    public var activeChapterId: Int = 1 {
        didSet {
            let clamped = max(activeChapterId, 1)
            if activeChapterId != clamped {
                activeChapterId = clamped
                return
            }
            if oldValue != activeChapterId {
                scheduleSaveInt(activeChapterId, forKey: StorageKey.activeChapterId, debounceMs: 260)
            }
        }
    }

    public var showScratchpad: Bool = false

    // MARK: Reduction & Interactive Playgrounds State
    public var selectedReductionId: String? = "lazy-sharing"
    public var reductionSubmode: ReductionSubmode = .equational
    public var selectedPlayground: InteractivePlaygroundKind = .cubeComposer
    public var reductFadingLevel: ReductFadingLevel = .code

    // MARK: Typeclass & Typed Holes State
    public var typeclassSubmode: TypeclassSubmode = .graph
    public var selectedTypeclassId: String? = "Monad"
    public var selectedTypedHoleId: String? = nil

    // MARK: Hackage Explorer State
    public var hackageScope: HackageBrowseScope = .curated
    public var hackageSearchQuery: String = ""
    public var hackageJumpNonce: Int = 0
    public var selectedCuratedSignatureId: String? = nil
    public var selectedIndexSignature: HackageIndexSignature? = nil
    public var pendingDirectIndexSignature: HackageIndexSignature? = nil
    public var selectedIndexPackage: HackageIndexPackage? = nil

    // MARK: FP Patterns State
    public var selectedPatternId: String? = nil

    // MARK: Reader Typography & Surface Preferences (Persisted)
    public var readerAppearance: ReaderAppearance = .system {
        didSet {
            if oldValue != readerAppearance {
                scheduleSaveOptionalString(
                    readerAppearance.rawValue,
                    forKey: StorageKey.readerAppearance,
                    debounceMs: 220
                )
            }
        }
    }

    public var readerFontScale: ReaderFontScale = .standard {
        didSet {
            if oldValue != readerFontScale {
                scheduleSaveOptionalString(
                    readerFontScale.rawValue,
                    forKey: StorageKey.readerFontScale,
                    debounceMs: 220
                )
            }
        }
    }

    public var liveActivitiesEnabled: Bool = true {
        didSet {
            if oldValue != liveActivitiesEnabled {
                scheduleSaveBool(
                    liveActivitiesEnabled,
                    forKey: StorageKey.liveActivitiesEnabled,
                    debounceMs: 120
                )
                if !liveActivitiesEnabled {
                    StudySessionActivityController.shared.endAllActivities(immediate: true)
                }
            }
        }
    }

    /// Phase 1.3 first-pocket beat. True after finish, skip, or upgrade migration.
    public var firstPocketExperienceCompleted: Bool = false {
        didSet {
            if oldValue != firstPocketExperienceCompleted {
                scheduleSaveBool(
                    firstPocketExperienceCompleted,
                    forKey: FirstPocketExperienceGate.completedStorageKey,
                    debounceMs: 80
                )
            }
        }
    }

    public var firstPocketExperienceChoiceRaw: String = "" {
        didSet {
            if oldValue != firstPocketExperienceChoiceRaw {
                scheduleSaveOptionalString(
                    firstPocketExperienceChoiceRaw.isEmpty ? nil : firstPocketExperienceChoiceRaw,
                    forKey: FirstPocketExperienceGate.choiceStorageKey,
                    debounceMs: 80
                )
            }
        }
    }

    /// Curated default reading column width (views can also use `EditorialMetrics.adaptiveReadingWidth(for:)`).
    public var readerColumnMaxWidth: CGFloat {
        EditorialMetrics.proseMaxWidth
    }

    // MARK: Persisted Study Progress
    public var completedChapterIds: Set<Int> = [] {
        didSet {
            completedChapterCount = completedChapterIds.count
            scheduleSaveJSON(Array(completedChapterIds).sorted(), forKey: StorageKey.completedChapters)
        }
    }

    public var chapterNotes: [Int: String] = [:] {
        didSet {
            let snapshot = Dictionary(uniqueKeysWithValues: chapterNotes.map { (String($0.key), $0.value) })
            scheduleSaveJSON(snapshot, forKey: StorageKey.chapterNotes, debounceMs: 400)
        }
    }

    public var bookmarkedChapterIds: Set<Int> = [] {
        didSet {
            scheduleSaveJSON(Array(bookmarkedChapterIds).sorted(), forKey: StorageKey.bookmarkedChapters)
        }
    }

    /// Recorded chosen option index per quiz question ID.
    public var quizAnswers: [String: Int] = [:] {
        didSet {
            scheduleSaveJSON(quizAnswers, forKey: StorageKey.quizAnswers)
        }
    }

    // Precomputed O(1) counts so shell & sidebar badges never scan dictionaries during body evaluation.
    public private(set) var completedChapterCount: Int = 0
    public private(set) var solvedCheckpointCount: Int = 0
    public private(set) var savedHighlightCount: Int = 0

    public var solvedCheckpointIds: Set<String> = [] {
        didSet {
            solvedCheckpointCount = solvedCheckpointIds.count
            scheduleSaveJSON(Array(solvedCheckpointIds).sorted(), forKey: StorageKey.solvedCheckpointIds)
        }
    }

    public var savedHighlightKeys: Set<String> = [] {
        didSet {
            savedHighlightCount = savedHighlightKeys.count
            scheduleSaveJSON(Array(savedHighlightKeys).sorted(), forKey: StorageKey.savedHighlightKeys)
        }
    }

    public var checkedTakeawayIds: Set<String> = [] {
        didSet {
            scheduleSaveJSON(Array(checkedTakeawayIds).sorted(), forKey: StorageKey.checkedTakeawayIds)
        }
    }

    public var lastReadSectionIdByChapter: [Int: String] = [:] {
        didSet {
            let snapshot = Dictionary(uniqueKeysWithValues: lastReadSectionIdByChapter.map { (String($0.key), $0.value) })
            scheduleSaveJSON(snapshot, forKey: StorageKey.lastReadSectionIdByChapter, debounceMs: 320)
        }
    }

    public var bookmarkedHackageIds: Set<String> = [] {
        didSet {
            scheduleSaveJSON(Array(bookmarkedHackageIds).sorted(), forKey: StorageKey.bookmarkedHackageIds)
        }
    }

    public var solvedTypedHoleIds: Set<String> = [] {
        didSet {
            scheduleSaveJSON(Array(solvedTypedHoleIds).sorted(), forKey: StorageKey.solvedTypedHoleIds)
        }
    }

    public var selectedTypedHoleCandidateById: [String: String] = [:] {
        didSet {
            scheduleSaveJSON(selectedTypedHoleCandidateById, forKey: StorageKey.selectedTypedHoleCandidateById)
        }
    }

    public var strudelStudioDraftJSON: String? = nil {
        didSet {
            if oldValue != strudelStudioDraftJSON {
                scheduleSaveOptionalString(
                    strudelStudioDraftJSON,
                    forKey: StorageKey.strudelStudioDraftJSON,
                    debounceMs: 400
                )
            }
        }
    }

    public var strudelStudioSlotsJSON: [String: String] = [:] {
        didSet {
            if oldValue != strudelStudioSlotsJSON {
                scheduleSaveJSON(
                    strudelStudioSlotsJSON,
                    forKey: StorageKey.strudelStudioSlotsJSON,
                    debounceMs: 320
                )
            }
        }
    }

    public var completedExerciseIds: Set<String> = [] {
        didSet {
            if oldValue != completedExerciseIds {
                scheduleSaveJSON(
                    Array(completedExerciseIds).sorted(),
                    forKey: StorageKey.completedExerciseIds
                )
            }
        }
    }

    public var completedSectionKeys: Set<String> = [] {
        didSet {
            if oldValue != completedSectionKeys {
                scheduleSaveJSON(
                    Array(completedSectionKeys).sorted(),
                    forKey: StorageKey.completedSectionKeys
                )
            }
        }
    }

    public var dailyCompletedTasksByDate: [String: [String]] = [:] {
        didSet {
            if oldValue != dailyCompletedTasksByDate {
                let pruned = Self.prunedDailyCompletedTasks(dailyCompletedTasksByDate, maxDays: 14)
                scheduleSaveJSON(
                    pruned,
                    forKey: StorageKey.dailyCompletedTasksByDate
                )
            }
        }
    }

    public var flashcardReviewRecords: [String: FlashcardReviewRecord] = [:] {
        didSet {
            if oldValue != flashcardReviewRecords {
                scheduleSaveJSON(
                    flashcardReviewRecords,
                    forKey: StorageKey.flashcardReviewRecords
                )
            }
        }
    }

    public var unmasteredCheckpointIds: Set<String> = [] {
        didSet {
            if oldValue != unmasteredCheckpointIds {
                scheduleSaveJSON(
                    Array(unmasteredCheckpointIds).sorted(),
                    forKey: StorageKey.unmasteredCheckpointIds
                )
            }
        }
    }

    public var studyActiveDateKeys: [String] = [] {
        didSet {
            if oldValue != studyActiveDateKeys {
                let normalized = Self.normalizedStudyActiveDateKeys(studyActiveDateKeys, maxDays: 365)
                scheduleSaveJSON(
                    normalized,
                    forKey: StorageKey.studyActiveDateKeys
                )
            }
        }
    }

    // MARK: Floating HUD Toast State
    public var activeHudToast: StudioHudToast? = nil

    // MARK: Initialization

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.course = DailyCourseProgress(defaults: defaults)
        StudioDeviceProfile.configure(isPhone: UIDevice.current.userInterfaceIdiom == .phone)
        StudioKeyboardResponderTracker.shared.installIfNeeded()

        if let rawAppearance = defaults.string(forKey: StorageKey.readerAppearance) {
            let migrated = ReaderAppearance.fromStored(rawAppearance)
            self.readerAppearance = migrated
            if rawAppearance != migrated.rawValue {
                defaults.set(migrated.rawValue, forKey: StorageKey.readerAppearance)
            }
        } else if let legacy = defaults.string(forKey: StorageKey.legacyReaderTheme) {
            let migrated = ReaderAppearance.fromStored(legacy)
            self.readerAppearance = migrated
            defaults.set(migrated.rawValue, forKey: StorageKey.readerAppearance)
        }

        if let rawScale = defaults.string(forKey: StorageKey.readerFontScale) {
            self.readerFontScale = ReaderFontScale.fromStored(rawScale)
        }

        if defaults.object(forKey: StorageKey.liveActivitiesEnabled) != nil {
            self.liveActivitiesEnabled = defaults.bool(forKey: StorageKey.liveActivitiesEnabled)
        }

        let savedChapter = defaults.integer(forKey: StorageKey.activeChapterId)
        if savedChapter >= 1 {
            self.activeChapterId = savedChapter
        }

        if let completed: [Int] = Self.loadJSON([Int].self, from: defaults, forKey: StorageKey.completedChapters) {
            let set = Set(completed)
            self.completedChapterIds = set
            self.completedChapterCount = set.count
        }
        if let rawNotes: [String: String] = Self.loadJSON([String: String].self, from: defaults, forKey: StorageKey.chapterNotes) {
            var restored: [Int: String] = [:]
            restored.reserveCapacity(rawNotes.count)
            for (key, value) in rawNotes {
                if let intKey = Int(key) {
                    restored[intKey] = value
                }
            }
            self.chapterNotes = restored
        }
        if let bookmarks: [Int] = Self.loadJSON([Int].self, from: defaults, forKey: StorageKey.bookmarkedChapters) {
            self.bookmarkedChapterIds = Set(bookmarks)
        }
        if let answers: [String: Int] = Self.loadJSON([String: Int].self, from: defaults, forKey: StorageKey.quizAnswers) {
            self.quizAnswers = answers
        }
        if let checkpoints: [String] = Self.loadJSON([String].self, from: defaults, forKey: StorageKey.solvedCheckpointIds) {
            let set = Set(checkpoints)
            self.solvedCheckpointIds = set
            self.solvedCheckpointCount = set.count
        }
        if let highlights: [String] = Self.loadJSON([String].self, from: defaults, forKey: StorageKey.savedHighlightKeys) {
            let set = Set(highlights)
            self.savedHighlightKeys = set
            self.savedHighlightCount = set.count
        }
        if let takeaways: [String] = Self.loadJSON([String].self, from: defaults, forKey: StorageKey.checkedTakeawayIds) {
            self.checkedTakeawayIds = Set(takeaways)
        }
        if let rawLastSections: [String: String] = Self.loadJSON(
            [String: String].self,
            from: defaults,
            forKey: StorageKey.lastReadSectionIdByChapter
        ) {
            var restored: [Int: String] = [:]
            restored.reserveCapacity(rawLastSections.count)
            for (key, value) in rawLastSections {
                if let intKey = Int(key), !value.isEmpty {
                    restored[intKey] = value
                }
            }
            self.lastReadSectionIdByChapter = restored
        }
        if let hackageBookmarks: [String] = Self.loadJSON(
            [String].self,
            from: defaults,
            forKey: StorageKey.bookmarkedHackageIds
        ) {
            self.bookmarkedHackageIds = Set(hackageBookmarks)
        }
        if let solvedHoles: [String] = Self.loadJSON(
            [String].self,
            from: defaults,
            forKey: StorageKey.solvedTypedHoleIds
        ) {
            self.solvedTypedHoleIds = Set(solvedHoles)
        }
        if let selectedCandidates: [String: String] = Self.loadJSON(
            [String: String].self,
            from: defaults,
            forKey: StorageKey.selectedTypedHoleCandidateById
        ) {
            self.selectedTypedHoleCandidateById = selectedCandidates
        }
        if let draft = defaults.string(forKey: StorageKey.strudelStudioDraftJSON), !draft.isEmpty {
            self.strudelStudioDraftJSON = draft
        }
        if let slots: [String: String] = Self.loadJSON(
            [String: String].self,
            from: defaults,
            forKey: StorageKey.strudelStudioSlotsJSON
        ) {
            self.strudelStudioSlotsJSON = slots
        }
        if let exercises: [String] = Self.loadJSON(
            [String].self,
            from: defaults,
            forKey: StorageKey.completedExerciseIds
        ) {
            self.completedExerciseIds = Set(exercises)
        }
        if let sections: [String] = Self.loadJSON(
            [String].self,
            from: defaults,
            forKey: StorageKey.completedSectionKeys
        ) {
            self.completedSectionKeys = Set(sections)
        }
        if let dailyTasks: [String: [String]] = Self.loadJSON(
            [String: [String]].self,
            from: defaults,
            forKey: StorageKey.dailyCompletedTasksByDate
        ) {
            self.dailyCompletedTasksByDate = Self.prunedDailyCompletedTasks(dailyTasks, maxDays: 14)
        }
        if let reviewRecords: [String: FlashcardReviewRecord] = Self.loadJSON(
            [String: FlashcardReviewRecord].self,
            from: defaults,
            forKey: StorageKey.flashcardReviewRecords
        ) {
            self.flashcardReviewRecords = reviewRecords
        }
        if let unmastered: [String] = Self.loadJSON(
            [String].self,
            from: defaults,
            forKey: StorageKey.unmasteredCheckpointIds
        ) {
            self.unmasteredCheckpointIds = Set(unmastered)
        }
        var combinedStudyDays: [String] = Self.loadJSON(
            [String].self,
            from: defaults,
            forKey: StorageKey.studyActiveDateKeys
        ) ?? []
        for (dateKey, tasks) in self.dailyCompletedTasksByDate where !dateKey.isEmpty && !tasks.isEmpty {
            combinedStudyDays.append(dateKey)
        }
        if !combinedStudyDays.isEmpty {
            self.studyActiveDateKeys = Self.normalizedStudyActiveDateKeys(combinedStudyDays, maxDays: 365)
        }

        loadFirstPocketExperienceState(from: defaults)

        #if DEBUG
        let launchArguments = ProcessInfo.processInfo.arguments
        if launchArguments.contains("-showAppearancePopover") {
            self.debugShowAppearancePopover = true
            self.isAppearancePopoverPresented = true
        }
        if launchArguments.contains("--debug-pixel-easter-egg") || launchArguments.contains("-debugPixelEasterEgg") {
            self.debugShowPixelEasterEgg = true
        }
        for (index, argument) in launchArguments.enumerated() {
            let candidateScene: String?
            if argument.hasPrefix("--debug-pixel-scene=") {
                candidateScene = String(argument.dropFirst("--debug-pixel-scene=".count))
            } else if (argument == "--debug-pixel-scene" || argument == "-debugPixelScene"),
                      index + 1 < launchArguments.count {
                candidateScene = launchArguments[index + 1]
            } else {
                candidateScene = nil
            }
            if let rawScene = candidateScene?
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased(),
               rawScene == "hockey" || rawScene == "skiing" || rawScene == "fishing" || rawScene == "snowman" {
                self.debugPixelEasterEggScene = rawScene
            }

            let candidateOffset: String?
            if argument.hasPrefix("--debug-pixel-offset=") {
                candidateOffset = String(argument.dropFirst("--debug-pixel-offset=".count))
            } else if (argument == "--debug-pixel-offset" || argument == "-debugPixelOffset"),
                      index + 1 < launchArguments.count {
                candidateOffset = launchArguments[index + 1]
            } else {
                candidateOffset = nil
            }
            if let rawOffset = candidateOffset?.trimmingCharacters(in: .whitespacesAndNewlines),
               let parsedOffset = Double(rawOffset),
               parsedOffset.isFinite,
               parsedOffset >= 0 {
                self.debugPixelEasterEggOffset = parsedOffset
            }
        }
        #endif
    }

    // MARK: - Deep-Link Navigation Helpers

    private func updateCompactReturnOrigin(from previousMode: AppMode, to nextMode: AppMode) {
        if previousMode == .typeclass,
           (nextMode == .reader || nextMode == .hackage || nextMode == .patterns) {
            let nextOrigin = CompactReturnOrigin(
                sourceMode: .typeclass,
                destinationMode: nextMode,
                label: "图谱"
            )
            if compactReturnOrigin != nextOrigin {
                compactReturnOrigin = nextOrigin
            }
        } else if previousMode != nextMode, compactReturnOrigin != nil {
            compactReturnOrigin = nil
        }
    }

    public func clearCompactReturnOrigin() {
        if compactReturnOrigin != nil {
            compactReturnOrigin = nil
        }
    }

    @discardableResult
    public func returnToCompactOrigin() -> AppMode? {
        guard let origin = compactReturnOrigin else { return nil }
        compactReturnOrigin = nil
        if origin.sourceMode == .typeclass, typeclassSubmode != .graph {
            typeclassSubmode = .graph
        }
        if activeMode != origin.sourceMode {
            activeMode = origin.sourceMode
        }
        return origin.sourceMode
    }

    public func jumpToReduction(_ id: String) {
        let previousMode = activeMode
        if reductionSubmode != .equational {
            reductionSubmode = .equational
        }
        if selectedReductionId != id {
            selectedReductionId = id
        }
        updateCompactReturnOrigin(from: previousMode, to: .reduction)
        if activeMode != .reduction {
            activeMode = .reduction
        }
    }

    public func jumpToPlayground(_ kind: InteractivePlaygroundKind) {
        let previousMode = activeMode
        if reductionSubmode != .playgrounds {
            reductionSubmode = .playgrounds
        }
        if selectedPlayground != kind {
            selectedPlayground = kind
        }
        updateCompactReturnOrigin(from: previousMode, to: .reduction)
        if activeMode != .reduction {
            activeMode = .reduction
        }
    }

    public func jumpToTypeclass(_ id: String) {
        let previousMode = activeMode
        if typeclassSubmode != .graph {
            typeclassSubmode = .graph
        }
        if selectedTypeclassId != id {
            selectedTypeclassId = id
        }
        typeclassFocusRequest = TypeclassFocusRequest(nodeId: id, openCanvas: true)
        updateCompactReturnOrigin(from: previousMode, to: .typeclass)
        if activeMode != .typeclass {
            activeMode = .typeclass
        }
    }

    public func consumeTypeclassFocusRequest(id: UUID) {
        guard typeclassFocusRequest?.id == id else { return }
        typeclassFocusRequest = nil
    }

    public func jumpToTypedHole(_ id: String) {
        let previousMode = activeMode
        if typeclassSubmode != .typedHoles {
            typeclassSubmode = .typedHoles
        }
        if selectedTypedHoleId != id {
            selectedTypedHoleId = id
        }
        updateCompactReturnOrigin(from: previousMode, to: .typeclass)
        if activeMode != .typeclass {
            activeMode = .typeclass
        }
    }

    public func jumpToHackage(query: String) {
        let previousMode = activeMode
        pendingDirectIndexSignature = nil
        if hackageSearchQuery != query {
            hackageSearchQuery = query
        }
        if hackageScope != .curated {
            hackageScope = .curated
        }
        hackageJumpNonce &+= 1
        updateCompactReturnOrigin(from: previousMode, to: .hackage)
        if activeMode != .hackage {
            activeMode = .hackage
        }
    }

    public func requestReaderScroll(chapterId: Int, anchorId: String) {
        let targetChapterId = max(chapterId, 1)
        if activeChapterId != targetChapterId {
            activeChapterId = targetChapterId
        }
        readerScrollRequestNonce &+= 1
        readerScrollRequest = ReaderScrollRequest(
            chapterId: targetChapterId,
            anchorId: anchorId,
            nonce: readerScrollRequestNonce
        )
    }

    public func consumeReaderScrollRequest(nonce: Int) {
        guard let current = readerScrollRequest, current.nonce == nonce else { return }
        if pendingScrollSectionId == current.anchorId {
            pendingScrollSectionId = nil
        }
        readerScrollRequest = nil
    }

    public func jumpToChapter(_ id: Int) {
        let previousMode = activeMode
        let clamped = max(id, 1)
        if activeChapterId != clamped {
            activeChapterId = clamped
        }
        if pendingScrollSectionId != nil {
            pendingScrollSectionId = nil
        }
        if readerScrollRequest != nil {
            readerScrollRequest = nil
        }
        updateCompactReturnOrigin(from: previousMode, to: .reader)
        if activeMode != .reader {
            activeMode = .reader
        }
    }

    public func jumpToSection(chapterId: Int, sectionId: String) {
        let previousMode = activeMode
        let targetChapterId = max(chapterId, 1)
        pendingScrollSectionId = sectionId
        requestReaderScroll(chapterId: targetChapterId, anchorId: sectionId)
        updateCompactReturnOrigin(from: previousMode, to: .reader)
        if activeMode != .reader {
            activeMode = .reader
        }
    }

    public func jumpToHackageCurated(id: String) {
        let previousMode = activeMode
        pendingDirectIndexSignature = nil
        if hackageScope != .curated {
            hackageScope = .curated
        }
        if !hackageSearchQuery.isEmpty {
            hackageSearchQuery = ""
        }
        if selectedCuratedSignatureId != id {
            selectedCuratedSignatureId = id
        }
        hackageJumpNonce &+= 1
        updateCompactReturnOrigin(from: previousMode, to: .hackage)
        if activeMode != .hackage {
            activeMode = .hackage
        }
    }

    public func jumpToHackageIndexSignature(_ signature: HackageIndexSignature) {
        let previousMode = activeMode
        if hackageScope != .indexSignatures {
            hackageScope = .indexSignatures
        }
        selectedIndexSignature = signature
        pendingDirectIndexSignature = signature
        if !hackageSearchQuery.isEmpty {
            hackageSearchQuery = ""
        }
        hackageJumpNonce &+= 1
        updateCompactReturnOrigin(from: previousMode, to: .hackage)
        if activeMode != .hackage {
            activeMode = .hackage
        }
    }

    public func jumpToHackagePackage(name: String) {
        let previousMode = activeMode
        pendingDirectIndexSignature = nil
        if hackageScope != .packages {
            hackageScope = .packages
        }
        if hackageSearchQuery != name {
            hackageSearchQuery = name
        }
        hackageJumpNonce &+= 1
        updateCompactReturnOrigin(from: previousMode, to: .hackage)
        if activeMode != .hackage {
            activeMode = .hackage
        }
    }

    public func clearHackageSearchQuery() {
        if !hackageSearchQuery.isEmpty {
            hackageSearchQuery = ""
        }
    }

    public func jumpToPattern(_ id: String) {
        let previousMode = activeMode
        if selectedPatternId != id {
            selectedPatternId = id
        }
        updateCompactReturnOrigin(from: previousMode, to: .patterns)
        if activeMode != .patterns {
            activeMode = .patterns
        }
    }

    public func openReductionPredictChallenge(scenarioId: String? = nil) {
        let previousMode = activeMode
        if let scenarioId, selectedReductionId != scenarioId {
            selectedReductionId = scenarioId
        }
        if reductionSubmode != .equational {
            reductionSubmode = .equational
        }
        if !prefersReductionPredictMode {
            prefersReductionPredictMode = true
        }
        updateCompactReturnOrigin(from: previousMode, to: .reduction)
        if activeMode != .reduction {
            activeMode = .reduction
        }
    }

    public func triggerDailyLesson(
        preferredChapterId: Int? = nil,
        preferredCardId: String? = nil,
        preferredStep: String? = nil,
        openReviewDirectly: Bool = false,
        source: String = "widget"
    ) {
        let validatedChapterId: Int?
        if let preferredChapterId, (1...20).contains(preferredChapterId) {
            validatedChapterId = preferredChapterId
            if activeChapterId != preferredChapterId {
                activeChapterId = preferredChapterId
            }
        } else {
            validatedChapterId = nil
        }
        let normalizedCardId: String? = {
            guard let raw = preferredCardId?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !raw.isEmpty else {
                return nil
            }
            return raw
        }()
        let normalizedStep: String? = {
            guard let raw = preferredStep?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
                  !raw.isEmpty else {
                return nil
            }
            return raw
        }()
        dailySessionLaunchRequest = DailyLessonLaunchRequest(
            preferredChapterId: validatedChapterId,
            preferredCardId: normalizedCardId,
            preferredStep: normalizedStep,
            openReviewDirectly: openReviewDirectly,
            source: source
        )
    }

    public func triggerReviewSession(
        preferredChapterId: Int? = nil,
        preferredCardId: String? = nil,
        source: String = "liveactivity"
    ) {
        triggerDailyLesson(
            preferredChapterId: preferredChapterId,
            preferredCardId: preferredCardId,
            preferredStep: nil,
            openReviewDirectly: true,
            source: source
        )
    }

    public func consumeDailyLessonLaunchRequest(id: UUID) {
        guard dailySessionLaunchRequest?.id == id else { return }
        dailySessionLaunchRequest = nil
        // Keep pendingForcePracticeVariantId until the session closes so
        // fullScreenCover re-builds still see the forced pocket variant.
    }

    public func clearPendingForcePracticeVariant() {
        pendingForcePracticeVariantId = nil
    }

    // MARK: - Typeclass Node Learning Progress Resolver (Single Primary State; Zero XP)

    public func typeclassProgressState(
        for node: TypeclassNode,
        todayChapterId: Int,
        todayNodeIds: Set<String>,
        chapters: [Chapter],
        typedHoles: [TypedHoleChallenge],
        flashcards: [FlashcardItem]
    ) -> TypeclassNodeProgressState {
        // 1. Today's daily lesson chapter or explicitly mapped today nodes
        if node.chapterId == todayChapterId || todayNodeIds.contains(node.id) {
            return .todayRelevant
        }

        // 2. All related Typed Holes for this typeclass solved
        let relatedHoles = typedHoles.filter {
            $0.relatedTypeclass?.caseInsensitiveCompare(node.id) == .orderedSame
        }
        if !relatedHoles.isEmpty && relatedHoles.allSatisfy({ solvedTypedHoleIds.contains($0.id) }) {
            return .holeSolved
        }

        // 3. Owning chapter completed or at least half of its sections completed
        if completedChapterIds.contains(node.chapterId) {
            return .chapterRead
        }
        if let chapter = chapters.first(where: { $0.id == node.chapterId }),
           !chapter.sections.isEmpty,
           completedSectionCount(for: node.chapterId, sectionIds: chapter.sections.map(\.id)) * 2 >= chapter.sections.count {
            return .chapterRead
        }

        // 4. Due flashcards exist in this node's chapter
        let chapterFlashcards = flashcards.filter { $0.chapterId == node.chapterId }
        if dueFlashcardCount(in: chapterFlashcards) > 0 {
            return .dueReview
        }

        // 5. Default untouched neutral state
        return .notStarted
    }

    public func typeclassProgressSignature(
        todayChapterId: Int,
        todayNodeIds: Set<String>
    ) -> String {
        let sortedTodayNodes = todayNodeIds.sorted().joined(separator: ",")
        let sortedChapters = completedChapterIds.sorted().map(String.init).joined(separator: ",")
        let sortedSections = completedSectionKeys.sorted().joined(separator: ",")
        let sortedHoles = solvedTypedHoleIds.sorted().joined(separator: ",")
        let reviewDigest = flashcardReviewRecords
            .sorted { $0.key < $1.key }
            .map { "\($0.key)=\($0.value.dueDateKey):\($0.value.lastRemembered ? 1 : 0)" }
            .joined(separator: ",")
        return "t=\(todayChapterId)|tn=\(sortedTodayNodes)|ch=\(sortedChapters)|sc=\(completedSectionKeys.count):\(sortedSections)|h=\(sortedHoles)|fc=\(flashcardReviewRecords.count):\(reviewDigest)|d=\(Self.todayDateKey())"
    }

    // MARK: - Study Progress & Apple Books Reading Helpers

    public func isChapterCompleted(_ chapterId: Int) -> Bool {
        completedChapterIds.contains(chapterId)
    }

    public func isBookmarked(_ chapterId: Int) -> Bool {
        bookmarkedChapterIds.contains(chapterId)
    }

    public func isHighlighted(_ key: String) -> Bool {
        savedHighlightKeys.contains(key)
    }

    public func isCheckpointSolved(_ id: String) -> Bool {
        solvedCheckpointIds.contains(id)
    }

    public func toggleChapterCompleted(_ chapterId: Int, chapterTitle: String? = nil) {
        _ = chapterTitle
        if completedChapterIds.contains(chapterId) {
            completedChapterIds.remove(chapterId)
        } else {
            completedChapterIds.insert(chapterId)
        }
    }

    @discardableResult
    public func toggleChapterBookmarked(_ chapterId: Int) -> Bool {
        if bookmarkedChapterIds.contains(chapterId) {
            bookmarkedChapterIds.remove(chapterId)
            return false
        } else {
            bookmarkedChapterIds.insert(chapterId)
            return true
        }
    }

    @discardableResult
    public func toggleHighlight(_ key: String) -> Bool {
        if savedHighlightKeys.contains(key) {
            savedHighlightKeys.remove(key)
            showHud(icon: "highlighter", message: "已取消要点高亮", tone: .neutral)
            return false
        } else {
            savedHighlightKeys.insert(key)
            showHud(icon: "highlighter", message: "已高亮要点", badge: "书摘", tone: .accent)
            return true
        }
    }

    public func toggleFocusReadingMode() {
        isFocusReadingMode.toggle()
        showHud(
            icon: isFocusReadingMode ? "book.pages" : "sidebar.left",
            message: isFocusReadingMode ? "专注阅读模式" : "已恢复常规工作区",
            tone: isFocusReadingMode ? .accent : .neutral
        )
    }

    public func markCheckpointSolved(_ id: String) {
        guard !id.isEmpty else { return }
        solvedCheckpointIds.insert(id)
        unmasteredCheckpointIds.remove(id)
        recordStudyActivity()
    }

    public func saveChapterNote(_ note: String, for chapterId: Int) {
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            chapterNotes.removeValue(forKey: chapterId)
        } else {
            chapterNotes[chapterId] = note
        }
    }

    public func recordQuizAnswer(_ optionIndex: Int, for questionId: String, isCorrect: Bool? = nil) {
        guard !questionId.isEmpty else { return }
        quizAnswers[questionId] = optionIndex
        if let isCorrect {
            if isCorrect {
                unmasteredCheckpointIds.remove(questionId)
            } else {
                unmasteredCheckpointIds.insert(questionId)
            }
        }
    }

    public func isTakeawayChecked(_ key: String) -> Bool {
        checkedTakeawayIds.contains(key)
    }

    public func toggleTakeaway(_ key: String) {
        if checkedTakeawayIds.contains(key) {
            checkedTakeawayIds.remove(key)
        } else {
            checkedTakeawayIds.insert(key)
        }
    }

    public func recordLastReadSection(_ sectionId: String, for chapterId: Int) {
        guard chapterId >= 1, !sectionId.isEmpty else { return }
        if lastReadSectionIdByChapter[chapterId] != sectionId {
            lastReadSectionIdByChapter[chapterId] = sectionId
        }
    }

    public func lastReadSectionId(for chapterId: Int) -> String? {
        lastReadSectionIdByChapter[chapterId]
    }

    public func isHackageBookmarked(_ id: String) -> Bool {
        bookmarkedHackageIds.contains(id)
    }

    public func toggleHackageBookmark(_ id: String) {
        if bookmarkedHackageIds.contains(id) {
            bookmarkedHackageIds.remove(id)
        } else {
            bookmarkedHackageIds.insert(id)
        }
    }

    public func recordTypedHoleSelection(holeId: String, candidateId: String, isSolved: Bool) {
        if selectedTypedHoleCandidateById[holeId] != candidateId {
            selectedTypedHoleCandidateById[holeId] = candidateId
        }
        if isSolved && !solvedTypedHoleIds.contains(holeId) {
            solvedTypedHoleIds.insert(holeId)
        }
    }

    public func resetTypedHole(holeId: String) {
        selectedTypedHoleCandidateById.removeValue(forKey: holeId)
        solvedTypedHoleIds.remove(holeId)
    }

    public func saveStrudelStudioDraft(_ json: String?) {
        let normalized: String?
        if let json, !json.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            normalized = json
        } else {
            normalized = nil
        }
        if strudelStudioDraftJSON != normalized {
            strudelStudioDraftJSON = normalized
        }
    }

    public func saveStrudelStudioSlot(_ json: String?, forSlot slotId: String) {
        let trimmedSlot = slotId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedSlot.isEmpty else { return }
        if let json, !json.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if strudelStudioSlotsJSON[trimmedSlot] != json {
                strudelStudioSlotsJSON[trimmedSlot] = json
            }
        } else {
            strudelStudioSlotsJSON.removeValue(forKey: trimmedSlot)
        }
    }

    public func markExerciseCompleted(_ id: String) {
        guard !id.isEmpty else { return }
        if !completedExerciseIds.contains(id) {
            completedExerciseIds.insert(id)
        }
    }

    public func isExerciseCompleted(_ id: String) -> Bool {
        completedExerciseIds.contains(id)
    }

    // MARK: - Section Checklist Helpers

    public static func sectionChecklistKey(chapterId: Int, sectionId: String) -> String {
        "\(chapterId)::\(sectionId)"
    }

    public static func dailyReadingTaskId(chapterId: Int, sectionId: String) -> String {
        "daily-read-\(chapterId)-\(sectionId)"
    }

    public func isSectionCompleted(chapterId: Int, sectionId: String) -> Bool {
        guard chapterId >= 1, !sectionId.isEmpty else { return false }
        return completedSectionKeys.contains(Self.sectionChecklistKey(chapterId: chapterId, sectionId: sectionId))
    }

    @discardableResult
    public func toggleSectionCompleted(chapterId: Int, sectionId: String) -> Bool {
        guard chapterId >= 1, !sectionId.isEmpty else { return false }
        let key = Self.sectionChecklistKey(chapterId: chapterId, sectionId: sectionId)
        if completedSectionKeys.contains(key) {
            completedSectionKeys.remove(key)
            return false
        } else {
            completedSectionKeys.insert(key)
            return true
        }
    }

    @discardableResult
    public func toggleSectionCompletedAndSyncDaily(
        chapterId: Int,
        sectionId: String,
        allSectionIds: [String],
        now: Date = Date()
    ) -> SectionCompletionOutcome {
        let chapterAlreadyCompleted = isChapterCompleted(chapterId)
        guard chapterId >= 1, !sectionId.isEmpty else {
            return SectionCompletionOutcome(
                isNowCompleted: false,
                syncedDailyTaskId: nil,
                allSectionsCompleted: false,
                chapterAlreadyCompleted: chapterAlreadyCompleted
            )
        }

        let key = Self.sectionChecklistKey(chapterId: chapterId, sectionId: sectionId)
        let dailyTaskId = Self.dailyReadingTaskId(chapterId: chapterId, sectionId: sectionId)
        let legacyDailyTaskId = "daily::reading::ch\(chapterId)::\(sectionId)"
        let isNowCompleted: Bool
        var syncedDailyTaskId: String? = nil

        if completedSectionKeys.contains(key) {
            completedSectionKeys.remove(key)
            isNowCompleted = false
            if unmarkDailyTaskCompleted(dailyTaskId, now: now) {
                syncedDailyTaskId = dailyTaskId
            }
            if unmarkDailyTaskCompleted(legacyDailyTaskId, now: now), syncedDailyTaskId == nil {
                syncedDailyTaskId = legacyDailyTaskId
            }
        } else {
            completedSectionKeys.insert(key)
            isNowCompleted = true
            markDailyTaskCompleted(dailyTaskId, now: now)
            syncedDailyTaskId = dailyTaskId
        }

        let uniqueSectionIds = Set(allSectionIds.filter { !$0.isEmpty })
        let allSectionsCompleted = !uniqueSectionIds.isEmpty
            && completedSectionCount(for: chapterId, sectionIds: Array(uniqueSectionIds)) >= uniqueSectionIds.count

        return SectionCompletionOutcome(
            isNowCompleted: isNowCompleted,
            syncedDailyTaskId: syncedDailyTaskId,
            allSectionsCompleted: allSectionsCompleted,
            chapterAlreadyCompleted: chapterAlreadyCompleted
        )
    }

    public func markSectionCompleted(chapterId: Int, sectionId: String) {
        guard chapterId >= 1, !sectionId.isEmpty else { return }
        let key = Self.sectionChecklistKey(chapterId: chapterId, sectionId: sectionId)
        if !completedSectionKeys.contains(key) {
            completedSectionKeys.insert(key)
        }
        recordLastReadSection(sectionId, for: chapterId)
        recordStudyActivity()
    }

    @discardableResult
    public func syncChapterCompletionIfAllSectionsCompleted(
        chapterId: Int,
        chapterTitle: String,
        sectionIds: [String]
    ) -> Bool {
        let uniqueSectionIds = Array(Set(sectionIds.filter { !$0.isEmpty }))
        guard chapterId >= 1,
              !uniqueSectionIds.isEmpty,
              completedSectionCount(for: chapterId, sectionIds: uniqueSectionIds) >= uniqueSectionIds.count,
              !isChapterCompleted(chapterId) else {
            return false
        }
        _ = chapterTitle
        completedChapterIds.insert(chapterId)
        recordStudyActivity()
        return true
    }

    public func completedSectionCount(for chapter: Chapter) -> Int {
        completedSectionCount(for: chapter.id, sectionIds: chapter.sections.map(\.id))
    }

    public func totalCompletedSectionCount(across chapters: [Chapter]) -> Int {
        guard !chapters.isEmpty else { return completedSectionKeys.count }
        var total = 0
        for chapter in chapters {
            total += completedSectionCount(for: chapter.id, sectionIds: chapter.sections.map(\.id))
        }
        return total
    }

    public func completedSectionCount(for chapterId: Int, sectionIds: [String]) -> Int {
        guard chapterId >= 1, !sectionIds.isEmpty else { return 0 }
        var count = 0
        var seen: Set<String> = []
        for sectionId in sectionIds where !sectionId.isEmpty {
            if seen.insert(sectionId).inserted,
               completedSectionKeys.contains(Self.sectionChecklistKey(chapterId: chapterId, sectionId: sectionId)) {
                count += 1
            }
        }
        return count
    }

    // MARK: - Spaced Flashcard Review Helpers

    public func recordFlashcardReview(cardId: String, remembered: Bool, now: Date = Date()) {
        let trimmedId = cardId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedId.isEmpty else { return }

        let existing = flashcardReviewRecords[trimmedId]
        let nextIntervalDays: Int
        let nextDueDateKey: String

        if remembered {
            if let existing, existing.lastRemembered {
                switch existing.intervalDays {
                case ..<1:
                    nextIntervalDays = 1
                case 1..<3:
                    nextIntervalDays = 3
                case 3..<7:
                    nextIntervalDays = 7
                default:
                    nextIntervalDays = 14
                }
            } else {
                nextIntervalDays = 1
            }
            nextDueDateKey = Self.dateKey(byAddingDays: nextIntervalDays, to: now)
        } else {
            nextIntervalDays = 1
            nextDueDateKey = Self.todayDateKey(now: now)
        }

        let updatedRecord = FlashcardReviewRecord(
            cardId: trimmedId,
            dueDateKey: nextDueDateKey,
            intervalDays: nextIntervalDays,
            reviewCount: (existing?.reviewCount ?? 0) + 1,
            lastRemembered: remembered
        )
        flashcardReviewRecords[trimmedId] = updatedRecord
        recordStudyActivity(now: now)
    }

    public func isFlashcardDue(_ cardId: String, now: Date = Date()) -> Bool {
        let trimmedId = cardId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedId.isEmpty else { return false }
        guard let record = flashcardReviewRecords[trimmedId] else {
            return true
        }
        return record.dueDateKey <= Self.todayDateKey(now: now)
    }

    /// Single Source of Truth (SSOT) for Today's concept-review queue & counts.
    /// Guarantees Today card, `DailyReviewView` (queue + badges), and Review Live Activity
    /// (`remainingCount` & `totalCount`) ALWAYS display the EXACT same numbers and deterministic order.
    public func dailyReviewSnapshot(
        chapters: [Chapter],
        flashcards: [FlashcardItem],
        preferredChapterId: Int? = nil,
        preferredCardId: String? = nil,
        flashcardLimit: Int = 8,
        checkpointLimit: Int = 8,
        now: Date = Date()
    ) -> DailyReviewSnapshot {
        let allDueFlashcards = orderedDueFlashcardsInScope(
            from: flashcards,
            preferredChapterId: preferredChapterId,
            preferredCardId: preferredCardId,
            now: now
        )
        let cappedFlashcards = flashcardLimit > 0
            ? Array(allDueFlashcards.prefix(flashcardLimit))
            : []

        let allDueCheckpoints = orderedDueCheckpointsInScope(
            from: chapters,
            preferredChapterId: preferredChapterId
        )
        let cappedCheckpoints = checkpointLimit > 0
            ? Array(allDueCheckpoints.prefix(checkpointLimit))
            : []

        return DailyReviewSnapshot(
            dueFlashcards: cappedFlashcards,
            dueCheckpoints: cappedCheckpoints,
            totalDueFlashcardsInScope: allDueFlashcards.count
        )
    }

    /// Voluntary extra-practice flashcards from outside the current due scope (only used when
    /// the learner explicitly requests a bonus round after clearing all due reviews).
    public func voluntaryRefresherFlashcards(
        from cards: [FlashcardItem],
        preferredChapterId: Int? = nil,
        limit: Int = 8,
        now: Date = Date()
    ) -> [FlashcardItem] {
        guard !cards.isEmpty, limit > 0 else { return [] }
        let dueInScope = orderedDueFlashcardsInScope(
            from: cards,
            preferredChapterId: preferredChapterId,
            preferredCardId: nil,
            now: now
        )
        if !dueInScope.isEmpty {
            return Array(dueInScope.prefix(limit))
        }

        let focusChapterId = preferredChapterId ?? course.chapterId
        var unseenOther: [(card: FlashcardItem, index: Int)] = []
        var reviewedOther: [(card: FlashcardItem, dueDateKey: String, index: Int)] = []
        for (idx, card) in cards.enumerated() {
            if let record = flashcardReviewRecords[card.id] {
                reviewedOther.append((card, record.dueDateKey, idx))
            } else if card.chapterId < focusChapterId {
                unseenOther.append((card, idx))
            }
        }
        unseenOther.sort { lhs, rhs in
            let lhsDist = abs(lhs.card.chapterId - focusChapterId)
            let rhsDist = abs(rhs.card.chapterId - focusChapterId)
            if lhsDist != rhsDist { return lhsDist < rhsDist }
            if lhs.card.chapterId != rhs.card.chapterId { return lhs.card.chapterId < rhs.card.chapterId }
            return lhs.index < rhs.index
        }
        reviewedOther.sort { lhs, rhs in
            if lhs.dueDateKey != rhs.dueDateKey { return lhs.dueDateKey < rhs.dueDateKey }
            return lhs.index < rhs.index
        }
        var result: [FlashcardItem] = []
        result.reserveCapacity(min(limit, cards.count))
        for item in unseenOther where result.count < limit {
            result.append(item.card)
        }
        for item in reviewedOther where result.count < limit {
            result.append(item.card)
        }
        return result
    }

    public func dueFlashcards(
        from cards: [FlashcardItem],
        preferredChapterId: Int? = nil,
        preferredCardId: String? = nil,
        limit: Int = 8,
        now: Date = Date()
    ) -> [FlashcardItem] {
        guard !cards.isEmpty, limit > 0 else { return [] }
        let ordered = orderedDueFlashcardsInScope(
            from: cards,
            preferredChapterId: preferredChapterId,
            preferredCardId: preferredCardId,
            now: now
        )
        return Array(ordered.prefix(limit))
    }

    public func dueFlashcardCount(
        in cards: [FlashcardItem],
        preferredChapterId: Int? = nil,
        now: Date = Date()
    ) -> Int {
        guard !cards.isEmpty else { return 0 }
        return orderedDueFlashcardsInScope(
            from: cards,
            preferredChapterId: preferredChapterId,
            preferredCardId: nil,
            now: now
        ).count
    }

    private func orderedDueFlashcardsInScope(
        from cards: [FlashcardItem],
        preferredChapterId: Int?,
        preferredCardId: String?,
        now: Date
    ) -> [FlashcardItem] {
        guard !cards.isEmpty else { return [] }

        let todayKey = Self.todayDateKey(now: now)
        let normalizedPreferredCardId = preferredCardId?.trimmingCharacters(in: .whitespacesAndNewlines)

        var pinnedCard: FlashcardItem? = nil
        if let preferredId = normalizedPreferredCardId, !preferredId.isEmpty {
            pinnedCard = cards.first(where: { $0.id == preferredId })
                ?? cards.first(where: { $0.id.caseInsensitiveCompare(preferredId) == .orderedSame })
        }

        let learnedSectionIds = completedSectionIds
        let focusChapterId = preferredChapterId ?? course.chapterId

        var failedDue: [(card: FlashcardItem, dueDateKey: String, index: Int)] = []
        var scheduledDue: [(card: FlashcardItem, dueDateKey: String, index: Int)] = []
        var unseenFocus: [(card: FlashcardItem, index: Int)] = []
        var unseenRelevant: [(card: FlashcardItem, index: Int)] = []

        for (idx, card) in cards.enumerated() {
            if let pinned = pinnedCard, card.id == pinned.id {
                continue
            }

            if let record = flashcardReviewRecords[card.id] {
                guard record.dueDateKey <= todayKey else { continue }
                if !record.lastRemembered {
                    failedDue.append((card, record.dueDateKey, idx))
                } else {
                    scheduledDue.append((card, record.dueDateKey, idx))
                }
            } else if completedChapterIds.contains(card.chapterId)
                        || learnedSectionIds.contains(card.unlockSectionId ?? "") {
                if card.chapterId == focusChapterId {
                    unseenFocus.append((card, idx))
                } else {
                    unseenRelevant.append((card, idx))
                }
            }
        }

        // Deterministic ordering: current/preferred chapter first, then due date, then chapter & deck order.
        let sortDue: (
            (card: FlashcardItem, dueDateKey: String, index: Int),
            (card: FlashcardItem, dueDateKey: String, index: Int)
        ) -> Bool = { lhs, rhs in
            let lhsFocus = lhs.card.chapterId == focusChapterId
            let rhsFocus = rhs.card.chapterId == focusChapterId
            if lhsFocus != rhsFocus { return lhsFocus }
            if lhs.dueDateKey != rhs.dueDateKey { return lhs.dueDateKey < rhs.dueDateKey }
            if lhs.card.chapterId != rhs.card.chapterId { return lhs.card.chapterId < rhs.card.chapterId }
            return lhs.index < rhs.index
        }

        failedDue.sort(by: sortDue)
        scheduledDue.sort(by: sortDue)
        unseenRelevant.sort { lhs, rhs in
            if lhs.card.chapterId != rhs.card.chapterId { return lhs.card.chapterId < rhs.card.chapterId }
            return lhs.index < rhs.index
        }

        var ordered: [FlashcardItem] = []
        ordered.reserveCapacity(
            (pinnedCard == nil ? 0 : 1) + failedDue.count + scheduledDue.count + unseenFocus.count + unseenRelevant.count
        )

        if let pinnedCard {
            ordered.append(pinnedCard)
        }
        for item in failedDue {
            ordered.append(item.card)
        }
        for item in scheduledDue {
            ordered.append(item.card)
        }
        for item in unseenFocus {
            ordered.append(item.card)
        }
        for item in unseenRelevant {
            ordered.append(item.card)
        }

        return ordered
    }

    private func orderedDueCheckpointsInScope(
        from chapters: [Chapter],
        preferredChapterId: Int?
    ) -> [DailyReviewCheckpointEntry] {
        guard !chapters.isEmpty, !unmasteredCheckpointIds.isEmpty else { return [] }

        let focusChapterId = preferredChapterId ?? course.chapterId
        let unmasteredIds = unmasteredCheckpointIds
        let solvedIds = solvedCheckpointIds

        var entries: [DailyReviewCheckpointEntry] = []
        for chapter in chapters {
            for quiz in chapter.quizzes where unmasteredIds.contains(quiz.id) {
                entries.append(
                    DailyReviewCheckpointEntry(
                        chapter: chapter,
                        quiz: quiz,
                        isUnmasteredMistake: true,
                        isUnsolved: !solvedIds.contains(quiz.id)
                    )
                )
            }
        }

        entries.sort { lhs, rhs in
            let lhsFocus = lhs.chapterId == focusChapterId
            let rhsFocus = rhs.chapterId == focusChapterId
            if lhsFocus != rhsFocus { return lhsFocus }
            if lhs.chapterId != rhs.chapterId { return lhs.chapterId < rhs.chapterId }
            return lhs.id < rhs.id
        }

        return entries
    }

    /// Section ids are unique across the course, so the chapter prefix of the stored keys can be dropped.
    public var completedSectionIds: Set<String> {
        Set(completedSectionKeys.compactMap { key in
            key.range(of: "::").map { String(key[$0.upperBound...]) }
        })
    }

    // MARK: - Minimal Continuous Study Continuity (Date-Key Only; Zero XP / Zero Leagues)

    public func recordStudyActivity(now: Date = Date()) {
        let dayKey = Self.todayDateKey(now: now)
        guard !studyActiveDateKeys.contains(dayKey) else { return }
        studyActiveDateKeys = Self.normalizedStudyActiveDateKeys(studyActiveDateKeys + [dayKey], maxDays: 365)
    }

    public var hasStudiedToday: Bool {
        studyActiveDateKeys.contains(Self.todayDateKey())
    }

    public var currentStudyStreakDays: Int {
        studyStreakDays(asOf: Date())
    }

    public func studyStreakDays(asOf now: Date = Date()) -> Int {
        guard !studyActiveDateKeys.isEmpty else { return 0 }
        let activeSet = Set(studyActiveDateKeys)
        let calendar = Calendar.current
        let startOfToday = calendar.startOfDay(for: now)
        let todayKey = Self.todayDateKey(now: startOfToday)

        var dayOffset: Int
        if activeSet.contains(todayKey) {
            dayOffset = 0
        } else if let yesterday = calendar.date(byAdding: .day, value: -1, to: startOfToday),
                  activeSet.contains(Self.todayDateKey(now: yesterday)) {
            dayOffset = 1
        } else {
            return 0
        }

        var streak = 0
        while streak < 366 {
            guard let targetDate = calendar.date(byAdding: .day, value: -dayOffset, to: startOfToday) else {
                break
            }
            let key = Self.todayDateKey(now: targetDate)
            guard activeSet.contains(key) else { break }
            streak += 1
            dayOffset += 1
        }
        return streak
    }

    /// Lightweight 7-day daily study rhythm (6 days ago through today) derived strictly
    /// from persisted `studyActiveDateKeys` — zero XP, zero leagues, calm continuity only.
    public func recentSevenDayRhythm(now: Date = Date()) -> [StudyRhythmDay] {
        let activeSet = Set(studyActiveDateKeys)
        let calendar = Calendar.current
        let startOfToday = calendar.startOfDay(for: now)
        let weekdaySymbols = ["日", "一", "二", "三", "四", "五", "六"]

        var days: [StudyRhythmDay] = []
        days.reserveCapacity(7)
        for daysAgo in stride(from: 6, through: 0, by: -1) {
            let targetDate = calendar.date(byAdding: .day, value: -daysAgo, to: startOfToday) ?? startOfToday
            let dateKey = Self.todayDateKey(now: targetDate)
            let weekdayIndex = max(0, min(calendar.component(.weekday, from: targetDate) - 1, weekdaySymbols.count - 1))
            days.append(
                StudyRhythmDay(
                    id: dateKey,
                    shortLabel: weekdaySymbols[weekdayIndex],
                    isActive: activeSet.contains(dateKey),
                    isToday: daysAgo == 0
                )
            )
        }
        return days
    }

    // MARK: - Daily Lesson Progress Helpers (Lightweight Per-Day Task Set)

    public static func todayDateKey(now: Date = Date()) -> String {
        let comps = Calendar.current.dateComponents([.year, .month, .day], from: now)
        return String(
            format: "%04d-%02d-%02d",
            comps.year ?? 2026,
            comps.month ?? 1,
            comps.day ?? 1
        )
    }

    private static func dateKey(byAddingDays days: Int, to now: Date) -> String {
        let calendar = Calendar.current
        let base = calendar.startOfDay(for: now)
        let target = calendar.date(byAdding: .day, value: days, to: base) ?? now
        return todayDateKey(now: target)
    }

    public func todayCompletedTaskIds(now: Date = Date()) -> Set<String> {
        let dayKey = Self.todayDateKey(now: now)
        return Set(dailyCompletedTasksByDate[dayKey] ?? [])
    }

    public func isDailyTaskCompleted(_ taskId: String, now: Date = Date()) -> Bool {
        guard !taskId.isEmpty else { return false }
        return todayCompletedTaskIds(now: now).contains(taskId)
    }

    public func markDailyTaskCompleted(_ taskId: String, now: Date = Date()) {
        guard !taskId.isEmpty else { return }
        let dayKey = Self.todayDateKey(now: now)
        var updated = dailyCompletedTasksByDate
        var tasks = updated[dayKey] ?? []
        if !tasks.contains(taskId) {
            tasks.append(taskId)
            updated[dayKey] = tasks
            if updated.count > 14 {
                updated = Self.prunedDailyCompletedTasks(updated, maxDays: 14)
            }
            dailyCompletedTasksByDate = updated
        }
        recordStudyActivity(now: now)
    }

    @discardableResult
    public func unmarkDailyTaskCompleted(_ taskId: String, now: Date = Date()) -> Bool {
        guard !taskId.isEmpty else { return false }
        let dayKey = Self.todayDateKey(now: now)
        guard var tasks = dailyCompletedTasksByDate[dayKey],
              let idx = tasks.firstIndex(of: taskId) else {
            return false
        }
        tasks.remove(at: idx)
        var updated = dailyCompletedTasksByDate
        if tasks.isEmpty {
            updated.removeValue(forKey: dayKey)
        } else {
            updated[dayKey] = tasks
        }
        dailyCompletedTasksByDate = updated
        return true
    }

    static func normalizedStudyActiveDateKeys(
        _ keys: [String],
        maxDays: Int = 365
    ) -> [String] {
        var seen: Set<String> = []
        var cleaned: [String] = []
        cleaned.reserveCapacity(keys.count)
        for raw in keys {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(trimmed).inserted else { continue }
            cleaned.append(trimmed)
        }
        cleaned.sort()
        let cap = max(maxDays, 1)
        if cleaned.count > cap {
            return Array(cleaned.suffix(cap))
        }
        return cleaned
    }

    public func todayCompletedCount(among taskIds: [String], now: Date = Date()) -> Int {
        guard !taskIds.isEmpty else { return 0 }
        let completed = todayCompletedTaskIds(now: now)
        var count = 0
        var seen: Set<String> = []
        for taskId in taskIds where !taskId.isEmpty {
            if seen.insert(taskId).inserted, completed.contains(taskId) {
                count += 1
            }
        }
        return count
    }

    static func prunedDailyCompletedTasks(
        _ map: [String: [String]],
        maxDays: Int = 14
    ) -> [String: [String]] {
        let sortedKeys = map.keys
            .filter { !$0.isEmpty }
            .sorted(by: >)
            .prefix(max(maxDays, 1))
        var result: [String: [String]] = [:]
        result.reserveCapacity(sortedKeys.count)
        for key in sortedKeys {
            guard let rawTasks = map[key], !rawTasks.isEmpty else { continue }
            var deduped: [String] = []
            var seen: Set<String> = []
            for taskId in rawTasks where !taskId.isEmpty {
                if seen.insert(taskId).inserted {
                    deduped.append(taskId)
                }
            }
            if !deduped.isEmpty {
                result[key] = deduped
            }
        }
        return result
    }

    // MARK: - Raycast Floating HUD Toast Trigger (1.6s Tactile Auto-Dismiss)

    public func showHud(
        icon: String,
        message: String,
        badge: String? = nil,
        tone: StudioHudTone = .neutral,
        durationSeconds: Double = 1.6
    ) {
        hudDismissTask?.cancel()
        let toast = StudioHudToast(icon: icon, message: message, badge: badge, tone: tone)
        activeHudToast = toast
        let toastId = toast.id
        let safeDuration = durationSeconds.isFinite ? min(max(durationSeconds, 0.5), 60.0) : 1.6
        let sleepNanos = UInt64(safeDuration * 1_000_000_000)
        hudDismissTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: sleepNanos)
            guard !Task.isCancelled else { return }
            if self?.activeHudToast?.id == toastId {
                self?.activeHudToast = nil
            }
        }
    }

    public func dismissHud() {
        hudDismissTask?.cancel()
        activeHudToast = nil
    }

    // MARK: - Debounced Async Persistence & Synchronous Background Flush

    /// Cancels all pending debounced save tasks and synchronously commits every dirty payload
    /// to `UserDefaults` immediately (called on `scenePhase != .active`).
    public func flushPendingSaves() {
        for task in pendingSaveTasks.values {
            task.cancel()
        }
        pendingSaveTasks.removeAll()

        let commits = pendingSaveCommits
        pendingSaveCommits.removeAll()
        let stampTime = ProgressCloudSyncEngine.now()
        for key in commits.keys where ProgressCloudSyncCatalog.syncableLocalKeys.contains(key) {
            ProgressCloudSyncEngine.bumpLocalStamp(defaults: defaults, localKey: key, at: stampTime)
        }
        for (key, commit) in commits {
            saveGenerationByKey[key] = (saveGenerationByKey[key] ?? 0) &+ 1
            commit()
        }
        // Best-effort iCloud push; never clears local when unavailable.
        _ = ProgressCloudSyncCoordinator.shared.syncNow(defaults: defaults)
    }

    private func scheduleSaveBool(
        _ value: Bool,
        forKey key: String,
        debounceMs: UInt64 = 180
    ) {
        pendingSaveTasks[key]?.cancel()
        let generation = (saveGenerationByKey[key] ?? 0) &+ 1
        saveGenerationByKey[key] = generation

        let userDefaults = defaults
        pendingSaveCommits[key] = {
            userDefaults.set(value, forKey: key)
        }

        pendingSaveTasks[key] = Task(priority: .utility) { [weak self] in
            if debounceMs > 0 {
                try? await Task.sleep(nanoseconds: debounceMs * 1_000_000)
            }
            guard !Task.isCancelled, let self, self.saveGenerationByKey[key] == generation else { return }
            userDefaults.set(value, forKey: key)
            self.noteSyncedKeyWritten(key)
            self.pendingSaveTasks.removeValue(forKey: key)
            self.pendingSaveCommits.removeValue(forKey: key)
        }
    }

    private func scheduleSaveInt(
        _ value: Int,
        forKey key: String,
        debounceMs: UInt64 = 240
    ) {
        pendingSaveTasks[key]?.cancel()
        let generation = (saveGenerationByKey[key] ?? 0) &+ 1
        saveGenerationByKey[key] = generation

        let userDefaults = defaults
        pendingSaveCommits[key] = {
            userDefaults.set(value, forKey: key)
        }

        pendingSaveTasks[key] = Task(priority: .utility) { [weak self] in
            if debounceMs > 0 {
                try? await Task.sleep(nanoseconds: debounceMs * 1_000_000)
            }
            guard !Task.isCancelled, let self, self.saveGenerationByKey[key] == generation else { return }
            userDefaults.set(value, forKey: key)
            self.noteSyncedKeyWritten(key)
            self.pendingSaveTasks.removeValue(forKey: key)
            self.pendingSaveCommits.removeValue(forKey: key)
        }
    }

    private func scheduleSaveOptionalString(
        _ value: String?,
        forKey key: String,
        debounceMs: UInt64 = 320
    ) {
        pendingSaveTasks[key]?.cancel()
        let generation = (saveGenerationByKey[key] ?? 0) &+ 1
        saveGenerationByKey[key] = generation

        let userDefaults = defaults
        pendingSaveCommits[key] = {
            if let value, !value.isEmpty {
                userDefaults.set(value, forKey: key)
            } else {
                userDefaults.removeObject(forKey: key)
            }
        }

        pendingSaveTasks[key] = Task(priority: .utility) { [weak self] in
            if debounceMs > 0 {
                try? await Task.sleep(nanoseconds: debounceMs * 1_000_000)
            }
            guard !Task.isCancelled, let self, self.saveGenerationByKey[key] == generation else { return }
            if let value, !value.isEmpty {
                userDefaults.set(value, forKey: key)
            } else {
                userDefaults.removeObject(forKey: key)
            }
            self.noteSyncedKeyWritten(key)
            self.pendingSaveTasks.removeValue(forKey: key)
            self.pendingSaveCommits.removeValue(forKey: key)
        }
    }

    private func scheduleSaveJSON<T: Encodable & Sendable>(
        _ value: T,
        forKey key: String,
        debounceMs: UInt64 = 180
    ) {
        pendingSaveTasks[key]?.cancel()
        let generation = (saveGenerationByKey[key] ?? 0) &+ 1
        saveGenerationByKey[key] = generation

        let userDefaults = defaults
        pendingSaveCommits[key] = {
            if let encoded = try? JSONEncoder().encode(value) {
                Self.noteCloudMembershipDiffBeforeWrite(
                    defaults: userDefaults,
                    key: key,
                    newEncoded: encoded
                )
                userDefaults.set(encoded, forKey: key)
            }
        }

        pendingSaveTasks[key] = Task(priority: .utility) { [weak self] in
            if debounceMs > 0 {
                try? await Task.sleep(nanoseconds: debounceMs * 1_000_000)
            }
            guard !Task.isCancelled else { return }
            let encoded = await Task.detached(priority: .utility) {
                try? JSONEncoder().encode(value)
            }.value
            guard !Task.isCancelled,
                  let self,
                  self.saveGenerationByKey[key] == generation,
                  let encoded else { return }
            Self.noteCloudMembershipDiffBeforeWrite(
                defaults: userDefaults,
                key: key,
                newEncoded: encoded
            )
            userDefaults.set(encoded, forKey: key)
            self.noteSyncedKeyWritten(key)
            self.pendingSaveTasks.removeValue(forKey: key)
            self.pendingSaveCommits.removeValue(forKey: key)
        }
    }

    private func noteSyncedKeyWritten(_ key: String) {
        guard ProgressCloudSyncCatalog.syncableLocalKeys.contains(key) else { return }
        ProgressCloudSyncEngine.bumpLocalStamp(defaults: defaults, localKey: key)
    }

    private static func noteCloudMembershipDiffBeforeWrite(
        defaults: UserDefaults,
        key: String,
        newEncoded: Data
    ) {
        switch ProgressCloudSyncCatalog.mergeStyle(for: key) {
        case .identifierSet:
            ProgressCloudTombstoneStore.noteIdentifierSetWrite(
                defaults: defaults,
                localKey: key,
                newEncoded: newEncoded
            )
        case .dictionaryEntries:
            ProgressCloudTombstoneStore.noteDictionaryWrite(
                defaults: defaults,
                localKey: key,
                newEncoded: newEncoded
            )
        default:
            break
        }
    }

    private static func loadJSON<T: Decodable>(_ type: T.Type, from defaults: UserDefaults, forKey key: String) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
