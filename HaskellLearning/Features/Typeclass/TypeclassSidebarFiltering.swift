import SwiftUI

// MARK: - Pre-Indexed Sidebar Caching, Debounced Search & O(1) Cluster Filtering

extension TypeclassSidebarView {
    private func buildClusterFilterOptions() -> [StudioSidebarFilterOption] {
        var options: [StudioSidebarFilterOption] = [
            StudioSidebarFilterOption(
                id: "ALL",
                title: "全部",
                count: dataset.nodes.count,
                systemImage: "square.grid.2x2"
            )
        ]
        var seenIds: Set<String> = ["ALL"]
        for cluster in dataset.clusters {
            let count = repository.typeclassClusterNodeCount(for: cluster.id)
            guard count > 0, seenIds.insert(cluster.id).inserted else { continue }
            options.append(
                StudioSidebarFilterOption(
                    id: cluster.id,
                    title: TypeclassClusterStyle.shortTitle(for: cluster),
                    count: count
                )
            )
        }
        return options
    }

    private func buildIndexedNodes() -> [IndexedTypeclassSidebarNode] {
        dataset.nodes.map { node in
            IndexedTypeclassSidebarNode(
                node: node,
                searchText: "\(node.id) \(node.module) \(node.kind) \(node.intuition) \(node.minimalDefinition)".lowercased()
            )
        }
    }

    private func buildIndexedHoles() -> [IndexedTypedHoleSidebarItem] {
        dataset.typedHoles.enumerated().map { idx, hole in
            let sig = Self.compactHoleSignature(for: hole.inferredHoleType)
            return IndexedTypedHoleSidebarItem(
                holeId: hole.id,
                indexText: String(format: "%02d", idx + 1),
                displayTitle: Self.compactHoleSidebarTitle(for: hole.title),
                fullTitle: hole.title,
                compactSignature: sig,
                searchText: "\(hole.title) \(hole.conceptTag) \(hole.inferredHoleType) \(hole.relatedTypeclass ?? "") \(hole.fullTemplate)".lowercased()
            )
        }
    }

    private func computeGraphGroups(
        from entries: [IndexedTypeclassSidebarNode],
        clusterFilter: String,
        query: String
    ) -> (groups: [TypeclassSidebarGroup], visibleCount: Int) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var byCluster: [String: [IndexedTypeclassSidebarNode]] = [:]
        var visibleCount = 0

        for entry in entries {
            if clusterFilter != "ALL" && entry.node.cluster != clusterFilter {
                continue
            }
            if !trimmed.isEmpty && !entry.searchText.contains(trimmed) {
                continue
            }
            byCluster[entry.node.cluster, default: []].append(entry)
            visibleCount += 1
        }

        var groups: [TypeclassSidebarGroup] = []
        groups.reserveCapacity(dataset.clusters.count)
        for cluster in dataset.clusters {
            if let list = byCluster[cluster.id], !list.isEmpty {
                groups.append(TypeclassSidebarGroup(cluster: cluster, items: list))
            }
        }
        return (groups, visibleCount)
    }

    private func buildUnfilteredGroupsByClusterId(
        from allGroups: [TypeclassSidebarGroup],
        totalCount: Int
    ) -> [String: (groups: [TypeclassSidebarGroup], visibleCount: Int)] {
        var map: [String: (groups: [TypeclassSidebarGroup], visibleCount: Int)] = [:]
        map.reserveCapacity(allGroups.count + 1)
        map["ALL"] = (allGroups, totalCount)
        for group in allGroups {
            map[group.cluster.id] = ([group], group.items.count)
        }
        return map
    }

    private func fastGraphGroups(
        forClusterFilter clusterFilter: String,
        query: String,
        nodes: [IndexedTypeclassSidebarNode]? = nil,
        byClusterMap: [String: (groups: [TypeclassSidebarGroup], visibleCount: Int)]? = nil
    ) -> (groups: [TypeclassSidebarGroup], visibleCount: Int) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            let lookup = byClusterMap ?? unfilteredGroupsByClusterId
            if let hit = lookup[clusterFilter] {
                return hit
            }
        }
        return computeGraphGroups(
            from: nodes ?? indexedNodes,
            clusterFilter: clusterFilter,
            query: trimmed
        )
    }

    private func computeFilteredHoles(
        from entries: [IndexedTypedHoleSidebarItem],
        query: String
    ) -> [IndexedTypedHoleSidebarItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return entries }
        return entries.filter { $0.searchText.contains(trimmed) }
    }

    func rebuildInitialSidebarCache() {
        selectionStore.prepareAdjacencyIfNeeded(dataset: dataset, repository: repository)
        selectionStore.syncGraphSelection(to: store.selectedTypeclassId ?? defaultNodeId)
        selectionStore.syncHoleSelection(
            to: store.selectedTypedHoleId ?? defaultHoleId,
            solvedIds: store.solvedTypedHoleIds
        )

        let needsNodes = indexedNodes.count != dataset.nodes.count || (unfilteredNodeGroups.isEmpty && !dataset.nodes.isEmpty)
        let needsHoles = indexedHoles.count != dataset.typedHoles.count

        guard needsNodes || needsHoles || !hasInitializedCache else { return }

        let activeFilter = studio.selectedClusterFilter
        let nodes = needsNodes ? buildIndexedNodes() : indexedNodes
        let clusterOptions = (cachedClusterFilterOptions.isEmpty || needsNodes)
            ? buildClusterFilterOptions()
            : cachedClusterFilterOptions
        let allGroupsResult = (needsNodes || unfilteredNodeGroups.isEmpty)
            ? computeGraphGroups(from: nodes, clusterFilter: "ALL", query: "")
            : (groups: unfilteredNodeGroups, visibleCount: nodes.count)
        let clusterMap = (needsNodes || unfilteredGroupsByClusterId.isEmpty)
            ? buildUnfilteredGroupsByClusterId(from: allGroupsResult.groups, totalCount: allGroupsResult.visibleCount)
            : unfilteredGroupsByClusterId
        let activeGraphResult = fastGraphGroups(
            forClusterFilter: activeFilter,
            query: graphSearchQuery,
            nodes: nodes,
            byClusterMap: clusterMap
        )
        let graphTaskKey = "\(graphSearchQuery)|\(activeFilter)|\(dataset.nodes.count)"

        let holes = needsHoles ? buildIndexedHoles() : indexedHoles
        let holeResult = computeFilteredHoles(from: holes, query: holeSearchQuery)
        let holeTaskKey = holeFilterTaskKey

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            localClusterFilter = activeFilter
            indexedNodes = nodes
            unfilteredNodeGroups = allGroupsResult.groups
            unfilteredGroupsByClusterId = clusterMap
            cachedClusterFilterOptions = clusterOptions
            filteredNodeGroups = activeGraphResult.groups
            lastAppliedGraphQuery = graphSearchQuery
            lastAppliedGraphTaskKey = graphTaskKey

            indexedHoles = holes
            filteredHoles = holeResult
            lastAppliedHoleQuery = holeSearchQuery
            lastAppliedHoleTaskKey = holeTaskKey
            hasInitializedCache = true
        }
    }

    func selectClusterFilter(_ newFilter: String) {
        guard localClusterFilter != newFilter else { return }
        let result = fastGraphGroups(forClusterFilter: newFilter, query: graphSearchQuery)
        let nextTaskKey = "\(graphSearchQuery)|\(newFilter)|\(dataset.nodes.count)"

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            localClusterFilter = newFilter
            filteredNodeGroups = result.groups
            lastAppliedGraphQuery = graphSearchQuery
            lastAppliedGraphTaskKey = nextTaskKey
        }
        graphFilterSettleToken &+= 1
        switchController.scheduleClusterFilter(newFilter, studio: studio)
    }

    func applyDebouncedGraphFilter() async {
        let taskKey = graphFilterTaskKey
        guard taskKey != lastAppliedGraphTaskKey else { return }

        let query = graphSearchQuery
        if hasInitializedCache && query != lastAppliedGraphQuery && !query.isEmpty {
            try? await Task.sleep(nanoseconds: 130_000_000)
            guard !Task.isCancelled else { return }
        }

        let needsNodeRebuild = indexedNodes.count != dataset.nodes.count || (cachedClusterFilterOptions.isEmpty && !dataset.nodes.isEmpty)
        let sourceNodes = needsNodeRebuild ? buildIndexedNodes() : indexedNodes
        let clusterOptions = needsNodeRebuild ? buildClusterFilterOptions() : cachedClusterFilterOptions
        let defaultGroups = (needsNodeRebuild || (unfilteredNodeGroups.isEmpty && !sourceNodes.isEmpty))
            ? computeGraphGroups(from: sourceNodes, clusterFilter: "ALL", query: "").groups
            : unfilteredNodeGroups
        let clusterMap = (needsNodeRebuild || unfilteredGroupsByClusterId.isEmpty)
            ? buildUnfilteredGroupsByClusterId(from: defaultGroups, totalCount: sourceNodes.count)
            : unfilteredGroupsByClusterId

        let result = fastGraphGroups(
            forClusterFilter: localClusterFilter,
            query: query,
            nodes: sourceNodes,
            byClusterMap: clusterMap
        )
        guard !Task.isCancelled else { return }

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            if needsNodeRebuild {
                indexedNodes = sourceNodes
                unfilteredNodeGroups = defaultGroups
                unfilteredGroupsByClusterId = clusterMap
            } else if unfilteredNodeGroups.isEmpty && !defaultGroups.isEmpty {
                unfilteredNodeGroups = defaultGroups
                unfilteredGroupsByClusterId = clusterMap
            }
            if cachedClusterFilterOptions != clusterOptions {
                cachedClusterFilterOptions = clusterOptions
            }
            filteredNodeGroups = result.groups
            lastAppliedGraphQuery = query
            lastAppliedGraphTaskKey = taskKey
            hasInitializedCache = true
        }
    }

    func applyDebouncedHoleFilter() async {
        let taskKey = holeFilterTaskKey
        guard taskKey != lastAppliedHoleTaskKey else { return }

        let query = holeSearchQuery
        if hasInitializedCache && query != lastAppliedHoleQuery && !query.isEmpty {
            try? await Task.sleep(nanoseconds: 130_000_000)
            guard !Task.isCancelled else { return }
        }

        let sourceHoles: [IndexedTypedHoleSidebarItem]
        if indexedHoles.count != dataset.typedHoles.count {
            sourceHoles = buildIndexedHoles()
        } else {
            sourceHoles = indexedHoles
        }

        let result = computeFilteredHoles(from: sourceHoles, query: query)
        guard !Task.isCancelled else { return }

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            if indexedHoles.count != sourceHoles.count {
                indexedHoles = sourceHoles
            }
            filteredHoles = result
            lastAppliedHoleQuery = query
            lastAppliedHoleTaskKey = taskKey
            hasInitializedCache = true
        }
    }

    func handleExternalClusterFilterChange(_ newFilter: String) {
        switchController.cancelClusterFilterIfExternalChange(to: newFilter)
        guard localClusterFilter != newFilter else { return }
        let result = fastGraphGroups(forClusterFilter: newFilter, query: graphSearchQuery)
        let nextTaskKey = "\(graphSearchQuery)|\(newFilter)|\(dataset.nodes.count)"
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            localClusterFilter = newFilter
            filteredNodeGroups = result.groups
            lastAppliedGraphQuery = graphSearchQuery
            lastAppliedGraphTaskKey = nextTaskKey
        }
        graphFilterSettleToken &+= 1
    }

    func resetGraphFilters() {
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            graphSearchQuery = ""
            localClusterFilter = "ALL"
            studio.selectedClusterFilter = "ALL"
            filteredNodeGroups = unfilteredNodeGroups
            lastAppliedGraphQuery = ""
            lastAppliedGraphTaskKey = "|ALL|\(dataset.nodes.count)"
        }
        graphFilterSettleToken &+= 1
    }

    /// Trims redundant trailing "空洞" suffix inside the Typed Holes list so concise 1-line titles
    /// remain completely readable without ellipsis across all 20 challenges and font scales.
    private static func compactHoleSidebarTitle(for rawTitle: String) -> String {
        let trimmed = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasSuffix("空洞") && trimmed.count > 4 {
            return String(trimmed.dropLast(2)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return trimmed
    }

    /// Normalizes whitespace around the inferred hole type for crisp zero-truncation monospaced display.
    private static func compactHoleSignature(for rawType: String) -> String {
        let collapsed = rawType
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
        return "_ :: \(collapsed)"
    }
}
