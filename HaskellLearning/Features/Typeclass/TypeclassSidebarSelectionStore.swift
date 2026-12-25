import Observation
import SwiftUI

// MARK: - O(1) Precomputed Sidebar Adjacency & Per-Row Isolated Selection Store

enum TypeclassRowRelation: Int, Equatable {
    case none = 0
    case ancestor = 1
    case descendant = 2
    case companion = 3

    var label: String? {
        switch self {
        case .none: return nil
        case .ancestor: return "超类"
        case .descendant: return "子类"
        case .companion: return "关联"
        }
    }
}

/// Narrowly-scoped per-row observable state so tapping a Typeclass node in the sidebar
/// ONLY invalidates the handful of rows whose `(isSelected, relation)` actually changed,
/// leaving unrelated rows at strictly 0 SwiftUI body evaluations.
@MainActor
@Observable
final class TypeclassSidebarRowState {
    var isSelected: Bool
    var relation: TypeclassRowRelation
    /// Retains the most recent non-empty lineage label (`超类` / `子类` / `关联`) so the pill
    /// never flashes a placeholder label while smoothly scaling/fading out.
    var lastRelationLabel: String
    /// One-shot selection pulse counter incremented only on animated user selection / re-focus.
    var selectionPulseToken: Int

    init(
        isSelected: Bool = false,
        relation: TypeclassRowRelation = .none,
        selectionPulseToken: Int = 0
    ) {
        self.isSelected = isSelected
        self.relation = relation
        self.lastRelationLabel = relation.label ?? "超类"
        self.selectionPulseToken = selectionPulseToken
    }
}

/// Narrowly-scoped per-row observable state for Typed Holes sidebar rows:
/// tapping Hole B while Hole A was selected invalidates ONLY 2 rows out of 20 (90% reduction).
@MainActor
@Observable
final class TypedHoleSidebarRowState {
    var isSelected: Bool
    var isSolved: Bool
    /// One-shot selection halo counter incremented only on animated user selection.
    var selectionPulseToken: Int

    init(isSelected: Bool = false, isSolved: Bool = false, selectionPulseToken: Int = 0) {
        self.isSelected = isSelected
        self.isSolved = isSolved
        self.selectionPulseToken = selectionPulseToken
    }
}

/// Non-observable sidebar selection coordinator backed by O(1) precomputed static adjacency tables.
/// Never triggers `TypeclassSidebarView.body` invalidation; pushes minimal delta updates strictly
/// to the individual affected `TypeclassSidebarRowState` / `TypedHoleSidebarRowState` leaf boxes.
@MainActor
final class TypeclassSidebarSelectionStore {
    struct AdjacencySets {
        let ancestors: Set<String>
        let descendants: Set<String>
        let companions: Set<String>
    }

    private var cachedNodeCount: Int = -1
    private var cachedEdgeCount: Int = -1
    private var adjacencyById: [String: AdjacencySets] = [:]

    private var graphRowStates: [String: TypeclassSidebarRowState] = [:]
    private var holeRowStates: [String: TypedHoleSidebarRowState] = [:]

    private var currentSelectedNodeId: String? = nil
    private var activeAffectedNodeIds: Set<String> = []

    private var currentSelectedHoleId: String? = nil
    private var currentSolvedHoleIds: Set<String> = []

    init() {}

    func prepareAdjacencyIfNeeded(
        dataset: TypeclassGraphDataset,
        repository: CurriculumRepository
    ) {
        guard cachedNodeCount != dataset.nodes.count || cachedEdgeCount != dataset.edges.count else {
            return
        }
        cachedNodeCount = dataset.nodes.count
        cachedEdgeCount = dataset.edges.count
        currentSelectedNodeId = nil
        activeAffectedNodeIds.removeAll(keepingCapacity: true)

        var table: [String: AdjacencySets] = [:]
        table.reserveCapacity(dataset.nodes.count)
        for node in dataset.nodes {
            table[node.id] = AdjacencySets(
                ancestors: repository.typeclassAncestors(for: node.id),
                descendants: repository.typeclassDescendants(for: node.id),
                companions: repository.typeclassCompanions(for: node.id)
            )
            if graphRowStates[node.id] == nil {
                graphRowStates[node.id] = TypeclassSidebarRowState()
            }
        }
        adjacencyById = table

        for hole in dataset.typedHoles where holeRowStates[hole.id] == nil {
            holeRowStates[hole.id] = TypedHoleSidebarRowState()
        }
    }

    func graphRowState(for nodeId: String) -> TypeclassSidebarRowState {
        if let existing = graphRowStates[nodeId] {
            return existing
        }
        let isSelected = (currentSelectedNodeId == nodeId)
        let relation = computeRelation(for: nodeId, relativeTo: currentSelectedNodeId)
        let created = TypeclassSidebarRowState(isSelected: isSelected, relation: relation)
        graphRowStates[nodeId] = created
        return created
    }

    func holeRowState(for holeId: String) -> TypedHoleSidebarRowState {
        if let existing = holeRowStates[holeId] {
            return existing
        }
        let created = TypedHoleSidebarRowState(
            isSelected: currentSelectedHoleId == holeId,
            isSolved: currentSolvedHoleIds.contains(holeId)
        )
        holeRowStates[holeId] = created
        return created
    }

    private func computeRelation(for nodeId: String, relativeTo selectedId: String?) -> TypeclassRowRelation {
        guard let selectedId, nodeId != selectedId, let sets = adjacencyById[selectedId] else {
            return .none
        }
        if sets.ancestors.contains(nodeId) { return .ancestor }
        if sets.descendants.contains(nodeId) { return .descendant }
        if sets.companions.contains(nodeId) { return .companion }
        return .none
    }

    private func performRowUpdate(animated: Bool, _ updates: () -> Void) {
        var transaction = Transaction()
        if animated {
            transaction.disablesAnimations = false
            transaction.animation = TypeclassSidebarMotion.selectionSpring
        } else {
            transaction.disablesAnimations = true
        }
        withTransaction(transaction, updates)
    }

    func syncGraphSelection(
        to newSelectedId: String?,
        animated: Bool = false,
        pulseIfAlreadySelected: Bool = false
    ) {
        if newSelectedId == currentSelectedNodeId && !(newSelectedId != nil && activeAffectedNodeIds.isEmpty) {
            if pulseIfAlreadySelected, animated, let id = newSelectedId, let box = graphRowStates[id] {
                box.selectionPulseToken &+= 1
            }
            return
        }

        var nextAffected: Set<String> = []
        if let newSelectedId {
            nextAffected.insert(newSelectedId)
            if let sets = adjacencyById[newSelectedId] {
                nextAffected.formUnion(sets.ancestors)
                nextAffected.formUnion(sets.descendants)
                nextAffected.formUnion(sets.companions)
            }
        }

        let deltaIds = activeAffectedNodeIds.union(nextAffected)
        performRowUpdate(animated: animated) {
            for id in deltaIds {
                guard let box = graphRowStates[id] else { continue }
                let wasSelected = box.isSelected
                let nextSelected = (id == newSelectedId)
                let nextRelation = computeRelation(for: id, relativeTo: newSelectedId)
                if let label = nextRelation.label, box.lastRelationLabel != label {
                    box.lastRelationLabel = label
                }
                if box.isSelected != nextSelected {
                    box.isSelected = nextSelected
                }
                if box.relation != nextRelation {
                    box.relation = nextRelation
                }
                if animated && nextSelected && !wasSelected {
                    box.selectionPulseToken &+= 1
                }
            }
        }

        currentSelectedNodeId = newSelectedId
        activeAffectedNodeIds = nextAffected
    }

    func syncHoleSelection(
        to newSelectedId: String?,
        solvedIds: Set<String>,
        animated: Bool = false
    ) {
        let selectionChanged = (newSelectedId != currentSelectedHoleId)
        let solvedDelta = currentSolvedHoleIds.symmetricDifference(solvedIds)
        guard selectionChanged || !solvedDelta.isEmpty else { return }

        performRowUpdate(animated: animated) {
            if selectionChanged {
                if let oldId = currentSelectedHoleId, let oldBox = holeRowStates[oldId], oldBox.isSelected {
                    oldBox.isSelected = false
                }
                if let newId = newSelectedId, let newBox = holeRowStates[newId] {
                    if !newBox.isSelected {
                        newBox.isSelected = true
                    }
                    if animated {
                        newBox.selectionPulseToken &+= 1
                    }
                }
            }
            for changedHoleId in solvedDelta {
                if let box = holeRowStates[changedHoleId] {
                    let solvedNow = solvedIds.contains(changedHoleId)
                    if box.isSolved != solvedNow {
                        box.isSolved = solvedNow
                    }
                }
            }
        }

        currentSelectedHoleId = newSelectedId
        currentSolvedHoleIds = solvedIds
    }
}

// MARK: - Pre-Indexed Sidebar Models & Zero-Layout Selection Bridge

struct IndexedTypeclassSidebarNode: Identifiable {
    let node: TypeclassNode
    let searchText: String

    var id: String { node.id }
}

struct TypeclassSidebarGroup: Identifiable {
    let cluster: TypeclassCluster
    let items: [IndexedTypeclassSidebarNode]

    var id: String { cluster.id }
}

struct IndexedTypedHoleSidebarItem: Identifiable {
    let holeId: String
    let indexText: String
    let displayTitle: String
    let fullTitle: String
    let compactSignature: String
    let searchText: String

    var id: String { holeId }
}

/// Isolated zero-layout bridge observing `store.selectedTypeclassId`, `store.selectedTypedHoleId`,
/// and `store.solvedTypedHoleIds` so `TypeclassSidebarView.body` NEVER invalidates on row tap,
/// while pushing O(degree)/O(1) delta updates strictly to affected per-row observable boxes.
struct TypeclassSidebarSelectionBridge: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let selectionStore: TypeclassSidebarSelectionStore
    let defaultNodeId: String?
    let defaultHoleId: String?

    init(
        selectionStore: TypeclassSidebarSelectionStore,
        defaultNodeId: String?,
        defaultHoleId: String?
    ) {
        self.selectionStore = selectionStore
        self.defaultNodeId = defaultNodeId
        self.defaultHoleId = defaultHoleId
    }

    var body: some View {
        let resolvedNodeId = store.selectedTypeclassId ?? defaultNodeId
        let resolvedHoleId = store.selectedTypedHoleId ?? defaultHoleId
        let solvedIds = store.solvedTypedHoleIds
        let datasetNodeCount = repository.typeclassGraph.nodes.count

        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                selectionStore.prepareAdjacencyIfNeeded(dataset: repository.typeclassGraph, repository: repository)
                selectionStore.syncGraphSelection(to: resolvedNodeId, animated: false)
                selectionStore.syncHoleSelection(to: resolvedHoleId, solvedIds: solvedIds, animated: false)
            }
            .onChange(of: datasetNodeCount) { _, _ in
                selectionStore.prepareAdjacencyIfNeeded(dataset: repository.typeclassGraph, repository: repository)
                selectionStore.syncGraphSelection(to: resolvedNodeId, animated: false)
                selectionStore.syncHoleSelection(to: resolvedHoleId, solvedIds: solvedIds, animated: false)
            }
            .onChange(of: resolvedNodeId) { _, nextNodeId in
                selectionStore.syncGraphSelection(to: nextNodeId, animated: !reduceMotion)
            }
            .onChange(of: resolvedHoleId) { _, nextHoleId in
                selectionStore.syncHoleSelection(
                    to: nextHoleId,
                    solvedIds: store.solvedTypedHoleIds,
                    animated: !reduceMotion
                )
            }
            .onChange(of: solvedIds) { _, nextSolved in
                selectionStore.syncHoleSelection(
                    to: store.selectedTypedHoleId ?? defaultHoleId,
                    solvedIds: nextSolved,
                    animated: !reduceMotion
                )
            }
    }
}
