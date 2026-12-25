import QuartzCore
import SwiftUI
import UIKit

// MARK: - ScrollView Geometry, Bounds Math & Imperative 120Hz Camera Actions

extension TypeclassGPUGraphHostView {
    private func minZoom(for size: CGSize) -> CGFloat {
        let fit = TypeclassCameraGeometry.computeFitScale(
            for: size,
            canvasSize: layout.canvasSize,
            safeAreaInsets: currentSafeAreaInsets,
            isCompactCanvasMode: isCompactCanvasMode
        )
        if isCompactCanvasMode {
            // Never clamp minimumZoomScale above true fit scale on tight iPhone landscape viewports!
            return min(0.25, max(0.12, fit * 0.85))
        }
        return min(TypeclassCameraGeometry.minZoomLimit, max(0.18, fit * 0.85))
    }

    func updateScrollViewMetrics(for viewport: CGSize) {
        let compactMode = isCompactCanvasMode
        let m = TypeclassCameraGeometry.dockMetrics(
            for: viewport,
            safeAreaInsets: currentSafeAreaInsets,
            isCompactCanvasMode: compactMode
        )
        let minVisibleX = min(max(120, viewport.width * 0.28), 240)
        let minVisibleTop = max(compactMode ? 48 : 90, m.topInset + (compactMode ? 28 : 64))
        let minVisibleBottom = max(compactMode ? 48 : 90, m.bottomInset + (compactMode ? 28 : 54))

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

    func clampedContentOffset(_ proposed: CGPoint, scale targetScale: CGFloat, viewport size: CGSize) -> CGPoint {
        guard size.width > 40, size.height > 40 else { return proposed }
        let compactMode = isCompactCanvasMode
        let safeInsets = currentSafeAreaInsets
        let scaledW = layout.canvasSize.width * targetScale
        let scaledH = layout.canvasSize.height * targetScale
        let m = TypeclassCameraGeometry.dockMetrics(
            for: size,
            safeAreaInsets: safeInsets,
            isCompactCanvasMode: compactMode
        )

        let minVisibleX = min(max(120, size.width * 0.28), 240)
        let minVisibleTop = max(compactMode ? 48 : 90, m.topInset + (compactMode ? 28 : 64))
        let minVisibleBottom = max(compactMode ? 48 : 90, m.bottomInset + (compactMode ? 28 : 54))

        var minOffX = minVisibleX - size.width
        var maxOffX = scaledW - minVisibleX
        if minOffX > maxOffX {
            let centerOffX = scaledW * 0.5 - TypeclassCameraGeometry.usableCenter(
                for: size,
                safeAreaInsets: safeInsets,
                isCompactCanvasMode: compactMode
            ).x
            minOffX = centerOffX
            maxOffX = centerOffX
        }

        var minOffY = minVisibleBottom - size.height
        var maxOffY = scaledH - minVisibleTop
        if minOffY > maxOffY {
            let centerOffY = scaledH * 0.5 - TypeclassCameraGeometry.usableCenter(
                for: size,
                safeAreaInsets: safeInsets,
                isCompactCanvasMode: compactMode
            ).y
            minOffY = centerOffY
            maxOffY = centerOffY
        }

        return CGPoint(
            x: min(max(proposed.x, minOffX), maxOffX),
            y: min(max(proposed.y, minOffY), maxOffY)
        )
    }

    // MARK: - Imperative 120Hz Camera Actions (`fitToScreen`, `zoomBy`, `focusNode`, `nudgeCameraIfNodeClipped`)

    func notifyZoomHUD(for targetScale: CGFloat, immediate: Bool = false) {
        guard targetScale.isFinite else { return }
        let clamped = min(max(targetScale, 0.12), 3.0)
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

    func applyCameraImmediately(scale: CGFloat, contentOffset: CGPoint, updateHUD: Bool = true) {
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

    func ensureDisplayLinkRunning() {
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

    func cancelCameraAnimation() {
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
        // Reset manual transform flag so subsequent minor dock height settles or orientation
        // changes preserve the full-fit panorama instead of drifting into edge clipping.
        userHasManuallyTransformed = false
        fitToViewport(bounds.size, animated: animated)
    }

    /// True Full-Fit Initial Camera:
    /// - For Compact cluster / spine layouts (`layout.layoutKey.hasPrefix("compact::")`), ALWAYS fits the
    ///   entire cluster/spine cleanly inside the unobscured safe-area viewport (both Portrait & Landscape)
    ///   so bottom rows (`MonadFix`) and landscape top rows (`Functor`, `Eq`) are NEVER clipped!
    /// - On Regular iPad (`>= 600pt`), fits the full 28-node 5-cluster spatial DAG inside the usable viewport.
    func applyInitialCamera(for size: CGSize, animated: Bool) {
        fitToViewport(size, animated: animated)
    }

    func fitToViewport(_ size: CGSize, animated: Bool) {
        let compactMode = isCompactCanvasMode
        let safeInsets = currentSafeAreaInsets
        updateScrollViewMetrics(for: size)
        let s = TypeclassCameraGeometry.computeFitScale(
            for: size,
            canvasSize: layout.canvasSize,
            safeAreaInsets: safeInsets,
            isCompactCanvasMode: compactMode
        )
        let center = TypeclassCameraGeometry.usableCenter(
            for: size,
            safeAreaInsets: safeInsets,
            isCompactCanvasMode: compactMode
        )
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
        let anchor = TypeclassCameraGeometry.usableCenter(
            for: viewport,
            safeAreaInsets: currentSafeAreaInsets,
            isCompactCanvasMode: isCompactCanvasMode
        )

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

        let compactMode = isCompactCanvasMode
        let safeInsets = currentSafeAreaInsets
        let currentScale = max(scrollView.zoomScale, 0.001)
        let currentOffset = scrollView.contentOffset
        let fitScale = TypeclassCameraGeometry.computeFitScale(
            for: viewport,
            canvasSize: layout.canvasSize,
            safeAreaInsets: safeInsets,
            isCompactCanvasMode: compactMode
        )

        if !forceCenter && !isDetailSheetOpen {
            let safeRect = dockSafeRect(
                for: viewport,
                extraHorizontalInset: compactMode ? 8 : 20,
                extraTopInset: compactMode ? 8 : 18,
                extraBottomInset: compactMode ? 8 : 22
            )
            let nodeRect = nodeScreenRect(for: target, scale: currentScale, contentOffset: currentOffset)
            if safeRect.contains(nodeRect) && currentScale >= max(fitScale * 0.90, 0.54) {
                return
            }
        }

        userHasManuallyTransformed = true
        let focusScale = resolvedFocusScale(
            currentScale: currentScale,
            fitScale: fitScale,
            forceCenter: forceCenter,
            isCompactCanvasMode: compactMode
        )

        let usableCenterPt = TypeclassCameraGeometry.usableCenter(
            for: viewport,
            safeAreaInsets: safeInsets,
            isCompactCanvasMode: compactMode
        )
        let destX = usableCenterPt.x
        let destY: CGFloat = isDetailSheetOpen
            ? viewport.height * 0.22
            : usableCenterPt.y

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

    private func dockSafeRect(
        for viewport: CGSize,
        extraHorizontalInset: CGFloat,
        extraTopInset: CGFloat,
        extraBottomInset: CGFloat
    ) -> CGRect {
        let m = TypeclassCameraGeometry.dockMetrics(
            for: viewport,
            safeAreaInsets: currentSafeAreaInsets,
            isCompactCanvasMode: isCompactCanvasMode
        )
        return CGRect(
            x: m.leadingInset + extraHorizontalInset,
            y: m.topInset + extraTopInset,
            width: max(40, viewport.width - m.leadingInset - m.trailingInset - extraHorizontalInset * 2),
            height: max(40, viewport.height - m.topInset - m.bottomInset - extraTopInset - extraBottomInset)
        )
    }

    private func nodeScreenRect(
        for item: PrecomputedTypeclassNode,
        scale: CGFloat,
        contentOffset: CGPoint
    ) -> CGRect {
        CGRect(
            x: item.rect.minX * scale - contentOffset.x,
            y: item.rect.minY * scale - contentOffset.y,
            width: item.rect.width * scale,
            height: item.rect.height * scale
        )
    }

    private func resolvedFocusScale(
        currentScale: CGFloat,
        fitScale: CGFloat,
        forceCenter: Bool,
        isCompactCanvasMode: Bool
    ) -> CGFloat {
        if isCompactCanvasMode {
            if forceCenter || isDetailSheetOpen {
                return min(max(max(currentScale, fitScale * 1.08), 0.94), 1.16)
            }
            return min(max(currentScale, fitScale), 1.04)
        }
        if forceCenter || isDetailSheetOpen {
            return min(max(max(currentScale, fitScale * 1.22), 0.94), 1.32)
        }
        if currentScale >= max(fitScale * 0.92, 0.68) {
            return currentScale
        }
        return min(max(fitScale * 1.08, 0.86), 1.12)
    }

    func nudgeCameraIfNodeClipped(_ item: PrecomputedTypeclassNode) {
        let viewport = bounds.size
        guard viewport.width > 40, viewport.height > 40 else { return }
        let s = max(scrollView.zoomScale, 0.001)
        let safeRect = dockSafeRect(
            for: viewport,
            extraHorizontalInset: 24,
            extraTopInset: 20,
            extraBottomInset: 28
        )
        let nodeRect = nodeScreenRect(for: item, scale: s, contentOffset: scrollView.contentOffset)
        var screenDx: CGFloat = 0
        var screenDy: CGFloat = 0
        if nodeRect.minX < safeRect.minX {
            screenDx = safeRect.minX - nodeRect.minX
        } else if nodeRect.maxX > safeRect.maxX {
            screenDx = safeRect.maxX - nodeRect.maxX
        }
        if nodeRect.minY < safeRect.minY {
            screenDy = safeRect.minY - nodeRect.minY
        } else if nodeRect.maxY > safeRect.maxY {
            screenDy = safeRect.maxY - nodeRect.maxY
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
}
