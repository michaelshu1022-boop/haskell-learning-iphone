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
                    // Stage 1: Celebration Hero directly on palette.canvas (4-Tier Typographic Scale)
                    celebrationHeroSection(
                        completedCount: completedCount,
                        isFullComplete: isFullComplete,
                        streakDays: streakDays,
                        rhythmDays: rhythmDays
                    )

                    // Optional Chapter Completion Prompt (single-layer accent-rail callout)
                    if shouldPromptChapterCompletion {
                        chapterCompletionPromptCard
                    }

                    // Stage 2: ONE Unified Recap + Tomorrow Slice + Review Suggestion Card
                    unifiedRecapCard(
                        completedSet: completedSet,
                        tomorrowSlice: tomorrowSlice,
                        reviewSnapshot: reviewSnapshot
                    )

                    // Stage 3: Quiet On-Canvas Mastery Progress Disclosure (zero stacked outer card)
                    masteryProgressDisclosure
                }
                .dailyAdaptiveColumn(isRegular: isRegularWidth)
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
            }

            // Pinned Bottom Action Bar (strictly ONE clear primary Duolingo tactile CTA)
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

            Text("今日日课 · 第 \(plan.targetChapter.formattedNumber) 章 · \(completedCount)/3")
                .font(MicroLessonTypography.metaCode(scale: fontScale))
                .foregroundStyle(palette.mutedInk)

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

            // Quiet inline streak + 7-day rhythm (zero XP, zero bordered capsule wall)
            HStack(alignment: .center, spacing: 12) {
                HStack(spacing: 4) {
                    Image(systemName: streakDays > 0 ? "sparkles" : "calendar")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(DuolingoTactileIconKind.daily.foregroundAccent(isDark: palette.isDark))
                        .accessibilityHidden(true)
                    Text(streakDays > 0 ? "连学 \(streakDays) 天" : "开启第 1 天")
                        .font(MicroLessonTypography.meta(scale: fontScale).monospacedDigit())
                        .foregroundStyle(DuolingoTactileIconKind.daily.foregroundAccent(isDark: palette.isDark))
                        .lineLimit(1)
                }
                .accessibilityIdentifier("dailyResultStreakBadge")

                StudySevenDayRhythmStrip(days: rhythmDays, compact: false)
            }
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
    }

    private func unifiedRecapCard(
        completedSet: Set<String>,
        tomorrowSlice: DailyTomorrowSlice?,
        reviewSnapshot: DailyReviewSnapshot
    ) -> some View {
        let hasReviewItems = reviewSnapshot.totalCount > 0

        return VStack(alignment: .leading, spacing: MicroLessonRhythm.blockSpacing) {
            // Today's 3-step recap
            VStack(alignment: .leading, spacing: 8) {
                Text("今日回看")
                    .font(MicroLessonTypography.sectionLabel(scale: fontScale))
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

            // Tomorrow's next uncompleted reading slice preview
            if let tomorrow = tomorrowSlice {
                HairlineDivider(structural: true)

                VStack(alignment: .leading, spacing: 6) {
                    Text("明日切片 · 第 \(tomorrow.chapter.formattedNumber) 章 \(tomorrow.sectionIndex)/\(tomorrow.totalSections) 节 · 约 \(tomorrow.estimatedTotalMinutes) 分钟")
                        .font(MicroLessonTypography.metaCode(scale: fontScale))
                        .foregroundStyle(DuolingoTactileIconKind.reader.foregroundAccent(isDark: palette.isDark))

                    Text(tomorrow.section.heading)
                        .font(MicroLessonTypography.subheading(scale: fontScale))
                        .foregroundStyle(palette.ink)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("《\(tomorrow.chapter.title)》· 明天接着把函数式直觉养得更顺手。")
                        .font(MicroLessonTypography.meta(scale: fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("dailyResultTomorrowSliceCard")
            }

            // Due-review suggestion
            HairlineDivider(structural: true)

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(hasReviewItems ? "趁热打铁 · 待复习" : "顺手热身 · 概念复习")
                        .font(MicroLessonTypography.sectionLabel(scale: fontScale))
                        .foregroundStyle(palette.ink)

                    Spacer(minLength: 4)

                    if hasReviewItems {
                        Text("\(reviewSnapshot.totalCount) 项待刷")
                            .font(MicroLessonTypography.metaCode(scale: fontScale))
                            .foregroundStyle(palette.verified)
                    }
                }

                Text(
                    hasReviewItems
                        ? "眼下有 \(reviewSnapshot.flashcardCount) 张到期概念卡、\(reviewSnapshot.checkpointCount) 个待巩固检查点，点下方按钮 2 分钟顺手巩固。"
                        : "眼下没有到期卡，记忆库干干净净；想随便翻几张旧卡热身也随时欢迎。"
                )
                .font(MicroLessonTypography.compactBody(scale: fontScale))
                .lineSpacing(MicroLessonTypography.compactBodyLineSpacing(for: fontScale))
                .foregroundStyle(palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)

                if !hasReviewItems {
                    Button {
                        StudioHaptics.selection()
                        triggerReviewFlow()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "rectangle.stack")
                                .font(.caption.weight(.semibold))
                                .accessibilityHidden(true)
                            Text("随便翻几张旧卡热身")
                                .font(MicroLessonTypography.meta(scale: fontScale))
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
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("dailyResultReviewSuggestionCard")
        }
        .padding(MicroLessonRhythm.surfacePadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .microLessonTintedSurface(palette: palette, cornerRadius: StudioRadius.lg)
    }

    private var masteryProgressDisclosure: some View {
        VStack(alignment: .leading, spacing: MicroLessonRhythm.blockSpacing) {
            Button {
                StudioHaptics.selection()
                EditorialMotion.perform(EditorialMotion.disclosure, reduceMotion: reduceMotion) {
                    showMasteryMatrix.toggle()
                }
            } label: {
                HStack(spacing: 8) {
                    Text("20 章掌握脉络")
                        .font(MicroLessonTypography.sectionLabel(scale: fontScale))
                        .foregroundStyle(palette.ink)
                    Spacer(minLength: 8)
                    Text("已精读 \(store.completedChapterIds.count) / \(max(repository.chapters.count, 20)) 章")
                        .font(MicroLessonTypography.metaCode(scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                    EditorialDisclosureChevron(isExpanded: showMasteryMatrix, tint: palette.secondaryInk)
                }
                .frame(minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showMasteryMatrix {
                DailyChapterMasteryMatrixView(
                    chapters: repository.chapters,
                    activeChapterId: plan.targetChapter.id,
                    completedChapterIds: store.completedChapterIds,
                    bookmarkedChapterIds: store.bookmarkedChapterIds,
                    completedSectionKeys: store.completedSectionKeys,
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
                    size: 24
                )

                VStack(alignment: .leading, spacing: 2) {
                    Text(step.title)
                        .font(MicroLessonTypography.meta(scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                    Text(title)
                        .font(MicroLessonTypography.compactBody(scale: fontScale))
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
                        .font(MicroLessonTypography.meta(scale: fontScale))
                        .foregroundStyle(palette.accent)
                }
            }
            .frame(minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
