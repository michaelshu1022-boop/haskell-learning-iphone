import Foundation
import SwiftUI

// MARK: - Daily Review View (Coordinator Shell: Spaced Flashcards + Checkpoints)

public struct DailyReviewView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss

    public let preferredChapterId: Int?
    public let preferredCardId: String?
    public let onOpenChapterInReader: ((Int) -> Void)?
    public let onDismiss: (() -> Void)?

    // Active mode & hydration state
    @State private var activeTab: DailyReviewTab = .flashcards
    @State private var didInitializeQueues: Bool = false

    // Flashcard session state
    @State private var flashcardQueue: [ReviewFlashcardEntry] = []
    @State private var flashcardIndex: Int = 0
    @State private var flashcardSegmentOutcomes: [UUID: SegmentedStepTrack.SegmentState] = [:]
    @State private var isCardFlipped: Bool = false
    @State private var showPromptReferenceOnBack: Bool = false
    @State private var reviewedCardIds: Set<String> = []
    @State private var rememberedCardIds: Set<String> = []
    @State private var requeuedCardIds: Set<String> = []
    @State private var needsReinforceCardIds: Set<String> = []
    @State private var isFlashcardSessionFinished: Bool = false

    // Checkpoint retry session state
    @State private var checkpointQueue: [DailyReviewCheckpointEntry] = []
    @State private var checkpointIndex: Int = 0
    @State private var selectedOptionIndex: Int? = nil
    @State private var wrongAttemptedIndices: Set<Int> = []
    @State private var isCurrentCheckpointSolved: Bool = false
    @State private var solvedCheckpointIdsInSession: Set<String> = []
    @State private var checkpointWrongShakeCount: CGFloat = 0
    @State private var showCheckpointDockExplanation: Bool = false
    @State private var isCheckpointSessionFinished: Bool = false

    // Celebration & Live Activity lifecycle state
    @State private var celebrationPresented: Bool = false
    @State private var celebrationKind: StudioCelebrationKind = .verification
    @State private var celebrationTitle: String = ""
    @State private var celebrationSubtitle: String? = nil
    @State private var didFinishReviewLiveActivity: Bool = false
    @State private var didFinalizeLiveActivityOnClose: Bool = false

    public init(
        preferredChapterId: Int? = nil,
        preferredCardId: String? = nil,
        onOpenChapterInReader: ((Int) -> Void)? = nil,
        onDismiss: (() -> Void)? = nil
    ) {
        self.preferredChapterId = preferredChapterId
        self.preferredCardId = preferredCardId
        self.onOpenChapterInReader = onOpenChapterInReader
        self.onDismiss = onDismiss
    }

    private var normalizedPreferredCardId: String? {
        guard let raw = preferredCardId?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        return raw
    }

    private var currentFlashcardEntry: ReviewFlashcardEntry? {
        guard !isFlashcardSessionFinished, flashcardQueue.indices.contains(flashcardIndex) else { return nil }
        return flashcardQueue[flashcardIndex]
    }

    private var currentCheckpointEntry: DailyReviewCheckpointEntry? {
        guard !isCheckpointSessionFinished, checkpointQueue.indices.contains(checkpointIndex) else { return nil }
        return checkpointQueue[checkpointIndex]
    }

    private var shouldShowModeStrip: Bool {
        !flashcardQueue.isEmpty && !checkpointQueue.isEmpty
    }

    private var headerProgressText: String {
        switch activeTab {
        case .flashcards:
            guard !flashcardQueue.isEmpty else { return "0 / 0" }
            let current = isFlashcardSessionFinished ? flashcardQueue.count : min(flashcardIndex + 1, flashcardQueue.count)
            return "\(current) / \(flashcardQueue.count)"
        case .checkpoints:
            guard !checkpointQueue.isEmpty else { return "0 / 0" }
            let current = isCheckpointSessionFinished ? checkpointQueue.count : min(checkpointIndex + 1, checkpointQueue.count)
            return "\(current) / \(checkpointQueue.count)"
        }
    }

    private var isActiveTabCompleted: Bool {
        switch activeTab {
        case .flashcards: return isFlashcardSessionFinished || flashcardQueue.isEmpty
        case .checkpoints: return isCheckpointSessionFinished || checkpointQueue.isEmpty
        }
    }

    private var activeQueueSegmentStates: [SegmentedStepTrack.SegmentState] {
        switch activeTab {
        case .flashcards:
            return flashcardQueue.enumerated().map { idx, entry in
                if isFlashcardSessionFinished { return flashcardSegmentOutcomes[entry.instanceId] ?? .completed }
                if idx == flashcardIndex { return .current }
                if idx < flashcardIndex { return flashcardSegmentOutcomes[entry.instanceId] ?? .completed }
                return entry.isRequeuedPass ? .attention : .pending
            }
        case .checkpoints:
            return checkpointQueue.enumerated().map { idx, _ in
                if isCheckpointSessionFinished || idx < checkpointIndex { return .completed }
                if idx == checkpointIndex {
                    if isCurrentCheckpointSolved { return .completed }
                    return selectedOptionIndex != nil ? .attention : .current
                }
                return .pending
            }
        }
    }

    private var activeQueueAccessibilityLabel: String {
        switch activeTab {
        case .flashcards:
            let suffix = needsReinforceCardIds.isEmpty ? "" : "，待再巩固 \(needsReinforceCardIds.count) 张"
            return "闪卡复习进度 \(headerProgressText)，本轮已掌握 \(rememberedCardIds.count) 张\(suffix)"
        case .checkpoints:
            let mistakes = store.unmasteredCheckpointIds.count
            let suffix = mistakes > 0 ? "，错题队列剩余 \(mistakes) 题" : ""
            return "检查点复习进度 \(headerProgressText)，本轮已攻克 \(solvedCheckpointIdsInSession.count) 题\(suffix)"
        }
    }

    /// The root HUD is covered while review is presented modally, so review draws the toast itself.
    private var reviewToast: some View {
        ZStack {
            if let toast = store.activeHudToast {
                StudioHudToastView(toast: toast)
                    .id(toast.id)
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
            }
        }
        .allowsHitTesting(false)
        .animation(EditorialMotion.resolve(EditorialMotion.hudPop, reduceMotion: reduceMotion), value: store.activeHudToast)
    }

    public var body: some View {
        VStack(spacing: 0) {
            DailyReviewHeaderView(
                activeTab: activeTab,
                shouldShowModeStrip: shouldShowModeStrip,
                headerProgressText: headerProgressText,
                isActiveTabCompleted: isActiveTabCompleted,
                queueStates: activeQueueSegmentStates,
                trackAccessibilityLabel: activeQueueAccessibilityLabel,
                tabBadgeProvider: tabBadgeText(for:),
                onSelectTab: selectTab(_:),
                onClose: handleDismiss
            )

            Group {
                if !repository.isCoreLoaded && !didInitializeQueues {
                    EditorialLottieLoadingView(
                        title: "围巾袋熊正在给你洗牌…",
                        subtitle: "把快忘掉的闪卡和错题排到最前面",
                        glyphSize: 78
                    )
                } else {
                    switch activeTab {
                    case .flashcards: flashcardsStageBody
                    case .checkpoints: checkpointsStageBody
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .top) { reviewToast }
        }
        .background(palette.canvas.ignoresSafeArea())
        .studioCelebrationOverlay(
            isPresented: $celebrationPresented,
            kind: celebrationKind,
            title: celebrationTitle,
            subtitle: celebrationSubtitle
        )
        .task {
            if !repository.isCoreLoaded { await repository.loadCoreDatasetsIfNeeded() }
            initializeQueuesIfNeeded(force: false)
        }
        .onAppear {
            if repository.isCoreLoaded { initializeQueuesIfNeeded(force: false) }
        }
        .onChange(of: repository.isCoreLoaded) { _, loaded in
            if loaded { initializeQueuesIfNeeded(force: false) }
        }
        .onChange(of: preferredCardId) { _, _ in
            if repository.isCoreLoaded { initializeQueuesIfNeeded(force: true) }
        }
        .onChange(of: activeTab) { _, _ in
            if didInitializeQueues && remainingReviewCount > 0 { syncReviewLiveActivity() }
        }
        .onChange(of: store.liveActivitiesEnabled) { _, enabled in
            if enabled && didInitializeQueues && remainingReviewCount > 0 { syncReviewLiveActivity() }
        }
        .onDisappear {
            // Keep active Review Live Activity alive when user locks screen or moves app to background!
            // Only finalize here if the session already reached 0 remaining items.
            if didInitializeQueues, totalReviewCount > 0, remainingReviewCount == 0, !didFinishReviewLiveActivity {
                finishReviewLiveActivity()
            }
        }
    }

    // MARK: - Stage Routing

    @ViewBuilder
    private var flashcardsStageBody: some View {
        if let entry = currentFlashcardEntry {
            let isFromWidget = normalizedPreferredCardId.map {
                entry.card.id.caseInsensitiveCompare($0) == .orderedSame
            } ?? false

            DailyReviewFlashcardStageView(
                entry: entry,
                isFlipped: isCardFlipped,
                showPromptReferenceOnBack: showPromptReferenceOnBack,
                isFromWidget: isFromWidget,
                existingRecord: store.flashcardReviewRecords[entry.card.id],
                nextIntervalDays: previewNextIntervalDays(for: entry.card.id),
                onToggleFlip: toggleCurrentFlashcardFlip,
                onTogglePromptReference: togglePromptReferenceOnBack,
                onRate: { handleFlashcardReview(entry: entry, remembered: $0) },
                onOpenChapterInReader: onOpenChapterInReader
            )
        } else {
            completionView(for: .flashcards)
        }
    }

    @ViewBuilder
    private var checkpointsStageBody: some View {
        if let entry = currentCheckpointEntry {
            DailyReviewCheckpointStageView(
                entry: entry,
                isLastInQueue: checkpointIndex + 1 >= checkpointQueue.count,
                selectedOptionIndex: selectedOptionIndex,
                wrongAttemptedIndices: wrongAttemptedIndices,
                isSolved: isCurrentCheckpointSolved,
                wrongShakeCount: checkpointWrongShakeCount,
                showDockExplanation: showCheckpointDockExplanation,
                onSelectOption: { handleCheckpointSelection($0, for: entry) },
                onToggleExplanation: toggleCheckpointExplanation,
                onAdvance: advanceToNextCheckpoint,
                onOpenChapterInReader: onOpenChapterInReader
            )
        } else {
            completionView(for: .checkpoints)
        }
    }

    private func completionView(for completedTab: DailyReviewTab) -> some View {
        let hasOtherUnfinishedTab = completedTab == .flashcards
            ? (!checkpointQueue.isEmpty && !isCheckpointSessionFinished)
            : (!flashcardQueue.isEmpty && !isFlashcardSessionFinished)
        let otherRemaining = completedTab == .flashcards
            ? max(checkpointQueue.count - checkpointIndex, 0)
            : max(flashcardQueue.count - flashcardIndex, 0)
        let remainingSnapshot = store.dailyReviewSnapshot(
            chapters: repository.chapters,
            flashcards: repository.flashcards,
            preferredChapterId: preferredChapterId
        )

        return DailyReviewCompletionView(
            completedTab: completedTab,
            streakDays: store.currentStudyStreakDays,
            rememberedCount: rememberedCardIds.count,
            solvedCheckpointCount: solvedCheckpointIdsInSession.count,
            needsReinforceCount: needsReinforceCardIds.count,
            hasOtherUnfinishedTab: hasOtherUnfinishedTab,
            otherTabRemainingCount: otherRemaining,
            remainingDueCards: remainingSnapshot.totalDueFlashcardsInScope,
            hasFlashcardsAvailable: !store.voluntaryRefresherFlashcards(
                from: repository.flashcards,
                preferredChapterId: preferredChapterId,
                limit: 1
            ).isEmpty,
            onSwitchToOtherTab: { selectTab(completedTab == .flashcards ? .checkpoints : .flashcards) },
            onReloadFlashcards: { reloadFlashcardDeck(voluntaryBonus: $0) },
            onFinish: handleDismiss
        )
    }

    private func tabBadgeText(for tab: DailyReviewTab) -> String? {
        switch tab {
        case .flashcards:
            let remaining = isFlashcardSessionFinished ? 0 : max(flashcardQueue.count - flashcardIndex, 0)
            return remaining > 0 ? "\(remaining)" : "完成"
        case .checkpoints:
            let remaining = isCheckpointSessionFinished ? 0 : max(checkpointQueue.count - checkpointIndex, 0)
            return remaining > 0 ? "\(remaining)" : "完成"
        }
    }

    private func selectTab(_ nextTab: DailyReviewTab) {
        guard activeTab != nextTab else { return }
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) { activeTab = nextTab }
    }

    private func toggleCurrentFlashcardFlip() {
        StudioHaptics.tap()
        EditorialMotion.perform(EditorialMotion.cardFlip, reduceMotion: reduceMotion) {
            isCardFlipped.toggle()
            if !isCardFlipped { showPromptReferenceOnBack = false }
        }
    }

    private func togglePromptReferenceOnBack() {
        EditorialMotion.perform(EditorialMotion.disclosure, reduceMotion: reduceMotion) {
            showPromptReferenceOnBack.toggle()
        }
    }

    private func toggleCheckpointExplanation() {
        EditorialMotion.perform(EditorialMotion.disclosure, reduceMotion: reduceMotion) {
            showCheckpointDockExplanation.toggle()
        }
    }

    // MARK: - Queue Construction & Review Actions

    private func initializeQueuesIfNeeded(force: Bool) {
        guard force || !didInitializeQueues, repository.isCoreLoaded else { return }

        let snapshot = store.dailyReviewSnapshot(
            chapters: repository.chapters,
            flashcards: repository.flashcards,
            preferredChapterId: preferredChapterId,
            preferredCardId: normalizedPreferredCardId,
            flashcardLimit: 8,
            checkpointLimit: 8
        )
        flashcardQueue = snapshot.dueFlashcards.map { ReviewFlashcardEntry(card: $0, isRequeuedPass: false) }
        flashcardIndex = 0
        flashcardSegmentOutcomes.removeAll()
        isCardFlipped = false
        showPromptReferenceOnBack = false
        isFlashcardSessionFinished = snapshot.dueFlashcards.isEmpty

        checkpointQueue = snapshot.dueCheckpoints
        checkpointIndex = 0
        resetCurrentCheckpointInteractionState()
        isCheckpointSessionFinished = snapshot.dueCheckpoints.isEmpty

        if normalizedPreferredCardId != nil || !snapshot.dueFlashcards.isEmpty {
            activeTab = .flashcards
        } else if !snapshot.dueCheckpoints.isEmpty {
            activeTab = .checkpoints
        } else {
            activeTab = .flashcards
        }

        didInitializeQueues = true
        didFinishReviewLiveActivity = false
        didFinalizeLiveActivityOnClose = false
        syncReviewLiveActivity()
    }

    private func reloadFlashcardDeck(voluntaryBonus: Bool = false) {
        let nextCards: [FlashcardItem] = voluntaryBonus
            ? store.voluntaryRefresherFlashcards(from: repository.flashcards, preferredChapterId: preferredChapterId, limit: 8)
            : store.dailyReviewSnapshot(
                chapters: repository.chapters,
                flashcards: repository.flashcards,
                preferredChapterId: preferredChapterId,
                preferredCardId: nil,
                flashcardLimit: 8,
                checkpointLimit: 8
            ).dueFlashcards

        flashcardQueue = nextCards.map { ReviewFlashcardEntry(card: $0, isRequeuedPass: false) }
        flashcardIndex = 0
        flashcardSegmentOutcomes.removeAll()
        isCardFlipped = false
        showPromptReferenceOnBack = false
        requeuedCardIds.removeAll()
        isFlashcardSessionFinished = nextCards.isEmpty
        didFinishReviewLiveActivity = false
        didFinalizeLiveActivityOnClose = false
        syncReviewLiveActivity()
    }

    private func previewNextIntervalDays(for cardId: String) -> Int {
        guard let existing = store.flashcardReviewRecords[cardId], existing.lastRemembered else { return 1 }
        switch existing.intervalDays {
        case ..<1: return 1
        case 1..<3: return 3
        case 3..<7: return 7
        default: return 14
        }
    }

    private func handleFlashcardReview(entry: ReviewFlashcardEntry, remembered: Bool) {
        let card = entry.card
        let expectedNextInterval = previewNextIntervalDays(for: card.id)

        store.recordFlashcardReview(cardId: card.id, remembered: remembered)
        reviewedCardIds.insert(card.id)
        flashcardSegmentOutcomes[entry.instanceId] = remembered ? .completed : .attention

        if remembered {
            StudioHaptics.success()
            rememberedCardIds.insert(card.id)
            needsReinforceCardIds.remove(card.id)
            if flashcardIndex + 1 < flashcardQueue.count {
                store.showHud(
                    icon: "checkmark.circle.fill",
                    message: CompanionVoice.reviewRememberedToast(nextIntervalDays: expectedNextInterval, key: card.id),
                    badge: "+\(expectedNextInterval)天",
                    tone: .jade
                )
            }
        } else {
            StudioHaptics.selection()
            needsReinforceCardIds.insert(card.id)
            let hasMoreCardsAhead = flashcardIndex + 1 < flashcardQueue.count
            if hasMoreCardsAhead && requeuedCardIds.insert(card.id).inserted {
                flashcardQueue.append(ReviewFlashcardEntry(card: card, isRequeuedPass: true))
                store.showHud(
                    icon: "arrow.triangle.2.circlepath",
                    message: CompanionVoice.reviewReinforceToast(key: card.id),
                    badge: "稍后再练",
                    tone: .accent
                )
            }
        }

        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
            isCardFlipped = false
            showPromptReferenceOnBack = false
            if flashcardIndex + 1 < flashcardQueue.count {
                flashcardIndex += 1
            } else {
                isFlashcardSessionFinished = true
            }
        }

        if isFlashcardSessionFinished {
            triggerCelebration(
                kind: .verification,
                title: CompanionVoice.reviewAllClearTitle(rememberedCount: rememberedCardIds.count),
                subtitle: CompanionVoice.reviewAllClearSubtitle(rememberedCount: rememberedCardIds.count)
            )
        }
        syncReviewLiveActivity()
    }

    private func handleCheckpointSelection(_ optionIndex: Int, for entry: DailyReviewCheckpointEntry) {
        guard !isCurrentCheckpointSolved else { return }
        let quiz = entry.quiz
        let isCorrect = optionIndex == quiz.correctIndex

        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
            selectedOptionIndex = optionIndex
            showCheckpointDockExplanation = false
        }

        if isCorrect {
            store.recordQuizAnswer(optionIndex, for: quiz.id, isCorrect: true)
            store.markCheckpointSolved(quiz.id)
            solvedCheckpointIdsInSession.insert(quiz.id)

            StudioHaptics.success()
            EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                isCurrentCheckpointSolved = true
            }

            syncReviewLiveActivity()
        } else {
            store.recordQuizAnswer(optionIndex, for: quiz.id, isCorrect: false)
            wrongAttemptedIndices.insert(optionIndex)
            StudioHaptics.softError()
            if !reduceMotion {
                withAnimation(EditorialMotion.gentleShake) { checkpointWrongShakeCount += 1 }
            }
        }
    }

    private func advanceToNextCheckpoint() {
        guard isCurrentCheckpointSolved else { return }
        StudioHaptics.impact()
        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
            if checkpointIndex + 1 < checkpointQueue.count {
                checkpointIndex += 1
                resetCurrentCheckpointInteractionState()
            } else {
                isCheckpointSessionFinished = true
            }
        }
        syncReviewLiveActivity()
    }

    // MARK: - Review Live Activity Lifecycle (Strict Mutual Exclusion)

    private var totalReviewCount: Int { flashcardQueue.count + checkpointQueue.count }

    private var remainingFlashcardCount: Int {
        isFlashcardSessionFinished ? 0 : max(flashcardQueue.count - flashcardIndex, 0)
    }

    private var remainingCheckpointCount: Int {
        guard !isCheckpointSessionFinished else { return 0 }
        return max(checkpointQueue.count - checkpointIndex - (isCurrentCheckpointSolved ? 1 : 0), 0)
    }

    private var remainingReviewCount: Int { remainingFlashcardCount + remainingCheckpointCount }
    private var reviewedItemsCount: Int { max(totalReviewCount - remainingReviewCount, 0) }

    private func reviewLiveActivityContext() -> (chapterId: Int, chapterTitle: String, cardTitle: String) {
        if activeTab == .flashcards, let entry = currentFlashcardEntry { return flashcardLiveActivityContext(for: entry) }
        if activeTab == .checkpoints, let entry = currentCheckpointEntry { return checkpointLiveActivityContext(for: entry) }
        if let entry = currentFlashcardEntry { return flashcardLiveActivityContext(for: entry) }
        if let entry = currentCheckpointEntry { return checkpointLiveActivityContext(for: entry) }

        let fallbackChapterId = preferredChapterId
            ?? flashcardQueue.last?.card.chapterId
            ?? checkpointQueue.last?.chapterId
            ?? store.course.chapterId
        return (fallbackChapterId, repository.chapter(id: fallbackChapterId)?.title ?? "概念复习", "本轮复习清仓啦！")
    }

    private func flashcardLiveActivityContext(
        for entry: ReviewFlashcardEntry
    ) -> (chapterId: Int, chapterTitle: String, cardTitle: String) {
        let chapterId = entry.card.chapterId
        let chapterTitle = repository.chapter(id: chapterId)?.title ?? "第 \(String(format: "%02d", chapterId)) 章"
        return (chapterId, chapterTitle, conciseSingleLineTitle(from: entry.card.frontTitle, fallback: chapterTitle))
    }

    private func checkpointLiveActivityContext(
        for entry: DailyReviewCheckpointEntry
    ) -> (chapterId: Int, chapterTitle: String, cardTitle: String) {
        let target = (isCurrentCheckpointSolved && checkpointIndex + 1 < checkpointQueue.count)
            ? checkpointQueue[checkpointIndex + 1]
            : entry
        let title = conciseSingleLineTitle(from: target.quiz.question, fallback: "第 \(target.chapterNumber) 章检查点")
        return (target.chapterId, target.chapterTitle, title)
    }

    private func conciseSingleLineTitle(from raw: String, fallback: String) -> String {
        let stripped = raw
            .replacingOccurrences(of: "```haskell", with: " ")
            .replacingOccurrences(of: "```", with: " ")
            .replacingOccurrences(of: "`", with: "")
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !stripped.isEmpty else { return fallback }
        return stripped.count > 36 ? String(stripped.prefix(35)) + "…" : stripped
    }

    private func syncReviewLiveActivity() {
        let total = totalReviewCount
        guard didInitializeQueues, total > 0 else { return }

        let remaining = remainingReviewCount
        let reviewed = reviewedItemsCount
        let context = reviewLiveActivityContext()

        if remaining == 0 {
            finishReviewLiveActivity(
                chapterId: context.chapterId,
                chapterTitle: context.chapterTitle,
                reviewedCount: reviewed,
                totalCount: total
            )
            return
        }

        didFinishReviewLiveActivity = false
        StudySessionActivityController.shared.startOrUpdateReviewSession(
            chapterId: context.chapterId,
            chapterTitle: context.chapterTitle,
            remainingCount: remaining,
            reviewedCount: reviewed,
            totalCount: total,
            currentCardTitle: context.cardTitle,
            streakDays: store.currentStudyStreakDays,
            enabled: store.liveActivitiesEnabled
        )
    }

    private func finishReviewLiveActivity(
        chapterId: Int? = nil,
        chapterTitle: String? = nil,
        reviewedCount: Int? = nil,
        totalCount: Int? = nil
    ) {
        guard !didFinishReviewLiveActivity else { return }
        didFinishReviewLiveActivity = true
        let context = reviewLiveActivityContext()
        StudySessionActivityController.shared.finishReviewSession(
            chapterId: chapterId ?? context.chapterId,
            chapterTitle: chapterTitle ?? context.chapterTitle,
            reviewedCount: reviewedCount ?? reviewedItemsCount,
            totalCount: max(totalCount ?? totalReviewCount, 1),
            streakDays: store.currentStudyStreakDays,
            enabled: store.liveActivitiesEnabled
        )
    }

    private func finalizeLiveActivityOnClose() {
        guard !didFinalizeLiveActivityOnClose, didInitializeQueues, totalReviewCount > 0 else { return }
        didFinalizeLiveActivityOnClose = true

        if remainingReviewCount == 0 {
            if !didFinishReviewLiveActivity { finishReviewLiveActivity() }
        } else {
            StudySessionActivityController.shared.endAllActivities(immediate: true)
        }
    }

    private func resetCurrentCheckpointInteractionState() {
        selectedOptionIndex = nil
        wrongAttemptedIndices = []
        isCurrentCheckpointSolved = false
        checkpointWrongShakeCount = 0
        showCheckpointDockExplanation = false
    }

    private func triggerCelebration(kind: StudioCelebrationKind, title: String, subtitle: String?) {
        celebrationKind = kind
        celebrationTitle = title
        celebrationSubtitle = subtitle
        if celebrationPresented {
            celebrationPresented = false
            Task { @MainActor in celebrationPresented = true }
        } else {
            celebrationPresented = true
        }
    }

    private func handleDismiss() {
        finalizeLiveActivityOnClose()
        if let onDismiss { onDismiss() } else { dismiss() }
    }
}
