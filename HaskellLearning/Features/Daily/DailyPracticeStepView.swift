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
    let onSolved: (DailyPracticeKind, String) -> Void
    let onComplete: () -> Void

    @State private var selectedKind: DailyPracticeKind
    // Reduction stepper state
    @State private var reductionStepIndex: Int = 0
    @State private var reductionSolved: Bool = false
    /// Pocket gate for `lazy-sharing` / `let-sharing` only; ignored by every other variant.
    @State private var lazySharingPocket = DailyLazySharingPocketProgress()
    // Typed Hole state
    @State private var selectedCandidateId: String? = nil
    @State private var verifiedCandidateId: String? = nil
    @State private var holeSolved: Bool = false
    @State private var wrongHoleShake: CGFloat = 0

    private var usesLazySharingPocket: Bool {
        DailyLazySharingPocketGate.applies(
            scenario: task.reductionScenario,
            variant: task.reductionVariant
        )
    }

    init(
        task: DailyPracticeTask,
        onOpenFullStudio: @escaping (AppMode) -> Void,
        onSolved: @escaping (DailyPracticeKind, String) -> Void,
        onComplete: @escaping () -> Void
    ) {
        self.task = task
        self.onOpenFullStudio = onOpenFullStudio
        self.onSolved = onSolved
        self.onComplete = onComplete
        self._selectedKind = State(initialValue: task.effectiveKind(preferred: nil))
    }

    private var isRegularWidth: Bool {
        horizontalSizeClass == .regular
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
            if usesLazySharingPocket {
                let lastIdx = max(variant.steps.count - 1, 0)
                return lazySharingPocket.allowsCompletion(atNormalForm: reductionStepIndex >= lastIdx)
            }
            return reductionSolved
        case .typedHole:
            guard task.typedHole != nil else {
                return true
            }
            return holeSolved
        case .predictOutput, .orderSteps:
            return false
        }
    }

    var body: some View {
        switch activeKind {
        case .predictOutput, .orderSteps:
            if let drill = task.sectionDrill {
                DailySectionDrillHostView(
                    drill: drill,
                    kind: activeKind,
                    estimatedMinutes: task.estimatedMinutes,
                    onSolved: { onSolved(activeKind, drill.id) },
                    onComplete: onComplete,
                    onOpenReader: { onOpenFullStudio(.reader) }
                )
            } else {
                fallbackEmptyPractice
                    .padding(18)
            }
        case .reduction, .typedHole:
            VStack(spacing: 0) {
                ScrollViewReader { scrollProxy in
                    ScrollView {
                        lessonContent
                    }
                    .onChange(of: verifiedCandidateId) { _, candidateId in
                        guard let candidateId else { return }
                        scrollToFeedback(for: candidateId, proxy: scrollProxy)
                    }
                }

                // ONE prominent tactile primary CTA at the bottom
                pinnedPracticeBottomBar
            }
        }
    }

    /// Waits for the callout to be laid out; scrolling in the same update would target a missing view.
    private func scrollToFeedback(for candidateId: String, proxy: ScrollViewProxy) {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(50))
            EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                proxy.scrollTo(DailyInlineTypedHoleCardView.feedbackAnchorId(for: candidateId), anchor: .bottom)
            }
        }
    }

    private var lessonContent: some View {
        VStack(alignment: .leading, spacing: MicroLessonRhythm.stageSpacing) {
            VStack(alignment: .leading, spacing: MicroLessonRhythm.compactSpacing) {
                practiceHeader

                switch activeKind {
                case .reduction:
                    if let scenario = task.reductionScenario, let variant = task.reductionVariant {
                        DailyInlineReductionCardView(
                            scenario: scenario,
                            variant: variant,
                            estimatedMinutes: task.estimatedMinutes,
                            reductionStepIndex: $reductionStepIndex,
                            reductionSolved: isPracticeSolved,
                            lazySharingPocket: usesLazySharingPocket ? $lazySharingPocket : nil,
                            onLazySharingUnpack: usesLazySharingPocket ? { unpackLazySharingPocket() } : nil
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
                case .predictOutput, .orderSteps:
                    EmptyView()
                }
            }

            // Quiet secondary link to full studio workspace
            Button {
                StudioHaptics.selection()
                onOpenFullStudio(activeKind == .reduction ? .reduction : .typeclass)
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: activeKind == .reduction ? "arrow.triangle.branch" : "point.3.connected.trianglepath.dotted")
                        .font(.caption.weight(.semibold))
                        .accessibilityHidden(true)
                    Text(
                        activeKind == .reduction
                            ? (isRegularWidth ? "打开完整归约实验室" : "完整归约实验室")
                            : (isRegularWidth ? "打开完整 Typed Holes 工坊" : "完整 Typed Holes 工坊")
                    )
                    .font(MicroLessonTypography.meta(scale: fontScale))
                    Image(systemName: "arrow.up.right")
                        .font(.caption2.weight(.bold))
                        .accessibilityHidden(true)
                }
                .foregroundStyle(palette.secondaryInk)
                .frame(minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(activeKind == .reduction ? "打开完整归约实验室" : "打开完整 Typed Holes 工坊")
        }
        .dailyAdaptiveColumn(isRegular: isRegularWidth)
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
    }

    private var practiceHeader: some View {
        let modeTitle = activeKind.title
        let headerMeta = isRegularWidth
            ? "\(modeTitle) · 约 \(task.estimatedMinutes) 分钟"
            : modeTitle

        return HStack(alignment: .center, spacing: MicroLessonRhythm.compactSpacing) {
            Text(headerMeta)
                .font(MicroLessonTypography.metaCode(scale: fontScale))
                .foregroundStyle(palette.mutedInk)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .accessibilityLabel("步骤 2，\(modeTitle)，约 \(task.estimatedMinutes) 分钟")

            Spacer(minLength: 8)

            if task.canSwitchModality {
                Menu {
                    ForEach(task.availableKinds) { kind in
                        Button {
                            StudioHaptics.selection()
                            EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                                selectedKind = kind
                            }
                        } label: {
                            if activeKind == kind {
                                Label(kind.title, systemImage: "checkmark")
                            } else {
                                Text(kind.title)
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        if isRegularWidth {
                            Text("切换题型")
                                .font(MicroLessonTypography.meta(scale: fontScale))
                        }
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.caption.weight(.semibold))
                            .accessibilityHidden(true)
                    }
                    .foregroundStyle(palette.secondaryInk)
                    .frame(
                        minWidth: isRegularWidth ? nil : EditorialMetrics.minTapTarget,
                        minHeight: EditorialMetrics.minTapTarget,
                        alignment: .trailing
                    )
                    .contentShape(Rectangle())
                }
                .accessibilityLabel("切换题型")
                .accessibilityValue(activeKind.title)
            }
        }
    }

    private var fallbackEmptyPractice: some View {
        VStack(alignment: .leading, spacing: MicroLessonRhythm.compactSpacing) {
            Text("今天没有配套练习")
                .font(MicroLessonTypography.subheading(scale: fontScale))
                .foregroundStyle(palette.ink)
            Text("你也可以直接继续下一步速查对照卡。")
                .font(MicroLessonTypography.compactBody(scale: fontScale))
                .lineSpacing(MicroLessonTypography.compactBodyLineSpacing(for: fontScale))
                .foregroundStyle(palette.secondaryInk)
        }
        .padding(MicroLessonRhythm.surfacePadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .microLessonTintedSurface(palette: palette)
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
                case .predictOutput, .orderSteps:
                    EmptyView()
                }
            }
            .dailyAdaptiveColumn(isRegular: isRegularWidth)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .background(palette.elevatedSurface.ignoresSafeArea(edges: .bottom))
    }

    @ViewBuilder
    private var reductionPrimaryCTA: some View {
        if let variant = task.reductionVariant, !variant.steps.isEmpty {
            let lastIdx = variant.steps.count - 1
            let pocket = usesLazySharingPocket
            let canFinish = reductionStepIndex >= lastIdx && isPracticeSolved
            let needsJudgment = pocket && !lazySharingPocket.judgmentPassed
            let needsUnpack = pocket && lazySharingPocket.judgmentPassed && !lazySharingPocket.hasUnpacked
            let ctaLabel: String = {
                if canFinish {
                    return isRegularWidth ? "走起，看看速查对照" : "下一步"
                }
                if needsJudgment {
                    return "先完成上方判断"
                }
                if needsUnpack {
                    return "拆开口袋"
                }
                return lastIdx > 0 ? "拆一步" : (isRegularWidth ? "验证最简范式" : "验证范式")
            }()
            let ctaAccessibilityLabel: String = {
                if canFinish { return "已完成归约，进入下一步速查对照" }
                if needsJudgment { return "先选出加法会算几次，再继续归约" }
                if needsUnpack { return "拆开待算小包" }
                return lastIdx > 0
                    ? "拆解下一步，当前第 \(reductionStepIndex + 1) 步，共 \(lastIdx) 步"
                    : "验证最简范式"
            }()

            Button {
                handleReductionCTA(variant: variant, lastIdx: lastIdx, canFinish: canFinish, needsUnpack: needsUnpack)
            } label: {
                HStack(spacing: 7) {
                    Text(ctaLabel)
                        .font(EditorialFonts.scaled(15, weight: .bold, scale: fontScale))
                    Image(systemName: canFinish ? "arrow.right" : (needsUnpack ? "shippingbox" : "play.fill"))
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
            .disabled(needsJudgment)
            .accessibilityLabel(ctaAccessibilityLabel)
            .accessibilityIdentifier("dailyPracticeReductionCTA")
        } else {
            Button {
                StudioHaptics.impact()
                onComplete()
            } label: {
                Text("下一步")
                    .font(EditorialFonts.scaled(15, weight: .bold, scale: fontScale))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(DuolingoTactileButtonStyle(kind: .reduction))
            .accessibilityLabel("继续下一步")
        }
    }

    private func handleReductionCTA(
        variant: ReductionVariant,
        lastIdx: Int,
        canFinish: Bool,
        needsUnpack: Bool
    ) {
        if canFinish {
            StudioHaptics.impact()
            onComplete()
            return
        }
        if needsUnpack {
            unpackLazySharingPocket()
            return
        }
        if usesLazySharingPocket,
           !lazySharingPocket.allowsStepAdvance(fromStepIndex: reductionStepIndex) {
            StudioHaptics.softError()
            return
        }

        let nextIdx = min(reductionStepIndex + 1, lastIdx)
        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
            reductionStepIndex = nextIdx
        }
        if nextIdx >= lastIdx {
            if !usesLazySharingPocket || lazySharingPocket.judgmentPassed {
                reductionSolved = true
                onSolved(.reduction, variant.id)
                StudioHaptics.success()
            }
        } else {
            StudioHaptics.selection()
        }
    }

    private func unpackLazySharingPocket() {
        guard usesLazySharingPocket else { return }
        let opened = lazySharingPocket.unpackIfAllowed()
        guard opened else {
            StudioHaptics.softError()
            return
        }
        StudioHaptics.selection()
        // Skip sealed / mid-unpack narration so the lower step copy matches the opened capsule.
        if let variant = task.reductionVariant, variant.steps.count > 1 {
            let openedIndex = DailyLazySharingPocketCatalog.stepIndexAfterUnpack(stepCount: variant.steps.count)
            if reductionStepIndex < openedIndex {
                EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                    reductionStepIndex = openedIndex
                }
            }
        }
    }

    @ViewBuilder
    private var typedHolePrimaryCTA: some View {
        if let hole = task.typedHole {
            let canProceed = holeSolved && isPracticeSolved
            let ctaLabel: String = canProceed
                ? (isRegularWidth ? "走起，看看速查对照" : "下一步")
                : (isRegularWidth ? "塞进空洞试试看" : "验证填空")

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
                        onSolved(.typedHole, hole.id)
                        StudioHaptics.success()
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
                    Text(ctaLabel)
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
            .accessibilityLabel(canProceed ? "已完成填空，进入下一步速查对照" : "将所选表达式填入空洞并验证")
            .accessibilityIdentifier("dailyPracticeTypedHoleCTA")
        } else {
            Button {
                StudioHaptics.impact()
                onComplete()
            } label: {
                Text("下一步")
                    .font(EditorialFonts.scaled(15, weight: .bold, scale: fontScale))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(DuolingoTactileButtonStyle(kind: .graph))
            .accessibilityLabel("继续下一步")
        }
    }
}
