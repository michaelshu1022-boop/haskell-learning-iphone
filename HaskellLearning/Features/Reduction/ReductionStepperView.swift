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

    @Environment(AppStateStore.self) private var store: AppStateStore?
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

    // Compact Duolingo × Craft streamlined UX & unified celebration state
    @State private var isCompactDetailsExpanded: Bool = false
    @State private var dismissedNextStepCardScenarioId: String? = nil
    @State private var showCelebration: Bool = false
    @State private var celebrationKind: StudioCelebrationKind = .normalForm
    @State private var celebrationTitle: String = ""
    @State private var celebrationSubtitle: String? = nil
    @State private var celebratedNormalFormKey: String = ""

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

    /// True on compact iPhone (portrait & landscape) and Slide Over/Split View when this view owns viewport layout.
    /// Regular iPad (`horizontalSizeClass == .regular && verticalSizeClass == .regular`) stays 100% on the studio workbench.
    private var isCompactStreamlinedMode: Bool {
        !compact && ownsViewportLayout && (horizontalSizeClass == .compact || verticalSizeClass == .compact)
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
                    compactPortraitStickyDockLayout(
                        variant: variant,
                        step: step,
                        isPredictChallengeStep: isPredictChallengeStep,
                        hideContractumSpoiler: hideContractumSpoiler
                    )
                } else if isPhoneLandscapeWorkbench && ownsViewportLayout {
                    phoneLandscapeWorkbenchLayout(
                        variant: variant,
                        step: step,
                        isPredictChallengeStep: isPredictChallengeStep,
                        hideContractumSpoiler: hideContractumSpoiler
                    )
                } else if ownsViewportLayout {
                    narrowLandscapeFallbackLayout(
                        variant: variant,
                        step: step,
                        isPredictChallengeStep: isPredictChallengeStep,
                        hideContractumSpoiler: hideContractumSpoiler
                    )
                } else {
                    standardWorkbenchLayout(
                        variant: variant,
                        step: step,
                        isPredictChallengeStep: isPredictChallengeStep,
                        hideContractumSpoiler: hideContractumSpoiler
                    )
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
            await loadFallbackPreparedScenarioIfNeeded()
        }
        .onChange(of: scenario.id) { _, _ in
            handleScenarioChange()
        }
        .onChange(of: resetNonce) { _, _ in
            resetSteps(fireHaptics: false)
        }
        .onChange(of: currentStepIndex) { _, newValue in
            if newValue > revealedMaxStepIndex {
                revealedMaxStepIndex = newValue
            }
            if newValue == 0 {
                celebratedNormalFormKey = ""
            } else if let variant = activeVariant, let step = activeStep, step.isFinalStep {
                triggerNormalFormCelebrationIfNeeded(for: variant, step: step)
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
            prewarmReductionLottieAssets()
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
        .studioCelebrationOverlay(
            isPresented: $showCelebration,
            kind: celebrationKind,
            title: celebrationTitle,
            subtitle: celebrationSubtitle
        )
        .accessibilityElement(children: .contain)
    }

    // MARK: - Responsive Layout Orchestration Helpers

    /// Compact Portrait iPhone: Clean `VStack(spacing: 0)` stacking scrollable hero canvas strictly ABOVE
    /// the single-CTA Duolingo tactile dock (zero `.safeAreaInset` fighting `NavigationStack` / Tab Bar!).
    private func compactPortraitStickyDockLayout(
        variant: PreparedReductionVariant,
        step: PreparedReductionStep,
        isPredictChallengeStep: Bool,
        hideContractumSpoiler: Bool
    ) -> some View {
        VStack(spacing: 0) {
            ScrollViewReader { scrollProxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        compactStreamlinedHeader(variant: variant, isLandscape: false)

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

                        compactCollapsibleDetailsSection(
                            variant: variant,
                            step: step,
                            hideSpoiler: hideContractumSpoiler
                        )

                        if let bottomSupplementalContent {
                            bottomSupplementalContent
                        }

                        if onJumpToChapter != nil || onJumpToTypeclass != nil {
                            compactNextStepSection
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, viewportHorizontalPadding)
                    .padding(.top, 8)
                    .padding(.bottom, 34)
                    .id("reduction-detail-top")
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
                .onChange(of: scenario.id) { _, _ in
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        scrollProxy.scrollTo("reduction-detail-top", anchor: .top)
                    }
                }
            }

            compactSinglePrimaryDock(
                variant: variant,
                step: step,
                isPredictChallengeStep: isPredictChallengeStep,
                hideContractumSpoiler: hideContractumSpoiler,
                isLandscape: false
            )
            .fixedSize(horizontal: false, vertical: true)
            .zIndex(2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// iPhone Landscape 2-Column Workbench inside a strict `VStack(spacing: 0)`:
    /// Upper region has TWO independently scrollable columns (Hero Stage left | Insight & Ledger right),
    /// and the bottom is a compact always-pinned single-row tactile CTA bar strictly inside the visible frame above the Tab Bar.
    private func phoneLandscapeWorkbenchLayout(
        variant: PreparedReductionVariant,
        step: PreparedReductionStep,
        isPredictChallengeStep: Bool,
        hideContractumSpoiler: Bool
    ) -> some View {
        let leftWidth = stageColumnWidth
        let rightWidth = max(floor(effectiveCanvasWidth - leftWidth - 21), 240)

        return VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 20.5) {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 8) {
                        compactStreamlinedHeader(variant: variant, isLandscape: true)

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
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 6)
                    .padding(.bottom, 18)
                }
                .frame(width: leftWidth, alignment: .topLeading)
                .frame(maxHeight: .infinity, alignment: .top)
                .clipped()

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

                        if let bottomSupplementalContent {
                            bottomSupplementalContent
                        }

                        if onJumpToChapter != nil || onJumpToTypeclass != nil {
                            compactNextStepSection
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 6)
                    .padding(.bottom, 28)
                }
                .frame(width: rightWidth, alignment: .topLeading)
                .frame(maxHeight: .infinity, alignment: .top)
                .clipped()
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

            compactSinglePrimaryDock(
                variant: variant,
                step: step,
                isPredictChallengeStep: isPredictChallengeStep,
                hideContractumSpoiler: hideContractumSpoiler,
                isLandscape: true
            )
            .fixedSize(horizontal: false, vertical: true)
            .zIndex(2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    /// Narrow phone landscape (< 640pt) fallback: `VStack(spacing: 0)` with scrollable compact workspace
    /// above the always-pinned single-row tactile CTA bar.
    private func narrowLandscapeFallbackLayout(
        variant: PreparedReductionVariant,
        step: PreparedReductionStep,
        isPredictChallengeStep: Bool,
        hideContractumSpoiler: Bool
    ) -> some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    compactStreamlinedHeader(variant: variant, isLandscape: true)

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

                    compactCollapsibleDetailsSection(
                        variant: variant,
                        step: step,
                        hideSpoiler: hideContractumSpoiler
                    )

                    if let bottomSupplementalContent {
                        bottomSupplementalContent
                    }

                    if onJumpToChapter != nil || onJumpToTypeclass != nil {
                        compactNextStepSection
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, viewportHorizontalPadding)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()

            compactSinglePrimaryDock(
                variant: variant,
                step: step,
                isPredictChallengeStep: isPredictChallengeStep,
                hideContractumSpoiler: hideContractumSpoiler,
                isLandscape: true
            )
            .fixedSize(horizontal: false, vertical: true)
            .zIndex(2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Standard iPad & embedded compact workbench container.
    private func standardWorkbenchLayout(
        variant: PreparedReductionVariant,
        step: PreparedReductionStep,
        isPredictChallengeStep: Bool,
        hideContractumSpoiler: Bool
    ) -> some View {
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
                landscapeTwoColumnWorkbench(
                    variant: variant,
                    step: step,
                    isPredictChallengeStep: isPredictChallengeStep,
                    hideContractumSpoiler: hideContractumSpoiler
                )
            } else {
                flowingVerticalWorkbench(
                    variant: variant,
                    step: step,
                    isPredictChallengeStep: isPredictChallengeStep,
                    hideContractumSpoiler: hideContractumSpoiler
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// True Landscape 2-Column Studio Workbench (iPad 58%/42% | iPhone Landscape 52%/48%).
    /// Explicit column widths + `.fixedSize(horizontal: false, vertical: true)` prevent O(3^D)
    /// SwiftUI `StackLayout.sizeThatFits` flexibility re-probing across nested stacks.
    private func landscapeTwoColumnWorkbench(
        variant: PreparedReductionVariant,
        step: PreparedReductionStep,
        isPredictChallengeStep: Bool,
        hideContractumSpoiler: Bool
    ) -> some View {
        let columnGap: CGFloat = isPhoneLandscapeWorkbench ? 20.5 : 28.5
        let dividerOffset: CGFloat = isPhoneLandscapeWorkbench ? 10 : 14
        let rightColumnWidth = max(floor(effectiveCanvasWidth - stageColumnWidth - (isPhoneLandscapeWorkbench ? 21 : 29)), 240)

        return VStack(alignment: .leading, spacing: isPhoneLandscapeWorkbench ? 10 : 18) {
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
                    rightColumnInsightAndLedger(
                        variant: variant,
                        step: step,
                        hideContractumSpoiler: hideContractumSpoiler
                    )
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
    }

    /// Flowing Vertical Choreography (< 920pt or compact embedded mode).
    @ViewBuilder
    private func flowingVerticalWorkbench(
        variant: PreparedReductionVariant,
        step: PreparedReductionStep,
        isPredictChallengeStep: Bool,
        hideContractumSpoiler: Bool
    ) -> some View {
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

    @ViewBuilder
    private func rightColumnInsightAndLedger(
        variant: PreparedReductionVariant,
        step: PreparedReductionStep,
        hideContractumSpoiler: Bool
    ) -> some View {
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

    // MARK: - Lifecycle Helpers

    private func loadFallbackPreparedScenarioIfNeeded() async {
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

    private func handleScenarioChange() {
        stopAutoPlay()
        cancelAutoAdvance()
        if externalPrepared == nil {
            fallbackPrepared = PreparedReductionScenarioCache.cached(for: scenario.id)
        }
        selectedVariantIndex = 0
        currentStepIndex = 0
        stepDirection = 1
        revealedMaxStepIndex = 0
        celebratedNormalFormKey = ""
        isCompactDetailsExpanded = false
        dismissedNextStepCardScenarioId = nil
        resetPredictionStateForStep()
        onActiveVariantChange?(0)
        onCanResetChange?(false)
    }

    private func prewarmReductionLottieAssets() {
        for assetName in ["redex_tap_spark", "normal_form_seal_flourish", "verification_check_flourish"] {
            if LottieCache.shared.cachedAnimation(named: assetName) == nil {
                Task.detached(priority: .utility) {
                    _ = LottieCache.shared.animation(named: assetName)
                }
            }
        }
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
            onSelectFadingLevel: (compact || isCompactStreamlinedMode) ? nil : { level in
                selectFadingLevel(level)
            },
            onTapRedex: (!isPredictModeActive && !step.isFinalStep && !step.redex.isEmpty)
                ? { stepForwardFromRedexTap() }
                : nil
        )
        .equatable()
    }

    // MARK: - Compact Duolingo × Craft Streamlined Header, Collapsible Details & Single-CTA Dock

    /// Super-clean 1-line compact header: scenario number + title on left, crisp `"第 X / Y 步"` counter badge on right.
    /// Mode/variant/fading controls are tucked into the bottom `"⋯"` overflow menu (and CTA context menu).
    private func compactStreamlinedHeader(
        variant: PreparedReductionVariant,
        isLandscape: Bool
    ) -> some View {
        let totalSteps = max(steps.count, 1)
        let isFinal = activeStep?.isFinalStep ?? false

        return HStack(alignment: .center, spacing: 8) {
            Text(prepared?.num ?? scenario.num)
                .font(EditorialFonts.scaled(isLandscape ? 16 : 19, weight: .light, design: .serif, scale: fontScale).monospacedDigit())
                .foregroundStyle(palette.ink.opacity(palette.isDark ? 0.38 : 0.30))
                .fixedSize()

            Text(prepared?.title ?? scenario.title)
                .font(EditorialFonts.scaled(isLandscape ? 15.5 : 18.5, weight: .bold, design: .serif, scale: fontScale))
                .foregroundStyle(palette.ink)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)

            if isPredictModeActive {
                Text("预测")
                    .font(EditorialFonts.scaled(11, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.accent)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(palette.accentTint, in: Capsule())
                    .fixedSize()
            }

            Text("第 \(safeStepIndex + 1) / \(totalSteps) 步")
                .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale).monospacedDigit())
                .foregroundStyle(isFinal ? palette.jade : palette.secondaryInk)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(
                    Capsule()
                        .fill(isFinal ? palette.jadeTint : palette.linen)
                )
                .overlay(
                    Capsule()
                        .strokeBorder(
                            isFinal ? palette.jade.opacity(0.38) : palette.hairline,
                            lineWidth: 0.6
                        )
                )
                .contentTransition(.numericText())
                .fixedSize()
                .accessibilityLabel("当前第 \(safeStepIndex + 1) 步，共 \(totalSteps) 步")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Craft disclosure card housing `ReductionStepInsightPanel` & `ReductionProofLedger`, collapsed by default
    /// on compact so the Hero Expression occupies the top ~55% cleanly and step rhythm stays razor-focused.
    private func compactCollapsibleDetailsSection(
        variant: PreparedReductionVariant,
        step: PreparedReductionStep,
        hideSpoiler: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                StudioHaptics.selection()
                isCompactDetailsExpanded.toggle()
            } label: {
                HStack(alignment: .center, spacing: 10) {
                    Image(systemName: "text.book.closed")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.accent)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(isCompactDetailsExpanded ? "收起拆解笔记与步骤记录" : "为啥这一步这么变？展开拆解")
                            .font(EditorialFonts.scaled(14, weight: .semibold, scale: fontScale))
                            .foregroundStyle(palette.ink)
                            .lineLimit(1)

                        if !isCompactDetailsExpanded {
                            Text(hideSpoiler ? "猜完这一步，马上揭晓背后原因～" : "\(step.rule) · 共 \(steps.count) 步拆解")
                                .font(EditorialFonts.scaled(12, scale: fontScale))
                                .foregroundStyle(palette.secondaryInk)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    EditorialDisclosureChevron(isExpanded: isCompactDetailsExpanded, tint: palette.mutedInk)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .frame(minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isCompactDetailsExpanded ? "收起步骤解说与推导记录" : "查看步骤解说与推导记录")
            .accessibilityIdentifier("reduction_compact_details_toggle")

            EditorialFluidReveal(isExpanded: isCompactDetailsExpanded) {
                VStack(alignment: .leading, spacing: 16) {
                    ReductionStepInsightPanel(
                        step: step,
                        variantSummary: variant.summary,
                        compact: false,
                        hideSpoiler: hideSpoiler,
                        showTopDivider: true,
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
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 14)
            }
        }
        .craftTactileCard(palette: palette, cornerRadius: StudioRadius.md)
    }

    /// Compact single-CTA Duolingo tactile dock pinned cleanly above `CompactDuolingoTabBar`:
    /// thin step progress scrubber + `[‹ 44×44]` `[ONE Duolingo Tactile Primary CTA]` `[⋯ 44×44 Overflow Menu]`.
    private func compactSinglePrimaryDock(
        variant: PreparedReductionVariant,
        step: PreparedReductionStep,
        isPredictChallengeStep: Bool,
        hideContractumSpoiler: Bool,
        isLandscape: Bool
    ) -> some View {
        let isAtFirstStep = safeStepIndex == 0
        let isAtLastStep = steps.isEmpty || safeStepIndex >= steps.count - 1

        let primaryTitle: String = {
            if isAutoPlaying { return "自动拆解中 · 先停一下" }
            if isAtLastStep { return "拆到底啦！再来一轮" }
            if isPredictChallengeStep {
                return solvedCurrentStepInSession ? "猜对了！冲下一步" : "先偷看这一步"
            }
            return "拆这一步！"
        }()

        let primarySystemImage: String = {
            if isAutoPlaying { return "pause.fill" }
            if isAtLastStep { return "arrow.counterclockwise" }
            if isPredictChallengeStep {
                return solvedCurrentStepInSession ? "arrow.right" : "forward.fill"
            }
            return "bolt.fill"
        }()

        return VStack(alignment: .leading, spacing: isLandscape ? 3 : 4) {
            ReductionProgressScrubber(
                variantId: variant.id,
                steps: steps,
                currentIndex: safeStepIndex,
                hideRuleSpoiler: hideContractumSpoiler,
                palette: palette,
                fontScale: fontScale,
                reduceMotion: reduceMotion,
                showStepCounter: false,
                compactTrackHeight: isLandscape ? 16 : 20,
                onJump: { idx in
                    jumpToStep(idx, fromScrub: false)
                },
                onScrub: { idx in
                    jumpToStep(idx, fromScrub: true)
                }
            )
            .equatable()

            HStack(spacing: 10) {
                // Left: 44×44 Previous step button
                Button(action: stepBackward) {
                    Image(systemName: "chevron.left")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.ink)
                        .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
                        .background(
                            RoundedRectangle(cornerRadius: isLandscape ? 11 : 13, style: .continuous)
                                .fill(palette.folio)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: isLandscape ? 11 : 13, style: .continuous)
                                .strokeBorder(
                                    palette.isHighContrast ? palette.structuralRule : palette.hairline,
                                    lineWidth: palette.isHighContrast ? 1.25 : 0.75
                                )
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.95, pressedOpacity: 0.86))
                .disabled(isAtFirstStep)
                .opacity(isAtFirstStep ? 0.40 : 1.0)
                .accessibilityLabel("上一步")
                .accessibilityIdentifier("reduction_compact_prev")

                // Center: ONE prominent Duolingo Tactile Primary CTA (with long-press context menu)
                Button {
                    if isAutoPlaying {
                        toggleAutoPlay()
                    } else if isAtLastStep {
                        resetSteps(fireHaptics: true)
                    } else if isPredictChallengeStep {
                        if solvedCurrentStepInSession {
                            advanceAfterSolvedPrediction()
                        } else {
                            stepForward()
                        }
                    } else {
                        stepForwardFromRedexTap()
                    }
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: primarySystemImage)
                            .font(.subheadline.weight(.bold))
                            .contentTransition(.symbolEffect(.replace))
                            .symbolEffectsRemoved(reduceMotion)
                            .accessibilityHidden(true)

                        Text(primaryTitle)
                            .font(EditorialFonts.scaled(isLandscape ? 14 : 15, weight: .bold, scale: fontScale))
                            .lineLimit(1)
                            .minimumScaleFactor(0.84)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(
                    DuolingoTactileButtonStyle(
                        kind: .reduction,
                        cornerRadius: isLandscape ? 12 : 14,
                        lipHeight: 3,
                        compact: isLandscape
                    )
                )
                .frame(maxWidth: .infinity)
                .contextMenu {
                    compactSecondaryControlsMenuItems(variant: variant)
                }
                .accessibilityLabel(primaryTitle)
                .accessibilityIdentifier("reduction_compact_primary_cta")

                // Right: 44×44 Overflow Menu housing all secondary controls
                Menu {
                    compactSecondaryControlsMenuItems(variant: variant)
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.ink)
                        .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
                        .background(
                            RoundedRectangle(cornerRadius: isLandscape ? 11 : 13, style: .continuous)
                                .fill(palette.folio)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: isLandscape ? 11 : 13, style: .continuous)
                                .strokeBorder(
                                    palette.isHighContrast ? palette.structuralRule : palette.hairline,
                                    lineWidth: palette.isHighContrast ? 1.25 : 0.75
                                )
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.95, pressedOpacity: 0.86))
                .accessibilityLabel("更多归约选项")
                .accessibilityIdentifier("reduction_compact_overflow_menu")
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, viewportHorizontalPadding)
        .padding(.vertical, isLandscape ? 5 : 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.elevatedSurface)
        .overlay(alignment: .top) {
            HairlineDivider()
        }
    }

    @ViewBuilder
    private func compactSecondaryControlsMenuItems(variant: PreparedReductionVariant) -> some View {
        Section("玩法切换") {
            ForEach(ReductionInteractionMode.allCases) { mode in
                let isSelected = (mode == .predict) == isPredictModeActive
                Button {
                    setPredictMode(mode == .predict, fireHaptics: true)
                } label: {
                    if isSelected {
                        Label(mode.title, systemImage: "checkmark")
                    } else {
                        Text(mode.title)
                    }
                }
            }
        }

        Section("换个视角看") {
            ForEach(ReductFadingLevel.allCases) { level in
                Button {
                    StudioHaptics.selection()
                    selectFadingLevel(level)
                } label: {
                    if activeFadingLevel == level {
                        Label(level.title, systemImage: "checkmark")
                    } else {
                        Label(level.title, systemImage: level.systemImage)
                    }
                }
            }
        }

        let variants = prepared?.variants ?? []
        if variants.count > 1 {
            Section("换个版本对比") {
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
            }
        }

        Section("播放小工具") {
            if !isPredictModeActive {
                Button {
                    toggleAutoPlay()
                } label: {
                    Label(
                        isAutoPlaying ? "先停一下" : "自动帮我拆",
                        systemImage: isAutoPlaying ? "pause.fill" : "play.fill"
                    )
                }

                Menu {
                    ForEach(PlaybackSpeed.allCases) { speed in
                        Button {
                            selectPlaybackSpeed(speed)
                        } label: {
                            if playbackSpeed == speed {
                                Label(speed.menuTitle, systemImage: "checkmark")
                            } else {
                                Text(speed.menuTitle)
                            }
                        }
                    }
                } label: {
                    Label("拆解倍速（\(playbackSpeed.label)）", systemImage: "gauge.with.needle")
                }
            }

            Button {
                resetSteps(fireHaptics: true)
            } label: {
                Label("回到第 1 步", systemImage: "arrow.counterclockwise")
            }
            .disabled(safeStepIndex == 0 && !isAutoPlaying)
        }

        if onJumpToChapter != nil, let typeclassId = relatedTypeclassId, let onJumpToTypeclass {
            Section("顺路逛逛") {
                Button {
                    onJumpToTypeclass(typeclassId)
                } label: {
                    Label("去图谱看看 \(typeclassId)", systemImage: "point.3.connected.trianglepath.dotted")
                }
            }
        }
    }

    @ViewBuilder
    private var compactNextStepSection: some View {
        if dismissedNextStepCardScenarioId != scenario.id {
            if let onJumpToChapter {
                CompactNextStepTaskCard(
                    eyebrow: "顺手再逛逛",
                    title: relatedChapterTitle ?? scenario.relatedChapterLabel,
                    subtitle: "趁热打铁！回精读章节把「\(prepared?.title ?? scenario.title)」的来龙去脉顺一遍。",
                    iconKind: .reader,
                    primaryTitle: "前往延伸精读",
                    skipTitle: "再玩一会儿",
                    onPrimary: {
                        onJumpToChapter(scenario.relatedChapterId)
                    },
                    onSkip: {
                        withAnimation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion)) {
                            dismissedNextStepCardScenarioId = scenario.id
                        }
                    }
                )
            } else if let typeclassId = relatedTypeclassId, let onJumpToTypeclass {
                let typeclassLabel: String = {
                    if let kind = relatedTypeclassKind, !kind.isEmpty {
                        return "\(typeclassId) · \(kind)"
                    }
                    return typeclassId
                }()
                CompactNextStepTaskCard(
                    eyebrow: "顺手再逛逛",
                    title: typeclassLabel,
                    subtitle: "去类型类图谱找找 \(typeclassId) 的亲戚关系与核心定律吧～",
                    iconKind: .graph,
                    primaryTitle: "去图谱逛逛",
                    skipTitle: "再玩一会儿",
                    onPrimary: {
                        onJumpToTypeclass(typeclassId)
                    },
                    onSkip: {
                        withAnimation(EditorialMotion.resolve(EditorialMotion.quick, reduceMotion: reduceMotion)) {
                            dismissedNextStepCardScenarioId = scenario.id
                        }
                    }
                )
            }
        }
    }

    private func triggerNormalFormCelebrationIfNeeded(
        for variant: PreparedReductionVariant,
        step: PreparedReductionStep
    ) {
        guard !compact, step.isFinalStep, steps.count > 1 else { return }
        let key = "\(scenario.id)::\(variant.id)"
        guard celebratedNormalFormKey != key else { return }
        celebratedNormalFormKey = key
        let feedback = CompanionVoice.reductionNormalForm(key: key)
        StudioHaptics.success()
        celebrationKind = .normalForm
        celebrationTitle = feedback.title
        celebrationSubtitle = "\(feedback.subtitle)\n\(step.fullExpression)"
        if showCelebration {
            showCelebration = false
            DispatchQueue.main.async {
                showCelebration = true
            }
        } else {
            showCelebration = true
        }
        store?.showHud(
            icon: "checkmark.seal.fill",
            message: feedback.toast,
            badge: variant.shortLabel,
            tone: .jade
        )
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
            isCompactWidth: isCompactStreamlinedMode,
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

        if horizontalSizeClass == .compact {
            compactNextStepSection
        } else if isCompactPhoneLayout || isPhoneLandscapeWorkbench {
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
            Text("这一关的推演步骤还在路上，先换个场景玩吧～")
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

            if !compact {
                let feedback = CompanionVoice.quizSuccess(
                    key: "\(scenario.id)::\(variant.id)::\(step.index)",
                    context: step.rule
                )
                celebrationKind = .verification
                celebrationTitle = feedback.title
                celebrationSubtitle = step.rule
                showCelebration = true
                store?.showHud(
                    icon: "checkmark.seal.fill",
                    message: feedback.toast,
                    badge: feedback.badge,
                    tone: .jade
                )
            }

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
            celebratedNormalFormKey = ""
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
        celebratedNormalFormKey = ""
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
        celebratedNormalFormKey = ""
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
