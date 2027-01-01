import Foundation
import SwiftUI

// MARK: - Inline Typed Hole Challenge

struct DailyInlineTypedHoleCardView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    let hole: TypedHoleChallenge
    let estimatedMinutes: Int
    @Binding var selectedCandidateId: String?
    @Binding var verifiedCandidateId: String?
    let holeSolved: Bool
    let wrongHoleShake: CGFloat

    @State private var showConstraints: Bool = false

    internal init(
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

    private var isRegularWidth: Bool {
        horizontalSizeClass == .regular
    }

    private var selectedCandidate: TypedHoleCandidate? {
        selectedCandidateId.flatMap { id in hole.candidates.first(where: { $0.id == id }) }
    }

    private var verifiedCandidate: TypedHoleCandidate? {
        verifiedCandidateId.flatMap { id in hole.candidates.first(where: { $0.id == id }) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MicroLessonRhythm.stageSpacing) {
            // Stage 1: Title & single concept meta (zero tutorial prose or duplicate duration)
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

                Text(hole.relatedTypeclass.map { "\(hole.conceptTag) · \($0)" } ?? hole.conceptTag)
                    .font(MicroLessonTypography.metaCode(scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
            }

            // Stage 2: Visual Puzzle-Slot Expression Plate + Target Type Strip
            VStack(alignment: .leading, spacing: MicroLessonRhythm.compactSpacing) {
                VStack(alignment: .leading, spacing: 12) {
                    typedHolePuzzleExpression

                    HairlineDivider()

                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(holeSolved ? "✓ _ ::" : "_ ::")
                            .font(MicroLessonTypography.metaCode(scale: fontScale))
                            .foregroundStyle(
                                holeSolved
                                    ? palette.verified
                                    : DuolingoTactileIconKind.graph.foregroundAccent(isDark: palette.isDark)
                            )
                        Text(HaskellSyntaxHighlighter.highlight(hole.inferredHoleType))
                            .font(EditorialFonts.scaledCode(14, weight: .semibold, scale: fontScale))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("GHC 推断空洞类型：\(hole.inferredHoleType)")
                }
                .padding(MicroLessonRhythm.surfacePadding)
                .microLessonTintedSurface(
                    palette: palette,
                    tint: palette.codeWell,
                    border: holeSolved ? palette.verified.opacity(palette.isDark ? 0.55 : 0.45) : nil,
                    cornerRadius: StudioRadius.md
                )
                .accessibilityHint("观察 GHC 推断出的目标类型，挑出最契合空洞的表达式。")

                if !hole.unificationSteps.isEmpty {
                    constraintDisclosureSection
                }
            }

            // Stage 3: Candidate Selection & Inline Feedback (zero redundant section heading)
            VStack(alignment: .leading, spacing: MicroLessonRhythm.blockSpacing) {
                VStack(spacing: 10) {
                    ForEach(hole.displayCandidates) { candidate in
                        candidateButton(for: candidate)
                    }
                }
                .modifier(EditorialShakeEffect(animatableData: wrongHoleShake))
                .accessibilityLabel("候选表达式")

                if let checked = verifiedCandidate {
                    typedHoleFeedbackCallout(checked: checked)
                }
            }
        }
    }

    private var typedHolePuzzleExpression: some View {
        let beforeText = hole.exprBefore.trimmingCharacters(in: .whitespaces)
        let afterText = hole.exprAfter.trimmingCharacters(in: .whitespaces)
        let slotText: String = {
            if holeSolved, let hit = verifiedCandidate { return hit.code }
            if let preview = selectedCandidate { return preview.code }
            return hole.holeDisplay.isEmpty ? "_" : hole.holeDisplay
        }()
        let isWrongVerified = verifiedCandidate != nil && !holeSolved
        let indigoAccent = DuolingoTactileIconKind.graph.foregroundAccent(isDark: palette.isDark)
        let slotForeground = holeSolved ? palette.verified : (isWrongVerified ? palette.fault : indigoAccent)
        let slotFill: Color = {
            if holeSolved { return palette.verifiedTint }
            if isWrongVerified { return palette.faultTint }
            if selectedCandidate != nil { return DuolingoTactileIconKind.graph.tintFill(isDark: palette.isDark) }
            return DuolingoTactileIconKind.graph.tintFill(isDark: palette.isDark).opacity(palette.isDark ? 0.55 : 0.45)
        }()

        return EditorialFlowLayout(horizontalSpacing: 5, verticalSpacing: 6) {
            if !beforeText.isEmpty {
                Text(HaskellSyntaxHighlighter.highlight(beforeText))
                    .font(EditorialFonts.scaledCode(14.5, weight: .medium, scale: fontScale))
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 4) {
                if holeSolved {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(palette.verified)
                        .accessibilityHidden(true)
                }
                Text(slotText)
                    .font(EditorialFonts.scaledCode(14.5, weight: .bold, scale: fontScale))
                    .foregroundStyle(slotForeground)
            }
            .frame(minWidth: 30)
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous).fill(slotFill))
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                    .strokeBorder(
                        slotForeground.opacity(holeSolved ? 0.85 : 0.78),
                        style: holeSolved
                            ? StrokeStyle(lineWidth: 1.4)
                            : StrokeStyle(lineWidth: 1.35, dash: [4, 2.5])
                    )
            )
            .animation(reduceMotion ? nil : EditorialMotion.snappy, value: slotText)
            .animation(reduceMotion ? nil : EditorialMotion.snappy, value: holeSolved)

            if !afterText.isEmpty {
                Text(HaskellSyntaxHighlighter.highlight(afterText))
                    .font(EditorialFonts.scaledCode(14.5, weight: .medium, scale: fontScale))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("表达式：\(hole.exprBefore) 空洞 \(slotText) \(hole.exprAfter)")
    }

    @ViewBuilder
    private var constraintDisclosureSection: some View {
        Button {
            StudioHaptics.selection()
            EditorialMotion.perform(EditorialMotion.disclosure, reduceMotion: reduceMotion) { showConstraints.toggle() }
        } label: {
            HStack(spacing: 6) {
                Text("类型约束推导 · \(hole.unificationSteps.count) 步")
                    .font(MicroLessonTypography.meta(scale: fontScale))
                    .foregroundStyle(palette.accent)
                EditorialDisclosureChevron(isExpanded: showConstraints, tint: palette.accent)
                Spacer(minLength: 0)
            }
            .frame(minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(showConstraints ? "收起类型约束推导" : "展开类型约束推导，共 \(hole.unificationSteps.count) 步")

        if showConstraints {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(hole.unificationSteps) { uStep in
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(uStep.step). \(uStep.source) · \(uStep.constraint)")
                            .font(MicroLessonTypography.metaCode(scale: fontScale))
                            .foregroundStyle(palette.ink)
                        EditorialInlineText(
                            uStep.detail,
                            font: MicroLessonTypography.compactBody(scale: fontScale),
                            color: palette.secondaryInk,
                            codePointSize: fontScale.scaledCodePoints(12.5),
                            lineSpacing: MicroLessonTypography.compactBodyLineSpacing(for: fontScale),
                            scalesWithEnvironment: false
                        )
                    }
                }
            }
            .padding(.leading, 12)
            .overlay(alignment: .leading) {
                Rectangle().fill(palette.hairline).frame(width: 2).accessibilityHidden(true)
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
            VStack(alignment: .leading, spacing: 8) {
                if let eval = checked.evalResult, !eval.isEmpty {
                    InlineCodeOutputStrip(output: eval, tone: .success, compact: !isRegularWidth)
                }
                CompactInlineFeedbackCallout(
                    tone: .verified,
                    shortMessage: "\(feedback.title) \(feedback.subtitle)",
                    whyTitle: "为什么成立？",
                    detailedExplanation: checked.explanation,
                    initiallyExpanded: false
                )
            }
        } else {
            let nudge = CompanionVoice.typedHoleMiss(key: "\(hole.id)-\(checked.id)")
            let detailText = (checked.ghcError?.isEmpty == false)
                ? "\(checked.explanation)\n\nGHC 诊断：`\(checked.ghcError ?? "")`"
                : checked.explanation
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
