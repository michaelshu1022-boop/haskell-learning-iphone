import CoreGraphics
import Foundation
import SwiftUI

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
}
