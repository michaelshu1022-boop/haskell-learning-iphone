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
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.vermilion)
                    .accessibilityHidden(true)

                Text("避坑提醒")
                    .font(MicroLessonTypography.meta(scale: fontScale))
                    .foregroundStyle(palette.vermilion)
            }

            Text(pitfall.title)
                .font(MicroLessonTypography.subheading(scale: fontScale))
                .foregroundStyle(palette.ink)
                .fixedSize(horizontal: false, vertical: true)

            if !explanation.isEmpty {
                Button {
                    StudioHaptics.selection()
                    EditorialMotion.perform(EditorialMotion.disclosure, reduceMotion: reduceMotion) {
                        showExplanation.toggle()
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(showExplanation ? "收起避坑说明" : "为什么？展开避坑说明")
                            .font(MicroLessonTypography.meta(scale: fontScale))
                            .foregroundStyle(palette.vermilion)
                        EditorialDisclosureChevron(isExpanded: showExplanation, tint: palette.vermilion)
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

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
                        Text(showPitfallCodeContrast ? "收起反例与正解对照" : "展开反例 vs 正解代码对照")
                            .font(MicroLessonTypography.meta(scale: fontScale))
                            .foregroundStyle(palette.ink)
                        Spacer(minLength: 4)
                        EditorialDisclosureChevron(isExpanded: showPitfallCodeContrast, tint: palette.vermilion)
                    }
                    .frame(minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if showPitfallCodeContrast {
                    VStack(alignment: .leading, spacing: MicroLessonRhythm.compactSpacing) {
                        if !wrongCode.isEmpty {
                            flatContrastSnippet(
                                label: "常见误写（反例）",
                                code: wrongCode,
                                accent: palette.vermilion,
                                fill: palette.faultTint
                            )
                        }
                        if !rightCode.isEmpty {
                            flatContrastSnippet(
                                label: "推荐写法（正解）",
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
        label: String,
        code: String,
        accent: Color,
        fill: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(MicroLessonTypography.meta(scale: fontScale))
                .foregroundStyle(accent)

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
                            Text(showDerivation ? "收起等式推导" : "展开等式推导")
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

            if showDerivation {
                VStack(alignment: .leading, spacing: MicroLessonRhythm.blockSpacing) {
                    ForEach(Array(derivation.steps.enumerated()), id: \.offset) { idx, step in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(idx == 0 ? "起" : "=")
                                    .font(MicroLessonTypography.metaCode(scale: fontScale))
                                    .foregroundStyle(idx == 0 ? palette.mutedInk : palette.accent)
                                    .frame(width: 18, alignment: .center)

                                Text(HaskellSyntaxHighlighter.highlight(step.expression))
                                    .font(MicroLessonTypography.code(scale: fontScale))
                                    .lineSpacing(4)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .microLessonTintedSurface(
                                palette: palette,
                                tint: palette.codeWell,
                                cornerRadius: StudioRadius.sm
                            )

                            let note = step.note.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !note.isEmpty {
                                EditorialInlineText(
                                    note,
                                    font: MicroLessonTypography.compactBody(scale: fontScale),
                                    color: palette.secondaryInk,
                                    codePointSize: fontScale.scaledCodePoints(13.5),
                                    lineSpacing: MicroLessonTypography.compactBodyLineSpacing(for: fontScale),
                                    scalesWithEnvironment: false
                                )
                                .padding(.leading, 4)
                            }
                        }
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
                        Text(showImperativeContrast ? "收起命令式 vs Haskell 对照" : "展开命令式 vs Haskell 对照")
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
