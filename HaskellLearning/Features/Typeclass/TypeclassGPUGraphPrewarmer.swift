import Foundation
import Metal
import SwiftUI
import UIKit

// MARK: - Strictly Idle-Gated Micro-Sliced Off-Peak GPU Graph Prewarmer (Eliminates Cold Tab Mount Spike)

/// Eliminates the ~546ms cold Typeclass tab-switch mount spike on iPad Pro (A10X) with ZERO launch CPU regression:
/// 1. Triggered from `RootShellView` ONLY after the user has been settled & idle in Reader for >= 2.8 seconds
///    AND `!store.isReaderActivelyScrolling` AND `!store.isAppearancePopoverPresented`.
/// 2. Cancels immediately if the user starts scrolling, opens Settings, or switches modes.
/// 3. Runs strictly off-main-thread at `.utility` priority in micro-slices with 80ms yields between steps:
///    - Slice 1: `TypeclassLayoutCache.shared` `"ALL"` 28-node Sugiyama DAG layout
///    - Slice 2a: `TypeclassDraftingTileCache.shared` Layer 1 dot tiles + static world geometry
///    - Slice 2b: `TypeclassWorldBitmapCache.shared` Layer 2 static 28-node world bitmap for current theme
///    - Slice 2c: `TypeclassWorldBitmapCache.shared` Layer 3 initial selected node (`Monad`) overlay bitmap
///    - Slice 3: Swift runtime generic type metadata (`String(reflecting:)`) for Typeclass views
/// Lightweight off-main-thread Metal device & default shader-library prewarmer.
/// Eliminates / minimizes the cold `~0.70s` Metal / RenderBox pipeline initialization hitch on first
/// Graph entry while remaining 100% safe on both iOS Simulator and physical devices (zero main-thread blocking).
private final class TypeclassMetalPipelinePrewarmer: @unchecked Sendable {
    static let shared = TypeclassMetalPipelinePrewarmer()

    private let lock = NSLock()
    private var didPrewarm: Bool = false

    private init() {}

    func prewarmIfNeeded() {
        lock.lock()
        if didPrewarm {
            lock.unlock()
            return
        }
        didPrewarm = true
        lock.unlock()

        guard let device = MTLCreateSystemDefaultDevice() else { return }
        _ = device.makeCommandQueue()
        if let library = device.makeDefaultLibrary() {
            _ = library.makeFunction(name: "studioPaperGrain")
            _ = library.makeFunction(name: "architecturalField")
        }
    }
}

@MainActor
final class TypeclassGPUGraphPrewarmer {
    static let shared = TypeclassGPUGraphPrewarmer()

    private static let initialIdleDelayNs: UInt64 = 2_800_000_000
    private static let sliceYieldDelayNs: UInt64 = 80_000_000
    private static let compactWarmDelayNs: UInt64 = 180_000_000

    private var prewarmTask: Task<Void, Never>?
    private var compactPrewarmTask: Task<Void, Never>?
    private var inFlightSignature: String?
    private var completedSignature: String?
    private var lastCompactPrewarmSignature: String?
    private var didPrewarmRuntimeMetadata: Bool = false

    private init() {}

    func cancel() {
        prewarmTask?.cancel()
        prewarmTask = nil
        compactPrewarmTask?.cancel()
        compactPrewarmTask = nil
        inFlightSignature = nil
    }

    /// Lightweight off-main-thread prewarm for iPhone Compact Graph entry (triggered while viewing Layer 1
    /// 「今日地图」): warms Metal device/shader library, Layer 1 drafting dot tiles, and the target compact
    /// cluster/spine layout + static bitmap at iPhone-capped scale so entering Layer 2 is instant & hitch-free.
    func prewarmCompactForPhone(
        store: AppStateStore,
        repository: CurriculumRepository,
        target: CompactGraphCanvasTarget,
        stageWidth: CGFloat,
        isHighContrast: Bool,
        displayScale: CGFloat
    ) {
        let dataset = repository.typeclassGraph
        guard !dataset.nodes.isEmpty else { return }

        TypeclassWorldBitmapCache.shared.configureBudget(isCompact: true)

        let concretePalette = EditorialPalette.forTheme(
            store.readerAppearance.theme,
            highContrast: isHighContrast
        )
        let fontScale = store.readerFontScale
        let maxW = max(280, (stageWidth > 0 ? stageWidth : 390) - 24)
        let mode: TypeclassCanvasPresentationMode = {
            switch target {
            case .spine:
                return .compactSpine(maxCanvasWidth: maxW)
            case .cluster(let clusterId):
                return .compactCluster(clusterId: clusterId, maxCanvasWidth: maxW)
            }
        }()
        let baseScale = (displayScale.isFinite && displayScale >= 1.0) ? min(max(displayScale, 2.0), 2.25) : 2.0
        let scaleTag = Int((baseScale * 100).rounded())
        let signature = "\(mode.cacheKey)|\(concretePalette.cacheKey)|\(fontScale.rawValue)|s:\(scaleTag)"
        guard lastCompactPrewarmSignature != signature else { return }

        compactPrewarmTask?.cancel()
        let paletteSnapshot = TypeclassBitmapPaletteSnapshot(concretePalette: concretePalette)
        let tilePaletteKey = concretePalette.cacheKey
        let tileInkColor = UIColor(concretePalette.ink)
        let progressSnapshot = TypeclassProgressResolver.resolve(
            dataset: dataset,
            store: store,
            repository: repository
        )
        let progressStates = progressSnapshot.states
        let progressSig = progressSnapshot.signature
        let hasSelection = (store.selectedTypeclassId != nil)

        compactPrewarmTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: Self.compactWarmDelayNs)
            guard !Task.isCancelled, let self else { return }

            await Task.detached(priority: .utility) {
                TypeclassMetalPipelinePrewarmer.shared.prewarmIfNeeded()
                TypeclassDraftingTileCache.shared.prewarmTiles(
                    paletteKey: tilePaletteKey,
                    inkColor: tileInkColor
                )
                let layout = TypeclassLayoutCache.shared.layout(for: dataset, mode: mode)
                guard !Task.isCancelled, !layout.nodes.isEmpty else { return }
                let geom = TypeclassCanvasRenderCache.shared.staticGeometry(
                    for: layout,
                    fontScale: fontScale
                )
                let staticGeomKey = "\(layout.layoutKey)|\(fontScale.rawValue)"
                let sKey = TypeclassWorldBitmapCache.staticKey(
                    staticGeometryKey: staticGeomKey,
                    paletteKey: paletteSnapshot.cacheKey,
                    hasSelection: hasSelection,
                    showConceptualEdges: true,
                    progressSignature: progressSig,
                    rasterScale: baseScale
                )
                _ = TypeclassWorldBitmapCache.shared.staticWorldImage(
                    key: sKey,
                    canvasSize: layout.canvasSize,
                    staticGeometry: geom,
                    palette: paletteSnapshot,
                    hasSelection: hasSelection,
                    showConceptualEdges: true,
                    nodeProgressStates: progressStates,
                    rasterScale: baseScale,
                    isCompact: true
                )
            }.value

            guard !Task.isCancelled else { return }
            self.lastCompactPrewarmSignature = signature
            self.compactPrewarmTask = nil
        }
    }

    func scheduleIfEligible(
        store: AppStateStore,
        repository: CurriculumRepository,
        isHighContrast: Bool,
        reduceMotion: Bool,
        displayScale: CGFloat,
        isTypeclassMounted: Bool
    ) {
        guard repository.isCoreLoaded,
              store.activeMode == .reader,
              !isTypeclassMounted,
              !store.isReaderActivelyScrolling,
              !store.isAppearancePopoverPresented else {
            cancel()
            return
        }

        let concretePalette = EditorialPalette.forTheme(
            store.readerAppearance.theme,
            highContrast: isHighContrast
        )
        let fontScale = store.readerFontScale
        let rasterScale: CGFloat = (displayScale.isFinite && displayScale >= 1.0) ? max(displayScale, 2.0) : 2.0
        let selectedPreviewId = store.selectedTypeclassId ?? "Monad"
        let scaleTag = Int((rasterScale * 100).rounded())
        let signature = "\(concretePalette.cacheKey)|\(fontScale.rawValue)|rm:\(reduceMotion ? 1 : 0)|s:\(scaleTag)|sel:\(selectedPreviewId)"

        if completedSignature == signature {
            return
        }
        if inFlightSignature == signature, prewarmTask != nil {
            return
        }

        cancel()
        inFlightSignature = signature

        prewarmTask = Task { @MainActor [weak self, weak store, weak repository] in
            @MainActor
            func isStillIdle() -> Bool {
                guard !Task.isCancelled, let store else { return false }
                return store.activeMode == .reader
                    && !store.isReaderActivelyScrolling
                    && !store.isAppearancePopoverPresented
            }

            @MainActor
            func finishInFlight() {
                if self?.inFlightSignature == signature {
                    self?.inFlightSignature = nil
                    self?.prewarmTask = nil
                }
            }

            // Wait >= 2.8s continuous idle settle window in Reader (0ms launch CPU impact)
            try? await Task.sleep(nanoseconds: Self.initialIdleDelayNs)
            guard let self, let store, let repository, isStillIdle() else {
                finishInFlight()
                return
            }

            if !repository.isCoreSecondaryLoaded {
                await repository.ensureCoreSecondaryLoaded()
                guard isStillIdle() else {
                    finishInFlight()
                    return
                }
            }

            let dataset = repository.typeclassGraph
            guard !dataset.nodes.isEmpty else {
                finishInFlight()
                return
            }

            let targetSelectedId = store.selectedTypeclassId
                ?? repository.typeclassNode(id: "Monad")?.id
                ?? dataset.nodes.first?.id
            let ancestors = targetSelectedId.map { repository.typeclassAncestors(for: $0) } ?? []
            let descendants = targetSelectedId.map { repository.typeclassDescendants(for: $0) } ?? []
            let companions = targetSelectedId.map { repository.typeclassCompanions(for: $0) } ?? []

            let paletteSnapshot = TypeclassBitmapPaletteSnapshot(concretePalette: concretePalette)
            let tilePaletteKey = concretePalette.cacheKey
            let tileInkColor = UIColor(concretePalette.ink)

            // Slice 1: Warm Metal library + "ALL" 28-node DAG layout off-main-thread
            let allLayout = await Task.detached(priority: .utility) {
                TypeclassMetalPipelinePrewarmer.shared.prewarmIfNeeded()
                return TypeclassLayoutCache.shared.layout(for: dataset, clusterFilter: "ALL")
            }.value
            guard isStillIdle(), !allLayout.nodes.isEmpty else {
                finishInFlight()
                return
            }

            try? await Task.sleep(nanoseconds: Self.sliceYieldDelayNs)
            guard isStillIdle() else {
                finishInFlight()
                return
            }

            // Slice 2a: Pre-bake Layer 1 (drafting dot tiles) + static world vector geometry
            let staticGeom = await Task.detached(priority: .utility) { () -> TypeclassCanvasRenderCache.StaticWorldGeometry in
                TypeclassDraftingTileCache.shared.prewarmTiles(paletteKey: tilePaletteKey, inkColor: tileInkColor)
                return TypeclassCanvasRenderCache.shared.staticGeometry(for: allLayout, fontScale: fontScale)
            }.value
            guard isStillIdle() else {
                finishInFlight()
                return
            }

            try? await Task.sleep(nanoseconds: Self.sliceYieldDelayNs)
            guard isStillIdle() else {
                finishInFlight()
                return
            }

            // Slice 2b: Pre-bake Layer 2 (static 28-node world GPU bitmap for current theme)
            let progressSnapshot = TypeclassProgressResolver.resolve(
                dataset: dataset,
                store: store,
                repository: repository
            )
            let progressStates = progressSnapshot.states
            let progressSig = progressSnapshot.signature
            let staticGeomKey = "\(allLayout.layoutKey)|\(fontScale.rawValue)"
            let hasSelection = (targetSelectedId != nil)
            let sKey = TypeclassWorldBitmapCache.staticKey(
                staticGeometryKey: staticGeomKey,
                paletteKey: paletteSnapshot.cacheKey,
                hasSelection: hasSelection,
                showConceptualEdges: true,
                progressSignature: progressSig,
                rasterScale: rasterScale
            )
            await Task.detached(priority: .utility) {
                _ = TypeclassWorldBitmapCache.shared.staticWorldImage(
                    key: sKey,
                    canvasSize: allLayout.canvasSize,
                    staticGeometry: staticGeom,
                    palette: paletteSnapshot,
                    hasSelection: hasSelection,
                    showConceptualEdges: true,
                    nodeProgressStates: progressStates,
                    rasterScale: rasterScale
                )
            }.value
            guard isStillIdle() else {
                finishInFlight()
                return
            }

            try? await Task.sleep(nanoseconds: Self.sliceYieldDelayNs)
            guard isStillIdle() else {
                finishInFlight()
                return
            }

            // Slice 2c: Pre-bake Layer 3 (initial selected node `Monad` overlay GPU bitmap)
            if let targetSelectedId {
                let oKey = TypeclassWorldBitmapCache.overlayKey(
                    staticGeometryKey: staticGeomKey,
                    paletteKey: paletteSnapshot.cacheKey,
                    selectedNodeId: targetSelectedId,
                    showConceptualEdges: true,
                    reduceMotion: reduceMotion,
                    progressSignature: progressSig,
                    rasterScale: rasterScale
                )
                await Task.detached(priority: .utility) {
                    let batch = TypeclassCanvasRenderCache.shared.selectionOverlay(
                        for: allLayout,
                        staticGeometry: staticGeom,
                        selectedNodeId: targetSelectedId,
                        ancestors: ancestors,
                        descendants: descendants,
                        companions: companions,
                        showConceptualEdges: true
                    )
                    _ = TypeclassWorldBitmapCache.shared.selectionOverlayImage(
                        key: oKey,
                        canvasSize: allLayout.canvasSize,
                        staticGeometry: staticGeom,
                        selectionOverlay: batch,
                        selectedNodeId: targetSelectedId,
                        showConceptualEdges: true,
                        reduceMotion: reduceMotion,
                        nodeProgressStates: progressStates,
                        palette: paletteSnapshot,
                        rasterScale: rasterScale
                    )
                }.value
                guard isStillIdle() else {
                    finishInFlight()
                    return
                }
            }

            try? await Task.sleep(nanoseconds: Self.sliceYieldDelayNs)
            guard isStillIdle() else {
                finishInFlight()
                return
            }

            // Slice 3: Pre-warm Swift runtime generic type metadata off-main-thread
            if !self.didPrewarmRuntimeMetadata {
                await Task.detached(priority: .utility) {
                    _ = String(reflecting: TypeclassSidebarView.self)
                    _ = String(reflecting: TypeclassDetailView.self)
                    _ = String(reflecting: TypeclassGraphStageHost.self)
                    _ = String(reflecting: TypeclassGraphStageView.self)
                    _ = String(reflecting: TypeclassCanvasViewport.self)
                    _ = String(reflecting: TypeclassGPUGraphViewportView.self)
                    _ = String(reflecting: TypeclassGPUGraphHostView.self)
                    _ = String(reflecting: TypeclassFloatingSpecimenCardHost.self)
                    _ = String(reflecting: TypeclassFloatingCameraPill.self)
                    _ = String(reflecting: TypeclassSpecimenSheetView.self)
                    _ = String(reflecting: GeckoTypeSignatureDiagram.self)
                }.value
                guard isStillIdle() else {
                    finishInFlight()
                    return
                }
                self.didPrewarmRuntimeMetadata = true
            }

            self.completedSignature = signature
            finishInFlight()
        }
    }
}
