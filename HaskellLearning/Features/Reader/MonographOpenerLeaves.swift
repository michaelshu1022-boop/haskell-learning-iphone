import SwiftUI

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

    private var compactMinutesToken: String {
        let digits = opener.readingMinutesLabel.filter(\.isNumber)
        return digits.isEmpty ? opener.readingMinutesLabel : "\(digits)m"
    }

    @ViewBuilder
    private var colophonBar: some View {
        if isWideDetail {
            let metaSummary = [opener.difficulty, opener.readingMinutesLabel]
                .filter { !$0.isEmpty }
                .joined(separator: " · ")

            HStack(alignment: .center, spacing: 10) {
                colophonLeading
                Spacer(minLength: 12)
                colophonTrailing(metaSummary: metaSummary)
            }
        } else {
            let compactMeta = [opener.stageLabel, compactMinutesToken]
                .filter { !$0.isEmpty }
                .joined(separator: " · ")

            HStack(alignment: .center, spacing: 8) {
                if !compactMeta.isEmpty {
                    Text(compactMeta)
                        .font(
                            EditorialFonts.scaled(
                                12.5,
                                weight: EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .semibold),
                                scale: fontScale
                            ).monospacedDigit()
                        )
                        .foregroundStyle(palette.secondaryInk)
                        .lineLimit(1)
                        .accessibilityLabel(
                            "\(opener.chapterNumberLabel)，\(opener.stageLabel)，预计阅读 \(opener.readingMinutesLabel)"
                        )
                }

                MonographChapterCompletionBadge(
                    chapterId: opener.chapterId,
                    fontScale: fontScale,
                    isCompact: true
                )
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
            MonographChapterCompletionBadge(
                chapterId: opener.chapterId,
                fontScale: fontScale,
                isCompact: false
            )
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

private struct MonographChapterCompletionBadge: View {
    let chapterId: Int
    let fontScale: ReaderFontScale
    var isCompact: Bool = false

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isCompleted = store.completedChapterIds.contains(chapterId)
        if isCompleted {
            if isCompact {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.verified)
                    .symbolEffect(.bounce, value: isCompleted)
                    .symbolEffectsRemoved(reduceMotion)
                    .accessibilityLabel("本章已精读")
            } else {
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
}
