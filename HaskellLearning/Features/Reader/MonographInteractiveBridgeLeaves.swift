import SwiftUI

// MARK: - Interactive Reduction Lab & Playground Bridge Leaves

struct MonographReductionBridgeView: View {
    let handoff: PreparedReductionHandoff
    let fontScale: ReaderFontScale
    let isWideDetail: Bool

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
            compactReductionBridgeCard
        } else {
            regularReductionBridgeCard
        }
    }

    private var compactReductionBridgeCard: some View {
        let dotTotal = min(max(handoff.totalSteps, 0), 8)

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "arrow.triangle.branch")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.accent)
                    .accessibilityHidden(true)

                Text(handoff.title)
                    .font(MicroLessonTypography.subheading(scale: fontScale))
                    .foregroundStyle(palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let exprSurface = handoff.expressionSurface {
                MonographAdaptiveCodeSurface(
                    surface: exprSurface,
                    palette: palette,
                    forceSingleLine: false
                )
                .background(
                    RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                        .fill(palette.codeWell)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                        .strokeBorder(palette.hairline, lineWidth: 0.5)
                )
            }

            HStack(alignment: .center, spacing: 10) {
                if dotTotal > 0 {
                    HStack(spacing: 6) {
                        VisualMasteryDots(
                            filledCount: 1,
                            totalCount: dotTotal,
                            dotSize: 6,
                            tint: palette.accent,
                            accessibilityText: "共 \(handoff.totalSteps) 步归约展开"
                        )
                        if handoff.totalSteps > 8 {
                            Text("\(handoff.totalSteps)")
                                .font(MicroLessonTypography.metaCode(scale: fontScale))
                                .foregroundStyle(palette.mutedInk)
                                .accessibilityHidden(true)
                        }
                    }
                }

                Spacer(minLength: 8)

                Button {
                    ReaderInteractiveTapGate.markHandled()
                    StudioHaptics.tap()
                    store.jumpToReduction(handoff.scenarioId)
                } label: {
                    HStack(spacing: 4) {
                        Text("进入推演")
                            .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                            .lineLimit(1)
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 10.5, weight: .bold))
                            .accessibilityHidden(true)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(DuolingoTactileButtonStyle(kind: .reduction, cornerRadius: 11, lipHeight: 2.5, compact: true))
                .accessibilityLabel("在归约实验台推演 \(handoff.rawTitle)\(handoff.totalSteps > 0 ? "，共 \(handoff.totalSteps) 步" : "")")
            }
        }
        .padding(.leading, 20)
        .padding(.trailing, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .microLessonAccentRailCallout(
            palette: palette,
            accent: palette.accent,
            background: palette.folio,
            cornerRadius: StudioRadius.md
        )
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
            compactPlaygroundBridgeCard
        } else {
            regularPlaygroundBridgeCard
        }
    }

    private var compactPlaygroundBridgeCard: some View {
        let workshopAccent = DuolingoTactileIconKind.workshop.foregroundAccent(isDark: effectiveIsDark)

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 8) {
                DuolingoTactileIconView(
                    kind: .workshop,
                    isActive: true,
                    isDark: effectiveIsDark,
                    size: 22
                )

                Text(bridge.title)
                    .font(MicroLessonTypography.subheading(scale: fontScale))
                    .foregroundStyle(palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }

            expressionPreviewPlate(allowWrap: true)

            HStack(alignment: .center, spacing: 10) {
                VisualMasteryDots(
                    filledCount: 1,
                    totalCount: 3,
                    dotSize: 6,
                    tint: workshopAccent,
                    accessibilityText: "交互工坊实验"
                )

                Spacer(minLength: 8)

                Button {
                    ReaderInteractiveTapGate.markHandled()
                    StudioHaptics.tap()
                    EditorialMotion.perform(EditorialMotion.smooth, reduceMotion: reduceMotion) {
                        store.jumpToPlayground(bridge.kind)
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text("打开工坊")
                            .font(
                                EditorialFonts.scaled(
                                    13,
                                    weight: EditorialFonts.weight(for: legibilityWeight, regular: .bold, bold: .heavy),
                                    scale: fontScale
                                )
                            )
                            .lineLimit(1)
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 10.5, weight: .bold))
                            .accessibilityHidden(true)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(DuolingoTactileButtonStyle(kind: .workshop, cornerRadius: 11, lipHeight: 2.5, compact: true))
                .accessibilityLabel("打开交互工坊 \(bridge.title)。\(bridge.description)")
            }
        }
        .padding(.leading, 20)
        .padding(.trailing, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .microLessonAccentRailCallout(
            palette: palette,
            accent: DuolingoTactileIconKind.workshop.faceColor,
            background: palette.folio,
            cornerRadius: StudioRadius.md
        )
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
