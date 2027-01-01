import SwiftUI

/// Single-identity modal destination so tapping related nodes inside the sheet
/// smoothly morphs monograph content without dismissing & re-presenting the sheet.
enum TypeclassSheetDestination: Identifiable {
    case specimen

    var id: String { "specimen" }
}

/// Isolated keep-alive host for the 120fps Spatial Graph Canvas, floating specimen dock, and monograph sheet.
/// Strictly NEVER observes `store.selectedTypeclassId`, `camera.scale`, or `camera.offset` inside `body`,
/// so tapping any sidebar node or gliding the 120Hz camera triggers ZERO host or dock re-evaluations.
struct TypeclassGraphStageHost: View {
    @Environment(AppStateStore.self) var store
    @Environment(CurriculumRepository.self) var repository
    @Environment(\.editorialPalette) var palette
    @Environment(\.studioFontScale) var fontScale
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.accessibilityReduceTransparency) var reduceTransparency
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    @Environment(\.verticalSizeClass) var verticalSizeClass

    let stageWidth: CGFloat
    let isGraphActive: Bool
    @Binding var showFullscreenGraphCanvas: Bool

    init(
        stageWidth: CGFloat,
        isGraphActive: Bool,
        showFullscreenGraphCanvas: Binding<Bool>
    ) {
        self.stageWidth = stageWidth
        self.isGraphActive = isGraphActive
        self._showFullscreenGraphCanvas = showFullscreenGraphCanvas
    }

    @State var studio = TypeclassStudioCoordinator.shared
    @State var compactNavMemory = TypeclassCompactNavigationMemory.shared
    @State var camera = TypeclassCameraState()
    @State private var directFocusOwnerId = UUID()

    static let sheetMediumDetent: PresentationDetent = .fraction(0.64)

    // Full-bleed graph camera & spatial sheet state
    @State var showConceptualEdges: Bool = true
    @State private var wasRegularCanvasVisible: Bool = false
    @State var lastHandledFocusToken: Int = 0
    @State var presentedSheet: TypeclassSheetDestination? = nil
    @State var sheetDetent: PresentationDetent = TypeclassGraphStageHost.sheetMediumDetent
    @State private var asyncLayoutByKey: [String: PrecomputedTypeclassLayout] = [:]

    // Zero-latency single-tap selection + double-tap sheet open tracking (non-observable scratch)
    @State var tapTracker = TypeclassNodeTapTracker()

    var compactCanvasTarget: CompactGraphCanvasTarget {
        get { compactNavMemory.activeTarget }
        nonmutating set { compactNavMemory.activeTarget = newValue }
    }

    // MARK: - O(1) Derived Lookups (Zero Main-Thread Layout or DFS)

    var dataset: TypeclassGraphDataset {
        repository.typeclassGraph
    }

    /// Unified Compact layout routing (Steps 2 & 4):
    /// iPhone portrait/landscape OR iPad narrow Split View / Slide Over `< 600pt` automatically uses
    /// phone-width single-cluster / effect-spine layouts (`compact::...`), while iPad Regular `>= 600pt`
    /// preserves the full 28-node 5-cluster spatial DAG.
    var useCompactGraphLayout: Bool {
        (horizontalSizeClass == .compact)
            || (verticalSizeClass == .compact)
            || (stageWidth > 0 && stageWidth < 600)
    }

    private var activeLayoutMode: TypeclassCanvasPresentationMode {
        if useCompactGraphLayout {
            let maxW = max(280, (stageWidth > 0 ? stageWidth : 390) - 24)
            switch compactCanvasTarget {
            case .spine:
                return .compactSpine(maxCanvasWidth: maxW)
            case .cluster(let clusterId):
                return .compactCluster(clusterId: clusterId, maxCanvasWidth: maxW)
            }
        } else {
            return studio.selectedClusterFilter == "ALL"
                ? .regularAll
                : .regularCluster(studio.selectedClusterFilter)
        }
    }

    private var layoutCacheKey: String {
        TypeclassLayoutCache.shared.cacheKey(
            mode: activeLayoutMode,
            nodeCount: dataset.nodes.count,
            edgeCount: dataset.edges.count
        )
    }

    /// Strictly non-blocking O(1) lookup backed by process-wide `TypeclassLayoutCache.shared` (~0.05ms warm hit).
    /// NEVER computes `TypeclassLayoutEngine.compute` synchronously on `@MainActor` inside `body`!
    var resolvedLayout: PrecomputedTypeclassLayout? {
        if let hit = TypeclassLayoutCache.shared.cachedLayout(
            for: activeLayoutMode,
            nodeCount: dataset.nodes.count,
            edgeCount: dataset.edges.count
        ) {
            return hit
        }
        return asyncLayoutByKey[layoutCacheKey]
    }

    var body: some View {
        let progress = TypeclassProgressResolver.resolve(
            dataset: dataset,
            store: store,
            repository: repository
        )

        graphStudioStage(
            isGraphActive: isGraphActive,
            nodeProgressStates: progress.states,
            progressSignature: progress.signature
        )
            .background {
                if presentedSheet != nil {
                    WorkspaceActiveModeGuard(owningMode: .typeclass) {
                        presentedSheet = nil
                    }
                }
                TypeclassClusterFilterSyncObserver(
                    isGraphActive: isGraphActive,
                    camera: camera,
                    studio: studio
                )
            }
            .sheet(item: $presentedSheet) { _ in
                TypeclassSpecimenSheetHost(
                    dataset: dataset,
                    nodeProgressStates: progress.states,
                    isCompactLayout: useCompactGraphLayout,
                    onSelectRelatedNode: { targetId in
                        if useCompactGraphLayout,
                           let targetNode = repository.typeclassNode(id: targetId),
                           case .cluster(let activeCid) = compactCanvasTarget,
                           targetNode.cluster != activeCid {
                            compactCanvasTarget = .cluster(targetNode.cluster)
                        }
                        selectNode(targetId, focusOnCanvas: !useCompactGraphLayout, forceCenter: true)
                    },
                    onSelectCrossClusterNode: { neighbor in
                        jumpToCrossClusterNeighbor(neighbor)
                    },
                    onViewInCluster: { targetNode in
                        viewNodeInClusterCanvas(targetNode)
                    },
                    onOpenChapter: { chapterId in
                        dismissStudioKeyboard()
                        presentedSheet = nil
                        if useCompactGraphLayout {
                            compactNavMemory.recordExternalJump(
                                selectedNodeId: store.selectedTypeclassId,
                                target: compactCanvasTarget,
                                isCanvasPresented: showFullscreenGraphCanvas
                            )
                        }
                        store.jumpToChapter(chapterId)
                    },
                    onOpenHackage: { query in
                        dismissStudioKeyboard()
                        presentedSheet = nil
                        if useCompactGraphLayout {
                            compactNavMemory.recordExternalJump(
                                selectedNodeId: store.selectedTypeclassId,
                                target: compactCanvasTarget,
                                isCanvasPresented: showFullscreenGraphCanvas
                            )
                        }
                        store.jumpToHackage(query: query)
                    },
                    onOpenPattern: { patternId in
                        dismissStudioKeyboard()
                        presentedSheet = nil
                        if useCompactGraphLayout {
                            compactNavMemory.recordExternalJump(
                                selectedNodeId: store.selectedTypeclassId,
                                target: compactCanvasTarget,
                                isCanvasPresented: showFullscreenGraphCanvas
                            )
                        }
                        store.jumpToPattern(patternId)
                    },
                    onOpenTypedHole: { holeId in
                        dismissStudioKeyboard()
                        presentedSheet = nil
                        store.jumpToTypedHole(holeId)
                    },
                    onStartChapterReview: { chapterId in
                        dismissStudioKeyboard()
                        presentedSheet = nil
                        if useCompactGraphLayout {
                            compactNavMemory.recordExternalJump(
                                selectedNodeId: store.selectedTypeclassId,
                                target: compactCanvasTarget,
                                isCanvasPresented: showFullscreenGraphCanvas
                            )
                        }
                        store.triggerReviewSession(
                            preferredChapterId: chapterId,
                            source: "typeclass_specimen"
                        )
                    }
                )
                .environment(\.editorialPalette, palette)
                .environment(\.studioFontScale, fontScale)
                .preferredColorScheme(palette.theme.preferredColorScheme)
                .cappingNativeTextStyles()
                .presentationDetents([Self.sheetMediumDetent, .large], selection: $sheetDetent)
                .presentationBackgroundInteraction(.enabled(upThrough: Self.sheetMediumDetent))
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(StudioRadius.lg)
                .presentationBackground(palette.folio)
            }
            .onAppear {
                camera.reduceMotion = reduceMotion
                camera.isDetailSheetOpen = (presentedSheet != nil)
                camera.isGraphActive = isGraphActive
                if !useCompactGraphLayout {
                    wasRegularCanvasVisible = true
                } else {
                    if store.typeclassFocusRequest == nil,
                       let savedId = compactNavMemory.lastSelectedNodeId,
                       repository.typeclassNode(id: savedId) != nil,
                       store.selectedTypeclassId != savedId {
                        var tx = Transaction()
                        tx.disablesAnimations = true
                        withTransaction(tx) {
                            store.selectedTypeclassId = savedId
                        }
                    }
                    if compactNavMemory.pendingReturnFromExternalModule {
                        compactNavMemory.consumePendingReturn()
                    }
                }
                if let layout = resolvedLayout {
                    camera.layout = layout
                }
                studio.registerDirectFocusHandler(ownerId: directFocusOwnerId) { nodeId, forceCenter in
                    handleDirectFocusRequest(nodeId: nodeId, forceCenter: forceCenter)
                }
                #if DEBUG
                studio.debugRunPanZoomSweep = { completion in
                    camera.runDebugPanZoomSweep(completion: completion)
                }
                #endif
                consumeDebugSheetFlagIfNeeded()
                consumeStoreTypeclassFocusRequestIfNeeded()
                consumeFocusRequestIfNeeded()
            }
            .onDisappear {
                studio.unregisterDirectFocusHandler(ownerId: directFocusOwnerId)
                #if DEBUG
                studio.debugRunPanZoomSweep = nil
                #endif
            }
            .onChange(of: reduceMotion) { _, next in
                camera.reduceMotion = next
            }
            .onChange(of: presentedSheet != nil) { _, open in
                camera.isDetailSheetOpen = open
            }
            .onChange(of: store.debugOpenTypeclassSheet) { _, shouldOpen in
                if shouldOpen {
                    consumeDebugSheetFlagIfNeeded()
                }
            }
            .onChange(of: isGraphActive) { _, active in
                camera.isGraphActive = active
                if !active {
                    if presentedSheet != nil {
                        presentedSheet = nil
                    }
                    if useCompactGraphLayout {
                        TypeclassGraphMemoryManager.evictCompactCaches()
                    }
                }
            }
            .onChange(of: useCompactGraphLayout) { wasCompact, isNowCompact in
                if !isNowCompact {
                    wasRegularCanvasVisible = true
                } else if !wasCompact && wasRegularCanvasVisible {
                    // iPad Regular shrunk into narrow Split View / Slide Over (< 600pt):
                    // seamlessly pivot to the matching Compact cluster / spine canvas and keep it visible.
                    let nextTarget: CompactGraphCanvasTarget = {
                        if studio.selectedClusterFilter != "ALL" {
                            return .cluster(studio.selectedClusterFilter)
                        }
                        if let selId = store.selectedTypeclassId,
                           let node = repository.typeclassNode(id: selId) {
                            return .cluster(node.cluster)
                        }
                        return .spine
                    }()
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        compactCanvasTarget = nextTarget
                        showFullscreenGraphCanvas = true
                    }
                }
            }
            .task(id: layoutCacheKey) {
                let currentDataset = dataset
                guard !currentDataset.nodes.isEmpty else { return }
                let mode = activeLayoutMode
                let key = layoutCacheKey

                if let hit = TypeclassLayoutCache.shared.cachedLayout(
                    for: mode,
                    nodeCount: currentDataset.nodes.count,
                    edgeCount: currentDataset.edges.count
                ) {
                    _ = repository.typeclassLayout(mode: mode)
                    if asyncLayoutByKey[key] == nil {
                        var tx = Transaction()
                        tx.disablesAnimations = true
                        withTransaction(tx) {
                            asyncLayoutByKey[key] = hit
                        }
                    }
                    return
                }

                // Cold miss: compute DAG / compact cluster layout strictly off-main-thread
                let isVisible = store.activeMode == .typeclass && isGraphActive
                let computed = await Task.detached(priority: isVisible ? .userInitiated : .utility) {
                    TypeclassLayoutCache.shared.layout(for: currentDataset, mode: mode)
                }.value
                guard !Task.isCancelled else { return }
                _ = repository.typeclassLayout(mode: mode)

                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    asyncLayoutByKey[key] = computed
                }
            }
            .onChange(of: resolvedLayout?.layoutKey) { _, _ in
                guard let layout = resolvedLayout else { return }
                camera.handleLayoutChange(layout)
            }
            .onChange(of: studio.focusRequestToken) { _, _ in
                consumeFocusRequestIfNeeded()
            }
            .onChange(of: store.typeclassFocusRequest?.id) { _, _ in
                consumeStoreTypeclassFocusRequestIfNeeded()
            }
            .onChange(of: dataset.nodes.count) { _, newCount in
                if newCount > 0 {
                    consumeStoreTypeclassFocusRequestIfNeeded()
                }
            }
    }
}

/// Non-observable double-tap scratch box so direct canvas taps never dirty `TypeclassGraphStageHost.body`.
@MainActor
final class TypeclassNodeTapTracker {
    var lastNodeId: String? = nil
    var lastTapTime: TimeInterval = 0

    init() {}
}

/// Isolated zero-layout observer resetting `studio.selectedClusterFilter` to `"ALL"` only when an
/// external deep-link selects a node outside the active cluster filter, keeping `TypeclassGraphStageHost.body`
/// completely insulated from `store.selectedTypeclassId` mutations.
private struct TypeclassClusterFilterSyncObserver: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository

    let isGraphActive: Bool
    let camera: TypeclassCameraState
    let studio: TypeclassStudioCoordinator

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onChange(of: store.selectedTypeclassId) { _, newId in
                guard let newId, isGraphActive else { return }
                if studio.selectedClusterFilter != "ALL",
                   let node = repository.typeclassNode(id: newId),
                   node.cluster != studio.selectedClusterFilter {
                    camera.queuePendingFocus(nodeId: newId, forceCenter: false)
                    var transaction = Transaction()
                    transaction.disablesAnimations = true
                    withTransaction(transaction) {
                        studio.selectedClusterFilter = "ALL"
                    }
                }
            }
    }
}
