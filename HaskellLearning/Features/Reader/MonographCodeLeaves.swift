import SwiftUI

// MARK: - Adaptive Code Surface, Wrap Toggle Pill & Code Plate Leaves

/// Compact-only soft-wrap / single-line toggle pill matching `CodePlateView` & `HeroDeclarationPlate`.
struct MonographCompactWrapTogglePill: View {
    @Binding var forceSingleLine: Bool
    let fontScale: ReaderFontScale

    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(forceSingleLine: Binding<Bool>, fontScale: ReaderFontScale) {
        self._forceSingleLine = forceSingleLine
        self.fontScale = fontScale
    }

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
struct MonographAdaptiveCodeSurface: View {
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
