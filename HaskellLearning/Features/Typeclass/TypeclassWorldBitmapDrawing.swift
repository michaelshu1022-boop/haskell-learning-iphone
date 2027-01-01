import CoreGraphics
import SwiftUI
import UIKit

// MARK: - CoreGraphics Drawing Primitives (Progress Indicators, Lineage Beams & Text)

extension TypeclassWorldBitmapCache {
    /// Draws strictly ONE calm primary progress state indicator per node (Plan §2.7).
    /// Shapes stay distinct without relying on hue alone:
    /// - `.todayRelevant`: small square pin (plus thicker card border elsewhere)
    /// - `.holeSolved`: circle badge with checkmark
    /// - `.chapterRead`: horizontal book-bar (rounded rectangle)
    /// - `.dueReview`: hollow ring
    /// - `.notStarted`: no badge
    static func drawNodeProgressIndicator(
        state: TypeclassNodeProgressState,
        spec: TypeclassCanvasRenderCache.PrecomputedNodeSpec,
        isSelected: Bool,
        hasLineageTag: Bool,
        palette: TypeclassBitmapPaletteSnapshot,
        in cg: CGContext
    ) {
        let center = CGPoint(
            x: spec.rect.maxX - 10.5,
            y: hasLineageTag ? (spec.rect.maxY - 10.0) : (spec.rect.minY + 10.5)
        )

        switch state {
        case .notStarted:
            return

        case .todayRelevant:
            cg.saveGState()
            let side: CGFloat = 7.0
            let square = CGRect(
                x: center.x - side * 0.5,
                y: center.y - side * 0.5,
                width: side,
                height: side
            )
            let fill = isSelected
                ? palette.accentForeground.cgColor(alphaMultiplier: 0.94)
                : palette.accent.cgColor(alphaMultiplier: palette.isDark ? 0.92 : 0.88)
            cg.setFillColor(fill)
            cg.fill(square)
            cg.setStrokeColor(
                isSelected
                    ? palette.accentForeground.cgColor(alphaMultiplier: 0.55)
                    : palette.accent.cgColor(alphaMultiplier: 0.55)
            )
            cg.setLineWidth(1.0)
            cg.stroke(square)
            cg.restoreGState()

        case .holeSolved:
            cg.saveGState()
            let badgeRadius: CGFloat = 5.6
            let badgeRect = CGRect(
                x: center.x - badgeRadius,
                y: center.y - badgeRadius,
                width: badgeRadius * 2.0,
                height: badgeRadius * 2.0
            )
            cg.setFillColor(
                isSelected
                    ? palette.accentForeground.cgColor(alphaMultiplier: 0.22)
                    : palette.jadeTint.cgColor(alphaMultiplier: palette.isDark ? 0.85 : 0.92)
            )
            cg.fillEllipse(in: badgeRect)

            let checkColor = isSelected
                ? palette.accentForeground.cgColor(alphaMultiplier: 0.96)
                : palette.jade.cgColor(alphaMultiplier: 0.96)
            cg.setStrokeColor(checkColor)
            cg.setLineWidth(1.45)
            cg.setLineCap(.round)
            cg.setLineJoin(.round)
            cg.beginPath()
            cg.move(to: CGPoint(x: center.x - 2.6, y: center.y + 0.1))
            cg.addLine(to: CGPoint(x: center.x - 0.6, y: center.y + 2.1))
            cg.addLine(to: CGPoint(x: center.x + 2.8, y: center.y - 2.1))
            cg.strokePath()
            cg.restoreGState()

        case .chapterRead:
            cg.saveGState()
            let bar = CGRect(
                x: center.x - 5.0,
                y: center.y - 2.2,
                width: 10.0,
                height: 4.4
            )
            let path = CGPath(roundedRect: bar, cornerWidth: 1.6, cornerHeight: 1.6, transform: nil)
            cg.addPath(path)
            cg.setFillColor(
                isSelected
                    ? palette.accentForeground.cgColor(alphaMultiplier: 0.92)
                    : palette.jade.cgColor(alphaMultiplier: palette.isDark ? 0.90 : 0.82)
            )
            cg.fillPath()
            cg.restoreGState()

        case .dueReview:
            cg.saveGState()
            let diameter: CGFloat = 8.0
            let ringRect = CGRect(
                x: center.x - diameter * 0.5,
                y: center.y - diameter * 0.5,
                width: diameter,
                height: diameter
            )
            if isSelected {
                let haloRect = ringRect.insetBy(dx: -1.2, dy: -1.2)
                cg.setFillColor(palette.accentForeground.cgColor(alphaMultiplier: 0.18))
                cg.fillEllipse(in: haloRect)
            }
            cg.setStrokeColor(palette.warn.cgColor(alphaMultiplier: palette.isDark ? 0.96 : 0.92))
            cg.setLineWidth(1.7)
            cg.strokeEllipse(in: ringRect.insetBy(dx: 0.6, dy: 0.6))
            cg.restoreGState()
        }
    }

    static func drawLineageBundle(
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

    static func drawTextLeading(_ text: String, font: UIFont, color: UIColor, at point: CGPoint) {
        let attr = NSAttributedString(
            string: text,
            attributes: [.font: font, .foregroundColor: color]
        )
        let size = attr.size()
        attr.draw(at: CGPoint(x: point.x, y: point.y - size.height * 0.5))
    }

    static func drawTextCentered(_ text: String, font: UIFont, color: UIColor, at center: CGPoint) {
        let attr = NSAttributedString(
            string: text,
            attributes: [.font: font, .foregroundColor: color]
        )
        let size = attr.size()
        attr.draw(at: CGPoint(x: center.x - size.width * 0.5, y: center.y - size.height * 0.5))
    }
}
