import CoreGraphics
import SwiftUI
import UIKit

// MARK: - Layer 3 Renderer: Tightly-Cropped Active Selection Overlay (Lineage Beams + Active Cards)

extension TypeclassWorldBitmapCache {
    static func renderSelectionOverlay(
        canvasSize: CGSize,
        staticGeometry: TypeclassCanvasRenderCache.StaticWorldGeometry,
        selectionOverlay: TypeclassCanvasRenderCache.SelectionOverlayBatch,
        selectedNodeId: String?,
        showConceptualEdges: Bool,
        reduceMotion: Bool,
        nodeProgressStates: [String: TypeclassNodeProgressState],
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
                let progressState = nodeProgressStates[spec.id] ?? .notStarted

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
                    let rimColor: CGColor = (progressState == .todayRelevant)
                        ? palette.accentForeground.cgColor(alphaMultiplier: 0.72)
                        : (palette.isDark
                            ? UIColor.white.withAlphaComponent(0.24).cgColor
                            : palette.accentDeep.cgColor(alphaMultiplier: 0.35))
                    cg.setStrokeColor(rimColor)
                    cg.setLineWidth(progressState == .todayRelevant ? 1.75 : 1.2)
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

                    drawNodeProgressIndicator(
                        state: progressState,
                        spec: spec,
                        isSelected: true,
                        hasLineageTag: false,
                        palette: palette,
                        in: cg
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
                    cg.setStrokeColor(palette.accent.cgColor(alphaMultiplier: palette.isDark ? 0.86 : 0.82))
                    cg.setLineWidth(progressState == .todayRelevant ? 1.75 : 1.45)
                    cg.strokePath()

                    cg.addPath(spec.notchPath.cgPath)
                    cg.setFillColor(palette.accent.cgColor())
                    cg.fillPath()

                case .descendant:
                    cg.addPath(spec.cardPath.cgPath)
                    cg.setFillColor(palette.jadeTint.cgColor(alphaMultiplier: palette.isDark ? 0.52 : 0.45))
                    cg.fillPath()

                    cg.addPath(spec.cardPath.cgPath)
                    if progressState == .todayRelevant {
                        cg.setStrokeColor(palette.accent.cgColor(alphaMultiplier: palette.isDark ? 0.92 : 0.88))
                        cg.setLineWidth(1.75)
                    } else {
                        cg.setStrokeColor(palette.jade.cgColor(alphaMultiplier: palette.isDark ? 0.76 : 0.70))
                        cg.setLineWidth(1.35)
                    }
                    cg.strokePath()

                    cg.addPath(spec.notchPath.cgPath)
                    cg.setFillColor(palette.jade.cgColor())
                    cg.fillPath()

                case .companion:
                    cg.addPath(spec.cardPath.cgPath)
                    if progressState == .todayRelevant {
                        cg.setStrokeColor(palette.accent.cgColor(alphaMultiplier: palette.isDark ? 0.92 : 0.88))
                        cg.setLineWidth(1.75)
                    } else {
                        cg.setStrokeColor(palette.secondaryInk.cgColor(alphaMultiplier: palette.isDark ? 0.62 : 0.54))
                        cg.setLineWidth(1.2)
                    }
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

                let hasTag = (layoutSpec.tagPath != nil && layoutSpec.tagCenter != nil)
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

                drawNodeProgressIndicator(
                    state: progressState,
                    spec: spec,
                    isSelected: false,
                    hasLineageTag: hasTag,
                    palette: palette,
                    in: cg
                )
            }
        }

        guard let cgImage = image.cgImage else { return nil }
        return TypeclassRenderedOverlayBitmap(worldFrame: overlayRect, cgImage: cgImage)
    }
}
