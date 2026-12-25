import CoreGraphics
import SwiftUI
import UIKit

// MARK: - World Bitmap Palette Snapshot, Rendered Bitmap Wrappers & Memory Facade

/// Pure `Sendable` concrete RGBA snapshot of an `EditorialPalette` so background zoom-adaptive
/// bitmap rasterization runs off-main-thread with zero Swift concurrency or trait-lookup hazards.
struct TypeclassBitmapPaletteSnapshot: Sendable {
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
    let warn: RGBA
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
        self.warn = RGBA(p.warn)
        self.hairline = RGBA(p.hairline)
        self.structuralRule = RGBA(p.structuralRule)
    }
}

final class TypeclassRenderedOverlayBitmap: NSObject {
    let worldFrame: CGRect
    let cgImage: CGImage

    init(worldFrame: CGRect, cgImage: CGImage) {
        self.worldFrame = worldFrame
        self.cgImage = cgImage
    }
}

final class TypeclassRenderedStaticBitmap: NSObject {
    let cgImage: CGImage

    init(cgImage: CGImage) {
        self.cgImage = cgImage
    }
}

/// Cross-file memory-hygiene facade for evicting compact iPhone Graph bitmaps & overlays when leaving the tab
/// or responding to memory pressure (preserves iPad Regular cache headroom 100%).
enum TypeclassGraphMemoryManager {
    static func configureCompactBudget(_ isCompact: Bool) {
        TypeclassWorldBitmapCache.shared.configureBudget(isCompact: isCompact)
    }

    static func evictCompactCaches() {
        TypeclassWorldBitmapCache.shared.evictAll()
        TypeclassCanvasRenderCache.shared.evictSelectionOverlays()
    }
}
