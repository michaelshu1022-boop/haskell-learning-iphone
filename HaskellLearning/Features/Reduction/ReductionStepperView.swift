import SwiftUI

// MARK: - Equational Reduction Stepper View

/// Interactive, high-craft step-by-step equational reduction studio for Haskell
/// Call-by-Need evaluation, fold comparison, Monad desugaring, and lazy stream sharing.
///
/// Architecture & 120fps Performance:
/// - Precomputes O(n) Light/Dark syntax highlights, redex-to-contractum diffs, semantic rule
///   presentations, and deterministic 3-option Brilliant prediction decks ONCE per scenario load
///   (never inside `body`).
/// - Supports both classic `观察推演` step-through and Brilliant.org-inspired `预测挑战`
///   ("Play First, Predict, Then Explain") with gentle `EditorialShakeEffect`, Socratic hints,
///   jade mastery feedback, `StudioHaptics`, and locked 60–120fps `.equatable()` subviews.
public struct ReductionStepperView: View {
    public let scenario: ReductionScenario
    public var compact: Bool

    // Optional studio-mode bindings & metadata (unused when embedded in ChapterReaderView)
    private let externalPrepared: PreparedReductionScenario?
    private let lockedCanvasWidth: CGFloat?
    private let categoryTitle: String?
    private let resetNonce: Int
    private let relatedChapterTitle: String?
    private let relatedTypeclassId: String?
    private let relatedTypeclassKind: String?
    private let externalPredictMode: Binding<Bool>?
    private let externalFadingLevel: Binding<ReductFadingLevel>?
    private let onActiveVariantChange: ((Int) -> Void)?
    private let onCanResetChange: ((Bool) -> Void)?
    private let onJumpToChapter: ((Int) -> Void)?
    private let onJumpToTypeclass: ((String) -> Void)?
    private let ownsViewportLayout: Bool
    private let viewportHorizontalPadding: CGFloat
    private let bottomSupplementalContent: AnyView?

    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.scenePhase) private var scenePhase

    @State private var fallbackPrepared: PreparedReductionScenario?
    @State private var selectedVariantIndex: Int = 0
    @State private var currentStepIndex: Int = 0
    @State private var stepDirection: Int = 1
    @State private var redexTapSparkNonce: Int = 0
    @State private var isAutoPlaying: Bool = false
    @State private var playbackSpeed: PlaybackSpeed = .normal
    @State private var autoPlayTask: Task<Void, Never>? = nil
    @State private var canvasWidth: CGFloat = 960

    // Brilliant.org "Predict Next Step" interaction state (100% touch-first)
    @State private var localPredictMode: Bool = false
    @State private var localFadingLevel: ReductFadingLevel = .code
    @State private var wrongOptionIdsForCurrentStep: Set<String> = []
    @State private var shakeTriggerByOptionId: [String: Int] = [:]
    @State private var activeMisconceptionHint: String? = nil
    @State private var solvedCurrentStepInSession: Bool = false
    @State private var revealedMaxStepIndex: Int = 0
    @State private var autoAdvanceTask: Task<Void, Never>? = nil

    /// Primary public initializer (fully source-compatible with embedded `ChapterReaderView`).
    public init(scenario: ReductionScenario, compact: Bool = false) {
        self.scenario = scenario
        self.compact = compact
        self.externalPrepared = nil
        self.lockedCanvasWidth = nil
        self.categoryTitle = nil
        self.resetNonce = 0
        self.relatedChapterTitle = nil
        self.relatedTypeclassId = nil
        self.relatedTypeclassKind = nil
        self.externalPredictMode = nil
        self.externalFadingLevel = nil
        self.onActiveVariantChange = nil
        self.onCanResetChange = nil
        self.onJumpToChapter = nil
        self.onJumpToTypeclass = nil
        self.ownsViewportLayout = false
        self.viewportHorizontalPadding = 16
        self.bottomSupplementalContent = nil
        self._fallbackPrepared = State(initialValue: PreparedReductionScenarioCache.cached(for: scenario.id))
    }

    /// Studio workspace initializer used by `ReductionDetailView` for full-width 3-tier hierarchy.
    /// Accepts an off-main-thread `prepared` model and viewport-locked `lockedCanvasWidth` so
    /// mounting performs ZERO parsing and expanding sibling drawers causes 0.0pt geometry change.
    internal init(
        scenario: ReductionScenario,
        prepared: PreparedReductionScenario,
        categoryTitle: String?,
        resetNonce: Int,
        lockedCanvasWidth: CGFloat? = nil,
        ownsViewportLayout: Bool = false,
        viewportHorizontalPadding: CGFloat = 16,
        bottomSupplementalContent: AnyView? = nil,
        relatedChapterTitle: String?,
        relatedTypeclassId: String?,
        relatedTypeclassKind: String?,
        isPredictMode: Binding<Bool>? = nil,
        reductFadingLevel: Binding<ReductFadingLevel>? = nil,
        onActiveVariantChange: ((Int) -> Void)?,
        onCanResetChange: ((Bool) -> Void)?,
        onJumpToChapter: ((Int) -> Void)?,
        onJumpToTypeclass: ((String) -> Void)?
    ) {
        self.scenario = scenario
        self.compact = false
        self.externalPrepared = prepared
        self.lockedCanvasWidth = lockedCanvasWidth
        self.ownsViewportLayout = ownsViewportLayout
        self.viewportHorizontalPadding = viewportHorizontalPadding
        self.bottomSupplementalContent = bottomSupplementalContent
        self.categoryTitle = categoryTitle
        self.resetNonce = resetNonce
        self.relatedChapterTitle = relatedChapterTitle
        self.relatedTypeclassId = relatedTypeclassId
        self.relatedTypeclassKind = relatedTypeclassKind
        self.externalPredictMode = isPredictMode
        self.externalFadingLevel = reductFadingLevel
        self.onActiveVariantChange = onActiveVariantChange
        self.onCanResetChange = onCanResetChange
        self.onJumpToChapter = onJumpToChapter
        self.onJumpToTypeclass = onJumpToTypeclass
        self._fallbackPrepared = State(initialValue: nil)
        if let lockedCanvasWidth, lockedCanvasWidth > 0 {
            self._canvasWidth = State(initialValue: lockedCanvasWidth)
        }
    }

    // MARK: - Derived Safe State

    private var prepared: PreparedReductionScenario? {
        if let externalPrepared {
            return externalPrepared
        }
        if let fallbackPrepared, fallbackPrepared.scenarioId == scenario.id {
            return fallbackPrepared
        }
        return PreparedReductionScenarioCache.cached(for: scenario.id)
    }

    private var effectiveCanvasWidth: CGFloat {
        if let lockedCanvasWidth, lockedCanvasWidth > 0 {
            return lockedCanvasWidth
        }
        return canvasWidth
    }

    private var safeVariantIndex: Int {
        guard let prepared, !prepared.variants.isEmpty else { return 0 }
        return min(max(selectedVariantIndex, 0), prepared.variants.count - 1)
    }

    private var activeVariant: PreparedReductionVariant? {
        guard let prepared, !prepared.variants.isEmpty else { return nil }
        return prepared.variants[safeVariantIndex]
    }

    private var steps: [PreparedReductionStep] {
        activeVariant?.steps ?? []
    }

    private var safeStepIndex: Int {
        guard !steps.isEmpty else { return 0 }
        return min(max(currentStepIndex, 0), steps.count - 1)
    }

    private var activeStep: PreparedReductionStep? {
        guard !steps.isEmpty else { return nil }
        return steps[safeStepIndex]
    }

    private var previousStep: PreparedReductionStep? {
        guard safeStepIndex > 0, safeStepIndex - 1 < steps.count else { return nil }
        return steps[safeStepIndex - 1]
    }

    private var stepAnimation: Animation? {
        EditorialMotion.resolve(ReductionChoreography.stepMorph, reduceMotion: reduceMotion)
    }

    private var isPredictModeActive: Bool {
        guard !compact else { return false }
        return externalPredictMode?.wrappedValue ?? localPredictMode
    }

    private var activeFadingLevel: ReductFadingLevel {
        guard !compact else { return .code }
        return externalFadingLevel?.wrappedValue ?? localFadingLevel
    }

    private func selectFadingLevel(_ newLevel: ReductFadingLevel) {
        guard activeFadingLevel != newLevel else { return }
        if let externalFadingLevel {
            externalFadingLevel.wrappedValue = newLevel
        } else {
            // Non-animated swap eliminates RenderBox software `CGContextBeginTransparencyLayer`
            // compositing stalls across nested visual AST nodes on A10X (pill glides at 120fps independently).
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                localFadingLevel = newLevel
            }
        }
    }

    private var isPhoneLandscapeWorkbench: Bool {
        !compact && verticalSizeClass == .compact && effectiveCanvasWidth >= 640
    }

    private var isRegularLandscapeWorkbench: Bool {
        !compact && verticalSizeClass != .compact && effectiveCanvasWidth >= 920
    }

    private var isLandscapeWorkbench: Bool {
        isRegularLandscapeWorkbench || isPhoneLandscapeWorkbench
    }

    private var isCompactPortraitStickyDock: Bool {
        !compact && ownsViewportLayout && horizontalSizeClass == .compact && verticalSizeClass != .compact
    }

    private var isCompactPhoneLayout: Bool {
        !compact && (horizontalSizeClass == .compact || effectiveCanvasWidth < 560)
    }

    private var isHeaderInlineRow: Bool {
        !compact && verticalSizeClass != .compact && effectiveCanvasWidth >= 780
    }

    private var isWideTierThree: Bool {
        !compact && verticalSizeClass != .compact && effectiveCanvasWidth >= 680
    }

    private var stageColumnWidth: CGFloat {
        if isPhoneLandscapeWorkbench {
            let usable = max(effectiveCanvasWidth - 21, 300)
            return floor(usable * 0.52)
        }
        guard isRegularLandscapeWorkbench else { return effectiveCanvasWidth }
        let usable = max(effectiveCanvasWidth - 29, 320)
        return floor(usable * 0.58)
    }

    private var showTransportButtonTitles: Bool {
        let isLargeText = (fontScale == .large || fontScale == .extraLarge)
        return !compact && !isCompactPhoneLayout && !isPhoneLandscapeWorkbench
            && (isLargeText ? stageColumnWidth >= 500 : stageColumnWidth >= 440)
    }

    // MARK: - Body

    public var body: some View {
        Group {
            if let variant = activeVariant, let step = activeStep {
                let isPredictChallengeStep = isPredictModeActive && !step.isFinalStep && !step.predictionOptions.isEmpty
                let hideContractumSpoiler = isPredictChallengeStep && !solvedCurrentStepInSession

                if isCompactPortraitStickyDock {
                    // Compact Portrait iPhone: Full-height ScrollView with sticky Craft × Duolingo thumb dock pinned at bottom
                    ScrollViewReader { scrollProxy in
                        ScrollView {
                            VStack(alignment: .leading, spacing: 14) {
                                studioHeader(variant: variant)

                                heroStageView(
                                    variant: variant,
                                    step: step,
                                    hideContractumSpoiler: hideContractumSpoiler
                                )

                                if isPredictChallengeStep {
                                    predictionDeckView(
                                        variant: variant,
                                        step: step
                                    )
                                } else if isPredictModeActive && step.isFinalStep {
                                    predictCompletionBannerView(variant: variant)
                                }

                                studioTierThree(
                                    variant: variant,
                                    step: step,
                                    hideSpoiler: hideContractumSpoiler
                                )

                                if let bottomSupplementalContent {
                                    bottomSupplementalContent
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, viewportHorizontalPadding)
                            .padding(.top, 10)
                            .padding(.bottom, 24)
                            .id("reduction-detail-top")
                        }
                        .safeAreaInset(edge: .bottom, spacing: 0) {
                            compactStickyThumbDock(
                                variant: variant,
                                hideContractumSpoiler: hideContractumSpoiler
                            )
                        }
                        .onChange(of: scenario.id) { _, _ in
                            var tx = Transaction()
                            tx.disablesAnimations = true
                            withTransaction(tx) {
                                scrollProxy.scrollTo("reduction-detail-top", anchor: .top)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if isPhoneLandscapeWorkbench && ownsViewportLayout {
                    // iPhone Landscape 2-Column Workbench (52% Hero Stage + inline transport | 48% independently scrollable Insight + Proof Ledger)
                    let leftWidth = stageColumnWidth
                    let rightWidth = max(floor(effectiveCanvasWidth - leftWidth - 21), 240)

                    HStack(alignment: .top, spacing: 20.5) {
                        ScrollView(showsIndicators: false) {
                            VStack(alignment: .leading, spacing: 10) {
                                studioHeader(variant: variant)

                                heroStageView(
                                    variant: variant,
                                    step: step,
                                    hideContractumSpoiler: hideContractumSpoiler
                                )

                                scrubberAndTransportView(
                                    variant: variant,
                                    hideContractumSpoiler: hideContractumSpoiler
                                )

                                if isPredictChallengeStep {
                                    predictionDeckView(
                                        variant: variant,
                                        step: step
                                    )
                                } else if isPredictModeActive && step.isFinalStep {
                                    predictCompletionBannerView(variant: variant)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 8)
                            .padding(.bottom, 16)
                        }
                        .frame(width: leftWidth, alignment: .topLeading)
                        .frame(maxHeight: .infinity, alignment: .top)

                        ScrollView(showsIndicators: true) {
                            VStack(alignment: .leading, spacing: 12) {
                                ReductionStepInsightPanel(
                                    step: step,
                                    variantSummary: variant.summary,
                                    compact: false,
                                    hideSpoiler: hideContractumSpoiler,
                                    showTopDivider: false,
                                    palette: palette,
                                    fontScale: fontScale,
                                    legibilityWeight: legibilityWeight
                                )
                                .equatable()

                                ReductionProofLedger(
                                    variantId: variant.id,
                                    steps: steps,
                                    currentIndex: safeStepIndex,
                                    isPredictMode: isPredictModeActive,
                                    revealedMaxIndex: max(revealedMaxStepIndex, safeStepIndex),
                                    showTopDivider: true,
                                    palette: palette,
                                    fontScale: fontScale,
                                    legibilityWeight: legibilityWeight,
                                    onSelectStep: { idx in
                                        jumpToStep(idx, fromScrub: false)
                                    }
                                )
                                .equatable()

                                if onJumpToChapter != nil || onJumpToTypeclass != nil {
                                    quietCrossLinksFooter
                                }

                                if let bottomSupplementalContent {
                                    bottomSupplementalContent
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 8)
                            .padding(.bottom, 18)
                        }
                        .frame(width: rightWidth, alignment: .topLeading)
                        .frame(maxHeight: .infinity, alignment: .top)
                    }
                    .padding(.horizontal, viewportHorizontalPadding)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .overlay(alignment: .leading) {
                        Rectangle()
                            .fill(palette.hairline)
                            .frame(width: 0.5)
                            .offset(x: viewportHorizontalPadding + leftWidth + 10)
                            .accessibilityHidden(true)
                    }
                } else if ownsViewportLayout {
                    // Narrow phone landscape (< 640pt) fallback: vertically scrollable stack
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            studioHeader(variant: variant)

                            heroStageView(
                                variant: variant,
                                step: step,
                                hideContractumSpoiler: hideContractumSpoiler
                            )

                            if isPredictChallengeStep {
                                predictionDeckView(
                                    variant: variant,
                                    step: step
                                )
                            } else if isPredictModeActive && step.isFinalStep {
                                predictCompletionBannerView(variant: variant)
                            }

                            scrubberAndTransportView(
                                variant: variant,
                                hideContractumSpoiler: hideContractumSpoiler
                            )

                            studioTierThree(
                                variant: variant,
                                step: step,
                                hideSpoiler: hideContractumSpoiler
                            )

                            if let bottomSupplementalContent {
                                bottomSupplementalContent
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, viewportHorizontalPadding)
                        .padding(.top, 10)
                        .padding(.bottom, 28)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    VStack(alignment: .leading, spacing: compact ? 14 : (isPhoneLandscapeWorkbench ? 10 : 18)) {
                        // Studio Header (compact inline Variant Menu Pill + ONE primary mode switch)
                        if !compact {
                            studioHeader(variant: variant)
                        } else if (prepared?.variants.count ?? 0) > 1 {
                            HStack(alignment: .center, spacing: 8) {
                                variantMenuControl(variant: variant)
                                Spacer(minLength: 0)
                            }
                        }

                        if isLandscapeWorkbench {
                            let columnGap: CGFloat = isPhoneLandscapeWorkbench ? 20.5 : 28.5
                            let dividerOffset: CGFloat = isPhoneLandscapeWorkbench ? 10 : 14
                            let rightColumnWidth = max(floor(effectiveCanvasWidth - stageColumnWidth - (isPhoneLandscapeWorkbench ? 21 : 29)), 240)

                            // True Landscape 2-Column Studio Workbench (iPad 58%/42% | iPhone Landscape 52%/48%)
                            // Explicit column widths + `.fixedSize(horizontal: false, vertical: true)` prevent O(3^D)
                            // SwiftUI `StackLayout.sizeThatFits` flexibility re-probing across nested stacks.
                            VStack(alignment: .leading, spacing: isPhoneLandscapeWorkbench ? 10 : 18) {
                                HairlineDivider()

                                HStack(alignment: .top, spacing: columnGap) {
                                    // Left Column: Sculpted Hero Stage + Scrubber + Transport + Prediction Deck
                                    VStack(alignment: .leading, spacing: isPhoneLandscapeWorkbench ? 10 : 16) {
                                        heroStageView(
                                            variant: variant,
                                            step: step,
                                            hideContractumSpoiler: hideContractumSpoiler
                                        )

                                        scrubberAndTransportView(
                                            variant: variant,
                                            hideContractumSpoiler: hideContractumSpoiler
                                        )

                                        if isPredictChallengeStep {
                                            predictionDeckView(
                                                variant: variant,
                                                step: step
                                            )
                                        } else if isPredictModeActive && step.isFinalStep {
                                            predictCompletionBannerView(variant: variant)
                                        }
                                    }
                                    .frame(width: stageColumnWidth, alignment: .topLeading)
                                    .fixedSize(horizontal: false, vertical: true)

                                    // Right Column: Open Hairline-Ruled Step Explanation + Clickable Proof Ledger
                                    VStack(alignment: .leading, spacing: isPhoneLandscapeWorkbench ? 12 : 20) {
                                        ReductionStepInsightPanel(
                                            step: step,
                                            variantSummary: variant.summary,
                                            compact: false,
                                            hideSpoiler: hideContractumSpoiler,
                                            showTopDivider: false,
                                            palette: palette,
                                            fontScale: fontScale,
                                            legibilityWeight: legibilityWeight
                                        )
                                        .equatable()

                                        ReductionProofLedger(
                                            variantId: variant.id,
                                            steps: steps,
                                            currentIndex: safeStepIndex,
                                            isPredictMode: isPredictModeActive,
                                            revealedMaxIndex: max(revealedMaxStepIndex, safeStepIndex),
                                            showTopDivider: true,
                                            palette: palette,
                                            fontScale: fontScale,
                                            legibilityWeight: legibilityWeight,
                                            onSelectStep: { idx in
                                                jumpToStep(idx, fromScrub: false)
                                            }
                                        )
                                        .equatable()

                                        if onJumpToChapter != nil || onJumpToTypeclass != nil {
                                            quietCrossLinksFooter
                                        }
                                    }
                                    .frame(width: rightColumnWidth, alignment: .topLeading)
                                    .fixedSize(horizontal: false, vertical: true)
                                }
                                .fixedSize(horizontal: false, vertical: true)
                                .overlay(alignment: .leading) {
                                    // Crisp 0.5pt architectural vertical rule placed via overlay so the HStack has 0 vertical flexibility
                                    Rectangle()
                                        .fill(palette.hairline)
                                        .frame(width: 0.5)
                                        .offset(x: stageColumnWidth + dividerOffset)
                                        .accessibilityHidden(true)
                                }
                            }
                            .fixedSize(horizontal: false, vertical: true)
                        } else {
                            // Flowing Vertical Choreography (< 920pt or compact embedded mode)
                            heroStageView(
                                variant: variant,
                                step: step,
                                hideContractumSpoiler: hideContractumSpoiler
                            )

                            if isPredictChallengeStep {
                                predictionDeckView(
                                    variant: variant,
                                    step: step
                                )
                            } else if isPredictModeActive && step.isFinalStep {
                                predictCompletionBannerView(variant: variant)
                            }

                            scrubberAndTransportView(
                                variant: variant,
                                hideContractumSpoiler: hideContractumSpoiler
                            )

                            if compact {
                                ReductionStepInsightPanel(
                                    step: step,
                                    variantSummary: variant.summary,
                                    compact: true,
                                    hideSpoiler: false,
                                    showTopDivider: true,
                                    palette: palette,
                                    fontScale: fontScale,
                                    legibilityWeight: legibilityWeight
                                )
                                .equatable()
                            } else {
                                studioTierThree(
                                    variant: variant,
                                    step: step,
                                    hideSpoiler: hideContractumSpoiler
                                )
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                emptyScenarioPlaceholder
                    .padding(.horizontal, ownsViewportLayout ? viewportHorizontalPadding : 0)
            }
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            guard lockedCanvasWidth == nil else { return 0 }
            let w = proxy.size.width
            guard w.isFinite, w > 0 else { return 0 }
            return floor(w)
        } action: { width in
            guard lockedCanvasWidth == nil else { return }
            guard width > 0, abs(canvasWidth - width) >= 1 else { return }
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                canvasWidth = width
            }
        }
        .task(id: externalPrepared == nil ? scenario.id : "__external__") {
            guard externalPrepared == nil else { return }
            let target = scenario
            if let hit = PreparedReductionScenarioCache.cached(for: target.id) {
                if fallbackPrepared?.scenarioId != hit.scenarioId {
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        fallbackPrepared = hit
                    }
                }
                return
            }
            let built = await Task.detached(priority: .utility) {
                PreparedReductionScenarioCache.build(target)
            }.value
            PreparedReductionScenarioCache.store(built)
            guard !Task.isCancelled, scenario.id == target.id else { return }
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                fallbackPrepared = built
            }
        }
        .onChange(of: scenario.id) { _, _ in
            stopAutoPlay()
            cancelAutoAdvance()
            if externalPrepared == nil {
                fallbackPrepared = PreparedReductionScenarioCache.cached(for: scenario.id)
            }
            selectedVariantIndex = 0
            currentStepIndex = 0
            stepDirection = 1
            revealedMaxStepIndex = 0
            resetPredictionStateForStep()
            onActiveVariantChange?(0)
            onCanResetChange?(false)
        }
        .onChange(of: resetNonce) { _, _ in
            resetSteps(fireHaptics: false)
        }
        .onChange(of: currentStepIndex) { _, newValue in
            if newValue > revealedMaxStepIndex {
                revealedMaxStepIndex = newValue
            }
            onCanResetChange?(newValue > 0 || isAutoPlaying)
        }
        .onChange(of: isAutoPlaying) { _, playing in
            onCanResetChange?(safeStepIndex > 0 || playing)
        }
        .onChange(of: isPredictModeActive) { _, predict in
            if predict {
                stopAutoPlay()
            }
            cancelAutoAdvance()
            resetPredictionStateForStep()
        }
        .background {
            if !compact && (isAutoPlaying || autoAdvanceTask != nil) {
                ReductionStepperAutoPlayGuard {
                    stopAutoPlay()
                    cancelAutoAdvance()
                }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                stopAutoPlay()
                cancelAutoAdvance()
            }
        }
        .onAppear {
            for assetName in ["redex_tap_spark", "normal_form_seal_flourish", "verification_check_flourish"] {
                if LottieCache.shared.cachedAnimation(named: assetName) == nil {
                    Task.detached(priority: .utility) {
                        _ = LottieCache.shared.animation(named: assetName)
                    }
                }
            }
        }
        .onDisappear {
            stopAutoPlay()
            cancelAutoAdvance()
        }
        #if DEBUG
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("w24.reduction.debugStepForward"))) { note in
            guard !compact else { return }
            if let targetScenarioId = note.userInfo?["scenarioId"] as? String,
               targetScenarioId != scenario.id {
                return
            }
            stepForward()
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("W24BenchmarkSetReductionDisplayMode"))) { note in
            guard !compact else { return }
            guard let rawMode = (note.userInfo?["mode"] as? String)?.lowercased() else { return }
            let targetLevel: ReductFadingLevel
            switch rawMode {
            case "blocks", "visual":
                targetLevel = .visual
            case "hybrid":
                targetLevel = .hybrid
            case "code":
                targetLevel = .code
            default:
                return
            }
            selectFadingLevel(targetLevel)
        }
        #endif
        .accessibilityElement(children: .contain)
    }

    // MARK: - Shared Stage & Workbench Subviews

    private func heroStageView(
        variant: PreparedReductionVariant,
        step: PreparedReductionStep,
        hideContractumSpoiler: Bool
    ) -> some View {
        ReductionHeroStage(
            variantId: variant.id,
            step: step,
            previousStep: previousStep,
            stepDirection: stepDirection,
            redexTapSparkNonce: redexTapSparkNonce,
            compact: compact,
            hideContractumSpoiler: hideContractumSpoiler,
            isPredictMode: isPredictModeActive,
            fadingLevel: activeFadingLevel,
            palette: palette,
            fontScale: fontScale,
            reduceMotion: reduceMotion,
            onSelectFadingLevel: compact ? nil : { level in
                selectFadingLevel(level)
            },
            onTapRedex: (!isPredictModeActive && !step.isFinalStep && !step.redex.isEmpty)
                ? { stepForwardFromRedexTap() }
                : nil
        )
        .equatable()
    }

    private func compactStickyThumbDock(
        variant: PreparedReductionVariant,
        hideContractumSpoiler: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ReductionProgressScrubber(
                variantId: variant.id,
                steps: steps,
                currentIndex: safeStepIndex,
                hideRuleSpoiler: hideContractumSpoiler,
                palette: palette,
                fontScale: fontScale,
                reduceMotion: reduceMotion,
                onJump: { idx in
                    jumpToStep(idx, fromScrub: false)
                },
                onScrub: { idx in
                    jumpToStep(idx, fromScrub: true)
                }
            )
            .equatable()

            ReductionTransportBar(
                isAtFirstStep: safeStepIndex == 0,
                isAtLastStep: steps.isEmpty || safeStepIndex >= steps.count - 1,
                isAutoPlaying: isAutoPlaying,
                isPredictMode: isPredictModeActive,
                playbackSpeed: playbackSpeed,
                compact: true,
                isCompactPhoneLayout: true,
                showButtonTitles: false,
                palette: palette,
                reduceMotion: reduceMotion,
                onReset: {
                    resetSteps(fireHaptics: false)
                },
                onPrevious: stepBackward,
                onTogglePlay: toggleAutoPlay,
                onNext: stepForward,
                onSelectSpeed: selectPlaybackSpeed
            )
            .equatable()
        }
        .padding(.horizontal, 14)
        .padding(.top, 6)
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.elevatedSurface.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) {
            HairlineDivider()
        }
    }

    private func scrubberAndTransportView(
        variant: PreparedReductionVariant,
        hideContractumSpoiler: Bool
    ) -> some View {
        let useCompactPhoneTransport = isCompactPhoneLayout || isPhoneLandscapeWorkbench
        return VStack(alignment: .leading, spacing: (compact || isPhoneLandscapeWorkbench) ? 8 : 10) {
            ReductionProgressScrubber(
                variantId: variant.id,
                steps: steps,
                currentIndex: safeStepIndex,
                hideRuleSpoiler: hideContractumSpoiler,
                palette: palette,
                fontScale: fontScale,
                reduceMotion: reduceMotion,
                onJump: { idx in
                    jumpToStep(idx, fromScrub: false)
                },
                onScrub: { idx in
                    jumpToStep(idx, fromScrub: true)
                }
            )
            .equatable()

            ReductionTransportBar(
                isAtFirstStep: safeStepIndex == 0,
                isAtLastStep: steps.isEmpty || safeStepIndex >= steps.count - 1,
                isAutoPlaying: isAutoPlaying,
                isPredictMode: isPredictModeActive,
                playbackSpeed: playbackSpeed,
                compact: compact || useCompactPhoneTransport,
                isCompactPhoneLayout: useCompactPhoneTransport,
                showButtonTitles: showTransportButtonTitles,
                palette: palette,
                reduceMotion: reduceMotion,
                onReset: {
                    resetSteps(fireHaptics: false)
                },
                onPrevious: stepBackward,
                onTogglePlay: toggleAutoPlay,
                onNext: stepForward,
                onSelectSpeed: selectPlaybackSpeed
            )
            .equatable()
        }
    }

    private func predictionDeckView(
        variant: PreparedReductionVariant,
        step: PreparedReductionStep
    ) -> some View {
        ReductionPredictionDeck(
            variantId: variant.id,
            step: step,
            totalPredictableSteps: max(steps.count - 1, 1),
            wrongOptionIds: wrongOptionIdsForCurrentStep,
            shakeTriggerByOptionId: shakeTriggerByOptionId,
            activeMisconceptionHint: activeMisconceptionHint,
            isSolved: solvedCurrentStepInSession,
            palette: palette,
            fontScale: fontScale,
            reduceMotion: reduceMotion,
            legibilityWeight: legibilityWeight,
            onPickOption: { option in
                handlePredictionSelection(option, for: step, in: variant)
            },
            onAdvanceNext: {
                advanceAfterSolvedPrediction()
            }
        )
        .equatable()
    }

    private func predictCompletionBannerView(
        variant: PreparedReductionVariant
    ) -> some View {
        let variantCount = prepared?.variants.count ?? 0
        return ReductionPredictCompletionBanner(
            variant: variant,
            totalVariants: variantCount,
            currentVariantIndex: safeVariantIndex,
            palette: palette,
            fontScale: fontScale,
            onReplay: {
                StudioHaptics.tap()
                resetSteps()
            },
            onNextVariant: variantCount > 1 ? {
                selectVariant((safeVariantIndex + 1) % variantCount)
            } : nil
        )
    }

    // MARK: - Studio Header (Swiss-Japanese Atelier Opener — Zero Segmented Control Fatigue)

    private func studioHeader(variant: PreparedReductionVariant) -> some View {
        VStack(alignment: .leading, spacing: isPhoneLandscapeWorkbench ? 6 : 8) {
            if isHeaderInlineRow {
                // Single architectural header row: Title on left, Inline Variant Menu Pill + ONE Mode Switch on right
                HStack(alignment: .center, spacing: 14) {
                    headerTitleLockup

                    Spacer(minLength: 12)

                    HStack(alignment: .center, spacing: 10) {
                        variantMenuControl(variant: variant)
                        modeTogglePicker
                    }
                    .fixedSize(horizontal: true, vertical: false)
                }
            } else if isCompactPhoneLayout || isPhoneLandscapeWorkbench {
                // Zero-overflow stacked Craft/Duolingo header for iPhone portrait & phone landscape left column
                headerTitleLockup

                modeTogglePickerFullWidth

                HStack(alignment: .center, spacing: 8) {
                    variantMenuControl(variant: variant, allowFlexibleShrink: true)
                    Spacer(minLength: 0)
                }
            } else {
                headerTitleLockup

                HStack(alignment: .center, spacing: 10) {
                    variantMenuControl(variant: variant)
                    Spacer(minLength: 8)
                    modeTogglePicker
                }
            }

            let tagline = prepared?.tagline ?? scenario.tagline
            if !tagline.isEmpty && !isPhoneLandscapeWorkbench {
                EditorialInlineText(
                    tagline,
                    font: EditorialFonts.captionProse,
                    color: palette.secondaryInk,
                    codePointSize: 13.5,
                    lineSpacing: 4.5
                )
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var headerTitleLockup: some View {
        HStack(alignment: .firstTextBaseline, spacing: isPhoneLandscapeWorkbench ? 8 : 12) {
            Text(prepared?.num ?? scenario.num)
                .font(EditorialFonts.scaled(isPhoneLandscapeWorkbench ? 22 : 28, weight: .light, design: .serif, scale: fontScale).monospacedDigit())
                .foregroundStyle(palette.ink.opacity(palette.isDark ? 0.36 : 0.28))
                .fixedSize()

            EditorialInlineText(
                prepared?.title ?? scenario.title,
                font: EditorialFonts.scaled(isPhoneLandscapeWorkbench ? 18 : 23, weight: .bold, design: .serif, scale: fontScale),
                color: palette.ink,
                codePointSize: isPhoneLandscapeWorkbench ? 15.5 : 19,
                lineSpacing: 2,
                lineLimit: 2,
                showCodeBackground: false
            )
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Sleek inline Variant Menu Pill (`let 共享求值 ⌄`) replacing the heavy full-width segmented control.
    @ViewBuilder
    private func variantMenuControl(
        variant: PreparedReductionVariant,
        allowFlexibleShrink: Bool = false
    ) -> some View {
        let variants = prepared?.variants ?? []
        if variants.count > 1 {
            Menu {
                ForEach(Array(variants.enumerated()), id: \.element.id) { idx, item in
                    Button {
                        selectVariant(idx, fireHaptics: true)
                    } label: {
                        let rowLabel = "\(item.shortLabel)（\(item.steps.count) 步）"
                        if idx == safeVariantIndex {
                            Label(rowLabel, systemImage: "checkmark")
                        } else {
                            Text(rowLabel)
                        }
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Text("\(safeVariantIndex + 1)/\(variants.count)")
                        .font(EditorialFonts.scaledCode(10.5, weight: .semibold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(palette.accent)
                        .padding(.horizontal, 5.5)
                        .padding(.vertical, 1.5)
                        .background(palette.accentTint, in: Capsule())
                        .fixedSize()

                    Text(variant.shortLabel)
                        .font(EditorialFonts.scaled(12.5, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.ink)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    Image(systemName: "chevron.down")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(palette.mutedInk)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(palette.folio, in: Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(
                            palette.isHighContrast ? palette.structuralRule : palette.hairline,
                            lineWidth: palette.isHighContrast ? 1.1 : 0.6
                        )
                )
                .frame(minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Rectangle())
                .fixedSize(horizontal: !allowFlexibleShrink, vertical: false)
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.96, pressedOpacity: 0.88))
            .hoverEffect(.highlight)
            .accessibilityLabel("切换归约对比变体，当前：\(variant.shortLabel)")
        } else {
            HStack(spacing: 6) {
                Image(systemName: "function")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(palette.accent)
                    .accessibilityHidden(true)
                Text(variant.shortLabel)
                    .font(EditorialFonts.scaledCode(12, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(palette.linen.opacity(0.65), in: Capsule())
            .fixedSize(horizontal: !allowFlexibleShrink, vertical: false)
        }
    }

    private var modeToggleWidth: CGFloat {
        switch fontScale {
        case .compact: return 176
        case .standard: return 188
        case .comfortable: return 198
        case .large: return 208
        case .extraLarge: return 218
        }
    }

    private var modeTogglePicker: some View {
        StudioLiquidSegmentedControl(
            options: ReductionInteractionMode.allCases,
            selection: isPredictModeActive ? .predict : .observe,
            title: \.title,
            accessibilityId: { "reduction_interaction_mode_\($0.id)" },
            onSelect: { newMode in
                setPredictMode(newMode == .predict, fireHaptics: false)
            }
        )
        .frame(width: modeToggleWidth)
        .accessibilityLabel("切换观察推演与预测模式")
    }

    private var modeTogglePickerFullWidth: some View {
        StudioLiquidSegmentedControl(
            options: ReductionInteractionMode.allCases,
            selection: isPredictModeActive ? .predict : .observe,
            title: \.title,
            accessibilityId: { "reduction_interaction_mode_\($0.id)" },
            onSelect: { newMode in
                setPredictMode(newMode == .predict, fireHaptics: false)
            }
        )
        .frame(maxWidth: .infinity)
        .accessibilityLabel("切换观察推演与预测模式")
    }

    // MARK: - Studio Tier 3 (Open Hairline-Ruled Insight & Proof Ledger below 920pt)

    @ViewBuilder
    private func studioTierThree(
        variant: PreparedReductionVariant,
        step: PreparedReductionStep,
        hideSpoiler: Bool
    ) -> some View {
        let insightColumn = ReductionStepInsightPanel(
            step: step,
            variantSummary: variant.summary,
            compact: false,
            hideSpoiler: hideSpoiler,
            showTopDivider: !isWideTierThree,
            palette: palette,
            fontScale: fontScale,
            legibilityWeight: legibilityWeight
        )
        .equatable()

        let ledgerColumn = VStack(alignment: .leading, spacing: 14) {
            ReductionProofLedger(
                variantId: variant.id,
                steps: steps,
                currentIndex: safeStepIndex,
                isPredictMode: isPredictModeActive,
                revealedMaxIndex: max(revealedMaxStepIndex, safeStepIndex),
                showTopDivider: !isWideTierThree,
                palette: palette,
                fontScale: fontScale,
                legibilityWeight: legibilityWeight,
                onSelectStep: { idx in
                    jumpToStep(idx, fromScrub: false)
                }
            )
            .equatable()

            if onJumpToChapter != nil || onJumpToTypeclass != nil {
                quietCrossLinksFooter
            }
        }

        if isWideTierThree {
            let halfColumnWidth = max(floor((effectiveCanvasWidth - 37) * 0.5), 240)
            VStack(alignment: .leading, spacing: 18) {
                HairlineDivider()

                HStack(alignment: .top, spacing: 36.5) {
                    insightColumn
                        .frame(width: halfColumnWidth, alignment: .topLeading)
                        .fixedSize(horizontal: false, vertical: true)

                    ledgerColumn
                        .frame(width: halfColumnWidth, alignment: .topLeading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .fixedSize(horizontal: false, vertical: true)
                .overlay(alignment: .center) {
                    Rectangle()
                        .fill(palette.hairline)
                        .frame(width: 0.5)
                        .accessibilityHidden(true)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        } else {
            VStack(alignment: .leading, spacing: 20) {
                insightColumn
                ledgerColumn
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var quietCrossLinksFooter: some View {
        let pills = Group {
            if let onJumpToChapter {
                StudioCrossLinkPill(
                    destination: .chapter,
                    title: relatedChapterTitle ?? scenario.relatedChapterLabel,
                    prominence: .secondary,
                    reduceMotion: reduceMotion
                ) {
                    onJumpToChapter(scenario.relatedChapterId)
                }
                .accessibilityLabel("延伸精读：\(relatedChapterTitle ?? scenario.relatedChapterLabel)")
            }

            if let typeclassId = relatedTypeclassId, let onJumpToTypeclass {
                let typeclassLabel: String = {
                    if let kind = relatedTypeclassKind, !kind.isEmpty {
                        return "\(typeclassId) · \(kind)"
                    }
                    return typeclassId
                }()
                StudioCrossLinkPill(
                    destination: .typeclass,
                    title: typeclassLabel,
                    prominence: .secondary,
                    reduceMotion: reduceMotion
                ) {
                    onJumpToTypeclass(typeclassId)
                }
                .accessibilityLabel("在类型类图谱中查看 \(typeclassId)")
            }
        }

        if isCompactPhoneLayout || isPhoneLandscapeWorkbench {
            EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                pills
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 2)
        } else {
            HStack(spacing: 10) {
                pills
                Spacer(minLength: 0)
            }
            .padding(.top, 2)
        }
    }

    private var emptyScenarioPlaceholder: some View {
        HStack(spacing: 10) {
            Image(systemName: "arrow.triangle.branch")
                .foregroundStyle(palette.mutedInk)
                .accessibilityHidden(true)
            Text("当前归约场景暂无可用步骤。")
                .font(EditorialFonts.scaledCaption(fontScale))
                .foregroundStyle(palette.secondaryInk)
        }
        .padding(.vertical, 12)
    }

    // MARK: - Actions, Prediction Challenge & Auto-Play

    private func setPredictMode(_ enabled: Bool, fireHaptics: Bool = true) {
        guard isPredictModeActive != enabled else { return }
        if fireHaptics {
            StudioHaptics.selection()
        }
        stopAutoPlay()
        cancelAutoAdvance()
        let applyMode = {
            if let externalPredictMode {
                externalPredictMode.wrappedValue = enabled
            } else {
                localPredictMode = enabled
            }
            resetPredictionStateForStep()
        }
        if reduceMotion {
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx, applyMode)
        } else {
            withAnimation(.easeOut(duration: 0.16), applyMode)
        }
    }

    private func handlePredictionSelection(
        _ option: PreparedPredictionOption,
        for step: PreparedReductionStep,
        in variant: PreparedReductionVariant
    ) {
        guard !solvedCurrentStepInSession else { return }

        if option.isCorrect {
            StudioHaptics.success()
            cancelAutoAdvance()

            let markSolved = {
                solvedCurrentStepInSession = true
                activeMisconceptionHint = nil
                revealedMaxStepIndex = max(revealedMaxStepIndex, min(step.index + 1, steps.count - 1))
            }
            if reduceMotion {
                markSolved()
            } else {
                withAnimation(EditorialMotion.snappy, markSolved)
            }

            let targetIndex = step.index + 1
            let shouldAnimate = !reduceMotion
            let delayNanos: UInt64 = reduceMotion ? 700_000_000 : 920_000_000
            autoAdvanceTask = Task {
                try? await Task.sleep(nanoseconds: delayNanos)
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    guard isPredictModeActive,
                          safeStepIndex == step.index,
                          targetIndex < steps.count else { return }
                    stepDirection = 1
                    if shouldAnimate {
                        withAnimation(EditorialMotion.heroMorph) {
                            currentStepIndex = targetIndex
                            resetPredictionStateForStep()
                        }
                    } else {
                        currentStepIndex = targetIndex
                        resetPredictionStateForStep()
                    }
                }
            }
        } else {
            StudioHaptics.softError()
            let applyWrong = {
                wrongOptionIdsForCurrentStep.insert(option.id)
                shakeTriggerByOptionId[option.id, default: 0] &+= 1
                activeMisconceptionHint = option.misconceptionCue
            }
            if reduceMotion {
                applyWrong()
            } else {
                withAnimation(EditorialMotion.disclosure, applyWrong)
            }
        }
    }

    private func advanceAfterSolvedPrediction() {
        cancelAutoAdvance()
        guard safeStepIndex < steps.count - 1 else { return }
        StudioHaptics.selection()
        stepDirection = 1
        let target = safeStepIndex + 1
        if reduceMotion {
            currentStepIndex = target
            resetPredictionStateForStep()
        } else {
            withAnimation(EditorialMotion.heroMorph) {
                currentStepIndex = target
                resetPredictionStateForStep()
            }
        }
    }

    private func resetPredictionStateForStep() {
        wrongOptionIdsForCurrentStep.removeAll()
        shakeTriggerByOptionId.removeAll()
        activeMisconceptionHint = nil
        solvedCurrentStepInSession = false
    }

    private func cancelAutoAdvance() {
        autoAdvanceTask?.cancel()
        autoAdvanceTask = nil
    }

    private func selectVariant(_ index: Int, fireHaptics: Bool = true) {
        let clamped = min(max(index, 0), max((prepared?.variants.count ?? 1) - 1, 0))
        guard clamped != safeVariantIndex else { return }
        if fireHaptics {
            StudioHaptics.selection()
        }
        stopAutoPlay()
        cancelAutoAdvance()
        stepDirection = 1
        EditorialMotion.perform(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion) {
            selectedVariantIndex = clamped
            currentStepIndex = 0
            revealedMaxStepIndex = 0
            resetPredictionStateForStep()
        }
        onActiveVariantChange?(clamped)
    }

    private func jumpToStep(_ index: Int, fromScrub: Bool) {
        let clamped = min(max(index, 0), max(steps.count - 1, 0))
        guard clamped != safeStepIndex else { return }
        StudioHaptics.selection()
        if isAutoPlaying || !fromScrub {
            stopAutoPlay()
        }
        cancelAutoAdvance()
        stepDirection = clamped >= safeStepIndex ? 1 : -1
        if reduceMotion || fromScrub {
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                currentStepIndex = clamped
                resetPredictionStateForStep()
            }
        } else {
            withAnimation(stepAnimation) {
                currentStepIndex = clamped
                resetPredictionStateForStep()
            }
        }
    }

    private func resetSteps(fireHaptics: Bool = true) {
        stopAutoPlay()
        cancelAutoAdvance()
        let needsPredictionReset = !wrongOptionIdsForCurrentStep.isEmpty || solvedCurrentStepInSession || activeMisconceptionHint != nil
        guard safeStepIndex != 0 || needsPredictionReset else { return }
        if fireHaptics {
            StudioHaptics.tap()
        }
        stepDirection = -1
        if reduceMotion {
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                currentStepIndex = 0
                revealedMaxStepIndex = 0
                resetPredictionStateForStep()
            }
        } else {
            withAnimation(stepAnimation) {
                currentStepIndex = 0
                revealedMaxStepIndex = 0
                resetPredictionStateForStep()
            }
        }
    }

    private func stepBackward() {
        stopAutoPlay()
        cancelAutoAdvance()
        guard safeStepIndex > 0 else { return }
        StudioHaptics.selection()
        stepDirection = -1
        if reduceMotion {
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                currentStepIndex = safeStepIndex - 1
                resetPredictionStateForStep()
            }
        } else {
            withAnimation(stepAnimation) {
                currentStepIndex = safeStepIndex - 1
                resetPredictionStateForStep()
            }
        }
    }

    private func stepForward() {
        stopAutoPlay()
        cancelAutoAdvance()
        guard safeStepIndex < steps.count - 1 else { return }
        StudioHaptics.selection()
        stepDirection = 1
        if reduceMotion {
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                currentStepIndex = safeStepIndex + 1
                resetPredictionStateForStep()
            }
        } else {
            withAnimation(stepAnimation) {
                currentStepIndex = safeStepIndex + 1
                resetPredictionStateForStep()
            }
        }
    }

    private func stepForwardFromRedexTap() {
        guard !isPredictModeActive else { return }
        stopAutoPlay()
        cancelAutoAdvance()
        guard safeStepIndex < steps.count - 1 else { return }
        // Beat 1: Crisp light physical haptic (`UIImpactFeedbackGenerator(style: .light)`)
        StudioHaptics.tap()
        stepDirection = 1
        // Beat 2: Trigger one-shot custom vector Lottie β-reduction spark at tapped redex anchor
        redexTapSparkNonce &+= 1
        // Beat 3: Fluid expression metamorphosis + synchronized scrubber/rail/ledger glide
        // (`ReductVisualExpressionView` remains insulated via `.transaction { $0.animation = nil }`
        // and runs a single-tree pure-GPU spring so A10X never hits software transparency layers.)
        if reduceMotion {
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                currentStepIndex = safeStepIndex + 1
                resetPredictionStateForStep()
            }
        } else {
            withAnimation(stepAnimation) {
                currentStepIndex = safeStepIndex + 1
                resetPredictionStateForStep()
            }
        }
    }

    private func selectPlaybackSpeed(_ speed: PlaybackSpeed) {
        guard playbackSpeed != speed else { return }
        StudioHaptics.selection()
        playbackSpeed = speed
        if isAutoPlaying {
            startAutoPlayLoop()
        }
    }

    private func toggleAutoPlay() {
        StudioHaptics.tap()
        if isAutoPlaying {
            stopAutoPlay()
            return
        }

        if safeStepIndex >= steps.count - 1 {
            stepDirection = -1
            currentStepIndex = 0
        }

        isAutoPlaying = true
        startAutoPlayLoop()
    }

    private func startAutoPlayLoop() {
        autoPlayTask?.cancel()
        let intervalNanos = playbackSpeed.intervalNanoseconds(reduceMotion: reduceMotion)
        let totalStepCount = steps.count
        let shouldAnimate = !reduceMotion

        autoPlayTask = Task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: intervalNanos)
                guard !Task.isCancelled else { break }

                let shouldContinue = await MainActor.run { () -> Bool in
                    guard isAutoPlaying else { return false }
                    if currentStepIndex < totalStepCount - 1 {
                        stepDirection = 1
                        if shouldAnimate {
                            withAnimation(EditorialMotion.heroMorph) {
                                currentStepIndex += 1
                            }
                        } else {
                            currentStepIndex += 1
                        }
                        return currentStepIndex < totalStepCount - 1
                    } else {
                        isAutoPlaying = false
                        return false
                    }
                }

                if !shouldContinue {
                    await MainActor.run {
                        isAutoPlaying = false
                    }
                    break
                }
            }
        }
    }

    private func stopAutoPlay() {
        autoPlayTask?.cancel()
        autoPlayTask = nil
        if isAutoPlaying {
            isAutoPlaying = false
        }
    }
}

// MARK: - Isolated Auto-Play Active-Mode Guard (Mounted Strictly While Playing)

private struct ReductionStepperAutoPlayGuard: View {
    @Environment(AppStateStore.self) private var store: AppStateStore?
    let onDeactivate: () -> Void

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onChange(of: store?.activeMode) { _, newMode in
                if let newMode, newMode != .reduction {
                    onDeactivate()
                }
            }
            .onChange(of: store?.reductionSubmode) { _, newSubmode in
                if let newSubmode, newSubmode != .equational {
                    onDeactivate()
                }
            }
    }
}

// MARK: - Interaction Mode (`观察推演` | `预测挑战`)

private enum ReductionInteractionMode: String, CaseIterable, Identifiable, Hashable {
    case observe
    case predict

    var id: String { rawValue }

    var title: String {
        switch self {
        case .observe: return "观察推演"
        case .predict: return "预测挑战"
        }
    }
}

// MARK: - Playback Speed

private enum PlaybackSpeed: String, CaseIterable, Equatable, Sendable, Identifiable {
    case slow
    case normal
    case brisk

    var id: String { rawValue }

    var label: String {
        switch self {
        case .slow: return "0.75×"
        case .normal: return "1.0×"
        case .brisk: return "1.5×"
        }
    }

    var menuTitle: String {
        switch self {
        case .slow: return "0.75× · 细读"
        case .normal: return "1.0× · 标准"
        case .brisk: return "1.5× · 疾速"
        }
    }

    func intervalNanoseconds(reduceMotion: Bool) -> UInt64 {
        if reduceMotion {
            switch self {
            case .slow: return 2_800_000_000
            case .normal: return 2_200_000_000
            case .brisk: return 1_600_000_000
            }
        }
        switch self {
        case .slow: return 1_900_000_000
        case .normal: return 1_350_000_000
        case .brisk: return 900_000_000
        }
    }
}

// MARK: - Adaptive Quiet 3-Tone Editorial Syntax Palette (Synced 1:1 with HaskellSyntaxHighlighter)

private enum ReductionSyntaxColors {
    static let adaptive: EditorialSyntaxPalette = EditorialSyntaxPalette.adaptive

    static func resolved(isDark _: Bool) -> EditorialSyntaxPalette {
        adaptive
    }
}

// MARK: - Thread-Safe O(1) Scenario Cache (Off-Main-Thread Build & Full In-Memory Retention)

internal enum PreparedReductionScenarioCache {
    private final class Storage: @unchecked Sendable {
        let lock = NSLock()
        var byId: [String: PreparedReductionScenario] = [:]
    }

    private static let storage = Storage()
    /// Holds all 18 scenarios (plus headroom) concurrently in memory so cached switches cost 0ms.
    private static let maxEntries = 32

    static func cached(for scenarioId: String) -> PreparedReductionScenario? {
        storage.lock.lock()
        defer { storage.lock.unlock() }
        return storage.byId[scenarioId]
    }

    static func contains(_ scenarioId: String) -> Bool {
        storage.lock.lock()
        defer { storage.lock.unlock() }
        return storage.byId[scenarioId] != nil
    }

    static func store(_ prepared: PreparedReductionScenario) {
        storage.lock.lock()
        if storage.byId.count >= maxEntries && storage.byId[prepared.scenarioId] == nil {
            storage.byId.removeAll(keepingCapacity: true)
        }
        storage.byId[prepared.scenarioId] = prepared
        storage.lock.unlock()
    }

    static func build(_ scenario: ReductionScenario) -> PreparedReductionScenario {
        PreparedReductionScenario(scenario: scenario)
    }

    /// Synchronous lookup/build retained solely for embedded compact initializers.
    static func prepared(for scenario: ReductionScenario) -> PreparedReductionScenario {
        if let hit = cached(for: scenario.id) {
            return hit
        }
        let built = build(scenario)
        store(built)
        return built
    }

    /// Builds off-main-thread at `.userInitiated` priority on cache miss; returns immediately on hit.
    static func prepareAsync(for scenario: ReductionScenario) async -> PreparedReductionScenario {
        if let hit = cached(for: scenario.id) {
            return hit
        }
        let built = await Task.detached(priority: .userInitiated) {
            PreparedReductionScenario(scenario: scenario)
        }.value
        store(built)
        return built
    }

    /// Quiet background prewarm at `.utility` priority for neighboring scenarios (`index ± 1`).
    static func prewarm(_ scenario: ReductionScenario) async {
        guard !contains(scenario.id) else { return }
        let built = await Task.detached(priority: .utility) {
            PreparedReductionScenario(scenario: scenario)
        }.value
        store(built)
    }
}

// MARK: - Precomputed Cache Models (Built Once Per Scenario, Strictly Sendable)

internal struct PreparedReductionScenario: Equatable, Sendable {
    internal let scenarioId: String
    fileprivate let num: String
    fileprivate let title: String
    fileprivate let shortTitle: String
    fileprivate let enTitle: String
    fileprivate let tagline: String
    fileprivate let variants: [PreparedReductionVariant]

    fileprivate init(scenario: ReductionScenario) {
        self.scenarioId = scenario.id
        self.num = scenario.num
        self.title = scenario.title
        self.shortTitle = scenario.shortTitle
        self.enTitle = scenario.enTitle
        self.tagline = scenario.tagline
        let allVariants = scenario.variants
        self.variants = allVariants.map { variant in
            let siblings = allVariants.filter { $0.id != variant.id }
            return PreparedReductionVariant(
                scenarioId: scenario.id,
                scenarioTitle: scenario.title,
                variant: variant,
                siblingVariants: siblings
            )
        }
    }
}

private struct PreparedPredictionOption: Equatable, Identifiable, Sendable {
    let id: String
    let expression: String
    let isCorrect: Bool
    let misconceptionCue: String
    let highlighted: AttributedString

    init(
        id: String,
        expression: String,
        isCorrect: Bool,
        misconceptionCue: String
    ) {
        self.id = id
        self.expression = expression
        self.isCorrect = isCorrect
        self.misconceptionCue = misconceptionCue
        self.highlighted = HaskellExpressionHighlighter.highlight(expression)
    }

    func attributed() -> AttributedString {
        highlighted
    }
}

private struct PreparedReductionVariant: Equatable, Identifiable, Sendable {
    let id: String
    let label: String
    let shortLabel: String
    let expression: String
    let summary: String
    let steps: [PreparedReductionStep]

    init(
        scenarioId: String,
        scenarioTitle: String,
        variant: ReductionVariant,
        siblingVariants: [ReductionVariant]
    ) {
        self.id = variant.id
        self.label = variant.label
        self.shortLabel = variant.shortLabel
        self.expression = variant.expression
        self.summary = variant.summary

        let rawSteps = variant.steps
        let count = rawSteps.count
        var builtSteps: [PreparedReductionStep] = []
        builtSteps.reserveCapacity(count)

        var forwardDiffs: [RedexContractumDiff?] = Array(repeating: nil, count: count)
        for idx in 0..<count {
            if idx + 1 < count {
                forwardDiffs[idx] = Self.computeDiff(from: rawSteps[idx], to: rawSteps[idx + 1])
            }
        }

        for idx in 0..<count {
            let raw = rawSteps[idx]
            let isFinal = (idx == count - 1)
            let incomingDiff: RedexContractumDiff? = idx > 0 ? forwardDiffs[idx - 1] : nil
            let outgoingDiff: RedexContractumDiff? = forwardDiffs[idx]
            let predictionOptions: [PreparedPredictionOption] = isFinal
                ? []
                : Self.buildPredictionOptions(
                    stepIndex: idx,
                    rawSteps: rawSteps,
                    variant: variant,
                    siblingVariants: siblingVariants
                )

            builtSteps.append(
                PreparedReductionStep(
                    identityKey: "\(scenarioId)::\(variant.id)::\(idx)",
                    index: idx,
                    raw: raw,
                    isFinalStep: isFinal,
                    incomingDiff: incomingDiff,
                    outgoingDiff: outgoingDiff,
                    predictionOptions: predictionOptions
                )
            )
        }
        self.steps = builtSteps
    }

    // MARK: - Deterministic Brilliant Prediction Deck Generator (Zero Runtime Allocation)

    private static func buildPredictionOptions(
        stepIndex: Int,
        rawSteps: [ReductionStep],
        variant: ReductionVariant,
        siblingVariants: [ReductionVariant]
    ) -> [PreparedPredictionOption] {
        guard stepIndex + 1 < rawSteps.count else { return [] }
        let current = rawSteps[stepIndex]
        let next = rawSteps[stepIndex + 1]
        let currentExpr = current.fullExpression.trimmingCharacters(in: .whitespacesAndNewlines)
        let correctExpr = next.fullExpression.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !correctExpr.isEmpty else { return [] }

        var distractors: [(expr: String, cue: String)] = []
        var usedExpressions: Set<String> = [correctExpr, currentExpr]

        func appendDistractor(_ rawExpr: String, cue: String) {
            guard distractors.count < 2 else { return }
            let trimmed = rawExpr.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, trimmed.count <= 140, !usedExpressions.contains(trimmed) else { return }
            usedExpressions.insert(trimmed)
            distractors.append((trimmed, cue))
        }

        let initialBinding = extractLetBinding(from: rawSteps.first?.fullExpression ?? "")

        // 1. Pedagogical Call-by-Need misconception distractors (let-thunk, skipped sharing, eager inner reduction)
        if let binding = extractLetBinding(from: currentExpr) {
            let duplicated = replaceIdentifier(binding.name, with: "(\(binding.rhs))", in: binding.body)
            appendDistractor(
                duplicated,
                cue: "这是 Call-by-Name 的重复展开；Call-by-Need 只在堆上建立单个共享 Thunk，不会急着把绑定体复制多份。"
            )
            if let eagerRhs = evaluateSimpleBinaryArithmetic(in: binding.rhs) {
                appendDistractor(
                    "let \(binding.name) = \(eagerRhs) in \(binding.body)",
                    cue: "这是急切求值（Call-by-Value）；惰性求值在绑定阶段不会立即计算右侧算术表达式。"
                )
                let eagerBody = replaceIdentifier(binding.name, with: eagerRhs, in: binding.body)
                appendDistractor(
                    eagerBody,
                    cue: "急切求值会提前算完绑定并代入；GHC 会先进入主体，等真正需求时再强制求值。"
                )
            }
        }

        if current.ruleKind.lowercased() == "share", let binding = initialBinding {
            let unshared = replaceIdentifier(binding.name, with: "(\(binding.rhs))", in: currentExpr)
            appendDistractor(
                unshared,
                cue: "忽略了堆节点共享（Sharing）：第一次求值后 Thunk 已被原地覆写，第二次引用直接复用结果。"
            )
        }

        if let eagerInner = reduceOneParenthesizedArithmetic(in: correctExpr) {
            appendDistractor(
                eagerInner,
                cue: "过早对内部子表达式执行了严格求值；惰性归约会在堆中保留未求值的 Thunk，而非立即折叠算术。"
            )
        }

        if currentExpr.contains("take ") && currentExpr.contains("[1..]") {
            appendDistractor(
                "take 3 [1, 2, 3]",
                cue: "无限流不会一次性展开完整列表；take 每次仅按需驱动 enumFrom 吐出一个 (:) 构造子。"
            )
        }

        if current.ruleKind.lowercased() == "shortcircuit" {
            if currentExpr.contains("False &&") {
                appendDistractor(
                    "False && undefined",
                    cue: "(&&) 对右操作数非严格：遇到 False 即立刻短路，绝不会去触碰右支的 undefined。"
                )
            } else if currentExpr.contains("Nothing >>=") {
                appendDistractor(
                    "Just (Nothing + 1)",
                    cue: "Monad 失败态命中 Nothing >>= _ = Nothing，会直接跳过右侧整个 lambda。"
                )
            } else if currentExpr.contains("take 0") {
                appendDistractor(
                    "1 : 2 : 3 : enumFrom 4",
                    cue: "take 0 _ = [] 是短路基准情形，会立即以 [] 收尾并丢弃尾部休眠 Thunk。"
                )
            }
        }

        if currentExpr.hasPrefix("do {") {
            let wrongSeq = correctExpr.replacingOccurrences(of: ">>=", with: ">>")
            appendDistractor(
                wrongSeq,
                cue: "注意 `<-` 绑定必须把解包出的值传给后续作用域，去糖后应使用 `(>>=)` 与 lambda，而非丢弃值的 `(>>)`。"
            )
        }

        // 2. Plausible step-skipping distractors from later steps of the same variant
        if stepIndex + 2 < rawSteps.count {
            appendDistractor(
                rawSteps[stepIndex + 2].fullExpression,
                cue: "这一步跳过了中间的按需归约环节；请追踪当前外层 Redex 精确的下一步重写。"
            )
        }
        if stepIndex + 1 < rawSteps.count - 1, let lastStep = rawSteps.last {
            appendDistractor(
                lastStep.fullExpression,
                cue: "这是最终范式而非当前单步结果；先确认紧接在当前 Redex 之后的中间状态。"
            )
        }
        if stepIndex + 3 < rawSteps.count {
            appendDistractor(
                rawSteps[stepIndex + 3].fullExpression,
                cue: "步幅跨得太远了，当前只需完成单个 Redex 的等式替换。"
            )
        }

        // 3. Analogous steps from sibling variants (e.g. foldl vs foldl' vs foldr)
        for sibling in siblingVariants {
            if distractors.count >= 2 { break }
            let candidateIndices = [stepIndex + 1, stepIndex, max(0, sibling.steps.count - 1)]
            for sIdx in candidateIndices where sibling.steps.indices.contains(sIdx) {
                appendDistractor(
                    sibling.steps[sIdx].fullExpression,
                    cue: "这是对照变体的求值路径，注意当前变体在严格性与求值顺序上的差异。"
                )
            }
        }

        // 4. Earlier-step or safe structural fallback (guarantees strictly 3 options for every step)
        if stepIndex > 0 {
            appendDistractor(
                rawSteps[stepIndex - 1].fullExpression,
                cue: "这是上一步的表达式，归约应当向前推进而不是回退。"
            )
        }

        for idx in 0..<rawSteps.count where idx != stepIndex && idx != stepIndex + 1 {
            appendDistractor(
                rawSteps[idx].fullExpression,
                cue: "该表达式属于本推演中的其他阶段，并非当前 Redex 的直接下一步。"
            )
        }

        if distractors.count < 2 {
            let trimmedRedex = current.redex.trimmingCharacters(in: .whitespacesAndNewlines)
            appendDistractor(
                "\(current.before)THUNK(\(trimmedRedex))\(current.after)",
                cue: "此处并不会将当前 Redex 原样再次封装为 Thunk。"
            )
        }
        if distractors.count < 2 {
            appendDistractor(
                "(\(correctExpr)) `seq` \(currentExpr)",
                cue: "GHC 不会在无 `seq` 标注时插入额外的强制求值屏障。"
            )
        }

        let rawOptions: [PreparedPredictionOption] = [
            PreparedPredictionOption(
                id: "\(variant.id)-\(stepIndex)-correct",
                expression: correctExpr,
                isCorrect: true,
                misconceptionCue: ""
            )
        ] + distractors.enumerated().map { offset, item in
            PreparedPredictionOption(
                id: "\(variant.id)-\(stepIndex)-d\(offset)",
                expression: item.expr,
                isCorrect: false,
                misconceptionCue: item.cue
            )
        }

        // Deterministic stable sort using FNV-1a hash so option order is evenly distributed across A/B/C with zero flicker
        return rawOptions.sorted { lhs, rhs in
            let lh = fnv1a64("\(variant.id)::\(stepIndex)::\(lhs.expression)")
            let rh = fnv1a64("\(variant.id)::\(stepIndex)::\(rhs.expression)")
            if lh != rh { return lh < rh }
            return lhs.expression < rhs.expression
        }
    }

    private static func fnv1a64(_ string: String) -> UInt64 {
        var hash: UInt64 = 14695981039346656037
        for byte in string.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1099511628211
        }
        return hash
    }

    private static func extractLetBinding(from expr: String) -> (name: String, rhs: String, body: String)? {
        guard expr.hasPrefix("let "),
              let eqRange = expr.range(of: " = "),
              let inRange = expr.range(of: " in ", range: eqRange.upperBound..<expr.endIndex) else {
            return nil
        }
        let name = String(expr[expr.index(expr.startIndex, offsetBy: 4)..<eqRange.lowerBound])
            .trimmingCharacters(in: .whitespaces)
        let rhs = String(expr[eqRange.upperBound..<inRange.lowerBound])
            .trimmingCharacters(in: .whitespaces)
        let body = String(expr[inRange.upperBound...])
            .trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, name.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" || $0 == "'" }),
              !rhs.isEmpty, !body.isEmpty else {
            return nil
        }
        return (name, rhs, body)
    }

    private static func replaceIdentifier(_ identifier: String, with replacement: String, in source: String) -> String {
        let chars = Array(source)
        let count = chars.count
        var output = ""
        var i = 0
        while i < count {
            if chars[i].isLetter || chars[i] == "_" {
                let start = i
                while i < count && (chars[i].isLetter || chars[i].isNumber || chars[i] == "_" || chars[i] == "'") {
                    i += 1
                }
                let word = String(chars[start..<i])
                output.append(word == identifier ? replacement : word)
            } else {
                output.append(chars[i])
                i += 1
            }
        }
        return output
    }

    private static func evaluateSimpleBinaryArithmetic(in expr: String) -> String? {
        let parts = expr.split(separator: " ").map(String.init)
        guard parts.count == 3, let lhs = Int(parts[0]), let rhs = Int(parts[2]) else {
            return nil
        }
        switch parts[1] {
        case "+": return String(lhs + rhs)
        case "-": return String(lhs - rhs)
        case "*": return String(lhs * rhs)
        default: return nil
        }
    }

    private static func reduceOneParenthesizedArithmetic(in expr: String) -> String? {
        let chars = Array(expr)
        var i = 0
        while i < chars.count {
            if chars[i] == "(" {
                var j = i + 1
                while j < chars.count && chars[j] != ")" && chars[j] != "(" {
                    j += 1
                }
                if j < chars.count && chars[j] == ")" {
                    let inner = String(chars[(i + 1)..<j]).trimmingCharacters(in: .whitespaces)
                    if let evaluated = evaluateSimpleBinaryArithmetic(in: inner) {
                        let prefix = String(chars[0..<i])
                        let suffix = String(chars[(j + 1)...])
                        return prefix + evaluated + suffix
                    }
                }
            }
            i += 1
        }
        return nil
    }

    private static func computeDiff(from current: ReductionStep, to next: ReductionStep) -> RedexContractumDiff? {
        let fromRedex = current.redex.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !fromRedex.isEmpty else { return nil }

        let nextFull = next.fullExpression

        if nextFull.hasPrefix(current.before) && nextFull.hasSuffix(current.after) {
            let startOffset = current.before.count
            let endOffset = nextFull.count - current.after.count
            if endOffset >= startOffset {
                let startIdx = nextFull.index(nextFull.startIndex, offsetBy: startOffset)
                let endIdx = nextFull.index(nextFull.startIndex, offsetBy: endOffset)
                let contractum = String(nextFull[startIdx..<endIdx]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !contractum.isEmpty && contractum != fromRedex {
                    return RedexContractumDiff(fromRedex: fromRedex, toContractum: contractum)
                }
            }
        }

        let prevChars = Array(current.fullExpression)
        let nextChars = Array(nextFull)
        var prefixLen = 0
        let minLen = min(prevChars.count, nextChars.count)
        while prefixLen < minLen && prevChars[prefixLen] == nextChars[prefixLen] {
            prefixLen += 1
        }
        var suffixLen = 0
        while suffixLen < (minLen - prefixLen) &&
                prevChars[prevChars.count - 1 - suffixLen] == nextChars[nextChars.count - 1 - suffixLen] {
            suffixLen += 1
        }

        let nextMidEnd = nextChars.count - suffixLen
        if prefixLen <= nextMidEnd {
            let changed = String(nextChars[prefixLen..<nextMidEnd]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !changed.isEmpty && changed != fromRedex && changed.count <= 96 {
                return RedexContractumDiff(fromRedex: fromRedex, toContractum: changed)
            }
        }

        let trimmedNext = nextFull.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedNext.isEmpty && trimmedNext != fromRedex && trimmedNext.count <= 64 {
            return RedexContractumDiff(fromRedex: fromRedex, toContractum: trimmedNext)
        }

        return nil
    }
}

private struct RedexContractumDiff: Equatable, Sendable {
    let fromRedex: String
    let toContractum: String
}

private struct PreparedReductionStep: Equatable, Identifiable, Sendable {
    let identityKey: String
    let index: Int
    let stepNumberLabel: String
    let before: String
    let redex: String
    let after: String
    let fullExpression: String
    let rule: String
    let explanation: String
    let trimmedHeapNote: String?
    let isFinalStep: Bool
    let presentation: RuleKindPresentation
    let incomingDiff: RedexContractumDiff?
    let outgoingDiff: RedexContractumDiff?
    let predictionOptions: [PreparedPredictionOption]

    // Theme-invariant dynamic AttributedStrings backed by EditorialSyntaxPalette.adaptive (0ms Light ↔ Dark repaint)
    let beforeHighlighted: AttributedString
    let afterHighlighted: AttributedString

    // Precomputed deterministic Reduct / Alligator-Eggs AST (zero parsing in `body`)
    let reductTree: ReductVisualNode

    var id: Int { index }

    /// O(1) value equality: every `PreparedReductionStep` is immutable once built for `(scenarioId, variantId, index)`.
    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.identityKey == rhs.identityKey
    }

    init(
        identityKey: String,
        index: Int,
        raw: ReductionStep,
        isFinalStep: Bool,
        incomingDiff: RedexContractumDiff?,
        outgoingDiff: RedexContractumDiff?,
        predictionOptions: [PreparedPredictionOption]
    ) {
        self.identityKey = identityKey
        self.index = index
        self.stepNumberLabel = String(format: "%02d", index + 1)
        self.before = raw.before
        self.redex = raw.redex
        self.after = raw.after
        self.fullExpression = raw.fullExpression
        self.rule = raw.rule
        self.explanation = raw.explanation
        self.isFinalStep = isFinalStep
        self.presentation = RuleKindPresentation(kind: raw.ruleKind, isFinalStep: isFinalStep)
        self.incomingDiff = incomingDiff
        self.outgoingDiff = outgoingDiff
        self.predictionOptions = predictionOptions

        let trimmed = raw.heapNote?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.trimmedHeapNote = (trimmed?.isEmpty == false) ? trimmed : nil

        self.beforeHighlighted = HaskellExpressionHighlighter.highlight(raw.before)
        self.afterHighlighted = HaskellExpressionHighlighter.highlight(raw.after)
        self.reductTree = ReductExpressionParser.parse(
            before: raw.before,
            redex: raw.redex,
            after: raw.after,
            ruleKind: raw.ruleKind
        )
    }

    func beforeAttributed() -> AttributedString {
        beforeHighlighted
    }

    func afterAttributed() -> AttributedString {
        afterHighlighted
    }
}

// MARK: - Single-Pass O(n) Haskell Expression Highlighter (No Regex, Dynamic Light/Dark Adaptive)

private enum HaskellExpressionHighlighter {
    private static let keywords: Set<String> = [
        "let", "in", "case", "of", "where", "do", "if", "then", "else",
        "data", "newtype", "type", "class", "instance", "deriving"
    ]

    private static let operatorScalars: Set<Character> = [
        "=", ">", "<", "+", "-", "*", "/", ":", "$", ".", "\\", "|", "&", "!", "?", "~", "^", "@"
    ]

    private static let delimiterScalars: Set<Character> = [
        "(", ")", "[", "]", "{", "}", ","
    ]

    static func highlight(_ source: String) -> AttributedString {
        guard !source.isEmpty else { return AttributedString() }

        let syntax = ReductionSyntaxColors.adaptive
        let defaultColor = syntax.ink
        let keywordColor = syntax.keyword
        let constructorColor = syntax.typeName
        let literalColor = syntax.literal
        let operatorColor = syntax.operator
        let punctuationColor = syntax.comment

        var result = AttributedString()
        let chars = Array(source)
        let count = chars.count
        var i = 0

        while i < count {
            let ch = chars[i]

            if ch.isWhitespace {
                let start = i
                while i < count && chars[i].isWhitespace { i += 1 }
                var segment = AttributedString(String(chars[start..<i]))
                segment.foregroundColor = defaultColor
                result.append(segment)
                continue
            }

            if ch == "\"" {
                let start = i
                i += 1
                while i < count {
                    if chars[i] == "\\" && i + 1 < count {
                        i += 2
                        continue
                    }
                    let c = chars[i]
                    i += 1
                    if c == "\"" { break }
                }
                var segment = AttributedString(String(chars[start..<i]))
                segment.foregroundColor = literalColor
                result.append(segment)
                continue
            }

            if ch.isNumber {
                let start = i
                while i < count && (chars[i].isNumber || chars[i] == ".") { i += 1 }
                var segment = AttributedString(String(chars[start..<i]))
                segment.foregroundColor = literalColor
                result.append(segment)
                continue
            }

            if ch.isLetter || ch == "_" {
                let start = i
                while i < count && (chars[i].isLetter || chars[i].isNumber || chars[i] == "_" || chars[i] == "'") {
                    i += 1
                }
                let word = String(chars[start..<i])
                var segment = AttributedString(word)
                if keywords.contains(word) {
                    segment.foregroundColor = keywordColor
                    segment.inlinePresentationIntent = .stronglyEmphasized
                } else if ch.isUppercase {
                    segment.foregroundColor = constructorColor
                } else {
                    segment.foregroundColor = defaultColor
                }
                result.append(segment)
                continue
            }

            if operatorScalars.contains(ch) {
                let start = i
                while i < count && operatorScalars.contains(chars[i]) { i += 1 }
                var segment = AttributedString(String(chars[start..<i]))
                segment.foregroundColor = operatorColor
                result.append(segment)
                continue
            }

            if delimiterScalars.contains(ch) {
                let start = i
                while i < count && delimiterScalars.contains(chars[i]) { i += 1 }
                var segment = AttributedString(String(chars[start..<i]))
                segment.foregroundColor = punctuationColor
                result.append(segment)
                continue
            }

            var segment = AttributedString(String(ch))
            segment.foregroundColor = defaultColor
            result.append(segment)
            i += 1
        }

        return result
    }
}

// MARK: - Calibrated Reduction Tactile Choreography Constants (120fps Pure-GPU)

private enum ReductionChoreography {
    /// Beat 1: Immediate tactile press-down compression & luminous accent ring pulse.
    static let redexPress: Animation = .spring(response: 0.16, dampingFraction: 0.78)
    /// Beat 3: Fluid expression metamorphosis & synchronized scrubber/rail/ledger glide.
    static let stepMorph: Animation = .spring(response: 0.30, dampingFraction: 0.82)
    /// Soft luminous settle wash dissolve after a newly reduced expression lands.
    static let settleGlowFade: Animation = .easeOut(duration: 0.34)
    /// Coordinate space anchoring the one-shot Lottie β-reduction spark directly over the tapped redex.
    static let stageCoordinateSpace = "reductionHeroStageArea"
}

// MARK: - Tier 1: Hero Equational Stage (Clean Architectural Recessed Tonal Plate + Reduct Fading)

private struct ReductionHeroStage: View, Equatable {
    let variantId: String
    let step: PreparedReductionStep
    let previousStep: PreparedReductionStep?
    let stepDirection: Int
    let redexTapSparkNonce: Int
    let compact: Bool
    let hideContractumSpoiler: Bool
    let isPredictMode: Bool
    let fadingLevel: ReductFadingLevel
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let reduceMotion: Bool
    let onSelectFadingLevel: ((ReductFadingLevel) -> Void)?
    let onTapRedex: (() -> Void)?

    // Beat 2 (Lottie β-reduction spark), Normal Form Seal Lottie & Beat 3 (pure-GPU expression settle) local compositor state
    @State private var redexAnchorCenter: CGPoint? = nil
    @State private var stageBoundsSize: CGSize = CGSize(width: 320, height: 120)
    @State private var expressionContentWidth: CGFloat = 0
    @State private var sparkOrigin: CGPoint = CGPoint(x: 128, y: 64)
    @State private var activeSparkId: Int = 0
    @State private var showSparkOverlay: Bool = false
    @State private var sparkDismissTask: Task<Void, Never>? = nil
    @State private var showNormalFormSealLottie: Bool = false
    @State private var normalFormSealId: Int = 0
    @State private var normalFormSealDismissTask: Task<Void, Never>? = nil
    @State private var visualSettleScale: CGFloat = 1.0
    @State private var visualSettleOffsetY: CGFloat = 0.0
    @State private var stageSettleGlow: Double = 0.0

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.variantId == rhs.variantId
            && lhs.step == rhs.step
            && lhs.previousStep?.index == rhs.previousStep?.index
            && lhs.stepDirection == rhs.stepDirection
            && lhs.redexTapSparkNonce == rhs.redexTapSparkNonce
            && lhs.compact == rhs.compact
            && lhs.hideContractumSpoiler == rhs.hideContractumSpoiler
            && lhs.isPredictMode == rhs.isPredictMode
            && lhs.fadingLevel == rhs.fadingLevel
            && lhs.palette == rhs.palette
            && lhs.fontScale == rhs.fontScale
            && lhs.reduceMotion == rhs.reduceMotion
    }

    /// Calibrated 5-step studio monospace progression (`19 -> 21 -> 22.5 -> 24 -> 25.5`, compact: `15 -> 16.5 -> 18 -> 19 -> 20.5`).
    private var expressionPointSize: CGFloat {
        if compact {
            switch fontScale {
            case .compact: return 15.0
            case .standard: return 16.5
            case .comfortable: return 18.0
            case .large: return 19.0
            case .extraLarge: return 20.5
            }
        } else {
            switch fontScale {
            case .compact: return 19.0
            case .standard: return 21.0
            case .comfortable: return 22.5
            case .large: return 24.0
            case .extraLarge: return 25.5
            }
        }
    }

    private var expressionFont: Font {
        .system(size: expressionPointSize, weight: .regular, design: .monospaced)
    }

    private var redexFont: Font {
        .system(size: expressionPointSize, weight: .semibold, design: .monospaced)
    }

    private var showTopBar: Bool {
        previousStep != nil || (!compact && onSelectFadingLevel != nil)
    }

    var body: some View {
        let style = step.presentation
        let redexAccent = style.redexColor(in: palette)
        let ruleAccent = style.accentColor(in: palette)
        let stageRailColor: Color = {
            if step.isFinalStep { return palette.jade }
            if style.badgeTone == .warn { return palette.vermilion }
            return palette.accent.opacity(palette.isDark ? 0.68 : 0.56)
        }()
        let cornerRadius = StudioRadius.lg
        let canTapRedex = onTapRedex != nil && !isPredictMode && !step.isFinalStep && !step.redex.isEmpty

        VStack(alignment: .leading, spacing: 0) {
            // Top continuity line + whisper-quiet ultra-compact Reduct Fading pill tucked at top-trailing
            if showTopBar {
                let isNarrowTopBar = stageBoundsSize.width > 0 && stageBoundsSize.width < 430
                let leadingTopSlot = Group {
                    if let prev = previousStep {
                        HStack(spacing: 8) {
                            Text("=")
                                .font(EditorialFonts.scaledCode(13, weight: .semibold, scale: fontScale))
                                .foregroundStyle(palette.codeMuted)
                                .accessibilityHidden(true)

                            Text(prev.fullExpression)
                                .font(EditorialFonts.scaledCodeCaption(fontScale))
                                .foregroundStyle(palette.codeMuted)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        .accessibilityLabel("上一步表达式：\(prev.fullExpression)")
                    } else if !compact && canTapRedex && fadingLevel == .code {
                        HStack(spacing: 3.5) {
                            Image(systemName: "hand.tap")
                                .font(.system(size: 9.5, weight: .semibold))
                                .accessibilityHidden(true)
                            Text("轻点归约")
                                .font(EditorialFonts.scaled(10.5, weight: .semibold, scale: fontScale))
                                .lineLimit(1)
                        }
                        .foregroundStyle(redexAccent)
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(redexAccent.opacity(palette.isDark ? 0.16 : 0.09)))
                        .fixedSize()
                    }
                }

                Group {
                    if isNarrowTopBar && !compact, let onSelectFadingLevel {
                        VStack(alignment: .leading, spacing: 8) {
                            ReductFadingMicroPill(
                                selection: fadingLevel,
                                fontScale: fontScale,
                                fillAvailableWidth: true,
                                onSelect: onSelectFadingLevel
                            )
                            .equatable()

                            if previousStep != nil || (canTapRedex && fadingLevel == .code) {
                                leadingTopSlot
                            }
                        }
                    } else {
                        HStack(alignment: .center, spacing: 12) {
                            leadingTopSlot

                            Spacer(minLength: 8)

                            if !compact, let onSelectFadingLevel {
                                ReductFadingMicroPill(
                                    selection: fadingLevel,
                                    fontScale: fontScale,
                                    fillAvailableWidth: false,
                                    onSelect: onSelectFadingLevel
                                )
                                .equatable()
                            }
                        }
                    }
                }
                .padding(.horizontal, compact ? 14 : 18)
                .padding(.top, compact ? 12 : 14)
                .padding(.bottom, previousStep == nil && fadingLevel != .code ? 4 : 2)
            }

            // Hero active expression (Reduct Visual Blocks ⇄ Hybrid Hairline Frames ⇄ Authentic Haskell Code)
            // Zero group `.transition(.opacity)` on the nested Reduct AST tree so A10X never falls back
            // to software `CGContextBeginTransparencyLayer` / `ripc_EndLayer` compositing during switches.
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    Group {
                        if !compact && fadingLevel != .code {
                            ReductVisualExpressionView(
                                rootNode: step.reductTree,
                                fadingLevel: fadingLevel,
                                isFinalStep: step.isFinalStep,
                                canTapRedex: canTapRedex,
                                redexText: step.redex,
                                palette: palette,
                                fontScale: fontScale,
                                reduceMotion: reduceMotion,
                                onTapRedex: onTapRedex,
                                onReportRedexCenter: { pt in
                                    updateRedexAnchorCenter(pt)
                                }
                            )
                            .equatable()
                            .transaction { $0.animation = nil }
                            .scaleEffect(reduceMotion ? 1.0 : visualSettleScale, anchor: .leading)
                            .offset(y: reduceMotion ? 0 : visualSettleOffsetY)
                        } else {
                            pureCodeExpressionRow(
                                redexAccent: redexAccent,
                                canTapRedex: canTapRedex
                            )
                            .modifier(
                                RedexMetamorphosisModifier(
                                    key: "\(variantId)-step-\(step.index)",
                                    direction: stepDirection,
                                    reduceMotion: reduceMotion
                                )
                            )
                        }
                    }
                    .padding(.horizontal, compact ? 16 : 20)
                    .padding(.top, showTopBar ? (compact ? 14 : 18) : (compact ? 22 : 28))
                    .padding(.bottom, compact ? 22 : 26)
                    .onGeometryChange(for: CGFloat.self) { proxy in
                        proxy.size.width.isFinite ? floor(proxy.size.width) : 0
                    } action: { newW in
                        if abs(expressionContentWidth - newW) >= 2 {
                            expressionContentWidth = newW
                        }
                    }
                }
                .coordinateSpace(name: ReductionChoreography.stageCoordinateSpace)
                .frame(maxWidth: .infinity, minHeight: compact ? 76 : 112, alignment: .leading)
                .onGeometryChange(for: CGSize.self) { proxy in
                    proxy.size
                } action: { newSize in
                    guard newSize.width > 0, newSize.height > 0 else { return }
                    stageBoundsSize = newSize
                }
                .overlay(alignment: .trailing) {
                    StudioHorizontalOverflowHintView(
                        fadeColor: palette.codeWell,
                        tintColor: palette.accent,
                        isVisible: expressionContentWidth > stageBoundsSize.width + 6,
                        showPill: false,
                        fadeWidth: 28
                    )
                    .allowsHitTesting(false)
                }
                .overlay {
                    // Beat 2: Custom One-Shot Vector Lottie β-Reduction Spark (`redex_tap_spark.json`)
                    // Mounted strictly for ~390ms on redex tap -> 0% idle CPU, 0 layout shift, Reduce-Motion aware.
                    if showSparkOverlay && !reduceMotion {
                        LottieAnimationView(
                            name: "redex_tap_spark",
                            loopMode: .playOnce,
                            speed: 1.0,
                            isPlaying: true,
                            isDarkTheme: palette.isDark,
                            targetFPS: 60.0
                        )
                        .id(activeSparkId)
                        .frame(width: compact ? 74 : 96, height: compact ? 74 : 96)
                        .position(sparkOrigin)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                    }
                }
                .onChange(of: step.index) { _, _ in
                    triggerExpressionMetamorphosisSettle()
                    if step.isFinalStep {
                        triggerNormalFormSealFlourish()
                    } else {
                        cancelNormalFormSealFlourish()
                    }
                    guard !step.redex.isEmpty else { return }
                    if reduceMotion {
                        var tx = Transaction()
                        tx.disablesAnimations = true
                        withTransaction(tx) {
                            proxy.scrollTo("activeRedexAnchor", anchor: .center)
                        }
                    } else {
                        withAnimation(ReductionChoreography.stepMorph) {
                            proxy.scrollTo("activeRedexAnchor", anchor: .center)
                        }
                    }
                }
                .onChange(of: redexTapSparkNonce) { _, newNonce in
                    guard newNonce > 0 else { return }
                    triggerRedexTapSpark()
                }
                .onChange(of: variantId) { _, _ in
                    sparkDismissTask?.cancel()
                    sparkDismissTask = nil
                    showSparkOverlay = false
                    redexAnchorCenter = nil
                    cancelNormalFormSealFlourish()
                }
                .onDisappear {
                    sparkDismissTask?.cancel()
                    sparkDismissTask = nil
                    showSparkOverlay = false
                    cancelNormalFormSealFlourish()
                }
            }

            HairlineDivider()

            // Unmistakable single-line transformation bar (`redex  ⟹  contractum` or `redex  ⟹  ?` in Predict mode)
            HStack(alignment: .center, spacing: 14) {
                Group {
                    if hideContractumSpoiler {
                        let redexPreview = step.outgoingDiff?.fromRedex ?? step.redex
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(alignment: .center, spacing: 9) {
                                Text(redexPreview)
                                    .font(EditorialFonts.scaledCode(13.5, weight: .medium, scale: fontScale))
                                    .foregroundStyle(redexAccent)
                                    .fixedSize(horizontal: true, vertical: false)

                                Text("⟹")
                                    .font(EditorialFonts.scaledCode(13.5, weight: .semibold, scale: fontScale))
                                    .foregroundStyle(palette.codeMuted)
                                    .accessibilityHidden(true)

                                HStack(spacing: 4) {
                                    Text("?")
                                        .font(EditorialFonts.scaledCode(13, weight: .bold, scale: fontScale))
                                    Text("待预测")
                                        .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
                                }
                                .foregroundStyle(palette.accent)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 2.5)
                                .background(palette.accentTint, in: Capsule())
                                .overlay(
                                    Capsule()
                                        .strokeBorder(palette.accent.opacity(0.28), lineWidth: 0.6)
                                )
                                .fixedSize(horizontal: true, vertical: false)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("预测挑战：\(redexPreview) 将归约为什么？")
                    } else if let outgoing = step.outgoingDiff {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(alignment: .firstTextBaseline, spacing: 9) {
                                Text(outgoing.fromRedex)
                                    .font(EditorialFonts.scaledCode(13.5, weight: .medium, scale: fontScale))
                                    .foregroundStyle(redexAccent)
                                    .fixedSize(horizontal: true, vertical: false)

                                Text("⟹")
                                    .font(EditorialFonts.scaledCode(13.5, weight: .semibold, scale: fontScale))
                                    .foregroundStyle(palette.codeMuted)
                                    .accessibilityHidden(true)

                                Text(outgoing.toContractum)
                                    .font(EditorialFonts.scaledCode(13.5, weight: .semibold, scale: fontScale))
                                    .foregroundStyle(palette.jade)
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("归约变换：\(outgoing.fromRedex) 归约为 \(outgoing.toContractum)")
                    } else {
                        HStack(spacing: 6) {
                            if showNormalFormSealLottie && !reduceMotion {
                                StudioNormalFormSealLottie(size: 26, isPlaying: true)
                                    .id(normalFormSealId)
                            } else {
                                Image(systemName: "checkmark.seal.fill")
                                    .font(.caption)
                                    .foregroundStyle(palette.jade)
                                    .accessibilityHidden(true)
                            }
                            Text("已达范式")
                                .font(EditorialFonts.scaled(13.5, weight: .medium, scale: fontScale))
                                .foregroundStyle(palette.jade)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .studioArchitecturalSettle(
                    "\(variantId)-diff-\(step.index)-\(hideContractumSpoiler)",
                    offsetY: 3.5,
                    animation: ReductionChoreography.stepMorph
                )

                // Disciplined 2+1 semantic rule kind indicator (omitted when final or predicting to prevent duplicate badges)
                if !hideContractumSpoiler && !step.isFinalStep {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(ruleAccent)
                            .frame(width: 6, height: 6)
                            .accessibilityHidden(true)
                        Text(style.semanticBadgeTitle)
                            .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale))
                            .foregroundStyle(ruleAccent)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3.5)
                    .background(
                        Capsule()
                            .fill(style.tintColor(in: palette))
                    )
                    .overlay(
                        Capsule()
                            .strokeBorder(palette.hairline, lineWidth: 0.5)
                    )
                    .animation(
                        EditorialMotion.resolve(ReductionChoreography.stepMorph, reduceMotion: reduceMotion),
                        value: step.index
                    )
                    .fixedSize(horizontal: true, vertical: false)
                }
            }
            .padding(.horizontal, compact ? 16 : 22)
            .padding(.vertical, compact ? 11 : 13)
            .background(palette.codeHeader.opacity(palette.isDark ? 0.34 : 0.42))
        }
        .padding(.leading, 2.5)
        .background(palette.codeWell)
        .overlay(alignment: .leading) {
            // Refined 2.5pt semantic vertical left rail + subtle Beat 3 luminous settle wash
            ZStack(alignment: .leading) {
                LinearGradient(
                    colors: [
                        stageRailColor.opacity(stageSettleGlow * (palette.isDark ? 0.14 : 0.09)),
                        Color.clear
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(width: 110)
                .allowsHitTesting(false)

                Rectangle()
                    .fill(stageRailColor)
                    .frame(width: 2.5)
                    .animation(
                        EditorialMotion.resolve(ReductionChoreography.stepMorph, reduceMotion: reduceMotion),
                        value: step.index
                    )
            }
            .accessibilityHidden(true)
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(
                    palette.isHighContrast ? palette.structuralRule : palette.hairline,
                    lineWidth: palette.isHighContrast ? 1.25 : 0.5
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(
                    stageRailColor.opacity(stageSettleGlow * (palette.isDark ? 0.52 : 0.36)),
                    lineWidth: 1.25
                )
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        )
        .studioTopHighlight(cornerRadius: cornerRadius, palette: palette)
        .draggable(step.fullExpression)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .contain)
    }

    private func updateRedexAnchorCenter(_ point: CGPoint) {
        guard point.x.isFinite, point.y.isFinite, point.x > 0, point.y > 0 else { return }
        let rounded = CGPoint(x: point.x.rounded(), y: point.y.rounded())
        if let prev = redexAnchorCenter, abs(prev.x - rounded.x) < 1.5, abs(prev.y - rounded.y) < 1.5 {
            return
        }
        redexAnchorCenter = rounded
    }

    private func triggerRedexTapSpark() {
        guard !reduceMotion else { return }
        let safeW = max(stageBoundsSize.width, 120)
        let safeH = max(stageBoundsSize.height, 76)
        let rawOrigin = redexAnchorCenter ?? CGPoint(x: min(safeW * 0.36, 150), y: safeH * 0.5)
        let clampedX = min(max(rawOrigin.x, 42), max(safeW - 42, 42))
        let clampedY = min(max(rawOrigin.y, 34), max(safeH - 34, 34))

        sparkOrigin = CGPoint(x: clampedX, y: clampedY)
        activeSparkId &+= 1
        showSparkOverlay = true

        sparkDismissTask?.cancel()
        sparkDismissTask = Task { @MainActor in
            // Slightly past the 22-frame (367ms) one-shot animation so final transparent frame settles cleanly
            try? await Task.sleep(nanoseconds: 390_000_000)
            guard !Task.isCancelled else { return }
            showSparkOverlay = false
            sparkDismissTask = nil
        }
    }

    private func triggerNormalFormSealFlourish() {
        guard !reduceMotion else { return }
        normalFormSealId &+= 1
        showNormalFormSealLottie = true
        normalFormSealDismissTask?.cancel()
        normalFormSealDismissTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 580_000_000)
            guard !Task.isCancelled else { return }
            showNormalFormSealLottie = false
            normalFormSealDismissTask = nil
        }
    }

    private func cancelNormalFormSealFlourish() {
        normalFormSealDismissTask?.cancel()
        normalFormSealDismissTask = nil
        showNormalFormSealLottie = false
    }

    private func triggerExpressionMetamorphosisSettle() {
        guard !reduceMotion else {
            visualSettleScale = 1.0
            visualSettleOffsetY = 0.0
            stageSettleGlow = 0.0
            return
        }
        var snapTx = Transaction()
        snapTx.disablesAnimations = true
        withTransaction(snapTx) {
            if !compact && fadingLevel != .code {
                visualSettleScale = 0.97
                visualSettleOffsetY = stepDirection >= 0 ? 5.0 : -5.0
            }
            stageSettleGlow = 1.0
        }
        if !compact && fadingLevel != .code {
            withAnimation(ReductionChoreography.stepMorph) {
                visualSettleScale = 1.0
                visualSettleOffsetY = 0.0
            }
        }
        withAnimation(ReductionChoreography.settleGlowFade) {
            stageSettleGlow = 0.0
        }
    }

    @ViewBuilder
    private func pureCodeExpressionRow(redexAccent: Color, canTapRedex: Bool) -> some View {
        HStack(alignment: .center, spacing: 0) {
            if !step.before.isEmpty {
                Text(step.beforeAttributed())
                    .font(expressionFont)
                    .fixedSize(horizontal: true, vertical: false)
            }

            if !step.redex.isEmpty {
                let redexPill = Text(step.redex)
                    .font(redexFont)
                    .foregroundStyle(palette.isDark ? Color.white : palette.ink)
                    .padding(.horizontal, compact ? 7 : 9)
                    .padding(.vertical, compact ? 3.5 : 5)
                    .background(
                        RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                            .fill(redexAccent.opacity(palette.isDark ? 0.19 : 0.11))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                            .strokeBorder(
                                redexAccent.opacity(canTapRedex ? (palette.isDark ? 0.38 : 0.26) : 0.0),
                                lineWidth: 0.75
                            )
                    )
                    .overlay(alignment: .bottom) {
                        RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                            .fill(redexAccent)
                            .frame(height: 2.25)
                            .padding(.horizontal, 4)
                    }
                    .fixedSize(horizontal: true, vertical: false)

                if canTapRedex, let onTapRedex {
                    Button(action: onTapRedex) {
                        redexPill
                    }
                    .buttonStyle(
                        RedexTactileButtonStyle(
                            accentColor: redexAccent,
                            cornerRadius: StudioRadius.xs,
                            pressedScale: 0.96
                        )
                    )
                    .hoverEffect(.highlight)
                    .onGeometryChange(for: CGPoint.self) { proxy in
                        let frame = proxy.frame(in: .named(ReductionChoreography.stageCoordinateSpace))
                        return CGPoint(x: frame.midX, y: frame.midY)
                    } action: { center in
                        updateRedexAnchorCenter(center)
                    }
                    .padding(.horizontal, (step.before.isEmpty && step.after.isEmpty) ? 0 : 2)
                    .id("activeRedexAnchor")
                    .accessibilityLabel("轻点直接归约：\(step.redex)")
                } else {
                    redexPill
                        .padding(.horizontal, (step.before.isEmpty && step.after.isEmpty) ? 0 : 2)
                        .id("activeRedexAnchor")
                }
            }

            if !step.after.isEmpty {
                Text(step.afterAttributed())
                    .font(expressionFont)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .textSelection(.enabled)
        .fixedSize()
    }
}

/// Beat 3 pure-GPU expression metamorphosis transition for `纯代码` mode:
/// Gentle outgoing micro-lift/dissolve paired with a crisp spring-in (`scale 0.97 -> 1.0`, `opacity`, subtle vertical glide).
private struct RedexMetamorphosisTransition: Transition {
    let direction: Int
    let reduceMotion: Bool

    func body(content: Content, phase: TransitionPhase) -> some View {
        let sign: CGFloat = direction < 0 ? -1.0 : 1.0
        let yOffset: CGFloat = {
            guard !reduceMotion else { return 0 }
            switch phase {
            case .willAppear:
                return sign * 5.5
            case .identity:
                return 0
            case .didDisappear:
                return -sign * 4.0
            }
        }()
        let scale: CGFloat = {
            guard !reduceMotion else { return 1.0 }
            switch phase {
            case .willAppear:
                return 0.97
            case .identity:
                return 1.0
            case .didDisappear:
                return 0.985
            }
        }()

        content
            .scaleEffect(scale, anchor: .leading)
            .offset(y: yOffset)
            .opacity(phase.isIdentity ? 1.0 : 0.0)
    }
}

private struct RedexMetamorphosisModifier<Key: Hashable>: ViewModifier {
    let key: Key
    let direction: Int
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        ZStack(alignment: .topLeading) {
            content
                .id(key)
                .transition(
                    RedexMetamorphosisTransition(
                        direction: direction,
                        reduceMotion: reduceMotion
                    )
                )
        }
        .animation(
            EditorialMotion.resolve(ReductionChoreography.stepMorph, reduceMotion: reduceMotion),
            value: key
        )
    }
}

/// Beat 1 tactile button style for tappable redex pills & capsules (`纯代码` / `图形块` / `混合`):
/// Immediate `0.96` spring press compression + expanding soft luminous accent ring pulse (0% idle CPU, zero layout shift).
private struct RedexTactileButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let accentColor: Color
    let cornerRadius: CGFloat
    var pressedScale: CGFloat = 0.96

    func makeBody(configuration: Configuration) -> some View {
        let isPressed = configuration.isPressed
        configuration.label
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(accentColor.opacity(isPressed ? 0.12 : 0.0))
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius + 2.5, style: .continuous)
                    .strokeBorder(
                        accentColor.opacity(isPressed ? 0.68 : 0.0),
                        lineWidth: isPressed ? 2.0 : 0.75
                    )
                    .padding(-3.5)
                    .scaleEffect(reduceMotion ? 1.0 : (isPressed ? 1.045 : 0.96))
                    .opacity(isPressed ? 1.0 : 0.0)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .scaleEffect(reduceMotion ? 1.0 : (isPressed ? pressedScale : 1.0))
            .opacity(isPressed ? 0.94 : 1.0)
            .animation(
                EditorialMotion.resolve(ReductionChoreography.redexPress, reduceMotion: reduceMotion),
                value: isPressed
            )
    }
}

/// Pure-GPU 120fps liquid Reduct fading selector (`图形块 | 混合 | 纯代码`)
/// tucked cleanly into the top-trailing corner of the Hero Stage, sharing the exact same
/// rubber-band liquid pill physics as every sub-tab across the Reduction workspace.
private struct ReductFadingMicroPill: View, Equatable {
    let selection: ReductFadingLevel
    let fontScale: ReaderFontScale
    var fillAvailableWidth: Bool = false
    let onSelect: (ReductFadingLevel) -> Void

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.selection == rhs.selection
            && lhs.fontScale == rhs.fontScale
            && lhs.fillAvailableWidth == rhs.fillAvailableWidth
    }

    private var controlWidth: CGFloat {
        switch fontScale {
        case .compact: return 188
        case .standard: return 202
        case .comfortable: return 214
        case .large: return 226
        case .extraLarge: return 238
        }
    }

    var body: some View {
        StudioLiquidSegmentedControl(
            options: ReductFadingLevel.allCases,
            selection: selection,
            title: \.title,
            accessibilityId: { level in
                switch level {
                case .visual: return "reduction_fading_visual"
                case .hybrid: return "reduction_fading_hybrid"
                case .code: return "reduction_fading_code"
                }
            },
            onSelect: onSelect
        )
        .frame(width: fillAvailableWidth ? nil : controlWidth)
        .frame(maxWidth: fillAvailableWidth ? .infinity : nil)
        .accessibilityLabel("切换表达式视图")
    }
}

// MARK: - Reduct Progressive Abstraction Fading & Alligator-Eggs Visual Reduction Engine

/// Geometric identity markers assigned deterministically to bound variables inside `let` / `λ` scopes
/// (Bret Victor's Alligator Eggs binding correspondence, using crisp non-circular polygons — zero bullseyes).
private enum ReductVarGlyph: Int, Equatable, Hashable, Sendable {
    case diamond
    case square
    case triangle
    case hexagon

    static func forSlot(_ index: Int) -> ReductVarGlyph {
        let all: [ReductVarGlyph] = [.diamond, .square, .triangle, .hexagon]
        return all[abs(index) % all.count]
    }
}

private struct ReductBoundParam: Equatable, Identifiable, Sendable {
    let id: String
    let name: String
    let glyph: ReductVarGlyph
}

private enum ReductTokenKind: Equatable, Sendable {
    case keyword
    case constructor
    case ident
    case literal
    case operatorToken
    case comment
}

private indirect enum ReductVisualNode: Equatable, Identifiable, Sendable {
    case letScope(
        id: String,
        binderDisplay: String,
        boundParams: [ReductBoundParam],
        rhs: ReductVisualNode,
        body: ReductVisualNode,
        bindingHeaderIsRedex: Bool,
        isThunkSuspended: Bool
    )
    case lambdaScope(
        id: String,
        params: [ReductBoundParam],
        body: ReductVisualNode
    )
    case thunkCapsule(
        id: String,
        inner: ReductVisualNode
    )
    case doBlock(
        id: String,
        statements: [ReductVisualNode]
    )
    case listLiteral(
        id: String,
        elements: [ReductVisualNode],
        isRange: Bool,
        isComprehension: Bool
    )
    case consChain(
        id: String,
        items: [ReductVisualNode]
    )
    case group(
        id: String,
        children: [ReductVisualNode],
        isTuple: Bool,
        isOperatorSection: Bool
    )
    case redex(
        id: String,
        inner: ReductVisualNode,
        isWholeExpression: Bool
    )
    case sequence(
        id: String,
        items: [ReductVisualNode]
    )
    case token(
        id: String,
        text: String,
        kind: ReductTokenKind,
        boundGlyph: ReductVarGlyph?
    )

    var id: String {
        switch self {
        case let .letScope(id, _, _, _, _, _, _): return id
        case let .lambdaScope(id, _, _): return id
        case let .thunkCapsule(id, _): return id
        case let .doBlock(id, _): return id
        case let .listLiteral(id, _, _, _): return id
        case let .consChain(id, _): return id
        case let .group(id, _, _, _): return id
        case let .redex(id, _, _): return id
        case let .sequence(id, _): return id
        case let .token(id, _, _, _): return id
        }
    }

    /// Flat monospaced text fallback used only if an expression ever exceeds the safe visual nesting depth.
    var plainTextFallback: String {
        switch self {
        case let .letScope(_, binderDisplay, _, rhs, body, _, _):
            return "let \(binderDisplay) = \(rhs.plainTextFallback) in \(body.plainTextFallback)"
        case let .lambdaScope(_, params, body):
            let p = params.map(\.name).joined(separator: " ")
            return "\\\(p) -> \(body.plainTextFallback)"
        case let .thunkCapsule(_, inner):
            return "THUNK(\(inner.plainTextFallback))"
        case let .doBlock(_, statements):
            return "do { " + statements.map(\.plainTextFallback).joined(separator: "; ") + " }"
        case let .listLiteral(_, elements, isRange, isComprehension):
            let sep = (isRange || isComprehension) ? " " : ", "
            return "[" + elements.map(\.plainTextFallback).joined(separator: sep) + "]"
        case let .consChain(_, items):
            return items.map(\.plainTextFallback).joined(separator: " : ")
        case let .group(_, children, isTuple, isOperatorSection):
            if isOperatorSection, let first = children.first {
                return first.plainTextFallback
            }
            let sep = isTuple ? ", " : " "
            return "(" + children.map(\.plainTextFallback).joined(separator: sep) + ")"
        case let .redex(_, inner, _):
            return inner.plainTextFallback
        case let .sequence(_, items):
            return items.map(\.plainTextFallback).joined(separator: " ")
        case let .token(_, text, _, _):
            return text
        }
    }
}

/// Deterministic, single-pass, zero-regex Haskell expression-to-Reduct-AST parser.
/// Precomputed once per scenario load inside `PreparedReductionStep.init` (never runs in SwiftUI `body`).
private enum ReductExpressionParser {
    private enum LexKind: Equatable {
        case keyword
        case constructor
        case ident
        case literal
        case lambdaSlash
        case arrow
        case bindArrow
        case consOp
        case equalsOp
        case rangeDots
        case operatorToken
        case delimiter
        case comment
    }

    private struct LexToken {
        let text: String
        let kind: LexKind
        let range: Range<Int>
    }

    private struct ParserState {
        var nextNodeId: Int = 0
        var nextGlyphSlot: Int = 0
        let ruleKindLower: String

        mutating func makeId(_ prefix: String) -> String {
            nextNodeId += 1
            return "\(prefix)-\(nextNodeId)"
        }

        mutating func nextGlyph() -> ReductVarGlyph {
            let g = ReductVarGlyph.forSlot(nextGlyphSlot)
            nextGlyphSlot += 1
            return g
        }
    }

    private static let keywords: Set<String> = [
        "let", "in", "case", "of", "where", "do", "if", "then", "else"
    ]

    private static let operatorChars: Set<Character> = [
        "=", ">", "<", "+", "-", "*", "/", ":", "$", ".", "|", "&", "!", "?", "~", "^", "@"
    ]

    private static let delimiterChars: Set<Character> = [
        "(", ")", "[", "]", "{", "}", ",", ";"
    ]

    static func parse(
        before: String,
        redex: String,
        after: String,
        ruleKind: String
    ) -> ReductVisualNode {
        let full = before + redex + after
        let chars = Array(full)
        var state = ParserState(ruleKindLower: ruleKind.lowercased())

        let redexRange = trimmedRedexRange(
            chars: chars,
            rawStart: before.count,
            rawEnd: before.count + redex.count
        )

        let tokens = tokenize(chars)
        guard !tokens.isEmpty else {
            return .token(id: state.makeId("empty"), text: full, kind: .ident, boundGlyph: nil)
        }

        let (root, caughtRedex) = parseSlice(
            tokens[...],
            boundEnv: [:],
            redexRange: redexRange,
            isTopLevel: true,
            state: &state
        )

        // Guaranteed safety net: if the redex span split across an asymmetric boundary and wasn't
        // caught as a single AST subtree, render a clean 3-part sequence so the active redex is
        // 100% guaranteed to be highlighted and directly tappable.
        if let _ = redexRange, !caughtRedex {
            let beforeTrimmed = before.trimmingCharacters(in: .whitespacesAndNewlines)
            let redexTrimmed = redex.trimmingCharacters(in: .whitespacesAndNewlines)
            let afterTrimmed = after.trimmingCharacters(in: .whitespacesAndNewlines)

            var env: [String: ReductVarGlyph] = [:]
            var parts: [ReductVisualNode] = []

            if !beforeTrimmed.isEmpty {
                let bTokens = tokenize(Array(beforeTrimmed))
                collectHintedBinders(from: bTokens, into: &env, state: &state)
                let (bNode, _) = parseSlice(bTokens[...], boundEnv: env, redexRange: nil, isTopLevel: false, state: &state)
                parts.append(bNode)
            }

            if !redexTrimmed.isEmpty {
                let rTokens = tokenize(Array(redexTrimmed))
                let (rNode, _) = parseSlice(rTokens[...], boundEnv: env, redexRange: nil, isTopLevel: false, state: &state)
                parts.append(
                    .redex(
                        id: state.makeId("redex"),
                        inner: rNode,
                        isWholeExpression: beforeTrimmed.isEmpty && afterTrimmed.isEmpty
                    )
                )
            }

            if !afterTrimmed.isEmpty {
                let aTokens = tokenize(Array(afterTrimmed))
                let (aNode, _) = parseSlice(aTokens[...], boundEnv: env, redexRange: nil, isTopLevel: false, state: &state)
                parts.append(aNode)
            }

            if parts.count == 1, let only = parts.first {
                return only
            }
            return .sequence(id: state.makeId("seq"), items: parts)
        }

        return root
    }

    private static func trimmedRedexRange(chars: [Character], rawStart: Int, rawEnd: Int) -> Range<Int>? {
        var lo = max(0, min(rawStart, chars.count))
        var hi = max(lo, min(rawEnd, chars.count))
        while lo < hi && chars[lo].isWhitespace { lo += 1 }
        while hi > lo && chars[hi - 1].isWhitespace { hi -= 1 }
        return lo < hi ? (lo..<hi) : nil
    }

    private static func collectHintedBinders(
        from tokens: [LexToken],
        into env: inout [String: ReductVarGlyph],
        state: inout ParserState
    ) {
        var idx = 0
        while idx < tokens.count {
            let tok = tokens[idx]
            if tok.kind == .keyword && tok.text == "let" {
                var j = idx + 1
                while j < tokens.count && tokens[j].kind != .equalsOp {
                    if tokens[j].kind == .ident && tokens[j].text != "_" {
                        if env[tokens[j].text] == nil {
                            env[tokens[j].text] = state.nextGlyph()
                        }
                    }
                    j += 1
                }
            } else if tok.kind == .lambdaSlash {
                var j = idx + 1
                while j < tokens.count && tokens[j].kind != .arrow {
                    if tokens[j].kind == .ident && tokens[j].text != "_" {
                        if env[tokens[j].text] == nil {
                            env[tokens[j].text] = state.nextGlyph()
                        }
                    }
                    j += 1
                }
            }
            idx += 1
        }
    }

    private static func tokenize(_ chars: [Character]) -> [LexToken] {
        var tokens: [LexToken] = []
        let n = chars.count
        var i = 0

        while i < n {
            let ch = chars[i]
            if ch.isWhitespace {
                i += 1
                continue
            }

            // Line comment `-- ...`
            if ch == "-" && i + 1 < n && chars[i + 1] == "-" {
                let start = i
                i = n
                tokens.append(LexToken(text: String(chars[start..<i]), kind: .comment, range: start..<i))
                continue
            }

            // String literal `"..."`
            if ch == "\"" {
                let start = i
                i += 1
                while i < n {
                    if chars[i] == "\\" && i + 1 < n {
                        i += 2
                        continue
                    }
                    let c = chars[i]
                    i += 1
                    if c == "\"" { break }
                }
                tokens.append(LexToken(text: String(chars[start..<i]), kind: .literal, range: start..<i))
                continue
            }

            // Backtick infix operator `` `seq` ``
            if ch == "`" {
                let start = i
                i += 1
                while i < n && chars[i] != "`" { i += 1 }
                if i < n && chars[i] == "`" { i += 1 }
                tokens.append(LexToken(text: String(chars[start..<i]), kind: .operatorToken, range: start..<i))
                continue
            }

            // Lambda backslash `\`
            if ch == "\\" {
                tokens.append(LexToken(text: "\\", kind: .lambdaSlash, range: i..<(i + 1)))
                i += 1
                continue
            }

            // Number literal (carefully avoids consuming `..` in `[1..]`)
            if ch.isNumber {
                let start = i
                while i < n {
                    if chars[i].isNumber {
                        i += 1
                    } else if chars[i] == "." && i + 1 < n && chars[i + 1].isNumber {
                        i += 1
                    } else {
                        break
                    }
                }
                tokens.append(LexToken(text: String(chars[start..<i]), kind: .literal, range: start..<i))
                continue
            }

            // Identifiers, constructors, keywords (supports subscripts like z₀, z₁)
            if ch.isLetter || ch == "_" {
                let start = i
                while i < n && isIdentContinuation(chars[i]) {
                    i += 1
                }
                let word = String(chars[start..<i])
                let kind: LexKind
                if keywords.contains(word) {
                    kind = .keyword
                } else if ch.isUppercase {
                    kind = .constructor
                } else {
                    kind = .ident
                }
                tokens.append(LexToken(text: word, kind: kind, range: start..<i))
                continue
            }

            // Delimiters
            if delimiterChars.contains(ch) {
                tokens.append(LexToken(text: String(ch), kind: .delimiter, range: i..<(i + 1)))
                i += 1
                continue
            }

            // Operators
            if operatorChars.contains(ch) {
                let start = i
                while i < n && operatorChars.contains(chars[i]) {
                    i += 1
                }
                let op = String(chars[start..<i])
                let kind: LexKind
                switch op {
                case "->": kind = .arrow
                case "<-": kind = .bindArrow
                case ":": kind = .consOp
                case "=": kind = .equalsOp
                case "..": kind = .rangeDots
                default: kind = .operatorToken
                }
                tokens.append(LexToken(text: op, kind: kind, range: start..<i))
                continue
            }

            // Fallback single char
            tokens.append(LexToken(text: String(ch), kind: .ident, range: i..<(i + 1)))
            i += 1
        }

        return tokens
    }

    private static func isIdentContinuation(_ ch: Character) -> Bool {
        if ch.isLetter || ch.isNumber || ch == "_" || ch == "'" {
            return true
        }
        guard let scalar = ch.unicodeScalars.first, ch.unicodeScalars.count == 1 else { return false }
        // Subscript digits ₀..₉ (U+2080..U+2089)
        return (0x2080...0x2089).contains(scalar.value)
    }

    private static func sliceRange(_ slice: ArraySlice<LexToken>) -> Range<Int>? {
        guard let first = slice.first, let last = slice.last else { return nil }
        return first.range.lowerBound..<last.range.upperBound
    }

    private static func matchesRedex(_ nodeRange: Range<Int>?, _ redexRange: Range<Int>?) -> Bool {
        guard let nodeRange, let redexRange else { return false }
        return nodeRange.lowerBound == redexRange.lowerBound && nodeRange.upperBound == redexRange.upperBound
    }

    private static let maxParseDepth: Int = 32

    private static func parseSlice(
        _ slice: ArraySlice<LexToken>,
        boundEnv: [String: ReductVarGlyph],
        redexRange: Range<Int>?,
        isTopLevel: Bool,
        state: inout ParserState,
        depth: Int = 0
    ) -> (ReductVisualNode, Bool) {
        guard !slice.isEmpty else {
            return (.token(id: state.makeId("tok"), text: "", kind: .ident, boundGlyph: nil), false)
        }
        if depth >= maxParseDepth {
            let flat = slice.map(\.text).joined(separator: " ")
            let overall = sliceRange(slice)
            var node: ReductVisualNode = .token(id: state.makeId("flat"), text: flat, kind: .ident, boundGlyph: nil)
            let caught = matchesRedex(overall, redexRange)
            if caught {
                node = .redex(id: state.makeId("redex"), inner: node, isWholeExpression: isTopLevel)
            }
            return (node, caught)
        }

        let overallRange = sliceRange(slice)

        // 1. Check `let <binder> = <rhs> in <body>` at slice start
        if let first = slice.first, first.kind == .keyword && first.text == "let" {
            if let letResult = tryParseLetScope(
                slice,
                boundEnv: boundEnv,
                redexRange: redexRange,
                isTopLevel: isTopLevel,
                state: &state,
                depth: depth
            ) {
                return letResult
            }
        }

        // 2. Check `\ <params> -> <body>` at slice start
        if let first = slice.first, first.kind == .lambdaSlash {
            if let lamResult = tryParseLambdaScope(
                slice,
                boundEnv: boundEnv,
                redexRange: redexRange,
                isTopLevel: isTopLevel,
                state: &state,
                depth: depth
            ) {
                return lamResult
            }
        }

        // 3. Check `do { stmt1; stmt2; ... }` spanning the slice
        if let first = slice.first, first.kind == .keyword && first.text == "do" {
            if let doResult = tryParseDoBlock(
                slice,
                boundEnv: boundEnv,
                redexRange: redexRange,
                isTopLevel: isTopLevel,
                state: &state,
                depth: depth
            ) {
                return doResult
            }
        }

        // 4. Check top-level Cons chain (`a : b : c : []`) when there are >= 2 non-empty segments
        let consParts = splitTopLevel(slice, where: { $0.kind == .consOp })
        if consParts.count >= 2 && consParts.allSatisfy({ !$0.isEmpty }) {
            var itemNodes: [ReductVisualNode] = []
            var itemRanges: [Range<Int>] = []
            var caught = false
            for part in consParts {
                let (node, didCatch) = parseSlice(
                    part,
                    boundEnv: boundEnv,
                    redexRange: redexRange,
                    isTopLevel: false,
                    state: &state,
                    depth: depth + 1
                )
                itemNodes.append(node)
                if let r = sliceRange(part) { itemRanges.append(r) }
                if didCatch { caught = true }
            }
            let chainNode = ReductVisualNode.consChain(id: state.makeId("cons"), items: itemNodes)
            if !caught && matchesRedex(overallRange, redexRange) {
                return (.redex(id: state.makeId("redex"), inner: chainNode, isWholeExpression: isTopLevel), true)
            }
            return (chainNode, caught)
        }

        // 5. Parse flat sequence of atoms / balanced groups / embedded lambdas / THUNK(...) / do { ... }
        var items: [ReductVisualNode] = []
        var itemRanges: [Range<Int>] = []
        var caughtAny = false

        var idx = slice.startIndex
        while idx < slice.endIndex {
            let tok = slice[idx]

            // Embedded `\` lambda continuing to end of current slice
            if tok.kind == .lambdaSlash && idx > slice.startIndex {
                let tailSlice = slice[idx..<slice.endIndex]
                if let (lamNode, didCatch) = tryParseLambdaScope(
                    tailSlice,
                    boundEnv: boundEnv,
                    redexRange: redexRange,
                    isTopLevel: false,
                    state: &state,
                    depth: depth + 1
                ) {
                    items.append(lamNode)
                    if let r = sliceRange(tailSlice) { itemRanges.append(r) }
                    if didCatch { caughtAny = true }
                    break
                }
            }

            // Embedded `do { ... }`
            if tok.kind == .keyword && tok.text == "do" {
                let nextIdx = slice.index(after: idx)
                if nextIdx < slice.endIndex && slice[nextIdx].text == "{",
                   let closeIdx = findMatchingDelimiter(in: slice, from: nextIdx, open: "{", close: "}") {
                    let doSlice = slice[idx...closeIdx]
                    if let (doNode, didCatch) = tryParseDoBlock(
                        doSlice,
                        boundEnv: boundEnv,
                        redexRange: redexRange,
                        isTopLevel: false,
                        state: &state,
                        depth: depth + 1
                    ) {
                        items.append(doNode)
                        if let r = sliceRange(doSlice) { itemRanges.append(r) }
                        if didCatch { caughtAny = true }
                        idx = slice.index(after: closeIdx)
                        continue
                    }
                }
            }

            // `THUNK(...)` suspension capsule
            if tok.kind == .constructor && tok.text == "THUNK" {
                let nextIdx = slice.index(after: idx)
                if nextIdx < slice.endIndex && slice[nextIdx].text == "(",
                   let closeIdx = findMatchingDelimiter(in: slice, from: nextIdx, open: "(", close: ")") {
                    let innerStart = slice.index(after: nextIdx)
                    let innerSlice = slice[innerStart..<closeIdx]
                    let (innerNode, didCatch) = parseSlice(
                        innerSlice,
                        boundEnv: boundEnv,
                        redexRange: redexRange,
                        isTopLevel: false,
                        state: &state,
                        depth: depth + 1
                    )
                    let fullRange = tok.range.lowerBound..<slice[closeIdx].range.upperBound
                    var thunkNode: ReductVisualNode = .thunkCapsule(id: state.makeId("thunk"), inner: innerNode)
                    var localCaught = didCatch
                    if !localCaught && matchesRedex(fullRange, redexRange) {
                        thunkNode = .redex(id: state.makeId("redex"), inner: thunkNode, isWholeExpression: isTopLevel && items.isEmpty && slice.index(after: closeIdx) == slice.endIndex)
                        localCaught = true
                    }
                    items.append(thunkNode)
                    itemRanges.append(fullRange)
                    if localCaught { caughtAny = true }
                    idx = slice.index(after: closeIdx)
                    continue
                }
            }

            // Balanced `( ... )` group / tuple / operator section
            if tok.kind == .delimiter && tok.text == "(",
               let closeIdx = findMatchingDelimiter(in: slice, from: idx, open: "(", close: ")") {
                let fullRange = tok.range.lowerBound..<slice[closeIdx].range.upperBound
                let innerStart = slice.index(after: idx)
                let innerSlice = slice[innerStart..<closeIdx]
                let isOnlyInSlice = isTopLevel && items.isEmpty && slice.index(after: closeIdx) == slice.endIndex

                var groupNode: ReductVisualNode
                var localCaught = false

                if innerSlice.isEmpty {
                    // Unit `()`
                    groupNode = .token(id: state.makeId("unit"), text: "()", kind: .constructor, boundGlyph: nil)
                } else if isOperatorSection(innerSlice) {
                    let compactText = compactOperatorSectionText(innerSlice)
                    groupNode = .group(
                        id: state.makeId("opsec"),
                        children: [.token(id: state.makeId("tok"), text: compactText, kind: .operatorToken, boundGlyph: nil)],
                        isTuple: false,
                        isOperatorSection: true
                    )
                } else {
                    let tupleParts = splitTopLevel(innerSlice, where: { $0.kind == .delimiter && $0.text == "," })
                    if tupleParts.count >= 2 && tupleParts.allSatisfy({ !$0.isEmpty }) {
                        var tupleNodes: [ReductVisualNode] = []
                        for part in tupleParts {
                            let (pNode, pCaught) = parseSlice(
                                part,
                                boundEnv: boundEnv,
                                redexRange: redexRange,
                                isTopLevel: false,
                                state: &state,
                                depth: depth + 1
                            )
                            tupleNodes.append(pNode)
                            if pCaught { localCaught = true }
                        }
                        groupNode = .group(
                            id: state.makeId("tuple"),
                            children: tupleNodes,
                            isTuple: true,
                            isOperatorSection: false
                        )
                    } else {
                        let (innerNode, innerCaught) = parseSlice(
                            innerSlice,
                            boundEnv: boundEnv,
                            redexRange: redexRange,
                            isTopLevel: false,
                            state: &state,
                            depth: depth + 1
                        )
                        if innerCaught { localCaught = true }
                        groupNode = .group(
                            id: state.makeId("grp"),
                            children: [innerNode],
                            isTuple: false,
                            isOperatorSection: false
                        )
                    }
                }

                if !localCaught && matchesRedex(fullRange, redexRange) {
                    groupNode = .redex(id: state.makeId("redex"), inner: groupNode, isWholeExpression: isOnlyInSlice)
                    localCaught = true
                }
                items.append(groupNode)
                itemRanges.append(fullRange)
                if localCaught { caughtAny = true }
                idx = slice.index(after: closeIdx)
                continue
            }

            // Balanced `[ ... ]` list literal / range / comprehension
            if tok.kind == .delimiter && tok.text == "[",
               let closeIdx = findMatchingDelimiter(in: slice, from: idx, open: "[", close: "]") {
                let fullRange = tok.range.lowerBound..<slice[closeIdx].range.upperBound
                let innerStart = slice.index(after: idx)
                let innerSlice = slice[innerStart..<closeIdx]
                let isOnlyInSlice = isTopLevel && items.isEmpty && slice.index(after: closeIdx) == slice.endIndex

                var listNode: ReductVisualNode
                var localCaught = false

                if innerSlice.isEmpty {
                    listNode = .listLiteral(id: state.makeId("list"), elements: [], isRange: false, isComprehension: false)
                } else if innerSlice.contains(where: { $0.kind == .rangeDots }) {
                    let (innerNode, innerCaught) = parseSlice(
                        innerSlice,
                        boundEnv: boundEnv,
                        redexRange: redexRange,
                        isTopLevel: false,
                        state: &state,
                        depth: depth + 1
                    )
                    if innerCaught { localCaught = true }
                    listNode = .listLiteral(id: state.makeId("list"), elements: [innerNode], isRange: true, isComprehension: false)
                } else if containsTopLevelBar(innerSlice) {
                    let (innerNode, innerCaught) = parseSlice(
                        innerSlice,
                        boundEnv: boundEnv,
                        redexRange: redexRange,
                        isTopLevel: false,
                        state: &state,
                        depth: depth + 1
                    )
                    if innerCaught { localCaught = true }
                    listNode = .listLiteral(id: state.makeId("list"), elements: [innerNode], isRange: false, isComprehension: true)
                } else {
                    let elemParts = splitTopLevel(innerSlice, where: { $0.kind == .delimiter && $0.text == "," })
                    var elemNodes: [ReductVisualNode] = []
                    for part in elemParts where !part.isEmpty {
                        let (eNode, eCaught) = parseSlice(
                            part,
                            boundEnv: boundEnv,
                            redexRange: redexRange,
                            isTopLevel: false,
                            state: &state,
                            depth: depth + 1
                        )
                        elemNodes.append(eNode)
                        if eCaught { localCaught = true }
                    }
                    listNode = .listLiteral(id: state.makeId("list"), elements: elemNodes, isRange: false, isComprehension: false)
                }

                if !localCaught && matchesRedex(fullRange, redexRange) {
                    listNode = .redex(id: state.makeId("redex"), inner: listNode, isWholeExpression: isOnlyInSlice)
                    localCaught = true
                }
                items.append(listNode)
                itemRanges.append(fullRange)
                if localCaught { caughtAny = true }
                idx = slice.index(after: closeIdx)
                continue
            }

            // Leaf token
            let leafKind: ReductTokenKind
            let boundGlyph: ReductVarGlyph?
            switch tok.kind {
            case .keyword:
                leafKind = .keyword
                boundGlyph = nil
            case .constructor:
                leafKind = .constructor
                boundGlyph = nil
            case .ident:
                leafKind = .ident
                boundGlyph = boundEnv[tok.text]
            case .literal:
                leafKind = .literal
                boundGlyph = nil
            case .comment:
                leafKind = .comment
                boundGlyph = nil
            default:
                leafKind = .operatorToken
                boundGlyph = nil
            }

            var leafNode: ReductVisualNode = .token(
                id: state.makeId("tok"),
                text: tok.text,
                kind: leafKind,
                boundGlyph: boundGlyph
            )
            var localCaught = false
            let isOnlyInSlice = isTopLevel && items.isEmpty && slice.index(after: idx) == slice.endIndex
            if matchesRedex(tok.range, redexRange) {
                leafNode = .redex(id: state.makeId("redex"), inner: leafNode, isWholeExpression: isOnlyInSlice)
                localCaught = true
            }
            items.append(leafNode)
            itemRanges.append(tok.range)
            if localCaught { caughtAny = true }
            idx = slice.index(after: idx)
        }

        // Check if `redexRange` matches a contiguous subsequence of sibling items!
        if !caughtAny, let redexRange, items.count >= 2 && items.count == itemRanges.count {
            if let startPos = itemRanges.firstIndex(where: { $0.lowerBound == redexRange.lowerBound }),
               let endPos = itemRanges.lastIndex(where: { $0.upperBound == redexRange.upperBound }),
               startPos <= endPos {
                let subItems = Array(items[startPos...endPos])
                let inner: ReductVisualNode = subItems.count == 1
                    ? subItems[0]
                    : .sequence(id: state.makeId("subseq"), items: subItems)
                let isWhole = isTopLevel && startPos == 0 && endPos == items.count - 1
                let wrapped: ReductVisualNode = .redex(
                    id: state.makeId("redex"),
                    inner: inner,
                    isWholeExpression: isWhole
                )
                items.replaceSubrange(startPos...endPos, with: [wrapped])
                caughtAny = true
            }
        }

        let combined: ReductVisualNode = items.count == 1
            ? items[0]
            : .sequence(id: state.makeId("seq"), items: items)

        if !caughtAny && matchesRedex(overallRange, redexRange) {
            return (.redex(id: state.makeId("redex"), inner: combined, isWholeExpression: isTopLevel), true)
        }
        return (combined, caughtAny)
    }

    private static func tryParseLetScope(
        _ slice: ArraySlice<LexToken>,
        boundEnv: [String: ReductVarGlyph],
        redexRange: Range<Int>?,
        isTopLevel: Bool,
        state: inout ParserState,
        depth: Int
    ) -> (ReductVisualNode, Bool)? {
        guard let firstIdx = slice.indices.first,
              let eqIdx = findTopLevelIndex(in: slice, from: slice.index(after: firstIdx), where: { $0.kind == .equalsOp }),
              let inIdx = findTopLevelIndex(in: slice, from: slice.index(after: eqIdx), where: { $0.kind == .keyword && $0.text == "in" }) else {
            return nil
        }

        let binderSlice = slice[slice.index(after: firstIdx)..<eqIdx]
        let rhsSlice = slice[slice.index(after: eqIdx)..<inIdx]
        let bodySlice = slice[slice.index(after: inIdx)..<slice.endIndex]
        guard !binderSlice.isEmpty, !rhsSlice.isEmpty, !bodySlice.isEmpty else { return nil }

        var extendedEnv = boundEnv
        var boundParams: [ReductBoundParam] = []
        for tok in binderSlice where tok.kind == .ident && tok.text != "_" {
            let glyph = state.nextGlyph()
            extendedEnv[tok.text] = glyph
            boundParams.append(ReductBoundParam(id: state.makeId("param"), name: tok.text, glyph: glyph))
        }

        let binderDisplay = binderSlice.map(\.text).joined(separator: " ")
            .replacingOccurrences(of: "( ", with: "(")
            .replacingOccurrences(of: " )", with: ")")
            .replacingOccurrences(of: " ,", with: ",")

        let headerEndIdx = slice.index(before: inIdx)
        let bindingHeaderRange = slice[firstIdx].range.lowerBound..<slice[headerEndIdx].range.upperBound
        let bindingHeaderIsRedex = matchesRedex(bindingHeaderRange, redexRange)
        let isThunkSuspended = (state.ruleKindLower == "thunk") && (bindingHeaderIsRedex || matchesRedex(sliceRange(rhsSlice), redexRange))

        // For recursive bindings like `let fibs = 0 : 1 : zipWith (+) fibs ...`, pass `extendedEnv` into RHS too!
        let (rhsNode, rhsCaught) = parseSlice(
            rhsSlice,
            boundEnv: extendedEnv,
            redexRange: bindingHeaderIsRedex ? nil : redexRange,
            isTopLevel: false,
            state: &state,
            depth: depth + 1
        )

        let (bodyNode, bodyCaught) = parseSlice(
            bodySlice,
            boundEnv: extendedEnv,
            redexRange: bindingHeaderIsRedex ? nil : redexRange,
            isTopLevel: false,
            state: &state,
            depth: depth + 1
        )

        var caught = bindingHeaderIsRedex || rhsCaught || bodyCaught
        var letNode: ReductVisualNode = .letScope(
            id: state.makeId("let"),
            binderDisplay: binderDisplay,
            boundParams: boundParams,
            rhs: rhsNode,
            body: bodyNode,
            bindingHeaderIsRedex: bindingHeaderIsRedex,
            isThunkSuspended: isThunkSuspended
        )

        if !caught && matchesRedex(sliceRange(slice), redexRange) {
            letNode = .redex(id: state.makeId("redex"), inner: letNode, isWholeExpression: isTopLevel)
            caught = true
        }
        return (letNode, caught)
    }

    private static func tryParseLambdaScope(
        _ slice: ArraySlice<LexToken>,
        boundEnv: [String: ReductVarGlyph],
        redexRange: Range<Int>?,
        isTopLevel: Bool,
        state: inout ParserState,
        depth: Int
    ) -> (ReductVisualNode, Bool)? {
        guard let firstIdx = slice.indices.first,
              let arrowIdx = findTopLevelIndex(in: slice, from: slice.index(after: firstIdx), where: { $0.kind == .arrow }) else {
            return nil
        }

        let paramSlice = slice[slice.index(after: firstIdx)..<arrowIdx]
        let bodySlice = slice[slice.index(after: arrowIdx)..<slice.endIndex]
        guard !paramSlice.isEmpty, !bodySlice.isEmpty else { return nil }

        var extendedEnv = boundEnv
        var params: [ReductBoundParam] = []
        for tok in paramSlice where tok.kind == .ident || tok.text == "_" {
            let glyph = state.nextGlyph()
            if tok.text != "_" {
                extendedEnv[tok.text] = glyph
            }
            params.append(ReductBoundParam(id: state.makeId("lparam"), name: tok.text, glyph: glyph))
        }
        guard !params.isEmpty else { return nil }

        let (bodyNode, bodyCaught) = parseSlice(
            bodySlice,
            boundEnv: extendedEnv,
            redexRange: redexRange,
            isTopLevel: false,
            state: &state,
            depth: depth + 1
        )

        var caught = bodyCaught
        var lamNode: ReductVisualNode = .lambdaScope(
            id: state.makeId("lam"),
            params: params,
            body: bodyNode
        )

        if !caught && matchesRedex(sliceRange(slice), redexRange) {
            lamNode = .redex(id: state.makeId("redex"), inner: lamNode, isWholeExpression: isTopLevel)
            caught = true
        }
        return (lamNode, caught)
    }

    private static func tryParseDoBlock(
        _ slice: ArraySlice<LexToken>,
        boundEnv: [String: ReductVarGlyph],
        redexRange: Range<Int>?,
        isTopLevel: Bool,
        state: inout ParserState,
        depth: Int
    ) -> (ReductVisualNode, Bool)? {
        guard let firstIdx = slice.indices.first else { return nil }
        let braceIdx = slice.index(after: firstIdx)
        guard braceIdx < slice.endIndex,
              slice[braceIdx].text == "{",
              let closeIdx = findMatchingDelimiter(in: slice, from: braceIdx, open: "{", close: "}"),
              slice.index(after: closeIdx) == slice.endIndex else {
            return nil
        }

        let innerSlice = slice[slice.index(after: braceIdx)..<closeIdx]
        let rawStatements = splitTopLevel(innerSlice, where: { $0.kind == .delimiter && $0.text == ";" })

        var env = boundEnv
        var stmtNodes: [ReductVisualNode] = []
        var caught = false

        for stmt in rawStatements where !stmt.isEmpty {
            // Check if redex covers this statement (with or without its trailing semicolon)
            let stmtRange = sliceRange(stmt)
            let matchesWithSemi: Bool = {
                guard let stmtRange, let redexRange else { return false }
                if stmtRange == redexRange { return true }
                // Allow matching trailing semicolon (e.g. `x <- Just 4;`)
                return stmtRange.lowerBound == redexRange.lowerBound
                    && redexRange.upperBound >= stmtRange.upperBound
                    && redexRange.upperBound <= stmtRange.upperBound + 2
            }()

            // Discover `x <- ...` binders for subsequent statements in the do block
            var nextEnv = env
            if let arrowIdx = findTopLevelIndex(in: stmt, from: stmt.startIndex, where: { $0.kind == .bindArrow }) {
                for tok in stmt[stmt.startIndex..<arrowIdx] where tok.kind == .ident && tok.text != "_" {
                    if nextEnv[tok.text] == nil {
                        nextEnv[tok.text] = state.nextGlyph()
                    }
                }
            }

            let (node, didCatch) = parseSlice(
                stmt,
                boundEnv: nextEnv,
                redexRange: matchesWithSemi ? nil : redexRange,
                isTopLevel: false,
                state: &state,
                depth: depth + 1
            )

            if matchesWithSemi && !didCatch {
                stmtNodes.append(.redex(id: state.makeId("redex"), inner: node, isWholeExpression: false))
                caught = true
            } else {
                stmtNodes.append(node)
                if didCatch { caught = true }
            }
            env = nextEnv
        }

        var doNode: ReductVisualNode = .doBlock(id: state.makeId("do"), statements: stmtNodes)
        if !caught && matchesRedex(sliceRange(slice), redexRange) {
            doNode = .redex(id: state.makeId("redex"), inner: doNode, isWholeExpression: isTopLevel)
            caught = true
        }
        return (doNode, caught)
    }

    private static func isOperatorSection(_ inner: ArraySlice<LexToken>) -> Bool {
        guard !inner.isEmpty, inner.count <= 2 else { return false }
        if inner.count == 1 {
            let k = inner[inner.startIndex].kind
            return k == .operatorToken || k == .consOp || k == .equalsOp || inner[inner.startIndex].text == ","
        }
        let first = inner[inner.startIndex]
        let second = inner[inner.index(after: inner.startIndex)]
        let firstIsOp = (first.kind == .operatorToken || first.kind == .consOp)
        let secondIsOp = (second.kind == .operatorToken || second.kind == .consOp)
        let firstIsAtom = (first.kind == .literal || first.kind == .ident)
        let secondIsAtom = (second.kind == .literal || second.kind == .ident)
        return (firstIsOp && secondIsAtom) || (firstIsAtom && secondIsOp)
    }

    private static func compactOperatorSectionText(_ inner: ArraySlice<LexToken>) -> String {
        if inner.count == 1 {
            return "(\(inner[inner.startIndex].text))"
        }
        let first = inner[inner.startIndex]
        let second = inner[inner.index(after: inner.startIndex)]
        if first.text == ">" || first.text == "<" || second.kind == .consOp {
            return "(\(first.text) \(second.text))"
        }
        return "(\(first.text)\(second.text))"
    }

    private static func containsTopLevelBar(_ slice: ArraySlice<LexToken>) -> Bool {
        findTopLevelIndex(in: slice, from: slice.startIndex, where: { $0.text == "|" }) != nil
    }

    private static func findMatchingDelimiter(
        in slice: ArraySlice<LexToken>,
        from openIdx: ArraySlice<LexToken>.Index,
        open: String,
        close: String
    ) -> ArraySlice<LexToken>.Index? {
        var depth = 0
        var idx = openIdx
        while idx < slice.endIndex {
            let t = slice[idx].text
            if t == open {
                depth += 1
            } else if t == close {
                depth -= 1
                if depth == 0 {
                    return idx
                }
            }
            idx = slice.index(after: idx)
        }
        return nil
    }

    private static func findTopLevelIndex(
        in slice: ArraySlice<LexToken>,
        from startIdx: ArraySlice<LexToken>.Index,
        where predicate: (LexToken) -> Bool
    ) -> ArraySlice<LexToken>.Index? {
        var paren = 0
        var bracket = 0
        var brace = 0
        var idx = startIdx
        while idx < slice.endIndex {
            let tok = slice[idx]
            if paren == 0 && bracket == 0 && brace == 0 && predicate(tok) {
                return idx
            }
            switch tok.text {
            case "(": paren += 1
            case ")": paren = max(0, paren - 1)
            case "[": bracket += 1
            case "]": bracket = max(0, bracket - 1)
            case "{": brace += 1
            case "}": brace = max(0, brace - 1)
            default: break
            }
            idx = slice.index(after: idx)
        }
        return nil
    }

    private static func splitTopLevel(
        _ slice: ArraySlice<LexToken>,
        where isSeparator: (LexToken) -> Bool
    ) -> [ArraySlice<LexToken>] {
        var parts: [ArraySlice<LexToken>] = []
        var paren = 0
        var bracket = 0
        var brace = 0
        var segStart = slice.startIndex
        var idx = slice.startIndex

        while idx < slice.endIndex {
            let tok = slice[idx]
            if paren == 0 && bracket == 0 && brace == 0 && isSeparator(tok) {
                parts.append(slice[segStart..<idx])
                segStart = slice.index(after: idx)
            } else {
                switch tok.text {
                case "(": paren += 1
                case ")": paren = max(0, paren - 1)
                case "[": bracket += 1
                case "]": bracket = max(0, bracket - 1)
                case "{": brace += 1
                case "}": brace = max(0, brace - 1)
                default: break
                }
            }
            idx = slice.index(after: idx)
        }
        parts.append(slice[segStart..<slice.endIndex])
        return parts
    }
}

// MARK: - Geometric Binding Glyphs (Alligator-Eggs Identity Markers — Zero Circular Bullseyes)

private struct ReductDiamondShape: Shape {
    func path(in rect: CGRect) -> Path {
        guard rect.width.isFinite, rect.height.isFinite, rect.width > 0, rect.height > 0 else {
            return Path()
        }
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
        p.closeSubpath()
        return p
    }
}

private struct ReductTriangleShape: Shape {
    func path(in rect: CGRect) -> Path {
        guard rect.width.isFinite, rect.height.isFinite, rect.width > 0, rect.height > 0 else {
            return Path()
        }
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

private struct ReductHexagonShape: Shape {
    func path(in rect: CGRect) -> Path {
        guard rect.width.isFinite, rect.height.isFinite, rect.width > 0, rect.height > 0 else {
            return Path()
        }
        let cx = rect.midX
        let cy = rect.midY
        let r = min(rect.width, rect.height) * 0.5
        var p = Path()
        for i in 0..<6 {
            let angle = CGFloat(i) * (.pi / 3.0) - (.pi / 6.0)
            let pt = CGPoint(x: cx + cos(angle) * r, y: cy + sin(angle) * r)
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return p
    }
}

private struct ReductGlyphView: View {
    let glyph: ReductVarGlyph
    let color: Color
    let size: CGFloat

    var body: some View {
        Group {
            switch glyph {
            case .diamond:
                ReductDiamondShape().fill(color)
            case .square:
                RoundedRectangle(cornerRadius: 1.4, style: .continuous).fill(color)
            case .triangle:
                ReductTriangleShape().fill(color)
            case .hexagon:
                ReductHexagonShape().fill(color)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Reduct Visual Expression Renderer (`图形块` ⇄ `混合`)

private struct ReductVisualRenderContext {
    let fadingLevel: ReductFadingLevel
    let isFinalStep: Bool
    let canTapRedex: Bool
    let redexText: String
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let reduceMotion: Bool
    let onTapRedex: (() -> Void)?
    let onReportRedexCenter: ((CGPoint) -> Void)?

    var isHybrid: Bool {
        fadingLevel == .hybrid
    }

    var syntax: EditorialSyntaxPalette {
        ReductionSyntaxColors.resolved(isDark: palette.isDark)
    }

    var codeSize: CGFloat {
        switch fontScale {
        case .compact: return isHybrid ? 16.5 : 15.5
        case .standard: return isHybrid ? 18.0 : 17.0
        case .comfortable: return isHybrid ? 19.2 : 18.2
        case .large: return isHybrid ? 20.5 : 19.5
        case .extraLarge: return isHybrid ? 22.0 : 21.0
        }
    }

    var microTagSize: CGFloat {
        fontScale.scaledCodePoints(10.5)
    }

    var glyphSize: CGFloat {
        let base: CGFloat = isHybrid ? 6.0 : 7.5
        return (base * fontScale.scaleMultiplier * 2.0).rounded() / 2.0
    }
}

private struct ReductVisualExpressionView: View, Equatable {
    let rootNode: ReductVisualNode
    let fadingLevel: ReductFadingLevel
    let isFinalStep: Bool
    let canTapRedex: Bool
    let redexText: String
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let reduceMotion: Bool
    let onTapRedex: (() -> Void)?
    let onReportRedexCenter: ((CGPoint) -> Void)?

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.rootNode == rhs.rootNode
            && lhs.fadingLevel == rhs.fadingLevel
            && lhs.isFinalStep == rhs.isFinalStep
            && lhs.canTapRedex == rhs.canTapRedex
            && lhs.redexText == rhs.redexText
            && lhs.palette == rhs.palette
            && lhs.fontScale == rhs.fontScale
            && lhs.reduceMotion == rhs.reduceMotion
    }

    var body: some View {
        ReductVisualChildSlot(
            node: rootNode,
            depth: 0,
            context: ReductVisualRenderContext(
                fadingLevel: fadingLevel,
                isFinalStep: isFinalStep,
                canTapRedex: canTapRedex,
                redexText: redexText,
                palette: palette,
                fontScale: fontScale,
                reduceMotion: reduceMotion,
                onTapRedex: onTapRedex,
                onReportRedexCenter: onReportRedexCenter
            )
        )
        .fixedSize()
    }
}

/// Fast non-recursive AST node dispatcher breaking SwiftUI's static `View.Body` generic type
/// cycle (`Body == AnyView` -> `Never`) AND routing each AST kind to its own tiny, flat leaf
/// `View` struct (eliminating monolithic 10-way `_ConditionalContent` type metadata overhead).
private struct ReductVisualChildSlot: View {
    private static let maxDepth: Int = 16

    let node: ReductVisualNode
    let depth: Int
    let context: ReductVisualRenderContext

    var body: AnyView {
        if depth >= Self.maxDepth {
            return AnyView(
                Text(node.plainTextFallback)
                    .font(.system(size: context.codeSize, weight: .regular, design: .monospaced))
                    .foregroundStyle(context.syntax.ink)
            )
        }
        switch node {
        case let .token(_, text, kind, boundGlyph):
            return AnyView(ReductTokenLeafView(text: text, kind: kind, boundGlyph: boundGlyph, context: context))

        case let .sequence(_, items):
            return AnyView(ReductSequenceNodeView(items: items, depth: depth, context: context))

        case let .letScope(_, binderDisplay, boundParams, rhs, body, bindingHeaderIsRedex, isThunkSuspended):
            return AnyView(
                ReductLetScopeNodeView(
                    binderDisplay: binderDisplay,
                    boundParams: boundParams,
                    rhs: rhs,
                    bodyNode: body,
                    bindingHeaderIsRedex: bindingHeaderIsRedex,
                    isThunkSuspended: isThunkSuspended,
                    depth: depth,
                    context: context
                )
            )

        case let .lambdaScope(_, params, body):
            return AnyView(ReductLambdaScopeNodeView(params: params, bodyNode: body, depth: depth, context: context))

        case let .thunkCapsule(_, inner):
            return AnyView(ReductThunkCapsuleNodeView(inner: inner, depth: depth, context: context))

        case let .doBlock(_, statements):
            return AnyView(ReductDoBlockNodeView(statements: statements, depth: depth, context: context))

        case let .listLiteral(_, elements, isRange, isComprehension):
            return AnyView(
                ReductListLiteralNodeView(
                    elements: elements,
                    isRange: isRange,
                    isComprehension: isComprehension,
                    depth: depth,
                    context: context
                )
            )

        case let .consChain(_, items):
            return AnyView(ReductConsChainNodeView(items: items, depth: depth, context: context))

        case let .group(_, children, isTuple, isOperatorSection):
            return AnyView(
                ReductGroupNodeView(
                    children: children,
                    isTuple: isTuple,
                    isOperatorSection: isOperatorSection,
                    depth: depth,
                    context: context
                )
            )

        case let .redex(_, inner, _):
            return AnyView(ReductRedexCapsuleNodeView(inner: inner, depth: depth, context: context))
        }
    }
}

/// Fast child renderer: leaf `.token` nodes render directly as concrete `ReductTokenLeafView`
/// with ZERO `AnyView` boxing; only nested compound containers cross `ReductVisualChildSlot`.
private struct ReductInlineChildView: View {
    let node: ReductVisualNode
    let depth: Int
    let context: ReductVisualRenderContext

    var body: some View {
        if case let .token(_, text, kind, boundGlyph) = node {
            ReductTokenLeafView(text: text, kind: kind, boundGlyph: boundGlyph, context: context)
        } else {
            ReductVisualChildSlot(node: node, depth: depth, context: context)
        }
    }
}

private struct ReductSequenceNodeView: View {
    let items: [ReductVisualNode]
    let depth: Int
    let context: ReductVisualRenderContext

    var body: some View {
        HStack(alignment: .center, spacing: context.isHybrid ? 6 : 7) {
            ForEach(items) { item in
                ReductInlineChildView(node: item, depth: depth + 1, context: context)
            }
        }
        .fixedSize()
    }
}

private struct ReductLetScopeNodeView: View {
    let binderDisplay: String
    let boundParams: [ReductBoundParam]
    let rhs: ReductVisualNode
    let bodyNode: ReductVisualNode
    let bindingHeaderIsRedex: Bool
    let isThunkSuspended: Bool
    let depth: Int
    let context: ReductVisualRenderContext

    var body: some View {
        let isHybrid = context.isHybrid
        let palette = context.palette
        let syntax = context.syntax
        let codeSize = context.codeSize

        let headerRow = HStack(alignment: .center, spacing: isHybrid ? 7 : 8) {
            Text("let")
                .font(.system(size: isHybrid ? codeSize : context.fontScale.scaledCodePoints(13.5), weight: .semibold, design: .monospaced))
                .foregroundStyle(isHybrid ? syntax.keyword : palette.accent)

            if boundParams.count == 1, let param = boundParams.first, binderDisplay == param.name {
                ReductBoundVariableChipView(name: param.name, glyph: param.glyph, isDefinition: true, context: context)
            } else {
                HStack(spacing: 5) {
                    ForEach(boundParams) { param in
                        ReductGlyphView(glyph: param.glyph, color: palette.accent, size: context.glyphSize)
                    }
                    Text(binderDisplay)
                        .font(.system(size: codeSize, weight: .semibold, design: .monospaced))
                        .foregroundStyle(palette.accent)
                }
                .padding(.horizontal, isHybrid ? 4 : 7)
                .padding(.vertical, isHybrid ? 1.5 : 3)
                .background(
                    RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                        .fill(isHybrid ? Color.clear : palette.accentTint.opacity(0.75))
                )
            }

            Text("=")
                .font(.system(size: codeSize, weight: .medium, design: .monospaced))
                .foregroundStyle(syntax.operator)

            if isThunkSuspended && !isHybrid {
                ReductThunkCapsuleNodeView(inner: rhs, depth: depth + 1, context: context)
            } else {
                ReductInlineChildView(node: rhs, depth: depth + 1, context: context)
            }
        }

        VStack(alignment: .leading, spacing: isHybrid ? 8 : 11) {
            if bindingHeaderIsRedex {
                ReductTappableRedexWrapperView(context: context) {
                    headerRow
                }
            } else {
                headerRow
            }

            HStack(alignment: .center, spacing: isHybrid ? 8 : 9) {
                Text("in")
                    .font(.system(size: isHybrid ? codeSize : context.fontScale.scaledCodePoints(13), weight: .semibold, design: .monospaced))
                    .foregroundStyle(isHybrid ? syntax.keyword : palette.mutedInk)

                ReductInlineChildView(node: bodyNode, depth: depth + 1, context: context)
            }
            .padding(.leading, isHybrid ? 2 : 4)
        }
        .padding(.leading, isHybrid ? 10 : 14)
        .padding(.vertical, isHybrid ? 3 : 5)
        .overlay(alignment: .leading) {
            Capsule(style: .continuous)
                .fill(palette.accent.opacity(isHybrid ? 0.38 : (palette.isDark ? 0.72 : 0.62)))
                .frame(width: isHybrid ? 1.5 : 2.25)
                .padding(.vertical, 2)
                .accessibilityHidden(true)
        }
        .fixedSize()
    }
}

private struct ReductLambdaScopeNodeView: View {
    let params: [ReductBoundParam]
    let bodyNode: ReductVisualNode
    let depth: Int
    let context: ReductVisualRenderContext

    var body: some View {
        let isHybrid = context.isHybrid
        let palette = context.palette
        let codeSize = context.codeSize

        HStack(alignment: .center, spacing: isHybrid ? 7 : 9) {
            HStack(alignment: .center, spacing: 5) {
                Text(isHybrid ? "\\" : "λ")
                    .font(.system(size: isHybrid ? codeSize : context.fontScale.scaledCodePoints(15.5), weight: .bold, design: .monospaced))
                    .foregroundStyle(palette.accent)

                ForEach(params) { param in
                    ReductBoundVariableChipView(name: param.name, glyph: param.glyph, isDefinition: true, context: context)
                }

                Text(isHybrid ? "->" : "→")
                    .font(.system(size: codeSize - 1, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.mutedInk)
            }
            .padding(.horizontal, isHybrid ? 2 : 6)
            .padding(.vertical, isHybrid ? 1 : 3)
            .background {
                if !isHybrid {
                    RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                        .fill(palette.accentTint.opacity(palette.isDark ? 0.55 : 0.62))
                }
            }

            ReductInlineChildView(node: bodyNode, depth: depth + 1, context: context)
        }
        .padding(.leading, isHybrid ? 6 : 10)
        .padding(.vertical, isHybrid ? 2 : 3)
        .overlay(alignment: .leading) {
            Capsule(style: .continuous)
                .fill(palette.accent.opacity(isHybrid ? 0.30 : 0.48))
                .frame(width: isHybrid ? 1.25 : 1.75)
                .padding(.vertical, 2)
                .accessibilityHidden(true)
        }
        .fixedSize()
    }
}

private struct ReductThunkCapsuleNodeView: View {
    let inner: ReductVisualNode
    let depth: Int
    let context: ReductVisualRenderContext

    var body: some View {
        let isHybrid = context.isHybrid
        let palette = context.palette
        let microTagSize = context.microTagSize

        HStack(alignment: .center, spacing: 7) {
            HStack(spacing: 4) {
                Image(systemName: "hourglass")
                    .font(.system(size: max(9, microTagSize - 1), weight: .semibold))
                    .accessibilityHidden(true)
                Text("THUNK")
                    .font(.system(size: microTagSize, weight: .bold, design: .monospaced))
                    .lineLimit(1)
                    .fixedSize()
            }
            .foregroundStyle(palette.vermilion)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(palette.vermilionTint))
            .fixedSize()

            ReductInlineChildView(node: inner, depth: depth + 1, context: context)
                .fixedSize()
        }
        .fixedSize()
        .padding(.horizontal, isHybrid ? 8 : 10)
        .padding(.vertical, isHybrid ? 4.5 : 6)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(isHybrid ? Color.clear : palette.vermilionTint.opacity(palette.isDark ? 0.48 : 0.40))
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(
                    palette.vermilion.opacity(isHybrid ? 0.55 : 0.70),
                    style: StrokeStyle(lineWidth: isHybrid ? 0.8 : 1.0, dash: [4.5, 3.0])
                )
        )
    }
}

private struct ReductDoBlockNodeView: View {
    let statements: [ReductVisualNode]
    let depth: Int
    let context: ReductVisualRenderContext

    var body: some View {
        let isHybrid = context.isHybrid
        let palette = context.palette
        let syntax = context.syntax
        let codeSize = context.codeSize

        HStack(alignment: .center, spacing: isHybrid ? 6 : 8) {
            Text("do")
                .font(.system(size: isHybrid ? codeSize : context.fontScale.scaledCodePoints(13.5), weight: .semibold, design: .monospaced))
                .foregroundStyle(isHybrid ? syntax.keyword : palette.accent)

            if isHybrid {
                Text("{")
                    .font(.system(size: codeSize, weight: .regular, design: .monospaced))
                    .foregroundStyle(syntax.comment)
            }

            HStack(alignment: .center, spacing: 6) {
                ForEach(Array(statements.enumerated()), id: \.element.id) { idx, stmt in
                    ReductInlineChildView(node: stmt, depth: depth + 1, context: context)
                    if idx < statements.count - 1 {
                        Text(";")
                            .font(.system(size: codeSize - 1, weight: .medium, design: .monospaced))
                            .foregroundStyle(palette.codeMuted)
                    }
                }
            }

            if isHybrid {
                Text("}")
                    .font(.system(size: codeSize, weight: .regular, design: .monospaced))
                    .foregroundStyle(syntax.comment)
            }
        }
        .padding(.leading, isHybrid ? 4 : 10)
        .padding(.vertical, isHybrid ? 2 : 3)
        .overlay(alignment: .leading) {
            if !isHybrid {
                Capsule(style: .continuous)
                    .fill(palette.accent.opacity(0.45))
                    .frame(width: 1.75)
                    .padding(.vertical, 2)
                    .accessibilityHidden(true)
            }
        }
        .fixedSize()
    }
}

private struct ReductListLiteralNodeView: View {
    let elements: [ReductVisualNode]
    let isRange: Bool
    let isComprehension: Bool
    let depth: Int
    let context: ReductVisualRenderContext

    var body: some View {
        let isHybrid = context.isHybrid
        let palette = context.palette
        let syntax = context.syntax
        let codeSize = context.codeSize

        HStack(alignment: .center, spacing: isHybrid ? 4 : 5) {
            Text("[")
                .font(.system(size: codeSize, weight: .semibold, design: .monospaced))
                .foregroundStyle(isHybrid ? syntax.comment : palette.mutedInk)

            if elements.isEmpty {
                Text(isHybrid ? "" : "∅")
                    .font(.system(size: context.fontScale.scaledCodePoints(12), weight: .medium, design: .monospaced))
                    .foregroundStyle(palette.codeMuted)
            } else if isRange || isComprehension {
                ForEach(elements) { elem in
                    ReductInlineChildView(node: elem, depth: depth + 1, context: context)
                }
            } else {
                ForEach(Array(elements.enumerated()), id: \.element.id) { idx, elem in
                    ReductInlineChildView(node: elem, depth: depth + 1, context: context)
                    if idx < elements.count - 1 {
                        Text(isHybrid ? "," : "·")
                            .font(.system(size: codeSize - 1, weight: .semibold, design: .monospaced))
                            .foregroundStyle(palette.codeMuted)
                    }
                }
            }

            Text("]")
                .font(.system(size: codeSize, weight: .semibold, design: .monospaced))
                .foregroundStyle(isHybrid ? syntax.comment : palette.mutedInk)
        }
        .padding(.horizontal, isHybrid ? 2 : 7)
        .padding(.vertical, isHybrid ? 1 : 3.5)
        .background {
            if !isHybrid {
                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                    .fill(palette.linen.opacity(palette.isDark ? 0.55 : 0.65))
            }
        }
        .fixedSize()
    }
}

private struct ReductConsChainNodeView: View {
    let items: [ReductVisualNode]
    let depth: Int
    let context: ReductVisualRenderContext

    var body: some View {
        let isHybrid = context.isHybrid
        HStack(alignment: .center, spacing: isHybrid ? 5 : 6) {
            ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                ReductInlineChildView(node: item, depth: depth + 1, context: context)
                if idx < items.count - 1 {
                    Text(":")
                        .font(.system(size: isHybrid ? context.codeSize : context.fontScale.scaledCodePoints(14), weight: .bold, design: .monospaced))
                        .foregroundStyle(context.syntax.operator)
                        .padding(.horizontal, isHybrid ? 1 : 2)
                }
            }
        }
        .fixedSize()
    }
}

private struct ReductGroupNodeView: View {
    let children: [ReductVisualNode]
    let isTuple: Bool
    let isOperatorSection: Bool
    let depth: Int
    let context: ReductVisualRenderContext

    var body: some View {
        let isHybrid = context.isHybrid
        let palette = context.palette
        let syntax = context.syntax
        let codeSize = context.codeSize

        if isOperatorSection, let first = children.first {
            ReductInlineChildView(node: first, depth: depth + 1, context: context)
                .padding(.horizontal, isHybrid ? 2 : 6)
                .padding(.vertical, isHybrid ? 0 : 2.5)
                .background {
                    if !isHybrid {
                        RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                            .fill(palette.linen.opacity(palette.isDark ? 0.55 : 0.72))
                    }
                }
        } else {
            let useSoftWell = !isHybrid && depth < 2
            let showParens = isHybrid || isTuple || !useSoftWell

            HStack(alignment: .center, spacing: isHybrid ? 4 : 5) {
                if showParens {
                    Text("(")
                        .font(.system(size: codeSize, weight: .regular, design: .monospaced))
                        .foregroundStyle(syntax.comment)
                }

                ForEach(Array(children.enumerated()), id: \.element.id) { idx, child in
                    ReductInlineChildView(node: child, depth: depth + 1, context: context)
                    if isTuple && idx < children.count - 1 {
                        Text(",")
                            .font(.system(size: codeSize - 1, weight: .medium, design: .monospaced))
                            .foregroundStyle(palette.codeMuted)
                    }
                }

                if showParens {
                    Text(")")
                        .font(.system(size: codeSize, weight: .regular, design: .monospaced))
                        .foregroundStyle(syntax.comment)
                }
            }
            .padding(.horizontal, useSoftWell ? 8 : 2)
            .padding(.vertical, useSoftWell ? 4 : 1)
            .background {
                if useSoftWell {
                    RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                        .fill(palette.linen.opacity(palette.isDark ? 0.45 : 0.62))
                }
            }
            .fixedSize()
        }
    }
}

private struct ReductRedexCapsuleNodeView: View {
    let inner: ReductVisualNode
    let depth: Int
    let context: ReductVisualRenderContext

    var body: some View {
        ReductTappableRedexWrapperView(context: context) {
            ReductInlineChildView(node: inner, depth: depth + 1, context: context)
        }
    }
}

private struct ReductTappableRedexWrapperView<Content: View>: View {
    let context: ReductVisualRenderContext
    @ViewBuilder let content: () -> Content

    var body: some View {
        let isHybrid = context.isHybrid
        let palette = context.palette
        let isFinalStep = context.isFinalStep
        let canTapRedex = context.canTapRedex
        let microTagSize = context.microTagSize
        let accentColor = isFinalStep ? palette.jade : palette.vermilion
        let fillColor = isFinalStep
            ? palette.jadeTint
            : palette.vermilionTint.opacity(isHybrid ? (palette.isDark ? 0.80 : 0.72) : 1.0)

        let capsuleBody = VStack(alignment: .leading, spacing: isHybrid ? 4 : 6) {
            HStack(spacing: 6) {
                HStack(spacing: 4) {
                    ReductDiamondShape()
                        .fill(accentColor)
                        .frame(width: 5.5, height: 5.5)
                        .accessibilityHidden(true)

                    Text(isFinalStep ? "范式 NF" : "REDEX")
                        .font(.system(size: microTagSize, weight: .bold, design: .monospaced))
                        .foregroundStyle(accentColor)
                        .lineLimit(1)
                        .fixedSize()
                }
                .fixedSize()

                if canTapRedex {
                    HStack(spacing: 3.5) {
                        Image(systemName: "hand.tap")
                            .font(.system(size: max(9, microTagSize - 0.5), weight: .semibold))
                            .accessibilityHidden(true)
                        Text("轻点归约")
                            .font(EditorialFonts.scaled(10.5, weight: .semibold, scale: context.fontScale))
                            .lineLimit(1)
                            .fixedSize()
                    }
                    .foregroundStyle(accentColor)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(accentColor.opacity(palette.isDark ? 0.16 : 0.10)))
                    .fixedSize()
                }
            }

            content()
                .fixedSize()
        }
        .fixedSize()
        .padding(.horizontal, isHybrid ? 11 : 13)
        .padding(.vertical, isHybrid ? 7.5 : 9.5)
        .background(
            RoundedRectangle(cornerRadius: isHybrid ? StudioRadius.sm : StudioRadius.md, style: .continuous)
                .fill(fillColor)
        )
        .overlay(
            RoundedRectangle(cornerRadius: isHybrid ? StudioRadius.sm : StudioRadius.md, style: .continuous)
                .strokeBorder(
                    accentColor.opacity(isHybrid ? 0.72 : 0.85),
                    lineWidth: palette.isHighContrast ? 1.65 : (isHybrid ? 1.15 : 1.35)
                )
        )

        if canTapRedex, let onTapRedex = context.onTapRedex {
            Button(action: onTapRedex) {
                capsuleBody
            }
            .buttonStyle(
                RedexTactileButtonStyle(
                    accentColor: accentColor,
                    cornerRadius: isHybrid ? StudioRadius.sm : StudioRadius.md,
                    pressedScale: 0.96
                )
            )
            .hoverEffect(.highlight)
            .onGeometryChange(for: CGPoint.self) { proxy in
                let frame = proxy.frame(in: .named(ReductionChoreography.stageCoordinateSpace))
                return CGPoint(x: frame.midX, y: frame.midY)
            } action: { center in
                context.onReportRedexCenter?(center)
            }
            .id("activeRedexAnchor")
            .accessibilityLabel("当前可归约红框：\(context.redexText)，轻点执行下一步归约")
        } else {
            capsuleBody
                .id("activeRedexAnchor")
        }
    }
}

private struct ReductBoundVariableChipView: View {
    let name: String
    let glyph: ReductVarGlyph
    let isDefinition: Bool
    let context: ReductVisualRenderContext

    var body: some View {
        let isHybrid = context.isHybrid
        let palette = context.palette

        HStack(spacing: isHybrid ? 4 : 5) {
            ReductGlyphView(glyph: glyph, color: palette.accent, size: context.glyphSize)

            Text(name)
                .font(.system(size: context.codeSize, weight: .semibold, design: .monospaced))
                .foregroundStyle(isHybrid ? context.syntax.ink : palette.accent)
                .lineLimit(1)
                .fixedSize()
        }
        .padding(.horizontal, isHybrid ? 4.5 : 6.5)
        .padding(.vertical, isHybrid ? 1.5 : 2.5)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                .fill(isHybrid ? palette.accentTint.opacity(0.38) : palette.accentTint.opacity(isDefinition ? 0.92 : 0.65))
        )
        .fixedSize()
    }
}

private struct ReductTokenLeafView: View {
    let text: String
    let kind: ReductTokenKind
    let boundGlyph: ReductVarGlyph?
    let context: ReductVisualRenderContext

    var body: some View {
        let isHybrid = context.isHybrid
        let palette = context.palette
        let syntax = context.syntax
        let codeSize = context.codeSize

        if let glyph = boundGlyph {
            ReductBoundVariableChipView(name: text, glyph: glyph, isDefinition: false, context: context)
        } else {
            switch kind {
            case .keyword:
                Text(text)
                    .font(.system(size: codeSize, weight: .semibold, design: .monospaced))
                    .foregroundStyle(isHybrid ? syntax.keyword : palette.accent)

            case .constructor:
                Text(text)
                    .font(.system(size: codeSize, weight: .semibold, design: .monospaced))
                    .foregroundStyle(syntax.typeName)
                    .padding(.horizontal, isHybrid ? 1 : 4)
                    .padding(.vertical, isHybrid ? 0 : 1.5)
                    .background {
                        if !isHybrid {
                            RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                .fill(palette.linen.opacity(palette.isDark ? 0.50 : 0.65))
                        }
                    }

            case .literal:
                Text(text)
                    .font(.system(size: codeSize, weight: .medium, design: .monospaced))
                    .foregroundStyle(syntax.literal)

            case .operatorToken:
                Text(text)
                    .font(.system(size: codeSize, weight: .medium, design: .monospaced))
                    .foregroundStyle(syntax.operator)
                    .padding(.horizontal, isHybrid ? 1 : 2.5)

            case .comment:
                Text(text)
                    .font(EditorialFonts.scaledCodeCaption(context.fontScale))
                    .foregroundStyle(palette.codeMuted)

            case .ident:
                Text(text)
                    .font(.system(size: codeSize, weight: .regular, design: .monospaced))
                    .foregroundStyle(syntax.ink)
            }
        }
    }
}

// MARK: - Tier 1.5: Brilliant.org Active Prediction Deck ("Play First, Predict, Then Explain")

private struct ReductionPredictionDeck: View, Equatable {
    let variantId: String
    let step: PreparedReductionStep
    let totalPredictableSteps: Int
    let wrongOptionIds: Set<String>
    let shakeTriggerByOptionId: [String: Int]
    let activeMisconceptionHint: String?
    let isSolved: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let reduceMotion: Bool
    let legibilityWeight: LegibilityWeight?
    let onPickOption: (PreparedPredictionOption) -> Void
    let onAdvanceNext: () -> Void

    @State private var showVerificationLottie: Bool = false
    @State private var verificationLottieId: Int = 0
    @State private var verificationDismissTask: Task<Void, Never>? = nil

    private static let optionLabels = ["A", "B", "C"]

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.variantId == rhs.variantId
            && lhs.step == rhs.step
            && lhs.totalPredictableSteps == rhs.totalPredictableSteps
            && lhs.wrongOptionIds == rhs.wrongOptionIds
            && lhs.shakeTriggerByOptionId == rhs.shakeTriggerByOptionId
            && lhs.activeMisconceptionHint == rhs.activeMisconceptionHint
            && lhs.isSolved == rhs.isSolved
            && lhs.palette == rhs.palette
            && lhs.fontScale == rhs.fontScale
            && lhs.reduceMotion == rhs.reduceMotion
            && lhs.legibilityWeight == rhs.legibilityWeight
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Crisp Brilliant prompt header
            HStack(alignment: .center, spacing: 8) {
                Image(systemName: isSolved ? "checkmark.seal.fill" : "sparkles")
                    .font(EditorialFonts.scaled(14, weight: .semibold, scale: fontScale))
                    .foregroundStyle(isSolved ? palette.jade : palette.accent)
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.bounce.byLayer, value: isSolved)
                    .symbolEffectsRemoved(reduceMotion)
                    .accessibilityHidden(true)

                Text("下一步会规约为什么？")
                    .font(EditorialFonts.scaled(
                        16,
                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                        scale: fontScale
                    ))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.88)

                Spacer(minLength: 0)
            }

            // 3 Deterministic, Tactile Candidate Expression Cards (100% Touch-First — Zero Keycaps)
            VStack(alignment: .leading, spacing: 9) {
                ForEach(Array(step.predictionOptions.enumerated()), id: \.element.id) { idx, option in
                    let isWrong = wrongOptionIds.contains(option.id)
                    let isCorrectRevealed = isSolved && option.isCorrect
                    let shakeTrigger = shakeTriggerByOptionId[option.id] ?? 0
                    let badgeText = Self.optionLabels[safe: idx] ?? "\(idx + 1)"

                    let fillSurface: Color = {
                        if isCorrectRevealed { return palette.jadeTint }
                        if isWrong { return palette.vermilionTint }
                        return palette.folio
                    }()

                    let borderColor: Color = {
                        if isCorrectRevealed { return palette.jade.opacity(0.70) }
                        if isWrong { return palette.vermilion.opacity(0.60) }
                        return palette.isHighContrast ? palette.structuralRule : palette.hairline
                    }()

                    let badgeBg: Color = {
                        if isCorrectRevealed { return palette.jade }
                        if isWrong { return palette.vermilion }
                        return palette.linen
                    }()

                    let badgeFg: Color = (isCorrectRevealed || isWrong) ? palette.accentForeground : palette.secondaryInk

                    Button {
                        onPickOption(option)
                    } label: {
                        HStack(alignment: .center, spacing: 12) {
                            Group {
                                if isCorrectRevealed {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 12, weight: .bold))
                                } else if isWrong {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 11.5, weight: .bold))
                                } else {
                                    Text(badgeText)
                                        .font(EditorialFonts.scaledCode(12.5, weight: .semibold, scale: fontScale))
                                }
                            }
                            .foregroundStyle(badgeFg)
                            .frame(width: max(26, round(26 * fontScale.scaleMultiplier)), height: max(26, round(26 * fontScale.scaleMultiplier)))
                            .background(
                                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                    .fill(badgeBg)
                            )
                            .accessibilityHidden(true)

                            Text(option.attributed())
                                .font(EditorialFonts.scaledCode(14.5, weight: isCorrectRevealed ? .semibold : .regular, scale: fontScale))
                                .lineSpacing(4 * fontScale.codeScaleMultiplier)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)

                            if isCorrectRevealed {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(EditorialFonts.scaled(18, weight: .semibold, scale: fontScale))
                                    .foregroundStyle(palette.jade)
                                    .symbolEffect(.bounce.byLayer, value: isCorrectRevealed)
                                    .symbolEffectsRemoved(reduceMotion)
                                    .transition(.scale(scale: 0.65).combined(with: .opacity))
                                    .accessibilityHidden(true)
                            } else if isWrong {
                                Text("再想想")
                                    .font(EditorialFonts.scaled(12, weight: .medium, scale: fontScale))
                                    .foregroundStyle(palette.vermilion)
                                    .fixedSize(horizontal: true, vertical: false)
                                    .transition(.opacity)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .frame(minHeight: 52, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                                .fill(fillSurface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                                .strokeBorder(
                                    borderColor,
                                    lineWidth: (isCorrectRevealed || isWrong || palette.isHighContrast) ? 1.25 : 0.6
                                )
                        )
                        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
                        .contentShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
                        .animation(
                            EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                            value: isCorrectRevealed
                        )
                        .animation(
                            EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                            value: isWrong
                        )
                    }
                    .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.978, pressedOpacity: 0.88))
                    .hoverEffect(.highlight)
                    .disabled(isSolved)
                    .opacity(isSolved && !isCorrectRevealed ? 0.52 : 1.0)
                    .editorialShake(trigger: shakeTrigger, amplitude: 7)
                    .accessibilityLabel("候选项 \(badgeText)：\(option.expression)")
                    .accessibilityValue(isCorrectRevealed ? "预测正确" : (isWrong ? "暂不匹配，可重新选择" : "轻点预测"))
                }
            }
            .studioArchitecturalSettle("\(variantId)-predict-\(step.index)", offsetY: 6, animation: EditorialMotion.heroMorph)

            // Socratic Constructive Hint (revealed smoothly on wrong guess — encouraging, non-punitive!)
            EditorialFluidReveal(isExpanded: !wrongOptionIds.isEmpty && !isSolved) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Image(systemName: "lightbulb.max.fill")
                            .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                            .foregroundStyle(palette.accent)
                            .accessibilityHidden(true)
                        Text(step.rule)
                            .font(EditorialFonts.scaled(13.5, weight: .semibold, scale: fontScale))
                            .foregroundStyle(palette.accent)
                    }

                    if let cue = activeMisconceptionHint, !cue.isEmpty {
                        Text(cue)
                            .font(EditorialFonts.scaledFootnote(fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .lineSpacing(4 * fontScale.scaleMultiplier)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.leading, 17)
                .padding(.trailing, 14)
                .padding(.vertical, 11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .leading) {
                    Rectangle()
                        .fill(palette.accent)
                        .frame(width: 3)
                        .accessibilityHidden(true)
                }
                .background(palette.accentTint)
                .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
            }

            // Celebratory Jade Bar on Correct Guess (open left-rail architectural callout)
            EditorialFluidReveal(isExpanded: isSolved) {
                HStack(alignment: .center, spacing: 12) {
                    if showVerificationLottie && !reduceMotion {
                        StudioVerificationLottieBadge(size: 26, isPlaying: true)
                            .id(verificationLottieId)
                    } else {
                        Image(systemName: "checkmark.seal.fill")
                            .font(EditorialFonts.scaled(18, weight: .semibold, scale: fontScale))
                            .foregroundStyle(palette.jade)
                            .accessibilityHidden(true)
                    }

                    Text("预测准确 · \(step.rule)")
                        .font(EditorialFonts.scaled(14, weight: .semibold, scale: fontScale))
                        .foregroundStyle(palette.jade)
                        .lineLimit(2)

                    Spacer(minLength: 8)

                    Button {
                        onAdvanceNext()
                    } label: {
                        HStack(spacing: 4) {
                            Text("下一步")
                            Image(systemName: "arrow.right")
                                .accessibilityHidden(true)
                        }
                    }
                    .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
                    .fixedSize()
                }
                .padding(.leading, 17)
                .padding(.trailing, 14)
                .padding(.vertical, 11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .leading) {
                    Rectangle()
                        .fill(palette.jade)
                        .frame(width: 3)
                        .accessibilityHidden(true)
                }
                .background(palette.jadeTint.opacity(0.75))
                .clipShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
            }
        }
        .padding(.top, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .onChange(of: isSolved) { _, solved in
            if solved && !reduceMotion {
                verificationLottieId &+= 1
                showVerificationLottie = true
                verificationDismissTask?.cancel()
                verificationDismissTask = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 550_000_000)
                    guard !Task.isCancelled else { return }
                    showVerificationLottie = false
                    verificationDismissTask = nil
                }
            } else if !solved {
                verificationDismissTask?.cancel()
                verificationDismissTask = nil
                showVerificationLottie = false
            }
        }
        .onChange(of: step.index) { _, _ in
            verificationDismissTask?.cancel()
            verificationDismissTask = nil
            showVerificationLottie = false
        }
        .onDisappear {
            verificationDismissTask?.cancel()
            verificationDismissTask = nil
            showVerificationLottie = false
        }
    }
}

private struct ReductionPredictCompletionBanner: View {
    let variant: PreparedReductionVariant
    let totalVariants: Int
    let currentVariantIndex: Int
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let onReplay: () -> Void
    let onNextVariant: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                Image(systemName: "checkmark.circle.fill")
                    .font(EditorialFonts.scaled(20, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.jade)
                    .accessibilityHidden(true)

                Text("已推演至最终范式")
                    .font(EditorialFonts.scaledCardTitle(fontScale))
                    .foregroundStyle(palette.ink)

                Spacer(minLength: 8)
            }

            HStack(spacing: 10) {
                Button {
                    onReplay()
                } label: {
                    Label("重新推演", systemImage: "arrow.counterclockwise")
                }
                .buttonStyle(EditorialOutlineButtonStyle(compact: true))

                if let onNextVariant, totalVariants > 1 {
                    Button {
                        onNextVariant()
                    } label: {
                        HStack(spacing: 5) {
                            Text("切换对比变体 (\(currentVariantIndex + 1)/\(totalVariants))")
                            Image(systemName: "arrow.right")
                                .accessibilityHidden(true)
                        }
                    }
                    .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
                }

                Spacer(minLength: 0)
            }
        }
        .padding(.leading, 19)
        .padding(.trailing, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(palette.jade)
                .frame(width: 3)
                .accessibilityHidden(true)
        }
        .background(palette.jadeTint.opacity(0.65), in: RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
    }
}

// MARK: - Tier 2A: GPU-Scaled Progress Scrubber (Zero GeometryReader)

private struct ReductionProgressScrubber: View, Equatable {
    let variantId: String
    let steps: [PreparedReductionStep]
    let currentIndex: Int
    let hideRuleSpoiler: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let reduceMotion: Bool
    let onJump: (Int) -> Void
    let onScrub: (Int) -> Void

    @State private var trackWidth: CGFloat = 1
    @State private var lastScrubbedIndex: Int = -1

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.variantId == rhs.variantId
            && lhs.currentIndex == rhs.currentIndex
            && lhs.hideRuleSpoiler == rhs.hideRuleSpoiler
            && lhs.palette == rhs.palette
            && lhs.fontScale == rhs.fontScale
            && lhs.reduceMotion == rhs.reduceMotion
            && lhs.steps.count == rhs.steps.count
    }

    private var isAtLastStep: Bool {
        steps.isEmpty || currentIndex >= steps.count - 1
    }

    var body: some View {
        let count = max(steps.count, 1)

        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                ForEach(steps) { step in
                    let isCurrent = step.index == currentIndex
                    let isCompleted = step.index < currentIndex
                    let barColor: Color = {
                        if isCurrent {
                            return step.isFinalStep ? palette.jade : palette.accent
                        }
                        if isCompleted {
                            return palette.accent.opacity(0.46)
                        }
                        return palette.linen
                    }()

                    ZStack {
                        Capsule()
                            .fill(barColor)
                            .frame(maxWidth: .infinity)
                            .frame(height: 6)
                            .scaleEffect(x: 1.0, y: isCurrent ? 1.18 : 0.72, anchor: .center)

                        Capsule()
                            .strokeBorder(barColor.opacity(0.35), lineWidth: 1.5)
                            .frame(maxWidth: .infinity)
                            .frame(height: 11)
                            .scaleEffect(
                                x: (reduceMotion || isCurrent) ? 1.0 : 0.94,
                                y: (reduceMotion || isCurrent) ? 1.0 : 0.72,
                                anchor: .center
                            )
                            .opacity(isCurrent ? 1.0 : 0.0)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                    .frame(height: EditorialMetrics.minTapTarget)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            onJump(step.index)
                        }
                        .accessibilityAddTraits(isCurrent ? [.isButton, .isSelected] : [.isButton])
                        .accessibilityLabel(
                            hideRuleSpoiler && step.index >= currentIndex
                                ? "跳转至第 \(step.index + 1) 步"
                                : "跳转至第 \(step.index + 1) 步：\(step.rule)"
                        )
                }
            }
            .animation(EditorialMotion.resolve(ReductionChoreography.stepMorph, reduceMotion: reduceMotion), value: currentIndex)
            .onGeometryChange(for: CGFloat.self) { proxy in
                max(proxy.size.width, 1)
            } action: { width in
                trackWidth = width
            }
            .gesture(
                DragGesture(minimumDistance: 6)
                    .onChanged { value in
                        let ratio = min(max(value.location.x / max(trackWidth, 1), 0), 0.9999)
                        let target = min(max(Int(ratio * CGFloat(count)), 0), count - 1)
                        if target != lastScrubbedIndex {
                            lastScrubbedIndex = target
                            onScrub(target)
                        }
                    }
                    .onEnded { _ in
                        lastScrubbedIndex = -1
                    }
            )
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment:
                    if currentIndex < count - 1 { onJump(currentIndex + 1) }
                case .decrement:
                    if currentIndex > 0 { onJump(currentIndex - 1) }
                @unknown default:
                    break
                }
            }

            HStack(alignment: .firstTextBaseline) {
                Text("\(currentIndex + 1) / \(count)")
                    .font(EditorialFonts.scaledCode(12.5, weight: .semibold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(isAtLastStep ? palette.verified : palette.mutedInk)
                    .contentTransition(.numericText())
                    .animation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion), value: currentIndex)
                    .accessibilityLabel("当前第 \(currentIndex + 1) 步，共 \(count) 步")

                Spacer(minLength: 8)
            }
        }
    }
}

// MARK: - Tier 2B: Single-Row Native Transport Bar (NEVER Wraps Text!)

private struct ReductionTransportBar: View, Equatable {
    let isAtFirstStep: Bool
    let isAtLastStep: Bool
    let isAutoPlaying: Bool
    let isPredictMode: Bool
    let playbackSpeed: PlaybackSpeed
    let compact: Bool
    var isCompactPhoneLayout: Bool = false
    let showButtonTitles: Bool
    let palette: EditorialPalette
    let reduceMotion: Bool
    let onReset: () -> Void
    let onPrevious: () -> Void
    let onTogglePlay: () -> Void
    let onNext: () -> Void
    let onSelectSpeed: (PlaybackSpeed) -> Void

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.isAtFirstStep == rhs.isAtFirstStep
            && lhs.isAtLastStep == rhs.isAtLastStep
            && lhs.isAutoPlaying == rhs.isAutoPlaying
            && lhs.isPredictMode == rhs.isPredictMode
            && lhs.playbackSpeed == rhs.playbackSpeed
            && lhs.compact == rhs.compact
            && lhs.isCompactPhoneLayout == rhs.isCompactPhoneLayout
            && lhs.showButtonTitles == rhs.showButtonTitles
            && lhs.palette == rhs.palette
            && lhs.reduceMotion == rhs.reduceMotion
    }

    var body: some View {
        if isCompactPhoneLayout {
            compactPhoneTransportRow
        } else {
            regularTransportRow
        }
    }

    /// Compact iPhone transport dock: fits cleanly inside <= 350pt with ZERO `.fixedSize()` overflow
    /// and every single control >= 44×44pt (`[↺ 44]` `[‹ 44]` `[▶ 自动演进 flex]` `[› 44]` `[1x 44]`).
    private var compactPhoneTransportRow: some View {
        HStack(spacing: 8) {
            // [↺ 44pt] Reset
            compactSquareIconButton(
                systemName: "arrow.counterclockwise",
                isDisabled: isAtFirstStep && !isAutoPlaying,
                accessibilityLabel: "重置到第 1 步",
                action: onReset
            )

            // [‹ 44pt] Previous
            compactSquareIconButton(
                systemName: "chevron.left",
                isDisabled: isAtFirstStep,
                accessibilityLabel: "上一步",
                action: onPrevious
            )

            if !isPredictMode {
                // [▶ 自动演进 / 暂停] Flexible primary Duolingo 2.5D tactile pill
                Button(action: onTogglePlay) {
                    HStack(spacing: 6) {
                        Image(systemName: isAutoPlaying ? "pause.fill" : "play.fill")
                            .font(.subheadline.weight(.bold))
                            .contentTransition(.symbolEffect(.replace))
                            .symbolEffect(.bounce, value: isAutoPlaying)
                            .symbolEffectsRemoved(reduceMotion)
                            .accessibilityHidden(true)
                        Text(isAutoPlaying ? "暂停" : "自动演进")
                            .font(.subheadline.weight(.bold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.82)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(DuolingoTactileButtonStyle(kind: .reduction, cornerRadius: 12, lipHeight: 3, compact: true))
                .frame(maxWidth: .infinity)
                .accessibilityLabel(isAutoPlaying ? "暂停自动演进" : "开始自动演进")
            } else {
                Spacer(minLength: 4)
            }

            // [› 44pt] Next / Skip
            compactSquareIconButton(
                systemName: "chevron.right",
                isDisabled: isAtLastStep,
                accessibilityLabel: isPredictMode ? "跳过本步直接查看下一步" : "下一步",
                action: onNext
            )

            if !isPredictMode {
                // [1x 44pt] Compact Speed Menu
                Menu {
                    ForEach(PlaybackSpeed.allCases) { speed in
                        Button {
                            onSelectSpeed(speed)
                        } label: {
                            if playbackSpeed == speed {
                                Label(speed.menuTitle, systemImage: "checkmark")
                            } else {
                                Text(speed.menuTitle)
                            }
                        }
                    }
                } label: {
                    Text(playbackSpeed.label)
                        .font(EditorialFonts.monoNumeral)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.secondaryInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                        .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(palette.folio)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(
                                    palette.isHighContrast ? palette.structuralRule : palette.hairline,
                                    lineWidth: palette.isHighContrast ? 1.25 : 0.75
                                )
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.96, pressedOpacity: 0.88))
                .accessibilityLabel("演进倍速：\(playbackSpeed.label)")
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func compactSquareIconButton(
        systemName: String,
        isDisabled: Bool,
        accessibilityLabel: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(palette.ink)
                .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(palette.folio)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(
                            palette.isHighContrast ? palette.structuralRule : palette.hairline,
                            lineWidth: palette.isHighContrast ? 1.25 : 0.75
                        )
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.95, pressedOpacity: 0.86))
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.40 : 1.0)
        .accessibilityLabel(accessibilityLabel)
    }

    private var regularTransportRow: some View {
        HStack(spacing: compact ? 8 : 10) {
            // Reset
            StudioResetButton(
                isDisabled: isAtFirstStep && !isAutoPlaying,
                reduceMotion: reduceMotion,
                accessibilityLabel: "重置到第 1 步",
                action: onReset
            )
            .fixedSize()

            // Previous
            Button(action: onPrevious) {
                HStack(spacing: 5) {
                    Image(systemName: "chevron.left")
                        .font(.caption.weight(.semibold))
                        .accessibilityHidden(true)
                    if showButtonTitles {
                        Text("上一步")
                            .lineLimit(1)
                    }
                }
                .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: compact))
            .fixedSize()
            .disabled(isAtFirstStep)
            .opacity(isAtFirstStep ? 0.42 : 1.0)
            .accessibilityLabel("上一步")

            if !isPredictMode {
                // Prominent Play / Pause (Observe mode only — never spoils predictions!)
                Button(action: onTogglePlay) {
                    HStack(spacing: 6) {
                        Image(systemName: isAutoPlaying ? "pause.fill" : "play.fill")
                            .font(.caption.weight(.semibold))
                            .contentTransition(.symbolEffect(.replace))
                            .symbolEffect(.bounce, value: isAutoPlaying)
                            .symbolEffectsRemoved(reduceMotion)
                            .accessibilityHidden(true)
                        Text(isAutoPlaying ? "暂停" : "自动演进")
                            .contentTransition(.opacity)
                            .animation(
                                EditorialMotion.resolve(EditorialMotion.tactilePress, reduceMotion: reduceMotion),
                                value: isAutoPlaying
                            )
                            .lineLimit(1)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(EditorialPrimaryButtonStyle(compact: compact))
                .fixedSize()
                .accessibilityLabel(isAutoPlaying ? "暂停自动演进" : "开始自动演进")
            }

            // Next / Skip
            Button(action: onNext) {
                HStack(spacing: 5) {
                    if showButtonTitles {
                        Text(isPredictMode ? "跳过本步" : "下一步")
                            .lineLimit(1)
                    }
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .accessibilityHidden(true)
                }
                .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: compact))
            .fixedSize()
            .disabled(isAtLastStep)
            .opacity(isAtLastStep ? 0.42 : 1.0)
            .accessibilityLabel(isPredictMode ? "跳过本步直接查看下一步" : "下一步")

            Spacer(minLength: 8)

            if !isPredictMode {
                // Compact native Speed Menu (>= 44pt touch target, aligned with transport controls)
                Menu {
                    ForEach(PlaybackSpeed.allCases) { speed in
                        Button {
                            onSelectSpeed(speed)
                        } label: {
                            if playbackSpeed == speed {
                                Label(speed.menuTitle, systemImage: "checkmark")
                            } else {
                                Text(speed.menuTitle)
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "gauge.with.needle")
                            .font(.caption.weight(.semibold))
                            .symbolEffect(.bounce, value: playbackSpeed)
                            .symbolEffectsRemoved(reduceMotion)
                            .accessibilityHidden(true)
                        Text(playbackSpeed.label)
                            .font(EditorialFonts.monoNumeral)
                            .fontWeight(.semibold)
                            .contentTransition(.numericText())
                            .animation(
                                EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                                value: playbackSpeed
                            )
                            .lineLimit(1)
                    }
                    .foregroundStyle(palette.secondaryInk)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .frame(minHeight: compact ? 36 : EditorialMetrics.minTapTarget)
                    .background(palette.folio, in: Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
                    )
                    .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                    .fixedSize(horizontal: true, vertical: false)
                    .contentShape(Rectangle())
                }
                .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.96, pressedOpacity: 0.88))
                .hoverEffect(.highlight)
                .accessibilityLabel("演进倍速：\(playbackSpeed.label)")
            }
        }
    }
}

// MARK: - Tier 3A: Open Hairline-Ruled Step Insight Section (Zero Boxed Carditis)

private struct ReductionStepInsightPanel: View, Equatable {
    let step: PreparedReductionStep
    let variantSummary: String
    let compact: Bool
    let hideSpoiler: Bool
    let showTopDivider: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.step == rhs.step
            && lhs.variantSummary == rhs.variantSummary
            && lhs.compact == rhs.compact
            && lhs.hideSpoiler == rhs.hideSpoiler
            && lhs.showTopDivider == rhs.showTopDivider
            && lhs.palette == rhs.palette
            && lhs.fontScale == rhs.fontScale
            && lhs.legibilityWeight == rhs.legibilityWeight
    }

    var body: some View {
        let style = step.presentation

        VStack(alignment: .leading, spacing: 14) {
            if showTopDivider {
                HairlineDivider()
            }

            if hideSpoiler {
                // Spoiler-free active learning state directly on open studio canvas
                HStack(spacing: 8) {
                    Image(systemName: "eye.slash")
                        .font(EditorialFonts.scaled(14, weight: .semibold, scale: fontScale))
                        .foregroundStyle(palette.accent)
                        .accessibilityHidden(true)
                    Text("预测后揭晓解析")
                        .font(EditorialFonts.scaled(
                            15,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        ))
                        .foregroundStyle(palette.secondaryInk)
                }
                .padding(.vertical, 2)
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                // Open architectural Step Insight section directly on canvas (zero boxed card!)
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .center, spacing: 8) {
                        Circle()
                            .fill(style.accentColor(in: palette))
                            .frame(width: 6.5, height: 6.5)
                            .accessibilityHidden(true)

                        EditorialInlineText(
                            step.rule,
                            font: EditorialFonts.scaled(
                                16.5,
                                weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                scale: fontScale
                            ),
                            color: palette.ink,
                            codePointSize: 14,
                            lineSpacing: 2,
                            lineLimit: 2,
                            showCodeBackground: false
                        )

                        Spacer(minLength: 0)
                    }

                    EditorialInlineText(
                        step.explanation,
                        font: EditorialFonts.bodyProse,
                        color: palette.secondaryInk,
                        codePointSize: 14.5,
                        lineSpacing: 6.5
                    )
                    .fixedSize(horizontal: false, vertical: true)

                    if let heapNote = step.trimmedHeapNote {
                        let accent = style.accentColor(in: palette)
                        let tint = style.tintColor(in: palette)

                        // Quiet open left-rail architectural callout (overlay rail guarantees 0 vertical stretch)
                        HStack(alignment: .firstTextBaseline, spacing: 7) {
                            Image(systemName: "memorychip")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(accent)
                                .accessibilityHidden(true)

                            EditorialInlineText(
                                heapNote,
                                font: EditorialFonts.scaledCode(13, scale: fontScale),
                                color: palette.ink,
                                codePointSize: 13,
                                lineSpacing: 4,
                                showCodeBackground: false
                            )
                            .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.leading, 14.5)
                        .padding(.trailing, 10)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .overlay(alignment: .leading) {
                            Capsule(style: .continuous)
                                .fill(accent)
                                .frame(width: 2.5)
                                .padding(.vertical, 2)
                                .accessibilityHidden(true)
                        }
                        .background(
                            RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                .fill(tint.opacity(palette.isDark ? 0.36 : 0.45))
                        )
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("堆与求值状态：\(heapNote)")
                    }
                }
                .studioArchitecturalSettle("\(step.index)-\(hideSpoiler)", offsetY: 5, animation: ReductionChoreography.stepMorph)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            // Calm variant focus summary below (open hairline-ruled, studio mode only)
            if !compact && !variantSummary.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    HairlineDivider()

                    EditorialInlineText(
                        variantSummary,
                        font: EditorialFonts.captionProse,
                        color: palette.secondaryInk,
                        codePointSize: 13.5,
                        lineSpacing: 5
                    )
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Tier 3B: Open Hairline-Ruled Interactive Equational Proof Ledger (Zero Boxed Carditis)

private struct ReductionProofLedger: View, Equatable {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let variantId: String
    let steps: [PreparedReductionStep]
    let currentIndex: Int
    let isPredictMode: Bool
    let revealedMaxIndex: Int
    let showTopDivider: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?
    let onSelectStep: (Int) -> Void

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.variantId == rhs.variantId
            && lhs.steps.count == rhs.steps.count
            && lhs.currentIndex == rhs.currentIndex
            && lhs.isPredictMode == rhs.isPredictMode
            && lhs.revealedMaxIndex == rhs.revealedMaxIndex
            && lhs.showTopDivider == rhs.showTopDivider
            && lhs.palette == rhs.palette
            && lhs.fontScale == rhs.fontScale
            && lhs.legibilityWeight == rhs.legibilityWeight
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if showTopDivider {
                HairlineDivider()
            }

            Text("等式推导记录")
                .font(EditorialFonts.scaled(
                    15.5,
                    weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                    scale: fontScale
                ))
                .foregroundStyle(palette.ink)

            // Small deterministic step list (5–15 rows): plain `VStack` + `.fixedSize(horizontal: false, vertical: true)`
            // avoids iPadOS 17 `LazyVStack`-inside-`HStack`-inside-`ScrollView` repeated size re-probing.
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(steps.enumerated()), id: \.element.id) { idx, step in
                    let isMasked = isPredictMode && step.index > revealedMaxIndex

                    ReductionLedgerRow(
                        step: step,
                        isCurrent: step.index == currentIndex,
                        isVisited: step.index < currentIndex,
                        isMasked: isMasked,
                        palette: palette,
                        fontScale: fontScale,
                        reduceMotion: reduceMotion,
                        onSelect: { onSelectStep(step.index) }
                    )
                    .equatable()

                    if idx < steps.count - 1 {
                        HairlineDivider()
                            .opacity(0.45)
                    }
                }
            }
            .padding(4)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .fill(palette.folio)
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.1 : 0.5)
            )
            .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct ReductionLedgerRow: View, Equatable {
    let step: PreparedReductionStep
    let isCurrent: Bool
    let isVisited: Bool
    let isMasked: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let reduceMotion: Bool
    let onSelect: () -> Void

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.step == rhs.step
            && lhs.isCurrent == rhs.isCurrent
            && lhs.isVisited == rhs.isVisited
            && lhs.isMasked == rhs.isMasked
            && lhs.palette == rhs.palette
            && lhs.fontScale == rhs.fontScale
            && lhs.reduceMotion == rhs.reduceMotion
    }

    var body: some View {
        let indicatorColor = step.isFinalStep ? palette.verified : palette.accent

        Button(action: onSelect) {
            HStack(alignment: .top, spacing: 10) {
                // Crisp 3pt pure-GPU active indicator rail synced with step metamorphosis spring
                Capsule()
                    .fill(indicatorColor)
                    .scaleEffect(y: (!reduceMotion && !isCurrent) ? 0.26 : 1.0, anchor: .center)
                    .opacity(isCurrent ? 1.0 : 0.0)
                    .animation(EditorialMotion.resolve(ReductionChoreography.stepMorph, reduceMotion: reduceMotion), value: isCurrent)
                    .frame(width: 3, height: 22)
                    .padding(.top, 1)
                    .accessibilityHidden(true)

                Text(step.stepNumberLabel)
                    .font(EditorialFonts.scaledCode(12.5, weight: isCurrent ? .semibold : .regular, scale: fontScale).monospacedDigit())
                    .foregroundStyle(isCurrent ? indicatorColor : (isVisited ? palette.secondaryInk : palette.mutedInk))
                    .frame(width: max(22, fontScale.scaledCodePoints(22)), alignment: .leading)
                    .padding(.top, 1)

                if isMasked {
                    HStack(spacing: 6) {
                        Image(systemName: "lock.fill")
                            .font(.caption2)
                            .foregroundStyle(palette.mutedInk)
                            .accessibilityHidden(true)
                        Text("待预测")
                            .font(EditorialFonts.scaledFootnote(fontScale))
                            .foregroundStyle(palette.mutedInk)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 2)
                    .transition(.opacity)
                } else {
                    VStack(alignment: .leading, spacing: 3.5) {
                        composedExpressionText
                            .font(EditorialFonts.scaledCode(13, scale: fontScale))
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)

                        Text(step.rule)
                            .font(EditorialFonts.scaled(11.5, scale: fontScale))
                            .foregroundStyle(isCurrent ? palette.secondaryInk : palette.mutedInk)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 4)))
                }
            }
            .animation(
                EditorialMotion.resolve(EditorialMotion.heroMorph, reduceMotion: reduceMotion),
                value: isMasked
            )
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .frame(minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(palette.tintedSelectionFill)
                    .scaleEffect(x: (!reduceMotion && !isCurrent) ? 0.985 : 1.0, y: 1.0, anchor: .leading)
                    .opacity(isCurrent ? 1.0 : 0.0)
                    .animation(EditorialMotion.resolve(ReductionChoreography.stepMorph, reduceMotion: reduceMotion), value: isCurrent)
            }
            .contentShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
        }
        .buttonStyle(StudioSidebarRowButtonStyle(reduceMotion: reduceMotion))
        .hoverEffect(.highlight)
        .disabled(isMasked)
        .opacity(isMasked ? 0.65 : 1.0)
        .accessibilityLabel(
            isMasked
                ? "第 \(step.index + 1) 步，尚未解锁"
                : "第 \(step.index + 1) 步，\(step.rule)，表达式 \(step.fullExpression)"
        )
        .accessibilityAddTraits(isCurrent ? [.isButton, .isSelected] : [.isButton])
    }

    private var composedExpressionText: Text {
        let baseColor = isCurrent ? palette.ink : palette.secondaryInk
        let highlightColor: Color = {
            if step.isFinalStep { return palette.jade }
            if isCurrent { return palette.vermilion }
            return palette.ink
        }()
        return Text(step.before).foregroundStyle(baseColor)
            + Text(step.redex).foregroundStyle(highlightColor).bold()
            + Text(step.after).foregroundStyle(baseColor)
    }
}

// MARK: - Rule Kind Semantic Presentation (Strict 2+1 Studio Palette)

private struct RuleKindPresentation: Equatable, Sendable {
    let semanticBadgeTitle: String
    let badgeTone: EditorialBadgeTone
    let systemImage: String
    private let normalizedKind: String
    private let isFinalStep: Bool

    init(kind: String, isFinalStep: Bool) {
        self.normalizedKind = kind.lowercased()
        self.isFinalStep = isFinalStep

        // Final Normal Form strictly uses Muted Sage (.verified)
        if isFinalStep && (self.normalizedKind == "normal" || self.normalizedKind == "nf" || self.normalizedKind == "share") {
            self.semanticBadgeTitle = "已达范式"
            self.badgeTone = .verified
            self.systemImage = "checkmark.seal"
            return
        }

        switch self.normalizedKind {
        // Muted Rose-Terracotta strictly for Thunk / space-leak allocation warnings
        case "thunk":
            self.semanticBadgeTitle = "Thunk 挂起"
            self.badgeTone = .warn
            self.systemImage = "tray.full"

        // Signature Indigo strictly for key algebraic & strictness rules
        case "whnf", "strict":
            self.semanticBadgeTitle = "弱头范式"
            self.badgeTone = .accent
            self.systemImage = "bolt.fill"
        case "shortcircuit":
            self.semanticBadgeTitle = "短路求值"
            self.badgeTone = .accent
            self.systemImage = "scissors"
        case "law":
            self.semanticBadgeTitle = "代数定律"
            self.badgeTone = .accent
            self.systemImage = "equal.circle"

        // Calm Neutral Ink/Slate for standard structural reduction steps
        case "share":
            self.semanticBadgeTitle = "共享覆写"
            self.badgeTone = .neutral
            self.systemImage = "arrow.triangle.merge"
        case "beta":
            self.semanticBadgeTitle = "β-归约"
            self.badgeTone = .neutral
            self.systemImage = "function"
        case "eta":
            self.semanticBadgeTitle = "η-归约"
            self.badgeTone = .neutral
            self.systemImage = "equal"
        case "pattern":
            self.semanticBadgeTitle = "模式匹配"
            self.badgeTone = .neutral
            self.systemImage = "square.grid.2x2"
        case "desugar":
            self.semanticBadgeTitle = "语法去糖"
            self.badgeTone = .neutral
            self.systemImage = "wand.and.stars"
        case "fix", "corecursion":
            self.semanticBadgeTitle = "不动点展开"
            self.badgeTone = .neutral
            self.systemImage = "infinity"

        // Muted Sage strictly for Normal Form
        case "normal", "nf":
            self.semanticBadgeTitle = "已达范式"
            self.badgeTone = .verified
            self.systemImage = "checkmark.seal"

        default:
            self.semanticBadgeTitle = isFinalStep ? "已达范式" : "等式归约"
            self.badgeTone = isFinalStep ? .verified : .neutral
            self.systemImage = isFinalStep ? "checkmark.seal" : "arrow.right.circle"
        }
    }

    /// Strict 2+1 redex underline color: Muted Rose-Terracotta for active redex, Muted Sage for Normal Form.
    func redexColor(in palette: EditorialPalette) -> Color {
        isFinalStep ? palette.jade : palette.vermilion
    }

    /// Strict 2+1 semantic rule color: Neutral slate for structural rules, Indigo for algebraic focus,
    /// Rose-Terracotta for thunk allocation warnings, and Sage for Normal Form.
    func accentColor(in palette: EditorialPalette) -> Color {
        switch badgeTone {
        case .warn, .fault: return palette.vermilion
        case .verified: return palette.jade
        case .accent: return palette.accent
        case .neutral: return palette.secondaryInk
        }
    }

    func tintColor(in palette: EditorialPalette) -> Color {
        switch badgeTone {
        case .warn, .fault: return palette.vermilionTint
        case .verified: return palette.jadeTint
        case .accent: return palette.accentTint
        case .neutral: return palette.linen
        }
    }
}

// MARK: - Safe Collection Subscript Helper

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
