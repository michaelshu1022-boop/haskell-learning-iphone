import Foundation
import SwiftUI

// MARK: - Craft Flat Collapsible Blocks (Pitfall / Derivation / Imperative Contrast)

struct DailyReadingPitfallCard: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let pitfall: PitfallCallout

    @State private var showExplanation: Bool = false
    @State private var showPitfallCodeContrast: Bool = false

    init(pitfall: PitfallCallout) {
        self.pitfall = pitfall
    }

    var body: some View {
        let explanation = pitfall.body.trimmingCharacters(in: .whitespacesAndNewlines)
        let wrongCode = pitfall.wrongCode?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let rightCode = pitfall.rightCode?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let hasCodeContrast = !wrongCode.isEmpty || !rightCode.isEmpty

        VStack(alignment: .leading, spacing: MicroLessonRhythm.compactSpacing) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.vermilion)
                    .accessibilityHidden(true)

                EditorialInlineText(
                    pitfall.title,
                    font: MicroLessonTypography.subheading(scale: fontScale),
                    codePointSize: fontScale.scaledCodePoints(15),
                    showCodeBackground: false,
                    scalesWithEnvironment: false
                )
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("避坑提醒：\(pitfall.title.withoutInlineCodeMarks)")

            if !explanation.isEmpty {
                Button {
                    StudioHaptics.selection()
                    EditorialMotion.perform(EditorialMotion.disclosure, reduceMotion: reduceMotion) {
                        showExplanation.toggle()
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text("为什么？")
                            .font(MicroLessonTypography.meta(scale: fontScale))
                            .foregroundStyle(palette.vermilion)
                        EditorialDisclosureChevron(isExpanded: showExplanation, tint: palette.vermilion)
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(showExplanation ? "收起避坑说明" : "为什么？展开避坑说明")

                if showExplanation {
                    EditorialInlineText(
                        explanation,
                        font: MicroLessonTypography.compactBody(scale: fontScale),
                        color: palette.ink,
                        codePointSize: fontScale.scaledCodePoints(13.5),
                        lineSpacing: MicroLessonTypography.compactBodyLineSpacing(for: fontScale),
                        scalesWithEnvironment: false
                    )
                }
            }

            if hasCodeContrast {
                HairlineDivider()
                    .padding(.vertical, 2)

                Button {
                    StudioHaptics.selection()
                    EditorialMotion.perform(EditorialMotion.disclosure, reduceMotion: reduceMotion) {
                        showPitfallCodeContrast.toggle()
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.left.forwardslash.chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(palette.vermilion)
                            .accessibilityHidden(true)
                        Text("反例 vs 正解")
                            .font(MicroLessonTypography.meta(scale: fontScale))
                            .foregroundStyle(palette.ink)
                        Spacer(minLength: 4)
                        EditorialDisclosureChevron(isExpanded: showPitfallCodeContrast, tint: palette.vermilion)
                    }
                    .frame(minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(showPitfallCodeContrast ? "收起反例与正解对照" : "展开反例 vs 正解代码对照")

                if showPitfallCodeContrast {
                    VStack(alignment: .leading, spacing: MicroLessonRhythm.compactSpacing) {
                        if !wrongCode.isEmpty {
                            flatContrastSnippet(
                                symbol: "✕",
                                accessibleRole: "常见误写（反例）",
                                code: wrongCode,
                                accent: palette.vermilion,
                                fill: palette.faultTint
                            )
                        }
                        if !rightCode.isEmpty {
                            flatContrastSnippet(
                                symbol: "✓",
                                accessibleRole: "推荐写法（正解）",
                                code: rightCode,
                                accent: palette.jade,
                                fill: palette.verifiedTint
                            )
                        }
                    }
                }
            }
        }
        .padding(.leading, 20)
        .padding(.trailing, MicroLessonRhythm.surfacePadding)
        .padding(.vertical, 14)
        .microLessonAccentRailCallout(
            palette: palette,
            accent: palette.vermilion,
            background: palette.pitfallBackground
        )
    }

    @ViewBuilder
    private func flatContrastSnippet(
        symbol: String,
        accessibleRole: String,
        code: String,
        accent: Color,
        fill: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(symbol)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .background(Circle().fill(accent))
                .accessibilityHidden(true)

            Text(HaskellSyntaxHighlighter.highlight(code))
                .font(MicroLessonTypography.code(scale: fontScale))
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(fill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(accent.opacity(palette.isDark ? 0.28 : 0.18), lineWidth: 0.85)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(accessibleRole)：\(code)")
    }
}

struct DailyReadingDerivationCard: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let derivation: SectionDerivation

    @State private var showDerivation: Bool = false

    init(derivation: SectionDerivation) {
        self.derivation = derivation
    }

    var body: some View {
        let subtitle = derivation.title.trimmingCharacters(in: .whitespacesAndNewlines)

        VStack(alignment: .leading, spacing: MicroLessonRhythm.compactSpacing) {
            HairlineDivider()

            Button {
                StudioHaptics.selection()
                EditorialMotion.perform(EditorialMotion.disclosure, reduceMotion: reduceMotion) {
                    showDerivation.toggle()
                }
            } label: {
                HStack(alignment: .center, spacing: 8) {
                    Image(systemName: "equal.square")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.accent)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text("等式推导")
                                .font(MicroLessonTypography.sectionLabel(scale: fontScale))
                                .foregroundStyle(palette.ink)

                            Text("\(derivation.steps.count) 步")
                                .font(MicroLessonTypography.metaCode(scale: fontScale))
                                .foregroundStyle(palette.mutedInk)
                        }

                        if !subtitle.isEmpty {
                            Text(subtitle)
                                .font(MicroLessonTypography.meta(scale: fontScale))
                                .foregroundStyle(palette.secondaryInk)
                                .lineLimit(2)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    EditorialDisclosureChevron(isExpanded: showDerivation, tint: palette.accent)
                }
                .frame(minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(showDerivation ? "收起等式推导" : "展开等式推导，共 \(derivation.steps.count) 步")

            if showDerivation {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(derivation.steps.enumerated()), id: \.offset) { idx, step in
                        let isLast = idx == derivation.steps.count - 1
                        let isTerminal = isLast && derivation.steps.count > 1
                        let note = step.note.trimmingCharacters(in: .whitespacesAndNewlines)
                        let railInk: Color = isTerminal ? palette.jade : (idx == 0 ? palette.mutedInk : palette.accent)
                        let railFill: Color = isTerminal ? palette.verifiedTint : (idx == 0 ? palette.folio : palette.accentTint)

                        HStack(alignment: .top, spacing: 10) {
                            VStack(spacing: 3) {
                                Text(idx == 0 ? "•" : "=")
                                    .font(EditorialFonts.scaledCode(11.5, weight: .bold, scale: fontScale))
                                    .foregroundStyle(railInk)
                                    .frame(width: 20, height: 20)
                                    .background(Circle().fill(railFill))
                                    .padding(.top, 9)
                                    .accessibilityHidden(true)

                                if !isLast {
                                    Rectangle()
                                        .fill(palette.hairline)
                                        .frame(width: 1.5)
                                        .frame(maxHeight: .infinity)
                                }
                            }
                            .frame(width: 20)

                            VStack(alignment: .leading, spacing: 6) {
                                Text(HaskellSyntaxHighlighter.highlight(step.expression))
                                    .font(MicroLessonTypography.code(scale: fontScale))
                                    .lineSpacing(4)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 10)
                                    .microLessonTintedSurface(
                                        palette: palette,
                                        tint: palette.codeWell,
                                        cornerRadius: StudioRadius.sm
                                    )

                                if !note.isEmpty {
                                    EditorialInlineText(
                                        note,
                                        font: MicroLessonTypography.compactBody(scale: fontScale),
                                        color: palette.secondaryInk,
                                        codePointSize: fontScale.scaledCodePoints(13.5),
                                        lineSpacing: MicroLessonTypography.compactBodyLineSpacing(for: fontScale),
                                        scalesWithEnvironment: false
                                    )
                                    .padding(.leading, 2)
                                }
                            }
                            .padding(.bottom, isLast ? 0 : MicroLessonRhythm.blockSpacing)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel(
                            "\(idx == 0 ? "起始式" : "等于")：\(step.expression)\(note.isEmpty ? "" : "，\(note)")"
                        )
                    }
                }
                .padding(.bottom, 4)
            }
        }
        .accessibilityIdentifier("dailyReadingDerivationCard")
    }
}

struct DailyReadingImperativeContrastCard: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let contrast: ImperativeContrast

    @State private var showImperativeContrast: Bool = false

    init(contrast: ImperativeContrast) {
        self.contrast = contrast
    }

    var body: some View {
        let imperativeHeader = contrast.imperativeLabel?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
            ? (contrast.imperativeLabel ?? "命令式写法")
            : "命令式写法"
        let trimmedInsight = contrast.insight.trimmingCharacters(in: .whitespacesAndNewlines)

        VStack(alignment: .leading, spacing: MicroLessonRhythm.compactSpacing) {
            HairlineDivider()

            Button {
                StudioHaptics.selection()
                EditorialMotion.perform(EditorialMotion.disclosure, reduceMotion: reduceMotion) {
                    showImperativeContrast.toggle()
                }
            } label: {
                HStack(alignment: .center, spacing: 8) {
                    Image(systemName: "arrow.left.arrow.right.square")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.accent)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("命令式 ↔ Haskell")
                            .font(MicroLessonTypography.sectionLabel(scale: fontScale))
                            .foregroundStyle(palette.ink)

                        if !contrast.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Text(contrast.title)
                                .font(MicroLessonTypography.meta(scale: fontScale))
                                .foregroundStyle(palette.secondaryInk)
                                .lineLimit(2)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    EditorialDisclosureChevron(isExpanded: showImperativeContrast, tint: palette.accent)
                }
                .frame(minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(showImperativeContrast ? "收起命令式与 Haskell 对照" : "展开命令式与 Haskell 对照")

            if showImperativeContrast {
                VStack(alignment: .leading, spacing: MicroLessonRhythm.blockSpacing) {
                    CodePlateView(
                        title: imperativeHeader,
                        code: contrast.imperative,
                        languageLabel: imperativeHeader,
                        showLineNumbers: false,
                        railColor: palette.vermilion
                    )

                    CodePlateView(
                        title: "Haskell 纯函数式",
                        code: contrast.haskell,
                        languageLabel: "Haskell",
                        showLineNumbers: false,
                        railColor: palette.jade
                    )

                    if !trimmedInsight.isEmpty {
                        HStack(alignment: .top, spacing: 10) {
                            Capsule(style: .continuous)
                                .fill(palette.accent)
                                .frame(width: 3)

                            EditorialInlineText(
                                trimmedInsight,
                                font: MicroLessonTypography.compactBody(scale: fontScale),
                                color: palette.ink,
                                codePointSize: fontScale.scaledCodePoints(13.5),
                                lineSpacing: MicroLessonTypography.compactBodyLineSpacing(for: fontScale),
                                scalesWithEnvironment: false
                            )
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.bottom, 4)
            }
        }
        .accessibilityIdentifier("dailyReadingImperativeContrastCard")
    }
}
