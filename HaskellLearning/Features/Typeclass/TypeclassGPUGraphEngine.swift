import Metal
import QuartzCore
import SwiftUI
import UIKit

// MARK: - Shared Pure Camera Geometry Helpers

private enum TypeclassCameraGeometry {
    static let minZoomLimit: CGFloat = 0.22
    static let maxZoomLimit: CGFloat = 2.40

    static func dockMetrics(
        for viewport: CGSize,
        safeAreaInsets: UIEdgeInsets = .zero,
        isCompactCanvasMode: Bool = false
    ) -> (topInset: CGFloat, bottomInset: CGFloat, leadingInset: CGFloat, trailingInset: CGFloat) {
        if isCompactCanvasMode {
            // Compact cluster / spine canvas lives in a VStack between top switcher bar and
            // bottom tactile dock. Subtract any active safe-area insets (Dynamic Island / Home
            // Indicator) plus generous breathing padding so bottom rows (e.g. MonadFix) and
            // landscape top rows (e.g. Functor / Eq) NEVER clip.
            let safeTop = safeAreaInsets.top.isFinite ? max(0, safeAreaInsets.top) : 0
            let safeBottom = safeAreaInsets.bottom.isFinite ? max(0, safeAreaInsets.bottom) : 0
            let safeLeading = safeAreaInsets.left.isFinite ? max(0, safeAreaInsets.left) : 0
            let safeTrailing = safeAreaInsets.right.isFinite ? max(0, safeAreaInsets.right) : 0
            if viewport.height < 260 {
                // Tight compact landscape (~170-260pt vertical canvas height)
                return (
                    topInset: safeTop + 10,
                    bottomInset: safeBottom + 14,
                    leadingInset: safeLeading + 12,
                    trailingInset: safeTrailing + 12
                )
            } else {
                // Compact portrait / narrow Split View
                return (
                    topInset: safeTop + 16,
                    bottomInset: safeBottom + 24,
                    leadingInset: safeLeading + 12,
                    trailingInset: safeTrailing + 12
                )
            }
        }
        if viewport.height < 500 {
            return (topInset: 10, bottomInset: 82, leadingInset: 12, trailingInset: 12)
        } else if viewport.width >= 660 {
            // Regular iPad: clear top 5-cluster quick chip bar + bottom floating specimen/camera dock
            return (topInset: 54, bottomInset: 108, leadingInset: 12, trailingInset: 12)
        } else {
            return (topInset: 52, bottomInset: 136, leadingInset: 12, trailingInset: 12)
        }
    }

    static func usableCenter(
        for viewport: CGSize,
        safeAreaInsets: UIEdgeInsets = .zero,
        isCompactCanvasMode: Bool = false
    ) -> CGPoint {
        let m = dockMetrics(
            for: viewport,
            safeAreaInsets: safeAreaInsets,
            isCompactCanvasMode: isCompactCanvasMode
        )
        let usableW = max(40, viewport.width - m.leadingInset - m.trailingInset)
        let usableH = max(40, viewport.height - m.topInset - m.bottomInset)
        return CGPoint(
            x: m.leadingInset + usableW * 0.5,
            y: m.topInset + usableH * 0.5
        )
    }

    static func computeFitScale(
        for viewport: CGSize,
        canvasSize: CGSize,
        safeAreaInsets: UIEdgeInsets = .zero,
        isCompactCanvasMode: Bool = false
    ) -> CGFloat {
        guard viewport.width.isFinite, viewport.height.isFinite,
              viewport.width > 40, viewport.height > 40,
              canvasSize.width.isFinite, canvasSize.height.isFinite,
              canvasSize.width > 10, canvasSize.height > 10 else {
            return 0.78
        }
        let metrics = dockMetrics(
            for: viewport,
            safeAreaInsets: safeAreaInsets,
            isCompactCanvasMode: isCompactCanvasMode
        )
        let usableW = max(40, viewport.width - metrics.leadingInset - metrics.trailingInset)
        let usableH = max(40, viewport.height - metrics.topInset - metrics.bottomInset)
        let sx = usableW / canvasSize.width
        let sy = usableH / canvasSize.height
        let candidate = min(sx, sy)
        guard candidate.isFinite else { return 0.78 }
        if isCompactCanvasMode {
            // Never clamp compact fit scale ABOVE the true fit scale (critical for tight iPhone landscape!)
            let minFloor = min(minZoomLimit, max(0.12, candidate))
            return min(max(candidate, minFloor), 1.08)
        }
        return min(max(candidate, minZoomLimit), 1.24)
    }

    static func fitOffset(
        for viewport: CGSize,
        canvasSize: CGSize,
        scale targetScale: CGFloat,
        safeAreaInsets: UIEdgeInsets = .zero,
        isCompactCanvasMode: Bool = false
    ) -> CGSize {
        let center = usableCenter(
            for: viewport,
            safeAreaInsets: safeAreaInsets,
            isCompactCanvasMode: isCompactCanvasMode
        )
        return CGSize(
            width: center.x - canvasSize.width * 0.5 * targetScale,
            height: center.y - canvasSize.height * 0.5 * targetScale
        )
    }

    static func fitTransform(
        for viewport: CGSize,
        canvasSize: CGSize,
        safeAreaInsets: UIEdgeInsets = .zero,
        isCompactCanvasMode: Bool = false
    ) -> (scale: CGFloat, offset: CGSize) {
        let s = computeFitScale(
            for: viewport,
            canvasSize: canvasSize,
            safeAreaInsets: safeAreaInsets,
            isCompactCanvasMode: isCompactCanvasMode
        )
        return (
            s,
            fitOffset(
                for: viewport,
                canvasSize: canvasSize,
                scale: s,
                safeAreaInsets: safeAreaInsets,
                isCompactCanvasMode: isCompactCanvasMode
            )
        )
    }

    static func sanitizedSize(_ raw: CGSize) -> CGSize {
        CGSize(
            width: raw.width.isFinite ? max(raw.width, 0) : 0,
            height: raw.height.isFinite ? max(raw.height, 0) : 0
        )
    }

    static func sanitizedScale(_ raw: CGFloat) -> CGFloat {
        guard raw.isFinite else { return 0.78 }
        return min(max(raw, minZoomLimit), maxZoomLimit)
    }

    static func sanitizedOffset(_ raw: CGSize) -> CGSize {
        CGSize(
            width: raw.width.isFinite ? min(max(raw.width, -20_000), 20_000) : 0,
            height: raw.height.isFinite ? min(max(raw.height, -20_000), 20_000) : 0
        )
    }
}

// MARK: - Hardware-Accelerated 120fps GPU Graph Stage (`TypeclassCameraState` & `TypeclassGraphStageView`)

enum GraphNodeRole: Int, CaseIterable, Sendable {
    case neutral = 0
    case companion = 1
    case descendant = 2
    case ancestor = 3
    case selected = 4
}

/// Pure imperative 120fps camera bridge driving the native UIKit `UIScrollView` + GPU `CALayer` viewport.
/// Strictly NOT `@Observable` — pan, inertia, pinch-zoom, and camera glides trigger ZERO SwiftUI body
/// evaluations across `TypeclassGraphStageHost`, `TypeclassGraphStageView`, `TypeclassCanvasViewport`,
/// and `floatingBottomDock`. Only the isolated `hud.zoomPercent` leaf updates on integer percentage change.
@MainActor
final class TypeclassCameraState {
    weak var hostView: TypeclassGPUGraphHostView?

    var layout: PrecomputedTypeclassLayout = .empty
    var isDetailSheetOpen: Bool = false {
        didSet {
            hostView?.isDetailSheetOpen = isDetailSheetOpen
        }
    }
    var reduceMotion: Bool = false {
        didSet {
            hostView?.reduceMotion = reduceMotion
        }
    }
    var isGraphActive: Bool = true {
        didSet {
            hostView?.isGraphActive = isGraphActive
        }
    }

    private var pendingFocusNodeId: String? = nil
    private var pendingFocusForceCenter: Bool = false

    let hud = TypeclassCameraHUDState()

    func attach(hostView: TypeclassGPUGraphHostView) {
        self.hostView = hostView
        hostView.isDetailSheetOpen = isDetailSheetOpen
        hostView.reduceMotion = reduceMotion
        hostView.isGraphActive = isGraphActive
        hostView.onZoomPercentChanged = { [weak self] pct in
            guard let self else { return }
            if self.hud.zoomPercent != pct {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    self.hud.zoomPercent = pct
                }
            }
        }
        flushPendingFocusIfPossible()
    }

    func updateZoomHUD(for targetScale: CGFloat) {
        guard targetScale.isFinite else { return }
        let clamped = min(max(targetScale, 0.12), 3.0)
        let pct = Int((clamped * 100).rounded())
        if hud.zoomPercent != pct {
            hud.zoomPercent = pct
        }
    }

    func queuePendingFocus(nodeId: String, forceCenter: Bool) {
        pendingFocusNodeId = nodeId
        pendingFocusForceCenter = forceCenter
    }

    func consumePendingFocus(for layout: PrecomputedTypeclassLayout) -> (nodeId: String, forceCenter: Bool)? {
        guard let pendingId = pendingFocusNodeId, layout.nodesById[pendingId] != nil else {
            return nil
        }
        let force = pendingFocusForceCenter
        pendingFocusNodeId = nil
        pendingFocusForceCenter = false
        return (pendingId, force)
    }

    private func flushPendingFocusIfPossible() {
        guard let hostView, hostView.hasFittedInitial,
              let pending = consumePendingFocus(for: layout) else { return }
        hostView.focusNode(pending.nodeId, forceCenter: pending.forceCenter)
    }

    func handleLayoutChange(_ newLayout: PrecomputedTypeclassLayout) {
        layout = newLayout
        guard let hostView else { return }
        if let pending = consumePendingFocus(for: newLayout) {
            hostView.applyLayoutChange(newLayout, pendingFocus: pending)
        } else {
            hostView.applyLayoutChange(newLayout, pendingFocus: nil)
        }
    }

    func fitToScreen(animated: Bool) {
        hostView?.fitToScreen(animated: animated)
    }

    func zoomBy(_ delta: CGFloat) {
        hostView?.zoomBy(delta)
    }

    func focusNode(_ nodeId: String, forceCenter: Bool) {
        guard let hostView, hostView.bounds.width > 40, hostView.bounds.height > 40,
              layout.nodesById[nodeId] != nil else {
            queuePendingFocus(nodeId: nodeId, forceCenter: forceCenter)
            return
        }
        hostView.focusNode(nodeId, forceCenter: forceCenter)
    }

    #if DEBUG
    func runDebugPanZoomSweep(completion: @escaping @MainActor () -> Void) {
        guard let hostView else {
            completion()
            return
        }
        hostView.runDebugPanZoomSweep(completion: completion)
    }
    #endif
}

/// Full-bleed Apple Freeform / Maps-grade spatial graph shell backed by native UIKit `UIScrollView`
/// + 3-layer pre-baked GPU `CALayer` compositing (0ms CPU drawing & 0 SwiftUI diffs during 120Hz pan/pinch).
struct TypeclassGraphStageView: View {
    let layout: PrecomputedTypeclassLayout
    let camera: TypeclassCameraState
    let showConceptualEdges: Bool
    let isGraphActive: Bool
    let nodeProgressStates: [String: TypeclassNodeProgressState]
    let progressSignature: String
    let onTapNode: (String) -> Void

    init(
        layout: PrecomputedTypeclassLayout,
        camera: TypeclassCameraState,
        showConceptualEdges: Bool,
        isGraphActive: Bool,
        nodeProgressStates: [String: TypeclassNodeProgressState] = [:],
        progressSignature: String = "",
        onTapNode: @escaping (String) -> Void
    ) {
        self.layout = layout
        self.camera = camera
        self.showConceptualEdges = showConceptualEdges
        self.isGraphActive = isGraphActive
        self.nodeProgressStates = nodeProgressStates
        self.progressSignature = progressSignature
        self.onTapNode = onTapNode
    }

    var body: some View {
        TypeclassCanvasViewport(
            layout: layout,
            camera: camera,
            showConceptualEdges: showConceptualEdges,
            isGraphActive: isGraphActive,
            nodeProgressStates: nodeProgressStates,
            progressSignature: progressSignature,
            onTapNode: onTapNode
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
    }
}

/// Narrowly-scoped viewport leaf observing ONLY `store.activeMode` and `store.selectedTypeclassId`.
/// Never observes pan/zoom transform state: during 120Hz dragging or pinching, SwiftUI performs
/// strictly ZERO body evaluations while Core Animation composites pre-baked GPU textures on A10X.
private struct TypeclassCanvasViewport: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let layout: PrecomputedTypeclassLayout
    let camera: TypeclassCameraState
    let showConceptualEdges: Bool
    let isGraphActive: Bool
    let nodeProgressStates: [String: TypeclassNodeProgressState]
    let progressSignature: String
    let onTapNode: (String) -> Void

    private func accessibilityDescription(for node: TypeclassNode) -> String {
        let clusterName = repository.typeclassCluster(id: node.cluster)?.labelZh ?? node.cluster
        let superText = node.superclasses.isEmpty
            ? "无超类"
            : "超类 \(node.superclasses.joined(separator: "、"))"
        let progressText = (nodeProgressStates[node.id] ?? .notStarted).accessibilityLabel
        return "\(node.id)，\(clusterName)，\(superText)，进度 \(progressText)"
    }

    var body: some View {
        if store.activeMode == .typeclass {
            let selectedId = store.selectedTypeclassId
                ?? repository.typeclassNode(id: "Monad")?.id
                ?? layout.nodes.first?.id
            let ancestors = selectedId.map { repository.typeclassAncestors(for: $0) } ?? []
            let descendants = selectedId.map { repository.typeclassDescendants(for: $0) } ?? []
            let companions = selectedId.map { repository.typeclassCompanions(for: $0) } ?? []
            let selectedValue: String = {
                if let id = selectedId, let node = repository.typeclassNode(id: id) {
                    return "当前选中 \(accessibilityDescription(for: node))"
                }
                return selectedId.map { "当前选中 \($0)" } ?? "未选中节点"
            }()

            TypeclassGPUGraphViewportView(
                layout: layout,
                camera: camera,
                selectedNodeId: selectedId,
                ancestors: ancestors,
                descendants: descendants,
                companions: companions,
                showConceptualEdges: showConceptualEdges,
                nodeProgressStates: nodeProgressStates,
                progressSignature: progressSignature,
                palette: palette,
                fontScale: fontScale,
                reduceMotion: reduceMotion,
                isGraphActive: isGraphActive,
                isTypeclassModeActive: true,
                onTapNode: onTapNode
            )
            .accessibilityLabel("Haskell Typeclassopedia 代数图谱，共 \(layout.nodes.count) 个类型类节点")
            .accessibilityValue(selectedValue)
            .accessibilityHint("轻点节点查看超类与子类谱系，双击节点打开定律与定义，双指缩放或拖动浏览，双击空白恢复全景")
            .accessibilityChildren {
                ForEach(layout.nodes) { item in
                    Button(item.node.id) {
                        onTapNode(item.node.id)
                    }
                    .accessibilityLabel(accessibilityDescription(for: item.node))
                    .accessibilityAddTraits(item.node.id == selectedId ? .isSelected : [])
                }
            }
        } else {
            // Strictly 0 GPU texture updates and 0 background work while off-tab!
            Color.clear
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

// MARK: - GPU-Tiled Drafting Dot Grid Cache (256×256pt @2x CGImage Tiles for CAReplicatorLayer)

private final class TypeclassDraftingTileCache: @unchecked Sendable {
    static let shared = TypeclassDraftingTileCache()

    static let tilePeriod: CGFloat = 256.0

    struct DraftingGridTiles: @unchecked Sendable {
        let minorTileCG: CGImage?
        let majorTileCG: CGImage?
    }

    private let lock = NSLock()
    private var cacheByPaletteKey: [String: DraftingGridTiles] = [:]

    private init() {}

    func tiles(for palette: EditorialPalette) -> DraftingGridTiles {
        tiles(paletteKey: palette.cacheKey, inkColor: UIColor(palette.ink))
    }

    func cachedTiles(for palette: EditorialPalette) -> DraftingGridTiles? {
        let paletteKey = palette.cacheKey
        lock.lock()
        let hit = cacheByPaletteKey[paletteKey]
        lock.unlock()
        return hit
    }

    func evictAll() {
        lock.lock()
        cacheByPaletteKey.removeAll(keepingCapacity: false)
        lock.unlock()
    }

    func prewarmTiles(paletteKey: String, inkColor: UIColor) {
        _ = tiles(paletteKey: paletteKey, inkColor: inkColor)
    }

    func tiles(paletteKey: String, inkColor: UIColor) -> DraftingGridTiles {
        lock.lock()
        if let hit = cacheByPaletteKey[paletteKey] {
            lock.unlock()
            return hit
        }
        lock.unlock()

        let built = buildTiles(inkColor: inkColor)

        lock.lock()
        if let existing = cacheByPaletteKey[paletteKey] {
            lock.unlock()
            return existing
        }
        cacheByPaletteKey[paletteKey] = built
        lock.unlock()
        return built
    }

    /// Renders two 256×256pt @ 3× standard-sRGB tiles (`minorTile` with 60 minor dots, `majorTile` with 4 major dots).
    /// Dot centers lie at `{16, 48, ..., 240}` (>= 14pt from boundaries -> zero tile seams);
    /// replicating at world origin `(-16, -16)` aligns major dots to `(128k, 128m)` and minor dots to `(32i, 32j)`.
    private func buildTiles(inkColor: UIColor) -> DraftingGridTiles {
        let tileSize = CGSize(width: Self.tilePeriod, height: Self.tilePeriod)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2.0
        format.opaque = false
        format.preferredRange = .standard

        let minorRadius: CGFloat = 0.85
        let minorDiameter = minorRadius * 2.0
        let minorUIImage = UIGraphicsImageRenderer(size: tileSize, format: format).image { _ in
            inkColor.setFill()
            for col in 0..<8 {
                for row in 0..<8 {
                    if col % 4 == 0 && row % 4 == 0 { continue }
                    let cx = 16.0 + CGFloat(col) * 32.0
                    let cy = 16.0 + CGFloat(row) * 32.0
                    let rect = CGRect(
                        x: cx - minorRadius,
                        y: cy - minorRadius,
                        width: minorDiameter,
                        height: minorDiameter
                    )
                    UIBezierPath(ovalIn: rect).fill()
                }
            }
        }

        let majorRadius: CGFloat = 1.28
        let majorDiameter = majorRadius * 2.0
        let majorUIImage = UIGraphicsImageRenderer(size: tileSize, format: format).image { _ in
            inkColor.setFill()
            for col in stride(from: 0, to: 8, by: 4) {
                for row in stride(from: 0, to: 8, by: 4) {
                    let cx = 16.0 + CGFloat(col) * 32.0
                    let cy = 16.0 + CGFloat(row) * 32.0
                    let rect = CGRect(
                        x: cx - majorRadius,
                        y: cy - majorRadius,
                        width: majorDiameter,
                        height: majorDiameter
                    )
                    UIBezierPath(ovalIn: rect).fill()
                }
            }
        }

        return DraftingGridTiles(
            minorTileCG: minorUIImage.cgImage,
            majorTileCG: majorUIImage.cgImage
        )
    }
}

// MARK: - Thread-Safe Static + Per-Selection 120Hz World Geometry Cache

/// Separates **static world-space graph geometry** (built ONCE per `(layoutKey, fontScale)`, independent of selection)
/// from **per-node selection highlight batches** (built lazily & prewarmed off-main-thread for all 24 nodes).
/// Guarantees 0 `NSLock` calls, 0 `Path(roundedRect:)` allocations, 0 `Set.contains`, and 0 fractional CoreText
/// font allocations inside the 120Hz `Canvas` draw closure.
final class TypeclassCanvasRenderCache: @unchecked Sendable {
    static let shared = TypeclassCanvasRenderCache()

    struct AdjacencySnapshot: Sendable {
        let ancestors: Set<String>
        let descendants: Set<String>
        let companions: Set<String>
    }

    struct EdgeLabelSpec: Sendable {
        let text: String
        let worldPoint: CGPoint
        let pillRect: CGRect
        let pillPath: Path
    }

    struct PrecomputedClusterSpec: Sendable {
        let clusterId: String
        let labelZh: String
        let rect: CGRect
        let framePath: Path
        let tickPath: Path
        let titlePoint: CGPoint
        let headerHaloRect: CGRect
        let headerHaloPath: Path
    }

    struct RoutedEdgeGeometry: Sendable {
        let start: CGPoint
        let control1: CGPoint
        let control2: CGPoint
        let end: CGPoint
        let arrowTip: CGPoint
        let arrowLeft: CGPoint
        let arrowRight: CGPoint
        let labelCenter: CGPoint?
    }

    struct NodeTextLayoutSpec: Sendable {
        let textLeft: CGFloat
        let titleFontSize: CGFloat
        let titleCenterY: CGFloat
        let kindFontSize: CGFloat
        let kindCenterY: CGFloat
        let tagRect: CGRect?
        let tagPath: Path?
        let tagCenter: CGPoint?
    }

    struct PrecomputedNodeSpec: Sendable {
        let id: String
        let kindShort: String
        let clusterId: String
        let rect: CGRect
        let center: CGPoint
        let cardPath: Path
        let haloPath: Path
        let notchPath: Path
        let neutralText: NodeTextLayoutSpec
        let selectedText: NodeTextLayoutSpec
        let lineageNoTagText: NodeTextLayoutSpec
        let lineageWithTagText: NodeTextLayoutSpec
    }

    /// Static world-space geometry independent of `selectedNodeId` (built ONCE per layout + fontScale).
    struct StaticWorldGeometry: Sendable {
        let cacheKey: String
        let clusters: [PrecomputedClusterSpec]
        let nodes: [PrecomputedNodeSpec]
        let nodesById: [String: PrecomputedNodeSpec]
        let routedEdgesById: [String: RoutedEdgeGeometry]
        let allSuperCurves: Path
        let allSuperArrows: Path
        let allSuperLabels: [EdgeLabelSpec]
        let allConceptCurves: Path
        let allConceptArrows: Path
        let allConceptLabels: [EdgeLabelSpec]
    }

    struct OrderedNodeDrawItem: Sendable {
        let spec: PrecomputedNodeSpec
        let role: GraphNodeRole
    }

    /// Dynamic selection overlay cached per `(layoutKey, fontScale, selectedNodeId, showConceptualEdges)`.
    struct SelectionOverlayBatch: Sendable {
        let activeClusterId: String?
        let dimmedConceptCurves: Path
        let dimmedConceptArrows: Path
        let ancestorCurves: Path
        let ancestorArrows: Path
        let ancestorLabels: [EdgeLabelSpec]
        let descendantCurves: Path
        let descendantArrows: Path
        let descendantLabels: [EdgeLabelSpec]
        let conceptualActiveCurves: Path
        let conceptualActiveArrows: Path
        let conceptualActiveLabels: [EdgeLabelSpec]
        let orderedNodes: [OrderedNodeDrawItem]
    }

    private let lock = NSLock()
    private var staticCache: [String: StaticWorldGeometry] = [:]
    private var selectionCache: [String: SelectionOverlayBatch] = [:]
    private var prewarmedKeys: Set<String> = []

    private init() {}

    func evictSelectionOverlays() {
        lock.lock()
        selectionCache.removeAll(keepingCapacity: false)
        prewarmedKeys.removeAll(keepingCapacity: false)
        lock.unlock()
    }

    func evictAll() {
        lock.lock()
        staticCache.removeAll(keepingCapacity: false)
        selectionCache.removeAll(keepingCapacity: false)
        prewarmedKeys.removeAll(keepingCapacity: false)
        lock.unlock()
    }

    func prewarm(
        layout: PrecomputedTypeclassLayout,
        adjacencyById: [String: AdjacencySnapshot],
        fontScale: ReaderFontScale
    ) {
        let prewarmKey = "\(layout.layoutKey)|\(fontScale.rawValue)"
        lock.lock()
        let inserted = prewarmedKeys.insert(prewarmKey).inserted
        lock.unlock()
        guard inserted else { return }

        let staticGeom = staticGeometry(for: layout, fontScale: fontScale)
        for node in layout.nodes {
            let adj = adjacencyById[node.id] ?? AdjacencySnapshot(ancestors: [], descendants: [], companions: [])
            _ = selectionOverlay(
                for: layout,
                staticGeometry: staticGeom,
                selectedNodeId: node.id,
                ancestors: adj.ancestors,
                descendants: adj.descendants,
                companions: adj.companions,
                showConceptualEdges: true
            )
        }
    }

    func cachedStaticGeometry(
        for layout: PrecomputedTypeclassLayout,
        fontScale: ReaderFontScale
    ) -> StaticWorldGeometry? {
        let key = "\(layout.layoutKey)|\(fontScale.rawValue)"
        lock.lock()
        let hit = staticCache[key]
        lock.unlock()
        return hit
    }

    func cachedSelectionOverlay(
        staticGeometryKey: String,
        selectedNodeId: String?,
        showConceptualEdges: Bool
    ) -> SelectionOverlayBatch? {
        let key = "\(staticGeometryKey)|\(selectedNodeId ?? "none")|\(showConceptualEdges ? 1 : 0)"
        lock.lock()
        let hit = selectionCache[key]
        lock.unlock()
        return hit
    }

    func staticGeometry(
        for layout: PrecomputedTypeclassLayout,
        fontScale: ReaderFontScale
    ) -> StaticWorldGeometry {
        let key = "\(layout.layoutKey)|\(fontScale.rawValue)"
        lock.lock()
        if let hit = staticCache[key] {
            lock.unlock()
            return hit
        }
        lock.unlock()

        let built = Self.buildStaticGeometry(key: key, layout: layout, fontScale: fontScale)

        lock.lock()
        if staticCache.count >= 24 {
            staticCache.removeAll(keepingCapacity: true)
        }
        staticCache[key] = built
        lock.unlock()
        return built
    }

    func selectionOverlay(
        for layout: PrecomputedTypeclassLayout,
        staticGeometry: StaticWorldGeometry,
        selectedNodeId: String?,
        ancestors: Set<String>,
        descendants: Set<String>,
        companions: Set<String>,
        showConceptualEdges: Bool
    ) -> SelectionOverlayBatch {
        let key = "\(staticGeometry.cacheKey)|\(selectedNodeId ?? "none")|\(showConceptualEdges ? 1 : 0)"
        lock.lock()
        if let hit = selectionCache[key] {
            lock.unlock()
            return hit
        }
        lock.unlock()

        let built = Self.buildSelectionOverlay(
            layout: layout,
            staticGeometry: staticGeometry,
            selectedNodeId: selectedNodeId,
            ancestors: ancestors,
            descendants: descendants,
            companions: companions,
            showConceptualEdges: showConceptualEdges
        )

        lock.lock()
        if selectionCache.count >= 96 {
            selectionCache.removeAll(keepingCapacity: true)
        }
        selectionCache[key] = built
        lock.unlock()
        return built
    }

    // MARK: - Pure Thread-Safe World Geometry Builders (CoreText Typographic Metrics)

    private static func baseTitleFontSize(for fontScale: ReaderFontScale) -> CGFloat {
        switch fontScale {
        case .compact: return 13.0
        case .standard: return 13.8
        case .comfortable: return 14.2
        case .large: return 14.6
        case .extraLarge: return 15.2
        }
    }

    private static func baseKindFontSize(for fontScale: ReaderFontScale) -> CGFloat {
        switch fontScale {
        case .compact: return 10.8
        case .standard: return 11.5
        case .comfortable: return 11.8
        case .large: return 12.2
        case .extraLarge: return 12.6
        }
    }

    private static func measureMonospacedUnit(text: String, weight: UIFont.Weight) -> (widthPerPt: CGFloat, heightPerPt: CGFloat) {
        let refSize: CGFloat = 20.0
        let font = UIFont.monospacedSystemFont(ofSize: refSize, weight: weight)
        let attr = NSAttributedString(string: text, attributes: [.font: font])
        let bounds = attr.boundingRect(
            with: CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil
        )
        let width = ceil(bounds.width)
        let height = max(ceil(bounds.height), font.lineHeight, refSize * 1.15)
        return (
            widthPerPt: max(width / refSize, 0.2),
            heightPerPt: max(height / refSize, 0.5)
        )
    }

    private static func buildEdgeLabelSpec(text: String, at worldPoint: CGPoint, isHighlighted: Bool) -> EdgeLabelSpec {
        let fontSize: CGFloat = 9.8
        let unit = measureMonospacedUnit(text: text, weight: isHighlighted ? .semibold : .medium)
        let measuredW = unit.widthPerPt * fontSize * 1.04
        let measuredH = unit.heightPerPt * fontSize
        let pillW = measuredW + 15.0
        let pillH = measuredH + 6.4
        let pillRect = CGRect(
            x: worldPoint.x - pillW * 0.5,
            y: worldPoint.y - pillH * 0.5,
            width: pillW,
            height: pillH
        )
        return EdgeLabelSpec(
            text: text,
            worldPoint: worldPoint,
            pillRect: pillRect,
            pillPath: Path(roundedRect: pillRect, cornerRadius: pillH * 0.5)
        )
    }

    private static func appendRoutedCurve(of geom: RoutedEdgeGeometry, to path: inout Path) {
        path.move(to: geom.start)
        path.addCurve(to: geom.end, control1: geom.control1, control2: geom.control2)
    }

    private static func appendRoutedArrow(of geom: RoutedEdgeGeometry, to path: inout Path) {
        path.move(to: geom.arrowTip)
        path.addLine(to: geom.arrowLeft)
        path.addLine(to: geom.arrowRight)
        path.closeSubpath()
    }

    private static func cubicPoint(start: CGPoint, c1: CGPoint, c2: CGPoint, end: CGPoint, t: CGFloat) -> CGPoint {
        let u = 1.0 - t
        let uu = u * u
        let tt = t * t
        let uuu = uu * u
        let ttt = tt * t
        return CGPoint(
            x: uuu * start.x + 3.0 * uu * t * c1.x + 3.0 * u * tt * c2.x + ttt * end.x,
            y: uuu * start.y + 3.0 * uu * t * c1.y + 3.0 * u * tt * c2.y + ttt * end.y
        )
    }

    private static func makeArrowVertices(
        at tip: CGPoint,
        direction: CGVector,
        size: CGFloat
    ) -> (tip: CGPoint, left: CGPoint, right: CGPoint) {
        let length = hypot(direction.dx, direction.dy)
        guard length > 0.001 else { return (tip, tip, tip) }
        let ux = direction.dx / length
        let uy = direction.dy / length
        let px = -uy
        let py = ux
        let base = CGPoint(x: tip.x - ux * size, y: tip.y - uy * size)
        let left = CGPoint(x: base.x + px * size * 0.44, y: base.y + py * size * 0.44)
        let right = CGPoint(x: base.x - px * size * 0.44, y: base.y - py * size * 0.44)
        return (tip, left, right)
    }

    /// Corridor-aware conceptual edge router:
    /// Detects whenever a cross-cluster conceptual cubic Bézier curve (such as `Monad -> Comonad`)
    /// intersects the top `34pt` header band of any intermediate cluster box (e.g. `traversal-dual`)
    /// or any cluster title halo, and smoothly biases the curve & label pill through the open
    /// inter-cluster corridor with zero text or card collisions.
    private static func buildRoutedEdges(
        layout: PrecomputedTypeclassLayout,
        clusters: [PrecomputedClusterSpec]
    ) -> [String: RoutedEdgeGeometry] {
        let clusterById = Dictionary(uniqueKeysWithValues: clusters.map { ($0.clusterId, $0) })
        let headerBandById: [String: CGRect] = Dictionary(uniqueKeysWithValues: clusters.map { spec in
            (spec.clusterId, CGRect(x: spec.rect.minX, y: spec.rect.minY, width: spec.rect.width, height: 34.0))
        })

        var placedLabels: [CGRect] = []
        for item in layout.edges where item.isSuperclass {
            if let text = item.labelText, let pt = item.labelCenter {
                let w = max(56, CGFloat(text.count) * 11.0 + 16)
                placedLabels.append(CGRect(x: pt.x - w * 0.5, y: pt.y - 10.5, width: w, height: 21.0))
            }
        }

        func defaultGeometry(for item: PrecomputedTypeclassEdge) -> RoutedEdgeGeometry {
            RoutedEdgeGeometry(
                start: item.start,
                control1: item.control1,
                control2: item.control2,
                end: item.end,
                arrowTip: item.arrowTip,
                arrowLeft: item.arrowLeft,
                arrowRight: item.arrowRight,
                labelCenter: item.labelCenter
            )
        }

        func evaluateCurve(
            start: CGPoint,
            c1: CGPoint,
            c2: CGPoint,
            end: CGPoint,
            srcId: String,
            dstId: String,
            srcClusterId: String,
            dstClusterId: String
        ) -> (score: CGFloat, interHeaderHits: Int, titleHaloHits: Int, nodeHits: Int) {
            var interHeaderHits = 0
            var titleHaloHits = 0
            var nodeHits = 0
            var oobHits = 0
            var curveLength: CGFloat = 0
            var prev = start
            let canvasBounds = CGRect(origin: .zero, size: layout.canvasSize).insetBy(dx: 10, dy: 10)

            for step in 1...27 {
                let t = CGFloat(step) / 28.0
                let pt = cubicPoint(start: start, c1: c1, c2: c2, end: end, t: t)
                curveLength += hypot(pt.x - prev.x, pt.y - prev.y)
                prev = pt

                if !canvasBounds.contains(pt) {
                    oobHits += 1
                }
                for node in layout.nodes where node.id != srcId && node.id != dstId {
                    if node.rect.insetBy(dx: -7, dy: -7).contains(pt) {
                        nodeHits += 1
                        break
                    }
                }
                for cluster in clusters {
                    if cluster.clusterId != srcClusterId && cluster.clusterId != dstClusterId,
                       let band = headerBandById[cluster.clusterId],
                       band.insetBy(dx: -3, dy: -3).contains(pt) {
                        interHeaderHits += 1
                        break
                    }
                }
                for cluster in clusters {
                    if cluster.headerHaloRect.insetBy(dx: -5, dy: -5).contains(pt) {
                        titleHaloHits += 1
                        break
                    }
                }
            }

            let score = CGFloat(interHeaderHits) * 1200.0
                + CGFloat(titleHaloHits) * 800.0
                + CGFloat(nodeHits) * 240.0
                + CGFloat(oobHits) * 600.0
                + curveLength * 0.02
            return (score, interHeaderHits, titleHaloHits, nodeHits)
        }

        func chooseOpenLabelPoint(
            text: String,
            start: CGPoint,
            c1: CGPoint,
            c2: CGPoint,
            end: CGPoint
        ) -> CGPoint {
            let estW = max(58, CGFloat(text.count) * 11.5 + 18)
            let estH: CGFloat = 22
            let candidateTs: [CGFloat] = [0.52, 0.48, 0.58, 0.42, 0.64, 0.36, 0.70]
            let normalOffsets: [CGFloat] = [0, -14, 14, -26, 26]
            let dx = end.x - start.x
            let dy = end.y - start.y
            let len = max(hypot(dx, dy), 1)
            let nx = -dy / len
            let ny = dx / len

            for t in candidateTs {
                let base = cubicPoint(start: start, c1: c1, c2: c2, end: end, t: t)
                for off in normalOffsets {
                    let pt = CGPoint(x: base.x + nx * off, y: base.y + ny * off)
                    let rect = CGRect(x: pt.x - estW * 0.5, y: pt.y - estH * 0.5, width: estW, height: estH)
                    let hitsNode = layout.nodes.contains { $0.rect.insetBy(dx: -6, dy: -6).intersects(rect) }
                    let hitsHeader = clusters.contains {
                        $0.headerHaloRect.insetBy(dx: -6, dy: -6).intersects(rect)
                            || (headerBandById[$0.clusterId]?.insetBy(dx: -2, dy: -2).intersects(rect) ?? false)
                    }
                    let hitsLabel = placedLabels.contains { $0.insetBy(dx: -4, dy: -4).intersects(rect) }
                    if !hitsNode && !hitsHeader && !hitsLabel {
                        placedLabels.append(rect)
                        return pt
                    }
                }
            }

            let fallback = cubicPoint(start: start, c1: c1, c2: c2, end: end, t: 0.52)
            placedLabels.append(CGRect(x: fallback.x - estW * 0.5, y: fallback.y - estH * 0.5, width: estW, height: estH))
            return fallback
        }

        var result: [String: RoutedEdgeGeometry] = [:]
        result.reserveCapacity(layout.edges.count)

        for item in layout.edges {
            guard !item.isSuperclass,
                  let src = layout.nodesById[item.edge.from],
                  let dst = layout.nodesById[item.edge.to],
                  src.node.cluster != dst.node.cluster,
                  let srcCluster = clusterById[src.node.cluster],
                  let dstCluster = clusterById[dst.node.cluster] else {
                result[item.id] = defaultGeometry(for: item)
                continue
            }

            let baseEval = evaluateCurve(
                start: item.start,
                c1: item.control1,
                c2: item.control2,
                end: item.end,
                srcId: src.id,
                dstId: dst.id,
                srcClusterId: srcCluster.clusterId,
                dstClusterId: dstCluster.clusterId
            )

            let labelHitsHeader: Bool = {
                guard let label = item.labelText, let pt = item.labelCenter else { return false }
                let estW = max(58, CGFloat(label.count) * 11.5 + 18)
                let rect = CGRect(x: pt.x - estW * 0.5, y: pt.y - 11, width: estW, height: 22)
                return clusters.contains {
                    $0.headerHaloRect.insetBy(dx: -4, dy: -4).intersects(rect)
                        || (($0.clusterId != srcCluster.clusterId && $0.clusterId != dstCluster.clusterId)
                            && (headerBandById[$0.clusterId]?.intersects(rect) ?? false))
                }
            }()

            guard baseEval.interHeaderHits > 0 || baseEval.titleHaloHits > 0 || labelHitsHeader else {
                if let label = item.labelText, let pt = item.labelCenter {
                    let estW = max(58, CGFloat(label.count) * 11.5 + 18)
                    placedLabels.append(CGRect(x: pt.x - estW * 0.5, y: pt.y - 11, width: estW, height: 22))
                }
                result[item.id] = defaultGeometry(for: item)
                continue
            }

            // Identify offending intermediate clusters whose top 34pt header band was crossed
            var offendingClusters: [PrecomputedClusterSpec] = []
            for cluster in clusters where cluster.clusterId != srcCluster.clusterId && cluster.clusterId != dstCluster.clusterId {
                guard let band = headerBandById[cluster.clusterId] else { continue }
                for step in 1...23 {
                    let pt = cubicPoint(start: item.start, c1: item.control1, c2: item.control2, end: item.end, t: CGFloat(step) / 24.0)
                    if band.insetBy(dx: -4, dy: -4).contains(pt) {
                        offendingClusters.append(cluster)
                        break
                    }
                }
            }

            var endOptions: [CGPoint] = [item.end]
            if dst.rect.minY - dstCluster.rect.minY < 64.0 {
                endOptions.append(CGPoint(x: dst.rect.minX + dst.rect.width * 0.22, y: dst.rect.minY))
                endOptions.append(CGPoint(x: dst.rect.minX + dst.rect.width * 0.78, y: dst.rect.minY))
            }

            var candidates: [(start: CGPoint, c1: CGPoint, c2: CGPoint, end: CGPoint)] = [
                (item.start, item.control1, item.control2, item.end)
            ]

            for candEnd in endOptions {
                for offending in offendingClusters {
                    let corridorX: CGFloat = srcCluster.rect.maxX < offending.rect.minX
                        ? (srcCluster.rect.maxX + offending.rect.minX) * 0.5
                        : (offending.rect.minX - 19.0)
                    let corridorYBelow: CGFloat = offending.rect.maxY < dstCluster.rect.minY
                        ? (offending.rect.maxY + dstCluster.rect.minY) * 0.5
                        : (offending.rect.maxY + 19.0)
                    let corridorYAbove: CGFloat = offending.rect.minY - 19.0

                    // Below/left inter-cluster channel (primary clean corridor for Monad -> Comonad around traversal-dual)
                    for biasY in [CGFloat(24), 48, 70] {
                        candidates.append((
                            item.start,
                            CGPoint(x: corridorX, y: corridorYBelow + biasY),
                            CGPoint(x: candEnd.x - 38.0, y: corridorYBelow - 13.0),
                            candEnd
                        ))
                        candidates.append((
                            item.start,
                            CGPoint(x: corridorX, y: corridorYBelow + biasY),
                            CGPoint(x: corridorX + 120.0, y: corridorYBelow),
                            candEnd
                        ))
                    }

                    // Upper inter-cluster corridor arcing cleanly above offending header band
                    candidates.append((
                        item.start,
                        CGPoint(x: item.start.x - 90.0, y: corridorYAbove),
                        CGPoint(x: corridorX, y: corridorYAbove),
                        candEnd
                    ))
                    candidates.append((
                        item.start,
                        CGPoint(x: corridorX, y: corridorYAbove),
                        CGPoint(x: corridorX, y: candEnd.y - 40.0),
                        candEnd
                    ))
                }

                // Above-destination-cluster channel clearing destination title halo
                let dstAboveY = dstCluster.rect.minY - 19.0
                for dxBias in [CGFloat(0), 70, 140] {
                    candidates.append((
                        item.start,
                        CGPoint(x: item.start.x + dxBias, y: dstAboveY),
                        CGPoint(x: candEnd.x, y: dstAboveY - 12.0),
                        candEnd
                    ))
                }

                // Normal-offset sweeps
                let dx = candEnd.x - item.start.x
                let dy = candEnd.y - item.start.y
                let len = max(hypot(dx, dy), 1)
                let nx = -dy / len
                let ny = dx / len
                for mag in [CGFloat(70), 120, 175] {
                    for sign in [CGFloat(1), -1] {
                        candidates.append((
                            item.start,
                            CGPoint(x: item.control1.x + nx * mag * sign, y: item.control1.y + ny * mag * sign),
                            CGPoint(x: item.control2.x + nx * mag * sign, y: item.control2.y + ny * mag * sign),
                            candEnd
                        ))
                    }
                }
            }

            var bestCand = candidates[0]
            var bestScore = baseEval.score
            for cand in candidates.dropFirst() {
                let eval = evaluateCurve(
                    start: cand.start,
                    c1: cand.c1,
                    c2: cand.c2,
                    end: cand.end,
                    srcId: src.id,
                    dstId: dst.id,
                    srcClusterId: srcCluster.clusterId,
                    dstClusterId: dstCluster.clusterId
                )
                if eval.score < bestScore {
                    bestScore = eval.score
                    bestCand = cand
                }
            }

            let tangent = CGVector(dx: bestCand.end.x - bestCand.c2.x, dy: bestCand.end.y - bestCand.c2.y)
            let arrow = makeArrowVertices(at: bestCand.end, direction: tangent, size: 8.0)
            let newLabelCenter: CGPoint? = item.labelText.map { text in
                chooseOpenLabelPoint(
                    text: text,
                    start: bestCand.start,
                    c1: bestCand.c1,
                    c2: bestCand.c2,
                    end: bestCand.end
                )
            }

            result[item.id] = RoutedEdgeGeometry(
                start: bestCand.start,
                control1: bestCand.c1,
                control2: bestCand.c2,
                end: bestCand.end,
                arrowTip: arrow.tip,
                arrowLeft: arrow.left,
                arrowRight: arrow.right,
                labelCenter: newLabelCenter
            )
        }

        return result
    }

    private static func buildStaticGeometry(
        key: String,
        layout: PrecomputedTypeclassLayout,
        fontScale: ReaderFontScale
    ) -> StaticWorldGeometry {
        // 1. Precompute cluster frame, tick & 4pt-padded opaque header halo pill world paths
        let clusterTitleFont = UIFont.systemFont(ofSize: 12.5, weight: .semibold)
        let clusters: [PrecomputedClusterSpec] = layout.clusters.map { clusterItem in
            let rect = clusterItem.rect
            let corner = min(StudioRadius.lg, min(rect.width, rect.height) * 0.5)
            let framePath = Path(roundedRect: rect, cornerRadius: corner, style: .continuous)
            let tickRect = CGRect(x: rect.minX + 16.0, y: rect.minY + 15.5, width: 2.5, height: 12.0)
            let tickPath = Path(roundedRect: tickRect, cornerRadius: 1.25)
            let titlePoint = CGPoint(x: rect.minX + 25.0, y: rect.minY + 21.5)

            let measuredTitle = (clusterItem.cluster.labelZh as NSString).size(withAttributes: [.font: clusterTitleFont])
            let haloMinX = rect.minX + 12.0 // 4pt left of tick at minX + 16
            let haloMaxX = min(rect.maxX - 10.0, titlePoint.x + ceil(measuredTitle.width) + 6.0)
            let haloHeight = max(22.0, ceil(measuredTitle.height) + 8.0) // 4pt vertical padding top & bottom
            let haloMinY = max(rect.minY + 4.0, titlePoint.y - haloHeight * 0.5)
            let headerHaloRect = CGRect(
                x: haloMinX,
                y: haloMinY,
                width: max(28.0, haloMaxX - haloMinX),
                height: haloHeight
            )
            let headerHaloPath = Path(roundedRect: headerHaloRect, cornerRadius: StudioRadius.xs, style: .continuous)

            return PrecomputedClusterSpec(
                clusterId: clusterItem.cluster.id,
                labelZh: clusterItem.cluster.labelZh,
                rect: rect,
                framePath: framePath,
                tickPath: tickPath,
                titlePoint: titlePoint,
                headerHaloRect: headerHaloRect,
                headerHaloPath: headerHaloPath
            )
        }

        // 2. Corridor-aware conceptual edge routing + static world edge batches
        let routedEdgesById = buildRoutedEdges(layout: layout, clusters: clusters)

        var allSuperCurves = Path()
        var allSuperArrows = Path()
        var allSuperLabels: [EdgeLabelSpec] = []
        var allConceptCurves = Path()
        var allConceptArrows = Path()
        var allConceptLabels: [EdgeLabelSpec] = []

        for item in layout.edges {
            let geom = routedEdgesById[item.id] ?? RoutedEdgeGeometry(
                start: item.start,
                control1: item.control1,
                control2: item.control2,
                end: item.end,
                arrowTip: item.arrowTip,
                arrowLeft: item.arrowLeft,
                arrowRight: item.arrowRight,
                labelCenter: item.labelCenter
            )
            if item.isSuperclass {
                appendRoutedCurve(of: geom, to: &allSuperCurves)
                appendRoutedArrow(of: geom, to: &allSuperArrows)
                if let label = item.labelText, let pt = geom.labelCenter {
                    allSuperLabels.append(buildEdgeLabelSpec(text: label, at: pt, isHighlighted: false))
                }
            } else {
                appendRoutedCurve(of: geom, to: &allConceptCurves)
                appendRoutedArrow(of: geom, to: &allConceptArrows)
                if let label = item.labelText, let pt = geom.labelCenter {
                    allConceptLabels.append(buildEdgeLabelSpec(text: label, at: pt, isHighlighted: false))
                }
            }
        }

        // 3. Precompute all 28 node cards, halo rings, left notches & constant world-space text layouts
        let desiredTitleSize = baseTitleFontSize(for: fontScale)
        let desiredKindSize = baseKindFontSize(for: fontScale)
        let tagFontSize: CGFloat = 8.4
        let tagUnit = measureMonospacedUnit(text: "超类", weight: .semibold)
        let tagPillSize = CGSize(
            width: tagUnit.widthPerPt * tagFontSize * 1.04 + 8.5,
            height: tagUnit.heightPerPt * tagFontSize + 3.2
        )

        var nodes: [PrecomputedNodeSpec] = []
        nodes.reserveCapacity(layout.nodes.count)
        var nodesById: [String: PrecomputedNodeSpec] = [:]
        nodesById.reserveCapacity(layout.nodes.count)

        for item in layout.nodes {
            let rect = item.rect
            let cornerRadius = min(StudioRadius.sm, min(rect.width, rect.height) * 0.5)
            let cardPath = Path(roundedRect: rect, cornerRadius: cornerRadius, style: .continuous)
            let haloRect = rect.insetBy(dx: -3.6, dy: -3.6)
            let haloPath = Path(roundedRect: haloRect, cornerRadius: cornerRadius + 3.6, style: .continuous)

            let notchW: CGFloat = 3.0
            let notchH = min(rect.height * 0.52, 28.0)
            let notchRect = CGRect(
                x: rect.minX + 9.5,
                y: rect.midY - notchH * 0.5,
                width: notchW,
                height: notchH
            )
            let notchPath = Path(roundedRect: notchRect, cornerRadius: notchW * 0.5)

            let titleSemiUnit = measureMonospacedUnit(text: item.node.id, weight: .semibold)
            let titleBoldUnit = measureMonospacedUnit(text: item.node.id, weight: .bold)
            let kindUnit = measureMonospacedUnit(text: item.node.kindShort, weight: .medium)

            func makeTextLayout(
                hasNotch: Bool,
                includeTag: Bool,
                titleUnit: (widthPerPt: CGFloat, heightPerPt: CGFloat)
            ) -> NodeTextLayoutSpec {
                let padLeft: CGFloat = hasNotch ? 9.5 : 11.5
                let padRight: CGFloat = 9.5
                let textLeft = rect.minX + padLeft + (hasNotch ? (notchW + 7.0) : 0)
                let textRight = rect.maxX - padRight
                let availableWidth = max(24.0, textRight - textLeft)
                let reservedTagWidth: CGFloat = includeTag ? (tagPillSize.width + 4.0) : 0
                let titleMaxWidth = max(20.0, availableWidth - reservedTagWidth)

                let measuredTitleW = titleUnit.widthPerPt * desiredTitleSize
                let fittedTitleSize: CGFloat = measuredTitleW > titleMaxWidth
                    ? max(6.0, desiredTitleSize * max(0.68, (titleMaxWidth / max(measuredTitleW, 1)) * 0.975))
                    : desiredTitleSize
                let titleHeight = titleUnit.heightPerPt * fittedTitleSize

                let measuredKindW = kindUnit.widthPerPt * desiredKindSize
                let fittedKindSize: CGFloat = measuredKindW > availableWidth
                    ? max(6.0, desiredKindSize * max(0.66, (availableWidth / max(measuredKindW, 1)) * 0.975))
                    : desiredKindSize
                let kindHeight = kindUnit.heightPerPt * fittedKindSize

                let rowSpacing: CGFloat = 2.4
                let totalTextH = titleHeight + rowSpacing + kindHeight
                let textTop = rect.midY - totalTextH * 0.5
                let titleCenterY = textTop + titleHeight * 0.5
                let kindCenterY = textTop + titleHeight + rowSpacing + kindHeight * 0.5

                let tagRect: CGRect?
                let tagPath: Path?
                let tagCenter: CGPoint?
                if includeTag {
                    let r = CGRect(
                        x: textRight - tagPillSize.width,
                        y: titleCenterY - tagPillSize.height * 0.5,
                        width: tagPillSize.width,
                        height: tagPillSize.height
                    )
                    tagRect = r
                    tagPath = Path(roundedRect: r, cornerRadius: tagPillSize.height * 0.5)
                    tagCenter = CGPoint(x: r.midX, y: r.midY)
                } else {
                    tagRect = nil
                    tagPath = nil
                    tagCenter = nil
                }

                return NodeTextLayoutSpec(
                    textLeft: textLeft,
                    titleFontSize: fittedTitleSize,
                    titleCenterY: titleCenterY,
                    kindFontSize: fittedKindSize,
                    kindCenterY: kindCenterY,
                    tagRect: tagRect,
                    tagPath: tagPath,
                    tagCenter: tagCenter
                )
            }

            let spec = PrecomputedNodeSpec(
                id: item.node.id,
                kindShort: item.node.kindShort,
                clusterId: item.node.cluster,
                rect: rect,
                center: item.center,
                cardPath: cardPath,
                haloPath: haloPath,
                notchPath: notchPath,
                neutralText: makeTextLayout(hasNotch: false, includeTag: false, titleUnit: titleSemiUnit),
                selectedText: makeTextLayout(hasNotch: true, includeTag: false, titleUnit: titleBoldUnit),
                lineageNoTagText: makeTextLayout(hasNotch: true, includeTag: false, titleUnit: titleSemiUnit),
                lineageWithTagText: makeTextLayout(hasNotch: true, includeTag: true, titleUnit: titleSemiUnit)
            )
            nodes.append(spec)
            nodesById[spec.id] = spec
        }

        return StaticWorldGeometry(
            cacheKey: key,
            clusters: clusters,
            nodes: nodes,
            nodesById: nodesById,
            routedEdgesById: routedEdgesById,
            allSuperCurves: allSuperCurves,
            allSuperArrows: allSuperArrows,
            allSuperLabels: allSuperLabels,
            allConceptCurves: allConceptCurves,
            allConceptArrows: allConceptArrows,
            allConceptLabels: allConceptLabels
        )
    }

    private static func buildSelectionOverlay(
        layout: PrecomputedTypeclassLayout,
        staticGeometry: StaticWorldGeometry,
        selectedNodeId: String?,
        ancestors: Set<String>,
        descendants: Set<String>,
        companions: Set<String>,
        showConceptualEdges: Bool
    ) -> SelectionOverlayBatch {
        var dimmedConceptCurves = Path()
        var dimmedConceptArrows = Path()

        var ancestorCurves = Path()
        var ancestorArrows = Path()
        var ancestorLabels: [EdgeLabelSpec] = []

        var descendantCurves = Path()
        var descendantArrows = Path()
        var descendantLabels: [EdgeLabelSpec] = []

        var conceptualActiveCurves = Path()
        var conceptualActiveArrows = Path()
        var conceptualActiveLabels: [EdgeLabelSpec] = []

        if let selectedId = selectedNodeId {
            for item in layout.edges {
                let geom = staticGeometry.routedEdgesById[item.id] ?? RoutedEdgeGeometry(
                    start: item.start,
                    control1: item.control1,
                    control2: item.control2,
                    end: item.end,
                    arrowTip: item.arrowTip,
                    arrowLeft: item.arrowLeft,
                    arrowRight: item.arrowRight,
                    labelCenter: item.labelCenter
                )
                let from = item.edge.from
                let to = item.edge.to
                if item.isSuperclass {
                    if (from == selectedId || ancestors.contains(from)) && (to == selectedId || ancestors.contains(to)) {
                        appendRoutedCurve(of: geom, to: &ancestorCurves)
                        appendRoutedArrow(of: geom, to: &ancestorArrows)
                        if let label = item.labelText, let pt = geom.labelCenter {
                            ancestorLabels.append(buildEdgeLabelSpec(text: label, at: pt, isHighlighted: true))
                        }
                    } else if (from == selectedId || descendants.contains(from)) && (to == selectedId || descendants.contains(to)) {
                        appendRoutedCurve(of: geom, to: &descendantCurves)
                        appendRoutedArrow(of: geom, to: &descendantArrows)
                        if let label = item.labelText, let pt = geom.labelCenter {
                            descendantLabels.append(buildEdgeLabelSpec(text: label, at: pt, isHighlighted: true))
                        }
                    }
                } else if showConceptualEdges {
                    if from == selectedId || to == selectedId {
                        appendRoutedCurve(of: geom, to: &conceptualActiveCurves)
                        appendRoutedArrow(of: geom, to: &conceptualActiveArrows)
                        if let label = item.labelText, let pt = geom.labelCenter {
                            conceptualActiveLabels.append(buildEdgeLabelSpec(text: label, at: pt, isHighlighted: true))
                        }
                    } else {
                        appendRoutedCurve(of: geom, to: &dimmedConceptCurves)
                        appendRoutedArrow(of: geom, to: &dimmedConceptArrows)
                    }
                }
            }
        } else if showConceptualEdges {
            dimmedConceptCurves = staticGeometry.allConceptCurves
            dimmedConceptArrows = staticGeometry.allConceptArrows
        }

        // Pre-sort all 24 nodes into exact z-draw order ONCE per selection (zero 5-pass loops or Set.contains at 120Hz!)
        var buckets: [[OrderedNodeDrawItem]] = Array(repeating: [], count: GraphNodeRole.allCases.count)
        for spec in staticGeometry.nodes {
            let role: GraphNodeRole
            if spec.id == selectedNodeId {
                role = .selected
            } else if ancestors.contains(spec.id) {
                role = .ancestor
            } else if descendants.contains(spec.id) {
                role = .descendant
            } else if companions.contains(spec.id) {
                role = .companion
            } else {
                role = .neutral
            }
            buckets[role.rawValue].append(OrderedNodeDrawItem(spec: spec, role: role))
        }
        var orderedNodes: [OrderedNodeDrawItem] = []
        orderedNodes.reserveCapacity(staticGeometry.nodes.count)
        for bucket in buckets {
            orderedNodes.append(contentsOf: bucket)
        }

        let activeClusterId = selectedNodeId.flatMap { staticGeometry.nodesById[$0]?.clusterId }

        return SelectionOverlayBatch(
            activeClusterId: activeClusterId,
            dimmedConceptCurves: dimmedConceptCurves,
            dimmedConceptArrows: dimmedConceptArrows,
            ancestorCurves: ancestorCurves,
            ancestorArrows: ancestorArrows,
            ancestorLabels: ancestorLabels,
            descendantCurves: descendantCurves,
            descendantArrows: descendantArrows,
            descendantLabels: descendantLabels,
            conceptualActiveCurves: conceptualActiveCurves,
            conceptualActiveArrows: conceptualActiveArrows,
            conceptualActiveLabels: conceptualActiveLabels,
            orderedNodes: orderedNodes
        )
    }
}

// MARK: - 120fps Hardware-Accelerated GPU Graph Viewport (`TypeclassWorldBitmapRenderer` & `TypeclassGPUGraphHostView`)

/// Pure `Sendable` concrete RGBA snapshot of an `EditorialPalette` so background zoom-adaptive
/// bitmap rasterization runs off-main-thread with zero Swift concurrency or trait-lookup hazards.
private struct TypeclassBitmapPaletteSnapshot: Sendable {
    struct RGBA: Sendable {
        let r: CGFloat
        let g: CGFloat
        let b: CGFloat
        let a: CGFloat

        init(_ color: Color) {
            let ui = UIColor(color)
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 1
            if ui.getRed(&r, green: &g, blue: &b, alpha: &a) {
                self.r = r; self.g = g; self.b = b; self.a = a
            } else {
                var w: CGFloat = 0
                ui.getWhite(&w, alpha: &a)
                self.r = w; self.g = w; self.b = w; self.a = a
            }
        }

        func uiColor(alphaMultiplier: CGFloat = 1.0) -> UIColor {
            UIColor(red: r, green: g, blue: b, alpha: a * alphaMultiplier)
        }

        func cgColor(alphaMultiplier: CGFloat = 1.0) -> CGColor {
            uiColor(alphaMultiplier: alphaMultiplier).cgColor
        }

        func blendedOpaque(over background: RGBA, alpha: CGFloat) -> CGColor {
            let aClamped = min(max(alpha * a, 0.0), 1.0)
            let inv = 1.0 - aClamped
            return UIColor(
                red: r * aClamped + background.r * inv,
                green: g * aClamped + background.g * inv,
                blue: b * aClamped + background.b * inv,
                alpha: 1.0
            ).cgColor
        }
    }

    let cacheKey: String
    let isDark: Bool
    let isHighContrast: Bool

    let canvas: RGBA
    let folio: RGBA
    let elevatedSurface: RGBA
    let linen: RGBA
    let ink: RGBA
    let secondaryInk: RGBA
    let mutedInk: RGBA
    let accent: RGBA
    let accentDeep: RGBA
    let accentTint: RGBA
    let accentForeground: RGBA
    let jade: RGBA
    let jadeTint: RGBA
    let warn: RGBA
    let hairline: RGBA
    let structuralRule: RGBA

    init(concretePalette p: EditorialPalette) {
        self.cacheKey = p.cacheKey
        self.isDark = p.isDark
        self.isHighContrast = p.isHighContrast
        self.canvas = RGBA(p.canvas)
        self.folio = RGBA(p.folio)
        self.elevatedSurface = RGBA(p.elevatedSurface)
        self.linen = RGBA(p.linen)
        self.ink = RGBA(p.ink)
        self.secondaryInk = RGBA(p.secondaryInk)
        self.mutedInk = RGBA(p.mutedInk)
        self.accent = RGBA(p.accent)
        self.accentDeep = RGBA(p.accentDeep)
        self.accentTint = RGBA(p.accentTint)
        self.accentForeground = RGBA(p.accentForeground)
        self.jade = RGBA(p.jade)
        self.jadeTint = RGBA(p.jadeTint)
        self.warn = RGBA(p.warn)
        self.hairline = RGBA(p.hairline)
        self.structuralRule = RGBA(p.structuralRule)
    }
}

private final class TypeclassRenderedOverlayBitmap: NSObject {
    let worldFrame: CGRect
    let cgImage: CGImage

    init(worldFrame: CGRect, cgImage: CGImage) {
        self.worldFrame = worldFrame
        self.cgImage = cgImage
    }
}

private final class TypeclassRenderedStaticBitmap: NSObject {
    let cgImage: CGImage

    init(cgImage: CGImage) {
        self.cgImage = cgImage
    }
}

/// Cross-file memory-hygiene facade for evicting compact iPhone Graph bitmaps & overlays when leaving the tab
/// or responding to memory pressure (preserves iPad Regular cache headroom 100%).
enum TypeclassGraphMemoryManager {
    static func configureCompactBudget(_ isCompact: Bool) {
        TypeclassWorldBitmapCache.shared.configureBudget(isCompact: isCompact)
    }

    static func evictCompactCaches() {
        TypeclassWorldBitmapCache.shared.evictAll()
        TypeclassCanvasRenderCache.shared.evictSelectionOverlays()
    }
}

/// Thread-safe bounded `NSCache` + pure UIKit `UIGraphicsImageRenderer` (`NSAttributedString.draw` + `CGContext`)
/// baking Layer 2 (static world graph) and Layer 3 (tightly-cropped selection overlay) into standard-sRGB 8-bit
/// GPU-backed `CGImage`s. Strictly ZERO per-frame CPU drawing during 120Hz pan or pinch-zoom!
private final class TypeclassWorldBitmapCache: @unchecked Sendable {
    static let shared = TypeclassWorldBitmapCache()

    private let budgetLock = NSLock()
    private var isCompactBudgetActive: Bool = false
    private var memoryWarningObserver: NSObjectProtocol?

    private let staticCache: NSCache<NSString, TypeclassRenderedStaticBitmap> = {
        let c = NSCache<NSString, TypeclassRenderedStaticBitmap>()
        c.totalCostLimit = 44 * 1024 * 1024 // ~44 MB cap on Regular iPad (tightened to 12 MB on Compact iPhone)
        c.countLimit = 8
        return c
    }()

    private let overlayCache: NSCache<NSString, TypeclassRenderedOverlayBitmap> = {
        let c = NSCache<NSString, TypeclassRenderedOverlayBitmap>()
        c.totalCostLimit = 28 * 1024 * 1024 // ~28 MB cap on Regular iPad (tightened to 8 MB on Compact iPhone)
        c.countLimit = 16
        return c
    }()

    private init() {
        memoryWarningObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil,
            queue: nil
        ) { _ in
            TypeclassWorldBitmapCache.shared.evictAll()
            TypeclassCanvasRenderCache.shared.evictAll()
            TypeclassDraftingTileCache.shared.evictAll()
        }
    }

    deinit {
        if let memoryWarningObserver {
            NotificationCenter.default.removeObserver(memoryWarningObserver)
        }
    }

    func configureBudget(isCompact: Bool) {
        budgetLock.lock()
        let changed = (isCompactBudgetActive != isCompact)
        isCompactBudgetActive = isCompact
        budgetLock.unlock()
        guard changed else { return }

        if isCompact {
            staticCache.totalCostLimit = 12 * 1024 * 1024
            staticCache.countLimit = 4
            overlayCache.totalCostLimit = 8 * 1024 * 1024
            overlayCache.countLimit = 6
        } else {
            staticCache.totalCostLimit = 44 * 1024 * 1024
            staticCache.countLimit = 8
            overlayCache.totalCostLimit = 28 * 1024 * 1024
            overlayCache.countLimit = 16
        }
    }

    func evictAll() {
        staticCache.removeAllObjects()
        overlayCache.removeAllObjects()
    }

    /// Caps raster scale and maximum pixel dimensions per axis so Compact iPhone bitmaps stay crisp
    /// while cutting peak RSS/memory footprint dramatically vs. unconstrained 3.5× full-world textures.
    static func cappedRasterScale(
        requested: CGFloat,
        canvasSize: CGSize,
        isCompact: Bool
    ) -> CGFloat {
        let maxScale: CGFloat = isCompact ? 3.0 : 3.5
        let maxPixelDim: CGFloat = isCompact ? 1600.0 : 4096.0
        let safeRequested = requested.isFinite ? max(1.0, min(requested, maxScale)) : 2.0
        let longestSide = max(canvasSize.width, canvasSize.height, 1.0)
        let dimCap = max(1.0, maxPixelDim / longestSide)
        return max(1.0, min(safeRequested, dimCap))
    }

    func cachedStaticWorld(key: String) -> CGImage? {
        staticCache.object(forKey: key as NSString)?.cgImage
    }

    func cachedSelectionOverlay(key: String) -> TypeclassRenderedOverlayBitmap? {
        overlayCache.object(forKey: key as NSString)
    }

    static func staticKey(
        staticGeometryKey: String,
        paletteKey: String,
        hasSelection: Bool,
        showConceptualEdges: Bool,
        progressSignature: String,
        rasterScale: CGFloat
    ) -> String {
        let scaleTag = Int((rasterScale * 100).rounded())
        return "\(staticGeometryKey)|\(paletteKey)|sel:\(hasSelection ? 1 : 0)|con:\(showConceptualEdges ? 1 : 0)|pg:\(progressSignature)|s:\(scaleTag)"
    }

    static func overlayKey(
        staticGeometryKey: String,
        paletteKey: String,
        selectedNodeId: String?,
        showConceptualEdges: Bool,
        reduceMotion: Bool,
        progressSignature: String,
        rasterScale: CGFloat
    ) -> String {
        let scaleTag = Int((rasterScale * 100).rounded())
        return "\(staticGeometryKey)|\(paletteKey)|id:\(selectedNodeId ?? "none")|con:\(showConceptualEdges ? 1 : 0)|rm:\(reduceMotion ? 1 : 0)|pg:\(progressSignature)|s:\(scaleTag)"
    }

    func staticWorldImage(
        key: String,
        canvasSize: CGSize,
        staticGeometry: TypeclassCanvasRenderCache.StaticWorldGeometry,
        palette: TypeclassBitmapPaletteSnapshot,
        hasSelection: Bool,
        showConceptualEdges: Bool,
        nodeProgressStates: [String: TypeclassNodeProgressState],
        rasterScale: CGFloat,
        isCompact: Bool = false
    ) -> CGImage? {
        if let hit = staticCache.object(forKey: key as NSString) {
            return hit.cgImage
        }
        let safeScale = Self.cappedRasterScale(requested: rasterScale, canvasSize: canvasSize, isCompact: isCompact)
        guard let cg = Self.renderStaticWorld(
            canvasSize: canvasSize,
            staticGeometry: staticGeometry,
            palette: palette,
            hasSelection: hasSelection,
            showConceptualEdges: showConceptualEdges,
            nodeProgressStates: nodeProgressStates,
            rasterScale: safeScale
        ) else {
            return nil
        }
        let cost = cg.bytesPerRow * cg.height
        staticCache.setObject(TypeclassRenderedStaticBitmap(cgImage: cg), forKey: key as NSString, cost: cost)
        return cg
    }

    func selectionOverlayImage(
        key: String,
        canvasSize: CGSize,
        staticGeometry: TypeclassCanvasRenderCache.StaticWorldGeometry,
        selectionOverlay: TypeclassCanvasRenderCache.SelectionOverlayBatch,
        selectedNodeId: String?,
        showConceptualEdges: Bool,
        reduceMotion: Bool,
        nodeProgressStates: [String: TypeclassNodeProgressState],
        palette: TypeclassBitmapPaletteSnapshot,
        rasterScale: CGFloat,
        isCompact: Bool = false
    ) -> TypeclassRenderedOverlayBitmap? {
        if let hit = overlayCache.object(forKey: key as NSString) {
            return hit
        }
        let safeScale = Self.cappedRasterScale(requested: rasterScale, canvasSize: canvasSize, isCompact: isCompact)
        guard let built = Self.renderSelectionOverlay(
            canvasSize: canvasSize,
            staticGeometry: staticGeometry,
            selectionOverlay: selectionOverlay,
            selectedNodeId: selectedNodeId,
            showConceptualEdges: showConceptualEdges,
            reduceMotion: reduceMotion,
            nodeProgressStates: nodeProgressStates,
            palette: palette,
            rasterScale: safeScale
        ) else {
            return nil
        }
        let cost = built.cgImage.bytesPerRow * built.cgImage.height
        overlayCache.setObject(built, forKey: key as NSString, cost: cost)
        return built
    }

    // MARK: - Layer 2 Renderer: Static World (Clusters + Base Edges + Neutral Node Cards)

    private static func renderStaticWorld(
        canvasSize: CGSize,
        staticGeometry: TypeclassCanvasRenderCache.StaticWorldGeometry,
        palette: TypeclassBitmapPaletteSnapshot,
        hasSelection: Bool,
        showConceptualEdges: Bool,
        nodeProgressStates: [String: TypeclassNodeProgressState],
        rasterScale: CGFloat
    ) -> CGImage? {
        guard canvasSize.width > 1, canvasSize.height > 1 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = max(1.0, min(rasterScale, 4.0))
        format.opaque = false
        format.preferredRange = .standard

        let image = UIGraphicsImageRenderer(size: canvasSize, format: format).image { rendererCtx in
            let cg = rendererCtx.cgContext
            cg.setAllowsAntialiasing(true)
            cg.setShouldAntialias(true)
            cg.setShouldSmoothFonts(false)

            // 1. Neutral architectural cluster frames (headers painted AFTER base edges with opaque halo mask!)
            let clusterFillAlpha: CGFloat = palette.isDark
                ? (hasSelection ? 0.34 : 0.44)
                : (hasSelection ? 0.54 : 0.66)
            let clusterStrokeColor = palette.hairline.cgColor(
                alphaMultiplier: palette.isHighContrast ? 0.95 : (palette.isDark ? 0.75 : 0.88)
            )
            let clusterHeaderHaloFill = palette.folio.blendedOpaque(over: palette.canvas, alpha: clusterFillAlpha)
            let tickColor = palette.mutedInk.cgColor(alphaMultiplier: 0.46)
            let clusterTitleColor = palette.secondaryInk.uiColor(alphaMultiplier: palette.isDark ? 0.78 : 0.84)
            let clusterTitleFont = UIFont.systemFont(ofSize: 12.5, weight: .semibold)

            for cluster in staticGeometry.clusters {
                cg.saveGState()
                cg.addPath(cluster.framePath.cgPath)
                cg.setFillColor(palette.folio.cgColor(alphaMultiplier: clusterFillAlpha))
                cg.fillPath()

                cg.addPath(cluster.framePath.cgPath)
                cg.setStrokeColor(clusterStrokeColor)
                cg.setLineWidth(0.75)
                cg.strokePath()
                cg.restoreGState()
            }

            // 2. Dimmed static superclass spine
            if !staticGeometry.allSuperCurves.isEmpty {
                let superAlpha: CGFloat = hasSelection
                    ? (palette.isDark ? 0.24 : 0.36)
                    : (palette.isDark ? 0.48 : 0.54)
                let superColor = palette.structuralRule.cgColor(alphaMultiplier: superAlpha)
                cg.saveGState()
                cg.addPath(staticGeometry.allSuperCurves.cgPath)
                cg.setStrokeColor(superColor)
                cg.setLineWidth(1.15)
                cg.setLineCap(.round)
                cg.setLineJoin(.round)
                cg.strokePath()

                cg.addPath(staticGeometry.allSuperArrows.cgPath)
                cg.setFillColor(superColor)
                cg.fillPath()
                cg.restoreGState()
            }

            // 3. Dimmed conceptual edges (when toggled on)
            if showConceptualEdges && !staticGeometry.allConceptCurves.isEmpty {
                let conceptColor = palette.mutedInk.cgColor(alphaMultiplier: hasSelection ? 0.14 : 0.30)
                cg.saveGState()
                cg.addPath(staticGeometry.allConceptCurves.cgPath)
                cg.setStrokeColor(conceptColor)
                cg.setLineWidth(0.95)
                cg.setLineCap(.round)
                cg.setLineJoin(.round)
                cg.setLineDash(phase: 0, lengths: [4.5, 3.8])
                cg.strokePath()

                cg.setLineDash(phase: 0, lengths: [])
                cg.addPath(staticGeometry.allConceptArrows.cgPath)
                cg.setFillColor(conceptColor)
                cg.fillPath()
                cg.restoreGState()
            }

            // 3.5 Cluster Header Canvas Halo Mask (AFTER base edges / BEFORE header text — guarantees ZERO edge strikethrough!)
            for cluster in staticGeometry.clusters {
                cg.saveGState()
                cg.addPath(cluster.headerHaloPath.cgPath)
                cg.setFillColor(clusterHeaderHaloFill)
                cg.fillPath()

                cg.addPath(cluster.tickPath.cgPath)
                cg.setFillColor(tickColor)
                cg.fillPath()
                cg.restoreGState()

                drawTextLeading(
                    cluster.labelZh,
                    font: clusterTitleFont,
                    color: clusterTitleColor,
                    at: cluster.titlePoint
                )
            }

            // 4. All 28 node cards in calm neutral state (panoramic 62% legibility boosted kind-signatures)
            let neutralFill: CGColor = hasSelection
                ? (palette.isDark
                    ? palette.folio.cgColor(alphaMultiplier: 0.94)
                    : palette.elevatedSurface.cgColor(alphaMultiplier: 0.94))
                : palette.elevatedSurface.cgColor()
            let neutralStroke: CGColor = palette.structuralRule.cgColor(
                alphaMultiplier: hasSelection
                    ? (palette.isHighContrast ? 0.68 : (palette.isDark ? 0.48 : 0.58))
                    : (palette.isHighContrast ? 0.88 : 0.74)
            )
            let neutralTitleColor: UIColor = hasSelection
                ? palette.ink.uiColor(alphaMultiplier: palette.isHighContrast ? 0.82 : (palette.isDark ? 0.68 : 0.70))
                : palette.ink.uiColor()
            let neutralKindColor: UIColor = hasSelection
                ? palette.secondaryInk.uiColor(alphaMultiplier: palette.isHighContrast ? 0.78 : (palette.isDark ? 0.66 : 0.68))
                : palette.secondaryInk.uiColor(alphaMultiplier: palette.isHighContrast ? 0.96 : (palette.isDark ? 0.86 : 0.84))

            for spec in staticGeometry.nodes {
                let progressState = nodeProgressStates[spec.id] ?? .notStarted
                cg.saveGState()
                cg.addPath(spec.cardPath.cgPath)
                cg.setFillColor(neutralFill)
                cg.fillPath()

                cg.addPath(spec.cardPath.cgPath)
                if progressState == .todayRelevant {
                    cg.setStrokeColor(palette.accent.cgColor(alphaMultiplier: palette.isDark ? 0.92 : 0.88))
                    cg.setLineWidth(1.75)
                } else {
                    cg.setStrokeColor(neutralStroke)
                    cg.setLineWidth(0.80)
                }
                cg.strokePath()
                cg.restoreGState()

                let layoutSpec = spec.neutralText
                drawTextLeading(
                    spec.id,
                    font: UIFont.monospacedSystemFont(ofSize: layoutSpec.titleFontSize, weight: .semibold),
                    color: neutralTitleColor,
                    at: CGPoint(x: layoutSpec.textLeft, y: layoutSpec.titleCenterY)
                )
                drawTextLeading(
                    spec.kindShort,
                    font: UIFont.monospacedSystemFont(ofSize: layoutSpec.kindFontSize, weight: .medium),
                    color: neutralKindColor,
                    at: CGPoint(x: layoutSpec.textLeft, y: layoutSpec.kindCenterY)
                )

                drawNodeProgressIndicator(
                    state: progressState,
                    spec: spec,
                    isSelected: false,
                    hasLineageTag: false,
                    palette: palette,
                    in: cg
                )
            }
        }
        return image.cgImage
    }

    // MARK: - Layer 3 Renderer: Tightly-Cropped Active Selection Overlay (Lineage Beams + Active Cards)

    private static func renderSelectionOverlay(
        canvasSize: CGSize,
        staticGeometry: TypeclassCanvasRenderCache.StaticWorldGeometry,
        selectionOverlay: TypeclassCanvasRenderCache.SelectionOverlayBatch,
        selectedNodeId: String?,
        showConceptualEdges: Bool,
        reduceMotion: Bool,
        nodeProgressStates: [String: TypeclassNodeProgressState],
        palette: TypeclassBitmapPaletteSnapshot,
        rasterScale: CGFloat
    ) -> TypeclassRenderedOverlayBitmap? {
        guard selectedNodeId != nil else { return nil }

        // 1. Compute tight world bounding box covering active cluster, active edges, labels, and active nodes
        var unionRect = CGRect.null
        func include(_ rect: CGRect) {
            guard !rect.isNull, !rect.isEmpty,
                  rect.origin.x.isFinite, rect.origin.y.isFinite,
                  rect.size.width.isFinite, rect.size.height.isFinite else { return }
            unionRect = unionRect.isNull ? rect : unionRect.union(rect)
        }

        let activeCluster = selectionOverlay.activeClusterId.flatMap { id in
            staticGeometry.clusters.first(where: { $0.clusterId == id })
        }
        if let activeCluster {
            include(activeCluster.rect)
        }
        if !selectionOverlay.ancestorCurves.isEmpty {
            include(selectionOverlay.ancestorCurves.boundingRect.insetBy(dx: -8, dy: -8))
            include(selectionOverlay.ancestorArrows.boundingRect.insetBy(dx: -4, dy: -4))
            for lbl in selectionOverlay.ancestorLabels { include(lbl.pillRect) }
        }
        if !selectionOverlay.descendantCurves.isEmpty {
            include(selectionOverlay.descendantCurves.boundingRect.insetBy(dx: -8, dy: -8))
            include(selectionOverlay.descendantArrows.boundingRect.insetBy(dx: -4, dy: -4))
            for lbl in selectionOverlay.descendantLabels { include(lbl.pillRect) }
        }
        if showConceptualEdges && !selectionOverlay.conceptualActiveCurves.isEmpty {
            include(selectionOverlay.conceptualActiveCurves.boundingRect.insetBy(dx: -8, dy: -8))
            include(selectionOverlay.conceptualActiveArrows.boundingRect.insetBy(dx: -4, dy: -4))
            for lbl in selectionOverlay.conceptualActiveLabels { include(lbl.pillRect) }
        }

        let activeNodes = selectionOverlay.orderedNodes.filter { $0.role != .neutral }
        for entry in activeNodes {
            include(entry.spec.rect.insetBy(dx: -14, dy: -14))
        }

        guard !unionRect.isNull, !unionRect.isEmpty else { return nil }

        let padded = unionRect.insetBy(dx: -12, dy: -12)
        let maxAllowed = CGRect(x: -20, y: -20, width: canvasSize.width + 40, height: canvasSize.height + 40)
        let clamped = padded.intersection(maxAllowed)
        let overlayRect = CGRect(
            x: floor(clamped.minX),
            y: floor(clamped.minY),
            width: ceil(clamped.maxX) - floor(clamped.minX),
            height: ceil(clamped.maxY) - floor(clamped.minY)
        )
        guard overlayRect.width > 1, overlayRect.height > 1 else { return nil }

        let format = UIGraphicsImageRendererFormat()
        format.scale = max(1.0, min(rasterScale, 4.0))
        format.opaque = false
        format.preferredRange = .standard

        let image = UIGraphicsImageRenderer(size: overlayRect.size, format: format).image { rendererCtx in
            let cg = rendererCtx.cgContext
            cg.setAllowsAntialiasing(true)
            cg.setShouldAntialias(true)
            cg.setShouldSmoothFonts(false)
            cg.translateBy(x: -overlayRect.minX, y: -overlayRect.minY)

            // 1. Active cluster accent border (header halo + title painted AFTER active edges!)
            if let cluster = activeCluster {
                cg.saveGState()
                cg.addPath(cluster.framePath.cgPath)
                cg.setStrokeColor(palette.structuralRule.cgColor(alphaMultiplier: palette.isDark ? 0.78 : 0.90))
                cg.setLineWidth(1.1)
                cg.strokePath()
                cg.restoreGState()
            }

            // 2. Active lineage beams, curves, arrows & edge label pills
            if !selectionOverlay.ancestorCurves.isEmpty {
                drawLineageBundle(
                    curves: selectionOverlay.ancestorCurves,
                    arrows: selectionOverlay.ancestorArrows,
                    labels: selectionOverlay.ancestorLabels,
                    color: palette.accent,
                    beamWidth: 6.2,
                    beamAlpha: palette.isDark ? 0.22 : 0.13,
                    strokeWidth: 2.0,
                    strokeAlpha: 1.0,
                    dash: nil,
                    borderAlpha: 0.45,
                    palette: palette,
                    in: cg
                )
            }

            if !selectionOverlay.descendantCurves.isEmpty {
                drawLineageBundle(
                    curves: selectionOverlay.descendantCurves,
                    arrows: selectionOverlay.descendantArrows,
                    labels: selectionOverlay.descendantLabels,
                    color: palette.jade,
                    beamWidth: 6.2,
                    beamAlpha: palette.isDark ? 0.20 : 0.12,
                    strokeWidth: 2.0,
                    strokeAlpha: 1.0,
                    dash: nil,
                    borderAlpha: 0.45,
                    palette: palette,
                    in: cg
                )
            }

            if showConceptualEdges && !selectionOverlay.conceptualActiveCurves.isEmpty {
                drawLineageBundle(
                    curves: selectionOverlay.conceptualActiveCurves,
                    arrows: selectionOverlay.conceptualActiveArrows,
                    labels: selectionOverlay.conceptualActiveLabels,
                    color: palette.secondaryInk,
                    beamWidth: 4.4,
                    beamAlpha: palette.isDark ? 0.14 : 0.09,
                    strokeWidth: 1.55,
                    strokeAlpha: 0.84,
                    dash: [5.5, 4.0],
                    borderAlpha: 0.65,
                    palette: palette,
                    in: cg
                )
            }

            // 2.5 Cluster Header Canvas Halo Mask (AFTER active edges / BEFORE header text — mathematically zero strikethrough!)
            let clusterFillAlpha: CGFloat = palette.isDark ? 0.34 : 0.54
            let headerHaloFill = palette.folio.blendedOpaque(over: palette.canvas, alpha: clusterFillAlpha)
            let clusterTitleFont = UIFont.systemFont(ofSize: 12.5, weight: .semibold)
            let neutralTickColor = palette.mutedInk.cgColor(alphaMultiplier: 0.46)
            let neutralTitleColor = palette.secondaryInk.uiColor(alphaMultiplier: palette.isDark ? 0.78 : 0.84)

            for cluster in staticGeometry.clusters where cluster.headerHaloRect.intersects(overlayRect) {
                let isActive = (cluster.clusterId == activeCluster?.clusterId)
                cg.saveGState()
                cg.addPath(cluster.headerHaloPath.cgPath)
                cg.setFillColor(headerHaloFill)
                cg.fillPath()

                cg.addPath(cluster.tickPath.cgPath)
                cg.setFillColor(isActive ? palette.accent.cgColor(alphaMultiplier: 0.88) : neutralTickColor)
                cg.fillPath()
                cg.restoreGState()

                drawTextLeading(
                    cluster.labelZh,
                    font: clusterTitleFont,
                    color: isActive ? palette.ink.uiColor() : neutralTitleColor,
                    at: cluster.titlePoint
                )
            }

            // 3. Active companion, descendant, ancestor & selected node cards (painted opaquely over static cards)
            let tagFont = UIFont.monospacedSystemFont(ofSize: 8.4, weight: .semibold)
            for entry in activeNodes {
                let spec = entry.spec
                let role = entry.role
                let progressState = nodeProgressStates[spec.id] ?? .notStarted

                if role == .selected {
                    cg.saveGState()
                    if !reduceMotion {
                        cg.translateBy(x: spec.center.x, y: spec.center.y)
                        cg.scaleBy(x: 1.036, y: 1.036)
                        cg.translateBy(x: -spec.center.x, y: -spec.center.y)
                    }

                    cg.addPath(spec.haloPath.cgPath)
                    cg.setStrokeColor(palette.accent.cgColor(alphaMultiplier: palette.isDark ? 0.42 : 0.28))
                    cg.setLineWidth(2.0)
                    cg.strokePath()

                    cg.addPath(spec.cardPath.cgPath)
                    cg.setFillColor(palette.accent.cgColor())
                    cg.fillPath()

                    cg.addPath(spec.cardPath.cgPath)
                    let rimColor: CGColor = (progressState == .todayRelevant)
                        ? palette.accentForeground.cgColor(alphaMultiplier: 0.72)
                        : (palette.isDark
                            ? UIColor.white.withAlphaComponent(0.24).cgColor
                            : palette.accentDeep.cgColor(alphaMultiplier: 0.35))
                    cg.setStrokeColor(rimColor)
                    cg.setLineWidth(progressState == .todayRelevant ? 1.75 : 1.2)
                    cg.strokePath()

                    cg.addPath(spec.notchPath.cgPath)
                    cg.setFillColor(palette.accentForeground.cgColor(alphaMultiplier: 0.88))
                    cg.fillPath()

                    let layoutSpec = spec.selectedText
                    drawTextLeading(
                        spec.id,
                        font: UIFont.monospacedSystemFont(ofSize: layoutSpec.titleFontSize, weight: .bold),
                        color: palette.accentForeground.uiColor(),
                        at: CGPoint(x: layoutSpec.textLeft, y: layoutSpec.titleCenterY)
                    )
                    drawTextLeading(
                        spec.kindShort,
                        font: UIFont.monospacedSystemFont(ofSize: layoutSpec.kindFontSize, weight: .medium),
                        color: palette.accentForeground.uiColor(alphaMultiplier: 0.90),
                        at: CGPoint(x: layoutSpec.textLeft, y: layoutSpec.kindCenterY)
                    )

                    drawNodeProgressIndicator(
                        state: progressState,
                        spec: spec,
                        isSelected: true,
                        hasLineageTag: false,
                        palette: palette,
                        in: cg
                    )
                    cg.restoreGState()
                    continue
                }

                cg.saveGState()
                cg.addPath(spec.cardPath.cgPath)
                cg.setFillColor(palette.elevatedSurface.cgColor())
                cg.fillPath()

                switch role {
                case .ancestor:
                    cg.addPath(spec.cardPath.cgPath)
                    cg.setFillColor(palette.accentTint.cgColor(alphaMultiplier: palette.isDark ? 0.55 : 0.48))
                    cg.fillPath()

                    cg.addPath(spec.cardPath.cgPath)
                    cg.setStrokeColor(palette.accent.cgColor(alphaMultiplier: palette.isDark ? 0.86 : 0.82))
                    cg.setLineWidth(progressState == .todayRelevant ? 1.75 : 1.45)
                    cg.strokePath()

                    cg.addPath(spec.notchPath.cgPath)
                    cg.setFillColor(palette.accent.cgColor())
                    cg.fillPath()

                case .descendant:
                    cg.addPath(spec.cardPath.cgPath)
                    cg.setFillColor(palette.jadeTint.cgColor(alphaMultiplier: palette.isDark ? 0.52 : 0.45))
                    cg.fillPath()

                    cg.addPath(spec.cardPath.cgPath)
                    if progressState == .todayRelevant {
                        cg.setStrokeColor(palette.accent.cgColor(alphaMultiplier: palette.isDark ? 0.92 : 0.88))
                        cg.setLineWidth(1.75)
                    } else {
                        cg.setStrokeColor(palette.jade.cgColor(alphaMultiplier: palette.isDark ? 0.76 : 0.70))
                        cg.setLineWidth(1.35)
                    }
                    cg.strokePath()

                    cg.addPath(spec.notchPath.cgPath)
                    cg.setFillColor(palette.jade.cgColor())
                    cg.fillPath()

                case .companion:
                    cg.addPath(spec.cardPath.cgPath)
                    if progressState == .todayRelevant {
                        cg.setStrokeColor(palette.accent.cgColor(alphaMultiplier: palette.isDark ? 0.92 : 0.88))
                        cg.setLineWidth(1.75)
                    } else {
                        cg.setStrokeColor(palette.secondaryInk.cgColor(alphaMultiplier: palette.isDark ? 0.62 : 0.54))
                        cg.setLineWidth(1.2)
                    }
                    cg.strokePath()

                    cg.addPath(spec.notchPath.cgPath)
                    cg.setFillColor(palette.secondaryInk.cgColor(alphaMultiplier: 0.75))
                    cg.fillPath()

                case .neutral, .selected:
                    break
                }
                cg.restoreGState()

                let layoutSpec = spec.lineageWithTagText
                drawTextLeading(
                    spec.id,
                    font: UIFont.monospacedSystemFont(ofSize: layoutSpec.titleFontSize, weight: .semibold),
                    color: palette.ink.uiColor(),
                    at: CGPoint(x: layoutSpec.textLeft, y: layoutSpec.titleCenterY)
                )

                let hasTag = (layoutSpec.tagPath != nil && layoutSpec.tagCenter != nil)
                if let tagPath = layoutSpec.tagPath, let tagCenter = layoutSpec.tagCenter {
                    let tagSpec: (label: String, fg: UIColor, bg: CGColor)? = {
                        switch role {
                        case .ancestor: return ("超类", palette.accent.uiColor(), palette.accentTint.cgColor())
                        case .descendant: return ("子类", palette.jade.uiColor(), palette.jadeTint.cgColor())
                        case .companion: return ("关联", palette.secondaryInk.uiColor(), palette.linen.cgColor())
                        case .neutral, .selected: return nil
                        }
                    }()
                    if let tagSpec {
                        cg.saveGState()
                        cg.addPath(tagPath.cgPath)
                        cg.setFillColor(tagSpec.bg)
                        cg.fillPath()
                        cg.restoreGState()

                        drawTextCentered(tagSpec.label, font: tagFont, color: tagSpec.fg, at: tagCenter)
                    }
                }

                let kindColor: UIColor = (role == .companion)
                    ? palette.secondaryInk.uiColor(alphaMultiplier: 0.88)
                    : palette.secondaryInk.uiColor()
                drawTextLeading(
                    spec.kindShort,
                    font: UIFont.monospacedSystemFont(ofSize: layoutSpec.kindFontSize, weight: .medium),
                    color: kindColor,
                    at: CGPoint(x: layoutSpec.textLeft, y: layoutSpec.kindCenterY)
                )

                drawNodeProgressIndicator(
                    state: progressState,
                    spec: spec,
                    isSelected: false,
                    hasLineageTag: hasTag,
                    palette: palette,
                    in: cg
                )
            }
        }

        guard let cgImage = image.cgImage else { return nil }
        return TypeclassRenderedOverlayBitmap(worldFrame: overlayRect, cgImage: cgImage)
    }

    /// Draws strictly ONE calm primary progress state indicator per node (Plan §2.7):
    /// - `.todayRelevant`: handled via crisp 1.75pt Studio Indigo card border ring (no extra badge)
    /// - `.holeSolved`: tiny crisp Jade checkmark glyph in top-trailing corner (bottom-trailing when lineage pill occupies top-trailing)
    /// - `.chapterRead`: subtle 6pt soft Jade dot
    /// - `.dueReview`: subtle 5.5pt warm amber dot
    /// - `.notStarted`: unchanged neutral card
    private static func drawNodeProgressIndicator(
        state: TypeclassNodeProgressState,
        spec: TypeclassCanvasRenderCache.PrecomputedNodeSpec,
        isSelected: Bool,
        hasLineageTag: Bool,
        palette: TypeclassBitmapPaletteSnapshot,
        in cg: CGContext
    ) {
        let center = CGPoint(
            x: spec.rect.maxX - 10.5,
            y: hasLineageTag ? (spec.rect.maxY - 10.0) : (spec.rect.minY + 10.5)
        )

        switch state {
        case .notStarted, .todayRelevant:
            return

        case .holeSolved:
            cg.saveGState()
            let badgeRadius: CGFloat = 5.6
            let badgeRect = CGRect(
                x: center.x - badgeRadius,
                y: center.y - badgeRadius,
                width: badgeRadius * 2.0,
                height: badgeRadius * 2.0
            )
            cg.setFillColor(
                isSelected
                    ? palette.accentForeground.cgColor(alphaMultiplier: 0.22)
                    : palette.jadeTint.cgColor(alphaMultiplier: palette.isDark ? 0.85 : 0.92)
            )
            cg.fillEllipse(in: badgeRect)

            let checkColor = isSelected
                ? palette.accentForeground.cgColor(alphaMultiplier: 0.96)
                : palette.jade.cgColor(alphaMultiplier: 0.96)
            cg.setStrokeColor(checkColor)
            cg.setLineWidth(1.45)
            cg.setLineCap(.round)
            cg.setLineJoin(.round)
            cg.beginPath()
            cg.move(to: CGPoint(x: center.x - 2.6, y: center.y + 0.1))
            cg.addLine(to: CGPoint(x: center.x - 0.6, y: center.y + 2.1))
            cg.addLine(to: CGPoint(x: center.x + 2.8, y: center.y - 2.1))
            cg.strokePath()
            cg.restoreGState()

        case .chapterRead:
            cg.saveGState()
            let diameter: CGFloat = 6.0
            let dotRect = CGRect(
                x: center.x - diameter * 0.5,
                y: center.y - diameter * 0.5,
                width: diameter,
                height: diameter
            )
            cg.setFillColor(
                isSelected
                    ? palette.accentForeground.cgColor(alphaMultiplier: 0.90)
                    : palette.jade.cgColor(alphaMultiplier: palette.isDark ? 0.88 : 0.80)
            )
            cg.fillEllipse(in: dotRect)
            cg.restoreGState()

        case .dueReview:
            cg.saveGState()
            let diameter: CGFloat = 5.5
            let dotRect = CGRect(
                x: center.x - diameter * 0.5,
                y: center.y - diameter * 0.5,
                width: diameter,
                height: diameter
            )
            if isSelected {
                let haloRect = dotRect.insetBy(dx: -1.1, dy: -1.1)
                cg.setFillColor(palette.accentForeground.cgColor(alphaMultiplier: 0.92))
                cg.fillEllipse(in: haloRect)
            }
            cg.setFillColor(palette.warn.cgColor(alphaMultiplier: palette.isDark ? 0.94 : 0.90))
            cg.fillEllipse(in: dotRect)
            cg.restoreGState()
        }
    }

    private static func drawLineageBundle(
        curves: Path,
        arrows: Path,
        labels: [TypeclassCanvasRenderCache.EdgeLabelSpec],
        color: TypeclassBitmapPaletteSnapshot.RGBA,
        beamWidth: CGFloat,
        beamAlpha: CGFloat,
        strokeWidth: CGFloat,
        strokeAlpha: CGFloat,
        dash: [CGFloat]?,
        borderAlpha: CGFloat,
        palette: TypeclassBitmapPaletteSnapshot,
        in cg: CGContext
    ) {
        cg.saveGState()
        cg.addPath(curves.cgPath)
        cg.setStrokeColor(color.cgColor(alphaMultiplier: beamAlpha))
        cg.setLineWidth(beamWidth)
        cg.setLineCap(.round)
        cg.setLineJoin(.round)
        cg.strokePath()

        cg.addPath(curves.cgPath)
        cg.setStrokeColor(color.cgColor(alphaMultiplier: strokeAlpha))
        cg.setLineWidth(strokeWidth)
        if let dash {
            cg.setLineDash(phase: 0, lengths: dash)
        }
        cg.strokePath()

        cg.setLineDash(phase: 0, lengths: [])
        cg.addPath(arrows.cgPath)
        cg.setFillColor(color.cgColor(alphaMultiplier: strokeAlpha))
        cg.fillPath()
        cg.restoreGState()

        let labelFont = UIFont.monospacedSystemFont(ofSize: 9.8, weight: .semibold)
        let labelTextColor = color.uiColor()
        let labelBg = palette.elevatedSurface.cgColor(alphaMultiplier: 0.96)
        let labelBorder = color.cgColor(alphaMultiplier: borderAlpha)

        for spec in labels {
            cg.saveGState()
            cg.addPath(spec.pillPath.cgPath)
            cg.setFillColor(labelBg)
            cg.fillPath()

            cg.addPath(spec.pillPath.cgPath)
            cg.setStrokeColor(labelBorder)
            cg.setLineWidth(0.85)
            cg.strokePath()
            cg.restoreGState()

            drawTextCentered(spec.text, font: labelFont, color: labelTextColor, at: spec.worldPoint)
        }
    }

    private static func drawTextLeading(_ text: String, font: UIFont, color: UIColor, at point: CGPoint) {
        let attr = NSAttributedString(
            string: text,
            attributes: [.font: font, .foregroundColor: color]
        )
        let size = attr.size()
        attr.draw(at: CGPoint(x: point.x, y: point.y - size.height * 0.5))
    }

    private static func drawTextCentered(_ text: String, font: UIFont, color: UIColor, at center: CGPoint) {
        let attr = NSAttributedString(
            string: text,
            attributes: [.font: font, .foregroundColor: color]
        )
        let size = attr.size()
        attr.draw(at: CGPoint(x: center.x - size.width * 0.5, y: center.y - size.height * 0.5))
    }
}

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

/// Weak-owner `CADisplayLink` trampoline avoiding retain cycles on `TypeclassGPUGraphHostView`.
@MainActor
private final class TypeclassGPUDisplayLinkProxy: NSObject {
    weak var owner: TypeclassGPUGraphHostView?

    @objc func tick(_ link: CADisplayLink) {
        owner?.handleDisplayLinkTick(link)
    }
}

/// Native UIKit/CoreAnimation 120fps Hardware-Accelerated Graph Viewport:
/// - **Layer 1**: Infinite architectural drafting dot grid backed by 2D `CAReplicatorLayer`s
///   (single 256×256pt `@3x` GPU tile texture; 1 affine transform per frame = <0.03ms CPU).
/// - **Layer 2**: Pre-baked static graph world `CALayer` (`contents = CGImage`, `shouldRasterize = false`).
/// - **Layer 3**: Pre-baked tightly-cropped active selection overlay `CALayer` (updated ONLY on selection
///   or conceptual-edge toggle — NEVER during pan/pinch!).
/// - Native `UIScrollView` handles 120Hz hardware pan inertia, focal-point pinch zoom, and rubber-banding
///   with strictly 0 CPU redraws and 0 SwiftUI body evaluations during gestures.
/// - Zoom-adaptive async re-rasterization fires ONLY after zoom settles above `1.35×` so text remains
///   razor-sharp at high magnification without ever dropping a frame mid-pinch.
@MainActor
final class TypeclassGPUGraphHostView: UIView, UIScrollViewDelegate {
    private struct CameraGlideAnimation {
        let startTime: CFTimeInterval
        let duration: CFTimeInterval
        let fromScale: CGFloat
        let toScale: CGFloat
        let fromOffset: CGPoint
        let toOffset: CGPoint
    }

    #if DEBUG
    private struct DebugPanZoomSweep {
        let startTime: CFTimeInterval
        let duration: CFTimeInterval
        let completion: @MainActor () -> Void
    }
    #endif

    // Layer 1: Infinite GPU-replicated drafting dot grid (behind scrollView)
    private let draftingGridRootLayer = CALayer()
    private let minorColReplicator = CAReplicatorLayer()
    private let minorRowReplicator = CAReplicatorLayer()
    private let minorTileLayer = CALayer()
    private let majorColReplicator = CAReplicatorLayer()
    private let majorRowReplicator = CAReplicatorLayer()
    private let majorTileLayer = CALayer()
    private var lastGridCols: Int = 0
    private var lastGridRows: Int = 0
    private var lastGridPaletteKey: String = ""

    // Native hardware-accelerated scroll/zoom viewport
    private let scrollView = UIScrollView()
    private let worldContainerView = UIView()
    // Layer 2 & Layer 3: Pre-baked GPU textures (strictly shouldRasterize == false)
    private let staticWorldLayer = CALayer()
    private let selectionOverlayLayer = CALayer()

    // Active render configuration
    private var layout: PrecomputedTypeclassLayout = .empty
    private var selectedNodeId: String?
    private var ancestors: Set<String> = []
    private var descendants: Set<String> = []
    private var companions: Set<String> = []
    private var showConceptualEdges: Bool = true
    private var nodeProgressStates: [String: TypeclassNodeProgressState] = [:]
    private var progressSignature: String = ""
    private var sourcePalette: EditorialPalette = .light
    private var resolvedPalette: EditorialPalette = .light
    private var fontScale: ReaderFontScale = .standard

    private var isCompactCanvasMode: Bool {
        layout.layoutKey.hasPrefix("compact::")
    }

    // Lifecycle & camera state
    var isDetailSheetOpen: Bool = false
    var reduceMotion: Bool = false
    var isGraphActive: Bool = true
    var isTypeclassModeActive: Bool = true
    var onTapNode: ((String) -> Void)?
    var onZoomPercentChanged: ((Int) -> Void)?
    private(set) var hasFittedInitial: Bool = false

    private var userHasManuallyTransformed: Bool = false
    private var lastBoundsSize: CGSize = .zero
    private var isProgrammaticCameraUpdate: Bool = false
    private var lastStaticRenderKey: String = ""
    private var lastOverlayRenderKey: String = ""
    private var currentRasterTier: Int = 1 // 1 = base displayScale (~2.0), 2 = high-zoom (~3.0-3.5)
    private var asyncRasterTask: Task<Void, Never>?
    private var asyncTileTask: Task<Void, Never>?
    private var inFlightBakeKey: String = ""
    #if DEBUG
    private var pendingDebugSweepWaitTask: Task<Void, Never>?
    #endif

    // Double-tap empty space & throttled HUD tracking
    private var lastEmptyTapTimestamp: TimeInterval = 0
    private var lastEmptyTapLocation: CGPoint = .zero
    private var lastHUDNotifyTime: CFTimeInterval = 0
    private var lastHUDNotifiedPercent: Int = -1

    // 120Hz DisplayLink for smooth programmatic camera glides & #if DEBUG sweep
    private var displayLink: CADisplayLink?
    private let displayLinkProxy = TypeclassGPUDisplayLinkProxy()
    private var activeGlide: CameraGlideAnimation?
    #if DEBUG
    private var activeDebugSweep: DebugPanZoomSweep?
    #endif

    override init(frame: CGRect) {
        super.init(frame: frame)
        commonInit()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }

    deinit {
        asyncRasterTask?.cancel()
        asyncTileTask?.cancel()
        #if DEBUG
        pendingDebugSweepWaitTask?.cancel()
        #endif
        displayLink?.invalidate()
    }

    private func commonInit() {
        clipsToBounds = true
        backgroundColor = .clear
        displayLinkProxy.owner = self

        setupDraftingGridLayers()
        setupScrollViewAndWorldLayers()

        registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitDisplayScale.self]) { (self: TypeclassGPUGraphHostView, _) in
            self.handleTraitOrScaleChange()
        }
    }

    private func setupDraftingGridLayers() {
        let period = TypeclassDraftingTileCache.tilePeriod
        draftingGridRootLayer.anchorPoint = .zero
        draftingGridRootLayer.position = .zero
        draftingGridRootLayer.bounds = .zero
        layer.addSublayer(draftingGridRootLayer)

        func configureReplicatorPair(
            colRep: CAReplicatorLayer,
            rowRep: CAReplicatorLayer,
            tile: CALayer
        ) {
            colRep.anchorPoint = .zero
            colRep.position = .zero
            colRep.instanceTransform = CATransform3DMakeTranslation(period, 0, 0)

            rowRep.anchorPoint = .zero
            rowRep.position = .zero
            rowRep.instanceTransform = CATransform3DMakeTranslation(0, period, 0)

            tile.anchorPoint = .zero
            tile.position = .zero
            tile.bounds = CGRect(x: 0, y: 0, width: period, height: period)
            tile.contentsScale = 2.0
            tile.contentsGravity = .resize
            tile.minificationFilter = .trilinear
            tile.magnificationFilter = .linear

            rowRep.addSublayer(tile)
            colRep.addSublayer(rowRep)
            draftingGridRootLayer.addSublayer(colRep)
        }

        configureReplicatorPair(colRep: minorColReplicator, rowRep: minorRowReplicator, tile: minorTileLayer)
        configureReplicatorPair(colRep: majorColReplicator, rowRep: majorRowReplicator, tile: majorTileLayer)
    }

    private func setupScrollViewAndWorldLayers() {
        scrollView.frame = bounds
        scrollView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        scrollView.backgroundColor = .clear
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.bounces = true
        scrollView.bouncesZoom = true
        scrollView.decelerationRate = .normal
        scrollView.delaysContentTouches = false
        scrollView.minimumZoomScale = TypeclassCameraGeometry.minZoomLimit
        scrollView.maximumZoomScale = TypeclassCameraGeometry.maxZoomLimit
        scrollView.accessibilityIdentifier = "typeclass.graph.scrollview"
        scrollView.delegate = self
        addSubview(scrollView)

        worldContainerView.backgroundColor = .clear
        worldContainerView.isUserInteractionEnabled = false
        scrollView.addSubview(worldContainerView)

        staticWorldLayer.contentsGravity = .resize
        staticWorldLayer.minificationFilter = .trilinear
        staticWorldLayer.magnificationFilter = .linear
        staticWorldLayer.shouldRasterize = false
        worldContainerView.layer.addSublayer(staticWorldLayer)

        selectionOverlayLayer.contentsGravity = .resize
        selectionOverlayLayer.minificationFilter = .trilinear
        selectionOverlayLayer.magnificationFilter = .linear
        selectionOverlayLayer.shouldRasterize = false
        worldContainerView.layer.addSublayer(selectionOverlayLayer)

        let tapRecognizer = UITapGestureRecognizer(target: self, action: #selector(handleTapGesture(_:)))
        tapRecognizer.numberOfTapsRequired = 1
        tapRecognizer.cancelsTouchesInView = false
        tapRecognizer.delaysTouchesBegan = false
        scrollView.addGestureRecognizer(tapRecognizer)
    }

    // MARK: - SwiftUI Bridge Updates (Zero Calls During Pan/Pinch!)

    func applyConfiguration(
        layout: PrecomputedTypeclassLayout,
        selectedNodeId: String?,
        ancestors: Set<String>,
        descendants: Set<String>,
        companions: Set<String>,
        showConceptualEdges: Bool,
        nodeProgressStates: [String: TypeclassNodeProgressState],
        progressSignature: String,
        palette: EditorialPalette,
        fontScale: ReaderFontScale,
        reduceMotion: Bool,
        isGraphActive: Bool,
        isTypeclassModeActive: Bool,
        onTapNode: @escaping (String) -> Void,
        camera: TypeclassCameraState
    ) {
        let layoutChanged = (self.layout.layoutKey != layout.layoutKey) || (self.layout.canvasSize != layout.canvasSize)

        self.layout = layout
        self.selectedNodeId = selectedNodeId
        self.ancestors = ancestors
        self.descendants = descendants
        self.companions = companions
        self.showConceptualEdges = showConceptualEdges
        self.nodeProgressStates = nodeProgressStates
        self.progressSignature = progressSignature
        self.sourcePalette = palette
        self.fontScale = fontScale
        self.reduceMotion = reduceMotion
        self.isGraphActive = isGraphActive
        self.isTypeclassModeActive = isTypeclassModeActive
        self.onTapNode = onTapNode
        self.resolvedPalette = computeConcretePalette()

        TypeclassWorldBitmapCache.shared.configureBudget(isCompact: isCompactCanvasMode)

        camera.layout = layout
        camera.attach(hostView: self)

        if isCompactCanvasMode && (!isTypeclassModeActive || !isGraphActive) {
            releaseCompactLayerBackingTextures()
            return
        }

        if layoutChanged {
            reconfigureWorldContainer(for: layout.canvasSize)
            if bounds.width > 40, bounds.height > 40 {
                if let pending = camera.consumePendingFocus(for: layout) {
                    fitToViewport(bounds.size, animated: false)
                    focusNode(pending.nodeId, forceCenter: pending.forceCenter)
                } else {
                    userHasManuallyTransformed = false
                    applyInitialCamera(for: bounds.size, animated: hasFittedInitial && isGraphActive)
                }
            }
        } else if !hasFittedInitial && bounds.width > 40 && bounds.height > 40 {
            if let pending = camera.consumePendingFocus(for: layout) {
                fitToViewport(bounds.size, animated: false)
                focusNode(pending.nodeId, forceCenter: pending.forceCenter)
            } else {
                applyInitialCamera(for: bounds.size, animated: false)
            }
        }

        syncDraftingGridTilesIfNeeded()
        syncBakedGraphLayersIfNeeded(rasterScale: activeRasterScale(forTier: currentRasterTier))
        syncDraftingGridTransform()
    }

    private func releaseCompactLayerBackingTextures() {
        cancelCameraAnimation()
        asyncRasterTask?.cancel()
        asyncRasterTask = nil
        inFlightBakeKey = ""
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        staticWorldLayer.contents = nil
        selectionOverlayLayer.contents = nil
        selectionOverlayLayer.isHidden = true
        CATransaction.commit()
        lastStaticRenderKey = ""
        lastOverlayRenderKey = ""
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            cancelCameraAnimation()
            asyncRasterTask?.cancel()
            asyncRasterTask = nil
            asyncTileTask?.cancel()
            asyncTileTask = nil
            inFlightBakeKey = ""
            if isCompactCanvasMode {
                releaseCompactLayerBackingTextures()
            }
        } else if !layout.nodes.isEmpty && isGraphActive && isTypeclassModeActive {
            syncDraftingGridTilesIfNeeded()
            syncBakedGraphLayersIfNeeded(rasterScale: activeRasterScale(forTier: currentRasterTier))
            syncDraftingGridTransform()
        }
    }

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        guard isCompactCanvasMode, bounds.width > 40, bounds.height > 40 else { return }
        updateScrollViewMetrics(for: bounds.size)
        if !userHasManuallyTransformed {
            applyInitialCamera(for: bounds.size, animated: false)
        }
    }

    func applyLayoutChange(
        _ newLayout: PrecomputedTypeclassLayout,
        pendingFocus: (nodeId: String, forceCenter: Bool)?
    ) {
        let sizeChanged = (layout.canvasSize != newLayout.canvasSize) || (layout.layoutKey != newLayout.layoutKey)
        layout = newLayout
        if sizeChanged {
            reconfigureWorldContainer(for: newLayout.canvasSize)
        }
        guard bounds.width > 40, bounds.height > 40 else { return }
        if let pendingFocus {
            fitToViewport(bounds.size, animated: false)
            focusNode(pendingFocus.nodeId, forceCenter: pendingFocus.forceCenter)
        } else {
            userHasManuallyTransformed = false
            applyInitialCamera(for: bounds.size, animated: isGraphActive)
        }
    }

    private func computeConcretePalette() -> EditorialPalette {
        let effectiveDark = sourcePalette.isAdaptive
            ? (traitCollection.userInterfaceStyle == .dark)
            : sourcePalette.isDark
        return EditorialPalette.forTheme(effectiveDark ? .dark : .light, highContrast: sourcePalette.isHighContrast)
    }

    private func handleTraitOrScaleChange() {
        let nextPalette = computeConcretePalette()
        let paletteChanged = (nextPalette.cacheKey != resolvedPalette.cacheKey)
        resolvedPalette = nextPalette
        if paletteChanged {
            syncDraftingGridTilesIfNeeded()
            syncBakedGraphLayersIfNeeded(rasterScale: activeRasterScale(forTier: currentRasterTier))
            syncDraftingGridTransform()
        }
    }

    private var currentSafeAreaInsets: UIEdgeInsets {
        isCompactCanvasMode ? safeAreaInsets : .zero
    }

    private func baseDisplayScale() -> CGFloat {
        let s = traitCollection.displayScale
        return (s.isFinite && s >= 1.0) ? max(s, 2.0) : 2.0
    }

    private func activeRasterScale(forTier tier: Int) -> CGFloat {
        let base = baseDisplayScale()
        if isCompactCanvasMode {
            // Cap iPhone Retina backing scale cleanly (<= 2.25x base / <= 3.0x zoomed) to save ~44% RAM
            // while keeping crisp vector typography on Compact clusters.
            return tier >= 2 ? min(base, 3.0) : min(base, 2.25)
        }
        if tier >= 2 {
            return min(base * 1.75, 3.5)
        }
        return base
    }

    private func reconfigureWorldContainer(for canvasSize: CGSize) {
        cancelCameraAnimation()
        let safeSize = CGSize(width: max(canvasSize.width, 100), height: max(canvasSize.height, 100))

        isProgrammaticCameraUpdate = true
        scrollView.minimumZoomScale = TypeclassCameraGeometry.minZoomLimit
        scrollView.maximumZoomScale = TypeclassCameraGeometry.maxZoomLimit
        scrollView.zoomScale = 1.0
        worldContainerView.transform = .identity
        worldContainerView.bounds = CGRect(origin: .zero, size: safeSize)
        worldContainerView.frame = CGRect(origin: .zero, size: safeSize)
        scrollView.contentSize = safeSize

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        staticWorldLayer.frame = CGRect(origin: .zero, size: safeSize)
        CATransaction.commit()

        if bounds.width > 40, bounds.height > 40 {
            updateScrollViewMetrics(for: bounds.size)
        }
        isProgrammaticCameraUpdate = false
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let newSize = CGSize(
            width: bounds.width.isFinite ? floor(max(bounds.width, 0)) : 0,
            height: bounds.height.isFinite ? floor(max(bounds.height, 0)) : 0
        )
        guard newSize.width > 40, newSize.height > 40 else { return }

        if scrollView.frame != bounds {
            scrollView.frame = bounds
        }

        let previousSize = lastBoundsSize
        guard previousSize != newSize || !hasFittedInitial else {
            syncDraftingGridTransform()
            return
        }
        let wasEmpty = previousSize.width <= 40 || previousSize.height <= 40
        let sizeDelta = abs(newSize.width - previousSize.width) + abs(newSize.height - previousSize.height)
        let orientationFlipped = !wasEmpty && ((previousSize.width > previousSize.height) != (newSize.width > newSize.height))
        lastBoundsSize = newSize

        updateScrollViewMetrics(for: newSize)

        if wasEmpty || !hasFittedInitial {
            applyInitialCamera(for: newSize, animated: false)
        } else if isCompactCanvasMode && orientationFlipped {
            // Rotation between Portrait <-> Landscape always re-fits cleanly inside the new unobscured rect.
            userHasManuallyTransformed = false
            applyInitialCamera(for: newSize, animated: false)
        } else if !userHasManuallyTransformed && sizeDelta > (isCompactCanvasMode ? 2 : 20) {
            applyInitialCamera(for: newSize, animated: isGraphActive && isTypeclassModeActive && !isCompactCanvasMode)
        } else if previousSize.width > 40 && previousSize.height > 40 {
            // Preserve the world point at viewport center across Split View / Sidebar resizes
            let s = max(scrollView.zoomScale, 0.001)
            let oldCenterWorldX = (previousSize.width * 0.5 + scrollView.contentOffset.x) / s
            let oldCenterWorldY = (previousSize.height * 0.5 + scrollView.contentOffset.y) / s
            let preserved = CGPoint(
                x: oldCenterWorldX * s - newSize.width * 0.5,
                y: oldCenterWorldY * s - newSize.height * 0.5
            )
            let clamped = clampedContentOffset(preserved, scale: s, viewport: newSize)
            isProgrammaticCameraUpdate = true
            scrollView.setContentOffset(clamped, animated: false)
            isProgrammaticCameraUpdate = false
            syncDraftingGridTransform()
        }
    }

    // MARK: - ScrollView Geometry & Bounds Math

    private func minZoom(for size: CGSize) -> CGFloat {
        let fit = TypeclassCameraGeometry.computeFitScale(
            for: size,
            canvasSize: layout.canvasSize,
            safeAreaInsets: currentSafeAreaInsets,
            isCompactCanvasMode: isCompactCanvasMode
        )
        if isCompactCanvasMode {
            // Never clamp minimumZoomScale above true fit scale on tight iPhone landscape viewports!
            return min(0.25, max(0.12, fit * 0.85))
        }
        return min(TypeclassCameraGeometry.minZoomLimit, max(0.18, fit * 0.85))
    }

    private func updateScrollViewMetrics(for viewport: CGSize) {
        let compactMode = isCompactCanvasMode
        let m = TypeclassCameraGeometry.dockMetrics(
            for: viewport,
            safeAreaInsets: currentSafeAreaInsets,
            isCompactCanvasMode: compactMode
        )
        let minVisibleX = min(max(120, viewport.width * 0.28), 240)
        let minVisibleTop = max(compactMode ? 48 : 90, m.topInset + (compactMode ? 28 : 64))
        let minVisibleBottom = max(compactMode ? 48 : 90, m.bottomInset + (compactMode ? 28 : 54))

        let insetX = max(viewport.width - minVisibleX, 60)
        let insetTop = max(viewport.height - minVisibleBottom, 60)
        let insetBottom = max(viewport.height - minVisibleTop, 60)

        let newInsets = UIEdgeInsets(top: insetTop, left: insetX, bottom: insetBottom, right: insetX)
        if scrollView.contentInset != newInsets {
            scrollView.contentInset = newInsets
        }
        let minZ = minZoom(for: viewport)
        if abs(scrollView.minimumZoomScale - minZ) > 0.001 {
            scrollView.minimumZoomScale = minZ
        }
        scrollView.maximumZoomScale = TypeclassCameraGeometry.maxZoomLimit
    }

    private func clampedContentOffset(_ proposed: CGPoint, scale targetScale: CGFloat, viewport size: CGSize) -> CGPoint {
        guard size.width > 40, size.height > 40 else { return proposed }
        let compactMode = isCompactCanvasMode
        let safeInsets = currentSafeAreaInsets
        let scaledW = layout.canvasSize.width * targetScale
        let scaledH = layout.canvasSize.height * targetScale
        let m = TypeclassCameraGeometry.dockMetrics(
            for: size,
            safeAreaInsets: safeInsets,
            isCompactCanvasMode: compactMode
        )

        let minVisibleX = min(max(120, size.width * 0.28), 240)
        let minVisibleTop = max(compactMode ? 48 : 90, m.topInset + (compactMode ? 28 : 64))
        let minVisibleBottom = max(compactMode ? 48 : 90, m.bottomInset + (compactMode ? 28 : 54))

        var minOffX = minVisibleX - size.width
        var maxOffX = scaledW - minVisibleX
        if minOffX > maxOffX {
            let centerOffX = scaledW * 0.5 - TypeclassCameraGeometry.usableCenter(
                for: size,
                safeAreaInsets: safeInsets,
                isCompactCanvasMode: compactMode
            ).x
            minOffX = centerOffX
            maxOffX = centerOffX
        }

        var minOffY = minVisibleBottom - size.height
        var maxOffY = scaledH - minVisibleTop
        if minOffY > maxOffY {
            let centerOffY = scaledH * 0.5 - TypeclassCameraGeometry.usableCenter(
                for: size,
                safeAreaInsets: safeInsets,
                isCompactCanvasMode: compactMode
            ).y
            minOffY = centerOffY
            maxOffY = centerOffY
        }

        return CGPoint(
            x: min(max(proposed.x, minOffX), maxOffX),
            y: min(max(proposed.y, minOffY), maxOffY)
        )
    }

    // MARK: - Layer 1 / 2 / 3 Sync (Zero Calls During Pan/Pinch!)

    private func syncDraftingGridTilesIfNeeded() {
        let key = resolvedPalette.cacheKey
        guard key != lastGridPaletteKey else { return }

        if let cached = TypeclassDraftingTileCache.shared.cachedTiles(for: resolvedPalette) {
            lastGridPaletteKey = key
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            minorTileLayer.contents = cached.minorTileCG
            majorTileLayer.contents = cached.majorTileCG
            CATransaction.commit()
            return
        }

        // Cold tile miss: render strictly off-main-thread so first Graph entry has 0ms main-thread stall.
        let inkColor = UIColor(resolvedPalette.ink)
        asyncTileTask?.cancel()
        asyncTileTask = Task { [weak self] in
            let built = await Task.detached(priority: .userInitiated) {
                TypeclassDraftingTileCache.shared.tiles(paletteKey: key, inkColor: inkColor)
            }.value
            guard !Task.isCancelled, let self, self.resolvedPalette.cacheKey == key else { return }
            self.lastGridPaletteKey = key
            self.asyncTileTask = nil
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            self.minorTileLayer.contents = built.minorTileCG
            self.majorTileLayer.contents = built.majorTileCG
            CATransaction.commit()
        }
    }

    private func syncDraftingGridTransform() {
        let viewW = bounds.width
        let viewH = bounds.height
        guard viewW > 1, viewH > 1 else { return }

        let s = max(scrollView.zoomScale, 0.20)
        let worldOX = -scrollView.contentOffset.x
        let worldOY = -scrollView.contentOffset.y
        let period = TypeclassDraftingTileCache.tilePeriod * s
        guard period.isFinite, period > 8 else { return }

        var wrappedX = (worldOX - 16.0 * s).truncatingRemainder(dividingBy: period)
        if wrappedX > 0 { wrappedX -= period }
        var wrappedY = (worldOY - 16.0 * s).truncatingRemainder(dividingBy: period)
        if wrappedY > 0 { wrappedY -= period }

        let cols = max(2, Int(ceil(viewW / period)) + 2)
        let rows = max(2, Int(ceil(viewH / period)) + 2)

        let screenMinor = 32.0 * s
        let minorFade = Float(min(max((screenMinor - 11.0) / 9.0, 0.0), 1.0))
        let zoomDamp = Float(min(1.0, 1.35 / max(s, 0.01)))
        let baseMinorAlpha: Float = (resolvedPalette.isHighContrast
            ? (resolvedPalette.isDark ? 0.20 : 0.16)
            : (resolvedPalette.isDark ? 0.115 : 0.095)) * zoomDamp
        let baseMajorAlpha: Float = (resolvedPalette.isHighContrast
            ? (resolvedPalette.isDark ? 0.32 : 0.26)
            : (resolvedPalette.isDark ? 0.20 : 0.165)) * zoomDamp

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if cols != lastGridCols {
            lastGridCols = cols
            minorColReplicator.instanceCount = cols
            majorColReplicator.instanceCount = cols
        }
        if rows != lastGridRows {
            lastGridRows = rows
            minorRowReplicator.instanceCount = rows
            majorRowReplicator.instanceCount = rows
        }
        draftingGridRootLayer.setAffineTransform(
            CGAffineTransform(a: s, b: 0, c: 0, d: s, tx: wrappedX, ty: wrappedY)
        )
        minorColReplicator.opacity = baseMinorAlpha * minorFade
        majorColReplicator.opacity = baseMajorAlpha
        CATransaction.commit()
    }

    /// Strictly non-blocking `@MainActor` layer synchronizer:
    /// - Instant (<0.05ms) synchronous `CALayer.contents` swap whenever bitmaps are already cached.
    /// - Strictly asynchronous off-main-thread `Task.detached` geometry + `UIGraphicsImageRenderer` bake
    ///   on ANY cache miss (cold tab entry, first node tap, theme switch, or zoom-tier upgrade) so
    ///   `makeUIView` / `updateUIView` NEVER block the main thread or trigger entry hangs on A10X!
    private func syncBakedGraphLayersIfNeeded(rasterScale: CGFloat) {
        let currentLayout = layout
        guard !currentLayout.nodes.isEmpty else { return }
        let currentFontScale = fontScale
        let snapshot = TypeclassBitmapPaletteSnapshot(concretePalette: resolvedPalette)
        let currentSelectedId = selectedNodeId
        let hasSelection = (currentSelectedId != nil)
        let currentShowConceptual = showConceptualEdges
        let currentReduceMotion = reduceMotion
        let currentAncestors = ancestors
        let currentDescendants = descendants
        let currentCompanions = companions
        let currentProgressStates = nodeProgressStates
        let currentProgressSignature = progressSignature

        let staticGeomKey = "\(currentLayout.layoutKey)|\(currentFontScale.rawValue)"
        let sKey = TypeclassWorldBitmapCache.staticKey(
            staticGeometryKey: staticGeomKey,
            paletteKey: snapshot.cacheKey,
            hasSelection: hasSelection,
            showConceptualEdges: currentShowConceptual,
            progressSignature: currentProgressSignature,
            rasterScale: rasterScale
        )
        let oKey = TypeclassWorldBitmapCache.overlayKey(
            staticGeometryKey: staticGeomKey,
            paletteKey: snapshot.cacheKey,
            selectedNodeId: currentSelectedId,
            showConceptualEdges: currentShowConceptual,
            reduceMotion: currentReduceMotion,
            progressSignature: currentProgressSignature,
            rasterScale: rasterScale
        )

        let needsStatic = (sKey != lastStaticRenderKey)
        let needsOverlay = (oKey != lastOverlayRenderKey)
        guard needsStatic || needsOverlay else { return }

        // 1. Apply any O(1) warm cache hits synchronously on Frame 0 (0ms CPU work)
        let cachedStatic = needsStatic ? TypeclassWorldBitmapCache.shared.cachedStaticWorld(key: sKey) : nil
        let cachedOverlay = (needsOverlay && currentSelectedId != nil)
            ? TypeclassWorldBitmapCache.shared.cachedSelectionOverlay(key: oKey)
            : nil

        let staticSatisfied = !needsStatic || (cachedStatic != nil)
        let overlaySatisfied = !needsOverlay || (currentSelectedId == nil) || (cachedOverlay != nil)

        if cachedStatic != nil || cachedOverlay != nil || (needsOverlay && currentSelectedId == nil) {
            applyCachedLayerBitmaps(
                cachedStatic: cachedStatic,
                staticKey: sKey,
                cachedOverlay: cachedOverlay,
                overlayKey: oKey,
                needsOverlay: needsOverlay,
                selectedNodeId: currentSelectedId,
                rasterScale: rasterScale
            )
        }

        if staticSatisfied && overlaySatisfied {
            return
        }

        // 2. Cache miss -> bake strictly off-main-thread so tab entry & taps stay at 0ms main-thread stall!
        // Never cancel and restart an already in-flight bake for the exact same `(sKey, oKey)` when SwiftUI
        // invokes `updateUIView` during initial geometry settlement.
        let targetBakeKey = "\(sKey)||\(oKey)"
        if asyncRasterTask != nil && inFlightBakeKey == targetBakeKey {
            return
        }

        let bakeStaticNeeded = !staticSatisfied
        let bakeOverlayNeeded = !overlaySatisfied
        let compactMode = isCompactCanvasMode
        asyncRasterTask?.cancel()
        inFlightBakeKey = targetBakeKey
        asyncRasterTask = Task { [weak self] in
            let baked = await Task.detached(priority: .userInitiated) { () -> (CGImage?, TypeclassRenderedOverlayBitmap?) in
                let geom = TypeclassCanvasRenderCache.shared.staticGeometry(
                    for: currentLayout,
                    fontScale: currentFontScale
                )
                let staticImg: CGImage? = bakeStaticNeeded
                    ? TypeclassWorldBitmapCache.shared.staticWorldImage(
                        key: sKey,
                        canvasSize: currentLayout.canvasSize,
                        staticGeometry: geom,
                        palette: snapshot,
                        hasSelection: hasSelection,
                        showConceptualEdges: currentShowConceptual,
                        nodeProgressStates: currentProgressStates,
                        rasterScale: rasterScale,
                        isCompact: compactMode
                    )
                    : nil
                let overlayImg: TypeclassRenderedOverlayBitmap?
                if bakeOverlayNeeded {
                    let batch = TypeclassCanvasRenderCache.shared.selectionOverlay(
                        for: currentLayout,
                        staticGeometry: geom,
                        selectedNodeId: currentSelectedId,
                        ancestors: currentAncestors,
                        descendants: currentDescendants,
                        companions: currentCompanions,
                        showConceptualEdges: currentShowConceptual
                    )
                    overlayImg = TypeclassWorldBitmapCache.shared.selectionOverlayImage(
                        key: oKey,
                        canvasSize: currentLayout.canvasSize,
                        staticGeometry: geom,
                        selectionOverlay: batch,
                        selectedNodeId: currentSelectedId,
                        showConceptualEdges: currentShowConceptual,
                        reduceMotion: currentReduceMotion,
                        nodeProgressStates: currentProgressStates,
                        palette: snapshot,
                        rasterScale: rasterScale,
                        isCompact: compactMode
                    )
                } else {
                    overlayImg = nil
                }
                return (staticImg, overlayImg)
            }.value

            guard !Task.isCancelled, let self else { return }
            if self.inFlightBakeKey == targetBakeKey {
                self.inFlightBakeKey = ""
                self.asyncRasterTask = nil
            }
            guard self.layout.layoutKey == currentLayout.layoutKey,
                  self.selectedNodeId == currentSelectedId,
                  self.showConceptualEdges == currentShowConceptual,
                  self.progressSignature == currentProgressSignature,
                  self.resolvedPalette.cacheKey == snapshot.cacheKey else { return }

            self.applyAsyncBakedLayers(
                staticImage: baked.0,
                staticKey: sKey,
                overlayImage: baked.1,
                overlayKey: oKey,
                rasterScale: rasterScale
            )
        }
    }

    private func applyCachedLayerBitmaps(
        cachedStatic: CGImage?,
        staticKey: String,
        cachedOverlay: TypeclassRenderedOverlayBitmap?,
        overlayKey: String,
        needsOverlay: Bool,
        selectedNodeId: String?,
        rasterScale: CGFloat
    ) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let cachedStatic {
            staticWorldLayer.contents = cachedStatic
            staticWorldLayer.contentsScale = rasterScale
            lastStaticRenderKey = staticKey
        }
        if needsOverlay {
            if selectedNodeId == nil {
                selectionOverlayLayer.contents = nil
                selectionOverlayLayer.isHidden = true
                lastOverlayRenderKey = overlayKey
            } else if let cachedOverlay {
                selectionOverlayLayer.frame = cachedOverlay.worldFrame
                selectionOverlayLayer.contents = cachedOverlay.cgImage
                selectionOverlayLayer.contentsScale = rasterScale
                selectionOverlayLayer.isHidden = false
                lastOverlayRenderKey = overlayKey
            }
        }
        CATransaction.commit()
    }

    private func applyAsyncBakedLayers(
        staticImage: CGImage?,
        staticKey: String,
        overlayImage: TypeclassRenderedOverlayBitmap?,
        overlayKey: String,
        rasterScale: CGFloat
    ) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let staticImage {
            staticWorldLayer.contents = staticImage
            staticWorldLayer.contentsScale = rasterScale
            lastStaticRenderKey = staticKey
        }
        if let overlayImage {
            selectionOverlayLayer.frame = overlayImage.worldFrame
            selectionOverlayLayer.contents = overlayImage.cgImage
            selectionOverlayLayer.contentsScale = rasterScale
            selectionOverlayLayer.isHidden = false
            lastOverlayRenderKey = overlayKey
        }
        CATransaction.commit()
    }

    /// Re-bakes crisp higher-DPI bitmaps asynchronously off-main-thread ONLY after pinch/zoom settles > 1.35×
    /// (and steps back to base tier when zoomed back <= 1.25× to keep RAM tight on A10X).
    private func scheduleZoomAdaptiveRasterCheck(for settledScale: CGFloat) {
        let desiredTier: Int
        if settledScale > 1.35 {
            desiredTier = 2
        } else if settledScale <= 1.25 {
            desiredTier = 1
        } else {
            desiredTier = currentRasterTier
        }
        guard desiredTier != currentRasterTier else { return }
        currentRasterTier = desiredTier
        syncBakedGraphLayersIfNeeded(rasterScale: activeRasterScale(forTier: desiredTier))
    }

    // MARK: - Imperative 120Hz Camera Actions (`fitToScreen`, `zoomBy`, `focusNode`, `nudgeCameraIfNodeClipped`)

    private func notifyZoomHUD(for targetScale: CGFloat, immediate: Bool = false) {
        guard targetScale.isFinite else { return }
        let clamped = min(max(targetScale, 0.12), 3.0)
        let pct = Int((clamped * 100).rounded())
        guard pct != lastHUDNotifiedPercent else { return }
        let now = CACurrentMediaTime()
        if !immediate && (now - lastHUDNotifyTime) < 0.22 {
            return
        }
        lastHUDNotifyTime = now
        lastHUDNotifiedPercent = pct
        onZoomPercentChanged?(pct)
    }

    private func applyCameraImmediately(scale: CGFloat, contentOffset: CGPoint, updateHUD: Bool = true) {
        let clampedScale = min(max(scale, scrollView.minimumZoomScale), scrollView.maximumZoomScale)
        isProgrammaticCameraUpdate = true
        if abs(scrollView.zoomScale - clampedScale) > 0.0002 {
            scrollView.zoomScale = clampedScale
        }
        scrollView.contentOffset = contentOffset
        isProgrammaticCameraUpdate = false
        syncDraftingGridTransform()
        if updateHUD {
            notifyZoomHUD(for: clampedScale, immediate: true)
        }
    }

    private func startCameraGlide(toScale targetScale: CGFloat, toOffset targetOffset: CGPoint, duration: CFTimeInterval = 0.34) {
        cancelCameraAnimation()
        let clampedScale = min(max(targetScale, scrollView.minimumZoomScale), scrollView.maximumZoomScale)
        let fromScale = scrollView.zoomScale
        let fromOffset = scrollView.contentOffset

        if reduceMotion || duration <= 0.01 ||
            (abs(clampedScale - fromScale) < 0.001 && hypot(targetOffset.x - fromOffset.x, targetOffset.y - fromOffset.y) < 0.5) {
            applyCameraImmediately(scale: clampedScale, contentOffset: targetOffset)
            scheduleZoomAdaptiveRasterCheck(for: clampedScale)
            return
        }

        activeGlide = CameraGlideAnimation(
            startTime: CACurrentMediaTime(),
            duration: duration,
            fromScale: fromScale,
            toScale: clampedScale,
            fromOffset: fromOffset,
            toOffset: targetOffset
        )
        ensureDisplayLinkRunning()
    }

    private func ensureDisplayLinkRunning() {
        if displayLink == nil {
            let link = CADisplayLink(target: displayLinkProxy, selector: #selector(TypeclassGPUDisplayLinkProxy.tick(_:)))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
            link.add(to: .main, forMode: .common)
            displayLink = link
        }
    }

    private func stopDisplayLinkIfIdle() {
        #if DEBUG
        let hasDebug = (activeDebugSweep != nil)
        #else
        let hasDebug = false
        #endif
        if activeGlide == nil && !hasDebug {
            displayLink?.invalidate()
            displayLink = nil
        }
    }

    private func cancelCameraAnimation() {
        activeGlide = nil
        stopDisplayLinkIfIdle()
    }

    func handleDisplayLinkTick(_ link: CADisplayLink) {
        let now = CACurrentMediaTime()

        #if DEBUG
        if let sweep = activeDebugSweep {
            let elapsed = now - sweep.startTime
            let t = min(max(elapsed / max(sweep.duration, 0.1), 0.0), 1.0)
            applyDebugSweepFrame(t: t)
            if t >= 1.0 {
                let done = sweep.completion
                activeDebugSweep = nil
                stopDisplayLinkIfIdle()
                notifyZoomHUD(for: scrollView.zoomScale, immediate: true)
                scheduleZoomAdaptiveRasterCheck(for: scrollView.zoomScale)
                done()
            }
            return
        }
        #endif

        guard let glide = activeGlide else {
            stopDisplayLinkIfIdle()
            return
        }

        let elapsed = now - glide.startTime
        let rawT = min(max(elapsed / max(glide.duration, 0.01), 0.0), 1.0)
        // Smooth Apple cubic ease-out (`1 - (1 - t)^3`)
        let inv = 1.0 - rawT
        let eased = CGFloat(1.0 - inv * inv * inv)

        let curScale = glide.fromScale + (glide.toScale - glide.fromScale) * eased
        let curOffset = CGPoint(
            x: glide.fromOffset.x + (glide.toOffset.x - glide.fromOffset.x) * eased,
            y: glide.fromOffset.y + (glide.toOffset.y - glide.fromOffset.y) * eased
        )
        applyCameraImmediately(scale: curScale, contentOffset: curOffset, updateHUD: false)

        if rawT >= 1.0 {
            activeGlide = nil
            stopDisplayLinkIfIdle()
            notifyZoomHUD(for: curScale, immediate: true)
            scheduleZoomAdaptiveRasterCheck(for: curScale)
        }
    }

    func fitToScreen(animated: Bool) {
        guard bounds.width > 40, bounds.height > 40 else { return }
        // Reset manual transform flag so subsequent minor dock height settles or orientation
        // changes preserve the full-fit panorama instead of drifting into edge clipping.
        userHasManuallyTransformed = false
        fitToViewport(bounds.size, animated: animated)
    }

    /// True Full-Fit Initial Camera:
    /// - For Compact cluster / spine layouts (`layout.layoutKey.hasPrefix("compact::")`), ALWAYS fits the
    ///   entire cluster/spine cleanly inside the unobscured safe-area viewport (both Portrait & Landscape)
    ///   so bottom rows (`MonadFix`) and landscape top rows (`Functor`, `Eq`) are NEVER clipped!
    /// - On Regular iPad (`>= 600pt`), fits the full 28-node 5-cluster spatial DAG inside the usable viewport.
    private func applyInitialCamera(for size: CGSize, animated: Bool) {
        fitToViewport(size, animated: animated)
    }

    private func fitToViewport(_ size: CGSize, animated: Bool) {
        let compactMode = isCompactCanvasMode
        let safeInsets = currentSafeAreaInsets
        updateScrollViewMetrics(for: size)
        let s = TypeclassCameraGeometry.computeFitScale(
            for: size,
            canvasSize: layout.canvasSize,
            safeAreaInsets: safeInsets,
            isCompactCanvasMode: compactMode
        )
        let center = TypeclassCameraGeometry.usableCenter(
            for: size,
            safeAreaInsets: safeInsets,
            isCompactCanvasMode: compactMode
        )
        let targetOffset = CGPoint(
            x: layout.canvasSize.width * 0.5 * s - center.x,
            y: layout.canvasSize.height * 0.5 * s - center.y
        )
        hasFittedInitial = true

        if animated && !reduceMotion {
            startCameraGlide(toScale: s, toOffset: targetOffset, duration: 0.36)
        } else {
            cancelCameraAnimation()
            applyCameraImmediately(scale: s, contentOffset: targetOffset)
            scheduleZoomAdaptiveRasterCheck(for: s)
        }
    }

    func zoomBy(_ delta: CGFloat) {
        let viewport = bounds.size
        guard viewport.width > 40, viewport.height > 40 else { return }
        userHasManuallyTransformed = true

        let oldScale = max(scrollView.zoomScale, 0.001)
        let minZ = minZoom(for: viewport)
        let nextScale = min(max(oldScale + delta, minZ), TypeclassCameraGeometry.maxZoomLimit)
        let anchor = TypeclassCameraGeometry.usableCenter(
            for: viewport,
            safeAreaInsets: currentSafeAreaInsets,
            isCompactCanvasMode: isCompactCanvasMode
        )

        let worldX = (anchor.x + scrollView.contentOffset.x) / oldScale
        let worldY = (anchor.y + scrollView.contentOffset.y) / oldScale
        let rawOffset = CGPoint(
            x: worldX * nextScale - anchor.x,
            y: worldY * nextScale - anchor.y
        )
        let clamped = clampedContentOffset(rawOffset, scale: nextScale, viewport: viewport)
        startCameraGlide(toScale: nextScale, toOffset: clamped, duration: 0.24)
    }

    /// Smart Sidebar Camera preserved 100%:
    /// - Skips camera movement entirely (0ms) when a sidebar-tapped node is ALREADY comfortably visible
    ///   inside the dock-cleared safe rect.
    /// - Smoothly glides at 120Hz via GPU `UIScrollView` transform when clipped, off-screen, sheet open,
    ///   or explicit `聚焦` (`forceCenter == true`).
    func focusNode(_ nodeId: String, forceCenter: Bool) {
        let viewport = bounds.size
        guard viewport.width > 40, viewport.height > 40,
              let target = layout.nodesById[nodeId] else { return }

        if !hasFittedInitial {
            fitToViewport(viewport, animated: false)
        }

        let compactMode = isCompactCanvasMode
        let safeInsets = currentSafeAreaInsets
        let currentScale = max(scrollView.zoomScale, 0.001)
        let currentOffset = scrollView.contentOffset
        let fitScale = TypeclassCameraGeometry.computeFitScale(
            for: viewport,
            canvasSize: layout.canvasSize,
            safeAreaInsets: safeInsets,
            isCompactCanvasMode: compactMode
        )

        if !forceCenter && !isDetailSheetOpen {
            let safeRect = dockSafeRect(
                for: viewport,
                extraHorizontalInset: compactMode ? 8 : 20,
                extraTopInset: compactMode ? 8 : 18,
                extraBottomInset: compactMode ? 8 : 22
            )
            let nodeRect = nodeScreenRect(for: target, scale: currentScale, contentOffset: currentOffset)
            if safeRect.contains(nodeRect) && currentScale >= max(fitScale * 0.90, 0.54) {
                return
            }
        }

        userHasManuallyTransformed = true
        let focusScale = resolvedFocusScale(
            currentScale: currentScale,
            fitScale: fitScale,
            forceCenter: forceCenter,
            isCompactCanvasMode: compactMode
        )

        let usableCenterPt = TypeclassCameraGeometry.usableCenter(
            for: viewport,
            safeAreaInsets: safeInsets,
            isCompactCanvasMode: compactMode
        )
        let destX = usableCenterPt.x
        let destY: CGFloat = isDetailSheetOpen
            ? viewport.height * 0.22
            : usableCenterPt.y

        let rawTarget = CGPoint(
            x: target.center.x * focusScale - destX,
            y: target.center.y * focusScale - destY
        )
        let targetOffset = clampedContentOffset(rawTarget, scale: focusScale, viewport: viewport)

        guard abs(focusScale - currentScale) > 0.002 ||
                hypot(targetOffset.x - currentOffset.x, targetOffset.y - currentOffset.y) > 0.75 else {
            return
        }

        startCameraGlide(toScale: focusScale, toOffset: targetOffset, duration: 0.36)
    }

    private func dockSafeRect(
        for viewport: CGSize,
        extraHorizontalInset: CGFloat,
        extraTopInset: CGFloat,
        extraBottomInset: CGFloat
    ) -> CGRect {
        let m = TypeclassCameraGeometry.dockMetrics(
            for: viewport,
            safeAreaInsets: currentSafeAreaInsets,
            isCompactCanvasMode: isCompactCanvasMode
        )
        return CGRect(
            x: m.leadingInset + extraHorizontalInset,
            y: m.topInset + extraTopInset,
            width: max(40, viewport.width - m.leadingInset - m.trailingInset - extraHorizontalInset * 2),
            height: max(40, viewport.height - m.topInset - m.bottomInset - extraTopInset - extraBottomInset)
        )
    }

    private func nodeScreenRect(
        for item: PrecomputedTypeclassNode,
        scale: CGFloat,
        contentOffset: CGPoint
    ) -> CGRect {
        CGRect(
            x: item.rect.minX * scale - contentOffset.x,
            y: item.rect.minY * scale - contentOffset.y,
            width: item.rect.width * scale,
            height: item.rect.height * scale
        )
    }

    private func resolvedFocusScale(
        currentScale: CGFloat,
        fitScale: CGFloat,
        forceCenter: Bool,
        isCompactCanvasMode: Bool
    ) -> CGFloat {
        if isCompactCanvasMode {
            if forceCenter || isDetailSheetOpen {
                return min(max(max(currentScale, fitScale * 1.08), 0.94), 1.16)
            }
            return min(max(currentScale, fitScale), 1.04)
        }
        if forceCenter || isDetailSheetOpen {
            return min(max(max(currentScale, fitScale * 1.22), 0.94), 1.32)
        }
        if currentScale >= max(fitScale * 0.92, 0.68) {
            return currentScale
        }
        return min(max(fitScale * 1.08, 0.86), 1.12)
    }

    private func nudgeCameraIfNodeClipped(_ item: PrecomputedTypeclassNode) {
        let viewport = bounds.size
        guard viewport.width > 40, viewport.height > 40 else { return }
        let s = max(scrollView.zoomScale, 0.001)
        let safeRect = dockSafeRect(
            for: viewport,
            extraHorizontalInset: 24,
            extraTopInset: 20,
            extraBottomInset: 28
        )
        let nodeRect = nodeScreenRect(for: item, scale: s, contentOffset: scrollView.contentOffset)
        var screenDx: CGFloat = 0
        var screenDy: CGFloat = 0
        if nodeRect.minX < safeRect.minX {
            screenDx = safeRect.minX - nodeRect.minX
        } else if nodeRect.maxX > safeRect.maxX {
            screenDx = safeRect.maxX - nodeRect.maxX
        }
        if nodeRect.minY < safeRect.minY {
            screenDy = safeRect.minY - nodeRect.minY
        } else if nodeRect.maxY > safeRect.maxY {
            screenDy = safeRect.maxY - nodeRect.maxY
        }
        guard abs(screenDx) > 1.0 || abs(screenDy) > 1.0 else { return }

        userHasManuallyTransformed = true
        let proposed = CGPoint(
            x: scrollView.contentOffset.x - screenDx,
            y: scrollView.contentOffset.y - screenDy
        )
        let clamped = clampedContentOffset(proposed, scale: s, viewport: viewport)
        startCameraGlide(toScale: s, toOffset: clamped, duration: 0.30)
    }

    // MARK: - O(1) Tap Hit-Testing in World Coordinates

    @objc private func handleTapGesture(_ recognizer: UITapGestureRecognizer) {
        guard recognizer.state == .ended else { return }
        cancelCameraAnimation()

        let worldPoint = recognizer.location(in: worldContainerView)
        let slack = 6.0 / max(scrollView.zoomScale, 0.25)

        var hitNode: PrecomputedTypeclassNode? = nil
        if let selectedId = selectedNodeId,
           let selectedItem = layout.nodesById[selectedId],
           selectedItem.rect.insetBy(dx: -slack, dy: -slack).contains(worldPoint) {
            hitNode = selectedItem
        } else {
            for item in layout.nodes.reversed() {
                if item.rect.insetBy(dx: -slack, dy: -slack).contains(worldPoint) {
                    hitNode = item
                    break
                }
            }
        }

        if let hitNode {
            lastEmptyTapTimestamp = 0
            onTapNode?(hitNode.node.id)
            nudgeCameraIfNodeClipped(hitNode)
        } else {
            let now = CACurrentMediaTime()
            let viewPoint = recognizer.location(in: self)
            let isDoubleTapEmpty = (now - lastEmptyTapTimestamp) <= 0.40
                && hypot(viewPoint.x - lastEmptyTapLocation.x, viewPoint.y - lastEmptyTapLocation.y) <= 44
            if isDoubleTapEmpty {
                lastEmptyTapTimestamp = 0
                StudioHaptics.selection()
                fitToScreen(animated: true)
            } else {
                lastEmptyTapTimestamp = now
                lastEmptyTapLocation = viewPoint
            }
        }
    }

    // MARK: - UIScrollViewDelegate (Zero CPU Redraws During 120Hz Pan & Pinch!)

    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        worldContainerView
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        cancelCameraAnimation()
        userHasManuallyTransformed = true
    }

    func scrollViewWillBeginZooming(_ scrollView: UIScrollView, with view: UIView?) {
        cancelCameraAnimation()
        userHasManuallyTransformed = true
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard !isProgrammaticCameraUpdate else { return }
        syncDraftingGridTransform()
    }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        guard !isProgrammaticCameraUpdate else { return }
        syncDraftingGridTransform()
        notifyZoomHUD(for: scrollView.zoomScale, immediate: false)
    }

    func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
        syncDraftingGridTransform()
        notifyZoomHUD(for: scale, immediate: true)
        scheduleZoomAdaptiveRasterCheck(for: scale)
    }

    // MARK: - #if DEBUG 120Hz Programmatic Pan + Zoom Benchmark Sweep (ZERO Release Bytes)

    #if DEBUG
    func runDebugPanZoomSweep(completion: @escaping @MainActor () -> Void) {
        cancelCameraAnimation()
        activeDebugSweep = nil
        pendingDebugSweepWaitTask?.cancel()
        pendingDebugSweepWaitTask = nil

        if bounds.width <= 40 || bounds.height <= 40 {
            completion()
            return
        }
        if !hasFittedInitial {
            fitToViewport(bounds.size, animated: false)
        }

        let startSweep: @MainActor () -> Void = { [weak self] in
            guard let self else {
                completion()
                return
            }
            self.userHasManuallyTransformed = true
            self.activeDebugSweep = DebugPanZoomSweep(
                startTime: CACurrentMediaTime(),
                duration: 2.0,
                completion: completion
            )
            self.ensureDisplayLinkRunning()
        }

        let isBakedReady = (staticWorldLayer.contents != nil)
            && (selectedNodeId == nil || selectionOverlayLayer.contents != nil)
            && (asyncRasterTask == nil)

        if isBakedReady {
            startSweep()
        } else {
            pendingDebugSweepWaitTask = Task { @MainActor [weak self] in
                var waited = 0
                while let self,
                      (self.staticWorldLayer.contents == nil
                        || (self.selectedNodeId != nil && self.selectionOverlayLayer.contents == nil)
                        || self.asyncRasterTask != nil)
                      && waited < 40 {
                    try? await Task.sleep(nanoseconds: 20_000_000)
                    guard !Task.isCancelled else { return }
                    waited += 1
                }
                guard !Task.isCancelled else { return }
                // Yield ~120ms so initial Metal texture upload commits cleanly before sweep starts
                try? await Task.sleep(nanoseconds: 120_000_000)
                guard !Task.isCancelled else { return }
                startSweep()
            }
        }
    }

    private func applyDebugSweepFrame(t: Double) {
        let viewport = bounds.size
        guard viewport.width > 40, viewport.height > 40 else { return }

        // Smooth zoom profile: 0.78 -> 1.30 (first 55%), 1.30 -> 0.92 (last 45%)
        let targetScale: CGFloat
        if t < 0.55 {
            let u = t / 0.55
            let smooth = u * u * (3.0 - 2.0 * u)
            targetScale = CGFloat(0.78 + (1.30 - 0.78) * smooth)
        } else {
            let u = (t - 0.55) / 0.45
            let smooth = u * u * (3.0 - 2.0 * u)
            targetScale = CGFloat(1.30 + (0.92 - 1.30) * smooth)
        }

        // Smooth figure-8 / orbital sweep covering left, right, top, and bottom of the 24-node graph
        let angle = t * Double.pi * 2.0
        let worldFocusX = layout.canvasSize.width * CGFloat(0.5 + 0.36 * sin(angle))
        let worldFocusY = layout.canvasSize.height * CGFloat(0.5 + 0.30 * sin(angle * 2.0))
        let center = TypeclassCameraGeometry.usableCenter(
            for: viewport,
            isCompactCanvasMode: isCompactCanvasMode
        )
        let rawOffset = CGPoint(
            x: worldFocusX * targetScale - center.x,
            y: worldFocusY * targetScale - center.y
        )
        let clamped = clampedContentOffset(rawOffset, scale: targetScale, viewport: viewport)
        applyCameraImmediately(scale: targetScale, contentOffset: clamped, updateHUD: false)
    }
    #endif
}

private struct TypeclassGPUGraphViewportView: UIViewRepresentable {
    let layout: PrecomputedTypeclassLayout
    let camera: TypeclassCameraState
    let selectedNodeId: String?
    let ancestors: Set<String>
    let descendants: Set<String>
    let companions: Set<String>
    let showConceptualEdges: Bool
    let nodeProgressStates: [String: TypeclassNodeProgressState]
    let progressSignature: String
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let reduceMotion: Bool
    let isGraphActive: Bool
    let isTypeclassModeActive: Bool
    let onTapNode: (String) -> Void

    func makeUIView(context: Context) -> TypeclassGPUGraphHostView {
        let view = TypeclassGPUGraphHostView(frame: .zero)
        view.applyConfiguration(
            layout: layout,
            selectedNodeId: selectedNodeId,
            ancestors: ancestors,
            descendants: descendants,
            companions: companions,
            showConceptualEdges: showConceptualEdges,
            nodeProgressStates: nodeProgressStates,
            progressSignature: progressSignature,
            palette: palette,
            fontScale: fontScale,
            reduceMotion: reduceMotion,
            isGraphActive: isGraphActive,
            isTypeclassModeActive: isTypeclassModeActive,
            onTapNode: onTapNode,
            camera: camera
        )
        return view
    }

    func updateUIView(_ uiView: TypeclassGPUGraphHostView, context: Context) {
        uiView.applyConfiguration(
            layout: layout,
            selectedNodeId: selectedNodeId,
            ancestors: ancestors,
            descendants: descendants,
            companions: companions,
            showConceptualEdges: showConceptualEdges,
            nodeProgressStates: nodeProgressStates,
            progressSignature: progressSignature,
            palette: palette,
            fontScale: fontScale,
            reduceMotion: reduceMotion,
            isGraphActive: isGraphActive,
            isTypeclassModeActive: isTypeclassModeActive,
            onTapNode: onTapNode,
            camera: camera
        )
    }
}
