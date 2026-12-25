import QuartzCore
import SwiftUI

// MARK: - Graph Stage Navigation, Focus & Selection Actions

extension TypeclassGraphStageHost {
    func exitFullscreenGraphCanvas() {
        if reduceMotion {
            showFullscreenGraphCanvas = false
        } else {
            withAnimation(EditorialMotion.snappy) {
                showFullscreenGraphCanvas = false
            }
        }
        if useCompactGraphLayout {
            TypeclassGraphMemoryManager.evictCompactCaches()
        }
    }

    func openCompactClusterCanvas(clusterId: String, focusNodeId: String?) {
        let resolvedNodeId: String? = {
            if let focusNodeId, repository.typeclassNode(id: focusNodeId) != nil {
                return focusNodeId
            }
            if let currentId = store.selectedTypeclassId,
               let currentNode = repository.typeclassNode(id: currentId),
               currentNode.cluster == clusterId {
                return currentId
            }
            return dataset.nodes.first(where: { $0.cluster == clusterId })?.id
        }()

        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            compactCanvasTarget = .cluster(clusterId)
            if let resolvedNodeId {
                compactNavMemory.lastSelectedNodeId = resolvedNodeId
                if store.selectedTypeclassId != resolvedNodeId {
                    store.selectedTypeclassId = resolvedNodeId
                }
            }
        }
        if reduceMotion {
            showFullscreenGraphCanvas = true
        } else {
            withAnimation(EditorialMotion.snappy) {
                showFullscreenGraphCanvas = true
            }
        }
    }

    func openCompactSpineCanvas() {
        let spineIds = repository.effectSpineNodeIds()
        let spineSet = Set(spineIds)
        let resolvedNodeId: String? = {
            if let currentId = store.selectedTypeclassId, spineSet.contains(currentId) {
                return currentId
            }
            return spineSet.contains("Monad") ? "Monad" : spineIds.first
        }()

        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            compactCanvasTarget = .spine
            if let resolvedNodeId {
                compactNavMemory.lastSelectedNodeId = resolvedNodeId
                if store.selectedTypeclassId != resolvedNodeId {
                    store.selectedTypeclassId = resolvedNodeId
                }
            }
        }
        if reduceMotion {
            showFullscreenGraphCanvas = true
        } else {
            withAnimation(EditorialMotion.snappy) {
                showFullscreenGraphCanvas = true
            }
        }
    }

    func selectCompactCanvasTarget(_ nextTarget: CompactGraphCanvasTarget) {
        guard compactCanvasTarget != nextTarget else { return }
        let targetNodeId: String? = {
            switch nextTarget {
            case .spine:
                let spineIds = repository.effectSpineNodeIds()
                if let currentId = store.selectedTypeclassId, spineIds.contains(currentId) {
                    return currentId
                }
                return spineIds.contains("Monad") ? "Monad" : spineIds.first
            case .cluster(let clusterId):
                if let currentId = store.selectedTypeclassId,
                   let currentNode = repository.typeclassNode(id: currentId),
                   currentNode.cluster == clusterId {
                    return currentId
                }
                return dataset.nodes.first(where: { $0.cluster == clusterId })?.id
            }
        }()

        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            compactCanvasTarget = nextTarget
            if let targetNodeId {
                compactNavMemory.lastSelectedNodeId = targetNodeId
                if store.selectedTypeclassId != targetNodeId {
                    store.selectedTypeclassId = targetNodeId
                }
            }
        }
    }

    func selectRegularClusterFilter(_ newFilter: String) {
        guard studio.selectedClusterFilter != newFilter else { return }
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            studio.selectedClusterFilter = newFilter
        }
    }

    func viewNodeInClusterCanvas(_ node: TypeclassNode) {
        dismissStudioKeyboard()
        presentedSheet = nil
        if useCompactGraphLayout {
            openCompactClusterCanvas(clusterId: node.cluster, focusNodeId: node.id)
        } else {
            selectNode(node.id, focusOnCanvas: true, forceCenter: true)
        }
    }

    func jumpToCrossClusterNeighbor(_ neighbor: TypeclassNode) {
        if useCompactGraphLayout {
            dismissStudioKeyboard()
            presentedSheet = nil
            openCompactClusterCanvas(clusterId: neighbor.cluster, focusNodeId: neighbor.id)
        } else {
            selectNode(neighbor.id, focusOnCanvas: true, forceCenter: true)
        }
    }

    func consumeStoreTypeclassFocusRequestIfNeeded() {
        guard let request = store.typeclassFocusRequest else { return }
        guard !dataset.nodes.isEmpty else { return }

        guard let node = repository.typeclassNode(id: request.nodeId) else {
            store.consumeTypeclassFocusRequest(id: request.id)
            return
        }

        let alreadyOnTargetCluster: Bool = {
            if case .cluster(let activeCid) = compactCanvasTarget, activeCid == node.cluster {
                return true
            }
            return false
        }()

        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            if store.typeclassSubmode != .graph {
                store.typeclassSubmode = .graph
            }
            if store.selectedTypeclassId != node.id {
                store.selectedTypeclassId = node.id
            }
            if useCompactGraphLayout {
                compactNavMemory.lastSelectedNodeId = node.id
                compactCanvasTarget = .cluster(node.cluster)
                if request.openCanvas {
                    showFullscreenGraphCanvas = true
                }
            } else if studio.selectedClusterFilter != "ALL" && studio.selectedClusterFilter != node.cluster {
                studio.selectedClusterFilter = "ALL"
            }
        }

        if useCompactGraphLayout {
            if alreadyOnTargetCluster, let layout = resolvedLayout, layout.nodesById[node.id] != nil {
                camera.layout = layout
                camera.fitToScreen(animated: isGraphActive)
            }
        } else {
            if let layout = resolvedLayout, layout.nodesById[node.id] != nil {
                camera.layout = layout
                camera.focusNode(node.id, forceCenter: true)
            } else {
                camera.queuePendingFocus(nodeId: node.id, forceCenter: true)
            }
        }

        store.consumeTypeclassFocusRequest(id: request.id)
    }

    func handleDirectFocusRequest(nodeId: String, forceCenter: Bool) {
        if store.typeclassSubmode != .graph {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                store.typeclassSubmode = .graph
            }
        }
        if useCompactGraphLayout {
            if let node = repository.typeclassNode(id: nodeId) {
                let alreadyInLayout = resolvedLayout?.nodesById[nodeId] != nil
                if !alreadyInLayout {
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        compactCanvasTarget = .cluster(node.cluster)
                    }
                }
            }
            if forceCenter && !showFullscreenGraphCanvas {
                showFullscreenGraphCanvas = true
            }
        }
        if let layout = resolvedLayout, layout.nodesById[nodeId] != nil {
            camera.layout = layout
            camera.focusNode(nodeId, forceCenter: forceCenter)
        } else {
            camera.queuePendingFocus(nodeId: nodeId, forceCenter: forceCenter)
        }
    }

    func consumeFocusRequestIfNeeded() {
        guard studio.focusRequestToken != lastHandledFocusToken,
              let targetId = studio.focusRequestNodeId else { return }
        lastHandledFocusToken = studio.focusRequestToken
        handleDirectFocusRequest(nodeId: targetId, forceCenter: studio.focusRequestForceCenter)
    }

    func consumeDebugSheetFlagIfNeeded() {
        guard store.debugOpenTypeclassSheet else { return }
        store.debugOpenTypeclassSheet = false
        if store.typeclassSubmode != .graph {
            store.typeclassSubmode = .graph
        }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 280_000_000)
            openDetailSheet(initialDetent: .large)
        }
    }

    func openDetailSheet(initialDetent: PresentationDetent = TypeclassGraphStageHost.sheetMediumDetent) {
        dismissStudioKeyboard()
        StudioHaptics.tap()
        sheetDetent = initialDetent
        camera.isDetailSheetOpen = true
        if reduceMotion {
            presentedSheet = .specimen
        } else {
            withAnimation(EditorialMotion.disclosure) {
                presentedSheet = .specimen
            }
        }
    }

    func handleNodeTap(_ nodeId: String) {
        let now = CACurrentMediaTime()
        let isDoubleTap = (tapTracker.lastNodeId == nodeId) && (now - tapTracker.lastTapTime <= 0.42)
        tapTracker.lastNodeId = nodeId
        tapTracker.lastTapTime = now

        selectNode(nodeId, focusOnCanvas: false, forceCenter: false)
        if isDoubleTap {
            openDetailSheet()
        }
    }

    func selectNode(_ id: String, focusOnCanvas: Bool, forceCenter: Bool) {
        guard let node = repository.typeclassNode(id: id) else { return }
        if store.selectedTypeclassId != id {
            StudioHaptics.selection()
        }
        let needsFilterReset = studio.selectedClusterFilter != "ALL" && node.cluster != studio.selectedClusterFilter
        if needsFilterReset && focusOnCanvas {
            camera.queuePendingFocus(nodeId: id, forceCenter: forceCenter)
        }

        // Commit selection in a non-animated transaction so sidebar rows, specimen dock, and Canvas update
        // crisply on Frame 0 with zero layout churn.
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            if needsFilterReset {
                studio.selectedClusterFilter = "ALL"
            }
            if store.selectedTypeclassId != id {
                store.selectedTypeclassId = id
            }
            if useCompactGraphLayout {
                compactNavMemory.lastSelectedNodeId = id
            }
        }

        if focusOnCanvas && !needsFilterReset {
            camera.focusNode(id, forceCenter: forceCenter)
        }
    }
}
