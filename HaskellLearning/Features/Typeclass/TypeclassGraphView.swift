import Observation
import QuartzCore
import SwiftUI
import UIKit

// MARK: - Cross-Column Typeclass Studio State (Scoped to Typeclass Module)

@MainActor
@Observable
private final class TypeclassStudioCoordinator {
    static let shared = TypeclassStudioCoordinator()

    // Graph filter & camera focus coordination between Sidebar and Detail
    var selectedClusterFilter: String = "ALL"
    var focusRequestToken: Int = 0
    var focusRequestNodeId: String? = nil
    var focusRequestForceCenter: Bool = false

    /// Direct imperative focus channel registered by the mounted `TypeclassGraphStageHost`.
    /// Bypasses `focusRequestToken` observation churn on the 99% common path where the graph
    /// is already mounted and the tapped node lives inside the active cluster filter.
    @ObservationIgnored var directFocusHandler: ((_ nodeId: String, _ forceCenter: Bool) -> Void)? = nil
    @ObservationIgnored var directFocusOwnerId: UUID? = nil

    #if DEBUG
    @ObservationIgnored var debugRunPanZoomSweep: ((_ completion: @escaping @MainActor () -> Void) -> Void)? = nil
    @ObservationIgnored weak var debugTypedHolesScrollView: UIScrollView? = nil
    #endif

    // Typed Holes ephemeral UI session state (candidate selections & solved state persist in `AppStateStore`)
    var revealedStepsCountByHole: [String: Int] = [:]
    var showGhcHintByHole: [String: Bool] = [:]
    var wrongShakeTriggerByKey: [String: Int] = [:]

    private init() {}

    func registerDirectFocusHandler(
        ownerId: UUID,
        handler: @escaping (_ nodeId: String, _ forceCenter: Bool) -> Void
    ) {
        directFocusOwnerId = ownerId
        directFocusHandler = handler
    }

    func unregisterDirectFocusHandler(ownerId: UUID) {
        if directFocusOwnerId == ownerId {
            directFocusOwnerId = nil
            directFocusHandler = nil
        }
    }

    func requestFocus(
        on nodeId: String,
        in repository: CurriculumRepository,
        forceCenter: Bool = false
    ) {
        let needsFilterReset: Bool = {
            guard selectedClusterFilter != "ALL",
                  let node = repository.typeclassNode(id: nodeId) else {
                return false
            }
            return node.cluster != selectedClusterFilter
        }()

        if needsFilterReset {
            focusRequestNodeId = nodeId
            focusRequestForceCenter = forceCenter
            focusRequestToken += 1
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                selectedClusterFilter = "ALL"
            }
            return
        }

        if let directFocusHandler {
            directFocusHandler(nodeId, forceCenter)
        } else {
            focusRequestNodeId = nodeId
            focusRequestForceCenter = forceCenter
            focusRequestToken += 1
        }
    }
}

// MARK: - O(1) Precomputed Sidebar Adjacency & Per-Row Isolated Selection Store

private enum TypeclassRowRelation: Int, Equatable {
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
private final class TypeclassSidebarRowState {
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
private final class TypedHoleSidebarRowState {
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
private final class TypeclassSidebarSelectionStore {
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

/// Narrowly-scoped observable telemetry so live 120fps pinch zoom percentages update ONLY the
/// single `TypeclassZoomPercentReadout` leaf text without re-evaluating `TypeclassDetailView`.
@MainActor
@Observable
private final class TypeclassCameraHUDState {
    var zoomPercent: Int = 100
}

/// Non-observable cluster-filter switch controller for `TypeclassSidebarView`:
/// yields one main-actor turn so Frame 0 belongs 100% to the 120fps liquid chip glide
/// and O(1) non-animated sidebar swap, while cancelling superseded rapid taps.
@MainActor
private final class TypeclassSwitchController {
    private var clusterFilterTask: Task<Void, Never>?
    private var pendingClusterFilter: String?

    func scheduleClusterFilter(_ newFilter: String, studio: TypeclassStudioCoordinator) {
        clusterFilterTask?.cancel()
        clusterFilterTask = nil
        guard studio.selectedClusterFilter != newFilter else {
            pendingClusterFilter = nil
            return
        }
        pendingClusterFilter = newFilter
        clusterFilterTask = Task { @MainActor [weak self] in
            await Task.yield()
            guard !Task.isCancelled else { return }
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                studio.selectedClusterFilter = newFilter
            }
            self?.pendingClusterFilter = nil
            self?.clusterFilterTask = nil
        }
    }

    func cancelClusterFilterIfExternalChange(to newFilter: String) {
        if let pending = pendingClusterFilter, pending != newFilter {
            clusterFilterTask?.cancel()
            clusterFilterTask = nil
            pendingClusterFilter = nil
        }
    }

    func cancelAll() {
        clusterFilterTask?.cancel()
        clusterFilterTask = nil
        pendingClusterFilter = nil
    }
}

/// Pure-GPU keep-alive cross-fade wrapper for sub-tab panes.
/// Animates ONLY its own outer `.opacity` and optional `.scaleEffect` / `.offset` layers in an isolated
/// transaction so child `List`s, `ScrollView`s, and `Canvas` layers receive ZERO
/// layout-diff animation churn even when `store.typeclassSubmode` mutates inside a non-animated transaction.
private struct TypeclassCrossfadeLayer<Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let isActive: Bool
    let duration: Double
    let inactiveScale: CGFloat
    let inactiveOffsetY: CGFloat
    let useSpringSettle: Bool
    let disableWhenInactive: Bool
    let animateInitialAppear: Bool
    private let content: Content

    @State private var animatedActive: Bool

    init(
        isActive: Bool,
        duration: Double = 0.16,
        inactiveScale: CGFloat = 0.992,
        inactiveOffsetY: CGFloat = 0,
        useSpringSettle: Bool = false,
        disableWhenInactive: Bool = false,
        animateInitialAppear: Bool = false,
        @ViewBuilder content: () -> Content
    ) {
        self.isActive = isActive
        self.duration = duration
        self.inactiveScale = inactiveScale
        self.inactiveOffsetY = inactiveOffsetY
        self.useSpringSettle = useSpringSettle
        self.disableWhenInactive = disableWhenInactive
        self.animateInitialAppear = animateInitialAppear
        self.content = content()
        self._animatedActive = State(initialValue: animateInitialAppear ? false : isActive)
    }

    private var transitionAnimation: Animation {
        useSpringSettle ? TypeclassSidebarMotion.filterSettleSpring : .easeOut(duration: duration)
    }

    var body: some View {
        content
            .scaleEffect(reduceMotion || inactiveScale == 1.0 ? 1.0 : (animatedActive ? 1.0 : inactiveScale))
            .offset(y: reduceMotion || inactiveOffsetY == 0 ? 0 : (animatedActive ? 0 : inactiveOffsetY))
            .opacity(animatedActive ? 1 : 0)
            .allowsHitTesting(isActive)
            .disabled(disableWhenInactive && !isActive)
            .accessibilityHidden(!isActive)
            .zIndex(isActive ? 1 : 0)
            .onAppear {
                guard animateInitialAppear, isActive, !animatedActive else { return }
                if reduceMotion {
                    animatedActive = true
                } else {
                    withAnimation(transitionAnimation) {
                        animatedActive = true
                    }
                }
            }
            .onChange(of: isActive) { _, next in
                guard animatedActive != next else { return }
                if reduceMotion {
                    animatedActive = next
                } else {
                    withAnimation(transitionAnimation) {
                        animatedActive = next
                    }
                }
            }
    }
}

private struct IndexedTypeclassSidebarNode: Identifiable {
    let node: TypeclassNode
    let searchText: String

    var id: String { node.id }
}

private struct TypeclassSidebarGroup: Identifiable {
    let cluster: TypeclassCluster
    let items: [IndexedTypeclassSidebarNode]

    var id: String { cluster.id }
}

private struct IndexedTypedHoleSidebarItem: Identifiable {
    let holeId: String
    let indexText: String
    let displayTitle: String
    let fullTitle: String
    let compactSignature: String
    let searchText: String

    var id: String { holeId }
}

/// Single-identity modal destination so tapping related nodes inside the sheet
/// smoothly morphs monograph content without dismissing & re-presenting the sheet.
private enum TypeclassSheetDestination: Identifiable {
    case specimen

    var id: String { "specimen" }
}

/// Architectural cluster short labels for Typeclassopedia sidebar filters.
/// Strictly monochrome — no competing rainbow cluster hues.
private enum TypeclassClusterStyle {
    static func shortTitle(for cluster: TypeclassCluster) -> String {
        switch cluster.id {
        case "value-algebra": return "代数"
        case "container-effect": return "效应脊柱"
        case "mtl-effects": return "MTL"
        case "traversal-dual": return "遍历/对偶"
        case "generalised-morphism": return "范畴/态射"
        default: return cluster.labelZh
        }
    }
}

// MARK: - Calibrated 120fps Sidebar Motion Tokens, Tactile Row Style & One-Shot Pulse Ring

private enum TypeclassSidebarMotion {
    /// Crisp pure-GPU press-down / release spring for sidebar rows.
    static let pressSpring: Animation = .spring(response: 0.18, dampingFraction: 0.82)

    /// Fluid per-row selection highlight, leading rail bloom, lineage pill & checkmark spring.
    static let selectionSpring: Animation = .spring(response: 0.28, dampingFraction: 0.84)

    /// Subtle editorial settle spring for cluster filter swaps and sub-tab cross-glides.
    static let filterSettleSpring: Animation = .spring(response: 0.26, dampingFraction: 0.88)
}

// MARK: - Unified Native Sidebar (`TypeclassSidebarView`)

/// Native iPadOS sidebar for the Typeclass Graph & Typed Holes studio.
/// Pinned stationary header (search field + submode switch + lightweight cluster chips) sits ABOVE `List`
/// so scrolling and searching stay locked at 120fps with zero `.searchable` / `UISearchController` churn,
/// zero synchronous filtering in `var body`, and zero auto-selection mutations while typing.
public struct TypeclassSidebarView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isCompactSidebarSheet) private var isCompactSidebarSheet
    @Environment(\.dismissCompactDirectorySheet) private var dismissCompactDirectorySheet
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    @State private var studio = TypeclassStudioCoordinator.shared
    @State private var switchController = TypeclassSwitchController()
    @State private var selectionStore = TypeclassSidebarSelectionStore()
    @State private var browsingSubmode: TypeclassSubmode = .graph
    @State private var localClusterFilter: String = TypeclassStudioCoordinator.shared.selectedClusterFilter
    @State private var graphSearchQuery: String = ""
    @State private var holeSearchQuery: String = ""
    @State private var graphFilterSettleToken: Int = 0

    // Pre-indexed sidebar caches updated strictly once on mount & on debounced search changes
    // (NEVER filtered inside `var body`; cluster chip switching is O(1) dictionary lookup < 0.05ms)
    @State private var indexedNodes: [IndexedTypeclassSidebarNode] = []
    @State private var unfilteredNodeGroups: [TypeclassSidebarGroup] = []
    @State private var unfilteredGroupsByClusterId: [String: (groups: [TypeclassSidebarGroup], visibleCount: Int)] = [:]
    @State private var indexedHoles: [IndexedTypedHoleSidebarItem] = []
    @State private var filteredNodeGroups: [TypeclassSidebarGroup] = []
    @State private var filteredHoles: [IndexedTypedHoleSidebarItem] = []
    @State private var cachedClusterFilterOptions: [StudioSidebarFilterOption] = []
    @State private var lastAppliedGraphQuery: String = ""
    @State private var lastAppliedHoleQuery: String = ""
    @State private var lastAppliedGraphTaskKey: String = ""
    @State private var lastAppliedHoleTaskKey: String = ""
    @State private var hasInitializedCache: Bool = false

    public init() {}

    private var dataset: TypeclassGraphDataset {
        repository.typeclassGraph
    }

    private var defaultNodeId: String? {
        repository.typeclassNode(id: "Monad")?.id ?? dataset.nodes.first?.id
    }

    private var defaultHoleId: String? {
        dataset.typedHoles.first?.id
    }

    private var displayedSubmode: TypeclassSubmode {
        isCompactSidebarSheet ? browsingSubmode : store.typeclassSubmode
    }

    private var activeSearchBinding: Binding<String> {
        Binding(
            get: { displayedSubmode == .graph ? graphSearchQuery : holeSearchQuery },
            set: { newValue in
                if displayedSubmode == .graph {
                    graphSearchQuery = newValue
                } else {
                    holeSearchQuery = newValue
                }
            }
        )
    }

    private var graphFilterTaskKey: String {
        "\(graphSearchQuery)|\(localClusterFilter)|\(dataset.nodes.count)"
    }

    private var holeFilterTaskKey: String {
        "\(holeSearchQuery)|\(dataset.typedHoles.count)"
    }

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

    private func rebuildInitialSidebarCache() {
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

    private func selectClusterFilter(_ newFilter: String) {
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

    private func applyDebouncedGraphFilter() async {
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

    private func applyDebouncedHoleFilter() async {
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

    public var body: some View {
        let isGraphSubmode = displayedSubmode == .graph
        let isCompactLandscape = verticalSizeClass == .compact

        VStack(spacing: 0) {
            // Stationary fixed-height top chrome: never changes vertical height on submode toggle
            // so BOTH keep-alive sidebar `List`s experience 0.0pt frame jump and 0 UICollectionView relayout.
            VStack(alignment: .leading, spacing: isCompactLandscape ? 6 : 10) {
                TypeclassSidebarSearchBar(
                    text: activeSearchBinding,
                    prompt: isGraphSubmode
                        ? "搜索 Functor、Monad、模块…"
                        : "搜索空洞类型、概念标签…"
                )

                StudioLiquidSegmentedControl(
                    options: TypeclassSubmode.allCases,
                    selection: displayedSubmode,
                    title: \.title,
                    accessibilityId: { "typeclass_submode_\($0.rawValue)" },
                    onSelect: { newMode in
                        if isCompactSidebarSheet {
                            guard browsingSubmode != newMode else { return }
                            browsingSubmode = newMode
                        } else {
                            guard store.typeclassSubmode != newMode else { return }
                            var transaction = Transaction()
                            transaction.disablesAnimations = true
                            withTransaction(transaction) {
                                store.typeclassSubmode = newMode
                            }
                        }
                    }
                )
            }
            .padding(.horizontal, 12)
            .padding(.top, isCompactLandscape ? 4 : 8)
            .padding(.bottom, isCompactLandscape ? 6 : 10)
            .background(palette.sidebarBackground)

            // Keep-alive sub-tab ZStack: both `代数图谱` and `Typed Holes` sidebar Lists stay
            // mounted permanently and glide purely on GPU (opacity + 4pt vertical settle, zero List teardown!).
            ZStack {
                TypeclassCrossfadeLayer(
                    isActive: isGraphSubmode,
                    duration: 0.20,
                    inactiveScale: 1.0,
                    inactiveOffsetY: 4.0,
                    useSpringSettle: true,
                    disableWhenInactive: true
                ) {
                    VStack(spacing: 0) {
                        graphSubheaderStrip
                        HairlineDivider()
                        List {
                            graphDirectorySections(groups: filteredNodeGroups)
                        }
                        .studioSidebarFilterSettle(trigger: graphFilterSettleToken, reduceMotion: reduceMotion)
                    }
                }

                TypeclassCrossfadeLayer(
                    isActive: !isGraphSubmode,
                    duration: 0.20,
                    inactiveScale: 1.0,
                    inactiveOffsetY: 4.0,
                    useSpringSettle: true,
                    disableWhenInactive: true
                ) {
                    VStack(spacing: 0) {
                        HairlineDivider()
                        List {
                            typedHolesDirectorySections(items: filteredHoles)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .studioSidebarStyle()
        .background {
            TypeclassSidebarSelectionBridge(
                selectionStore: selectionStore,
                defaultNodeId: defaultNodeId,
                defaultHoleId: defaultHoleId
            )
        }
        .onAppear {
            browsingSubmode = store.typeclassSubmode
            rebuildInitialSidebarCache()
        }
        .onChange(of: store.typeclassSubmode) { _, nextSubmode in
            if browsingSubmode != nextSubmode {
                browsingSubmode = nextSubmode
            }
        }
        .onDisappear {
            switchController.cancelAll()
        }
        .task(id: graphFilterTaskKey) {
            await applyDebouncedGraphFilter()
        }
        .task(id: holeFilterTaskKey) {
            await applyDebouncedHoleFilter()
        }
        .onChange(of: studio.selectedClusterFilter) { _, newFilter in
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
    }

    @ViewBuilder
    private var graphSubheaderStrip: some View {
        if !cachedClusterFilterOptions.isEmpty {
            StudioLiquidFilterChipBar(
                items: cachedClusterFilterOptions,
                selection: localClusterFilter,
                title: \.title,
                badgeCount: \.count,
                icon: nil,
                accessibilityId: { "typeclass_cluster_chip_\($0.id)" },
                onSelect: { option in
                    selectClusterFilter(option.id)
                }
            )
            .padding(.horizontal, 12)
            .padding(.bottom, verticalSizeClass == .compact ? 6 : 10)
            .background(palette.sidebarBackground)
        }
    }

    @ViewBuilder
    private func typeclassSidebarLottieEmptyState(
        title: String,
        message: String,
        onReset: @escaping () -> Void
    ) -> some View {
        VStack(spacing: 10) {
            StudioEmptyStateLottieView(size: 64)

            Text(title)
                .font(EditorialFonts.scaled(13.5, weight: .semibold, scale: fontScale))
                .foregroundStyle(palette.secondaryInk)
                .multilineTextAlignment(.center)

            if !message.isEmpty {
                Text(message)
                    .font(EditorialFonts.scaled(12, scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
                    .multilineTextAlignment(.center)
            }

            Button("重置筛选", action: onReset)
                .buttonStyle(EditorialOutlineButtonStyle(compact: true))
                .padding(.top, 4)
        }
        .padding(.vertical, verticalSizeClass == .compact ? 14 : 24)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    @ViewBuilder
    private func graphDirectorySections(groups: [TypeclassSidebarGroup]) -> some View {
        if dataset.nodes.isEmpty {
            Section {
                StudioSidebarEmptyState(
                    systemImage: "point.3.connected.trianglepath.dotted",
                    title: "正在载入代数图谱",
                    message: "核心类型类层级数据即将就绪。",
                    resetLabel: nil,
                    onReset: nil
                )
            }
        } else if groups.isEmpty {
            Section {
                typeclassSidebarLottieEmptyState(
                    title: "未找到匹配的类型类",
                    message: "请尝试清空关键词或切换回“全部”分类。"
                ) {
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
            }
        } else {
            ForEach(groups) { group in
                Section {
                    ForEach(group.items) { entry in
                        TypeclassGraphSidebarRow(
                            node: entry.node,
                            rowState: selectionStore.graphRowState(for: entry.node.id),
                            selectionStore: selectionStore,
                            studio: studio
                        )
                    }
                } header: {
                    StudioSidebarSectionHeader(group.cluster.labelZh, countText: "\(group.items.count)")
                }
            }
        }
    }

    @ViewBuilder
    private func typedHolesDirectorySections(items: [IndexedTypedHoleSidebarItem]) -> some View {
        if dataset.typedHoles.isEmpty {
            Section {
                StudioSidebarEmptyState(
                    systemImage: "questionmark.square.dashed",
                    title: "暂无 Typed Holes 练习",
                    message: "类型推导数据集尚未加载。",
                    resetLabel: nil,
                    onReset: nil
                )
            }
        } else if items.isEmpty {
            Section {
                typeclassSidebarLottieEmptyState(
                    title: "没有匹配的推导题",
                    message: "请尝试清空搜索词以查看全部题目。"
                ) {
                    holeSearchQuery = ""
                }
            }
        } else {
            Section {
                ForEach(items) { entry in
                    TypedHoleSidebarRow(
                        item: entry,
                        rowState: selectionStore.holeRowState(for: entry.holeId),
                        selectionStore: selectionStore
                    )
                }
            } header: {
                StudioSidebarSectionHeader("Hindley-Milner 推导题", countText: "\(items.count)")
            }
        }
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

// MARK: - Zero-Truncation Isolated Sidebar Rows (`TypeclassGraphSidebarRow` & `TypedHoleSidebarRow`)

/// Isolated zero-layout bridge observing `store.selectedTypeclassId`, `store.selectedTypedHoleId`,
/// and `store.solvedTypedHoleIds` so `TypeclassSidebarView.body` NEVER invalidates on row tap,
/// while pushing O(degree)/O(1) delta updates strictly to affected per-row observable boxes.
private struct TypeclassSidebarSelectionBridge: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let selectionStore: TypeclassSidebarSelectionStore
    let defaultNodeId: String?
    let defaultHoleId: String?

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

private struct TypeclassGraphSidebarRowContent: View, Equatable {
    let nodeId: String
    let kindShort: String
    let isSelected: Bool
    let relation: TypeclassRowRelation
    let lastRelationLabel: String
    let selectionPulseToken: Int
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?
    let reduceMotion: Bool

    var body: some View {
        let relationLabel = relation.label
        let hasRelation = relationLabel != nil
        let selectionAnimation: Animation? = reduceMotion ? nil : TypeclassSidebarMotion.selectionSpring

        HStack(alignment: .center, spacing: 9) {
            // Fixed-frame architectural node dot + unified pure-GPU dual-ring pulse (0% idle CPU)
            ZStack {
                StudioSidebarSelectPulse(
                    trigger: selectionPulseToken,
                    reduceMotion: reduceMotion,
                    accentColor: palette.accent,
                    baseSize: 11
                )

                Circle()
                    .fill(
                        isSelected
                            ? palette.accent
                            : (hasRelation ? palette.secondaryInk.opacity(0.76) : palette.structuralRule.opacity(0.72))
                    )
                    .frame(width: 6.5, height: 6.5)
                    .scaleEffect(isSelected ? 1.0 : (hasRelation ? 0.84 : 0.68))
                    .animation(selectionAnimation, value: isSelected)
                    .animation(selectionAnimation, value: hasRelation)
            }
            .frame(width: 12, height: max(14, round(14 * fontScale.scaleMultiplier)))
            .accessibilityHidden(true)

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(nodeId)
                    .font(EditorialFonts.scaledCode(
                        13.5,
                        weight: EditorialFonts.weight(
                            for: legibilityWeight,
                            regular: isSelected ? .semibold : .medium,
                            bold: .bold
                        ),
                        scale: fontScale
                    ))
                    .foregroundStyle(isSelected ? palette.tintedSelectionInk : palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.80)
                    .allowsTightening(true)
                    .layoutPriority(2)
                    .animation(selectionAnimation, value: isSelected)

                Spacer(minLength: 4)

                // Constant-structure trailing ZStack: zero UICollectionView subview swap or width jitter
                ZStack(alignment: .trailing) {
                    Text(kindShort)
                        .font(EditorialFonts.scaledCode(10.5, weight: .regular, scale: fontScale))
                        .foregroundStyle(isSelected ? palette.secondaryInk : palette.mutedInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                        .allowsTightening(true)
                        .scaleEffect(reduceMotion ? 1.0 : (hasRelation ? 0.92 : 1.0), anchor: .trailing)
                        .opacity(hasRelation ? 0 : 1)
                        .animation(selectionAnimation, value: hasRelation)
                        .animation(selectionAnimation, value: isSelected)
                        .accessibilityHidden(hasRelation)

                    Text(relationLabel ?? lastRelationLabel)
                        .font(EditorialFonts.scaledCode(10.5, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(palette.linen))
                        .overlay(Capsule().strokeBorder(palette.hairline, lineWidth: 0.5))
                        .scaleEffect(reduceMotion ? 1.0 : (hasRelation ? 1.0 : 0.84), anchor: .trailing)
                        .offset(x: reduceMotion ? 0 : (hasRelation ? 0 : 3))
                        .opacity(hasRelation ? 1 : 0)
                        .animation(selectionAnimation, value: hasRelation)
                        .accessibilityHidden(!hasRelation)
                }
                .layoutPriority(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, 12)
        .padding(.trailing, 10)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(isSelected ? palette.tintedSelectionFill : Color.clear)
                .animation(selectionAnimation, value: isSelected)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(
                    isSelected ? palette.tintedSelectionBorder : Color.clear,
                    lineWidth: palette.isHighContrast ? 1.0 : 0.75
                )
                .animation(selectionAnimation, value: isSelected)
        )
        .overlay(alignment: .leading) {
            StudioSidebarSelectionRail(
                isSelected: isSelected,
                reduceMotion: reduceMotion,
                accentColor: palette.accent
            )
            .padding(.leading, 4)
        }
        .contentShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
    }
}

private struct TypeclassGraphSidebarRow: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isCompactSidebarSheet) private var isCompactSidebarSheet
    @Environment(\.dismissCompactDirectorySheet) private var dismissCompactDirectorySheet

    let node: TypeclassNode
    let rowState: TypeclassSidebarRowState
    let selectionStore: TypeclassSidebarSelectionStore
    let studio: TypeclassStudioCoordinator

    var body: some View {
        let isSelected = rowState.isSelected
        let relation = rowState.relation
        let lastRelationLabel = rowState.lastRelationLabel
        let selectionPulseToken = rowState.selectionPulseToken
        let relationLabel = relation.label

        Button {
            StudioHaptics.selection()
            selectionStore.syncGraphSelection(
                to: node.id,
                animated: !reduceMotion,
                pulseIfAlreadySelected: true
            )
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                if isCompactSidebarSheet && store.typeclassSubmode != .graph {
                    store.typeclassSubmode = .graph
                }
                if store.selectedTypeclassId != node.id {
                    store.selectedTypeclassId = node.id
                }
            }
            studio.requestFocus(on: node.id, in: repository, forceCenter: isCompactSidebarSheet)
            if isCompactSidebarSheet {
                dismissCompactDirectorySheet?()
            }
        } label: {
            TypeclassGraphSidebarRowContent(
                nodeId: node.id,
                kindShort: node.kindShort,
                isSelected: isSelected,
                relation: relation,
                lastRelationLabel: lastRelationLabel,
                selectionPulseToken: selectionPulseToken,
                palette: palette,
                fontScale: fontScale,
                legibilityWeight: legibilityWeight,
                reduceMotion: reduceMotion
            )
            .equatable()
        }
        .buttonStyle(StudioSidebarRowButtonStyle(reduceMotion: reduceMotion))
        .hoverEffect(.highlight)
        .listRowInsets(EdgeInsets(top: 2, leading: 8, bottom: 2, trailing: 8))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .accessibilityLabel("\(node.id)，模块 \(node.module)，种类 \(node.kindShort)\(relationLabel.map { "，\($0)" } ?? "")")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct TypedHoleSidebarRowContent: View, Equatable {
    let indexText: String
    let displayTitle: String
    let isSelected: Bool
    let isSolved: Bool
    let selectionPulseToken: Int
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?
    let reduceMotion: Bool

    var body: some View {
        let selectionAnimation: Animation? = reduceMotion ? nil : TypeclassSidebarMotion.selectionSpring

        HStack(alignment: .center, spacing: 8) {
            StudioSidebarIndexBadge(
                indexText,
                isSelected: isSelected,
                isCompleted: isSolved
            )
            .animation(selectionAnimation, value: isSelected)
            .animation(selectionAnimation, value: isSolved)
            .background {
                StudioSidebarSelectPulse(
                    trigger: selectionPulseToken,
                    reduceMotion: reduceMotion,
                    accentColor: palette.accent,
                    baseSize: 16
                )
            }

            Text(displayTitle)
                .font(EditorialFonts.scaled(
                    13.5,
                    weight: EditorialFonts.weight(
                        for: legibilityWeight,
                        regular: isSelected ? .semibold : .medium,
                        bold: .bold
                    ),
                    scale: fontScale
                ))
                .foregroundStyle(isSelected ? palette.tintedSelectionInk : palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.76)
                .allowsTightening(true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .animation(selectionAnimation, value: isSelected)

            // Always mounted constant-slot completion checkmark for smooth pure-GPU pop without row reflow
            Image(systemName: "checkmark")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(isSelected ? palette.tintedSelectionInk : palette.verified)
                .frame(width: 14, alignment: .trailing)
                .scaleEffect(reduceMotion ? 1.0 : (isSolved ? 1.0 : 0.45))
                .opacity(isSolved ? 1.0 : 0.0)
                .animation(selectionAnimation, value: isSolved)
                .animation(selectionAnimation, value: isSelected)
                .accessibilityHidden(true)
        }
        .padding(.leading, 12)
        .padding(.trailing, 10)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(isSelected ? palette.tintedSelectionFill : Color.clear)
                .animation(selectionAnimation, value: isSelected)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(
                    isSelected ? palette.tintedSelectionBorder : Color.clear,
                    lineWidth: palette.isHighContrast ? 1.0 : 0.75
                )
                .animation(selectionAnimation, value: isSelected)
        )
        .overlay(alignment: .leading) {
            StudioSidebarSelectionRail(
                isSelected: isSelected,
                reduceMotion: reduceMotion,
                accentColor: palette.accent
            )
            .padding(.leading, 4)
        }
        .contentShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
    }
}

private struct TypedHoleSidebarRow: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isCompactSidebarSheet) private var isCompactSidebarSheet
    @Environment(\.dismissCompactDirectorySheet) private var dismissCompactDirectorySheet

    let item: IndexedTypedHoleSidebarItem
    let rowState: TypedHoleSidebarRowState
    let selectionStore: TypeclassSidebarSelectionStore

    var body: some View {
        let isSelected = rowState.isSelected
        let isSolved = rowState.isSolved
        let selectionPulseToken = rowState.selectionPulseToken

        Button {
            if !isCompactSidebarSheet && isSelected && store.typeclassSubmode == .typedHoles {
                return
            }
            StudioHaptics.selection()
            selectionStore.syncHoleSelection(
                to: item.holeId,
                solvedIds: store.solvedTypedHoleIds,
                animated: !reduceMotion
            )
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                if isCompactSidebarSheet && store.typeclassSubmode != .typedHoles {
                    store.typeclassSubmode = .typedHoles
                }
                if store.selectedTypedHoleId != item.holeId {
                    store.selectedTypedHoleId = item.holeId
                }
            }
            if isCompactSidebarSheet {
                dismissCompactDirectorySheet?()
            }
        } label: {
            TypedHoleSidebarRowContent(
                indexText: item.indexText,
                displayTitle: item.displayTitle,
                isSelected: isSelected,
                isSolved: isSolved,
                selectionPulseToken: selectionPulseToken,
                palette: palette,
                fontScale: fontScale,
                legibilityWeight: legibilityWeight,
                reduceMotion: reduceMotion
            )
            .equatable()
        }
        .buttonStyle(StudioSidebarRowButtonStyle(reduceMotion: reduceMotion))
        .hoverEffect(.highlight)
        .listRowInsets(EdgeInsets(top: 2, leading: 8, bottom: 2, trailing: 8))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .accessibilityLabel("第 \(item.indexText) 题，\(item.fullTitle)\(isSolved ? "，已完成推导" : "")，推断类型 \(item.compactSignature)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Isolated 120fps Zoom Readout Leaf

private struct TypeclassZoomPercentReadout: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    let hud: TypeclassCameraHUDState
    var frameWidth: CGFloat = 44

    var body: some View {
        Text("\(hud.zoomPercent)%")
            .font(EditorialFonts.scaledCode(12, weight: .medium, scale: fontScale).monospacedDigit())
            .foregroundStyle(palette.secondaryInk)
            .lineLimit(1)
            .minimumScaleFactor(0.82)
            .frame(width: frameWidth, alignment: .center)
            .accessibilityLabel("当前缩放比例 \(hud.zoomPercent)%")
    }
}

// MARK: - Full-Bleed Spatial Graph Studio & Zero-Lag Typed Holes Detail (`TypeclassDetailView`)

/// Full-bleed iPadOS spatial studio for the Typeclassopedia Algebraic Graph & Typed Holes Workbench:
/// - Clean architectural world-space infinite drafting dot grid over RootShellView's shared studio canvas (ZERO circular rings).
/// - Apple Freeform / Maps-grade 1:1 pixel-locked pan, two-finger focal-point pinch zoom & damped inertial deceleration.
/// - Keep-alive graph host + pre-warmed keep-alive Typed Holes host so switching holes NEVER re-evaluates
///   the hidden Canvas and switching `代数图谱 <-> Typed Holes` cross-fades cleanly on GPU (0.16s `.easeOut`)
///   with zero teardown/rebuild hitch.
/// - Weighted spring specimen card / spatial sheet & `EditorialFluidDisclosure` GHC diagnostics with full `\.studioFontScale` scaling.
public struct TypeclassDetailView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    // Keep-alive sub-tab mount flags: both `TypeclassGraphStageHost` (24-node algebra graph) and
    // `TypedHolesWorkbenchView` (20 Typed Holes) remain cleanly alive inside a single ZStack.
    // `TypedHolesWorkbenchView` quietly pre-warms ~450ms after Typeclass activates so even the
    // very FIRST tap to `Typed Holes` glides at 120fps with zero mount hitch and zero Lottie flash.
    @State private var hasMountedGraph: Bool = false
    @State private var hasMountedHoles: Bool = false
    @State private var hasPrewarmedGecko: Bool = false
    @State private var stageWidth: CGFloat = 0

    public init() {}

    public var body: some View {
        let isGraphActive = store.typeclassSubmode == .graph
        let isHolesActive = store.typeclassSubmode == .typedHoles
        let shouldMountGraph = hasMountedGraph || isGraphActive
        let shouldMountHoles = hasMountedHoles || isHolesActive
        let isCompactLandscape = verticalSizeClass == .compact
        let isCompactMobile = (stageWidth == 0) || (horizontalSizeClass == .compact) || (stageWidth < 600) || isCompactLandscape

        // Decouple viewport measurement from child width via a zero-minimum-width layout probe
        // so wide horizontal stacks can NEVER ratchet or pin `stageWidth` on iPhone portrait.
        Color.clear
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onGeometryChange(for: Int.self) { proxy in
                let w = proxy.size.width
                guard w.isFinite, w > 0 else { return 0 }
                return Int(w.rounded())
            } action: { nextInt in
                let nextWidth = CGFloat(nextInt)
                guard nextWidth > 0 else { return }
                if stageWidth == 0 || abs(stageWidth - nextWidth) >= 4 {
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        stageWidth = nextWidth
                    }
                }
            }
            .overlay {
                VStack(spacing: 0) {
                    if isCompactMobile {
                        TypeclassCompactSubmodeBar(isCompactLandscape: isCompactLandscape)
                    }

                    ZStack {
                        if shouldMountGraph {
                            TypeclassCrossfadeLayer(
                                isActive: isGraphActive,
                                duration: 0.16,
                                inactiveScale: 0.992,
                                animateInitialAppear: hasMountedHoles && isGraphActive
                            ) {
                                TypeclassGraphStageHost(
                                    stageWidth: stageWidth,
                                    isGraphActive: isGraphActive
                                )
                            }
                        }

                        if shouldMountHoles {
                            TypeclassCrossfadeLayer(
                                isActive: isHolesActive,
                                duration: 0.16,
                                inactiveScale: 0.992,
                                animateInitialAppear: hasMountedGraph && isHolesActive
                            ) {
                                TypeclassHolesWorkspaceHost(
                                    stageWidth: stageWidth,
                                    isHolesActive: isHolesActive
                                )
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background {
                TypeclassDetailPrewarmObserver(
                    isHolesActive: isHolesActive,
                    hasMountedGraph: hasMountedGraph,
                    hasMountedHoles: hasMountedHoles,
                    onMountGraph: {
                        guard !hasMountedGraph else { return }
                        var tx = Transaction()
                        tx.disablesAnimations = true
                        withTransaction(tx) {
                            hasMountedGraph = true
                        }
                    },
                    onMountHoles: {
                        guard !hasMountedHoles else { return }
                        var tx = Transaction()
                        tx.disablesAnimations = true
                        withTransaction(tx) {
                            hasMountedHoles = true
                        }
                    }
                )
                #if DEBUG
                TypeclassW24DebugBenchmarkObserver(
                    onEnsureGraphMounted: {
                        if !hasMountedGraph {
                            var tx = Transaction()
                            tx.disablesAnimations = true
                            withTransaction(tx) {
                                hasMountedGraph = true
                            }
                        }
                    },
                    onEnsureHolesMounted: {
                        if !hasMountedHoles {
                            var tx = Transaction()
                            tx.disablesAnimations = true
                            withTransaction(tx) {
                                hasMountedHoles = true
                            }
                        }
                    }
                )
                #endif
            }
            .toolbar {
                TypeclassDetailToolbarContent()
            }
        .onAppear {
            syncInitialSelections()
            if store.debugOpenTypeclassSheet && store.typeclassSubmode != .graph {
                store.typeclassSubmode = .graph
            }
            recordMountedSubmode(store.typeclassSubmode)
            let dataset = repository.typeclassGraph
            if !hasPrewarmedGecko && !dataset.nodes.isEmpty {
                hasPrewarmedGecko = true
                let activeFontScale = fontScale
                let adjacencySnapshot: [String: TypeclassCanvasRenderCache.AdjacencySnapshot] = Dictionary(
                    uniqueKeysWithValues: dataset.nodes.map { node in
                        (
                            node.id,
                            TypeclassCanvasRenderCache.AdjacencySnapshot(
                                ancestors: repository.typeclassAncestors(for: node.id),
                                descendants: repository.typeclassDescendants(for: node.id),
                                companions: repository.typeclassCompanions(for: node.id)
                            )
                        )
                    }
                )
                Task.detached(priority: .background) {
                    // Defer non-urgent monograph-sheet prewarm so initial GPU graph bake gets 100% CPU headroom
                    // and finishes within ~120ms of tab entry with zero contention on 3-core A10X.
                    try? await Task.sleep(nanoseconds: 3_500_000_000)
                    guard !Task.isCancelled else { return }
                    GeckoTypeSignatureParser.prewarm(dataset: dataset)
                    let allLayout = TypeclassLayoutCache.shared.layout(for: dataset, clusterFilter: "ALL")
                    TypeclassCanvasRenderCache.shared.prewarm(
                        layout: allLayout,
                        adjacencyById: adjacencySnapshot,
                        fontScale: activeFontScale
                    )
                    // Prewarm adaptive monograph syntax highlights so sheet opens & live switches hit O(1) cache
                    for node in dataset.nodes {
                        if !node.coreSignature.isEmpty {
                            _ = HaskellSyntaxHighlighter.highlight(node.coreSignature)
                        }
                        if !node.minimalDefinition.isEmpty {
                            _ = HaskellSyntaxHighlighter.highlight(node.minimalDefinition)
                        }
                        for law in node.laws {
                            _ = HaskellSyntaxHighlighter.highlight(law.equation)
                        }
                        for inst in node.instances {
                            if let example = inst.example, !example.isEmpty {
                                _ = HaskellSyntaxHighlighter.highlight(example)
                            }
                        }
                    }
                }
            }
        }
        .onChange(of: store.typeclassSubmode) { _, newMode in
            recordMountedSubmode(newMode)
        }
    }

    private func recordMountedSubmode(_ mode: TypeclassSubmode) {
        switch mode {
        case .graph:
            if !hasMountedGraph {
                hasMountedGraph = true
            }
        case .typedHoles:
            if !hasMountedHoles {
                hasMountedHoles = true
            }
        }
    }

    private func syncInitialSelections() {
        let dataset = repository.typeclassGraph
        let needsTC = store.selectedTypeclassId == nil
        let needsHole = store.selectedTypedHoleId == nil
        guard needsTC || needsHole else { return }
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            if needsTC {
                store.selectedTypeclassId = repository.typeclassNode(id: "Monad")?.id ?? dataset.nodes.first?.id
            }
            if needsHole {
                store.selectedTypedHoleId = dataset.typedHoles.first?.id
            }
        }
    }
}

/// Compact iPhone top segmented switcher (`代数图谱` | `Typed Holes`) with Original Option B
/// (`Duolingo 轻立体积木`) `.graph` tactile badge so iPhone users can switch submodes in 1 tap.
private struct TypeclassCompactSubmodeBar: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    let isCompactLandscape: Bool

    var body: some View {
        let effectiveDark = palette.isDark || (palette.isAdaptive && colorScheme == .dark)
        let graphKind = DuolingoTactileIconKind.graph
        let trackFill = effectiveDark ? palette.elevatedSurface : palette.linen

        VStack(spacing: 0) {
            HStack(spacing: 10) {
                DuolingoTactileIconView(
                    kind: .graph,
                    isActive: true,
                    isDark: effectiveDark,
                    size: isCompactLandscape ? 24 : 28
                )

                HStack(spacing: 4) {
                    ForEach(TypeclassSubmode.allCases) { mode in
                        let isSelected = (store.typeclassSubmode == mode)
                        Button {
                            guard store.typeclassSubmode != mode else { return }
                            StudioHaptics.selection()
                            var tx = Transaction()
                            tx.disablesAnimations = true
                            withTransaction(tx) {
                                store.typeclassSubmode = mode
                            }
                        } label: {
                            Text(mode.title)
                                .font(
                                    EditorialFonts.scaled(
                                        13,
                                        weight: EditorialFonts.weight(
                                            for: legibilityWeight,
                                            regular: isSelected ? .semibold : .medium,
                                            bold: .bold
                                        ),
                                        scale: fontScale
                                    )
                                )
                                .foregroundStyle(isSelected ? Color.white : palette.secondaryInk)
                                .lineLimit(1)
                                .minimumScaleFactor(0.82)
                                .frame(maxWidth: .infinity)
                                .frame(minHeight: isCompactLandscape ? 32 : 36)
                                .background {
                                    if isSelected {
                                        ZStack {
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .fill(graphKind.lipColor)
                                                .offset(y: 2)

                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .fill(graphKind.faceColor)
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                        .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.75)
                                                )
                                        }
                                        .padding(.bottom, 2)
                                    }
                                }
                                .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.97, pressedOpacity: 0.90))
                        .accessibilityIdentifier("typeclass_compact_submode_\(mode.rawValue)")
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
                .padding(3)
                .background(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(trackFill)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .strokeBorder(
                            palette.isHighContrast ? palette.structuralRule : palette.hairline,
                            lineWidth: palette.isHighContrast ? 1.0 : 0.65
                        )
                )
                .animation(
                    EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                    value: store.typeclassSubmode
                )
            }
            .padding(.horizontal, 12)
            .padding(.vertical, isCompactLandscape ? 5 : 8)
            .frame(maxWidth: .infinity)
            .background(palette.canvas)

            HairlineDivider()
        }
    }
}

/// Isolated `ToolbarContent` leaf so `TypeclassDetailView.body` never re-evaluates when `store.activeMode` changes.
private struct TypeclassDetailToolbarContent: ToolbarContent {
    @Environment(AppStateStore.self) private var store

    var body: some ToolbarContent {
        if store.activeMode == .typeclass && store.typeclassSubmode == .typedHoles {
            ToolbarItem(placement: .topBarTrailing) {
                TypedHoleRelatedToolbarButton()
            }
        }
    }
}

/// Narrowly-scoped toolbar button leaf so switching between the 20 Typed Holes never invalidates `TypeclassDetailView.body`.
private struct TypedHoleRelatedToolbarButton: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository

    @State private var studio = TypeclassStudioCoordinator.shared

    private var activeHole: TypedHoleChallenge? {
        if let id = store.selectedTypedHoleId, let matched = repository.typedHole(id: id) {
            return matched
        }
        return repository.typeclassGraph.typedHoles.first
    }

    var body: some View {
        if let hole = activeHole,
           let relatedTC = hole.relatedTypeclass,
           repository.typeclassNode(id: relatedTC) != nil {
            Button {
                StudioHaptics.selection()
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    store.selectedTypeclassId = relatedTC
                    store.typeclassSubmode = .graph
                }
                studio.requestFocus(on: relatedTC, in: repository, forceCenter: true)
            } label: {
                Label("查看 \(relatedTC)", systemImage: "point.3.connected.trianglepath.dotted")
            }
            .accessibilityLabel("切换到类型类图谱并定位 \(relatedTC)")
        }
    }
}

/// Isolated keep-alive host for the 120fps Spatial Graph Canvas, floating specimen dock, and monograph sheet.
/// Strictly NEVER observes `store.selectedTypeclassId`, `camera.scale`, or `camera.offset` inside `body`,
/// so tapping any sidebar node or gliding the 120Hz camera triggers ZERO host or dock re-evaluations.
private struct TypeclassGraphStageHost: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    let stageWidth: CGFloat
    let isGraphActive: Bool

    @State private var studio = TypeclassStudioCoordinator.shared
    @State private var camera = TypeclassCameraState()
    @State private var directFocusOwnerId = UUID()

    private static let sheetMediumDetent: PresentationDetent = .fraction(0.64)

    // Full-bleed graph camera & spatial sheet state
    @State private var showConceptualEdges: Bool = true
    @State private var lastHandledFocusToken: Int = 0
    @State private var presentedSheet: TypeclassSheetDestination? = nil
    @State private var sheetDetent: PresentationDetent = TypeclassGraphStageHost.sheetMediumDetent
    @State private var asyncLayoutByKey: [String: PrecomputedTypeclassLayout] = [:]

    // Zero-latency single-tap selection + double-tap sheet open tracking (non-observable scratch)
    @State private var tapTracker = TypeclassNodeTapTracker()

    // MARK: - O(1) Derived Lookups (Zero Main-Thread Layout or DFS)

    private var dataset: TypeclassGraphDataset {
        repository.typeclassGraph
    }

    private var layoutCacheKey: String {
        TypeclassLayoutCache.shared.cacheKey(
            clusterFilter: studio.selectedClusterFilter,
            nodeCount: dataset.nodes.count,
            edgeCount: dataset.edges.count
        )
    }

    /// Strictly non-blocking O(1) lookup backed by process-wide `TypeclassLayoutCache.shared` (~0.05ms warm hit).
    /// NEVER computes `TypeclassLayoutEngine.compute` synchronously on `@MainActor` inside `body`!
    private var resolvedLayout: PrecomputedTypeclassLayout? {
        if let hit = TypeclassLayoutCache.shared.cachedLayout(
            forClusterFilter: studio.selectedClusterFilter,
            nodeCount: dataset.nodes.count,
            edgeCount: dataset.edges.count
        ) {
            return hit
        }
        return asyncLayoutByKey[layoutCacheKey]
    }

    var body: some View {
        graphStudioStage(isGraphActive: isGraphActive)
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
                    onSelectRelatedNode: { targetId in
                        selectNode(targetId, focusOnCanvas: true, forceCenter: true)
                    },
                    onOpenChapter: { chapterId in
                        dismissStudioKeyboard()
                        presentedSheet = nil
                        store.jumpToChapter(chapterId)
                    },
                    onOpenHackage: { query in
                        dismissStudioKeyboard()
                        presentedSheet = nil
                        store.jumpToHackage(query: query)
                    },
                    onOpenPattern: { patternId in
                        dismissStudioKeyboard()
                        presentedSheet = nil
                        store.jumpToPattern(patternId)
                    },
                    onOpenTypedHole: { holeId in
                        dismissStudioKeyboard()
                        presentedSheet = nil
                        store.jumpToTypedHole(holeId)
                    }
                )
                .environment(\.editorialPalette, palette)
                .environment(\.studioFontScale, fontScale)
                .preferredColorScheme(palette.theme.preferredColorScheme)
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
                if !active && presentedSheet != nil {
                    presentedSheet = nil
                }
            }
            .task(id: layoutCacheKey) {
                let currentDataset = dataset
                guard !currentDataset.nodes.isEmpty else { return }
                let filter = studio.selectedClusterFilter
                let key = layoutCacheKey

                if let hit = TypeclassLayoutCache.shared.cachedLayout(
                    forClusterFilter: filter,
                    nodeCount: currentDataset.nodes.count,
                    edgeCount: currentDataset.edges.count
                ) {
                    if asyncLayoutByKey[key] == nil {
                        var tx = Transaction()
                        tx.disablesAnimations = true
                        withTransaction(tx) {
                            asyncLayoutByKey[key] = hit
                        }
                    }
                    return
                }

                // Cold miss: compute DAG layout strictly off-main-thread without blocking `@MainActor`
                let isVisible = store.activeMode == .typeclass && isGraphActive
                let computed = await Task.detached(priority: isVisible ? .userInitiated : .utility) {
                    TypeclassLayoutCache.shared.layout(for: currentDataset, clusterFilter: filter)
                }.value
                guard !Task.isCancelled else { return }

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
    }

    // MARK: - Full-Bleed Architectural Graph Stage

    @ViewBuilder
    private func graphStudioStage(isGraphActive: Bool) -> some View {
        if dataset.nodes.isEmpty {
            ContentUnavailableView(
                "正在载入 Typeclassopedia 代数图谱",
                systemImage: "point.3.connected.trianglepath.dotted",
                description: Text("核心类型类节点与超类关系即将就绪。")
            )
        } else if let layout = resolvedLayout {
            let isSheetOpen = presentedSheet != nil

            ZStack {
                TypeclassGraphStageView(
                    layout: layout,
                    camera: camera,
                    showConceptualEdges: showConceptualEdges,
                    isGraphActive: isGraphActive,
                    onTapNode: { nodeId in
                        handleNodeTap(nodeId)
                    }
                )
                .ignoresSafeArea(edges: .bottom)

                // Floating Spatial Specimen Card + Camera Control Pill (smooth weighted spring hide/reveal with sheet)
                VStack {
                    Spacer(minLength: 0)
                    floatingBottomDock(layout: layout, isSheetOpen: isSheetOpen)
                }
                .opacity(isSheetOpen ? 0 : 1)
                .offset(y: reduceMotion ? 0 : (isSheetOpen ? 22 : 0))
                .scaleEffect(reduceMotion ? 1.0 : (isSheetOpen ? 0.96 : 1.0), anchor: .bottom)
                .allowsHitTesting(!isSheetOpen)
                .accessibilityHidden(isSheetOpen)
                .animation(
                    EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion),
                    value: isSheetOpen
                )
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            // Cold layout computing off-main-thread (< 8ms); zero main-thread block on early cold tap
            Color.clear
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: - Floating Spatial Specimen Dock + Camera Pill (Single-Tier Width Routing — Zero Multi-Glass Cloning)

    @ViewBuilder
    private func floatingBottomDock(layout: PrecomputedTypeclassLayout, isSheetOpen: Bool) -> some View {
        let isCompactLandscape = verticalSizeClass == .compact
        let isCompactPortrait = !isCompactLandscape && (stageWidth == 0 || horizontalSizeClass == .compact || stageWidth < 600)

        if isCompactLandscape {
            // Compact Landscape (iPhone landscape): slim 1-row dock preserving generous vertical graph canvas room
            HStack(alignment: .center, spacing: 8) {
                TypeclassCompactMobileSpecimenCard(
                    isSheetOpen: isSheetOpen,
                    slimLandscape: true,
                    onOpenDetailSheet: { openDetailSheet() }
                )
                .frame(maxWidth: .infinity, alignment: .leading)

                TypeclassCompactMobileCameraBar(
                    layout: layout,
                    camera: camera,
                    showConceptualEdges: $showConceptualEdges,
                    slimLandscape: true
                )
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
        } else if isCompactPortrait {
            // Compact Portrait (iPhone SE / iPhone 18 Pro / narrow split): Craft × Duolingo 2-row tactile dock
            // strictly clamped to viewport width with ZERO `.fixedSize` overflow or left/right clipping.
            VStack(spacing: 10) {
                TypeclassCompactMobileCameraBar(
                    layout: layout,
                    camera: camera,
                    showConceptualEdges: $showConceptualEdges,
                    slimLandscape: false
                )

                TypeclassCompactMobileSpecimenCard(
                    isSheetOpen: isSheetOpen,
                    slimLandscape: false,
                    onOpenDetailSheet: { openDetailSheet() }
                )
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 12)
            .padding(.bottom, 12)
        } else {
            // iPad Regular Workspace (100% preserved)
            let availableWidth = max(stageWidth - 32, 240)
            let isLargeScale = (fontScale == .large || fontScale == .extraLarge)
            let cameraPillBudget: CGFloat = isLargeScale ? 366 : 344
            let wideCardCeiling: CGFloat = isLargeScale ? 548 : 504
            let wideCardMax: CGFloat = min(wideCardCeiling, max(isLargeScale ? 464 : 420, availableWidth - cameraPillBudget - 16))
            let medCardMax: CGFloat = isLargeScale ? 412 : 380

            let dockContent = Group {
                if availableWidth >= 780 {
                    // 1. Wide (Full-bleed portrait >= 812pt & Landscape): Specimen Card leading + full-label Camera Pill trailing
                    HStack(alignment: .bottom, spacing: 10) {
                        TypeclassFloatingSpecimenCardHost(
                            compact: false,
                            isSheetOpen: isSheetOpen,
                            onOpenDetailSheet: { openDetailSheet() }
                        )
                        .frame(minWidth: 356, idealWidth: wideCardMax, maxWidth: wideCardMax, alignment: .leading)

                        Spacer(minLength: 6)

                        TypeclassFloatingCameraPill(
                            layout: layout,
                            camera: camera,
                            showConceptualEdges: $showConceptualEdges,
                            compactLabels: false,
                            iconOnlyConceptual: false
                        )
                    }
                } else if availableWidth >= 650 {
                    // 2. Medium (~682pt...811pt): Compact Specimen Card leading + icon-led Camera Pill trailing
                    HStack(alignment: .bottom, spacing: 8) {
                        TypeclassFloatingSpecimenCardHost(
                            compact: true,
                            isSheetOpen: isSheetOpen,
                            onOpenDetailSheet: { openDetailSheet() }
                        )
                        .frame(minWidth: 304, idealWidth: medCardMax - 18, maxWidth: medCardMax, alignment: .leading)

                        Spacer(minLength: 6)

                        TypeclassFloatingCameraPill(
                            layout: layout,
                            camera: camera,
                            showConceptualEdges: $showConceptualEdges,
                            compactLabels: true,
                            iconOnlyConceptual: false
                        )
                    }
                } else if availableWidth >= 390 {
                    // 3. Narrow Split / Sidebar Open (~422pt...681pt): Clean vertical stack with 12pt glass-halo clearance
                    VStack(alignment: .trailing, spacing: 12) {
                        TypeclassFloatingSpecimenCardHost(
                            compact: false,
                            isSheetOpen: isSheetOpen,
                            onOpenDetailSheet: { openDetailSheet() }
                        )
                        .frame(maxWidth: .infinity, alignment: .leading)

                        TypeclassFloatingCameraPill(
                            layout: layout,
                            camera: camera,
                            showConceptualEdges: $showConceptualEdges,
                            compactLabels: false,
                            iconOnlyConceptual: false
                        )
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                } else {
                    // 4. Compact Slide Over (< 422pt): Compact Specimen Card + compact icon-only Camera Pill with 12pt clearance
                    VStack(alignment: .trailing, spacing: 12) {
                        TypeclassFloatingSpecimenCardHost(
                            compact: true,
                            isSheetOpen: isSheetOpen,
                            onOpenDetailSheet: { openDetailSheet() }
                        )
                        .frame(maxWidth: .infinity, alignment: .leading)

                        TypeclassFloatingCameraPill(
                            layout: layout,
                            camera: camera,
                            showConceptualEdges: $showConceptualEdges,
                            compactLabels: true,
                            iconOnlyConceptual: true
                        )
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 14)

            if #available(iOS 26.0, *), !reduceTransparency {
                GlassEffectContainer(spacing: 16) {
                    dockContent
                }
            } else {
                dockContent
            }
        }
    }

    // MARK: - Actions & Helpers

    private func handleDirectFocusRequest(nodeId: String, forceCenter: Bool) {
        if store.typeclassSubmode != .graph {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                store.typeclassSubmode = .graph
            }
        }
        if let layout = resolvedLayout, layout.nodesById[nodeId] != nil {
            camera.layout = layout
            camera.focusNode(nodeId, forceCenter: forceCenter)
        } else {
            camera.queuePendingFocus(nodeId: nodeId, forceCenter: forceCenter)
        }
    }

    private func consumeFocusRequestIfNeeded() {
        guard studio.focusRequestToken != lastHandledFocusToken,
              let targetId = studio.focusRequestNodeId else { return }
        lastHandledFocusToken = studio.focusRequestToken
        handleDirectFocusRequest(nodeId: targetId, forceCenter: studio.focusRequestForceCenter)
    }

    private func consumeDebugSheetFlagIfNeeded() {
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

    private func openDetailSheet(initialDetent: PresentationDetent = TypeclassGraphStageHost.sheetMediumDetent) {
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

    private func handleNodeTap(_ nodeId: String) {
        let now = CACurrentMediaTime()
        let isDoubleTap = (tapTracker.lastNodeId == nodeId) && (now - tapTracker.lastTapTime <= 0.42)
        tapTracker.lastNodeId = nodeId
        tapTracker.lastTapTime = now

        selectNode(nodeId, focusOnCanvas: false, forceCenter: false)
        if isDoubleTap {
            openDetailSheet()
        }
    }

    private func selectNode(_ id: String, focusOnCanvas: Bool, forceCenter: Bool) {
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
        }

        if focusOnCanvas && !needsFilterReset {
            camera.focusNode(id, forceCenter: forceCenter)
        }
    }
}

/// Non-observable double-tap scratch box so direct canvas taps never dirty `TypeclassGraphStageHost.body`.
@MainActor
private final class TypeclassNodeTapTracker {
    var lastNodeId: String? = nil
    var lastTapTime: TimeInterval = 0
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

/// Isolated sheet content leaf so `TypeclassGraphStageHost.body` never observes `store.selectedTypeclassId`
/// while the monograph sheet is closed.
private struct TypeclassSpecimenSheetHost: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository

    let dataset: TypeclassGraphDataset
    let onSelectRelatedNode: (String) -> Void
    let onOpenChapter: (Int) -> Void
    let onOpenHackage: (String) -> Void
    let onOpenPattern: (String) -> Void
    let onOpenTypedHole: (String) -> Void

    private var selectedNode: TypeclassNode? {
        if let id = store.selectedTypeclassId, let node = repository.typeclassNode(id: id) {
            return node
        }
        return repository.typeclassNode(id: "Monad") ?? dataset.nodes.first
    }

    var body: some View {
        let node = selectedNode
        let orderedAncestors = node.map { repository.typeclassOrderedAncestors(for: $0.id) } ?? []
        let descendantsCount = node.map { repository.typeclassDescendants(for: $0.id).count } ?? 0

        TypeclassSpecimenSheetView(
            node: node,
            dataset: dataset,
            repository: repository,
            orderedAncestors: orderedAncestors,
            activeDescendantsCount: descendantsCount,
            onSelectRelatedNode: onSelectRelatedNode,
            onOpenChapter: onOpenChapter,
            onOpenHackage: onOpenHackage,
            onOpenPattern: onOpenPattern,
            onOpenTypedHole: onOpenTypedHole
        )
    }
}

/// Isolated floating specimen card leaf observing ONLY `store.selectedTypeclassId`.
/// Uses plain `Text` for all 24 curated 1-line summaries (zero synchronous markdown parsing on tap)
/// and crisp immediate lineage counts (zero 45-frame Liquid Glass `.contentTransition` animation churn).
private struct TypeclassFloatingSpecimenCardHost: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.legibilityWeight) private var legibilityWeight

    let compact: Bool
    let isSheetOpen: Bool
    let onOpenDetailSheet: () -> Void

    private var selectedNode: TypeclassNode? {
        if let id = store.selectedTypeclassId, let node = repository.typeclassNode(id: id) {
            return node
        }
        return repository.typeclassNode(id: "Monad") ?? repository.typeclassGraph.nodes.first
    }

    private func specimenLineageReadout(for node: TypeclassNode) -> String {
        let anc = repository.typeclassAncestors(for: node.id).count
        let desc = repository.typeclassDescendants(for: node.id).count
        if anc > 0 || desc > 0 {
            return "超类 \(anc) · 子类 \(desc)"
        }
        let comp = repository.typeclassCompanions(for: node.id).count
        if comp > 0 {
            return "关联 \(comp) · \(node.laws.count) 定律"
        }
        return "\(node.laws.count) 条定律"
    }

    /// Crisp summary tailored for the bottom floating specimen dock so text never
    /// clips mid-parenthesis (e.g., `通过 (...`); the full intuition prose remains inside the sheet.
    fileprivate static func conciseSpecimenSummary(for node: TypeclassNode) -> String {
        switch node.id {
        case "Eq": return "定义值之间的等价关系 · (==) 与 (/=)"
        case "Ord": return "在等价之上建立全序 · 排序与有序集合"
        case "Show": return "将值序列化为合法 Haskell 表达式"
        case "Semigroup": return "满足结合律的二元合并操作 (<>)"
        case "Monoid": return "带单位元 mempty 的可结合二元合并"
        case "Functor": return "不破坏结构，在上下文中映射纯函数"
        case "Applicative": return "将多元纯函数提升到独立上下文组合"
        case "Alternative": return "Applicative 维度上的 Monoid · (<|>)"
        case "Monad": return "支持“值依赖控制流”的顺序计算抽象"
        case "MonadFail": return "do 块可失败模式匹配的安全收尾协议"
        case "MonadPlus": return "兼具顺序依赖与选择/失败分支的抽象"
        case "MonadTrans": return "Monad 变换器的统一提升接口 · lift"
        case "MonadIO": return "将底层 IO 动作直接嵌入 Monad 栈"
        case "MonadReader": return "以约束声明只读环境依赖与局部覆写"
        case "MonadState": return "纯函数式可组合的状态读写接口"
        case "MonadWriter": return "沿计算流只追加累积 Monoid 日志"
        case "MonadError": return "把可预期业务错误显式编码进类型"
        case "Contravariant": return "预处理输入以适配消费者的逆变函子"
        case "Bifunctor": return "双类型参数的协变函子 · bimap"
        case "Foldable": return "可逐元素压扁为单一汇总值的容器"
        case "Traversable": return "保持形状并带效应遍历翻转上下文"
        case "Category": return "推广恒等态射 id 与复合 (.) 的抽象"
        case "Arrow": return "可分叉、可并行分轨的静态数据流管道"
        case "Profunctor": return "带逆变输入与协变输出的转换器抽象"
        default:
            let raw = node.intuition.trimmingCharacters(in: .whitespacesAndNewlines)
            for separator in ["：", "；", "。"] {
                if let range = raw.range(of: separator) {
                    let prefix = String(raw[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                    if prefix.count >= 6 {
                        return prefix
                    }
                }
            }
            return raw
        }
    }

    var body: some View {
        if let node = selectedNode {
            let shape = RoundedRectangle(cornerRadius: StudioRadius.lg, style: .continuous)
            let lineageText = specimenLineageReadout(for: node)
            let summaryText = Self.conciseSpecimenSummary(for: node)
            let hasInlineMarkdown = summaryText.contains("`") || summaryText.contains("**")

            let cardBody = HStack(alignment: .center, spacing: compact ? 10 : 12) {
                VStack(alignment: .leading, spacing: 5) {
                    if compact {
                        HStack(alignment: .center, spacing: 7) {
                            Capsule()
                                .fill(palette.accent)
                                .frame(width: 3, height: 14)
                                .accessibilityHidden(true)

                            Text(node.id)
                                .font(EditorialFonts.scaledCode(15.5, weight: .bold, scale: fontScale))
                                .foregroundStyle(palette.ink)
                                .lineLimit(1)
                                .minimumScaleFactor(0.82)
                                .layoutPriority(2)

                            specimenKindCapsule(node.kindShort, shrinkable: true)
                                .layoutPriority(1)
                        }
                    } else {
                        // Zero-truncation header: renders full `node.id + kindShort + lineageText` whenever all 3
                        // fit untruncated, cleanly falling back without ever clipping `超类...` at tighter widths.
                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .center, spacing: 7) {
                                Capsule()
                                    .fill(palette.accent)
                                    .frame(width: 3, height: 14)
                                    .accessibilityHidden(true)

                                Text(node.id)
                                    .font(EditorialFonts.scaledCode(16.5, weight: .bold, scale: fontScale))
                                    .foregroundStyle(palette.ink)
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)

                                specimenKindCapsule(node.kindShort, shrinkable: false)

                                Text(lineageText)
                                    .font(EditorialFonts.scaled(12, scale: fontScale).monospacedDigit())
                                    .foregroundStyle(palette.mutedInk)
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                            }

                            HStack(alignment: .center, spacing: 7) {
                                Capsule()
                                    .fill(palette.accent)
                                    .frame(width: 3, height: 14)
                                    .accessibilityHidden(true)

                                Text(node.id)
                                    .font(EditorialFonts.scaledCode(16.0, weight: .bold, scale: fontScale))
                                    .foregroundStyle(palette.ink)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.82)
                                    .layoutPriority(2)

                                specimenKindCapsule(node.kindShort, shrinkable: true)
                                    .layoutPriority(1)
                            }
                        }
                    }

                    if hasInlineMarkdown {
                        EditorialInlineText(
                            summaryText,
                            font: EditorialFonts.scaledFootnote(fontScale),
                            color: palette.secondaryInk,
                            codePointSize: 12,
                            lineSpacing: 1,
                            lineLimit: 1,
                            showCodeBackground: false
                        )
                        .minimumScaleFactor(0.88)
                        .allowsTightening(true)
                    } else {
                        Text(summaryText)
                            .font(EditorialFonts.scaledFootnote(fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .lineLimit(1)
                            .minimumScaleFactor(0.88)
                            .allowsTightening(true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                // Weighted Spring Primary Capsule Action (>= 44pt tap target) opening the Spatial Detail Sheet
                Button {
                    onOpenDetailSheet()
                } label: {
                    HStack(spacing: 4) {
                        Text("定律与定义")
                            .font(
                                EditorialFonts.scaled(
                                    13,
                                    weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                    scale: fontScale
                                )
                            )
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)

                        Image(systemName: "chevron.up")
                            .font(.system(size: max(10, round(10 * fontScale.scaleMultiplier)), weight: .bold))
                            .rotationEffect(.degrees(isSheetOpen ? 180 : 0))
                            .animation(
                                EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion),
                                value: isSheetOpen
                            )
                            .accessibilityHidden(true)
                    }
                    .foregroundStyle(palette.accentForeground)
                    .padding(.horizontal, compact ? 12 : 14)
                    .frame(minHeight: EditorialMetrics.minTapTarget)
                    .background(
                        Capsule()
                            .fill(palette.accent)
                    )
                    .contentShape(Capsule())
                }
                .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.965, pressedOpacity: 0.88))
                .hoverEffect(.highlight)
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityLabel("查看 \(node.id) 的定律与定义")
                .accessibilityHint("打开悬浮详情抽屉，查看超类关系、最小完整定义、代数定律与经典实例")
            }
            .padding(.horizontal, compact ? 12 : 14)
            .padding(.vertical, 10)

            Group {
                if reduceTransparency {
                    cardBody
                        .background(palette.elevatedSurface, in: shape)
                        .overlay(
                            shape
                                .strokeBorder(palette.structuralRule, lineWidth: palette.isHighContrast ? 1.25 : 0.75)
                        )
                } else if #available(iOS 26.0, *) {
                    cardBody
                        .glassEffect(.regular, in: shape)
                } else {
                    cardBody
                        .background(.regularMaterial, in: shape)
                        .overlay(
                            shape
                                .strokeBorder(palette.hairline, lineWidth: 0.5)
                        )
                }
            }
            .studioTopHighlight(cornerRadius: StudioRadius.lg, palette: palette)
            .accessibilityElement(children: .contain)
        }
    }

    @ViewBuilder
    private func specimenKindCapsule(_ text: String, shrinkable: Bool) -> some View {
        let label = Text(text)
            .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
            .foregroundStyle(palette.secondaryInk)
            .lineLimit(1)

        Group {
            if shrinkable {
                label.minimumScaleFactor(0.80)
            } else {
                label.fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 2.5)
        .background(
            Capsule()
                .fill(palette.linen)
        )
        .overlay(
            Capsule()
                .strokeBorder(palette.hairline, lineWidth: 0.5)
        )
    }
}

/// Isolated bottom-right floating camera control pill with ZERO observation of `store.selectedTypeclassId`
/// or `camera.scale`/`camera.offset`, so tapping sidebar rows or dragging the graph triggers ZERO pill redraws.
private struct TypeclassFloatingCameraPill: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    let layout: PrecomputedTypeclassLayout
    let camera: TypeclassCameraState
    @Binding var showConceptualEdges: Bool
    let compactLabels: Bool
    let iconOnlyConceptual: Bool

    @State private var zoomOutBounceCount: Int = 0
    @State private var zoomInBounceCount: Int = 0
    @State private var focusBounceCount: Int = 0
    @State private var fitBounceCount: Int = 0

    var body: some View {
        let controlLabelFont = EditorialFonts.scaled(12, weight: .medium, scale: fontScale)
        let activeLabelFont = EditorialFonts.scaled(12, weight: .semibold, scale: fontScale)

        let controlsRow = HStack(spacing: 1) {
            // Conceptual edges toggle (>= 44x44pt hit target) — calm architectural monochrome
            Button {
                StudioHaptics.selection()
                EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                    showConceptualEdges.toggle()
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "link")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(showConceptualEdges ? palette.tintedSelectionInk : palette.mutedInk)
                        .symbolEffect(.bounce, value: showConceptualEdges)
                        .symbolEffectsRemoved(reduceMotion)
                        .accessibilityHidden(true)

                    if !iconOnlyConceptual {
                        Text("概念边")
                            .font(showConceptualEdges ? activeLabelFont : controlLabelFont)
                            .foregroundStyle(showConceptualEdges ? palette.tintedSelectionInk : palette.mutedInk)
                            .lineLimit(1)
                            .minimumScaleFactor(0.86)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .padding(.horizontal, 10)
                .frame(height: 34)
                .background(
                    Capsule()
                        .fill(showConceptualEdges ? palette.tintedSelectionFill : Color.clear)
                )
                .overlay(
                    Capsule()
                        .strokeBorder(showConceptualEdges ? palette.tintedSelectionBorder : Color.clear, lineWidth: 0.5)
                )
                .animation(
                    EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                    value: showConceptualEdges
                )
                .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Capsule())
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.955, pressedOpacity: 0.80))
            .hoverEffect(.highlight)
            .accessibilityLabel(showConceptualEdges ? "隐藏概念关联连线" : "显示概念关联连线")
            .accessibilityAddTraits(showConceptualEdges ? .isSelected : [])

            hudDivider

            // Zoom out (>= 44x44pt hit target)
            Button {
                StudioHaptics.selection()
                zoomOutBounceCount &+= 1
                camera.zoomBy(-0.2)
            } label: {
                Image(systemName: "minus")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.ink)
                    .symbolEffect(.bounce, value: zoomOutBounceCount)
                    .symbolEffectsRemoved(reduceMotion)
                    .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.955, pressedOpacity: 0.80))
            .hoverEffect(.highlight)
            .accessibilityLabel("缩小图谱")

            // Isolated 120fps zoom percentage readout leaf
            TypeclassZoomPercentReadout(hud: camera.hud)

            // Zoom in (>= 44x44pt hit target)
            Button {
                StudioHaptics.selection()
                zoomInBounceCount &+= 1
                camera.zoomBy(0.2)
            } label: {
                Image(systemName: "plus")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.ink)
                    .symbolEffect(.bounce, value: zoomInBounceCount)
                    .symbolEffectsRemoved(reduceMotion)
                    .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.955, pressedOpacity: 0.80))
            .hoverEffect(.highlight)
            .accessibilityLabel("放大图谱")

            hudDivider

            // Focus selected node (>= 44x44pt hit target) — reads selectedTypeclassId ONLY on tap (0 body tracking!)
            Button {
                StudioHaptics.selection()
                focusBounceCount &+= 1
                let fallbackId = repository.typeclassNode(id: "Monad")?.id ?? layout.nodes.first?.id
                if let targetId = store.selectedTypeclassId ?? fallbackId,
                   layout.nodesById[targetId] != nil {
                    camera.focusNode(targetId, forceCenter: true)
                } else if let firstId = layout.nodes.first?.id {
                    camera.focusNode(firstId, forceCenter: true)
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "scope")
                        .font(.caption.weight(.semibold))
                        .symbolEffect(.bounce, value: focusBounceCount)
                        .symbolEffectsRemoved(reduceMotion)
                        .accessibilityHidden(!compactLabels)
                    if !compactLabels {
                        Text("聚焦")
                            .font(controlLabelFont)
                            .lineLimit(1)
                            .minimumScaleFactor(0.86)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .foregroundStyle(palette.accent)
                .padding(.horizontal, compactLabels ? 0 : 8)
                .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Capsule())
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.955, pressedOpacity: 0.80))
            .hoverEffect(.highlight)
            .accessibilityLabel("将视图聚焦到当前选中类型类")

            // Fit panorama (>= 44x44pt hit target)
            Button {
                StudioHaptics.selection()
                fitBounceCount &+= 1
                camera.fitToScreen(animated: true)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.up.left.and.down.right.magnifyingglass")
                        .font(.caption.weight(.semibold))
                        .symbolEffect(.bounce, value: fitBounceCount)
                        .symbolEffectsRemoved(reduceMotion)
                        .accessibilityHidden(!compactLabels)
                    if !compactLabels {
                        Text("全景")
                            .font(controlLabelFont)
                            .lineLimit(1)
                            .minimumScaleFactor(0.86)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .foregroundStyle(palette.ink)
                .padding(.horizontal, compactLabels ? 0 : 8)
                .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Capsule())
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.955, pressedOpacity: 0.80))
            .hoverEffect(.highlight)
            .accessibilityLabel("缩放图谱以完整显示全景")
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 2)
        .fixedSize(horizontal: true, vertical: false)

        Group {
            if reduceTransparency {
                controlsRow
                    .background(palette.elevatedSurface, in: Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(palette.structuralRule, lineWidth: palette.isHighContrast ? 1.25 : 0.75)
                    )
            } else if #available(iOS 26.0, *) {
                controlsRow
                    .glassEffect(.regular, in: Capsule())
            } else {
                controlsRow
                    .background(.regularMaterial, in: Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(palette.hairline, lineWidth: 0.5)
                    )
            }
        }
        .overlay {
            if palette.isAdaptive || palette.isDark {
                Capsule()
                    .strokeBorder(
                        LinearGradient(
                            stops: [
                                .init(color: palette.cardTopHighlight, location: 0.0),
                                .init(color: palette.cardTopHighlight.opacity(0.32), location: 0.18),
                                .init(color: .clear, location: 0.42)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.5
                    )
                    .allowsHitTesting(false)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private var hudDivider: some View {
        Rectangle()
            .fill(palette.hairline)
            .frame(width: 1, height: 18)
            .padding(.horizontal, 2)
            .accessibilityHidden(true)
    }
}

// MARK: - Compact iPhone Craft × Duolingo Tactile Graph Dock Components

/// Compact Craft × Duolingo Camera Bar strictly sized to fit inside `<= 351pt` (375pt iPhone SE
/// & 402pt iPhone 18 Pro) with ZERO `.fixedSize` overflow and `>= 40–44pt` touch targets.
private struct TypeclassCompactMobileCameraBar: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let layout: PrecomputedTypeclassLayout
    let camera: TypeclassCameraState
    @Binding var showConceptualEdges: Bool
    let slimLandscape: Bool

    @State private var zoomOutBounceCount: Int = 0
    @State private var zoomInBounceCount: Int = 0
    @State private var focusBounceCount: Int = 0
    @State private var fitBounceCount: Int = 0

    var body: some View {
        let effectiveDark = palette.isDark || (palette.isAdaptive && colorScheme == .dark)
        let graphKind = DuolingoTactileIconKind.graph
        let graphAccent = graphKind.foregroundAccent(isDark: effectiveDark)
        let graphTint = graphKind.tintFill(isDark: effectiveDark)
        let bevelTint = effectiveDark
            ? Color(red: 0.145, green: 0.165, blue: 0.285)
            : Color(red: 0.855, green: 0.835, blue: 0.935)
        let actionFont = EditorialFonts.scaled(12, weight: .semibold, scale: fontScale)
        let tapHeight: CGFloat = slimLandscape ? 38 : 42

        HStack(spacing: 4) {
            // Cluster 1: Zoom controls ([−] [zoom%] [+])
            HStack(spacing: 0) {
                Button {
                    StudioHaptics.selection()
                    zoomOutBounceCount &+= 1
                    camera.zoomBy(-0.2)
                } label: {
                    Image(systemName: "minus")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(palette.ink)
                        .symbolEffect(.bounce, value: zoomOutBounceCount)
                        .symbolEffectsRemoved(reduceMotion)
                        .frame(width: 40, height: tapHeight)
                        .contentShape(Rectangle())
                }
                .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.94, pressedOpacity: 0.80))
                .accessibilityLabel("缩小图谱")

                TypeclassZoomPercentReadout(hud: camera.hud, frameWidth: 38)

                Button {
                    StudioHaptics.selection()
                    zoomInBounceCount &+= 1
                    camera.zoomBy(0.2)
                } label: {
                    Image(systemName: "plus")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(palette.ink)
                        .symbolEffect(.bounce, value: zoomInBounceCount)
                        .symbolEffectsRemoved(reduceMotion)
                        .frame(width: 40, height: tapHeight)
                        .contentShape(Rectangle())
                }
                .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.94, pressedOpacity: 0.80))
                .accessibilityLabel("放大图谱")
            }

            Rectangle()
                .fill(palette.hairline)
                .frame(width: 1, height: 20)
                .accessibilityHidden(true)

            if !slimLandscape {
                Spacer(minLength: 0)
            }

            // Cluster 2: Navigation ([聚焦] + [全景] + optional conceptual edges icon)
            HStack(spacing: 4) {
                Button {
                    StudioHaptics.selection()
                    focusBounceCount &+= 1
                    let fallbackId = repository.typeclassNode(id: "Monad")?.id ?? layout.nodes.first?.id
                    if let targetId = store.selectedTypeclassId ?? fallbackId,
                       layout.nodesById[targetId] != nil {
                        camera.focusNode(targetId, forceCenter: true)
                    } else if let firstId = layout.nodes.first?.id {
                        camera.focusNode(firstId, forceCenter: true)
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "scope")
                            .font(.system(size: 12, weight: .semibold))
                            .symbolEffect(.bounce, value: focusBounceCount)
                            .symbolEffectsRemoved(reduceMotion)
                            .accessibilityHidden(true)
                        Text("聚焦")
                            .font(actionFont)
                            .lineLimit(1)
                            .minimumScaleFactor(0.78)
                    }
                    .foregroundStyle(graphAccent)
                    .padding(.horizontal, 9)
                    .frame(minWidth: 44, minHeight: tapHeight)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(graphTint)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.95, pressedOpacity: 0.82))
                .accessibilityLabel("聚焦到当前选中类型类")

                Button {
                    StudioHaptics.selection()
                    fitBounceCount &+= 1
                    camera.fitToScreen(animated: true)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.up.left.and.down.right.magnifyingglass")
                            .font(.system(size: 12, weight: .semibold))
                            .symbolEffect(.bounce, value: fitBounceCount)
                            .symbolEffectsRemoved(reduceMotion)
                            .accessibilityHidden(true)
                        Text("全景")
                            .font(actionFont)
                            .lineLimit(1)
                            .minimumScaleFactor(0.78)
                    }
                    .foregroundStyle(palette.ink)
                    .padding(.horizontal, 9)
                    .frame(minWidth: 44, minHeight: tapHeight)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(effectiveDark ? palette.elevatedSurface : palette.linen)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.95, pressedOpacity: 0.82))
                .accessibilityLabel("回到整张图全景视图")

                if !slimLandscape {
                    Button {
                        StudioHaptics.selection()
                        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                            showConceptualEdges.toggle()
                        }
                    } label: {
                        Image(systemName: "link")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(showConceptualEdges ? graphAccent : palette.mutedInk)
                            .symbolEffect(.bounce, value: showConceptualEdges)
                            .symbolEffectsRemoved(reduceMotion)
                            .frame(width: 40, height: tapHeight)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(showConceptualEdges ? graphTint : Color.clear)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(
                                        showConceptualEdges ? graphKind.faceColor.opacity(effectiveDark ? 0.45 : 0.30) : Color.clear,
                                        lineWidth: 0.75
                                    )
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.94, pressedOpacity: 0.80))
                    .accessibilityLabel(showConceptualEdges ? "隐藏概念关联连线" : "显示概念关联连线")
                    .accessibilityAddTraits(showConceptualEdges ? .isSelected : [])
                }
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, slimLandscape ? 3 : 4)
        .frame(maxWidth: slimLandscape ? nil : .infinity)
        .craftTactileCard(
            palette: palette,
            cornerRadius: StudioRadius.md,
            bevelColor: bevelTint
        )
    }
}

/// Full-width Craft × Duolingo Specimen Card for compact iPhone portrait & slim landscape docks,
/// styled with `#7A5AF8` graph accent, untruncated 2–3 line summary, and `>= 44pt` tactile `"详情"` CTA.
private struct TypeclassCompactMobileSpecimenCard: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    let isSheetOpen: Bool
    let slimLandscape: Bool
    let onOpenDetailSheet: () -> Void

    private var selectedNode: TypeclassNode? {
        if let id = store.selectedTypeclassId, let node = repository.typeclassNode(id: id) {
            return node
        }
        return repository.typeclassNode(id: "Monad") ?? repository.typeclassGraph.nodes.first
    }

    var body: some View {
        if let node = selectedNode {
            let effectiveDark = palette.isDark || (palette.isAdaptive && colorScheme == .dark)
            let graphKind = DuolingoTactileIconKind.graph
            let graphAccent = graphKind.foregroundAccent(isDark: effectiveDark)
            let graphTint = graphKind.tintFill(isDark: effectiveDark)
            let bevelTint = effectiveDark
                ? Color(red: 0.145, green: 0.165, blue: 0.285)
                : Color(red: 0.855, green: 0.835, blue: 0.935)
            let summaryText = TypeclassFloatingSpecimenCardHost.conciseSpecimenSummary(for: node)

            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: slimLandscape ? 2 : 5) {
                    HStack(alignment: .center, spacing: 6) {
                        Capsule()
                            .fill(graphKind.faceColor)
                            .frame(width: 3.5, height: 15)
                            .accessibilityHidden(true)

                        Text(node.id)
                            .font(EditorialFonts.scaledCode(slimLandscape ? 14.5 : 16, weight: .bold, scale: fontScale))
                            .foregroundStyle(palette.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.78)
                            .layoutPriority(2)

                        Text(node.kindShort)
                            .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale))
                            .foregroundStyle(graphAccent)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(Capsule().fill(graphTint))
                            .overlay(
                                Capsule()
                                    .strokeBorder(
                                        graphKind.faceColor.opacity(effectiveDark ? 0.35 : 0.22),
                                        lineWidth: 0.6
                                    )
                            )
                            .layoutPriority(1)
                    }

                    if !slimLandscape {
                        Text(summaryText)
                            .font(EditorialFonts.scaledFootnote(fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .multilineTextAlignment(.leading)
                            .lineSpacing(2)
                            .lineLimit(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Button {
                    onOpenDetailSheet()
                } label: {
                    HStack(spacing: 4) {
                        Text("详情")
                            .font(
                                EditorialFonts.scaled(
                                    13,
                                    weight: EditorialFonts.weight(for: legibilityWeight, regular: .bold, bold: .bold),
                                    scale: fontScale
                                )
                            )
                            .lineLimit(1)

                        Image(systemName: "chevron.up")
                            .font(.system(size: 10, weight: .bold))
                            .rotationEffect(.degrees(isSheetOpen ? 180 : 0))
                            .animation(
                                EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion),
                                value: isSheetOpen
                            )
                            .accessibilityHidden(true)
                    }
                }
                .buttonStyle(
                    DuolingoTactileButtonStyle(
                        kind: .graph,
                        cornerRadius: 12,
                        lipHeight: 3,
                        compact: true
                    )
                )
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityLabel("查看 \(node.id) 的定律与定义详情")
                .accessibilityHint("打开详情抽屉，查看超类关系、最小完整定义、代数定律与经典实例")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, slimLandscape ? 5 : 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .craftTactileCard(
                palette: palette,
                cornerRadius: StudioRadius.md,
                bevelColor: bevelTint
            )
            .accessibilityElement(children: .contain)
        }
    }
}

/// Non-observable fallback cache box for `TypeclassHolesWorkspaceHost` so switching holes NEVER
/// triggers a second full-tree body evaluation via `@State` mutation.
@MainActor
private final class LastPreparedTypedHoleBox {
    var value: PreparedTypedHole? = nil
}

/// Isolated host for the Typed Holes Workbench.
/// Consumes strictly non-blocking `cachedPreparedTypedHole` lookups so prewarmed holes render in
/// a single pass (<0.1ms) while cold misses prioritize off-main-thread building without blocking `@MainActor`.
private struct TypeclassHolesWorkspaceHost: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    let stageWidth: CGFloat
    let isHolesActive: Bool

    @State private var studio = TypeclassStudioCoordinator.shared
    @State private var fallbackBox = LastPreparedTypedHoleBox()

    private var dataset: TypeclassGraphDataset {
        repository.typeclassGraph
    }

    private var activeHole: TypedHoleChallenge? {
        if let id = store.selectedTypedHoleId, let matched = repository.typedHole(id: id) {
            return matched
        }
        return dataset.typedHoles.first
    }

    private var activePreparedHole: PreparedTypedHole? {
        guard let hole = activeHole else { return nil }
        if let cached = repository.cachedPreparedTypedHole(
            id: hole.id,
            isHighContrast: palette.isHighContrast,
            fontScale: fontScale
        ) {
            return cached
        }
        if let fallback = fallbackBox.value, fallback.id == hole.id {
            return fallback
        }
        return nil
    }

    var body: some View {
        if isHolesActive {
            let hole = activeHole
            let prepared = activePreparedHole
            let selectedCandidateId = hole.flatMap { store.selectedTypedHoleCandidateById[$0.id] }
            let coldMissTaskKey: String? = (prepared == nil)
                ? hole.map { "\($0.id)::\(palette.isHighContrast)::\(fontScale.rawValue)" }
                : nil

            TypedHolesWorkbenchView(
                hole: hole,
                allHoles: dataset.typedHoles,
                preparedHole: prepared,
                isHolesActive: isHolesActive,
                selectedCandidateId: selectedCandidateId,
                relatedTypeclassNode: hole?.relatedTypeclass.flatMap { repository.typeclassNode(id: $0) },
                stageWidth: stageWidth,
                isTwoColumnLayout: horizontalSizeClass == .regular && verticalSizeClass != .compact && stageWidth >= 940,
                onSelectCandidate: { candidate, currentHole in
                    testCandidate(candidate, for: currentHole)
                },
                onResetHole: { currentHole in
                    resetHole(currentHole)
                },
                onAdvanceToNextHole: {
                    advanceToNextTypedHole()
                }
            )
            .onAppear {
                if let prepared {
                    fallbackBox.value = prepared
                }
            }
            .onChange(of: hole?.id) { _, _ in
                if let prepared = activePreparedHole {
                    fallbackBox.value = prepared
                }
            }
            .onChange(of: repository.preparedTypedHolesRevision) { _, _ in
                if let prepared = activePreparedHole {
                    fallbackBox.value = prepared
                }
            }
            .task(id: coldMissTaskKey) {
                guard coldMissTaskKey != nil, let targetId = hole?.id else { return }
                await repository.prewarmTypedHoles(
                    isHighContrast: palette.isHighContrast,
                    fontScale: fontScale,
                    priorityHoleId: targetId
                )
            }
        } else {
            // Strictly 0 TypedHolesWorkbenchView body evaluations, layout passes, or revision churn while on Graph!
            Color.clear
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private func testCandidate(_ candidate: TypedHoleCandidate, for hole: TypedHoleChallenge) {
        withAnimation(EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion)) {
            store.recordTypedHoleSelection(
                holeId: hole.id,
                candidateId: candidate.id,
                isSolved: candidate.isValid
            )
        }
        if candidate.isValid {
            StudioHaptics.success()
        } else {
            StudioHaptics.softError()
            studio.wrongShakeTriggerByKey["\(hole.id)::\(candidate.id)", default: 0] &+= 1
        }
    }

    private func resetHole(_ hole: TypedHoleChallenge) {
        withAnimation(EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion)) {
            store.resetTypedHole(holeId: hole.id)
        }
    }

    private func advanceToNextTypedHole() {
        let holes = dataset.typedHoles
        guard !holes.isEmpty else { return }
        StudioHaptics.impact()

        let currentIndex = activeHole.flatMap { current in
            holes.firstIndex(where: { $0.id == current.id })
        } ?? 0
        let target = holes[(currentIndex + 1) % holes.count]

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            store.selectedTypedHoleId = target.id
        }
    }
}

// MARK: - Backwards-Compatible Entrypoint Shim

public struct TypeclassGraphView: View {
    public init() {}

    public var body: some View {
        TypeclassDetailView()
    }
}

// MARK: - Zero-Lag Pre-Warmed Typed Holes Workbench (`TypedHolesWorkbenchView`)

/// Pure-GPU 0.14s `.easeOut` content cross-fade inside persistent scroll chrome on hole switch:
/// never tears down the `ScrollView` and never triggers a parent `body` re-evaluation.
private struct TypedHoleSwitchFadeModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let holeId: String

    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            content.keyframeAnimator(initialValue: 1.0, trigger: holeId) { view, value in
                view.opacity(value)
            } keyframes: { _ in
                KeyframeTrack {
                    LinearKeyframe(0.84, duration: 0.01)
                    CubicKeyframe(1.0, duration: 0.14)
                }
            }
        }
    }
}

/// Non-observable holder for the enclosing `UIScrollView` backing `TypedHolesWorkbenchView`,
/// enabling reliable post-layout auto-follow scroll checks & `#if DEBUG` benchmark telemetry
/// with strictly zero SwiftUI body invalidations.
@MainActor
private final class TypedHoleScrollViewBox {
    weak var scrollView: UIScrollView?
    var pendingAutoFollowTask: Task<Void, Never>?

    func cancelPendingScroll() {
        pendingAutoFollowTask?.cancel()
        pendingAutoFollowTask = nil
    }
}

/// Zero-overhead `UIViewRepresentable` probe that walks `superview` once on `didMoveToWindow`
/// to resolve the enclosing `UIScrollView` backing SwiftUI's `ScrollView`.
private struct TypedHoleScrollViewFinder: UIViewRepresentable {
    let onResolve: @MainActor (UIScrollView) -> Void

    final class ProbeView: UIView {
        var onResolve: (@MainActor (UIScrollView) -> Void)?
        private weak var lastResolved: UIScrollView?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            resolveIfPossible()
        }

        override func didMoveToSuperview() {
            super.didMoveToSuperview()
            resolveIfPossible()
        }

        func resolveIfPossible() {
            var cursor: UIView? = superview
            while let current = cursor {
                if let sv = current as? UIScrollView {
                    if lastResolved !== sv {
                        lastResolved = sv
                        onResolve?(sv)
                    }
                    return
                }
                cursor = current.superview
            }
        }
    }

    func makeUIView(context: Context) -> ProbeView {
        let view = ProbeView(frame: .zero)
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        view.onResolve = onResolve
        return view
    }

    func updateUIView(_ uiView: ProbeView, context: Context) {
        uiView.onResolve = onResolve
        uiView.resolveIfPossible()
    }
}

/// Isolated keep-alive workbench consuming off-main-thread `PreparedTypedHole` instances.
/// Zero synchronous `HaskellSyntaxHighlighter` or `EditorialInlineMarkdown` calls on tab switch;
/// persistent `ScrollView` chrome with smooth step-by-step unification auto-follow and pure-GPU 0.14s content fade.
private struct TypedHolesWorkbenchView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.colorScheme) private var colorScheme

    @State private var studio = TypeclassStudioCoordinator.shared
    @State private var scrollViewBox = TypedHoleScrollViewBox()
    @State private var showVerificationLottie: Bool = false
    @State private var verificationLottieToken: Int = 0
    @State private var verificationLottieDismissTask: Task<Void, Never>? = nil

    let hole: TypedHoleChallenge?
    let allHoles: [TypedHoleChallenge]
    let preparedHole: PreparedTypedHole?
    let isHolesActive: Bool
    let selectedCandidateId: String?
    let relatedTypeclassNode: TypeclassNode?
    let stageWidth: CGFloat
    let isTwoColumnLayout: Bool
    let onSelectCandidate: (TypedHoleCandidate, TypedHoleChallenge) -> Void
    let onResetHole: (TypedHoleChallenge) -> Void
    let onAdvanceToNextHole: () -> Void

    private var isCompactViewport: Bool {
        horizontalSizeClass == .compact || stageWidth == 0 || stageWidth < 600
    }

    private func triggerVerificationLottieFlourish() {
        verificationLottieDismissTask?.cancel()
        verificationLottieDismissTask = nil
        guard !reduceMotion else {
            showVerificationLottie = false
            return
        }
        verificationLottieToken &+= 1
        showVerificationLottie = true
        verificationLottieDismissTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 550_000_000)
            guard !Task.isCancelled else { return }
            showVerificationLottie = false
            verificationLottieDismissTask = nil
        }
    }

    private func cancelVerificationLottieFlourish() {
        verificationLottieDismissTask?.cancel()
        verificationLottieDismissTask = nil
        if showVerificationLottie {
            showVerificationLottie = false
        }
    }

    private func resolvedRevealedStepCount(for hole: TypedHoleChallenge) -> Int {
        let total = max(hole.unificationSteps.count, 1)
        let stored = studio.revealedStepsCountByHole[hole.id] ?? 1
        return min(max(stored, 1), total)
    }

    private func scheduleAutoFollowScroll(
        proxy: ScrollViewProxy,
        targetId: String,
        anchor: UnitPoint = .bottom,
        ensureScrollDownBottomMargin: Bool = false
    ) {
        scrollViewBox.cancelPendingScroll()
        scrollViewBox.pendingAutoFollowTask = Task { @MainActor in
            // Allow SwiftUI 2-3 frames (~36ms) to measure newly revealed derivation step height before scrolling.
            try? await Task.sleep(nanoseconds: 36_000_000)
            guard !Task.isCancelled else { return }

            if reduceMotion {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    proxy.scrollTo(targetId, anchor: anchor)
                }
            } else {
                withAnimation(.easeOut(duration: 0.28)) {
                    proxy.scrollTo(targetId, anchor: anchor)
                }
            }

            if ensureScrollDownBottomMargin, let sv = scrollViewBox.scrollView {
                // Verify post-scroll that in single-column (or bottom-of-page) derivations, the bottom
                // breathing room is smoothly revealed without leaving the active card clipped below the fold.
                try? await Task.sleep(nanoseconds: 60_000_000)
                guard !Task.isCancelled else { return }
                let maxOffsetY = max(
                    -sv.adjustedContentInset.top,
                    sv.contentSize.height + sv.adjustedContentInset.bottom - sv.bounds.height
                )
                if maxOffsetY > sv.contentOffset.y + 8 && !isTwoColumnLayout {
                    let targetY = min(maxOffsetY, max(sv.contentOffset.y, maxOffsetY - 4))
                    if targetY > sv.contentOffset.y + 4 {
                        sv.setContentOffset(CGPoint(x: sv.contentOffset.x, y: targetY), animated: !reduceMotion)
                    }
                }
            }
        }
    }

    var body: some View {
        if let hole {
            if let prepared = preparedHole {
                let selectedPreparedCandidate = selectedCandidateId.flatMap { prepared.candidatesById[$0] }
                let currentRevealedCount = resolvedRevealedStepCount(for: hole)

                ScrollViewReader { scrollProxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 20) {
                            Color.clear
                                .frame(height: 0)
                                .id("typed-hole-top")

                            // Open editorial challenge header directly on canvas
                            typedHoleHeader(prepared: prepared)

                            HairlineDivider()

                            if isTwoColumnLayout {
                                // True iPad Landscape 2-Column Layout (>= 940pt) with crisp architectural center hairline rule:
                                // Left: Expression Plate + GeckoGraph 类型结构图谱 + Candidate Choices (+ Verification Feedback)
                                // Right: GHC 9.10 Diagnostic + Step-by-step Unification Derivation
                                HStack(alignment: .top, spacing: 56) {
                                    VStack(alignment: .leading, spacing: 22) {
                                        typedHoleExpressionPlate(
                                            prepared: prepared,
                                            selectedCandidate: selectedPreparedCandidate,
                                            onResetWithScroll: { targetHole in
                                                onResetHole(targetHole)
                                                scheduleAutoFollowScroll(proxy: scrollProxy, targetId: "typed-hole-top", anchor: .top)
                                            }
                                        )

                                        GeckoTypeSignatureDiagram(
                                            title: "类型结构图谱",
                                            methodName: nil,
                                            signature: hole.inferredHoleType,
                                            holeState: geckoHoleState(
                                                for: hole,
                                                selectedCandidate: selectedPreparedCandidate
                                            ),
                                            candidateComparison: geckoCandidateComparison(
                                                for: selectedPreparedCandidate
                                            ),
                                            contextBlueprint: geckoContextBlueprint(for: relatedTypeclassNode),
                                            surfaceStyle: .workbench
                                        )

                                        HairlineDivider()
                                            .padding(.top, 2)

                                        candidateListSection(
                                            prepared: prepared,
                                            selectedCandidate: selectedPreparedCandidate
                                        )

                                        EditorialFluidReveal(isExpanded: selectedPreparedCandidate != nil) {
                                            if let candidate = selectedPreparedCandidate {
                                                candidateVerificationPanel(
                                                    preparedCandidate: candidate,
                                                    hole: hole
                                                )
                                            }
                                        }

                                        Color.clear
                                            .frame(height: 1)
                                            .id("candidate-verification-anchor")
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)

                                    VStack(alignment: .leading, spacing: 24) {
                                        ghcHintDisclosurePanel(prepared: prepared)

                                        HairlineDivider()

                                        unificationDerivationSection(
                                            prepared: prepared,
                                            revealedCount: currentRevealedCount
                                        )
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .background(alignment: .center) {
                                    Rectangle()
                                        .fill(palette.hairline)
                                        .frame(width: palette.isHighContrast ? 1.0 : 0.5)
                                        .accessibilityHidden(true)
                                }
                            } else {
                                // Clean single-column vertical flow (< 940pt) with crisp hairline architectural rhythm
                                VStack(alignment: .leading, spacing: 22) {
                                    typedHoleExpressionPlate(
                                        prepared: prepared,
                                        selectedCandidate: selectedPreparedCandidate,
                                        onResetWithScroll: { targetHole in
                                            onResetHole(targetHole)
                                            scheduleAutoFollowScroll(proxy: scrollProxy, targetId: "typed-hole-top", anchor: .top)
                                        }
                                    )

                                    GeckoTypeSignatureDiagram(
                                        title: "类型结构图谱",
                                        methodName: nil,
                                        signature: hole.inferredHoleType,
                                        holeState: geckoHoleState(
                                            for: hole,
                                            selectedCandidate: selectedPreparedCandidate
                                        ),
                                        candidateComparison: geckoCandidateComparison(
                                            for: selectedPreparedCandidate
                                        ),
                                        contextBlueprint: geckoContextBlueprint(for: relatedTypeclassNode),
                                        surfaceStyle: .workbench
                                    )

                                    HairlineDivider()
                                        .padding(.top, 2)

                                    candidateListSection(
                                        prepared: prepared,
                                        selectedCandidate: selectedPreparedCandidate
                                    )

                                    EditorialFluidReveal(isExpanded: selectedPreparedCandidate != nil) {
                                        if let candidate = selectedPreparedCandidate {
                                            candidateVerificationPanel(
                                                preparedCandidate: candidate,
                                                hole: hole
                                            )
                                        }
                                    }

                                    Color.clear
                                        .frame(height: 1)
                                        .id("candidate-verification-anchor")

                                    HairlineDivider()
                                        .padding(.top, 2)

                                    ghcHintDisclosurePanel(prepared: prepared)

                                    HairlineDivider()

                                    unificationDerivationSection(
                                        prepared: prepared,
                                        revealedCount: currentRevealedCount
                                    )
                                }
                            }
                        }
                        .frame(maxWidth: isTwoColumnLayout ? 1220 : (isCompactViewport ? .infinity : 840), alignment: .leading)
                        .padding(.horizontal, isTwoColumnLayout ? 36 : (isCompactViewport ? 16 : 22))
                        .padding(.top, verticalSizeClass == .compact ? 12 : (isCompactViewport ? 14 : 20))
                        .padding(.bottom, isCompactViewport ? 48 : 44)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .background(
                            TypedHoleScrollViewFinder { resolvedScrollView in
                                resolvedScrollView.accessibilityIdentifier = "typeclass.holes.scrollview"
                                scrollViewBox.scrollView = resolvedScrollView
                                #if DEBUG
                                studio.debugTypedHolesScrollView = resolvedScrollView
                                #endif
                            }
                        )
                        .modifier(TypedHoleSwitchFadeModifier(holeId: hole.id))
                    }
                    .accessibilityIdentifier("typeclass.holes.scrollview")
                    .onChange(of: hole.id) { _, _ in
                        cancelVerificationLottieFlourish()
                        scrollViewBox.cancelPendingScroll()
                        var tx = Transaction()
                        tx.disablesAnimations = true
                        withTransaction(tx) {
                            scrollProxy.scrollTo("typed-hole-top", anchor: .top)
                        }
                        if let sv = scrollViewBox.scrollView {
                            sv.setContentOffset(CGPoint(x: sv.contentOffset.x, y: -sv.adjustedContentInset.top), animated: false)
                        }
                    }
                    .onChange(of: currentRevealedCount) { oldCount, newCount in
                        guard isHolesActive else { return }
                        if newCount > oldCount {
                            scheduleAutoFollowScroll(
                                proxy: scrollProxy,
                                targetId: "unification-follow-anchor",
                                anchor: .bottom,
                                ensureScrollDownBottomMargin: true
                            )
                        } else if newCount == 1 && oldCount > 1 {
                            scheduleAutoFollowScroll(
                                proxy: scrollProxy,
                                targetId: "unification-section-top",
                                anchor: .top
                            )
                        }
                    }
                    .onChange(of: selectedCandidateId) { oldId, newId in
                        guard isHolesActive, newId != nil, newId != oldId else { return }
                        scheduleAutoFollowScroll(
                            proxy: scrollProxy,
                            targetId: "candidate-verification-anchor",
                            anchor: .bottom
                        )
                    }
                    .onDisappear {
                        cancelVerificationLottieFlourish()
                        scrollViewBox.cancelPendingScroll()
                    }
                }
            } else if isHolesActive {
                // Cold-entry calm Lottie loader while `prewarmTypedHoles` builds off-main-thread (0ms main-thread stall)
                EditorialLottieLoadingView(title: "正在准备类型空洞推导…")
            } else {
                // Never spin an offscreen Lottie animation while pre-mounted behind the graph sub-tab
                Color.clear
            }
        } else {
            ContentUnavailableView(
                "暂无 Typed Holes 挑战",
                systemImage: "questionmark.square.dashed",
                description: Text("请从左侧目录选择一道类型推导题。")
            )
        }
    }

    private func geckoHoleState(
        for hole: TypedHoleChallenge,
        selectedCandidate: PreparedTypedHoleCandidate?
    ) -> GeckoHoleSocketState {
        guard let candidate = selectedCandidate?.candidate else {
            return .open(placeholder: hole.holeDisplay)
        }
        if candidate.isValid {
            return .unified(code: candidate.code)
        }
        return .mismatch(placeholder: hole.holeDisplay, attemptedCode: candidate.code)
    }

    private func geckoCandidateComparison(
        for selectedCandidate: PreparedTypedHoleCandidate?
    ) -> GeckoCandidateComparison? {
        guard let candidate = selectedCandidate?.candidate else { return nil }
        return GeckoCandidateComparison(
            code: candidate.code,
            typeSignature: candidate.typeSignature,
            isValid: candidate.isValid
        )
    }

    private func geckoContextBlueprint(
        for node: TypeclassNode?
    ) -> GeckoContextBlueprint? {
        guard let node,
              let primary = GeckoTypeSignatureParser.extractPrimaryMethod(for: node) else {
            return nil
        }
        return GeckoContextBlueprint(
            typeclassName: node.id,
            methodName: primary.methodName,
            typeSignature: primary.typeSignature
        )
    }

    private func typedHoleHeader(prepared: PreparedTypedHole) -> some View {
        let hole = prepared.hole
        return VStack(alignment: .leading, spacing: 10) {
            TypeclassChipFlowLayout(horizontalSpacing: 8, verticalSpacing: 6) {
                HStack(spacing: 5) {
                    Image(systemName: "questionmark.square.dashed")
                        .font(EditorialFonts.scaled(11.5, weight: .semibold, scale: fontScale))
                        .accessibilityHidden(true)
                    Text(hole.conceptTag)
                        .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
                        .lineLimit(1)
                }
                .foregroundStyle(palette.tintedSelectionInk)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Capsule().fill(palette.tintedSelectionFill))
                .overlay(Capsule().strokeBorder(palette.tintedSelectionBorder, lineWidth: 0.5))

                if isCompactViewport {
                    Text("_ :: \(hole.inferredHoleType)")
                        .font(EditorialFonts.scaledCode(12, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .multilineTextAlignment(.leading)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .fill(palette.folio)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .strokeBorder(
                                    palette.isHighContrast ? palette.structuralRule : palette.hairline,
                                    lineWidth: palette.isHighContrast ? 1.0 : 0.5
                                )
                        )
                } else {
                    EditorialBadge("_ :: \(hole.inferredHoleType)", tone: .neutral)
                }
            }

            Text(prepared.renderedTitle)
                .font(EditorialFonts.scaledTitle(fontScale))
                .foregroundStyle(palette.ink)
                .lineSpacing(3 * fontScale.scaleMultiplier)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func typedHoleExpressionPlate(
        prepared: PreparedTypedHole,
        selectedCandidate: PreparedTypedHoleCandidate?,
        onResetWithScroll: @escaping (TypedHoleChallenge) -> Void
    ) -> some View {
        let hole = prepared.hole
        let candidate = selectedCandidate?.candidate
        let holeText = candidate?.code ?? hole.holeDisplay
        let holeAccent: Color = {
            guard let candidate else { return palette.tintedSelectionInk }
            return candidate.isValid ? palette.jade : palette.vermilion
        }()
        let holeFillTint: Color = {
            guard let candidate else { return palette.tintedSelectionFill }
            return candidate.isValid ? palette.jadeTint : palette.vermilionTint
        }()
        let holeBorderColor: Color = {
            guard let candidate else { return palette.tintedSelectionBorder }
            return (candidate.isValid ? palette.jade : palette.vermilion).opacity(0.75)
        }()
        let filledExpression = "\(hole.exprBefore)\(holeText)\(hole.exprAfter)"

        let expressionContent = ViewThatFits(in: .horizontal) {
            typedHoleSingleLineExpression(
                prepared: prepared,
                holeText: holeText,
                holeAccent: holeAccent,
                holeFillTint: holeFillTint,
                holeBorderColor: holeBorderColor,
                pointSize: isCompactViewport ? 17.0 : 19.5
            )

            typedHoleSingleLineExpression(
                prepared: prepared,
                holeText: holeText,
                holeAccent: holeAccent,
                holeFillTint: holeFillTint,
                holeBorderColor: holeBorderColor,
                pointSize: isCompactViewport ? 14.5 : 16.0
            )

            typedHoleWrappingExpression(
                prepared: prepared,
                holeText: holeText,
                holeAccent: holeAccent,
                holeFillTint: holeFillTint,
                holeBorderColor: holeBorderColor,
                pointSize: isCompactViewport ? 14.0 : 15.0
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .textSelection(.enabled)

        return Group {
            if isCompactViewport && candidate != nil {
                VStack(alignment: .leading, spacing: 10) {
                    expressionContent

                    HStack {
                        Spacer(minLength: 0)
                        StudioResetButton(
                            title: "重置",
                            reduceMotion: reduceMotion,
                            accessibilityLabel: "重置表达式为空洞占位符"
                        ) {
                            cancelVerificationLottieFlourish()
                            onResetWithScroll(hole)
                        }
                        .fixedSize(horizontal: true, vertical: false)
                    }
                }
            } else {
                HStack(alignment: .center, spacing: 12) {
                    expressionContent

                    if candidate != nil {
                        StudioResetButton(
                            title: "重置",
                            reduceMotion: reduceMotion,
                            accessibilityLabel: "重置表达式为空洞占位符"
                        ) {
                            cancelVerificationLottieFlourish()
                            onResetWithScroll(hole)
                        }
                        .fixedSize(horizontal: true, vertical: false)
                    }
                }
            }
        }
        .padding(.horizontal, isCompactViewport ? 14 : 18)
        .padding(.vertical, candidate != nil ? 12 : (isCompactViewport ? 16 : 20))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .fill(palette.codeWell)
        )
        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(
                    candidate != nil ? holeAccent.opacity(0.45) : palette.hairline,
                    lineWidth: candidate != nil ? 1.25 : 0.5
                )
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        .draggable(filledExpression)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Typed Hole 表达式：\(filledExpression)，空洞推断类型 \(hole.inferredHoleType)")
    }

    private func typedHolePillView(
        holeText: String,
        holeAccent: Color,
        holeFillTint: Color,
        holeBorderColor: Color,
        pointSize: CGFloat,
        allowWrap: Bool = false
    ) -> some View {
        Text(holeText)
            .font(EditorialFonts.scaledCode(pointSize, weight: .bold, scale: fontScale))
            .foregroundStyle(holeAccent)
            .multilineTextAlignment(.leading)
            .padding(.horizontal, pointSize >= 18 ? 10 : 8)
            .padding(.vertical, pointSize >= 18 ? 4 : 3)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                    .fill(holeFillTint)
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                    .strokeBorder(holeBorderColor, lineWidth: 1.25)
            )
            .fixedSize(horizontal: !allowWrap, vertical: allowWrap)
            .padding(.horizontal, 4)
            .contentTransition(.opacity)
    }

    private func typedHoleSingleLineExpression(
        prepared: PreparedTypedHole,
        holeText: String,
        holeAccent: Color,
        holeFillTint: Color,
        holeBorderColor: Color,
        pointSize: CGFloat
    ) -> some View {
        let hole = prepared.hole
        let exprFont = EditorialFonts.scaledCode(pointSize, scale: fontScale)
        return HStack(alignment: .center, spacing: 0) {
            if !hole.exprBefore.isEmpty {
                Text(prepared.highlightedExprBefore)
                    .font(exprFont)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }

            typedHolePillView(
                holeText: holeText,
                holeAccent: holeAccent,
                holeFillTint: holeFillTint,
                holeBorderColor: holeBorderColor,
                pointSize: pointSize,
                allowWrap: false
            )

            if !hole.exprAfter.isEmpty {
                Text(prepared.highlightedExprAfter)
                    .font(exprFont)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func typedHoleWrappingExpression(
        prepared: PreparedTypedHole,
        holeText: String,
        holeAccent: Color,
        holeFillTint: Color,
        holeBorderColor: Color,
        pointSize: CGFloat
    ) -> some View {
        let hole = prepared.hole
        let exprFont = EditorialFonts.scaledCode(pointSize, scale: fontScale)
        return GeckoCenteredFlowLayout(horizontalSpacing: 0, verticalSpacing: 8) {
            if !hole.exprBefore.isEmpty {
                Text(prepared.highlightedExprBefore)
                    .font(exprFont)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }

            typedHolePillView(
                holeText: holeText,
                holeAccent: holeAccent,
                holeFillTint: holeFillTint,
                holeBorderColor: holeBorderColor,
                pointSize: pointSize,
                allowWrap: true
            )

            if !hole.exprAfter.isEmpty {
                Text(prepared.highlightedExprAfter)
                    .font(exprFont)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func candidateListSection(
        prepared: PreparedTypedHole,
        selectedCandidate: PreparedTypedHoleCandidate?
    ) -> some View {
        let hole = prepared.hole

        return VStack(alignment: .leading, spacing: 12) {
            EditorialSectionHeader(title: "候选表达式")

            VStack(alignment: .leading, spacing: 8) {
                ForEach(prepared.candidates) { item in
                    let candidate = item.candidate
                    let isChosen = selectedCandidate?.id == candidate.id
                    let surfaceColor: Color = {
                        guard isChosen else { return palette.folio }
                        return candidate.isValid ? palette.jadeTint : palette.vermilionTint
                    }()
                    let statusColor: Color = candidate.isValid ? palette.jade : palette.vermilion

                    let shakeTrigger = studio.wrongShakeTriggerByKey["\(hole.id)::\(candidate.id)"] ?? 0

                    let effectiveDark = palette.isDark || (palette.isAdaptive && colorScheme == .dark)
                    let tactileBevelColor: Color = {
                        if isChosen {
                            return statusColor.opacity(effectiveDark ? 0.56 : 0.42)
                        }
                        return effectiveDark
                            ? Color(red: 0.094, green: 0.122, blue: 0.180)
                            : Color(red: 0.875, green: 0.863, blue: 0.831)
                    }()

                    Button {
                        if candidate.isValid {
                            triggerVerificationLottieFlourish()
                        } else {
                            cancelVerificationLottieFlourish()
                        }
                        onSelectCandidate(candidate, hole)
                    } label: {
                        HStack(alignment: .center, spacing: 12) {
                            Image(
                                systemName: isChosen
                                    ? (candidate.isValid ? "checkmark.circle.fill" : "xmark.circle.fill")
                                    : "circle"
                            )
                            .font(EditorialFonts.scaled(19, scale: fontScale))
                            .foregroundStyle(isChosen ? statusColor : palette.mutedInk)
                            .contentTransition(.symbolEffect(.replace))
                            .symbolEffect(.bounce.byLayer, value: isChosen && candidate.isValid)
                            .symbolEffectsRemoved(reduceMotion)
                            .accessibilityHidden(true)

                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.highlightedCode)
                                    .font(EditorialFonts.scaledCode(14.5, weight: .semibold, scale: fontScale))
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)

                                Text(":: \(item.highlightedTypeSignature)")
                                    .font(EditorialFonts.scaledCodeCaption(fontScale))
                                    .foregroundStyle(palette.secondaryInk)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                        .background {
                            ZStack {
                                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                    .fill(tactileBevelColor)
                                    .offset(y: 2)

                                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                    .fill(surfaceColor)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                            .strokeBorder(
                                                isChosen
                                                    ? statusColor.opacity(0.60)
                                                    : (palette.isHighContrast ? palette.structuralRule : palette.hairline),
                                                lineWidth: isChosen ? 1.25 : 0.75
                                            )
                                    )
                                    .studioTopHighlight(cornerRadius: StudioRadius.sm, palette: palette)
                            }
                        }
                        .padding(.bottom, 2)
                    }
                    .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.98, pressedOpacity: 0.88))
                    .editorialShake(trigger: shakeTrigger, amplitude: 7)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("候选表达式 \(candidate.code)，类型 \(candidate.typeSignature)")
                    .accessibilityValue(isChosen ? (candidate.isValid ? "类型匹配" : "类型冲突") : "未检验")
                    .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : [.isButton])
                }
            }
        }
    }

    private func candidateVerificationPanel(
        preparedCandidate: PreparedTypedHoleCandidate,
        hole: TypedHoleChallenge
    ) -> some View {
        let candidate = preparedCandidate.candidate
        let accent = candidate.isValid ? palette.jade : palette.vermilion

        return VStack(alignment: .leading, spacing: 14) {
            HairlineDivider()

            // Open architectural left-ruled editorial feedback directly on canvas (zero nested rounded boxes)
            HStack(alignment: .top, spacing: 14) {
                Capsule()
                    .fill(accent)
                    .frame(width: 3)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        if candidate.isValid {
                            ZStack {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(EditorialFonts.scaled(16, weight: .semibold, scale: fontScale))
                                    .foregroundStyle(accent)
                                    .opacity(showVerificationLottie ? 0 : 1)
                                    .accessibilityHidden(true)

                                if showVerificationLottie {
                                    StudioVerificationLottieBadge(size: 28, isPlaying: true)
                                        .id(verificationLottieToken)
                                }
                            }
                            .frame(width: 28, height: 28)
                        } else {
                            Image(systemName: "xmark.circle.fill")
                                .font(EditorialFonts.scaled(16, weight: .semibold, scale: fontScale))
                                .foregroundStyle(accent)
                                .contentTransition(.symbolEffect(.replace))
                                .symbolEffectsRemoved(reduceMotion)
                                .accessibilityHidden(true)
                        }

                        Text(candidate.isValid ? "类型匹配" : "类型冲突")
                            .font(EditorialFonts.scaledCardTitle(fontScale))
                            .foregroundStyle(accent)

                        Spacer(minLength: 8)
                    }

                    if candidate.isValid, let evalResult = candidate.evalResult, !evalResult.isEmpty {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text("求值结果")
                                .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale))
                                .foregroundStyle(palette.jade)

                            Text(evalResult)
                                .font(EditorialFonts.scaledCode(14.5, weight: .semibold, scale: fontScale))
                                .foregroundStyle(palette.ink)
                                .textSelection(.enabled)
                        }
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .overlay(alignment: .top) { HairlineDivider() }
                        .overlay(alignment: .bottom) { HairlineDivider() }
                    }

                    if !candidate.isValid, let ghcError = candidate.ghcError, !ghcError.isEmpty {
                        HStack(alignment: .top, spacing: 10) {
                            Rectangle()
                                .fill(palette.vermilion.opacity(0.55))
                                .frame(width: 2)
                                .accessibilityHidden(true)

                            Text(ghcError)
                                .font(EditorialFonts.scaledCodeCaption(fontScale))
                                .foregroundStyle(palette.vermilion)
                                .multilineTextAlignment(.leading)
                                .lineSpacing(3.5 * fontScale.scaleMultiplier)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.vertical, 4)
                    }

                    Text(preparedCandidate.renderedExplanation)
                        .font(EditorialFonts.scaledBody(fontScale))
                        .foregroundStyle(palette.ink)
                        .lineSpacing(5 * fontScale.scaleMultiplier)
                        .fixedSize(horizontal: false, vertical: true)

                    if candidate.isValid && allHoles.count > 1 {
                        HStack(spacing: 10) {
                            Button {
                                onAdvanceToNextHole()
                            } label: {
                                HStack(spacing: 6) {
                                    Text("下一道空洞")
                                    Image(systemName: "arrow.right")
                                        .accessibilityHidden(true)
                                }
                            }
                            .buttonStyle(EditorialPrimaryButtonStyle(compact: true))

                            Spacer(minLength: 0)
                        }
                        .padding(.top, 2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 4)
        }
    }

    private func ghcHintDisclosurePanel(prepared: PreparedTypedHole) -> some View {
        let holeId = prepared.hole.id
        let isRevealedBinding = Binding<Bool>(
            get: { studio.showGhcHintByHole[holeId] ?? true },
            set: { studio.showGhcHintByHole[holeId] = $0 }
        )

        // Open architectural disclosure directly on canvas (zero outer card chrome)
        return EditorialFluidDisclosure(
            isExpanded: isRevealedBinding,
            showChevron: true,
            chevronTint: palette.mutedInk,
            headerPadding: EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0),
            contentSpacing: 10,
            showDividerWhenExpanded: false,
            accessibilityExpandLabel: "展开 GHC 编译器提示",
            accessibilityCollapseLabel: "收起 GHC 编译器提示"
        ) {
            HStack(spacing: 8) {
                Image(systemName: "terminal")
                    .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.codeAccent)
                    .accessibilityHidden(true)

                Text("GHC 9.10 诊断")
                    .font(
                        EditorialFonts.scaledCode(
                            13.5,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        )
                    )
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
            }
        } content: {
            HStack(alignment: .top, spacing: 14) {
                Rectangle()
                    .fill(palette.structuralRule)
                    .frame(width: 2)
                    .accessibilityHidden(true)

                Text(prepared.diagnosticText)
                    .font(EditorialFonts.scaledCodeCaption(fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .multilineTextAlignment(.leading)
                    .textSelection(.enabled)
                    .lineSpacing(4.5 * fontScale.scaleMultiplier)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 4)
        }
    }

    private func unificationDerivationSection(
        prepared: PreparedTypedHole,
        revealedCount: Int
    ) -> some View {
        let hole = prepared.hole
        let total = max(prepared.unificationSteps.count, 1)
        let clampedRevealed = min(max(revealedCount, 1), total)
        let isComplete = clampedRevealed >= total
        let progressRatio = CGFloat(clampedRevealed) / CGFloat(total)
        let badgeDiameter = max(26, ceil(26 * fontScale.scaleMultiplier))
        let activeColor: Color = isComplete ? palette.jade : palette.accent
        let activeInk: Color = isComplete ? palette.jade : palette.tintedSelectionInk
        let activeCardFill: Color = isComplete
            ? palette.jadeTint.opacity(palette.isDark ? 0.22 : 0.36)
            : palette.tintedSelectionFill.opacity(palette.isDark ? 0.72 : 0.65)
        let activeCardBorder: Color = isComplete
            ? palette.jade.opacity(palette.isDark ? 0.44 : 0.34)
            : palette.tintedSelectionBorder

        return VStack(alignment: .leading, spacing: 14) {
            Color.clear
                .frame(height: 0)
                .id("unification-section-top")

            EditorialSectionHeader(
                title: "类型统一推导（\(clampedRevealed)/\(total)）"
            ) {
                HStack(spacing: 6) {
                    if total > 1 {
                        Button {
                            StudioHaptics.selection()
                            let nextCount = isComplete ? 1 : total
                            withAnimation(EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion)) {
                                studio.revealedStepsCountByHole[hole.id] = nextCount
                            }
                        } label: {
                            Label(
                                isComplete ? "单步演练" : "显示全部",
                                systemImage: isComplete ? "arrow.counterclockwise" : "list.bullet.indent"
                            )
                        }
                        .buttonStyle(EditorialGhostButtonStyle(tint: activeInk))
                    }
                }
            }

            // Crisp progress bar visualizing Hindley-Milner narrowing progress
            GeometryReader { barProxy in
                let trackW = max(barProxy.size.width, 1)
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(palette.linen)
                        .frame(height: 3.5)

                    Capsule()
                        .fill(activeColor)
                        .frame(width: max(12, trackW * progressRatio), height: 3.5)
                        .animation(
                            EditorialMotion.resolve(EditorialMotion.smooth, reduceMotion: reduceMotion),
                            value: clampedRevealed
                        )
                }
            }
            .frame(height: 4)
            .accessibilityHidden(true)

            // Vertical Derivation Timeline Spine connecting Step 1 -> Step 2 -> ... -> Final Unified Type
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(prepared.unificationSteps.prefix(clampedRevealed).enumerated()), id: \.element.id) { idx, item in
                    let step = item.step
                    let isLatestStep = idx == clampedRevealed - 1
                    let stepTintColor: Color = isLatestStep ? activeInk : palette.secondaryInk

                    HStack(alignment: .top, spacing: 14) {
                        // Left timeline badge + outer halo on active step (restrained tinted selection while in progress)
                        ZStack {
                            if isLatestStep {
                                Circle()
                                    .strokeBorder(activeCardBorder, lineWidth: 1.5)
                                    .frame(width: badgeDiameter + 6, height: badgeDiameter + 6)
                            }

                            Circle()
                                .fill(
                                    isLatestStep
                                        ? (isComplete ? palette.jade : palette.tintedSelectionFill)
                                        : palette.linen
                                )
                                .frame(width: badgeDiameter, height: badgeDiameter)
                                .overlay(
                                    Circle()
                                        .strokeBorder(
                                            isLatestStep
                                                ? (isComplete ? Color.clear : palette.tintedSelectionBorder)
                                                : palette.structuralRule,
                                            lineWidth: 0.85
                                        )
                                )

                            Text("\(step.step)")
                                .font(EditorialFonts.scaledCode(11.5, weight: .bold, scale: fontScale).monospacedDigit())
                                .foregroundStyle(
                                    isLatestStep
                                        ? (isComplete ? palette.accentForeground : palette.tintedSelectionInk)
                                        : palette.secondaryInk
                                )
                        }
                        .frame(width: badgeDiameter + 6, height: badgeDiameter + 6)
                        .padding(.top, isLatestStep ? 6 : 2)

                        // Step derivation card (latest step framed in restrained tinted selection; earlier steps calm & scannable)
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(alignment: .center, spacing: 8) {
                                if isLatestStep && !isComplete {
                                    Text(step.source)
                                        .font(EditorialFonts.scaled(11.5, weight: .semibold, scale: fontScale))
                                        .foregroundStyle(palette.tintedSelectionInk)
                                        .lineLimit(1)
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 3)
                                        .background(Capsule().fill(palette.tintedSelectionFill))
                                        .overlay(Capsule().strokeBorder(palette.tintedSelectionBorder, lineWidth: 0.5))
                                } else {
                                    EditorialBadge(
                                        step.source,
                                        tone: isLatestStep ? .verified : .neutral
                                    )
                                }

                                Spacer(minLength: 0)
                            }

                            // Explicit Hindley-Milner constraint turnstile equation plate (concentric sm inside md)
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text("⊢")
                                    .font(EditorialFonts.scaledCode(13, weight: .bold, scale: fontScale))
                                    .foregroundStyle(stepTintColor)
                                    .accessibilityHidden(true)

                                Text(item.highlightedConstraint)
                                    .font(EditorialFonts.scaledCode(13, weight: isLatestStep ? .semibold : .medium, scale: fontScale))
                                    .multilineTextAlignment(.leading)
                                    .lineSpacing(3 * fontScale.scaleMultiplier)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                    .fill(isLatestStep ? palette.codeWell : palette.folio.opacity(palette.isDark ? 0.65 : 0.82))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                    .strokeBorder(
                                        isLatestStep ? activeCardBorder : palette.hairline,
                                        lineWidth: isLatestStep ? 0.85 : 0.5
                                    )
                            )

                            Text(item.renderedDetail)
                                .font(EditorialFonts.scaledCaption(fontScale))
                                .foregroundStyle(isLatestStep ? palette.ink : palette.secondaryInk)
                                .lineSpacing(4.5 * fontScale.scaleMultiplier)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(isLatestStep ? 13 : 2)
                        .padding(.leading, isLatestStep ? 2 : 0)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background {
                            if isLatestStep {
                                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                                    .fill(activeCardFill)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                                            .strokeBorder(activeCardBorder, lineWidth: 0.9)
                                    )
                                    .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
                                    .overlay(alignment: .leading) {
                                        Capsule()
                                            .fill(activeColor)
                                            .frame(width: 3)
                                            .padding(.vertical, 10)
                                            .padding(.leading, 4)
                                    }
                            }
                        }
                        .padding(.bottom, 14)
                    }
                    .background(alignment: .leading) {
                        // Continuous vertical spine extending smoothly into the next step or inline footer/conclusion
                        Rectangle()
                            .fill(
                                isLatestStep
                                    ? activeCardBorder
                                    : palette.hairline
                            )
                            .frame(width: isLatestStep ? 1.5 : 1.0)
                            .padding(.leading, (badgeDiameter + 6) * 0.5 - (isLatestStep ? 0.75 : 0.5))
                            .padding(.top, badgeDiameter + (isLatestStep ? 10 : 6))
                            .accessibilityHidden(true)
                    }
                    .id("unification-step-\(hole.id)-\(step.step)")
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .opacity.combined(with: .offset(y: 6))
                    )
                }

                // Inline Derivation Action Footer / Final Unified Type Conclusion directly on the timeline spine
                HStack(alignment: .top, spacing: 14) {
                    ZStack {
                        Circle()
                            .fill(isComplete ? palette.jade : palette.tintedSelectionFill)
                            .frame(width: badgeDiameter, height: badgeDiameter)
                            .overlay(
                                Circle()
                                    .strokeBorder(
                                        isComplete ? Color.clear : palette.tintedSelectionBorder,
                                        lineWidth: 1.0
                                    )
                            )

                        Image(systemName: isComplete ? "checkmark" : "arrow.down")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundStyle(isComplete ? palette.accentForeground : palette.tintedSelectionInk)
                            .accessibilityHidden(true)
                    }
                    .frame(width: badgeDiameter + 6, height: badgeDiameter + 6)
                    .padding(.top, 4)

                    if !isComplete {
                        Button {
                            StudioHaptics.selection()
                            withAnimation(EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion)) {
                                studio.revealedStepsCountByHole[hole.id] = min(clampedRevealed + 1, total)
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "arrow.down.circle.fill")
                                    .accessibilityHidden(true)
                                Text("下一步推导（\(clampedRevealed + 1)/\(total)）")
                            }
                        }
                        .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
                        .accessibilityLabel("推进到第 \(clampedRevealed + 1) 步类型统一推导")
                        .padding(.top, 2)
                    } else {
                        // Final Unified Type Conclusion Card
                        VStack(alignment: .leading, spacing: 8) {
                            Text("最终统一类型")
                                .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                                .foregroundStyle(palette.jade)

                            Text("_ :: \(hole.inferredHoleType)")
                                .font(EditorialFonts.scaledCode(14, weight: .bold, scale: fontScale))
                                .foregroundStyle(palette.ink)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                                .textSelection(.enabled)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                                .fill(palette.jadeTint.opacity(palette.isDark ? 0.24 : 0.45))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                                .strokeBorder(palette.jade.opacity(palette.isDark ? 0.48 : 0.40), lineWidth: 1.0)
                        )
                        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
                        .transition(.opacity.combined(with: .offset(y: 6)))
                    }
                }
            }

            // Auto-follow bottom sentinel with breathing room so the newest step + action bar are never clipped
            Color.clear
                .frame(height: 24)
                .id("unification-follow-anchor")
        }
    }
}

// MARK: - Native Spatial Detent Monograph Sheet (`TypeclassSpecimenSheetView`)

private struct TypeclassSpecimenSheetView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.dismiss) private var dismiss

    let node: TypeclassNode?
    let dataset: TypeclassGraphDataset
    let repository: CurriculumRepository
    let orderedAncestors: [String]
    let activeDescendantsCount: Int
    let onSelectRelatedNode: (String) -> Void
    let onOpenChapter: (Int) -> Void
    let onOpenHackage: (String) -> Void
    let onOpenPattern: (String) -> Void
    let onOpenTypedHole: (String) -> Void

    @State private var relatedHoles: [TypedHoleChallenge] = []
    @State private var relatedPatterns: [FPPatternItem] = []

    var body: some View {
        Group {
            if let node {
                let hasExtendedDescendants = activeDescendantsCount > node.subclasses.count
                let baseLabelWidth: CGFloat = hasExtendedDescendants ? 58 : 36
                let lineageLabelWidth: CGFloat = ceil(baseLabelWidth * fontScale.scaleMultiplier)

                ScrollViewReader { scrollProxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 20) {
                            Color.clear
                                .frame(height: 0)
                                .id("specimen-top")

                            // 1. Magazine-Grade Monograph Header (Monochrome Neutral + Signature Indigo Anchor)
                            VStack(alignment: .leading, spacing: 9) {
                                HStack(alignment: .center, spacing: 10) {
                                    Capsule()
                                        .fill(palette.accent)
                                        .frame(width: 22, height: 3)
                                        .accessibilityHidden(true)

                                    HStack(spacing: 6) {
                                        if let cluster = repository.typeclassCluster(id: node.cluster) {
                                            Text(cluster.labelZh)
                                                .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                                                .foregroundStyle(palette.secondaryInk)
                                        }

                                        Text("·")
                                            .foregroundStyle(palette.mutedInk)
                                            .accessibilityHidden(true)

                                        Text(node.module)
                                            .font(EditorialFonts.scaledCodeCaption(fontScale))
                                            .foregroundStyle(palette.mutedInk)
                                            .lineLimit(1)
                                    }

                                    Spacer(minLength: 8)

                                    Button {
                                        dismiss()
                                    } label: {
                                        Image(systemName: "xmark")
                                            .font(.footnote.weight(.semibold))
                                            .foregroundStyle(palette.secondaryInk)
                                            .frame(width: 32, height: 32)
                                            .background(palette.linen, in: Circle())
                                            .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
                                            .contentShape(Circle())
                                    }
                                    .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.955, pressedOpacity: 0.80))
                                    .hoverEffect(.highlight)
                                    .accessibilityLabel("关闭类型类详情")
                                }

                                Text(node.id)
                                    .font(EditorialFonts.scaledCode(28, weight: .bold, scale: fontScale))
                                    .foregroundStyle(palette.ink)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)

                                Text(node.kind)
                                    .font(EditorialFonts.scaledCodeCaption(fontScale))
                                    .foregroundStyle(palette.mutedInk)
                                    .fixedSize(horizontal: false, vertical: true)

                                EditorialInlineText(
                                    node.intuition,
                                    font: EditorialFonts.scaledBody(fontScale),
                                    color: palette.secondaryInk,
                                    codePointSize: 14,
                                    lineSpacing: 5.5 * fontScale.scaleMultiplier
                                )
                                .fixedSize(horizontal: false, vertical: true)
                            }

                            HairlineDivider()

                            // 2. GeckoGraph Visual Polymorphism Blueprint & Core Class Definition (Above the Fold)
                            VStack(alignment: .leading, spacing: 14) {
                                if let primaryMethod = GeckoTypeSignatureParser.extractPrimaryMethod(for: node) {
                                    GeckoTypeSignatureDiagram(
                                        title: "类型结构图谱",
                                        methodName: primaryMethod.methodName,
                                        signature: primaryMethod.typeSignature,
                                        holeState: .none,
                                        candidateComparison: nil,
                                        contextBlueprint: nil,
                                        surfaceStyle: .sheet
                                    )
                                }

                                if !node.coreSignature.isEmpty {
                                    monographCodePlate(
                                        title: "核心类定义",
                                        code: node.coreSignature,
                                        accentColor: palette.structuralRule
                                    )
                                }
                            }

                            // 3. Interactive Wrapping Lineage Matrix & Minimal Complete Definition
                            if !orderedAncestors.isEmpty || !node.subclasses.isEmpty || !(node.companions?.isEmpty ?? true) {
                                VStack(alignment: .leading, spacing: 11) {
                                    Text("关系谱系")
                                        .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                                        .foregroundStyle(palette.ink)

                                    VStack(alignment: .leading, spacing: 8) {
                                        if !orderedAncestors.isEmpty {
                                            lineageChipRow(
                                                title: "超类",
                                                ids: orderedAncestors,
                                                tone: .accent,
                                                labelWidth: lineageLabelWidth
                                            )
                                        }
                                        if !node.subclasses.isEmpty {
                                            lineageChipRow(
                                                title: hasExtendedDescendants ? "直属子类" : "子类",
                                                ids: node.subclasses,
                                                tone: .verified,
                                                labelWidth: lineageLabelWidth
                                            )
                                        }
                                        if let companions = node.companions, !companions.isEmpty {
                                            lineageChipRow(
                                                title: "关联",
                                                ids: companions,
                                                tone: .neutral,
                                                labelWidth: lineageLabelWidth
                                            )
                                        }
                                    }
                                }
                                .padding(14)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(palette.canvas, in: RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                                        .strokeBorder(palette.hairline, lineWidth: 0.5)
                                )
                                .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
                            }

                            if !node.minimalDefinition.isEmpty {
                                monographCodePlate(
                                    title: "最小完整定义",
                                    code: node.minimalDefinition,
                                    accentColor: palette.accent
                                )
                            }

                            // 4. Algebraic Laws (Clean Hairline-Ruled Editorial Rhythm)
                            if !node.laws.isEmpty {
                                HairlineDivider()

                                VStack(alignment: .leading, spacing: 16) {
                                    sheetSectionHeader("代数定律", count: node.laws.count)

                                    ForEach(Array(node.laws.enumerated()), id: \.element.id) { idx, law in
                                        VStack(alignment: .leading, spacing: 9) {
                                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                                Text(String(format: "%02d", idx + 1))
                                                    .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale).monospacedDigit())
                                                    .foregroundStyle(palette.mutedInk)

                                                Text(law.name)
                                                    .font(EditorialFonts.scaledCardTitle(fontScale))
                                                    .foregroundStyle(palette.ink)
                                            }

                                            HStack(spacing: 0) {
                                                Rectangle()
                                                    .fill(palette.accent.opacity(palette.isDark ? 0.55 : 0.45))
                                                    .frame(width: 2)
                                                    .accessibilityHidden(true)

                                                Text(HaskellSyntaxHighlighter.highlight(law.equation))
                                                    .font(EditorialFonts.scaledCodeInline(fontScale))
                                                    .lineSpacing(4.5 * fontScale.scaleMultiplier)
                                                    .multilineTextAlignment(.leading)
                                                    .textSelection(.enabled)
                                                    .fixedSize(horizontal: false, vertical: true)
                                                    .padding(.horizontal, 13)
                                                    .padding(.vertical, 10)
                                                    .frame(maxWidth: .infinity, alignment: .leading)
                                            }
                                            .background(palette.codeWell)
                                            .clipShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                                    .strokeBorder(palette.hairline, lineWidth: 0.5)
                                            )
                                            .studioTopHighlight(cornerRadius: StudioRadius.sm, palette: palette)

                                            EditorialInlineText(
                                                law.explanation,
                                                font: EditorialFonts.scaledCaption(fontScale),
                                                color: palette.secondaryInk,
                                                codePointSize: 13,
                                                lineSpacing: 5 * fontScale.scaleMultiplier
                                            )
                                            .fixedSize(horizontal: false, vertical: true)
                                        }

                                        if idx < node.laws.count - 1 {
                                            HairlineDivider()
                                        }
                                    }
                                }
                            }

                            // 5. Canonical Container Instance Matrix (Wave 27 Restrained Tabular Plate)
                            if !node.instances.isEmpty {
                                HairlineDivider()

                                VStack(alignment: .leading, spacing: 12) {
                                    sheetSectionHeader("常见容器实例", count: node.instances.count)

                                    VStack(alignment: .leading, spacing: 0) {
                                        ForEach(Array(node.instances.enumerated()), id: \.element.id) { idx, inst in
                                            VStack(alignment: .leading, spacing: 7) {
                                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                                    Text(inst.container)
                                                        .font(
                                                            EditorialFonts.scaledCode(
                                                                12,
                                                                weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                                                scale: fontScale
                                                            )
                                                        )
                                                        .foregroundStyle(palette.tintedSelectionInk)
                                                        .lineLimit(1)
                                                        .minimumScaleFactor(0.82)
                                                        .padding(.horizontal, 8)
                                                        .padding(.vertical, 3.5)
                                                        .background(
                                                            palette.tintedSelectionFill,
                                                            in: RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                                        )
                                                        .overlay(
                                                            RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                                                .strokeBorder(
                                                                    palette.tintedSelectionBorder,
                                                                    lineWidth: palette.isHighContrast ? 1.0 : 0.5
                                                                )
                                                        )

                                                    Spacer(minLength: 4)
                                                }

                                                if !inst.note.isEmpty {
                                                    EditorialInlineText(
                                                        inst.note,
                                                        font: EditorialFonts.scaledCaption(fontScale),
                                                        color: palette.secondaryInk,
                                                        codePointSize: 12.5,
                                                        lineSpacing: 4.2 * fontScale.scaleMultiplier
                                                    )
                                                    .fixedSize(horizontal: false, vertical: true)
                                                }

                                                if !inst.snippet.isEmpty {
                                                    Text(HaskellSyntaxHighlighter.highlight(inst.snippet))
                                                        .font(EditorialFonts.scaledCodeCaption(fontScale))
                                                        .lineSpacing(4.0 * fontScale.scaleMultiplier)
                                                        .multilineTextAlignment(.leading)
                                                        .textSelection(.enabled)
                                                        .fixedSize(horizontal: false, vertical: true)
                                                        .padding(.horizontal, 11)
                                                        .padding(.vertical, 8)
                                                        .frame(maxWidth: .infinity, alignment: .leading)
                                                        .background(
                                                            palette.codeWell,
                                                            in: RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                                        )
                                                        .overlay(
                                                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                                                .strokeBorder(palette.hairline, lineWidth: 0.5)
                                                        )
                                                }
                                            }
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 12)

                                            if idx < node.instances.count - 1 {
                                                HairlineDivider()
                                                    .padding(.horizontal, 14)
                                            }
                                        }
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(palette.canvas, in: RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                                            .strokeBorder(
                                                palette.hairline,
                                                lineWidth: palette.isHighContrast ? 1.0 : 0.5
                                            )
                                    )
                                    .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
                                }
                            }

                            HairlineDivider()

                            // 6. Cross-Module Deep Links (Chapters, Hackage, Typed Holes, FP Patterns)
                            VStack(alignment: .leading, spacing: 12) {
                                sheetSectionHeader("深入探索", count: nil)

                                TypeclassChipFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                                    StudioCrossLinkPill(
                                        destination: .chapter,
                                        title: "第 \(node.chapterId) 章",
                                        prominence: .primary,
                                        reduceMotion: reduceMotion
                                    ) {
                                        onOpenChapter(node.chapterId)
                                    }
                                    .accessibilityLabel("跳转至\(node.chapterLabel)")

                                    StudioCrossLinkPill(
                                        destination: .hackage,
                                        title: "Hackage",
                                        prominence: .secondary,
                                        reduceMotion: reduceMotion,
                                        tint: palette.accent
                                    ) {
                                        onOpenHackage(node.id)
                                    }
                                    .accessibilityLabel("在 Hackage 中检索 \(node.id)")

                                    if let firstHole = relatedHoles.first {
                                        StudioCrossLinkPill(
                                            destination: .typeclass,
                                            title: firstHole.title,
                                            prominence: .secondary,
                                            reduceMotion: reduceMotion
                                        ) {
                                            onOpenTypedHole(firstHole.id)
                                        }
                                        .accessibilityLabel("前往 Typed Hole 推导题：\(firstHole.title)")
                                    }

                                    ForEach(relatedPatterns) { pattern in
                                        StudioCrossLinkPill(
                                            destination: .pattern,
                                            title: pattern.title,
                                            prominence: .secondary,
                                            reduceMotion: reduceMotion
                                        ) {
                                            onOpenPattern(pattern.id)
                                        }
                                    }
                                }
                            }
                        }
                        .frame(maxWidth: EditorialMetrics.proseFocusedWidth, alignment: .leading)
                        .padding(.horizontal, 24)
                        .padding(.top, 14)
                        .padding(.bottom, 32)
                        .frame(maxWidth: .infinity, alignment: .center)
                    }
                    .onChange(of: node.id) { _, _ in
                        var tx = Transaction()
                        tx.disablesAnimations = true
                        withTransaction(tx) {
                            scrollProxy.scrollTo("specimen-top", anchor: .top)
                        }
                    }
                }
            } else {
                ContentUnavailableView(
                    "轻点任一类型类节点",
                    systemImage: "point.3.connected.trianglepath.dotted",
                    description: Text("查看超类约束链、最小完整定义、代数定律与经典实例。")
                )
            }
        }
        .background(palette.folio.ignoresSafeArea())
        .task(id: node?.id) {
            if let node {
                relatedHoles = repository.typedHoles(relatedToTypeclass: node.id)
                relatedPatterns = matchingPatterns(for: node)
            } else {
                relatedHoles = []
                relatedPatterns = []
            }
        }
    }

    private func sheetSectionHeader(_ title: String, count: Int?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .font(EditorialFonts.scaledSubhead(fontScale))
                .foregroundStyle(palette.ink)
            if let count {
                Text("\(count)")
                    .font(EditorialFonts.scaledCode(12.5, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.mutedInk)
            }
            Spacer(minLength: 4)
        }
    }

    private func monographCodePlate(
        title: String,
        code: String,
        accentColor: Color
    ) -> some View {
        HStack(alignment: .top, spacing: 0) {
            Rectangle()
                .fill(accentColor)
                .frame(width: 2.5)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Text(title)
                        .font(
                            EditorialFonts.scaled(
                                13,
                                weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                scale: fontScale
                            )
                        )
                        .foregroundStyle(palette.secondaryInk)
                        .lineLimit(1)

                    Spacer(minLength: 8)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(palette.codeHeader.opacity(0.68))

                HairlineDivider()

                Text(HaskellSyntaxHighlighter.highlight(code))
                    .font(EditorialFonts.scaledCodeInline(fontScale))
                    .foregroundStyle(palette.codeInk)
                    .lineSpacing(4.5 * fontScale.scaleMultiplier)
                    .multilineTextAlignment(.leading)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 13)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .fill(palette.codeWell)
        )
        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        .draggable(code)
    }

    private func lineageChipRow(
        title: String,
        ids: [String],
        tone: EditorialBadgeTone,
        labelWidth: CGFloat
    ) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(title)
                .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale))
                .foregroundStyle(palette.mutedInk)
                .frame(width: labelWidth, alignment: .leading)
                .padding(.top, 6)

            TypeclassChipFlowLayout(horizontalSpacing: 7, verticalSpacing: 6) {
                ForEach(ids, id: \.self) { targetId in
                    Button {
                        onSelectRelatedNode(targetId)
                    } label: {
                        lineageChipPill(targetId, tone: tone)
                    }
                    .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.955, pressedOpacity: 0.80))
                    .hoverEffect(.highlight)
                    .accessibilityLabel("切换焦点至\(title)节点 \(targetId)")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func lineageChipPill(_ text: String, tone: EditorialBadgeTone) -> some View {
        let fg: Color = {
            switch tone {
            case .accent: return palette.accent
            case .verified: return palette.verified
            case .warn: return palette.warn
            case .fault: return palette.fault
            case .neutral: return palette.secondaryInk
            }
        }()
        let bg: Color = {
            switch tone {
            case .accent: return palette.accentTint
            case .verified: return palette.verifiedTint
            case .warn: return palette.warnTint
            case .fault: return palette.faultTint
            case .neutral: return palette.linen
            }
        }()

        return Text(text)
            .font(
                EditorialFonts.scaledCode(
                    12.5,
                    weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                    scale: fontScale
                )
            )
            .foregroundStyle(fg)
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .frame(minHeight: 32)
            .background(Capsule().fill(bg))
            .overlay(
                Capsule()
                    .strokeBorder(
                        palette.isHighContrast ? fg.opacity(0.6) : fg.opacity(0.22),
                        lineWidth: palette.isHighContrast ? 1.25 : 0.6
                    )
            )
            .contentShape(Capsule())
    }

    private func matchingPatterns(for node: TypeclassNode) -> [FPPatternItem] {
        let key = node.id.lowercased()
        let matches = repository.fpPatterns.filter { pattern in
            pattern.relatedChapterIds.contains(node.chapterId)
                || pattern.title.lowercased().contains(key)
                || pattern.summary.lowercased().contains(key)
                || pattern.enTitle.lowercased().contains(key)
        }
        return Array(matches.prefix(4))
    }
}

// MARK: - Lightweight Wrapping Flow Layout for Sheet Lineage & Pattern Chips

private struct TypeclassChipFlowLayout: Layout {
    var horizontalSpacing: CGFloat = 6
    var verticalSpacing: CGFloat = 6

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var rowHeight: CGFloat = 0
        var measuredWidth: CGFloat = 0

        for subview in subviews {
            let constrainedProposal = ProposedViewSize(
                width: maxWidth.isFinite ? maxWidth : nil,
                height: nil
            )
            let rawSize = subview.sizeThatFits(constrainedProposal)
            let size = CGSize(
                width: maxWidth.isFinite ? min(rawSize.width, maxWidth) : rawSize.width,
                height: rawSize.height
            )
            if currentX > 0 && currentX + size.width > maxWidth {
                currentX = 0
                currentY += rowHeight + verticalSpacing
                rowHeight = 0
            }
            measuredWidth = max(measuredWidth, currentX + size.width)
            currentX += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }

        let totalHeight = rowHeight > 0 ? (currentY + rowHeight) : 0
        let finalWidth = proposal.width ?? measuredWidth
        return CGSize(width: finalWidth, height: totalHeight)
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        let maxWidth = bounds.width > 0 ? bounds.width : .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let constrainedProposal = ProposedViewSize(
                width: maxWidth.isFinite ? maxWidth : nil,
                height: nil
            )
            let rawSize = subview.sizeThatFits(constrainedProposal)
            let size = CGSize(
                width: maxWidth.isFinite ? min(rawSize.width, maxWidth) : rawSize.width,
                height: rawSize.height
            )
            if currentX > 0 && currentX + size.width > maxWidth {
                currentX = 0
                currentY += rowHeight + verticalSpacing
                rowHeight = 0
            }
            subview.place(
                at: CGPoint(x: bounds.minX + currentX, y: bounds.minY + currentY),
                anchor: .topLeading,
                proposal: ProposedViewSize(size)
            )
            currentX += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

// MARK: - Shared Pure Camera Geometry Helpers

private enum TypeclassCameraGeometry {
    static let minZoomLimit: CGFloat = 0.35
    static let maxZoomLimit: CGFloat = 2.40

    static func dockMetrics(for viewport: CGSize) -> (topInset: CGFloat, bottomInset: CGFloat, sideInset: CGFloat) {
        if viewport.height < 500 {
            // Compact iPhone landscape slim 1-row dock
            return (topInset: 10, bottomInset: 82, sideInset: 12)
        } else if viewport.width >= 660 {
            return (topInset: 12, bottomInset: 108, sideInset: 12)
        } else {
            // Compact iPhone portrait 2-row Craft × Duolingo camera bar + specimen card
            return (topInset: 12, bottomInset: 186, sideInset: 10)
        }
    }

    static func usableCenter(for viewport: CGSize) -> CGPoint {
        let m = dockMetrics(for: viewport)
        let cy = m.topInset + max(120, viewport.height - m.topInset - m.bottomInset) * 0.5
        return CGPoint(x: viewport.width * 0.5, y: cy)
    }

    static func computeFitScale(for viewport: CGSize, canvasSize: CGSize) -> CGFloat {
        guard viewport.width.isFinite, viewport.height.isFinite,
              viewport.width > 40, viewport.height > 40,
              canvasSize.width.isFinite, canvasSize.height.isFinite,
              canvasSize.width > 10, canvasSize.height > 10 else {
            return 0.78
        }
        let metrics = dockMetrics(for: viewport)
        let usableW = max(200, viewport.width - metrics.sideInset * 2)
        let usableH = max(200, viewport.height - metrics.topInset - metrics.bottomInset)
        let sx = usableW / canvasSize.width
        let sy = usableH / canvasSize.height
        let candidate = min(sx, sy)
        guard candidate.isFinite else { return 0.78 }
        return min(max(candidate, 0.40), 1.24)
    }

    static func fitOffset(for viewport: CGSize, canvasSize: CGSize, scale targetScale: CGFloat) -> CGSize {
        let center = usableCenter(for: viewport)
        return CGSize(
            width: center.x - canvasSize.width * 0.5 * targetScale,
            height: center.y - canvasSize.height * 0.5 * targetScale
        )
    }

    static func fitTransform(for viewport: CGSize, canvasSize: CGSize) -> (scale: CGFloat, offset: CGSize) {
        let s = computeFitScale(for: viewport, canvasSize: canvasSize)
        return (s, fitOffset(for: viewport, canvasSize: canvasSize, scale: s))
    }

    static func sanitizedSize(_ raw: CGSize) -> CGSize {
        CGSize(
            width: raw.width.isFinite ? max(raw.width, 0) : 0,
            height: raw.height.isFinite ? max(raw.height, 0) : 0
        )
    }

    static func sanitizedScale(_ raw: CGFloat) -> CGFloat {
        guard raw.isFinite else { return 0.78 }
        return min(max(raw, 0.25), maxZoomLimit)
    }

    static func sanitizedOffset(_ raw: CGSize) -> CGSize {
        CGSize(
            width: raw.width.isFinite ? min(max(raw.width, -20_000), 20_000) : 0,
            height: raw.height.isFinite ? min(max(raw.height, -20_000), 20_000) : 0
        )
    }
}

// MARK: - Hardware-Accelerated 120fps GPU Graph Stage (`TypeclassCameraState` & `TypeclassGraphStageView`)

private enum GraphNodeRole: Int, CaseIterable, Sendable {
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
private final class TypeclassCameraState {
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
        let clamped = min(max(targetScale, 0.25), 3.0)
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
private struct TypeclassGraphStageView: View {
    let layout: PrecomputedTypeclassLayout
    let camera: TypeclassCameraState
    let showConceptualEdges: Bool
    let isGraphActive: Bool
    let onTapNode: (String) -> Void

    var body: some View {
        TypeclassCanvasViewport(
            layout: layout,
            camera: camera,
            showConceptualEdges: showConceptualEdges,
            isGraphActive: isGraphActive,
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
    let onTapNode: (String) -> Void

    var body: some View {
        if store.activeMode == .typeclass {
            let selectedId = store.selectedTypeclassId
                ?? repository.typeclassNode(id: "Monad")?.id
                ?? layout.nodes.first?.id
            let ancestors = selectedId.map { repository.typeclassAncestors(for: $0) } ?? []
            let descendants = selectedId.map { repository.typeclassDescendants(for: $0) } ?? []
            let companions = selectedId.map { repository.typeclassCompanions(for: $0) } ?? []

            TypeclassGPUGraphViewportView(
                layout: layout,
                camera: camera,
                selectedNodeId: selectedId,
                ancestors: ancestors,
                descendants: descendants,
                companions: companions,
                showConceptualEdges: showConceptualEdges,
                palette: palette,
                fontScale: fontScale,
                reduceMotion: reduceMotion,
                isGraphActive: isGraphActive,
                isTypeclassModeActive: true,
                onTapNode: onTapNode
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Haskell Typeclassopedia 代数图谱，共 \(layout.nodes.count) 个类型类节点")
            .accessibilityValue(selectedId.map { "当前选中 \($0)" } ?? "未选中节点")
            .accessibilityHint("轻点节点查看超类与子类谱系，双击节点打开定律与定义，双指缩放或拖动浏览，双击空白恢复全景")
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
private final class TypeclassCanvasRenderCache: @unchecked Sendable {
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

/// Thread-safe bounded `NSCache` + pure UIKit `UIGraphicsImageRenderer` (`NSAttributedString.draw` + `CGContext`)
/// baking Layer 2 (static world graph) and Layer 3 (tightly-cropped selection overlay) into standard-sRGB 8-bit
/// GPU-backed `CGImage`s. Strictly ZERO per-frame CPU drawing during 120Hz pan or pinch-zoom!
private final class TypeclassWorldBitmapCache: @unchecked Sendable {
    static let shared = TypeclassWorldBitmapCache()

    private let staticCache: NSCache<NSString, TypeclassRenderedStaticBitmap> = {
        let c = NSCache<NSString, TypeclassRenderedStaticBitmap>()
        c.totalCostLimit = 44 * 1024 * 1024 // ~44 MB cap (auto-evicts cleanly under memory pressure)
        return c
    }()

    private let overlayCache: NSCache<NSString, TypeclassRenderedOverlayBitmap> = {
        let c = NSCache<NSString, TypeclassRenderedOverlayBitmap>()
        c.totalCostLimit = 28 * 1024 * 1024 // ~28 MB cap (~10-16 tightly cropped selection overlays)
        return c
    }()

    private init() {}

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
        rasterScale: CGFloat
    ) -> String {
        let scaleTag = Int((rasterScale * 100).rounded())
        return "\(staticGeometryKey)|\(paletteKey)|sel:\(hasSelection ? 1 : 0)|con:\(showConceptualEdges ? 1 : 0)|s:\(scaleTag)"
    }

    static func overlayKey(
        staticGeometryKey: String,
        paletteKey: String,
        selectedNodeId: String?,
        showConceptualEdges: Bool,
        reduceMotion: Bool,
        rasterScale: CGFloat
    ) -> String {
        let scaleTag = Int((rasterScale * 100).rounded())
        return "\(staticGeometryKey)|\(paletteKey)|id:\(selectedNodeId ?? "none")|con:\(showConceptualEdges ? 1 : 0)|rm:\(reduceMotion ? 1 : 0)|s:\(scaleTag)"
    }

    func staticWorldImage(
        key: String,
        canvasSize: CGSize,
        staticGeometry: TypeclassCanvasRenderCache.StaticWorldGeometry,
        palette: TypeclassBitmapPaletteSnapshot,
        hasSelection: Bool,
        showConceptualEdges: Bool,
        rasterScale: CGFloat
    ) -> CGImage? {
        if let hit = staticCache.object(forKey: key as NSString) {
            return hit.cgImage
        }
        guard let cg = Self.renderStaticWorld(
            canvasSize: canvasSize,
            staticGeometry: staticGeometry,
            palette: palette,
            hasSelection: hasSelection,
            showConceptualEdges: showConceptualEdges,
            rasterScale: rasterScale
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
        palette: TypeclassBitmapPaletteSnapshot,
        rasterScale: CGFloat
    ) -> TypeclassRenderedOverlayBitmap? {
        if let hit = overlayCache.object(forKey: key as NSString) {
            return hit
        }
        guard let built = Self.renderSelectionOverlay(
            canvasSize: canvasSize,
            staticGeometry: staticGeometry,
            selectionOverlay: selectionOverlay,
            selectedNodeId: selectedNodeId,
            showConceptualEdges: showConceptualEdges,
            reduceMotion: reduceMotion,
            palette: palette,
            rasterScale: rasterScale
        ) else {
            return nil
        }
        let cost = built.cgImage.bytesPerRow * built.cgImage.height
        overlayCache.setObject(built, forKey: key as NSString, cost: cost)
        return built
    }

    // MARK: - Layer 2 Renderer: Static World (Clusters + Base Edges + 24 Neutral Node Cards)

    private static func renderStaticWorld(
        canvasSize: CGSize,
        staticGeometry: TypeclassCanvasRenderCache.StaticWorldGeometry,
        palette: TypeclassBitmapPaletteSnapshot,
        hasSelection: Bool,
        showConceptualEdges: Bool,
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
                cg.saveGState()
                cg.addPath(spec.cardPath.cgPath)
                cg.setFillColor(neutralFill)
                cg.fillPath()

                cg.addPath(spec.cardPath.cgPath)
                cg.setStrokeColor(neutralStroke)
                cg.setLineWidth(0.80)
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
                    let rimColor = palette.isDark
                        ? UIColor.white.withAlphaComponent(0.24).cgColor
                        : palette.accentDeep.cgColor(alphaMultiplier: 0.35)
                    cg.setStrokeColor(rimColor)
                    cg.setLineWidth(1.2)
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
                    cg.setStrokeColor(palette.accent.cgColor(alphaMultiplier: palette.isDark ? 0.80 : 0.74))
                    cg.setLineWidth(1.45)
                    cg.strokePath()

                    cg.addPath(spec.notchPath.cgPath)
                    cg.setFillColor(palette.accent.cgColor())
                    cg.fillPath()

                case .descendant:
                    cg.addPath(spec.cardPath.cgPath)
                    cg.setFillColor(palette.jadeTint.cgColor(alphaMultiplier: palette.isDark ? 0.52 : 0.45))
                    cg.fillPath()

                    cg.addPath(spec.cardPath.cgPath)
                    cg.setStrokeColor(palette.jade.cgColor(alphaMultiplier: palette.isDark ? 0.76 : 0.70))
                    cg.setLineWidth(1.35)
                    cg.strokePath()

                    cg.addPath(spec.notchPath.cgPath)
                    cg.setFillColor(palette.jade.cgColor())
                    cg.fillPath()

                case .companion:
                    cg.addPath(spec.cardPath.cgPath)
                    cg.setStrokeColor(palette.secondaryInk.cgColor(alphaMultiplier: palette.isDark ? 0.62 : 0.54))
                    cg.setLineWidth(1.2)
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
            }
        }

        guard let cgImage = image.cgImage else { return nil }
        return TypeclassRenderedOverlayBitmap(worldFrame: overlayRect, cgImage: cgImage)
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
@MainActor
final class TypeclassGPUGraphPrewarmer {
    static let shared = TypeclassGPUGraphPrewarmer()

    private static let initialIdleDelayNs: UInt64 = 2_800_000_000
    private static let sliceYieldDelayNs: UInt64 = 80_000_000

    private var prewarmTask: Task<Void, Never>?
    private var inFlightSignature: String?
    private var completedSignature: String?
    private var didPrewarmRuntimeMetadata: Bool = false

    private init() {}

    func cancel() {
        prewarmTask?.cancel()
        prewarmTask = nil
        inFlightSignature = nil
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

            // Slice 1: Warm "ALL" 28-node DAG layout off-main-thread
            let allLayout = await Task.detached(priority: .utility) {
                TypeclassLayoutCache.shared.layout(for: dataset, clusterFilter: "ALL")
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
            let staticGeomKey = "\(allLayout.layoutKey)|\(fontScale.rawValue)"
            let hasSelection = (targetSelectedId != nil)
            let sKey = TypeclassWorldBitmapCache.staticKey(
                staticGeometryKey: staticGeomKey,
                paletteKey: paletteSnapshot.cacheKey,
                hasSelection: hasSelection,
                showConceptualEdges: true,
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
private final class TypeclassGPUGraphHostView: UIView, UIScrollViewDelegate {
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
    private var sourcePalette: EditorialPalette = .light
    private var resolvedPalette: EditorialPalette = .light
    private var fontScale: ReaderFontScale = .standard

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
    private var currentRasterTier: Int = 1 // 1 = base displayScale (~2.0), 2 = high-zoom (~3.5)
    private var asyncRasterTask: Task<Void, Never>?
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
        self.sourcePalette = palette
        self.fontScale = fontScale
        self.reduceMotion = reduceMotion
        self.isGraphActive = isGraphActive
        self.isTypeclassModeActive = isTypeclassModeActive
        self.onTapNode = onTapNode
        self.resolvedPalette = computeConcretePalette()

        camera.layout = layout
        camera.attach(hostView: self)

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

    private func baseDisplayScale() -> CGFloat {
        let s = traitCollection.displayScale
        return (s.isFinite && s >= 1.0) ? max(s, 2.0) : 2.0
    }

    private func activeRasterScale(forTier tier: Int) -> CGFloat {
        let base = baseDisplayScale()
        if tier >= 2 {
            return min(base * 1.75, 3.5)
        }
        return base
    }

    private func reconfigureWorldContainer(for canvasSize: CGSize) {
        cancelCameraAnimation()
        let safeSize = CGSize(width: max(canvasSize.width, 100), height: max(canvasSize.height, 100))

        isProgrammaticCameraUpdate = true
        scrollView.minimumZoomScale = 0.25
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
        lastBoundsSize = newSize

        updateScrollViewMetrics(for: newSize)

        if wasEmpty || !hasFittedInitial {
            applyInitialCamera(for: newSize, animated: false)
        } else if !userHasManuallyTransformed && sizeDelta > 20 {
            applyInitialCamera(for: newSize, animated: isGraphActive && isTypeclassModeActive)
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
        let fit = TypeclassCameraGeometry.computeFitScale(for: size, canvasSize: layout.canvasSize)
        return min(TypeclassCameraGeometry.minZoomLimit, max(0.28, fit * 0.78))
    }

    private func updateScrollViewMetrics(for viewport: CGSize) {
        let m = TypeclassCameraGeometry.dockMetrics(for: viewport)
        let minVisibleX = min(max(140, viewport.width * 0.28), 240)
        let minVisibleTop = max(110, m.topInset + 84)
        let minVisibleBottom = max(140, m.bottomInset + 64)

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
        let scaledW = layout.canvasSize.width * targetScale
        let scaledH = layout.canvasSize.height * targetScale
        let m = TypeclassCameraGeometry.dockMetrics(for: size)

        let minVisibleX = min(max(140, size.width * 0.28), 240)
        let minVisibleTop = max(110, m.topInset + 84)
        let minVisibleBottom = max(140, m.bottomInset + 64)

        var minOffX = minVisibleX - size.width
        var maxOffX = scaledW - minVisibleX
        if minOffX > maxOffX {
            let centerOffX = (scaledW - size.width) * 0.5
            minOffX = centerOffX
            maxOffX = centerOffX
        }

        var minOffY = minVisibleBottom - size.height
        var maxOffY = scaledH - minVisibleTop
        if minOffY > maxOffY {
            let centerOffY = scaledH * 0.5 - TypeclassCameraGeometry.usableCenter(for: size).y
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
        lastGridPaletteKey = key

        let tiles = TypeclassDraftingTileCache.shared.tiles(for: resolvedPalette)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        minorTileLayer.contents = tiles.minorTileCG
        majorTileLayer.contents = tiles.majorTileCG
        CATransaction.commit()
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

        let staticGeomKey = "\(currentLayout.layoutKey)|\(currentFontScale.rawValue)"
        let sKey = TypeclassWorldBitmapCache.staticKey(
            staticGeometryKey: staticGeomKey,
            paletteKey: snapshot.cacheKey,
            hasSelection: hasSelection,
            showConceptualEdges: currentShowConceptual,
            rasterScale: rasterScale
        )
        let oKey = TypeclassWorldBitmapCache.overlayKey(
            staticGeometryKey: staticGeomKey,
            paletteKey: snapshot.cacheKey,
            selectedNodeId: currentSelectedId,
            showConceptualEdges: currentShowConceptual,
            reduceMotion: currentReduceMotion,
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
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            if let cachedStatic {
                staticWorldLayer.contents = cachedStatic
                staticWorldLayer.contentsScale = rasterScale
                lastStaticRenderKey = sKey
            }
            if needsOverlay {
                if currentSelectedId == nil {
                    selectionOverlayLayer.contents = nil
                    selectionOverlayLayer.isHidden = true
                    lastOverlayRenderKey = oKey
                } else if let cachedOverlay {
                    selectionOverlayLayer.frame = cachedOverlay.worldFrame
                    selectionOverlayLayer.contents = cachedOverlay.cgImage
                    selectionOverlayLayer.contentsScale = rasterScale
                    selectionOverlayLayer.isHidden = false
                    lastOverlayRenderKey = oKey
                }
            }
            CATransaction.commit()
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
                        rasterScale: rasterScale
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
                        palette: snapshot,
                        rasterScale: rasterScale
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
                  self.resolvedPalette.cacheKey == snapshot.cacheKey else { return }

            CATransaction.begin()
            CATransaction.setDisableActions(true)
            if let staticImg = baked.0 {
                self.staticWorldLayer.contents = staticImg
                self.staticWorldLayer.contentsScale = rasterScale
                self.lastStaticRenderKey = sKey
            }
            if let overlayImg = baked.1 {
                self.selectionOverlayLayer.frame = overlayImg.worldFrame
                self.selectionOverlayLayer.contents = overlayImg.cgImage
                self.selectionOverlayLayer.contentsScale = rasterScale
                self.selectionOverlayLayer.isHidden = false
                self.lastOverlayRenderKey = oKey
            }
            CATransaction.commit()
        }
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
        let clamped = min(max(targetScale, 0.25), 3.0)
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
        // On compact portrait (< 600pt), explicit `全景` overrides the initial readable node zoom
        // so minor layout settles keep the user's requested panorama view.
        userHasManuallyTransformed = (bounds.width < 600)
        fitToViewport(bounds.size, animated: animated)
    }

    /// Smart Readable Initial Zoom:
    /// - On compact iPhone portrait (`size.width < 600`), frames the active node (`selectedNodeId`,
    ///   defaulting to `Monad` / `Functor`) at a crisp readable `~92%` (`0.92`) scale instead of
    ///   shrinking the whole 24-node graph down to illegible ~47%. Full panorama (`全景`) stays 1 tap away.
    /// - On iPad & wide landscape (`size.width >= 600`), preserves full-panorama `fitToViewport`.
    private func applyInitialCamera(for size: CGSize, animated: Bool) {
        guard size.width < 600 else {
            fitToViewport(size, animated: animated)
            return
        }

        let focusTarget = selectedNodeId.flatMap { layout.nodesById[$0] }
            ?? layout.nodesById["Monad"]
            ?? layout.nodesById["Functor"]
            ?? layout.nodes.first
        guard let target = focusTarget else {
            fitToViewport(size, animated: animated)
            return
        }

        updateScrollViewMetrics(for: size)
        let targetScale = min(max(CGFloat(0.92), scrollView.minimumZoomScale), scrollView.maximumZoomScale)
        let center = TypeclassCameraGeometry.usableCenter(for: size)
        let rawOffset = CGPoint(
            x: target.center.x * targetScale - center.x,
            y: target.center.y * targetScale - center.y
        )
        let targetOffset = clampedContentOffset(rawOffset, scale: targetScale, viewport: size)
        hasFittedInitial = true

        if animated && !reduceMotion {
            startCameraGlide(toScale: targetScale, toOffset: targetOffset, duration: 0.36)
        } else {
            cancelCameraAnimation()
            applyCameraImmediately(scale: targetScale, contentOffset: targetOffset)
            scheduleZoomAdaptiveRasterCheck(for: targetScale)
        }
    }

    private func fitToViewport(_ size: CGSize, animated: Bool) {
        updateScrollViewMetrics(for: size)
        let s = TypeclassCameraGeometry.computeFitScale(for: size, canvasSize: layout.canvasSize)
        let center = TypeclassCameraGeometry.usableCenter(for: size)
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
        let anchor = TypeclassCameraGeometry.usableCenter(for: viewport)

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

        let currentScale = max(scrollView.zoomScale, 0.001)
        let currentOffset = scrollView.contentOffset
        let fitScale = TypeclassCameraGeometry.computeFitScale(for: viewport, canvasSize: layout.canvasSize)

        if !forceCenter && !isDetailSheetOpen {
            let m = TypeclassCameraGeometry.dockMetrics(for: viewport)
            let safeRect = CGRect(
                x: m.sideInset + 20,
                y: m.topInset + 18,
                width: max(80, viewport.width - (m.sideInset + 20) * 2),
                height: max(80, viewport.height - m.topInset - m.bottomInset - 22)
            )
            let nodeScreenRect = CGRect(
                x: target.rect.minX * currentScale - currentOffset.x,
                y: target.rect.minY * currentScale - currentOffset.y,
                width: target.rect.width * currentScale,
                height: target.rect.height * currentScale
            )
            if safeRect.contains(nodeScreenRect) && currentScale >= max(fitScale * 0.90, 0.54) {
                return
            }
        }

        userHasManuallyTransformed = true
        let focusScale: CGFloat = {
            if forceCenter || isDetailSheetOpen {
                return min(max(max(currentScale, fitScale * 1.22), 0.94), 1.32)
            }
            if currentScale >= max(fitScale * 0.92, 0.68) {
                return currentScale
            }
            return min(max(fitScale * 1.08, 0.86), 1.12)
        }()

        let destX = viewport.width * 0.5
        let destY: CGFloat = isDetailSheetOpen
            ? viewport.height * 0.22
            : TypeclassCameraGeometry.usableCenter(for: viewport).y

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

    private func nudgeCameraIfNodeClipped(_ item: PrecomputedTypeclassNode) {
        let viewport = bounds.size
        guard viewport.width > 40, viewport.height > 40 else { return }
        let s = max(scrollView.zoomScale, 0.001)
        let m = TypeclassCameraGeometry.dockMetrics(for: viewport)
        let safeRect = CGRect(
            x: m.sideInset + 24,
            y: m.topInset + 20,
            width: max(80, viewport.width - (m.sideInset + 24) * 2),
            height: max(80, viewport.height - m.topInset - m.bottomInset - 28)
        )
        let nodeScreenRect = CGRect(
            x: item.rect.minX * s - scrollView.contentOffset.x,
            y: item.rect.minY * s - scrollView.contentOffset.y,
            width: item.rect.width * s,
            height: item.rect.height * s
        )
        var screenDx: CGFloat = 0
        var screenDy: CGFloat = 0
        if nodeScreenRect.minX < safeRect.minX {
            screenDx = safeRect.minX - nodeScreenRect.minX
        } else if nodeScreenRect.maxX > safeRect.maxX {
            screenDx = safeRect.maxX - nodeScreenRect.maxX
        }
        if nodeScreenRect.minY < safeRect.minY {
            screenDy = safeRect.minY - nodeScreenRect.minY
        } else if nodeScreenRect.maxY > safeRect.maxY {
            screenDy = safeRect.maxY - nodeScreenRect.maxY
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
        let center = TypeclassCameraGeometry.usableCenter(for: viewport)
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

// MARK: - GeckoGraph (2024) Visual Type-Language AST & O(n) Parser

/// Structural AST for Haskell type signatures powering `GeckoTypeSignatureDiagram`.
/// Expresses polymorphic type variables, functorial/monadic containers, right-associative
/// curried function arrows, higher-order function slots, tuples, lists, and typed holes.
private indirect enum GeckoTypeNode: Equatable, Hashable, Sendable {
    case typeVar(String)
    case concrete(String)
    case container(wrapper: String, args: [GeckoTypeNode])
    case function(from: GeckoTypeNode, to: GeckoTypeNode)
    case hole
    case tuple([GeckoTypeNode])
    case list(GeckoTypeNode)

    /// Exact lambda-calculus / Haskell function order:
    /// - `0`: value (`a`, `[a]`, `m a`, `Int`)
    /// - `1`: first-order function (`a -> b`, `Int -> Int -> Int`, `m a -> t m a`)
    /// - `2`: higher-order function (`(a -> b) -> f a -> f b`, `f (a -> b) -> f a -> f b`, `m a -> (a -> m b) -> m b`)
    /// - `3+`: higher-order combinator (`((a -> b) -> c) -> d`)
    var functionOrder: Int {
        switch self {
        case .typeVar, .concrete, .hole:
            return 0
        case .list(let element):
            return element.functionOrder
        case .tuple(let elements):
            return elements.map(\.functionOrder).max() ?? 0
        case .container(_, let args):
            return args.map(\.functionOrder).max() ?? 0
        case .function(let from, let to):
            return max(from.functionOrder + 1, to.functionOrder)
        }
    }

    var functionOrderLabel: String {
        switch functionOrder {
        case 0: return "0阶 值"
        case 1: return "1阶 函数"
        case 2: return "2阶 高阶函数"
        case 3: return "3阶 组合子"
        default: return "\(functionOrder)阶 组合子"
        }
    }

    /// Flattens a right-associative arrow chain (`A -> B -> C`) into curried parameter sockets and return node.
    var curriedChain: (arguments: [GeckoTypeNode], result: GeckoTypeNode) {
        var args: [GeckoTypeNode] = []
        var cursor = self
        while case .function(let from, let to) = cursor {
            args.append(from)
            cursor = to
        }
        return (args, cursor)
    }

    /// True if this node is itself a function or wraps a function (e.g., `f (a -> b)` or `m (a, w -> w)`).
    var containsFunction: Bool {
        switch self {
        case .typeVar, .concrete, .hole:
            return false
        case .function:
            return true
        case .list(let element):
            return element.containsFunction
        case .tuple(let elements):
            return elements.contains(where: \.containsFunction)
        case .container(_, let args):
            return args.contains(where: \.containsFunction)
        }
    }

    /// Collects distinct value-level polymorphic type variables in left-to-right appearance order.
    func collectTypeVariables(into result: inout [String], seen: inout Set<String>) {
        switch self {
        case .typeVar(let name):
            if seen.insert(name).inserted {
                result.append(name)
            }
        case .concrete, .hole:
            break
        case .list(let element):
            element.collectTypeVariables(into: &result, seen: &seen)
        case .tuple(let elements):
            for elem in elements {
                elem.collectTypeVariables(into: &result, seen: &seen)
            }
        case .container(_, let args):
            for arg in args {
                arg.collectTypeVariables(into: &result, seen: &seen)
            }
        case .function(let from, let to):
            from.collectTypeVariables(into: &result, seen: &seen)
            to.collectTypeVariables(into: &result, seen: &seen)
        }
    }

    var distinctTypeVariables: [String] {
        var result: [String] = []
        var seen: Set<String> = []
        collectTypeVariables(into: &result, seen: &seen)
        return result
    }

    var compactSummary: String {
        switch self {
        case .typeVar(let name), .concrete(let name):
            return name
        case .hole:
            return "_"
        case .list(let element):
            return "[\(element.compactSummary)]"
        case .tuple(let elements):
            return "(\(elements.map(\.compactSummary).joined(separator: ", ")))"
        case .container(let wrapper, let args):
            let renderedArgs = args.map { arg -> String in
                switch arg {
                case .function, .container:
                    return "(\(arg.compactSummary))"
                default:
                    return arg.compactSummary
                }
            }.joined(separator: " ")
            return "\(wrapper) \(renderedArgs)"
        case .function(let from, let to):
            let lhs: String = {
                if case .function = from { return "(\(from.compactSummary))" }
                return from.compactSummary
            }()
            return "\(lhs) -> \(to.compactSummary)"
        }
    }
}

private struct ParsedGeckoSignature: Equatable, Sendable {
    let methodName: String?
    let constraint: String?
    let root: GeckoTypeNode
}

private struct TypeclassPrimaryMethod: Equatable, Sendable {
    let methodName: String
    let typeSignature: String
}

/// Deterministic, linear-time O(n) lexer and recursive-descent parser for Haskell type signatures.
/// Thread-safe memoization guarantees O(1) lookups across theme toggles, font-scale changes, and candidate taps.
private enum GeckoTypeSignatureParser {
    private final class CacheBox: @unchecked Sendable {
        let lock = NSLock()
        var parsedSignatures: [String: ParsedGeckoSignature] = [:]
        var primaryMethods: [String: TypeclassPrimaryMethod?] = [:]
        var didPrewarm: Bool = false
    }

    private static let cache = CacheBox()

    /// Pre-parses all 24 typeclass primary signatures and all 20 Typed Hole + candidate signatures
    /// once off-main-thread so switching holes or opening the specimen sheet hits 100% O(1) cache.
    static func prewarm(dataset: TypeclassGraphDataset) {
        cache.lock.lock()
        let alreadyDone = cache.didPrewarm
        if !alreadyDone {
            cache.didPrewarm = true
        }
        cache.lock.unlock()
        guard !alreadyDone else { return }

        for node in dataset.nodes {
            if let primary = extractPrimaryMethod(for: node) {
                _ = parse(primary.typeSignature)
            }
        }
        for hole in dataset.typedHoles {
            _ = parse(hole.inferredHoleType)
            for candidate in hole.candidates {
                _ = parse(candidate.typeSignature)
            }
        }
    }

    private enum Token: Equatable {
        case arrow
        case lParen
        case rParen
        case lBracket
        case rBracket
        case comma
        case underscore
        case ident(String)
    }

    /// Preferred canonical defining combinator for each Typeclassopedia node so the visual diagram
    /// immediately contrasts `Functor`, `Applicative`, `Monad`, `Contravariant`, `Bifunctor`, `Traversable`, etc.
    private static let preferredPrimaryMethodByTypeclass: [String: String] = [
        "Eq": "(==)",
        "Ord": "compare",
        "Show": "show",
        "Semigroup": "(<>)",
        "Monoid": "mempty",
        "Functor": "fmap",
        "Applicative": "(<*>)",
        "Alternative": "(<|>)",
        "Monad": "(>>=)",
        "MonadFail": "fail",
        "MonadPlus": "mplus",
        "MonadFix": "mfix",
        "MonadTrans": "lift",
        "MonadIO": "liftIO",
        "MonadReader": "local",
        "MonadState": "state",
        "MonadWriter": "listen",
        "MonadError": "catchError",
        "Contravariant": "contramap",
        "Bifunctor": "bimap",
        "Foldable": "foldMap",
        "Bifoldable": "bifoldMap",
        "Traversable": "traverse",
        "Bitraversable": "bitraverse",
        "Category": "(.)",
        "Arrow": "arr",
        "Profunctor": "dimap",
        "Comonad": "extend"
    ]

    /// Extracts the primary defining method signature from a `TypeclassNode`'s `coreSignature`.
    static func extractPrimaryMethod(for node: TypeclassNode) -> TypeclassPrimaryMethod? {
        cache.lock.lock()
        if let hit = cache.primaryMethods[node.id] {
            cache.lock.unlock()
            return hit
        }
        cache.lock.unlock()

        let computed = computePrimaryMethod(for: node)

        cache.lock.lock()
        cache.primaryMethods[node.id] = computed
        cache.lock.unlock()
        return computed
    }

    private static func computePrimaryMethod(for node: TypeclassNode) -> TypeclassPrimaryMethod? {
        let lines = node.coreSignature.split(separator: "\n", omittingEmptySubsequences: true)
        var candidates: [TypeclassPrimaryMethod] = []

        for rawLine in lines {
            let trimmed = stripLineComment(String(rawLine)).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty,
                  !trimmed.hasPrefix("class "),
                  !trimmed.hasPrefix("instance "),
                  !trimmed.hasPrefix("type "),
                  !trimmed.hasPrefix("data "),
                  let split = splitTopLevel(trimmed, delimiter: "::") else {
                continue
            }

            let rawNames = split.left.trimmingCharacters(in: .whitespacesAndNewlines)
            let sig = split.right.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !rawNames.isEmpty, !sig.isEmpty else { continue }

            // Handle grouped method declarations like `(<), (<=), (>), (>=) :: a -> a -> Bool`
            let firstMethodName = rawNames
                .split(separator: ",", maxSplits: 1)
                .first
                .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) } ?? rawNames

            candidates.append(TypeclassPrimaryMethod(methodName: firstMethodName, typeSignature: sig))
        }

        guard !candidates.isEmpty else { return nil }

        if let preferred = preferredPrimaryMethodByTypeclass[node.id],
           let matched = candidates.first(where: { $0.methodName == preferred }) {
            return matched
        }

        // Deterministic fallback: pick the structurally richest (highest function order) method, preserving order on ties.
        return candidates.max { lhs, rhs in
            parse(lhs.typeSignature).root.functionOrder < parse(rhs.typeSignature).root.functionOrder
        } ?? candidates.first
    }

    static func parse(_ rawInput: String) -> ParsedGeckoSignature {
        cache.lock.lock()
        if let hit = cache.parsedSignatures[rawInput] {
            cache.lock.unlock()
            return hit
        }
        cache.lock.unlock()

        let parsed = computeParsedSignature(rawInput)

        cache.lock.lock()
        if cache.parsedSignatures.count >= 512 {
            cache.parsedSignatures.removeAll(keepingCapacity: true)
        }
        cache.parsedSignatures[rawInput] = parsed
        cache.lock.unlock()
        return parsed
    }

    private static func computeParsedSignature(_ rawInput: String) -> ParsedGeckoSignature {
        let cleaned = stripTrailingProseAnnotation(stripLineComment(rawInput))
            .trimmingCharacters(in: .whitespacesAndNewlines)

        var methodName: String? = nil
        var remainder = cleaned

        if let colonSplit = splitTopLevel(remainder, delimiter: "::") {
            let lhs = colonSplit.left.trimmingCharacters(in: .whitespacesAndNewlines)
            let rhs = colonSplit.right.trimmingCharacters(in: .whitespacesAndNewlines)
            if !lhs.isEmpty, !rhs.isEmpty {
                methodName = lhs
                remainder = rhs
            }
        }

        var constraints: [String] = []
        while let arrowSplit = splitTopLevel(remainder, delimiter: "=>") {
            let lhs = arrowSplit.left.trimmingCharacters(in: .whitespacesAndNewlines)
            let rhs = arrowSplit.right.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !lhs.isEmpty, !rhs.isEmpty else { break }
            constraints.append(lhs)
            remainder = rhs
        }
        let constraint = constraints.isEmpty ? nil : constraints.joined(separator: " => ")

        let tokens = tokenize(remainder)
        guard !tokens.isEmpty else {
            let fallback: GeckoTypeNode = remainder == "_" ? .hole : .concrete(remainder.isEmpty ? "()" : remainder)
            return ParsedGeckoSignature(methodName: methodName, constraint: constraint, root: fallback)
        }

        var cursor = 0
        let root = parseType(tokens: tokens, cursor: &cursor)
        return ParsedGeckoSignature(methodName: methodName, constraint: constraint, root: root)
    }

    // MARK: - Preprocessing (Strictly O(n))

    private static func stripLineComment(_ text: String) -> String {
        let chars = Array(text)
        var i = 0
        while i + 1 < chars.count {
            if chars[i] == "-" && chars[i + 1] == "-" {
                return String(chars[0..<i])
            }
            i += 1
        }
        return text
    }

    /// Removes trailing Chinese prose annotations such as `a -> a  (统一为 e ~ String)` while
    /// preserving real Haskell tuple or parenthesized type expressions.
    private static func stripTrailingProseAnnotation(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.last == ")" else { return trimmed }
        let chars = Array(trimmed)
        var depth = 0
        var openIndex: Int? = nil
        for i in stride(from: chars.count - 1, through: 0, by: -1) {
            if chars[i] == ")" {
                depth += 1
            } else if chars[i] == "(" {
                depth -= 1
                if depth == 0 {
                    openIndex = i
                    break
                }
            }
        }
        guard let start = openIndex, start > 0 else { return trimmed }
        let inner = chars[(start + 1)..<(chars.count - 1)]
        let containsNonASCII = inner.contains { scalarChar in
            scalarChar.unicodeScalars.contains { $0.value > 0x7F }
        }
        if containsNonASCII {
            return String(chars[0..<start]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return trimmed
    }

    private static func splitTopLevel(_ text: String, delimiter: String) -> (left: String, right: String)? {
        let chars = Array(text)
        let delim = Array(delimiter)
        guard delim.count == 2, chars.count >= 2 else { return nil }
        var parenDepth = 0
        var bracketDepth = 0
        var i = 0
        while i < chars.count {
            let ch = chars[i]
            if ch == "(" {
                parenDepth += 1
            } else if ch == ")" {
                parenDepth = max(0, parenDepth - 1)
            } else if ch == "[" {
                bracketDepth += 1
            } else if ch == "]" {
                bracketDepth = max(0, bracketDepth - 1)
            } else if parenDepth == 0 && bracketDepth == 0 && i + 1 < chars.count &&
                        ch == delim[0] && chars[i + 1] == delim[1] {
                return (
                    left: String(chars[0..<i]),
                    right: String(chars[(i + 2)..<chars.count])
                )
            }
            i += 1
        }
        return nil
    }

    // MARK: - Single-Pass O(n) Tokenizer

    private static func tokenize(_ source: String) -> [Token] {
        let chars = Array(source)
        var tokens: [Token] = []
        tokens.reserveCapacity(max(8, chars.count / 2))

        var i = 0
        while i < chars.count {
            let ch = chars[i]
            if ch.isWhitespace {
                i += 1
                continue
            }
            if ch == "-" && i + 1 < chars.count && chars[i + 1] == ">" {
                tokens.append(.arrow)
                i += 2
                continue
            }
            if ch == "→" {
                tokens.append(.arrow)
                i += 1
                continue
            }
            switch ch {
            case "(":
                tokens.append(.lParen)
                i += 1
            case ")":
                tokens.append(.rParen)
                i += 1
            case "[":
                tokens.append(.lBracket)
                i += 1
            case "]":
                tokens.append(.rBracket)
                i += 1
            case ",":
                tokens.append(.comma)
                i += 1
            case "_":
                // Standalone `_` is a typed hole; `_foo` is a named hole/ident
                let start = i
                i += 1
                while i < chars.count && isIdentContinuation(chars[i]) {
                    i += 1
                }
                if i == start + 1 {
                    tokens.append(.underscore)
                } else {
                    tokens.append(.ident(String(chars[start..<i])))
                }
            default:
                if isIdentStart(ch) {
                    let start = i
                    i += 1
                    while i < chars.count && isIdentContinuation(chars[i]) {
                        i += 1
                    }
                    tokens.append(.ident(String(chars[start..<i])))
                } else {
                    // Gracefully skip unrecognized punctuation so we always terminate in O(n)
                    i += 1
                }
            }
        }
        return tokens
    }

    private static func isIdentStart(_ ch: Character) -> Bool {
        guard let scalar = ch.unicodeScalars.first, ch.unicodeScalars.count == 1 else { return false }
        let v = scalar.value
        return (v >= 65 && v <= 90) || (v >= 97 && v <= 122)
    }

    private static func isIdentContinuation(_ ch: Character) -> Bool {
        guard let scalar = ch.unicodeScalars.first, ch.unicodeScalars.count == 1 else { return false }
        let v = scalar.value
        return (v >= 65 && v <= 90) || (v >= 97 && v <= 122) || (v >= 48 && v <= 57) || v == 39 || v == 95
    }

    // MARK: - O(n) Recursive-Descent Parser

    private static func parseType(tokens: [Token], cursor: inout Int, depth: Int = 0) -> GeckoTypeNode {
        guard depth < 16 else {
            if cursor < tokens.count { cursor += 1 }
            return .concrete("…")
        }
        let lhs = parseApp(tokens: tokens, cursor: &cursor, depth: depth + 1)
        if cursor < tokens.count && tokens[cursor] == .arrow {
            cursor += 1
            let rhs = parseType(tokens: tokens, cursor: &cursor, depth: depth + 1)
            return .function(from: lhs, to: rhs)
        }
        return lhs
    }

    private static func parseApp(tokens: [Token], cursor: inout Int, depth: Int = 0) -> GeckoTypeNode {
        guard depth < 16 else {
            if cursor < tokens.count { cursor += 1 }
            return .concrete("…")
        }
        var atoms: [GeckoTypeNode] = []
        while cursor < tokens.count {
            switch tokens[cursor] {
            case .arrow, .rParen, .rBracket, .comma:
                break
            default:
                if let atom = parseAtom(tokens: tokens, cursor: &cursor, depth: depth + 1) {
                    atoms.append(atom)
                    continue
                }
            }
            break
        }

        guard let first = atoms.first else {
            return .concrete("()")
        }
        if atoms.count == 1 {
            return first
        }
        let args = Array(atoms.dropFirst())
        switch first {
        case .typeVar(let wrapper), .concrete(let wrapper):
            return .container(wrapper: wrapper, args: args)
        default:
            return .container(wrapper: first.compactSummary, args: args)
        }
    }

    private static func parseAtom(tokens: [Token], cursor: inout Int, depth: Int = 0) -> GeckoTypeNode? {
        guard cursor < tokens.count, depth < 16 else { return nil }
        switch tokens[cursor] {
        case .underscore:
            cursor += 1
            return .hole

        case .ident(let name):
            cursor += 1
            if let first = name.first, first.isLowercase {
                return .typeVar(name)
            }
            if name.hasPrefix("_") {
                return .hole
            }
            return .concrete(name)

        case .lParen:
            cursor += 1
            if cursor < tokens.count && tokens[cursor] == .rParen {
                cursor += 1
                return .concrete("()")
            }
            // Handle `(->)` operator type if encountered
            if cursor < tokens.count && tokens[cursor] == .arrow {
                cursor += 1
                if cursor < tokens.count && tokens[cursor] == .rParen {
                    cursor += 1
                }
                return .concrete("(->)")
            }
            let first = parseType(tokens: tokens, cursor: &cursor, depth: depth + 1)
            if cursor < tokens.count && tokens[cursor] == .comma {
                var elements: [GeckoTypeNode] = [first]
                while cursor < tokens.count && tokens[cursor] == .comma {
                    cursor += 1
                    elements.append(parseType(tokens: tokens, cursor: &cursor, depth: depth + 1))
                }
                if cursor < tokens.count && tokens[cursor] == .rParen {
                    cursor += 1
                }
                return .tuple(elements)
            }
            if cursor < tokens.count && tokens[cursor] == .rParen {
                cursor += 1
            }
            return first

        case .lBracket:
            cursor += 1
            if cursor < tokens.count && tokens[cursor] == .rBracket {
                cursor += 1
                return .concrete("[]")
            }
            let element = parseType(tokens: tokens, cursor: &cursor, depth: depth + 1)
            if cursor < tokens.count && tokens[cursor] == .rBracket {
                cursor += 1
            }
            return .list(element)

        case .arrow, .rParen, .rBracket, .comma:
            return nil
        }
    }
}

// MARK: - GeckoGraph Geometric Variable Identity System (Strictly Monochrome Shapes)

private enum GeckoVarGlyphKind: Int, CaseIterable, Sendable {
    case circle         // ● (a)
    case diamond        // ◆ (b)
    case triangle       // ▲ (c)
    case square         // ■ (r / e / d / s / w)
    case ring           // ○ (5th distinct var fallback)
    case hollowDiamond  // ◇ (6th distinct var fallback)
}

/// Deterministic geometric identity assignment so every distinct polymorphic variable (`a`, `b`, `c`, `r`/`e`, ...)
/// carries a unique, consistent vector shape across the entire signature without rainbow colors.
private struct GeckoTypeVarRegistry: Sendable {
    private let mapping: [String: GeckoVarGlyphKind]
    let orderedVars: [String]

    init(variables: [String]) {
        self.orderedVars = variables
        var assigned: [String: GeckoVarGlyphKind] = [:]
        var used: Set<GeckoVarGlyphKind> = []

        // Pin canonical GeckoGraph anchors first (`a -> ●`, `b -> ◆`, `c -> ▲`, `r/e -> ■`)
        let pinned: [(String, GeckoVarGlyphKind)] = [
            ("a", .circle),
            ("b", .diamond),
            ("c", .triangle),
            ("r", .square),
            ("e", .square)
        ]
        for (name, glyph) in pinned where variables.contains(name) {
            if !used.contains(glyph) {
                assigned[name] = glyph
                used.insert(glyph)
            }
        }

        // Assign remaining distinct variables deterministically in appearance order without shape collision
        let fallbackOrder: [GeckoVarGlyphKind] = [.square, .circle, .diamond, .triangle, .ring, .hollowDiamond]
        for name in variables where assigned[name] == nil {
            if let next = fallbackOrder.first(where: { !used.contains($0) }) {
                assigned[name] = next
                used.insert(next)
            } else {
                let idx = abs(name.hashValue) % GeckoVarGlyphKind.allCases.count
                assigned[name] = GeckoVarGlyphKind(rawValue: idx) ?? .square
            }
        }

        self.mapping = assigned
    }

    func glyph(for name: String) -> GeckoVarGlyphKind {
        if let mapped = mapping[name] { return mapped }
        switch name {
        case "a": return .circle
        case "b": return .diamond
        case "c": return .triangle
        case "r", "e", "s", "w", "d": return .square
        default: return .ring
        }
    }
}

private struct GeckoDiamondShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
        path.closeSubpath()
        return path
    }
}

private struct GeckoTriangleShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

private struct GeckoVarGlyphView: View {
    let kind: GeckoVarGlyphKind
    let size: CGFloat
    let color: Color

    var body: some View {
        Group {
            switch kind {
            case .circle:
                Circle()
                    .fill(color)
            case .diamond:
                GeckoDiamondShape()
                    .fill(color)
            case .triangle:
                GeckoTriangleShape()
                    .fill(color)
            case .square:
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(color)
            case .ring:
                Circle()
                    .strokeBorder(color, lineWidth: 1.45)
            case .hollowDiamond:
                GeckoDiamondShape()
                    .stroke(color, lineWidth: 1.35)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Vertically-Centered Wrapping Blueprint Flow Layout

/// Precision wrapping flow layout that vertically centers every stage in each row along one optical
/// baseline, preventing any horizontal clipping across `.compact / .standard / .large` font scales.
private struct GeckoCenteredFlowLayout: Layout {
    var horizontalSpacing: CGFloat = 7
    var verticalSpacing: CGFloat = 9

    private struct Row {
        var items: [(subview: LayoutSubview, size: CGSize)] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func computeRows(maxWidth: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var current = Row()

        for subview in subviews {
            let size = subview.sizeThatFits(ProposedViewSize(width: maxWidth.isFinite ? maxWidth : nil, height: nil))
            let proposedWidth = current.items.isEmpty ? size.width : (current.width + horizontalSpacing + size.width)
            if !current.items.isEmpty && proposedWidth > maxWidth {
                rows.append(current)
                current = Row(items: [(subview, size)], width: size.width, height: size.height)
            } else {
                current.items.append((subview, size))
                current.width = proposedWidth
                current.height = max(current.height, size.height)
            }
        }
        if !current.items.isEmpty {
            rows.append(current)
        }
        return rows
    }

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        let rows = computeRows(maxWidth: maxWidth, subviews: subviews)
        let widestRow = rows.map(\.width).max() ?? 0
        let totalHeight = rows.enumerated().reduce(CGFloat(0)) { acc, entry in
            acc + entry.element.height + (entry.offset > 0 ? verticalSpacing : 0)
        }
        return CGSize(
            width: proposal.width ?? widestRow,
            height: totalHeight
        )
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        let maxWidth = bounds.width > 0 ? bounds.width : .infinity
        let rows = computeRows(maxWidth: maxWidth, subviews: subviews)
        var y = bounds.minY

        for row in rows {
            var x = bounds.minX
            let rowMidY = y + row.height * 0.5
            for item in row.items {
                let itemY = rowMidY - item.size.height * 0.5
                item.subview.place(
                    at: CGPoint(x: x, y: itemY),
                    anchor: .topLeading,
                    proposal: ProposedViewSize(item.size)
                )
                x += item.size.width + horizontalSpacing
            }
            y += row.height + verticalSpacing
        }
    }
}

// MARK: - GeckoGraph Visual Signature Blueprint (`GeckoTypeSignatureDiagram`)

private enum GeckoHoleSocketState: Equatable {
    case none
    case open(placeholder: String)
    case unified(code: String)
    case mismatch(placeholder: String, attemptedCode: String)

    var isUnified: Bool {
        if case .unified = self { return true }
        return false
    }

    var isOpenOrMismatch: Bool {
        switch self {
        case .open, .mismatch: return true
        case .none, .unified: return false
        }
    }
}

private struct GeckoCandidateComparison: Equatable {
    let code: String
    let typeSignature: String
    let isValid: Bool
}

private struct GeckoContextBlueprint: Equatable {
    let typeclassName: String
    let methodName: String
    let typeSignature: String
}

private enum GeckoPlateSurface {
    case workbench
    case sheet
}

/// Pure Visual Polymorphism & Currying Blueprint inspired by GeckoGraph (2024):
/// - Geometric identity markers (`● a`, `◆ b`, `▲ c`, `■ r/e`) track polymorphic flow in 2+1 monochrome style.
/// - Architectural capsule frames (`f [ ● a ]`, `m [ ◆ b ]`) visualize functorial / monadic contexts.
/// - Recessed nested socket plates (`[ λ ● a → ◆ b ]`) expose higher-order function slots & exact function order.
/// - Open dashed Signature Indigo hole sockets (`_`) animate shut into solid Muted Sage upon valid unification.
private struct GeckoTypeSignatureDiagram: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    let title: String
    let methodName: String?
    let signature: String
    let holeState: GeckoHoleSocketState
    let candidateComparison: GeckoCandidateComparison?
    let contextBlueprint: GeckoContextBlueprint?
    let surfaceStyle: GeckoPlateSurface

    private var parsed: ParsedGeckoSignature {
        GeckoTypeSignatureParser.parse(signature)
    }

    private var leftRailColor: Color {
        switch holeState {
        case .unified:
            return palette.jade
        case .mismatch:
            return palette.vermilion
        case .open:
            return palette.accent
        case .none:
            return parsed.root.functionOrder >= 2 ? palette.accent : palette.structuralRule
        }
    }

    private var plateBackground: Color {
        switch surfaceStyle {
        case .workbench: return palette.folio
        case .sheet: return palette.canvas
        }
    }

    private var stageBackground: Color {
        switch surfaceStyle {
        case .workbench:
            return palette.codeWell.opacity(palette.isDark ? 0.72 : 0.62)
        case .sheet:
            return palette.codeWell.opacity(palette.isDark ? 0.85 : 0.72)
        }
    }

    var body: some View {
        let parsedSig = parsed
        let root = parsedSig.root
        let chain = root.curriedChain
        let registry = GeckoTypeVarRegistry(variables: root.distinctTypeVariables)
        let order = root.functionOrder
        let showOrderBadge = order >= 2
        let orderTone: EditorialBadgeTone = holeState.isUnified ? .verified : .accent
        let resolvedMethodName = methodName ?? parsedSig.methodName
        let candidateParsed: ParsedGeckoSignature? = candidateComparison.map {
            GeckoTypeSignatureParser.parse($0.typeSignature)
        }

        HStack(alignment: .top, spacing: 0) {
            Rectangle()
                .fill(leftRailColor)
                .frame(width: 2.5)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 0) {
                // Header strip (wrapping cleanly across all 3 font scales with zero clipping)
                headerBar(
                    constraint: parsedSig.constraint,
                    orderLabel: showOrderBadge ? root.functionOrderLabel : nil,
                    orderTone: orderTone
                )

                HairlineDivider()

                // Blueprint stage: method/hole anchor + right-associative curried chain
                VStack(alignment: .leading, spacing: 10) {
                    GeckoCenteredFlowLayout(horizontalSpacing: 7, verticalSpacing: 9) {
                        switch holeState {
                        case .none:
                            if let name = resolvedMethodName, !name.isEmpty {
                                methodAnchorChip(name)
                                doubleColonSeparator
                            }
                        case .open(let placeholder):
                            typedHoleSocketChip(
                                isUnified: false,
                                isMismatch: false,
                                label: placeholder
                            )
                            doubleColonSeparator
                        case .unified(let code):
                            typedHoleSocketChip(
                                isUnified: true,
                                isMismatch: false,
                                label: code
                            )
                            doubleColonSeparator
                        case .mismatch(let placeholder, _):
                            typedHoleSocketChip(
                                isUnified: false,
                                isMismatch: true,
                                label: placeholder
                            )
                            doubleColonSeparator
                        }

                        if chain.arguments.isEmpty {
                            GeckoTypeNodeView(
                                node: chain.result,
                                registry: registry,
                                depth: 0,
                                isInsideHigherOrderSlot: false
                            )
                        } else {
                            ForEach(Array(chain.arguments.enumerated()), id: \.offset) { _, arg in
                                GeckoTypeNodeView(
                                    node: arg,
                                    registry: registry,
                                    depth: 0,
                                    isInsideHigherOrderSlot: false
                                )

                                curriedArrowSeparator
                            }

                            GeckoTypeNodeView(
                                node: chain.result,
                                registry: registry,
                                depth: 0,
                                isInsideHigherOrderSlot: false
                            )
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                            .fill(stageBackground)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                            .strokeBorder(
                                holeState.isUnified
                                    ? palette.jade.opacity(0.40)
                                    : palette.hairline,
                                lineWidth: holeState.isUnified ? 1.0 : 0.5
                            )
                    )

                    // Optional compact polymorphic context blueprint (links concrete hole to enclosing typeclass)
                    if let contextBlueprint {
                        enclosingContextStrip(contextBlueprint)
                    }

                    // Smoothly revealed candidate unification strip inside Typed Holes Workbench
                    if let comparison = candidateComparison, let candParsed = candidateParsed {
                        candidateUnificationStrip(
                            comparison: comparison,
                            candidateParsed: candParsed
                        )
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .fill(plateBackground)
        )
        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(
                    holeState.isUnified
                        ? palette.jade.opacity(0.45)
                        : palette.hairline,
                    lineWidth: palette.isHighContrast ? 1.25 : (holeState.isUnified ? 1.0 : 0.5)
                )
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilitySummary(parsed: parsedSig))
    }

    // MARK: - Subcomponents

    private func headerBar(
        constraint: String?,
        orderLabel: String?,
        orderTone: EditorialBadgeTone
    ) -> some View {
        let titleContent = HStack(spacing: 6) {
            Image(systemName: "point.topleft.down.to.point.bottomright.curvepath")
                .font(.system(size: max(11, round(11 * fontScale.scaleMultiplier)), weight: .semibold))
                .foregroundStyle(holeState.isUnified ? palette.jade : palette.secondaryInk)
                .accessibilityHidden(true)

            Text(title)
                .font(
                    EditorialFonts.scaled(
                        13,
                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                        scale: fontScale
                    )
                )
                .foregroundStyle(palette.ink)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)

            if let constraint, !constraint.isEmpty {
                Text("\(constraint) ⇒")
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(palette.linen, in: Capsule())
                    .overlay(Capsule().strokeBorder(palette.hairline, lineWidth: 0.5))
            }
        }

        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 8) {
                titleContent
                Spacer(minLength: 8)
                if let orderLabel {
                    EditorialBadge(orderLabel, tone: orderTone)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                titleContent
                if let orderLabel {
                    EditorialBadge(orderLabel, tone: orderTone)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(palette.codeHeader.opacity(0.68))
    }

    private func methodAnchorChip(_ name: String) -> some View {
        Text(name)
            .font(EditorialFonts.scaledCode(13, weight: .bold, scale: fontScale))
            .foregroundStyle(palette.ink)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                    .fill(palette.elevatedSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                    .strokeBorder(palette.structuralRule, lineWidth: 0.75)
            )
    }

    private func typedHoleSocketChip(
        isUnified: Bool,
        isMismatch: Bool,
        label: String
    ) -> some View {
        let fg: Color = isUnified ? palette.jade : (isMismatch ? palette.vermilion : palette.tintedSelectionInk)
        let bg: Color = isUnified ? palette.jadeTint : (isMismatch ? palette.vermilionTint : palette.tintedSelectionFill)
        let iconName: String = isUnified
            ? "checkmark.circle.fill"
            : (isMismatch ? "exclamationmark.circle" : "square.dashed")
        let shape = RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)

        return HStack(spacing: 5) {
            Image(systemName: iconName)
                .font(.system(size: max(12, round(12.5 * fontScale.scaleMultiplier)), weight: .semibold))
                .foregroundStyle(fg)
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.bounce, value: isUnified)
                .symbolEffectsRemoved(reduceMotion)
                .accessibilityHidden(true)

            Text(label)
                .font(EditorialFonts.scaledCode(13, weight: .bold, scale: fontScale))
                .foregroundStyle(fg)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5.5)
        .background(shape.fill(bg))
        .overlay(
            ZStack {
                // Open dashed Signature Indigo / Rose socket while awaiting valid unification
                shape
                    .strokeBorder(
                        fg,
                        style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [4.5, 3.5])
                    )
                    .opacity(isUnified ? 0 : 1)

                // Solid closed Muted Sage socket once unified
                shape
                    .strokeBorder(palette.jade, lineWidth: 1.5)
                    .opacity(isUnified ? 1 : 0)
            }
        )
    }

    private var doubleColonSeparator: some View {
        Text("::")
            .font(EditorialFonts.scaledCode(12.5, weight: .semibold, scale: fontScale))
            .foregroundStyle(palette.mutedInk)
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityHidden(true)
    }

    private var curriedArrowSeparator: some View {
        Image(systemName: "arrow.right")
            .font(.system(size: max(10.5, round(11 * fontScale.scaleMultiplier)), weight: .semibold))
            .foregroundStyle(palette.mutedInk)
            .accessibilityHidden(true)
    }

    private func enclosingContextStrip(_ context: GeckoContextBlueprint) -> some View {
        let ctxParsed = GeckoTypeSignatureParser.parse(context.typeSignature)
        let ctxChain = ctxParsed.root.curriedChain
        let ctxRegistry = GeckoTypeVarRegistry(variables: ctxParsed.root.distinctTypeVariables)

        return VStack(alignment: .leading, spacing: 7) {
            Text(context.typeclassName)
                .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale))
                .foregroundStyle(palette.mutedInk)
                .lineLimit(1)

            GeckoCenteredFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                Text(context.methodName)
                    .font(EditorialFonts.scaledCode(12, weight: .bold, scale: fontScale))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)

                Text("::")
                    .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
                    .accessibilityHidden(true)

                if let constraint = ctxParsed.constraint {
                    Text("\(constraint) ⇒")
                        .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }

                if ctxChain.arguments.isEmpty {
                    GeckoTypeNodeView(
                        node: ctxChain.result,
                        registry: ctxRegistry,
                        depth: 1,
                        isInsideHigherOrderSlot: false
                    )
                } else {
                    ForEach(Array(ctxChain.arguments.enumerated()), id: \.offset) { _, arg in
                        GeckoTypeNodeView(
                            node: arg,
                            registry: ctxRegistry,
                            depth: 1,
                            isInsideHigherOrderSlot: false
                        )
                        Image(systemName: "arrow.right")
                            .font(.system(size: max(9.5, round(10 * fontScale.scaleMultiplier)), weight: .semibold))
                            .foregroundStyle(palette.mutedInk)
                            .accessibilityHidden(true)
                    }
                    GeckoTypeNodeView(
                        node: ctxChain.result,
                        registry: ctxRegistry,
                        depth: 1,
                        isInsideHigherOrderSlot: false
                    )
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.canvas.opacity(palette.isDark ? 0.55 : 0.72), in: RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.5)
        )
    }

    private func candidateUnificationStrip(
        comparison: GeckoCandidateComparison,
        candidateParsed: ParsedGeckoSignature
    ) -> some View {
        let statusColor = comparison.isValid ? palette.jade : palette.vermilion
        let statusBg = comparison.isValid ? palette.jadeTint : palette.vermilionTint
        let candChain = candidateParsed.root.curriedChain
        let candRegistry = GeckoTypeVarRegistry(variables: candidateParsed.root.distinctTypeVariables)

        return GeckoCenteredFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
            Image(systemName: comparison.isValid ? "checkmark.circle.fill" : "xmark.circle.fill")
                .font(.system(size: max(12, round(12.5 * fontScale.scaleMultiplier)), weight: .semibold))
                .foregroundStyle(statusColor)
                .symbolEffect(.bounce, value: comparison.isValid)
                .symbolEffectsRemoved(reduceMotion)
                .accessibilityHidden(true)

            Text(comparison.code)
                .font(EditorialFonts.scaledCode(12, weight: .bold, scale: fontScale))
                .foregroundStyle(palette.ink)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)

            Text("::")
                .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale))
                .foregroundStyle(palette.mutedInk)

            if let constraint = candidateParsed.constraint {
                Text("\(constraint) ⇒")
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }

            if candChain.arguments.isEmpty {
                GeckoTypeNodeView(
                    node: candChain.result,
                    registry: candRegistry,
                    depth: 1,
                    isInsideHigherOrderSlot: false
                )
            } else {
                ForEach(Array(candChain.arguments.enumerated()), id: \.offset) { _, arg in
                    GeckoTypeNodeView(
                        node: arg,
                        registry: candRegistry,
                        depth: 1,
                        isInsideHigherOrderSlot: false
                    )
                    Image(systemName: "arrow.right")
                        .font(.system(size: max(9.5, round(10 * fontScale.scaleMultiplier)), weight: .semibold))
                        .foregroundStyle(palette.mutedInk)
                        .accessibilityHidden(true)
                }
                GeckoTypeNodeView(
                    node: candChain.result,
                    registry: candRegistry,
                    depth: 1,
                    isInsideHigherOrderSlot: false
                )
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(statusBg.opacity(0.65), in: RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(statusColor.opacity(0.32), lineWidth: 0.75)
        )
        .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
    }

    private func accessibilitySummary(parsed: ParsedGeckoSignature) -> String {
        let prefix = methodName ?? parsed.methodName ?? "类型空洞"
        let status: String = {
            switch holeState {
            case .none: return ""
            case .open: return "，待统一"
            case .unified(let code): return "，已由 \(code) 统一闭合"
            case .mismatch(_, let code): return "，候选 \(code) 未匹配"
            }
        }()
        return "\(title)，\(prefix) 的签名为 \(signature)，\(parsed.root.functionOrderLabel)\(status)"
    }
}

// MARK: - Recursive Visual Node Renderer (`GeckoTypeNodeView`)

private struct GeckoTypeNodeView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    let node: GeckoTypeNode
    let registry: GeckoTypeVarRegistry
    let depth: Int
    let isInsideHigherOrderSlot: Bool

    private var glyphSize: CGFloat {
        max(6.5, round((depth > 0 ? 6.8 : 7.6) * fontScale.scaleMultiplier))
    }

    private var tokenFontSize: CGFloat {
        depth > 0 ? 12.0 : 13.0
    }

    var body: some View {
        if depth >= 10 {
            Text(node.compactSummary)
                .font(EditorialFonts.scaledCode(tokenFontSize, weight: .medium, scale: fontScale))
                .foregroundStyle(palette.secondaryInk)
                .lineLimit(1)
        } else {
            nodeContent
        }
    }

    @ViewBuilder
    private var nodeContent: some View {
        switch node {
        case .typeVar(let name):
            HStack(spacing: 4.5) {
                GeckoVarGlyphView(
                    kind: registry.glyph(for: name),
                    size: glyphSize,
                    color: palette.ink
                )
                Text(name)
                    .font(EditorialFonts.scaledCode(tokenFontSize, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.horizontal, depth > 0 ? 7 : 8.5)
            .padding(.vertical, depth > 0 ? 3.5 : 4.5)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                    .fill(palette.elevatedSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                    .strokeBorder(
                        palette.structuralRule.opacity(palette.isHighContrast ? 0.95 : 0.78),
                        lineWidth: palette.isHighContrast ? 1.0 : 0.65
                    )
            )

        case .concrete(let name):
            Text(name)
                .font(EditorialFonts.scaledCode(tokenFontSize, weight: .medium, scale: fontScale))
                .foregroundStyle(palette.isHighContrast ? palette.ink : palette.secondaryInk)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, depth > 0 ? 7 : 8.5)
                .padding(.vertical, depth > 0 ? 3.5 : 4.5)
                .background(
                    RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                        .fill(palette.linen)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                        .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
                )

        case .hole:
            HStack(spacing: 4) {
                Image(systemName: "square.dashed")
                    .font(.system(size: max(10.5, round(11 * fontScale.scaleMultiplier)), weight: .semibold))
                    .foregroundStyle(palette.tintedSelectionInk)
                    .accessibilityHidden(true)
                Text("_")
                    .font(EditorialFonts.scaledCode(tokenFontSize, weight: .bold, scale: fontScale))
                    .foregroundStyle(palette.tintedSelectionInk)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                    .fill(palette.tintedSelectionFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                    .strokeBorder(
                        palette.tintedSelectionBorder,
                        style: StrokeStyle(lineWidth: 1.35, lineCap: .round, dash: [4, 3])
                    )
            )

        case .list(let element):
            architecturalCapsuleFrame(wrapperLabel: "[]", args: [element])

        case .container(let wrapper, let args):
            architecturalCapsuleFrame(wrapperLabel: wrapper, args: args)

        case .tuple(let elements):
            HStack(spacing: 4) {
                Text("(")
                    .font(EditorialFonts.scaledCode(tokenFontSize, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
                ForEach(Array(elements.enumerated()), id: \.offset) { idx, elem in
                    if idx > 0 {
                        Text(",")
                            .font(EditorialFonts.scaledCode(tokenFontSize - 1, weight: .medium, scale: fontScale))
                            .foregroundStyle(palette.mutedInk)
                    }
                    GeckoTypeNodeView(
                        node: elem,
                        registry: registry,
                        depth: depth + 1,
                        isInsideHigherOrderSlot: isInsideHigherOrderSlot
                    )
                }
                Text(")")
                    .font(EditorialFonts.scaledCode(tokenFontSize, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(depth.isMultiple(of: 2) ? palette.folio : palette.canvas)
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .strokeBorder(palette.structuralRule.opacity(0.70), lineWidth: 0.65)
            )

        case .function:
            // Recessed nested socket plate clearly denoting a higher-order function parameter `(a -> b)`
            let chain = node.curriedChain
            HStack(spacing: 5) {
                Text("λ")
                    .font(EditorialFonts.scaledCode(10.5, weight: .bold, scale: fontScale))
                    .foregroundStyle(palette.tintedSelectionInk)
                    .padding(.horizontal, 4.5)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                            .fill(palette.tintedSelectionFill)
                    )
                    .accessibilityHidden(true)

                ForEach(Array(chain.arguments.enumerated()), id: \.offset) { _, arg in
                    GeckoTypeNodeView(
                        node: arg,
                        registry: registry,
                        depth: depth + 1,
                        isInsideHigherOrderSlot: true
                    )
                    Image(systemName: "arrow.right")
                        .font(.system(size: max(9, round(9.5 * fontScale.scaleMultiplier)), weight: .semibold))
                        .foregroundStyle(palette.tintedSelectionInk.opacity(0.85))
                        .accessibilityHidden(true)
                }

                GeckoTypeNodeView(
                    node: chain.result,
                    registry: registry,
                    depth: depth + 1,
                    isInsideHigherOrderSlot: true
                )
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(palette.codeWell)
            )
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(palette.tintedSelectionFill.opacity(palette.isDark ? 0.55 : 0.65))
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .strokeBorder(
                        palette.tintedSelectionBorder,
                        lineWidth: palette.isHighContrast ? 1.25 : 0.9
                    )
            )
        }
    }

    /// Crisp architectural capsule frame (`f [ ● a ]`, `m [ ◆ b ]`, `Maybe [ Int ]`, `[] [ ● a ]`)
    /// showing values and nested functions living inside a functorial/monadic context.
    private func architecturalCapsuleFrame(wrapperLabel: String, args: [GeckoTypeNode]) -> some View {
        let outerFill: Color = depth.isMultiple(of: 2) ? palette.folio : palette.canvas
        let chamberFill: Color = depth.isMultiple(of: 2) ? palette.canvas : palette.folio

        return HStack(spacing: 5.5) {
            Text(wrapperLabel)
                .font(EditorialFonts.scaledCode(tokenFontSize, weight: .bold, scale: fontScale))
                .foregroundStyle(palette.ink)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.leading, 2)

            HStack(spacing: 4.5) {
                ForEach(Array(args.enumerated()), id: \.offset) { idx, arg in
                    if idx > 0 {
                        Text("·")
                            .font(EditorialFonts.scaledCode(11, weight: .bold, scale: fontScale))
                            .foregroundStyle(palette.mutedInk)
                            .accessibilityHidden(true)
                    }
                    GeckoTypeNodeView(
                        node: arg,
                        registry: registry,
                        depth: depth + 1,
                        isInsideHigherOrderSlot: isInsideHigherOrderSlot
                    )
                }
            }
            .padding(.horizontal, 5.5)
            .padding(.vertical, 3.5)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                    .fill(chamberFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: 0.5)
            )
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(outerFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(
                    palette.structuralRule.opacity(palette.isHighContrast ? 0.95 : 0.80),
                    lineWidth: palette.isHighContrast ? 1.1 : 0.75
                )
        )
    }
}


// MARK: - Isolated Active-Mode Leaves (Zero Typeclass Body Re-Evaluation on Tab Switch)

private struct TypeclassSidebarSearchBar: View {
    @Environment(AppStateStore.self) private var store
    @Binding var text: String
    let prompt: String

    var body: some View {
        StudioSidebarSearchField(
            text: $text,
            prompt: prompt,
            accessibilityIdentifier: "typeclass_sidebar_search_field",
            isActiveWorkspace: store.activeMode == .typeclass
        )
    }
}

/// Isolated zero-layout pre-warm observer gating off-main-thread `prewarmTypedHoles` and quiet
/// keep-alive mounting of `TypeclassHolesWorkspaceHost` strictly on `store.activeMode == .typeclass`
/// without causing `TypeclassDetailView.body` to observe `store.activeMode` or `store.selectedTypedHoleId`.
private struct TypeclassDetailPrewarmObserver: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    let isHolesActive: Bool
    let hasMountedGraph: Bool
    let hasMountedHoles: Bool
    let onMountGraph: () -> Void
    let onMountHoles: () -> Void

    var body: some View {
        let isTypeclassActive = store.activeMode == .typeclass
        let cacheKey = CurriculumRepository.typedHoleCacheKey(
            isHighContrast: palette.isHighContrast,
            fontScale: fontScale
        )
        let needsMountWarmup = !hasMountedHoles || !hasMountedGraph

        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .task(id: "\(isTypeclassActive)::\(isHolesActive)::\(cacheKey)::\(needsMountWarmup)") {
                guard isTypeclassActive else { return }

                let priorityHoleId = store.selectedTypedHoleId ?? repository.typeclassGraph.typedHoles.first?.id

                if isHolesActive {
                    await repository.prewarmTypedHoles(
                        isHighContrast: palette.isHighContrast,
                        fontScale: fontScale,
                        priorityHoleId: priorityHoleId
                    )
                    guard !Task.isCancelled else { return }
                    if !hasMountedGraph {
                        try? await Task.sleep(nanoseconds: 450_000_000)
                        guard !Task.isCancelled else { return }
                        onMountGraph()
                    }
                }
                // Strictly NEVER eagerly mount `TypedHolesWorkbenchView` or churn `preparedTypedHolesRevision`
                // while the user is interacting with the 120Hz Graph viewport (`!isHolesActive`).
                // Typed Holes mounts lazily on first switch with priority off-main-thread prewarm.
                _ = onMountHoles
            }
    }
}

#if DEBUG
// MARK: - Wave 24 `#if DEBUG` On-Device Benchmark Notification Hooks (ZERO Release Impact)

private struct TypeclassW24DebugBenchmarkObserver: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    let onEnsureGraphMounted: () -> Void
    let onEnsureHolesMounted: () -> Void

    @State private var studio = TypeclassStudioCoordinator.shared
    @State private var activeTask: Task<Void, Never>? = nil

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onReceive(NotificationCenter.default.publisher(for: Notification.Name("w24.typeclass.runPanZoomSweep"))) { _ in
                activeTask?.cancel()
                activeTask = Task { @MainActor in
                    onEnsureGraphMounted()
                    if store.typeclassSubmode != .graph {
                        var tx = Transaction()
                        tx.disablesAnimations = true
                        withTransaction(tx) {
                            store.typeclassSubmode = .graph
                        }
                    }

                    // Wait up to 3.0s for the GPU graph host to mount and attach
                    var waited = 0
                    while studio.debugRunPanZoomSweep == nil && waited < 60 {
                        try? await Task.sleep(nanoseconds: 50_000_000)
                        guard !Task.isCancelled else { return }
                        waited += 1
                    }

                    // Brief settle so initial layout & fit complete cleanly
                    try? await Task.sleep(nanoseconds: 150_000_000)
                    guard !Task.isCancelled else { return }

                    if let runner = studio.debugRunPanZoomSweep {
                        runner {
                            NotificationCenter.default.post(
                                name: Notification.Name("w24.typeclass.panZoomDone"),
                                object: nil,
                                userInfo: ["status": "PASS"]
                            )
                        }
                    } else {
                        NotificationCenter.default.post(
                            name: Notification.Name("w24.typeclass.panZoomDone"),
                            object: nil,
                            userInfo: ["status": "FAIL_NOT_MOUNTED"]
                        )
                    }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: Notification.Name("w24.typedholes.runAutoFollow"))) { _ in
                activeTask?.cancel()
                activeTask = Task { @MainActor in
                    onEnsureHolesMounted()
                    let holes = repository.typeclassGraph.typedHoles
                    guard let targetHole = holes.first(where: { $0.unificationSteps.count >= 4 }) ?? holes.first else {
                        NotificationCenter.default.post(
                            name: Notification.Name("w24.typedholes.autoFollowDone"),
                            object: nil,
                            userInfo: [
                                "stepsAdvanced": 0,
                                "initialOffsetY": 0.0,
                                "finalOffsetY": 0.0,
                                "offsetDeltaY": 0.0,
                                "autoScrolled": false
                            ]
                        )
                        return
                    }

                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        store.typeclassSubmode = .typedHoles
                        store.selectedTypedHoleId = targetHole.id
                        store.resetTypedHole(holeId: targetHole.id)
                        studio.showGhcHintByHole[targetHole.id] = true
                        studio.revealedStepsCountByHole[targetHole.id] = 1
                    }

                    await repository.prewarmTypedHoles(
                        isHighContrast: palette.isHighContrast,
                        fontScale: fontScale,
                        priorityHoleId: targetHole.id
                    )
                    guard !Task.isCancelled else { return }

                    // Wait up to 2.5s for the Typed Holes UIScrollView to resolve & lay out
                    var waited = 0
                    while studio.debugTypedHolesScrollView == nil && waited < 50 {
                        try? await Task.sleep(nanoseconds: 50_000_000)
                        guard !Task.isCancelled else { return }
                        waited += 1
                    }

                    try? await Task.sleep(nanoseconds: 220_000_000)
                    guard !Task.isCancelled else { return }

                    if let sv = studio.debugTypedHolesScrollView {
                        sv.setContentOffset(CGPoint(x: sv.contentOffset.x, y: -sv.adjustedContentInset.top), animated: false)
                    }
                    try? await Task.sleep(nanoseconds: 100_000_000)
                    guard !Task.isCancelled else { return }

                    let initialOffsetY = Double(studio.debugTypedHolesScrollView?.contentOffset.y ?? 0)
                    let totalSteps = targetHole.unificationSteps.count
                    var stepsAdvanced = 0

                    if totalSteps > 1 {
                        for nextStep in 2...totalSteps {
                            guard !Task.isCancelled else { return }
                            withAnimation(.easeOut(duration: 0.24)) {
                                studio.revealedStepsCountByHole[targetHole.id] = nextStep
                            }
                            stepsAdvanced += 1
                            try? await Task.sleep(nanoseconds: 320_000_000)
                        }
                    }

                    try? await Task.sleep(nanoseconds: 240_000_000)
                    guard !Task.isCancelled else { return }

                    let finalOffsetY = Double(studio.debugTypedHolesScrollView?.contentOffset.y ?? 0)
                    let deltaY = finalOffsetY - initialOffsetY

                    NotificationCenter.default.post(
                        name: Notification.Name("w24.typedholes.autoFollowDone"),
                        object: nil,
                        userInfo: [
                            "stepsAdvanced": stepsAdvanced,
                            "initialOffsetY": initialOffsetY,
                            "finalOffsetY": finalOffsetY,
                            "offsetDeltaY": deltaY,
                            "autoScrolled": finalOffsetY > initialOffsetY + 20.0
                        ]
                    )
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: Notification.Name("W24BenchmarkSwitchTypeclassSubmode"))) { note in
                let mode = (note.userInfo?["mode"] as? String)?.lowercased() ?? "graph"
                var tx = Transaction()
                tx.disablesAnimations = true
                if mode == "holes" || mode == "typedholes" {
                    onEnsureHolesMounted()
                    withTransaction(tx) {
                        store.typeclassSubmode = .typedHoles
                    }
                } else {
                    onEnsureGraphMounted()
                    withTransaction(tx) {
                        store.typeclassSubmode = .graph
                    }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: Notification.Name("W24BenchmarkAdvanceTypedHoleStep"))) { _ in
                onEnsureHolesMounted()
                let holes = repository.typeclassGraph.typedHoles
                let activeHole = store.selectedTypedHoleId.flatMap { repository.typedHole(id: $0) }
                    ?? holes.first(where: { $0.unificationSteps.count >= 4 })
                    ?? holes.first
                guard let hole = activeHole else { return }
                if store.typeclassSubmode != .typedHoles || store.selectedTypedHoleId != hole.id {
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        store.typeclassSubmode = .typedHoles
                        store.selectedTypedHoleId = hole.id
                    }
                }
                let total = max(hole.unificationSteps.count, 1)
                let current = min(max(studio.revealedStepsCountByHole[hole.id] ?? 1, 1), total)
                let next = current < total ? (current + 1) : 1
                withAnimation(.easeOut(duration: 0.24)) {
                    studio.revealedStepsCountByHole[hole.id] = next
                }
            }
            .onDisappear {
                activeTask?.cancel()
                activeTask = nil
            }
    }
}
#endif
