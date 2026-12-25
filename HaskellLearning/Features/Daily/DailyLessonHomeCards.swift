import Foundation
import SwiftUI

// MARK: - Daily Lesson Home Header, Progress & Review Entry Cards

struct DailyHomeHeaderView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight

    let plan: DailyLessonPlan
    let compactLandscape: Bool
    @Binding var selectedChapterOverride: Int?

    init(
        plan: DailyLessonPlan,
        compactLandscape: Bool,
        selectedChapterOverride: Binding<Int?>
    ) {
        self.plan = plan
        self.compactLandscape = compactLandscape
        self._selectedChapterOverride = selectedChapterOverride
    }

    var body: some View {
        HStack(alignment: .center, spacing: compactLandscape ? 10 : 12) {
            DuolingoTactileIconView(
                kind: .daily,
                isActive: true,
                isDark: palette.isDark,
                size: compactLandscape ? 34 : 40
            )

            VStack(alignment: .leading, spacing: 2) {
                Text("今日微课 · 约 \(plan.estimatedTotalMinutes) 分钟")
                    .font(
                        EditorialFonts.scaled(
                            compactLandscape ? 10.5 : 11.5,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        )
                    )
                    .monospacedDigit()
                    .foregroundStyle(DuolingoTactileIconKind.daily.foregroundAccent(isDark: palette.isDark))
                    .lineLimit(1)

                Text("第 \(plan.targetChapter.formattedNumber) 章 · \(plan.targetChapter.title)")
                    .font(
                        EditorialFonts.scaled(
                            compactLandscape ? 16 : 18.5,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .bold, bold: .bold),
                            design: .serif,
                            scale: fontScale
                        )
                    )
                    .foregroundStyle(palette.ink)
                    .lineLimit(compactLandscape ? 1 : 2)
                    .fixedSize(horizontal: false, vertical: !compactLandscape)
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
}

struct DailyHomeProgressCardView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    let plan: DailyLessonPlan
    let completedCount: Int
    let compactLandscape: Bool
    let onSelectChapter: (Int) -> Void

    init(
        plan: DailyLessonPlan,
        completedCount: Int,
        compactLandscape: Bool = false,
        onSelectChapter: @escaping (Int) -> Void
    ) {
        self.plan = plan
        self.completedCount = completedCount
        self.compactLandscape = compactLandscape
        self.onSelectChapter = onSelectChapter
    }

    var body: some View {
        let fraction = CGFloat(min(max(completedCount, 0), 3)) / 3.0
        let streakDays = store.currentStudyStreakDays
        let rhythmDays = store.recentSevenDayRhythm()
        let progressSpring = EditorialMotion.resolve(
            .spring(response: 0.42, dampingFraction: 0.78),
            reduceMotion: reduceMotion
        )
        let statusLine = CompanionVoice.dailyGreeting(
            streakDays: streakDays,
            completedSteps: completedCount,
            totalSteps: 3,
            chapterId: plan.targetChapter.id
        )

        VStack(alignment: .leading, spacing: compactLandscape ? 7 : 9) {
            HStack(alignment: .center, spacing: compactLandscape ? 10 : 12) {
                // Circular tactile progress ring
                ZStack {
                    Circle()
                        .stroke(
                            palette.isDark ? Color.white.opacity(0.10) : palette.hairline.opacity(0.9),
                            lineWidth: compactLandscape ? 5.5 : 6.0
                        )

                    Circle()
                        .trim(from: 0, to: max(fraction, 0.03))
                        .stroke(
                            completedCount >= 3
                                ? palette.jade
                                : DuolingoTactileIconKind.daily.faceColor,
                            style: StrokeStyle(lineWidth: compactLandscape ? 5.5 : 6.0, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .animation(progressSpring, value: fraction)

                    VStack(spacing: 0) {
                        Text("\(completedCount)/3")
                            .font(EditorialFonts.scaledCode(compactLandscape ? 12 : 13, weight: .bold, scale: fontScale).monospacedDigit())
                            .foregroundStyle(palette.ink)
                            .contentTransition(.numericText())
                            .animation(progressSpring, value: completedCount)
                    }
                }
                .frame(width: compactLandscape ? 42 : 48, height: compactLandscape ? 42 : 48)
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text("今日 \(completedCount) / 3 项")
                            .font(
                                EditorialFonts.scaled(
                                    compactLandscape ? 14.5 : 15.5,
                                    weight: EditorialFonts.weight(for: legibilityWeight, regular: .bold, bold: .bold),
                                    scale: fontScale
                                )
                            )
                            .foregroundStyle(palette.ink)
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .animation(progressSpring, value: completedCount)

                        if completedCount >= 3 {
                            Text("全通关")
                                .font(EditorialFonts.scaled(10.5, weight: .bold, scale: fontScale))
                                .foregroundStyle(palette.jade)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(palette.jadeTint)
                                )
                        }

                        Spacer(minLength: 4)
                    }

                    Text(statusLine)
                        .font(EditorialFonts.scaled(compactLandscape ? 11.5 : 12.5, scale: fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .lineLimit(compactLandscape ? 1 : 2)
                        .fixedSize(horizontal: false, vertical: !compactLandscape)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            // Sleek Duolingo tactile progress bar
            DailyProgressPillBar(
                progress: fraction,
                isComplete: completedCount >= 3
            )

            // Calm streak chip paired directly with the light 7-day rhythm strip (Zero XP / Zero Leagues)
            HStack(alignment: .center, spacing: 8) {
                studyStreakChip(days: streakDays)
                Spacer(minLength: 4)
                StudySevenDayRhythmStrip(days: rhythmDays, compact: compactLandscape)
            }

            HairlineDivider()

            // 20-Chapter Mastery Color-Dot Matrix (Zero XP / Zero Leagues)
            DailyChapterMasteryMatrixView(
                chapters: repository.chapters,
                activeChapterId: plan.targetChapter.id,
                completedChapterIds: store.completedChapterIds,
                bookmarkedChapterIds: store.bookmarkedChapterIds,
                completedSectionKeys: store.completedSectionKeys,
                isCompactLandscape: compactLandscape,
                onSelectChapter: onSelectChapter
            )
        }
        .padding(compactLandscape ? 10 : 12)
        .craftTactileCard(
            palette: palette,
            cornerRadius: StudioRadius.lg,
            bevelColor: DuolingoTactileIconKind.daily.lipColor.opacity(palette.isDark ? 0.36 : 0.24)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dailyProgressCard")
    }

    private func studyStreakChip(days: Int) -> some View {
        let isActiveStreak = days > 0
        let label = isActiveStreak ? "连学 \(days) 天" : "开启第 1 天"
        let iconName = isActiveStreak ? "sparkles" : "calendar"

        return HStack(spacing: 4) {
            Image(systemName: iconName)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(
                    isActiveStreak
                        ? DuolingoTactileIconKind.daily.foregroundAccent(isDark: palette.isDark)
                        : palette.secondaryInk
                )
                .accessibilityHidden(true)

            Text(label)
                .font(EditorialFonts.scaled(11, weight: .semibold, scale: fontScale).monospacedDigit())
                .foregroundStyle(
                    isActiveStreak
                        ? DuolingoTactileIconKind.daily.foregroundAccent(isDark: palette.isDark)
                        : palette.secondaryInk
                )
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background(
            Capsule(style: .continuous)
                .fill(
                    isActiveStreak
                        ? DuolingoTactileIconKind.daily.tintFill(isDark: palette.isDark)
                        : palette.folio
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(
                            isActiveStreak
                                ? DuolingoTactileIconKind.daily.lipColor.opacity(palette.isDark ? 0.42 : 0.28)
                                : palette.hairline,
                            lineWidth: 0.75
                        )
                )
        )
        .accessibilityLabel(label)
        .accessibilityIdentifier("dailyStudyStreakChip")
    }
}

struct DailyHomeReviewEntryCardView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight

    let plan: DailyLessonPlan
    let compactLandscape: Bool
    let onOpenReview: () -> Void

    init(
        plan: DailyLessonPlan,
        compactLandscape: Bool = false,
        onOpenReview: @escaping () -> Void
    ) {
        self.plan = plan
        self.compactLandscape = compactLandscape
        self.onOpenReview = onOpenReview
    }

    var body: some View {
        let reviewSnapshot = store.dailyReviewSnapshot(
            chapters: repository.chapters,
            flashcards: repository.flashcards,
            preferredChapterId: plan.targetChapter.id
        )
        let dueCount = reviewSnapshot.flashcardCount
        let unmasteredCount = reviewSnapshot.checkpointCount
        let hasItems = reviewSnapshot.totalCount > 0

        HStack(alignment: .center, spacing: compactLandscape ? 10 : 12) {
            DuolingoTactileIconView(
                kind: .reduction,
                isActive: hasItems,
                isDark: palette.isDark,
                size: compactLandscape ? 32 : 34
            )

            VStack(alignment: .leading, spacing: 2.5) {
                HStack(spacing: 6) {
                    Text("概念复习")
                        .font(
                            EditorialFonts.scaled(
                                compactLandscape ? 14 : 15,
                                weight: EditorialFonts.weight(for: legibilityWeight, regular: .bold, bold: .bold),
                                scale: fontScale
                            )
                        )
                        .foregroundStyle(palette.ink)

                    Text("间隔记忆")
                        .font(EditorialFonts.scaled(10.5, weight: .semibold, scale: fontScale))
                        .foregroundStyle(DuolingoTactileIconKind.reduction.foregroundAccent(isDark: palette.isDark))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            Capsule(style: .continuous)
                                .fill(DuolingoTactileIconKind.reduction.tintFill(isDark: palette.isDark))
                        )
                }

                Text(
                    hasItems
                        ? "到期闪卡 \(dueCount) 张 · 待巩固检查点 \(unmasteredCount) 道"
                        : "眼下 0 张到期！随时点进来热身几张"
                )
                .font(EditorialFonts.scaled(compactLandscape ? 11.5 : 12.5, scale: fontScale).monospacedDigit())
                .foregroundStyle(palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                StudioHaptics.impact()
                onOpenReview()
            } label: {
                Text(hasItems ? "走，去刷卡" : "随便刷几张")
                    .font(EditorialFonts.scaled(12.5, weight: .bold, scale: fontScale))
                    .lineLimit(1)
            }
            .buttonStyle(
                DuolingoTactileButtonStyle(
                    kind: .reduction,
                    foregroundColor: .white,
                    cornerRadius: 11,
                    lipHeight: 2.5,
                    compact: true
                )
            )
            .accessibilityIdentifier("dailyReviewEntryButton")
        }
        .padding(compactLandscape ? 11 : 12)
        .craftTactileCard(
            palette: palette,
            cornerRadius: StudioRadius.md,
            bevelColor: DuolingoTactileIconKind.reduction.lipColor.opacity(palette.isDark ? 0.32 : 0.20)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dailyReviewEntryCard")
    }
}
