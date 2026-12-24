import Foundation
import SwiftUI

// MARK: - 32-Bit Translucent Frosted Glass Winter Diorama Pixel Easter Egg (60fps)

private final class EasterEggFrozenClock: @unchecked Sendable {
    var lastElapsed: Double = 0
}

/// Translucent frosted-glacier glass overlay + silky 60fps 32-bit winter story diorama displayed
/// inside an idle `StudioSidebarSearchField`. Mounts its `TimelineView` strictly while visible
/// (0.0% idle CPU/GPU when hidden), pauses instantaneously on interrupt so the exact last frame
/// stays frozen during pure-GPU opacity dissolve, and cycles across 4 continuous 22-second 4-act
/// short films (`88.0s` full cycle: Hockey Comeback, Alpine Ski Tumble & Recovery, Ice Fishing
/// Boot-then-Fish, and Living Crimson-Scarf Snowman) over translucent frosted ice glass.
struct StudioPixelSearchEasterEgg: View {
    @Environment(AppStateStore.self) private var store: AppStateStore?

    let isDark: Bool
    let isHighContrast: Bool
    let isRunning: Bool
    let debugScene: String?
    let debugOffset: Double?

    @State private var startDate: Date = .now
    @State private var clockBox = EasterEggFrozenClock()

    init(
        isDark: Bool,
        isHighContrast: Bool,
        isRunning: Bool,
        debugScene: String?,
        debugOffset: Double?
    ) {
        self.isDark = isDark
        self.isHighContrast = isHighContrast
        self.isRunning = isRunning
        self.debugScene = debugScene
        self.debugOffset = debugOffset
    }

    private var effectiveRunning: Bool {
        isRunning && !(store?.isReaderActivelyScrolling ?? false)
    }

    private func resolvedElapsed(for date: Date, running: Bool) -> Double {
        if running {
            let elapsed = max(0, date.timeIntervalSince(startDate))
            clockBox.lastElapsed = elapsed
            return elapsed
        }
        return clockBox.lastElapsed
    }

    private var resolvedIsDark: Bool {
        store.map { $0.readerAppearance == .dark } ?? isDark
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
        let running = effectiveRunning
        let activeIsDark = resolvedIsDark

        ZStack {
            // Static translucent frosted glacier glass + luminous inner-edge frost rim.
            // Cached statically behind the 60fps Canvas so the soft edge glow never re-blurs per frame.
            StudioFrostedIceBackdrop(
                isDark: activeIsDark,
                isHighContrast: isHighContrast,
                shape: shape
            )

            TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !running)) { timeline in
                let frameElapsed = resolvedElapsed(for: timeline.date, running: running)
                Canvas(opaque: false, rendersAsynchronously: false) { context, size in
                    PixelWinterDioramaRenderer.draw(
                        in: &context,
                        size: size,
                        elapsed: frameElapsed,
                        isDark: activeIsDark,
                        isHighContrast: isHighContrast,
                        debugScene: debugScene,
                        debugOffset: debugOffset
                    )
                }
            }
        }
        .overlay(
            shape
                .strokeBorder(
                    activeIsDark
                        ? Color(hex: 0xB6E1FF).opacity(isHighContrast ? 0.94 : 0.78)
                        : Color(hex: 0x7ABAE8).opacity(isHighContrast ? 0.94 : 0.82),
                    lineWidth: 1.0
                )
        )
        .onChange(of: running) { wasRunning, nowRunning in
            // Resume cleanly from the exact paused frame after Reader scrolling settles.
            if nowRunning && !wasRunning {
                startDate = Date().addingTimeInterval(-clockBox.lastElapsed)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Static translucent frosted glacier glass with soft luminous inner-edge rim glow & subtle static
/// milky frost diffusion so the unblurred dimmed search icon & prompt shine softly through the ice
/// with zero live CoreAnimation blur on the underlying `UITextField`.
private struct StudioFrostedIceBackdrop: View {
    let isDark: Bool
    let isHighContrast: Bool
    let shape: RoundedRectangle

    var body: some View {
        let centerAlpha: Double = isDark
            ? (isHighContrast ? 0.60 : 0.48)
            : (isHighContrast ? 0.58 : 0.48)
        let edgeAlpha: Double = isDark
            ? (isHighContrast ? 0.72 : 0.62)
            : (isHighContrast ? 0.70 : 0.62)

        let centerTint = isDark ? Color(hex: 0x0E2236) : Color(hex: 0xCBE4FA)
        let edgeTint = isDark ? Color(hex: 0x1C4264) : Color(hex: 0xA5CDEF)

        ZStack {
            // 1. Vertical translucent glacier wash (calibrated so unblurred dimmed prompt whispers softly through)
            shape.fill(
                LinearGradient(
                    stops: [
                        .init(color: edgeTint.opacity(edgeAlpha * 0.94), location: 0.0),
                        .init(color: centerTint.opacity(centerAlpha), location: 0.34),
                        .init(color: centerTint.opacity(centerAlpha + 0.03), location: 0.68),
                        .init(color: edgeTint.opacity(edgeAlpha), location: 1.0),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )

            // 1b. Subtle static milky-ice frost veil (baked into `.drawingGroup()` once — zero runtime blur cost)
            shape.fill(
                LinearGradient(
                    colors: isDark
                        ? [
                            Color(hex: 0xB8E2FF).opacity(0.08),
                            Color(hex: 0x8CCBFF).opacity(0.04),
                            Color(hex: 0xB8E2FF).opacity(0.07),
                        ]
                        : [
                            Color.white.opacity(0.28),
                            Color(hex: 0xF2F9FF).opacity(0.18),
                            Color.white.opacity(0.24),
                        ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )

            // 2. Subtle horizontal perimeter frost thickening near left & right rounded caps
            shape.fill(
                LinearGradient(
                    stops: [
                        .init(color: edgeTint.opacity(isDark ? 0.30 : 0.28), location: 0.0),
                        .init(color: .clear, location: 0.16),
                        .init(color: .clear, location: 0.84),
                        .init(color: edgeTint.opacity(isDark ? 0.30 : 0.28), location: 1.0),
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )

            // 3. Delicate frosted mist clinging to top-right & bottom-left corners
            RadialGradient(
                colors: [
                    (isDark ? Color(hex: 0xD8F0FF) : Color(hex: 0xFFFFFF)).opacity(isDark ? 0.22 : 0.46),
                    .clear,
                ],
                center: .topTrailing,
                startRadius: 2,
                endRadius: 42
            )
            RadialGradient(
                colors: [
                    (isDark ? Color(hex: 0x9ED5FF) : Color(hex: 0xFFFFFF)).opacity(isDark ? 0.16 : 0.36),
                    .clear,
                ],
                center: .bottomLeading,
                startRadius: 2,
                endRadius: 34
            )

            // 4. Luminous frosted inner-edge rim glow feathering softly inward along the rounded border
            shape
                .strokeBorder(
                    LinearGradient(
                        stops: isDark
                            ? [
                                .init(color: Color(hex: 0xE4F4FF).opacity(0.56), location: 0.0),
                                .init(color: Color(hex: 0x9ED5FF).opacity(0.30), location: 0.5),
                                .init(color: Color(hex: 0xC6E8FF).opacity(0.46), location: 1.0),
                            ]
                            : [
                                .init(color: Color(hex: 0xFFFFFF).opacity(0.88), location: 0.0),
                                .init(color: Color(hex: 0xE4F4FF).opacity(0.54), location: 0.5),
                                .init(color: Color(hex: 0xFFFFFF).opacity(0.76), location: 1.0),
                            ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 5.5
                )
                .blur(radius: 2.6)
                .clipShape(shape)

            // 5. Crisp 1px top/perimeter frost specular highlight
            shape
                .strokeBorder(
                    LinearGradient(
                        stops: isDark
                            ? [
                                .init(color: Color(hex: 0xE4F4FF).opacity(0.58), location: 0.0),
                                .init(color: Color(hex: 0x9ED5FF).opacity(0.24), location: 0.55),
                                .init(color: Color(hex: 0xB8E2FF).opacity(0.40), location: 1.0),
                            ]
                            : [
                                .init(color: Color(hex: 0xFFFFFF).opacity(0.86), location: 0.0),
                                .init(color: Color(hex: 0xDCF0FF).opacity(0.42), location: 0.55),
                                .init(color: Color(hex: 0xFFFFFF).opacity(0.68), location: 1.0),
                            ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1.0
                )

            // 6. Static 1px etched ice cracks & branching corner frost crystals (Figure 1 texture),
            //    rasterized ONCE with the frosted border & blur into a single GPU texture via `.drawingGroup()`.
            Canvas(opaque: false, rendersAsynchronously: false) { context, size in
                PixelWinterDioramaRenderer.drawGlassFrostAndCracks(
                    in: &context,
                    size: size,
                    isDark: isDark,
                    isHighContrast: isHighContrast
                )
            }
            .clipShape(shape)
        }
        .clipShape(shape)
        .drawingGroup()
        .allowsHitTesting(false)
    }
}

/// Pre-compiled high-resolution 32-bit pixel sprite sheets (`px = 1.0pt`, 18×22 to 24×22 matrices,
/// selective hue-shifted outlines & 4-tone shading) and zero-allocation 60fps winter story renderer.
/// Supports 4 rotating continuous Left-Enter → 4-Act Narrative → Right-Exit silent-film stories
/// (`sceneDuration = 22.0s` each: `21.0s` 4-act story + `1.0s` peaceful snow breath = `88.0s` full cycle):
///   0. `hockey`  — 冰球神助攻大逆转 (Enter → Passing Duel & Stick Save `!` → Slap-Shot Goal `★` → Hop & Skate Out)
///   1. `skiing`  — 高山滑雪小插曲与完美逆袭 (S-Turns → Ramp & Grab Spin → Comic Snow Tumble `?` & Recovery → Wave Out `♪`)
///   2. `fishing` — 冰洞奇遇 (Walk & Cast → Wait `...` & Old Boot `?` → Big Bite `!`, Tug-of-War & Leaping Trout → Joy Hop `★/♥` Out)
///   3. `snowman` — 冬日堆雪人 (Roll Growing Snowball → Stack 3 Tiers → Top Hat, Carrot & Crimson Scarf Magic `♥` → Fond Goodbye `♪` Out)
private enum PixelWinterDioramaRenderer {
    /// Razor-sharp Retina sprite pixel unit: `1.0pt` = exact `2×2` physical pixels on `@2x` iPad Pro Retina
    /// (2.25× more pixel detail inside the exact same 40pt search bar!).
    private static let px: CGFloat = 1.0
    /// Fine etched glass & trail pixel unit: `1.0pt` = exact `2×2` physical pixels on `@2x` Retina.
    private static let finePx: CGFloat = 1.0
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

    private struct PixelSpan: Sendable {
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

    private struct PixelSprite: Sendable {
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

    private struct SnowflakeSeed: Sendable {
        let xPhase: Double
        let yPhase: Double
        let speedY: Double
        let driftX: Double
        let isForeground: Bool
    }

    // MARK: Pre-Compiled High-Resolution 32-Bit Pixel Sprite Sheets (px = 1.0pt, Sel-Out + 4-Tone Shading)

    /// Scene 0 — Hockey Player 1 (22×22, 12 frames: 8-frame athletic skating + wind-up, slap-shot, victory, clutch block).
    private static let hockeyIndigoFrames: [PixelSprite] = [
        // Frame 0
        .compile([
            "......................",
            ".......kkkkk..........",
            "......kWWBBBk.........",
            ".....kWBBBBbnk........",
            "....kbBIIIIInk........",
            "....knbSSSSKSz........",
            "....knnSSSpKsz........",
            ".....kkzsSSsz.........",
            ".......zsSssz.........",
            "......eCCCcce.........",
            ".....kBBBBBbnk........",
            ".....kWWWWWIwBk.......",
            "....knBBbWbbnkUz......",
            ".....kkBbbbnnkuUz.....",
            ".....knnnNNkk.zuz.....",
            "......kNknk...zuUz....",
            ".....kNk.knk...zuUz...",
            ".....kNk.kNk....zuUz..",
            "...kkNk...kNkk..zuUzk.",
            "..kDDIk..kAAWAk..zuUWk",
            "..kaaaMk.kaMMMk..kWKWk",
            "...kkkk...kkkk....k.k.",
        ]),
        // Frame 1
        .compile([
            ".......kkkkk..........",
            "......kWWBBBk.........",
            ".....kWBBBBbnk........",
            "....kbBIIIIInk........",
            "....knbSSSSKSz........",
            "....knnSSSpKsz........",
            ".....kkzsSSsz.........",
            ".......zsSssz.........",
            "......eCCCcce.........",
            ".....kBBBBBbnk........",
            ".....kWWWWWIwBk.......",
            "....knBBbWbbnkUz......",
            ".....kkBbbbnnkuUz.....",
            ".....knnnNNkkzuUz.....",
            "......kNknk...zuUz....",
            ".....kNk.knk..zuUz....",
            ".....kNk.kNk...zuUz...",
            "....kNk..kNk...zuUz...",
            "...kDDIk.kNkk...zuUzk.",
            "...kaaaMkAAWAk..zuUzWk",
            "....kkkkkaMMMk..kWKWWk",
            ".........kkkk....k.kk.",
        ]),
        // Frame 2
        .compile([
            "......................",
            "......kkkkk...........",
            ".....kWWBBBk..........",
            "....kWBBBBbnk.........",
            "...kbBIIIIInk.........",
            "...knbSSSSKSz.........",
            "...knnSSSpKsz.........",
            "....kkzsSSsz..........",
            "......zsSssz..........",
            ".....eCCCcce..........",
            "....kBBBBBbnk.........",
            "....kWWWWWIwBk........",
            "...knBBbWbbnkUz.......",
            "....kkBbbbnnkuUz......",
            ".....knnnNNk.zuz......",
            "......kNknk..zuUz.....",
            "......kNknk...zuz.....",
            "......kNkNk...zuUz....",
            "......kNkNkk...zuz.k..",
            ".....kDDAAWAk..zuUzWk.",
            ".....kaaaMMMk..kWKWWk.",
            "......kkkkkk....k.kk..",
        ]),
        // Frame 3
        .compile([
            "......................",
            ".......kkkkk..........",
            "......kWWBBBk.........",
            ".....kWBBBBbnk........",
            "....kbBIIIIInk........",
            "....knbSSSSKSz........",
            "....knnSSSpKsz........",
            ".....kkzsSSsz.........",
            ".......zsSssz.........",
            "......eCCCcce.........",
            ".....kBBBBBbnk........",
            ".....kWWWWWIwBk.......",
            "....knBBbWbbnkUz......",
            ".....kkBbbbnnkuUz.....",
            ".....knnnNNkk.zuz.....",
            "......kNknk...zuUz....",
            ".......kNknk...zuUz...",
            ".......kNkNkk...zuUz..",
            "......kNkAAWAk..zuUzk.",
            ".....kDDIaMMMk...zuUWk",
            ".....kaaaMkkk....kWKWk",
            "......kkkk........k.k.",
        ]),
        // Frame 4
        .compile([
            "......................",
            "......................",
            ".......kkkkk..........",
            "......kWWBBBk.........",
            ".....kWBBBBbnk........",
            "....kbBIIIIInk........",
            "....knbSSSSKSz........",
            "....knnSSSpKsz........",
            ".....kkzsSSsz.........",
            ".......zsSssz.........",
            "......eCCCcce.........",
            ".....kBBBBBbnk........",
            ".....kWWWWWIwBk.......",
            "....knBBbWbbnkUz......",
            ".....kkBbbbnnkuUz.....",
            ".....knnnNNkkzuUz.....",
            "......kNknk...zuUz....",
            ".......knNk...zuUz....",
            "....kkkNkkNkk..zuUzk..",
            "...kAAWAkkDDIk.zuUzWk.",
            "...kaMMMkkaaaMkkWKWWk.",
            "....kkkk..kkkk..k.kk..",
        ]),
        // Frame 5
        .compile([
            "......................",
            "......kkkkk...........",
            ".....kWWBBBk..........",
            "....kWBBBBbnk.........",
            "...kbBIIIIInk.........",
            "...knbSSSSKSz.........",
            "...knnSSSpKsz.........",
            "....kkzsSSsz..........",
            "......zsSssz..........",
            ".....eCCCcce..........",
            "....kBBBBBbnk.........",
            "....kWWWWWIwBk........",
            "...knBBbWbbnkUz.......",
            "....kkBbbbnnkuUz......",
            ".....knnnNNk.zuz......",
            "......kNknk..zuUz.....",
            ".......knk....zuz.....",
            ".....kkNkNk...zuUz....",
            "....kAAWAkNk...zuz.k..",
            "....kaMMMDDIk..zuUzWk.",
            ".....kkkkaaaMk.kWKWWk.",
            ".........kkkk...k.kk..",
        ]),
        // Frame 6
        .compile([
            "......kkkkk...........",
            ".....kWWBBBk..........",
            "....kWBBBBbnk.........",
            "...kbBIIIIInk.........",
            "...knbSSSSKSz.........",
            "...knnSSSpKsz.........",
            "....kkzsSSsz..........",
            "......zsSssz..........",
            ".....eCCCcce..........",
            "....kBBBBBbnk.........",
            "....kWWWWWIwBk........",
            "...knBBbWbbnkUz.......",
            "....kkBbbbnnkuUz......",
            ".....knnnNNkzuUz......",
            "......kNknk..zuUz.....",
            ".......knk...zuUz.....",
            ".......kNk....zuUz....",
            ".......kNk....zuUz....",
            "......kNkNk....zuUzk..",
            ".....kAAWAIk...zuUzWk.",
            ".....kaMMMaMk..kWKWWk.",
            "......kkkkkk....k.kk..",
        ]),
        // Frame 7
        .compile([
            "......................",
            ".......kkkkk..........",
            "......kWWBBBk.........",
            ".....kWBBBBbnk........",
            "....kbBIIIIInk........",
            "....knbSSSSKSz........",
            "....knnSSSpKsz........",
            ".....kkzsSSsz.........",
            ".......zsSssz.........",
            "......eCCCcce.........",
            ".....kBBBBBbnk........",
            ".....kWWWWWIwBk.......",
            "....knBBbWbbnkUz......",
            ".....kkBbbbnnkuUz.....",
            ".....knnnNNkk.zuz.....",
            "......kNknk...zuUz....",
            "......kNkknk...zuUz...",
            "......kNkkNk....zuUz..",
            ".....kNk.kNkk...zuUzk.",
            "....kDDIkAAWAk...zuUWk",
            "....kaaaMaMMMk...kWKWk",
            ".....kkkkkkkk.....k.k.",
        ]),
        // Frame 8
        .compile([
            "......................",
            "......................",
            "......kkkkk...........",
            ".....kWWBBBk..........",
            "....kWBBBBbnk.........",
            "...kbBIIIIInk.........",
            "...knbSSSSKSz.........",
            "...knnSSSpKsz.........",
            "....kkzsSSsz..........",
            "......zsSssz..........",
            ".....eCCCcce..........",
            "....kBBBBBbnk.........",
            "....kWWWWWIwk.........",
            "...zUuBbWbbnk.........",
            "..zUuzBbbbnnk.........",
            "..zUuznnnNNk..........",
            ".zUuz.kNknk...........",
            ".zUuzkNk.knk..........",
            "zUuzkkNk.kNkk.........",
            ".KWWDIk.kAAWAk........",
            "..kaaaMkkaMMMk........",
            "...kkkk..kkkk.........",
        ]),
        // Frame 9
        .compile([
            "......................",
            "........kkkkk.........",
            ".......kWWBBBk........",
            "......kWBBBBbnk.......",
            ".....kbBIIIIInk.......",
            ".....knbSSSSKSz.......",
            ".....knnSSSpKsz.......",
            "......kkzsSSsz........",
            "........zsSssz........",
            "......keCCCcce........",
            ".....kBBBBBbnkz.......",
            ".....kWWWWWIwBUzz.....",
            ".....kBBbWbbnkuUUz....",
            "......kBbbbnnkzuzUzzkk",
            ".....knnnNNkk..zuuUUWW",
            "......kNknk.....zzuzKk",
            ".....kNk.knk......zuz.",
            ".....kNk..kNk......z..",
            "...kkNk....kNkk.......",
            "..kDDIk...kAAWAk......",
            "..kaaaMk..kaMMMk......",
            "...kkkk....kkkk.......",
        ]),
        // Frame 10
        .compile([
            "......kkkkk.....kWWK..",
            ".....kWWBBBk....zuk...",
            "....kWBBBBbnk..zuUz...",
            "...kbBIIIIInk..zuz....",
            "...knbSSSSKSz.zuz.....",
            "...knnSSSpKszzUuz.....",
            "....kkzsSSsz.zuz......",
            "...k..zsSsszzUuz......",
            "..knkeCCCcceBuz.......",
            "...kBBBBBBbnkz........",
            "....kWWWWWIwk.........",
            "....kBBbWbbnk.........",
            ".....kBbbbnnk.........",
            ".....knnnNNk..........",
            "......kNknk...........",
            "......kNkknk..........",
            "......kNkkNk..........",
            "......kNkkNk..........",
            ".....kNk.kNkk.........",
            "....kDDIkAAWAk........",
            "....kaaaMaMMMk........",
            ".....kkkkkkkk.........",
        ]),
        // Frame 11
        .compile([
            "......................",
            "......................",
            "........kkkkk.........",
            ".......kWWBBBk........",
            "......kWBBBBbnk.......",
            ".....kbBIIIIInk.......",
            ".....knbSSSSKSz.......",
            ".....knnSSSpKsz.......",
            "......kkzsSSsz........",
            "........zsSssz........",
            "......keCCCcce........",
            ".....kBBBBBbnk........",
            ".....kWWWWWIwk........",
            ".....kBBbWbbnBk.......",
            "......kBbbbnnuUz......",
            ".....knnnNNkkzuUz.....",
            "......kNknk...zuUz....",
            ".....kNk.knk..zuUz....",
            "..kkkNk...kNkkkzuUz.k.",
            ".kDDIk....kAAWAkzuUzWk",
            ".kaaaMk...kaMMMkkWKWWk",
            "..kkkk.....kkkk..k.kk.",
        ]),
    ]

    /// Scene 0 — Hockey Player 2 (22×22, 12 frames: 8-frame athletic skating + wind-up, slap-shot, victory, stunned recoil).
    private static let hockeyCrimsonFrames: [PixelSprite] = [
        // Frame 0
        .compile([
            "........zzz...........",
            ".......zYYGz..........",
            "......vzGGgz..........",
            ".....vRRRRrmv.........",
            "....vrRRrrrrmv........",
            "....kIWWIIIwwk........",
            ".....kmSSSSKSz........",
            "......vSSSpKsz........",
            ".......zsSSsz.........",
            "......zYYYGGz.........",
            ".....vRRRRRrmv........",
            ".....vRRRRRrmRv.......",
            "....vmWWWWWIwvUz......",
            ".....vkRRRRrmvuUz.....",
            ".....vmmmddvv.zuz.....",
            "......vdvmv...zuUz....",
            ".....vdv.vmv...zuUz...",
            ".....vdv.vdv....zuUz..",
            "...kvdv...vdvk..zuUzk.",
            "..kDDIk..kAAWAk..zuUWk",
            "..kaaaMk.kaMMMk..kWKWk",
            "...kkkk...kkkk....k.k.",
        ]),
        // Frame 1
        .compile([
            ".......zYYGz..........",
            "......vzGGgz..........",
            ".....vRRRRrmv.........",
            "....vrRRrrrrmv........",
            "....kIWWIIIwwk........",
            ".....kmSSSSKSz........",
            "......vSSSpKsz........",
            ".......zsSSsz.........",
            "......zYYYGGz.........",
            ".....vRRRRRrmv........",
            ".....vRRRRRrmRv.......",
            "....vmWWWWWIwvUz......",
            ".....vkRRRRrmvuUz.....",
            ".....vmmmddvvzuUz.....",
            "......vdvmv...zuUz....",
            ".....vdv.vmv..zuUz....",
            ".....vdv.vdv...zuUz...",
            "....vdv..vdv...zuUz...",
            "...kDDIk.vdvk...zuUzk.",
            "...kaaaMkAAWAk..zuUzWk",
            "....kkkkkaMMMk..kWKWWk",
            ".........kkkk....k.kk.",
        ]),
        // Frame 2
        .compile([
            ".......zzz............",
            "......zYYGz...........",
            ".....vzGGgz...........",
            "....vRRRRrmv..........",
            "...vrRRrrrrmv.........",
            "...kIWWIIIwwk.........",
            "....kmSSSSKSz.........",
            ".....vSSSpKsz.........",
            "......zsSSsz..........",
            ".....zYYYGGz..........",
            "....vRRRRRrmv.........",
            "....vRRRRRrmRv........",
            "...vmWWWWWIwvUz.......",
            "....vkRRRRrmvuUz......",
            ".....vmmmddv.zuz......",
            "......vdvmv..zuUz.....",
            "......vdvmv...zuz.....",
            "......vdvdv...zuUz....",
            "......vdvdvk...zuz.k..",
            ".....kDDAAWAk..zuUzWk.",
            ".....kaaaMMMk..kWKWWk.",
            "......kkkkkk....k.kk..",
        ]),
        // Frame 3
        .compile([
            "........zzz...........",
            ".......zYYGz..........",
            "......vzGGgz..........",
            ".....vRRRRrmv.........",
            "....vrRRrrrrmv........",
            "....kIWWIIIwwk........",
            ".....kmSSSSKSz........",
            "......vSSSpKsz........",
            ".......zsSSsz.........",
            "......zYYYGGz.........",
            ".....vRRRRRrmv........",
            ".....vRRRRRrmRv.......",
            "....vmWWWWWIwvUz......",
            ".....vkRRRRrmvuUz.....",
            ".....vmmmddvv.zuz.....",
            "......vdvmv...zuUz....",
            ".......vdvmv...zuUz...",
            ".......vdvdvk...zuUz..",
            "......vdvAAWAk..zuUzk.",
            ".....kDDIaMMMk...zuUWk",
            ".....kaaaMkkk....kWKWk",
            "......kkkk........k.k.",
        ]),
        // Frame 4
        .compile([
            "......................",
            "........zzz...........",
            ".......zYYGz..........",
            "......vzGGgz..........",
            ".....vRRRRrmv.........",
            "....vrRRrrrrmv........",
            "....kIWWIIIwwk........",
            ".....kmSSSSKSz........",
            "......vSSSpKsz........",
            ".......zsSSsz.........",
            "......zYYYGGz.........",
            ".....vRRRRRrmv........",
            ".....vRRRRRrmRv.......",
            "....vmWWWWWIwvUz......",
            ".....vkRRRRrmvuUz.....",
            ".....vmmmddvvzuUz.....",
            "......vdvmv...zuUz....",
            ".......vmdv...zuUz....",
            "....kkvdvvdvk..zuUzk..",
            "...kAAWAkkDDIk.zuUzWk.",
            "...kaMMMkkaaaMkkWKWWk.",
            "....kkkk..kkkk..k.kk..",
        ]),
        // Frame 5
        .compile([
            ".......zzz............",
            "......zYYGz...........",
            ".....vzGGgz...........",
            "....vRRRRrmv..........",
            "...vrRRrrrrmv.........",
            "...kIWWIIIwwk.........",
            "....kmSSSSKSz.........",
            ".....vSSSpKsz.........",
            "......zsSSsz..........",
            ".....zYYYGGz..........",
            "....vRRRRRrmv.........",
            "....vRRRRRrmRv........",
            "...vmWWWWWIwvUz.......",
            "....vkRRRRrmvuUz......",
            ".....vmmmddv.zuz......",
            "......vdvmv..zuUz.....",
            ".......vmv....zuz.....",
            ".....kvdvdv...zuUz....",
            "....kAAWAvdv...zuz.k..",
            "....kaMMMDDIk..zuUzWk.",
            ".....kkkkaaaMk.kWKWWk.",
            ".........kkkk...k.kk..",
        ]),
        // Frame 6
        .compile([
            "......zYYGz...........",
            ".....vzGGgz...........",
            "....vRRRRrmv..........",
            "...vrRRrrrrmv.........",
            "...kIWWIIIwwk.........",
            "....kmSSSSKSz.........",
            ".....vSSSpKsz.........",
            "......zsSSsz..........",
            ".....zYYYGGz..........",
            "....vRRRRRrmv.........",
            "....vRRRRRrmRv........",
            "...vmWWWWWIwvUz.......",
            "....vkRRRRrmvuUz......",
            ".....vmmmddvzuUz......",
            "......vdvmv..zuUz.....",
            ".......vmv...zuUz.....",
            ".......vdv....zuUz....",
            ".......vdv....zuUz....",
            "......vdvdv....zuUzk..",
            ".....kAAWAIk...zuUzWk.",
            ".....kaMMMaMk..kWKWWk.",
            "......kkkkkk....k.kk..",
        ]),
        // Frame 7
        .compile([
            "........zzz...........",
            ".......zYYGz..........",
            "......vzGGgz..........",
            ".....vRRRRrmv.........",
            "....vrRRrrrrmv........",
            "....kIWWIIIwwk........",
            ".....kmSSSSKSz........",
            "......vSSSpKsz........",
            ".......zsSSsz.........",
            "......zYYYGGz.........",
            ".....vRRRRRrmv........",
            ".....vRRRRRrmRv.......",
            "....vmWWWWWIwvUz......",
            ".....vkRRRRrmvuUz.....",
            ".....vmmmddvv.zuz.....",
            "......vdvmv...zuUz....",
            "......vdvvmv...zuUz...",
            "......vdvvdv....zuUz..",
            ".....vdv.vdvk...zuUzk.",
            "....kDDIkAAWAk...zuUWk",
            "....kaaaMaMMMk...kWKWk",
            ".....kkkkkkkk.....k.k.",
        ]),
        // Frame 8
        .compile([
            "......................",
            ".......zzz............",
            "......zYYGz...........",
            ".....vzGGgz...........",
            "....vRRRRrmv..........",
            "...vrRRrrrrmv.........",
            "...kIWWIIIwwk.........",
            "....kmSSSSKSz.........",
            ".....vSSSpKsz.........",
            "......zsSSsz..........",
            ".....zYYYGGz..........",
            "....vRRRRRrmv.........",
            "....vRRRRRrmv.........",
            "...zUuWWWWImv.........",
            "..zUuzRRRRrmv.........",
            "..zUuzmmmddv..........",
            ".zUuz.vdvmv...........",
            ".zUuzvdv.vmv..........",
            "zUuzkvdv.vdvk.........",
            ".KWWDIv.kAAWAk........",
            "..kaaaMkkaMMMk........",
            "...kkkk..kkkk.........",
        ]),
        // Frame 9
        .compile([
            ".........zzz..........",
            "........zYYGz.........",
            ".......vzGGgz.........",
            "......vRRRRrmv........",
            ".....vrRRrrrrmv.......",
            ".....kIWWIIIwwk.......",
            "......kmSSSSKSz.......",
            ".......vSSSpKsz.......",
            "........zsSSsz........",
            "......vzYYYGGz........",
            ".....vRRRRRrmvz.......",
            ".....vRRRRRrmRUzz.....",
            ".....kWWWWWIwvuUUz....",
            "......kRRRRrmvzuzUzzkk",
            ".....vmmmddvv..zuuUUWW",
            "......vdvmv.....zzuzKk",
            ".....vdv.vmv......zuz.",
            ".....vdv..vdv......z..",
            "...kvdv....vdvk.......",
            "..kDDIk...kAAWAk......",
            "..kaaaMk..kaMMMk......",
            "...kkkk....kkkk.......",
        ]),
        // Frame 10
        .compile([
            "......zYYGz.....kWWK..",
            ".....vzGGgz.....zuk...",
            "....vRRRRrmv...zuUz...",
            "...vrRRrrrrmv..zuz....",
            "...kIWWIIIwwk.zuz.....",
            "....kmSSSSKSzzUuz.....",
            ".....vSSSpKszzuz......",
            "...v..zsSSszzUuz......",
            "..vmvzYYYGGzRuz.......",
            "...vRRRRRRrmvz........",
            "....vRRRRRrmv.........",
            "....kWWWWWIwk.........",
            ".....kRRRRrmv.........",
            ".....vmmmddv..........",
            "......vdvmv...........",
            "......vdvvmv..........",
            "......vdvvdv..........",
            "......vdvvdv..........",
            ".....vdv.vdvk.........",
            "....kDDIkAAWAk........",
            "....kaaaMaMMMk........",
            ".....kkkkkkkk.........",
        ]),
        // Frame 11
        .compile([
            "......zzz.............",
            ".....zYYGz............",
            "....vzGGgz............",
            "...vRRRRrmv...........",
            "..vrRRrrrrmv..........",
            "..kIWWIIIwwk..........",
            "...kmSSSSKSz..........",
            "....vSSSpKsz..........",
            ".....zsSSsz...........",
            "....zYYYGGzv..........",
            "....vRRRRRrmv.........",
            "....vRRRRRrmmv........",
            "....kWWWWWIwUz........",
            ".....kRRRRrmuUzz......",
            ".....vmmmddvzuUUz.....",
            "......vdvmv..zuuUz.k..",
            ".....vdv.vmv..zzuUzWk.",
            ".....vdv.vdv...kWKWWk.",
            "....vdv...vdvk..k.kk..",
            "...kDDIk.kAAWAk.......",
            "...kaaaMkkaMMMk.......",
            "....kkkk..kkkk........",
        ]),
    ]

    /// Scene 0 — Checkered Red-White Hockey Goal Net (16×18, opening left to catch the glowing `λ` puck).
    private static let hockeyGoalSprite: PixelSprite = .compile([
        ".kvvvvvvvvv.....",
        "kWrRRRRRRRrv....",
        "vRrrrrrrrrmrv...",
        "vRrIvIvIvIvmrv..",
        "vRrkIkIkIkIvmrv.",
        "vRrIxIkIxIkIxmrv",
        "vRrxIkIxIkIxImrv",
        "vRrIkIxIkIxIkmrv",
        "vRrkIxIkIxIkImrv",
        "vRrIxIkIxIkIxmrv",
        "vRrxwkwxwkwxwmrv",
        "vRrwkwxwkwxwkmrv",
        "vRrkwxwkwxwkwmrv",
        "vRrwxwkwxwkwxmrv",
        "vRrxwkwxwkwxwmrv",
        "vRmmmmmmmmmmmmrv",
        "vrrrrrrrrrrrrrrv",
        ".vvvvvvvvvvvvvv.",
    ])

    /// Scene 0 — Glowing Crystal `λ` Puck (9×9, 2 shimmer frames).
    private static let lambdaPuckFrames: [PixelSprite] = [
        // Frame 0
        .compile([
            "..kkCkk..",
            ".kQqqqQk.",
            "kQqWqqqQk",
            "kqqqWqqqk",
            "kqqqWWqqk",
            "kqqWqWqqk",
            "kQqWqqWQk",
            ".kQqqqQk.",
            "..kkkkk..",
        ]),
        // Frame 1
        .compile([
            "..kkWkk..",
            ".kCqqqCk.",
            "kCqWqqqCk",
            "kqqqWqqqk",
            "kqqqWWqqk",
            "kqqWqWqqk",
            "kCqWqqWCk",
            ".kCqqqCk.",
            "..kkkkk..",
        ]),
    ]

    /// Scene 1 — Alpine Skier (24×22, 14 frames: 8-frame carving/tuck + air launch, grab spin, landing squash, snow tumble, shake-off, triumph wave).
    private static let skierFrames: [PixelSprite] = [
        // Frame 0
        .compile([
            "........................",
            "..........kkeee.........",
            ".........kWWTTTe........",
            "........eTTTTTtje.......",
            ".......etTtttttje.......",
            ".......ejeeWYGoCe.......",
            "........ejtSpSse........",
            ".........eesSssz........",
            "........vRRGRmz.........",
            ".......eTTTTttte........",
            ".......eTttttjje........",
            ".......vRtWWWWjRv.......",
            "......katttIIjjMk.......",
            ".....kakeTtttjeMk.......",
            "....kak.kNeenekMk.......",
            "...kak...kNkknkkMk......",
            "..kak...kkNk.kNkMk......",
            ".kak...kNNk.kNkkMk..v.v.",
            "..kvvvkDDRvkAAWkMkvvRvRv",
            "..vrrrIIIIIIIIIIIrrrvWv.",
            ".vRRRWWWWWWWWWWWWWRRRk..",
            "..vaaaMMMMMMMMMMMaaav...",
        ]),
        // Frame 1
        .compile([
            "..........kkeee.........",
            ".........kWWTTTe........",
            "........eTTTTTtje.......",
            ".......etTtttttje.......",
            ".......ejeeWYGoCe.......",
            "........ejtSpSse........",
            ".........eesSssz........",
            "........vRRGRmz.........",
            ".......eTTTTttte........",
            ".......eTttttjje........",
            ".......vRtWWWWjRv.......",
            "......katttIIjjMk.......",
            ".....kakeTtttjeMk.......",
            ".....kakkNeene.kMk......",
            "....kak..kNkknkkMk......",
            "...kak...kNk.kNkMk......",
            "...kak..kNk.kNkkMk......",
            "..kak..kNk..kNk.kMk.v.v.",
            "...kvvkDDRvkAAWkkMkvRvRv",
            "..vrrrIIIIIIIIIIIrrrvWv.",
            ".vRRRWWWWWWWWWWWWWRRRk..",
            "..vaaaMMMMMMMMMMMaaav...",
        ]),
        // Frame 2
        .compile([
            "........................",
            "..........kkeee.........",
            ".........kWWTTTe........",
            "........eTTTTTtje.......",
            ".......etTtttttje.......",
            ".......ejeeWYGoCe.......",
            "........ejtSpSse........",
            ".........eesSssz........",
            "........vRRGRmz.........",
            ".......eTTTTttte........",
            ".......eTttttjje........",
            ".......vRtWWWWjRv.......",
            "......katttIIjjMk.......",
            ".....kakeTtttjeMk.......",
            "....kak.kNeene.kMk......",
            "....kak..kNkknkkMk......",
            "...kak..kkNk.kNkMk......",
            "..kak..kNNk.kNk.kMk.v.v.",
            "...kvvkDDRvkAAWkkMkvRvRv",
            "..vrrrIIIIIIIIIIIrrrvWv.",
            ".vRRRWWWWWWWWWWWWWRRRk..",
            "..vaaaMMMMMMMMMMMaaav...",
        ]),
        // Frame 3
        .compile([
            "........................",
            "...........kkeee........",
            "..........kWWTTTe.......",
            ".........eTTTTTtje......",
            "........etTtttttje......",
            "........ejeeWYGoCe......",
            ".........ejtSpSse.......",
            "..........eesSssz.......",
            ".........vRRGRmz........",
            "........eTTTTttte.......",
            "........eTttttjje.......",
            "........vRtWWWWjRv......",
            ".......katttIIjjMk......",
            "......kakeTtttjeMk......",
            ".....kak.kNeene.kMk.....",
            ".....kak..kNkknkkMk.....",
            "....kak..kkNk.kNkkMk....",
            "...kak..kNNk.kNk.kMkv.v.",
            "...vkvkkDDRvkAAWkvkMRvRv",
            "..vrrrIIIIIIIIIIIrrMvWv.",
            ".vRRRWWWWWWWWWWWWWRRRk..",
            "..vaaaMMMMMMMMMMMaaav...",
        ]),
        // Frame 4
        .compile([
            "........................",
            "........................",
            "...........kkeee........",
            "..........kWWTTTe.......",
            ".........eTTTTTtje......",
            "........etTtttttje......",
            "........ejeeWYGoCe......",
            ".........ejtSpSse.......",
            "..........eesSssz.......",
            "..........vRRGRmv.......",
            ".........eTTTTttte......",
            ".........eTttttjje......",
            ".........vRtWWWWjRv.....",
            "........katttIIjjMk.....",
            ".......kakeTtttjekMk....",
            "......kakkNeenee.kMk....",
            "......kakkkNkknk..kMk...",
            ".....kakkNNNkkNNk.kMk.v.",
            "...vvvkkDDRkkAAWkvvkMkRv",
            "..vrrrIIIIIIIIIIIrrrkWv.",
            ".vRRRWWWWWWWWWWWWWRRRk..",
            "..vaaaMMMMMMMMMMMaaav...",
        ]),
        // Frame 5
        .compile([
            "........................",
            "..........kkeee.........",
            ".........kWWTTTe........",
            "........eTTTTTtje.......",
            ".......etTtttttje.......",
            ".......ejeeWYGoCe.......",
            "........ejtSpSse........",
            ".........eesSssz........",
            "........vRRGRmz.........",
            ".......eTTTTttte........",
            ".......eTttttjje........",
            ".......vRtWWWWjRv.......",
            "......katttIIjjMk.......",
            ".....kakeTtttjeMk.......",
            "....kak.kNeene.kMk......",
            "....kak..kNkknkkMk......",
            "...kak..kkNk.kNkMk......",
            "..kak..kNNk.kNk.kMk.v.v.",
            "...kvvkDDRvkAAWkkMkvRvRv",
            "..vrrrIIIIIIIIIIIrrrvWv.",
            ".vRRRWWWWWWWWWWWWWRRRk..",
            "..vaaaMMMMMMMMMMMaaav...",
        ]),
        // Frame 6
        .compile([
            "........................",
            "........................",
            "........................",
            "............kkeee.......",
            "...........kWWTTTe......",
            "..........eTTTTTtje.....",
            ".........etTtttttje.....",
            ".........ejeeWYGoCe.....",
            "..........ejtSpSse......",
            "...........eesSssz......",
            "...........vvzzzz.......",
            ".....kkk..vRRGRmv.......",
            "....kMMMkeTTTTttte......",
            ".....kaaaMMMMMtjje......",
            "......kkkaaaaaMMMRv.....",
            ".........kkttIaaav......",
            ".........kkeekkkk.......",
            "........kNNkknNk....v.v.",
            "...vvvkkDDRNkAAWkvvvRvRv",
            "..vrrrIIIIINIIINIrrrvWv.",
            ".vRRRWWWWWWWWWWWWWRRRk..",
            "..vaaaMMMMMMMMMMMaaav...",
        ]),
        // Frame 7
        .compile([
            "........................",
            "........................",
            "............kkeee.......",
            "...........kWWTTTe......",
            "..........eTTTTTtje.....",
            ".........etTtttttje.....",
            ".........ejeeWYGoCe.....",
            "..........ejtSpSse......",
            "...........eesSssz......",
            "...........vvzzzz.......",
            ".....kkk..vRRGRmv.......",
            "....kMMMkeTTTTttte......",
            ".....kaaaMMMMMtjje......",
            "......kkkaaaaaMMMRv.....",
            ".........kkttIaaav......",
            "..........keekkkk.......",
            ".........kNkknk.........",
            "........kNNNkkNk....v.v.",
            "...vvvkkDDRNkAAWkvvvRvRv",
            "..vrrrIIIIIIIIIIIrrrvWv.",
            ".vRRRWWWWWWWWWWWWWRRRk..",
            "..vaaaMMMMMMMMMMMaaav...",
        ]),
        // Frame 8
        .compile([
            "..........kkeee.........",
            ".........kWWTTTe........",
            "........eTTTTTtje.......",
            ".......etTtttttje.......",
            ".......ejeeWYGoCe.......",
            "........ejtSpSse........",
            ".........eesSssz........",
            "........vRRGRmz.........",
            ".......eTTTTttte........",
            "......vRTttttjjRv.......",
            "......kMttWWWWjMk.......",
            ".....kMktttIIjjkMk......",
            "....kMk.eTtttje.kMk.....",
            "....kMk.kNeene..kMkvv.v.",
            "...kMk...kNkknk.vkMrrvRv",
            "..kMk...kkNkvkNkrrrMWWv.",
            "...k...kNNkvrNrrvWWMMk..",
            "......kDDRrrAAWWMMMkk...",
            "....vvrrrvWWWMMMkkk.....",
            "...vrrvWWWkMMkkk........",
            "....vWWkMMMkk...........",
            ".....kMMkkk.............",
        ]),
        // Frame 9
        .compile([
            "..........kkeee.........",
            ".........kWWTTTe........",
            "........eTTTTTtje.......",
            ".......etTtttttje.......",
            ".......ejeeWYGoCe.......",
            "....k...ejtSpSse........",
            "...kMkk..eesSssz........",
            "....kMMk.vRRGRmv........",
            ".....kkMkTTTTttte.......",
            ".......kMTttttjTe.......",
            "........kttWWWWjTe......",
            "........etttIIjjTevv....",
            ".........eTtttjeeTRRv...",
            "........kNeeneRRRRGWWk..",
            ".......kNNNRRNvWWWMMk...",
            ".....vkDDRNvAAWMMMkk....",
            "....vRRkWWWMMMMkkk......",
            ".....vWWMMMkkkk.........",
            ".....kMMkkk.............",
            "......kk................",
            "........................",
            "........................",
        ]),
        // Frame 10
        .compile([
            "........................",
            "........................",
            "........................",
            "...........kkeee........",
            "..........kWWTTTe.......",
            ".........eTTTTTtje......",
            "........etTtttttje......",
            "........ejeeWYGoCe......",
            ".........ejtSpSse.......",
            "..........eesSssz.......",
            "..........vvzzzz........",
            ".........vRRGRmv........",
            "........eTTTTttte.......",
            ".......vRTttttjjRv......",
            ".......kMttWWWWjMk......",
            "......kMkettIIjekMk.....",
            ".....kMkkkeekke..kMk....",
            ".....kMkNNkknNk..kMkv.v.",
            "...vkMkDDRNkAAWkkvkMRvRv",
            "..vrMrIIIINIIINIIrrrMWv.",
            ".vRRRWWWWWWWWWWWWWRRRk..",
            "..vaaaMMMMMMMMMMMaaav...",
        ]),
        // Frame 11
        .compile([
            "........................",
            "........................",
            "....................vk..",
            "...................vRWk.",
            "...................vrMk.",
            "..................vrvWk.",
            "..................vrWk..",
            ".................vrWk...",
            "................vrvWk...",
            ".....keeeee....vrvWk....",
            "....kWTTTTTe...vrWk.....",
            "...eTTtttttje.vrWk......",
            "...etteYGoCekkkvkk......",
            "..kWWWSpSSSWWWIIIIkk....",
            "..kWWRRGRRwWIIIIIwwwk...",
            ".kWWIIIIwwwIIIIwwwxxxk..",
            "..kIIIwwwxxIIwwwwxxxxk..",
            ".kWIwwwwxxxwwwwxxxxxxk..",
            "..kIwwxxxxwwwxxxxxxxk...",
            "..kIIIIIwwwwwwxxxxxxk...",
            "...kkwwwwwwxxxxxxxkk....",
            ".....kkkwxxxxxxkkk......",
        ]),
        // Frame 12
        .compile([
            "........................",
            "........................",
            "..........kkeee.........",
            ".........kWWTTTe........",
            "........eTTTTTtje.......",
            ".......etTtttttje.......",
            ".......ejeeWYGoCe.......",
            "........ejtSpSse........",
            ".........eesSssz........",
            ".........vRRGRmv........",
            "........eTTTTttte.......",
            "........eTttttjje.......",
            "........vRtWWWWjRv......",
            ".......katttIIjjMk......",
            "......kakeTtttjeMk......",
            ".....kakkNeenee.kMk.....",
            "....kak.kkNkknk.kMk.....",
            "...kak.kNNNkkNNk.kMkv.v.",
            "...vkvkDDRkkAAWkkkMkRvRv",
            "..vrrrIIIIIIIIIIIrrrvWv.",
            ".vRRRWWWWWWWWWWWWWRRRk..",
            "..vaaaMMMMMMMMMMMaaav...",
        ]),
        // Frame 13
        .compile([
            "...................kMk..",
            "..........kkeee...kMk...",
            ".........kWWTTTe..kMk...",
            "........eTTTTTtjekMk....",
            ".......etTtttttjekMk....",
            ".......ejeeWYGoCeMGz....",
            "........ejtSpSseeTz.....",
            ".........eesSsszTe......",
            "........vRRGRmzeTe......",
            ".......eTTTTtttTe.......",
            ".......eTttttjTe........",
            ".......vRtWWWWje........",
            ".......kattIIjje........",
            "......kakTtttje.........",
            ".....kakkNeene..........",
            "....kak..kNkknk.........",
            "...kak..kkNk.kNk........",
            "..kak..kNNk.kNk.....v.v.",
            "...kvvkDDRvkAAWkkvvvRvRv",
            "..vrrrIIIIIIIIIIIrrrvWv.",
            ".vRRRWWWWWWWWWWWWWRRRk..",
            "..vaaaMMMMMMMMMMMaaav...",
        ]),
    ]

    /// Scene 1 — Sculpted Snow Jump Ramp with Wooden Side Support (24×12).
    private static let skiRampSprite: PixelSprite = .compile([
        "......................k.",
        "....................kkWk",
        "..................kkWWIk",
        "................kkWWIIwk",
        "..............kkWWIIwwuz",
        "...........kkkWWIIwwUuuz",
        ".........kkWWWIIwwwuUuuz",
        ".......kkWWIIIwwwwxuUuuz",
        "....kkkWWIIwwwwwxxxuUuuz",
        ".kkkWWWIIwwwwwxxxxxuUuuz",
        "kWWWIIIwwwwxxxxxxxxuUuuz",
        ".kkkkkkkkkkkkkkkkkkzzzz.",
    ])

    /// Scene 1 — Layered Snow-Capped Alpine Pine Tree (15×19).
    private static let snowPineSprite: PixelSprite = .compile([
        "......kkk......",
        ".....kWWIk.....",
        "....ePWWILe....",
        "....kwPEEwk....",
        "...ePPPEELLe...",
        "....eeWWIee....",
        "....ePWWILe....",
        "...kwPPEELwk...",
        "..ePPPPEELLLe..",
        ".ePPPPWWILLLLe.",
        "..eeePWWILeee..",
        "...kwPPEELwk...",
        "..ePPPPEELLLe..",
        ".ePPPPPEELLLLe.",
        "ePPPPPPEELLLLLe",
        ".eeeeeUuyeeeee.",
        ".....zUuyz.....",
        ".....zUuyz.....",
        "......zzz......",
    ])

    /// Scene 2 — Winter Angler Waddling Walk with Empty Bucket (22×22, 8 frames).
    private static let anglerWalkEmptyFrames: [PixelSprite] = [
        // Frame 0
        .compile([
            ".z....kkk.............",
            "zUz..kWWIk............",
            "zUuz.kIIwk............",
            ".zuzeTTTtje...........",
            ".zUutTttttje..........",
            "..zFFFFFFffz..........",
            "..zFfSSSSKSz..........",
            "..zffSSSpKsz..........",
            "...zfusSSsz...........",
            "...zUuzzzz............",
            "....zFFFffz...........",
            "...vRRrrFmmv..........",
            "...vRRrrfmrrvv........",
            "..vRRRrrFmmvrrvkkkk...",
            "..vRRRrrfmmvvvrMMMMk..",
            "..zFFFFFfffz..vMMaak..",
            "...zzzNznNz...zUUuyz..",
            "....kNk.knNk..kMMaak..",
            "...zfNkzFFFz..zUUuyz..",
            "...zyyyzuUuuz..zzzz...",
            "...zuuuuyyyyz.........",
            "....zzzzzzzz..........",
        ]),
        // Frame 1
        .compile([
            ".z...kWWIk............",
            "zUz..kIIwk............",
            "zUuzeTTTtje...........",
            ".zuztTttttje..........",
            ".zUFFFFFFffz..........",
            "..zFfSSSSKSz..........",
            "..zffSSSpKsz..........",
            "...zfzsSSsz...........",
            "...zUuzzzz............",
            "....zFFFffz...........",
            "...vRRrrFmmv..........",
            "...vRRrrfmrrvvv.......",
            "..vRRRrrFmmvrrrvkkkk..",
            "..vRRRrrfmmvvvvrMMMMk.",
            "..zFFFFFfffz...vMMaak.",
            "...zzzNznNz....zUUuyz.",
            ".....kNknNk....kMMaak.",
            "....zfNknNk....zUUuyz.",
            "....zyyFFFz.....zzzz..",
            "....zuuuUuuz..........",
            ".....zzyyyyz..........",
            ".......zzzz...........",
        ]),
        // Frame 2
        .compile([
            ".z....kkk.............",
            "zUz..kWWIk............",
            "zUuz.kIIwk............",
            ".zuzeTTTtje...........",
            ".zUutTttttje..........",
            "..zFFFFFFffz..........",
            "..zFfSSSSKSz..........",
            "..zffSSSpKsz..........",
            "...zfusSSsz...........",
            "...zUuzzzz............",
            "....zFFFffz...........",
            "...vRRrrFmmv..........",
            "...vRRrrfmrrvv........",
            "..vRRRrrFmmvrrvkkkk...",
            "..vRRRrrfmmvvvrMMMMk..",
            "..zFFFFFfffz..vMMaak..",
            "...zzzNznNz...zUUuyz..",
            "......knNk....kMMaak..",
            ".....zFFFz....zUUuyz..",
            ".....zuUuuz....zzzz...",
            ".....zyyyyz...........",
            "......zzzz............",
        ]),
        // Frame 3
        .compile([
            "......................",
            ".z....kkk.............",
            "zUz..kWWIk............",
            "zUuz.kIIwk............",
            ".zuzeTTTtje...........",
            ".zUutTttttje..........",
            "..zFFFFFFffz..........",
            "..zFfSSSSKSz..........",
            "..zffSSSpKsz..........",
            "...zfusSSsz...........",
            "...zUuzzzz............",
            "....zFFFffz...........",
            "...vRRrrFmmv..........",
            "...vRRrrfmrvv.........",
            "..vRRRrrFmmrrvkkkk....",
            "..vRRRrrfmmvvrMMMMk...",
            "..zFFFFFfffz.vMMaak...",
            "...zzzznNzz..zUUuyz...",
            "....zFFFNk...kMMaak...",
            "....zuUuuyz..zUUuyz...",
            "....zyyyyuuz..zzzz....",
            ".....zzzzzz...........",
        ]),
        // Frame 4
        .compile([
            ".z....kkk.............",
            "zUz..kWWIk............",
            "zUuz.kIIwk............",
            ".zuzeTTTtje...........",
            ".zUutTttttje..........",
            "..zFFFFFFffz..........",
            "..zFfSSSSKSz..........",
            "..zffSSSpKsz..........",
            "...zfusSSsz...........",
            "...zUuzzzz............",
            "....zFFFffz...........",
            "...vRRrrFmmv..........",
            "...vRRrrfmrrvv........",
            "..vRRRrrFmmvrrvkkkk...",
            "..vRRRrrfmmvvvrMMMMk..",
            "..zFFFFFfffz..vMMaak..",
            "...zzzznNzz...zUUuyz..",
            "....zknNNk....kMMaak..",
            "...zFFFkfNk...zUUuyz..",
            "...zuUuuyyyz...zzzz...",
            "...zyyyyuuuuz.........",
            "....zzzzzzzz..........",
        ]),
        // Frame 5
        .compile([
            ".z...kWWIk............",
            "zUz..kIIwk............",
            "zUuzeTTTtje...........",
            ".zuztTttttje..........",
            ".zUFFFFFFffz..........",
            "..zFfSSSSKSz..........",
            "..zffSSSpKsz..........",
            "...zfzsSSsz...........",
            "...zUuzzzz............",
            "....zFFFffz...........",
            "...vRRrrFmmv..........",
            "...vRRrrfmrrvvv.......",
            "..vRRRrrFmmvrrrvkkkk..",
            "..vRRRrrfmmvvvvrMMMMk.",
            "..zFFFFFfffz...vMMaak.",
            "...zzzNznNz....zUUuyz.",
            ".....zknNk.....kMMaak.",
            "....zFFFk......zUUuyz.",
            "....zuUuuz......zzzz..",
            "....zyyyyyz...........",
            ".....zzuuuuz..........",
            ".......zzzz...........",
        ]),
        // Frame 6
        .compile([
            ".z....kkk.............",
            "zUz..kWWIk............",
            "zUuz.kIIwk............",
            ".zuzeTTTtje...........",
            ".zUutTttttje..........",
            "..zFFFFFFffz..........",
            "..zFfSSSSKSz..........",
            "..zffSSSpKsz..........",
            "...zfusSSsz...........",
            "...zUuzzzz............",
            "....zFFFffz...........",
            "...vRRrrFmmv..........",
            "...vRRrrfmrrvv........",
            "..vRRRrrFmmvrrvkkkk...",
            "..vRRRrrfmmvvvrMMMMk..",
            "..zFFFFFfffz..vMMaak..",
            "...zzzNznNz...zUUuyz..",
            "......knNk....kMMaak..",
            ".....zFFFz....zUUuyz..",
            ".....zuUuuz....zzzz...",
            ".....zyyyyz...........",
            "......zzzz............",
        ]),
        // Frame 7
        .compile([
            "......................",
            ".z....kkk.............",
            "zUz..kWWIk............",
            "zUuz.kIIwk............",
            ".zuzeTTTtje...........",
            ".zUutTttttje..........",
            "..zFFFFFFffz..........",
            "..zFfSSSSKSz..........",
            "..zffSSSpKsz..........",
            "...zfusSSsz...........",
            "...zUuzzzz............",
            "....zFFFffz...........",
            "...vRRrrFmmv..........",
            "...vRRrrfmrvv.........",
            "..vRRRrrFmmrrvkkkk....",
            "..vRRRrrfmmvvrMMMMk...",
            "..zFFFFFfffz.vMMaak...",
            "...zzzNznNz..zUUuyz...",
            "....zfNFFFz..kMMaak...",
            "....zyyuUuuz.zUUuyz...",
            "....zuuyyyyz..zzzz....",
            ".....zzzzzz...........",
        ]),
    ]

    /// Scene 2 — Winter Angler Triumphant Walk with Wiggling Trout Tail in Bucket (22×22, 8 frames).
    private static let anglerWalkFishFrames: [PixelSprite] = [
        // Frame 0
        .compile([
            ".z....kkk.............",
            "zUz..kWWIk............",
            "zUuz.kIIwk............",
            ".zuzeTTTtje...........",
            ".zUutTttttje..........",
            "..zFFFFFFffz..........",
            "..zFfSSSSKSz..........",
            "..zffSSSpKsz..........",
            "...zfusSSsz...........",
            "...zUuzzzz............",
            "....zFFFffz.....e..e..",
            "...vRRrrFmmv...eCeeCe.",
            "...vRRrrfmrrvv..eWCe..",
            "..vRRRrrFmmvrrvkecqk..",
            "..vRRRrrfmmvvvrMMMMk..",
            "..zFFFFFfffz..vMMaak..",
            "...zzzNznNz...zUUuyz..",
            "....kNk.knNk..kMMaak..",
            "...zfNkzFFFz..zUUuyz..",
            "...zyyyzuUuuz..zzzz...",
            "...zuuuuyyyyz.........",
            "....zzzzzzzz..........",
        ]),
        // Frame 1
        .compile([
            ".z...kWWIk............",
            "zUz..kIIwk............",
            "zUuzeTTTtje...........",
            ".zuztTttttje..........",
            ".zUFFFFFFffz..........",
            "..zFfSSSSKSz..........",
            "..zffSSSpKsz..........",
            "...zfzsSSsz...........",
            "...zUuzzzz............",
            "....zFFFffz......e..e.",
            "...vRRrrFmmv....eCeeCe",
            "...vRRrrfmrrvvv..eWCe.",
            "..vRRRrrFmmvrrrvkecqk.",
            "..vRRRrrfmmvvvvrMMMMk.",
            "..zFFFFFfffz...vMMaak.",
            "...zzzNznNz....zUUuyz.",
            ".....kNknNk....kMMaak.",
            "....zfNknNk....zUUuyz.",
            "....zyyFFFz.....zzzz..",
            "....zuuuUuuz..........",
            ".....zzyyyyz..........",
            ".......zzzz...........",
        ]),
        // Frame 2
        .compile([
            ".z....kkk.............",
            "zUz..kWWIk............",
            "zUuz.kIIwk............",
            ".zuzeTTTtje...........",
            ".zUutTttttje..........",
            "..zFFFFFFffz..........",
            "..zFfSSSSKSz..........",
            "..zffSSSpKsz..........",
            "...zfusSSsz...........",
            "...zUuzzzz............",
            "....zFFFffz....e..e...",
            "...vRRrrFmmv..eCeeCe..",
            "...vRRrrfmrrvv.eWCe...",
            "..vRRRrrFmmvrrvecqk...",
            "..vRRRrrfmmvvvrMMMMk..",
            "..zFFFFFfffz..vMMaak..",
            "...zzzNznNz...zUUuyz..",
            "......knNk....kMMaak..",
            ".....zFFFz....zUUuyz..",
            ".....zuUuuz....zzzz...",
            ".....zyyyyz...........",
            "......zzzz............",
        ]),
        // Frame 3
        .compile([
            "......................",
            ".z....kkk.............",
            "zUz..kWWIk............",
            "zUuz.kIIwk............",
            ".zuzeTTTtje...........",
            ".zUutTttttje..........",
            "..zFFFFFFffz..........",
            "..zFfSSSSKSz..........",
            "..zffSSSpKsz..........",
            "...zfusSSsz...........",
            "...zUuzzzz............",
            "....zFFFffz...e..e....",
            "...vRRrrFmmv.eCeeCe...",
            "...vRRrrfmrvv.eWCe....",
            "..vRRRrrFmmrrvecqk....",
            "..vRRRrrfmmvvrMMMMk...",
            "..zFFFFFfffz.vMMaak...",
            "...zzzznNzz..zUUuyz...",
            "....zFFFNk...kMMaak...",
            "....zuUuuyz..zUUuyz...",
            "....zyyyyuuz..zzzz....",
            ".....zzzzzz...........",
        ]),
        // Frame 4
        .compile([
            ".z....kkk.............",
            "zUz..kWWIk............",
            "zUuz.kIIwk............",
            ".zuzeTTTtje...........",
            ".zUutTttttje..........",
            "..zFFFFFFffz..........",
            "..zFfSSSSKSz..........",
            "..zffSSSpKsz..........",
            "...zfusSSsz...........",
            "...zUuzzzz............",
            "....zFFFffz.....e..e..",
            "...vRRrrFmmv...eCeeCe.",
            "...vRRrrfmrrvv..eWCe..",
            "..vRRRrrFmmvrrvkecqk..",
            "..vRRRrrfmmvvvrMMMMk..",
            "..zFFFFFfffz..vMMaak..",
            "...zzzznNzz...zUUuyz..",
            "....zknNNk....kMMaak..",
            "...zFFFkfNk...zUUuyz..",
            "...zuUuuyyyz...zzzz...",
            "...zyyyyuuuuz.........",
            "....zzzzzzzz..........",
        ]),
        // Frame 5
        .compile([
            ".z...kWWIk............",
            "zUz..kIIwk............",
            "zUuzeTTTtje...........",
            ".zuztTttttje..........",
            ".zUFFFFFFffz..........",
            "..zFfSSSSKSz..........",
            "..zffSSSpKsz..........",
            "...zfzsSSsz...........",
            "...zUuzzzz............",
            "....zFFFffz......e..e.",
            "...vRRrrFmmv....eCeeCe",
            "...vRRrrfmrrvvv..eWCe.",
            "..vRRRrrFmmvrrrvkecqk.",
            "..vRRRrrfmmvvvvrMMMMk.",
            "..zFFFFFfffz...vMMaak.",
            "...zzzNznNz....zUUuyz.",
            ".....zknNk.....kMMaak.",
            "....zFFFk......zUUuyz.",
            "....zuUuuz......zzzz..",
            "....zyyyyyz...........",
            ".....zzuuuuz..........",
            ".......zzzz...........",
        ]),
        // Frame 6
        .compile([
            ".z....kkk.............",
            "zUz..kWWIk............",
            "zUuz.kIIwk............",
            ".zuzeTTTtje...........",
            ".zUutTttttje..........",
            "..zFFFFFFffz..........",
            "..zFfSSSSKSz..........",
            "..zffSSSpKsz..........",
            "...zfusSSsz...........",
            "...zUuzzzz............",
            "....zFFFffz....e..e...",
            "...vRRrrFmmv..eCeeCe..",
            "...vRRrrfmrrvv.eWCe...",
            "..vRRRrrFmmvrrvecqk...",
            "..vRRRrrfmmvvvrMMMMk..",
            "..zFFFFFfffz..vMMaak..",
            "...zzzNznNz...zUUuyz..",
            "......knNk....kMMaak..",
            ".....zFFFz....zUUuyz..",
            ".....zuUuuz....zzzz...",
            ".....zyyyyz...........",
            "......zzzz............",
        ]),
        // Frame 7
        .compile([
            "......................",
            ".z....kkk.............",
            "zUz..kWWIk............",
            "zUuz.kIIwk............",
            ".zuzeTTTtje...........",
            ".zUutTttttje..........",
            "..zFFFFFFffz..........",
            "..zFfSSSSKSz..........",
            "..zffSSSpKsz..........",
            "...zfusSSsz...........",
            "...zUuzzzz............",
            "....zFFFffz...e..e....",
            "...vRRrrFmmv.eCeeCe...",
            "...vRRrrfmrvv.eWCe....",
            "..vRRRrrFmmrrvecqk....",
            "..vRRRrrfmmvvrMMMMk...",
            "..zFFFFFfffz.vMMaak...",
            "...zzzNznNz..zUUuyz...",
            "....zfNFFFz..kMMaak...",
            "....zyyuUuuz.zUUuyz...",
            "....zuuyyyyz..zzzz....",
            ".....zzzzzz...........",
        ]),
    ]

    /// Scene 2 — Angler Casting Pose (24×22, rod tip at col 22, row 6).
    private static let anglerCastSprite: PixelSprite = .compile([
        "......kkk...............",
        ".....kWWIk..............",
        ".....kIIwk..............",
        "....eTTTtje.............",
        "...etTttttje............",
        "..zFFFFFFffz.........zz.",
        "..zFfSSSSKSz.......zzUUz",
        "..zffSSSpKsz.....zzUUzz.",
        "...zfzsSSsz....zzUuuz...",
        "....zzzzzz...zzUuuzz....",
        "....zFFFffzzzUuuzz......",
        "...vRRrrFmmUuuzz........",
        "...vRRrrfmmuzz..........",
        "..vRRRrrFmmz............",
        "..vRRRrrfmmv............",
        "..zFFFFFfffz............",
        "...zzzNznNz.............",
        "....kNk.knNk............",
        "...zfNkzFFFz............",
        "...zyyyzuUuuz...........",
        "...zuuuuyyyyz...........",
        "....zzzzzzzz............",
    ])

    /// Scene 2 — Angler Reeling / Arched Rod Pose (24×22, rod tip at col 20, row 2).
    private static let anglerReelSprite: PixelSprite = .compile([
        ".....kkk................",
        "....kWWIk...........z...",
        "....kIIwk..........zUz..",
        "...eTTTtje.......zzUz...",
        "..etTttttje.....zUUz....",
        ".zFFFFFFffz....zUuz.....",
        ".zFfSSSSKSz...zUuz......",
        ".zffSSSpKsz.zzUuz.......",
        "..zfzsSSsz.zUuuz........",
        "...zzzzzz.zUuzz.........",
        "...zFFFffzUuz...........",
        "..vRRrrFmmuz............",
        "..vRRrrfmmz.............",
        ".vRRRrrFmmv.............",
        ".vRRRrrfmmv.............",
        ".zFFFFFfffz.............",
        "..zzzNzznNk.............",
        "...zkNk.knNk............",
        "..zfNk.zFFFz............",
        "..zyyyzzuUuuz...........",
        "..zuuuuzyyyyz...........",
        "...zzzz.zzzz............",
    ])

    /// Scene 2 — Angler Dramatic Tug-of-War Pose (24×22, bent rod tip at col 20, row 4).
    private static let anglerTugHardSprite: PixelSprite = .compile([
        "....kkk.................",
        "...kWWIk.......zzz......",
        "...kIIwk.....zzUUuzz....",
        "..eTTTtje...zUUzzzuuz...",
        ".etTttttje.zUzz...zzuz..",
        "zFFFFFFffz.zUz......z...",
        "zFfSSSSKSzzUz...........",
        "zffSSSpKszzUz...........",
        ".zfzsSSszzUz............",
        "..zzzzzz.zUz............",
        "..zFFFffzUz.............",
        ".vRRrrFmmz..............",
        ".vRRrrfmmv..............",
        "vRRRrrFmmv..............",
        "vRRRrrfmmv..............",
        "zFFFFFfffNk.............",
        ".zzzzNzzznNk............",
        "...zkNk.knNk............",
        "..zfNk..zFFFz...........",
        "..zyyyz.zuUuuz..........",
        "..zuuuuzzyyyyz..........",
        "...zzzz..zzzz...........",
    ])

    /// Scene 2 — Angler Anticipation Crouch Pose (24×22).
    private static let anglerCrouchSprite: PixelSprite = .compile([
        "........................",
        "........................",
        "......kkk...............",
        ".....kWWIk..............",
        ".....kIIwk..............",
        "....eTTTtje.............",
        "...etTttttje.......z....",
        "..zFFFFFFffz.....zzUz...",
        "..zFfSSSSKSz....zUUz....",
        "..zffSSSpKsz...zUzz.....",
        "...zfzsSSsz..zzUz.......",
        "....zzzzzz..zUUz........",
        "....zFFFffzzUzz.........",
        "...vRRrrFmmUz...........",
        "...vRRrrfmmz............",
        "..vRRRrrFmmv............",
        "..zFFFFFfffz............",
        "...zzNzzznNk............",
        "...zfNkzFFFz............",
        "...zyyyzuUuuz...........",
        "...zuuuuyyyyz...........",
        "....zzzzzzzz............",
    ])

    /// Scene 2 — Angler Joyful Celebration Hop Pose (24×22).
    private static let anglerJoyHopSprite: PixelSprite = .compile([
        ".....kWWIk........z.....",
        ".....kIIwk.......zUz....",
        "....eTTTtje.....zUz.....",
        "...etTttttje...zUz......",
        "..zFFFFFFffz..zUuz......",
        "..zFfSSSSKSz..zuz.......",
        "..zffSSSpKsz.zuz........",
        "...zfzsSSsz.zUuz........",
        "....zzzzzz.zUuz.........",
        "....zFFFffzUuz..........",
        "...vRRrrFmmuz...........",
        "...vRRrrfmmz............",
        "..vRRRrrFmmv............",
        "..vRRRrrfmmv............",
        "..zFFFFFfffz............",
        "...zzzNznNz.............",
        ".....kNknNk.............",
        "....kNk.knNk............",
        "...zfNkzFFFz............",
        "...zyyyzuUuuz...........",
        "...zuuuuyyyyz...........",
        "....zzzzzzzz............",
    ])

    /// Scene 2 — Strapped Wooden Bucket (Empty, 9×9).
    private static let bucketEmptySprite: PixelSprite = .compile([
        ".........",
        "...kkk...",
        ".zkMMMkz.",
        "zUUUuuyyz",
        "kMMMaaaak",
        "zUUUuuyyz",
        ".zMMaaaz.",
        ".zUUuuyz.",
        "..zzzzz..",
    ])

    /// Scene 2 — Strapped Wooden Bucket with Wiggling Silver-Cyan Trout Tail (9×12, 4 frames).
    private static let bucketFishFrames: [PixelSprite] = [
        // Frame 0
        .compile([
            "..e..ee..",
            ".eCeecCe.",
            "..eWCce..",
            "..kWcce..",
            "..kqCqk..",
            ".zkMMMkz.",
            "zUUUuuyyz",
            "kMMMaaaak",
            "zUUUuuyyz",
            ".zMMaaaz.",
            ".zUUuuyz.",
            "..zzzzz..",
        ]),
        // Frame 1
        .compile([
            "...e..ee.",
            "..eCeecCe",
            "...eWCce.",
            "...kWcce.",
            "...kqCqk.",
            ".zkMMMkz.",
            "zUUUuuyyz",
            "kMMMaaaak",
            "zUUUuuyyz",
            ".zMMaaaz.",
            ".zUUuuyz.",
            "..zzzzz..",
        ]),
        // Frame 2
        .compile([
            "..e..ee..",
            ".eCeecCe.",
            "..eWCce..",
            "..kWcce..",
            "..kqCqk..",
            ".zkMMMkz.",
            "zUUUuuyyz",
            "kMMMaaaak",
            "zUUUuuyyz",
            ".zMMaaaz.",
            ".zUUuuyz.",
            "..zzzzz..",
        ]),
        // Frame 3
        .compile([
            ".e..ee...",
            "eCeecCe..",
            ".eWCce...",
            ".kWcce...",
            ".kqCqk...",
            ".zkMMMkz.",
            "zUUUuuyyz",
            "kMMMaaaak",
            "zUUUuuyyz",
            ".zMMaaaz.",
            ".zUUuuyz.",
            "..zzzzz..",
        ]),
    ]

    /// Scene 2 — Humorous Laced Leather Old Boot (10×10).
    private static let oldBootSprite: PixelSprite = .compile([
        "....zzzz..",
        "...zUuuyz.",
        "...zFuuyz.",
        "...zUFuyz.",
        ".z.zFuuyz.",
        "zUzzUuuyz.",
        ".zUUuuuuz.",
        "zuUuuuyyz.",
        "kADDDDDDk.",
        ".kkkkkkk..",
    ])

    /// Scene 2 — Gleaming Multi-Shaded Silver-Cyan Leaping Trout (16×9, 4 wiggle frames).
    private static let leapingFishFrames: [PixelSprite] = [
        // Frame 0
        .compile([
            "......eee.......",
            "....kecCcek...k.",
            "..ekqccccqqk.kWk",
            ".ecKCWWCCCcceCCe",
            "eCCWWqWWWWcqcqe.",
            ".eIIWWWWWwIkecce",
            "..kkwwIwwwk..eqk",
            "....kkkcqk....k.",
            ".......ek.......",
        ]),
        // Frame 1
        .compile([
            "......eee.....k.",
            "....kecCcek..kWk",
            "..ekqccccqqkeCCe",
            ".ecKCWWCCCcccqe.",
            "eCCWWqWWWWcqecce",
            ".eIIWWWWWwIk.eqk",
            "..kkwwIwwwk...k.",
            "....kkkcqk......",
            ".......ek.......",
        ]),
        // Frame 2
        .compile([
            "......eee.......",
            "....kecCcek...k.",
            "..ekqccccqqk.kWk",
            ".ecKCWWCCCcceCCe",
            "eCCWWqWWWWcqcqe.",
            ".eIIWWWWWwIkecce",
            "..kkwwIwwwk..eqk",
            "....kkkcqk....k.",
            ".......ek.......",
        ]),
        // Frame 3
        .compile([
            "......eee.......",
            "....kecCcek.....",
            "..ekqccccqqk..k.",
            ".ecKCWWCCCccekWk",
            "eCCWWqWWWWcqkCCe",
            ".eIIWWWWWwIkcqe.",
            "..kkwwIwwwk.ecce",
            "....kkkcqk...eqk",
            ".......ek.....k.",
        ]),
    ]

    /// Scene 3 — Blue-Beanie Traveler Walking in Quilted Ochre-Gold Jacket (20×22, 8 frames).
    private static let travelerWalkFrames: [PixelSprite] = [
        // Frame 0
        .compile([
            "........kkk.........",
            ".......kWWIk........",
            ".......kIIwk........",
            "......kBBBbnk.......",
            ".....kbBbbbbnk......",
            "....kIWWIIIwwk......",
            "....knbSSSSKSz......",
            ".....knSSSpKsz......",
            "......kzsSSsz.......",
            ".......vzzzz........",
            "......vRRRrrv.......",
            ".....zYGGGGggz......",
            "....vzGGGGgggFz.....",
            "...vrvYGGGGggzRv....",
            "....vzGGGGgggzv.....",
            ".....zFFFFfffz......",
            "......zzNznNz.......",
            "......kNk.knNk......",
            "......kNk.knNk......",
            ".....zyyyzuUuuz.....",
            ".....zuuuuyyyyz.....",
            "......zzzzzzzz......",
        ]),
        // Frame 1
        .compile([
            ".......kWWIk........",
            ".......kIIwk........",
            "......kBBBbnk.......",
            ".....kbBbbbbnk......",
            "....kIWWIIIwwk......",
            "....knbSSSSKSz......",
            ".....knSSSpKsz......",
            "......kzsSSsz.......",
            ".......vzzzz........",
            "......vRRRrrv.......",
            ".....zYGGGGggz......",
            ".....zGGGGggFz......",
            "....vrYGGGGggRv.....",
            ".....vGGGGgggv......",
            ".....zFFFFfffz......",
            "......zzNznNz.......",
            ".......kNknNk.......",
            ".......kNknNk.......",
            "......zyyynNk.......",
            "......zuuuUuuz......",
            ".......zzyyyyz......",
            ".........zzzz.......",
        ]),
        // Frame 2
        .compile([
            "........kkk.........",
            ".......kWWIk........",
            ".......kIIwk........",
            "......kBBBbnk.......",
            ".....kbBbbbbnk......",
            "....kIWWIIIwwk......",
            "....knbSSSSKSz......",
            ".....knSSSpKsz......",
            "......kzsSSsz.......",
            ".......vzzzz........",
            "......vRRRrrv.......",
            ".....zYGGGGggz......",
            ".....zGGGGgFgz......",
            ".....vrGGGGgRv......",
            ".....zGGGGgggz......",
            ".....zFFFFfffz......",
            "......zzNznNz.......",
            "........knNk........",
            "........knNk........",
            ".......zuUuuz.......",
            ".......zyyyyz.......",
            "........zzzz........",
        ]),
        // Frame 3
        .compile([
            "....................",
            "........kkk.........",
            ".......kWWIk........",
            ".......kIIwk........",
            "......kBBBbnk.......",
            ".....kbBbbbbnk......",
            "....kIWWIIIwwk......",
            "....knbSSSSKSz......",
            ".....knSSSpKsz......",
            "......kzsSSsz.......",
            ".......vzzzz........",
            "......vRRRrrv.......",
            ".....zYGGGGggz......",
            ".....zGGGGggFz......",
            "....vrYGGGGggRv.....",
            ".....vGGGGgggv......",
            ".....zFFFFfffz......",
            "......zzznNzz.......",
            ".......knNNk........",
            "......zuUuuyz.......",
            "......zyyyyuuz......",
            ".......zzzzzz.......",
        ]),
        // Frame 4
        .compile([
            "........kkk.........",
            ".......kWWIk........",
            ".......kIIwk........",
            "......kBBBbnk.......",
            ".....kbBbbbbnk......",
            "....kIWWIIIwwk......",
            "....knbSSSSKSz......",
            ".....knSSSpKsz......",
            "......kzsSSsz.......",
            ".......vzzzz........",
            "......vRRRrrv.......",
            ".....zYGGGGggz......",
            ".....zGGGGgFgz......",
            ".....vrGGGGgRv......",
            ".....zGGGGgggz......",
            ".....zFFFFfffz......",
            "......zzznNzz.......",
            ".......knNNk........",
            "......knNkkNk.......",
            ".....zuUuuyyyz......",
            ".....zyyyyuuuuz.....",
            "......zzzzzzzz......",
        ]),
        // Frame 5
        .compile([
            ".......kWWIk........",
            ".......kIIwk........",
            "......kBBBbnk.......",
            ".....kbBbbbbnk......",
            "....kIWWIIIwwk......",
            "....knbSSSSKSz......",
            ".....knSSSpKsz......",
            "......kzsSSsz.......",
            ".......vzzzz........",
            "......vRRRrrv.......",
            ".....zYGGGGggz......",
            ".....zGGGGggFz......",
            "....vrYGGGGggRv.....",
            ".....vGGGGgggv......",
            ".....zFFFFfffz......",
            "......zzNznNz.......",
            "........knNk........",
            ".......knNk.........",
            "......zuUuuz........",
            "......zyyyyyz.......",
            ".......zzuuuuz......",
            ".........zzzz.......",
        ]),
        // Frame 6
        .compile([
            "........kkk.........",
            ".......kWWIk........",
            ".......kIIwk........",
            "......kBBBbnk.......",
            ".....kbBbbbbnk......",
            "....kIWWIIIwwk......",
            "....knbSSSSKSz......",
            ".....knSSSpKsz......",
            "......kzsSSsz.......",
            ".......vzzzz........",
            "......vRRRrrv.......",
            ".....zYGGGGggz......",
            "....vzGGGGgggFz.....",
            "...vrvYGGGGggzRv....",
            "....vzGGGGgggzv.....",
            ".....zFFFFfffz......",
            "......zzNznNz.......",
            "........knNk........",
            "........knNk........",
            ".......zuUuuz.......",
            ".......zyyyyz.......",
            "........zzzz........",
        ]),
        // Frame 7
        .compile([
            "....................",
            "........kkk.........",
            ".......kWWIk........",
            ".......kIIwk........",
            "......kBBBbnk.......",
            ".....kbBbbbbnk......",
            "....kIWWIIIwwk......",
            "....knbSSSSKSz......",
            ".....knSSSpKsz......",
            "......kzsSSsz.......",
            ".......vzzzz........",
            "......vRRRrrv.......",
            ".....zYGGGGggz......",
            ".....zGGGGggFz......",
            "....vrYGGGGggRv.....",
            ".....vGGGGgggv......",
            ".....zFFFFfffz......",
            "......zzNznNz.......",
            ".......kNknNk.......",
            "......zyyuUuuz......",
            "......zuuyyyyz......",
            ".......zzzzzz.......",
        ]),
    ]

    /// Scene 3 — Traveler Rolling / Pushing Growing Snowball (20×22, 4 frames).
    private static let travelerPushFrames: [PixelSprite] = [
        // Frame 0
        .compile([
            ".........kkk........",
            "........kWWIk.......",
            "........kIIwk.......",
            ".......kBBBbnk......",
            "......kbBbbbbnk.....",
            ".....kIWWIIIwwk.....",
            ".....knbSSSSKSz.....",
            "......knSSSpKsz.....",
            ".......kzsSSsz......",
            "........vzzzz.......",
            ".......vRRRrrv......",
            "......zYGGGGggzzv...",
            "......zGGGGggGGFRv..",
            "......zYGGGGggzzrv..",
            "......zGGGGgggz.v...",
            "......zFFFFfffz.....",
            "......kNzznNzz......",
            "......kNk.knNk......",
            ".....kNk..knNk......",
            "....zyyyzzuUuuz.....",
            "....zuuuuzyyyyz.....",
            ".....zzzz.zzzz......",
        ]),
        // Frame 1
        .compile([
            "....................",
            ".........kkk........",
            "........kWWIk.......",
            "........kIIwk.......",
            ".......kBBBbnk......",
            "......kbBbbbbnk.....",
            ".....kIWWIIIwwk.....",
            ".....knbSSSSKSz.....",
            "......knSSSpKsz.....",
            ".......kzsSSsz......",
            "........vzzzz.......",
            ".......vRRRrrv......",
            "......zYGGGGggzzv...",
            "......zGGGGggGGFRv..",
            "......zYGGGGggzzrv..",
            "......zGGGGgggz.v...",
            "......zFFFFfffz.....",
            ".......zNznNzz......",
            ".......kNknNk.......",
            "......zyyuUuuz......",
            "......zuuyyyyz......",
            ".......zzzzzz.......",
        ]),
        // Frame 2
        .compile([
            ".........kkk........",
            "........kWWIk.......",
            "........kIIwk.......",
            ".......kBBBbnk......",
            "......kbBbbbbnk.....",
            ".....kIWWIIIwwk.....",
            ".....knbSSSSKSz.....",
            "......knSSSpKsz.....",
            ".......kzsSSsz......",
            "........vzzzz.......",
            ".......vRRRrrv......",
            "......zYGGGGggzzv...",
            "......zGGGGggGGFRv..",
            "......zYGGGGggzzrv..",
            "......zGGGGgggz.v...",
            "......zFFFFfffz.....",
            ".......zznNzzz......",
            ".......knNk.........",
            "......knNkNk........",
            ".....zuUuuyyz.......",
            ".....zyyyyuuuz......",
            "......zzzzzzz.......",
        ]),
        // Frame 3
        .compile([
            "........kWWIk.......",
            "........kIIwk.......",
            ".......kBBBbnk......",
            "......kbBbbbbnk.....",
            ".....kIWWIIIwwk.....",
            ".....knbSSSSKSz.....",
            "......knSSSpKsz.....",
            ".......kzsSSsz......",
            "........vzzzz.......",
            ".......vRRRrrv......",
            "......zYGGGGggzzv...",
            "......zGGGGggGGFRv..",
            "......zYGGGGggzzrv..",
            "......zGGGGgggz.v...",
            "......zFFFFfffz.....",
            ".......zNznNzz......",
            ".......kNknNk.......",
            ".......kNknNk.......",
            "......zyyynNk.......",
            "......zuuuUuuz......",
            ".......zzyyyyz......",
            ".........zzzz.......",
        ]),
    ]

    /// Scene 3 — Traveler Anticipation Crouch (20×22).
    private static let travelerCrouchSprite: PixelSprite = .compile([
        "....................",
        "....................",
        "........kkk.........",
        ".......kWWIk........",
        ".......kIIwk........",
        "......kBBBbnk.......",
        ".....kbBbbbbnk......",
        "....kIWWIIIwwk......",
        "....knbSSSSKSz......",
        ".....knSSSpKsz......",
        "......kzsSSsz.......",
        ".......vzzzz........",
        "......vRRRrrv.......",
        ".....zYGGGGggz......",
        "....vrGGGGgggRv.....",
        ".....vYGGGGggv......",
        ".....zFFFFfffz......",
        "......zNzzznNk......",
        "......kNk.knNk......",
        ".....zyyyzuUuuz.....",
        ".....zuuuuyyyyz.....",
        "......zzzzzzzz......",
    ])

    /// Scene 3 — Traveler Lifting / Placing Snowball, Top Hat, or Crimson Scarf (20×22).
    private static let travelerLiftSprite: PixelSprite = .compile([
        "........kkk.........",
        ".......kWWIk........",
        ".......kIIwk........",
        "......kBBBbnk.......",
        ".....kbBbbbbnk..v...",
        "....kIWWIIIwwk.vRv..",
        "....knbSSSSKSzzFrv..",
        ".....knSSSpKszzGv...",
        "......kzsSSszzGz....",
        ".......vzzzz.zGz....",
        "......vRRRrrvGz.....",
        ".....zYGGGGgGz......",
        ".....zGGGGgggz......",
        ".....zYGGGGggz......",
        ".....zGGGGgggz......",
        ".....zFFFFfffz......",
        "......zzNznNz.......",
        "......kNk.knNk......",
        "......kNk.knNk......",
        ".....zyyyzuUuuz.....",
        ".....zuuuuyyyyz.....",
        "......zzzzzzzz......",
    ])

    /// Scene 3 — Traveler Delighted Surprise Jump (20×22).
    private static let travelerJumpSprite: PixelSprite = .compile([
        ".......kWWIk........",
        ".......kIIwk........",
        "......kBBBbnk.......",
        "...v.kbBbbbbnk.v....",
        "..vRvIWWIIIwwkvRv...",
        "...vFnbSSSSKSzFv....",
        "...zGknSSSpKszYz....",
        "...zGzkzsSSszzYz....",
        "....zGzvzzzzzYz.....",
        "....zGzRRRrrvYz.....",
        ".....zGGGGGgYz......",
        ".....zGGGGgggz......",
        ".....zYGGGGggz......",
        ".....zGGGGgggz......",
        ".....zFFFFfffz......",
        "......zzNznNz.......",
        "......kNk.knNk......",
        ".....kNk...knNk.....",
        "....zyyyz.zuUuuz....",
        "....zuuuuzzyyyyz....",
        ".....zzzz..zzzz.....",
        "....................",
    ])

    /// Scene 3 — Traveler Friendly Goodbye Wave (20×22, 4 frames).
    private static let travelerWaveFrames: [PixelSprite] = [
        // Frame 0
        .compile([
            "........kkk.........",
            ".......kWWIk........",
            ".......kIIwk........",
            "......kBBBbnk.......",
            ".....kbBbbbbnk..v...",
            "....kIWWIIIwwk.vRv..",
            "....knbSSSSKSzzFrv..",
            ".....knSSSpKszzGv...",
            "......kzsSSszzGz....",
            ".......vzzzz.zGz....",
            "......vRRRrrvGz.....",
            ".....zYGGGGgGz......",
            ".....zGGGGgggz......",
            "....vrYGGGGggz......",
            ".....vGGGGgggz......",
            ".....zFFFFfffz......",
            "......zzNznNz.......",
            "......kNk.knNk......",
            "......kNk.knNk......",
            ".....zyyyzuUuuz.....",
            ".....zuuuuyyyyz.....",
            "......zzzzzzzz......",
        ]),
        // Frame 1
        .compile([
            "........kkk.........",
            ".......kWWIk........",
            ".......kIIwk........",
            "......kBBBbnk....v..",
            ".....kbBbbbbnk..vRv.",
            "....kIWWIIIwwk.zFrv.",
            "....knbSSSSKSz.zGv..",
            ".....knSSSpKszzGz...",
            "......kzsSSszzGz....",
            ".......vzzzz.zGz....",
            "......vRRRrrvGz.....",
            ".....zYGGGGgGz......",
            ".....zGGGGgggz......",
            "....vrYGGGGggz......",
            ".....vGGGGgggz......",
            ".....zFFFFfffz......",
            "......zzNznNz.......",
            "......kNk.knNk......",
            "......kNk.knNk......",
            ".....zyyyzuUuuz.....",
            ".....zuuuuyyyyz.....",
            "......zzzzzzzz......",
        ]),
        // Frame 2
        .compile([
            "........kkk.........",
            ".......kWWIk........",
            ".......kIIwk........",
            "......kBBBbnk.......",
            ".....kbBbbbbnk..v...",
            "....kIWWIIIwwk.vRv..",
            "....knbSSSSKSzzFrv..",
            ".....knSSSpKszzGv...",
            "......kzsSSszzGz....",
            ".......vzzzz.zGz....",
            "......vRRRrrvGz.....",
            ".....zYGGGGgGz......",
            ".....zGGGGgggz......",
            "....vrYGGGGggz......",
            ".....vGGGGgggz......",
            ".....zFFFFfffz......",
            "......zzNznNz.......",
            "......kNk.knNk......",
            "......kNk.knNk......",
            ".....zyyyzuUuuz.....",
            ".....zuuuuyyyyz.....",
            "......zzzzzzzz......",
        ]),
        // Frame 3
        .compile([
            "........kkk.........",
            ".......kWWIk........",
            ".......kIIwk........",
            "......kBBBbnk.......",
            ".....kbBbbbbnk......",
            "....kIWWIIIwwk.v....",
            "....knbSSSSKSzvRv...",
            ".....knSSSpKszFrv...",
            "......kzsSSszzGv....",
            ".......vzzzzzGz.....",
            "......vRRRrrvGz.....",
            ".....zYGGGGgGz......",
            ".....zGGGGgggz......",
            "....vrYGGGGggz......",
            ".....vGGGGgggz......",
            ".....zFFFFfffz......",
            "......zzNznNz.......",
            "......kNk.knNk......",
            "......kNk.knNk......",
            ".....zyyyzuUuuz.....",
            ".....zuuuuyyyyz.....",
            "......zzzzzzzz......",
        ]),
    ]

    /// Scene 3 — Growing Shaded Snowballs (Small 8×8, Medium 11×11, Large 14×13).
    private static let snowballSmallSprite: PixelSprite = .compile([
        "...kk...",
        "..kWWk..",
        ".kWWIIk.",
        "kWWIIwwk",
        "kWIIwwxk",
        ".kIwxxk.",
        "..kxxk..",
        "...kk...",
    ])

    private static let snowballMediumSprite: PixelSprite = .compile([
        ".....k.....",
        "...kkWkk...",
        "..kWWWWIk..",
        ".kWWWWIIIk.",
        ".kWWIIIwwk.",
        "kWWIIIwwwxk",
        ".kIIIwwwxk.",
        ".kIIwwxxxk.",
        "..kwwxxxk..",
        "...kkxkk...",
        ".....k.....",
    ])

    private static let snowballLargeSprite: PixelSprite = .compile([
        "..............",
        "....kkkkkk....",
        "...kWWWWWIk...",
        "..kWWWWWIIIk..",
        ".kWWWWIIIIwwk.",
        ".kWWWIIIIwwwk.",
        ".kWWIIIIwwwxk.",
        ".kIIIIwwwwxxk.",
        ".kIIIwwwwxxxk.",
        "..kIwwwxxxxk..",
        "...kwwxxxxk...",
        "....kkkkkk....",
        "..............",
    ])

    /// Scene 3 — Living Snowman Construction Stages (All center-aligned 18×22 for zero-jitter tier stacking!).
    private static let snowmanStage1Base: PixelSprite = .compile([
        "..................",
        "..................",
        "..................",
        "..................",
        "..................",
        "..................",
        "..................",
        "..................",
        "..................",
        "..................",
        "..................",
        "..................",
        "..................",
        "......kkkkkk......",
        "....kkWWWWWIkk....",
        "...kWWWWWIIIIwk...",
        "...kWWWIIIIwwwk...",
        "...kWWIIIIwwwxk...",
        "...kIIIIwwwwxxk...",
        "...kIIwwwwxxxxk...",
        "....kkwwxxxxkk....",
        "......kkkkkk......",
    ])

    private static let snowmanStage2Torso: PixelSprite = .compile([
        "..................",
        "..................",
        "..................",
        "..................",
        "..................",
        "..................",
        "..................",
        "..................",
        "......kkkkkk......",
        ".....kWWWWWIk.....",
        "....kWWWWIIIwk....",
        "....kWWIKWIwwk....",
        "....kWIIIwwwxk....",
        "....kIIwKKxxxk....",
        "....kkwwwxxxkk....",
        "...kWWWWWIIIIwk...",
        "...kWWWIIIIwwwk...",
        "...kWWIIIIwwwxk...",
        "...kIIIIwwwwxxk...",
        "...kIIwwwwxxxxk...",
        "....kkwwxxxxkk....",
        "......kkkkkk......",
    ])

    private static let snowmanStage3Bare: PixelSprite = .compile([
        "..................",
        "..................",
        "..................",
        "..................",
        ".......kkkk.......",
        "......kWWWIk......",
        ".....kWKIIKwk.....",
        ".....kWIIwwxk.....",
        ".....zpIwwxxk.....",
        ".....kWwxxxIk.....",
        "....kWWWWIIIwk....",
        "....kWWIKWIwwk....",
        "....kWIIIwwwxk....",
        "....kIIwKKxxxk....",
        "....kkwwwxxxkk....",
        "...kWWWWWIIIIwk...",
        "...kWWWIIIIwwwk...",
        "...kWWIIIIwwwxk...",
        "...kIIIIwwwwxxk...",
        "...kIIwwwwxxxxk...",
        "....kkwwxxxxkk....",
        "......kkkkkk......",
    ])

    private static let snowmanStage4HatCarrot: PixelSprite = .compile([
        "......kkkkkk......",
        ".....kAADDDDk.....",
        ".....kAADDDDk.....",
        "....kzGYWGGgzk....",
        "...kDAAAADDDDDk...",
        "....kkkWWWIkkk....",
        ".....kWKIIKwk.....",
        ".....kWIIOoGz.....",
        ".....zpIwwxxk.....",
        ".....kWwxxxIk.....",
        "....kWWWWIIIwk....",
        "....kWWIKWIwwk....",
        "....kWIIIwwwxk....",
        "....kIIwKKxxxk....",
        "....kkwwwxxxkk....",
        "...kWWWWWIIIIwk...",
        "...kWWWIIIIwwwk...",
        "...kWWIIIIwwwxk...",
        "...kIIIIwwwwxxk...",
        "...kIIwwwwxxxxk...",
        "....kkwwxxxxkk....",
        "......kkkkkk......",
    ])

    /// Scene 3 — Living Crimson-Scarf Snowman (18×22, 6 joyful frames: wave, warm blink, stretch hop, squash settle, cheer, goodbye wave).
    private static let snowmanAliveFrames: [PixelSprite] = [
        // Frame 0
        .compile([
            "......kkkkkk......",
            ".....kAADDDDk.....",
            ".....kAADDDDk.....",
            "....kzGYWGGgzk....",
            "...kDAAAADDDDDk...",
            "....kkkWWWIkkk....",
            ".z...kWKIIKwk...z.",
            "zUz..kWIIOoGz..zUz",
            "zuUz.zpIwwxxk.zUuz",
            ".zuzvRRRRRRmmvzuz.",
            "..zuzWrrrrrrwkuz..",
            "...zuWWIKWRrwuz...",
            "....zWIIIwrmxz....",
            "....kIIwKKGYxk....",
            "....kkwwwxxxkk....",
            "...kWWWWWIIIIwk...",
            "...kWWWIIIIwwwk...",
            "...kWWIIIIwwwxk...",
            "...kIIIIwwwwxxk...",
            "...kIIwwwwxxxxk...",
            "....kkwwxxxxkk....",
            "......kkkkkk......",
        ]),
        // Frame 1
        .compile([
            "......kkkkkk......",
            ".....kAADDDDk.....",
            ".....kAADDDDk.....",
            "....kzGYWGGgzk....",
            "...kDAAAADDDDDk...",
            "....kkkWWWIkkk....",
            ".....kWWIIIwk.....",
            "......KKIOoGz.....",
            ".z...zpIwwxxk...z.",
            "zUz.vRRRRRRmmv.zUz",
            "zuuzkWrrrrrrwkzuuz",
            ".zzuuWWIKWRrwuuzz.",
            "...zzWIIIwrmxzz...",
            "....kIIwKKGYxk....",
            "....kkwwwxxxkk....",
            "...kWWWWWIIIIwk...",
            "...kWWWIIIIwwwk...",
            "...kWWIIIIwwwxk...",
            "...kIIIIwwwwxxk...",
            "...kIIwwwwxxxxk...",
            "....kkwwxxxxkk....",
            "......kkkkkk......",
        ]),
        // Frame 2
        .compile([
            "......kkkkkk......",
            ".....kAADDDDk.....",
            ".....kAADDDDk.....",
            "....kzGYWGGgzk....",
            ".z.kDAAAADDDDDk.z.",
            "zUz.kkWKIIKwkk.zUz",
            "zUuz.zpIIOoGz.zuUz",
            ".zUz.kIIwwxxk.zUz.",
            ".zUzvRRRRRRmmvzUz.",
            "..zUzvrrrrrrvzUz..",
            "...zUWWWWIRrwUz...",
            "....zWWIKWrmwz....",
            "....kWIIIwGYxk....",
            "....kIIwKKxxxk....",
            "....kkwwwxxxkk....",
            "...kWWWWWIIIIwk...",
            "...kWWWIIIIwwwk...",
            "...kWWIIIIwwwxk...",
            "...kIIIIwwwwxxk...",
            "...kIIwwwwxxxxk...",
            "....kkwwxxxxkk....",
            "......kkkkkk......",
        ]),
        // Frame 3
        .compile([
            "..................",
            "......kkkkkk......",
            ".....kAADDDDk.....",
            ".....kAADDDDk.....",
            "....kzGYWGGgzk....",
            "...kDAAAADDDDDk...",
            "....kkkWWWIkkk....",
            ".....kWKIIKwk.....",
            ".....zpIIOoGz.....",
            "..z..kIIwwxxk..z..",
            ".zUzvRRRRRRmmvzUz.",
            "zuuzkWrrrrrrwkzuuz",
            ".zzuuWIIIwRrxuuzz.",
            "...zzIIwKKrmxzz...",
            "....kkwwwxGYkk....",
            "...kWWWWWIIIIwk...",
            "...kWWWIIIIwwwk...",
            "...kWWIIIIwwwxk...",
            "...kIIIIwwwwxxk...",
            "...kIIwwwwxxxxk...",
            "....kkwwxxxxkk....",
            "......kkkkkk......",
        ]),
        // Frame 4
        .compile([
            "......kkkkkk......",
            ".....kAADDDDk.....",
            ".....kAADDDDk.....",
            "....kzGYWGGgzk....",
            "...kDAAAADDDDDk...",
            ".z..kkkWWWIkkk....",
            "zUz..kWKIIKwk.....",
            "zUz..kWIIOoGz...z.",
            ".zUz.zpIwwxxk..zUz",
            ".zUzvRRRRRRmmvzzuz",
            "..zUzWrrrrrrwkuuz.",
            "...zUWWIKWRrwuzz..",
            "....zWIIIwrmxz....",
            "....kIIwKKGYxk....",
            "....kkwwwxxxkk....",
            "...kWWWWWIIIIwk...",
            "...kWWWIIIIwwwk...",
            "...kWWIIIIwwwxk...",
            "...kIIIIwwwwxxk...",
            "...kIIwwwwxxxxk...",
            "....kkwwxxxxkk....",
            "......kkkkkk......",
        ]),
        // Frame 5
        .compile([
            "......kkkkkk......",
            ".....kAADDDDk.....",
            ".....kAADDDDk.....",
            "....kzGYWGGgzk....",
            "...kDAAAADDDDDk.z.",
            "....kkkWWWIkkk.zUz",
            ".....kWKIIKwk.zuUz",
            ".....kWIIOoGz.zUz.",
            ".....zpIwwxxk.zUz.",
            "....vRRRRRRmmvUz..",
            "....kWrrrrrrwUz...",
            "....kWWIKWRrwz....",
            "..zzuWIIIwrmxk....",
            ".zuuzIIwKKGYxk....",
            "..zzkkwwwxxxkk....",
            "...kWWWWWIIIIwk...",
            "...kWWWIIIIwwwk...",
            "...kWWIIIIwwwxk...",
            "...kIIIIwwwwxxk...",
            "...kIIwwwwxxxxk...",
            "....kkwwxxxxkk....",
            "......kkkkkk......",
        ]),
    ]

    /// Gold pixel `!` surprise/excitement emote (7×9).
    private static let emoteExclaimGold: PixelSprite = .compile([
        "..zzz..",
        ".zYGWz.",
        ".zGGgz.",
        ".zGGgz.",
        ".zGggz.",
        "..zzz..",
        ".zYGWz.",
        ".zGggz.",
        "..zzz..",
    ])

    /// Urgent crimson-gold pixel `!` emote (7×9).
    private static let emoteExclaimUrgent: PixelSprite = .compile([
        "..vvv..",
        ".vWRRv.",
        ".vRRmv.",
        ".vRrmv.",
        ".vrmmv.",
        "..vvv..",
        ".vYGWv.",
        ".vGggv.",
        "..vvv..",
    ])

    /// Comic gold pixel `?` emote (9×10).
    private static let emoteQuestionSprite: PixelSprite = .compile([
        "..zzzzz..",
        ".zYGGGGz.",
        "zYGzzWGGz",
        "zgz..zGgz",
        ".z..zGGz.",
        "...zGgz..",
        "...zzzz..",
        "...zYGz..",
        "...zGgz..",
        "...zzzz..",
    ])

    /// Radiant golden pixel `★` celebration emote (9×8).
    private static let emoteStarSprite: PixelSprite = .compile([
        "...zzz...",
        "...zYz...",
        ".zzYGYzz.",
        "zYWGGGGGz",
        ".zGGGGgz.",
        ".zGGgGGz.",
        "zGGz.zGgz",
        "zzz...zzz",
    ])

    /// Warm rose-pink pixel `♥` heart emote (9×9).
    private static let emoteHeartSprite: PixelSprite = .compile([
        ".vvv.vvv.",
        "vHHHvHHHv",
        "vWHHHHHhv",
        "vHHHHHHhv",
        "vHHHHHhhv",
        ".vHHHhhv.",
        "..vHhhv..",
        "...vhv...",
        "....v....",
    ])

    /// Cheerful cyan pixel `♪` musical note emote (9×8).
    private static let emoteMusicSprite: PixelSprite = .compile([
        "....eeeee",
        "...eWCCCe",
        "...eCeCCe",
        "...eCeeee",
        "..eCCe...",
        ".eWCCce..",
        ".eCCcce..",
        "..eeee...",
    ])

    /// Patient animated `...` waiting dots (13×4, 3 pulsing frames).
    private static let emoteDotsFrames: [PixelSprite] = [
        // Frame 0
        .compile([
            ".kkk.........",
            "kWIk.........",
            "kIwk.........",
            ".kkk.........",
        ]),
        // Frame 1
        .compile([
            ".kkk.kkk.....",
            "kWIkkWIk.....",
            "kIwkkIwk.....",
            ".kkk.kkk.....",
        ]),
        // Frame 2
        .compile([
            ".kkk.kkk.kkk.",
            "kWIkkWIkkWIk.",
            "kIwkkIwkkIwk.",
            ".kkk.kkk.kkk.",
        ]),
    ]

    /// Delicate 1px corner frost crystal dendrite patterns (drawn at `finePx = 1.0pt`, Figure 1 signature).
    private static let cornerFrostLarge: PixelSprite = .compile([
        "................FFfFfF",
        ".............f..F.fFF.",
        "...........f.F.f.FFf..",
        "........f.F.f..FFf..f.",
        ".......F.f..fFF...fF..",
        ".....f..f.FFf...fF....",
        "....f..fFF..f.fF......",
        "..f..fFf...F.F........",
        "....f.....f...........",
        "..f...................",
    ])

    private static let cornerFrostSmall: PixelSprite = .compile([
        "FFfFf...",
        "FfF..f..",
        "f..f....",
        "F.f.....",
        "f.......",
    ])

    /// 14 deterministic gentle drifting snow/frost motes (2 parallax depths).
    private static let snowflakeSeeds: [SnowflakeSeed] = [
        SnowflakeSeed(xPhase: 0.04, yPhase: 0.14, speedY: 3.2, driftX: 2.1, isForeground: true),
        SnowflakeSeed(xPhase: 0.11, yPhase: 0.72, speedY: 2.0, driftX: 1.2, isForeground: false),
        SnowflakeSeed(xPhase: 0.19, yPhase: 0.36, speedY: 3.5, driftX: 2.4, isForeground: true),
        SnowflakeSeed(xPhase: 0.27, yPhase: 0.84, speedY: 2.1, driftX: 1.3, isForeground: false),
        SnowflakeSeed(xPhase: 0.35, yPhase: 0.22, speedY: 3.0, driftX: 2.0, isForeground: true),
        SnowflakeSeed(xPhase: 0.43, yPhase: 0.58, speedY: 1.9, driftX: 1.1, isForeground: false),
        SnowflakeSeed(xPhase: 0.51, yPhase: 0.10, speedY: 3.4, driftX: 2.3, isForeground: true),
        SnowflakeSeed(xPhase: 0.59, yPhase: 0.76, speedY: 2.2, driftX: 1.4, isForeground: false),
        SnowflakeSeed(xPhase: 0.67, yPhase: 0.42, speedY: 3.1, driftX: 2.1, isForeground: true),
        SnowflakeSeed(xPhase: 0.75, yPhase: 0.90, speedY: 2.0, driftX: 1.2, isForeground: false),
        SnowflakeSeed(xPhase: 0.83, yPhase: 0.28, speedY: 2.9, driftX: 1.9, isForeground: true),
        SnowflakeSeed(xPhase: 0.90, yPhase: 0.64, speedY: 2.1, driftX: 1.3, isForeground: false),
        SnowflakeSeed(xPhase: 0.47, yPhase: 0.31, speedY: 2.6, driftX: 1.7, isForeground: false),
        SnowflakeSeed(xPhase: 0.79, yPhase: 0.50, speedY: 3.3, driftX: 2.2, isForeground: true),
    ]

    // MARK: 46-Tone Hue-Shifted Winter Palette with Selective Outlines (Sel-Out)

    private static func resolveColorHex(_ key: UInt8, isDark: Bool) -> UInt32? {
        switch key {
        // Selective Hue-Shifted Outlines (zero harsh pure-black #000000!)
        case UInt8(ascii: "k"):
            return isDark ? 0x141C34 : 0x1A2540
        case UInt8(ascii: "v"):
            return isDark ? 0x2C1220 : 0x381728
        case UInt8(ascii: "e"):
            return isDark ? 0x102A30 : 0x14363D
        case UInt8(ascii: "z"):
            return isDark ? 0x2A1D16 : 0x36251C
        case UInt8(ascii: "K"):
            return isDark ? 0x162036 : 0x1D2942

        // 4-Tone Snow & Sunlit White Ramp
        case UInt8(ascii: "W"):
            return 0xFFFFFF
        case UInt8(ascii: "I"):
            return isDark ? 0xECF6FF : 0xF2F9FF
        case UInt8(ascii: "w"):
            return isDark ? 0xB8DCFA : 0xA3CCEE
        case UInt8(ascii: "x"):
            return isDark ? 0x78A8D6 : 0x6E9CC7

        // Warm Skin & Rosy Winter Cheek Ramp
        case UInt8(ascii: "S"):
            return 0xFFE1C4
        case UInt8(ascii: "s"):
            return 0xDFA17A
        case UInt8(ascii: "p"):
            return 0xF6949C

        // 4-Tone Indigo / Periwinkle Ramp
        case UInt8(ascii: "B"):
            return 0x95A4FF
        case UInt8(ascii: "b"):
            return 0x5D6CF2
        case UInt8(ascii: "n"):
            return 0x353FA6
        case UInt8(ascii: "N"):
            return 0x212B66

        // 4-Tone Crimson / Berry Red Ramp
        case UInt8(ascii: "R"):
            return 0xFF6B7B
        case UInt8(ascii: "r"):
            return 0xE63950
        case UInt8(ascii: "m"):
            return 0x9E1B36
        case UInt8(ascii: "d"):
            return isDark ? 0x3A2438 : 0x462D44

        // 3-Tone Alpine Teal / Jade Ramp
        case UInt8(ascii: "T"):
            return isDark ? 0x6FF2E6 : 0x4CD4C8
        case UInt8(ascii: "t"):
            return isDark ? 0x22BFB4 : 0x159A92
        case UInt8(ascii: "j"):
            return isDark ? 0x0F7A7D : 0x0C6066

        // 5-Tone Warm Ochre / Gold / Carrot Ramp
        case UInt8(ascii: "Y"):
            return 0xFFF099
        case UInt8(ascii: "G"):
            return 0xFFC845
        case UInt8(ascii: "g"):
            return 0xD98B26
        case UInt8(ascii: "o"):
            return 0xFF7828
        case UInt8(ascii: "O"):
            return 0xCC4B14

        // Cozy Cream Fur & Warm Wood / Leather Ramp
        case UInt8(ascii: "F"):
            return 0xFFF5E6
        case UInt8(ascii: "f"):
            return 0xD9C2A3
        case UInt8(ascii: "U"):
            return 0xE8AE68
        case UInt8(ascii: "u"):
            return 0xB87338
        case UInt8(ascii: "y"):
            return 0x75421D

        // Glacier Cyan / Silver-Cyan Trout / Lambda Crystal Ramp
        case UInt8(ascii: "C"):
            return isDark ? 0x82F7FF : 0x38D5F0
        case UInt8(ascii: "c"):
            return isDark ? 0x2AC5E8 : 0x0EA5C6
        case UInt8(ascii: "q"):
            return isDark ? 0x186FA8 : 0x145B91
        case UInt8(ascii: "Q"):
            return isDark ? 0x5BE3FF : 0x0284C7

        // Gleaming Steel / Skate Blade / Top Hat Ramp
        case UInt8(ascii: "M"):
            return isDark ? 0xEDF7FF : 0x7A98B8
        case UInt8(ascii: "a"):
            return isDark ? 0x9AB8D4 : 0x4E6B8A
        case UInt8(ascii: "A"):
            return 0x546885
        case UInt8(ascii: "D"):
            return 0x2E3B52

        // 3-Tone Alpine Pine Ramp
        case UInt8(ascii: "P"):
            return isDark ? 0x44CF84 : 0x28A664
        case UInt8(ascii: "E"):
            return isDark ? 0x1D965B : 0x167848
        case UInt8(ascii: "L"):
            return isDark ? 0x105E3E : 0x0D4D33

        // Warm Rose-Pink Heart Emote Ramp
        case UInt8(ascii: "H"):
            return isDark ? 0xFF8EB6 : 0xF7598F
        case UInt8(ascii: "h"):
            return isDark ? 0xE0366E : 0xC22157

        default:
            return nil
        }
    }

    private static func resolveColor(_ key: UInt8, isDark: Bool) -> Color {
        resolveColorHex(key, isDark: isDark).map { Color(hex: $0) } ?? .clear
    }

    /// Separate frost-crystal color resolver so `F`/`f` on corner dendrites stay delicate translucent ice.
    private static func resolveFrostColor(_ key: UInt8, isDark: Bool) -> Color {
        switch key {
        case UInt8(ascii: "F"):
            return isDark ? Color(hex: 0xE4F4FF).opacity(0.46) : Color(hex: 0xFFFFFF).opacity(0.76)
        case UInt8(ascii: "f"):
            return isDark ? Color(hex: 0x9ED5FF).opacity(0.26) : Color(hex: 0xE6F4FF).opacity(0.48)
        default:
            return .clear
        }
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

    // MARK: Scene 0 — Hockey Comeback Story (`hockey`, 0–22s)

    private struct HockeySkaterPose {
        let x: CGFloat
        let y: CGFloat
        let hop: CGFloat
        let speed: Double
        let flipX: Bool
        let active: Bool
    }

    private static func hockeyIndigoPose(at t: Double, width: CGFloat, iceBaseY: CGFloat) -> HockeySkaterPose {
        let margin: CGFloat = 30.0
        guard t >= 0.0 && t <= 20.85 else {
            return HockeySkaterPose(x: t < 0 ? -margin : width + margin, y: iceBaseY - 3.2, hop: 0, speed: 0, flipX: false, active: false)
        }
        let x: CGFloat
        let y: CGFloat
        var hop: CGFloat = 0
        var speed: Double = 0.75
        var flipX = false

        if t < 3.4 {
            let u = easeOutCubic(t / 3.4)
            x = -margin + (width * 0.26 + margin) * CGFloat(u)
            y = iceBaseY - 3.4 + CGFloat(sin(u * 2.0 * .pi) * 1.5)
            speed = 1.0 - 0.55 * u
        } else if t < 4.5 {
            let u = easeInOutCubic((t - 3.4) / 1.1)
            x = lerpCG(width * 0.26, width * 0.30, u)
            y = iceBaseY - 3.2 + CGFloat(sin(u * .pi) * 0.7)
            speed = 0.35
        } else if t < 6.2 {
            let u = easeInOutCubic((t - 4.5) / 1.7)
            x = lerpCG(width * 0.30, width * 0.37, u)
            y = iceBaseY - 3.2 - CGFloat(sin(u * .pi) * 1.3)
            speed = 0.55
        } else if t < 9.0 {
            let u = easeInOutCubic((t - 6.2) / 2.8)
            x = lerpCG(width * 0.37, width * 0.66, u)
            y = iceBaseY - 2.8 + CGFloat(sin(u * 2.0 * .pi) * 1.7)
            flipX = t >= 8.45
            speed = 0.95
        } else if t < 10.5 {
            let u = easeOutCubic((t - 9.0) / 1.5)
            x = lerpCG(width * 0.66, width * 0.64, u)
            y = iceBaseY - 2.2
            flipX = true
            speed = 0.2
        } else if t < 12.4 {
            let u = easeInOutCubic((t - 10.5) / 1.9)
            x = lerpCG(width * 0.64, width * 0.23, u)
            y = iceBaseY - 2.2 - CGFloat(sin(u * .pi) * 2.6)
            flipX = t < 12.15
            speed = 1.15
        } else if t < 13.7 {
            let u = easeInOutCubic((t - 12.4) / 1.3)
            x = lerpCG(width * 0.23, width * 0.34, u)
            y = iceBaseY - 2.4
            flipX = false
            speed = 0.85
        } else if t < 16.0 {
            let u = easeInOutCubic((t - 13.7) / 2.3)
            x = lerpCG(width * 0.34, width * 0.45, u)
            y = iceBaseY - 3.0
            speed = 0.45
            if t >= 14.0 && t < 15.8 {
                hop = CGFloat(dampedHop((t - 14.0) / 0.9, height: 3.6))
            }
        } else if t < 17.6 {
            let u = easeInOutCubic((t - 16.0) / 1.6)
            x = lerpCG(width * 0.45, width * 0.49, u)
            y = iceBaseY - 3.2
            speed = 0.35
            hop = CGFloat(dampedHop((t - 16.0) / 0.8, height: 3.4))
        } else {
            let u = easeInCubic((t - 17.6) / 3.2)
            x = lerpCG(width * 0.49, width + margin, u)
            y = iceBaseY - 3.2 + CGFloat(sin(u * 2.0 * .pi) * 1.4)
            speed = 0.4 + 0.9 * u
        }
        return HockeySkaterPose(x: x, y: y, hop: hop, speed: speed, flipX: flipX, active: true)
    }

    private static func hockeyCrimsonPose(at t: Double, width: CGFloat, iceBaseY: CGFloat) -> HockeySkaterPose {
        let margin: CGFloat = 30.0
        guard t >= 0.45 && t <= 20.95 else {
            return HockeySkaterPose(x: t < 0.45 ? -margin : width + margin, y: iceBaseY - 1.0, hop: 0, speed: 0, flipX: false, active: false)
        }
        let x: CGFloat
        let y: CGFloat
        var hop: CGFloat = 0
        var speed: Double = 0.75
        var flipX = false

        if t < 3.9 {
            let u = easeOutCubic((t - 0.45) / 3.45)
            x = -margin + (width * 0.56 + margin) * CGFloat(u)
            y = iceBaseY - 1.0 - CGFloat(sin(u * 2.0 * .pi) * 1.3)
            flipX = t >= 3.65
            speed = 1.0 - 0.55 * u
        } else if t < 6.2 {
            let u = easeInOutCubic((t - 3.9) / 2.3)
            x = lerpCG(width * 0.56, width * 0.54, u)
            y = iceBaseY - 1.2 + CGFloat(sin(u * .pi) * 0.8)
            flipX = true
            speed = 0.25
        } else if t < 8.4 {
            let u = easeInOutCubic((t - 6.2) / 2.2)
            let dekeOffset = CGFloat(sin(u * 2.0 * .pi) * -14.0)
            x = lerpCG(width * 0.54, width * 0.47, u) + dekeOffset
            y = iceBaseY - 1.4 + CGFloat(sin(u * 3.0 * .pi) * 1.9)
            flipX = t < 7.35
            speed = 1.0
        } else if t < 9.5 {
            let u = easeInOutCubic((t - 8.4) / 1.1)
            x = lerpCG(width * 0.47, width * 0.51, u)
            y = iceBaseY - 1.6
            flipX = false
            speed = 0.65
        } else if t < 10.6 {
            let u = easeOutCubic((t - 9.5) / 1.1)
            x = lerpCG(width * 0.51, width * 0.48, u)
            y = iceBaseY - 1.4
            flipX = false
            speed = 0.15
        } else if t < 12.6 {
            let u = easeInOutCubic((t - 10.6) / 2.0)
            x = lerpCG(width * 0.48, width * 0.37, u)
            y = iceBaseY - 1.0 + CGFloat(sin(u * .pi) * 1.2)
            flipX = t < 12.3
            speed = 0.9
        } else if t < 14.5 {
            let u = easeInOutCubic((t - 12.6) / 1.9)
            x = lerpCG(width * 0.37, width * 0.57, u)
            y = iceBaseY - 1.1
            flipX = false
            speed = 0.85
        } else if t < 16.0 {
            let u = easeInOutCubic((t - 14.5) / 1.5)
            x = lerpCG(width * 0.57, width * 0.60, u)
            y = iceBaseY - 1.2
            flipX = false
            speed = 0.35
        } else if t < 17.6 {
            let u = easeInOutCubic((t - 16.0) / 1.6)
            x = lerpCG(width * 0.60, width * 0.63, u)
            y = iceBaseY - 1.2
            speed = 0.35
            hop = CGFloat(dampedHop((t - 16.0) / 0.8, height: 3.4))
        } else {
            let u = easeInCubic((t - 17.6) / 3.3)
            x = lerpCG(width * 0.63, width + margin, u)
            y = iceBaseY - 1.2 - CGFloat(sin(u * 2.0 * .pi) * 1.3)
            speed = 0.4 + 0.9 * u
        }
        return HockeySkaterPose(x: x, y: y, hop: hop, speed: speed, flipX: flipX, active: true)
    }

    private static func drawHockeyScene(
        in context: inout GraphicsContext,
        size: CGSize,
        localT: Double,
        isDark: Bool
    ) {
        guard localT < 21.0 else { return }

        let w = size.width
        let iceBaseY = size.height - 4.5
        let spriteW = CGFloat(hockeyIndigoFrames[0].width) * px
        let spriteH = CGFloat(hockeyIndigoFrames[0].height) * px

        let goalBaseX = snapToRetina(w - CGFloat(hockeyGoalSprite.width) * px - 5.0)
        let goalY = snapToRetina(iceBaseY - CGFloat(hockeyGoalSprite.height) * px)

        // 1. Checkered red-white hockey goal slides/freezes in (0.6..2.5s) and frosts away (19.0..20.8s)
        let goalAlpha: Double
        let goalSlideOffset: CGFloat
        if localT < 0.6 {
            goalAlpha = 0
            goalSlideOffset = 18.0
        } else if localT < 2.5 {
            let p = easeOutCubic((localT - 0.6) / 1.9)
            goalAlpha = p
            goalSlideOffset = CGFloat((1.0 - p) * 18.0)
        } else if localT < 19.0 {
            goalAlpha = 1.0
            goalSlideOffset = 0
        } else if localT < 20.8 {
            let p = easeInCubic((localT - 19.0) / 1.8)
            goalAlpha = 1.0 - p
            goalSlideOffset = CGFloat(p * 10.0)
        } else {
            goalAlpha = 0
            goalSlideOffset = 10.0
        }

        // Net rattles smoothly when the glowing `λ` puck rockets home (13.85..14.85s)!
        let goalRattleX: CGFloat
        if localT >= 13.85 && localT < 14.85 {
            let rp = (localT - 13.85) / 1.0
            goalRattleX = CGFloat(sin(rp * 7.0 * .pi) * pow(1.0 - rp, 1.5) * 2.4)
        } else {
            goalRattleX = 0
        }
        let goalDrawX = snapToRetina(goalBaseX + goalSlideOffset + goalRattleX)

        let p1 = hockeyIndigoPose(at: localT, width: w, iceBaseY: iceBaseY)
        let p2 = hockeyCrimsonPose(at: localT, width: w, iceBaseY: iceBaseY)

        // 2. Silky 60fps dual-blade carved ice skate wakes
        drawHockeySkateTrail(in: &context, localT: localT, width: w, iceBaseY: iceBaseY, isDark: isDark, pose: hockeyIndigoPose)
        drawHockeySkateTrail(in: &context, localT: localT, width: w, iceBaseY: iceBaseY, isDark: isDark, pose: hockeyCrimsonPose)

        // 3. Compute glowing `λ` puck trajectory across all 4 acts
        func bladePoint(for pose: HockeySkaterPose) -> CGPoint {
            let offsetX = pose.flipX ? 3.5 : (spriteW - 3.5)
            return CGPoint(x: pose.x + offsetX, y: pose.y - 1.5)
        }
        let p1Blade = bladePoint(for: p1)
        let p2Blade = bladePoint(for: p2)
        let goalInterior = CGPoint(x: goalDrawX + 9.0, y: iceBaseY - 3.5)

        let puckPos: CGPoint
        var puckVelocityX: CGFloat = 0
        var puckInFlight = false
        var puckAlpha: Double = 1.0
        var p1FrameOverride: Int? = nil
        var p2FrameOverride: Int? = nil

        if localT < 3.0 {
            puckPos = p1Blade
        } else if localT < 4.5 {
            let u = easeOutCubic((localT - 3.0) / 1.5)
            let centerIce = CGPoint(x: w * 0.43, y: iceBaseY - 2.0)
            puckPos = lerpPoint(p1Blade, centerIce, CGFloat(u))
            puckVelocityX = centerIce.x - p1Blade.x
            puckInFlight = u < 0.85
        } else if localT < 5.2 {
            let u = easeOutCubic((localT - 4.5) / 0.7)
            let centerIce = CGPoint(x: w * 0.43, y: iceBaseY - 2.0)
            puckPos = lerpPoint(centerIce, p1Blade, CGFloat(u))
            if localT >= 4.88 { p1FrameOverride = 8 } // Anticipation wind-up!
        } else if localT < 6.05 {
            let u = easeOutCubic((localT - 5.2) / 0.85)
            puckPos = lerpPoint(p1Blade, p2Blade, CGFloat(u))
            puckVelocityX = p2Blade.x - p1Blade.x
            puckInFlight = true
            if localT < 5.55 { p1FrameOverride = 9 } // Slap-pass follow-through!
        } else if localT < 8.95 {
            puckPos = p2Blade
            if localT >= 8.45 { p2FrameOverride = 8 } // Crimson wind-up!
        } else if localT < 9.45 {
            let u = easeOutCubic((localT - 8.95) / 0.50)
            puckPos = lerpPoint(p2Blade, p1Blade, CGFloat(u))
            puckVelocityX = p1Blade.x - p2Blade.x
            puckInFlight = true
            if localT < 9.25 { p2FrameOverride = 9 }
            p1FrameOverride = 11 // Clutch defensive stick-block lunge!
        } else if localT < 10.5 {
            puckPos = p1Blade
            p1FrameOverride = 11
            p2FrameOverride = 11 // Crimson stunned recoil!
        } else if localT < 13.2 {
            puckPos = p1Blade
            if localT >= 12.65 { p1FrameOverride = 8 } // Rocket slap-shot anticipation!
        } else if localT < 13.85 {
            let u = easeOutCubic((localT - 13.2) / 0.65)
            puckPos = lerpPoint(p1Blade, goalInterior, CGFloat(u))
            puckVelocityX = goalInterior.x - p1Blade.x
            puckInFlight = true
            p1FrameOverride = 9 // Slap-shot stretch follow-through!
        } else {
            puckPos = goalInterior
            puckAlpha = goalAlpha
        }

        // Victory stick raised overhead
        if localT >= 13.95 && localT < 17.6 {
            p1FrameOverride = 10
        }
        if localT >= 15.1 && localT < 17.6 {
            p2FrameOverride = 10
        }

        // Smooth 8-frame skating cycle!
        let strideTick = Int(floor(localT * 11.0))
        let p1Frame = p1FrameOverride ?? (strideTick % 8)
        let p2Frame = p2FrameOverride ?? ((strideTick + 4) % 8)

        // 4. Depth-sorted skaters with glossy ice reflections & live 60fps trailing scarves!
        func drawIndigoSkater(in context: inout GraphicsContext) {
            guard p1.active else { return }
            let sprite = hockeyIndigoFrames[p1Frame]
            let drawX = snapToRetina(p1.x)
            let drawY = snapToRetina(p1.y - spriteH - p1.hop)
            let shadowScale = max(0.62, 1.0 - Double(p1.hop) * 0.08)

            drawContactShadow(in: &context, centerX: drawX + 9.0, baselineY: p1.y, radiusX: 8.5 * CGFloat(shadowScale), opacityScale: shadowScale, isDark: isDark)
            drawIceReflection(sprite, in: &context, originX: drawX, baselineY: p1.y, hopHeight: p1.hop, maxWidth: w, flipX: p1.flipX, isDark: isDark)

            // 60fps Secondary Cyan Scarf Physics trailing smoothly from collar!
            let scarfAnchorX = p1.flipX ? (drawX + 14.0) : (drawX + 8.0)
            drawFlowingScarfTail(
                in: &context,
                anchorX: scarfAnchorX,
                anchorY: drawY + 9.5,
                trailDir: p1.flipX ? 1.0 : -1.0,
                speed: p1.speed,
                time: localT,
                highlight: isDark ? Color(hex: 0x82F7FF) : Color(hex: 0x38D5F0),
                shadow: isDark ? Color(hex: 0x2AC5E8) : Color(hex: 0x0EA5C6),
                segments: 5,
                opacity: 1.0
            )

            drawSprite(sprite, in: &context, originX: drawX, originY: drawY, maxWidth: w, flipX: p1.flipX, isDark: isDark)
            if p1.hop < 0.2 && p1.speed > 0.35 && (localT < 9.0 || localT > 10.5) {
                drawIceSpraySparks(in: &context, originX: p1.flipX ? (drawX + spriteW - 4.0) : (drawX + 4.0), baselineY: p1.y - 1.0, directionX: p1.flipX ? 1 : -1, phase: localT, isDark: isDark)
            }
        }

        func drawCrimsonSkater(in context: inout GraphicsContext) {
            guard p2.active else { return }
            let sprite = hockeyCrimsonFrames[p2Frame]
            let drawX = snapToRetina(p2.x)
            let drawY = snapToRetina(p2.y - spriteH - p2.hop)
            let shadowScale = max(0.62, 1.0 - Double(p2.hop) * 0.08)

            drawContactShadow(in: &context, centerX: drawX + 9.0, baselineY: p2.y, radiusX: 8.5 * CGFloat(shadowScale), opacityScale: shadowScale, isDark: isDark)
            drawIceReflection(sprite, in: &context, originX: drawX, baselineY: p2.y, hopHeight: p2.hop, maxWidth: w, flipX: p2.flipX, isDark: isDark)

            // 60fps Secondary Honey-Gold Scarf Physics trailing smoothly from collar!
            let scarfAnchorX = p2.flipX ? (drawX + 14.0) : (drawX + 8.0)
            drawFlowingScarfTail(
                in: &context,
                anchorX: scarfAnchorX,
                anchorY: drawY + 9.5,
                trailDir: p2.flipX ? 1.0 : -1.0,
                speed: p2.speed,
                time: localT + 1.3,
                highlight: Color(hex: 0xFFF099),
                shadow: Color(hex: 0xFFC845),
                segments: 5,
                opacity: 1.0
            )

            drawSprite(sprite, in: &context, originX: drawX, originY: drawY, maxWidth: w, flipX: p2.flipX, isDark: isDark)
            if p2.hop < 0.2 && p2.speed > 0.35 && (localT < 9.4 || localT > 10.6) {
                drawIceSpraySparks(in: &context, originX: p2.flipX ? (drawX + spriteW - 4.0) : (drawX + 4.0), baselineY: p2.y - 1.0, directionX: p2.flipX ? 1 : -1, phase: localT + 0.38, isDark: isDark)
            }
        }

        if p1.y <= p2.y {
            drawIndigoSkater(in: &context)
            drawCrimsonSkater(in: &context)
        } else {
            drawCrimsonSkater(in: &context)
            drawIndigoSkater(in: &context)
        }

        // 5. Glowing Crystal `λ` Puck + luminous 60fps cyan streak when passing/shooting
        if puckAlpha > 0.02 && (p1.active || p2.active || goalAlpha > 0.02) {
            let puckFrame = Int(floor(localT * 8.0)) % 2
            let puckSprite = lambdaPuckFrames[puckFrame]
            let puckW = CGFloat(puckSprite.width) * px
            let puckH = CGFloat(puckSprite.height) * px
            let pxOrigin = snapToRetina(puckPos.x - puckW * 0.5)
            let pyOrigin = snapToRetina(puckPos.y - puckH + 1.5)

            if puckInFlight {
                let dir: CGFloat = puckVelocityX >= 0 ? -1.0 : 1.0
                let streakCount = localT >= 13.15 ? 8 : 5
                for step in 1...streakCount {
                    let tx = snapToRetina(puckPos.x + dir * CGFloat(step) * 2.8)
                    let ty = snapToRetina(puckPos.y - 2.5 - CGFloat(step % 2) * 0.5)
                    if tx >= 0 && tx < w {
                        let alpha = max(0, 0.90 - Double(step) * 0.11)
                        let trailColor = isDark
                            ? Color(hex: 0x82F7FF).opacity(alpha)
                            : Color(hex: 0x0EA5E9).opacity(alpha)
                        fillFinePixel(in: &context, x: tx, y: ty, width: 2.5, height: 1.0, color: trailColor)
                    }
                }
            }

            drawContactShadow(in: &context, centerX: puckPos.x, baselineY: puckPos.y + 0.5, radiusX: 4.5, opacityScale: puckAlpha, isDark: isDark)
            drawSprite(puckSprite, in: &context, originX: pxOrigin, originY: pyOrigin, maxWidth: w, flipX: false, isDark: isDark, opacity: puckAlpha)
        }

        // 6. Checkered Red-White Hockey Goal Net + glossy ice reflection (drawn over interior puck!)
        if goalAlpha > 0.02 {
            drawContactShadow(in: &context, centerX: goalDrawX + 8.0, baselineY: iceBaseY, radiusX: 8.5, opacityScale: goalAlpha, isDark: isDark)
            drawIceReflection(hockeyGoalSprite, in: &context, originX: goalDrawX, baselineY: iceBaseY, hopHeight: 0, maxWidth: w, flipX: false, isDark: isDark, opacity: goalAlpha)
            drawSprite(hockeyGoalSprite, in: &context, originX: goalDrawX, originY: goalY, maxWidth: w, flipX: false, isDark: isDark, opacity: goalAlpha)
        }

        // 7. Story Impact Bursts & Spring-Bobbing Emotes
        if localT >= 9.42 && localT < 10.15 {
            drawSparkleBurst(
                in: &context,
                centerX: p1Blade.x,
                centerY: p1Blade.y - 2.0,
                progress: (localT - 9.42) / 0.73,
                radius: 13.5,
                primary: Color(hex: 0x82F7FF),
                secondary: Color(hex: 0xFFFFFF)
            )
        }
        if localT >= 9.45 && localT < 10.65 && p2.active {
            drawEmote(
                emoteExclaimUrgent,
                in: &context,
                anchorX: p2.x + 9.0,
                anchorTopY: p2.y - spriteH,
                maxWidth: w,
                phase: localT - 9.45,
                isDark: isDark
            )
        }

        if localT >= 13.85 && localT < 15.55 {
            let gp = (localT - 13.85) / 1.70
            drawSparkleBurst(
                in: &context,
                centerX: goalDrawX + 5.0,
                centerY: goalY + 6.0,
                progress: gp,
                radius: 19.0,
                primary: Color(hex: 0xFFC845),
                secondary: Color(hex: 0x82F7FF)
            )
            let starLift = CGFloat(easeOutCubic(min(1.0, gp * 1.4)) * 7.5)
            let starAlpha = gp > 0.75 ? max(0, 1.0 - (gp - 0.75) / 0.25) : 1.0
            drawEmote(
                emoteStarSprite,
                in: &context,
                anchorX: goalDrawX + 4.5,
                anchorTopY: goalY - starLift + 2.0,
                maxWidth: w,
                phase: localT - 13.85,
                isDark: isDark,
                opacity: starAlpha
            )
        }

        if localT >= 14.0 && localT < 17.8 && p1.active {
            drawEmote(
                emoteStarSprite,
                in: &context,
                anchorX: p1.x + 9.0,
                anchorTopY: p1.y - spriteH - p1.hop,
                maxWidth: w,
                phase: localT - 14.0,
                isDark: isDark
            )
        }
        if localT >= 16.0 && localT < 18.4 && p2.active {
            drawEmote(
                emoteMusicSprite,
                in: &context,
                anchorX: p2.x + 9.5,
                anchorTopY: p2.y - spriteH - p2.hop,
                maxWidth: w,
                phase: localT - 16.0,
                isDark: isDark
            )
        }
    }

    private static func drawHockeySkateTrail(
        in context: inout GraphicsContext,
        localT: Double,
        width: CGFloat,
        iceBaseY: CGFloat,
        isDark: Bool,
        pose: (Double, CGFloat, CGFloat) -> HockeySkaterPose
    ) {
        let trailColorBase = isDark ? Color(hex: 0xBEE8FF) : Color(hex: 0xFFFFFF)
        let samples = 26
        for i in 1...samples {
            let dt = Double(i) * 0.036
            let sampleT = localT - dt
            guard sampleT > 0 else { break }
            let pt = pose(sampleT, width, iceBaseY)
            guard pt.active, pt.hop < 0.4 else { continue }
            let tx = snapToRetina(pt.x + 9.0)
            guard tx >= 0 && tx < width else { continue }

            let fade = 1.0 - (Double(i) / Double(samples + 1))
            let alpha = fade * (isDark ? 0.42 : 0.64)
            fillFinePixel(in: &context, x: tx, y: snapToRetina(pt.y - 1.0), width: 2.0, height: 1.0, color: trailColorBase.opacity(alpha))
            fillFinePixel(in: &context, x: tx - 2.0, y: snapToRetina(pt.y + 0.5), width: 1.5, height: 1.0, color: trailColorBase.opacity(alpha * 0.72))
        }
    }

    // MARK: Scene 1 — Alpine Skiing Tumble & Recovery Story (`skiing`, 0–22s)

    private struct SkierStoryPose {
        let x: CGFloat
        let groundY: CGFloat
        let hopHeight: CGFloat
        let speed: Double
        let flipX: Bool
        let frame: Int
        let carving: Bool
        let tumbled: Bool
        let active: Bool
    }

    private static func skierStoryPose(at t: Double, width: CGFloat, iceBaseY: CGFloat) -> SkierStoryPose {
        let margin: CGFloat = 32.0
        guard t >= 0.0 && t <= 20.85 else {
            return SkierStoryPose(x: t < 0 ? -margin : width + margin, groundY: iceBaseY - 2.0, hopHeight: 0, speed: 0, flipX: false, frame: 0, carving: false, tumbled: false, active: false)
        }

        let rampX = snapToRetina(min(max(width * 0.37, 82.0), width - 118.0))
        let rampLipX = rampX + CGFloat(skiRampSprite.width) * px - 10.0
        let landX = min(width - 54.0, rampLipX + 54.0)
        let tumbleX = landX + 9.0
        let baseY = iceBaseY - 2.0

        if t < 4.5 {
            // 起: Silky 6-frame S-turn carving entry from left edge
            let u = clamp01(t / 4.5)
            let x = -margin + (rampX - 22.0 + margin) * CGFloat(u)
            let gy = baseY + CGFloat(sin(u * 4.0 * .pi) * 2.4)
            let frame = Int(floor(t * 10.0)) % 6
            return SkierStoryPose(x: x, groundY: gy, hopHeight: 0, speed: 0.95, flipX: false, frame: frame, carving: true, tumbled: false, active: true)
        } else if t < 6.6 {
            // 承: Crouch into rhythmic 2-frame aerodynamic speed tuck approaching ramp!
            let u = easeInOutCubic((t - 4.5) / 2.1)
            let x = lerpCG(rampX - 22.0, rampX - 5.0, u)
            let gy = baseY + CGFloat(sin(u * .pi) * 0.7)
            let tuckFrame = 6 + (Int(floor((t - 4.5) * 6.0)) % 2)
            return SkierStoryPose(x: x, groundY: gy, hopHeight: 0, speed: 1.15, flipX: false, frame: tuckFrame, carving: true, tumbled: false, active: true)
        } else if t < 7.45 {
            // 承: Climbing smoothly up the curved snow ramp lip!
            let u = clamp01((t - 6.6) / 0.85)
            let x = lerpCG(rampX - 5.0, rampLipX, u)
            let lift = CGFloat(pow(u, 1.2) * 8.5)
            return SkierStoryPose(x: x, groundY: baseY, hopHeight: lift, speed: 1.25, flipX: false, frame: 6, carving: false, tumbled: false, active: true)
        } else if t < 9.85 {
            // 承: Acrobatic mid-air grab spin!
            let u = clamp01((t - 7.45) / 2.40)
            let x = lerpCG(rampLipX, landX, u)
            let hop = CGFloat(8.5 * (1.0 - u) + 10.5 * sin(u * .pi))
            let cappedHop = min(hop, 11.5)
            let isGrab = u >= 0.20 && u <= 0.78
            let isSpinFlip = u >= 0.38 && u <= 0.58
            return SkierStoryPose(x: x, groundY: baseY, hopHeight: cappedHop, speed: 1.35, flipX: isSpinFlip, frame: isGrab ? 9 : 8, carving: false, tumbled: false, active: true)
        } else if t < 10.55 {
            // 转: Squash-on-landing compression → comic tumble into snow puff!
            let u = easeOutCubic((t - 9.85) / 0.70)
            let x = lerpCG(landX, tumbleX, u)
            let isLandSquash = u < 0.28
            return SkierStoryPose(x: x, groundY: baseY, hopHeight: 0, speed: isLandSquash ? 0.6 : 0.1, flipX: false, frame: isLandSquash ? 10 : 11, carving: false, tumbled: !isLandSquash, active: true)
        } else if t < 12.4 {
            // 转: Adorable comic snow tumble pause (dizzy `?` & orbiting stars!)
            return SkierStoryPose(x: tumbleX, groundY: baseY, hopHeight: 0, speed: 0.05, flipX: false, frame: 11, carving: false, tumbled: true, active: true)
        } else if t < 13.7 {
            // 转: Energetic snow shake-off!
            let shake = CGFloat(sin((t - 12.4) * 32.0) * 1.25)
            return SkierStoryPose(x: tumbleX + shake, groundY: baseY, hopHeight: 0, speed: 0.3, flipX: false, frame: 12, carving: false, tumbled: false, active: true)
        } else if t < 15.5 {
            // 转: Anticipation crouch → spring back onto skis → cushioned squash landing!
            let u = clamp01((t - 13.7) / 1.8)
            let springHop: CGFloat
            let frame: Int
            if u < 0.12 {
                springHop = 0
                frame = 10 // anticipation crouch
            } else if u < 0.44 {
                let hp = (u - 0.12) / 0.32
                springHop = CGFloat(sin(hp * .pi) * 5.6)
                frame = 8 // stretch air pose
            } else if u < 0.64 {
                springHop = 0
                frame = 10 // cushioned squash landing
            } else {
                springHop = 0
                frame = 0
            }
            return SkierStoryPose(x: tumbleX, groundY: baseY, hopHeight: springHop, speed: 0.35, flipX: false, frame: frame, carving: false, tumbled: false, active: true)
        } else {
            // 合: Triumphant high-speed final carve & cheerful wave OUT right edge!
            let u = easeInCubic((t - 15.5) / 5.3)
            let x = lerpCG(tumbleX, width + margin, u)
            let gy = baseY + CGFloat(sin(u * 4.5 * .pi) * 2.6)
            let isWaving = t >= 16.2 && t <= 18.8
            let frame = isWaving ? 13 : (Int(floor(t * 11.0)) % 6)
            return SkierStoryPose(x: x, groundY: gy, hopHeight: 0, speed: 0.6 + 0.9 * u, flipX: false, frame: frame, carving: true, tumbled: false, active: true)
        }
    }

    private static func drawSkiingScene(
        in context: inout GraphicsContext,
        size: CGSize,
        localT: Double,
        isDark: Bool
    ) {
        guard localT < 21.0 else { return }

        let w = size.width
        let iceBaseY = size.height - 4.5
        let rampX = snapToRetina(min(max(w * 0.37, 82.0), w - 118.0))
        let rampY = snapToRetina(iceBaseY - CGFloat(skiRampSprite.height) * px)
        let pineX = snapToRetina(max(8.0, rampX - 18.0))
        let pineY = snapToRetina(iceBaseY - CGFloat(snowPineSprite.height) * px - 1.0)

        // 1. Sculpted snow jump ramp & layered alpine pine emerge (3.0..4.5s) and frost away (17.0..18.8s)
        let propAlpha: Double
        if localT < 3.0 {
            propAlpha = 0
        } else if localT < 4.5 {
            propAlpha = easeOutCubic((localT - 3.0) / 1.5)
        } else if localT < 17.0 {
            propAlpha = 1.0
        } else if localT < 18.8 {
            propAlpha = 1.0 - easeInCubic((localT - 17.0) / 1.8)
        } else {
            propAlpha = 0
        }

        if propAlpha > 0.02 {
            drawContactShadow(in: &context, centerX: pineX + 7.5, baselineY: iceBaseY - 1.0, radiusX: 6.5, opacityScale: propAlpha, isDark: isDark)
            drawIceReflection(snowPineSprite, in: &context, originX: pineX, baselineY: iceBaseY - 1.0, hopHeight: 0, maxWidth: w, flipX: false, isDark: isDark, opacity: propAlpha)
            drawSprite(snowPineSprite, in: &context, originX: pineX, originY: pineY, maxWidth: w, flipX: false, isDark: isDark, opacity: propAlpha)

            drawContactShadow(in: &context, centerX: rampX + 12.0, baselineY: iceBaseY, radiusX: 12.0, opacityScale: propAlpha, isDark: isDark)
            drawSprite(skiRampSprite, in: &context, originX: rampX, originY: rampY, maxWidth: w, flipX: false, isDark: isDark, opacity: propAlpha)
        }

        let pose = skierStoryPose(at: localT, width: w, iceBaseY: iceBaseY)
        guard pose.active else { return }

        // 2. Silky 60fps twin carved ski tracks across the ice
        let trackBase = isDark ? Color(hex: 0xC8ECFF) : Color(hex: 0xFFFFFF)
        let samples = 30
        for i in 1...samples {
            let sampleT = localT - Double(i) * 0.036
            guard sampleT > 0 else { break }
            let past = skierStoryPose(at: sampleT, width: w, iceBaseY: iceBaseY)
            guard past.active, past.carving, past.hopHeight < 0.6 else { continue }
            let tx = snapToRetina(past.x + 11.0)
            guard tx >= 0 && tx < w else { continue }

            let fade = 1.0 - (Double(i) / Double(samples + 1))
            let alpha = fade * (isDark ? 0.50 : 0.74)
            fillFinePixel(in: &context, x: tx, y: snapToRetina(past.groundY - 1.5), width: 2.5, height: 1.0, color: trackBase.opacity(alpha))
            fillFinePixel(in: &context, x: tx, y: snapToRetina(past.groundY + 0.5), width: 2.5, height: 1.0, color: trackBase.opacity(alpha * 0.80))
        }

        let sprite = skierFrames[pose.frame]
        let spriteW = CGFloat(sprite.width) * px
        let spriteH = CGFloat(sprite.height) * px
        let drawX = snapToRetina(pose.x)
        let drawY = snapToRetina(pose.groundY - spriteH - pose.hopHeight)

        // 3. Ground contact shadow + glossy ice reflection (fades naturally while airborne!)
        let shadowScale = max(0.48, 1.0 - Double(pose.hopHeight) * 0.042)
        drawContactShadow(
            in: &context,
            centerX: drawX + spriteW * 0.5,
            baselineY: pose.groundY,
            radiusX: 10.5 * CGFloat(shadowScale),
            opacityScale: shadowScale,
            isDark: isDark
        )
        drawIceReflection(
            sprite,
            in: &context,
            originX: drawX,
            baselineY: pose.groundY,
            hopHeight: pose.hopHeight,
            maxWidth: w,
            flipX: pose.flipX,
            isDark: isDark
        )

        // 4. Frothy 60fps snow-powder rooster tail when carving
        if pose.carving && pose.hopHeight < 0.5 {
            let isFinale = localT >= 15.5
            let powderBase = isDark ? Color(hex: 0xE6F7FF) : Color(hex: 0xFFFFFF)
            let tick = localT * (isFinale ? 24.0 : 19.0)
            let count = isFinale ? 11 : 7
            for p in 0..<count {
                let phase = (tick + Double(p) * 0.85).truncatingRemainder(dividingBy: 5.0)
                let norm = phase / 5.0
                let dist = CGFloat(phase) * (isFinale ? 3.5 : 2.8) + 2.0
                let lift = CGFloat(sin(norm * .pi)) * (isFinale ? 6.8 : 4.6) + CGFloat(p % 2) * 1.1
                let sx = snapToRetina(drawX + 3.0 - dist)
                let sy = snapToRetina(pose.groundY - 1.5 - lift)
                if sx >= 0 && sx < w {
                    let alpha = max(0, (1.0 - norm) * (isDark ? 0.88 : 0.96))
                    let pSize: CGFloat = (p % 2 == 0) ? 1.5 : 1.0
                    fillFinePixel(in: &context, x: sx, y: sy, width: pSize, height: pSize, color: powderBase.opacity(alpha))
                }
            }
        }

        // 5. Mid-air grab spin glint sparkles (7.9..9.1s)
        if localT >= 7.9 && localT < 9.1 {
            drawSparkleBurst(
                in: &context,
                centerX: drawX + spriteW * 0.5,
                centerY: drawY + spriteH * 0.5,
                progress: (localT - 7.9) / 1.2,
                radius: 14.0,
                primary: Color(hex: 0xFFC845),
                secondary: Color(hex: 0xFFFFFF)
            )
        }

        // 6. Big comic snow-puff burst on off-balance tumble landing (9.85..11.0s)
        if localT >= 9.85 && localT < 11.0 {
            drawSparkleBurst(
                in: &context,
                centerX: drawX + spriteW * 0.45,
                centerY: pose.groundY - 3.0,
                progress: (localT - 9.85) / 1.15,
                radius: 17.5,
                primary: Color(hex: 0xFFFFFF),
                secondary: Color(hex: 0xB8DCFA)
            )
        }

        // 7. Shake-off flying pixel snow flecks (12.4..13.7s)
        if localT >= 12.4 && localT < 13.7 {
            let sp = (localT - 12.4).truncatingRemainder(dividingBy: 0.42) / 0.42
            drawSparkleBurst(
                in: &context,
                centerX: drawX + spriteW * 0.5,
                centerY: drawY + spriteH * 0.5,
                progress: sp,
                radius: 12.5,
                primary: Color(hex: 0xFFFFFF),
                secondary: Color(hex: 0xB8DCFA)
            )
        }

        // 8. Live 60fps Crimson-Gold Alpine Scarf Physics + Skier Sprite!
        if !pose.tumbled {
            let scarfX = pose.flipX ? (drawX + 14.5) : (drawX + 9.5)
            let scarfY = drawY + (pose.frame == 6 || pose.frame == 7 || pose.frame == 10 ? 10.5 : 8.5)
            drawFlowingScarfTail(
                in: &context,
                anchorX: scarfX,
                anchorY: scarfY,
                trailDir: pose.flipX ? 1.0 : -1.0,
                speed: pose.speed,
                time: localT,
                highlight: Color(hex: 0xFF6B7B),
                shadow: Color(hex: 0xFFC845),
                segments: 5,
                opacity: 1.0
            )
        }
        drawSprite(sprite, in: &context, originX: drawX, originY: drawY, maxWidth: w, flipX: pose.flipX, isDark: isDark)

        // 9. Story Emotes & Orbiting Dizzy Stars
        if localT >= 10.55 && localT < 12.4 {
            let dt = localT - 10.55
            drawEmote(
                emoteQuestionSprite,
                in: &context,
                anchorX: drawX + 8.5,
                anchorTopY: drawY + 8.5,
                maxWidth: w,
                phase: dt,
                isDark: isDark
            )
            for s in 0..<2 {
                let ang = dt * 5.8 + Double(s) * .pi
                let ox = snapToRetina(drawX + 8.5 + CGFloat(cos(ang)) * 8.5)
                let oy = snapToRetina(max(2.0, drawY + 7.0 + CGFloat(sin(ang)) * 2.2))
                fillFinePixel(in: &context, x: ox, y: oy, width: 2.0, height: 2.0, color: Color(hex: 0xFFC845))
                fillFinePixel(in: &context, x: ox + 0.5, y: oy + 0.5, width: 1.0, height: 1.0, color: Color(hex: 0xFFFFFF))
            }
        }

        if localT >= 14.15 && localT < 15.35 {
            drawEmote(
                emoteExclaimGold,
                in: &context,
                anchorX: drawX + spriteW * 0.5,
                anchorTopY: drawY,
                maxWidth: w,
                phase: localT - 14.15,
                isDark: isDark
            )
        }

        if localT >= 16.2 && localT < 19.0 {
            drawEmote(
                emoteMusicSprite,
                in: &context,
                anchorX: drawX + spriteW * 0.58,
                anchorTopY: drawY,
                maxWidth: w,
                phase: localT - 16.2,
                isDark: isDark
            )
        }
    }

    // MARK: Scene 2 — Ice Fishing Story: Old Boot First, Gleaming Trout Next! (`fishing`, 0–22s)

    private static func drawFishingScene(
        in context: inout GraphicsContext,
        size: CGSize,
        localT: Double,
        isDark: Bool
    ) {
        guard localT < 21.0 else { return }

        let w = size.width
        let iceBaseY = size.height - 4.5
        let margin: CGFloat = 30.0

        let stopX = snapToRetina(min(max(w * 0.36, 44.0), w - 92.0))
        let holeCenterX = snapToRetina(stopX + 38.0)
        let holeCenterY = snapToRetina(iceBaseY - 1.5)
        let groundedBucketX = snapToRetina(stopX - 11.5)
        let bootRestX = snapToRetina(min(w - 16.0, holeCenterX + 16.0))
        let bootRestY = snapToRetina(iceBaseY - CGFloat(oldBootSprite.height) * px)

        // 1. Shimmering pixel ice-hole smoothly opens (1.6..3.4s) & gently refrosts (18.8..20.6s)
        let holeAlpha: Double
        if localT < 1.6 {
            holeAlpha = 0
        } else if localT < 3.4 {
            holeAlpha = easeOutCubic((localT - 1.6) / 1.8)
        } else if localT < 18.8 {
            holeAlpha = 1.0
        } else if localT < 20.6 {
            holeAlpha = 1.0 - easeOutCubic((localT - 18.8) / 1.8)
        } else {
            holeAlpha = 0
        }

        if holeAlpha > 0.01 {
            drawPixelIceHole(
                in: &context,
                centerX: holeCenterX,
                centerY: holeCenterY,
                alpha: holeAlpha,
                localT: localT,
                isDark: isDark
            )
        }

        // Discarded laced leather old boot sitting comically beside the ice-hole (10.1s+)
        if localT >= 10.1 && holeAlpha > 0.02 {
            drawContactShadow(in: &context, centerX: bootRestX + 5.0, baselineY: iceBaseY, radiusX: 4.5, opacityScale: holeAlpha, isDark: isDark)
            drawIceReflection(oldBootSprite, in: &context, originX: bootRestX, baselineY: iceBaseY, hopHeight: 0, maxWidth: w, flipX: false, isDark: isDark, opacity: holeAlpha)
            drawSprite(oldBootSprite, in: &context, originX: bootRestX, originY: bootRestY, maxWidth: w, flipX: false, isDark: isDark, opacity: holeAlpha)
        }

        // Smooth 8-frame cozy walk & 4-frame energetic trout wiggle!
        let walkTick = Int(floor(localT * 10.0)) % 8
        let fishWiggleTick = Int(floor(localT * 12.0)) % 4
        let lineColor = isDark
            ? Color(hex: 0xD8F2FF).opacity(0.68)
            : Color(hex: 0x263E59).opacity(0.65)

        // 2. 4-Act Story Choreography
        if localT < 3.2 {
            // 起 (0..3.2s): Fur-hooded winter angler waddles smoothly IN from offscreen left
            let p = easeOutCubic(localT / 3.2)
            let x = snapToRetina(-margin + (stopX + margin) * CGFloat(p))
            let sprite = anglerWalkEmptyFrames[walkTick]
            let drawY = snapToRetina(iceBaseY - CGFloat(sprite.height) * px)
            drawBootFootprints(in: &context, upToX: x + 4.0, fromX: max(2.0, x - 34.0), baselineY: iceBaseY, isDark: isDark)
            drawContactShadow(in: &context, centerX: x + 8.5, baselineY: iceBaseY, radiusX: 8.5, isDark: isDark)
            drawIceReflection(sprite, in: &context, originX: x, baselineY: iceBaseY, hopHeight: 0, maxWidth: w, flipX: false, isDark: isDark)
            drawSprite(sprite, in: &context, originX: x, originY: drawY, maxWidth: w, flipX: false, isDark: isDark)
        } else if localT < 18.0 {
            let isBootYank = localT >= 6.75 && localT < 9.75
            let isBigBite = localT >= 11.5 && localT < 12.4
            let isTugOfWar = localT >= 12.4 && localT < 14.3
            let isFishLeaping = localT >= 14.3 && localT < 15.9
            let isAnticipationCrouch = localT >= 16.28 && localT < 16.50
            let isCelebrating = localT >= 16.5 && localT < 18.0
            let fishLandedInBucket = localT >= 15.85

            // Joyful celebration double-hop with smooth damped bounce (16.5..18.0s)
            let hopOffset: CGFloat
            if isCelebrating {
                hopOffset = CGFloat(dampedHop((localT - 16.5) / 0.75, height: 4.0))
            } else {
                hopOffset = 0
            }

            let tugStrainX: CGFloat = isTugOfWar
                ? CGFloat(sin((localT - 12.4) * 28.0) * 0.9 - 1.0)
                : 0

            let anglerSprite: PixelSprite
            let rodTipOffsetX: CGFloat
            let rodTipOffsetY: CGFloat
            if isCelebrating {
                anglerSprite = anglerJoyHopSprite
                rodTipOffsetX = 18.5
                rodTipOffsetY = 1.0
            } else if isAnticipationCrouch {
                anglerSprite = anglerCrouchSprite
                rodTipOffsetX = 19.5
                rodTipOffsetY = 7.0
            } else if isTugOfWar {
                let tugHard = Int(floor((localT - 12.4) * 6.0)) % 2 == 0
                anglerSprite = tugHard ? anglerTugHardSprite : anglerReelSprite
                rodTipOffsetX = 20.5
                rodTipOffsetY = tugHard ? 4.0 : 2.0
            } else if isBootYank || isBigBite || isFishLeaping {
                anglerSprite = anglerReelSprite
                rodTipOffsetX = 20.5
                rodTipOffsetY = 2.0
            } else {
                anglerSprite = anglerCastSprite
                rodTipOffsetX = 22.5
                rodTipOffsetY = 6.0
            }

            let anglerDrawX = snapToRetina(stopX + tugStrainX)
            let anglerY = snapToRetina(iceBaseY - CGFloat(anglerSprite.height) * px - hopOffset)
            let rodTip = CGPoint(x: anglerDrawX + rodTipOffsetX, y: anglerY + rodTipOffsetY)

            // Grounded strapped wooden bucket + glossy ice reflection
            let bucketSprite = fishLandedInBucket ? bucketFishFrames[fishWiggleTick] : bucketEmptySprite
            let bucketY = snapToRetina(iceBaseY - CGFloat(bucketSprite.height) * px)
            drawContactShadow(in: &context, centerX: groundedBucketX + 4.5, baselineY: iceBaseY, radiusX: 4.5, isDark: isDark)
            drawIceReflection(bucketSprite, in: &context, originX: groundedBucketX, baselineY: iceBaseY, hopHeight: 0, maxWidth: w, flipX: false, isDark: isDark)
            drawSprite(bucketSprite, in: &context, originX: groundedBucketX, originY: bucketY, maxWidth: w, flipX: false, isDark: isDark)

            // Angler + contact shadow + glossy ice reflection
            let shadowScale = max(0.62, 1.0 - Double(hopOffset) * 0.08)
            drawContactShadow(in: &context, centerX: anglerDrawX + 7.5, baselineY: iceBaseY, radiusX: 8.5 * CGFloat(shadowScale), opacityScale: shadowScale, isDark: isDark)
            drawIceReflection(anglerSprite, in: &context, originX: anglerDrawX, baselineY: iceBaseY, hopHeight: hopOffset, maxWidth: w, flipX: false, isDark: isDark)
            drawSprite(anglerSprite, in: &context, originX: anglerDrawX, originY: anglerY, maxWidth: w, flipX: false, isDark: isDark)

            // --- Act 1–2: First Cast (3.2..6.75s) & Patient Waiting `...` (4.5..6.4s) ---
            if localT < 6.75 {
                let castProgress = easeOutCubic(clamp01((localT - 3.2) / 0.9))
                let isNibble = localT >= 6.4
                let bobDip: CGFloat = isNibble
                    ? CGFloat(1.8 + sin((localT - 6.4) * 30.0) * 1.1)
                    : CGFloat(sin(localT * 4.5) * 0.85)
                let endPt = lerpPoint(rodTip, CGPoint(x: holeCenterX, y: snapToRetina(holeCenterY - 0.5 + bobDip)), CGFloat(castProgress))
                drawSteppedLine(in: &context, from: rodTip, to: endPt, color: lineColor)

                if castProgress > 0.85 {
                    fillFinePixel(in: &context, x: endPt.x - 1.0, y: endPt.y - 2.0, width: 2.0, height: 1.5, color: Color(hex: 0xE63950))
                    fillFinePixel(in: &context, x: endPt.x - 1.0, y: endPt.y - 0.5, width: 2.0, height: 1.0, color: Color(hex: 0xFFFFFF))
                }
                if localT >= 4.5 && localT < 6.4 {
                    let dotIdx = Int(floor((localT - 4.5) * 2.4)) % 3
                    drawEmote(
                        emoteDotsFrames[dotIdx],
                        in: &context,
                        anchorX: anglerDrawX + 7.5,
                        anchorTopY: anglerY + 1.0,
                        maxWidth: w,
                        phase: localT - 4.5,
                        isDark: isDark
                    )
                }
            }

            // --- Act 2 Twist: Fishing up the Humorous Laced Leather Old Boot (6.75..10.1s) & `?` ---
            if localT >= 6.75 && localT < 10.1 {
                let bootDanglePt = CGPoint(x: snapToRetina(stopX + 27.5), y: snapToRetina(iceBaseY - 17.0))
                let bootCenter: CGPoint
                if localT < 7.9 {
                    let u = easeOutCubic((localT - 6.75) / 1.15)
                    let arcLift = CGFloat(sin(u * .pi) * 7.8)
                    let basePt = lerpPoint(CGPoint(x: holeCenterX, y: holeCenterY), bootDanglePt, CGFloat(u))
                    bootCenter = CGPoint(x: basePt.x, y: basePt.y - arcLift)
                    drawSteppedLine(in: &context, from: rodTip, to: bootCenter, color: lineColor)

                    let dropColor = isDark ? Color(hex: 0x82F7FF).opacity(max(0, 1.0 - u)) : Color(hex: 0x38BDF8).opacity(max(0, 1.0 - u))
                    fillFinePixel(in: &context, x: snapToRetina(holeCenterX - 5.5 * CGFloat(u)), y: snapToRetina(holeCenterY - 6.5 * CGFloat(sin(u * .pi))), width: 1.5, height: 1.5, color: dropColor)
                    fillFinePixel(in: &context, x: snapToRetina(holeCenterX + 6.5 * CGFloat(u)), y: snapToRetina(holeCenterY - 5.5 * CGFloat(sin(u * .pi))), width: 1.5, height: 1.5, color: dropColor)
                } else if localT < 9.3 {
                    let sway = CGFloat(sin((localT - 7.9) * 5.2) * 1.5)
                    bootCenter = CGPoint(x: bootDanglePt.x + sway, y: bootDanglePt.y)
                    drawSteppedLine(in: &context, from: rodTip, to: bootCenter, color: lineColor)

                    drawEmote(
                        emoteQuestionSprite,
                        in: &context,
                        anchorX: anglerDrawX + 7.5,
                        anchorTopY: anglerY,
                        maxWidth: w,
                        phase: localT - 7.9,
                        isDark: isDark
                    )
                } else {
                    let u = clamp01((localT - 9.3) / 0.8)
                    let target = CGPoint(x: bootRestX + 5.0, y: bootRestY + 5.0)
                    let basePt = lerpPoint(bootDanglePt, target, CGFloat(u))
                    bootCenter = CGPoint(x: basePt.x, y: basePt.y - CGFloat(sin(u * .pi) * 10.5))
                }

                let bx = snapToRetina(bootCenter.x - CGFloat(oldBootSprite.width) * px * 0.5)
                let by = snapToRetina(bootCenter.y - CGFloat(oldBootSprite.height) * px * 0.5)
                drawSprite(oldBootSprite, in: &context, originX: bx, originY: by, maxWidth: w, flipX: false, isDark: isDark)
            }

            // --- Act 2->3: Re-cast (10.1..11.5s), Hard Bite `!` (11.5..12.4s) & Tug-of-War (12.4..14.3s) ---
            if localT >= 10.1 && localT < 14.3 {
                let recastProgress = easeOutCubic(clamp01((localT - 10.1) / 0.45))
                let bobDip: CGFloat
                if isTugOfWar {
                    bobDip = CGFloat(2.2 + sin((localT - 12.4) * 36.0) * 1.4)
                } else if isBigBite {
                    bobDip = CGFloat(2.4 + sin((localT - 11.5) * 40.0) * 1.4)
                } else {
                    bobDip = CGFloat(sin(localT * 4.5) * 0.7)
                }
                let waterPt = CGPoint(x: holeCenterX, y: snapToRetina(holeCenterY - 0.5 + bobDip))
                let lineEnd = lerpPoint(rodTip, waterPt, CGFloat(recastProgress))

                if isTugOfWar {
                    let midPt = CGPoint(
                        x: (rodTip.x + lineEnd.x) * 0.5 + CGFloat(sin((localT - 12.4) * 32.0) * 1.3),
                        y: (rodTip.y + lineEnd.y) * 0.5 + 3.2
                    )
                    drawSteppedLine(in: &context, from: rodTip, to: midPt, color: lineColor)
                    drawSteppedLine(in: &context, from: midPt, to: lineEnd, color: lineColor)

                    // 60fps parabolic water droplet arcs bursting from ice-hole!
                    let splashCycle = (localT - 12.4).truncatingRemainder(dividingBy: 0.45) / 0.45
                    let splashColor = isDark
                        ? Color(hex: 0x82F7FF).opacity(max(0, 1.0 - splashCycle))
                        : Color(hex: 0x38BDF8).opacity(max(0, 1.0 - splashCycle))
                    let offsets: [(CGFloat, CGFloat)] = [(-8, -6), (-4, -10), (0, -11), (4, -10), (8, -7)]
                    for (dx, dy) in offsets {
                        let dpx = snapToRetina(holeCenterX + dx * CGFloat(splashCycle))
                        let dpy = snapToRetina(holeCenterY + dy * CGFloat(sin(splashCycle * .pi)))
                        fillFinePixel(in: &context, x: dpx, y: dpy, width: 1.5, height: 1.5, color: splashColor)
                    }
                } else {
                    drawSteppedLine(in: &context, from: rodTip, to: lineEnd, color: lineColor)
                    if recastProgress > 0.8 && (!isBigBite || sin((localT - 11.5) * 32.0) > -0.1) {
                        fillFinePixel(in: &context, x: lineEnd.x - 1.0, y: lineEnd.y - 2.0, width: 2.0, height: 1.5, color: Color(hex: 0xE63950))
                        fillFinePixel(in: &context, x: lineEnd.x - 1.0, y: lineEnd.y - 0.5, width: 2.0, height: 1.0, color: Color(hex: 0xFFFFFF))
                    }
                }
            }

            if localT >= 11.5 && localT < 14.6 {
                drawEmote(
                    emoteExclaimUrgent,
                    in: &context,
                    anchorX: anglerDrawX + 7.5,
                    anchorTopY: anglerY,
                    maxWidth: w,
                    phase: localT - 11.5,
                    isDark: isDark
                )
            }

            // --- Act 3 Climax: Gleaming 16×9 Silver-Cyan Trout Leaping into the Bucket (14.3..15.9s) ---
            if isFishLeaping {
                let lp = clamp01((localT - 14.3) / 1.60)
                let startPt = CGPoint(x: holeCenterX, y: holeCenterY - 1.0)
                let endPt = CGPoint(x: groundedBucketX + 4.5, y: iceBaseY - 8.0)
                let fishX = snapToRetina(startPt.x + (endPt.x - startPt.x) * CGFloat(lp))
                let arcLift = CGFloat(sin(lp * .pi) * 15.0)
                let fishY = snapToRetina(startPt.y + (endPt.y - startPt.y) * CGFloat(lp) - arcLift)

                drawSteppedLine(
                    in: &context,
                    from: rodTip,
                    to: CGPoint(x: fishX + 1.5, y: fishY + 1.5),
                    color: lineColor
                )

                if lp < 0.74 {
                    let dropPhase = lp / 0.74
                    let dropColor = isDark
                        ? Color(hex: 0x82F7FF).opacity(max(0, 1.0 - dropPhase))
                        : Color(hex: 0x38BDF8).opacity(max(0, 1.0 - dropPhase))
                    let offsets: [(CGFloat, CGFloat)] = [(-10, -7), (-6, -11), (-2, -13), (3, -12), (7, -10), (10, -7)]
                    for (dx, dy) in offsets {
                        let dpx = snapToRetina(holeCenterX + dx * CGFloat(dropPhase))
                        let dpy = snapToRetina(holeCenterY + dy * CGFloat(sin(dropPhase * .pi)))
                        fillFinePixel(in: &context, x: dpx, y: dpy, width: 1.5, height: 1.5, color: dropColor)
                    }
                }

                let fishSprite = leapingFishFrames[fishWiggleTick]
                let fx = snapToRetina(fishX - CGFloat(fishSprite.width) * px * 0.5)
                let fy = snapToRetina(fishY - CGFloat(fishSprite.height) * px * 0.5)
                drawSprite(fishSprite, in: &context, originX: fx, originY: fy, maxWidth: w, flipX: false, isDark: isDark)
            }

            if localT >= 15.85 && localT < 16.55 {
                drawSparkleBurst(
                    in: &context,
                    centerX: groundedBucketX + 4.5,
                    centerY: iceBaseY - 8.5,
                    progress: (localT - 15.85) / 0.70,
                    radius: 12.5,
                    primary: Color(hex: 0x82F7FF),
                    secondary: Color(hex: 0xFFFFFF)
                )
            }

            if isCelebrating {
                drawEmote(
                    localT < 17.25 ? emoteStarSprite : emoteHeartSprite,
                    in: &context,
                    anchorX: anglerDrawX + 7.5,
                    anchorTopY: anglerY,
                    maxWidth: w,
                    phase: localT - 16.5,
                    isDark: isDark
                )
            }
        } else {
            // 合 (18.0..20.95s): Angler shoulders rod & fish-filled bucket and strolls merrily OUT right!
            let p = easeInCubic(clamp01((localT - 18.0) / 2.9))
            let x = snapToRetina(stopX + (w + margin - stopX) * CGFloat(p))
            let sprite = anglerWalkFishFrames[walkTick]
            let drawY = snapToRetina(iceBaseY - CGFloat(sprite.height) * px)
            drawBootFootprints(in: &context, upToX: min(w - 2.0, x + 2.0), fromX: max(stopX, x - 34.0), baselineY: iceBaseY, isDark: isDark)
            drawContactShadow(in: &context, centerX: x + 8.5, baselineY: iceBaseY, radiusX: 8.5, isDark: isDark)
            drawIceReflection(sprite, in: &context, originX: x, baselineY: iceBaseY, hopHeight: 0, maxWidth: w, flipX: false, isDark: isDark)
            drawSprite(sprite, in: &context, originX: x, originY: drawY, maxWidth: w, flipX: false, isDark: isDark)
            if localT < 19.6 {
                drawEmote(
                    emoteMusicSprite,
                    in: &context,
                    anchorX: x + 8.0,
                    anchorTopY: drawY,
                    maxWidth: w,
                    phase: localT - 18.0,
                    isDark: isDark
                )
            }
        }
    }

    // MARK: Scene 3 — Winter Snowman & Crimson Scarf Magic Story (`snowman`, 0–22s)

    private static func drawSnowmanScene(
        in context: inout GraphicsContext,
        size: CGSize,
        localT: Double,
        isDark: Bool
    ) {
        guard localT < 21.0 else { return }

        let w = size.width
        let iceBaseY = size.height - 4.5
        let margin: CGFloat = 30.0

        let snowmanCenterX = snapToRetina(min(max(w * 0.62, 118.0), w - 42.0))
        let snowmanW = CGFloat(snowmanStage1Base.width) * px
        let snowmanH = CGFloat(snowmanStage1Base.height) * px
        let snowmanOriginX = snapToRetina(snowmanCenterX - snowmanW * 0.5)
        let snowmanOriginY = snapToRetina(iceBaseY - snowmanH)
        let travH = CGFloat(travelerWalkFrames[0].height) * px
        let buildStandX = snapToRetina(snowmanOriginX - 18.0)

        let walkTick = Int(floor(localT * 10.0)) % 8
        let pushTick = Int(floor(localT * 8.0)) % 4

        // 1. Rolled-snow path across the ice (0..18.5s)
        let pathAlpha: Double = localT < 18.0 ? 1.0 : max(0, 1.0 - (localT - 18.0) / 2.2)
        if pathAlpha > 0.02 {
            let maxPathX: CGFloat
            if localT < 5.0 {
                let p = easeOutCubic(localT / 5.0)
                maxPathX = -margin + (snowmanCenterX + margin) * CGFloat(p)
            } else {
                maxPathX = snowmanCenterX
            }
            if maxPathX > 4.0 {
                let pathColor = (isDark ? Color(hex: 0xD8F2FF) : Color(hex: 0xFFFFFF)).opacity((isDark ? 0.24 : 0.48) * pathAlpha)
                let startX: CGFloat = 2.0
                let endX = min(w - 4.0, maxPathX)
                var rx = startX
                var idx = 0
                while rx < endX {
                    let rowJitter: CGFloat = (idx % 3 == 0) ? -1.0 : ((idx % 3 == 1) ? 0.5 : 0.0)
                    fillFinePixel(in: &context, x: snapToRetina(rx), y: snapToRetina(iceBaseY - 0.5 + rowJitter), width: 3.0, height: 1.5, color: pathColor)
                    rx += 5.0
                    idx += 1
                }
            }
        }

        // 2. Living Snowman progression & frost-mist dissolve (5.0..20.9s)
        let snowmanAlpha: Double
        if localT < 5.0 {
            snowmanAlpha = 0
        } else if localT < 18.6 {
            snowmanAlpha = 1.0
        } else if localT < 20.9 {
            snowmanAlpha = 1.0 - easeInCubic((localT - 18.6) / 2.3)
        } else {
            snowmanAlpha = 0
        }

        let snowmanSprite: PixelSprite?
        var snowmanBounceY: CGFloat = 0
        var snowmanAlive = false
        if snowmanAlpha > 0.02 {
            if localT < 7.75 {
                snowmanSprite = snowmanStage1Base
            } else if localT < 9.75 {
                snowmanSprite = snowmanStage2Torso
            } else if localT < 11.35 {
                snowmanSprite = snowmanStage3Bare
            } else if localT < 13.0 {
                snowmanSprite = snowmanStage4HatCarrot
            } else if localT < 16.0 {
                // MAGIC MOMENT: Blinks alive, bounces & waves happily with live fluttering crimson scarf!
                snowmanAlive = true
                let mt = localT - 13.0
                let frameSeq = [1, 0, 2, 3, 4, 1, 2, 3, 0, 4]
                let frameIdx = frameSeq[Int(floor(mt * 4.2)) % frameSeq.count]
                snowmanSprite = snowmanAliveFrames[frameIdx]
                if frameIdx == 2 {
                    snowmanBounceY = CGFloat(abs(sin(mt * 4.2 * .pi)) * 2.2)
                }
            } else {
                // Warm fond goodbye wave as traveler departs!
                snowmanAlive = true
                let waveTick = Int(floor((localT - 16.0) * 3.8)) % 2
                snowmanSprite = snowmanAliveFrames[waveTick == 0 ? 5 : 0]
            }
        } else {
            snowmanSprite = nil
        }

        // 3. Draw Living Snowman + Glossy Ice Reflection + 60fps Live Crimson Scarf Physics!
        if let sSprite = snowmanSprite {
            drawContactShadow(
                in: &context,
                centerX: snowmanCenterX,
                baselineY: iceBaseY,
                radiusX: 8.5,
                opacityScale: snowmanAlpha,
                isDark: isDark
            )
            drawIceReflection(
                sSprite,
                in: &context,
                originX: snowmanOriginX,
                baselineY: iceBaseY,
                hopHeight: snowmanBounceY,
                maxWidth: w,
                flipX: false,
                isDark: isDark,
                opacity: snowmanAlpha
            )
            if snowmanAlive {
                drawFlowingScarfTail(
                    in: &context,
                    anchorX: snowmanOriginX + 12.5,
                    anchorY: snapToRetina(snowmanOriginY - snowmanBounceY + 10.0),
                    trailDir: 1.0,
                    speed: 0.45,
                    time: localT,
                    highlight: Color(hex: 0xFF6B7B),
                    shadow: Color(hex: 0xE63950),
                    segments: 4,
                    opacity: snowmanAlpha
                )
            }
            drawSprite(
                sSprite,
                in: &context,
                originX: snowmanOriginX,
                originY: snapToRetina(snowmanOriginY - snowmanBounceY),
                maxWidth: w,
                flipX: false,
                isDark: isDark,
                opacity: snowmanAlpha
            )

            if localT >= 18.6 {
                let dp = clamp01((localT - 18.6) / 2.3)
                let mistColor = (isDark ? Color(hex: 0xD8F2FF) : Color(hex: 0xFFFFFF)).opacity(max(0, (1.0 - dp) * 0.85))
                let offsets: [(CGFloat, CGFloat)] = [(-8, 0), (-4, -3), (0, -1), (4, -4), (8, -2), (-2, -7), (3, -6)]
                for (idx, (dx, dy)) in offsets.enumerated() {
                    let lift = CGFloat(dp * 14.0 + Double(idx % 3) * 2.0)
                    let sway = CGFloat(sin(dp * 5.0 + Double(idx)) * 1.8)
                    let mx = snapToRetina(snowmanCenterX + dx + sway)
                    let my = snapToRetina(max(1.5, iceBaseY - 8.0 + dy - lift))
                    fillFinePixel(in: &context, x: mx, y: my, width: 1.5, height: 1.5, color: mistColor)
                }
            }
        }

        // 4. Blue-Beanie Traveler & Growing Snowballs Choreography
        var travX: CGFloat = buildStandX
        var travHop: CGFloat = 0
        var travSpeed: Double = 0.2
        var travFlipX = false
        var travSprite: PixelSprite = travelerWalkFrames[0]
        var travActive = true

        if localT < 5.0 {
            let p = easeOutCubic(localT / 5.0)
            travX = snapToRetina(-margin + (buildStandX + margin) * CGFloat(p))
            travSprite = travelerPushFrames[pushTick]
            travSpeed = 0.85 - 0.35 * p

            let ballSprite: PixelSprite
            if localT < 1.65 {
                ballSprite = snowballSmallSprite
            } else if localT < 3.30 {
                ballSprite = snowballMediumSprite
            } else {
                ballSprite = snowballLargeSprite
            }
            let ballW = CGFloat(ballSprite.width) * px
            let ballH = CGFloat(ballSprite.height) * px
            let ballRollBob = CGFloat(abs(sin(localT * 9.0)) * 0.75)
            let ballX = snapToRetina(travX + 17.5)
            let ballY = snapToRetina(iceBaseY - ballH - ballRollBob)
            drawContactShadow(in: &context, centerX: ballX + ballW * 0.5, baselineY: iceBaseY, radiusX: ballW * 0.44, isDark: isDark)
            drawIceReflection(ballSprite, in: &context, originX: ballX, baselineY: iceBaseY, hopHeight: ballRollBob, maxWidth: w, flipX: false, isDark: isDark)
            drawSprite(ballSprite, in: &context, originX: ballX, originY: ballY, maxWidth: w, flipX: false, isDark: isDark)
        } else if localT < 5.8 {
            let u = easeInOutCubic((localT - 5.0) / 0.8)
            travX = snapToRetina(lerpCG(buildStandX, buildStandX - 20.0, u))
            travFlipX = u < 0.85
            travSprite = travelerWalkFrames[walkTick]
            travSpeed = 0.65
        } else if localT < 7.75 {
            if localT < 7.05 {
                let u = easeInOutCubic((localT - 5.8) / 1.25)
                travX = snapToRetina(lerpCG(buildStandX - 20.0, buildStandX, u))
                travSprite = travelerPushFrames[pushTick]
                travSpeed = 0.6
                let bw = CGFloat(snowballMediumSprite.width) * px
                let bh = CGFloat(snowballMediumSprite.height) * px
                let bx = snapToRetina(travX + 17.5)
                let by = snapToRetina(iceBaseY - bh)
                drawContactShadow(in: &context, centerX: bx + bw * 0.5, baselineY: iceBaseY, radiusX: bw * 0.44, isDark: isDark)
                drawIceReflection(snowballMediumSprite, in: &context, originX: bx, baselineY: iceBaseY, hopHeight: 0, maxWidth: w, flipX: false, isDark: isDark)
                drawSprite(snowballMediumSprite, in: &context, originX: bx, originY: by, maxWidth: w, flipX: false, isDark: isDark)
            } else {
                let u = easeOutCubic((localT - 7.05) / 0.70)
                travX = buildStandX
                travSprite = u < 0.16 ? travelerCrouchSprite : travelerLiftSprite
                let startPt = CGPoint(x: buildStandX + 17.5, y: iceBaseY - 11.0)
                let endPt = CGPoint(x: snowmanCenterX - 5.5, y: iceBaseY - 16.0)
                let liftPt = lerpPoint(startPt, endPt, CGFloat(u))
                let arc = CGFloat(sin(u * .pi) * 4.5)
                drawSprite(snowballMediumSprite, in: &context, originX: snapToRetina(liftPt.x), originY: snapToRetina(liftPt.y - arc), maxWidth: w, flipX: false, isDark: isDark)
            }
        } else if localT < 9.75 {
            if localT < 8.45 {
                let u = easeInOutCubic((localT - 7.75) / 0.70)
                travX = snapToRetina(lerpCG(buildStandX, buildStandX - 11.0, u))
                travFlipX = u < 0.8
                travSprite = travelerWalkFrames[walkTick]
                travSpeed = 0.55
            } else if localT < 9.10 {
                let u = easeInOutCubic((localT - 8.45) / 0.65)
                travX = snapToRetina(lerpCG(buildStandX - 11.0, buildStandX + 1.0, u))
                travSprite = travelerPushFrames[pushTick]
                travSpeed = 0.55
                let bx = snapToRetina(travX + 17.5)
                let by = snapToRetina(iceBaseY - CGFloat(snowballSmallSprite.height) * px)
                drawSprite(snowballSmallSprite, in: &context, originX: bx, originY: by, maxWidth: w, flipX: false, isDark: isDark)
            } else {
                let u = easeOutCubic((localT - 9.10) / 0.65)
                travX = snapToRetina(buildStandX + 1.0)
                travHop = CGFloat(sin(u * .pi) * 2.5)
                travSprite = u < 0.15 ? travelerCrouchSprite : travelerLiftSprite
                let startPt = CGPoint(x: travX + 16.5, y: iceBaseY - 11.0)
                let endPt = CGPoint(x: snowmanCenterX - 4.0, y: iceBaseY - 19.0)
                let liftPt = lerpPoint(startPt, endPt, CGFloat(u))
                let arc = CGFloat(sin(u * .pi) * 4.0)
                drawSprite(snowballSmallSprite, in: &context, originX: snapToRetina(liftPt.x), originY: snapToRetina(liftPt.y - arc), maxWidth: w, flipX: false, isDark: isDark)
            }
        } else if localT < 13.0 {
            travX = snapToRetina(buildStandX + 2.5)
            travSprite = (localT >= 10.6 && localT < 12.95) ? travelerLiftSprite : travelerWalkFrames[0]
            if localT >= 10.6 && localT < 11.35 {
                travHop = CGFloat(sin((localT - 10.6) / 0.75 * .pi) * 2.2)
            }
            // Traveler wraps cozy crimson scarf onto the snowman's neck (11.95..12.98s)!
            if localT >= 11.95 && localT < 12.98 {
                let sw = easeInOutCubic((localT - 11.95) / 1.03)
                let sx = snapToRetina(lerpCG(travX + 15.0, snowmanOriginX + 5.5, sw))
                let sy = snapToRetina(snowmanOriginY + 9.5)
                fillFinePixel(in: &context, x: sx, y: sy, width: 7.0, height: 2.0, color: Color(hex: 0xFF6B7B))
                fillFinePixel(in: &context, x: sx + 1.0, y: sy + 1.5, width: 5.0, height: 1.0, color: Color(hex: 0x9E1B36))
            }
        } else if localT < 16.0 {
            // Delighted surprise jump backward as snowman comes ALIVE!
            let u = easeOutCubic(min(1.0, (localT - 13.0) / 0.65))
            travX = snapToRetina(lerpCG(buildStandX + 2.5, buildStandX - 9.0, u))
            travSprite = travelerJumpSprite
            travHop = CGFloat(dampedHop((localT - 13.0) / 0.95, height: 4.0))
            travSpeed = 0.5
        } else if localT < 17.4 {
            // Smooth 4-frame friendly goodbye wave!
            travX = snapToRetina(buildStandX - 9.0)
            let waveTick = Int(floor((localT - 16.0) * 6.5)) % 4
            travSprite = travelerWaveFrames[waveTick]
            travSpeed = 0.15
        } else if localT < 20.85 {
            let u = easeInCubic(clamp01((localT - 17.4) / 3.4))
            travX = snapToRetina(lerpCG(buildStandX - 9.0, w + margin, u))
            travSprite = travelerWalkFrames[walkTick]
            travSpeed = 0.4 + 0.85 * u
        } else {
            travActive = false
        }

        if travActive {
            let travY = snapToRetina(iceBaseY - travH - travHop)
            let shadowScale = max(0.62, 1.0 - Double(travHop) * 0.08)
            drawContactShadow(in: &context, centerX: travX + 9.5, baselineY: iceBaseY, radiusX: 8.0 * CGFloat(shadowScale), opacityScale: shadowScale, isDark: isDark)
            drawIceReflection(travSprite, in: &context, originX: travX, baselineY: iceBaseY, hopHeight: travHop, maxWidth: w, flipX: travFlipX, isDark: isDark)

            // Live 60fps trailing crimson scarf on Traveler BEFORE gifting it to the snowman at 11.95s!
            if localT < 11.95 {
                let scarfX = travFlipX ? (travX + 12.5) : (travX + 7.5)
                drawFlowingScarfTail(
                    in: &context,
                    anchorX: scarfX,
                    anchorY: travY + 10.5,
                    trailDir: travFlipX ? 1.0 : -1.0,
                    speed: travSpeed,
                    time: localT,
                    highlight: Color(hex: 0xFF6B7B),
                    shadow: Color(hex: 0xE63950),
                    segments: 4,
                    opacity: 1.0
                )
            }
            drawSprite(travSprite, in: &context, originX: travX, originY: travY, maxWidth: w, flipX: travFlipX, isDark: isDark)
        }

        // 5. Crisp Snow-Dust Sparkle Bursts on Each Stacked Tier & Magic Awakening!
        if localT >= 5.0 && localT < 5.75 {
            drawSparkleBurst(in: &context, centerX: snowmanCenterX, centerY: iceBaseY - 4.0, progress: (localT - 5.0) / 0.75, radius: 11.0, primary: Color(hex: 0xFFFFFF), secondary: Color(hex: 0xB8DCFA))
        }
        if localT >= 7.75 && localT < 8.45 {
            drawSparkleBurst(in: &context, centerX: snowmanCenterX, centerY: iceBaseY - 10.5, progress: (localT - 7.75) / 0.70, radius: 12.0, primary: Color(hex: 0xFFFFFF), secondary: Color(hex: 0xB8DCFA))
        }
        if localT >= 9.75 && localT < 10.45 {
            drawSparkleBurst(in: &context, centerX: snowmanCenterX, centerY: iceBaseY - 16.5, progress: (localT - 9.75) / 0.70, radius: 12.0, primary: Color(hex: 0xFFFFFF), secondary: Color(hex: 0xB8DCFA))
        }
        if localT >= 11.35 && localT < 12.0 {
            drawSparkleBurst(in: &context, centerX: snowmanCenterX, centerY: snowmanOriginY + 3.0, progress: (localT - 11.35) / 0.65, radius: 11.0, primary: Color(hex: 0xFFC845), secondary: Color(hex: 0xFFFFFF))
        }
        if localT >= 13.0 && localT < 14.3 {
            drawSparkleBurst(in: &context, centerX: snowmanCenterX, centerY: snowmanOriginY + 10.5, progress: (localT - 13.0) / 1.3, radius: 18.0, primary: Color(hex: 0xFFC845), secondary: Color(hex: 0xFF8EB6))
        }

        // 6. Story Pixel Emotes: Snowman `♥`, Traveler `!` -> `♥` -> `♪`!
        if localT >= 13.2 && localT < 16.4 && snowmanAlpha > 0.2 {
            drawEmote(
                emoteHeartSprite,
                in: &context,
                anchorX: snowmanCenterX + 11.5,
                anchorTopY: snowmanOriginY + 9.0,
                maxWidth: w,
                phase: localT - 13.2,
                isDark: isDark
            )
        }
        if localT >= 13.1 && localT < 15.95 && travActive {
            let travTopY = snapToRetina(iceBaseY - travH - travHop)
            drawEmote(
                localT < 14.15 ? emoteExclaimGold : emoteHeartSprite,
                in: &context,
                anchorX: travX + 9.5,
                anchorTopY: travTopY,
                maxWidth: w,
                phase: localT - 13.1,
                isDark: isDark
            )
        }
        if localT >= 16.0 && localT < 19.2 && travActive {
            let travTopY = snapToRetina(iceBaseY - travH - travHop)
            drawEmote(
                emoteMusicSprite,
                in: &context,
                anchorX: travX + 9.5,
                anchorTopY: travTopY,
                maxWidth: w,
                phase: localT - 16.0,
                isDark: isDark
            )
        }
    }

    private static func drawPixelIceHole(
        in context: inout GraphicsContext,
        centerX: CGFloat,
        centerY: CGFloat,
        alpha: Double,
        localT: Double,
        isDark: Bool
    ) {
        let rimColor = (isDark ? Color(hex: 0xB8E6FF) : Color(hex: 0xFFFFFF)).opacity(0.62 * alpha)
        let waterOuter = (isDark ? Color(hex: 0x0A2440) : Color(hex: 0x255B8A)).opacity(0.76 * alpha)
        let waterCore = (isDark ? Color(hex: 0x051529) : Color(hex: 0x133B61)).opacity(0.86 * alpha)

        fillFinePixel(in: &context, x: centerX - 9.0, y: centerY - 2.5, width: 18.0, height: 5.0, color: rimColor)
        fillFinePixel(in: &context, x: centerX - 11.0, y: centerY - 1.5, width: 22.0, height: 3.0, color: rimColor)

        fillFinePixel(in: &context, x: centerX - 8.0, y: centerY - 2.0, width: 16.0, height: 4.0, color: waterOuter)
        fillFinePixel(in: &context, x: centerX - 9.5, y: centerY - 1.0, width: 19.0, height: 2.0, color: waterOuter)
        fillFinePixel(in: &context, x: centerX - 6.5, y: centerY - 1.0, width: 13.0, height: 2.0, color: waterCore)

        let rippleOffset = CGFloat(sin(localT * 5.0) * 2.0)
        let glintColor = Color(hex: 0x82F7FF).opacity(0.65 * alpha)
        fillFinePixel(in: &context, x: snapToRetina(centerX - 3.5 + rippleOffset), y: centerY - 0.5, width: 3.0, height: 1.0, color: glintColor)
    }

    private static func drawBootFootprints(
        in context: inout GraphicsContext,
        upToX: CGFloat,
        fromX: CGFloat,
        baselineY: CGFloat,
        isDark: Bool
    ) {
        guard upToX > fromX + 4.0 else { return }
        let printColor = isDark
            ? Color(hex: 0x9CD6F7).opacity(0.24)
            : Color(hex: 0x6B9AC4).opacity(0.28)
        var x = fromX
        var step = 0
        while x < upToX {
            let py = snapToRetina(baselineY - (step % 2 == 0 ? 0.5 : -0.5))
            fillFinePixel(in: &context, x: snapToRetina(x), y: py, width: 2.0, height: 1.0, color: printColor)
            x += 5.5
            step += 1
        }
    }

    // MARK: Shared Grounding, Glossy Ice Reflections, 60fps Scarf Physics & Pixel Primitives

    /// Renders a subtle vertically-flipped glossy ice reflection (14–18% fading down to 3%) beneath
    /// grounded characters & major props using a pre-baked nearest-neighbor `CGImage` (1 GPU blit).
    private static func drawIceReflection(
        _ sprite: PixelSprite,
        in context: inout GraphicsContext,
        originX: CGFloat,
        baselineY: CGFloat,
        hopHeight: CGFloat,
        maxWidth: CGFloat,
        flipX: Bool,
        isDark: Bool,
        opacity: Double = 1.0
    ) {
        let hopFade = max(0.0, 1.0 - Double(hopHeight) * 0.085)
        let baseAlpha = (isDark ? 0.17 : 0.15) * opacity * hopFade
        guard baseAlpha > 0.015 else { return }

        let drawW = CGFloat(sprite.width) * px
        if originX + drawW < 0 || originX > maxWidth { return }

        let reflectionRows = min(9, sprite.height)
        guard reflectionRows > 0,
              let cgImage = sprite.cachedReflectionImage(forPalette: isDark) else {
            return
        }

        let gapY = hopHeight * 0.32
        let refY = snapToRetina(baselineY + 0.5 + gapY)
        let refH = CGFloat(reflectionRows) * 0.45 + 0.10

        var ctx = context
        ctx.opacity *= baseAlpha
        let image = Image(decorative: cgImage, scale: 1.0).interpolation(.none)
        if flipX {
            ctx.translateBy(x: originX + drawW, y: refY)
            ctx.scaleBy(x: -1, y: 1)
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: drawW, height: refH))
        } else {
            ctx.draw(image, in: CGRect(x: originX, y: refY, width: drawW, height: refH))
        }
    }

    /// 60fps independent secondary scarf & ribbon physics: draws 4–5 articulated trailing pixel
    /// segments oscillating smoothly with velocity & alpine breeze.
    private static func drawFlowingScarfTail(
        in context: inout GraphicsContext,
        anchorX: CGFloat,
        anchorY: CGFloat,
        trailDir: CGFloat,
        speed: Double,
        time: Double,
        highlight: Color,
        shadow: Color,
        segments: Int,
        opacity: Double
    ) {
        guard opacity > 0.02 else { return }
        let clampedSpeed = min(max(speed, 0.0), 1.4)
        let freq = 7.2 + clampedSpeed * 4.8
        let stretch = 1.15 + clampedSpeed * 0.55
        let droopPerSeg = max(0.12, 0.55 - clampedSpeed * 0.32)

        for i in 0..<segments {
            let idx = Double(i)
            let wave = sin(time * freq - idx * 0.88) * (0.55 + clampedSpeed * 0.55)
            let sx = snapToRetina(anchorX + trailDir * CGFloat(idx * stretch + 0.8))
            let sy = snapToRetina(anchorY + CGFloat(wave + idx * droopPerSeg))
            let segW: CGFloat = (i == segments - 1) ? 1.0 : 1.5
            let segColor = (i % 2 == 0) ? highlight : shadow

            // Sunlit top pixel + deeper shaded underside pixel
            fillFinePixel(in: &context, x: sx, y: sy, width: segW, height: 1.0, color: segColor.opacity(opacity))
            if i < segments - 1 {
                fillFinePixel(in: &context, x: sx, y: sy + 1.0, width: segW, height: 0.5, color: shadow.opacity(opacity * 0.85))
            }
        }
    }

    private static func drawContactShadow(
        in context: inout GraphicsContext,
        centerX: CGFloat,
        baselineY: CGFloat,
        radiusX: CGFloat,
        opacityScale: Double = 1.0,
        isDark: Bool
    ) {
        let shadowAlpha = (isDark ? 0.44 : 0.28) * opacityScale
        let shadowColor = isDark
            ? Color(hex: 0x05101D).opacity(shadowAlpha)
            : Color(hex: 0x4573A0).opacity(shadowAlpha)
        let oval = CGRect(
            x: snapToRetina(centerX - radiusX),
            y: snapToRetina(baselineY - 1.2),
            width: radiusX * 2.0,
            height: 2.6
        )
        context.fill(Path(ellipseIn: oval), with: .color(shadowColor))

        let glintAlpha = (isDark ? 0.15 : 0.30) * opacityScale
        let glintColor = isDark
            ? Color(hex: 0xB6E4FF).opacity(glintAlpha)
            : Color(hex: 0xFFFFFF).opacity(glintAlpha)
        fillFinePixel(
            in: &context,
            x: snapToRetina(centerX - radiusX * 0.55),
            y: snapToRetina(baselineY + 1.5),
            width: radiusX * 1.1,
            height: 0.5,
            color: glintColor
        )
    }

    private static func drawIceSpraySparks(
        in context: inout GraphicsContext,
        originX: CGFloat,
        baselineY: CGFloat,
        directionX: CGFloat,
        phase: Double,
        isDark: Bool
    ) {
        let sparkBase = isDark ? Color(hex: 0xD4F3FF) : Color(hex: 0xFFFFFF)
        for i in 0..<4 {
            let p = (phase * 3.4 + Double(i) * 0.26).truncatingRemainder(dividingBy: 1.0)
            let sx = snapToRetina(originX + directionX * CGFloat(p * 7.2 + Double(i) * 1.3))
            let sy = snapToRetina(baselineY - CGFloat(sin(p * .pi) * 4.0 + Double(i) * 0.7))
            let alpha = max(0, (1.0 - p) * (isDark ? 0.82 : 0.92))
            fillFinePixel(in: &context, x: sx, y: sy, width: 1.0, height: 1.0, color: sparkBase.opacity(alpha))
        }
    }

    private static func drawSnowflakes(
        in context: inout GraphicsContext,
        size: CGSize,
        elapsed: Double,
        isDark: Bool,
        foreground: Bool
    ) {
        let color = foreground
            ? (isDark ? Color(hex: 0xF0FAFF).opacity(0.84) : Color(hex: 0xFFFFFF).opacity(0.92))
            : (isDark ? Color(hex: 0x9ED5FF).opacity(0.42) : Color(hex: 0xE6F4FF).opacity(0.64))
        let w = Double(size.width)
        let h = Double(size.height)
        let flakeSize: CGFloat = foreground ? 1.5 : 1.0

        var batch = Path()
        for seed in snowflakeSeeds where seed.isForeground == foreground {
            let rawX = (seed.xPhase * w + elapsed * seed.driftX * 3.2).truncatingRemainder(dividingBy: w)
            let rawY = (seed.yPhase * h + elapsed * seed.speedY * 2.8).truncatingRemainder(dividingBy: h)
            let gx = snapToRetina(CGFloat(rawX < 0 ? rawX + w : rawX))
            let gy = snapToRetina(CGFloat(rawY < 0 ? rawY + h : rawY))
            batch.addRect(CGRect(x: gx, y: gy, width: flakeSize, height: flakeSize))
        }
        if !batch.isEmpty {
            context.fill(batch, with: .color(color))
        }
    }

    private static func drawSteppedPixelCrack(
        in context: inout GraphicsContext,
        from start: CGPoint,
        to end: CGPoint,
        color: Color,
        seed: Int
    ) {
        let dx = end.x - start.x
        let dy = end.y - start.y
        let steps = max(Int(max(abs(dx), abs(dy))), 1)
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let jag = ((i + seed * 3) % 7 == 0) ? CGFloat((seed % 2 == 0) ? 1.0 : -1.0) : 0
            let gx = floor(start.x + dx * t + jag)
            let gy = floor(start.y + dy * t)
            let taper = 1.0 - Double(t) * 0.45
            fillFinePixel(in: &context, x: gx, y: gy, width: finePx, height: finePx, color: color.opacity(taper))
        }
    }

    private static func drawSteppedLine(
        in context: inout GraphicsContext,
        from start: CGPoint,
        to end: CGPoint,
        color: Color
    ) {
        let dx = end.x - start.x
        let dy = end.y - start.y
        let steps = max(Int(max(abs(dx), abs(dy))), 1)
        var batch = Path()
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let gx = snapToRetina(start.x + dx * t)
            let gy = snapToRetina(start.y + dy * t)
            batch.addRect(CGRect(x: gx, y: gy, width: finePx, height: finePx))
        }
        context.fill(batch, with: .color(color))
    }

    private static func drawEmote(
        _ sprite: PixelSprite,
        in context: inout GraphicsContext,
        anchorX: CGFloat,
        anchorTopY: CGFloat,
        maxWidth: CGFloat,
        phase: Double,
        isDark: Bool,
        opacity: Double = 1.0
    ) {
        guard opacity > 0.02 else { return }
        let popLift = CGFloat(easeOutBack(min(1.0, phase / 0.24)) * 2.0)
        let bob = CGFloat(sin(phase * 5.6) * 1.15)
        let emoteW = CGFloat(sprite.width) * px
        let emoteH = CGFloat(sprite.height) * px
        let clampedX = min(max(anchorX - emoteW * 0.5, 2.0), max(2.0, maxWidth - emoteW - 2.0))
        let clampedY = max(1.5, anchorTopY - emoteH - 1.5 - popLift - bob)
        drawSprite(
            sprite,
            in: &context,
            originX: snapToRetina(clampedX),
            originY: snapToRetina(clampedY),
            maxWidth: maxWidth,
            flipX: false,
            isDark: isDark,
            opacity: opacity
        )
    }

    private static func drawSparkleBurst(
        in context: inout GraphicsContext,
        centerX: CGFloat,
        centerY: CGFloat,
        progress: Double,
        radius: CGFloat,
        primary: Color,
        secondary: Color
    ) {
        let p = clamp01(progress)
        let alpha = max(0, (1.0 - p) * 0.95)
        guard alpha > 0.02 else { return }
        let angles: [Double] = [-2.8, -2.25, -1.7, -1.15, -0.6, -0.1, 0.45, 2.55]
        for (idx, ang) in angles.enumerated() {
            let r = CGFloat(easeOutCubic(p)) * (radius + CGFloat(idx % 3) * 2.0)
            let sx = snapToRetina(centerX + CGFloat(cos(ang)) * r)
            let sy = snapToRetina(max(1.5, centerY + CGFloat(sin(ang)) * r * 0.68))
            let color = (idx % 2 == 0 ? primary : secondary).opacity(alpha)
            let size: CGFloat = (idx % 3 == 0) ? 2.0 : 1.5
            fillFinePixel(in: &context, x: sx, y: sy, width: size, height: size, color: color)
        }
    }

    private static func drawSprite(
        _ sprite: PixelSprite,
        in context: inout GraphicsContext,
        originX: CGFloat,
        originY: CGFloat,
        maxWidth: CGFloat,
        flipX: Bool,
        isDark: Bool,
        opacity: Double = 1.0
    ) {
        guard opacity > 0.01 else { return }
        let drawW = CGFloat(sprite.width) * px
        let drawH = CGFloat(sprite.height) * px
        if originX + drawW < 0 || originX > maxWidth { return }
        guard let cgImage = sprite.cachedImage(forPalette: isDark) else { return }

        var ctx = context
        if opacity < 0.999 {
            ctx.opacity *= opacity
        }
        let image = Image(decorative: cgImage, scale: 1.0).interpolation(.none)
        if flipX {
            ctx.translateBy(x: originX + drawW, y: originY)
            ctx.scaleBy(x: -1, y: 1)
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: drawW, height: drawH))
        } else {
            ctx.draw(image, in: CGRect(x: originX, y: originY, width: drawW, height: drawH))
        }
    }

    private static func drawFrostSprite(
        _ sprite: PixelSprite,
        in context: inout GraphicsContext,
        originX: CGFloat,
        originY: CGFloat,
        flipX: Bool,
        flipY: Bool,
        isDark: Bool
    ) {
        for span in sprite.spans {
            let localX = flipX ? (sprite.width - span.x - span.length) : span.x
            let localY = flipY ? (sprite.height - 1 - span.y) : span.y
            let rx = originX + CGFloat(localX) * finePx
            let ry = originY + CGFloat(localY) * finePx
            context.fill(
                Path(CGRect(x: rx, y: ry, width: CGFloat(span.length) * finePx, height: finePx)),
                with: .color(resolveFrostColor(span.colorKey, isDark: isDark))
            )
        }
    }

    private static func fillFinePixel(
        in context: inout GraphicsContext,
        x: CGFloat,
        y: CGFloat,
        width: CGFloat,
        height: CGFloat,
        color: Color
    ) {
        context.fill(Path(CGRect(x: x, y: y, width: width, height: height)), with: .color(color))
    }

    /// Snaps sprite origins to exact `@2x` Retina `0.5pt` physical pixel increments (zero 1.5pt stair-stepping!).
    private static func snapToRetina(_ value: CGFloat) -> CGFloat {
        (value * 2.0).rounded() * 0.5
    }

    private static func clamp01(_ value: Double) -> Double {
        min(max(value, 0.0), 1.0)
    }

    private static func easeOutCubic(_ t: Double) -> Double {
        let u = 1.0 - clamp01(t)
        return 1.0 - u * u * u
    }

    private static func easeInCubic(_ t: Double) -> Double {
        let u = clamp01(t)
        return u * u * u
    }

    private static func easeInOutCubic(_ t: Double) -> Double {
        let u = clamp01(t)
        return u < 0.5 ? 4.0 * u * u * u : 1.0 - pow(-2.0 * u + 2.0, 3.0) / 2.0
    }

    private static func easeOutBack(_ t: Double) -> Double {
        let u = clamp01(t)
        let c1 = 1.45
        let c3 = c1 + 1.0
        return 1.0 + c3 * pow(u - 1.0, 3.0) + c1 * pow(u - 1.0, 2.0)
    }

    /// Smooth parabolic hop with soft deceleration near apex (zero sharp sine kinks).
    private static func dampedHop(_ cyclePhase: Double, height: Double) -> Double {
        let frac = cyclePhase.truncatingRemainder(dividingBy: 1.0)
        let u = frac < 0 ? frac + 1.0 : frac
        return sin(u * .pi) * height
    }

    private static func lerpCG(_ a: CGFloat, _ b: CGFloat, _ t: Double) -> CGFloat {
        a + (b - a) * CGFloat(clamp01(t))
    }

    private static func lerpPoint(_ a: CGPoint, _ b: CGPoint, _ t: CGFloat) -> CGPoint {
        CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
    }
}
