import Foundation
import SwiftUI

// MARK: - Shared Craft × Duolingo Visual Subcomponents

struct DailyProgressPillBar: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let progress: CGFloat
    let isComplete: Bool

    init(progress: CGFloat, isComplete: Bool) {
        self.progress = progress
        self.isComplete = isComplete
    }

    var body: some View {
        let clamped = min(max(progress, 0.0), 1.0)
        let fillColor = isComplete ? palette.jade : DuolingoTactileIconKind.daily.faceColor
        let visualScale = clamped > 0 ? max(clamped, 0.06) : 0.001

        ZStack(alignment: .leading) {
            Capsule(style: .continuous)
                .fill(palette.isDark ? Color.white.opacity(0.09) : palette.linen)

            Capsule(style: .continuous)
                .fill(fillColor)
                .overlay(alignment: .top) {
                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(palette.isDark ? 0.28 : 0.40))
                        .frame(height: 3)
                        .padding(.horizontal, 6)
                        .padding(.top, 2)
                }
                .scaleEffect(x: visualScale, y: 1.0, anchor: .leading)
                .opacity(clamped > 0 ? 1.0 : 0.0)
                .animation(
                    EditorialMotion.resolve(
                        .spring(response: 0.42, dampingFraction: 0.78),
                        reduceMotion: reduceMotion
                    ),
                    value: clamped
                )
        }
        .clipShape(Capsule(style: .continuous))
        .frame(height: 10)
        .accessibilityHidden(true)
    }
}

/// Compact, calm 7-day daily study rhythm strip (Zero XP / Zero Leagues).
struct StudySevenDayRhythmStrip: View {
    @Environment(\.editorialPalette) private var palette

    let days: [StudyRhythmDay]
    let compact: Bool

    init(days: [StudyRhythmDay], compact: Bool = false) {
        self.days = days
        self.compact = compact
    }

    var body: some View {
        let dotSize: CGFloat = compact ? 16 : 18
        let activeCount = days.filter(\.isActive).count

        HStack(spacing: compact ? 3.5 : 4.5) {
            ForEach(days) { day in
                let fillColor: Color = {
                    if day.isActive {
                        return day.isToday ? palette.jade : palette.jade.opacity(palette.isDark ? 0.82 : 0.88)
                    }
                    if day.isToday {
                        return DuolingoTactileIconKind.daily.tintFill(isDark: palette.isDark)
                    }
                    return palette.isDark ? Color.white.opacity(0.09) : palette.linen
                }()
                let textColor: Color = {
                    if day.isActive { return .white }
                    if day.isToday {
                        return DuolingoTactileIconKind.daily.foregroundAccent(isDark: palette.isDark)
                    }
                    return palette.mutedInk
                }()
                let ringColor: Color = {
                    if day.isToday && !day.isActive {
                        return DuolingoTactileIconKind.daily.faceColor
                    }
                    if day.isToday && day.isActive {
                        return palette.jade.opacity(0.45)
                    }
                    return Color.clear
                }()

                ZStack {
                    Circle()
                        .fill(fillColor)
                        .overlay(
                            Circle()
                                .strokeBorder(ringColor, lineWidth: day.isToday ? 1.25 : 0)
                        )

                    Text(day.shortLabel)
                        .font(.system(size: compact ? 8.5 : 9.5, weight: (day.isActive || day.isToday) ? .bold : .medium))
                        .foregroundStyle(textColor)
                }
                .frame(width: dotSize, height: dotSize)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("近 7 天学习节奏，已打卡 \(activeCount) 天")
        .accessibilityIdentifier("dailySevenDayRhythmStrip")
    }
}

/// 20-chapter tactile mastery dot matrix powered exclusively by persisted chapter/section/bookmark progress
/// (strictly zero XP, zero leagues, zero achievements).
struct DailyChapterMasteryMatrixView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    let chapters: [Chapter]
    let activeChapterId: Int
    let completedChapterIds: Set<Int>
    let bookmarkedChapterIds: Set<Int>
    let completedSectionKeys: Set<String>
    let isCompactLandscape: Bool
    let onSelectChapter: ((Int) -> Void)?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 5), count: 10)

    init(
        chapters: [Chapter],
        activeChapterId: Int,
        completedChapterIds: Set<Int>,
        bookmarkedChapterIds: Set<Int>,
        completedSectionKeys: Set<String>,
        isCompactLandscape: Bool = false,
        onSelectChapter: ((Int) -> Void)?
    ) {
        self.chapters = chapters
        self.activeChapterId = activeChapterId
        self.completedChapterIds = completedChapterIds
        self.bookmarkedChapterIds = bookmarkedChapterIds
        self.completedSectionKeys = completedSectionKeys
        self.isCompactLandscape = isCompactLandscape
        self.onSelectChapter = onSelectChapter
    }

    private func completedSectionCount(in chapter: Chapter) -> Int {
        var count = 0
        for sec in chapter.sections {
            let key = AppStateStore.sectionChecklistKey(chapterId: chapter.id, sectionId: sec.id)
            if completedSectionKeys.contains(key) {
                count += 1
            }
        }
        return count
    }

    private var totalCompletedSections: Int {
        guard !chapters.isEmpty else { return completedSectionKeys.count }
        var total = 0
        for chapter in chapters {
            total += completedSectionCount(in: chapter)
        }
        return total
    }

    var body: some View {
        let total = max(chapters.count, 20)
        let completedCount = completedChapterIds.count
        let progressedSections = totalCompletedSections

        VStack(alignment: .leading, spacing: isCompactLandscape ? 6 : 8) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("20 章掌握脉络")
                    .font(EditorialFonts.scaled(isCompactLandscape ? 11.5 : 12.5, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)

                Spacer(minLength: 4)

                Text("已推进 \(progressedSections) 节 · 已精读 \(completedCount) / \(total) 章")
                    .font(EditorialFonts.scaledCode(isCompactLandscape ? 10.5 : 11, weight: .semibold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(progressedSections > 0 || completedCount > 0 ? palette.accent : palette.secondaryInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
            }

            LazyVGrid(columns: columns, spacing: isCompactLandscape ? 5 : 6) {
                ForEach(chapters) { chapter in
                    chapterDot(for: chapter)
                }
            }

            HStack(spacing: 10) {
                legendItem(color: palette.jade, label: "已精读")
                legendItem(color: palette.accent, label: "已推进")
                legendItem(color: DuolingoTactileIconKind.daily.faceColor, label: "当前", isRing: true)
                legendItem(color: palette.vermilion, label: "已收藏", isRing: true)
            }
            .padding(.top, 1)
        }
    }

    @ViewBuilder
    private func chapterDot(for chapter: Chapter) -> some View {
        let isCompleted = completedChapterIds.contains(chapter.id)
        let isBookmarked = bookmarkedChapterIds.contains(chapter.id)
        let isActive = chapter.id == activeChapterId
        let doneSections = completedSectionCount(in: chapter)
        let hasStarted = doneSections > 0

        let dotFill: Color = {
            if isCompleted {
                return palette.jade
            }
            if hasStarted {
                return palette.accent
            }
            if isActive {
                return DuolingoTactileIconKind.daily.tintFill(isDark: palette.isDark)
            }
            return palette.isDark ? Color.white.opacity(0.11) : palette.linen
        }()

        let textColor: Color = {
            if isCompleted || hasStarted {
                return .white
            }
            if isActive {
                return DuolingoTactileIconKind.daily.foregroundAccent(isDark: palette.isDark)
            }
            return palette.mutedInk
        }()

        let borderColor: Color = {
            if isBookmarked {
                return palette.vermilion
            }
            if isActive {
                return hasStarted || isCompleted ? palette.ink.opacity(0.55) : DuolingoTactileIconKind.daily.faceColor
            }
            return Color.clear
        }()

        let borderWidth: CGFloat = isBookmarked ? 1.5 : (isActive ? 1.4 : 0)

        let dotView = ZStack {
            RoundedRectangle(cornerRadius: isCompactLandscape ? 6 : 7, style: .continuous)
                .fill(dotFill)
                .overlay(
                    RoundedRectangle(cornerRadius: isCompactLandscape ? 6 : 7, style: .continuous)
                        .strokeBorder(borderColor, lineWidth: borderWidth)
                )

            Text("\(chapter.id)")
                .font(.system(size: isCompactLandscape ? 9.5 : 10, weight: (isCompleted || hasStarted || isActive) ? .bold : .medium, design: .monospaced).monospacedDigit())
                .foregroundStyle(textColor)
        }
        .frame(height: isCompactLandscape ? 20 : 23)

        let stateLabel: String = {
            if isCompleted { return "已精读" }
            if hasStarted { return "已推进 \(doneSections) 节" }
            if isActive { return "当前日课" }
            return "未开始"
        }()

        if let onSelectChapter {
            Button {
                onSelectChapter(chapter.id)
            } label: {
                dotView
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("第 \(chapter.id) 章 \(chapter.title)，\(stateLabel)\(isBookmarked ? "，已收藏" : "")")
        } else {
            dotView
                .accessibilityLabel("第 \(chapter.id) 章，\(stateLabel)")
        }
    }

    private func legendItem(color: Color, label: String, isRing: Bool = false) -> some View {
        HStack(spacing: 4) {
            if isRing {
                Circle()
                    .strokeBorder(color, lineWidth: 1.5)
                    .frame(width: 8, height: 8)
            } else {
                Circle()
                    .fill(color)
                    .frame(width: 8, height: 8)
            }
            Text(label)
                .font(EditorialFonts.scaled(10.5, weight: .medium, scale: fontScale))
                .foregroundStyle(palette.mutedInk)
        }
    }
}

// MARK: - iPad Regular Adaptive Column Helper

extension View {
    /// Caps reading and card columns cleanly at `780pt` centered on iPad Regular while keeping full-bleed on iPhone Compact.
    func dailyAdaptiveColumn(isRegular: Bool, maxWidth: CGFloat = 780) -> some View {
        self
            .frame(maxWidth: isRegular ? maxWidth : .infinity, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
    }
}
