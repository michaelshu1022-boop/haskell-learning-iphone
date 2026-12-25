import SwiftUI

// MARK: - Sculptural Chinese Division Headers, Appendix & Takeaways Leaves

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
