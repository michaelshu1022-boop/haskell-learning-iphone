import Foundation

// MARK: - Permanent Process-Wide Typeclass DAG Layout Cache

/// Thread-safe static layout cache keyed by `(clusterFilter, nodeCount, edgeCount)`.
/// Re-entering `图谱` or switching cluster filters hits ~0.05ms warm lookups process-wide
/// instead of recomputing `TypeclassLayoutEngine` on every view mount.
public final class TypeclassLayoutCache: @unchecked Sendable {
    public static let shared = TypeclassLayoutCache()

    private let lock = NSLock()
    private var layoutsByKey: [String: PrecomputedTypeclassLayout] = [:]

    private init() {}

    public func cacheKey(clusterFilter: String, nodeCount: Int, edgeCount: Int) -> String {
        "\(clusterFilter)::\(nodeCount)::\(edgeCount)"
    }

    public func cachedLayout(
        forClusterFilter clusterFilter: String,
        nodeCount: Int,
        edgeCount: Int
    ) -> PrecomputedTypeclassLayout? {
        let key = cacheKey(clusterFilter: clusterFilter, nodeCount: nodeCount, edgeCount: edgeCount)
        lock.lock()
        let hit = layoutsByKey[key]
        lock.unlock()
        return hit
    }

    public func store(
        _ layout: PrecomputedTypeclassLayout,
        forClusterFilter clusterFilter: String,
        nodeCount: Int,
        edgeCount: Int
    ) {
        let key = cacheKey(clusterFilter: clusterFilter, nodeCount: nodeCount, edgeCount: edgeCount)
        lock.lock()
        layoutsByKey[key] = layout
        lock.unlock()
    }

    public func layout(
        for dataset: TypeclassGraphDataset,
        clusterFilter: String
    ) -> PrecomputedTypeclassLayout {
        let nodeCount = dataset.nodes.count
        let edgeCount = dataset.edges.count
        if let hit = cachedLayout(
            forClusterFilter: clusterFilter,
            nodeCount: nodeCount,
            edgeCount: edgeCount
        ) {
            return hit
        }
        let computed = TypeclassLayoutEngine.compute(dataset: dataset, clusterFilter: clusterFilter)
        store(computed, forClusterFilter: clusterFilter, nodeCount: nodeCount, edgeCount: edgeCount)
        return computed
    }

    public func cacheKey(
        mode: TypeclassCanvasPresentationMode,
        nodeCount: Int,
        edgeCount: Int
    ) -> String {
        "\(mode.cacheKey)::\(nodeCount)::\(edgeCount)"
    }

    public func cachedLayout(
        for mode: TypeclassCanvasPresentationMode,
        nodeCount: Int,
        edgeCount: Int
    ) -> PrecomputedTypeclassLayout? {
        let key = cacheKey(mode: mode, nodeCount: nodeCount, edgeCount: edgeCount)
        lock.lock()
        let hit = layoutsByKey[key]
        lock.unlock()
        return hit
    }

    public func store(
        _ layout: PrecomputedTypeclassLayout,
        for mode: TypeclassCanvasPresentationMode,
        nodeCount: Int,
        edgeCount: Int
    ) {
        let key = cacheKey(mode: mode, nodeCount: nodeCount, edgeCount: edgeCount)
        lock.lock()
        layoutsByKey[key] = layout
        lock.unlock()
    }

    public func layout(
        for dataset: TypeclassGraphDataset,
        mode: TypeclassCanvasPresentationMode
    ) -> PrecomputedTypeclassLayout {
        let nodeCount = dataset.nodes.count
        let edgeCount = dataset.edges.count
        if let hit = cachedLayout(for: mode, nodeCount: nodeCount, edgeCount: edgeCount) {
            return hit
        }
        let computed = TypeclassLayoutEngine.compute(dataset: dataset, mode: mode)
        store(computed, for: mode, nodeCount: nodeCount, edgeCount: edgeCount)
        return computed
    }
}
