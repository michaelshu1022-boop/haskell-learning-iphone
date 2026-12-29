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
        let trimmedTagline = scenario.tagline.trimmingCharacters(in: .whitespacesAndNewlines)

        VStack(alignment: .leading, spacing: MicroLessonRhythm.stageSpacing) {
            // Stage 1: Prompt directly on palette.canvas (no outer card wrapper)
            VStack(alignment: .leading, spacing: MicroLessonRhythm.compactSpacing) {
                Text(scenario.title)
                    .font(MicroLessonTypography.title(scale: fontScale, serif: true))
                    .lineSpacing(MicroLessonTypography.titleLineSpacing(for: fontScale))
                    .foregroundStyle(palette.ink)
                    .fixedSize(horizontal: false, vertical: true)

                Text("\(variant.label) · 共 \(max(steps.count - 1, 1)) 步归约 · 约 \(estimatedMinutes) 分钟")
                    .font(MicroLessonTypography.metaCode(scale: fontScale))
                    .foregroundStyle(palette.mutedInk)

                if !trimmedTagline.isEmpty {
                    EditorialInlineText(
                        trimmedTagline,
                        font: MicroLessonTypography.compactBody(scale: fontScale),
                        color: palette.secondaryInk,
                        codePointSize: fontScale.scaledCodePoints(13.5),
                        lineSpacing: MicroLessonTypography.compactBodyLineSpacing(for: fontScale),
                        scalesWithEnvironment: false
                    )
                    .padding(.top, 2)
                }
            }

            if steps.indices.contains(safeIndex) {
                let step = steps[safeIndex]

                // Stage 2: Interactive Reduction Stage (single-layer flat plate + on-canvas explanation)
                VStack(alignment: .leading, spacing: MicroLessonRhythm.blockSpacing) {
                    // Sleek step progress strip
                    HStack(spacing: 6) {
                        ForEach(0..<steps.count, id: \.self) { idx in
                            Capsule(style: .continuous)
                                .fill(
                                    idx < safeIndex
                                        ? palette.jade
                                        : (idx == safeIndex ? DuolingoTactileIconKind.reduction.faceColor : palette.hairline)
                                )
                                .frame(height: 5)
                                .frame(maxWidth: .infinity)
                        }
                    }

                    // Single-layer tinted expression plate (zero nested inner card borders)
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .center, spacing: 8) {
                            HStack(spacing: 6) {
                                if isNormalForm || reductionSolved {
                                    StudioNormalFormSealLottie(size: 20, isPlaying: !reduceMotion)
                                }
                                Text(isNormalForm ? "范式 (Normal Form)" : "第 \(safeIndex + 1) / \(steps.count) 态")
                                    .font(MicroLessonTypography.metaCode(scale: fontScale))
                                    .foregroundStyle(isNormalForm ? palette.jade : DuolingoTactileIconKind.reduction.foregroundAccent(isDark: palette.isDark))
                            }
                            Spacer(minLength: 8)
                            Text(step.rule)
                                .font(MicroLessonTypography.metaCode(scale: fontScale))
                                .foregroundStyle(palette.mutedInk)
                                .lineLimit(1)
                        }

                        HairlineDivider()

                        reductionExpressionText(step: step, isNormalForm: isNormalForm)
                            .font(EditorialFonts.scaledCode(15, weight: .medium, scale: fontScale))
                            .lineSpacing(6)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(MicroLessonRhythm.surfacePadding)
                    .microLessonTintedSurface(palette: palette, tint: palette.codeWell, border: isNormalForm ? palette.jade.opacity(palette.isDark ? 0.55 : 0.45) : nil, cornerRadius: StudioRadius.md)

                    // Explanatory prose sits directly on palette.canvas
                    EditorialInlineText(
                        step.explanation,
                        font: MicroLessonTypography.compactBody(scale: fontScale),
                        color: palette.ink,
                        codePointSize: fontScale.scaledCodePoints(13.5),
                        lineSpacing: MicroLessonTypography.compactBodyLineSpacing(for: fontScale),
                        scalesWithEnvironment: false
                    )

                    if let heap = step.heapNote, !heap.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("堆与 Thunk 状态")
                                .font(MicroLessonTypography.meta(scale: fontScale))
                                .foregroundStyle(palette.accent)
                            EditorialInlineText(heap, font: MicroLessonTypography.compactBody(scale: fontScale), color: palette.ink, codePointSize: fontScale.scaledCodePoints(13), lineSpacing: MicroLessonTypography.compactBodyLineSpacing(for: fontScale), scalesWithEnvironment: false)
                        }
                        .padding(.leading, 18).padding(.trailing, 14).padding(.vertical, 12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .microLessonAccentRailCallout(palette: palette, accent: palette.accent)
                    }
                }

                // Stage 3: Step-back Control & Normal Form Feedback
                if safeIndex > 0 || isNormalForm {
                    VStack(alignment: .leading, spacing: MicroLessonRhythm.blockSpacing) {
                        if safeIndex > 0 {
                            Button {
                                StudioHaptics.selection()
                                EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                                    reductionStepIndex = max(0, safeIndex - 1)
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "arrow.uturn.backward")
                                        .font(.caption.weight(.semibold))
                                        .accessibilityHidden(true)
                                    Text("退回上一步瞄一眼")
                                        .font(MicroLessonTypography.meta(scale: fontScale))
                                }
                                .foregroundStyle(palette.secondaryInk)
                                .frame(minHeight: EditorialMetrics.minTapTarget)
                                .contentShape(Rectangle())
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

        VStack(alignment: .leading, spacing: MicroLessonRhythm.stageSpacing) {
            // Stage 1: Prompt directly on palette.canvas
            VStack(alignment: .leading, spacing: MicroLessonRhythm.compactSpacing) {
                EditorialInlineText(
                    hole.title,
                    font: MicroLessonTypography.title(scale: fontScale, serif: true),
                    color: palette.ink,
                    codePointSize: fontScale.scaledCodePoints(19),
                    lineSpacing: MicroLessonTypography.titleLineSpacing(for: fontScale),
                    showCodeBackground: false,
                    scalesWithEnvironment: false
                )

                Text(
                    hole.relatedTypeclass.map { "\(hole.conceptTag) · \($0) · 约 \(estimatedMinutes) 分钟" }
                        ?? "\(hole.conceptTag) · 约 \(estimatedMinutes) 分钟"
                )
                .font(MicroLessonTypography.metaCode(scale: fontScale))
                .foregroundStyle(palette.mutedInk)

                Text("观察 GHC 推断出的目标类型，挑出最契合空洞 `_` 的表达式。")
                    .font(MicroLessonTypography.compactBody(scale: fontScale))
                    .lineSpacing(MicroLessonTypography.compactBodyLineSpacing(for: fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
            }

            // Stage 2: Single-Layer Hole Expression Plate + Quiet Constraint Disclosure
            VStack(alignment: .leading, spacing: MicroLessonRhythm.compactSpacing) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 6) {
                        Text("GHC 推断空洞类型")
                            .font(MicroLessonTypography.meta(scale: fontScale))
                            .foregroundStyle(DuolingoTactileIconKind.graph.foregroundAccent(isDark: palette.isDark))
                        Spacer(minLength: 6)
                        if let tc = hole.relatedTypeclass {
                            Text(tc)
                                .font(MicroLessonTypography.metaCode(scale: fontScale))
                                .foregroundStyle(palette.mutedInk)
                        }
                    }

                    HairlineDivider()

                    typedHoleExpressionText(hole: hole)
                        .font(EditorialFonts.scaledCode(14.5, weight: .medium, scale: fontScale))
                        .lineSpacing(6)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    HairlineDivider()

                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("_ ::")
                            .font(MicroLessonTypography.metaCode(scale: fontScale))
                            .foregroundStyle(DuolingoTactileIconKind.graph.foregroundAccent(isDark: palette.isDark))
                        Text(HaskellSyntaxHighlighter.highlight(hole.inferredHoleType))
                            .font(MicroLessonTypography.code(scale: fontScale))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(MicroLessonRhythm.surfacePadding)
                .microLessonTintedSurface(palette: palette, tint: palette.codeWell, border: holeSolved ? palette.verified.opacity(palette.isDark ? 0.55 : 0.45) : nil, cornerRadius: StudioRadius.md)

                if !hole.unificationSteps.isEmpty {
                    Button {
                        StudioHaptics.selection()
                        EditorialMotion.perform(EditorialMotion.disclosure, reduceMotion: reduceMotion) { showConstraints.toggle() }
                    } label: {
                        HStack(spacing: 6) {
                            Text(showConstraints ? "收起约束推导" : "查看类型约束推导（\(hole.unificationSteps.count) 步）")
                                .font(MicroLessonTypography.meta(scale: fontScale))
                                .foregroundStyle(palette.accent)
                            EditorialDisclosureChevron(isExpanded: showConstraints, tint: palette.accent)
                            Spacer(minLength: 0)
                        }
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if showConstraints {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(hole.unificationSteps) { uStep in
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("\(uStep.step). \(uStep.source) · \(uStep.constraint)")
                                        .font(MicroLessonTypography.metaCode(scale: fontScale))
                                        .foregroundStyle(palette.ink)
                                    EditorialInlineText(uStep.detail, font: MicroLessonTypography.compactBody(scale: fontScale), color: palette.secondaryInk, codePointSize: fontScale.scaledCodePoints(12.5), lineSpacing: MicroLessonTypography.compactBodyLineSpacing(for: fontScale), scalesWithEnvironment: false)
                                }
                            }
                        }
                        .padding(.leading, 12)
                        .overlay(alignment: .leading) {
                            Rectangle().fill(palette.hairline).frame(width: 2).accessibilityHidden(true)
                        }
                    }
                }
            }

            // Stage 3: Candidate Selection & Inline Feedback
            VStack(alignment: .leading, spacing: MicroLessonRhythm.blockSpacing) {
                Text("候选表达式")
                    .font(MicroLessonTypography.sectionLabel(scale: fontScale))
                    .foregroundStyle(palette.ink)

                VStack(spacing: 10) {
                    ForEach(hole.candidates) { candidate in
                        candidateButton(for: candidate)
                    }
                }
                .modifier(EditorialShakeEffect(animatableData: wrongHoleShake))

                if let checked = verifiedCandidate {
                    typedHoleFeedbackCallout(checked: checked)
                }
            }
        }
    }

    private func candidateButton(for candidate: TypedHoleCandidate) -> some View {
        let isSelected = selectedCandidateId == candidate.id
        let isVerified = verifiedCandidateId == candidate.id
        let borderColor: Color = isVerified
            ? (candidate.isValid ? palette.verified : palette.vermilion)
            : (isSelected ? DuolingoTactileIconKind.graph.faceColor : palette.hairline.opacity(palette.isDark ? 0.92 : 0.78))
        let bgColor: Color = isVerified
            ? (candidate.isValid ? palette.verifiedTint : palette.vermilionTint)
            : (isSelected ? DuolingoTactileIconKind.graph.tintFill(isDark: palette.isDark) : (palette.isDark ? palette.folio : palette.elevatedSurface))

        return Button {
            StudioHaptics.selection()
            selectedCandidateId = candidate.id
            if verifiedCandidateId != nil && !holeSolved { verifiedCandidateId = nil }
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
                    .font(MicroLessonTypography.metaCode(scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
            .microLessonTintedSurface(palette: palette, tint: bgColor, border: borderColor, cornerRadius: StudioRadius.sm)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func typedHoleFeedbackCallout(checked: TypedHoleCandidate) -> some View {
        if checked.isValid {
            let feedback = CompanionVoice.typedHoleSuccess(key: hole.id, typeText: hole.inferredHoleType)
            let evalSuffix = checked.evalResult.map { "求值结果：\($0)" } ?? feedback.subtitle
            CompactInlineFeedbackCallout(tone: .verified, shortMessage: "\(feedback.title) \(evalSuffix)", whyTitle: "为什么成立？", detailedExplanation: checked.explanation, initiallyExpanded: false)
        } else {
            let nudge = CompanionVoice.typedHoleMiss(key: "\(hole.id)-\(checked.id)")
            let detailText = (checked.ghcError?.isEmpty == false)
                ? "\(checked.explanation)\n\nGHC 诊断：`\(checked.ghcError ?? "")`"
                : checked.explanation
            CompactInlineFeedbackCallout(tone: .error, shortMessage: "\(nudge.headline) \(nudge.hint)", whyTitle: "看看 GHC 怎么说", detailedExplanation: detailText, initiallyExpanded: false)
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
