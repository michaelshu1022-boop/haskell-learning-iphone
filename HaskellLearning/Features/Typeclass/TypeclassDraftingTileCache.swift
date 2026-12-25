import CoreGraphics
import Foundation
import UIKit

// MARK: - GPU-Tiled Drafting Dot Grid Cache (256×256pt @2x CGImage Tiles for CAReplicatorLayer)

final class TypeclassDraftingTileCache: @unchecked Sendable {
    static let shared = TypeclassDraftingTileCache()

    static let tilePeriod: CGFloat = 256.0

    struct DraftingGridTiles: @unchecked Sendable {
        let minorTileCG: CGImage?
        let majorTileCG: CGImage?
    }

    private let lock = NSLock()
    private var cacheByPaletteKey: [String: DraftingGridTiles] = [:]

    private init() {}

    func tiles(for palette: EditorialPalette) -> DraftingGridTiles {
        tiles(paletteKey: palette.cacheKey, inkColor: UIColor(palette.ink))
    }

    func cachedTiles(for palette: EditorialPalette) -> DraftingGridTiles? {
        let paletteKey = palette.cacheKey
        lock.lock()
        let hit = cacheByPaletteKey[paletteKey]
        lock.unlock()
        return hit
    }

    func evictAll() {
        lock.lock()
        cacheByPaletteKey.removeAll(keepingCapacity: false)
        lock.unlock()
    }

    func prewarmTiles(paletteKey: String, inkColor: UIColor) {
        _ = tiles(paletteKey: paletteKey, inkColor: inkColor)
    }

    func tiles(paletteKey: String, inkColor: UIColor) -> DraftingGridTiles {
        lock.lock()
        if let hit = cacheByPaletteKey[paletteKey] {
            lock.unlock()
            return hit
        }
        lock.unlock()

        let built = buildTiles(inkColor: inkColor)

        lock.lock()
        if let existing = cacheByPaletteKey[paletteKey] {
            lock.unlock()
            return existing
        }
        cacheByPaletteKey[paletteKey] = built
        lock.unlock()
        return built
    }

    /// Renders two 256×256pt @ 3× standard-sRGB tiles (`minorTile` with 60 minor dots, `majorTile` with 4 major dots).
    /// Dot centers lie at `{16, 48, ..., 240}` (>= 14pt from boundaries -> zero tile seams);
    /// replicating at world origin `(-16, -16)` aligns major dots to `(128k, 128m)` and minor dots to `(32i, 32j)`.
    private func buildTiles(inkColor: UIColor) -> DraftingGridTiles {
        let tileSize = CGSize(width: Self.tilePeriod, height: Self.tilePeriod)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2.0
        format.opaque = false
        format.preferredRange = .standard

        let minorRadius: CGFloat = 0.85
        let minorDiameter = minorRadius * 2.0
        let minorUIImage = UIGraphicsImageRenderer(size: tileSize, format: format).image { _ in
            inkColor.setFill()
            for col in 0..<8 {
                for row in 0..<8 {
                    if col % 4 == 0 && row % 4 == 0 { continue }
                    let cx = 16.0 + CGFloat(col) * 32.0
                    let cy = 16.0 + CGFloat(row) * 32.0
                    let rect = CGRect(
                        x: cx - minorRadius,
                        y: cy - minorRadius,
                        width: minorDiameter,
                        height: minorDiameter
                    )
                    UIBezierPath(ovalIn: rect).fill()
                }
            }
        }

        let majorRadius: CGFloat = 1.28
        let majorDiameter = majorRadius * 2.0
        let majorUIImage = UIGraphicsImageRenderer(size: tileSize, format: format).image { _ in
            inkColor.setFill()
            for col in stride(from: 0, to: 8, by: 4) {
                for row in stride(from: 0, to: 8, by: 4) {
                    let cx = 16.0 + CGFloat(col) * 32.0
                    let cy = 16.0 + CGFloat(row) * 32.0
                    let rect = CGRect(
                        x: cx - majorRadius,
                        y: cy - majorRadius,
                        width: majorDiameter,
                        height: majorDiameter
                    )
                    UIBezierPath(ovalIn: rect).fill()
                }
            }
        }

        return DraftingGridTiles(
            minorTileCG: minorUIImage.cgImage,
            majorTileCG: majorUIImage.cgImage
        )
    }
}
