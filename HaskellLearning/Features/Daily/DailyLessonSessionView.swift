import Foundation
import SwiftUI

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
