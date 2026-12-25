import SwiftUI
import UIKit

// MARK: - Shared Pure Camera Geometry Helpers

enum TypeclassCameraGeometry {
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

// MARK: - Graph Node Role & Imperative 120fps Camera Bridge (`TypeclassCameraState`)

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
