import Foundation
import SwiftUI

// MARK: - Step 2: Inline Interactive Practice (Short Reduction OR Typed Hole)

struct DailyPracticeStepView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    let task: DailyPracticeTask
    let onOpenFullStudio: (AppMode) -> Void
    let onCelebration: (StudioCelebrationKind, String, String?) -> Void
    let onComplete: () -> Void

    @State private var selectedKind: DailyPracticeKind
    // Reduction stepper state
    @State private var reductionStepIndex: Int = 0
    @State private var reductionSolved: Bool = false
    // Typed Hole state
    @State private var selectedCandidateId: String? = nil
    @State private var verifiedCandidateId: String? = nil
    @State private var holeSolved: Bool = false
    @State private var wrongHoleShake: CGFloat = 0

    init(
        task: DailyPracticeTask,
        onOpenFullStudio: @escaping (AppMode) -> Void,
        onCelebration: @escaping (StudioCelebrationKind, String, String?) -> Void,
        onComplete: @escaping () -> Void
    ) {
        self.task = task
        self.onOpenFullStudio = onOpenFullStudio
        self.onCelebration = onCelebration
        self.onComplete = onComplete
        self._selectedKind = State(initialValue: task.effectiveKind(preferred: nil))
    }

    private var activeKind: DailyPracticeKind {
        task.effectiveKind(preferred: selectedKind)
    }

    private var isPracticeSolved: Bool {
        switch activeKind {
        case .reduction:
            guard let variant = task.reductionVariant, !variant.steps.isEmpty else {
                return true
            }
            return reductionSolved
        case .typedHole:
            guard task.typedHole != nil else {
                return true
            }
            return holeSolved
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    practiceHeader

                    switch activeKind {
                    case .reduction:
                        if let scenario = task.reductionScenario, let variant = task.reductionVariant {
                            DailyInlineReductionCardView(
                                scenario: scenario,
                                variant: variant,
                                estimatedMinutes: task.estimatedMinutes,
                                reductionStepIndex: $reductionStepIndex,
                                reductionSolved: reductionSolved
                            )
                        } else {
                            fallbackEmptyPractice
                        }
                    case .typedHole:
                        if let hole = task.typedHole {
                            DailyInlineTypedHoleCardView(
                                hole: hole,
                                estimatedMinutes: task.estimatedMinutes,
                                selectedCandidateId: $selectedCandidateId,
                                verifiedCandidateId: $verifiedCandidateId,
                                holeSolved: holeSolved,
                                wrongHoleShake: wrongHoleShake
                            )
                        } else {
                            fallbackEmptyPractice
                        }
                    }

                    // Optional non-intrusive link to full studio workspace
                    Button {
                        StudioHaptics.selection()
                        onOpenFullStudio(activeKind == .reduction ? .reduction : .typeclass)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: activeKind == .reduction ? "arrow.triangle.branch" : "point.3.connected.trianglepath.dotted")
                                .font(.caption.weight(.semibold))
                            Text(activeKind == .reduction ? "打开完整归约实验室" : "打开完整 Typed Holes 工坊")
                                .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                            Image(systemName: "arrow.up.right")
                                .font(.caption2.weight(.bold))
                        }
                        .foregroundStyle(palette.secondaryInk)
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .dailyAdaptiveColumn(isRegular: horizontalSizeClass == .regular)
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
            }

            // ONE prominent tactile primary CTA at the bottom
            pinnedPracticeBottomBar
        }
    }

    private var practiceHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("步骤 2 · 动手微练习")
                    .font(EditorialFonts.scaled(11.5, weight: .bold, scale: fontScale))
                    .foregroundStyle(activeKind.iconKind.foregroundAccent(isDark: palette.isDark))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(
                        Capsule(style: .continuous)
                            .fill(activeKind.iconKind.tintFill(isDark: palette.isDark))
                    )

                Spacer(minLength: 4)

                if task.canSwitchModality {
                    HStack(spacing: 4) {
                        ForEach(DailyPracticeKind.allCases) { kind in
                            let isSelected = activeKind == kind
                            Button {
                                StudioHaptics.selection()
                                EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                                    selectedKind = kind
                                }
                            } label: {
                                Text(kind.title)
                                    .font(EditorialFonts.scaled(11.5, weight: isSelected ? .bold : .medium, scale: fontScale))
                                    .foregroundStyle(isSelected ? kind.iconKind.foregroundAccent(isDark: palette.isDark) : palette.secondaryInk)
                                    .padding(.horizontal, 10)
                                    .frame(minHeight: 34)
                                    .background(
                                        Capsule(style: .continuous)
                                            .fill(isSelected ? kind.iconKind.tintFill(isDark: palette.isDark) : palette.folio)
                                    )
                            }
                            .buttonStyle(.plain)
                            .frame(minHeight: EditorialMetrics.minTapTarget)
                            .contentShape(Rectangle())
                        }
                    }
                }
            }
        }
    }

    private var fallbackEmptyPractice: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("正在载入本章微练习…")
                .font(EditorialFonts.scaledCardTitle(fontScale))
                .foregroundStyle(palette.ink)
            Text("你也可以直接继续下一步速查对照卡。")
                .font(EditorialFonts.scaledFootnote(fontScale))
                .foregroundStyle(palette.secondaryInk)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .craftTactileCard(palette: palette, cornerRadius: StudioRadius.md)
    }

    // MARK: Single Pinned Primary Tactile CTA

    private var pinnedPracticeBottomBar: some View {
        VStack(spacing: 0) {
            HairlineDivider(structural: true)

            Group {
                switch activeKind {
                case .reduction:
                    reductionPrimaryCTA
                case .typedHole:
                    typedHolePrimaryCTA
                }
            }
            .dailyAdaptiveColumn(isRegular: horizontalSizeClass == .regular)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .background(palette.elevatedSurface.ignoresSafeArea(edges: .bottom))
    }

    @ViewBuilder
    private var reductionPrimaryCTA: some View {
        if let variant = task.reductionVariant, !variant.steps.isEmpty {
            let lastIdx = variant.steps.count - 1
            let isAtNormalForm = reductionStepIndex >= lastIdx && isPracticeSolved

            Button {
                if isAtNormalForm {
                    StudioHaptics.impact()
                    onComplete()
                } else {
                    let nextIdx = min(reductionStepIndex + 1, lastIdx)
                    EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                        reductionStepIndex = nextIdx
                    }
                    if nextIdx >= lastIdx {
                        reductionSolved = true
                        StudioHaptics.success()
                        let nfFeedback = CompanionVoice.reductionNormalForm(
                            key: task.reductionScenario?.id ?? task.taskId
                        )
                        onCelebration(.normalForm, nfFeedback.title, nfFeedback.subtitle)
                        store.showHud(
                            icon: "checkmark.seal.fill",
                            message: nfFeedback.toast,
                            badge: "2/3",
                            tone: .jade
                        )
                    } else {
                        StudioHaptics.selection()
                    }
                }
            } label: {
                HStack(spacing: 7) {
                    Text(
                        isAtNormalForm
                            ? "走起，看看速查对照"
                            : (lastIdx > 0 ? "拆这一步！（\(reductionStepIndex + 1)/\(lastIdx)）" : "验证最简范式")
                    )
                    .font(EditorialFonts.scaled(15, weight: .bold, scale: fontScale))
                    Image(systemName: isAtNormalForm ? "arrow.right" : "play.fill")
                        .font(.caption.weight(.bold))
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(
                DuolingoTactileButtonStyle(
                    kind: .reduction,
                    foregroundColor: .white,
                    cornerRadius: 14,
                    lipHeight: 3.5
                )
            )
            .accessibilityIdentifier("dailyPracticeReductionCTA")
        } else {
            Button {
                StudioHaptics.impact()
                onComplete()
            } label: {
                Text("继续下一步")
                    .font(EditorialFonts.scaled(15, weight: .bold, scale: fontScale))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(DuolingoTactileButtonStyle(kind: .reduction))
        }
    }

    @ViewBuilder
    private var typedHolePrimaryCTA: some View {
        if let hole = task.typedHole {
            let canProceed = holeSolved && isPracticeSolved
            Button {
                if canProceed {
                    StudioHaptics.impact()
                    onComplete()
                } else if let chosenId = selectedCandidateId,
                          let candidate = hole.candidates.first(where: { $0.id == chosenId }) {
                    verifiedCandidateId = chosenId
                    store.recordTypedHoleSelection(
                        holeId: hole.id,
                        candidateId: candidate.id,
                        isSolved: candidate.isValid
                    )
                    if candidate.isValid {
                        holeSolved = true
                        StudioHaptics.success()
                        let feedback = CompanionVoice.typedHoleSuccess(
                            key: hole.id,
                            typeText: hole.inferredHoleType
                        )
                        onCelebration(.verification, feedback.title, feedback.subtitle)
                        store.showHud(
                            icon: "checkmark.circle.fill",
                            message: feedback.toast,
                            badge: "2/3",
                            tone: .jade
                        )
                    } else {
                        StudioHaptics.softError()
                        if !reduceMotion {
                            withAnimation(EditorialMotion.gentleShake) {
                                wrongHoleShake += 1
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 7) {
                    Text(canProceed ? "走起，看看速查对照" : "塞进空洞试试看")
                        .font(EditorialFonts.scaled(15, weight: .bold, scale: fontScale))
                    Image(systemName: canProceed ? "arrow.right" : "checkmark")
                        .font(.caption.weight(.bold))
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(
                DuolingoTactileButtonStyle(
                    kind: canProceed ? .reduction : .graph,
                    foregroundColor: .white,
                    cornerRadius: 14,
                    lipHeight: 3.5
                )
            )
            .disabled(!canProceed && selectedCandidateId == nil)
            .accessibilityIdentifier("dailyPracticeTypedHoleCTA")
        } else {
            Button {
                StudioHaptics.impact()
                onComplete()
            } label: {
                Text("继续下一步")
                    .font(EditorialFonts.scaled(15, weight: .bold, scale: fontScale))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(DuolingoTactileButtonStyle(kind: .graph))
        }
    }
}
