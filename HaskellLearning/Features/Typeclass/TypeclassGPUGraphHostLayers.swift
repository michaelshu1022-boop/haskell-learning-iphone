import QuartzCore
import SwiftUI
import UIKit

// MARK: - Layer 1 / 2 / 3 Sync & Zoom-Adaptive Rasterization (Zero Calls During Pan/Pinch!)

extension TypeclassGPUGraphHostView {
    func syncDraftingGridTilesIfNeeded() {
        let key = resolvedPalette.cacheKey
        guard key != lastGridPaletteKey else { return }

        if let cached = TypeclassDraftingTileCache.shared.cachedTiles(for: resolvedPalette) {
            lastGridPaletteKey = key
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            minorTileLayer.contents = cached.minorTileCG
            majorTileLayer.contents = cached.majorTileCG
            CATransaction.commit()
            return
        }

        // Cold tile miss: render strictly off-main-thread so first Graph entry has 0ms main-thread stall.
        let inkColor = UIColor(resolvedPalette.ink)
        asyncTileTask?.cancel()
        asyncTileTask = Task { [weak self] in
            let built = await Task.detached(priority: .userInitiated) {
                TypeclassDraftingTileCache.shared.tiles(paletteKey: key, inkColor: inkColor)
            }.value
            guard !Task.isCancelled, let self, self.resolvedPalette.cacheKey == key else { return }
            self.lastGridPaletteKey = key
            self.asyncTileTask = nil
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            self.minorTileLayer.contents = built.minorTileCG
            self.majorTileLayer.contents = built.majorTileCG
            CATransaction.commit()
        }
    }

    func syncDraftingGridTransform() {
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
    func syncBakedGraphLayersIfNeeded(rasterScale: CGFloat) {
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
        let currentProgressStates = nodeProgressStates
        let currentProgressSignature = progressSignature

        let staticGeomKey = "\(currentLayout.layoutKey)|\(currentFontScale.rawValue)"
        let sKey = TypeclassWorldBitmapCache.staticKey(
            staticGeometryKey: staticGeomKey,
            paletteKey: snapshot.cacheKey,
            hasSelection: hasSelection,
            showConceptualEdges: currentShowConceptual,
            progressSignature: currentProgressSignature,
            rasterScale: rasterScale
        )
        let oKey = TypeclassWorldBitmapCache.overlayKey(
            staticGeometryKey: staticGeomKey,
            paletteKey: snapshot.cacheKey,
            selectedNodeId: currentSelectedId,
            showConceptualEdges: currentShowConceptual,
            reduceMotion: currentReduceMotion,
            progressSignature: currentProgressSignature,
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
            applyCachedLayerBitmaps(
                cachedStatic: cachedStatic,
                staticKey: sKey,
                cachedOverlay: cachedOverlay,
                overlayKey: oKey,
                needsOverlay: needsOverlay,
                selectedNodeId: currentSelectedId,
                rasterScale: rasterScale
            )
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
        let compactMode = isCompactCanvasMode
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
                        nodeProgressStates: currentProgressStates,
                        rasterScale: rasterScale,
                        isCompact: compactMode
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
                        nodeProgressStates: currentProgressStates,
                        palette: snapshot,
                        rasterScale: rasterScale,
                        isCompact: compactMode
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
                  self.progressSignature == currentProgressSignature,
                  self.resolvedPalette.cacheKey == snapshot.cacheKey else { return }

            self.applyAsyncBakedLayers(
                staticImage: baked.0,
                staticKey: sKey,
                overlayImage: baked.1,
                overlayKey: oKey,
                rasterScale: rasterScale
            )
        }
    }

    private func applyCachedLayerBitmaps(
        cachedStatic: CGImage?,
        staticKey: String,
        cachedOverlay: TypeclassRenderedOverlayBitmap?,
        overlayKey: String,
        needsOverlay: Bool,
        selectedNodeId: String?,
        rasterScale: CGFloat
    ) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let cachedStatic {
            staticWorldLayer.contents = cachedStatic
            staticWorldLayer.contentsScale = rasterScale
            lastStaticRenderKey = staticKey
        }
        if needsOverlay {
            if selectedNodeId == nil {
                selectionOverlayLayer.contents = nil
                selectionOverlayLayer.isHidden = true
                lastOverlayRenderKey = overlayKey
            } else if let cachedOverlay {
                selectionOverlayLayer.frame = cachedOverlay.worldFrame
                selectionOverlayLayer.contents = cachedOverlay.cgImage
                selectionOverlayLayer.contentsScale = rasterScale
                selectionOverlayLayer.isHidden = false
                lastOverlayRenderKey = overlayKey
            }
        }
        CATransaction.commit()
    }

    private func applyAsyncBakedLayers(
        staticImage: CGImage?,
        staticKey: String,
        overlayImage: TypeclassRenderedOverlayBitmap?,
        overlayKey: String,
        rasterScale: CGFloat
    ) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let staticImage {
            staticWorldLayer.contents = staticImage
            staticWorldLayer.contentsScale = rasterScale
            lastStaticRenderKey = staticKey
        }
        if let overlayImage {
            selectionOverlayLayer.frame = overlayImage.worldFrame
            selectionOverlayLayer.contents = overlayImage.cgImage
            selectionOverlayLayer.contentsScale = rasterScale
            selectionOverlayLayer.isHidden = false
            lastOverlayRenderKey = overlayKey
        }
        CATransaction.commit()
    }

    /// Re-bakes crisp higher-DPI bitmaps asynchronously off-main-thread ONLY after pinch/zoom settles > 1.35×
    /// (and steps back to base tier when zoomed back <= 1.25× to keep RAM tight on A10X).
    func scheduleZoomAdaptiveRasterCheck(for settledScale: CGFloat) {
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
}
