import Observation
import QuartzCore
import SwiftUI
import UIKit

// MARK: - Cross-Column Typeclass Studio State (Scoped to Typeclass Module)

@MainActor
@Observable
final class TypeclassStudioCoordinator {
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

// MARK: - Persistent Compact iPhone Graph Navigation Memory (Survives Reader / Hackage Round-Trips)

public typealias TypeclassCompactCanvasTarget = CompactGraphCanvasTarget

/// Persists iPhone Compact graph state (Layer 2 fullscreen canvas, active cluster/spine target,
/// selected node, and external-module return breadcrumb) across tab switches and cross-module jumps
/// (Chapter Reader / Hackage / Patterns / Review) where `CompactRootWorkspaceView` recreates `TypeclassDetailView`.
@MainActor
@Observable
public final class TypeclassCompactNavigationMemory {
    public static let shared = TypeclassCompactNavigationMemory()

    /// `true` when iPhone Compact Layer 2 fullscreen cluster/spine canvas is presented; `false` for Layer 1 Today Map.
    public var isCanvasPresented: Bool = false

    /// Active Compact canvas target (`.spine` or `.cluster(clusterId)`).
    public var activeTarget: TypeclassCompactCanvasTarget = .spine

    /// Last selected Typeclass node ID inside the Compact graph studio.
    public var lastSelectedNodeId: String? = nil

    /// Set to `true` when jumping from the Typeclass Specimen Sheet into Chapter Reader, Hackage,
    /// FP Patterns, or Review so `RootShellView` can route back directly to the Graph tab with
    /// the active cluster and selected node preserved.
    public var pendingReturnFromExternalModule: Bool = false

    /// Optional concise label for a return pill/button in external modules (e.g. `"返回图谱 · Monad"`).
    public var returnContextTitle: String? = nil

    private init() {}

    public func recordExternalJump(
        selectedNodeId: String?,
        target: TypeclassCompactCanvasTarget,
        isCanvasPresented: Bool
    ) {
        self.isCanvasPresented = isCanvasPresented
        self.activeTarget = target
        if let selectedNodeId {
            self.lastSelectedNodeId = selectedNodeId
        }
        self.pendingReturnFromExternalModule = true
        self.returnContextTitle = selectedNodeId.map { "返回图谱 · \($0)" } ?? "返回图谱"
    }

    public func consumePendingReturn() {
        pendingReturnFromExternalModule = false
        returnContextTitle = nil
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
final class TypeclassCameraHUDState {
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

        StudioSearchTransitionGuard { onFocusTransitionChange in
            VStack(spacing: 0) {
                // Stationary fixed-height top chrome: never changes vertical height on submode toggle
                // so BOTH keep-alive sidebar `List`s experience 0.0pt frame jump and 0 UICollectionView relayout.
                sidebarTopChrome(
                    isGraphSubmode: isGraphSubmode,
                    isCompactLandscape: isCompactLandscape,
                    onFocusTransitionChange: onFocusTransitionChange
                )

                // Keep-alive sub-tab ZStack: both `代数图谱` and `Typed Holes` sidebar Lists stay
                // mounted permanently and glide purely on GPU (opacity + 4pt vertical settle, zero List teardown!).
                sidebarKeepAliveContent(isGraphSubmode: isGraphSubmode)
            }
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
            handleExternalClusterFilterChange(newFilter)
        }
    }

    private func sidebarTopChrome(
        isGraphSubmode: Bool,
        isCompactLandscape: Bool,
        onFocusTransitionChange: @escaping (Bool) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: isCompactLandscape ? 6 : 10) {
            TypeclassSidebarSearchBar(
                text: activeSearchBinding,
                prompt: isGraphSubmode
                    ? "找找 Functor、Monad 或模块…"
                    : "搜搜空洞类型或侦探线索…",
                onFocusTransitionChange: onFocusTransitionChange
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
    }

    private func sidebarKeepAliveContent(isGraphSubmode: Bool) -> some View {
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

    private func handleExternalClusterFilterChange(_ newFilter: String) {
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

    private func resetGraphFilters() {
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

            Button("清空再找", action: onReset)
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
                    title: "围巾袋熊正在铺开类型类地图",
                    message: "马上就能看到大家的亲戚关系啦～",
                    resetLabel: nil,
                    onReset: nil
                )
            }
        } else if groups.isEmpty {
            Section {
                typeclassSidebarLottieEmptyState(
                    title: CompanionVoice.emptySearchTitle(domain: "类型类地图"),
                    message: CompanionVoice.emptySearchSubtitle(hint: "说不定它躲在别的家族簇里哦！")
                ) {
                    resetGraphFilters()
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
                    title: "类型空洞题库还在路上",
                    message: "稍等片刻，侦探破案题马上送到～",
                    resetLabel: nil,
                    onReset: nil
                )
            }
        } else if items.isEmpty {
            Section {
                typeclassSidebarLottieEmptyState(
                    title: CompanionVoice.emptySearchTitle(domain: "空洞题库"),
                    message: CompanionVoice.emptySearchSubtitle(hint: "清空搜索词就能看到全部破案题～")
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
                StudioSidebarSectionHeader("类型侦探破案题", countText: "\(items.count)")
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

struct TypeclassZoomPercentReadout: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    let hud: TypeclassCameraHUDState
    var frameWidth: CGFloat = 44

    init(hud: TypeclassCameraHUDState, frameWidth: CGFloat = 44) {
        self.hud = hud
        self.frameWidth = frameWidth
    }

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
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.displayScale) private var displayScale

    // Keep-alive sub-tab mount flags: both `TypeclassGraphStageHost` (24-node algebra graph) and
    // `TypedHolesWorkbenchView` (20 Typed Holes) remain cleanly alive inside a single ZStack.
    // `TypedHolesWorkbenchView` quietly pre-warms ~450ms after Typeclass activates so even the
    // very FIRST tap to `Typed Holes` glides at 120fps with zero mount hitch and zero Lottie flash.
    @State private var hasMountedGraph: Bool = false
    @State private var hasMountedHoles: Bool = false
    @State private var hasPrewarmedGecko: Bool = false
    @State private var stageWidth: CGFloat = 0
    @State private var compactNavMemory = TypeclassCompactNavigationMemory.shared

    public init() {}

    private var showFullscreenGraphCanvasBinding: Binding<Bool> {
        Binding(
            get: { compactNavMemory.isCanvasPresented },
            set: { newValue in
                if compactNavMemory.isCanvasPresented != newValue {
                    compactNavMemory.isCanvasPresented = newValue
                }
            }
        )
    }

    public var body: some View {
        let isGraphActive = store.typeclassSubmode == .graph
        let isHolesActive = store.typeclassSubmode == .typedHoles
        let shouldMountGraph = hasMountedGraph || isGraphActive
        let shouldMountHoles = hasMountedHoles || isHolesActive
        let isCompactLandscape = verticalSizeClass == .compact
        let isCompactPhone = (horizontalSizeClass == .compact) || isCompactLandscape
        let isCompactMobile = isCompactPhone || (stageWidth > 0 && stageWidth < 600)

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
                detailWorkspaceContent(
                    isCompactMobile: isCompactMobile,
                    isCompactLandscape: isCompactLandscape,
                    isGraphActive: isGraphActive,
                    isHolesActive: isHolesActive,
                    shouldMountGraph: shouldMountGraph,
                    shouldMountHoles: shouldMountHoles
                )
            }
            .background {
                detailBackgroundObservers(isHolesActive: isHolesActive)
            }
            .toolbar {
                TypeclassDetailToolbarContent()
            }
        .onAppear {
            TypeclassGraphMemoryManager.configureCompactBudget(isCompactMobile)
            syncInitialSelections(isCompactMobile: isCompactMobile)
            if store.debugOpenTypeclassSheet && store.typeclassSubmode != .graph {
                store.typeclassSubmode = .graph
            }
            if store.typeclassFocusRequest != nil {
                mountSubmodeWithoutAnimation(.graph)
            }
            recordMountedSubmode(store.typeclassSubmode)
            scheduleBackgroundPrewarmIfNeeded(isCompactMobile: isCompactMobile)
            if isCompactMobile && store.typeclassSubmode == .graph && !compactNavMemory.isCanvasPresented {
                TypeclassGPUGraphPrewarmer.shared.prewarmCompactForPhone(
                    store: store,
                    repository: repository,
                    target: compactNavMemory.activeTarget,
                    stageWidth: stageWidth,
                    isHighContrast: colorSchemeContrast == .increased,
                    displayScale: displayScale
                )
            }
        }
        .onDisappear {
            let isCompactNow = (horizontalSizeClass == .compact)
                || (verticalSizeClass == .compact)
                || (stageWidth > 0 && stageWidth < 600)
            if isCompactNow {
                TypeclassGPUGraphPrewarmer.shared.cancel()
                TypeclassGraphMemoryManager.evictCompactCaches()
            }
        }
        .onChange(of: store.typeclassSubmode) { _, newMode in
            recordMountedSubmode(newMode)
        }
        .onChange(of: store.typeclassFocusRequest?.id) { _, newId in
            if newId != nil {
                mountSubmodeWithoutAnimation(.graph)
            }
        }
    }

    @ViewBuilder
    private func detailWorkspaceContent(
        isCompactMobile: Bool,
        isCompactLandscape: Bool,
        isGraphActive: Bool,
        isHolesActive: Bool,
        shouldMountGraph: Bool,
        shouldMountHoles: Bool
    ) -> some View {
        // On compact landscape fullscreen canvas, hide the tall submode top strip so the GPU graph gets
        // full landscape height; a slim 34pt top pill bar provides 1-tap "返回列表" & "Typed Holes".
        let hideCompactSubmodeBar = isCompactLandscape && isGraphActive && compactNavMemory.isCanvasPresented

        VStack(spacing: 0) {
            if isCompactMobile && !hideCompactSubmodeBar {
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
                            isGraphActive: isGraphActive,
                            showFullscreenGraphCanvas: showFullscreenGraphCanvasBinding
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

    @ViewBuilder
    private func detailBackgroundObservers(isHolesActive: Bool) -> some View {
        TypeclassDetailPrewarmObserver(
            isHolesActive: isHolesActive,
            hasMountedGraph: hasMountedGraph,
            hasMountedHoles: hasMountedHoles,
            onMountGraph: {
                mountSubmodeWithoutAnimation(.graph)
            },
            onMountHoles: {
                mountSubmodeWithoutAnimation(.typedHoles)
            }
        )
        #if DEBUG
        TypeclassW24DebugBenchmarkObserver(
            onEnsureGraphMounted: {
                mountSubmodeWithoutAnimation(.graph)
                compactNavMemory.isCanvasPresented = true
            },
            onEnsureHolesMounted: {
                mountSubmodeWithoutAnimation(.typedHoles)
            }
        )
        #endif
    }

    private func mountSubmodeWithoutAnimation(_ mode: TypeclassSubmode) {
        switch mode {
        case .graph:
            guard !hasMountedGraph else { return }
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                hasMountedGraph = true
            }
        case .typedHoles:
            guard !hasMountedHoles else { return }
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                hasMountedHoles = true
            }
        }
    }

    private func scheduleBackgroundPrewarmIfNeeded(isCompactMobile: Bool) {
        let dataset = repository.typeclassGraph
        guard !hasPrewarmedGecko && !dataset.nodes.isEmpty else { return }
        hasPrewarmedGecko = true
        if isCompactMobile {
            // On iPhone Compact, avoid allocating iPad-only 28-node "ALL" layouts & 28 selection
            // overlay batches; warm ONLY lightweight Gecko type signature parser off-main-thread.
            Task.detached(priority: .background) {
                try? await Task.sleep(nanoseconds: 1_200_000_000)
                guard !Task.isCancelled else { return }
                GeckoTypeSignatureParser.prewarm(dataset: dataset)
            }
            return
        }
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

    private func syncInitialSelections(isCompactMobile: Bool) {
        let dataset = repository.typeclassGraph
        let restoredNodeId: String? = {
            guard isCompactMobile,
                  store.typeclassFocusRequest == nil,
                  let saved = compactNavMemory.lastSelectedNodeId,
                  repository.typeclassNode(id: saved) != nil else {
                return nil
            }
            return saved
        }()
        let needsRestore = (restoredNodeId != nil && store.selectedTypeclassId != restoredNodeId)
        let needsTC = store.selectedTypeclassId == nil
        let needsHole = store.selectedTypedHoleId == nil
        guard needsRestore || needsTC || needsHole else { return }
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            if let restoredNodeId, needsRestore {
                store.selectedTypeclassId = restoredNodeId
            } else if needsTC {
                store.selectedTypeclassId = repository.typeclassNode(id: "Monad")?.id ?? dataset.nodes.first?.id
            }
            if needsHole {
                store.selectedTypedHoleId = dataset.typedHoles.first?.id
            }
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
                Label("去图谱看 \(relatedTC)", systemImage: "point.3.connected.trianglepath.dotted")
            }
            .accessibilityLabel("切换到类型类图谱并定位 \(relatedTC)")
        }
    }
}

/// Isolated keep-alive host for the 120fps Spatial Graph Canvas, floating specimen dock, and monograph sheet.
/// Strictly NEVER observes `store.selectedTypeclassId`, `camera.scale`, or `camera.offset` inside `body`,
/// so tapping any sidebar node or gliding the 120Hz camera triggers ZERO host or dock re-evaluations.
struct TypeclassGraphStageHost: View {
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

    @State private var studio = TypeclassStudioCoordinator.shared
    @State private var compactNavMemory = TypeclassCompactNavigationMemory.shared
    @State private var camera = TypeclassCameraState()
    @State private var directFocusOwnerId = UUID()

    private static let sheetMediumDetent: PresentationDetent = .fraction(0.64)

    // Full-bleed graph camera & spatial sheet state
    @State private var showConceptualEdges: Bool = true
    @State private var wasRegularCanvasVisible: Bool = false
    @State private var lastHandledFocusToken: Int = 0
    @State private var presentedSheet: TypeclassSheetDestination? = nil
    @State private var sheetDetent: PresentationDetent = TypeclassGraphStageHost.sheetMediumDetent
    @State private var asyncLayoutByKey: [String: PrecomputedTypeclassLayout] = [:]

    // Zero-latency single-tap selection + double-tap sheet open tracking (non-observable scratch)
    @State private var tapTracker = TypeclassNodeTapTracker()

    private var compactCanvasTarget: CompactGraphCanvasTarget {
        get { compactNavMemory.activeTarget }
        nonmutating set { compactNavMemory.activeTarget = newValue }
    }

    // MARK: - O(1) Derived Lookups (Zero Main-Thread Layout or DFS)

    private var dataset: TypeclassGraphDataset {
        repository.typeclassGraph
    }

    /// Unified Compact layout routing (Steps 2 & 4):
    /// iPhone portrait/landscape OR iPad narrow Split View / Slide Over `< 600pt` automatically uses
    /// phone-width single-cluster / effect-spine layouts (`compact::...`), while iPad Regular `>= 600pt`
    /// preserves the full 28-node 5-cluster spatial DAG.
    private var useCompactGraphLayout: Bool {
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
    private var resolvedLayout: PrecomputedTypeclassLayout? {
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

    // MARK: - Full-Bleed Architectural Graph Stage

    @ViewBuilder
    private func graphStudioStage(
        isGraphActive: Bool,
        nodeProgressStates: [String: TypeclassNodeProgressState],
        progressSignature: String
    ) -> some View {
        if dataset.nodes.isEmpty {
            ContentUnavailableView(
                "正在铺开 Typeclassopedia 地图",
                systemImage: "point.3.connected.trianglepath.dotted",
                description: Text("核心类型类节点与亲戚关系马上就绪～")
            )
        } else if useCompactGraphLayout && !showFullscreenGraphCanvas {
            // Layer 1 Compact Default (Plan §2.2): 「今日地图」
            TypeclassCompactCuratedNodesView(
                dataset: dataset,
                nodeProgressStates: nodeProgressStates,
                onSelectNodeAndOpenSheet: { nodeId in
                    selectNode(nodeId, focusOnCanvas: false, forceCenter: false)
                    openDetailSheet()
                },
                onOpenClusterCanvas: { clusterId, focusNodeId in
                    openCompactClusterCanvas(clusterId: clusterId, focusNodeId: focusNodeId)
                },
                onOpenSpineCanvas: {
                    openCompactSpineCanvas()
                },
                onSwitchToTypedHoles: {
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        store.typeclassSubmode = .typedHoles
                    }
                }
            )
        } else if let layout = resolvedLayout {
            let isSheetOpen = presentedSheet != nil
            let isCompactLandscape = verticalSizeClass == .compact

            if useCompactGraphLayout && isCompactLandscape {
                // Layer 2 Compact Landscape Cluster / Spine Canvas:
                // Clean VStack keeps top switcher+camera bar above canvas and slim specimen card below
                // so the canvas itself has 0 overlapping chrome and fits horizontally with zero clipping.
                VStack(spacing: 0) {
                    if !isSheetOpen {
                        VStack(spacing: 0) {
                            HStack(spacing: 6) {
                                TypeclassCompactClusterSwitcherBar(
                                    dataset: dataset,
                                    activeTarget: compactCanvasTarget,
                                    slimLandscape: true,
                                    onBackToTodayMap: {
                                        exitFullscreenGraphCanvas()
                                    },
                                    onSelectTarget: { nextTarget in
                                        selectCompactCanvasTarget(nextTarget)
                                    }
                                )

                                TypeclassCompactCanvasTopPill(
                                    title: "Holes",
                                    systemImage: "questionmark.square.dashed",
                                    isAccent: true,
                                    slim: true,
                                    accessibilityIdentifier: "typeclass_landscape_switch_holes"
                                ) {
                                    var tx = Transaction()
                                    tx.disablesAnimations = true
                                    withTransaction(tx) {
                                        store.typeclassSubmode = .typedHoles
                                    }
                                }

                                TypeclassCompactMobileCameraBar(
                                    layout: layout,
                                    camera: camera,
                                    showConceptualEdges: $showConceptualEdges,
                                    slimLandscape: true
                                )
                            }
                            .padding(.trailing, 10)
                            .background(palette.canvas)

                            HairlineDivider()
                        }
                    }

                    TypeclassGraphStageView(
                        layout: layout,
                        camera: camera,
                        showConceptualEdges: showConceptualEdges,
                        isGraphActive: isGraphActive,
                        nodeProgressStates: nodeProgressStates,
                        progressSignature: progressSignature,
                        onTapNode: { nodeId in
                            handleNodeTap(nodeId)
                        }
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    if !isSheetOpen {
                        TypeclassCompactMobileSpecimenCard(
                            isSheetOpen: isSheetOpen,
                            slimLandscape: true,
                            onOpenDetailSheet: { openDetailSheet() }
                        )
                        .padding(.horizontal, 12)
                        .padding(.top, 5)
                        .padding(.bottom, 6)
                        .background(palette.canvas)
                        .overlay(alignment: .top) {
                            HairlineDivider()
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if useCompactGraphLayout {
                // Layer 2 Compact Portrait / Narrow iPad Split View (< 600pt) Cluster / Spine Canvas:
                // Clean VStack puts switcher bar above canvas and tactile camera + specimen dock below
                // so the canvas centers truly in its exact frame with zero duplicate inset and zero clipping.
                VStack(spacing: 0) {
                    if !isSheetOpen {
                        VStack(spacing: 0) {
                            TypeclassCompactClusterSwitcherBar(
                                dataset: dataset,
                                activeTarget: compactCanvasTarget,
                                slimLandscape: false,
                                onBackToTodayMap: {
                                    exitFullscreenGraphCanvas()
                                },
                                onSelectTarget: { nextTarget in
                                    selectCompactCanvasTarget(nextTarget)
                                }
                            )

                            HairlineDivider()
                        }
                    }

                    TypeclassGraphStageView(
                        layout: layout,
                        camera: camera,
                        showConceptualEdges: showConceptualEdges,
                        isGraphActive: isGraphActive,
                        nodeProgressStates: nodeProgressStates,
                        progressSignature: progressSignature,
                        onTapNode: { nodeId in
                            handleNodeTap(nodeId)
                        }
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    if !isSheetOpen {
                        VStack(spacing: 8) {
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
                        .padding(.top, 8)
                        .padding(.bottom, 12)
                        .background(palette.canvas)
                        .overlay(alignment: .top) {
                            HairlineDivider()
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                // Regular iPad Full-Bleed 28-Node 5-Cluster Spatial DAG (100% preserved)
                // + Step 4 top floating 5-cluster quick chips synced with sidebar filter
                ZStack {
                    TypeclassGraphStageView(
                        layout: layout,
                        camera: camera,
                        showConceptualEdges: showConceptualEdges,
                        isGraphActive: isGraphActive,
                        nodeProgressStates: nodeProgressStates,
                        progressSignature: progressSignature,
                        onTapNode: { nodeId in
                            handleNodeTap(nodeId)
                        }
                    )
                    .ignoresSafeArea(edges: .bottom)

                    // Top floating 5-Cluster Quick Chip Bar (`全部 28` + 5 clusters)
                    VStack {
                        TypeclassRegularClusterChipBar(
                            dataset: dataset,
                            selectedClusterFilter: studio.selectedClusterFilter,
                            onSelectCluster: { newFilter in
                                selectRegularClusterFilter(newFilter)
                            }
                        )
                        .padding(.horizontal, 16)
                        .padding(.top, 10)
                        .frame(maxWidth: .infinity, alignment: .center)

                        Spacer(minLength: 0)
                    }
                    .opacity(isSheetOpen ? 0 : 1)
                    .allowsHitTesting(!isSheetOpen)
                    .accessibilityHidden(isSheetOpen)
                    .animation(
                        EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion),
                        value: isSheetOpen
                    )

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
            }
        } else {
            // Cold layout computing off-main-thread (< 8ms); zero main-thread block on early cold tap
            Color.clear
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func exitFullscreenGraphCanvas() {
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

    private func openCompactClusterCanvas(clusterId: String, focusNodeId: String?) {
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

    private func openCompactSpineCanvas() {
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

    private func selectCompactCanvasTarget(_ nextTarget: CompactGraphCanvasTarget) {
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

    private func selectRegularClusterFilter(_ newFilter: String) {
        guard studio.selectedClusterFilter != newFilter else { return }
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            studio.selectedClusterFilter = newFilter
        }
    }

    private func viewNodeInClusterCanvas(_ node: TypeclassNode) {
        dismissStudioKeyboard()
        presentedSheet = nil
        if useCompactGraphLayout {
            openCompactClusterCanvas(clusterId: node.cluster, focusNodeId: node.id)
        } else {
            selectNode(node.id, focusOnCanvas: true, forceCenter: true)
        }
    }

    private func jumpToCrossClusterNeighbor(_ neighbor: TypeclassNode) {
        if useCompactGraphLayout {
            dismissStudioKeyboard()
            presentedSheet = nil
            openCompactClusterCanvas(clusterId: neighbor.cluster, focusNodeId: neighbor.id)
        } else {
            selectNode(neighbor.id, focusOnCanvas: true, forceCenter: true)
        }
    }

    private func consumeStoreTypeclassFocusRequestIfNeeded() {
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
            if useCompactGraphLayout {
                compactNavMemory.lastSelectedNodeId = id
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

// MARK: - Isolated Active-Mode Leaves (Zero Typeclass Body Re-Evaluation on Tab Switch)

private struct TypeclassSidebarSearchBar: View {
    @Environment(AppStateStore.self) private var store
    @Binding var text: String
    let prompt: String
    let onFocusTransitionChange: ((Bool) -> Void)?

    var body: some View {
        StudioSidebarSearchField(
            text: $text,
            prompt: prompt,
            accessibilityIdentifier: "typeclass_sidebar_search_field",
            isActiveWorkspace: store.activeMode == .typeclass,
            onFocusTransitionChange: onFocusTransitionChange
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
