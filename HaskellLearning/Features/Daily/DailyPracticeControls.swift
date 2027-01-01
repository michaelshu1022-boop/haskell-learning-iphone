import Foundation
import SwiftUI

// MARK: - Inline Short Reduction (3–5 Steps)

struct DailyInlineReductionCardView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    let scenario: ReductionScenario
    let variant: ReductionVariant
    let estimatedMinutes: Int
    @Binding var reductionStepIndex: Int
    let reductionSolved: Bool
    /// Non-nil only for the `lazy-sharing` / `let-sharing` pocket prototype.
    var lazySharingPocket: Binding<DailyLazySharingPocketProgress>?
    var onLazySharingUnpack: (() -> Void)?

    @State private var maxVisitedStepIndex: Int = 0

    internal init(
        scenario: ReductionScenario,
        variant: ReductionVariant,
        estimatedMinutes: Int,
        reductionStepIndex: Binding<Int>,
        reductionSolved: Bool,
        lazySharingPocket: Binding<DailyLazySharingPocketProgress>? = nil,
        onLazySharingUnpack: (() -> Void)? = nil
    ) {
        self.scenario = scenario
        self.variant = variant
        self.estimatedMinutes = estimatedMinutes
        self._reductionStepIndex = reductionStepIndex
        self.reductionSolved = reductionSolved
        self.lazySharingPocket = lazySharingPocket
        self.onLazySharingUnpack = onLazySharingUnpack
    }

    private var usesLazySharingPocket: Bool {
        DailyLazySharingPocketGate.applies(scenario: scenario, variant: variant)
    }

    private var isRegularWidth: Bool {
        horizontalSizeClass == .regular
    }

    var body: some View {
        let steps = variant.steps
        let safeIndex = min(max(reductionStepIndex, 0), max(steps.count - 1, 0))
        let isNormalForm = safeIndex >= max(steps.count - 1, 0)
        let trimmedTagline = scenario.tagline.trimmingCharacters(in: .whitespacesAndNewlines)

        VStack(alignment: .leading, spacing: MicroLessonRhythm.stageSpacing) {
            // Stage 1: Prompt directly on palette.canvas (zero duplicate duration)
            VStack(alignment: .leading, spacing: MicroLessonRhythm.compactSpacing) {
                Text(scenario.title)
                    .font(MicroLessonTypography.title(scale: fontScale, serif: true))
                    .lineSpacing(MicroLessonTypography.titleLineSpacing(for: fontScale))
                    .foregroundStyle(palette.ink)
                    .fixedSize(horizontal: false, vertical: true)

                Text(isRegularWidth ? "\(variant.label) · 共 \(variant.rewriteCount) 步归约" : "\(variant.label) · \(variant.rewriteCount) 步")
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

            if usesLazySharingPocket, let pocketBinding = lazySharingPocket {
                DailyLazySharingPocketView(
                    progress: pocketBinding,
                    expression: variant.expression,
                    onUnpack: { onLazySharingUnpack?() },
                    onJudgmentResolved: { _ in }
                )
            }

            if steps.indices.contains(safeIndex) {
                let step = steps[safeIndex]
                let pocketUnpacked = lazySharingPocket?.wrappedValue.hasUnpacked == true
                let hideSealedExpression = usesLazySharingPocket
                    && !pocketUnpacked
                    && safeIndex == 0
                let displayedCopy = usesLazySharingPocket
                    ? DailyLazySharingPocketCatalog.displayStepCopy(
                        rule: step.rule,
                        explanation: step.explanation,
                        heapNote: step.heapNote,
                        hasUnpacked: pocketUnpacked
                    )
                    : (rule: step.rule, explanation: step.explanation, heapNote: step.heapNote)

                // Stage 2: Interactive Reduction Track + Single-Layer Expression Plate
                VStack(alignment: .leading, spacing: MicroLessonRhythm.blockSpacing) {
                    SegmentedStepTrack(
                        totalSteps: steps.count,
                        currentIndex: safeIndex,
                        completedIndices: isNormalForm ? Set(0..<steps.count) : Set(0..<safeIndex),
                        barHeight: 6,
                        spacing: 6,
                        onSelectIndex: { targetIndex in
                            let jumpLimit = max(safeIndex, maxVisitedStepIndex)
                            guard targetIndex <= jumpLimit, targetIndex != safeIndex else { return }
                            EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                                reductionStepIndex = targetIndex
                            }
                        },
                        accessibilityText: "归约进度：第 \(safeIndex + 1) 个状态，共 \(steps.count) 个状态，轻点已走过的状态可直接回看"
                    )

                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .center, spacing: 8) {
                            if isNormalForm {
                                HStack(spacing: 6) {
                                    StudioNormalFormSealLottie(size: 20, isPlaying: !reduceMotion)
                                    CompactVisualStateChip(
                                        icon: "checkmark",
                                        compactLabel: "NF",
                                        regularLabel: "最简范式",
                                        tone: .verified,
                                        isCompact: !isRegularWidth,
                                        accessibilityText: "已达最简范式 Normal Form"
                                    )
                                }
                            } else {
                                Circle()
                                    .fill(DuolingoTactileIconKind.reduction.faceColor)
                                    .frame(width: 7, height: 7)
                                    .accessibilityHidden(true)
                            }

                            Text(displayedCopy.rule)
                                .font(MicroLessonTypography.metaCode(scale: fontScale))
                                .foregroundStyle(isNormalForm ? palette.mutedInk : palette.secondaryInk)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)

                            Spacer(minLength: 4)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel(isNormalForm ? "已达最简范式，\(displayedCopy.rule)" : "第 \(safeIndex + 1) 态，共 \(steps.count) 态，\(displayedCopy.rule)")

                        HairlineDivider()

                        if hideSealedExpression {
                            Text("表达式封在上方待算小包里，猜对次数后再拆开。")
                                .font(MicroLessonTypography.compactBody(scale: fontScale))
                                .foregroundStyle(palette.secondaryInk)
                                .fixedSize(horizontal: false, vertical: true)
                        } else {
                            reductionExpressionText(step: step, isNormalForm: isNormalForm)
                                .font(EditorialFonts.scaledCode(15, weight: .medium, scale: fontScale))
                                .lineSpacing(6)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding(MicroLessonRhythm.surfacePadding)
                    .microLessonTintedSurface(
                        palette: palette,
                        tint: palette.codeWell,
                        border: isNormalForm ? palette.jade.opacity(palette.isDark ? 0.55 : 0.45) : nil,
                        cornerRadius: StudioRadius.md
                    )

                    if !hideSealedExpression {
                        EditorialInlineText(
                            displayedCopy.explanation,
                            font: MicroLessonTypography.compactBody(scale: fontScale),
                            color: palette.ink,
                            codePointSize: fontScale.scaledCodePoints(13.5),
                            lineSpacing: MicroLessonTypography.compactBodyLineSpacing(for: fontScale),
                            scalesWithEnvironment: false
                        )

                        if let heap = displayedCopy.heapNote, !heap.isEmpty {
                            heapStatusCallout(step: step, heapNote: heap, isNormalForm: isNormalForm)
                        }
                    }
                }

                // Stage 3: Normal Form Insight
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
        .onAppear {
            maxVisitedStepIndex = max(maxVisitedStepIndex, reductionStepIndex)
        }
        .onChange(of: reductionStepIndex) { _, newValue in
            if newValue > maxVisitedStepIndex {
                maxVisitedStepIndex = newValue
            }
        }
    }

    private func heapStatusCallout(step: ReductionStep, heapNote: String, isNormalForm: Bool) -> some View {
        let token = heapChipToken(for: step.ruleKind, isNormalForm: isNormalForm)
        let tone = heapChipTone(for: step.ruleKind, isNormalForm: isNormalForm)
        return VStack(alignment: .leading, spacing: 6) {
            CompactVisualStateChip(
                icon: "memorychip",
                compactLabel: token.compact,
                regularLabel: token.regular,
                tone: tone,
                isCompact: !isRegularWidth,
                accessibilityText: "堆与 Thunk 状态：\(token.regular)"
            )
            EditorialInlineText(
                heapNote,
                font: MicroLessonTypography.compactBody(scale: fontScale),
                color: palette.ink,
                codePointSize: fontScale.scaledCodePoints(13),
                lineSpacing: MicroLessonTypography.compactBodyLineSpacing(for: fontScale),
                scalesWithEnvironment: false
            )
        }
        .padding(.leading, 18)
        .padding(.trailing, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .microLessonAccentRailCallout(palette: palette, accent: palette.accent)
    }

    private func heapChipToken(for ruleKind: String, isNormalForm: Bool) -> (compact: String, regular: String) {
        if isNormalForm || ruleKind == "normal" {
            return ("NF", "最简范式 NF")
        }
        switch ruleKind {
        case "thunk": return ("Thunk", "惰性 Thunk")
        case "share": return ("共享", "图归约共享")
        case "whnf": return ("WHNF", "弱头范式 WHNF")
        case "shortcircuit": return ("短路", "短路求值")
        default: return ("Heap", "堆求值状态")
        }
    }

    private func heapChipTone(for ruleKind: String, isNormalForm: Bool) -> CompactVisualStateChip.Tone {
        if isNormalForm || ruleKind == "normal" || ruleKind == "share" {
            return .verified
        }
        return ruleKind == "thunk" ? .warning : .accent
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
