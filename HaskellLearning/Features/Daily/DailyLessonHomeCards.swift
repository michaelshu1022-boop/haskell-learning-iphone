import Foundation
import SwiftUI

// MARK: - Quiet Compact Top Status Strip

/// Single calm, borderless horizontal strip at the top of Home:
/// - Compact iPhone: streak flame + days, compact 7-day colored dots, and `Ch.XX ⌄` picker.
/// - iPad Regular: full streak label, today count, labeled 7-day rhythm strip, and chapter picker.
struct DailyHomeStatusStripView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight

    let plan: DailyLessonPlan
    let completedCount: Int
    let isRegularWidth: Bool
    let onSelectChapter: (Int) -> Void

    internal init(
        plan: DailyLessonPlan,
        completedCount: Int,
        isRegularWidth: Bool,
        onSelectChapter: @escaping (Int) -> Void
    ) {
        self.plan = plan
        self.completedCount = completedCount
        self.isRegularWidth = isRegularWidth
        self.onSelectChapter = onSelectChapter
    }

    var body: some View {
        let streakDays = store.currentStudyStreakDays
        let clampedCompleted = min(max(completedCount, 0), 3)
        let rhythmDays = store.recentSevenDayRhythm()
        let semiboldWeight = EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold)

        HStack(alignment: .center, spacing: 8) {
            HStack(spacing: 6) {
                streakInlineLabel(days: streakDays, weight: semiboldWeight)

                if isRegularWidth {
                    Text("·")
                        .font(MicroLessonTypography.meta(scale: fontScale))
                        .foregroundStyle(palette.mutedInk.opacity(0.65))
                        .accessibilityHidden(true)

                    Text("今日 \(clampedCompleted)/3")
                        .font(EditorialFonts.scaled(12.5, weight: semiboldWeight, scale: fontScale).monospacedDigit())
                        .foregroundStyle(clampedCompleted >= 3 ? palette.jade : palette.secondaryInk)
                        .lineLimit(1)
                }
            }
            .layoutPriority(1)

            Spacer(minLength: 4)

            if isRegularWidth {
                StudySevenDayRhythmStrip(days: rhythmDays, compact: true)
            } else {
                compactSevenDayDots(days: rhythmDays)
                Spacer(minLength: 4)
            }

            chapterPickerMenu(currentChapter: plan.targetChapter)
        }
        .padding(.horizontal, 2)
    }

    private func streakInlineLabel(days: Int, weight: Font.Weight) -> some View {
        let isActiveStreak = days > 0
        let accessibleLabel = isActiveStreak ? "连学 \(days) 天" : "开启第 1 天"
        let displayLabel = isRegularWidth ? accessibleLabel : "\(days)"
        let iconName = isRegularWidth
            ? (isActiveStreak ? "sparkles" : "calendar")
            : (isActiveStreak ? "flame.fill" : "flame")
        let tint: Color = isActiveStreak
            ? DuolingoTactileIconKind.daily.foregroundAccent(isDark: palette.isDark)
            : palette.secondaryInk

        return HStack(spacing: 4) {
            Image(systemName: iconName)
                .font(.caption.weight(.semibold))
                .foregroundStyle(tint)
                .accessibilityHidden(true)

            Text(displayLabel)
                .font(EditorialFonts.scaled(12.5, weight: weight, scale: fontScale).monospacedDigit())
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.88)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibleLabel)
        .accessibilityIdentifier("dailyStudyStreakChip")
    }

    private func compactSevenDayDots(days: [StudyRhythmDay]) -> some View {
        let activeCount = days.filter(\.isActive).count

        return HStack(spacing: 4) {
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
                    .overlay(Circle().strokeBorder(ringColor, lineWidth: day.isToday ? 1.15 : 0))
                    .frame(width: 7.5, height: 7.5)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("近 7 天学习节奏，已打卡 \(activeCount) 天")
        .accessibilityIdentifier("dailySevenDayRhythmStrip")
    }

    private func chapterPickerMenu(currentChapter: Chapter) -> some View {
        Menu {
            ForEach(repository.chapters) { chapter in
                Button {
                    onSelectChapter(chapter.id)
                } label: {
                    let doneMark = store.isChapterCompleted(chapter.id) ? "（已学完）" : ""
                    let title = "第 \(chapter.formattedNumber) 章 · \(chapter.title)\(doneMark)"
                    if chapter.id == currentChapter.id {
                        Label(title, systemImage: "checkmark")
                    } else {
                        Text(title)
                    }
                }
            }
        } label: {
            HStack(spacing: 3.5) {
                Text(isRegularWidth ? "换章" : "Ch.\(currentChapter.formattedNumber)")
                    .font(isRegularWidth ? MicroLessonTypography.meta(scale: fontScale) : MicroLessonTypography.metaCode(scale: fontScale))
                Image(systemName: isRegularWidth ? "chevron.up.chevron.down" : "chevron.down")
                    .font(.system(size: 9.5, weight: .semibold))
            }
            .foregroundStyle(palette.secondaryInk)
            .padding(.horizontal, isRegularWidth ? 8 : 6)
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
    let isRegularWidth: Bool
    let compactLandscape: Bool
    let onOpenReview: () -> Void

    internal init(
        plan: DailyLessonPlan,
        isRegularWidth: Bool = false,
        compactLandscape: Bool = false,
        onOpenReview: @escaping () -> Void
    ) {
        self.plan = plan
        self.isRegularWidth = isRegularWidth
        self.compactLandscape = compactLandscape
        self.onOpenReview = onOpenReview
    }

    var body: some View {
        let snapshot = store.dailyReviewSnapshot(
            chapters: repository.chapters,
            flashcards: repository.flashcards,
            preferredChapterId: plan.targetChapter.id
        )
        let dueCount = snapshot.flashcardCount
        let checkpointCount = snapshot.checkpointCount
        let totalCount = snapshot.totalCount
        let hasItems = totalCount > 0
        let accessibleSummary = hasItems
            ? "到期闪卡 \(dueCount) 张 · 待巩固检查点 \(checkpointCount) 道"
            : "当前 0 项到期，随时可进入间隔记忆热身"

        VStack(spacing: 0) {
            Button {
                StudioHaptics.selection()
                onOpenReview()
            } label: {
                reviewRowContent(
                    dueCount: dueCount,
                    checkpointCount: checkpointCount,
                    totalCount: totalCount,
                    hasItems: hasItems
                )
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.985, pressedOpacity: 0.92))
            .accessibilityLabel("概念复习，\(accessibleSummary)")
            .accessibilityIdentifier("dailyReviewEntryButton")
        }
        .microLessonTintedSurface(palette: palette, cornerRadius: StudioRadius.md)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dailyReviewEntryCard")
    }

    private func reviewRowContent(
        dueCount: Int,
        checkpointCount: Int,
        totalCount: Int,
        hasItems: Bool
    ) -> some View {
        let titleWeight = EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold)
        let accentTint = DuolingoTactileIconKind.reduction.foregroundAccent(isDark: palette.isDark)

        return HStack(alignment: .center, spacing: isRegularWidth ? 12 : 11) {
            reviewLeadingIcon(hasItems: hasItems, accentTint: accentTint)

            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("概念复习")
                        .font(EditorialFonts.scaled(14, weight: titleWeight, scale: fontScale))
                        .foregroundStyle(palette.ink)
                        .lineLimit(1)

                    if isRegularWidth {
                        Text(hasItems ? "\(totalCount) 项待刷" : "间隔记忆")
                            .font(MicroLessonTypography.meta(scale: fontScale).monospacedDigit())
                            .foregroundStyle(hasItems ? accentTint : palette.mutedInk)
                    }
                }

                if isRegularWidth {
                    Text(
                        hasItems
                            ? "到期闪卡 \(dueCount) 张 · 待巩固检查点 \(checkpointCount) 道"
                            : "眼下 0 张到期 · 随时进来热身几张"
                    )
                    .font(MicroLessonTypography.meta(scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                } else if hasItems {
                    Text("\(dueCount) 闪卡 · \(checkpointCount) 错题")
                        .font(MicroLessonTypography.meta(scale: fontScale).monospacedDigit())
                        .foregroundStyle(palette.secondaryInk)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: isRegularWidth ? 4 : 6) {
                if isRegularWidth {
                    Text(hasItems ? "去刷卡" : "热身")
                        .font(MicroLessonTypography.meta(scale: fontScale))
                        .foregroundStyle(hasItems ? palette.accent : palette.mutedInk)
                        .lineLimit(1)
                } else if hasItems {
                    Text("\(totalCount)")
                        .font(EditorialFonts.scaledCode(11.5, weight: .bold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule(style: .continuous).fill(DuolingoTactileIconKind.reduction.faceColor))
                } else {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(palette.jade)
                        .accessibilityHidden(true)
                }

                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(palette.mutedInk)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, compactLandscape ? 12 : 14)
        .padding(.vertical, compactLandscape ? 9 : (isRegularWidth ? 12 : 11))
        .frame(minHeight: EditorialMetrics.minTapTarget)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func reviewLeadingIcon(hasItems: Bool, accentTint: Color) -> some View {
        if isRegularWidth {
            DuolingoTactileIconView(kind: .reduction, isActive: hasItems, isDark: palette.isDark, size: 26)
        } else {
            let iconTint = hasItems ? accentTint : palette.jade
            let iconFill = hasItems ? DuolingoTactileIconKind.reduction.tintFill(isDark: palette.isDark) : palette.jadeTint
            Image(systemName: "rectangle.stack.fill")
                .font(.system(size: compactLandscape ? 12.5 : 13.5, weight: .semibold))
                .foregroundStyle(iconTint)
                .frame(width: compactLandscape ? 26 : 30, height: compactLandscape ? 26 : 30)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(iconFill))
                .accessibilityHidden(true)
        }
    }
}

// MARK: - Collapsible 20-Chapter Mastery Progress Disclosure (Below the Fold)

/// Moves the 20-chapter mastery dot matrix out of the Hero Card into a calm,
/// below-the-fold disclosure row with an inline 20-segment `MiniChapterMasteryBar`
/// when collapsed, and zero duplicate headers when expanded.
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

    internal init(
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
                if store.completedSectionKeys.contains(
                    AppStateStore.sectionChecklistKey(chapterId: chapter.id, sectionId: section.id)
                ) {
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
        let headerWeight = EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold)

        VStack(alignment: .leading, spacing: 0) {
            Button {
                StudioHaptics.selection()
                let anim = EditorialMotion.resolve(.easeInOut(duration: 0.22), reduceMotion: reduceMotion)
                withAnimation(anim) { isExpanded.toggle() }
            } label: {
                HStack(alignment: .center, spacing: 10) {
                    if isRegularWidth {
                        Text(summaryTitle)
                            .font(EditorialFonts.scaled(13, weight: headerWeight, scale: fontScale).monospacedDigit())
                            .foregroundStyle(palette.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.84)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        Text("20 章进度")
                            .font(EditorialFonts.scaled(13.5, weight: headerWeight, scale: fontScale))
                            .foregroundStyle(palette.ink)
                            .lineLimit(1)
                            .layoutPriority(1)

                        MiniChapterMasteryBar(currentChapterId: plan.targetChapter.id, barHeight: 6)
                            .frame(maxWidth: .infinity)
                    }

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
                    showHeader: false,
                    onSelectChapter: onSelectChapter
                )
                .padding(.horizontal, compactLandscape ? 12 : 14)
                .padding(.vertical, compactLandscape ? 10 : 12)

                HairlineDivider()
                    .padding(.horizontal, compactLandscape ? 12 : 14)

                SeasonMasteryStripView(
                    compact: compactLandscape,
                    onSelectChapter: onSelectChapter
                )
                .padding(.horizontal, compactLandscape ? 12 : 14)
                .padding(.top, compactLandscape ? 8 : 10)

                SeasonProjectsPanelView(compact: compactLandscape)
                    .padding(.horizontal, compactLandscape ? 12 : 14)
                    .padding(.bottom, compactLandscape ? 10 : 12)
            }
        }
        .microLessonTintedSurface(palette: palette, cornerRadius: StudioRadius.md)
    }
}
