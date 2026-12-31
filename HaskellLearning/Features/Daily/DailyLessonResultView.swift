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
    @State private var showMasteryMatrix: Bool = false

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
        let rhythmDays = store.recentSevenDayRhythm()

        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: MicroLessonRhythm.stageSpacing) {
                    // Stage 1: Celebration Hero directly on palette.canvas
                    celebrationHeroSection(
                        completedCount: completedCount,
                        isFullComplete: isFullComplete,
                        streakDays: streakDays,
                        rhythmDays: rhythmDays
                    )

                    // Optional Chapter Completion Prompt
                    if shouldPromptChapterCompletion {
                        chapterCompletionPromptCard
                    }

                    // Stage 2: ONE Crisp Visual Summary Card (3-step checks + tomorrow strip + due review)
                    DailyResultSummaryCard(
                        plan: plan,
                        completedSet: completedSet,
                        tomorrowSlice: tomorrowSlice,
                        reviewSnapshot: reviewSnapshot,
                        isRegularWidth: isRegularWidth,
                        onRevisitStep: onRevisitStep,
                        onTriggerReview: triggerReviewFlow
                    )

                    // Stage 3: 20-Chapter Mastery Disclosure with MiniChapterMasteryBar
                    masteryProgressDisclosure
                }
                .dailyAdaptiveColumn(isRegular: isRegularWidth)
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
            }

            // Pinned Bottom Action Bar (ONE primary Duolingo tactile CTA)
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
            if isRegularWidth {
                showMasteryMatrix = true
            }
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

    private func celebrationHeroSection(
        completedCount: Int,
        isFullComplete: Bool,
        streakDays: Int,
        rhythmDays: [StudyRhythmDay]
    ) -> some View {
        VStack(spacing: 10) {
            if isFullComplete {
                StudioChapterCompleteSealLottie(size: 72, isPlaying: !reduceMotion)
            } else {
                StudioVerificationLottieBadge(size: 56, isPlaying: !reduceMotion)
            }

            if isRegularWidth {
                Text("第 \(plan.targetChapter.formattedNumber) 章 · \(completedCount)/3")
                    .font(MicroLessonTypography.metaCode(scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
            }

            Text(CompanionVoice.dailyResultTitle(isFullComplete: isFullComplete, streakDays: streakDays))
                .font(MicroLessonTypography.heroTitle(scale: fontScale, serif: true))
                .lineSpacing(MicroLessonTypography.titleLineSpacing(for: fontScale))
                .foregroundStyle(palette.ink)
                .multilineTextAlignment(.center)

            Text(
                CompanionVoice.dailyResultSubtitle(
                    isFullComplete: isFullComplete,
                    chapterNumber: plan.targetChapter.formattedNumber
                )
            )
            .font(MicroLessonTypography.compactBody(scale: fontScale))
            .lineSpacing(MicroLessonTypography.compactBodyLineSpacing(for: fontScale))
            .foregroundStyle(palette.secondaryInk)
            .multilineTextAlignment(.center)

            // Quiet inline streak + 7-day rhythm strip
            HStack(alignment: .center, spacing: 12) {
                HStack(spacing: 4) {
                    Image(systemName: streakDays > 0 ? "sparkles" : "calendar")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(DuolingoTactileIconKind.daily.foregroundAccent(isDark: palette.isDark))
                        .accessibilityHidden(true)
                    Text(streakDays > 0 ? "连学 \(streakDays) 天" : "第 1 天")
                        .font(MicroLessonTypography.meta(scale: fontScale).monospacedDigit())
                        .foregroundStyle(DuolingoTactileIconKind.daily.foregroundAccent(isDark: palette.isDark))
                        .lineLimit(1)
                }
                .accessibilityLabel(streakDays > 0 ? "连续学习 \(streakDays) 天" : "开启第 1 天学习")
                .accessibilityIdentifier("dailyResultStreakBadge")

                StudySevenDayRhythmStrip(days: rhythmDays, compact: !isRegularWidth)
            }
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("今日第 \(plan.targetChapter.formattedNumber) 章日课，已完成 \(completedCount) / 3 步")
    }

    private var masteryProgressDisclosure: some View {
        VStack(alignment: .leading, spacing: MicroLessonRhythm.blockSpacing) {
            Button {
                StudioHaptics.selection()
                EditorialMotion.perform(EditorialMotion.disclosure, reduceMotion: reduceMotion) {
                    showMasteryMatrix.toggle()
                }
            } label: {
                HStack(spacing: 10) {
                    Text("20 章进度")
                        .font(MicroLessonTypography.sectionLabel(scale: fontScale))
                        .foregroundStyle(palette.ink)
                        .lineLimit(1)

                    MiniChapterMasteryBar(currentChapterId: plan.targetChapter.id, barHeight: 6)
                        .frame(maxWidth: .infinity)

                    EditorialDisclosureChevron(isExpanded: showMasteryMatrix, tint: palette.secondaryInk)
                }
                .frame(minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("20 章进度，已精读 \(store.completedChapterIds.count) / \(max(repository.chapters.count, 20)) 章，\(showMasteryMatrix ? "已展开" : "已收起")")

            if showMasteryMatrix {
                DailyChapterMasteryMatrixView(
                    currentChapterId: plan.targetChapter.id,
                    compact: !isRegularWidth,
                    showHeader: false,
                    onSelectChapter: nil
                )
            }
        }
    }

    private var chapterCompletionPromptCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(palette.jade)
                    .accessibilityHidden(true)
                Text("第 \(plan.targetChapter.formattedNumber) 章小节全勾完啦！给本章盖个通关章吧")
                    .font(MicroLessonTypography.sectionLabel(scale: fontScale))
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
                        .accessibilityHidden(true)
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
        .padding(.leading, 20)
        .padding(.trailing, 14)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .microLessonAccentRailCallout(
            palette: palette,
            accent: palette.jade,
            background: palette.jadeTint
        )
    }
}
