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
