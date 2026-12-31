import SwiftUI

// MARK: - Lightweight Dismissible First-Time Hint (`TypedHoleFirstTimeHintBar`)

/// Subtle 1-line first-visit hint replacing the repeated 3-line static Typed Hole tutorial.
/// Backed by `@AppStorage("typedHolesFirstTimeHintDismissed")` in `TypedHolesWorkbenchView`
/// and auto-dismissed once the user taps `×` or solves their first hole.
struct TypedHoleFirstTimeHintBar: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.colorScheme) private var colorScheme

    let onDismiss: () -> Void

    internal init(onDismiss: @escaping () -> Void) {
        self.onDismiss = onDismiss
    }

    private var effectiveDark: Bool {
        palette.isDark || (palette.isAdaptive && colorScheme == .dark)
    }

    var body: some View {
        let graphAccent = DuolingoTactileIconKind.graph.foregroundAccent(isDark: effectiveDark)
        let graphTint = DuolingoTactileIconKind.graph.tintFill(isDark: effectiveDark)

        HStack(spacing: 8) {
            Image(systemName: "sparkles")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(graphAccent)
                .accessibilityHidden(true)

            Text("轻点下方拼图，填入代码中的 _ 空洞")
                .font(MicroLessonTypography.meta(scale: fontScale))
                .foregroundStyle(palette.secondaryInk)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 4)

            Button {
                StudioHaptics.selection()
                onDismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(palette.mutedInk)
                    .frame(minWidth: 28, minHeight: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("关闭首次提示")
            .accessibilityIdentifier("typed_holes_first_time_hint_dismiss")
        }
        .padding(.leading, 12)
        .padding(.trailing, 6)
        .padding(.vertical, 6)
        .microLessonTintedSurface(
            palette: palette,
            tint: graphTint.opacity(effectiveDark ? 0.55 : 0.65),
            border: graphAccent.opacity(effectiveDark ? 0.28 : 0.20),
            cornerRadius: StudioRadius.sm
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("typed_holes_first_time_hint")
    }
}

// MARK: - Direct-Tap Visual Expression Plate & Always-Visible Signature Diagram

/// Visual-first Typed Hole stage combining:
/// 1. The syntax-highlighted expression plate with a directly tappable dashed `_` socket chip
///    (1-tap filled -> solid jade lock + inline `⇒` evaluation strip; wrong -> vermilion shake + tap-to-clear).
/// 2. An always-visible `GeckoTypeSignatureDiagram` directly beneath the expression plate on both
///    Compact iPhone (sleek, fold-free) and Regular iPad (preserving enclosing typeclass blueprint).
struct TypedHoleDirectTapSlotView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    let prepared: PreparedTypedHole
    let selectedCandidate: PreparedTypedHoleCandidate?
    let relatedTypeclassNode: TypeclassNode?
    let isCompactPhone: Bool
    let isCompactViewport: Bool
    let holeMismatchShakeTrigger: Int
    let onTapResetHole: () -> Void
    let onTapOpenHoleHint: (() -> Void)?

    internal init(
        prepared: PreparedTypedHole,
        selectedCandidate: PreparedTypedHoleCandidate?,
        relatedTypeclassNode: TypeclassNode?,
        isCompactPhone: Bool,
        isCompactViewport: Bool,
        holeMismatchShakeTrigger: Int,
        onTapResetHole: @escaping () -> Void,
        onTapOpenHoleHint: (() -> Void)? = nil
    ) {
        self.prepared = prepared
        self.selectedCandidate = selectedCandidate
        self.relatedTypeclassNode = relatedTypeclassNode
        self.isCompactPhone = isCompactPhone
        self.isCompactViewport = isCompactViewport
        self.holeMismatchShakeTrigger = holeMismatchShakeTrigger
        self.onTapResetHole = onTapResetHole
        self.onTapOpenHoleHint = onTapOpenHoleHint
    }

    private var effectiveDark: Bool {
        palette.isDark || (palette.isAdaptive && colorScheme == .dark)
    }

    private var candidate: TypedHoleCandidate? { selectedCandidate?.candidate }
    private var isSolved: Bool { candidate?.isValid == true }
    private var isWrong: Bool { candidate?.isValid == false }
    private var holeText: String { candidate?.code ?? prepared.hole.holeDisplay }

    private var holeAccent: Color {
        if isSolved { return palette.jade }
        if isWrong { return palette.vermilion }
        return DuolingoTactileIconKind.graph.foregroundAccent(isDark: effectiveDark)
    }

    private var holeFillTint: Color {
        if isSolved { return palette.jadeTint }
        if isWrong { return palette.vermilionTint }
        return DuolingoTactileIconKind.graph.tintFill(isDark: effectiveDark).opacity(effectiveDark ? 0.65 : 0.78)
    }

    private var slotSpring: Animation? {
        reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.78)
    }

    var body: some View {
        let hole = prepared.hole

        VStack(alignment: .leading, spacing: isCompactPhone ? 12 : 16) {
            expressionPlate(hole: hole)

            GeckoTypeSignatureDiagram(
                title: isCompactPhone ? "类型拼图" : "类型结构图谱",
                methodName: nil,
                signature: hole.inferredHoleType,
                holeState: geckoHoleState(for: hole),
                candidateComparison: geckoCandidateComparison,
                contextBlueprint: isCompactPhone ? nil : geckoContextBlueprint(for: relatedTypeclassNode),
                surfaceStyle: .workbench
            )
            .animation(slotSpring, value: selectedCandidate?.id)
        }
    }

    // MARK: - Expression Plate

    private func expressionPlate(hole: TypedHoleChallenge) -> some View {
        let filledExpression = "\(hole.exprBefore)\(holeText)\(hole.exprAfter)"

        let expressionContent = ViewThatFits(in: .horizontal) {
            singleLineExpression(hole: hole, pointSize: isCompactViewport ? 16.5 : 19.5)
            singleLineExpression(hole: hole, pointSize: isCompactViewport ? 14.5 : 16.0)
            wrappingExpression(hole: hole, pointSize: isCompactViewport ? 14.0 : 15.0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .textSelection(.enabled)

        return VStack(alignment: .leading, spacing: 10) {
            if isCompactPhone {
                expressionContent
            } else if isCompactViewport && candidate != nil {
                VStack(alignment: .leading, spacing: 10) {
                    expressionContent
                    HStack {
                        Spacer(minLength: 0)
                        resetButton
                    }
                }
            } else {
                HStack(alignment: .center, spacing: 12) {
                    expressionContent
                    if candidate != nil { resetButton }
                }
            }

            if isCompactPhone, isSolved, let evalResult = candidate?.evalResult, !evalResult.isEmpty {
                InlineCodeOutputStrip(
                    output: evalResult,
                    tone: .success,
                    symbol: "⇒",
                    compact: true,
                    accessiblePrefix: "求值结果"
                )
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.horizontal, isCompactViewport ? 14 : 18)
        .padding(.vertical, candidate != nil ? 12 : (isCompactViewport ? 15 : 20))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous).fill(palette.codeWell))
        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(
                    candidate != nil ? holeAccent.opacity(0.48) : palette.hairline,
                    lineWidth: candidate != nil ? 1.25 : 0.5
                )
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        .animation(slotSpring, value: selectedCandidate?.id)
        .draggable(filledExpression)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Typed Hole 表达式：\(filledExpression)，空洞推断类型 \(hole.inferredHoleType)")
    }

    private var resetButton: some View {
        StudioResetButton(
            title: "重置",
            reduceMotion: reduceMotion,
            accessibilityLabel: "重置表达式为空洞占位符"
        ) {
            onTapResetHole()
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    // MARK: - Directly Tappable Dashed `_` Puzzle Socket

    private func directTapHoleSocketChip(pointSize: CGFloat, allowWrap: Bool) -> some View {
        let isFilled = candidate != nil
        let shape = RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)

        return Button {
            StudioHaptics.selection()
            if isFilled {
                onTapResetHole()
            } else {
                onTapOpenHoleHint?()
            }
        } label: {
            HStack(spacing: 4) {
                if isSolved || isWrong {
                    Image(systemName: isSolved ? "checkmark" : "xmark")
                        .font(.system(size: max(9.5, pointSize * 0.6), weight: .bold))
                        .foregroundStyle(holeAccent)
                        .accessibilityHidden(true)
                }

                Text(holeText)
                    .font(EditorialFonts.scaledCode(pointSize, weight: .bold, scale: fontScale))
                    .foregroundStyle(holeAccent)
                    .multilineTextAlignment(.leading)
            }
            .frame(minWidth: isFilled ? nil : 30)
            .padding(.horizontal, pointSize >= 18 ? 10 : 8)
            .padding(.vertical, pointSize >= 18 ? 4 : 3)
            .background(shape.fill(holeFillTint))
            .overlay(
                shape.strokeBorder(
                    holeAccent.opacity(isSolved ? 0.85 : 0.78),
                    style: isSolved
                        ? StrokeStyle(lineWidth: 1.45)
                        : StrokeStyle(lineWidth: 1.4, lineCap: .round, dash: [4.5, 3])
                )
            )
            .fixedSize(horizontal: !allowWrap, vertical: allowWrap)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 4)
        .contentTransition(.opacity)
        .editorialShake(trigger: holeMismatchShakeTrigger, amplitude: 6)
        .accessibilityLabel(
            isFilled
                ? (isSolved ? "已填入 \(holeText)，轻点清空重填" : "类型冲突 \(holeText)，轻点清空")
                : "类型空洞 \(holeText)，轻点查看下方候选拼图"
        )
        .accessibilityIdentifier("typed_holes_direct_slot_button")
    }

    private func singleLineExpression(hole: TypedHoleChallenge, pointSize: CGFloat) -> some View {
        let exprFont = EditorialFonts.scaledCode(pointSize, scale: fontScale)
        return HStack(alignment: .center, spacing: 0) {
            if !hole.exprBefore.isEmpty {
                Text(prepared.highlightedExprBefore)
                    .font(exprFont)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            directTapHoleSocketChip(pointSize: pointSize, allowWrap: false)
            if !hole.exprAfter.isEmpty {
                Text(prepared.highlightedExprAfter)
                    .font(exprFont)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func wrappingExpression(hole: TypedHoleChallenge, pointSize: CGFloat) -> some View {
        let exprFont = EditorialFonts.scaledCode(pointSize, scale: fontScale)
        return GeckoCenteredFlowLayout(horizontalSpacing: 0, verticalSpacing: 8) {
            if !hole.exprBefore.isEmpty {
                Text(prepared.highlightedExprBefore)
                    .font(exprFont)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            directTapHoleSocketChip(pointSize: pointSize, allowWrap: true)
            if !hole.exprAfter.isEmpty {
                Text(prepared.highlightedExprAfter)
                    .font(exprFont)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Gecko Diagram Adapters

    private func geckoHoleState(for hole: TypedHoleChallenge) -> GeckoHoleSocketState {
        guard let candidate else { return .open(placeholder: hole.holeDisplay) }
        return candidate.isValid
            ? .unified(code: candidate.code)
            : .mismatch(placeholder: hole.holeDisplay, attemptedCode: candidate.code)
    }

    private var geckoCandidateComparison: GeckoCandidateComparison? {
        candidate.map {
            GeckoCandidateComparison(code: $0.code, typeSignature: $0.typeSignature, isValid: $0.isValid)
        }
    }

    private func geckoContextBlueprint(for node: TypeclassNode?) -> GeckoContextBlueprint? {
        guard let node,
              let primary = GeckoTypeSignatureParser.extractPrimaryMethod(for: node) else {
            return nil
        }
        return GeckoContextBlueprint(
            typeclassName: node.id,
            methodName: primary.methodName,
            typeSignature: primary.typeSignature
        )
    }
}
