import Foundation
import SwiftUI

// MARK: - Guided Daily Micro-Session View

public struct DailyLessonSessionView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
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

    private func reviewBinding(forRegular: Bool) -> Binding<Bool> {
        Binding(
            get: { showReviewInSession && (isRegularWidth == forRegular) },
            set: { if !$0 { showReviewInSession = false } }
        )
    }

    private var readSectionCount: Int {
        store.completedSectionCount(for: plan.targetChapter.id, sectionIds: plan.targetChapter.sections.map(\.id))
    }

    private var areAllChapterSectionsCompleted: Bool {
        !plan.targetChapter.sections.isEmpty && readSectionCount >= plan.targetChapter.sections.count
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
                        onComplete: {
                            handleReadingStepCompleted()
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
                            } else if mode == .reader {
                                store.activeChapterId = plan.targetChapter.id
                            }
                            onOpenStudioTab(mode)
                        },
                        onSolved: { kind, exerciseId in
                            store.course.recordPractice(
                                kind,
                                id: exerciseId,
                                chapterId: plan.targetChapter.id,
                                dateKey: plan.dateKey
                            )
                        },
                        onComplete: {
                            let isFirstTime = !store.isDailyTaskCompleted(plan.practiceTask.taskId)
                            store.markDailyTaskCompleted(plan.practiceTask.taskId)
                            advanceStep(to: .reference)
                            if isFirstTime {
                                triggerCelebration(
                                    kind: .verification,
                                    title: "第 2 步完成",
                                    subtitle: "最后一步是速查卡，可以跳过"
                                )
                            }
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
        .fullScreenCover(isPresented: reviewBinding(forRegular: false)) {
            sessionReviewPresentationContent
        }
        .sheet(isPresented: reviewBinding(forRegular: true)) {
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

    private func handleReadingStepCompleted() {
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
            celebrateChapterCompletion()
        } else {
            if areAllChapterSectionsCompleted && !store.isChapterCompleted(plan.targetChapter.id) {
                showChapterCompletionPrompt = true
            }
            triggerCelebration(
                kind: .verification,
                title: "第 1 步完成",
                subtitle: "第 \(plan.targetChapter.formattedNumber) 章已读 \(readSectionCount)/\(plan.targetChapter.sections.count) 节"
            )
        }
        advanceStep(to: .practice)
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
        .preferredColorScheme(store.resolvedColorScheme)
        .cappingNativeTextStyles()
        .tint(palette.accent)
    }

    private var chapterCompletionPromptBanner: some View {
        HStack(spacing: MicroLessonRhythm.compactSpacing) {
            Image(systemName: "checkmark.seal.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(palette.jade)
                .accessibilityHidden(true)

            Text("第 \(plan.targetChapter.formattedNumber) 章小节全勾完啦！要不要盖个通关章？")
                .font(MicroLessonTypography.meta(scale: fontScale))
                .foregroundStyle(palette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                markTargetChapterCompleted()
            } label: {
                Text("盖章精读")
                    .font(MicroLessonTypography.meta(scale: fontScale))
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
        .padding(.horizontal, MicroLessonRhythm.surfacePadding)
        .padding(.vertical, 10)
        .background(palette.jadeTint)
    }

    private func markTargetChapterCompleted() {
        if !store.isChapterCompleted(plan.targetChapter.id) {
            store.toggleChapterCompleted(plan.targetChapter.id, chapterTitle: plan.targetChapter.title)
        }
        store.recordStudyActivity()
        showChapterCompletionPrompt = false
        StudioHaptics.success()
        celebrateChapterCompletion()
    }

    private func celebrateChapterCompletion() {
        triggerCelebration(
            kind: .chapterComplete,
            title: "第 \(plan.targetChapter.formattedNumber) 章通关！",
            subtitle: plan.targetChapter.title
        )
    }

    private var sessionTopBar: some View {
        let completedCount = store.todayCompletedCount(among: plan.allTaskIds)
        let activeIndex = min(currentStep.rawValue, 2)
        let completedIndices: Set<Int> = currentStep == .result
            ? [0, 1, 2]
            : Set(plan.allTaskIds.prefix(3).enumerated().compactMap { idx, id in
                idx != activeIndex && store.isDailyTaskCompleted(id) ? idx : nil
            })
        let trackAccessibility = currentStep == .result
            ? "步骤 3 / 3，今日日课已完成"
            : "步骤 \(currentStep.stepNumber) / 3，已完成 \(completedCount) 步"

        return HStack(spacing: MicroLessonRhythm.blockSpacing) {
            Button {
                StudioHaptics.selection()
                onClose()
            } label: {
                Image(systemName: "xmark")
                    .font(.body.weight(.medium))
                    .foregroundStyle(palette.secondaryInk)
                    .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.92, pressedOpacity: 0.72))
            .accessibilityLabel("退出今日日课")
            .accessibilityIdentifier("dailySessionCloseButton")

            SegmentedStepTrack(
                totalSteps: 3,
                currentIndex: activeIndex,
                completedIndices: completedIndices,
                barHeight: 6.5,
                spacing: 6,
                accessibilityText: trackAccessibility
            )
            .frame(maxWidth: .infinity)
            .padding(.trailing, isRegularWidth ? 0 : 8)

            if isRegularWidth {
                Text(currentStep == .result ? "已完成" : "步骤 \(currentStep.stepNumber) / 3")
                    .font(MicroLessonTypography.metaCode(scale: fontScale))
                    .foregroundStyle((completedCount >= 3 || currentStep == .result) ? palette.jade : palette.mutedInk)
                    .fixedSize(horizontal: true, vertical: false)
                    .accessibilityHidden(true)
            }
        }
        .dailyAdaptiveColumn(isRegular: isRegularWidth)
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .background(palette.canvas)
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
