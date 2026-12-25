import CoreGraphics
import Foundation
import SwiftUI
import UIKit

// MARK: - Bounded World Bitmap Cache & Layer 2 Static World Renderer

/// Thread-safe bounded `NSCache` + pure UIKit `UIGraphicsImageRenderer` (`NSAttributedString.draw` + `CGContext`)
/// baking Layer 2 (static world graph) and Layer 3 (tightly-cropped selection overlay) into standard-sRGB 8-bit
/// GPU-backed `CGImage`s. Strictly ZERO per-frame CPU drawing during 120Hz pan or pinch-zoom!
final class TypeclassWorldBitmapCache: @unchecked Sendable {
    static let shared = TypeclassWorldBitmapCache()

    private let budgetLock = NSLock()
    private var isCompactBudgetActive: Bool = false
    private var memoryWarningObserver: NSObjectProtocol?

    private let staticCache: NSCache<NSString, TypeclassRenderedStaticBitmap> = {
        let c = NSCache<NSString, TypeclassRenderedStaticBitmap>()
        c.totalCostLimit = 44 * 1024 * 1024 // ~44 MB cap on Regular iPad (tightened to 12 MB on Compact iPhone)
        c.countLimit = 8
        return c
    }()

    private let overlayCache: NSCache<NSString, TypeclassRenderedOverlayBitmap> = {
        let c = NSCache<NSString, TypeclassRenderedOverlayBitmap>()
        c.totalCostLimit = 28 * 1024 * 1024 // ~28 MB cap on Regular iPad (tightened to 8 MB on Compact iPhone)
        c.countLimit = 16
        return c
    }()

    private init() {
        memoryWarningObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil,
            queue: nil
        ) { _ in
            TypeclassWorldBitmapCache.shared.evictAll()
            TypeclassCanvasRenderCache.shared.evictAll()
            TypeclassDraftingTileCache.shared.evictAll()
        }
    }

    deinit {
        if let memoryWarningObserver {
            NotificationCenter.default.removeObserver(memoryWarningObserver)
        }
    }

    func configureBudget(isCompact: Bool) {
        budgetLock.lock()
        let changed = (isCompactBudgetActive != isCompact)
        isCompactBudgetActive = isCompact
        budgetLock.unlock()
        guard changed else { return }

        if isCompact {
            staticCache.totalCostLimit = 12 * 1024 * 1024
            staticCache.countLimit = 4
            overlayCache.totalCostLimit = 8 * 1024 * 1024
            overlayCache.countLimit = 6
        } else {
            staticCache.totalCostLimit = 44 * 1024 * 1024
            staticCache.countLimit = 8
            overlayCache.totalCostLimit = 28 * 1024 * 1024
            overlayCache.countLimit = 16
        }
    }

    func evictAll() {
        staticCache.removeAllObjects()
        overlayCache.removeAllObjects()
    }

    /// Caps raster scale and maximum pixel dimensions per axis so Compact iPhone bitmaps stay crisp
    /// while cutting peak RSS/memory footprint dramatically vs. unconstrained 3.5× full-world textures.
    static func cappedRasterScale(
        requested: CGFloat,
        canvasSize: CGSize,
        isCompact: Bool
    ) -> CGFloat {
        let maxScale: CGFloat = isCompact ? 3.0 : 3.5
        let maxPixelDim: CGFloat = isCompact ? 1600.0 : 4096.0
        let safeRequested = requested.isFinite ? max(1.0, min(requested, maxScale)) : 2.0
        let longestSide = max(canvasSize.width, canvasSize.height, 1.0)
        let dimCap = max(1.0, maxPixelDim / longestSide)
        return max(1.0, min(safeRequested, dimCap))
    }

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
        progressSignature: String,
        rasterScale: CGFloat
    ) -> String {
        let scaleTag = Int((rasterScale * 100).rounded())
        return "\(staticGeometryKey)|\(paletteKey)|sel:\(hasSelection ? 1 : 0)|con:\(showConceptualEdges ? 1 : 0)|pg:\(progressSignature)|s:\(scaleTag)"
    }

    static func overlayKey(
        staticGeometryKey: String,
        paletteKey: String,
        selectedNodeId: String?,
        showConceptualEdges: Bool,
        reduceMotion: Bool,
        progressSignature: String,
        rasterScale: CGFloat
    ) -> String {
        let scaleTag = Int((rasterScale * 100).rounded())
        return "\(staticGeometryKey)|\(paletteKey)|id:\(selectedNodeId ?? "none")|con:\(showConceptualEdges ? 1 : 0)|rm:\(reduceMotion ? 1 : 0)|pg:\(progressSignature)|s:\(scaleTag)"
    }

    func staticWorldImage(
        key: String,
        canvasSize: CGSize,
        staticGeometry: TypeclassCanvasRenderCache.StaticWorldGeometry,
        palette: TypeclassBitmapPaletteSnapshot,
        hasSelection: Bool,
        showConceptualEdges: Bool,
        nodeProgressStates: [String: TypeclassNodeProgressState],
        rasterScale: CGFloat,
        isCompact: Bool = false
    ) -> CGImage? {
        if let hit = staticCache.object(forKey: key as NSString) {
            return hit.cgImage
        }
        let safeScale = Self.cappedRasterScale(requested: rasterScale, canvasSize: canvasSize, isCompact: isCompact)
        guard let cg = Self.renderStaticWorld(
            canvasSize: canvasSize,
            staticGeometry: staticGeometry,
            palette: palette,
            hasSelection: hasSelection,
            showConceptualEdges: showConceptualEdges,
            nodeProgressStates: nodeProgressStates,
            rasterScale: safeScale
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
        nodeProgressStates: [String: TypeclassNodeProgressState],
        palette: TypeclassBitmapPaletteSnapshot,
        rasterScale: CGFloat,
        isCompact: Bool = false
    ) -> TypeclassRenderedOverlayBitmap? {
        if let hit = overlayCache.object(forKey: key as NSString) {
            return hit
        }
        let safeScale = Self.cappedRasterScale(requested: rasterScale, canvasSize: canvasSize, isCompact: isCompact)
        guard let built = Self.renderSelectionOverlay(
            canvasSize: canvasSize,
            staticGeometry: staticGeometry,
            selectionOverlay: selectionOverlay,
            selectedNodeId: selectedNodeId,
            showConceptualEdges: showConceptualEdges,
            reduceMotion: reduceMotion,
            nodeProgressStates: nodeProgressStates,
            palette: palette,
            rasterScale: safeScale
        ) else {
            return nil
        }
        let cost = built.cgImage.bytesPerRow * built.cgImage.height
        overlayCache.setObject(built, forKey: key as NSString, cost: cost)
        return built
    }

    // MARK: - Layer 2 Renderer: Static World (Clusters + Base Edges + Neutral Node Cards)

    private static func renderStaticWorld(
        canvasSize: CGSize,
        staticGeometry: TypeclassCanvasRenderCache.StaticWorldGeometry,
        palette: TypeclassBitmapPaletteSnapshot,
        hasSelection: Bool,
        showConceptualEdges: Bool,
        nodeProgressStates: [String: TypeclassNodeProgressState],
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
                let progressState = nodeProgressStates[spec.id] ?? .notStarted
                cg.saveGState()
                cg.addPath(spec.cardPath.cgPath)
                cg.setFillColor(neutralFill)
                cg.fillPath()

                cg.addPath(spec.cardPath.cgPath)
                if progressState == .todayRelevant {
                    cg.setStrokeColor(palette.accent.cgColor(alphaMultiplier: palette.isDark ? 0.92 : 0.88))
                    cg.setLineWidth(1.75)
                } else {
                    cg.setStrokeColor(neutralStroke)
                    cg.setLineWidth(0.80)
                }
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

                drawNodeProgressIndicator(
                    state: progressState,
                    spec: spec,
                    isSelected: false,
                    hasLineageTag: false,
                    palette: palette,
                    in: cg
                )
            }
        }
        return image.cgImage
    }
}
