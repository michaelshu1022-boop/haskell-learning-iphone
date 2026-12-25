import Foundation
import SwiftUI

// MARK: - Calm Craft Collapsible Blocks (Pitfall / Derivation / Imperative Contrast)

struct DailyReadingPitfallCard: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let pitfall: PitfallCallout

    @State private var showPitfallCodeContrast: Bool = false

    init(pitfall: PitfallCallout) {
        self.pitfall = pitfall
    }

    var body: some View {
        let wrongCode = pitfall.wrongCode?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let rightCode = pitfall.rightCode?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let hasCodeContrast = !wrongCode.isEmpty || !rightCode.isEmpty

        VStack(alignment: .leading, spacing: 10) {
            CompactInlineFeedbackCallout(
                tone: .warning,
                shortMessage: pitfall.title,
                whyTitle: "为什么？展开避坑说明",
                detailedExplanation: pitfall.body,
                initiallyExpanded: false
            )

            if hasCodeContrast {
                VStack(alignment: .leading, spacing: 10) {
                    Button {
                        StudioHaptics.selection()
                        EditorialMotion.perform(EditorialMotion.disclosure, reduceMotion: reduceMotion) {
                            showPitfallCodeContrast.toggle()
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "chevron.left.forwardslash.chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(palette.warn)
                            Text(showPitfallCodeContrast ? "收起反例与正解对照" : "展开反例 vs 正解代码对照")
                                .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                                .foregroundStyle(palette.ink)
                            Spacer(minLength: 4)
                            EditorialDisclosureChevron(isExpanded: showPitfallCodeContrast, tint: palette.warn)
                        }
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if showPitfallCodeContrast {
                        VStack(alignment: .leading, spacing: 10) {
                            if !wrongCode.isEmpty {
                                CodePlateView(
                                    title: "常见误写（反例）",
                                    code: wrongCode,
                                    showLineNumbers: false,
                                    railColor: palette.vermilion
                                )
                            }
                            if !rightCode.isEmpty {
                                CodePlateView(
                                    title: "推荐写法（正解）",
                                    code: rightCode,
                                    showLineNumbers: false,
                                    railColor: palette.jade
                                )
                            }
                        }
                    }
                }
                .padding(.horizontal, 13)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                        .fill(palette.folio)
                        .overlay(
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .strokeBorder(palette.hairline, lineWidth: 0.75)
                        )
                )
            }
        }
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
        VStack(alignment: .leading, spacing: 10) {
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
                        Text(showDerivation ? "收起等式推导（\(derivation.steps.count) 步）" : "展开等式推导（\(derivation.steps.count) 步）")
                            .font(EditorialFonts.scaled(13.5, weight: .semibold, scale: fontScale))
                            .foregroundStyle(palette.ink)

                        if !derivation.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Text(derivation.title)
                                .font(EditorialFonts.scaled(12, scale: fontScale))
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
                HairlineDivider()

                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(derivation.steps.enumerated()), id: \.offset) { idx, step in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text(idx == 0 ? "起" : "=")
                                    .font(EditorialFonts.scaledCode(11.5, weight: .bold, scale: fontScale))
                                    .foregroundStyle(idx == 0 ? palette.secondaryInk : palette.accent)
                                    .frame(width: 18, alignment: .center)

                                Text(HaskellSyntaxHighlighter.highlight(step.expression))
                                    .font(EditorialFonts.scaledCode(13.5, weight: .medium, scale: fontScale))
                                    .lineSpacing(4)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                    .fill(palette.codeWell)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                            .strokeBorder(palette.hairline, lineWidth: 0.6)
                                    )
                            )

                            if !step.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                EditorialInlineText(
                                    step.note,
                                    font: EditorialFonts.scaled(12.5, scale: fontScale),
                                    color: palette.secondaryInk,
                                    codePointSize: 12,
                                    lineSpacing: 2.5
                                )
                                .padding(.leading, 4)
                            }
                        }
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .fill(palette.folio)
                .overlay(
                    RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                        .strokeBorder(palette.hairline, lineWidth: 0.75)
                )
        )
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

        VStack(alignment: .leading, spacing: 10) {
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

                    Text(showImperativeContrast ? "收起命令式 vs Haskell 对照：\(contrast.title)" : "展开命令式 vs Haskell 对照：\(contrast.title)")
                        .font(EditorialFonts.scaled(13.5, weight: .semibold, scale: fontScale))
                        .foregroundStyle(palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    EditorialDisclosureChevron(isExpanded: showImperativeContrast, tint: palette.accent)
                }
                .frame(minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showImperativeContrast {
                HairlineDivider()

                VStack(alignment: .leading, spacing: 10) {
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

                    if !contrast.insight.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        HStack(alignment: .top, spacing: 8) {
                            Rectangle()
                                .fill(palette.accent)
                                .frame(width: 2.5)
                                .clipShape(Capsule())

                            EditorialInlineText(
                                contrast.insight,
                                font: EditorialFonts.scaled(13.5, scale: fontScale),
                                color: palette.secondaryInk,
                                codePointSize: 12.5,
                                lineSpacing: 3
                            )
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 2)
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .fill(palette.folio)
                .overlay(
                    RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                        .strokeBorder(palette.hairline, lineWidth: 0.75)
                )
        )
        .accessibilityIdentifier("dailyReadingImperativeContrastCard")
    }
}
