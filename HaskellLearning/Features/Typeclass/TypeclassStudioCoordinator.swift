import Observation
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
final class TypeclassSwitchController {
    private var clusterFilterTask: Task<Void, Never>?
    private var pendingClusterFilter: String?

    init() {}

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
struct TypeclassCrossfadeLayer<Content: View>: View {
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

/// Architectural cluster short labels for Typeclassopedia sidebar filters.
/// Strictly monochrome — no competing rainbow cluster hues.
enum TypeclassClusterStyle {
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

enum TypeclassSidebarMotion {
    /// Crisp pure-GPU press-down / release spring for sidebar rows.
    static let pressSpring: Animation = .spring(response: 0.18, dampingFraction: 0.82)

    /// Fluid per-row selection highlight, leading rail bloom, lineage pill & checkmark spring.
    static let selectionSpring: Animation = .spring(response: 0.28, dampingFraction: 0.84)

    /// Subtle editorial settle spring for cluster filter swaps and sub-tab cross-glides.
    static let filterSettleSpring: Animation = .spring(response: 0.26, dampingFraction: 0.88)
}
