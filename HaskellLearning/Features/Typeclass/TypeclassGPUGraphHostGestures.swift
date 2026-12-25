import QuartzCore
import SwiftUI
import UIKit

// MARK: - O(1) Tap Hit-Testing, UIScrollViewDelegate & Debug Benchmark Sweep

extension TypeclassGPUGraphHostView: UIScrollViewDelegate {
    @objc func handleTapGesture(_ recognizer: UITapGestureRecognizer) {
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

    func applyDebugSweepFrame(t: Double) {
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
