import CoreGraphics
import Foundation
import SwiftUI
import UIKit

// MARK: - Static Thread-Safe Bundle Cache

/// Caches decoded `LottieAnimationData` instances in memory so each bundled
/// Lottie JSON file is parsed only once across the app lifetime.
public final class LottieCache: @unchecked Sendable {
    public static let shared = LottieCache()

    private let lock = NSLock()
    private var storage: [String: LottieAnimationData] = [:]

    private init() {
        NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            self?.clear()
        }
    }

    /// Fast memory-only lookup (never touches disk).
    public func cachedAnimation(named name: String, in bundle: Bundle = .main) -> LottieAnimationData? {
        let cleanName = name.hasSuffix(".json") ? String(name.dropLast(5)) : name
        let cacheKey = "\(bundle.bundlePath)::\(cleanName)"
        lock.lock()
        let hit = storage[cacheKey]
        lock.unlock()
        return hit
    }

    /// Loads and caches a named Lottie JSON animation off the main thread.
    public func animationAsync(named name: String, in bundle: Bundle = .main) async -> LottieAnimationData? {
        if let hit = cachedAnimation(named: name, in: bundle) {
            return hit
        }
        return await Task.detached(priority: .userInitiated) {
            self.animation(named: name, in: bundle)
        }.value
    }

    /// Loads and caches a named Lottie JSON animation from the given bundle.
    /// Searches `Lottie/`, `Resources/Lottie/`, and the bundle root automatically.
    public func animation(named name: String, in bundle: Bundle = .main) -> LottieAnimationData? {
        let cleanName = name.hasSuffix(".json") ? String(name.dropLast(5)) : name
        let cacheKey = "\(bundle.bundlePath)::\(cleanName)"

        lock.lock()
        if let cached = storage[cacheKey] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        guard let url = resolveURL(for: cleanName, in: bundle),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(LottieAnimationData.self, from: data)
        else {
            return nil
        }

        lock.lock()
        storage[cacheKey] = decoded
        lock.unlock()
        return decoded
    }

    /// Inserts a pre-decoded animation directly into the cache (useful for previews & tests).
    public func store(_ animation: LottieAnimationData, forKey key: String) {
        lock.lock()
        storage[key] = animation
        lock.unlock()
    }

    public func clear() {
        lock.lock()
        storage.removeAll()
        lock.unlock()
    }

    private func resolveURL(for cleanName: String, in bundle: Bundle) -> URL? {
        if let url = bundle.url(forResource: cleanName, withExtension: "json", subdirectory: "Lottie") {
            return url
        }
        if let url = bundle.url(forResource: cleanName, withExtension: "json", subdirectory: "Resources/Lottie") {
            return url
        }
        return bundle.url(forResource: cleanName, withExtension: "json")
    }
}

// MARK: - 4-State Canonical Studio Lottie Token Palette

/// Precomputed 4-state (`柔白` Light / Light HC / `墨夜` Dark / Dark HC) semantic color table
/// anchored 1:1 to `docs/LOTTIE_DESIGN_SYSTEM.md` §3.1 and `EditorialTheme.swift`.
public struct StudioLottieTokenPalette: Sendable {
    public struct RGB: Sendable, Equatable {
        public let r: Double
        public let g: Double
        public let b: Double

        public init(r: Double, g: Double, b: Double) {
            self.r = r
            self.g = g
            self.b = b
        }

        public init(hex: UInt32) {
            self.r = Double((hex >> 16) & 0xFF) / 255.0
            self.g = Double((hex >> 8) & 0xFF) / 255.0
            self.b = Double(hex & 0xFF) / 255.0
        }

        public var color: Color {
            Color(.sRGB, red: r, green: g, blue: b, opacity: 1.0)
        }
    }

    public let primaryInk: RGB
    public let secondaryInk: RGB
    public let accentCobalt: RGB
    public let accentWash: RGB
    public let vermilionSignal: RGB
    public let jadeVerified: RGB
    public let amberWarm: RGB
    public let hairlineMuted: RGB
    public let surfaceWell: RGB
    public let surfaceFolio: RGB

    /// Light Standard (`柔白`)
    public static let light = StudioLottieTokenPalette(
        primaryInk: RGB(hex: 0x16171B),
        secondaryInk: RGB(hex: 0x575B66),
        accentCobalt: RGB(hex: 0x2B4ACB),
        accentWash: RGB(hex: 0xE9EEFC),
        vermilionSignal: RGB(hex: 0xBE443D),
        jadeVerified: RGB(hex: 0x1B7A5E),
        amberWarm: RGB(hex: 0x8F6B3E),
        hairlineMuted: RGB(hex: 0xD6D4CE),
        surfaceWell: RGB(hex: 0xF2F1EC),
        surfaceFolio: RGB(hex: 0xFFFFFF)
    )

    /// Light High Contrast (`柔白 HC`)
    public static let lightHighContrast = StudioLottieTokenPalette(
        primaryInk: RGB(hex: 0x16171B),
        secondaryInk: RGB(hex: 0x2D303A),
        accentCobalt: RGB(hex: 0x1E38AD),
        accentWash: RGB(hex: 0xE0E7FA),
        vermilionSignal: RGB(hex: 0x9B302A),
        jadeVerified: RGB(hex: 0x115E47),
        amberWarm: RGB(hex: 0x5F4226),
        hairlineMuted: RGB(hex: 0xB8B7B2),
        surfaceWell: RGB(hex: 0xECEBE6),
        surfaceFolio: RGB(hex: 0xFFFFFF)
    )

    /// Dark Standard (`墨夜`)
    public static let dark = StudioLottieTokenPalette(
        primaryInk: RGB(hex: 0xECEDF0),
        secondaryInk: RGB(hex: 0x98A0B0),
        accentCobalt: RGB(hex: 0x7C9BFF),
        accentWash: RGB(hex: 0x1D2742),
        vermilionSignal: RGB(hex: 0xE37079),
        jadeVerified: RGB(hex: 0x3DC295),
        amberWarm: RGB(hex: 0xCFAF82),
        hairlineMuted: RGB(hex: 0x2B303D),
        surfaceWell: RGB(hex: 0x11151E),
        surfaceFolio: RGB(hex: 0x171C28)
    )

    /// Dark High Contrast (`墨夜 HC`)
    public static let darkHighContrast = StudioLottieTokenPalette(
        primaryInk: RGB(hex: 0xECEDF0),
        secondaryInk: RGB(hex: 0xD2D8E3),
        accentCobalt: RGB(hex: 0xA4BCFF),
        accentWash: RGB(hex: 0x253359),
        vermilionSignal: RGB(hex: 0xF59CA3),
        jadeVerified: RGB(hex: 0x69DCB4),
        amberWarm: RGB(hex: 0xE3C79E),
        hairlineMuted: RGB(hex: 0x4E535D),
        surfaceWell: RGB(hex: 0x1D2332),
        surfaceFolio: RGB(hex: 0x171C28)
    )

    @inline(__always)
    public static func resolved(isDarkTheme: Bool, isHighContrast: Bool) -> StudioLottieTokenPalette {
        switch (isDarkTheme, isHighContrast) {
        case (false, false): return .light
        case (false, true): return .lightHighContrast
        case (true, false): return .dark
        case (true, true): return .darkHighContrast
        }
    }

    @inline(__always)
    public func rgb(for role: StudioLottieTokenRole) -> RGB {
        switch role {
        case .primaryInk: return primaryInk
        case .secondaryInk: return secondaryInk
        case .accentCobalt: return accentCobalt
        case .accentWash: return accentWash
        case .vermilionSignal: return vermilionSignal
        case .jadeVerified: return jadeVerified
        case .amberWarm: return amberWarm
        case .hairlineMuted: return hairlineMuted
        case .surfaceWell: return surfaceWell
        case .surfaceFolio: return surfaceFolio
        }
    }

    @inline(__always)
    public func color(for role: StudioLottieTokenRole, opacity: Double = 1.0) -> Color {
        let c = rgb(for: role)
        return Color(.sRGB, red: c.r, green: c.g, blue: c.b, opacity: opacity)
    }
}

// MARK: - Theme-Aware Editorial Color Adapter

/// Remaps Warm Paper Editorial Monograph palette colors inside Lottie JSONs
/// to their calibrated Deep Ink and High Contrast equivalents.
/// Preserves all 15 legacy-frozen LUT pairs verbatim and adds modern `EditorialPalette` tokens.
public enum LottieThemeAdapter {
    private struct PalettePair {
        let paper: (Double, Double, Double)
        let lightHC: (Double, Double, Double)
        let ink: (Double, Double, Double)
        let darkHC: (Double, Double, Double)

        init(
            paper: (Double, Double, Double),
            lightHC: (Double, Double, Double)? = nil,
            ink: (Double, Double, Double),
            darkHC: (Double, Double, Double)? = nil
        ) {
            self.paper = paper
            self.lightHC = lightHC ?? paper
            self.ink = ink
            self.darkHC = darkHC ?? ink
        }
    }

    @inline(__always)
    private static func hex(_ value: UInt32) -> (Double, Double, Double) {
        (
            Double((value >> 16) & 0xFF) / 255.0,
            Double((value >> 8) & 0xFF) / 255.0,
            Double(value & 0xFF) / 255.0
        )
    }

    private static let mappings: [PalettePair] = [
        // --- 15 Preserved Baseline Pairs (Cluster B + Cluster A for 10 legacy-frozen assets) ---
        // 1. Studio Signature Indigo #2B4ACB -> Luminous Studio Indigo #7C9BFF
        PalettePair(paper: (0.169, 0.290, 0.796), lightHC: hex(0x1E38AD), ink: (0.486, 0.608, 1.000), darkHC: hex(0xA4BCFF)),
        // 2. Studio Ink #16171B -> Obsidian Alabaster #ECEDF0
        PalettePair(paper: (0.086, 0.090, 0.106), lightHC: hex(0x16171B), ink: (0.925, 0.929, 0.941), darkHC: hex(0xECEDF0)),
        // 3. Studio Secondary Ink #575B66 -> Silvered Ash #98A0B0
        PalettePair(paper: (0.341, 0.357, 0.400), lightHC: hex(0x2D303A), ink: (0.596, 0.627, 0.690), darkHC: hex(0xD2D8E3)),
        // 4. Studio Hairline #D6D4CE -> Obsidian Hairline #2B303D
        PalettePair(paper: (0.839, 0.831, 0.808), lightHC: hex(0xB8B7B2), ink: (0.169, 0.188, 0.239), darkHC: hex(0x4E535D)),
        // 5. Botanical Pine #1E5A50 -> Botanical Jade #4CCBA4
        PalettePair(paper: (0.118, 0.353, 0.314), ink: (0.298, 0.796, 0.643)),
        // 6. Charcoal Ink #1A1B1E -> Crisp Obsidian Alabaster #F2F3F5
        PalettePair(paper: (0.102, 0.106, 0.118), ink: (0.949, 0.953, 0.961)),
        // 7. Graphite Secondary #4E535E -> Silvered Ash #B2B8C6
        PalettePair(paper: (0.306, 0.325, 0.369), ink: (0.698, 0.722, 0.776)),
        // 8. Terracotta Pitfall #A85328 -> Luminous Vermilion #F5836B
        PalettePair(paper: (0.659, 0.325, 0.157), ink: (0.961, 0.514, 0.420)),
        // 9. Sage Verified #266A4A -> Luminous Jade #4CCBA4
        PalettePair(paper: (0.149, 0.416, 0.290), ink: (0.298, 0.796, 0.643)),
        // 10. Pressed Linen Surface #EDE8DD -> Obsidian Linen #222733
        PalettePair(paper: (0.929, 0.910, 0.867), ink: (0.133, 0.153, 0.200)),
        // 11. Cotton Folio Surface #FCFBF8 -> Obsidian Folio #161921
        PalettePair(paper: (0.988, 0.984, 0.973), ink: (0.086, 0.098, 0.129)),
        // 12. Soft Pine Wash #E4EFEA -> Deep Jade Wash #162B26
        PalettePair(paper: (0.894, 0.937, 0.918), ink: (0.086, 0.169, 0.149)),
        // 13. Soft Terracotta Wash #F7EAE3 -> Deep Vermilion Wash #2E1D1A
        PalettePair(paper: (0.969, 0.918, 0.890), ink: (0.180, 0.114, 0.102)),
        // 14. Soft Sage Wash #E4F1EA -> Deep Jade Wash #152B24
        PalettePair(paper: (0.894, 0.945, 0.918), ink: (0.082, 0.169, 0.141)),
        // 15. Editorial Hairline #D8D3C8 -> Obsidian Hairline #2E3442
        PalettePair(paper: (0.847, 0.827, 0.784), ink: (0.180, 0.204, 0.259)),

        // --- Modern EditorialPalette Fallback Pairs (docs/LOTTIE_DESIGN_SYSTEM.md §3.3) ---
        // 16. Vermilion Signal #BE443D -> #E37079 (HC: #9B302A -> #F59CA3)
        PalettePair(paper: (0.745, 0.267, 0.239), lightHC: hex(0x9B302A), ink: hex(0xE37079), darkHC: hex(0xF59CA3)),
        // 17. Jade Verified #1B7A5E -> #3DC295 (HC: #115E47 -> #69DCB4)
        PalettePair(paper: (0.106, 0.478, 0.369), lightHC: hex(0x115E47), ink: hex(0x3DC295), darkHC: hex(0x69DCB4)),
        // 18. Amber Warm #8F6B3E -> #CFAF82 (HC: #5F4226 -> #E3C79E)
        PalettePair(paper: (0.561, 0.420, 0.243), lightHC: hex(0x5F4226), ink: hex(0xCFAF82), darkHC: hex(0xE3C79E)),
        // 19. Muted Ink #616672 -> #848C9E (HC: #454954 -> #B0B8C9)
        PalettePair(paper: hex(0x616672), lightHC: hex(0x454954), ink: hex(0x848C9E), darkHC: hex(0xB0B8C9)),
        // 20. Accent Wash #E9EEFC -> #1D2742 (HC: #E0E7FA -> #253359)
        PalettePair(paper: (0.914, 0.933, 0.988), lightHC: hex(0xE0E7FA), ink: hex(0x1D2742), darkHC: hex(0x253359)),
        // 21. Surface Well / Code Well #F2F1EC -> #11151E (HC: #ECEBE6 -> #1D2332)
        PalettePair(paper: (0.949, 0.945, 0.925), lightHC: hex(0xECEBE6), ink: hex(0x11151E), darkHC: hex(0x1D2332)),
        // 22. Linen Surface #ECEBE6 -> #1D2332
        PalettePair(paper: hex(0xECEBE6), lightHC: hex(0xECEBE6), ink: hex(0x1D2332), darkHC: hex(0x1D2332)),
        // 23. Surface Folio #FFFFFF -> #171C28
        PalettePair(paper: (1.000, 1.000, 1.000), lightHC: hex(0xFFFFFF), ink: hex(0x171C28), darkHC: hex(0x171C28)),
    ]

    private static let precomputedLightHCPalette: [UInt32: (Double, Double, Double)] = {
        var table: [UInt32: (Double, Double, Double)] = [:]
        table.reserveCapacity(mappings.count)
        for pair in mappings {
            let key = quantizedRGBKey(r: pair.paper.0, g: pair.paper.1, b: pair.paper.2)
            table[key] = pair.lightHC
        }
        return table
    }()

    private static let precomputedDarkPalette: [UInt32: (Double, Double, Double)] = {
        var table: [UInt32: (Double, Double, Double)] = [:]
        table.reserveCapacity(mappings.count)
        for pair in mappings {
            let key = quantizedRGBKey(r: pair.paper.0, g: pair.paper.1, b: pair.paper.2)
            table[key] = pair.ink
        }
        return table
    }()

    private static let precomputedDarkHCPalette: [UInt32: (Double, Double, Double)] = {
        var table: [UInt32: (Double, Double, Double)] = [:]
        table.reserveCapacity(mappings.count)
        for pair in mappings {
            let key = quantizedRGBKey(r: pair.paper.0, g: pair.paper.1, b: pair.paper.2)
            table[key] = pair.darkHC
        }
        return table
    }()

    private final class ColorCacheBox: @unchecked Sendable {
        let lock = NSLock()
        var storage: [UInt32: (Double, Double, Double)] = [:]
    }

    private static let dynamicDarkCache = ColorCacheBox()
    private static let dynamicDarkHCCache = ColorCacheBox()
    private static let dynamicLightHCCache = ColorCacheBox()
    private static let maxDynamicCacheEntries = 512

    @inline(__always)
    private static func quantizedRGBKey(r: Double, g: Double, b: Double) -> UInt32 {
        let ri = UInt32(min(max((r * 255.0).rounded(), 0.0), 255.0))
        let gi = UInt32(min(max((g * 255.0).rounded(), 0.0), 255.0))
        let bi = UInt32(min(max((b * 255.0).rounded(), 0.0), 255.0))
        return (ri << 16) | (gi << 8) | bi
    }

    private static func computeLightHCRGB(r: Double, g: Double, b: Double) -> (Double, Double, Double) {
        var bestIndex = -1
        var bestDistSq = Double.greatestFiniteMagnitude
        for (idx, pair) in mappings.enumerated() {
            let dr = r - pair.paper.0
            let dg = g - pair.paper.1
            let db = b - pair.paper.2
            let distSq = dr * dr + dg * dg + db * db
            if distSq < bestDistSq {
                bestDistSq = distSq
                bestIndex = idx
            }
        }
        if bestIndex >= 0 && bestDistSq < 0.012 {
            return mappings[bestIndex].lightHC
        }
        return (r, g, b)
    }

    private static func computeDarkRGB(
        r: Double,
        g: Double,
        b: Double,
        isHighContrast: Bool
    ) -> (Double, Double, Double) {
        // Near-exact palette token match for quantized JSON rounding variations
        var bestIndex = -1
        var bestDistSq = Double.greatestFiniteMagnitude
        for (idx, pair) in mappings.enumerated() {
            let dr = r - pair.paper.0
            let dg = g - pair.paper.1
            let db = b - pair.paper.2
            let distSq = dr * dr + dg * dg + db * db
            if distSq < bestDistSq {
                bestDistSq = distSq
                bestIndex = idx
            }
        }

        if bestIndex >= 0 && bestDistSq < 0.012 {
            return isHighContrast ? mappings[bestIndex].darkHC : mappings[bestIndex].ink
        }

        // Graceful fallback for arbitrary colors: invert luminance while preserving hue character
        let lum = 0.2126 * r + 0.7152 * g + 0.0722 * b
        if lum > 0.72 {
            let factor = isHighContrast ? 0.22 : 0.18
            return (r * factor, g * factor, b * factor)
        } else if lum < 0.28 {
            let boost = isHighContrast ? 0.72 : 0.65
            return (min(1.0, r + boost), min(1.0, g + boost), min(1.0, b + boost))
        }
        let mult = isHighContrast ? 1.35 : 1.25
        return (min(1.0, r * mult), min(1.0, g * mult), min(1.0, b * mult))
    }

    private static func memoizedLookup(
        key: UInt32,
        cache: ColorCacheBox,
        compute: () -> (Double, Double, Double)
    ) -> (Double, Double, Double) {
        cache.lock.lock()
        if let cached = cache.storage[key] {
            cache.lock.unlock()
            return cached
        }
        cache.lock.unlock()

        let resolved = compute()

        cache.lock.lock()
        if cache.storage.count >= maxDynamicCacheEntries {
            let dropCount = maxDynamicCacheEntries / 4
            for staleKey in cache.storage.keys.prefix(dropCount) {
                cache.storage.removeValue(forKey: staleKey)
            }
        }
        cache.storage[key] = resolved
        cache.lock.unlock()
        return resolved
    }

    public static func adaptRGBA(
        _ rgba: [Double],
        isDarkTheme: Bool,
        isHighContrast: Bool = false
    ) -> (r: Double, g: Double, b: Double, a: Double) {
        let rawR = rgba.count > 0 ? rgba[0] : 0.0
        let rawG = rgba.count > 1 ? rgba[1] : 0.0
        let rawB = rgba.count > 2 ? rgba[2] : 0.0
        let rawA = rgba.count > 3 ? rgba[3] : 1.0

        // Normalize 0..255 colors if encountered in third-party Lottie files
        let scale = (rawR > 1.0 || rawG > 1.0 || rawB > 1.0) ? 255.0 : 1.0
        let r = min(max(rawR / scale, 0.0), 1.0)
        let g = min(max(rawG / scale, 0.0), 1.0)
        let b = min(max(rawB / scale, 0.0), 1.0)
        let a = rawA > 1.0 ? min(rawA / 255.0, 1.0) : min(max(rawA, 0.0), 1.0)

        if !isDarkTheme && !isHighContrast {
            return (r, g, b, a)
        }

        let key = quantizedRGBKey(r: r, g: g, b: b)

        if !isDarkTheme {
            // Light High Contrast path
            if let exact = precomputedLightHCPalette[key] {
                return (exact.0, exact.1, exact.2, a)
            }
            let resolved = memoizedLookup(key: key, cache: dynamicLightHCCache) {
                computeLightHCRGB(r: r, g: g, b: b)
            }
            return (resolved.0, resolved.1, resolved.2, a)
        }

        // Dark Standard / Dark High Contrast path
        let exactTable = isHighContrast ? precomputedDarkHCPalette : precomputedDarkPalette
        if let exact = exactTable[key] {
            return (exact.0, exact.1, exact.2, a)
        }

        let cache = isHighContrast ? dynamicDarkHCCache : dynamicDarkCache
        let resolved = memoizedLookup(key: key, cache: cache) {
            computeDarkRGB(r: r, g: g, b: b, isHighContrast: isHighContrast)
        }
        return (resolved.0, resolved.1, resolved.2, a)
    }
}

// MARK: - Core Evaluator & SwiftUI Canvas Renderer

public enum LottieEvaluator {

    // MARK: Cubic-Bezier Easing Solver

    /// Evaluates a standard CSS / Bodymovin cubic-bezier timing curve `(0,0) -> (x1,y1) -> (x2,y2) -> (1,1)`.
    /// Uses Newton-Raphson iteration with automatic bisection fallback for guaranteed convergence.
    public static func solveCubicBezier(
        x: Double,
        x1: Double,
        y1: Double,
        x2: Double,
        y2: Double
    ) -> Double {
        if x <= 0.0 { return 0.0 }
        if x >= 1.0 { return 1.0 }
        if abs(x1 - y1) < 1e-6 && abs(x2 - y2) < 1e-6 { return x }

        let cx = 3.0 * x1
        let bx = 3.0 * (x2 - x1) - cx
        let ax = 1.0 - cx - bx

        let cy = 3.0 * y1
        let by = 3.0 * (y2 - y1) - cy
        let ay = 1.0 - cy - by

        func sampleX(_ t: Double) -> Double { ((ax * t + bx) * t + cx) * t }
        func sampleY(_ t: Double) -> Double { ((ay * t + by) * t + cy) * t }
        func sampleDerivativeX(_ t: Double) -> Double { (3.0 * ax * t + 2.0 * bx) * t + cx }

        // Newton-Raphson fast path
        var t = x
        for _ in 0..<8 {
            let err = sampleX(t) - x
            if abs(err) < 1e-6 {
                return sampleY(t)
            }
            let d = sampleDerivativeX(t)
            if abs(d) < 1e-6 { break }
            let next = t - err / d
            if next < 0.0 || next > 1.0 { break }
            t = next
        }

        // Bisection fallback for steep / flat tangents
        var lo = 0.0
        var hi = 1.0
        t = x
        for _ in 0..<18 {
            let err = sampleX(t) - x
            if abs(err) < 1e-6 { break }
            if err < 0.0 {
                lo = t
            } else {
                hi = t
            }
            t = 0.5 * (lo + hi)
        }
        return sampleY(t)
    }

    // MARK: Property Interpolation

    public static func evaluateScalar(_ property: LottieAnimatedScalar, at frame: Double) -> Double {
        guard property.isAnimated, !property.keyframes.isEmpty else {
            return property.staticValue
        }
        let kfs = property.keyframes
        if frame <= kfs[0].time {
            return kfs[0].startValue.first ?? property.staticValue
        }
        if let last = kfs.last, frame >= last.time {
            return last.startValue.first ?? last.endValue?.first ?? property.staticValue
        }
        for idx in 0..<(kfs.count - 1) {
            let k0 = kfs[idx]
            let k1 = kfs[idx + 1]
            if frame >= k0.time && frame <= k1.time {
                let a = k0.startValue.first ?? property.staticValue
                if k0.hold || k1.time <= k0.time { return a }
                let b = k0.endValue?.first ?? k1.startValue.first ?? a
                let t = easedProgress(frame: frame, k0: k0, k1Time: k1.time)
                return lerp(a, b, t)
            }
        }
        return property.staticValue
    }

    public static func evaluateVector(_ property: LottieAnimatedVector, at frame: Double) -> [Double] {
        if property.isSeparated, let sx = property.separatedX, let sy = property.separatedY {
            return [evaluateScalar(sx, at: frame), evaluateScalar(sy, at: frame)]
        }
        guard property.isAnimated, !property.keyframes.isEmpty else {
            return property.staticValue
        }
        return evaluateKeyframes(property.keyframes, at: frame, fallback: property.staticValue)
    }

    public static func evaluatePoint(_ property: LottieAnimatedVector, at frame: Double) -> CGPoint {
        if property.isSeparated, let sx = property.separatedX, let sy = property.separatedY {
            return CGPoint(x: evaluateScalar(sx, at: frame), y: evaluateScalar(sy, at: frame))
        }
        let fallbackX = property.staticValue.count > 0 ? property.staticValue[0] : 0.0
        let fallbackY = property.staticValue.count > 1 ? property.staticValue[1] : 0.0
        guard property.isAnimated, !property.keyframes.isEmpty else {
            return CGPoint(x: fallbackX, y: fallbackY)
        }
        let kfs = property.keyframes
        if frame <= kfs[0].time {
            let s = kfs[0].startValue
            return CGPoint(x: s.count > 0 ? s[0] : fallbackX, y: s.count > 1 ? s[1] : fallbackY)
        }
        if let last = kfs.last, frame >= last.time {
            let s = last.startValue.isEmpty ? (last.endValue ?? property.staticValue) : last.startValue
            return CGPoint(x: s.count > 0 ? s[0] : fallbackX, y: s.count > 1 ? s[1] : fallbackY)
        }
        for idx in 0..<(kfs.count - 1) {
            let k0 = kfs[idx]
            let k1 = kfs[idx + 1]
            if frame >= k0.time && frame <= k1.time {
                let s0 = k0.startValue
                let x0 = s0.count > 0 ? s0[0] : fallbackX
                let y0 = s0.count > 1 ? s0[1] : fallbackY
                if k0.hold || k1.time <= k0.time {
                    return CGPoint(x: x0, y: y0)
                }
                let s1 = (k0.endValue?.isEmpty == false ? k0.endValue! : k1.startValue)
                let x1 = s1.count > 0 ? s1[0] : x0
                let y1 = s1.count > 1 ? s1[1] : y0
                let t = easedProgress(frame: frame, k0: k0, k1Time: k1.time)
                return CGPoint(x: lerp(x0, x1, t), y: lerp(y0, y1, t))
            }
        }
        return CGPoint(x: fallbackX, y: fallbackY)
    }

    public static func evaluateColor(
        _ property: LottieAnimatedColor,
        at frame: Double,
        isDarkTheme: Bool,
        isHighContrast: Bool = false,
        semanticRole: StudioLottieTokenRole? = nil,
        tokenOverrides: [StudioLottieTokenRole: Color]? = nil
    ) -> Color {
        if !property.isAnimated, let role = semanticRole {
            let rawA = property.staticValue.count > 3 ? property.staticValue[3] : 1.0
            let alpha = rawA > 1.0 ? min(rawA / 255.0, 1.0) : min(max(rawA, 0.0), 1.0)
            if let overrideColor = tokenOverrides?[role] {
                return alpha < 0.999 ? overrideColor.opacity(alpha) : overrideColor
            }
            let tokenPalette = StudioLottieTokenPalette.resolved(
                isDarkTheme: isDarkTheme,
                isHighContrast: isHighContrast
            )
            return tokenPalette.color(for: role, opacity: alpha)
        }

        guard property.isAnimated, !property.keyframes.isEmpty else {
            let c = LottieThemeAdapter.adaptRGBA(
                property.staticValue,
                isDarkTheme: isDarkTheme,
                isHighContrast: isHighContrast
            )
            return Color(.sRGB, red: c.r, green: c.g, blue: c.b, opacity: c.a)
        }

        let kfs = property.keyframes
        if frame <= kfs[0].time {
            let c = LottieThemeAdapter.adaptRGBA(
                kfs[0].startValue,
                isDarkTheme: isDarkTheme,
                isHighContrast: isHighContrast
            )
            return Color(.sRGB, red: c.r, green: c.g, blue: c.b, opacity: c.a)
        }
        if let last = kfs.last, frame >= last.time {
            let raw = last.startValue.isEmpty ? (last.endValue ?? property.staticValue) : last.startValue
            let c = LottieThemeAdapter.adaptRGBA(
                raw,
                isDarkTheme: isDarkTheme,
                isHighContrast: isHighContrast
            )
            return Color(.sRGB, red: c.r, green: c.g, blue: c.b, opacity: c.a)
        }

        for idx in 0..<(kfs.count - 1) {
            let k0 = kfs[idx]
            let k1 = kfs[idx + 1]
            if frame >= k0.time && frame <= k1.time {
                let c0 = LottieThemeAdapter.adaptRGBA(
                    k0.startValue,
                    isDarkTheme: isDarkTheme,
                    isHighContrast: isHighContrast
                )
                if k0.hold || k1.time <= k0.time {
                    return Color(.sRGB, red: c0.r, green: c0.g, blue: c0.b, opacity: c0.a)
                }
                let endRaw = k0.endValue ?? k1.startValue
                let c1 = LottieThemeAdapter.adaptRGBA(
                    endRaw,
                    isDarkTheme: isDarkTheme,
                    isHighContrast: isHighContrast
                )
                let progress = easedProgress(frame: frame, k0: k0, k1Time: k1.time)
                let r = lerp(c0.r, c1.r, progress)
                let g = lerp(c0.g, c1.g, progress)
                let b = lerp(c0.b, c1.b, progress)
                let a = lerp(c0.a, c1.a, progress)
                return Color(.sRGB, red: r, green: g, blue: b, opacity: a)
            }
        }

        let fallback = LottieThemeAdapter.adaptRGBA(
            property.staticValue,
            isDarkTheme: isDarkTheme,
            isHighContrast: isHighContrast
        )
        return Color(.sRGB, red: fallback.r, green: fallback.g, blue: fallback.b, opacity: fallback.a)
    }

    public static func evaluateBezierShape(_ property: LottieAnimatedPath, at frame: Double) -> LottieBezierShape {
        guard property.isAnimated, !property.keyframes.isEmpty else {
            return property.staticShape
        }

        let kfs = property.keyframes
        if frame <= kfs[0].time {
            return kfs[0].startShape ?? property.staticShape
        }
        if let last = kfs.last, frame >= last.time {
            return last.startShape ?? last.endShape ?? property.staticShape
        }

        for idx in 0..<(kfs.count - 1) {
            let k0 = kfs[idx]
            let k1 = kfs[idx + 1]
            if frame >= k0.time && frame <= k1.time {
                guard let s0 = k0.startShape else { return property.staticShape }
                if k0.hold || k1.time <= k0.time { return s0 }
                guard let s1 = k0.endShape ?? k1.startShape,
                      s0.vertices.count == s1.vertices.count
                else {
                    return s0
                }
                let t = easedProgress(
                    frame: frame,
                    t0: k0.time,
                    t1: k1.time,
                    outTangent: k0.outTangent,
                    inTangent: k0.inTangent
                )
                return interpolateBezier(s0, s1, t: t)
            }
        }
        return property.staticShape
    }

    private static func evaluateKeyframes(
        _ keyframes: [LottieNumericKeyframe],
        at frame: Double,
        fallback: [Double]
    ) -> [Double] {
        guard let first = keyframes.first else { return fallback }
        if frame <= first.time {
            return first.startValue.isEmpty ? fallback : first.startValue
        }
        if let last = keyframes.last, frame >= last.time {
            if !last.startValue.isEmpty { return last.startValue }
            if let end = last.endValue, !end.isEmpty { return end }
            return fallback
        }

        for idx in 0..<(keyframes.count - 1) {
            let k0 = keyframes[idx]
            let k1 = keyframes[idx + 1]
            if frame >= k0.time && frame <= k1.time {
                let startVal = k0.startValue.isEmpty ? fallback : k0.startValue
                if k0.hold || k1.time <= k0.time {
                    return startVal
                }
                let endVal = (k0.endValue?.isEmpty == false ? k0.endValue! : k1.startValue)
                if endVal.isEmpty { return startVal }
                let progress = easedProgress(frame: frame, k0: k0, k1Time: k1.time)
                let count = max(startVal.count, endVal.count)
                var out = [Double](repeating: 0.0, count: count)
                for i in 0..<count {
                    let a = i < startVal.count ? startVal[i] : 0.0
                    let b = i < endVal.count ? endVal[i] : a
                    out[i] = lerp(a, b, progress)
                }
                return out
            }
        }
        return fallback
    }

    private static func easedProgress(frame: Double, k0: LottieNumericKeyframe, k1Time: Double) -> Double {
        easedProgress(
            frame: frame,
            t0: k0.time,
            t1: k1Time,
            outTangent: k0.outTangent,
            inTangent: k0.inTangent
        )
    }

    private static func easedProgress(
        frame: Double,
        t0: Double,
        t1: Double,
        outTangent: LottieEasingTangent?,
        inTangent: LottieEasingTangent?
    ) -> Double {
        guard t1 > t0 else { return 0.0 }
        let linear = min(max((frame - t0) / (t1 - t0), 0.0), 1.0)
        if let o = outTangent, let i = inTangent {
            return solveCubicBezier(x: linear, x1: o.x, y1: o.y, x2: i.x, y2: i.y)
        }
        return linear
    }

    private static func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double {
        a + (b - a) * t
    }

    private static func interpolateBezier(_ a: LottieBezierShape, _ b: LottieBezierShape, t: Double) -> LottieBezierShape {
        func lerpPairs(_ lhs: [[Double]], _ rhs: [[Double]]) -> [[Double]] {
            let count = min(lhs.count, rhs.count)
            var result: [[Double]] = []
            result.reserveCapacity(count)
            for idx in 0..<count {
                let p0 = lhs[idx]
                let p1 = rhs[idx]
                let x0 = p0.count > 0 ? p0[0] : 0.0
                let y0 = p0.count > 1 ? p0[1] : 0.0
                let x1 = p1.count > 0 ? p1[0] : x0
                let y1 = p1.count > 1 ? p1[1] : y0
                result.append([lerp(x0, x1, t), lerp(y0, y1, t)])
            }
            return result
        }
        return LottieBezierShape(
            closed: a.closed || b.closed,
            vertices: lerpPairs(a.vertices, b.vertices),
            inTangents: lerpPairs(a.inTangents, b.inTangents),
            outTangents: lerpPairs(a.outTangents, b.outTangents)
        )
    }

    // MARK: Transform Matrix Composition

    public static func evaluateTransformMatrix(_ transform: LottieTransform, at frame: Double) -> CGAffineTransform {
        let pos = evaluatePoint(transform.position, at: frame)
        let anchor = evaluatePoint(transform.anchorPoint, at: frame)
        let scalePt = evaluatePoint(transform.scale, at: frame)
        let sx = Double(scalePt.x) / 100.0
        let sy = Double(scalePt.y) / 100.0
        let rotationDeg = evaluateScalar(transform.rotation, at: frame)
        let rotationRad = rotationDeg * .pi / 180.0

        var matrix = CGAffineTransform.identity
        matrix = matrix.translatedBy(x: pos.x, y: pos.y)
        if abs(rotationRad) > 1e-6 {
            matrix = matrix.rotated(by: rotationRad)
        }
        if let skewProp = transform.skew {
            let skewDeg = evaluateScalar(skewProp, at: frame)
            if abs(skewDeg) > 1e-4 {
                let axisDeg = transform.skewAxis.map { evaluateScalar($0, at: frame) } ?? 0.0
                let axisRad = axisDeg * .pi / 180.0
                let skewTan = tan(-skewDeg * .pi / 180.0)
                if abs(axisRad) > 1e-6 {
                    matrix = matrix.rotated(by: -axisRad)
                }
                let skewMatrix = CGAffineTransform(a: 1, b: 0, c: skewTan, d: 1, tx: 0, ty: 0)
                matrix = skewMatrix.concatenating(matrix)
                if abs(axisRad) > 1e-6 {
                    matrix = matrix.rotated(by: axisRad)
                }
            }
        }
        if abs(sx - 1.0) > 1e-6 || abs(sy - 1.0) > 1e-6 {
            matrix = matrix.scaledBy(x: sx, y: sy)
        }
        if abs(anchor.x) > 1e-6 || abs(anchor.y) > 1e-6 {
            matrix = matrix.translatedBy(x: -anchor.x, y: -anchor.y)
        }
        return matrix
    }

    /// Recursively resolves the world transform matrix for a layer following its `parent` chain.
    public static func worldTransform(
        for layer: LottieLayer,
        layersByIndex: [Int: LottieLayer],
        at frame: Double,
        visited: inout Set<Int>
    ) -> CGAffineTransform {
        let local = evaluateTransformMatrix(layer.transform, at: frame)
        guard let parentId = layer.parentIndex,
              let parentLayer = layersByIndex[parentId],
              !visited.contains(parentId)
        else {
            return local
        }
        visited.insert(parentId)
        let parentMatrix = worldTransform(
            for: parentLayer,
            layersByIndex: layersByIndex,
            at: frame,
            visited: &visited
        )
        return local.concatenating(parentMatrix)
    }

    // MARK: Path Builders & Trim Paths

    public static func buildPath(from shape: LottieBezierShape) -> Path {
        var path = Path()
        let count = shape.vertices.count
        guard count > 0 else { return path }

        func point(_ arr: [[Double]], _ idx: Int) -> CGPoint {
            guard idx < arr.count else { return .zero }
            let pair = arr[idx]
            let x = pair.count > 0 ? pair[0] : 0.0
            let y = pair.count > 1 ? pair[1] : 0.0
            return CGPoint(x: x, y: y)
        }

        let first = point(shape.vertices, 0)
        path.move(to: first)

        let segmentCount = shape.closed ? count : (count - 1)
        for idx in 0..<segmentCount {
            let nextIdx = (idx + 1) % count
            let v0 = point(shape.vertices, idx)
            let v1 = point(shape.vertices, nextIdx)
            let outT = point(shape.outTangents, idx)
            let inT = point(shape.inTangents, nextIdx)

            let isLinear = abs(outT.x) < 1e-5 && abs(outT.y) < 1e-5 && abs(inT.x) < 1e-5 && abs(inT.y) < 1e-5
            if isLinear {
                path.addLine(to: v1)
            } else {
                let cp1 = CGPoint(x: v0.x + outT.x, y: v0.y + outT.y)
                let cp2 = CGPoint(x: v1.x + inT.x, y: v1.y + inT.y)
                path.addCurve(to: v1, control1: cp1, control2: cp2)
            }
        }

        if shape.closed {
            path.closeSubpath()
        }
        return path
    }

    public static func buildRectPath(_ rect: LottieRectShape, at frame: Double) -> Path {
        let center = evaluatePoint(rect.position, at: frame)
        let sizePt = evaluatePoint(rect.size, at: frame)
        let w = max(0.0, sizePt.x)
        let h = max(0.0, sizePt.y)
        let cornerRadius = CGFloat(evaluateScalar(rect.cornerRadius, at: frame))
        let r = min(max(0.0, cornerRadius), min(w, h) * 0.5)
        let cgRect = CGRect(x: center.x - w * 0.5, y: center.y - h * 0.5, width: w, height: h)
        if r > 0.001 {
            return Path(roundedRect: cgRect, cornerRadius: r, style: .continuous)
        }
        return Path(cgRect)
    }

    /// Builds an ellipse starting at 12-o'clock clockwise via 4 cubic Beziers,
    /// matching Bodymovin's exact parameterization for predictable `tm` trim paths.
    public static func buildEllipsePath(_ ellipse: LottieEllipseShape, at frame: Double) -> Path {
        let center = evaluatePoint(ellipse.position, at: frame)
        let sizePt = evaluatePoint(ellipse.size, at: frame)
        let rx = max(0.0, sizePt.x * 0.5)
        let ry = max(0.0, sizePt.y * 0.5)
        let kappa: CGFloat = 0.5522847498307936
        let ox = rx * kappa
        let oy = ry * kappa

        let top = CGPoint(x: center.x, y: center.y - ry)
        let right = CGPoint(x: center.x + rx, y: center.y)
        let bottom = CGPoint(x: center.x, y: center.y + ry)
        let left = CGPoint(x: center.x - rx, y: center.y)

        var path = Path()
        path.move(to: top)
        if ellipse.direction == 3 {
            // Counter-clockwise
            path.addCurve(to: left, control1: CGPoint(x: center.x - ox, y: top.y), control2: CGPoint(x: left.x, y: center.y - oy))
            path.addCurve(to: bottom, control1: CGPoint(x: left.x, y: center.y + oy), control2: CGPoint(x: center.x - ox, y: bottom.y))
            path.addCurve(to: right, control1: CGPoint(x: center.x + ox, y: bottom.y), control2: CGPoint(x: right.x, y: center.y + oy))
            path.addCurve(to: top, control1: CGPoint(x: right.x, y: center.y - oy), control2: CGPoint(x: center.x + ox, y: top.y))
        } else {
            // Clockwise (Bodymovin default)
            path.addCurve(to: right, control1: CGPoint(x: center.x + ox, y: top.y), control2: CGPoint(x: right.x, y: center.y - oy))
            path.addCurve(to: bottom, control1: CGPoint(x: right.x, y: center.y + oy), control2: CGPoint(x: center.x + ox, y: bottom.y))
            path.addCurve(to: left, control1: CGPoint(x: center.x - ox, y: bottom.y), control2: CGPoint(x: left.x, y: center.y + oy))
            path.addCurve(to: top, control1: CGPoint(x: left.x, y: center.y - oy), control2: CGPoint(x: center.x - ox, y: top.y))
        }
        path.closeSubpath()
        return path
    }

    public static func applyTrim(_ path: Path, trim: LottieTrimPath, at frame: Double) -> Path {
        guard !trim.hidden else { return path }
        let rawS = min(max(evaluateScalar(trim.start, at: frame) / 100.0, 0.0), 1.0)
        let rawE = min(max(evaluateScalar(trim.end, at: frame) / 100.0, 0.0), 1.0)
        let s = min(rawS, rawE)
        let e = max(rawS, rawE)

        let span = e - s
        if span <= 1e-4 { return Path() }
        if span >= 0.9999 { return path }

        let offsetDeg = evaluateScalar(trim.offset, at: frame)
        let offsetNorm = (offsetDeg / 360.0).truncatingRemainder(dividingBy: 1.0)

        var start = (s + offsetNorm).truncatingRemainder(dividingBy: 1.0)
        if start < 0.0 { start += 1.0 }
        start = min(max(start, 0.0), 1.0)
        let end = start + span

        if end <= 1.0 {
            let clampedEnd = min(max(end, start), 1.0)
            return path.trimmedPath(from: CGFloat(start), to: CGFloat(clampedEnd))
        } else {
            var combined = start < 1.0 ? path.trimmedPath(from: CGFloat(start), to: 1.0) : Path()
            let wrappedEnd = min(max(end - 1.0, 0.0), 1.0)
            if wrappedEnd > 1e-4 {
                combined.addPath(path.trimmedPath(from: 0.0, to: CGFloat(wrappedEnd)))
            }
            return combined
        }
    }

    // MARK: Full Canvas Frame Rendering

    public static func render(
        animation: LottieAnimationData,
        at frame: Double,
        in context: inout GraphicsContext,
        size: CGSize,
        isDarkTheme: Bool,
        isHighContrast: Bool = false,
        tokenOverrides: [StudioLottieTokenRole: Color]? = nil
    ) {
        guard animation.width > 0, animation.height > 0, size.width > 0, size.height > 0 else {
            return
        }

        let animW = CGFloat(animation.width)
        let animH = CGFloat(animation.height)
        let scaleX = size.width / animW
        let scaleY = size.height / animH
        let fitScale = min(scaleX, scaleY)
        let offsetX = (size.width - animW * fitScale) * 0.5
        let offsetY = (size.height - animH * fitScale) * 0.5

        let layersByIndex = animation.layersByIndex

        context.drawLayer { rootCtx in
            rootCtx.translateBy(x: offsetX, y: offsetY)
            rootCtx.scaleBy(x: fitScale, y: fitScale)

            for layer in animation.renderableShapeLayers {
                let isAtFinalFrame = abs(frame - animation.outPoint) < 1e-4 && layer.outPoint >= animation.outPoint
                guard frame >= layer.inPoint && (frame < layer.outPoint || isAtFinalFrame) else { continue }

                let localOpacity = max(0.0, min(1.0, evaluateScalar(layer.transform.opacity, at: frame) / 100.0))
                guard localOpacity > 1e-4 else { continue }

                let matrix: CGAffineTransform
                if layer.parentIndex == nil {
                    matrix = evaluateTransformMatrix(layer.transform, at: frame)
                } else {
                    var visited: Set<Int> = []
                    if let idx = layer.index { visited.insert(idx) }
                    matrix = worldTransform(for: layer, layersByIndex: layersByIndex, at: frame, visited: &visited)
                }

                rootCtx.drawLayer { layerCtx in
                    layerCtx.opacity *= localOpacity
                    layerCtx.concatenate(matrix)
                    renderShapeItems(
                        layer.shapes,
                        at: frame,
                        in: &layerCtx,
                        inheritedTrims: [],
                        isDarkTheme: isDarkTheme,
                        isHighContrast: isHighContrast,
                        tokenOverrides: tokenOverrides
                    )
                }
            }
        }
    }

    private static func renderShapeItems(
        _ items: [LottieShapeItem],
        at frame: Double,
        in context: inout GraphicsContext,
        inheritedTrims: [LottieTrimPath],
        isDarkTheme: Bool,
        isHighContrast: Bool,
        tokenOverrides: [StudioLottieTokenRole: Color]?
    ) {
        // 1. Extract optional group transform (`tr`) and local trims (`tm`)
        var groupTransform: LottieTransform?
        var localTrims: [LottieTrimPath] = inheritedTrims
        var geometryPaths: [Path] = []

        for item in items {
            switch item {
            case .transform(let tr):
                groupTransform = tr
            case .trim(let tm):
                if !tm.hidden {
                    localTrims.append(tm)
                }
            case .rect(let rc):
                if !rc.hidden {
                    geometryPaths.append(buildRectPath(rc, at: frame))
                }
            case .ellipse(let el):
                if !el.hidden {
                    geometryPaths.append(buildEllipsePath(el, at: frame))
                }
            case .path(let sh):
                if !sh.hidden {
                    let bezier = evaluateBezierShape(sh.path, at: frame)
                    geometryPaths.append(buildPath(from: bezier))
                }
            default:
                break
            }
        }

        // Apply trims in-place to avoid allocating a second `[Path]` buffer per frame
        if !localTrims.isEmpty && !geometryPaths.isEmpty {
            for idx in geometryPaths.indices {
                var current = geometryPaths[idx]
                for trim in localTrims {
                    current = applyTrim(current, trim: trim, at: frame)
                }
                geometryPaths[idx] = current
            }
        }

        if let tr = groupTransform {
            let groupOpacity = max(0.0, min(1.0, evaluateScalar(tr.opacity, at: frame) / 100.0))
            guard groupOpacity > 1e-4 else { return }
            let matrix = evaluateTransformMatrix(tr, at: frame)
            context.drawLayer { groupCtx in
                groupCtx.opacity *= groupOpacity
                groupCtx.concatenate(matrix)
                drawShapeItemsBody(
                    items,
                    geometryPaths: geometryPaths,
                    localTrims: localTrims,
                    at: frame,
                    in: &groupCtx,
                    isDarkTheme: isDarkTheme,
                    isHighContrast: isHighContrast,
                    tokenOverrides: tokenOverrides
                )
            }
        } else {
            drawShapeItemsBody(
                items,
                geometryPaths: geometryPaths,
                localTrims: localTrims,
                at: frame,
                in: &context,
                isDarkTheme: isDarkTheme,
                isHighContrast: isHighContrast,
                tokenOverrides: tokenOverrides
            )
        }
    }

    private static func drawShapeItemsBody(
        _ items: [LottieShapeItem],
        geometryPaths: [Path],
        localTrims: [LottieTrimPath],
        at frame: Double,
        in ctx: inout GraphicsContext,
        isDarkTheme: Bool,
        isHighContrast: Bool,
        tokenOverrides: [StudioLottieTokenRole: Color]?
    ) {
        // Render sub-groups and paints in reverse order (Bodymovin front-to-back convention)
        for item in items.reversed() {
            switch item {
            case .group(let gr):
                guard !gr.hidden else { continue }
                renderShapeItems(
                    gr.items,
                    at: frame,
                    in: &ctx,
                    inheritedTrims: localTrims,
                    isDarkTheme: isDarkTheme,
                    isHighContrast: isHighContrast,
                    tokenOverrides: tokenOverrides
                )

            case .fill(let fl):
                guard !fl.hidden, !geometryPaths.isEmpty else { continue }
                let op = max(0.0, min(1.0, evaluateScalar(fl.opacity, at: frame) / 100.0))
                guard op > 1e-4 else { continue }
                let color = evaluateColor(
                    fl.color,
                    at: frame,
                    isDarkTheme: isDarkTheme,
                    isHighContrast: isHighContrast,
                    semanticRole: fl.semanticRole,
                    tokenOverrides: tokenOverrides
                )
                let style = FillStyle(eoFill: fl.fillRule == 2, antialiased: true)
                for path in geometryPaths {
                    ctx.fill(path, with: .color(color.opacity(op)), style: style)
                }

            case .stroke(let st):
                guard !st.hidden, !geometryPaths.isEmpty else { continue }
                let op = max(0.0, min(1.0, evaluateScalar(st.opacity, at: frame) / 100.0))
                let width = max(0.0, evaluateScalar(st.width, at: frame))
                guard op > 1e-4, width > 1e-4 else { continue }
                let color = evaluateColor(
                    st.color,
                    at: frame,
                    isDarkTheme: isDarkTheme,
                    isHighContrast: isHighContrast,
                    semanticRole: st.semanticRole,
                    tokenOverrides: tokenOverrides
                )
                let strokeStyle = buildStrokeStyle(st, width: width, at: frame)
                for path in geometryPaths {
                    ctx.stroke(path, with: .color(color.opacity(op)), style: strokeStyle)
                }

            default:
                break
            }
        }
    }

    private static func buildStrokeStyle(_ stroke: LottieStrokeStyle, width: Double, at frame: Double) -> StrokeStyle {
        let cap: CGLineCap
        switch stroke.lineCap {
        case 1: cap = .butt
        case 3: cap = .square
        default: cap = .round
        }

        let join: CGLineJoin
        switch stroke.lineJoin {
        case 1: join = .miter
        case 3: join = .bevel
        default: join = .round
        }

        guard let dashes = stroke.dashes, !dashes.isEmpty else {
            return StrokeStyle(
                lineWidth: CGFloat(width),
                lineCap: cap,
                lineJoin: join,
                miterLimit: CGFloat(stroke.miterLimit)
            )
        }

        var dashPattern: [CGFloat] = []
        dashPattern.reserveCapacity(dashes.count)
        var dashPhase: CGFloat = 0.0
        for item in dashes {
            let v = CGFloat(max(0.0, evaluateScalar(item.value, at: frame)))
            if item.type == "o" {
                dashPhase = v
            } else {
                dashPattern.append(v)
            }
        }

        return StrokeStyle(
            lineWidth: CGFloat(width),
            lineCap: cap,
            lineJoin: join,
            miterLimit: CGFloat(stroke.miterLimit),
            dash: dashPattern,
            dashPhase: dashPhase
        )
    }
}
