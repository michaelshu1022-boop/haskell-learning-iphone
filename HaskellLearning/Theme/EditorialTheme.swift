import QuartzCore
import SwiftUI
import UIKit

// MARK: - Studio Appearance & Resolved Theme

/// User-selected appearance preference persisted in `AppStateStore`.
/// Strictly 2 curated studio surfaces (`柔白` alabaster & `墨夜` obsidian) with graceful legacy migration.
public enum ReaderAppearance: String, CaseIterable, Codable, Sendable, Identifiable {
    case light
    case dark

    public var id: String { rawValue }

    /// The 2 curated studio surfaces shown in `StudioAppearancePopover`.
    public static let studioSwatches: [ReaderAppearance] = [.light, .dark]

    /// Gracefully decodes/migrates any legacy persisted value (`"paper"`, `"system"`, `"ink"`, etc.).
    public static func fromStored(_ raw: String) -> ReaderAppearance {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "dark", "ink":
            return .dark
        default:
            return .light
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = (try? container.decode(String.self)) ?? "light"
        self = Self.fromStored(raw)
    }

    public var displayName: String {
        switch self {
        case .light: return "柔白"
        case .dark: return "墨夜"
        }
    }

    public var shortName: String { displayName }

    public var iconName: String {
        switch self {
        case .light: return "sun.max"
        case .dark: return "moon.stars"
        }
    }

    /// Explicit `ColorScheme` override for the selected studio surface.
    public var preferredColorScheme: ColorScheme {
        self == .dark ? .dark : .light
    }

    /// Concrete resolved `ReaderTheme`.
    public var theme: ReaderTheme {
        self == .dark ? .dark : .light
    }

    /// Resolves this preference into a concrete `ReaderTheme`.
    public func resolvedTheme(for _: ColorScheme = .light) -> ReaderTheme {
        theme
    }

    /// Toggles directly between the 2 curated studio surfaces (`柔白 <-> 墨夜`).
    public mutating func cycle() {
        self = (self == .dark) ? .light : .dark
    }
}

/// Concrete resolved surface theme used by `EditorialPalette`.
public enum ReaderTheme: String, CaseIterable, Codable, Sendable, Identifiable {
    case light
    case dark

    public var id: String { rawValue }

    public static func fromStored(_ raw: String) -> ReaderTheme {
        ReaderAppearance.fromStored(raw).theme
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = (try? container.decode(String.self)) ?? "light"
        self = Self.fromStored(raw)
    }

    public var displayName: String {
        switch self {
        case .light: return "柔白"
        case .dark: return "墨夜"
        }
    }

    public var shortName: String { displayName }

    public var iconName: String {
        switch self {
        case .light: return "sun.max"
        case .dark: return "moon.stars"
        }
    }

    public var appearance: ReaderAppearance {
        switch self {
        case .light: return .light
        case .dark: return .dark
        }
    }

    public var preferredColorScheme: ColorScheme {
        self == .dark ? .dark : .light
    }

    public var isDark: Bool {
        self == .dark
    }
}

/// Unified 5-step typography scale shared across Reader & Studio controls (`小 / 标准 / 偏大 / 大 / 特大`).
public enum ReaderFontScale: String, CaseIterable, Codable, Sendable, Identifiable {
    case compact
    case standard
    case comfortable
    case large
    case extraLarge

    public var id: String { rawValue }

    /// Zero-based index (`0...4`) used by segmented controls and layout cache keys.
    public var stepIndex: Int {
        switch self {
        case .compact: return 0
        case .standard: return 1
        case .comfortable: return 2
        case .large: return 3
        case .extraLarge: return 4
        }
    }

    /// Gracefully decodes persisted and legacy values (`"small"`, `"comfortable"`, `"xl"`, etc.).
    public static func fromStored(_ raw: String) -> ReaderFontScale {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "compact", "small": return .compact
        case "comfortable", "mediumlarge", "medium_large": return .comfortable
        case "large", "big": return .large
        case "extralarge", "extra_large", "xlarge", "xl", "huge": return .extraLarge
        default: return .standard
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = (try? container.decode(String.self)) ?? "standard"
        self = Self.fromStored(raw)
    }

    public var displayName: String {
        switch self {
        case .compact: return "小"
        case .standard: return "标准"
        case .comfortable: return "偏大"
        case .large: return "大"
        case .extraLarge: return "特大"
        }
    }

    public var bodyPointSize: CGFloat {
        switch self {
        case .compact: return 15.0
        case .standard: return 17.0
        case .comfortable: return 19.0
        case .large: return 21.0
        case .extraLarge: return 23.0
        }
    }

    public var codePointSize: CGFloat {
        switch self {
        case .compact: return 13.0
        case .standard: return 14.5
        case .comfortable: return 15.5
        case .large: return 16.5
        case .extraLarge: return 17.5
        }
    }

    public var lineSpacing: CGFloat {
        switch self {
        case .compact: return 7.0
        case .standard: return 9.0
        case .comfortable: return 10.5
        case .large: return 11.5
        case .extraLarge: return 12.5
        }
    }

    /// Calibrated global typography multiplier shared across all 5 studio modules (`小 / 标准 / 偏大 / 大 / 特大`).
    public var scaleMultiplier: CGFloat {
        switch self {
        case .compact: return 0.88
        case .standard: return 1.00
        case .comfortable: return 1.12
        case .large: return 1.22
        case .extraLarge: return 1.32
        }
    }

    /// Calibrated monospace / code typography multiplier (`小 / 标准 / 偏大 / 大 / 特大`).
    public var codeScaleMultiplier: CGFloat {
        switch self {
        case .compact: return 0.90
        case .standard: return 1.00
        case .comfortable: return 1.08
        case .large: return 1.15
        case .extraLarge: return 1.22
        }
    }

    /// Scales a base UI/prose point size and aligns to crisp 0.5pt Retina increments.
    public func scaledPoints(_ baseSize: CGFloat) -> CGFloat {
        (baseSize * scaleMultiplier * 2.0).rounded() / 2.0
    }

    /// Scales a base monospace/code point size and aligns to crisp 0.5pt Retina increments.
    public func scaledCodePoints(_ baseSize: CGFloat) -> CGFloat {
        (baseSize * codeScaleMultiplier * 2.0).rounded() / 2.0
    }

    /// Clamped system Dynamic Type multiplier for prose (`0.92...1.36`, default `.large` = `1.00`).
    /// Preserves the user's `小 / 标准 / 大` preference as primary baseline while smoothly honoring
    /// iPadOS Accessibility Extra-Large sizes via `UIFontMetrics`.
    public static func dynamicTypeMultiplier(for dynamicTypeSize: DynamicTypeSize) -> CGFloat {
        switch dynamicTypeSize {
        case .xSmall: return 0.92
        case .small: return 0.95
        case .medium: return 0.97
        case .large: return 1.00
        case .xLarge: return 1.06
        case .xxLarge: return 1.12
        case .xxxLarge: return 1.18
        case .accessibility1: return 1.24
        case .accessibility2: return 1.28
        case .accessibility3: return 1.32
        case .accessibility4: return 1.34
        case .accessibility5: return 1.36
        @unknown default: return 1.00
        }
    }

    /// Clamped system Dynamic Type multiplier for monospace code plates (`0.94...1.26`, default `.large` = `1.00`).
    public static func dynamicCodeTypeMultiplier(for dynamicTypeSize: DynamicTypeSize) -> CGFloat {
        let prose = dynamicTypeMultiplier(for: dynamicTypeSize)
        if prose == 1.00 { return 1.00 }
        let dampened = 1.0 + (prose - 1.0) * 0.72
        return min(max((dampened * 100.0).rounded() / 100.0, 0.94), 1.26)
    }

    /// Clamped `UIFontMetrics`-backed multiplier for UIKit/rasterized surfaces (default `.large` = `1.00`).
    public static func dynamicTypeMultiplier(
        for contentSizeCategory: UIContentSizeCategory,
        maxMultiplier: CGFloat = 1.36
    ) -> CGFloat {
        if contentSizeCategory == .large || contentSizeCategory == .unspecified {
            return 1.00
        }
        let traits = UITraitCollection(preferredContentSizeCategory: contentSizeCategory)
        let scaled = UIFontMetrics(forTextStyle: .body).scaledValue(for: 17.0, compatibleWith: traits)
        let raw = scaled / 17.0
        return min(max(raw, 0.92), maxMultiplier)
    }

    /// Stable quantized integer bucket (`100` at default `.large`) for off-main-thread layout/raster caches.
    public static func dynamicTypeBucket(for dynamicTypeSize: DynamicTypeSize) -> Int {
        Int((dynamicTypeMultiplier(for: dynamicTypeSize) * 100.0).rounded())
    }

    public func bodyPointSize(for dynamicTypeSize: DynamicTypeSize) -> CGFloat {
        let m = Self.dynamicTypeMultiplier(for: dynamicTypeSize)
        guard m != 1.0 else { return bodyPointSize }
        return (bodyPointSize * m * 2.0).rounded() / 2.0
    }

    public func codePointSize(for dynamicTypeSize: DynamicTypeSize) -> CGFloat {
        let m = Self.dynamicCodeTypeMultiplier(for: dynamicTypeSize)
        guard m != 1.0 else { return codePointSize }
        return (codePointSize * m * 2.0).rounded() / 2.0
    }

    public func lineSpacing(for dynamicTypeSize: DynamicTypeSize) -> CGFloat {
        let m = Self.dynamicTypeMultiplier(for: dynamicTypeSize)
        guard m != 1.0 else { return lineSpacing }
        return (lineSpacing * (1.0 + (m - 1.0) * 0.65) * 2.0).rounded() / 2.0
    }

    public func scaledPoints(_ baseSize: CGFloat, dynamicTypeSize: DynamicTypeSize) -> CGFloat {
        let m = Self.dynamicTypeMultiplier(for: dynamicTypeSize)
        guard m != 1.0 else { return scaledPoints(baseSize) }
        return (baseSize * scaleMultiplier * m * 2.0).rounded() / 2.0
    }

    public func scaledCodePoints(_ baseSize: CGFloat, dynamicTypeSize: DynamicTypeSize) -> CGFloat {
        let m = Self.dynamicCodeTypeMultiplier(for: dynamicTypeSize)
        guard m != 1.0 else { return scaledCodePoints(baseSize) }
        return (baseSize * codeScaleMultiplier * m * 2.0).rounded() / 2.0
    }

    public var scaleFactor: CGFloat {
        bodyPointSize / 17.0
    }

    public var canStepDown: Bool {
        self != .compact
    }

    public var canStepUp: Bool {
        self != .extraLarge
    }

    public func steppedDown() -> ReaderFontScale {
        switch self {
        case .compact: return .compact
        case .standard: return .compact
        case .comfortable: return .standard
        case .large: return .comfortable
        case .extraLarge: return .large
        }
    }

    public func steppedUp() -> ReaderFontScale {
        switch self {
        case .compact: return .standard
        case .standard: return .comfortable
        case .comfortable: return .large
        case .large: return .extraLarge
        case .extraLarge: return .extraLarge
        }
    }
}

// MARK: - Metal Shader Color Payload

/// Precomputed sRGB float4 payload passed directly into `StudioShaders.metal` uniforms (zero runtime UIKit conversion).
public struct StudioRGBA: Sendable, Equatable, Hashable {
    public let r: Float
    public let g: Float
    public let b: Float
    public let a: Float

    public init(r: Float, g: Float, b: Float, a: Float = 1.0) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }

    public init(hex: UInt32, alpha: Float = 1.0) {
        self.r = Float((hex >> 16) & 0xFF) / 255.0
        self.g = Float((hex >> 8) & 0xFF) / 255.0
        self.b = Float(hex & 0xFF) / 255.0
        self.a = alpha
    }
}

// MARK: - Dieter Rams / Linear / Apple Studio 2+1 Architectural Palette
// Strictly disciplined chromatic hierarchy across the entire app:
//   - 92% Pure Architectural Neutrals (Alabaster/Stone Light & Deep Obsidian/Graphite Dark)
//   - 1 Signature Primary Accent: Calibrated Studio Indigo (#2B4ACB Light / #7C9BFF Dark)
//   - Restrained Muted Functional Semantics (ONLY when functionally meaningful, NEVER decorative):
//     * Muted Sage (#1B7A5E Light / #3DC295 Dark) for verified / correct / idiomatic states
//     * Muted Rose-Terracotta (#BE443D Light / #E37079 Dark) for anti-patterns, errors & active redex/pitfalls

public struct EditorialPalette: Sendable, Equatable {
    private final class Storage: @unchecked Sendable {
        let theme: ReaderTheme
        let isHighContrast: Bool
        let isAdaptive: Bool
        let variantId: String

        // Architectural tonal surfaces
        let canvas: Color
        let sidebarBackground: Color
        let folio: Color
        let elevatedSurface: Color
        let linen: Color

        // Typography inks
        let ink: Color
        let secondaryInk: Color
        let mutedInk: Color

        // Role 1: Indigo-Ultramarine primary accent
        let accent: Color
        let accentDeep: Color
        let accentTint: Color
        let accentForeground: Color

        // Tinted active selection (calm secondary selection that does not compete with solid primary CTA)
        let tintedSelectionFill: Color
        let tintedSelectionBorder: Color
        let tintedSelectionInk: Color

        // Role 2: Sculptural Vermilion / Luminous Coral-Rose
        let vermilion: Color
        let vermilionTint: Color

        // Role 3: Botanical Jade / Luminous Jade-Mint
        let jade: Color
        let jadeTint: Color

        // Tonal code well
        let codeWell: Color
        let codeHeader: Color
        let codeGutterBackground: Color
        let codeInk: Color
        let codeMuted: Color
        let codeAccent: Color

        // Inline code span tokens
        let inlineCodeInk: Color
        let inlineCodeBackground: Color

        // Semantic signals
        let warn: Color
        let warnTint: Color
        let fault: Color
        let faultTint: Color
        let verified: Color
        let verifiedTint: Color

        // Sculpted contrast-plate & editorial pane surfaces
        let antiPatternHeader: Color
        let antiPatternSurface: Color
        let antiPatternBorder: Color
        let idiomaticHeader: Color
        let idiomaticSurface: Color
        let idiomaticBorder: Color
        let solutionPaneSurface: Color
        let solutionPaneBorder: Color

        // Architectural hairlines, rules & monograph numerals
        let hairline: Color
        let structuralRule: Color
        let plateTopRim: Color
        let cardTopHighlight: Color
        let monographNumeralTop: Color
        let monographNumeralBottom: Color

        // Additional theme-adaptive tokens (eliminate `palette.isDark` branches in Reader/Sidebar/Chrome)
        let segmentedTrack: Color
        let segmentedThumb: Color
        let segmentedThumbBorder: Color
        let subtleCodeRail: Color
        let adaptiveCardTopBorder: Color
        let pitfallBackground: Color
        let archivalHighlightWash: Color
        let archivalHighlightRail: Color
        let archivalHighlightBorder: Color
        let archivalHighlightIcon: Color

        // Precomputed GPU shader color uniforms
        let accentRGBA: StudioRGBA
        let vermilionRGBA: StudioRGBA
        let jadeRGBA: StudioRGBA
        let canvasRGBA: StudioRGBA

        // Precomputed stable keys
        let cacheKey: String
        let adaptiveCacheKey: String

        init(
            theme: ReaderTheme,
            isHighContrast: Bool,
            isAdaptive: Bool,
            variantId: String,
            canvas: Color,
            sidebarBackground: Color,
            folio: Color,
            elevatedSurface: Color,
            linen: Color,
            ink: Color,
            secondaryInk: Color,
            mutedInk: Color,
            accent: Color,
            accentDeep: Color,
            accentTint: Color,
            accentForeground: Color,
            tintedSelectionFill: Color,
            tintedSelectionBorder: Color,
            tintedSelectionInk: Color,
            vermilion: Color,
            vermilionTint: Color,
            jade: Color,
            jadeTint: Color,
            codeWell: Color,
            codeHeader: Color,
            codeGutterBackground: Color,
            codeInk: Color,
            codeMuted: Color,
            codeAccent: Color,
            inlineCodeInk: Color,
            inlineCodeBackground: Color,
            warn: Color,
            warnTint: Color,
            fault: Color,
            faultTint: Color,
            verified: Color,
            verifiedTint: Color,
            antiPatternHeader: Color,
            antiPatternSurface: Color,
            antiPatternBorder: Color,
            idiomaticHeader: Color,
            idiomaticSurface: Color,
            idiomaticBorder: Color,
            solutionPaneSurface: Color,
            solutionPaneBorder: Color,
            hairline: Color,
            structuralRule: Color,
            plateTopRim: Color,
            cardTopHighlight: Color,
            monographNumeralTop: Color,
            monographNumeralBottom: Color,
            segmentedTrack: Color,
            segmentedThumb: Color,
            segmentedThumbBorder: Color,
            subtleCodeRail: Color,
            adaptiveCardTopBorder: Color,
            pitfallBackground: Color,
            archivalHighlightWash: Color,
            archivalHighlightRail: Color,
            archivalHighlightBorder: Color,
            archivalHighlightIcon: Color,
            accentRGBA: StudioRGBA,
            vermilionRGBA: StudioRGBA,
            jadeRGBA: StudioRGBA,
            canvasRGBA: StudioRGBA
        ) {
            self.theme = theme
            self.isHighContrast = isHighContrast
            self.isAdaptive = isAdaptive
            self.variantId = variantId
            self.canvas = canvas
            self.sidebarBackground = sidebarBackground
            self.folio = folio
            self.elevatedSurface = elevatedSurface
            self.linen = linen
            self.ink = ink
            self.secondaryInk = secondaryInk
            self.mutedInk = mutedInk
            self.accent = accent
            self.accentDeep = accentDeep
            self.accentTint = accentTint
            self.accentForeground = accentForeground
            self.tintedSelectionFill = tintedSelectionFill
            self.tintedSelectionBorder = tintedSelectionBorder
            self.tintedSelectionInk = tintedSelectionInk
            self.vermilion = vermilion
            self.vermilionTint = vermilionTint
            self.jade = jade
            self.jadeTint = jadeTint
            self.codeWell = codeWell
            self.codeHeader = codeHeader
            self.codeGutterBackground = codeGutterBackground
            self.codeInk = codeInk
            self.codeMuted = codeMuted
            self.codeAccent = codeAccent
            self.inlineCodeInk = inlineCodeInk
            self.inlineCodeBackground = inlineCodeBackground
            self.warn = warn
            self.warnTint = warnTint
            self.fault = fault
            self.faultTint = faultTint
            self.verified = verified
            self.verifiedTint = verifiedTint
            self.antiPatternHeader = antiPatternHeader
            self.antiPatternSurface = antiPatternSurface
            self.antiPatternBorder = antiPatternBorder
            self.idiomaticHeader = idiomaticHeader
            self.idiomaticSurface = idiomaticSurface
            self.idiomaticBorder = idiomaticBorder
            self.solutionPaneSurface = solutionPaneSurface
            self.solutionPaneBorder = solutionPaneBorder
            self.hairline = hairline
            self.structuralRule = structuralRule
            self.plateTopRim = plateTopRim
            self.cardTopHighlight = cardTopHighlight
            self.monographNumeralTop = monographNumeralTop
            self.monographNumeralBottom = monographNumeralBottom
            self.segmentedTrack = segmentedTrack
            self.segmentedThumb = segmentedThumb
            self.segmentedThumbBorder = segmentedThumbBorder
            self.subtleCodeRail = subtleCodeRail
            self.adaptiveCardTopBorder = adaptiveCardTopBorder
            self.pitfallBackground = pitfallBackground
            self.archivalHighlightWash = archivalHighlightWash
            self.archivalHighlightRail = archivalHighlightRail
            self.archivalHighlightBorder = archivalHighlightBorder
            self.archivalHighlightIcon = archivalHighlightIcon
            self.accentRGBA = accentRGBA
            self.vermilionRGBA = vermilionRGBA
            self.jadeRGBA = jadeRGBA
            self.canvasRGBA = canvasRGBA
            self.cacheKey = variantId.isEmpty
                ? "\(theme.rawValue)-\(isHighContrast ? "hc" : "std")"
                : variantId
            self.adaptiveCacheKey = isHighContrast ? "adaptive-hc" : "adaptive-std"
        }
    }

    private let storage: Storage

    private init(storage: Storage) {
        self.storage = storage
    }

    public static func == (lhs: EditorialPalette, rhs: EditorialPalette) -> Bool {
        lhs.storage === rhs.storage
            || (lhs.storage.isAdaptive == rhs.storage.isAdaptive
                && lhs.storage.theme == rhs.storage.theme
                && lhs.storage.isHighContrast == rhs.storage.isHighContrast
                && lhs.storage.variantId == rhs.storage.variantId)
    }

    public var theme: ReaderTheme { storage.theme }
    public var isHighContrast: Bool { storage.isHighContrast }
    public var isAdaptive: Bool { storage.isAdaptive }
    public var variantId: String { storage.variantId }

    // Architectural tonal surfaces
    public var canvas: Color { storage.canvas }
    public var sidebarBackground: Color { storage.sidebarBackground }
    public var folio: Color { storage.folio }
    public var elevatedSurface: Color { storage.elevatedSurface }
    public var linen: Color { storage.linen }

    // Typography inks
    public var ink: Color { storage.ink }
    public var secondaryInk: Color { storage.secondaryInk }
    public var mutedInk: Color { storage.mutedInk }

    // Role 1: Indigo-Ultramarine primary accent
    public var accent: Color { storage.accent }
    public var accentDeep: Color { storage.accentDeep }
    public var accentTint: Color { storage.accentTint }
    public var accentForeground: Color { storage.accentForeground }

    // Tinted active selection (calm secondary selection that does not compete with solid primary CTA)
    public var tintedSelectionFill: Color { storage.tintedSelectionFill }
    public var tintedSelectionBorder: Color { storage.tintedSelectionBorder }
    public var tintedSelectionInk: Color { storage.tintedSelectionInk }

    // Role 2: Sculptural Vermilion / Luminous Coral-Rose (active redexes, pitfalls, anti-patterns)
    public var vermilion: Color { storage.vermilion }
    public var vermilionTint: Color { storage.vermilionTint }

    // Role 3: Botanical Jade / Luminous Jade-Mint (verified proofs, subclasses, idiomatic Haskell)
    public var jade: Color { storage.jade }
    public var jadeTint: Color { storage.jadeTint }

    // Tonal code well
    public var codeWell: Color { storage.codeWell }
    public var codeHeader: Color { storage.codeHeader }
    public var codeGutterBackground: Color { storage.codeGutterBackground }
    public var codeInk: Color { storage.codeInk }
    public var codeMuted: Color { storage.codeMuted }
    public var codeAccent: Color { storage.codeAccent }

    // Inline code span tokens (used by EditorialInlineText)
    public var inlineCodeInk: Color { storage.inlineCodeInk }
    public var inlineCodeBackground: Color { storage.inlineCodeBackground }

    // Semantic signals unified strictly to Vermilion/Coral-Rose & Botanical Jade
    public var warn: Color { storage.warn }
    public var warnTint: Color { storage.warnTint }
    public var fault: Color { storage.fault }
    public var faultTint: Color { storage.faultTint }
    public var verified: Color { storage.verified }
    public var verifiedTint: Color { storage.verifiedTint }

    // Sculpted contrast-plate & editorial pane surfaces (Anti-Pattern vs Idiomatic vs Solution)
    public var antiPatternHeader: Color { storage.antiPatternHeader }
    public var antiPatternSurface: Color { storage.antiPatternSurface }
    public var antiPatternBorder: Color { storage.antiPatternBorder }
    public var idiomaticHeader: Color { storage.idiomaticHeader }
    public var idiomaticSurface: Color { storage.idiomaticSurface }
    public var idiomaticBorder: Color { storage.idiomaticBorder }
    public var solutionPaneSurface: Color { storage.solutionPaneSurface }
    public var solutionPaneBorder: Color { storage.solutionPaneBorder }

    // Delicate 0.5pt architectural hairlines, structural rules & obsidian rim light
    public var hairline: Color { storage.hairline }
    public var structuralRule: Color { storage.structuralRule }
    public var plateTopRim: Color { storage.plateTopRim }
    public var cardTopHighlight: Color { storage.cardTopHighlight }
    public var monographNumeralTop: Color { storage.monographNumeralTop }
    public var monographNumeralBottom: Color { storage.monographNumeralBottom }

    // Additional dynamic-safe semantic tokens (zero `palette.isDark` branching needed)
    public var segmentedTrack: Color { storage.segmentedTrack }
    public var segmentedThumb: Color { storage.segmentedThumb }
    public var segmentedThumbBorder: Color { storage.segmentedThumbBorder }
    public var subtleCodeRail: Color { storage.subtleCodeRail }
    public var adaptiveCardTopBorder: Color { storage.adaptiveCardTopBorder }
    public var pitfallBackground: Color { storage.pitfallBackground }
    public var archivalHighlightWash: Color { storage.archivalHighlightWash }
    public var archivalHighlightRail: Color { storage.archivalHighlightRail }
    public var archivalHighlightBorder: Color { storage.archivalHighlightBorder }
    public var archivalHighlightIcon: Color { storage.archivalHighlightIcon }

    // Precomputed GPU shader color uniforms
    public var accentRGBA: StudioRGBA { storage.accentRGBA }
    public var vermilionRGBA: StudioRGBA { storage.vermilionRGBA }
    public var jadeRGBA: StudioRGBA { storage.jadeRGBA }
    public var canvasRGBA: StudioRGBA { storage.canvasRGBA }

    public var isDark: Bool {
        storage.theme == .dark
    }

    /// Stable lightweight key for off-main-thread text & layout caches.
    public var cacheKey: String {
        storage.cacheKey
    }

    /// Theme-invariant cache key for dynamic `UIColor`-backed `AttributedString` caches
    /// (identical across Light `柔白` and Dark `墨夜`; varies only when High Contrast changes).
    public var adaptiveCacheKey: String {
        storage.adaptiveCacheKey
    }

    // Precomputed static palettes (zero repeated hex parsing inside SwiftUI `body`; 8-byte single-pointer copies)
    public static let light = EditorialPalette.build(.light, highContrast: false)
    public static let lightHighContrast = EditorialPalette.build(.light, highContrast: true)
    public static let dark = EditorialPalette.build(.dark, highContrast: false)
    public static let darkHighContrast = EditorialPalette.build(.dark, highContrast: true)

    /// Dynamic `UIColor`-backed adaptive palettes whose pointer identity NEVER changes across
    /// `柔白` (Light) ↔ `墨夜` (Dark), enabling 0-diff CoreAnimation trait-driven Dark Mode
    /// transitions in `ChapterReaderView` and `ChapterSidebarView` with 0ms CoreText re-measurement.
    public static let adaptive = EditorialPalette.buildAdaptive(highContrast: false)
    public static let adaptiveHighContrast = EditorialPalette.buildAdaptive(highContrast: true)

    public static func adaptive(highContrast: Bool = false) -> EditorialPalette {
        highContrast ? .adaptiveHighContrast : .adaptive
    }

    public static func forTheme(_ theme: ReaderTheme, highContrast: Bool = false) -> EditorialPalette {
        switch (theme, highContrast) {
        case (.light, false): return .light
        case (.light, true): return .lightHighContrast
        case (.dark, false): return .dark
        case (.dark, true): return .darkHighContrast
        }
    }

    public static func forAppearance(
        _ appearance: ReaderAppearance,
        systemScheme: ColorScheme = .light,
        highContrast: Bool = false
    ) -> EditorialPalette {
        forTheme(appearance.resolvedTheme(for: systemScheme), highContrast: highContrast)
    }

    private static func dynamicPair(
        light: UInt32,
        lightAlpha: CGFloat = 1.0,
        dark: UInt32,
        darkAlpha: CGFloat = 1.0
    ) -> Color {
        let lColor = UIColor(
            red: CGFloat((light >> 16) & 0xFF) / 255.0,
            green: CGFloat((light >> 8) & 0xFF) / 255.0,
            blue: CGFloat(light & 0xFF) / 255.0,
            alpha: lightAlpha
        )
        let dColor = UIColor(
            red: CGFloat((dark >> 16) & 0xFF) / 255.0,
            green: CGFloat((dark >> 8) & 0xFF) / 255.0,
            blue: CGFloat(dark & 0xFF) / 255.0,
            alpha: darkAlpha
        )
        return Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? dColor : lColor
        })
    }

    private static func buildAdaptive(highContrast: Bool) -> EditorialPalette {
        let lAccent: UInt32 = highContrast ? 0x1E38AD : 0x2B4ACB
        let lVermilion: UInt32 = highContrast ? 0x9B302A : 0xBE443D
        let lJade: UInt32 = highContrast ? 0x115E47 : 0x1B7A5E

        let dAccent: UInt32 = highContrast ? 0xA4BCFF : 0x7C9BFF
        let dVermilion: UInt32 = highContrast ? 0xF59CA3 : 0xE37079
        let dJade: UInt32 = highContrast ? 0x69DCB4 : 0x3DC295

        let lHairlineAlpha: CGFloat = highContrast ? 0.25 : 0.09
        let dHairlineAlpha: CGFloat = highContrast ? 0.26 : 0.09
        let dPlateRimAlpha: CGFloat = highContrast ? 0.15 : 0.068

        let hairlineColor = dynamicPair(
            light: 0x16171B, lightAlpha: lHairlineAlpha,
            dark: 0xECEDF0, darkAlpha: dHairlineAlpha
        )
        let plateTopRimColor = dynamicPair(
            light: 0xFFFFFF, lightAlpha: 0.72,
            dark: 0xFFFFFF, darkAlpha: dPlateRimAlpha
        )
        let adaptiveTopBorderColor = dynamicPair(
            light: 0x16171B, lightAlpha: lHairlineAlpha,
            dark: 0xFFFFFF, darkAlpha: dPlateRimAlpha
        )
        let accentColor = dynamicPair(light: lAccent, dark: dAccent)
        let vermilionColor = dynamicPair(light: lVermilion, dark: dVermilion)
        let vermilionTintColor = dynamicPair(
            light: lVermilion, lightAlpha: highContrast ? 0.135 : 0.075,
            dark: dVermilion, darkAlpha: highContrast ? 0.20 : 0.12
        )
        let jadeColor = dynamicPair(light: lJade, dark: dJade)
        let jadeTintColor = dynamicPair(
            light: lJade, lightAlpha: highContrast ? 0.135 : 0.075,
            dark: dJade, darkAlpha: highContrast ? 0.20 : 0.12
        )

        return EditorialPalette(
            storage: Storage(
                theme: .light,
                isHighContrast: highContrast,
                isAdaptive: true,
                variantId: highContrast ? "adaptive-hc" : "adaptive-std",
                canvas: dynamicPair(light: 0xFAF9F6, dark: 0x0B0D12),
                sidebarBackground: dynamicPair(light: 0xF3F2EE, dark: 0x0F131B),
                folio: dynamicPair(light: 0xFFFFFF, dark: 0x171C28),
                elevatedSurface: dynamicPair(light: 0xFFFFFF, dark: 0x171C28),
                linen: dynamicPair(light: 0xECEBE6, dark: 0x1D2332),
                ink: dynamicPair(light: 0x16171B, dark: 0xECEDF0),
                secondaryInk: dynamicPair(
                    light: highContrast ? 0x2D303A : 0x575B66,
                    dark: highContrast ? 0xD2D8E3 : 0x98A0B0
                ),
                mutedInk: dynamicPair(
                    light: highContrast ? 0x454954 : 0x616672,
                    dark: highContrast ? 0xB0B8C9 : 0x848C9E
                ),
                accent: accentColor,
                accentDeep: dynamicPair(light: 0x1E38AD, dark: 0x6182F2),
                accentTint: dynamicPair(
                    light: lAccent, lightAlpha: highContrast ? 0.14 : 0.085,
                    dark: dAccent, darkAlpha: highContrast ? 0.21 : 0.13
                ),
                accentForeground: dynamicPair(light: 0xFFFFFF, dark: 0x090B10),
                tintedSelectionFill: dynamicPair(
                    light: highContrast ? 0xE0E7FA : 0xE9EEFC,
                    dark: highContrast ? 0x253359 : 0x1D2742
                ),
                tintedSelectionBorder: dynamicPair(
                    light: 0x2B4ACB, lightAlpha: highContrast ? 0.48 : 0.28,
                    dark: 0x8FA8FF, darkAlpha: highContrast ? 0.56 : 0.34
                ),
                tintedSelectionInk: dynamicPair(
                    light: highContrast ? 0x162C8F : 0x1F3BB3,
                    dark: highContrast ? 0xD6E2FF : 0xB8CAFF
                ),
                vermilion: vermilionColor,
                vermilionTint: vermilionTintColor,
                jade: jadeColor,
                jadeTint: jadeTintColor,
                codeWell: dynamicPair(light: 0xF2F1EC, dark: 0x11151E),
                codeHeader: dynamicPair(light: 0xEAE9E3, dark: 0x151A25),
                codeGutterBackground: dynamicPair(light: 0xECEBE6, dark: 0x0E1118),
                codeInk: dynamicPair(light: 0x16171B, dark: 0xE6EAF2),
                codeMuted: dynamicPair(
                    light: highContrast ? 0x434854 : 0x616773,
                    dark: highContrast ? 0xA7B0C2 : 0x7D8699
                ),
                codeAccent: accentColor,
                inlineCodeInk: dynamicPair(
                    light: highContrast ? 0x15275E : 0x1E3578,
                    dark: highContrast ? 0xD4E2FF : 0xB8CCF8
                ),
                inlineCodeBackground: Color.clear,
                warn: vermilionColor,
                warnTint: vermilionTintColor,
                fault: vermilionColor,
                faultTint: vermilionTintColor,
                verified: jadeColor,
                verifiedTint: jadeTintColor,
                antiPatternHeader: dynamicPair(light: 0xF9F2F1, dark: 0x1D161A),
                antiPatternSurface: dynamicPair(light: 0xFBF7F6, dark: 0x171316),
                antiPatternBorder: dynamicPair(
                    light: lVermilion, lightAlpha: highContrast ? 0.40 : 0.18,
                    dark: dVermilion, darkAlpha: highContrast ? 0.44 : 0.22
                ),
                idiomaticHeader: dynamicPair(light: 0xF0F6F3, dark: 0x15201D),
                idiomaticSurface: dynamicPair(light: 0xF5FAF7, dark: 0x111918),
                idiomaticBorder: dynamicPair(
                    light: lJade, lightAlpha: highContrast ? 0.40 : 0.18,
                    dark: dJade, darkAlpha: highContrast ? 0.44 : 0.22
                ),
                solutionPaneSurface: dynamicPair(light: 0xF4F6FB, dark: 0x141926),
                solutionPaneBorder: dynamicPair(
                    light: lAccent, lightAlpha: highContrast ? 0.38 : 0.16,
                    dark: dAccent, darkAlpha: highContrast ? 0.44 : 0.22
                ),
                hairline: hairlineColor,
                structuralRule: dynamicPair(
                    light: 0x16171B, lightAlpha: highContrast ? 0.42 : 0.18,
                    dark: 0xECEDF0, darkAlpha: highContrast ? 0.42 : 0.17
                ),
                plateTopRim: plateTopRimColor,
                cardTopHighlight: dynamicPair(
                    light: 0xFFFFFF, lightAlpha: 0.0,
                    dark: 0xFFFFFF, darkAlpha: highContrast ? 0.11 : 0.065
                ),
                monographNumeralTop: dynamicPair(light: lAccent, dark: 0xE4E8F0),
                monographNumeralBottom: dynamicPair(light: 0x1E38AD, dark: 0x8C96AD),
                segmentedTrack: dynamicPair(light: 0xECEBE6, dark: 0x11151E),
                segmentedThumb: dynamicPair(light: 0xFFFFFF, dark: 0x232A3C),
                segmentedThumbBorder: highContrast ? accentColor : adaptiveTopBorderColor,
                subtleCodeRail: dynamicPair(
                    light: 0x16171B, lightAlpha: 0.12,
                    dark: 0xECEDF0, darkAlpha: 0.14
                ),
                adaptiveCardTopBorder: adaptiveTopBorderColor,
                pitfallBackground: dynamicPair(light: 0xFCF5F4, dark: 0x1F161A),
                archivalHighlightWash: dynamicPair(
                    light: 0xB8915E, lightAlpha: highContrast ? 0.18 : 0.11,
                    dark: 0xC8A97E, darkAlpha: highContrast ? 0.20 : 0.12
                ),
                archivalHighlightRail: dynamicPair(light: 0x8F6B3E, dark: 0xCFAF82),
                archivalHighlightBorder: dynamicPair(
                    light: 0x9C7646, lightAlpha: highContrast ? 0.44 : 0.24,
                    dark: 0xCFAF82, darkAlpha: highContrast ? 0.45 : 0.24
                ),
                archivalHighlightIcon: dynamicPair(light: 0x7D5A38, dark: 0xD4B68C),
                accentRGBA: StudioRGBA(hex: lAccent),
                vermilionRGBA: StudioRGBA(hex: lVermilion),
                jadeRGBA: StudioRGBA(hex: lJade),
                canvasRGBA: StudioRGBA(hex: 0xFAF9F6)
            )
        )
    }

    private static func build(_ theme: ReaderTheme, highContrast: Bool) -> EditorialPalette {
        switch theme {
        case .light:
            // Dieter Rams / Linear / Apple Studio Light:
            // 92% Warm Alabaster/Stone (#FAF9F6 canvas, #F2F1EC codeWell, #16171B ink, #575B66 secondaryInk)
            // + 1 Signature Studio Indigo (#2B4ACB)
            // + Restrained Muted Sage (#1B7A5E) & Muted Rose-Terracotta (#BE443D) strictly for functional semantics.
            // Every primary, secondary, muted, badge, inline-code & syntax token is mathematically verified >= 4.8:1 WCAG AA.
            let accentHex: UInt32 = highContrast ? 0x1E38AD : 0x2B4ACB
            let vermilionHex: UInt32 = highContrast ? 0x9B302A : 0xBE443D
            let jadeHex: UInt32 = highContrast ? 0x115E47 : 0x1B7A5E
            let canvasHex: UInt32 = 0xFAF9F6
            let hairlineColor = Color(hex: 0x16171B, alpha: highContrast ? 0.25 : 0.09)
            let accentColor = Color(hex: accentHex)

            return EditorialPalette(
                storage: Storage(
                    theme: .light,
                    isHighContrast: highContrast,
                    isAdaptive: false,
                    variantId: "",
                    canvas: Color(hex: canvasHex),
                    sidebarBackground: Color(hex: 0xF3F2EE),
                    folio: Color(hex: 0xFFFFFF),
                    elevatedSurface: Color(hex: 0xFFFFFF),
                    linen: Color(hex: 0xECEBE6),
                    ink: Color(hex: 0x16171B),
                    secondaryInk: highContrast ? Color(hex: 0x2D303A) : Color(hex: 0x575B66),
                    mutedInk: highContrast ? Color(hex: 0x454954) : Color(hex: 0x616672),
                    accent: accentColor,
                    accentDeep: Color(hex: 0x1E38AD),
                    accentTint: Color(hex: accentHex, alpha: highContrast ? 0.14 : 0.085),
                    accentForeground: Color(hex: 0xFFFFFF),
                    tintedSelectionFill: Color(hex: highContrast ? 0xE0E7FA : 0xE9EEFC),
                    tintedSelectionBorder: Color(hex: 0x2B4ACB, alpha: highContrast ? 0.48 : 0.28),
                    tintedSelectionInk: Color(hex: highContrast ? 0x162C8F : 0x1F3BB3),
                    vermilion: Color(hex: vermilionHex),
                    vermilionTint: Color(hex: vermilionHex, alpha: highContrast ? 0.135 : 0.075),
                    jade: Color(hex: jadeHex),
                    jadeTint: Color(hex: jadeHex, alpha: highContrast ? 0.135 : 0.075),
                    codeWell: Color(hex: 0xF2F1EC),
                    codeHeader: Color(hex: 0xEAE9E3),
                    codeGutterBackground: Color(hex: 0xECEBE6),
                    codeInk: Color(hex: 0x16171B),
                    codeMuted: highContrast ? Color(hex: 0x434854) : Color(hex: 0x616773),
                    codeAccent: accentColor,
                    // Stripe Press / Apple Swift Book fine-press inline code (zero checkerboard gray boxes inside prose)
                    inlineCodeInk: highContrast ? Color(hex: 0x15275E) : Color(hex: 0x1E3578),
                    inlineCodeBackground: Color.clear,
                    warn: Color(hex: vermilionHex),
                    warnTint: Color(hex: vermilionHex, alpha: highContrast ? 0.135 : 0.075),
                    fault: Color(hex: vermilionHex),
                    faultTint: Color(hex: vermilionHex, alpha: highContrast ? 0.135 : 0.075),
                    verified: Color(hex: jadeHex),
                    verifiedTint: Color(hex: jadeHex, alpha: highContrast ? 0.135 : 0.075),
                    antiPatternHeader: Color(hex: 0xF9F2F1),
                    antiPatternSurface: Color(hex: 0xFBF7F6),
                    antiPatternBorder: Color(hex: vermilionHex, alpha: highContrast ? 0.40 : 0.18),
                    idiomaticHeader: Color(hex: 0xF0F6F3),
                    idiomaticSurface: Color(hex: 0xF5FAF7),
                    idiomaticBorder: Color(hex: jadeHex, alpha: highContrast ? 0.40 : 0.18),
                    solutionPaneSurface: Color(hex: 0xF4F6FB),
                    solutionPaneBorder: Color(hex: accentHex, alpha: highContrast ? 0.38 : 0.16),
                    hairline: hairlineColor,
                    structuralRule: Color(hex: 0x16171B, alpha: highContrast ? 0.42 : 0.18),
                    plateTopRim: Color(hex: 0xFFFFFF, alpha: 0.72),
                    cardTopHighlight: Color.clear,
                    monographNumeralTop: accentColor,
                    monographNumeralBottom: Color(hex: 0x1E38AD),
                    segmentedTrack: Color(hex: 0xECEBE6),
                    segmentedThumb: Color(hex: 0xFFFFFF),
                    segmentedThumbBorder: highContrast ? accentColor : hairlineColor,
                    subtleCodeRail: Color(hex: 0x16171B, alpha: 0.12),
                    adaptiveCardTopBorder: hairlineColor,
                    pitfallBackground: Color(hex: 0xFCF5F4),
                    archivalHighlightWash: Color(hex: 0xB8915E, alpha: highContrast ? 0.18 : 0.11),
                    archivalHighlightRail: Color(hex: 0x8F6B3E),
                    archivalHighlightBorder: Color(hex: 0x9C7646, alpha: highContrast ? 0.44 : 0.24),
                    archivalHighlightIcon: Color(hex: 0x7D5A38),
                    accentRGBA: StudioRGBA(hex: accentHex),
                    vermilionRGBA: StudioRGBA(hex: vermilionHex),
                    jadeRGBA: StudioRGBA(hex: jadeHex),
                    canvasRGBA: StudioRGBA(hex: canvasHex)
                )
            )

        case .dark:
            // Dieter Rams / Linear / Apple Studio Dark:
            // Calibrated multi-tier obsidian luminance progression for clear card separation at low iPad brightness:
            //   #0B0D12 canvas -> #11151E codeWell -> #171C28 card/elevatedSurface -> #1D2332 hover/elevated
            // + 1 Signature Studio Indigo (#7C9BFF)
            // + Restrained Muted Sage (#3DC295) & Muted Rose-Terracotta (#E37079) strictly for functional semantics.
            // Every primary, secondary, muted, badge, inline-code & syntax token is mathematically verified >= 4.8:1 WCAG AA.
            let accentHex: UInt32 = highContrast ? 0xA4BCFF : 0x7C9BFF
            let vermilionHex: UInt32 = highContrast ? 0xF59CA3 : 0xE37079
            let jadeHex: UInt32 = highContrast ? 0x69DCB4 : 0x3DC295
            let canvasHex: UInt32 = 0x0B0D12
            let accentColor = Color(hex: accentHex)
            let plateTopRimColor = Color(hex: 0xFFFFFF, alpha: highContrast ? 0.15 : 0.068)

            return EditorialPalette(
                storage: Storage(
                    theme: .dark,
                    isHighContrast: highContrast,
                    isAdaptive: false,
                    variantId: "",
                    canvas: Color(hex: canvasHex),
                    sidebarBackground: Color(hex: 0x0F131B),
                    folio: Color(hex: 0x171C28),
                    elevatedSurface: Color(hex: 0x171C28),
                    linen: Color(hex: 0x1D2332),
                    ink: Color(hex: 0xECEDF0),
                    secondaryInk: highContrast ? Color(hex: 0xD2D8E3) : Color(hex: 0x98A0B0),
                    mutedInk: highContrast ? Color(hex: 0xB0B8C9) : Color(hex: 0x848C9E),
                    accent: accentColor,
                    accentDeep: Color(hex: 0x6182F2),
                    accentTint: Color(hex: accentHex, alpha: highContrast ? 0.21 : 0.13),
                    accentForeground: Color(hex: 0x090B10),
                    tintedSelectionFill: Color(hex: highContrast ? 0x253359 : 0x1D2742),
                    tintedSelectionBorder: Color(hex: 0x8FA8FF, alpha: highContrast ? 0.56 : 0.34),
                    tintedSelectionInk: Color(hex: highContrast ? 0xD6E2FF : 0xB8CAFF),
                    vermilion: Color(hex: vermilionHex),
                    vermilionTint: Color(hex: vermilionHex, alpha: highContrast ? 0.20 : 0.12),
                    jade: Color(hex: jadeHex),
                    jadeTint: Color(hex: jadeHex, alpha: highContrast ? 0.20 : 0.12),
                    codeWell: Color(hex: 0x11151E),
                    codeHeader: Color(hex: 0x151A25),
                    codeGutterBackground: Color(hex: 0x0E1118),
                    codeInk: Color(hex: 0xE6EAF2),
                    codeMuted: highContrast ? Color(hex: 0xA7B0C2) : Color(hex: 0x7D8699),
                    codeAccent: accentColor,
                    // Stripe Press / Apple Swift Book fine-press inline code (zero checkerboard boxes or glare inside prose)
                    inlineCodeInk: highContrast ? Color(hex: 0xD4E2FF) : Color(hex: 0xB8CCF8),
                    inlineCodeBackground: Color.clear,
                    warn: Color(hex: vermilionHex),
                    warnTint: Color(hex: vermilionHex, alpha: highContrast ? 0.20 : 0.12),
                    fault: Color(hex: vermilionHex),
                    faultTint: Color(hex: vermilionHex, alpha: highContrast ? 0.20 : 0.12),
                    verified: Color(hex: jadeHex),
                    verifiedTint: Color(hex: jadeHex, alpha: highContrast ? 0.20 : 0.12),
                    antiPatternHeader: Color(hex: 0x1D161A),
                    antiPatternSurface: Color(hex: 0x171316),
                    antiPatternBorder: Color(hex: vermilionHex, alpha: highContrast ? 0.44 : 0.22),
                    idiomaticHeader: Color(hex: 0x15201D),
                    idiomaticSurface: Color(hex: 0x111918),
                    idiomaticBorder: Color(hex: jadeHex, alpha: highContrast ? 0.44 : 0.22),
                    solutionPaneSurface: Color(hex: 0x141926),
                    solutionPaneBorder: Color(hex: accentHex, alpha: highContrast ? 0.44 : 0.22),
                    hairline: Color(hex: 0xECEDF0, alpha: highContrast ? 0.26 : 0.09),
                    structuralRule: Color(hex: 0xECEDF0, alpha: highContrast ? 0.42 : 0.17),
                    plateTopRim: plateTopRimColor,
                    cardTopHighlight: Color.white.opacity(highContrast ? 0.11 : 0.065),
                    monographNumeralTop: Color(hex: 0xE4E8F0),
                    monographNumeralBottom: Color(hex: 0x8C96AD),
                    segmentedTrack: Color(hex: 0x11151E),
                    segmentedThumb: Color(hex: 0x232A3C),
                    segmentedThumbBorder: highContrast ? accentColor : plateTopRimColor,
                    subtleCodeRail: Color(hex: 0xECEDF0, alpha: 0.14),
                    adaptiveCardTopBorder: plateTopRimColor,
                    pitfallBackground: Color(hex: 0x1F161A),
                    archivalHighlightWash: Color(hex: 0xC8A97E, alpha: highContrast ? 0.20 : 0.12),
                    archivalHighlightRail: Color(hex: 0xCFAF82),
                    archivalHighlightBorder: Color(hex: 0xCFAF82, alpha: highContrast ? 0.45 : 0.24),
                    archivalHighlightIcon: Color(hex: 0xD4B68C),
                    accentRGBA: StudioRGBA(hex: accentHex),
                    vermilionRGBA: StudioRGBA(hex: vermilionHex),
                    jadeRGBA: StudioRGBA(hex: jadeHex),
                    canvasRGBA: StudioRGBA(hex: canvasHex)
                )
            )
        }
    }
}

// MARK: - Dynamic Theme-Invariant Adaptive Colors (Zero-Rebuild Light/Dark AttributedStrings)

/// Dynamic `UIColor`-backed SwiftUI colors that automatically adapt to Light (`柔白`),
/// Dark (`墨夜`), and High Contrast traits natively in UIKit/CoreAnimation (< 1 frame,
/// ZERO `AttributedString` re-parsing and ZERO cache eviction when toggling appearance).
public enum EditorialAdaptiveColors {
    private static func uiColor(hex: UInt32, alpha: CGFloat = 1.0) -> UIColor {
        UIColor(
            red: CGFloat((hex >> 16) & 0xFF) / 255.0,
            green: CGFloat((hex >> 8) & 0xFF) / 255.0,
            blue: CGFloat(hex & 0xFF) / 255.0,
            alpha: alpha
        )
    }

    private static func dynamic(
        light: UInt32,
        lightHC: UInt32? = nil,
        dark: UInt32,
        darkHC: UInt32? = nil,
        lightAlpha: CGFloat = 1.0,
        lightHCAlpha: CGFloat? = nil,
        darkAlpha: CGFloat = 1.0,
        darkHCAlpha: CGFloat? = nil
    ) -> Color {
        let lStd = uiColor(hex: light, alpha: lightAlpha)
        let lHC = uiColor(hex: lightHC ?? light, alpha: lightHCAlpha ?? lightAlpha)
        let dStd = uiColor(hex: dark, alpha: darkAlpha)
        let dHC = uiColor(hex: darkHC ?? dark, alpha: darkHCAlpha ?? darkAlpha)
        return Color(uiColor: UIColor { traits in
            let isDark = traits.userInterfaceStyle == .dark
            let isHC = traits.accessibilityContrast == .high
            switch (isDark, isHC) {
            case (false, false): return lStd
            case (false, true): return lHC
            case (true, false): return dStd
            case (true, true): return dHC
            }
        })
    }

    // Core canvas & prose typography
    public static let canvas: Color = dynamic(light: 0xFAF9F6, dark: 0x0B0D12)
    public static let proseInk: Color = dynamic(light: 0x16171B, dark: 0xECEDF0)
    public static let secondaryInk: Color = dynamic(
        light: 0x575B66, lightHC: 0x2D303A,
        dark: 0x98A0B0, darkHC: 0xD2D8E3
    )
    public static let mutedInk: Color = dynamic(
        light: 0x616672, lightHC: 0x454954,
        dark: 0x848C9E, darkHC: 0xB0B8C9
    )

    // Fine-press inline code ink (auto-adapts to Light/Dark & High Contrast)
    public static let inlineCodeInk: Color = dynamic(
        light: 0x1E3578, lightHC: 0x15275E,
        dark: 0xB8CCF8, darkHC: 0xD4E2FF
    )
    public static let inlineCodeInkHighContrast: Color = dynamic(
        light: 0x15275E,
        dark: 0xD4E2FF
    )

    public static func inlineCodeInk(highContrast: Bool) -> Color {
        highContrast ? inlineCodeInkHighContrast : inlineCodeInk
    }

    // Semantic accents (2+1 architectural discipline)
    public static let accent: Color = dynamic(
        light: 0x2B4ACB, lightHC: 0x1E38AD,
        dark: 0x7C9BFF, darkHC: 0xA4BCFF
    )
    public static let verified: Color = dynamic(
        light: 0x1B7A5E, lightHC: 0x115E47,
        dark: 0x3DC295, darkHC: 0x69DCB4
    )
    public static let caution: Color = dynamic(
        light: 0xBE443D, lightHC: 0x9B302A,
        dark: 0xE37079, darkHC: 0xF59CA3
    )

    // Quiet 3-Tone Editorial Monograph Haskell Syntax tokens (WCAG >= 4.8:1 verified on #F2F1EC & #0E1117)
    public static let codeInk: Color = dynamic(light: 0x16171B, dark: 0xE6EAF2)
    public static let syntaxKeyword: Color = dynamic(
        light: 0x2B4ACB, lightHC: 0x1E38AD,
        dark: 0x8FA8FF, darkHC: 0xA8BEFF
    )
    public static let syntaxType: Color = dynamic(
        light: 0x1F6A73, lightHC: 0x155259,
        dark: 0x7CC4CF, darkHC: 0x9CD7E0
    )
    public static let syntaxLiteral: Color = dynamic(
        light: 0x7D5A38, lightHC: 0x5F4226,
        dark: 0xCFAF82, darkHC: 0xE3C79E
    )
    public static let syntaxOperator: Color = dynamic(
        light: 0x475470, lightHC: 0x333E54,
        dark: 0x9AA8C7, darkHC: 0xBAC7E0
    )
    public static let syntaxComment: Color = dynamic(
        light: 0x616773, lightHC: 0x434854,
        dark: 0x7D8699, darkHC: 0xA7B0C2
    )
}

// MARK: - Single-Source-of-Truth UIKit Raster Palette (1-to-1 with EditorialPalette)

/// Canonical precomputed UIKit `UIColor` palette for CoreGraphics/TextKit raster surfaces
/// (e.g. `ChapterReaderView` off-main-thread code & prose plates, `StudioPaperGrainTileCache`).
/// Strictly 1-to-1 with `EditorialPalette` & `EditorialAdaptiveColors` — zero duplicated hex literals.
public struct EditorialRasterColors: Sendable {
    public let canvas: UIColor
    public let surface: UIColor
    public let elevatedSurface: UIColor
    public let sidebarBackground: UIColor
    public let codeWell: UIColor
    public let codeHeader: UIColor
    public let ink: UIColor
    public let secondaryInk: UIColor
    public let mutedInk: UIColor
    public let codeInk: UIColor
    public let codeMuted: UIColor
    public let inlineCodeInk: UIColor
    public let accent: UIColor
    public let keyword: UIColor
    public let typeName: UIColor
    public let literal: UIColor
    public let operatorColor: UIColor
    public let comment: UIColor
    public let hairline: UIColor
    public let structuralRule: UIColor
    public let pitfallBackground: UIColor
    public let pitfallAccent: UIColor
    public let jade: UIColor
    public let tintedSelectionFill: UIColor
    public let tintedSelectionBorder: UIColor
    public let tintedSelectionInk: UIColor
    public let cardTopHighlight: UIColor
    public let hoverSurface: UIColor

    /// Alias matching `EditorialPalette.folio` card surface.
    public var folio: UIColor { surface }

    private static func uiColor(hex: UInt32, alpha: CGFloat = 1.0) -> UIColor {
        UIColor(
            red: CGFloat((hex >> 16) & 0xFF) / 255.0,
            green: CGFloat((hex >> 8) & 0xFF) / 255.0,
            blue: CGFloat(hex & 0xFF) / 255.0,
            alpha: alpha
        )
    }

    private static let lightStandard = EditorialRasterColors(
        canvas: uiColor(hex: 0xFAF9F6),
        surface: uiColor(hex: 0xFFFFFF),
        elevatedSurface: uiColor(hex: 0xFFFFFF),
        sidebarBackground: uiColor(hex: 0xF3F2EE),
        codeWell: uiColor(hex: 0xF2F1EC),
        codeHeader: uiColor(hex: 0xEAE9E3),
        ink: uiColor(hex: 0x16171B),
        secondaryInk: uiColor(hex: 0x575B66),
        mutedInk: uiColor(hex: 0x616672),
        codeInk: uiColor(hex: 0x16171B),
        codeMuted: uiColor(hex: 0x616773),
        inlineCodeInk: uiColor(hex: 0x1E3578),
        accent: uiColor(hex: 0x2B4ACB),
        keyword: uiColor(hex: 0x2B4ACB),
        typeName: uiColor(hex: 0x1F6A73),
        literal: uiColor(hex: 0x7D5A38),
        operatorColor: uiColor(hex: 0x475470),
        comment: uiColor(hex: 0x616773),
        hairline: uiColor(hex: 0x16171B, alpha: 0.09),
        structuralRule: uiColor(hex: 0x16171B, alpha: 0.18),
        pitfallBackground: uiColor(hex: 0xFCF5F4),
        pitfallAccent: uiColor(hex: 0xBE443D),
        jade: uiColor(hex: 0x1B7A5E),
        tintedSelectionFill: uiColor(hex: 0xE9EEFC),
        tintedSelectionBorder: uiColor(hex: 0x2B4ACB, alpha: 0.28),
        tintedSelectionInk: uiColor(hex: 0x1F3BB3),
        cardTopHighlight: .clear,
        hoverSurface: uiColor(hex: 0xECEBE6)
    )

    private static let lightHighContrast = EditorialRasterColors(
        canvas: uiColor(hex: 0xFAF9F6),
        surface: uiColor(hex: 0xFFFFFF),
        elevatedSurface: uiColor(hex: 0xFFFFFF),
        sidebarBackground: uiColor(hex: 0xF3F2EE),
        codeWell: uiColor(hex: 0xF2F1EC),
        codeHeader: uiColor(hex: 0xEAE9E3),
        ink: uiColor(hex: 0x16171B),
        secondaryInk: uiColor(hex: 0x2D303A),
        mutedInk: uiColor(hex: 0x454954),
        codeInk: uiColor(hex: 0x16171B),
        codeMuted: uiColor(hex: 0x434854),
        inlineCodeInk: uiColor(hex: 0x15275E),
        accent: uiColor(hex: 0x1E38AD),
        keyword: uiColor(hex: 0x1E38AD),
        typeName: uiColor(hex: 0x155259),
        literal: uiColor(hex: 0x5F4226),
        operatorColor: uiColor(hex: 0x333E54),
        comment: uiColor(hex: 0x434854),
        hairline: uiColor(hex: 0x16171B, alpha: 0.25),
        structuralRule: uiColor(hex: 0x16171B, alpha: 0.42),
        pitfallBackground: uiColor(hex: 0xFCF5F4),
        pitfallAccent: uiColor(hex: 0x9B302A),
        jade: uiColor(hex: 0x115E47),
        tintedSelectionFill: uiColor(hex: 0xE0E7FA),
        tintedSelectionBorder: uiColor(hex: 0x2B4ACB, alpha: 0.48),
        tintedSelectionInk: uiColor(hex: 0x162C8F),
        cardTopHighlight: .clear,
        hoverSurface: uiColor(hex: 0xECEBE6)
    )

    private static let darkStandard = EditorialRasterColors(
        canvas: uiColor(hex: 0x0B0D12),
        surface: uiColor(hex: 0x171C28),
        elevatedSurface: uiColor(hex: 0x171C28),
        sidebarBackground: uiColor(hex: 0x0F131B),
        codeWell: uiColor(hex: 0x11151E),
        codeHeader: uiColor(hex: 0x151A25),
        ink: uiColor(hex: 0xECEDF0),
        secondaryInk: uiColor(hex: 0x98A0B0),
        mutedInk: uiColor(hex: 0x848C9E),
        codeInk: uiColor(hex: 0xE6EAF2),
        codeMuted: uiColor(hex: 0x7D8699),
        inlineCodeInk: uiColor(hex: 0xB8CCF8),
        accent: uiColor(hex: 0x7C9BFF),
        keyword: uiColor(hex: 0x8FA8FF),
        typeName: uiColor(hex: 0x7CC4CF),
        literal: uiColor(hex: 0xCFAF82),
        operatorColor: uiColor(hex: 0x9AA8C7),
        comment: uiColor(hex: 0x7D8699),
        hairline: uiColor(hex: 0xECEDF0, alpha: 0.09),
        structuralRule: uiColor(hex: 0xECEDF0, alpha: 0.17),
        pitfallBackground: uiColor(hex: 0x1F161A),
        pitfallAccent: uiColor(hex: 0xE37079),
        jade: uiColor(hex: 0x3DC295),
        tintedSelectionFill: uiColor(hex: 0x1D2742),
        tintedSelectionBorder: uiColor(hex: 0x8FA8FF, alpha: 0.34),
        tintedSelectionInk: uiColor(hex: 0xB8CAFF),
        cardTopHighlight: UIColor.white.withAlphaComponent(0.065),
        hoverSurface: uiColor(hex: 0x1D2332)
    )

    private static let darkHighContrast = EditorialRasterColors(
        canvas: uiColor(hex: 0x0B0D12),
        surface: uiColor(hex: 0x171C28),
        elevatedSurface: uiColor(hex: 0x171C28),
        sidebarBackground: uiColor(hex: 0x0F131B),
        codeWell: uiColor(hex: 0x11151E),
        codeHeader: uiColor(hex: 0x151A25),
        ink: uiColor(hex: 0xECEDF0),
        secondaryInk: uiColor(hex: 0xD2D8E3),
        mutedInk: uiColor(hex: 0xB0B8C9),
        codeInk: uiColor(hex: 0xE6EAF2),
        codeMuted: uiColor(hex: 0xA7B0C2),
        inlineCodeInk: uiColor(hex: 0xD4E2FF),
        accent: uiColor(hex: 0xA4BCFF),
        keyword: uiColor(hex: 0xA8BEFF),
        typeName: uiColor(hex: 0x9CD7E0),
        literal: uiColor(hex: 0xE3C79E),
        operatorColor: uiColor(hex: 0xBAC7E0),
        comment: uiColor(hex: 0xA7B0C2),
        hairline: uiColor(hex: 0xECEDF0, alpha: 0.26),
        structuralRule: uiColor(hex: 0xECEDF0, alpha: 0.42),
        pitfallBackground: uiColor(hex: 0x1F161A),
        pitfallAccent: uiColor(hex: 0xF59CA3),
        jade: uiColor(hex: 0x69DCB4),
        tintedSelectionFill: uiColor(hex: 0x253359),
        tintedSelectionBorder: uiColor(hex: 0x8FA8FF, alpha: 0.56),
        tintedSelectionInk: uiColor(hex: 0xD6E2FF),
        cardTopHighlight: UIColor.white.withAlphaComponent(0.11),
        hoverSurface: uiColor(hex: 0x1D2332)
    )

    public static func resolve(isDark: Bool, isHighContrast: Bool) -> EditorialRasterColors {
        switch (isDark, isHighContrast) {
        case (false, false): return lightStandard
        case (false, true): return lightHighContrast
        case (true, false): return darkStandard
        case (true, true): return darkHighContrast
        }
    }
}

// MARK: - Color Hex & RGBA Helpers

public extension Color {
    /// Initializes a `Color` from a hex string such as `#F4EFE6`, `2B4ACB`, or `#2B4ACBAA`.
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)

        let r, g, b, a: Double
        switch cleaned.count {
        case 6:
            r = Double((value >> 16) & 0xFF) / 255.0
            g = Double((value >> 8) & 0xFF) / 255.0
            b = Double(value & 0xFF) / 255.0
            a = 1.0
        case 8:
            r = Double((value >> 24) & 0xFF) / 255.0
            g = Double((value >> 16) & 0xFF) / 255.0
            b = Double((value >> 8) & 0xFF) / 255.0
            a = Double(value & 0xFF) / 255.0
        case 3:
            r = Double(((value >> 8) & 0xF) * 17) / 255.0
            g = Double(((value >> 4) & 0xF) * 17) / 255.0
            b = Double((value & 0xF) * 17) / 255.0
            a = 1.0
        default:
            r = 0.5
            g = 0.5
            b = 0.5
            a = 1.0
        }

        self.init(.sRGB, red: r, green: g, blue: b, opacity: a)
    }

    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }

    /// Converts a `Color` into sRGB `StudioRGBA` for Metal shader uniforms.
    var studioRGBA: StudioRGBA {
        let uiColor = UIColor(self)
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 1
        if uiColor.getRed(&r, green: &g, blue: &b, alpha: &a) {
            return StudioRGBA(r: Float(r), g: Float(g), b: Float(b), a: Float(a))
        }
        var white: CGFloat = 0.5
        if uiColor.getWhite(&white, alpha: &a) {
            return StudioRGBA(r: Float(white), g: Float(white), b: Float(white), a: Float(a))
        }
        return StudioRGBA(r: 0.17, g: 0.29, b: 0.80, a: 1.0)
    }
}

// MARK: - Environment Keys (iPadOS 17.0+)

private struct EditorialPaletteKey: EnvironmentKey {
    static let defaultValue: EditorialPalette = .light
}

private struct StudioFontScaleKey: EnvironmentKey {
    static let defaultValue: ReaderFontScale = .standard
}

private struct CompactSidebarSheetKey: EnvironmentKey {
    static let defaultValue: Bool = false
}

private struct DismissCompactDirectorySheetKey: EnvironmentKey {
    static let defaultValue: (() -> Void)? = nil
}

public extension EnvironmentValues {
    var editorialPalette: EditorialPalette {
        get { self[EditorialPaletteKey.self] }
        set { self[EditorialPaletteKey.self] = newValue }
    }

    /// Global app-wide typography scale (`小 / 标准 / 偏大 / 大 / 特大`) injected at root and observed by every module.
    var studioFontScale: ReaderFontScale {
        get { self[StudioFontScaleKey.self] }
        set { self[StudioFontScaleKey.self] = newValue }
    }

    /// `true` when a workspace sidebar is hosted inside a compact iPhone directory sheet.
    var isCompactSidebarSheet: Bool {
        get { self[CompactSidebarSheetKey.self] }
        set { self[CompactSidebarSheetKey.self] = newValue }
    }

    /// Optional closure injected by compact directory sheets so selecting a row dismisses the sheet cleanly.
    var dismissCompactDirectorySheet: (() -> Void)? {
        get { self[DismissCompactDirectorySheetKey.self] }
        set { self[DismissCompactDirectorySheetKey.self] = newValue }
    }
}

public extension View {
    func editorialPalette(_ palette: EditorialPalette) -> some View {
        environment(\.editorialPalette, palette)
    }

    func studioFontScale(_ scale: ReaderFontScale) -> some View {
        environment(\.studioFontScale, scale)
    }

    func isCompactSidebarSheet(_ isSheet: Bool) -> some View {
        environment(\.isCompactSidebarSheet, isSheet)
    }

    func dismissCompactDirectorySheet(_ action: (() -> Void)?) -> some View {
        environment(\.dismissCompactDirectorySheet, action)
    }
}

// MARK: - Calibrated Apple Design Award Motion Language (Reduce-Motion Aware)

public enum EditorialMotion {
    /// Tactile spring compression for buttons, chips, swatches, and sidebar rows.
    public static let tactilePress: Animation = .spring(response: 0.24, dampingFraction: 0.72)

    /// Fluid gliding spring for pure-GPU segmented thumbs, mode capsules, and filter strips.
    public static let segmentedGlide: Animation = .spring(response: 0.34, dampingFraction: 0.82)

    /// Silky weighted spring choreography for collapsible disclosures, hints, and media drawers.
    public static let disclosure: Animation = .spring(response: 0.40, dampingFraction: 0.86)

    /// Weighted physical 3D book-flip spring for matte concept flashcards.
    public static let cardFlip: Animation = .spring(response: 0.54, dampingFraction: 0.82)

    /// Physical deck promotion spring as peeking cards rise and settle into the top slot.
    public static let deckPromote: Animation = .spring(response: 0.42, dampingFraction: 0.80)

    /// Cohesive morph spring for workspace crossfades, inspector specimen swaps, and swatch selections.
    public static let heroMorph: Animation = .spring(response: 0.38, dampingFraction: 0.84)

    /// Lively spring tuned for Raycast-style bottom HUD toasts.
    public static let hudPop: Animation = .spring(response: 0.36, dampingFraction: 0.78)

    /// Crisp spring for selection highlights, tabs, chips, and step transitions.
    public static let snappy: Animation = .spring(response: 0.28, dampingFraction: 0.84)

    /// Fluid editorial spring for panels, cards, and graph focus transitions.
    public static let smooth: Animation = heroMorph

    /// Backwards-compatible alias for `cardFlip`.
    public static let flip: Animation = cardFlip

    /// Subtle fast ease for micro-opacity transitions.
    public static let quick: Animation = .easeOut(duration: 0.15)

    /// Backwards-compatible alias for `hudPop`.
    public static let hud: Animation = hudPop

    /// Gentle horizontal spring curve paired with `EditorialShakeEffect`.
    public static let gentleShake: Animation = .spring(response: 0.34, dampingFraction: 0.42)

    /// Returns `animation` unless Reduce Motion is enabled.
    public static func resolve(_ animation: Animation, reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : animation
    }

    /// Executes `body` inside `withAnimation(animation)` unless Reduce Motion is enabled.
    public static func perform(_ animation: Animation, reduceMotion: Bool, _ body: () -> Void) {
        if reduceMotion {
            body()
        } else {
            withAnimation(animation, body)
        }
    }
}

// MARK: - Non-Blocking GPU IOSurface Snapshot Cross-Dissolve (120Hz A10X-Grade Theme & Font Switch)

/// Captures the currently presented GPU IOSurface in `< 1ms` (`snapshotView(afterScreenUpdates: false)`),
/// commits UIKit `overrideUserInterfaceStyle` + SwiftUI state atomically behind the opaque snapshot,
/// and after `CA::Transaction::commit()` lands on the next display frame, fades ONLY `snapshot.alpha`
/// `1 -> 0` on the GPU with zero SwiftUI diffing per frame and zero blocking offscreen window rasterization.
@MainActor
public enum StudioWindowTransition {
    private final class NextFrameTrigger: NSObject {
        private var displayLink: CADisplayLink?
        private var callback: (() -> Void)?

        func schedule(_ block: @escaping () -> Void) {
            cancel()
            callback = block
            let link = CADisplayLink(target: self, selector: #selector(handleTick))
            link.add(to: .main, forMode: .common)
            displayLink = link
        }

        func cancel() {
            displayLink?.invalidate()
            displayLink = nil
            callback = nil
        }

        @objc private func handleTick() {
            let block = callback
            cancel()
            block?()
        }
    }

    private static weak var activeOverlay: UIView?
    private static var activeTrigger: NextFrameTrigger?
    private static var transitionGeneration: UInt64 = 0

    public static func crossDissolve(
        duration: TimeInterval,
        reduceMotion: Bool,
        overrideUserInterfaceStyle: UIUserInterfaceStyle? = nil,
        commit: @escaping @MainActor () -> Void
    ) {
        transitionGeneration &+= 1
        let generation = transitionGeneration

        activeTrigger?.cancel()
        activeTrigger = nil

        let commitAtomically: @MainActor (UIWindow?) -> Void = { window in
            UIView.performWithoutAnimation {
                if let style = overrideUserInterfaceStyle, let window {
                    window.overrideUserInterfaceStyle = style
                }
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    commit()
                }
            }
        }

        let foregroundWindows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive || $0.activationState == .foregroundInactive }
            .flatMap(\.windows)
            .filter { !$0.isHidden && $0.alpha > 0 }

        guard let keyWindow = foregroundWindows.first(where: \.isKeyWindow) ?? foregroundWindows.first else {
            commitAtomically(nil)
            return
        }

        guard !reduceMotion, duration > 0 else {
            if let previous = activeOverlay {
                previous.layer.removeAllAnimations()
                previous.removeFromSuperview()
                activeOverlay = nil
            }
            commitAtomically(keyWindow)
            return
        }

        // Capture the already-composited GPU IOSurface (< 1ms) BEFORE detaching any in-flight overlay
        // so rapid double-taps blend smoothly from the current visible state with zero pop.
        let snapshot = keyWindow.snapshotView(afterScreenUpdates: false)

        if let previous = activeOverlay {
            previous.layer.removeAllAnimations()
            previous.removeFromSuperview()
            activeOverlay = nil
        }

        guard let snapshot else {
            commitAtomically(keyWindow)
            return
        }

        snapshot.frame = keyWindow.bounds
        snapshot.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        snapshot.isUserInteractionEnabled = false
        snapshot.accessibilityElementsHidden = true
        keyWindow.addSubview(snapshot)
        activeOverlay = snapshot

        commitAtomically(keyWindow)

        let trigger = NextFrameTrigger()
        activeTrigger = trigger
        trigger.schedule {
            MainActor.assumeIsolated {
                guard transitionGeneration == generation, snapshot.superview != nil else {
                    snapshot.removeFromSuperview()
                    if activeOverlay === snapshot { activeOverlay = nil }
                    return
                }
                activeTrigger = nil
                UIView.animate(
                    withDuration: duration,
                    delay: 0,
                    options: [.curveEaseOut, .allowUserInteraction, .beginFromCurrentState]
                ) {
                    snapshot.alpha = 0.0
                } completion: { _ in
                    snapshot.removeFromSuperview()
                    if activeOverlay === snapshot {
                        activeOverlay = nil
                    }
                }
            }
        }
    }
}

// MARK: - Curated Monograph Typography (Dynamic Type Semantic Fonts)

public enum EditorialFonts {
    /// Sculptural oversized numeral for monograph chapter openers & pattern indices.
    public static let monographNumeral: Font = .system(size: 72, weight: .light, design: .serif).monospacedDigit()

    /// Chapter opener display title — scales with Dynamic Type `.largeTitle`.
    public static let displayTitle: Font = .system(.largeTitle, design: .serif).weight(.semibold)

    /// Primary page title — scales with Dynamic Type `.title`.
    public static let chapterTitle: Font = .system(.title, design: .serif).weight(.semibold)

    /// Section heading — scales with Dynamic Type `.title2`.
    public static let sectionHeading: Font = .system(.title2, design: .serif).weight(.semibold)

    /// Secondary heading / breakout plate title — scales with Dynamic Type `.title3`.
    public static let subheading: Font = .system(.title3, design: .default).weight(.semibold)

    /// Editorial card or callout title — scales with Dynamic Type `.headline`.
    public static let cardTitle: Font = .system(.headline, design: .default)

    /// Lead paragraph / epigraph — scales with Dynamic Type `.title3`.
    public static let leadProse: Font = .system(.title3, design: .default)

    /// Primary body prose — scales with Dynamic Type `.body`.
    public static let bodyProse: Font = .system(.body, design: .default)

    /// Supporting annotations and captions — scales with Dynamic Type `.subheadline`.
    public static let captionProse: Font = .system(.subheadline, design: .default)

    /// Metadata and footnotes — scales with Dynamic Type `.footnote`.
    public static let footnote: Font = .system(.footnote, design: .default)

    /// Code plates and blocks — scales with Dynamic Type `.callout`.
    public static let codeBody: Font = .system(.callout, design: .monospaced)

    /// Inline signatures and derivation expressions — scales with Dynamic Type `.subheadline`.
    public static let codeInline: Font = .system(.subheadline, design: .monospaced)

    /// Small monospace labels and tags — scales with Dynamic Type `.caption`.
    public static let codeCaption: Font = .system(.caption, design: .monospaced)

    /// Tabular monospace numerals for chapter numbers and step indices.
    public static let monoNumeral: Font = .system(.caption, design: .monospaced).monospacedDigit()

    /// Compact monospace pill badge.
    public static let monoBadge: Font = .system(.caption2, design: .monospaced).weight(.medium)

    // MARK: Precomputed Per-Scale Lookup Tables (Zero 18-Branch Scans or Runtime Font Construction)

    private struct ScaledFontTable: Sendable {
        let displayTitle: Font
        let titleSerif: Font
        let headingSerif: Font
        let subheadDefault: Font
        let cardTitle: Font
        let lead: Font
        let body: Font
        let caption: Font
        let footnote: Font
        let codeBody: Font
        let codeInline: Font
        let codeCaption: Font
        let readerTitleSerif: Font
        let readerTitleDefault: Font
        let readerHeadingSerif: Font
        let readerHeadingDefault: Font
        let readerLeadSerif: Font
        let readerLeadDefault: Font
        let readerBodySerif: Font
        let readerBodyDefault: Font
        let readerCode: Font
        let lookup: [Font: Font]

        init(scale: ReaderFontScale) {
            let dt = EditorialFonts.scaled(32, weight: .semibold, design: .serif, scale: scale)
            let ts = EditorialFonts.scaled(28, weight: .semibold, design: .serif, scale: scale)
            let hs = EditorialFonts.scaled(22, weight: .semibold, design: .serif, scale: scale)
            let sd = EditorialFonts.scaled(18.5, weight: .semibold, design: .default, scale: scale)
            let ct = EditorialFonts.scaled(16.5, weight: .semibold, design: .default, scale: scale)
            let ld = EditorialFonts.scaled(18.5, weight: .regular, design: .default, scale: scale)
            let bd = EditorialFonts.scaled(16.5, weight: .regular, design: .default, scale: scale)
            let cp = EditorialFonts.scaled(14.5, weight: .regular, design: .default, scale: scale)
            let fn = EditorialFonts.scaled(13, weight: .regular, design: .default, scale: scale)
            let cb = EditorialFonts.scaledCode(14.5, weight: .regular, scale: scale)
            let ci = EditorialFonts.scaledCode(14, weight: .regular, scale: scale)
            let cc = EditorialFonts.scaledCode(12.5, weight: .regular, scale: scale)
            let c12 = EditorialFonts.scaled(12, weight: .regular, design: .default, scale: scale)
            let c11 = EditorialFonts.scaled(11, weight: .regular, design: .default, scale: scale)

            self.displayTitle = dt
            self.titleSerif = ts
            self.headingSerif = hs
            self.subheadDefault = sd
            self.cardTitle = ct
            self.lead = ld
            self.body = bd
            self.caption = cp
            self.footnote = fn
            self.codeBody = cb
            self.codeInline = ci
            self.codeCaption = cc

            self.readerTitleSerif = .system(size: round(34 * scale.scaleFactor), weight: .semibold, design: .serif)
            self.readerTitleDefault = .system(size: round(34 * scale.scaleFactor), weight: .semibold, design: .default)
            self.readerHeadingSerif = .system(size: round(22 * scale.scaleFactor), weight: .semibold, design: .serif)
            self.readerHeadingDefault = .system(size: round(22 * scale.scaleFactor), weight: .semibold, design: .default)
            self.readerLeadSerif = .system(size: round(18.5 * scale.scaleFactor), weight: .regular, design: .serif)
            self.readerLeadDefault = .system(size: round(18.5 * scale.scaleFactor), weight: .regular, design: .default)
            self.readerBodySerif = .system(size: scale.bodyPointSize, weight: .regular, design: .serif)
            self.readerBodyDefault = .system(size: scale.bodyPointSize, weight: .regular, design: .default)
            self.readerCode = .system(size: scale.codePointSize, weight: .regular, design: .monospaced)

            self.lookup = [
                EditorialFonts.displayTitle: dt,
                EditorialFonts.chapterTitle: ts,
                EditorialFonts.sectionHeading: hs,
                EditorialFonts.subheading: sd,
                EditorialFonts.cardTitle: ct,
                EditorialFonts.leadProse: ld,
                EditorialFonts.bodyProse: bd,
                Font.body: bd,
                EditorialFonts.captionProse: cp,
                Font.subheadline: cp,
                EditorialFonts.footnote: fn,
                Font.footnote: fn,
                Font.headline: ct,
                Font.title3: sd,
                Font.title2: hs,
                Font.title: ts,
                Font.caption: c12,
                Font.caption2: c11,
                EditorialFonts.codeBody: cb,
                EditorialFonts.codeInline: ci,
                EditorialFonts.codeCaption: cc
            ]
        }
    }

    private static let compactTable = ScaledFontTable(scale: .compact)
    private static let standardTable = ScaledFontTable(scale: .standard)
    private static let comfortableTable = ScaledFontTable(scale: .comfortable)
    private static let largeTable = ScaledFontTable(scale: .large)
    private static let extraLargeTable = ScaledFontTable(scale: .extraLarge)

    private static func table(for scale: ReaderFontScale) -> ScaledFontTable {
        switch scale {
        case .compact: return compactTable
        case .standard: return standardTable
        case .comfortable: return comfortableTable
        case .large: return largeTable
        case .extraLarge: return extraLargeTable
        }
    }

    // MARK: Global Scaled Studio Typography Helpers

    public static func scaled(
        _ baseSize: CGFloat,
        weight: Font.Weight = .regular,
        design: Font.Design = .default,
        scale: ReaderFontScale
    ) -> Font {
        .system(size: scale.scaledPoints(baseSize), weight: weight, design: design)
    }

    public static func scaled(
        _ baseSize: CGFloat,
        weight: Font.Weight = .regular,
        design: Font.Design = .default,
        scale: ReaderFontScale,
        dynamicTypeSize: DynamicTypeSize
    ) -> Font {
        .system(size: scale.scaledPoints(baseSize, dynamicTypeSize: dynamicTypeSize), weight: weight, design: design)
    }

    public static func scaledCode(
        _ baseSize: CGFloat,
        weight: Font.Weight = .regular,
        scale: ReaderFontScale
    ) -> Font {
        .system(size: scale.scaledCodePoints(baseSize), weight: weight, design: .monospaced)
    }

    public static func scaledCode(
        _ baseSize: CGFloat,
        weight: Font.Weight = .regular,
        scale: ReaderFontScale,
        dynamicTypeSize: DynamicTypeSize
    ) -> Font {
        .system(size: scale.scaledCodePoints(baseSize, dynamicTypeSize: dynamicTypeSize), weight: weight, design: .monospaced)
    }

    /// Clamped `UIFontMetrics` scale factor for UIKit views respecting Accessibility Dynamic Type.
    public static func uiFontMetricMultiplier(
        for traitCollection: UITraitCollection? = nil,
        maxMultiplier: CGFloat = 1.36
    ) -> CGFloat {
        let category = traitCollection?.preferredContentSizeCategory ?? .large
        return ReaderFontScale.dynamicTypeMultiplier(for: category, maxMultiplier: maxMultiplier)
    }

    public static func scaledTitle(_ scale: ReaderFontScale, design: Font.Design = .serif) -> Font {
        design == .serif ? table(for: scale).titleSerif : scaled(28, weight: .semibold, design: design, scale: scale)
    }

    public static func scaledHeading(_ scale: ReaderFontScale, design: Font.Design = .serif) -> Font {
        design == .serif ? table(for: scale).headingSerif : scaled(22, weight: .semibold, design: design, scale: scale)
    }

    public static func scaledSubhead(_ scale: ReaderFontScale, design: Font.Design = .default) -> Font {
        design == .default ? table(for: scale).subheadDefault : scaled(18.5, weight: .semibold, design: design, scale: scale)
    }

    public static func scaledCardTitle(_ scale: ReaderFontScale) -> Font {
        table(for: scale).cardTitle
    }

    public static func scaledLead(_ scale: ReaderFontScale) -> Font {
        table(for: scale).lead
    }

    public static func scaledBody(_ scale: ReaderFontScale) -> Font {
        table(for: scale).body
    }

    public static func scaledCaption(_ scale: ReaderFontScale) -> Font {
        table(for: scale).caption
    }

    public static func scaledFootnote(_ scale: ReaderFontScale) -> Font {
        table(for: scale).footnote
    }

    public static func scaledCodeBody(_ scale: ReaderFontScale) -> Font {
        table(for: scale).codeBody
    }

    public static func scaledCodeInline(_ scale: ReaderFontScale) -> Font {
        table(for: scale).codeInline
    }

    public static func scaledCodeCaption(_ scale: ReaderFontScale) -> Font {
        table(for: scale).codeCaption
    }

    /// O(1) lookup mapping standard static `EditorialFonts` / SwiftUI text-style tokens to their
    /// precomputed `studioFontScale`-aware equivalents while leaving already-scaled custom fonts untouched.
    public static func resolveScaled(_ font: Font, scale: ReaderFontScale) -> Font {
        table(for: scale).lookup[font] ?? font
    }

    // MARK: Curated Reader Typography Helpers (Single Harmonious Pairing)

    public static func readerTitle(scale: ReaderFontScale, useSerif: Bool = true) -> Font {
        let t = table(for: scale)
        return useSerif ? t.readerTitleSerif : t.readerTitleDefault
    }

    public static func readerHeading(scale: ReaderFontScale, useSerif: Bool = true) -> Font {
        let t = table(for: scale)
        return useSerif ? t.readerHeadingSerif : t.readerHeadingDefault
    }

    public static func readerLead(scale: ReaderFontScale, useSerif: Bool = false) -> Font {
        let t = table(for: scale)
        return useSerif ? t.readerLeadSerif : t.readerLeadDefault
    }

    public static func readerBody(scale: ReaderFontScale, useSerif: Bool = false) -> Font {
        let t = table(for: scale)
        return useSerif ? t.readerBodySerif : t.readerBodyDefault
    }

    public static func readerCode(scale: ReaderFontScale) -> Font {
        table(for: scale).readerCode
    }

    /// Resolves weight respecting iPadOS Bold Text accessibility preference.
    public static func weight(
        for legibilityWeight: LegibilityWeight?,
        regular: Font.Weight = .regular,
        bold: Font.Weight = .semibold
    ) -> Font.Weight {
        legibilityWeight == .bold ? bold : regular
    }
}

// MARK: - Concentric Studio Radius Scale (Strictly 5 Canonical Tokens)

public enum StudioRadius {
    public static let xs: CGFloat = 6      // inline badges, code pills, micro chips
    public static let sm: CGFloat = 10     // sidebar rows, nested buttons, input wells (14 - 4 concentric)
    public static let md: CGFloat = 14     // cards, code plates, callouts, popovers
    public static let lg: CGFloat = 18     // hero stages, modal sheets, major panels
    public static let pill: CGFloat = 999  // full-capsule actions & filter chips
}

// MARK: - Studio Layout Metrics

public enum EditorialMetrics {
    /// Focused monograph reading measure (~66ch).
    public static let proseFocusedWidth: CGFloat = 680

    /// Spacious reading measure (~74ch).
    public static let proseSpaciousWidth: CGFloat = 740

    /// Default reading measure.
    public static let proseMaxWidth: CGFloat = 710

    /// Breakout plate maximum width for reduction steppers and wide contrasts.
    public static let breakoutMaxWidth: CGFloat = 940

    /// Automatically adapts the reading measure to viewport width (eliminates manual width switches).
    public static func adaptiveReadingWidth(for viewportWidth: CGFloat) -> CGFloat {
        if viewportWidth >= 1040 {
            return 740
        } else if viewportWidth >= 820 {
            return 700
        } else {
            return min(max(viewportWidth - 48, 320), 660)
        }
    }

    /// Unified native NavigationSplitView sidebar ideal width across all 5 modules.
    public static let sidebarMinWidth: CGFloat = 272
    public static let sidebarIdealWidth: CGFloat = 296
    public static let sidebarMaxWidth: CGFloat = 340

    /// Corner radius for sculptural plates and code wells.
    public static let plateCornerRadius: CGFloat = StudioRadius.md

    /// Corner radius for unified sidebar rows.
    public static let sidebarRowCornerRadius: CGFloat = StudioRadius.sm

    /// Corner radius for badges and tactile chips.
    public static let chipCornerRadius: CGFloat = StudioRadius.xs

    /// Minimum HIG touch target size.
    public static let minTapTarget: CGFloat = 44
}

// MARK: - Native Apple Studio Button Styles

/// Zero-`@Environment` 120fps sidebar row press style shared across all 5 studio sidebars (including Reader).
public struct StudioSidebarRowButtonStyle: ButtonStyle {
    public let reduceMotion: Bool

    public init(reduceMotion: Bool = false) {
        self.reduceMotion = reduceMotion
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(reduceMotion ? 1.0 : (configuration.isPressed ? 0.985 : 1.0))
            .opacity(configuration.isPressed ? 0.92 : 1.0)
            .animation(
                reduceMotion ? nil : .spring(response: 0.18, dampingFraction: 0.82),
                value: configuration.isPressed
            )
    }
}

/// Zero-`@Environment` 120fps scroll-safe tactile press detent for Reader & high-density buttons.
public struct StudioLiteTactileButtonStyle: ButtonStyle {
    public let reduceMotion: Bool
    public let pressedScale: CGFloat
    public let pressedOpacity: Double

    public init(
        reduceMotion: Bool = false,
        pressedScale: CGFloat = 0.96,
        pressedOpacity: Double = 0.88
    ) {
        self.reduceMotion = reduceMotion
        self.pressedScale = pressedScale
        self.pressedOpacity = pressedOpacity
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(reduceMotion ? 1.0 : (configuration.isPressed ? pressedScale : 1.0))
            .opacity(configuration.isPressed ? pressedOpacity : 1.0)
            .animation(
                EditorialMotion.resolve(EditorialMotion.tactilePress, reduceMotion: reduceMotion),
                value: configuration.isPressed
            )
    }
}

/// Reusable GPU-composited tactile spring press style (zero layout shift, Reduce-Motion aware).
public struct StudioTactileButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public var pressedScale: CGFloat
    public var pressedOpacity: Double

    public init(pressedScale: CGFloat = 0.97, pressedOpacity: Double = 0.86) {
        self.pressedScale = pressedScale
        self.pressedOpacity = pressedOpacity
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(reduceMotion ? 1.0 : (configuration.isPressed ? pressedScale : 1.0))
            .opacity(configuration.isPressed ? pressedOpacity : 1.0)
            .animation(
                EditorialMotion.resolve(EditorialMotion.tactilePress, reduceMotion: reduceMotion),
                value: configuration.isPressed
            )
    }
}

public struct EditorialPrimaryButtonStyle: ButtonStyle {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    public var compact: Bool

    public init(compact: Bool = false) {
        self.compact = compact
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(compact ? EditorialFonts.captionProse : EditorialFonts.bodyProse)
            .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold))
            .foregroundStyle(palette.accentForeground)
            .lineLimit(1)
            .padding(.horizontal, compact ? 14 : 20)
            .padding(.vertical, compact ? 8 : 10)
            .frame(minHeight: compact ? 36 : EditorialMetrics.minTapTarget)
            .background(
                Capsule()
                    .fill(configuration.isPressed ? palette.accentDeep : palette.accent)
            )
            .scaleEffect(reduceMotion ? 1.0 : (configuration.isPressed ? 0.97 : 1.0))
            .opacity(configuration.isPressed ? 0.92 : 1.0)
            .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
            .hoverEffect(.highlight)
            .animation(
                EditorialMotion.resolve(EditorialMotion.tactilePress, reduceMotion: reduceMotion),
                value: configuration.isPressed
            )
    }
}

/// Tonal architectural secondary button (clean tactile capsule with >=44pt hit area and spring press feedback).
public struct EditorialOutlineButtonStyle: ButtonStyle {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    public var compact: Bool
    public var tint: Color?

    public init(compact: Bool = false, tint: Color? = nil) {
        self.compact = compact
        self.tint = tint
    }

    public func makeBody(configuration: Configuration) -> some View {
        let fg = tint ?? palette.ink
        let fillColor: Color = {
            if let tint {
                return tint.opacity(configuration.isPressed ? 0.20 : 0.11)
            }
            return configuration.isPressed ? palette.linen : palette.folio
        }()

        return configuration.label
            .font(compact ? EditorialFonts.captionProse : EditorialFonts.bodyProse)
            .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .bold))
            .foregroundStyle(fg)
            .lineLimit(1)
            .padding(.horizontal, compact ? 13 : 16)
            .padding(.vertical, compact ? 8 : 10)
            .frame(minHeight: compact ? 36 : EditorialMetrics.minTapTarget)
            .background(
                Capsule()
                    .fill(fillColor)
            )
            .overlay(
                Capsule()
                    .strokeBorder(
                        palette.isHighContrast ? (tint ?? palette.structuralRule) : palette.hairline,
                        lineWidth: palette.isHighContrast ? 1.25 : 0.5
                    )
            )
            .scaleEffect(reduceMotion ? 1.0 : (configuration.isPressed ? 0.97 : 1.0))
            .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
            .hoverEffect(.highlight)
            .animation(
                EditorialMotion.resolve(EditorialMotion.tactilePress, reduceMotion: reduceMotion),
                value: configuration.isPressed
            )
    }
}

public struct EditorialGhostButtonStyle: ButtonStyle {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    public var tint: Color?

    public init(tint: Color? = nil) {
        self.tint = tint
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(EditorialFonts.captionProse)
            .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .bold))
            .foregroundStyle(tint ?? palette.secondaryInk)
            .lineLimit(1)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(minHeight: 36)
            .background(
                Capsule()
                    .fill(configuration.isPressed ? palette.linen : Color.clear)
            )
            .scaleEffect(reduceMotion ? 1.0 : (configuration.isPressed ? 0.97 : 1.0))
            .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
            .hoverEffect(.highlight)
            .animation(
                EditorialMotion.resolve(EditorialMotion.tactilePress, reduceMotion: reduceMotion),
                value: configuration.isPressed
            )
    }
}
