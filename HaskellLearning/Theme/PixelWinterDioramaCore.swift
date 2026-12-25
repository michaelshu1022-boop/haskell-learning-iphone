import CoreGraphics
import Foundation
import SwiftUI

/// Pre-compiled high-resolution 32-bit pixel sprite sheets (`px = 1.0pt`, 18×22 to 24×22 matrices,
/// selective hue-shifted outlines & 4-tone shading) and zero-allocation 60fps winter story renderer.
/// Supports 4 rotating continuous Left-Enter → 4-Act Narrative → Right-Exit silent-film stories
/// (`sceneDuration = 22.0s` each: `21.0s` 4-act story + `1.0s` peaceful snow breath = `88.0s` full cycle):
///   0. `hockey`  — 冰球神助攻大逆转 (Enter → Passing Duel & Stick Save `!` → Slap-Shot Goal `★` → Hop & Skate Out)
///   1. `skiing`  — 高山滑雪小插曲与完美逆袭 (S-Turns → Ramp & Grab Spin → Comic Snow Tumble `?` & Recovery → Wave Out `♪`)
///   2. `fishing` — 冰洞奇遇 (Walk & Cast → Wait `...` & Old Boot `?` → Big Bite `!`, Tug-of-War & Leaping Trout → Joy Hop `★/♥` Out)
///   3. `snowman` — 冬日堆雪人 (Roll Growing Snowball → Stack 3 Tiers → Top Hat, Carrot & Crimson Scarf Magic `♥` → Fond Goodbye `♪` Out)
enum PixelWinterDioramaRenderer {
    /// Razor-sharp Retina sprite pixel unit: `1.0pt` = exact `2×2` physical pixels on `@2x` iPad Pro Retina
    /// (2.25× more pixel detail inside the exact same 40pt search bar!).
    static let px: CGFloat = 1.0
    /// Fine etched glass & trail pixel unit: `1.0pt` = exact `2×2` physical pixels on `@2x` Retina.
    static let finePx: CGFloat = 1.0
    /// Total duration of each story slot (`21.0s` 4-act continuous narrative + `1.0s` calm snowfall breath).
    private static let sceneDuration: Double = 22.0

    private enum DioramaScene: Int, Sendable {
        case hockey = 0
        case skiing = 1
        case fishing = 2
        case snowman = 3

        static func parseDebug(_ raw: String?) -> DioramaScene? {
            guard let normalized = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
                  !normalized.isEmpty else {
                return nil
            }
            switch normalized {
            case "hockey", "skate", "skating":
                return .hockey
            case "ski", "skiing", "alpine":
                return .skiing
            case "fish", "fishing", "angler":
                return .fishing
            case "snowman", "snow", "scarf":
                return .snowman
            default:
                return nil
            }
        }

        /// Climax start offset so QA `--debug-pixel-scene=<name>` captures peak storytelling even without `--debug-pixel-offset`.
        var debugMidActionOffset: Double {
            switch self {
            case .hockey: return 13.6
            case .skiing: return 10.7
            case .fishing: return 14.3
            case .snowman: return 13.4
            }
        }
    }

    struct PixelSpan: Sendable {
        let x: Int
        let y: Int
        let length: Int
        let colorKey: UInt8
    }

    private static let sRGBColorSpace: CGColorSpace =
        CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

    private static let rgbaBitmapInfo = CGBitmapInfo(
        rawValue: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
    )

    private final class SpriteImageCacheBox: @unchecked Sendable {
        let lock = NSLock()
        var lightImage: CGImage?
        var darkImage: CGImage?
        var lightReflection: CGImage?
        var darkReflection: CGImage?
    }

    struct PixelSprite: Sendable {
        let width: Int
        let height: Int
        let spans: [PixelSpan]
        private let cache = SpriteImageCacheBox()

        static func compile(_ rows: [String]) -> PixelSprite {
            let height = rows.count
            let width = rows.first?.count ?? 0
            var spans: [PixelSpan] = []
            spans.reserveCapacity(width * height / 3)

            for (y, row) in rows.enumerated() {
                let bytes = Array(row.utf8)
                var x = 0
                while x < bytes.count {
                    let key = bytes[x]
                    if key == UInt8(ascii: ".") {
                        x += 1
                        continue
                    }
                    var end = x + 1
                    while end < bytes.count && bytes[end] == key {
                        end += 1
                    }
                    spans.append(PixelSpan(x: x, y: y, length: end - x, colorKey: key))
                    x = end
                }
            }
            return PixelSprite(width: width, height: height, spans: spans)
        }

        /// Returns a lazily pre-baked, thread-safe nearest-neighbor `CGImage` for this sprite in the requested palette.
        func cachedImage(forPalette isDark: Bool) -> CGImage? {
            cache.lock.lock()
            if let hit = isDark ? cache.darkImage : cache.lightImage {
                cache.lock.unlock()
                return hit
            }
            cache.lock.unlock()

            guard let baked = bakeUprightImage(isDark: isDark) else { return nil }
            cache.lock.lock()
            if isDark {
                if let existing = cache.darkImage {
                    cache.lock.unlock()
                    return existing
                }
                cache.darkImage = baked
            } else {
                if let existing = cache.lightImage {
                    cache.lock.unlock()
                    return existing
                }
                cache.lightImage = baked
            }
            cache.lock.unlock()
            return baked
        }

        /// Returns a lazily pre-baked, vertically-flipped glossy ice reflection `CGImage` (bottom 9 rows with linear row falloff).
        func cachedReflectionImage(forPalette isDark: Bool) -> CGImage? {
            cache.lock.lock()
            if let hit = isDark ? cache.darkReflection : cache.lightReflection {
                cache.lock.unlock()
                return hit
            }
            cache.lock.unlock()

            guard let baked = bakeReflectionImage(isDark: isDark) else { return nil }
            cache.lock.lock()
            if isDark {
                if let existing = cache.darkReflection {
                    cache.lock.unlock()
                    return existing
                }
                cache.darkReflection = baked
            } else {
                if let existing = cache.lightReflection {
                    cache.lock.unlock()
                    return existing
                }
                cache.lightReflection = baked
            }
            cache.lock.unlock()
            return baked
        }

        private func bakeUprightImage(isDark: Bool) -> CGImage? {
            guard width > 0, height > 0 else { return nil }
            let bytesPerRow = width * 4
            var pixels = [UInt8](repeating: 0, count: bytesPerRow * height)

            for span in spans {
                guard span.y >= 0, span.y < height,
                      let hex = PixelWinterDioramaRenderer.resolveColorHex(span.colorKey, isDark: isDark) else {
                    continue
                }
                let r = UInt8((hex >> 16) & 0xFF)
                let g = UInt8((hex >> 8) & 0xFF)
                let b = UInt8(hex & 0xFF)
                let rowOffset = span.y * bytesPerRow
                let startX = max(0, span.x)
                let endX = min(width, span.x + span.length)
                guard startX < endX else { continue }
                var idx = rowOffset + startX * 4
                for _ in startX..<endX {
                    pixels[idx] = r
                    pixels[idx + 1] = g
                    pixels[idx + 2] = b
                    pixels[idx + 3] = 255
                    idx += 4
                }
            }
            return Self.makeCGImage(pixels: pixels, width: width, height: height, bytesPerRow: bytesPerRow)
        }

        private func bakeReflectionImage(isDark: Bool) -> CGImage? {
            let reflectionRows = min(9, height)
            guard width > 0, reflectionRows > 0 else { return nil }
            let minSourceY = height - reflectionRows
            let bytesPerRow = width * 4
            var pixels = [UInt8](repeating: 0, count: bytesPerRow * reflectionRows)

            for span in spans where span.y >= minSourceY && span.y < height {
                guard let hex = PixelWinterDioramaRenderer.resolveColorHex(span.colorKey, isDark: isDark) else {
                    continue
                }
                let distFromBottom = height - 1 - span.y
                let rowFalloff = max(0.0, 1.0 - Double(distFromBottom) / Double(reflectionRows))
                let alphaByte = UInt8(min(max((rowFalloff * 255.0).rounded(), 0.0), 255.0))
                guard alphaByte > 0 else { continue }
                let af = Double(alphaByte) / 255.0
                let r = min(alphaByte, UInt8((Double((hex >> 16) & 0xFF) * af).rounded()))
                let g = min(alphaByte, UInt8((Double((hex >> 8) & 0xFF) * af).rounded()))
                let b = min(alphaByte, UInt8((Double(hex & 0xFF) * af).rounded()))
                let rowOffset = distFromBottom * bytesPerRow
                let startX = max(0, span.x)
                let endX = min(width, span.x + span.length)
                guard startX < endX else { continue }
                var idx = rowOffset + startX * 4
                for _ in startX..<endX {
                    pixels[idx] = r
                    pixels[idx + 1] = g
                    pixels[idx + 2] = b
                    pixels[idx + 3] = alphaByte
                    idx += 4
                }
            }
            return Self.makeCGImage(pixels: pixels, width: width, height: reflectionRows, bytesPerRow: bytesPerRow)
        }

        private static func makeCGImage(pixels: [UInt8], width: Int, height: Int, bytesPerRow: Int) -> CGImage? {
            let data = Data(pixels) as CFData
            guard let provider = CGDataProvider(data: data) else { return nil }
            return CGImage(
                width: width,
                height: height,
                bitsPerComponent: 8,
                bitsPerPixel: 32,
                bytesPerRow: bytesPerRow,
                space: PixelWinterDioramaRenderer.sRGBColorSpace,
                bitmapInfo: PixelWinterDioramaRenderer.rgbaBitmapInfo,
                provider: provider,
                decode: nil,
                shouldInterpolate: false,
                intent: .defaultIntent
            )
        }
    }

    struct SnowflakeSeed: Sendable {
        let xPhase: Double
        let yPhase: Double
        let speedY: Double
        let driftX: Double
        let isForeground: Bool
    }

    // MARK: Top-Level 60fps Frame Entry Point

    static func draw(
        in context: inout GraphicsContext,
        size: CGSize,
        elapsed: Double,
        isDark: Bool,
        isHighContrast: Bool,
        debugScene: String?,
        debugOffset: Double? = nil
    ) {
        guard size.width >= 96, size.height >= 26 else { return }

        // 1. Background parallax snow motes (static etched cracks & corner frost are pre-rasterized in StudioFrostedIceBackdrop)
        drawSnowflakes(in: &context, size: size, elapsed: elapsed, isDark: isDark, foreground: false)

        // 3. Active rotating story (4 scenes × 22.0s = 88.0s full cycle; continuous Left-Enter → 4-Act Story → Right-Exit)
        let activeScene: DioramaScene
        let localT: Double
        if let forced = DioramaScene.parseDebug(debugScene) {
            activeScene = forced
            let startOffset = debugOffset ?? forced.debugMidActionOffset
            localT = (elapsed + startOffset).truncatingRemainder(dividingBy: sceneDuration)
        } else {
            let fullCycle = sceneDuration * 4.0
            let cycleT = (elapsed + (debugOffset ?? 0)).truncatingRemainder(dividingBy: fullCycle)
            let index = min(max(Int(floor(cycleT / sceneDuration)), 0), 3)
            activeScene = DioramaScene(rawValue: index) ?? .hockey
            localT = cycleT - Double(index) * sceneDuration
        }

        switch activeScene {
        case .hockey:
            drawHockeyScene(in: &context, size: size, localT: localT, isDark: isDark)
        case .skiing:
            drawSkiingScene(in: &context, size: size, localT: localT, isDark: isDark)
        case .fishing:
            drawFishingScene(in: &context, size: size, localT: localT, isDark: isDark)
        case .snowman:
            drawSnowmanScene(in: &context, size: size, localT: localT, isDark: isDark)
        }

        // 4. Foreground delicate drifting snow motes
        drawSnowflakes(in: &context, size: size, elapsed: elapsed, isDark: isDark, foreground: true)
    }

    // MARK: Etched 1px Ice Cracks & Corner Frost Crystals (Figure 1 — Pre-Rasterized in StudioFrostedIceBackdrop)

    static func drawGlassFrostAndCracks(
        in context: inout GraphicsContext,
        size: CGSize,
        isDark: Bool,
        isHighContrast: Bool
    ) {
        guard size.width >= 96, size.height >= 26 else { return }
        let w = size.width
        let h = size.height

        drawFrostSprite(
            cornerFrostLarge,
            in: &context,
            originX: snapToRetina(w - CGFloat(cornerFrostLarge.width) * finePx - 2),
            originY: 1,
            flipX: false,
            flipY: false,
            isDark: isDark
        )
        drawFrostSprite(
            cornerFrostSmall,
            in: &context,
            originX: 2,
            originY: 2,
            flipX: false,
            flipY: false,
            isDark: isDark
        )
        drawFrostSprite(
            cornerFrostSmall,
            in: &context,
            originX: 2,
            originY: snapToRetina(h - CGFloat(cornerFrostSmall.height) * finePx - 2),
            flipX: false,
            flipY: true,
            isDark: isDark
        )

        let primaryCrackAlpha: Double = isDark
            ? (isHighContrast ? 0.56 : 0.44)
            : (isHighContrast ? 0.78 : 0.64)
        let secondaryCrackAlpha: Double = primaryCrackAlpha * 0.62
        let crackBase = isDark ? Color(hex: 0xDCF2FF) : Color(hex: 0xFFFFFF)

        drawSteppedPixelCrack(
            in: &context,
            from: CGPoint(x: 1, y: h * 0.58),
            to: CGPoint(x: w * 0.21, y: h * 0.76),
            color: crackBase.opacity(primaryCrackAlpha),
            seed: 1
        )
        drawSteppedPixelCrack(
            in: &context,
            from: CGPoint(x: w * 0.08, y: h * 0.64),
            to: CGPoint(x: w * 0.13, y: h * 0.55),
            color: crackBase.opacity(secondaryCrackAlpha),
            seed: 2
        )
        drawSteppedPixelCrack(
            in: &context,
            from: CGPoint(x: w * 0.36, y: h * 0.46),
            to: CGPoint(x: w * 0.415, y: h - 1),
            color: crackBase.opacity(primaryCrackAlpha * 0.92),
            seed: 3
        )
        drawSteppedPixelCrack(
            in: &context,
            from: CGPoint(x: w * 0.89, y: 1),
            to: CGPoint(x: w * 0.74, y: h * 0.40),
            color: crackBase.opacity(primaryCrackAlpha * 0.95),
            seed: 4
        )
        drawSteppedPixelCrack(
            in: &context,
            from: CGPoint(x: w * 0.59, y: 1),
            to: CGPoint(x: w * 0.645, y: h * 0.52),
            color: crackBase.opacity(secondaryCrackAlpha),
            seed: 5
        )
    }
}
