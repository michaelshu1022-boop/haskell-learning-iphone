import SwiftUI

// MARK: - Side-by-Side Contrast & Step-by-Step Derivation Leaves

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
        let showWrapToggle = isCompactWidth && surface.maxVisualColumns >= 34

        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(accent)
                    .accessibilityHidden(true)

                Text(label)
                    .font(MicroLessonTypography.metaCode(scale: fontScale))
                    .foregroundStyle(accent)

                Spacer(minLength: 4)

                if showWrapToggle {
                    MonographCompactWrapTogglePill(
                        forceSingleLine: $forceSingleLine,
                        fontScale: fontScale
                    )
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, showWrapToggle ? 2 : (isCompactWidth ? 8 : 10))

            HairlineDivider()

            MonographAdaptiveCodeSurface(
                surface: surface,
                palette: palette,
                forceSingleLine: forceSingleLine
            )
        }
        .padding(.leading, isCompactWidth ? 6 : 0)
        .frame(maxWidth: .infinity, alignment: .leading)
        .microLessonTintedSurface(
            palette: palette,
            tint: palette.codeWell,
            border: accent.opacity(palette.isDark ? 0.36 : 0.24),
            cornerRadius: StudioRadius.md
        )
        .overlay(alignment: .leading) {
            if isCompactWidth {
                Capsule(style: .continuous)
                    .fill(accent)
                    .frame(width: 3)
                    .padding(.vertical, 8)
                    .padding(.leading, 4)
                    .accessibilityHidden(true)
            }
        }
    }
}

struct MonographContrastLeaf: View, Equatable {
    let contrast: PreparedContrast
    let fontScale: ReaderFontScale
    let isWideDetail: Bool
    let palette: EditorialPalette

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    init(
        contrast: PreparedContrast,
        fontScale: ReaderFontScale,
        isWideDetail: Bool,
        palette: EditorialPalette
    ) {
        self.contrast = contrast
        self.fontScale = fontScale
        self.isWideDetail = isWideDetail
        self.palette = palette
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.contrast == rhs.contrast
            && lhs.fontScale == rhs.fontScale
            && lhs.isWideDetail == rhs.isWideDetail
            && lhs.palette == rhs.palette
    }

    var body: some View {
        let isCompactWidth = horizontalSizeClass == .compact
        let haskellLabel = isCompactWidth ? "Haskell" : "Haskell 纯函数式"

        VStack(alignment: .leading, spacing: MicroLessonRhythm.blockSpacing) {
            Rectangle()
                .fill(palette.structuralRule)
                .frame(height: palette.isHighContrast ? 1.0 : 0.5)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                if !isCompactWidth {
                    Text("范式对照")
                        .font(MicroLessonTypography.meta(scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                }

                Text(contrast.title)
                    .font(MicroLessonTypography.subheading(scale: fontScale))
                    .foregroundStyle(palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(isCompactWidth ? "范式对照：\(String(contrast.title.characters).withoutInlineCodeMarks)" : String(contrast.title.characters))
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
                        label: haskellLabel,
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
                        label: haskellLabel,
                        icon: "checkmark.seal.fill",
                        surface: contrast.haskellSurface,
                        accent: palette.jade,
                        fontScale: fontScale,
                        palette: palette
                    )
                }
            }

            // Insight prose stays cleanly on palette.canvas (no outer card wrapper)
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

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    init(
        header: PreparedDerivationHeader,
        fontScale: ReaderFontScale,
        palette: EditorialPalette
    ) {
        self.header = header
        self.fontScale = fontScale
        self.palette = palette
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.header == rhs.header
            && lhs.fontScale == rhs.fontScale
            && lhs.palette == rhs.palette
    }

    var body: some View {
        let isCompactWidth = horizontalSizeClass == .compact

        VStack(alignment: .leading, spacing: MicroLessonRhythm.blockSpacing) {
            Rectangle()
                .fill(palette.structuralRule)
                .frame(height: palette.isHighContrast ? 1.0 : 0.5)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                if !isCompactWidth {
                    Text("等式推导")
                        .font(MicroLessonTypography.meta(scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                }

                Text(header.title)
                    .font(MicroLessonTypography.subheading(scale: fontScale))
                    .foregroundStyle(palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(isCompactWidth ? "等式推导：\(String(header.title.characters).withoutInlineCodeMarks)" : String(header.title.characters))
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
                // Sculptural proof timeline rail with emerald ∎ QED terminal marker
                VStack(spacing: 4) {
                    Text(step.indexLabel)
                        .font(MicroLessonTypography.metaCode(scale: fontScale))
                        .foregroundStyle(step.isLast ? palette.jade : palette.secondaryInk)
                        .frame(minWidth: 24, alignment: .center)
                        .padding(.top, 10)

                    if !step.isLast {
                        Rectangle()
                            .fill(palette.hairline)
                            .frame(width: 1)
                            .frame(maxHeight: .infinity)
                            .padding(.bottom, 4)
                    } else {
                        Rectangle()
                            .fill(palette.jade.opacity(0.45))
                            .frame(width: 1, height: 12)

                        Text("∎")
                            .font(EditorialFonts.scaledCode(11, weight: .bold, scale: fontScale))
                            .foregroundStyle(palette.jade)
                            .frame(minWidth: 24, alignment: .center)
                    }
                }
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: MicroLessonRhythm.compactSpacing) {
                    MonographAdaptiveCodeSurface(
                        surface: step.expressionSurface,
                        palette: palette,
                        forceSingleLine: forceSingleLine
                    )
                    .overlay(alignment: .topTrailing) {
                        if showCompactWrapToggle {
                            MonographCompactWrapTogglePill(
                                forceSingleLine: $forceSingleLine,
                                fontScale: fontScale
                            )
                            .padding(.trailing, 2)
                        }
                    }
                    .microLessonTintedSurface(
                        palette: palette,
                        tint: palette.codeWell,
                        border: step.isLast
                            ? palette.jade.opacity(palette.isDark ? 0.50 : 0.38)
                            : nil,
                        cornerRadius: StudioRadius.sm
                    )

                    // Step note sits cleanly on palette.canvas
                    MonographProseSurfaceRepresentable(surface: step.noteSurface)
                        .equatable()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, 2)
                }
                .padding(.bottom, step.isLast ? 0 : 16)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(
                "第 \(step.indexLabel) 步：\(step.rawExpression)，说明：\(step.rawNote)\(step.isLast ? "，推导完成" : "")"
            )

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
