import Foundation
import SwiftUI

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

    private var shouldPromptChapterCompletion: Bool {
        let allIds = plan.targetChapter.sections.map(\.id)
        guard !allIds.isEmpty else { return false }
        return store.completedSectionCount(for: plan.targetChapter.id, sectionIds: allIds) >= allIds.count
            && !store.isChapterCompleted(plan.targetChapter.id)
    }

    private func triggerReviewFlow() {
        if let onOpenReview {
            onOpenReview()
        } else {
            showFallbackReviewSheet = true
        }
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
                        chapterCompletionPromptCard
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
                        DailyResultTomorrowSliceCard(tomorrow: tomorrow)
                    }

                    // Review Suggestion Card (paired cleanly with ONE primary bottom Duolingo CTA)
                    DailyResultReviewSuggestionCard(
                        dueCount: dueCount,
                        unmasteredCount: unmasteredCount,
                        totalCount: reviewSnapshot.totalCount,
                        onTriggerReview: triggerReviewFlow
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
                .dailyAdaptiveColumn(isRegular: isRegularWidth)
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
            }

            // Pinned Bottom Action Bar (strictly ONE clear primary Duolingo tactile CTA, 0 overlap)
            DailyResultBottomActionBar(
                totalReviewCount: reviewSnapshot.totalCount,
                isRegularWidth: isRegularWidth,
                onTriggerReview: triggerReviewFlow,
                onEnterChapterReader: onEnterChapterReader,
                onReturnHome: onReturnHome
            )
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

    private var chapterCompletionPromptCard: some View {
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
