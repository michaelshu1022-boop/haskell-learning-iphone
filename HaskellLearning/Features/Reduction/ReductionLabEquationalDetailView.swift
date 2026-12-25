import SwiftUI

// MARK: - Equational Reduction Detail Workspace Pane

/// Isolated Equational Reduction detail workspace kept alive inside `ReductionDetailView`'s `ZStack`.
/// Does NOT read `store.reductionSubmode` or `store.activeMode` inside `body`, guaranteeing 0ms view-tree
/// diffing on both top-tab and sub-tab switches while preserving Focus-toggle zero-clipping geometry.
struct ReductionEquationalDetailPane: View {
    @Environment(AppStateStore.self) var store
    @Environment(CurriculumRepository.self) var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let resetNonce: Int
    let onCanResetChange: (Bool) -> Void
    let onHasActiveScenarioChange: (Bool) -> Void

    @State private var preparedScenario: PreparedReductionScenario? = nil
    @State private var neighborPrewarmTask: Task<Void, Never>? = nil
    @State private var viewportWidth: CGFloat = 0
    #if DEBUG
    @State var debugStressTask: Task<Void, Never>? = nil
    #endif

    init(
        resetNonce: Int,
        onCanResetChange: @escaping (Bool) -> Void,
        onHasActiveScenarioChange: @escaping (Bool) -> Void
    ) {
        self.resetNonce = resetNonce
        self.onCanResetChange = onCanResetChange
        self.onHasActiveScenarioChange = onHasActiveScenarioChange
    }

    private var activeScenario: ReductionScenario? {
        if let selectedId = store.selectedReductionId,
           let matched = repository.reductionScenario(id: selectedId) {
            return matched
        }
        return repository.reductionScenarios.first
    }

    private var activeScenarioId: String? {
        activeScenario?.id
    }

    /// Resolves an already-prepared scenario synchronously on Frame 1 when cached (0ms hitch, 0 flash),
    /// or returns `nil` for a cold/uncached scenario so `EditorialLottieLoadingView` appears immediately.
    var resolvedPreparedScenario: PreparedReductionScenario? {
        guard let scenario = activeScenario else { return nil }
        if let preparedScenario, preparedScenario.scenarioId == scenario.id {
            return preparedScenario
        }
        if let cached = PreparedReductionScenarioCache.cached(for: scenario.id) {
            return cached
        }
        return nil
    }

    private var predictModeBinding: Binding<Bool> {
        Binding(
            get: {
                #if DEBUG
                if store.debugReductionPredictMode {
                    return true
                }
                #endif
                return store.prefersReductionPredictMode
            },
            set: { newValue in
                #if DEBUG
                store.debugReductionPredictMode = false
                #endif
                store.prefersReductionPredictMode = newValue
            }
        )
    }

    private var reductFadingBinding: Binding<ReductFadingLevel> {
        Binding(
            get: { store.reductFadingLevel },
            set: { newLevel in
                guard store.reductFadingLevel != newLevel else { return }
                // Decouple from SwiftUI group opacity animations so switching `纯代码 ⇄ 图形块 ⇄ 混合`
                // never forces RenderBox software `CGContextBeginTransparencyLayer` compositing on A10X.
                // (`StudioLiquidSegmentedControl` still glides its liquid thumb independently at 120fps.)
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    store.reductFadingLevel = newLevel
                }
            }
        )
    }

    var body: some View {
        equationalDetailContent
            .background {
                if neighborPrewarmTask != nil {
                    ReductionSubmodeLeaveEquationalGuard {
                        neighborPrewarmTask?.cancel()
                        neighborPrewarmTask = nil
                    }
                }
            }
            .onAppear {
                applyDebugPredictModeIfNeeded()
                onHasActiveScenarioChange(activeScenario != nil)
                // Pre-decode our custom Lottie loader asset off-main-thread so cold switches render on frame 1
                if LottieCache.shared.cachedAnimation(named: "chapter_loading_lambda") == nil {
                    Task.detached(priority: .utility) {
                        _ = LottieCache.shared.animation(named: "chapter_loading_lambda")
                    }
                }
            }
            .onDisappear {
                neighborPrewarmTask?.cancel()
                neighborPrewarmTask = nil
                #if DEBUG
                debugStressTask?.cancel()
                debugStressTask = nil
                #endif
            }
            #if DEBUG
            .onReceive(NotificationCenter.default.publisher(for: Notification.Name("w24.reduction.runStress"))) { _ in
                startDebugReductionStressRun()
            }
            #endif
            .onChange(of: store.debugReductionPredictMode) { _, _ in
                applyDebugPredictModeIfNeeded()
            }
            .onChange(of: activeScenarioId) { _, newId in
                onHasActiveScenarioChange(newId != nil)
            }
            .onChange(of: store.selectedReductionId) { _, _ in
                neighborPrewarmTask?.cancel()
                neighborPrewarmTask = nil
                onCanResetChange(false)
            }
    }

    private var equationalDetailContent: some View {
        // Measure the real detail column width on a zero-minimum-width layout probe decoupled from
        // the ScrollView overlay so fixed/wide inner layouts can NEVER ratchet or pin a stale width
        // across Focus Reading / sidebar visibility transitions.
        Color.clear
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onGeometryChange(for: CGFloat.self) { proxy in
                let w = proxy.size.width
                guard w.isFinite, w > 0 else { return 0 }
                return floor(w)
            } action: { width in
                guard width > 0, abs(viewportWidth - width) >= 1 else { return }
                if viewportWidth == 0 || store.activeMode != .reduction {
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        viewportWidth = width
                    }
                } else {
                    viewportWidth = width
                }
            }
            .overlay {
                ZStack {
                    if let scenario = activeScenario {
                        if let prepared = resolvedPreparedScenario {
                            equationalScrollCanvas(scenario: scenario, prepared: prepared)
                                .transition(.opacity)
                        } else {
                            EditorialLottieLoadingView(
                                title: "等式归约",
                                subtitle: "正在构建「\(scenario.title)」推导步骤…"
                            )
                            .transition(.opacity)
                        }
                    } else if !repository.isCoreLoaded {
                        EditorialLottieLoadingView(
                            title: "等式归约",
                            subtitle: "正在载入等式归约模型…"
                        )
                    } else {
                        emptyDetailPlaceholder
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .task(id: activeScenarioId) {
                await prepareActiveScenarioIfNeeded()
            }
    }

    @ViewBuilder
    private func equationalScrollCanvas(
        scenario: ReductionScenario,
        prepared: PreparedReductionScenario
    ) -> some View {
        let horizontalPadding: CGFloat = horizontalSizeClass == .regular ? 28 : 16
        let maxContentWidth: CGFloat = 1240
        let availableContentWidth: CGFloat? = viewportWidth > horizontalPadding * 2
            ? min(viewportWidth - horizontalPadding * 2, maxContentWidth)
            : nil
        let containerMaxWidth: CGFloat = availableContentWidth ?? maxContentWidth
        let category = ReductionScenarioClassifier.category(for: scenario.id)
        let suggestedTypeclassId = ReductionScenarioClassifier.suggestedTypeclass(for: scenario.id)
        let relatedChapter = repository.chapter(id: scenario.relatedChapterId)
        let relatedTypeclass = suggestedTypeclassId.flatMap { repository.typeclassNode(id: $0) }
        let conceptAnimations = repository.conceptAnimations(forReductionScenarioId: scenario.id)
        let chapterLinkTitle: String = {
            if let ch = relatedChapter {
                return "第 \(ch.formattedNumber) 章 · \(ch.title)"
            }
            return scenario.relatedChapterLabel
        }()

        let usesCompactViewportOwnership = (horizontalSizeClass == .compact || verticalSizeClass == .compact)

        if usesCompactViewportOwnership {
            let supplementalDrawer: AnyView? = conceptAnimations.isEmpty ? nil : AnyView(
                ReductionConceptMediaDrawer(
                    scenarioId: scenario.id,
                    animations: conceptAnimations,
                    containerWidth: containerMaxWidth
                )
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            )

            ReductionStepperView(
                scenario: scenario,
                prepared: prepared,
                categoryTitle: category.title,
                resetNonce: resetNonce,
                lockedCanvasWidth: availableContentWidth,
                ownsViewportLayout: true,
                viewportHorizontalPadding: horizontalPadding,
                bottomSupplementalContent: supplementalDrawer,
                relatedChapterTitle: chapterLinkTitle,
                relatedTypeclassId: relatedTypeclass?.id,
                relatedTypeclassKind: relatedTypeclass?.kindShort,
                isPredictMode: predictModeBinding,
                reductFadingLevel: reductFadingBinding,
                onActiveVariantChange: nil,
                onCanResetChange: { resettable in
                    onCanResetChange(resettable)
                },
                onJumpToChapter: { chapterId in
                    store.jumpToChapter(chapterId)
                },
                onJumpToTypeclass: { typeclassId in
                    store.jumpToTypeclass(typeclassId)
                }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { scrollProxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 20) {
                        ReductionStepperView(
                            scenario: scenario,
                            prepared: prepared,
                            categoryTitle: category.title,
                            resetNonce: resetNonce,
                            lockedCanvasWidth: availableContentWidth,
                            relatedChapterTitle: chapterLinkTitle,
                            relatedTypeclassId: relatedTypeclass?.id,
                            relatedTypeclassKind: relatedTypeclass?.kindShort,
                            isPredictMode: predictModeBinding,
                            reductFadingLevel: reductFadingBinding,
                            onActiveVariantChange: nil,
                            onCanResetChange: { resettable in
                                onCanResetChange(resettable)
                            },
                            onJumpToChapter: { chapterId in
                                store.jumpToChapter(chapterId)
                            },
                            onJumpToTypeclass: { typeclassId in
                                store.jumpToTypeclass(typeclassId)
                            }
                        )
                        .frame(width: containerMaxWidth, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .id("reduction-detail-top")

                        if !conceptAnimations.isEmpty {
                            ReductionConceptMediaDrawer(
                                scenarioId: scenario.id,
                                animations: conceptAnimations,
                                containerWidth: containerMaxWidth
                            )
                            .frame(width: containerMaxWidth, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.horizontal, horizontalPadding)
                    .padding(.top, 18)
                    .padding(.bottom, 40)
                }
                .onChange(of: prepared.scenarioId) { _, _ in
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        scrollProxy.scrollTo("reduction-detail-top", anchor: .top)
                    }
                }
            }
        }
    }

    // MARK: - Off-Main-Thread Scenario Preparation & Neighbor Prewarming

    private func prepareActiveScenarioIfNeeded() async {
        guard let scenario = activeScenario else { return }

        // Fast path: already cached in memory -> sync instantaneously with zero flash, then prewarm neighbors.
        if let hit = PreparedReductionScenarioCache.cached(for: scenario.id) {
            if preparedScenario?.scenarioId != hit.scenarioId {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    preparedScenario = hit
                }
            }
            scheduleNeighborPrewarm(around: scenario.id)
            return
        }

        // Cold path: build AST & highlights strictly off-main-thread.
        // Read `store.activeMode` inside async `.task` (NOT in `body`) so background pre-mounts run quietly
        // at `.utility` priority with zero loader sleep and zero main-thread animation churn.
        let isVisible = store.activeMode == .reduction
        let startUptimeNanos = DispatchTime.now().uptimeNanoseconds
        let built = await Task.detached(priority: isVisible ? .userInitiated : .utility) {
            PreparedReductionScenarioCache.build(scenario)
        }.value

        // Cache the completed pure build even if the user switched quickly so revisiting is instant.
        PreparedReductionScenarioCache.store(built)
        guard !Task.isCancelled else { return }

        // Calm ~120ms minimum display floor ONLY when visibly showing the cold loader (never during background pre-mount).
        if isVisible && !reduceMotion && store.activeMode == .reduction {
            let elapsedNanos = DispatchTime.now().uptimeNanoseconds - startUptimeNanos
            let minDisplayNanos: UInt64 = 120_000_000
            if elapsedNanos < minDisplayNanos {
                try? await Task.sleep(nanoseconds: minDisplayNanos - elapsedNanos)
            }
        }

        guard !Task.isCancelled, activeScenario?.id == scenario.id else { return }

        if reduceMotion || store.activeMode != .reduction {
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                preparedScenario = built
            }
        } else {
            withAnimation(.easeOut(duration: 0.14)) {
                preparedScenario = built
            }
        }

        scheduleNeighborPrewarm(around: scenario.id)
    }

    /// Asynchronously prewarms adjacent scenarios (`index + 1`, `index - 1`) at `.utility` priority
    /// right after the active scenario settles so neighbor switches are 0ms instantaneous.
    private func scheduleNeighborPrewarm(around scenarioId: String) {
        neighborPrewarmTask?.cancel()
        let scenarios = repository.reductionScenarios
        guard let currentIndex = scenarios.firstIndex(where: { $0.id == scenarioId }) else { return }

        let candidateIndices = [currentIndex + 1, currentIndex - 1].filter { scenarios.indices.contains($0) }
        let pendingNeighbors: [ReductionScenario] = candidateIndices.compactMap { idx in
            let item = scenarios[idx]
            return PreparedReductionScenarioCache.contains(item.id) ? nil : item
        }
        guard !pendingNeighbors.isEmpty else { return }

        neighborPrewarmTask = Task { [pendingNeighbors] in
            // Allow active scenario paint & touch interaction to settle completely first
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled else { return }

            for neighbor in pendingNeighbors {
                guard !Task.isCancelled else { return }
                await PreparedReductionScenarioCache.prewarm(neighbor)
            }
        }
    }

    private func applyDebugPredictModeIfNeeded() {
        #if DEBUG
        if store.debugReductionPredictMode && !store.prefersReductionPredictMode {
            store.prefersReductionPredictMode = true
        }
        #endif
    }

    private var emptyDetailPlaceholder: some View {
        VStack(spacing: 12) {
            Image(systemName: "arrow.triangle.branch")
                .font(.largeTitle)
                .foregroundStyle(palette.mutedInk)
                .accessibilityHidden(true)
            Text("请选择一组等式归约场景")
                .font(EditorialFonts.scaledSubhead(fontScale))
                .foregroundStyle(palette.ink)
        }
        .padding(.top, 100)
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity)
    }
}
