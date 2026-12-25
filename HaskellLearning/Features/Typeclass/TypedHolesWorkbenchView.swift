import SwiftUI
import UIKit

// MARK: - Zero-Lag Pre-Warmed Typed Holes Workbench (`TypedHolesWorkbenchView`)

/// Pure-GPU 0.14s `.easeOut` content cross-fade inside persistent scroll chrome on hole switch:
/// never tears down the `ScrollView` and never triggers a parent `body` re-evaluation.
private struct TypedHoleSwitchFadeModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let holeId: String

    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            content.keyframeAnimator(initialValue: 1.0, trigger: holeId) { view, value in
                view.opacity(value)
            } keyframes: { _ in
                KeyframeTrack {
                    LinearKeyframe(0.84, duration: 0.01)
                    CubicKeyframe(1.0, duration: 0.14)
                }
            }
        }
    }
}

/// Non-observable holder for the enclosing `UIScrollView` backing `TypedHolesWorkbenchView`,
/// enabling reliable post-layout auto-follow scroll checks & `#if DEBUG` benchmark telemetry
/// with strictly zero SwiftUI body invalidations.
@MainActor
private final class TypedHoleScrollViewBox {
    weak var scrollView: UIScrollView?
    var pendingAutoFollowTask: Task<Void, Never>?

    func cancelPendingScroll() {
        pendingAutoFollowTask?.cancel()
        pendingAutoFollowTask = nil
    }
}

/// Zero-overhead `UIViewRepresentable` probe that walks `superview` once on `didMoveToWindow`
/// to resolve the enclosing `UIScrollView` backing SwiftUI's `ScrollView`.
private struct TypedHoleScrollViewFinder: UIViewRepresentable {
    let onResolve: @MainActor (UIScrollView) -> Void

    final class ProbeView: UIView {
        var onResolve: (@MainActor (UIScrollView) -> Void)?
        private weak var lastResolved: UIScrollView?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            resolveIfPossible()
        }

        override func didMoveToSuperview() {
            super.didMoveToSuperview()
            resolveIfPossible()
        }

        func resolveIfPossible() {
            var cursor: UIView? = superview
            while let current = cursor {
                if let sv = current as? UIScrollView {
                    if lastResolved !== sv {
                        lastResolved = sv
                        onResolve?(sv)
                    }
                    return
                }
                cursor = current.superview
            }
        }
    }

    func makeUIView(context: Context) -> ProbeView {
        let view = ProbeView(frame: .zero)
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        view.onResolve = onResolve
        return view
    }

    func updateUIView(_ uiView: ProbeView, context: Context) {
        uiView.onResolve = onResolve
        uiView.resolveIfPossible()
    }
}

/// Isolated keep-alive workbench consuming off-main-thread `PreparedTypedHole` instances.
/// Zero synchronous `HaskellSyntaxHighlighter` or `EditorialInlineMarkdown` calls on tab switch;
/// persistent `ScrollView` chrome with smooth step-by-step unification auto-follow and pure-GPU 0.14s content fade.
struct TypedHolesWorkbenchView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.colorScheme) private var colorScheme

    @State private var studio = TypeclassStudioCoordinator.shared
    @State private var scrollViewBox = TypedHoleScrollViewBox()
    @State private var showVerificationLottie: Bool = false
    @State private var verificationLottieToken: Int = 0
    @State private var verificationLottieDismissTask: Task<Void, Never>? = nil
    @State private var showCompactDiagramByHole: [String: Bool] = [:]
    @State private var pendingCandidateIdByHole: [String: String] = [:]
    @State private var showCelebrationOverlay: Bool = false
    @State private var celebrationTitle: String = ""
    @State private var celebrationSubtitle: String = ""
    @State private var holeMismatchShakeTrigger: Int = 0
    @State private var dismissedNextStepHoleIds: Set<String> = []

    let hole: TypedHoleChallenge?
    let allHoles: [TypedHoleChallenge]
    let preparedHole: PreparedTypedHole?
    let isHolesActive: Bool
    let selectedCandidateId: String?
    let relatedTypeclassNode: TypeclassNode?
    let stageWidth: CGFloat
    let isTwoColumnLayout: Bool
    let onSelectCandidate: (TypedHoleCandidate, TypedHoleChallenge) -> Void
    let onResetHole: (TypedHoleChallenge) -> Void
    let onAdvanceToNextHole: () -> Void

    init(
        hole: TypedHoleChallenge?,
        allHoles: [TypedHoleChallenge],
        preparedHole: PreparedTypedHole?,
        isHolesActive: Bool,
        selectedCandidateId: String?,
        relatedTypeclassNode: TypeclassNode?,
        stageWidth: CGFloat,
        isTwoColumnLayout: Bool,
        onSelectCandidate: @escaping (TypedHoleCandidate, TypedHoleChallenge) -> Void,
        onResetHole: @escaping (TypedHoleChallenge) -> Void,
        onAdvanceToNextHole: @escaping () -> Void
    ) {
        self.hole = hole
        self.allHoles = allHoles
        self.preparedHole = preparedHole
        self.isHolesActive = isHolesActive
        self.selectedCandidateId = selectedCandidateId
        self.relatedTypeclassNode = relatedTypeclassNode
        self.stageWidth = stageWidth
        self.isTwoColumnLayout = isTwoColumnLayout
        self.onSelectCandidate = onSelectCandidate
        self.onResetHole = onResetHole
        self.onAdvanceToNextHole = onAdvanceToNextHole
    }

    private var isCompactPhone: Bool {
        horizontalSizeClass == .compact || verticalSizeClass == .compact
    }

    private var isCompactViewport: Bool {
        isCompactPhone || stageWidth == 0 || stageWidth < 600
    }

    private func triggerValidUnificationCelebration(candidate: TypedHoleCandidate, hole: TypedHoleChallenge) {
        let feedback = CompanionVoice.typedHoleSuccess(
            key: "\(hole.id)::\(candidate.id)",
            typeText: hole.inferredHoleType
        )
        triggerVerificationLottieFlourish()
        celebrationTitle = feedback.title
        if let evalResult = candidate.evalResult, !evalResult.isEmpty {
            celebrationSubtitle = "跑出结果：\(evalResult)"
        } else {
            celebrationSubtitle = feedback.subtitle
        }
        showCelebrationOverlay = true
        store.showHud(
            icon: "checkmark.seal.fill",
            message: feedback.toast,
            badge: feedback.badge,
            tone: .jade
        )
    }

    private func commitCandidateVerification(_ candidate: TypedHoleCandidate, for hole: TypedHoleChallenge) {
        pendingCandidateIdByHole[hole.id] = candidate.id
        if candidate.isValid {
            dismissedNextStepHoleIds.remove(hole.id)
            triggerValidUnificationCelebration(candidate: candidate, hole: hole)
        } else {
            holeMismatchShakeTrigger &+= 1
            cancelVerificationLottieFlourish()
            if showCelebrationOverlay {
                showCelebrationOverlay = false
            }
        }
        onSelectCandidate(candidate, hole)
    }

    private func triggerVerificationLottieFlourish() {
        verificationLottieDismissTask?.cancel()
        verificationLottieDismissTask = nil
        guard !reduceMotion else {
            showVerificationLottie = false
            return
        }
        verificationLottieToken &+= 1
        showVerificationLottie = true
        verificationLottieDismissTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 550_000_000)
            guard !Task.isCancelled else { return }
            showVerificationLottie = false
            verificationLottieDismissTask = nil
        }
    }

    private func cancelVerificationLottieFlourish() {
        verificationLottieDismissTask?.cancel()
        verificationLottieDismissTask = nil
        if showVerificationLottie {
            showVerificationLottie = false
        }
    }

    private func resolvedRevealedStepCount(for hole: TypedHoleChallenge) -> Int {
        let total = max(hole.unificationSteps.count, 1)
        let stored = studio.revealedStepsCountByHole[hole.id] ?? 1
        return min(max(stored, 1), total)
    }

    private func scheduleAutoFollowScroll(
        proxy: ScrollViewProxy,
        targetId: String,
        anchor: UnitPoint = .bottom,
        ensureScrollDownBottomMargin: Bool = false
    ) {
        scrollViewBox.cancelPendingScroll()
        scrollViewBox.pendingAutoFollowTask = Task { @MainActor in
            // Allow SwiftUI 2-3 frames (~36ms) to measure newly revealed derivation step height before scrolling.
            try? await Task.sleep(nanoseconds: 36_000_000)
            guard !Task.isCancelled else { return }

            if reduceMotion {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    proxy.scrollTo(targetId, anchor: anchor)
                }
            } else {
                withAnimation(.easeOut(duration: 0.28)) {
                    proxy.scrollTo(targetId, anchor: anchor)
                }
            }

            if ensureScrollDownBottomMargin, let sv = scrollViewBox.scrollView {
                // Verify post-scroll that in single-column (or bottom-of-page) derivations, the bottom
                // breathing room is smoothly revealed without leaving the active card clipped below the fold.
                try? await Task.sleep(nanoseconds: 60_000_000)
                guard !Task.isCancelled else { return }
                let maxOffsetY = max(
                    -sv.adjustedContentInset.top,
                    sv.contentSize.height + sv.adjustedContentInset.bottom - sv.bounds.height
                )
                if maxOffsetY > sv.contentOffset.y + 8 && !isTwoColumnLayout {
                    let targetY = min(maxOffsetY, max(sv.contentOffset.y, maxOffsetY - 4))
                    if targetY > sv.contentOffset.y + 4 {
                        sv.setContentOffset(CGPoint(x: sv.contentOffset.x, y: targetY), animated: !reduceMotion)
                    }
                }
            }
        }
    }

    var body: some View {
        if let hole {
            if let prepared = preparedHole {
                let selectedPreparedCandidate = selectedCandidateId.flatMap { prepared.candidatesById[$0] }
                let currentRevealedCount = resolvedRevealedStepCount(for: hole)

                ScrollViewReader { scrollProxy in
                    VStack(spacing: 0) {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 20) {
                                Color.clear
                                    .frame(height: 0)
                                    .id("typed-hole-top")

                                // Open editorial challenge header directly on canvas
                                typedHoleHeader(prepared: prepared)

                                HairlineDivider()

                                if isTwoColumnLayout {
                                    // True iPad Landscape 2-Column Layout (>= 940pt) with crisp architectural center hairline rule:
                                    // Left: Expression Plate + GeckoGraph 类型结构图谱 + Candidate Choices (+ Verification Feedback)
                                    // Right: GHC 9.10 Diagnostic + Step-by-step Unification Derivation
                                    HStack(alignment: .top, spacing: 56) {
                                        VStack(alignment: .leading, spacing: 22) {
                                            workbenchPrimaryColumn(
                                                prepared: prepared,
                                                hole: hole,
                                                selectedCandidate: selectedPreparedCandidate,
                                                scrollProxy: scrollProxy
                                            )
                                        }
                                        .frame(maxWidth: .infinity, alignment: .leading)

                                        VStack(alignment: .leading, spacing: 24) {
                                            workbenchDerivationColumn(
                                                prepared: prepared,
                                                revealedCount: currentRevealedCount
                                            )
                                        }
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                    .background(alignment: .center) {
                                        Rectangle()
                                            .fill(palette.hairline)
                                            .frame(width: palette.isHighContrast ? 1.0 : 0.5)
                                            .accessibilityHidden(true)
                                    }
                                } else {
                                    // Clean single-column vertical flow (< 940pt) with crisp hairline architectural rhythm
                                    VStack(alignment: .leading, spacing: 22) {
                                        workbenchPrimaryColumn(
                                            prepared: prepared,
                                            hole: hole,
                                            selectedCandidate: selectedPreparedCandidate,
                                            scrollProxy: scrollProxy
                                        )

                                        HairlineDivider()
                                            .padding(.top, 2)

                                        workbenchDerivationColumn(
                                            prepared: prepared,
                                            revealedCount: currentRevealedCount
                                        )
                                    }
                                }
                            }
                            .frame(maxWidth: isTwoColumnLayout ? 1220 : (isCompactViewport ? .infinity : 840), alignment: .leading)
                            .padding(.horizontal, isTwoColumnLayout ? 36 : (isCompactViewport ? 16 : 22))
                            .padding(.top, verticalSizeClass == .compact ? 12 : (isCompactViewport ? 14 : 20))
                            .padding(.bottom, isCompactPhone ? 24 : (isCompactViewport ? 48 : 44))
                            .frame(maxWidth: .infinity, alignment: .center)
                            .background(
                                TypedHoleScrollViewFinder { resolvedScrollView in
                                    resolvedScrollView.accessibilityIdentifier = "typeclass.holes.scrollview"
                                    scrollViewBox.scrollView = resolvedScrollView
                                    #if DEBUG
                                    studio.debugTypedHolesScrollView = resolvedScrollView
                                    #endif
                                }
                            )
                            .modifier(TypedHoleSwitchFadeModifier(holeId: hole.id))
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .accessibilityIdentifier("typeclass.holes.scrollview")

                        if isCompactPhone {
                            compactBottomCTABar(
                                prepared: prepared,
                                hole: hole,
                                selectedCandidate: selectedPreparedCandidate,
                                scrollProxy: scrollProxy
                            )
                        }
                    }
                    .studioCelebrationOverlay(
                        isPresented: $showCelebrationOverlay,
                        kind: .verification,
                        title: celebrationTitle.isEmpty ? "严丝合缝！类型检查秒过" : celebrationTitle,
                        subtitle: celebrationSubtitle.isEmpty ? nil : celebrationSubtitle
                    )
                    .onChange(of: hole.id) { _, _ in
                        cancelVerificationLottieFlourish()
                        if showCelebrationOverlay {
                            showCelebrationOverlay = false
                        }
                        scrollViewBox.cancelPendingScroll()
                        var tx = Transaction()
                        tx.disablesAnimations = true
                        withTransaction(tx) {
                            scrollProxy.scrollTo("typed-hole-top", anchor: .top)
                        }
                        if let sv = scrollViewBox.scrollView {
                            sv.setContentOffset(CGPoint(x: sv.contentOffset.x, y: -sv.adjustedContentInset.top), animated: false)
                        }
                    }
                    .onChange(of: currentRevealedCount) { oldCount, newCount in
                        guard isHolesActive else { return }
                        if newCount > oldCount {
                            scheduleAutoFollowScroll(
                                proxy: scrollProxy,
                                targetId: "unification-follow-anchor",
                                anchor: .bottom,
                                ensureScrollDownBottomMargin: true
                            )
                        } else if newCount == 1 && oldCount > 1 {
                            scheduleAutoFollowScroll(
                                proxy: scrollProxy,
                                targetId: "unification-section-top",
                                anchor: .top
                            )
                        }
                    }
                    .onChange(of: selectedCandidateId) { oldId, newId in
                        guard isHolesActive, newId != nil, newId != oldId else { return }
                        scheduleAutoFollowScroll(
                            proxy: scrollProxy,
                            targetId: "candidate-verification-anchor",
                            anchor: .bottom
                        )
                    }
                    .onDisappear {
                        cancelVerificationLottieFlourish()
                        if showCelebrationOverlay {
                            showCelebrationOverlay = false
                        }
                        scrollViewBox.cancelPendingScroll()
                    }
                }
            } else if isHolesActive {
                // Cold-entry calm Lottie loader while `prewarmTypedHoles` builds off-main-thread (0ms main-thread stall)
                EditorialLottieLoadingView(title: "围巾袋熊正在布置侦探现场…")
            } else {
                // Never spin an offscreen Lottie animation while pre-mounted behind the graph sub-tab
                Color.clear
            }
        } else {
            ContentUnavailableView(
                "还没挑破案题目呢",
                systemImage: "questionmark.square.dashed",
                description: Text("从目录里随便挑一道类型空洞谜题开始破案吧！")
            )
        }
    }

    @ViewBuilder
    private func workbenchPrimaryColumn(
        prepared: PreparedTypedHole,
        hole: TypedHoleChallenge,
        selectedCandidate: PreparedTypedHoleCandidate?,
        scrollProxy: ScrollViewProxy
    ) -> some View {
        typedHoleExpressionPlate(
            prepared: prepared,
            selectedCandidate: selectedCandidate,
            onResetWithScroll: { targetHole in
                onResetHole(targetHole)
                scheduleAutoFollowScroll(proxy: scrollProxy, targetId: "typed-hole-top", anchor: .top)
            }
        )

        if isCompactPhone {
            // Evaluation §3: Fold parallel diagram behind a crisp disclosure on compact iPhone so
            // Expression + Big Tactile Candidate Rows stay front-and-center.
            compactDiagramDisclosure(
                hole: hole,
                selectedCandidate: selectedCandidate
            )
        } else {
            GeckoTypeSignatureDiagram(
                title: "类型结构图谱",
                methodName: nil,
                signature: hole.inferredHoleType,
                holeState: geckoHoleState(
                    for: hole,
                    selectedCandidate: selectedCandidate
                ),
                candidateComparison: geckoCandidateComparison(
                    for: selectedCandidate
                ),
                contextBlueprint: geckoContextBlueprint(for: relatedTypeclassNode),
                surfaceStyle: .workbench
            )
        }

        HairlineDivider()
            .padding(.top, 2)

        candidateListSection(
            prepared: prepared,
            selectedCandidate: selectedCandidate
        )
        .id("typed-hole-candidates")

        EditorialFluidReveal(isExpanded: selectedCandidate != nil) {
            if let candidate = selectedCandidate {
                candidateVerificationPanel(
                    preparedCandidate: candidate,
                    hole: hole
                )
            }
        }

        Color.clear
            .frame(height: 1)
            .id("candidate-verification-anchor")
    }

    @ViewBuilder
    private func workbenchDerivationColumn(
        prepared: PreparedTypedHole,
        revealedCount: Int
    ) -> some View {
        ghcHintDisclosurePanel(prepared: prepared)

        HairlineDivider()

        unificationDerivationSection(
            prepared: prepared,
            revealedCount: revealedCount
        )
    }

    private func geckoHoleState(
        for hole: TypedHoleChallenge,
        selectedCandidate: PreparedTypedHoleCandidate?
    ) -> GeckoHoleSocketState {
        guard let candidate = selectedCandidate?.candidate else {
            return .open(placeholder: hole.holeDisplay)
        }
        if candidate.isValid {
            return .unified(code: candidate.code)
        }
        return .mismatch(placeholder: hole.holeDisplay, attemptedCode: candidate.code)
    }

    private func geckoCandidateComparison(
        for selectedCandidate: PreparedTypedHoleCandidate?
    ) -> GeckoCandidateComparison? {
        guard let candidate = selectedCandidate?.candidate else { return nil }
        return GeckoCandidateComparison(
            code: candidate.code,
            typeSignature: candidate.typeSignature,
            isValid: candidate.isValid
        )
    }

    private func geckoContextBlueprint(
        for node: TypeclassNode?
    ) -> GeckoContextBlueprint? {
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

    private func typedHoleHeader(prepared: PreparedTypedHole) -> some View {
        let hole = prepared.hole
        return VStack(alignment: .leading, spacing: 10) {
            TypeclassChipFlowLayout(horizontalSpacing: 8, verticalSpacing: 6) {
                HStack(spacing: 5) {
                    Image(systemName: "questionmark.square.dashed")
                        .font(EditorialFonts.scaled(11.5, weight: .semibold, scale: fontScale))
                        .accessibilityHidden(true)
                    Text(hole.conceptTag)
                        .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
                        .lineLimit(1)
                }
                .foregroundStyle(palette.tintedSelectionInk)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Capsule().fill(palette.tintedSelectionFill))
                .overlay(Capsule().strokeBorder(palette.tintedSelectionBorder, lineWidth: 0.5))

                if isCompactViewport {
                    Text("_ :: \(hole.inferredHoleType)")
                        .font(EditorialFonts.scaledCode(12, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .multilineTextAlignment(.leading)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .fill(palette.folio)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .strokeBorder(
                                    palette.isHighContrast ? palette.structuralRule : palette.hairline,
                                    lineWidth: palette.isHighContrast ? 1.0 : 0.5
                                )
                        )
                } else {
                    EditorialBadge("_ :: \(hole.inferredHoleType)", tone: .neutral)
                }
            }

            Text(prepared.renderedTitle)
                .font(EditorialFonts.scaledTitle(fontScale))
                .foregroundStyle(palette.ink)
                .lineSpacing(3 * fontScale.scaleMultiplier)
                .fixedSize(horizontal: false, vertical: true)

            EditorialInlineText(
                "什么是类型空洞（Typed Hole）？代码里的 `_` 就像拼图缺了一格——顺着上下文线索，把形状严丝合缝的函数填进去就行！",
                font: EditorialFonts.scaledCaption(fontScale),
                color: palette.secondaryInk,
                codePointSize: 12.5,
                lineSpacing: 3.5
            )
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func typedHoleExpressionPlate(
        prepared: PreparedTypedHole,
        selectedCandidate: PreparedTypedHoleCandidate?,
        onResetWithScroll: @escaping (TypedHoleChallenge) -> Void
    ) -> some View {
        let hole = prepared.hole
        let candidate = selectedCandidate?.candidate
        let holeText = candidate?.code ?? hole.holeDisplay
        let holeAccent: Color = {
            guard let candidate else { return palette.tintedSelectionInk }
            return candidate.isValid ? palette.jade : palette.vermilion
        }()
        let holeFillTint: Color = {
            guard let candidate else { return palette.tintedSelectionFill }
            return candidate.isValid ? palette.jadeTint : palette.vermilionTint
        }()
        let holeBorderColor: Color = {
            guard let candidate else { return palette.tintedSelectionBorder }
            return (candidate.isValid ? palette.jade : palette.vermilion).opacity(0.75)
        }()
        let filledExpression = "\(hole.exprBefore)\(holeText)\(hole.exprAfter)"

        let expressionContent = ViewThatFits(in: .horizontal) {
            typedHoleSingleLineExpression(
                prepared: prepared,
                holeText: holeText,
                holeAccent: holeAccent,
                holeFillTint: holeFillTint,
                holeBorderColor: holeBorderColor,
                pointSize: isCompactViewport ? 17.0 : 19.5
            )

            typedHoleSingleLineExpression(
                prepared: prepared,
                holeText: holeText,
                holeAccent: holeAccent,
                holeFillTint: holeFillTint,
                holeBorderColor: holeBorderColor,
                pointSize: isCompactViewport ? 14.5 : 16.0
            )

            typedHoleWrappingExpression(
                prepared: prepared,
                holeText: holeText,
                holeAccent: holeAccent,
                holeFillTint: holeFillTint,
                holeBorderColor: holeBorderColor,
                pointSize: isCompactViewport ? 14.0 : 15.0
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .textSelection(.enabled)

        return Group {
            if isCompactPhone {
                // On compact iPhone, Reset lives in the bottom bar's "⋯" overflow menu to enforce a single primary CTA
                expressionContent
            } else if isCompactViewport && candidate != nil {
                VStack(alignment: .leading, spacing: 10) {
                    expressionContent

                    HStack {
                        Spacer(minLength: 0)
                        StudioResetButton(
                            title: "重置",
                            reduceMotion: reduceMotion,
                            accessibilityLabel: "重置表达式为空洞占位符"
                        ) {
                            cancelVerificationLottieFlourish()
                            onResetWithScroll(hole)
                        }
                        .fixedSize(horizontal: true, vertical: false)
                    }
                }
            } else {
                HStack(alignment: .center, spacing: 12) {
                    expressionContent

                    if candidate != nil {
                        StudioResetButton(
                            title: "重置",
                            reduceMotion: reduceMotion,
                            accessibilityLabel: "重置表达式为空洞占位符"
                        ) {
                            cancelVerificationLottieFlourish()
                            onResetWithScroll(hole)
                        }
                        .fixedSize(horizontal: true, vertical: false)
                    }
                }
            }
        }
        .padding(.horizontal, isCompactViewport ? 14 : 18)
        .padding(.vertical, candidate != nil ? 12 : (isCompactViewport ? 16 : 20))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .fill(palette.codeWell)
        )
        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(
                    candidate != nil ? holeAccent.opacity(0.45) : palette.hairline,
                    lineWidth: candidate != nil ? 1.25 : 0.5
                )
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        .draggable(filledExpression)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Typed Hole 表达式：\(filledExpression)，空洞推断类型 \(hole.inferredHoleType)")
    }

    private func typedHolePillView(
        holeText: String,
        holeAccent: Color,
        holeFillTint: Color,
        holeBorderColor: Color,
        pointSize: CGFloat,
        allowWrap: Bool = false
    ) -> some View {
        Text(holeText)
            .font(EditorialFonts.scaledCode(pointSize, weight: .bold, scale: fontScale))
            .foregroundStyle(holeAccent)
            .multilineTextAlignment(.leading)
            .padding(.horizontal, pointSize >= 18 ? 10 : 8)
            .padding(.vertical, pointSize >= 18 ? 4 : 3)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                    .fill(holeFillTint)
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                    .strokeBorder(holeBorderColor, lineWidth: 1.25)
            )
            .fixedSize(horizontal: !allowWrap, vertical: allowWrap)
            .padding(.horizontal, 4)
            .contentTransition(.opacity)
            .editorialShake(trigger: holeMismatchShakeTrigger, amplitude: 6)
    }

    private func typedHoleSingleLineExpression(
        prepared: PreparedTypedHole,
        holeText: String,
        holeAccent: Color,
        holeFillTint: Color,
        holeBorderColor: Color,
        pointSize: CGFloat
    ) -> some View {
        let hole = prepared.hole
        let exprFont = EditorialFonts.scaledCode(pointSize, scale: fontScale)
        return HStack(alignment: .center, spacing: 0) {
            if !hole.exprBefore.isEmpty {
                Text(prepared.highlightedExprBefore)
                    .font(exprFont)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }

            typedHolePillView(
                holeText: holeText,
                holeAccent: holeAccent,
                holeFillTint: holeFillTint,
                holeBorderColor: holeBorderColor,
                pointSize: pointSize,
                allowWrap: false
            )

            if !hole.exprAfter.isEmpty {
                Text(prepared.highlightedExprAfter)
                    .font(exprFont)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func typedHoleWrappingExpression(
        prepared: PreparedTypedHole,
        holeText: String,
        holeAccent: Color,
        holeFillTint: Color,
        holeBorderColor: Color,
        pointSize: CGFloat
    ) -> some View {
        let hole = prepared.hole
        let exprFont = EditorialFonts.scaledCode(pointSize, scale: fontScale)
        return GeckoCenteredFlowLayout(horizontalSpacing: 0, verticalSpacing: 8) {
            if !hole.exprBefore.isEmpty {
                Text(prepared.highlightedExprBefore)
                    .font(exprFont)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }

            typedHolePillView(
                holeText: holeText,
                holeAccent: holeAccent,
                holeFillTint: holeFillTint,
                holeBorderColor: holeBorderColor,
                pointSize: pointSize,
                allowWrap: true
            )

            if !hole.exprAfter.isEmpty {
                Text(prepared.highlightedExprAfter)
                    .font(exprFont)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func candidateListSection(
        prepared: PreparedTypedHole,
        selectedCandidate: PreparedTypedHoleCandidate?
    ) -> some View {
        let hole = prepared.hole

        return VStack(alignment: .leading, spacing: 12) {
            EditorialSectionHeader(title: "挑一块拼图填进 `_`")

            VStack(alignment: .leading, spacing: 8) {
                ForEach(prepared.candidates) { item in
                    candidateRowCard(
                        item: item,
                        hole: hole,
                        isChosen: selectedCandidate?.id == item.candidate.id
                    )
                }
            }
        }
    }

    private func candidateRowCard(
        item: PreparedTypedHoleCandidate,
        hole: TypedHoleChallenge,
        isChosen: Bool
    ) -> some View {
        let candidate = item.candidate
        let pendingId = pendingCandidateIdByHole[hole.id]
        let isStaged = isCompactPhone && (pendingId == candidate.id) && !isChosen
        let effectiveDark = palette.isDark || (palette.isAdaptive && colorScheme == .dark)
        let graphKind = DuolingoTactileIconKind.graph
        let graphAccent = graphKind.foregroundAccent(isDark: effectiveDark)
        let graphTint = graphKind.tintFill(isDark: effectiveDark)

        let surfaceColor: Color = {
            if isChosen {
                return candidate.isValid ? palette.jadeTint : palette.vermilionTint
            }
            if isStaged {
                return graphTint
            }
            return palette.folio
        }()
        let statusColor: Color = {
            if isChosen {
                return candidate.isValid ? palette.jade : palette.vermilion
            }
            if isStaged {
                return graphAccent
            }
            return palette.mutedInk
        }()

        let shakeTrigger = studio.wrongShakeTriggerByKey["\(hole.id)::\(candidate.id)"] ?? 0

        let tactileBevelColor: Color = {
            if isChosen {
                return statusColor.opacity(effectiveDark ? 0.56 : 0.42)
            }
            if isStaged {
                return graphKind.lipColor.opacity(effectiveDark ? 0.65 : 0.45)
            }
            return effectiveDark
                ? Color(red: 0.094, green: 0.122, blue: 0.180)
                : Color(red: 0.875, green: 0.863, blue: 0.831)
        }()

        return Button {
            if isCompactPhone {
                if isStaged {
                    // Tapping the already-staged candidate verifies immediately as a power-user shortcut
                    commitCandidateVerification(candidate, for: hole)
                } else {
                    StudioHaptics.selection()
                    withAnimation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion)) {
                        pendingCandidateIdByHole[hole.id] = candidate.id
                    }
                }
            } else {
                commitCandidateVerification(candidate, for: hole)
            }
        } label: {
            HStack(alignment: .center, spacing: 12) {
                Image(
                    systemName: isChosen
                        ? (candidate.isValid ? "checkmark.circle.fill" : "xmark.circle.fill")
                        : (isStaged ? "largecircle.fill.circle" : "circle")
                )
                .font(EditorialFonts.scaled(19, scale: fontScale))
                .foregroundStyle(isChosen || isStaged ? statusColor : palette.mutedInk)
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.bounce.byLayer, value: isChosen && candidate.isValid)
                .symbolEffectsRemoved(reduceMotion)
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text(item.highlightedCode)
                        .font(EditorialFonts.scaledCode(14.5, weight: .semibold, scale: fontScale))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(":: \(item.highlightedTypeSignature)")
                        .font(EditorialFonts.scaledCodeCaption(fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                        .fill(tactileBevelColor)
                        .offset(y: 2)

                    RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                        .fill(surfaceColor)
                        .overlay(
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .strokeBorder(
                                    (isChosen || isStaged)
                                        ? statusColor.opacity(0.65)
                                        : (palette.isHighContrast ? palette.structuralRule : palette.hairline),
                                    lineWidth: (isChosen || isStaged) ? 1.4 : 0.75
                                )
                        )
                        .studioTopHighlight(cornerRadius: StudioRadius.sm, palette: palette)
                }
            }
            .padding(.bottom, 2)
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.98, pressedOpacity: 0.88))
        .editorialShake(trigger: shakeTrigger, amplitude: 7)
        .hoverEffect(.highlight)
        .accessibilityLabel("候选表达式 \(candidate.code)，类型 \(candidate.typeSignature)")
        .accessibilityValue(isChosen ? (candidate.isValid ? "类型匹配" : "类型冲突") : (isStaged ? "已选中待验证" : "未检验"))
        .accessibilityAddTraits((isChosen || isStaged) ? [.isButton, .isSelected] : [.isButton])
    }

    private func compactDiagramDisclosure(
        hole: TypedHoleChallenge,
        selectedCandidate: PreparedTypedHoleCandidate?
    ) -> some View {
        let isExpandedBinding = Binding<Bool>(
            get: { showCompactDiagramByHole[hole.id] ?? false },
            set: { showCompactDiagramByHole[hole.id] = $0 }
        )
        let isExpanded = isExpandedBinding.wrappedValue
        let effectiveDark = palette.isDark || (palette.isAdaptive && colorScheme == .dark)
        let graphAccent = DuolingoTactileIconKind.graph.foregroundAccent(isDark: effectiveDark)

        return EditorialFluidDisclosure(
            isExpanded: isExpandedBinding,
            showChevron: true,
            chevronTint: graphAccent,
            headerPadding: EdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12),
            contentSpacing: 10,
            showDividerWhenExpanded: false,
            accessibilityExpandLabel: "查看类型结构图示",
            accessibilityCollapseLabel: "收起类型结构图示"
        ) {
            HStack(spacing: 8) {
                Image(systemName: "point.3.connected.trianglepath.dotted")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(graphAccent)
                    .accessibilityHidden(true)

                Text(isExpanded ? "收起类型拼图结构" : "偷看类型拼图结构")
                    .font(
                        EditorialFonts.scaled(
                            13.5,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        )
                    )
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)

                Spacer(minLength: 0)
            }
            .frame(minHeight: 32)
        } content: {
            GeckoTypeSignatureDiagram(
                title: "类型结构图谱",
                methodName: nil,
                signature: hole.inferredHoleType,
                holeState: geckoHoleState(
                    for: hole,
                    selectedCandidate: selectedCandidate
                ),
                candidateComparison: geckoCandidateComparison(
                    for: selectedCandidate
                ),
                contextBlueprint: geckoContextBlueprint(for: relatedTypeclassNode),
                surfaceStyle: .workbench
            )
            .padding(.horizontal, 4)
            .padding(.bottom, 4)
        }
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .fill(palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.75)
        )
        .accessibilityIdentifier("typed_holes_compact_diagram_toggle")
    }

    private func compactBottomCTABar(
        prepared: PreparedTypedHole,
        hole: TypedHoleChallenge,
        selectedCandidate: PreparedTypedHoleCandidate?,
        scrollProxy: ScrollViewProxy
    ) -> some View {
        let isSolvedValid = selectedCandidate?.candidate.isValid == true
        let hasWrongAttempt = selectedCandidate?.candidate.isValid == false
        let pendingId = pendingCandidateIdByHole[hole.id]
        let stagedCandidate: PreparedTypedHoleCandidate? = pendingId.flatMap { prepared.candidatesById[$0] }
        let canVerifyStaged = !isSolvedValid
            && stagedCandidate != nil
            && (stagedCandidate?.id != selectedCandidate?.id)
        let isDiagramExpanded = showCompactDiagramByHole[hole.id] ?? false
        let isCompactLandscape = verticalSizeClass == .compact

        return VStack(spacing: 0) {
            HairlineDivider()

            HStack(spacing: 10) {
                if isSolvedValid {
                    Button {
                        StudioHaptics.impact()
                        if allHoles.count > 1 {
                            onAdvanceToNextHole()
                        } else {
                            cancelVerificationLottieFlourish()
                            showCelebrationOverlay = false
                            pendingCandidateIdByHole.removeValue(forKey: hole.id)
                            dismissedNextStepHoleIds.remove(hole.id)
                            onResetHole(hole)
                        }
                    } label: {
                        HStack(spacing: 7) {
                            Text(allHoles.count > 1 ? "换一题继续破案" : "再来破一次")
                                .font(
                                    EditorialFonts.scaled(
                                        15,
                                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .bold, bold: .bold),
                                        scale: fontScale
                                    )
                                )
                                .lineLimit(1)

                            Image(systemName: allHoles.count > 1 ? "arrow.right" : "arrow.counterclockwise")
                                .font(.caption.weight(.bold))
                                .accessibilityHidden(true)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(
                        DuolingoTactileButtonStyle(
                            kind: .reduction,
                            cornerRadius: 14,
                            lipHeight: 3,
                            compact: isCompactLandscape
                        )
                    )
                    .accessibilityIdentifier("typed_holes_primary_next_cta")

                    Menu {
                        Button {
                            cancelVerificationLottieFlourish()
                            showCelebrationOverlay = false
                            pendingCandidateIdByHole.removeValue(forKey: hole.id)
                            dismissedNextStepHoleIds.remove(hole.id)
                            onResetHole(hole)
                            scheduleAutoFollowScroll(proxy: scrollProxy, targetId: "typed-hole-top", anchor: .top)
                        } label: {
                            Label("清空重来", systemImage: "arrow.counterclockwise")
                        }

                        Button {
                            StudioHaptics.selection()
                            withAnimation(EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion)) {
                                showCompactDiagramByHole[hole.id] = !isDiagramExpanded
                            }
                        } label: {
                            Label(
                                isDiagramExpanded ? "收起类型图示" : "偷看类型图示",
                                systemImage: "point.3.connected.trianglepath.dotted"
                            )
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(palette.ink)
                            .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(palette.folio)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(palette.hairline, lineWidth: 0.75)
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .accessibilityLabel("更多操作")
                    .accessibilityIdentifier("typed_holes_overflow_menu")
                } else {
                    Button {
                        if canVerifyStaged, let staged = stagedCandidate {
                            commitCandidateVerification(staged.candidate, for: hole)
                        } else {
                            StudioHaptics.selection()
                            scheduleAutoFollowScroll(
                                proxy: scrollProxy,
                                targetId: "typed-hole-candidates",
                                anchor: .top
                            )
                        }
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: canVerifyStaged ? "checkmark.shield.fill" : "hand.tap.fill")
                                .font(.system(size: 14, weight: .bold))
                                .accessibilityHidden(true)

                            Text(canVerifyStaged ? "填入拼图" : (hasWrongAttempt ? "换块拼图再试试" : "先挑一块拼图"))
                                .font(
                                    EditorialFonts.scaled(
                                        15,
                                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .bold, bold: .bold),
                                        scale: fontScale
                                    )
                                )
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(
                        DuolingoTactileButtonStyle(
                            kind: .graph,
                            cornerRadius: 14,
                            lipHeight: 3,
                            compact: isCompactLandscape
                        )
                    )
                    .opacity(canVerifyStaged ? 1.0 : 0.78)
                    .accessibilityIdentifier("typed_holes_primary_verify_cta")

                    if selectedCandidate != nil || isDiagramExpanded {
                        Menu {
                            if selectedCandidate != nil {
                                Button {
                                    cancelVerificationLottieFlourish()
                                    pendingCandidateIdByHole.removeValue(forKey: hole.id)
                                    onResetHole(hole)
                                    scheduleAutoFollowScroll(proxy: scrollProxy, targetId: "typed-hole-top", anchor: .top)
                                } label: {
                                    Label("清空重来", systemImage: "arrow.counterclockwise")
                                }
                            }

                            Button {
                                StudioHaptics.selection()
                                withAnimation(EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion)) {
                                    showCompactDiagramByHole[hole.id] = !isDiagramExpanded
                                }
                            } label: {
                                Label(
                                    isDiagramExpanded ? "收起类型图示" : "偷看类型图示",
                                    systemImage: "point.3.connected.trianglepath.dotted"
                                )
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(palette.ink)
                                .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(palette.folio)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(palette.hairline, lineWidth: 0.75)
                                )
                                .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .accessibilityLabel("更多操作")
                        .accessibilityIdentifier("typed_holes_overflow_menu")
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, isCompactLandscape ? 6 : 10)
            .padding(.bottom, isCompactLandscape ? 6 : 12)
        }
        .background(palette.canvas)
    }

    private func compactShortErrorMessage(for candidate: TypedHoleCandidate, hole: TypedHoleChallenge) -> String {
        let trimmed = candidate.explanation.trimmingCharacters(in: .whitespacesAndNewlines)
        for separator in ["。", "；", "\n"] {
            if let range = trimmed.range(of: separator) {
                let firstSentence = String(trimmed[..<range.upperBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                if firstSentence.count >= 8 && firstSentence.count <= 72 {
                    return firstSentence
                }
            }
        }
        return "`\(candidate.code)` 的类型与 `_ :: \(hole.inferredHoleType)` 不兼容，换一个候选试试吧。"
    }

    private func compactDetailedErrorExplanation(for candidate: TypedHoleCandidate, hole: TypedHoleChallenge) -> String {
        var parts: [String] = []
        if let ghcError = candidate.ghcError?.trimmingCharacters(in: .whitespacesAndNewlines), !ghcError.isEmpty {
            parts.append("GHC 诊断：`\(ghcError)`")
        }
        let explanation = candidate.explanation.trimmingCharacters(in: .whitespacesAndNewlines)
        if !explanation.isEmpty {
            parts.append(explanation)
        }
        if parts.isEmpty {
            return "空洞期待的类型为 `\(hole.inferredHoleType)`，而候选 `\(candidate.code)` 的签名是 `\(candidate.typeSignature)`。"
        }
        return parts.joined(separator: "\n\n")
    }

    private func candidateVerificationPanel(
        preparedCandidate: PreparedTypedHoleCandidate,
        hole: TypedHoleChallenge
    ) -> some View {
        let candidate = preparedCandidate.candidate
        let accent = candidate.isValid ? palette.jade : palette.vermilion
        let feedbackKey = "\(hole.id)::\(candidate.id)"
        let successFeedback = CompanionVoice.typedHoleSuccess(key: feedbackKey, typeText: hole.inferredHoleType)
        let missNudge = CompanionVoice.typedHoleMiss(key: feedbackKey)

        return VStack(alignment: .leading, spacing: 14) {
            if isCompactPhone && !candidate.isValid {
                // Conversational Vermilion short-cue feedback with collapsible "为什么？" explanation
                CompactInlineFeedbackCallout(
                    tone: .error,
                    shortMessage: missNudge.headline,
                    whyTitle: "为什么？",
                    detailedExplanation: "\(missNudge.hint)\n\n\(compactDetailedErrorExplanation(for: candidate, hole: hole))",
                    initiallyExpanded: false
                )
                .id("compact-error-\(hole.id)-\(candidate.id)")
            } else if isCompactPhone && candidate.isValid {
                // Crisp Sage-green feedback strip with inline verification flourish;
                // bottom compactBottomCTABar serves as the ONE clear tactile primary next-action CTA.
                HStack(alignment: .top, spacing: 0) {
                    Rectangle()
                        .fill(palette.jade)
                        .frame(width: 3.5)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 10) {
                        verificationStatusHeader(
                            title: successFeedback.title,
                            isValid: true,
                            accent: palette.jade
                        )

                        if let evalResult = candidate.evalResult, !evalResult.isEmpty {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text("跑出结果")
                                    .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale))
                                    .foregroundStyle(palette.jade)

                                Text(evalResult)
                                    .font(EditorialFonts.scaledCode(14, weight: .semibold, scale: fontScale))
                                    .foregroundStyle(palette.ink)
                                    .textSelection(.enabled)
                            }
                            .padding(.vertical, 5)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .overlay(alignment: .top) { HairlineDivider() }
                            .overlay(alignment: .bottom) { HairlineDivider() }
                        }

                        Text(preparedCandidate.renderedExplanation)
                            .font(EditorialFonts.scaled(14, scale: fontScale))
                            .foregroundStyle(palette.ink)
                            .lineSpacing(4.5 * fontScale.scaleMultiplier)
                            .fixedSize(horizontal: false, vertical: true)

                        if let relatedNode = relatedTypeclassNode, !dismissedNextStepHoleIds.contains(hole.id) {
                            HStack(spacing: 8) {
                                StudioCrossLinkPill(
                                    destination: .chapter,
                                    title: "巩固第 \(relatedNode.chapterId) 章 · \(relatedNode.id)",
                                    prominence: .secondary,
                                    reduceMotion: reduceMotion
                                ) {
                                    store.jumpToChapter(relatedNode.chapterId)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.top, 2)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .background(
                    ZStack {
                        palette.folio
                        palette.jadeTint.opacity(palette.isDark ? 0.52 : 0.72)
                    }
                )
                .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                        .strokeBorder(
                            palette.jade.opacity(palette.isHighContrast ? 0.62 : 0.32),
                            lineWidth: palette.isHighContrast ? 1.15 : 0.75
                        )
                )
                .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
            } else {
                HairlineDivider()

                // Open architectural left-ruled editorial feedback directly on canvas (zero nested rounded boxes)
                HStack(alignment: .top, spacing: 14) {
                    Capsule()
                        .fill(accent)
                        .frame(width: 3)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 12) {
                        verificationStatusHeader(
                            title: candidate.isValid ? successFeedback.title : missNudge.headline,
                            isValid: candidate.isValid,
                            accent: accent
                        )

                        if candidate.isValid, let evalResult = candidate.evalResult, !evalResult.isEmpty {
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Text("跑出结果")
                                    .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale))
                                    .foregroundStyle(palette.jade)

                                Text(evalResult)
                                    .font(EditorialFonts.scaledCode(14.5, weight: .semibold, scale: fontScale))
                                    .foregroundStyle(palette.ink)
                                    .textSelection(.enabled)
                            }
                            .padding(.vertical, 6)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .overlay(alignment: .top) { HairlineDivider() }
                            .overlay(alignment: .bottom) { HairlineDivider() }
                        }

                        if !candidate.isValid, let ghcError = candidate.ghcError, !ghcError.isEmpty {
                            HStack(alignment: .top, spacing: 10) {
                                Rectangle()
                                    .fill(palette.vermilion.opacity(0.55))
                                    .frame(width: 2)
                                    .accessibilityHidden(true)

                                Text(ghcError)
                                    .font(EditorialFonts.scaledCodeCaption(fontScale))
                                    .foregroundStyle(palette.vermilion)
                                    .multilineTextAlignment(.leading)
                                    .lineSpacing(3.5 * fontScale.scaleMultiplier)
                                    .textSelection(.enabled)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(.vertical, 4)
                        }

                        Text(preparedCandidate.renderedExplanation)
                            .font(EditorialFonts.scaledBody(fontScale))
                            .foregroundStyle(palette.ink)
                            .lineSpacing(5 * fontScale.scaleMultiplier)
                            .fixedSize(horizontal: false, vertical: true)

                        if !isCompactPhone && candidate.isValid && allHoles.count > 1 {
                            HStack(spacing: 10) {
                                Button {
                                    onAdvanceToNextHole()
                                } label: {
                                    HStack(spacing: 6) {
                                        Text("换一题继续破案")
                                        Image(systemName: "arrow.right")
                                            .accessibilityHidden(true)
                                    }
                                }
                                .buttonStyle(EditorialPrimaryButtonStyle(compact: true))

                                Spacer(minLength: 0)
                            }
                            .padding(.top, 2)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.vertical, 4)
            }
        }
    }

    private func verificationStatusHeader(title: String, isValid: Bool, accent: Color) -> some View {
        HStack(spacing: 8) {
            if isValid {
                ZStack {
                    Image(systemName: "checkmark.circle.fill")
                        .font(EditorialFonts.scaled(16, weight: .semibold, scale: fontScale))
                        .foregroundStyle(accent)
                        .opacity(showVerificationLottie ? 0 : 1)
                        .accessibilityHidden(true)

                    if showVerificationLottie {
                        StudioVerificationLottieBadge(size: 28, isPlaying: true)
                            .id(verificationLottieToken)
                    }
                }
                .frame(width: 28, height: 28)
            } else {
                Image(systemName: "xmark.circle.fill")
                    .font(EditorialFonts.scaled(16, weight: .semibold, scale: fontScale))
                    .foregroundStyle(accent)
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffectsRemoved(reduceMotion)
                    .accessibilityHidden(true)
            }

            Text(title)
                .font(EditorialFonts.scaledCardTitle(fontScale))
                .foregroundStyle(accent)

            Spacer(minLength: 8)
        }
    }

    private func ghcHintDisclosurePanel(prepared: PreparedTypedHole) -> some View {
        let holeId = prepared.hole.id
        let isRevealedBinding = Binding<Bool>(
            get: { studio.showGhcHintByHole[holeId] ?? !isCompactPhone },
            set: { studio.showGhcHintByHole[holeId] = $0 }
        )

        // Open architectural disclosure directly on canvas (zero outer card chrome)
        return EditorialFluidDisclosure(
            isExpanded: isRevealedBinding,
            showChevron: true,
            chevronTint: palette.mutedInk,
            headerPadding: EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0),
            contentSpacing: 10,
            showDividerWhenExpanded: false,
            accessibilityExpandLabel: "展开 GHC 编译器提示",
            accessibilityCollapseLabel: "收起 GHC 编译器提示"
        ) {
            HStack(spacing: 8) {
                Image(systemName: "terminal")
                    .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.codeAccent)
                    .accessibilityHidden(true)

                Text("GHC 9.10 侦探线索（编译器原话）")
                    .font(
                        EditorialFonts.scaledCode(
                            13.5,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        )
                    )
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
            }
        } content: {
            HStack(alignment: .top, spacing: 14) {
                Rectangle()
                    .fill(palette.structuralRule)
                    .frame(width: 2)
                    .accessibilityHidden(true)

                Text(prepared.diagnosticText)
                    .font(EditorialFonts.scaledCodeCaption(fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .multilineTextAlignment(.leading)
                    .textSelection(.enabled)
                    .lineSpacing(4.5 * fontScale.scaleMultiplier)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 4)
        }
    }

    private func unificationDerivationSection(
        prepared: PreparedTypedHole,
        revealedCount: Int
    ) -> some View {
        let hole = prepared.hole
        let total = max(prepared.unificationSteps.count, 1)
        let clampedRevealed = min(max(revealedCount, 1), total)
        let isComplete = clampedRevealed >= total
        let badgeDiameter = max(26, ceil(26 * fontScale.scaleMultiplier))
        let activeColor: Color = isComplete ? palette.jade : palette.accent
        let activeInk: Color = isComplete ? palette.jade : palette.tintedSelectionInk
        let activeCardFill: Color = isComplete
            ? palette.jadeTint.opacity(palette.isDark ? 0.22 : 0.36)
            : palette.tintedSelectionFill.opacity(palette.isDark ? 0.72 : 0.65)
        let activeCardBorder: Color = isComplete
            ? palette.jade.opacity(palette.isDark ? 0.44 : 0.34)
            : palette.tintedSelectionBorder

        return VStack(alignment: .leading, spacing: 14) {
            Color.clear
                .frame(height: 0)
                .id("unification-section-top")

            EditorialSectionHeader(
                title: "一步步顺藤摸瓜（\(clampedRevealed)/\(total)）"
            ) {
                HStack(spacing: 6) {
                    if total > 1 {
                        Button {
                            StudioHaptics.selection()
                            let nextCount = isComplete ? 1 : total
                            withAnimation(EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion)) {
                                studio.revealedStepsCountByHole[hole.id] = nextCount
                            }
                        } label: {
                            Label(
                                isComplete ? "从头一步步看" : "线索全摊开",
                                systemImage: isComplete ? "arrow.counterclockwise" : "list.bullet.indent"
                            )
                        }
                        .buttonStyle(EditorialGhostButtonStyle(tint: activeInk))
                    }
                }
            }

            // Crisp progress bar visualizing Hindley-Milner narrowing progress
            unificationProgressBar(
                clampedRevealed: clampedRevealed,
                total: total,
                activeColor: activeColor
            )

            // Vertical Derivation Timeline Spine connecting Step 1 -> Step 2 -> ... -> Final Unified Type
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(prepared.unificationSteps.prefix(clampedRevealed).enumerated()), id: \.element.id) { idx, item in
                    unificationStepRow(
                        item: item,
                        holeId: hole.id,
                        isLatestStep: idx == clampedRevealed - 1,
                        isComplete: isComplete,
                        badgeDiameter: badgeDiameter,
                        activeColor: activeColor,
                        activeInk: activeInk,
                        activeCardFill: activeCardFill,
                        activeCardBorder: activeCardBorder
                    )
                }

                // Inline Derivation Action Footer / Final Unified Type Conclusion directly on the timeline spine
                unificationTimelineFooter(
                    hole: hole,
                    clampedRevealed: clampedRevealed,
                    total: total,
                    isComplete: isComplete,
                    badgeDiameter: badgeDiameter
                )
            }

            // Auto-follow bottom sentinel with breathing room so the newest step + action bar are never clipped
            Color.clear
                .frame(height: 24)
                .id("unification-follow-anchor")
        }
    }

    private func unificationProgressBar(
        clampedRevealed: Int,
        total: Int,
        activeColor: Color
    ) -> some View {
        let progressRatio = Double(clampedRevealed) / Double(max(total, 1))
        let fillTint: Color = (clampedRevealed >= total)
            ? palette.jade
            : (isCompactPhone ? DuolingoTactileIconKind.graph.faceColor : activeColor)

        return DuolingoSpecularProgressBar(
            progress: progressRatio,
            fillColor: fillTint,
            trackColor: palette.linen,
            height: 7
        )
        .accessibilityHidden(true)
    }

    private func unificationStepRow(
        item: PreparedTypedHoleStep,
        holeId: String,
        isLatestStep: Bool,
        isComplete: Bool,
        badgeDiameter: CGFloat,
        activeColor: Color,
        activeInk: Color,
        activeCardFill: Color,
        activeCardBorder: Color
    ) -> some View {
        let step = item.step
        let stepTintColor: Color = isLatestStep ? activeInk : palette.secondaryInk

        return HStack(alignment: .top, spacing: 14) {
            // Left timeline badge + outer halo on active step (restrained tinted selection while in progress)
            ZStack {
                if isLatestStep {
                    Circle()
                        .strokeBorder(activeCardBorder, lineWidth: 1.5)
                        .frame(width: badgeDiameter + 6, height: badgeDiameter + 6)
                }

                Circle()
                    .fill(
                        isLatestStep
                            ? (isComplete ? palette.jade : palette.tintedSelectionFill)
                            : palette.linen
                    )
                    .frame(width: badgeDiameter, height: badgeDiameter)
                    .overlay(
                        Circle()
                            .strokeBorder(
                                isLatestStep
                                    ? (isComplete ? Color.clear : palette.tintedSelectionBorder)
                                    : palette.structuralRule,
                                lineWidth: 0.85
                            )
                    )

                Text("\(step.step)")
                    .font(EditorialFonts.scaledCode(11.5, weight: .bold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(
                        isLatestStep
                            ? (isComplete ? palette.accentForeground : palette.tintedSelectionInk)
                            : palette.secondaryInk
                    )
            }
            .frame(width: badgeDiameter + 6, height: badgeDiameter + 6)
            .padding(.top, isLatestStep ? 6 : 2)

            // Step derivation card (latest step framed in restrained tinted selection; earlier steps calm & scannable)
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center, spacing: 8) {
                    if isLatestStep && !isComplete {
                        Text(step.source)
                            .font(EditorialFonts.scaled(11.5, weight: .semibold, scale: fontScale))
                            .foregroundStyle(palette.tintedSelectionInk)
                            .lineLimit(1)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(palette.tintedSelectionFill))
                            .overlay(Capsule().strokeBorder(palette.tintedSelectionBorder, lineWidth: 0.5))
                    } else {
                        EditorialBadge(
                            step.source,
                            tone: isLatestStep ? .verified : .neutral
                        )
                    }

                    Spacer(minLength: 0)
                }

                // Explicit Hindley-Milner constraint turnstile equation plate (concentric sm inside md)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("⊢")
                        .font(EditorialFonts.scaledCode(13, weight: .bold, scale: fontScale))
                        .foregroundStyle(stepTintColor)
                        .accessibilityHidden(true)

                    Text(item.highlightedConstraint)
                        .font(EditorialFonts.scaledCode(13, weight: isLatestStep ? .semibold : .medium, scale: fontScale))
                        .multilineTextAlignment(.leading)
                        .lineSpacing(3 * fontScale.scaleMultiplier)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                        .fill(isLatestStep ? palette.codeWell : palette.folio.opacity(palette.isDark ? 0.65 : 0.82))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                        .strokeBorder(
                            isLatestStep ? activeCardBorder : palette.hairline,
                            lineWidth: isLatestStep ? 0.85 : 0.5
                        )
                )

                Text(item.renderedDetail)
                    .font(EditorialFonts.scaledCaption(fontScale))
                    .foregroundStyle(isLatestStep ? palette.ink : palette.secondaryInk)
                    .lineSpacing(4.5 * fontScale.scaleMultiplier)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(isLatestStep ? 13 : 2)
            .padding(.leading, isLatestStep ? 2 : 0)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                if isLatestStep {
                    RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                        .fill(activeCardFill)
                        .overlay(
                            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                                .strokeBorder(activeCardBorder, lineWidth: 0.9)
                        )
                        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
                        .overlay(alignment: .leading) {
                            Capsule()
                                .fill(activeColor)
                                .frame(width: 3)
                                .padding(.vertical, 10)
                                .padding(.leading, 4)
                        }
                }
            }
            .padding(.bottom, 14)
        }
        .background(alignment: .leading) {
            // Continuous vertical spine extending smoothly into the next step or inline footer/conclusion
            Rectangle()
                .fill(
                    isLatestStep
                        ? activeCardBorder
                        : palette.hairline
                )
                .frame(width: isLatestStep ? 1.5 : 1.0)
                .padding(.leading, (badgeDiameter + 6) * 0.5 - (isLatestStep ? 0.75 : 0.5))
                .padding(.top, badgeDiameter + (isLatestStep ? 10 : 6))
                .accessibilityHidden(true)
        }
        .id("unification-step-\(holeId)-\(step.step)")
        .transition(
            reduceMotion
                ? .opacity
                : .opacity.combined(with: .offset(y: 6))
        )
    }

    private func unificationTimelineFooter(
        hole: TypedHoleChallenge,
        clampedRevealed: Int,
        total: Int,
        isComplete: Bool,
        badgeDiameter: CGFloat
    ) -> some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack {
                Circle()
                    .fill(isComplete ? palette.jade : palette.tintedSelectionFill)
                    .frame(width: badgeDiameter, height: badgeDiameter)
                    .overlay(
                        Circle()
                            .strokeBorder(
                                isComplete ? Color.clear : palette.tintedSelectionBorder,
                                lineWidth: 1.0
                            )
                    )

                Image(systemName: isComplete ? "checkmark" : "arrow.down")
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(isComplete ? palette.accentForeground : palette.tintedSelectionInk)
                    .accessibilityHidden(true)
            }
            .frame(width: badgeDiameter + 6, height: badgeDiameter + 6)
            .padding(.top, 4)

            if !isComplete {
                Button {
                    StudioHaptics.selection()
                    withAnimation(EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion)) {
                        studio.revealedStepsCountByHole[hole.id] = min(clampedRevealed + 1, total)
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.down.circle.fill")
                            .accessibilityHidden(true)
                        Text("再掏一条线索（\(clampedRevealed + 1)/\(total)）")
                    }
                }
                .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
                .accessibilityLabel("推进到第 \(clampedRevealed + 1) 步类型统一推导")
                .padding(.top, 2)
            } else {
                // Final Unified Type Conclusion Card
                VStack(alignment: .leading, spacing: 8) {
                    Text("破案锁定！空洞真身")
                        .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                        .foregroundStyle(palette.jade)

                    Text("_ :: \(hole.inferredHoleType)")
                        .font(EditorialFonts.scaledCode(14, weight: .bold, scale: fontScale))
                        .foregroundStyle(palette.ink)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                        .fill(palette.jadeTint.opacity(palette.isDark ? 0.24 : 0.45))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                        .strokeBorder(palette.jade.opacity(palette.isDark ? 0.48 : 0.40), lineWidth: 1.0)
                )
                .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
                .transition(.opacity.combined(with: .offset(y: 6)))
            }
        }
    }
}
