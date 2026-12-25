import SwiftUI

// MARK: - Monograph Epigraph, Concept Media, Prose & Key Points Leaves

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

    init(
        quote: AttributedString,
        quoteWideSurface: PreparedProseSurface?,
        quoteNarrowSurface: PreparedProseSurface?,
        source: String?,
        highlightKey: String,
        fontScale: ReaderFontScale,
        isWideDetail: Bool
    ) {
        self.quote = quote
        self.quoteWideSurface = quoteWideSurface
        self.quoteNarrowSurface = quoteNarrowSurface
        self.source = source
        self.highlightKey = highlightKey
        self.fontScale = fontScale
        self.isWideDetail = isWideDetail
    }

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

    init(
        item: PreparedKeyPointItem,
        fontScale: ReaderFontScale,
        palette: EditorialPalette,
        archival: ArchivalHighlightStyle
    ) {
        self.item = item
        self.fontScale = fontScale
        self.palette = palette
        self.archival = archival
    }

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
