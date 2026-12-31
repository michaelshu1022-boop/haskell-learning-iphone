import Foundation
import SwiftUI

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

// MARK: - Daily Lesson Home View (Calm, Focused Mobile Learning Hub)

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

        return ScrollView {
            Group {
                if isCompactLandscape {
                    VStack(alignment: .leading, spacing: 10) {
                        DailyHomeStatusStripView(
                            plan: plan,
                            completedCount: completedCount,
                            isRegularWidth: false,
                            selectedChapterOverride: $selectedChapterOverride
                        )

                        HStack(alignment: .top, spacing: 12) {
                            DailyHomeHeroCardView(
                                plan: plan,
                                completedSet: completedSet,
                                completedCount: completedCount,
                                firstUnfinished: firstUnfinished,
                                isRegularWidth: false,
                                compactLandscape: true,
                                onLaunchSession: { step, chapterId in
                                    launchSession(at: step, chapterId: chapterId)
                                }
                            )
                            .frame(maxWidth: .infinity, alignment: .topLeading)

                            VStack(alignment: .leading, spacing: 10) {
                                DailyHomeReviewEntryCardView(
                                    plan: plan,
                                    isRegularWidth: false,
                                    compactLandscape: true,
                                    onOpenReview: {
                                        activeReviewCardId = nil
                                        activeReviewChapterId = plan.targetChapter.id
                                        showReviewSheet = true
                                    }
                                )

                                DailyHomePathSectionView(
                                    plan: plan,
                                    completedSet: completedSet,
                                    firstUnfinished: firstUnfinished,
                                    isRegularWidth: false,
                                    compactLandscape: true,
                                    onLaunchSession: { step, chapterId in
                                        launchSession(at: step, chapterId: chapterId)
                                    }
                                )

                                DailyHomeMasteryDisclosureView(
                                    plan: plan,
                                    isRegularWidth: false,
                                    compactLandscape: true,
                                    onSelectChapter: { chapterId in
                                        StudioHaptics.selection()
                                        selectedChapterOverride = chapterId
                                    }
                                )

                                DailyHomeQuickLinksCardView(
                                    plan: plan,
                                    isRegularWidth: false,
                                    onOpenChapterInReader: onOpenChapterInReader,
                                    onOpenStudioTab: onOpenStudioTab
                                )
                            }
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 4)
                    .padding(.bottom, CompactTabBarMetrics.totalBottomInset)
                } else {
                    VStack(alignment: .leading, spacing: MicroLessonRhythm.blockSpacing) {
                        DailyHomeStatusStripView(
                            plan: plan,
                            completedCount: completedCount,
                            isRegularWidth: isRegularWidth,
                            selectedChapterOverride: $selectedChapterOverride
                        )

                        DailyHomeHeroCardView(
                            plan: plan,
                            completedSet: completedSet,
                            completedCount: completedCount,
                            firstUnfinished: firstUnfinished,
                            isRegularWidth: isRegularWidth,
                            compactLandscape: false,
                            onLaunchSession: { step, chapterId in
                                launchSession(at: step, chapterId: chapterId)
                            }
                        )

                        DailyHomeReviewEntryCardView(
                            plan: plan,
                            isRegularWidth: isRegularWidth,
                            compactLandscape: false,
                            onOpenReview: {
                                activeReviewCardId = nil
                                activeReviewChapterId = plan.targetChapter.id
                                showReviewSheet = true
                            }
                        )

                        DailyHomePathSectionView(
                            plan: plan,
                            completedSet: completedSet,
                            firstUnfinished: firstUnfinished,
                            isRegularWidth: isRegularWidth,
                            compactLandscape: false,
                            onLaunchSession: { step, chapterId in
                                launchSession(at: step, chapterId: chapterId)
                            }
                        )

                        DailyHomeMasteryDisclosureView(
                            plan: plan,
                            isRegularWidth: isRegularWidth,
                            compactLandscape: false,
                            onSelectChapter: { chapterId in
                                StudioHaptics.selection()
                                selectedChapterOverride = chapterId
                            }
                        )

                        DailyHomeQuickLinksCardView(
                            plan: plan,
                            isRegularWidth: isRegularWidth,
                            onOpenChapterInReader: onOpenChapterInReader,
                            onOpenStudioTab: onOpenStudioTab
                        )
                    }
                    .dailyAdaptiveColumn(isRegular: isRegularWidth)
                    .padding(.horizontal, 16)
                    .padding(.top, 4)
                    .padding(.bottom, isRegularWidth ? 36 : CompactTabBarMetrics.totalBottomInset)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
