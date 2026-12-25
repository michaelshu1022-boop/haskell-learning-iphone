import SwiftUI
import UIKit

// MARK: - 1. Museum-Grade Swiss-Japanese Monograph Opener (Zero Numeral Overlap)

struct MonographOpenerView: View {
    let opener: PreparedOpener
    let fontScale: ReaderFontScale
    let isWideDetail: Bool
    let actionRouter: ReaderBlockActionRouter?

    @Environment(\.editorialPalette) private var palette
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    init(
        opener: PreparedOpener,
        fontScale: ReaderFontScale,
        isWideDetail: Bool,
        actionRouter: ReaderBlockActionRouter? = nil
    ) {
        self.opener = opener
        self.fontScale = fontScale
        self.isWideDetail = isWideDetail
        self.actionRouter = actionRouter
    }

    private var isCompactLandscape: Bool {
        verticalSizeClass == .compact
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            VStack(alignment: .leading, spacing: isCompactLandscape ? 10 : 28) {
                // 1. Architectural Colophon Folio Bar (permanent trailing lane for Apple Books Bookmark Ribbon)
                VStack(alignment: .leading, spacing: isCompactLandscape ? 6 : 12) {
                    HairlineDivider(structural: true)

                    colophonBar
                        .padding(.trailing, 46)
                }

                // 2. Sculptural Swiss-Japanese 2-Column / Stacked Title Composition (ZERO Overlap Guaranteed)
                titleComposition

                // 3. Tactile Architectural Epigraph Block (Apple Books Archival Amber-Gold Highlightable)
                if let quote = opener.epigraphQuote {
                    MonographEpigraphBlockView(
                        quote: quote,
                        quoteWideSurface: opener.epigraphQuoteWideSurface,
                        quoteNarrowSurface: opener.epigraphQuoteNarrowSurface,
                        source: opener.epigraphSource,
                        highlightKey: opener.epigraphHighlightKey,
                        fontScale: fontScale,
                        isWideDetail: isWideDetail
                    )
                }

                // 4. Clean Hairline-Bounded Preface Objectives (Silky EditorialFluidDisclosure, collapsed by default)
                if !opener.learningGoals.isEmpty {
                    MonographObjectivesIndexView(
                        chapterId: opener.chapterId,
                        goals: opener.learningGoals,
                        fontScale: fontScale,
                        actionRouter: actionRouter
                    )
                } else {
                    HairlineDivider(structural: true)
                }
            }

            // Sculpted Tactile Animated Apple Books Bookmark Ribbon (Isolated Observer)
            AppleBooksBookmarkRibbonButton(
                chapterId: opener.chapterId,
                formattedNumber: opener.formattedNumber
            )
            .padding(.top, 0.5)
        }
    }

    @ViewBuilder
    private var titleComposition: some View {
        if isWideDetail {
            HStack(alignment: .top, spacing: 24) {
                // Dedicated Left Editorial Margin Lane
                VStack(alignment: .leading, spacing: 10) {
                    Text(opener.formattedNumber)
                        .font(.system(size: round(58 * fontScale.scaleFactor), weight: .light, design: .serif).monospacedDigit())
                        .foregroundStyle(palette.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)

                    Rectangle()
                        .fill(palette.accent)
                        .frame(width: 24, height: 2)
                }
                .frame(width: 82, alignment: .leading)
                .padding(.top, 2)
                .accessibilityHidden(true)

                // Crisp 0.5pt architectural margin hairline
                Rectangle()
                    .fill(palette.hairline)
                    .frame(width: palette.isHighContrast ? 1.0 : 0.5)
                    .padding(.vertical, 4)
                    .accessibilityHidden(true)

                // High-contrast Expressive Serif Display Title + Calm Subtitle Deck
                titleDeckColumn
            }
            .fixedSize(horizontal: false, vertical: true)
        } else {
            VStack(alignment: .leading, spacing: isCompactLandscape ? 8 : 12) {
                // Dedicated Top Margin Lane on narrow / compact layouts
                HStack(alignment: .center, spacing: 12) {
                    Text(opener.formattedNumber)
                        .font(.system(size: round((isCompactLandscape ? 30 : 38) * fontScale.scaleFactor), weight: .light, design: .serif).monospacedDigit())
                        .foregroundStyle(palette.ink)
                        .lineLimit(1)

                    Rectangle()
                        .fill(palette.accent)
                        .frame(width: 22, height: 2)

                    Spacer(minLength: 0)
                }
                .accessibilityHidden(true)

                titleDeckColumn
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var titleDeckColumn: some View {
        VStack(alignment: .leading, spacing: isCompactLandscape ? 8 : (isWideDetail ? 15 : 12)) {
            Text(opener.title)
                .font(
                    isWideDetail
                        ? EditorialFonts.readerTitle(scale: fontScale)
                        : .system(size: fontScale.scaledPoints(isCompactLandscape ? 23 : 26), weight: .bold, design: .serif)
                )
                .foregroundStyle(palette.ink)
                .lineSpacing(isWideDetail ? 6 : 4.5)
                .lineLimit(nil)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            if let subtitle = opener.subtitle {
                Text(subtitle)
                    .font(EditorialFonts.readerLead(scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .lineSpacing(isWideDetail ? 8 : 6.5)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var colophonBar: some View {
        let metaSummary = [opener.difficulty, opener.readingMinutesLabel]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")

        if isWideDetail {
            HStack(alignment: .center, spacing: 10) {
                colophonLeading
                Spacer(minLength: 12)
                colophonTrailing(metaSummary: metaSummary)
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                colophonLeading
                colophonTrailing(metaSummary: metaSummary)
            }
        }
    }

    private var colophonLeading: some View {
        HStack(alignment: .center, spacing: 10) {
            Text(opener.chapterNumberLabel)
                .font(
                    EditorialFonts.scaledCode(
                        12,
                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                        scale: fontScale
                    ).monospacedDigit()
                )
                .foregroundStyle(palette.accent)
                .tracking(0.6)

            if !opener.stageLabel.isEmpty {
                Rectangle()
                    .fill(palette.structuralRule)
                    .frame(width: 0.75, height: 10)
                    .accessibilityHidden(true)

                Text(opener.stageLabel)
                    .font(
                        EditorialFonts.scaled(
                            13,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .semibold),
                            scale: fontScale
                        )
                    )
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
            }
        }
    }

    private func colophonTrailing(metaSummary: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if !metaSummary.isEmpty {
                Text(metaSummary)
                    .font(EditorialFonts.scaledCode(12, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.mutedInk)
                    .lineLimit(1)
            }
            MonographChapterCompletionBadge(chapterId: opener.chapterId, fontScale: fontScale)
        }
    }
}

/// Sculpted Apple Books Bookmark Ribbon shape with a crisp classic swallowtail notch.
private struct BookmarkRibbonShape: InsettableShape {
    var insetAmount: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let insetRect = rect.insetBy(dx: insetAmount, dy: insetAmount)
        var path = Path()
        let notchDepth = min(8.5, max(0, insetRect.height * 0.24))
        path.move(to: CGPoint(x: insetRect.minX, y: insetRect.minY))
        path.addLine(to: CGPoint(x: insetRect.maxX, y: insetRect.minY))
        path.addLine(to: CGPoint(x: insetRect.maxX, y: insetRect.maxY))
        path.addLine(to: CGPoint(x: insetRect.midX, y: insetRect.maxY - notchDepth))
        path.addLine(to: CGPoint(x: insetRect.minX, y: insetRect.maxY))
        path.closeSubpath()
        return path
    }

    func inset(by amount: CGFloat) -> BookmarkRibbonShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }
}

/// Tactile animated Apple Books Bookmark Ribbon pinned to the top-trailing folio rule.
/// Shares the exact unified `StudioBookmarkMotion` pop+tilt glyph impulse, `.symbolEffect(.replace)`,
/// `StudioHaptics.tap()`, and `StudioBookmarkFeedback.showHud(...)` with Hackage while preserving its ribbon silhouette.
private struct AppleBooksBookmarkRibbonButton: View {
    let chapterId: Int
    let formattedNumber: String

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var popNonce: Int = 0

    var body: some View {
        let isBookmarked = store.isBookmarked(chapterId)
        let ribbonSpring: Animation = isBookmarked
            ? .spring(response: 0.42, dampingFraction: 0.58)
            : StudioBookmarkMotion.stateSpring

        Button {
            ReaderInteractiveTapGate.markHandled()
            StudioHaptics.tap()
            var nowBookmarked = false
            EditorialMotion.perform(ribbonSpring, reduceMotion: reduceMotion) {
                nowBookmarked = store.toggleChapterBookmarked(chapterId)
            }
            StudioBookmarkFeedback.showHud(
                store: store,
                isBookmarked: nowBookmarked,
                addedMessage: "第 \(formattedNumber) 章已夹好书签，回头随时翻开！",
                removedMessage: "已取下第 \(formattedNumber) 章书签"
            )
        } label: {
            ZStack(alignment: .top) {
                BookmarkRibbonShape()
                    .fill(isBookmarked ? palette.vermilion : palette.linen)
                    .overlay(
                        BookmarkRibbonShape()
                            .strokeBorder(
                                isBookmarked ? palette.vermilion : palette.hairline,
                                lineWidth: isBookmarked ? 0.5 : 0.75
                            )
                    )
                    .frame(width: isBookmarked ? 24 : 22, height: isBookmarked ? 46 : 25)
                    .scaleEffect(x: 1.0, y: isBookmarked ? 1.0 : 0.96, anchor: .top)

                Image(systemName: isBookmarked ? "bookmark.fill" : "bookmark")
                    .font(.system(size: isBookmarked ? 10.5 : 9.5, weight: .semibold))
                    .foregroundStyle(isBookmarked ? palette.accentForeground : palette.mutedInk)
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffectsRemoved(reduceMotion)
                    .studioBookmarkPop(trigger: popNonce, reduceMotion: reduceMotion)
                    .padding(.top, isBookmarked ? 11 : 5)
                    .accessibilityHidden(true)
            }
            .animation(
                EditorialMotion.resolve(ribbonSpring, reduceMotion: reduceMotion),
                value: isBookmarked
            )
            .frame(width: EditorialMetrics.minTapTarget, height: 50, alignment: .topTrailing)
            .contentShape(Rectangle())
        }
        .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion, pressedScale: 0.93, pressedOpacity: 0.90))
        .hoverEffect(.highlight)
        .onChange(of: isBookmarked) { oldValue, newValue in
            if !oldValue && newValue {
                popNonce &+= 1
            }
        }
        .accessibilityLabel(isBookmarked ? "取消第 \(chapterId) 章书签" : "为第 \(chapterId) 章夹入书签")
        .accessibilityAddTraits(isBookmarked ? .isSelected : [])
    }
}

/// Isolated Apple Books archival-highlightable epigraph block aligned to the Swiss margin spine.
struct MonographEpigraphBlockView: View {
    let quote: AttributedString
    let quoteWideSurface: PreparedProseSurface?
    let quoteNarrowSurface: PreparedProseSurface?
    let source: String?
    let highlightKey: String
    let fontScale: ReaderFontScale
    let isWideDetail: Bool

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isHighlighted = store.isHighlighted(highlightKey)
        let archival = ArchivalHighlightStyle.resolve(for: palette)
        let railColor = isHighlighted
            ? archival.rail
            : palette.accent.opacity(palette.isHighContrast ? 0.90 : 0.55)
        let activeQuoteSurface = isWideDetail ? quoteWideSurface : quoteNarrowSurface

        let quoteContent = HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 8) {
                if !isHighlighted, let activeQuoteSurface {
                    MonographProseSurfaceRepresentable(surface: activeQuoteSurface)
                        .equatable()
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Text(quote)
                        .font(.system(size: round((isWideDetail ? 16.5 : 16) * fontScale.scaleFactor), weight: .regular, design: .serif).italic())
                        .foregroundStyle(isHighlighted ? palette.ink : palette.secondaryInk)
                        .lineSpacing(isWideDetail ? 8 : 7.5)
                }

                if let source {
                    Text("— \(source)")
                        .font(EditorialFonts.scaledFootnote(fontScale).italic())
                        .foregroundStyle(isHighlighted ? palette.secondaryInk : palette.mutedInk)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                ReaderInteractiveTapGate.markHandled()
                StudioHaptics.tap()
                EditorialMotion.perform(EditorialMotion.heroMorph, reduceMotion: reduceMotion) {
                    store.toggleHighlight(highlightKey)
                }
            } label: {
                Image(systemName: isHighlighted ? "checkmark.circle.fill" : "highlighter")
                    .font(.system(size: 15, weight: isHighlighted ? .semibold : .medium))
                    .foregroundStyle(isHighlighted ? archival.icon : palette.secondaryInk)
                    .frame(width: 36, height: 36)
                    .background(
                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                            .fill(isHighlighted ? archival.wash : palette.linen)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                            .strokeBorder(
                                isHighlighted ? archival.border : palette.hairline,
                                lineWidth: 0.75
                            )
                    )
                    .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
            .hoverEffect(.highlight)
            .accessibilityLabel(isHighlighted ? "取消高亮本章题记" : "高亮收藏本章题记")
            .accessibilityAddTraits(isHighlighted ? .isSelected : [])
        }
        .padding(.horizontal, isHighlighted ? 14 : 0)
        .padding(.vertical, isHighlighted ? 10 : 0)
        .background {
            if isHighlighted {
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(archival.wash)
            }
        }
        .overlay {
            if isHighlighted {
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .strokeBorder(archival.border, lineWidth: 0.75)
            }
        }

        Group {
            if isWideDetail {
                HStack(alignment: .top, spacing: 24) {
                    Text("“")
                        .font(.system(size: round(32 * fontScale.scaleFactor), weight: .light, design: .serif))
                        .foregroundStyle(isHighlighted ? archival.rail : palette.accent.opacity(0.62))
                        .offset(y: -6)
                        .frame(width: 82, alignment: .trailing)
                        .accessibilityHidden(true)

                    quoteContent
                        .padding(.leading, 25)
                        .overlay(alignment: .leading) {
                            Rectangle()
                                .fill(railColor)
                                .frame(width: isHighlighted ? 2.5 : 1.5)
                                .accessibilityHidden(true)
                        }
                }
                .padding(.vertical, 2)
            } else {
                quoteContent
                    .padding(.leading, 15.5)
                    .overlay(alignment: .leading) {
                        Rectangle()
                            .fill(railColor)
                            .frame(width: isHighlighted ? 2.5 : 1.5)
                            .accessibilityHidden(true)
                    }
                    .padding(.vertical, 2)
            }
        }
        .animation(
            EditorialMotion.resolve(EditorialMotion.heroMorph, reduceMotion: reduceMotion),
            value: isHighlighted
        )
    }
}

/// Isolated silky collapsible index for chapter learning goals (`研读目标`).
/// On compact iPhone, each goal carries an interactive 44×44pt Jade checklist checkbox backed by `AppStateStore`.
struct MonographObjectivesIndexView: View {
    let chapterId: Int
    let goals: [PreparedLearningGoal]
    let fontScale: ReaderFontScale
    let actionRouter: ReaderBlockActionRouter?

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    @State private var isExpanded: Bool = false

    init(
        chapterId: Int = 0,
        goals: [PreparedLearningGoal],
        fontScale: ReaderFontScale,
        actionRouter: ReaderBlockActionRouter? = nil
    ) {
        self.chapterId = chapterId
        self.goals = goals
        self.fontScale = fontScale
        self.actionRouter = actionRouter
    }

    private var isCompactWidth: Bool {
        horizontalSizeClass == .compact
    }

    private func goalChecklistId(_ goal: PreparedLearningGoal) -> String {
        "goal::\(goal.id)"
    }

    var body: some View {
        let goalSectionIds = goals.map(goalChecklistId)
        let completedGoalsCount = chapterId > 0
            ? store.completedSectionCount(for: chapterId, sectionIds: goalSectionIds)
            : 0

        VStack(alignment: .leading, spacing: 0) {
            HairlineDivider()

            EditorialFluidDisclosure(
                isExpanded: $isExpanded,
                showChevron: true,
                chevronTint: palette.accent,
                headerPadding: EdgeInsets(top: 12, leading: 4, bottom: 12, trailing: 4),
                contentSpacing: 0,
                showDividerWhenExpanded: false,
                accessibilityExpandLabel: "展开本章 \(goals.count) 项研读目标",
                accessibilityCollapseLabel: "收起本章研读目标"
            ) { _ in
                HStack(spacing: 8) {
                    Text("研读目标")
                        .font(
                            EditorialFonts.scaled(
                                13,
                                weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                scale: fontScale
                            )
                        )
                        .foregroundStyle(palette.ink)

                    if isCompactWidth && chapterId > 0 && !goals.isEmpty {
                        Text("已完成 \(completedGoalsCount)/\(goals.count)")
                            .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
                            .foregroundStyle(completedGoalsCount > 0 ? palette.jade : palette.mutedInk)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(completedGoalsCount > 0 ? palette.jadeTint : palette.linen)
                            )
                    }
                }
            } content: {
                VStack(alignment: .leading, spacing: isCompactWidth ? 6 : 13) {
                    ForEach(goals) { goal in
                        if isCompactWidth && chapterId > 0 {
                            let checklistId = goalChecklistId(goal)
                            let isChecked = store.isSectionCompleted(chapterId: chapterId, sectionId: checklistId)

                            Button {
                                ReaderInteractiveTapGate.markHandled()
                                StudioHaptics.selection()
                                EditorialMotion.perform(EditorialMotion.tactilePress, reduceMotion: reduceMotion) {
                                    if let actionRouter {
                                        actionRouter.toggleSectionCompleted(chapterId: chapterId, sectionId: checklistId)
                                    } else {
                                        let outcome = store.toggleSectionCompletedAndSyncDaily(
                                            chapterId: chapterId,
                                            sectionId: checklistId,
                                            allSectionIds: []
                                        )
                                        if outcome.isNowCompleted {
                                            store.showHud(
                                                icon: "checkmark.circle.fill",
                                                message: CompanionVoice.sectionCheckedToast(key: "\(chapterId)::\(checklistId)"),
                                                badge: "已同步",
                                                tone: .jade
                                            )
                                        }
                                    }
                                }
                            } label: {
                                HStack(alignment: .top, spacing: 10) {
                                    Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
                                        .font(.system(size: 18, weight: isChecked ? .semibold : .regular))
                                        .foregroundStyle(isChecked ? palette.jade : palette.mutedInk.opacity(0.65))
                                        .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
                                        .contentShape(Rectangle())
                                        .accessibilityHidden(true)

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(goal.text)
                                            .font(EditorialFonts.scaled(15, scale: fontScale))
                                            .foregroundStyle(isChecked ? palette.mutedInk : palette.secondaryInk)
                                            .strikethrough(isChecked, color: palette.mutedInk.opacity(0.65))
                                            .lineSpacing(6 * fontScale.scaleMultiplier)
                                            .fixedSize(horizontal: false, vertical: true)
                                            .multilineTextAlignment(.leading)
                                    }
                                    .padding(.vertical, 10)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .frame(minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                            .accessibilityLabel("研读目标 \(goal.indexLabel)：\(String(goal.text.characters))")
                            .accessibilityValue(isChecked ? "已完成" : "未完成")
                            .accessibilityAddTraits(isChecked ? .isSelected : [])
                        } else {
                            HStack(alignment: .firstTextBaseline, spacing: 14) {
                                Text(goal.indexLabel)
                                    .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale).monospacedDigit())
                                    .foregroundStyle(palette.accent)
                                    .frame(minWidth: 22, alignment: .leading)
                                    .accessibilityHidden(true)

                                Text(goal.text)
                                    .font(EditorialFonts.scaled(15.5, scale: fontScale))
                                    .foregroundStyle(palette.secondaryInk)
                                    .lineSpacing(7 * fontScale.scaleMultiplier)
                            }
                        }
                    }
                }
                .padding(.horizontal, isCompactWidth ? 0 : 4)
                .padding(.top, 4)
                .padding(.bottom, 18)
            }
            .accessibilityValue(isExpanded ? "已展开" : "已收起")
            .onChange(of: isExpanded) { _, _ in
                ReaderInteractiveTapGate.markHandled()
            }

            HairlineDivider(structural: true)
        }
    }
}

/// Museum-grade inline monograph plate for paused-by-default Manim HD Concept Explainer Videos (Ch.06 / Ch.11 / Ch.14).
struct MonographConceptMediaBlockView: View {
    let media: PreparedConceptMedia
    let fontScale: ReaderFontScale
    let canShowDiptych: Bool

    var body: some View {
        if media.items.count >= 2 && canShowDiptych {
            HStack(alignment: .top, spacing: 16) {
                ForEach(media.items) { entry in
                    EditorialConceptMediaCard(
                        item: entry.item,
                        mediaURL: entry.mediaURL,
                        showDescription: false,
                        compact: true
                    )
                    .frame(maxWidth: .infinity, alignment: .top)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(media.items) { entry in
                    EditorialConceptMediaCard(
                        item: entry.item,
                        mediaURL: entry.mediaURL,
                        showDescription: media.items.count == 1,
                        compact: true
                    )
                }
            }
        }
    }
}

private struct MonographChapterCompletionBadge: View {
    let chapterId: Int
    let fontScale: ReaderFontScale

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isCompleted = store.completedChapterIds.contains(chapterId)
        if isCompleted {
            HStack(spacing: 4) {
                Text("·")
                    .font(EditorialFonts.scaledCode(12, scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
                    .accessibilityHidden(true)

                Image(systemName: "checkmark.circle.fill")
                    .font(.caption2)
                    .foregroundStyle(palette.verified)
                    .symbolEffect(.bounce, value: isCompleted)
                    .symbolEffectsRemoved(reduceMotion)
                    .accessibilityHidden(true)

                Text("已精读")
                    .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.verified)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("本章已精读完成")
        }
    }
}

// MARK: - 2. Equatable Pre-Rendered Monograph Leaves (Zero Parsing Per Frame)

/// Isolated GPU-only landing highlight bar leaf: the ONLY observer of `highlightState.highlightedSectionId`
/// so pulsing a landed section NEVER invalidates `ReaderFlatBlockRow` or `Text(heading.heading)`!
private struct MonographSectionHighlightBarLeaf: View {
    let sectionId: String
    let accent: Color
    let highlightState: ReaderSectionHighlightState

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isHighlighted = highlightState.highlightedSectionId == sectionId
        Capsule(style: .continuous)
            .fill(accent)
            .frame(width: 68, height: 2.5)
            .scaleEffect(x: isHighlighted ? 1.0 : 0.32, y: isHighlighted ? 1.0 : 0.6, anchor: .leading)
            .opacity(isHighlighted ? 1.0 : 0.0)
            .animation(
                EditorialMotion.resolve(.easeOut(duration: 0.32), reduceMotion: reduceMotion),
                value: isHighlighted
            )
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Isolated compact-only interactive section checklist button (`44×44pt` hit target, Jade check).
/// Keeps `AppStateStore` observation strictly out of `MonographSectionHeadingLeaf` / `MonographDivisionHeaderLeaf`.
private struct MonographSectionChecklistButton: View {
    let chapterId: Int
    let sectionId: String
    let accessibilityTitle: String
    let actionRouter: ReaderBlockActionRouter?

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if horizontalSizeClass == .compact && chapterId > 0 && !sectionId.isEmpty {
            let isChecked = store.isSectionCompleted(chapterId: chapterId, sectionId: sectionId)

            Button {
                ReaderInteractiveTapGate.markHandled()
                StudioHaptics.selection()
                EditorialMotion.perform(EditorialMotion.tactilePress, reduceMotion: reduceMotion) {
                    if let actionRouter {
                        actionRouter.toggleSectionCompleted(chapterId: chapterId, sectionId: sectionId)
                    } else {
                        let outcome = store.toggleSectionCompletedAndSyncDaily(
                            chapterId: chapterId,
                            sectionId: sectionId,
                            allSectionIds: []
                        )
                        if outcome.isNowCompleted {
                            store.showHud(
                                icon: "checkmark.circle.fill",
                                message: CompanionVoice.sectionCheckedToast(key: "\(chapterId)::\(sectionId)"),
                                badge: "已同步",
                                tone: .jade
                            )
                        }
                    }
                }
            } label: {
                Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 19, weight: isChecked ? .semibold : .regular))
                    .foregroundStyle(isChecked ? palette.jade : palette.mutedInk.opacity(0.65))
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffectsRemoved(reduceMotion)
                    .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
            .accessibilityLabel(isChecked ? "取消\(accessibilityTitle)已完成标记" : "标记\(accessibilityTitle)已完成")
            .accessibilityValue(isChecked ? "已完成" : "未完成")
            .accessibilityAddTraits(isChecked ? .isSelected : [])
        }
    }
}

/// Compact-only soft-wrap / single-line toggle pill matching `CodePlateView` & `HeroDeclarationPlate`.
private struct MonographCompactWrapTogglePill: View {
    @Binding var forceSingleLine: Bool
    let fontScale: ReaderFontScale

    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isWrapped: Bool { !forceSingleLine }

    var body: some View {
        Button {
            ReaderInteractiveTapGate.markHandled()
            StudioHaptics.selection()
            EditorialMotion.perform(EditorialMotion.quick, reduceMotion: reduceMotion) {
                forceSingleLine.toggle()
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: isWrapped ? "text.alignleft" : "arrow.left.and.right")
                    .font(.system(size: 10, weight: .semibold))
                    .accessibilityHidden(true)
                Text(isWrapped ? "已换行" : "单行")
                    .font(EditorialFonts.scaled(11, weight: .semibold, scale: fontScale))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .foregroundStyle(isWrapped ? palette.accent : palette.secondaryInk)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(
                Capsule(style: .continuous)
                    .fill(isWrapped ? palette.accentTint : palette.linen)
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(
                        isWrapped ? palette.accent.opacity(0.32) : palette.hairline,
                        lineWidth: 0.6
                    )
            )
            .frame(minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
        .accessibilityLabel(isWrapped ? "切换代码换行方式，当前已换行" : "切换代码换行方式，当前单行滚动")
    }
}

/// Compact-aware code surface: renders soft-wrapped syntax-highlighted `Text` inside phone width by default
/// so long Haskell lines NEVER clip on 375–402pt iPhone; falls back to horizontal scroll (`MonographCodeSurfaceRepresentable`)
/// only when `forceSingleLine == true` on compact, while preserving 100% of the 120fps pre-rasterized surface on iPad Regular.
private struct MonographAdaptiveCodeSurface: View {
    let surface: PreparedCodeSurface
    let palette: EditorialPalette
    let forceSingleLine: Bool
    private let wrappedHighlighted: AttributedString

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    init(
        surface: PreparedCodeSurface,
        palette: EditorialPalette,
        forceSingleLine: Bool = false
    ) {
        self.surface = surface
        self.palette = palette
        self.forceSingleLine = forceSingleLine
        self.wrappedHighlighted = surface.isSyntaxHighlighted
            ? HaskellSyntaxHighlighter.highlight(surface.rawCode)
            : AttributedString(surface.rawCode)
    }

    var body: some View {
        if horizontalSizeClass == .compact && !forceSingleLine {
            HStack(alignment: .top, spacing: 0) {
                if surface.showsLeftRail {
                    Capsule(style: .continuous)
                        .fill(palette.subtleCodeRail)
                        .frame(width: 2.5)
                        .padding(.leading, 5)
                        .padding(.vertical, 10)
                        .accessibilityHidden(true)
                }

                Text(wrappedHighlighted)
                    .font(.system(size: surface.fontSize, weight: .regular, design: .monospaced))
                    .foregroundStyle(palette.codeInk)
                    .lineSpacing(surface.lineSpacing)
                    .lineLimit(nil)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .padding(.leading, surface.showsLeftRail ? max(11, surface.leadingPadding) : surface.leadingPadding)
                    .padding(.trailing, max(12, surface.trailingPadding))
                    .padding(.top, surface.topPadding)
                    .padding(.bottom, surface.bottomPadding)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            MonographCodeSurfaceRepresentable(surface: surface)
                .equatable()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct MonographSectionHeadingLeaf: View, Equatable {
    let chapterId: Int
    let heading: PreparedSectionHeading
    let fontScale: ReaderFontScale
    let palette: EditorialPalette
    let highlightState: ReaderSectionHighlightState
    let actionRouter: ReaderBlockActionRouter?

    init(
        chapterId: Int = 0,
        heading: PreparedSectionHeading,
        fontScale: ReaderFontScale,
        palette: EditorialPalette,
        highlightState: ReaderSectionHighlightState,
        actionRouter: ReaderBlockActionRouter? = nil
    ) {
        self.chapterId = chapterId
        self.heading = heading
        self.fontScale = fontScale
        self.palette = palette
        self.highlightState = highlightState
        self.actionRouter = actionRouter
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.chapterId == rhs.chapterId
            && lhs.heading == rhs.heading
            && lhs.fontScale == rhs.fontScale
            && lhs.palette == rhs.palette
            && lhs.highlightState === rhs.highlightState
            && lhs.actionRouter === rhs.actionRouter
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                Text(heading.indexLabel)
                    .font(EditorialFonts.scaledCode(12.5, weight: .bold, scale: fontScale).monospacedDigit())
                    .tracking(0.6)
                    .foregroundStyle(palette.accent)
                    .accessibilityHidden(true)

                ZStack(alignment: .leading) {
                    HStack(spacing: 0) {
                        Rectangle()
                            .fill(palette.accent.opacity(palette.isHighContrast ? 0.95 : 0.72))
                            .frame(width: 22, height: 1.5)

                        Rectangle()
                            .fill(palette.structuralRule)
                            .frame(height: palette.isHighContrast ? 1.0 : 0.5)
                    }

                    MonographSectionHighlightBarLeaf(
                        sectionId: heading.sectionId,
                        accent: palette.accent,
                        highlightState: highlightState
                    )
                }
                .accessibilityHidden(true)

                MonographSectionChecklistButton(
                    chapterId: chapterId,
                    sectionId: heading.sectionId,
                    accessibilityTitle: "第 \(heading.indexLabel) 节",
                    actionRouter: actionRouter
                )
            }

            MonographProseSurfaceRepresentable(surface: heading.headingSurface)
                .equatable()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct MonographLeadParagraphLeaf: View, Equatable {
    let surface: PreparedProseSurface

    var body: some View {
        MonographProseSurfaceRepresentable(surface: surface)
            .equatable()
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct MonographBodyParagraphLeaf: View, Equatable {
    let surface: PreparedProseSurface

    var body: some View {
        MonographProseSurfaceRepresentable(surface: surface)
            .equatable()
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct MonographKeyPointsHighlightPill: View {
    let activeHighlights: Int
    let fontScale: ReaderFontScale
    let archival: ArchivalHighlightStyle

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "highlighter")
                .font(.system(size: 10, weight: .semibold))
                .accessibilityHidden(true)
            Text("已高亮 \(activeHighlights) 条")
                .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
        }
        .foregroundStyle(archival.icon)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(archival.wash, in: Capsule())
    }
}

/// Apple Books archival-highlightable Key Points card (warm amber-gold per-item highlight isolation).
struct MonographKeyPointsView: View {
    let points: PreparedKeyPoints
    let fontScale: ReaderFontScale

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette

    init(
        points: PreparedKeyPoints,
        fontScale: ReaderFontScale
    ) {
        self.points = points
        self.fontScale = fontScale
    }

    private var highlightedCount: Int {
        points.items.reduce(0) { $0 + (store.isHighlighted($1.id) ? 1 : 0) }
    }

    var body: some View {
        let archival = ArchivalHighlightStyle.resolve(for: palette)
        let activeHighlights = highlightedCount

        HStack(alignment: .top, spacing: 0) {
            Capsule(style: .continuous)
                .fill(activeHighlights > 0 ? archival.rail : palette.structuralRule)
                .frame(width: 2.5)
                .padding(.leading, 6)
                .padding(.vertical, 10)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 6) {
                    Image(systemName: "bookmark.fill")
                        .font(.caption2)
                        .foregroundStyle(palette.secondaryInk)
                        .accessibilityHidden(true)

                    Text("核心要点")
                        .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                        .foregroundStyle(palette.ink)

                    Spacer(minLength: 8)

                    if activeHighlights > 0 {
                        MonographKeyPointsHighlightPill(
                            activeHighlights: activeHighlights,
                            fontScale: fontScale,
                            archival: archival
                        )
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    ForEach(points.items) { item in
                        MonographKeyPointRow(
                            item: item,
                            fontScale: fontScale,
                            palette: palette,
                            archival: archival
                        )
                    }
                }
            }
            .padding(.leading, 12)
            .padding(.trailing, 18)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .fill(palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
    }
}

struct MonographKeyPointRow: View {
    let item: PreparedKeyPointItem
    let fontScale: ReaderFontScale
    let palette: EditorialPalette
    let archival: ArchivalHighlightStyle

    @Environment(AppStateStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isHighlighted = store.isHighlighted(item.id)

        HStack(alignment: .top, spacing: 10) {
            if isHighlighted {
                Capsule(style: .continuous)
                    .fill(archival.rail)
                    .frame(width: 2.5)
                    .padding(.vertical, 2)
                    .accessibilityHidden(true)
            }

            HStack(alignment: .top, spacing: 11) {
                Text(item.indexLabel)
                    .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(isHighlighted ? archival.icon : palette.accent)
                    .frame(minWidth: 18, alignment: .leading)
                    .padding(.top, 3)
                    .accessibilityHidden(true)

                if !isHighlighted {
                    MonographProseSurfaceRepresentable(surface: item.surface)
                        .equatable()
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Text(item.text)
                        .font(EditorialFonts.scaled(16, scale: fontScale))
                        .foregroundStyle(palette.ink)
                        .lineSpacing(7 * fontScale.scaleMultiplier)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            Button {
                ReaderInteractiveTapGate.markHandled()
                StudioHaptics.tap()
                EditorialMotion.perform(EditorialMotion.heroMorph, reduceMotion: reduceMotion) {
                    store.toggleHighlight(item.id)
                }
            } label: {
                Image(systemName: isHighlighted ? "checkmark.circle.fill" : "highlighter")
                    .font(.system(size: 13, weight: isHighlighted ? .semibold : .regular))
                    .foregroundStyle(isHighlighted ? archival.icon : palette.mutedInk)
                    .frame(width: 30, height: 30)
                    .background {
                        if isHighlighted {
                            RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                .fill(archival.wash)
                        }
                    }
                    .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
            .accessibilityLabel(isHighlighted ? "取消高亮要点 \(item.indexLabel)" : "高亮要点 \(item.indexLabel)")
            .accessibilityAddTraits(isHighlighted ? .isSelected : [])
        }
        .padding(.horizontal, 8)
        .padding(.vertical, isHighlighted ? 8 : 4)
        .background {
            if isHighlighted {
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(archival.wash)
            }
        }
        .overlay {
            if isHighlighted {
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .strokeBorder(archival.border, lineWidth: 0.6)
            }
        }
    }
}

struct MonographCodePlateLeaf: View, Equatable {
    let plate: PreparedCodePlate
    let fontScale: ReaderFontScale
    let isWideDetail: Bool
    let palette: EditorialPalette
    var actionRouter: ReaderBlockActionRouter? = nil

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var forceSingleLine: Bool = false

    init(
        plate: PreparedCodePlate,
        fontScale: ReaderFontScale,
        isWideDetail: Bool,
        palette: EditorialPalette,
        actionRouter: ReaderBlockActionRouter? = nil
    ) {
        self.plate = plate
        self.fontScale = fontScale
        self.isWideDetail = isWideDetail
        self.palette = palette
        self.actionRouter = actionRouter
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.plate == rhs.plate
            && lhs.fontScale == rhs.fontScale
            && lhs.isWideDetail == rhs.isWideDetail
            && lhs.palette == rhs.palette
            && lhs.actionRouter === rhs.actionRouter
    }

    var body: some View {
        let resolvedTypeQuery: String? = (actionRouter != nil) ? plate.typeQuery : nil
        let isCompactWidth = horizontalSizeClass == .compact
        let cornerRadius = StudioRadius.md

        VStack(alignment: .leading, spacing: 0) {
            if plate.title != nil || resolvedTypeQuery != nil || isCompactWidth {
                HStack(spacing: 8) {
                    if let title = plate.title {
                        Text(title)
                            .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .lineLimit(1)
                    } else if isCompactWidth {
                        Text("Haskell")
                            .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                            .foregroundStyle(palette.codeMuted)
                    }

                    Spacer(minLength: 8)

                    if let query = resolvedTypeQuery, let actionRouter {
                        Button {
                            StudioHaptics.selection()
                            actionRouter.lookupTypeQuery(query)
                        } label: {
                            Text("λ 类型查询")
                                .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale))
                                .foregroundStyle(palette.accent)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(palette.accentTint, in: Capsule())
                                .overlay(
                                    Capsule()
                                        .strokeBorder(palette.accent.opacity(0.28), lineWidth: 0.6)
                                )
                                .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(StudioLiteTactileButtonStyle())
                        .accessibilityLabel("在 Hackage 中查询 \(query) 的类型签名")
                        .accessibilityHint("轻点跳转至 Hackage 速查对应签名")
                    }

                    if isCompactWidth {
                        MonographCompactWrapTogglePill(
                            forceSingleLine: $forceSingleLine,
                            fontScale: fontScale
                        )
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, (resolvedTypeQuery != nil || isCompactWidth) ? 3 : 10)
                .background(palette.codeHeader)

                Rectangle()
                    .fill(palette.hairline)
                    .frame(height: 0.5)
                    .accessibilityHidden(true)
            }

            // Soft-wraps inside phone width by default on compact iPhone; 120fps pre-rasterized surface on iPad Regular & single-line fallback
            MonographAdaptiveCodeSurface(
                surface: plate.codeSurface,
                palette: palette,
                forceSingleLine: forceSingleLine
            )

            if plate.outputSurface != nil || plate.description != nil {
                Rectangle()
                    .fill(palette.hairline)
                    .frame(height: 0.5)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 7) {
                    if let outputSurface = plate.outputSurface {
                        HStack(alignment: .top, spacing: 10) {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.turn.down.right")
                                    .font(.caption2.weight(.semibold))
                                    .accessibilityHidden(true)
                                Text("输出")
                                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                            }
                            .foregroundStyle(palette.jade)
                            .padding(.top, 2)

                            MonographAdaptiveCodeSurface(
                                surface: outputSurface,
                                palette: palette,
                                forceSingleLine: forceSingleLine
                            )
                        }
                    }

                    if let descSurface = plate.descriptionSurface {
                        MonographProseSurfaceRepresentable(surface: descSurface)
                            .equatable()
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else if let desc = plate.description {
                        Text(desc)
                            .font(EditorialFonts.scaledFootnote(fontScale))
                            .foregroundStyle(palette.codeMuted)
                            .lineSpacing(4.5 * fontScale.scaleMultiplier)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.codeHeader)
            }
        }
        .background(palette.codeWell)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
        )
        .studioTopHighlight(cornerRadius: cornerRadius, palette: palette)
    }
}

struct MonographContrastPaneLeaf: View {
    let label: String
    let icon: String
    let surface: PreparedCodeSurface
    let accent: Color
    let fontScale: ReaderFontScale
    let palette: EditorialPalette

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var forceSingleLine: Bool = false

    init(
        label: String,
        icon: String,
        surface: PreparedCodeSurface,
        accent: Color,
        fontScale: ReaderFontScale,
        palette: EditorialPalette
    ) {
        self.label = label
        self.icon = icon
        self.surface = surface
        self.accent = accent
        self.fontScale = fontScale
        self.palette = palette
    }

    var body: some View {
        let isCompactWidth = horizontalSizeClass == .compact

        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: isCompactWidth ? 3 : 7) {
                Capsule(style: .continuous)
                    .fill(accent)
                    .frame(height: 2.5)
                    .padding(.horizontal, 10)
                    .padding(.top, 3)
                    .accessibilityHidden(true)

                HStack(spacing: 6) {
                    Image(systemName: icon)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(accent)
                        .accessibilityHidden(true)

                    Text(label)
                        .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                        .foregroundStyle(accent)

                    Spacer(minLength: 4)

                    if isCompactWidth {
                        MonographCompactWrapTogglePill(
                            forceSingleLine: $forceSingleLine,
                            fontScale: fontScale
                        )
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, isCompactWidth ? 3 : 9)
            }
            .background(palette.codeHeader)

            Rectangle()
                .fill(palette.hairline)
                .frame(height: 0.5)
                .accessibilityHidden(true)

            MonographAdaptiveCodeSurface(
                surface: surface,
                palette: palette,
                forceSingleLine: forceSingleLine
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.codeWell)
        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
    }
}

struct MonographContrastLeaf: View, Equatable {
    let contrast: PreparedContrast
    let fontScale: ReaderFontScale
    let isWideDetail: Bool
    let palette: EditorialPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Rectangle()
                .fill(palette.structuralRule)
                .frame(height: palette.isHighContrast ? 1.0 : 0.5)
                .accessibilityHidden(true)

            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("范式对照")
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(palette.linen, in: Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(palette.hairline, lineWidth: 0.5)
                    )

                Text(contrast.title)
                    .font(EditorialFonts.scaledCardTitle(fontScale))
                    .foregroundStyle(palette.ink)
            }

            if isWideDetail {
                HStack(alignment: .top, spacing: 14) {
                    MonographContrastPaneLeaf(
                        label: contrast.imperativeLabel,
                        icon: "arrow.triangle.2.circlepath",
                        surface: contrast.imperativeSurface,
                        accent: palette.vermilion,
                        fontScale: fontScale,
                        palette: palette
                    )
                    MonographContrastPaneLeaf(
                        label: "Haskell 纯函数式",
                        icon: "checkmark.seal.fill",
                        surface: contrast.haskellSurface,
                        accent: palette.jade,
                        fontScale: fontScale,
                        palette: palette
                    )
                }
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    MonographContrastPaneLeaf(
                        label: contrast.imperativeLabel,
                        icon: "arrow.triangle.2.circlepath",
                        surface: contrast.imperativeSurface,
                        accent: palette.vermilion,
                        fontScale: fontScale,
                        palette: palette
                    )
                    MonographContrastPaneLeaf(
                        label: "Haskell 纯函数式",
                        icon: "checkmark.seal.fill",
                        surface: contrast.haskellSurface,
                        accent: palette.jade,
                        fontScale: fontScale,
                        palette: palette
                    )
                }
            }

            MonographProseSurfaceRepresentable(surface: contrast.insightSurface)
                .equatable()
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 14)
                .overlay(alignment: .leading) {
                    Rectangle()
                        .fill(palette.structuralRule)
                        .frame(width: 2)
                        .accessibilityHidden(true)
                }
                .padding(.vertical, 2)

            Rectangle()
                .fill(palette.hairline)
                .frame(height: palette.isHighContrast ? 1.0 : 0.5)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 4)
    }
}

struct MonographDerivationHeaderLeaf: View, Equatable {
    let header: PreparedDerivationHeader
    let fontScale: ReaderFontScale
    let palette: EditorialPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Rectangle()
                .fill(palette.structuralRule)
                .frame(height: palette.isHighContrast ? 1.0 : 0.5)
                .accessibilityHidden(true)

            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("等式推导")
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(palette.linen, in: Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(palette.hairline, lineWidth: 0.5)
                    )

                Text(header.title)
                    .font(EditorialFonts.scaledCardTitle(fontScale))
                    .foregroundStyle(palette.ink)
            }
        }
        .padding(.top, 4)
    }
}

struct MonographDerivationStepLeaf: View, Equatable {
    let step: PreparedDerivationStepRow
    let fontScale: ReaderFontScale
    let isWideDetail: Bool
    let palette: EditorialPalette

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var forceSingleLine: Bool = false

    init(
        step: PreparedDerivationStepRow,
        fontScale: ReaderFontScale,
        isWideDetail: Bool,
        palette: EditorialPalette
    ) {
        self.step = step
        self.fontScale = fontScale
        self.isWideDetail = isWideDetail
        self.palette = palette
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.step == rhs.step
            && lhs.fontScale == rhs.fontScale
            && lhs.isWideDetail == rhs.isWideDetail
            && lhs.palette == rhs.palette
    }

    var body: some View {
        let isCompactWidth = horizontalSizeClass == .compact
        let showCompactWrapToggle = isCompactWidth && step.expressionSurface.maxVisualColumns >= 34

        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 14) {
                // Sculptural proof timeline rail
                VStack(spacing: 4) {
                    Text(step.indexLabel)
                        .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(step.isLast ? palette.jade : palette.secondaryInk)
                        .frame(minWidth: 24, alignment: .center)
                        .padding(.top, 10)

                    if !step.isLast {
                        Rectangle()
                            .fill(palette.hairline)
                            .frame(width: 1)
                            .frame(maxHeight: .infinity)
                            .padding(.bottom, 4)
                    }
                }
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 7) {
                    VStack(alignment: .leading, spacing: 0) {
                        if showCompactWrapToggle {
                            HStack(spacing: 6) {
                                Text("推演式")
                                    .font(EditorialFonts.scaledCode(10.5, weight: .medium, scale: fontScale))
                                    .foregroundStyle(palette.codeMuted)
                                Spacer(minLength: 4)
                                MonographCompactWrapTogglePill(
                                    forceSingleLine: $forceSingleLine,
                                    fontScale: fontScale
                                )
                            }
                            .padding(.horizontal, 10)
                            .background(palette.codeHeader.opacity(0.75))

                            Rectangle()
                                .fill(palette.hairline)
                                .frame(height: 0.5)
                                .accessibilityHidden(true)
                        }

                        HStack(alignment: .top, spacing: 0) {
                            Capsule(style: .continuous)
                                .fill(step.isLast ? palette.jade : palette.structuralRule)
                                .frame(width: 2.5)
                                .padding(.leading, 6)
                                .padding(.vertical, 7)
                                .accessibilityHidden(true)

                            MonographAdaptiveCodeSurface(
                                surface: step.expressionSurface,
                                palette: palette,
                                forceSingleLine: forceSingleLine
                            )
                        }
                    }
                    .background(palette.codeWell)
                    .clipShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                            .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
                    )

                    MonographProseSurfaceRepresentable(surface: step.noteSurface)
                        .equatable()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, 2)
                }
                .padding(.bottom, step.isLast ? 0 : 16)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("第 \(step.indexLabel) 步：\(step.rawExpression)，说明：\(step.rawNote)")

            if step.isLast {
                Rectangle()
                    .fill(palette.hairline)
                    .frame(height: palette.isHighContrast ? 1.0 : 0.5)
                    .padding(.top, 18)
                    .padding(.bottom, 4)
                    .accessibilityHidden(true)
            }
        }
    }
}

struct MonographPitfallCodeStripLeaf: View {
    let label: String
    let surface: PreparedCodeSurface
    let isWrong: Bool
    let fontScale: ReaderFontScale
    let palette: EditorialPalette

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var forceSingleLine: Bool = false

    init(
        label: String,
        surface: PreparedCodeSurface,
        isWrong: Bool,
        fontScale: ReaderFontScale,
        palette: EditorialPalette
    ) {
        self.label = label
        self.surface = surface
        self.isWrong = isWrong
        self.fontScale = fontScale
        self.palette = palette
    }

    var body: some View {
        let tone = isWrong ? palette.vermilion : palette.jade
        let isCompactWidth = horizontalSizeClass == .compact

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                Image(systemName: isWrong ? "xmark.circle.fill" : "checkmark.circle.fill")
                    .font(.caption)
                    .accessibilityHidden(true)
                Text(label)
                    .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale))

                Spacer(minLength: 4)

                if isCompactWidth {
                    MonographCompactWrapTogglePill(
                        forceSingleLine: $forceSingleLine,
                        fontScale: fontScale
                    )
                }
            }
            .foregroundStyle(tone)

            MonographAdaptiveCodeSurface(
                surface: surface,
                palette: palette,
                forceSingleLine: forceSingleLine
            )
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(palette.codeWell)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.5)
        )
    }
}

struct MonographPitfallLeaf: View, Equatable {
    let pitfall: PreparedPitfall
    let fontScale: ReaderFontScale
    let isWideDetail: Bool
    let palette: EditorialPalette

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Capsule(style: .continuous)
                .fill(palette.vermilion)
                .frame(width: 3)
                .padding(.leading, 6)
                .padding(.vertical, 12)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    HStack(spacing: 4) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption2)
                            .accessibilityHidden(true)
                        Text("易错点")
                            .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    }
                    .foregroundStyle(palette.vermilion)

                    Text(pitfall.title)
                        .font(EditorialFonts.scaledCardTitle(fontScale))
                        .foregroundStyle(palette.ink)
                }

                MonographProseSurfaceRepresentable(surface: pitfall.bodySurface)
                    .equatable()
                    .frame(maxWidth: .infinity, alignment: .leading)

                if pitfall.wrongSurface != nil || pitfall.rightSurface != nil {
                    if isWideDetail, let wrong = pitfall.wrongSurface, let right = pitfall.rightSurface {
                        HStack(alignment: .top, spacing: 12) {
                            MonographPitfallCodeStripLeaf(label: "常见误写", surface: wrong, isWrong: true, fontScale: fontScale, palette: palette)
                            MonographPitfallCodeStripLeaf(label: "地道写法", surface: right, isWrong: false, fontScale: fontScale, palette: palette)
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 10) {
                            if let wrong = pitfall.wrongSurface {
                                MonographPitfallCodeStripLeaf(label: "常见误写", surface: wrong, isWrong: true, fontScale: fontScale, palette: palette)
                            }
                            if let right = pitfall.rightSurface {
                                MonographPitfallCodeStripLeaf(label: "地道写法", surface: right, isWrong: false, fontScale: fontScale, palette: palette)
                            }
                        }
                    }
                }
            }
            .padding(.leading, 14)
            .padding(.trailing, 20)
            .padding(.vertical, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(
            // Adaptive opaque paper-vermilion wash eliminates offscreen alpha compositing & dark-mode body diff on A10X
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .fill(palette.pitfallBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(palette.vermilion.opacity(palette.isHighContrast ? 0.50 : 0.22), lineWidth: palette.isHighContrast ? 1.25 : 0.5)
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
    }
}

struct MonographReductionBridgeView: View {
    let handoff: PreparedReductionHandoff
    let fontScale: ReaderFontScale
    let isWideDetail: Bool

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var isNextStepSkipped: Bool = false

    init(
        handoff: PreparedReductionHandoff,
        fontScale: ReaderFontScale,
        isWideDetail: Bool
    ) {
        self.handoff = handoff
        self.fontScale = fontScale
        self.isWideDetail = isWideDetail
    }

    var body: some View {
        if horizontalSizeClass == .compact {
            if isNextStepSkipped {
                HStack(spacing: 10) {
                    Image(systemName: "arrow.triangle.branch")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.mutedInk)
                        .accessibilityHidden(true)

                    Text("归约推演：\(handoff.rawTitle)")
                        .font(EditorialFonts.scaledFootnote(fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .lineLimit(1)

                    Spacer(minLength: 6)

                    Button("展开") {
                        ReaderInteractiveTapGate.markHandled()
                        StudioHaptics.selection()
                        EditorialMotion.perform(EditorialMotion.quick, reduceMotion: reduceMotion) {
                            isNextStepSkipped = false
                        }
                    }
                    .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.accent)
                    .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                }
                .padding(.horizontal, 14)
                .background(palette.folio, in: RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                        .strokeBorder(palette.hairline, lineWidth: 0.5)
                )
            } else {
                let subtitleText: String = {
                    if let tagline = handoff.tagline {
                        let raw = String(tagline.characters).trimmingCharacters(in: .whitespacesAndNewlines)
                        if !raw.isEmpty { return raw }
                    }
                    return handoff.totalSteps > 0
                        ? "共 \(handoff.totalSteps) 步归约展开，可在归约实验台逐步单步推演。"
                        : "在归约步进实验台单步观察求值过程。"
                }()

                VStack(alignment: .leading, spacing: 10) {
                    CompactNextStepTaskCard(
                        eyebrow: handoff.totalSteps > 0 ? "归约推演 · \(handoff.totalSteps) 步展开" : "归约推演",
                        title: handoff.rawTitle,
                        subtitle: subtitleText,
                        iconKind: .reduction,
                        primaryTitle: "走，去归约台拆一拆",
                        skipTitle: "先接着往下读",
                        onPrimary: {
                            ReaderInteractiveTapGate.markHandled()
                            store.jumpToReduction(handoff.scenarioId)
                        },
                        onSkip: {
                            ReaderInteractiveTapGate.markHandled()
                            EditorialMotion.perform(EditorialMotion.quick, reduceMotion: reduceMotion) {
                                isNextStepSkipped = true
                            }
                        }
                    )

                    if let exprSurface = handoff.expressionSurface {
                        MonographAdaptiveCodeSurface(
                            surface: exprSurface,
                            palette: palette,
                            forceSingleLine: false
                        )
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .fill(palette.codeWell)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .strokeBorder(palette.hairline, lineWidth: 0.5)
                        )
                    }
                }
            }
        } else {
            regularReductionBridgeCard
        }
    }

    private var regularReductionBridgeCard: some View {
        HStack(alignment: .top, spacing: 0) {
            Capsule(style: .continuous)
                .fill(palette.accent)
                .frame(width: 2.5)
                .padding(.leading, 6)
                .padding(.vertical, 12)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.triangle.branch")
                            .font(.caption2.weight(.semibold))
                            .accessibilityHidden(true)
                        Text("归约推演")
                            .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    }
                    .foregroundStyle(palette.accent)

                    Spacer(minLength: 8)

                    if handoff.totalSteps > 0 {
                        Text("\(handoff.totalSteps) 步展开")
                            .font(EditorialFonts.scaledCode(12, scale: fontScale).monospacedDigit())
                            .foregroundStyle(palette.mutedInk)
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(handoff.title)
                        .font(EditorialFonts.scaledCardTitle(fontScale))
                        .foregroundStyle(palette.ink)

                    if let tagline = handoff.tagline {
                        Text(tagline)
                            .font(EditorialFonts.scaledCaption(fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .lineSpacing(5 * fontScale.scaleMultiplier)
                    }
                }

                if let exprSurface = handoff.expressionSurface {
                    MonographCodeSurfaceRepresentable(surface: exprSurface)
                        .equatable()
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .fill(palette.codeWell)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .strokeBorder(palette.hairline, lineWidth: 0.5)
                        )
                }

                HStack {
                    Spacer()
                    StudioCrossLinkPill(
                        destination: .reduction,
                        title: "步进推演",
                        prominence: .primary,
                        reduceMotion: reduceMotion
                    ) {
                        ReaderInteractiveTapGate.markHandled()
                        store.jumpToReduction(handoff.scenarioId)
                    }
                    .accessibilityLabel("在归约步进实验台推演 \(handoff.rawTitle)")
                }
            }
            .padding(.leading, 14)
            .padding(.trailing, 20)
            .padding(.vertical, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .fill(palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
    }
}

struct MonographPlaygroundBridgeView: View {
    let bridge: PreparedPlaygroundBridge
    let fontScale: ReaderFontScale
    let isWideDetail: Bool

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    @State private var isNextStepSkipped: Bool = false

    init(
        bridge: PreparedPlaygroundBridge,
        fontScale: ReaderFontScale,
        isWideDetail: Bool
    ) {
        self.bridge = bridge
        self.fontScale = fontScale
        self.isWideDetail = isWideDetail
    }

    private var effectiveIsDark: Bool {
        colorScheme == .dark || palette.isDark
    }

    var body: some View {
        if horizontalSizeClass == .compact {
            if isNextStepSkipped {
                HStack(spacing: 10) {
                    DuolingoTactileIconView(
                        kind: .workshop,
                        isActive: false,
                        isDark: effectiveIsDark,
                        size: 22
                    )

                    Text("交互工坊：\(bridge.title)")
                        .font(EditorialFonts.scaledFootnote(fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .lineLimit(1)

                    Spacer(minLength: 6)

                    Button("展开") {
                        ReaderInteractiveTapGate.markHandled()
                        StudioHaptics.selection()
                        EditorialMotion.perform(EditorialMotion.quick, reduceMotion: reduceMotion) {
                            isNextStepSkipped = false
                        }
                    }
                    .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.accent)
                    .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                }
                .padding(.horizontal, 14)
                .background(palette.folio, in: RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                        .strokeBorder(palette.hairline, lineWidth: 0.5)
                )
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    CompactNextStepTaskCard(
                        eyebrow: bridge.badgeText,
                        title: bridge.title,
                        subtitle: bridge.description,
                        iconKind: .workshop,
                        primaryTitle: bridge.ctaLabel,
                        skipTitle: "先接着往下读",
                        onPrimary: {
                            ReaderInteractiveTapGate.markHandled()
                            EditorialMotion.perform(EditorialMotion.smooth, reduceMotion: reduceMotion) {
                                store.jumpToPlayground(bridge.kind)
                            }
                        },
                        onSkip: {
                            ReaderInteractiveTapGate.markHandled()
                            EditorialMotion.perform(EditorialMotion.quick, reduceMotion: reduceMotion) {
                                isNextStepSkipped = true
                            }
                        }
                    )

                    expressionPreviewPlate(allowWrap: true)
                }
            }
        } else {
            regularPlaygroundBridgeCard
        }
    }

    private var regularPlaygroundBridgeCard: some View {
        let workshopAccent = DuolingoTactileIconKind.workshop.foregroundAccent(isDark: effectiveIsDark)

        return HStack(alignment: .top, spacing: 0) {
            Capsule(style: .continuous)
                .fill(DuolingoTactileIconKind.workshop.faceColor)
                .frame(width: 3)
                .padding(.leading, 6)
                .padding(.vertical, 12)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center, spacing: 10) {
                    DuolingoTactileIconView(
                        kind: .workshop,
                        isActive: true,
                        isDark: effectiveIsDark,
                        size: 28
                    )

                    Text(bridge.badgeText)
                        .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(workshopAccent)

                    Spacer(minLength: 8)
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text(bridge.title)
                        .font(EditorialFonts.scaledCardTitle(fontScale))
                        .foregroundStyle(palette.ink)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(bridge.description)
                        .font(EditorialFonts.scaledCaption(fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .lineSpacing(4.5 * fontScale.scaleMultiplier)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if isWideDetail && fontScale.stepIndex < ReaderFontScale.large.stepIndex {
                    HStack(alignment: .center, spacing: 12) {
                        expressionPreviewPlate(allowWrap: false)
                        workshopCtaButton
                    }
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        expressionPreviewPlate(allowWrap: true)
                        HStack {
                            Spacer(minLength: 0)
                            workshopCtaButton
                        }
                    }
                }
            }
            .padding(.leading, 14)
            .padding(.trailing, 18)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .craftTactileCard(palette: palette, cornerRadius: StudioRadius.md)
    }

    private var workshopCtaButton: some View {
        Button {
            ReaderInteractiveTapGate.markHandled()
            StudioHaptics.tap()
            EditorialMotion.perform(EditorialMotion.smooth, reduceMotion: reduceMotion) {
                store.jumpToPlayground(bridge.kind)
            }
        } label: {
            HStack(spacing: 6) {
                Text(bridge.ctaLabel)
                    .font(
                        EditorialFonts.scaled(
                            13.5,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .bold, bold: .heavy),
                            scale: fontScale
                        )
                    )
                    .lineLimit(1)
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 11, weight: .bold))
                    .accessibilityHidden(true)
            }
            .fixedSize(horizontal: true, vertical: false)
        }
        .buttonStyle(DuolingoTactileButtonStyle(kind: .workshop, cornerRadius: 12, lipHeight: 3, compact: false))
        .hoverEffect(.highlight)
        .accessibilityLabel("\(bridge.title)。\(bridge.description)。\(bridge.ctaLabel)")
    }

    @ViewBuilder
    private func expressionPreviewPlate(allowWrap: Bool) -> some View {
        Group {
            if allowWrap {
                Text(bridge.highlightedSample)
                    .font(EditorialFonts.scaledCode(12.5, scale: fontScale))
                    .foregroundStyle(palette.codeInk)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(bridge.highlightedSample)
                    .font(EditorialFonts.scaledCode(12.5, scale: fontScale))
                    .foregroundStyle(palette.codeInk)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(palette.codeWell)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.5)
        )
    }
}

// MARK: - 3. Sculptural Chinese Division Headers & Appendix Leaves

struct MonographDivisionHeaderLeaf: View, Equatable {
    let chapterId: Int
    let anchorId: String
    let indexLabel: String
    let title: String
    let subtitle: String?
    let fontScale: ReaderFontScale
    let palette: EditorialPalette
    let actionRouter: ReaderBlockActionRouter?

    init(
        chapterId: Int = 0,
        anchorId: String = "",
        indexLabel: String,
        title: String,
        subtitle: String?,
        fontScale: ReaderFontScale,
        palette: EditorialPalette,
        actionRouter: ReaderBlockActionRouter? = nil
    ) {
        self.chapterId = chapterId
        self.anchorId = anchorId
        self.indexLabel = indexLabel
        self.title = title
        self.subtitle = subtitle
        self.fontScale = fontScale
        self.palette = palette
        self.actionRouter = actionRouter
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.chapterId == rhs.chapterId
            && lhs.anchorId == rhs.anchorId
            && lhs.indexLabel == rhs.indexLabel
            && lhs.title == rhs.title
            && lhs.subtitle == rhs.subtitle
            && lhs.fontScale == rhs.fontScale
            && lhs.palette == rhs.palette
            && lhs.actionRouter === rhs.actionRouter
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Rectangle()
                .fill(palette.structuralRule)
                .frame(height: palette.isHighContrast ? 1.0 : 0.5)
                .accessibilityHidden(true)

            HStack(alignment: .center, spacing: 12) {
                Text(indexLabel)
                    .font(EditorialFonts.scaled(13, weight: .semibold, design: .serif, scale: fontScale))
                    .foregroundStyle(palette.ink)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(palette.linen, in: RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                            .strokeBorder(palette.hairline, lineWidth: 0.5)
                    )
                    .accessibilityHidden(true)

                Text(title)
                    .font(EditorialFonts.scaledHeading(fontScale))
                    .foregroundStyle(palette.ink)
                    .accessibilityAddTraits(.isHeader)

                Spacer(minLength: 4)

                MonographSectionChecklistButton(
                    chapterId: chapterId,
                    sectionId: anchorId,
                    accessibilityTitle: title,
                    actionRouter: actionRouter
                )
            }

            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(EditorialFonts.scaledCaption(fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .lineSpacing(4 * fontScale.scaleMultiplier)
            }
        }
    }
}

struct MonographMinorSubheadingLeaf: View, Equatable {
    let title: String
    let fontScale: ReaderFontScale
    let palette: EditorialPalette

    var body: some View {
        HStack(spacing: 10) {
            Text(title)
                .font(EditorialFonts.scaledSubhead(fontScale))
                .foregroundStyle(palette.ink)
            Rectangle()
                .fill(palette.hairline)
                .frame(height: 0.5)
                .accessibilityHidden(true)
        }
    }
}

struct MonographCrossLinksView: View {
    let links: PreparedCrossLinks

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var isNextStepSkipped: Bool = false

    init(links: PreparedCrossLinks) {
        self.links = links
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if horizontalSizeClass == .compact && !isNextStepSkipped {
                compactFeaturedNextStepCard
            }

            if !links.reductions.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("归约步进")
                        .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                    EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 6) {
                        ForEach(links.reductions) { item in
                            StudioCrossLinkPill(
                                destination: .reduction,
                                title: item.label,
                                prominence: .subtle,
                                reduceMotion: reduceMotion,
                                tint: palette.accent
                            ) {
                                ReaderInteractiveTapGate.markHandled()
                                store.jumpToReduction(item.target)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            if !links.playgrounds.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("交互工坊")
                        .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                    EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 6) {
                        ForEach(links.playgrounds) { item in
                            StudioCrossLinkPill(
                                destination: .playground,
                                title: item.label,
                                prominence: .subtle,
                                reduceMotion: reduceMotion,
                                tint: palette.accent
                            ) {
                                ReaderInteractiveTapGate.markHandled()
                                store.jumpToPlayground(item.kind)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            if !links.typeclasses.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("类型类图谱")
                        .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                    EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 6) {
                        ForEach(links.typeclasses) { item in
                            StudioCrossLinkPill(
                                destination: .typeclass,
                                title: item.label,
                                prominence: .subtle,
                                reduceMotion: reduceMotion,
                                tint: palette.accent
                            ) {
                                ReaderInteractiveTapGate.markHandled()
                                store.jumpToTypeclass(item.target)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            if !links.hackageRefs.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Hackage 签名")
                        .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(links.hackageRefs) { item in
                                StudioCrossLinkPill(
                                    destination: .hackage,
                                    title: item.label,
                                    prominence: .subtle,
                                    reduceMotion: reduceMotion
                                ) {
                                    ReaderInteractiveTapGate.markHandled()
                                    store.jumpToHackageCurated(id: item.target)
                                }
                                .accessibilityLabel("在 Hackage 中查看 \(item.label) 签名")
                            }
                        }
                    }
                }
            }
        }
        .padding(.vertical, 6)
    }

    @ViewBuilder
    private var compactFeaturedNextStepCard: some View {
        if let firstTypeclass = links.typeclasses.first {
            CompactNextStepTaskCard(
                eyebrow: "延伸精读 · 类型类图谱",
                title: "在图谱中查看 \(firstTypeclass.label)",
                subtitle: "直观对照抽象层级、最小完备定义与代数定律。",
                iconKind: .graph,
                primaryTitle: "进图谱逛逛",
                skipTitle: "先接着往下读",
                onPrimary: {
                    ReaderInteractiveTapGate.markHandled()
                    store.jumpToTypeclass(firstTypeclass.target)
                },
                onSkip: {
                    ReaderInteractiveTapGate.markHandled()
                    EditorialMotion.perform(EditorialMotion.quick, reduceMotion: reduceMotion) {
                        isNextStepSkipped = true
                    }
                }
            )
        } else if let firstPlayground = links.playgrounds.first {
            CompactNextStepTaskCard(
                eyebrow: "延伸精读 · 交互工坊",
                title: firstPlayground.label,
                subtitle: "动手演练本章核心概念，实时观察求值与类型变化。",
                iconKind: .workshop,
                primaryTitle: "进工坊玩玩",
                skipTitle: "先接着往下读",
                onPrimary: {
                    ReaderInteractiveTapGate.markHandled()
                    store.jumpToPlayground(firstPlayground.kind)
                },
                onSkip: {
                    ReaderInteractiveTapGate.markHandled()
                    EditorialMotion.perform(EditorialMotion.quick, reduceMotion: reduceMotion) {
                        isNextStepSkipped = true
                    }
                }
            )
        } else if let firstReduction = links.reductions.first {
            CompactNextStepTaskCard(
                eyebrow: "延伸精读 · 归约推演",
                title: firstReduction.label,
                subtitle: "在归约实验台逐步拆解惰性求值与等式替换过程。",
                iconKind: .reduction,
                primaryTitle: "去归约台拆一拆",
                skipTitle: "先接着往下读",
                onPrimary: {
                    ReaderInteractiveTapGate.markHandled()
                    store.jumpToReduction(firstReduction.target)
                },
                onSkip: {
                    ReaderInteractiveTapGate.markHandled()
                    EditorialMotion.perform(EditorialMotion.quick, reduceMotion: reduceMotion) {
                        isNextStepSkipped = true
                    }
                }
            )
        }
    }
}

struct MonographGhcExtensionLeaf: View, Equatable {
    let ext: PreparedGhcExtension
    let fontScale: ReaderFontScale
    let isWideDetail: Bool
    let palette: EditorialPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(ext.name)
                    .font(EditorialFonts.scaledCardTitle(fontScale))
                    .foregroundStyle(palette.ink)

                Spacer(minLength: 4)

                Text("\(ext.status) · GHC \(ext.since)")
                    .font(EditorialFonts.scaledCode(12, scale: fontScale).monospacedDigit())
                    .foregroundStyle(ext.isDefault ? palette.jade : palette.mutedInk)
            }

            Text(ext.pragma)
                .font(EditorialFonts.scaledCodeCaption(fontScale))
                .foregroundStyle(palette.codeInk)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(palette.codeWell, in: RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                        .strokeBorder(palette.hairline, lineWidth: 0.5)
                )

            MonographProseSurfaceRepresentable(surface: ext.summarySurface)
                .equatable()
                .frame(maxWidth: .infinity, alignment: .leading)

            MonographCodePlateLeaf(plate: ext.example, fontScale: fontScale, isWideDetail: isWideDetail, palette: palette)
        }
        .padding(.bottom, 16)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(palette.hairline)
                .frame(height: 0.5)
                .accessibilityHidden(true)
        }
    }
}

struct MonographDeepInsightLeaf: View, Equatable {
    let insight: PreparedDeepInsight
    let fontScale: ReaderFontScale
    let isWideDetail: Bool
    let palette: EditorialPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                EditorialBadge(insight.tag, tone: .neutral)
                Text(insight.source)
                    .font(EditorialFonts.scaledFootnote(fontScale))
                    .foregroundStyle(palette.mutedInk)
                Spacer(minLength: 4)
            }

            Text(insight.title)
                .font(EditorialFonts.scaledCardTitle(fontScale))
                .foregroundStyle(palette.ink)

            MonographProseSurfaceRepresentable(surface: insight.bodySurface)
                .equatable()
                .frame(maxWidth: .infinity, alignment: .leading)

            if let code = insight.code {
                MonographCodePlateLeaf(plate: code, fontScale: fontScale, isWideDetail: isWideDetail, palette: palette)
                    .padding(.top, 2)
            }
        }
        .padding(.bottom, 18)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(palette.hairline)
                .frame(height: 0.5)
                .accessibilityHidden(true)
        }
    }
}

struct MonographPitfallSummaryLeaf: View, Equatable {
    let item: PreparedPitfallSummaryItem
    let fontScale: ReaderFontScale
    let palette: EditorialPalette

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Text(item.indexLabel)
                .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale).monospacedDigit())
                .foregroundStyle(palette.vermilion)
                .frame(minWidth: 22, alignment: .leading)
                .padding(.top, 2)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 5) {
                Text(item.title)
                    .font(EditorialFonts.scaledCardTitle(fontScale))
                    .foregroundStyle(palette.ink)

                MonographProseSurfaceRepresentable(surface: item.detailSurface)
                    .equatable()
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 10)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(palette.hairline)
                .frame(height: 0.5)
                .accessibilityHidden(true)
        }
    }
}

// MARK: - 4. Isolated Interactive Takeaways Checklist

struct MonographTakeawaysView: View {
    let takeaways: PreparedTakeaways
    let fontScale: ReaderFontScale

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        takeaways: PreparedTakeaways,
        fontScale: ReaderFontScale
    ) {
        self.takeaways = takeaways
        self.fontScale = fontScale
    }

    private func takeawayKey(for item: PreparedTakeawayItem) -> String {
        "\(takeaways.chapterId):\(item.index)"
    }

    var body: some View {
        let checkedCount = takeaways.items.reduce(0) { partial, item in
            partial + (store.isTakeawayChecked(takeawayKey(for: item)) ? 1 : 0)
        }

        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HairlineDivider(structural: true)

                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("悟")
                        .font(EditorialFonts.scaled(13, weight: .semibold, design: .serif, scale: fontScale))
                        .foregroundStyle(palette.ink)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(palette.linen, in: RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                .strokeBorder(palette.hairline, lineWidth: 0.5)
                        )
                        .accessibilityHidden(true)

                    Text("核心收获自检")
                        .font(EditorialFonts.scaledHeading(fontScale))
                        .foregroundStyle(palette.ink)

                    Spacer(minLength: 8)

                    Text("\(checkedCount) / \(takeaways.items.count)")
                        .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(checkedCount == takeaways.items.count ? palette.jade : palette.mutedInk)
                        .contentTransition(.numericText())
                        .animation(
                            EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                            value: checkedCount
                        )
                }
            }

            VStack(alignment: .leading, spacing: 0) {
                ForEach(takeaways.items) { item in
                    let key = takeawayKey(for: item)
                    let isChecked = store.isTakeawayChecked(key)

                    Button {
                        ReaderInteractiveTapGate.markHandled()
                        StudioHaptics.tap()
                        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                            store.toggleTakeaway(key)
                        }
                    } label: {
                        HStack(alignment: .top, spacing: 14) {
                            Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
                                .font(.body)
                                .foregroundStyle(isChecked ? palette.jade : palette.mutedInk)
                                .padding(.top, 3)
                                .accessibilityHidden(true)

                            if !isChecked {
                                MonographProseSurfaceRepresentable(surface: item.surface)
                                    .equatable()
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            } else {
                                Text(item.text)
                                    .font(EditorialFonts.readerBody(scale: fontScale))
                                    .foregroundStyle(palette.mutedInk)
                                    .strikethrough(true, color: palette.mutedInk)
                                    .lineSpacing(fontScale.lineSpacing - 1.5)
                            }

                            Spacer(minLength: 4)
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 14)
                        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion, pressedScale: 0.99, pressedOpacity: 0.90))
                    .accessibilityLabel("收获项 \(item.index + 1)：\(item.rawText)，\(isChecked ? "已勾选掌握" : "未勾选")")
                    .accessibilityAddTraits(isChecked ? .isSelected : [])

                    HairlineDivider()
                }
            }
        }
    }
}

// MARK: - 5. Brilliant.org Interwoven Active Checkpoints (Play First, Fail Safely, Then Explain)

/// Zero-`@Environment`, zero-`.animation` segmented progress track for scrolling Reader quiz rows.
struct ReaderSegmentedProgressStrip: View {
    let total: Int
    let completedIndices: Set<Int>
    let activeIndex: Int?
    let palette: EditorialPalette

    var body: some View {
        if total > 0 {
            HStack(spacing: total > 10 ? 3 : 4) {
                ForEach(0..<total, id: \.self) { index in
                    let isCompleted = completedIndices.contains(index)
                    let isActive = activeIndex == index
                    let fill: Color = isCompleted
                        ? palette.jade
                        : (isActive ? palette.accent.opacity(0.65) : palette.hairline)
                    Capsule(style: .continuous)
                        .fill(fill)
                        .frame(maxWidth: .infinity)
                        .frame(height: isActive ? 6 : 5)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("分段学习进度")
        }
    }
}

struct MonographQuizzesHeaderView: View {
    let header: PreparedQuizHeader

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    init(header: PreparedQuizHeader) {
        self.header = header
    }

    private var solvedIndices: Set<Int> {
        var result: Set<Int> = []
        for (idx, quizId) in header.chapterQuizIds.enumerated() {
            let expected = header.quizAnswerMap[quizId]
            if store.isCheckpointSolved(quizId) || (expected != nil && store.quizAnswers[quizId] == expected) {
                result.insert(idx)
            }
        }
        return result
    }

    var body: some View {
        let total = max(header.chapterQuizIds.count, header.quizAnswerMap.count)
        let solved = solvedIndices

        VStack(alignment: .leading, spacing: 12) {
            HairlineDivider(structural: true)

            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("测")
                    .font(EditorialFonts.scaled(13, weight: .semibold, design: .serif, scale: fontScale))
                    .foregroundStyle(palette.ink)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(palette.linen, in: RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                            .strokeBorder(palette.hairline, lineWidth: 0.5)
                    )
                    .accessibilityHidden(true)

                Text(header.hasInlinePreCheckpoint ? "终章精通检验" : "随堂概念检验")
                    .font(EditorialFonts.scaledHeading(fontScale))
                    .foregroundStyle(palette.ink)

                Spacer(minLength: 8)

                Text("已掌握 \(solved.count) / \(total)")
                    .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(solved.count == total ? palette.jade : palette.accent)
            }

            if horizontalSizeClass == .compact && total > 0 {
                DuolingoSpecularProgressBar(
                    progress: Double(solved.count) / Double(max(total, 1)),
                    fillColor: solved.count == total
                        ? palette.jade
                        : DuolingoTactileIconKind.reader.faceColor,
                    trackColor: palette.linen,
                    height: 7
                )
            } else {
                ReaderSegmentedProgressStrip(
                    total: total,
                    completedIndices: solved,
                    activeIndex: nil,
                    palette: palette
                )
            }
        }
    }
}

struct MonographQuizHeaderLeaf: View {
    let quiz: PreparedQuiz
    let solved: Bool
    let showSolveFlourish: Bool
    let lastAttemptWasWrong: Bool
    let solvedIndices: Set<Int>
    let totalCheckpoints: Int
    let fontScale: ReaderFontScale
    let palette: EditorialPalette
    let legibilityWeight: LegibilityWeight?

    var body: some View {
        let leadFg: Color = solved ? palette.jade : (quiz.isInlinePulse ? palette.accent : palette.ink)
        let leadBg: Color = solved ? palette.jadeTint : (quiz.isInlinePulse ? palette.accentTint : palette.linen)
        let leadBorder: Color = (quiz.isInlinePulse || solved) ? Color.clear : palette.hairline

        let showStatusPill = solved || lastAttemptWasWrong
        let statusIcon: String = solved ? "checkmark.seal.fill" : "lightbulb.fill"
        let statusLabel: String = solved ? "稳过" : "再试一发"
        let statusFg: Color = solved ? palette.jade : palette.vermilion
        let statusBg: Color = solved ? palette.jadeTint : palette.vermilionTint

        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 8) {
                HStack(spacing: 5) {
                    if quiz.isInlinePulse {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 10.5, weight: .semibold))
                            .accessibilityHidden(true)
                    }
                    Text(quiz.isInlinePulse ? "主动检查点" : "检查点")
                        .font(
                            EditorialFonts.scaled(
                                11.5,
                                weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                scale: fontScale
                            )
                        )
                }
                .foregroundStyle(leadFg)
                .padding(.horizontal, quiz.isInlinePulse ? 9 : 8)
                .padding(.vertical, quiz.isInlinePulse ? 4 : 3.5)
                .background(Capsule().fill(leadBg))
                .overlay(Capsule().strokeBorder(leadBorder, lineWidth: 0.5))

                Text("\(quiz.quizIndex + 1) / \(totalCheckpoints)")
                    .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.mutedInk)

                Spacer(minLength: 8)

                if showStatusPill {
                    HStack(spacing: 4) {
                        if solved && showSolveFlourish {
                            StudioVerificationLottieBadge(size: 26)
                                .frame(width: 18, height: 18)
                        } else {
                            Image(systemName: statusIcon)
                                .font(.caption2)
                                .accessibilityHidden(true)
                        }
                        Text(statusLabel)
                            .font(
                                lastAttemptWasWrong && !solved
                                    ? EditorialFonts.scaled(11, weight: .semibold, scale: fontScale)
                                    : EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale)
                            )
                    }
                    .foregroundStyle(statusFg)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(statusBg))
                }
            }

            ReaderSegmentedProgressStrip(
                total: totalCheckpoints,
                completedIndices: solvedIndices,
                activeIndex: quiz.quizIndex,
                palette: palette
            )
        }
    }
}

struct MonographQuizOptionRow: View {
    let option: PreparedQuizOption
    let solved: Bool
    let isOptionCorrect: Bool
    let wasTriedWrong: Bool
    let shakeTrigger: Int
    let fontScale: ReaderFontScale
    let palette: EditorialPalette
    let onTap: () -> Void

    var body: some View {
        let showAsMasteredCorrect = solved && isOptionCorrect
        let isDimmedAfterSolve = solved && !isOptionCorrect
        let strokeColor: Color = showAsMasteredCorrect
            ? palette.jade.opacity(0.75)
            : (wasTriedWrong ? palette.vermilion.opacity(0.55) : palette.hairline)
        let fillColor: Color = showAsMasteredCorrect
            ? palette.jadeTint
            : (wasTriedWrong ? palette.vermilionTint : palette.canvas)
        let badgeBg: Color = showAsMasteredCorrect
            ? palette.jade
            : (wasTriedWrong ? palette.vermilion : palette.linen)
        let badgeFg: Color = (showAsMasteredCorrect || wasTriedWrong)
            ? palette.accentForeground
            : palette.secondaryInk

        let rowShape = RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
        let badgeShape = RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)

        Button(action: onTap) {
            HStack(alignment: .center, spacing: 12) {
                Text(option.letter)
                    .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale))
                    .foregroundStyle(badgeFg)
                    .frame(width: 26, height: 26)
                    .background(badgeBg, in: badgeShape)
                    .accessibilityHidden(true)

                if !solved && !wasTriedWrong {
                    MonographProseSurfaceRepresentable(surface: option.surface)
                        .equatable()
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Text(option.text)
                        .font(EditorialFonts.scaledCaption(fontScale))
                        .foregroundStyle(
                            isDimmedAfterSolve
                                ? palette.mutedInk
                                : (wasTriedWrong ? palette.secondaryInk : palette.ink)
                        )
                        .lineSpacing(4.5 * fontScale.scaleMultiplier)
                }

                Spacer(minLength: 8)

                if showAsMasteredCorrect {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.body)
                        .foregroundStyle(palette.jade)
                        .accessibilityHidden(true)
                } else if wasTriedWrong {
                    Text("差一点")
                        .font(EditorialFonts.scaled(11, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.vermilion)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
            .background(fillColor, in: rowShape)
            .overlay(
                rowShape.strokeBorder(
                    strokeColor,
                    lineWidth: (showAsMasteredCorrect || wasTriedWrong) ? 1.25 : 0.6
                )
            )
            .contentShape(rowShape)
        }
        .buttonStyle(StudioLiteTactileButtonStyle(pressedScale: 0.985, pressedOpacity: 0.90))
        .editorialShake(trigger: shakeTrigger, amplitude: 7)
        .disabled(solved)
        .accessibilityLabel(
            "选项 \(option.letter)：\(option.rawText)" +
            (showAsMasteredCorrect ? "，正确答案" : (wasTriedWrong ? "，已尝试，可查看引导再选" : ""))
        )
        .accessibilityAddTraits(showAsMasteredCorrect ? .isSelected : [])
    }
}

struct MonographQuizHintLeaf: View {
    let hint: AttributedString
    let lastAttemptWasWrong: Bool
    let fontScale: ReaderFontScale
    let palette: EditorialPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Image(systemName: "lightbulb.fill")
                    .font(.caption)
                    .foregroundStyle(palette.accent)
                    .accessibilityHidden(true)
                Text("思路提示")
                    .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.accent)
            }

            Text(hint)
                .font(EditorialFonts.scaledFootnote(fontScale))
                .foregroundStyle(palette.ink)
                .lineSpacing(5.5 * fontScale.scaleMultiplier)
        }
        .padding(.leading, 13.5)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(palette.accent)
                .frame(width: 2.5)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(palette.accentTint)
        )
        .padding(.top, 14)
        .transition(.opacity)
    }
}

struct MonographQuizDebriefLeaf: View {
    let quiz: PreparedQuiz
    let showSolveFlourish: Bool
    let fontScale: ReaderFontScale
    let palette: EditorialPalette
    let actionRouter: ReaderBlockActionRouter

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    init(
        quiz: PreparedQuiz,
        showSolveFlourish: Bool = false,
        fontScale: ReaderFontScale,
        palette: EditorialPalette,
        actionRouter: ReaderBlockActionRouter
    ) {
        self.quiz = quiz
        self.showSolveFlourish = showSolveFlourish
        self.fontScale = fontScale
        self.palette = palette
        self.actionRouter = actionRouter
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    if showSolveFlourish {
                        StudioVerificationLottieBadge(size: 26)
                            .frame(width: 22, height: 22)
                    } else {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.caption)
                            .accessibilityHidden(true)
                    }
                    Text(CompanionVoice.quizSuccess(key: quiz.quizId, context: "").title)
                        .font(EditorialFonts.scaled(14.5, weight: .semibold, scale: fontScale))
                }
                .foregroundStyle(palette.jade)

                Text(quiz.explanation)
                    .font(EditorialFonts.scaledCaption(fontScale))
                    .foregroundStyle(palette.ink)
                    .lineSpacing(6 * fontScale.scaleMultiplier)
            }
            .padding(.leading, 14.5)
            .overlay(alignment: .leading) {
                Rectangle()
                    .fill(palette.jade)
                    .frame(width: 3)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(palette.jadeTint)
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .strokeBorder(palette.jade.opacity(0.28), lineWidth: 0.75)
            )

            if let nextAnchor = quiz.nextScrollAnchorId {
                if horizontalSizeClass == .compact {
                    Button {
                        StudioHaptics.tap()
                        actionRouter.scrollToAnchor(chapterId: quiz.chapterId, anchorId: nextAnchor)
                    } label: {
                        HStack(spacing: 6) {
                            Text(quiz.nextScrollLabel ?? "接着啃下一节")
                                .font(EditorialFonts.scaled(14, weight: .semibold, scale: fontScale))
                            Image(systemName: "arrow.down")
                                .font(.caption.weight(.bold))
                                .accessibilityHidden(true)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(DuolingoTactileButtonStyle(kind: .reader, compact: true))
                    .accessibilityLabel(quiz.nextScrollLabel ?? "继续阅读下一节")
                } else {
                    HStack {
                        Spacer()
                        Button {
                            StudioHaptics.tap()
                            actionRouter.scrollToAnchor(chapterId: quiz.chapterId, anchorId: nextAnchor)
                        } label: {
                            HStack(spacing: 6) {
                                Text(quiz.nextScrollLabel ?? "继续下一节")
                                Image(systemName: "arrow.down")
                                    .font(.caption.weight(.semibold))
                                    .accessibilityHidden(true)
                            }
                        }
                        .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
                        .accessibilityLabel(quiz.nextScrollLabel ?? "继续阅读下一节")
                    }
                }
            }
        }
        .padding(.top, 14)
        .transition(.opacity)
    }
}

struct MonographQuizBlockView: View {
    let quiz: PreparedQuiz
    let fontScale: ReaderFontScale
    let isWideDetail: Bool
    let actionRouter: ReaderBlockActionRouter

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    @State private var wrongAttemptOptionIds: Set<Int> = []
    @State private var wrongShakeTriggers: [Int: Int] = [:]
    @State private var lastAttemptWasWrong: Bool = false
    @State private var showHint: Bool = false
    @State private var showCodeCheck: Bool = false
    @State private var showSolveFlourish: Bool = false
    @State private var flourishTask: Task<Void, Never>? = nil

    init(
        quiz: PreparedQuiz,
        fontScale: ReaderFontScale,
        isWideDetail: Bool,
        actionRouter: ReaderBlockActionRouter
    ) {
        self.quiz = quiz
        self.fontScale = fontScale
        self.isWideDetail = isWideDetail
        self.actionRouter = actionRouter
    }

    private var isSolved: Bool {
        store.isCheckpointSolved(quiz.quizId) || store.quizAnswers[quiz.quizId] == quiz.correctIndex
    }

    private var solvedIndicesInChapter: Set<Int> {
        var result: Set<Int> = []
        for (idx, qid) in quiz.chapterQuizIds.enumerated() {
            if store.isCheckpointSolved(qid) || (qid == quiz.quizId && isSolved) {
                result.insert(idx)
            }
        }
        return result
    }

    var body: some View {
        let solved = isSolved
        let solvedIndices = solvedIndicesInChapter
        let totalCheckpoints = max(quiz.chapterQuizIds.count, 1)
        let cardShape = RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)

        HStack(alignment: .top, spacing: 0) {
            Capsule(style: .continuous)
                .fill(solved ? palette.jade : (quiz.isInlinePulse ? palette.accent : palette.structuralRule))
                .frame(width: 2.5)
                .padding(.leading, 6)
                .padding(.vertical, 12)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 14) {
                MonographQuizHeaderLeaf(
                    quiz: quiz,
                    solved: solved,
                    showSolveFlourish: showSolveFlourish,
                    lastAttemptWasWrong: lastAttemptWasWrong,
                    solvedIndices: solvedIndices,
                    totalCheckpoints: totalCheckpoints,
                    fontScale: fontScale,
                    palette: palette,
                    legibilityWeight: legibilityWeight
                )

                MonographProseSurfaceRepresentable(surface: quiz.questionSurface)
                    .equatable()
                    .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: 10) {
                    ForEach(quiz.options) { option in
                        MonographQuizOptionRow(
                            option: option,
                            solved: solved,
                            isOptionCorrect: option.id == quiz.correctIndex,
                            wasTriedWrong: !solved && wrongAttemptOptionIds.contains(option.id),
                            shakeTrigger: wrongShakeTriggers[option.id] ?? 0,
                            fontScale: fontScale,
                            palette: palette,
                            onTap: { handleOptionTap(option) }
                        )
                    }
                }

                // Unified disclosure chips & reset control (44pt hit targets, tactile detent, rotating chevron)
                EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 6) {
                    if !solved {
                        StudioDisclosureChip(
                            title: "思路引导",
                            expandedTitle: "收起引导",
                            systemImage: showHint ? "lightbulb.fill" : "lightbulb",
                            isExpanded: $showHint,
                            reduceMotion: reduceMotion
                        ) { _ in
                            ReaderInteractiveTapGate.markHandled()
                        }
                    }

                    if quiz.codeCheckSurface != nil {
                        StudioDisclosureChip(
                            title: "心算表达式",
                            expandedTitle: "收起推演式",
                            systemImage: "function",
                            isExpanded: $showCodeCheck,
                            tint: palette.accent,
                            reduceMotion: reduceMotion
                        ) { _ in
                            ReaderInteractiveTapGate.markHandled()
                        }
                    }

                    if solved || !wrongAttemptOptionIds.isEmpty {
                        StudioResetButton(
                            title: "重新作答",
                            reduceMotion: reduceMotion
                        ) {
                            ReaderInteractiveTapGate.markHandled()
                            flourishTask?.cancel()
                            flourishTask = nil
                            showSolveFlourish = false
                            toggleAnimated {
                                wrongAttemptOptionIds.removeAll()
                                lastAttemptWasWrong = false
                                showHint = false
                                store.quizAnswers.removeValue(forKey: quiz.quizId)
                                store.solvedCheckpointIds.remove(quiz.quizId)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if horizontalSizeClass == .compact && lastAttemptWasWrong && !solved {
                    let nudge = CompanionVoice.quizMiss(key: "\(quiz.quizId)-\(wrongAttemptOptionIds.count)")
                    CompactInlineFeedbackCallout(
                        tone: .error,
                        shortMessage: nudge.headline,
                        whyTitle: "为什么？",
                        detailedExplanation: "\(nudge.hint)\n\n\(String(quiz.hint.characters))",
                        initiallyExpanded: false
                    )
                    .id("\(quiz.quizId)-miss-\(wrongAttemptOptionIds.count)")
                    .padding(.top, 4)
                    .transition(.opacity)
                } else if showHint && !solved {
                    MonographQuizHintLeaf(
                        hint: quiz.hint,
                        lastAttemptWasWrong: lastAttemptWasWrong,
                        fontScale: fontScale,
                        palette: palette
                    )
                }

                if showCodeCheck, let codeCheckSurface = quiz.codeCheckSurface {
                    MonographAdaptiveCodeSurface(
                        surface: codeCheckSurface,
                        palette: palette,
                        forceSingleLine: false
                    )
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .background(palette.codeWell, in: RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                            .strokeBorder(palette.hairline, lineWidth: 0.5)
                    )
                    .transition(.opacity)
                }

                if solved {
                    MonographQuizDebriefLeaf(
                        quiz: quiz,
                        showSolveFlourish: showSolveFlourish,
                        fontScale: fontScale,
                        palette: palette,
                        actionRouter: actionRouter
                    )
                }
            }
            .padding(.leading, 14)
            .padding(.trailing, 20)
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(palette.folio, in: cardShape)
        .overlay(
            cardShape.strokeBorder(
                solved ? palette.jade.opacity(palette.isHighContrast ? 0.55 : 0.28) : palette.hairline,
                lineWidth: palette.isHighContrast ? 1.25 : 0.6
            )
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        .onDisappear {
            flourishTask?.cancel()
            flourishTask = nil
            showSolveFlourish = false
        }
    }

    private func handleOptionTap(_ option: PreparedQuizOption) {
        ReaderInteractiveTapGate.markHandled()
        guard !isSolved else { return }
        if option.id == quiz.correctIndex {
            StudioHaptics.success()
            toggleAnimated {
                lastAttemptWasWrong = false
                showHint = false
                store.recordQuizAnswer(option.id, for: quiz.quizId, isCorrect: nil)
                store.markCheckpointSolved(quiz.quizId)
            }
            let totalCheckpoints = max(quiz.chapterQuizIds.count, 1)
            let feedback = CompanionVoice.quizSuccess(
                key: quiz.quizId,
                context: "检查点 \(quiz.quizIndex + 1)/\(totalCheckpoints) 已拿下"
            )
            actionRouter.celebrate(
                kind: .verification,
                title: feedback.title,
                subtitle: feedback.subtitle
            )
            store.showHud(
                icon: "checkmark.seal.fill",
                message: feedback.toast,
                badge: "\(quiz.quizIndex + 1)/\(totalCheckpoints)",
                tone: .jade
            )
            flourishTask?.cancel()
            showSolveFlourish = true
            flourishTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 550_000_000)
                guard !Task.isCancelled else { return }
                showSolveFlourish = false
            }
        } else {
            StudioHaptics.softError()
            wrongAttemptOptionIds.insert(option.id)
            wrongShakeTriggers[option.id, default: 0] += 1
            toggleAnimated {
                lastAttemptWasWrong = true
                showHint = horizontalSizeClass != .compact
            }
        }
    }

    private func toggleAnimated(_ action: () -> Void) {
        if reduceMotion {
            action()
        } else {
            withAnimation(EditorialMotion.disclosure) {
                action()
            }
        }
    }
}

// MARK: - 6. Isolated Exercise Block (Interactive Blank-Fill Practice for All 58 Exercises, Zero Copy Buttons)

struct MonographExercisePracticeLeaf: View {
    let exercise: PreparedExercise
    let isCompleted: Bool
    let fontScale: ReaderFontScale
    let palette: EditorialPalette
    let reduceMotion: Bool
    let onVerified: () -> Void

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var filledChoiceIds: [String?]
    @State private var verificationState: VerificationState = .editing
    @State private var mismatchShakeTrigger: Int = 0
    @State private var showVerifiedFlourish: Bool = false
    @State private var flourishTask: Task<Void, Never>? = nil

    private enum VerificationState: Equatable {
        case editing
        case verified
        case mismatch
    }

    init(
        exercise: PreparedExercise,
        isCompleted: Bool,
        fontScale: ReaderFontScale,
        palette: EditorialPalette,
        reduceMotion: Bool,
        onVerified: @escaping () -> Void
    ) {
        self.exercise = exercise
        self.isCompleted = isCompleted
        self.fontScale = fontScale
        self.palette = palette
        self.reduceMotion = reduceMotion
        self.onVerified = onVerified
        self._filledChoiceIds = State(initialValue: Array(repeating: nil, count: exercise.practice.expectedTokens.count))
    }

    private var activeBlankIndex: Int? {
        filledChoiceIds.firstIndex(where: { $0 == nil })
    }

    private var usedChoiceIds: Set<String> {
        Set(filledChoiceIds.compactMap { $0 })
    }

    private func choiceText(for choiceId: String?) -> String? {
        guard let choiceId else { return nil }
        return exercise.practice.choices.first(where: { $0.id == choiceId })?.text
    }

    private func slotIsCorrect(_ index: Int) -> Bool {
        guard index < exercise.practice.expectedTokens.count,
              let text = choiceText(for: filledChoiceIds[index]) else {
            return false
        }
        return text == exercise.practice.expectedTokens[index]
    }

    var body: some View {
        let practice = exercise.practice
        let isVerified = verificationState == .verified || (isCompleted && verificationState == .editing && filledChoiceIds.allSatisfy { $0 == nil })
        let borderTint: Color = {
            switch verificationState {
            case .verified:
                return palette.jade.opacity(palette.isHighContrast ? 0.65 : 0.42)
            case .mismatch:
                return palette.vermilion.opacity(palette.isHighContrast ? 0.65 : 0.42)
            case .editing:
                return isCompleted ? palette.jade.opacity(0.28) : palette.hairline
            }
        }()

        VStack(alignment: .leading, spacing: 12) {
            if practice.expectedTokens.count > 1 {
                let filledCount = filledChoiceIds.compactMap { $0 }.count
                let progressColor: Color = {
                    switch verificationState {
                    case .verified:
                        return palette.jade
                    case .mismatch:
                        return palette.vermilion
                    case .editing:
                        return isVerified ? palette.jade : DuolingoTactileIconKind.reader.faceColor
                    }
                }()
                DuolingoSpecularProgressBar(
                    progress: isVerified
                        ? 1.0
                        : Double(filledCount) / Double(max(practice.expectedTokens.count, 1)),
                    fillColor: progressColor,
                    trackColor: palette.linen,
                    height: 6
                )
            }

            practiceTemplateWell(practice: practice, borderTint: borderTint)
                .editorialShake(trigger: mismatchShakeTrigger, amplitude: 6)
            candidateTokenTray(practice: practice)
            verificationFeedbackFooter(practice: practice, isVerified: isVerified)
        }
        .padding(.leading, horizontalSizeClass == .compact ? 0 : 36)
        .padding(.top, 14)
        .transition(.opacity)
        .onDisappear {
            flourishTask?.cancel()
            flourishTask = nil
            showVerifiedFlourish = false
        }
    }

    private func practiceTemplateWell(
        practice: PreparedExercisePractice,
        borderTint: Color
    ) -> some View {
        let wellShape = RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
        return VStack(alignment: .leading, spacing: 8) {
            ForEach(practice.lines) { line in
                EditorialFlowLayout(horizontalSpacing: 5, verticalSpacing: 6) {
                    ForEach(line.segments) { segment in
                        if let blankIdx = segment.blankIndex {
                            blankSlotButton(index: blankIdx)
                        } else {
                            Text(HaskellSyntaxHighlighter.highlight(segment.text))
                                .font(EditorialFonts.scaledCode(13.5, scale: fontScale))
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.vertical, 4)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.codeWell, in: wellShape)
        .overlay(wellShape.strokeBorder(borderTint, lineWidth: verificationState == .editing ? 0.6 : 1.1))
    }

    private func candidateTokenTray(practice: PreparedExercisePractice) -> some View {
        EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
            ForEach(practice.choices) { choice in
                let isUsed = usedChoiceIds.contains(choice.id)
                Button {
                    ReaderInteractiveTapGate.markHandled()
                    handleChoiceTap(choice)
                } label: {
                    Text(choice.text)
                        .font(EditorialFonts.scaledCode(13, weight: .medium, scale: fontScale))
                        .strikethrough(isUsed, color: palette.tintedSelectionInk.opacity(0.58))
                        .foregroundStyle(isUsed ? palette.tintedSelectionInk.opacity(0.58) : palette.ink)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .frame(minHeight: 34)
                        .background(
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .fill(isUsed ? palette.tintedSelectionFill.opacity(0.55) : palette.canvas)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .strokeBorder(
                                    isUsed ? palette.hairline : palette.structuralRule.opacity(0.55),
                                    lineWidth: isUsed ? 0.5 : 0.6
                                )
                        )
                        .contentShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
                }
                .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                .disabled(isUsed || verificationState == .verified)
                .accessibilityLabel("候选符号 \(choice.text)\(isUsed ? "，已填入" : "")")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func verificationFeedbackFooter(
        practice: PreparedExercisePractice,
        isVerified: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if horizontalSizeClass == .compact && verificationState == .mismatch {
                CompactInlineFeedbackCallout(
                    tone: .error,
                    shortMessage: "红框里的拼图好像放串位置啦！点一下红框取出来重塞试试～",
                    whyTitle: "为什么？",
                    detailedExplanation: String(exercise.hint.characters),
                    initiallyExpanded: false
                )
                .id("exercise-mismatch-\(exercise.exerciseId)-\(mismatchShakeTrigger)")
            }

            if verificationState == .verified {
                let successCopy = CompanionVoice.exerciseSuccess(
                    key: exercise.exerciseId,
                    context: "练习 \(exercise.numberLabel) 稳稳拿下"
                )
                HStack(alignment: .center, spacing: 10) {
                    if showVerifiedFlourish {
                        StudioVerificationLottieBadge(size: 26)
                            .frame(width: 22, height: 22)
                    } else {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.jade)
                            .accessibilityHidden(true)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(successCopy.title)
                            .font(EditorialFonts.scaled(13.5, weight: .semibold, scale: fontScale))
                            .foregroundStyle(palette.jade)
                        Text(successCopy.toast)
                            .font(EditorialFonts.scaled(12, scale: fontScale))
                            .foregroundStyle(palette.secondaryInk)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.leading, 14)
                .padding(.trailing, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .leading) {
                    Rectangle()
                        .fill(palette.jade)
                        .frame(width: 3)
                        .accessibilityHidden(true)
                }
                .background(
                    RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                        .fill(palette.jadeTint)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                        .strokeBorder(palette.jade.opacity(0.28), lineWidth: 0.75)
                )
                .transition(.opacity)
            }

            HStack(spacing: 10) {
                if verificationState == .verified {
                    Text("已通过本题填空验证")
                        .font(EditorialFonts.scaled(12, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.jade)
                } else if verificationState == .mismatch {
                    if horizontalSizeClass != .compact {
                        HStack(spacing: 5) {
                            Image(systemName: "exclamationmark.circle.fill")
                                .font(.caption.weight(.semibold))
                                .accessibilityHidden(true)
                            Text("标红的空位差一丢丢，点一下取出来重填～")
                                .font(EditorialFonts.scaled(12.5, weight: .medium, scale: fontScale))
                        }
                        .foregroundStyle(palette.vermilion)
                    }
                } else if isVerified {
                    HStack(spacing: 5) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption.weight(.semibold))
                            .accessibilityHidden(true)
                        Text("这道题已经拿下了，想练手感随时重填")
                            .font(EditorialFonts.scaled(12.5, weight: .medium, scale: fontScale))
                    }
                    .foregroundStyle(palette.jade)
                } else {
                    Text("按顺序轻点下面代码积木填进去（\(filledChoiceIds.compactMap { $0 }.count) / \(practice.expectedTokens.count)）")
                        .font(EditorialFonts.scaled(12, weight: .regular, scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                }

                Spacer(minLength: 4)

                if filledChoiceIds.contains(where: { $0 != nil }) {
                    StudioResetButton(
                        title: "重置",
                        reduceMotion: reduceMotion
                    ) {
                        ReaderInteractiveTapGate.markHandled()
                        resetPractice()
                    }
                }
            }

            if horizontalSizeClass == .compact && verificationState != .verified && !filledChoiceIds.contains(where: { $0 == nil }) {
                Button {
                    ReaderInteractiveTapGate.markHandled()
                    verifyCurrentBlanks()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.shield.fill")
                            .font(.caption.weight(.bold))
                            .accessibilityHidden(true)
                        Text("验一下代码")
                            .font(EditorialFonts.scaled(14, weight: .semibold, scale: fontScale))
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(DuolingoTactileButtonStyle(kind: .reader, compact: true))
                .accessibilityLabel("核验当前填空答案")
            }
        }
    }

    @ViewBuilder
    private func blankSlotButton(index: Int) -> some View {
        let filledText = choiceText(for: filledChoiceIds[index])
        let isNextActive = (activeBlankIndex == index && verificationState == .editing)
        let isCorrectSlot = (verificationState == .verified) || (verificationState == .mismatch && slotIsCorrect(index))
        let isWrongSlot = (verificationState == .mismatch && !slotIsCorrect(index))

        let bgColor: Color = {
            if isCorrectSlot { return palette.jadeTint }
            if isWrongSlot { return palette.vermilionTint }
            if filledText != nil { return palette.accentTint }
            return isNextActive ? palette.accentTint.opacity(0.65) : palette.canvas
        }()

        let fgColor: Color = {
            if isCorrectSlot { return palette.jade }
            if isWrongSlot { return palette.vermilion }
            if filledText != nil { return palette.accent }
            return isNextActive ? palette.accent : palette.mutedInk
        }()

        let borderColor: Color = {
            if isCorrectSlot { return palette.jade.opacity(0.65) }
            if isWrongSlot { return palette.vermilion.opacity(0.75) }
            if isNextActive { return palette.accent }
            return filledText != nil ? palette.accent.opacity(0.45) : palette.structuralRule.opacity(0.45)
        }()

        let slotShape = RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)

        Button {
            ReaderInteractiveTapGate.markHandled()
            guard filledChoiceIds[index] != nil else { return }
            StudioHaptics.tap()
            filledChoiceIds[index] = nil
            verificationState = .editing
        } label: {
            Text(filledText ?? " \(index + 1) ")
                .font(EditorialFonts.scaledCode(13, weight: .semibold, scale: fontScale))
                .foregroundStyle(fgColor)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .frame(minWidth: 38, minHeight: 28)
                .background(bgColor, in: slotShape)
                .overlay(
                    slotShape.strokeBorder(
                        borderColor,
                        lineWidth: (isNextActive || isWrongSlot || isCorrectSlot) ? 1.1 : 0.7
                    )
                )
                .contentShape(slotShape)
        }
        .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
        .disabled(filledText == nil)
        .accessibilityLabel("空位 \(index + 1)：\(filledText ?? "待填")")
        .accessibilityHint(filledText != nil ? "轻点清除当前空位" : "")
    }

    private func handleChoiceTap(_ choice: PreparedExerciseTokenChoice) {
        guard verificationState != .verified,
              let nextIdx = activeBlankIndex else { return }
        StudioHaptics.selection()
        filledChoiceIds[nextIdx] = choice.id

        // Auto-verify once all blank slots are filled
        if !filledChoiceIds.contains(where: { $0 == nil }) {
            verifyCurrentBlanks()
        }
    }

    private func verifyCurrentBlanks() {
        let allCorrect = exercise.practice.expectedTokens.indices.allSatisfy { slotIsCorrect($0) }
        if allCorrect {
            verificationState = .verified
            StudioHaptics.success()
            onVerified()
            flourishTask?.cancel()
            showVerifiedFlourish = true
            flourishTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 550_000_000)
                guard !Task.isCancelled else { return }
                showVerifiedFlourish = false
            }
        } else {
            verificationState = .mismatch
            mismatchShakeTrigger &+= 1
            StudioHaptics.softError()
        }
    }

    private func resetPractice() {
        flourishTask?.cancel()
        flourishTask = nil
        showVerifiedFlourish = false
        filledChoiceIds = Array(repeating: nil, count: exercise.practice.expectedTokens.count)
        verificationState = .editing
    }
}

struct MonographExerciseDisclosuresLeaf: View {
    let exercise: PreparedExercise
    let showHint: Bool
    let showSolution: Bool
    let fontScale: ReaderFontScale
    let isWideDetail: Bool
    let palette: EditorialPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if showHint {
                Text(exercise.hint)
                    .font(EditorialFonts.scaledCaption(fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .lineSpacing(6 * fontScale.scaleMultiplier)
                    .padding(.leading, 12)
                    .overlay(alignment: .leading) {
                        Rectangle()
                            .fill(palette.accent.opacity(0.75))
                            .frame(width: 2)
                            .accessibilityHidden(true)
                    }
                    .padding(.leading, 36)
                    .padding(.top, 14)
            }

            if showSolution {
                MonographCodePlateLeaf(plate: exercise.solutionPlate, fontScale: fontScale, isWideDetail: isWideDetail, palette: palette)
                    .padding(.leading, 36)
                    .padding(.top, 14)
            }
        }
    }
}

struct MonographExerciseBlockView: View {
    let chapterId: Int
    let exerciseIndex: Int
    let exercise: PreparedExercise
    let fontScale: ReaderFontScale
    let isWideDetail: Bool
    let actionRouter: ReaderBlockActionRouter?

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showPractice: Bool = false
    @State private var showHint: Bool = false
    @State private var showSolution: Bool = false

    init(
        chapterId: Int = 0,
        exerciseIndex: Int = 0,
        exercise: PreparedExercise,
        fontScale: ReaderFontScale,
        isWideDetail: Bool,
        actionRouter: ReaderBlockActionRouter? = nil
    ) {
        self.chapterId = chapterId
        self.exerciseIndex = exerciseIndex
        self.exercise = exercise
        self.fontScale = fontScale
        self.isWideDetail = isWideDetail
        self.actionRouter = actionRouter
    }

    var body: some View {
        let isCompleted = store.isExerciseCompleted(exercise.exerciseId)
        let cardShape = RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)

        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                VStack(spacing: 4) {
                    Text(exercise.numberLabel)
                        .font(EditorialFonts.scaledCode(12.5, weight: .bold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(isCompleted ? palette.verified : palette.accent)
                    if isCompleted {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(palette.verified)
                            .accessibilityLabel("已验证完成")
                    }
                }
                .frame(minWidth: 24, alignment: .leading)
                .padding(.top, 4)

                MonographProseSurfaceRepresentable(surface: exercise.promptSurface)
                    .equatable()
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 6) {
                StudioDisclosureChip(
                    title: "交互填空验证",
                    expandedTitle: "收起填空",
                    systemImage: isCompleted ? "checkmark.circle.fill" : "pencil.and.outline",
                    isExpanded: $showPractice,
                    tint: isCompleted ? palette.verified : palette.accent,
                    reduceMotion: reduceMotion
                ) { _ in
                    ReaderInteractiveTapGate.markHandled()
                }

                StudioDisclosureChip(
                    title: "思路提示",
                    expandedTitle: "隐藏思路",
                    systemImage: showHint ? "lightbulb.fill" : "lightbulb",
                    isExpanded: $showHint,
                    reduceMotion: reduceMotion
                ) { _ in
                    ReaderInteractiveTapGate.markHandled()
                }

                StudioDisclosureChip(
                    title: "参考解答",
                    expandedTitle: "收起解答",
                    systemImage: showSolution ? "doc.text.fill" : "doc.text.magnifyingglass",
                    isExpanded: $showSolution,
                    reduceMotion: reduceMotion
                ) { _ in
                    ReaderInteractiveTapGate.markHandled()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 36)

            if horizontalSizeClass == .compact && !showPractice && !isCompleted {
                Button {
                    ReaderInteractiveTapGate.markHandled()
                    StudioHaptics.impact()
                    EditorialMotion.perform(EditorialMotion.disclosure, reduceMotion: reduceMotion) {
                        showPractice = true
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "pencil.and.outline")
                            .font(.caption.weight(.bold))
                            .accessibilityHidden(true)
                        Text("动手！开始填空验证")
                            .font(EditorialFonts.scaled(14, weight: .semibold, scale: fontScale))
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(DuolingoTactileButtonStyle(kind: .reader, compact: true))
                .accessibilityLabel("展开练习 \(exercise.numberLabel) 交互填空验证")
            }

            if showPractice {
                MonographExercisePracticeLeaf(
                    exercise: exercise,
                    isCompleted: isCompleted,
                    fontScale: fontScale,
                    palette: palette,
                    reduceMotion: reduceMotion,
                    onVerified: {
                        store.markExerciseCompleted(exercise.exerciseId)
                        if chapterId > 0 {
                            store.markCheckpointSolved("exercise-\(chapterId)-\(exerciseIndex)")
                        } else {
                            store.markCheckpointSolved(exercise.exerciseId)
                        }
                        let feedback = CompanionVoice.exerciseSuccess(
                            key: exercise.exerciseId,
                            context: "练习 \(exercise.numberLabel) 稳稳拿下"
                        )
                        actionRouter?.celebrate(
                            kind: .verification,
                            title: feedback.title,
                            subtitle: feedback.subtitle
                        )
                        store.showHud(
                            icon: "checkmark.circle.fill",
                            message: feedback.toast,
                            badge: feedback.badge,
                            tone: .jade
                        )
                    }
                )
            }

            if showHint || showSolution {
                MonographExerciseDisclosuresLeaf(
                    exercise: exercise,
                    showHint: showHint,
                    showSolution: showSolution,
                    fontScale: fontScale,
                    isWideDetail: isWideDetail,
                    palette: palette
                )
            }
        }
        .padding(20)
        .background(palette.folio, in: cardShape)
        .overlay(
            cardShape.strokeBorder(
                isCompleted ? palette.verified.opacity(palette.isHighContrast ? 0.50 : 0.25) : palette.hairline,
                lineWidth: palette.isHighContrast ? 1.25 : 0.5
            )
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
    }
}

// MARK: - 7. Isolated Marginalia Notes & Pencil Scratchpad (Zero Parent Body Invalidation on Disk Stat)

struct MonographNotesSectionView: View {
    let chapterId: Int
    let fontScale: ReaderFontScale
    let actionRouter: ReaderBlockActionRouter
    let scratchpadRefreshSignal: ReaderScratchpadRefreshSignal

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette

    @State private var hasSavedScratchpad: Bool = false
    @State private var draftNote: String = ""
    @State private var syncTask: Task<Void, Never>? = nil
    @State private var isEditingNote: Bool = false
    @FocusState private var isEditorFocused: Bool

    init(
        chapterId: Int,
        fontScale: ReaderFontScale,
        actionRouter: ReaderBlockActionRouter,
        scratchpadRefreshSignal: ReaderScratchpadRefreshSignal
    ) {
        self.chapterId = chapterId
        self.fontScale = fontScale
        self.actionRouter = actionRouter
        self.scratchpadRefreshSignal = scratchpadRefreshSignal
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HairlineDivider(structural: true)

                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("注")
                        .font(EditorialFonts.scaled(13, weight: .semibold, design: .serif, scale: fontScale))
                        .foregroundStyle(palette.ink)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(palette.linen, in: RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                .strokeBorder(palette.hairline, lineWidth: 0.5)
                        )
                        .accessibilityHidden(true)

                    Text("批注与草稿纸")
                        .font(EditorialFonts.scaledHeading(fontScale))
                        .foregroundStyle(palette.ink)

                    Spacer(minLength: 8)

                    Button {
                        actionRouter.openScratchpad(chapterId: chapterId)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "scribble.variable")
                                .font(.caption)
                                .accessibilityHidden(true)
                            Text(hasSavedScratchpad ? "继续手写草稿" : "打开草稿纸")
                        }
                        .font(EditorialFonts.scaled(13.5, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.accent)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 8)
                        .frame(minHeight: 38)
                        .background(Capsule().fill(palette.accent.opacity(0.11)))
                        .overlay(
                            Capsule()
                                .strokeBorder(
                                    palette.isHighContrast ? palette.accent : palette.hairline,
                                    lineWidth: palette.isHighContrast ? 1.25 : 0.5
                                )
                        )
                        .contentShape(Capsule())
                    }
                    .buttonStyle(StudioLiteTactileButtonStyle())
                    .hoverEffect(.highlight)
                    .accessibilityLabel("打开第 \(chapterId) 章 Apple Pencil 草稿纸")
                }
            }

            // Defer UIKit `TextEditor` (`UITextView`) instantiation until the user taps to edit,
            // preventing an 8-20ms synchronous UIKit view allocation hitch during fast downward scroll.
            Group {
                if isEditingNote {
                    ZStack(alignment: .topLeading) {
                        TextEditor(text: $draftNote)
                            .font(EditorialFonts.readerBody(scale: fontScale))
                            .foregroundStyle(palette.ink)
                            .scrollContentBackground(.hidden)
                            .focused($isEditorFocused)
                            .frame(minHeight: 144)
                            .padding(14)
                            .accessibilityLabel("第 \(chapterId) 章学习笔记输入框")

                        if draftNote.isEmpty {
                            Text("记下灵光一闪的想法、疑问或口诀…")
                                .font(EditorialFonts.scaledCaption(fontScale))
                                .foregroundStyle(palette.mutedInk)
                                .padding(.horizontal, 19)
                                .padding(.vertical, 22)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }
                } else {
                    Button {
                        ReaderInteractiveTapGate.markHandled()
                        isEditingNote = true
                        isEditorFocused = true
                    } label: {
                        Group {
                            if draftNote.isEmpty {
                                Text("记下灵光一闪的想法、疑问或口诀…")
                                    .font(EditorialFonts.scaledCaption(fontScale))
                                    .foregroundStyle(palette.mutedInk)
                            } else {
                                Text(draftNote)
                                    .font(EditorialFonts.readerBody(scale: fontScale))
                                    .foregroundStyle(palette.ink)
                            }
                        }
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, minHeight: 144, alignment: .topLeading)
                        .padding(.horizontal, 19)
                        .padding(.vertical, 22)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(StudioLiteTactileButtonStyle(pressedScale: 0.995, pressedOpacity: 0.94))
                    .accessibilityLabel("第 \(chapterId) 章学习笔记输入框")
                    .accessibilityHint("轻点开始编辑学习笔记或使用 Apple Pencil 随手写")
                }
            }
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .fill(palette.folio)
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .strokeBorder(
                        isEditingNote ? palette.accent.opacity(0.45) : palette.hairline,
                        lineWidth: isEditingNote ? 0.9 : 0.5
                    )
            )
            .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)

            if !draftNote.isEmpty {
                HStack {
                    Spacer(minLength: 4)
                    Text("\(draftNote.count) 字")
                        .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                }
            }
        }
        .task(id: chapterId) {
            await refreshScratchpadStatus(for: chapterId)
        }
        .onChange(of: store.showScratchpad) { _, isPresented in
            if !isPresented {
                let targetId = chapterId
                Task { @MainActor in
                    await refreshScratchpadStatus(for: targetId)
                }
            }
        }
        .onChange(of: scratchpadRefreshSignal.refreshNonce) { _, _ in
            let targetId = chapterId
            Task { @MainActor in
                await refreshScratchpadStatus(for: targetId)
            }
        }
        .onAppear {
            draftNote = store.chapterNotes[chapterId] ?? ""
        }
        .onChange(of: isEditorFocused) { _, focused in
            if !focused && isEditingNote {
                store.saveChapterNote(draftNote, for: chapterId)
                isEditingNote = false
            }
        }
        .onChange(of: chapterId) { oldChapterId, newChapterId in
            syncTask?.cancel()
            store.saveChapterNote(draftNote, for: oldChapterId)
            draftNote = store.chapterNotes[newChapterId] ?? ""
            isEditingNote = false
            isEditorFocused = false
        }
        .onChange(of: draftNote) { _, newValue in
            guard isEditingNote else { return }
            syncTask?.cancel()
            let targetChapter = chapterId
            syncTask = Task {
                try? await Task.sleep(nanoseconds: 300_000_000)
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    store.saveChapterNote(newValue, for: targetChapter)
                }
            }
        }
        .onDisappear {
            syncTask?.cancel()
            if isEditingNote {
                store.saveChapterNote(draftNote, for: chapterId)
                isEditingNote = false
            }
        }
    }

    private func refreshScratchpadStatus(for targetId: Int) async {
        let exists = await Task.detached(priority: .utility) {
            ScratchpadStorage.hasSavedDrawing(for: targetId)
        }.value
        guard !Task.isCancelled, chapterId == targetId else { return }
        if hasSavedScratchpad != exists {
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                hasSavedScratchpad = exists
            }
        }
    }
}

// MARK: - 8. Expressive Architectural Spread Footer

struct MonographFooterPreviewLeaf: View {
    let preview: PreparedNextPreview
    let fontScale: ReaderFontScale
    let palette: EditorialPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("下一章等着你")
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.accent)
                if let nextNum = preview.nextNumber {
                    Text("第 \(nextNum) 章")
                        .font(EditorialFonts.scaledCode(12, scale: fontScale).monospacedDigit())
                        .foregroundStyle(palette.mutedInk)
                }
            }

            if let nextTitle = preview.nextTitle {
                Text(nextTitle)
                    .font(EditorialFonts.scaledSubhead(fontScale))
                    .foregroundStyle(palette.ink)
            }

            MonographProseSurfaceRepresentable(surface: preview.previewSurface)
                .equatable()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, 16)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(palette.structuralRule)
                .frame(width: 2)
                .accessibilityHidden(true)
        }
    }
}

struct MonographFooterSpreadCell: View {
    let target: PreparedChapterNavTarget?
    let isNext: Bool
    let fontScale: ReaderFontScale
    let palette: EditorialPalette
    let actionRouter: ReaderBlockActionRouter

    /// Trait-adaptive archival numeral tone routed through `EditorialRasterColors` (zero hardcoded hex literals).
    private static let footerNumeralInk = Color(uiColor: UIColor { traits in
        let isDark = traits.userInterfaceStyle == .dark
        return EditorialRasterColors
            .resolve(isDark: isDark, isHighContrast: false)
            .mutedInk
            .withAlphaComponent(isDark ? 0.52 : 0.36)
    })

    var body: some View {
        if let target {
            Button {
                StudioHaptics.impact()
                actionRouter.navigateChapter(target.id)
            } label: {
                HStack(alignment: .center, spacing: 16) {
                    if !isNext {
                        Text(target.formattedNumber)
                            .font(EditorialFonts.scaled(34, weight: .light, design: .serif, scale: fontScale).monospacedDigit())
                            .foregroundStyle(Self.footerNumeralInk)
                            .accessibilityHidden(true)
                    }

                    VStack(alignment: isNext ? .trailing : .leading, spacing: 5) {
                        HStack(spacing: 5) {
                            if !isNext {
                                Image(systemName: "arrow.left")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(palette.accent)
                                    .accessibilityHidden(true)
                            }
                            Text(isNext ? "下一章" : "上一章")
                                .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                                .foregroundStyle(palette.mutedInk)
                            if isNext {
                                Image(systemName: "arrow.right")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(palette.accent)
                                    .accessibilityHidden(true)
                            }
                        }

                        Text(target.title)
                            .font(EditorialFonts.scaledCardTitle(fontScale))
                            .foregroundStyle(palette.ink)
                            .lineLimit(2)
                            .multilineTextAlignment(isNext ? .trailing : .leading)
                    }
                    .frame(maxWidth: .infinity, alignment: isNext ? .trailing : .leading)

                    if isNext {
                        Text(target.formattedNumber)
                            .font(EditorialFonts.scaled(34, weight: .light, design: .serif, scale: fontScale).monospacedDigit())
                            .foregroundStyle(Self.footerNumeralInk)
                            .accessibilityHidden(true)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 20)
                .frame(maxWidth: .infinity, minHeight: 84)
                .contentShape(Rectangle())
            }
            .buttonStyle(StudioLiteTactileButtonStyle(pressedScale: 0.985, pressedOpacity: 0.90))
            .accessibilityLabel("\(isNext ? "下一章" : "上一章")：第 \(target.id) 章 \(target.rawTitle)")
        } else {
            Color.clear
                .frame(maxWidth: .infinity, minHeight: 1)
                .accessibilityHidden(true)
        }
    }
}

struct MonographChapterFooterView: View {
    let footer: PreparedChapterFooter
    let isWideDetail: Bool
    let actionRouter: ReaderBlockActionRouter

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showCompleteSeal: Bool = false
    @State private var sealTask: Task<Void, Never>? = nil

    init(
        footer: PreparedChapterFooter,
        isWideDetail: Bool,
        actionRouter: ReaderBlockActionRouter
    ) {
        self.footer = footer
        self.isWideDetail = isWideDetail
        self.actionRouter = actionRouter
    }

    var body: some View {
        let isCompleted = store.completedChapterIds.contains(footer.chapterId)

        VStack(alignment: .leading, spacing: 26) {
            HairlineDivider(structural: true)

            if let preview = footer.preview {
                MonographFooterPreviewLeaf(preview: preview, fontScale: fontScale, palette: palette)
            }

            completionControl(isCompleted: isCompleted)

            spreadNavigationRow
        }
    }

    private func completionControl(isCompleted: Bool) -> some View {
        VStack(spacing: 10) {
            if showCompleteSeal {
                StudioChapterCompleteSealLottie(size: 44)
                    .transition(.scale(scale: 0.85).combined(with: .opacity))
            }

            if horizontalSizeClass == .compact {
                Button {
                    handleToggleChapterCompleted(isCurrentlyCompleted: isCompleted)
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: isCompleted ? "checkmark.seal.fill" : "checkmark.circle.fill")
                            .contentTransition(.symbolEffect(.replace))
                            .symbolEffect(.bounce, value: isCompleted)
                            .symbolEffectsRemoved(reduceMotion)
                            .accessibilityHidden(true)
                        Text(isCompleted ? "本章已通关精读" : "读完啦！标记本章已精读")
                            .font(EditorialFonts.scaled(15, weight: .bold, scale: fontScale))
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(
                    DuolingoTactileButtonStyle(
                        kind: isCompleted ? .reduction : .reader
                    )
                )
                .accessibilityLabel(isCompleted ? "取消本章已精读标记" : "标记第 \(footer.chapterId) 章已精读")
            } else {
                HStack {
                    Spacer()
                    let btnTint = isCompleted ? palette.verified : palette.accent
                    Button {
                        handleToggleChapterCompleted(isCurrentlyCompleted: isCompleted)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: isCompleted ? "checkmark.circle.fill" : "checkmark.circle")
                                .contentTransition(.symbolEffect(.replace))
                                .symbolEffect(.bounce, value: isCompleted)
                                .symbolEffectsRemoved(reduceMotion)
                                .accessibilityHidden(true)
                            Text(isCompleted ? "已精读" : "标记本章已精读")
                        }
                        .font(EditorialFonts.scaled(15, weight: .medium, scale: fontScale))
                        .foregroundStyle(btnTint)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .background(Capsule().fill(btnTint.opacity(0.11)))
                        .overlay(
                            Capsule()
                                .strokeBorder(
                                    palette.isHighContrast ? btnTint : palette.hairline,
                                    lineWidth: palette.isHighContrast ? 1.25 : 0.5
                                )
                        )
                        .contentShape(Capsule())
                    }
                    .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                    .hoverEffect(.highlight)
                    .accessibilityLabel(isCompleted ? "取消本章已精读标记" : "标记第 \(footer.chapterId) 章已精读")
                    Spacer()
                }
            }
        }
        .onDisappear {
            sealTask?.cancel()
            sealTask = nil
            showCompleteSeal = false
        }
    }

    private func handleToggleChapterCompleted(isCurrentlyCompleted: Bool) {
        ReaderInteractiveTapGate.markHandled()
        let willBeCompleted = !isCurrentlyCompleted
        if willBeCompleted {
            StudioHaptics.success()
            sealTask?.cancel()
            showCompleteSeal = true
            let chapterTag = String(format: "%02d", footer.chapterId)
            let completeToast = CompanionVoice.chapterCompleteToast(chapterNumber: chapterTag)
            actionRouter.celebrate(
                kind: .chapterComplete,
                title: "第 \(chapterTag) 章通关！",
                subtitle: footer.chapterTitle
            )
            store.showHud(
                icon: "checkmark.seal.fill",
                message: completeToast,
                badge: "通关",
                tone: .jade
            )
            sealTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 1_600_000_000)
                guard !Task.isCancelled else { return }
                showCompleteSeal = false
            }
        } else {
            StudioHaptics.tap()
            sealTask?.cancel()
            sealTask = nil
            showCompleteSeal = false
            store.showHud(
                icon: "checkmark.circle",
                message: "已先撤回本章精读章，随时再回来盖！",
                tone: .neutral
            )
        }
        EditorialMotion.perform(EditorialMotion.tactilePress, reduceMotion: reduceMotion) {
            store.toggleChapterCompleted(footer.chapterId, chapterTitle: footer.chapterTitle)
        }
        if willBeCompleted {
            store.recordStudyActivity()
        }
    }

    private var spreadNavigationRow: some View {
        VStack(spacing: 0) {
            HairlineDivider()

            if isWideDetail {
                HStack(spacing: 0) {
                    MonographFooterSpreadCell(target: footer.previous, isNext: false, fontScale: fontScale, palette: palette, actionRouter: actionRouter)

                    Rectangle()
                        .fill(palette.hairline)
                        .frame(width: 0.5)
                        .padding(.vertical, 12)
                        .accessibilityHidden(true)

                    MonographFooterSpreadCell(target: footer.next, isNext: true, fontScale: fontScale, palette: palette, actionRouter: actionRouter)
                }
            } else {
                VStack(spacing: 0) {
                    if footer.previous != nil {
                        MonographFooterSpreadCell(target: footer.previous, isNext: false, fontScale: fontScale, palette: palette, actionRouter: actionRouter)
                        HairlineDivider()
                    }
                    if footer.next != nil {
                        MonographFooterSpreadCell(target: footer.next, isNext: true, fontScale: fontScale, palette: palette, actionRouter: actionRouter)
                    }
                }
            }

            HairlineDivider(structural: true)
        }
    }
}

