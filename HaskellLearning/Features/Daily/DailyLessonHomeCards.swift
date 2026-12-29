import Foundation
import SwiftUI

// MARK: - Quiet Compact Top Status Strip

/// Single calm, borderless horizontal strip at the top of Home:
/// streak (`连学 N 天`), today's goal (`今日 X/3`), subtle 7-day dots, and quiet `"换章"` picker.
/// Strictly zero XP, zero leagues, and zero duplicate header chrome.
struct DailyHomeStatusStripView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight

    let plan: DailyLessonPlan
    let completedCount: Int
    let isRegularWidth: Bool
    @Binding var selectedChapterOverride: Int?

    init(
        plan: DailyLessonPlan,
        completedCount: Int,
        isRegularWidth: Bool,
        selectedChapterOverride: Binding<Int?>
    ) {
        self.plan = plan
        self.completedCount = completedCount
        self.isRegularWidth = isRegularWidth
        self._selectedChapterOverride = selectedChapterOverride
    }

    var body: some View {
        let streakDays = store.currentStudyStreakDays
        let clampedCompleted = min(max(completedCount, 0), 3)
        let rhythmDays = store.recentSevenDayRhythm()

        HStack(alignment: .center, spacing: 8) {
            // Streak + today goal pair (calm inline typography, no loud pills)
            HStack(spacing: 6) {
                streakInlineLabel(days: streakDays)

                Text("·")
                    .font(MicroLessonTypography.meta(scale: fontScale))
                    .foregroundStyle(palette.mutedInk.opacity(0.65))
                    .accessibilityHidden(true)

                Text("今日 \(clampedCompleted)/3")
                    .font(
                        EditorialFonts.scaled(
                            12.5,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        )
                        .monospacedDigit()
                    )
                    .foregroundStyle(clampedCompleted >= 3 ? palette.jade : palette.secondaryInk)
                    .lineLimit(1)
            }
            .layoutPriority(1)

            Spacer(minLength: 4)

            // Subtle 7-day rhythm indicator (compact dots on iPhone, full strip on iPad Regular)
            if isRegularWidth {
                StudySevenDayRhythmStrip(days: rhythmDays, compact: true)
            } else {
                compactSevenDayDots(days: rhythmDays)
            }

            // Quiet chapter switcher
            chapterPickerMenu(currentChapter: plan.targetChapter)
        }
        .padding(.horizontal, 2)
    }

    private func streakInlineLabel(days: Int) -> some View {
        let isActiveStreak = days > 0
        let label = isActiveStreak ? "连学 \(days) 天" : "开启第 1 天"
        let iconName = isActiveStreak ? "sparkles" : "calendar"
        let tint: Color = isActiveStreak
            ? DuolingoTactileIconKind.daily.foregroundAccent(isDark: palette.isDark)
            : palette.secondaryInk

        return HStack(spacing: 4) {
            Image(systemName: iconName)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(tint)
                .accessibilityHidden(true)

            Text(label)
                .font(
                    EditorialFonts.scaled(
                        12.5,
                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                        scale: fontScale
                    )
                    .monospacedDigit()
                )
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.88)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityIdentifier("dailyStudyStreakChip")
    }

    private func compactSevenDayDots(days: [StudyRhythmDay]) -> some View {
        let activeCount = days.filter(\.isActive).count

        return HStack(spacing: 3.5) {
            ForEach(days) { day in
                let fillColor: Color = {
                    if day.isActive {
                        return day.isToday ? palette.jade : palette.jade.opacity(palette.isDark ? 0.78 : 0.85)
                    }
                    if day.isToday {
                        return DuolingoTactileIconKind.daily.tintFill(isDark: palette.isDark)
                    }
                    return palette.isDark ? Color.white.opacity(0.14) : palette.hairline
                }()
                let ringColor: Color = day.isToday
                    ? (day.isActive ? palette.jade.opacity(0.55) : DuolingoTactileIconKind.daily.faceColor)
                    : Color.clear

                Circle()
                    .fill(fillColor)
                    .overlay(
                        Circle()
                            .strokeBorder(ringColor, lineWidth: day.isToday ? 1.1 : 0)
                    )
                    .frame(width: 7.5, height: 7.5)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("近 7 天学习节奏，已打卡 \(activeCount) 天")
        .accessibilityIdentifier("dailySevenDayRhythmStrip")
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
            HStack(spacing: 3.5) {
                Text("换章")
                    .font(MicroLessonTypography.meta(scale: fontScale))
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9.5, weight: .semibold))
            }
            .foregroundStyle(palette.secondaryInk)
            .padding(.horizontal, 8)
            .frame(minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("切换今日日课章节，当前第 \(currentChapter.formattedNumber) 章")
        .accessibilityIdentifier("dailyChapterPickerButton")
    }
}

// MARK: - Calm Secondary In-App Review Row (Below the Fold)

/// Quiet secondary action row for spaced-repetition review so nothing competes
/// with the Primary Hero CTA above the fold. Uses exact SSOT due counts.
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
        let dueReviewCount = reviewSnapshot.flashcardCount
        let unmasteredCount = reviewSnapshot.checkpointCount
        let hasItems = reviewSnapshot.totalCount > 0
        let reviewSummarySubtitle = hasItems
            ? "到期闪卡 \(dueReviewCount) 张 · 待巩固检查点 \(unmasteredCount) 道"
            : "眼下 0 张到期 · 随时进来热身几张"

        VStack(spacing: 0) {
            Button {
                StudioHaptics.selection()
                onOpenReview()
            } label: {
                HStack(alignment: .center, spacing: 12) {
                    DuolingoTactileIconView(
                        kind: .reduction,
                        isActive: hasItems,
                        isDark: palette.isDark,
                        size: compactLandscape ? 24 : 26
                    )

                    VStack(alignment: .leading, spacing: 2.5) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text("概念复习")
                                .font(
                                    EditorialFonts.scaled(
                                        14,
                                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                        scale: fontScale
                                    )
                                )
                                .foregroundStyle(palette.ink)

                            Text(hasItems ? "\(reviewSnapshot.totalCount) 项待刷" : "间隔记忆")
                                .font(MicroLessonTypography.meta(scale: fontScale).monospacedDigit())
                                .foregroundStyle(
                                    hasItems
                                        ? DuolingoTactileIconKind.reduction.foregroundAccent(isDark: palette.isDark)
                                        : palette.mutedInk
                                )
                        }

                        Text(reviewSummarySubtitle)
                            .font(MicroLessonTypography.meta(scale: fontScale).monospacedDigit())
                            .foregroundStyle(palette.secondaryInk)
                            .lineLimit(compactLandscape ? 1 : 2)
                            .fixedSize(horizontal: false, vertical: !compactLandscape)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    HStack(spacing: 4) {
                        Text(hasItems ? "去刷卡" : "热身")
                            .font(MicroLessonTypography.meta(scale: fontScale))
                            .foregroundStyle(hasItems ? palette.accent : palette.mutedInk)
                            .lineLimit(1)

                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(palette.mutedInk)
                            .accessibilityHidden(true)
                    }
                }
                .padding(.horizontal, compactLandscape ? 12 : 14)
                .padding(.vertical, compactLandscape ? 10 : 12)
                .frame(minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.985, pressedOpacity: 0.92))
            .accessibilityLabel("概念复习，\(reviewSummarySubtitle)")
            .accessibilityIdentifier("dailyReviewEntryButton")
        }
        .microLessonTintedSurface(palette: palette, cornerRadius: StudioRadius.md)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dailyReviewEntryCard")
    }
}

// MARK: - Collapsible 20-Chapter Mastery Progress Disclosure (Below the Fold)

/// Moves the 20-chapter mastery dot matrix out of the Hero Card into a calm,
/// below-the-fold disclosure row (collapsed by default on Compact iPhone, expanded on iPad Regular).
struct DailyHomeMasteryDisclosureView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    let plan: DailyLessonPlan
    let isRegularWidth: Bool
    let compactLandscape: Bool
    let onSelectChapter: (Int) -> Void

    @State private var isExpanded: Bool

    init(
        plan: DailyLessonPlan,
        isRegularWidth: Bool,
        compactLandscape: Bool = false,
        onSelectChapter: @escaping (Int) -> Void
    ) {
        self.plan = plan
        self.isRegularWidth = isRegularWidth
        self.compactLandscape = compactLandscape
        self.onSelectChapter = onSelectChapter
        self._isExpanded = State(initialValue: isRegularWidth)
    }

    private var totalCompletedSections: Int {
        guard !repository.chapters.isEmpty else { return store.completedSectionKeys.count }
        var total = 0
        for chapter in repository.chapters {
            for section in chapter.sections {
                let key = AppStateStore.sectionChecklistKey(chapterId: chapter.id, sectionId: section.id)
                if store.completedSectionKeys.contains(key) {
                    total += 1
                }
            }
        }
        return total
    }

    var body: some View {
        let totalChapters = max(repository.chapters.count, 20)
        let completedChapters = store.completedChapterIds.count
        let progressedSections = totalCompletedSections
        let summaryTitle = "学习进度 · 已推进 \(progressedSections) 节 · 已精读 \(completedChapters) / \(totalChapters) 章"

        VStack(alignment: .leading, spacing: 0) {
            Button {
                StudioHaptics.selection()
                let anim = EditorialMotion.resolve(.easeInOut(duration: 0.22), reduceMotion: reduceMotion)
                withAnimation(anim) {
                    isExpanded.toggle()
                }
            } label: {
                HStack(alignment: .center, spacing: 10) {
                    Text(summaryTitle)
                        .font(
                            EditorialFonts.scaled(
                                13,
                                weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                scale: fontScale
                            )
                            .monospacedDigit()
                        )
                        .foregroundStyle(palette.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.84)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(palette.mutedInk)
                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, compactLandscape ? 12 : 14)
                .padding(.vertical, 11)
                .frame(minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(summaryTitle)
            .accessibilityHint(isExpanded ? "轻点收起 20 章掌握脉络" : "轻点展开 20 章掌握脉络")
            .accessibilityIdentifier("dailyMasteryDisclosureButton")

            if isExpanded {
                HairlineDivider()
                    .padding(.horizontal, compactLandscape ? 12 : 14)

                DailyChapterMasteryMatrixView(
                    chapters: repository.chapters,
                    activeChapterId: plan.targetChapter.id,
                    completedChapterIds: store.completedChapterIds,
                    bookmarkedChapterIds: store.bookmarkedChapterIds,
                    completedSectionKeys: store.completedSectionKeys,
                    isCompactLandscape: compactLandscape,
                    onSelectChapter: onSelectChapter
                )
                .padding(.horizontal, compactLandscape ? 12 : 14)
                .padding(.vertical, compactLandscape ? 10 : 12)
            }
        }
        .microLessonTintedSurface(palette: palette, cornerRadius: StudioRadius.md)
    }
}
