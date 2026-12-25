import Foundation
import SwiftUI

// MARK: - Inline Short Reduction (3–5 Steps)

struct DailyInlineReductionCardView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let scenario: ReductionScenario
    let variant: ReductionVariant
    let estimatedMinutes: Int
    @Binding var reductionStepIndex: Int
    let reductionSolved: Bool

    init(
        scenario: ReductionScenario,
        variant: ReductionVariant,
        estimatedMinutes: Int,
        reductionStepIndex: Binding<Int>,
        reductionSolved: Bool
    ) {
        self.scenario = scenario
        self.variant = variant
        self.estimatedMinutes = estimatedMinutes
        self._reductionStepIndex = reductionStepIndex
        self.reductionSolved = reductionSolved
    }

    var body: some View {
        let steps = variant.steps
        let safeIndex = min(max(reductionStepIndex, 0), max(steps.count - 1, 0))
        let isNormalForm = safeIndex >= max(steps.count - 1, 0)

        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(scenario.title)
                    .font(EditorialFonts.scaled(20, weight: .bold, design: .serif, scale: fontScale))
                    .foregroundStyle(palette.ink)
                    .fixedSize(horizontal: false, vertical: true)

                Text("\(variant.label) · 共 \(max(steps.count - 1, 1)) 步归约 · 约 \(estimatedMinutes) 分钟")
                    .font(EditorialFonts.scaledFootnote(fontScale).monospacedDigit())
                    .foregroundStyle(palette.secondaryInk)
            }

            // Step progress chips
            HStack(spacing: 6) {
                ForEach(0..<steps.count, id: \.self) { idx in
                    Capsule(style: .continuous)
                        .fill(
                            idx < safeIndex
                                ? palette.jade
                                : (idx == safeIndex ? DuolingoTactileIconKind.reduction.faceColor : palette.hairline)
                        )
                        .frame(height: 6)
                        .frame(maxWidth: .infinity)
                }
            }

            if steps.indices.contains(safeIndex) {
                let step = steps[safeIndex]

                // Sculpted Expression Stage Card
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        HStack(spacing: 6) {
                            if isNormalForm || reductionSolved {
                                StudioNormalFormSealLottie(size: 20, isPlaying: !reduceMotion)
                            }
                            Text(isNormalForm ? "范式 (Normal Form)" : "第 \(safeIndex + 1) / \(steps.count) 态")
                                .font(EditorialFonts.scaledCode(11.5, weight: .bold, scale: fontScale).monospacedDigit())
                                .foregroundStyle(isNormalForm ? palette.jade : DuolingoTactileIconKind.reduction.foregroundAccent(isDark: palette.isDark))
                        }

                        Spacer(minLength: 8)

                        Text(step.rule)
                            .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(palette.codeHeader)
                            )
                            .lineLimit(1)
                    }

                    // Active expression with highlighted redex
                    VStack(alignment: .leading, spacing: 8) {
                        reductionExpressionText(step: step, isNormalForm: isNormalForm)
                            .font(EditorialFonts.scaledCode(15, weight: .medium, scale: fontScale))
                            .lineSpacing(5)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                            .background(
                                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                    .fill(palette.codeWell)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                            .strokeBorder(
                                                isNormalForm ? palette.jade.opacity(0.45) : palette.hairline,
                                                lineWidth: isNormalForm ? 1.2 : 0.75
                                            )
                                    )
                            )

                        EditorialInlineText(
                            step.explanation,
                            font: EditorialFonts.scaled(14, scale: fontScale),
                            color: palette.secondaryInk,
                            codePointSize: 13,
                            lineSpacing: 3.5
                        )
                    }

                    if let heap = step.heapNote, !heap.isEmpty {
                        CompactInlineFeedbackCallout(
                            tone: .info,
                            shortMessage: "堆与 Thunk 状态：\(heap)",
                            initiallyExpanded: false
                        )
                    }
                }
                .padding(16)
                .craftTactileCard(
                    palette: palette,
                    cornerRadius: StudioRadius.md,
                    bevelColor: (isNormalForm ? palette.jade : DuolingoTactileIconKind.reduction.lipColor).opacity(palette.isDark ? 0.38 : 0.24)
                )

                if safeIndex > 0 {
                    Button {
                        StudioHaptics.selection()
                        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                            reductionStepIndex = max(0, safeIndex - 1)
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.uturn.backward")
                                .font(.caption.weight(.semibold))
                            Text("退回上一步瞄一眼")
                                .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                        }
                        .foregroundStyle(palette.secondaryInk)
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                    }
                    .buttonStyle(.plain)
                }

                if isNormalForm {
                    let nfFeedback = CompanionVoice.reductionNormalForm(key: scenario.id)
                    CompactInlineFeedbackCallout(
                        tone: .verified,
                        shortMessage: "\(nfFeedback.title) \(nfFeedback.subtitle)",
                        whyTitle: "本例核心洞察",
                        detailedExplanation: variant.summary.isEmpty ? scenario.tagline : variant.summary,
                        initiallyExpanded: false
                    )
                }
            }
        }
    }

    private func reductionExpressionText(step: ReductionStep, isNormalForm: Bool) -> Text {
        var combined = HaskellSyntaxHighlighter.highlight(step.before)
        if !step.redex.isEmpty {
            var redexAttr = AttributedString(step.redex)
            redexAttr.foregroundColor = isNormalForm ? palette.jade : palette.vermilion
            redexAttr.backgroundColor = isNormalForm
                ? palette.jadeTint.opacity(0.85)
                : palette.vermilionTint.opacity(0.95)
            redexAttr.font = EditorialFonts.scaledCode(15, weight: .bold, scale: fontScale)
            combined.append(redexAttr)
        }
        combined.append(HaskellSyntaxHighlighter.highlight(step.after))
        return Text(combined)
    }
}

// MARK: - Inline Typed Hole Challenge

struct DailyInlineTypedHoleCardView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let hole: TypedHoleChallenge
    let estimatedMinutes: Int
    @Binding var selectedCandidateId: String?
    @Binding var verifiedCandidateId: String?
    let holeSolved: Bool
    let wrongHoleShake: CGFloat

    @State private var showConstraints: Bool = false

    init(
        hole: TypedHoleChallenge,
        estimatedMinutes: Int,
        selectedCandidateId: Binding<String?>,
        verifiedCandidateId: Binding<String?>,
        holeSolved: Bool,
        wrongHoleShake: CGFloat
    ) {
        self.hole = hole
        self.estimatedMinutes = estimatedMinutes
        self._selectedCandidateId = selectedCandidateId
        self._verifiedCandidateId = verifiedCandidateId
        self.holeSolved = holeSolved
        self.wrongHoleShake = wrongHoleShake
    }

    var body: some View {
        let verifiedCandidate = verifiedCandidateId.flatMap { id in
            hole.candidates.first(where: { $0.id == id })
        }

        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                EditorialInlineText(
                    hole.title,
                    font: EditorialFonts.scaled(20, weight: .bold, design: .serif, scale: fontScale),
                    color: palette.ink,
                    codePointSize: 18,
                    lineSpacing: 3,
                    showCodeBackground: false
                )

                Text("\(hole.conceptTag) · 约 \(estimatedMinutes) 分钟")
                    .font(EditorialFonts.scaledFootnote(fontScale).monospacedDigit())
                    .foregroundStyle(palette.secondaryInk)
            }

            // Hole Expression Plate
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Text("GHC 推断空洞类型")
                        .font(EditorialFonts.scaled(11.5, weight: .bold, scale: fontScale))
                        .foregroundStyle(DuolingoTactileIconKind.graph.foregroundAccent(isDark: palette.isDark))
                    Spacer(minLength: 6)
                    if let tc = hole.relatedTypeclass {
                        Text(tc)
                            .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale))
                            .foregroundStyle(palette.secondaryInk)
                    }
                }

                typedHoleExpressionText(hole: hole)
                    .font(EditorialFonts.scaledCode(14.5, weight: .medium, scale: fontScale))
                    .lineSpacing(5)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(13)
                    .background(
                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                            .fill(palette.codeWell)
                    )

                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("_ ::")
                        .font(EditorialFonts.scaledCode(13, weight: .bold, scale: fontScale))
                        .foregroundStyle(DuolingoTactileIconKind.graph.foregroundAccent(isDark: palette.isDark))
                    Text(HaskellSyntaxHighlighter.highlight(hole.inferredHoleType))
                        .font(EditorialFonts.scaledCode(13, weight: .medium, scale: fontScale))
                        .fixedSize(horizontal: false, vertical: true)
                }

                if !hole.unificationSteps.isEmpty {
                    Button {
                        StudioHaptics.selection()
                        EditorialMotion.perform(EditorialMotion.disclosure, reduceMotion: reduceMotion) {
                            showConstraints.toggle()
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text(showConstraints ? "收起约束推导" : "查看类型约束推导（\(hole.unificationSteps.count) 步）")
                                .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                                .foregroundStyle(palette.accent)
                            EditorialDisclosureChevron(isExpanded: showConstraints, tint: palette.accent)
                            Spacer(minLength: 0)
                        }
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if showConstraints {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(hole.unificationSteps) { uStep in
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("\(uStep.step). \(uStep.source) · \(uStep.constraint)")
                                        .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale))
                                        .foregroundStyle(palette.ink)
                                    EditorialInlineText(
                                        uStep.detail,
                                        font: EditorialFonts.scaled(12.5, scale: fontScale),
                                        color: palette.secondaryInk,
                                        codePointSize: 12,
                                        lineSpacing: 2.5
                                    )
                                }
                            }
                        }
                        .padding(.top, 2)
                    }
                }
            }
            .padding(15)
            .craftTactileCard(palette: palette, cornerRadius: StudioRadius.md)

            // Candidate Cards
            VStack(alignment: .leading, spacing: 8) {
                Text("挑一块拼图塞进空洞 `_`，让类型严丝合缝")
                    .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)

                VStack(spacing: 9) {
                    ForEach(hole.candidates) { candidate in
                        let isSelected = selectedCandidateId == candidate.id
                        let isVerified = verifiedCandidateId == candidate.id
                        let borderColor: Color = {
                            if isVerified {
                                return candidate.isValid ? palette.verified : palette.vermilion
                            }
                            return isSelected
                                ? DuolingoTactileIconKind.graph.faceColor
                                : palette.hairline
                        }()
                        let bgColor: Color = {
                            if isVerified {
                                return candidate.isValid ? palette.verifiedTint : palette.vermilionTint
                            }
                            return isSelected
                                ? DuolingoTactileIconKind.graph.tintFill(isDark: palette.isDark)
                                : palette.folio
                        }()

                        Button {
                            StudioHaptics.selection()
                            selectedCandidateId = candidate.id
                            if verifiedCandidateId != nil && !holeSolved {
                                verifiedCandidateId = nil
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(HaskellSyntaxHighlighter.highlight(candidate.code))
                                        .font(EditorialFonts.scaledCode(14.5, weight: .semibold, scale: fontScale))
                                        .fixedSize(horizontal: false, vertical: true)
                                    Spacer(minLength: 8)
                                    if isVerified {
                                        Image(systemName: candidate.isValid ? "checkmark.circle.fill" : "xmark.circle.fill")
                                            .foregroundStyle(candidate.isValid ? palette.verified : palette.vermilion)
                                    } else if isSelected {
                                        Image(systemName: "record.circle.fill")
                                            .foregroundStyle(DuolingoTactileIconKind.graph.foregroundAccent(isDark: palette.isDark))
                                    }
                                }

                                Text(candidate.typeSignature)
                                    .font(EditorialFonts.scaledCode(12, weight: .regular, scale: fontScale))
                                    .foregroundStyle(palette.secondaryInk)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(13)
                            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                    .fill(bgColor)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                            .strokeBorder(borderColor, lineWidth: (isSelected || isVerified) ? 1.4 : 0.75)
                                    )
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .modifier(EditorialShakeEffect(animatableData: wrongHoleShake))
            }

            // Conversational inline feedback via CompactInlineFeedbackCallout
            if let checked = verifiedCandidate {
                if checked.isValid {
                    let feedback = CompanionVoice.typedHoleSuccess(
                        key: hole.id,
                        typeText: hole.inferredHoleType
                    )
                    let evalSuffix = checked.evalResult.map { "求值结果：\($0)" } ?? feedback.subtitle
                    CompactInlineFeedbackCallout(
                        tone: .verified,
                        shortMessage: "\(feedback.title) \(evalSuffix)",
                        whyTitle: "为什么成立？",
                        detailedExplanation: checked.explanation,
                        initiallyExpanded: false
                    )
                } else {
                    let nudge = CompanionVoice.typedHoleMiss(key: "\(hole.id)-\(checked.id)")
                    let detailText: String = {
                        if let err = checked.ghcError, !err.isEmpty {
                            return "\(checked.explanation)\n\nGHC 诊断：`\(err)`"
                        }
                        return checked.explanation
                    }()
                    CompactInlineFeedbackCallout(
                        tone: .error,
                        shortMessage: "\(nudge.headline) \(nudge.hint)",
                        whyTitle: "看看 GHC 怎么说",
                        detailedExplanation: detailText,
                        initiallyExpanded: false
                    )
                }
            }
        }
    }

    private func typedHoleExpressionText(hole: TypedHoleChallenge) -> Text {
        var combined = HaskellSyntaxHighlighter.highlight(hole.exprBefore)
        let filledCode: String = {
            if holeSolved,
               let id = verifiedCandidateId,
               let hit = hole.candidates.first(where: { $0.id == id }) {
                return hit.code
            }
            return hole.holeDisplay.isEmpty ? "_" : hole.holeDisplay
        }()
        var holeAttr = AttributedString(" \(filledCode) ")
        holeAttr.foregroundColor = holeSolved
            ? palette.verified
            : DuolingoTactileIconKind.graph.foregroundAccent(isDark: palette.isDark)
        holeAttr.backgroundColor = holeSolved
            ? palette.verifiedTint
            : DuolingoTactileIconKind.graph.tintFill(isDark: palette.isDark)
        holeAttr.font = EditorialFonts.scaledCode(14.5, weight: .bold, scale: fontScale)
        combined.append(holeAttr)
        combined.append(HaskellSyntaxHighlighter.highlight(hole.exprAfter))
        return Text(combined)
    }
}
