import AVFoundation
import AVKit
import SwiftUI
import UIKit

// MARK: - Cached O(n) Theme-Invariant Inline Markdown Renderer (Zero Raw Backticks)

/// Thread-safe, two-tier cached O(n) inline Markdown parser supporting `` `inline code` `` and `**bold**`.
/// - Tier 1 (`tokenCache`): Parses raw markdown into `[InlineToken]` ONCE per string (independent of theme & font size).
/// - Tier 2 (`attributedCache`): Emits dynamic `UIColor`-backed adaptive `AttributedString` (theme-invariant across Light `柔白` & Dark `墨夜`!).
/// Intentionally leaves single `*` untouched so Haskell kind signatures (`* -> *`) and multiplication stay pristine.
public enum EditorialInlineMarkdown {
    private enum InlineToken: Sendable {
        case plain(String)
        case bold(String)
        case code(
            protectedText: String,
            isBold: Bool,
            needsLeadingHair: Bool,
            needsTrailingHair: Bool
        )
    }

    private struct CacheKey: Hashable, Sendable {
        let text: String
        let isHighContrast: Bool
        let codeSizeBucket: Int
        let showCodeBackground: Bool
    }

    private final class CacheBox: @unchecked Sendable {
        let lock = NSLock()
        var tokenEntries: [String: [InlineToken]] = [:]
        var attributedEntries: [CacheKey: AttributedString] = [:]
    }

    private static let cache = CacheBox()
    private static let maxTokenEntries = 2048
    private static let maxAttributedEntries = 2048

    /// Theme-invariant inline markdown renderer using dynamic `UIColor`-backed adaptive inline-code colors.
    /// Switching Light (`柔白`) ↔ Dark (`墨夜`) requires ZERO re-parsing and ZERO cache eviction.
    public static func attributedString(
        _ text: String,
        isHighContrast: Bool = false,
        codePointSize: CGFloat = 14.5,
        showCodeBackground: Bool = true
    ) -> AttributedString {
        guard !text.isEmpty else { return AttributedString("") }

        // Fast path: if text has neither backtick nor `**`, skip tokenization and cache overhead.
        if !text.contains("`") && !text.contains("**") {
            return AttributedString(text)
        }

        let key = CacheKey(
            text: text,
            isHighContrast: isHighContrast,
            codeSizeBucket: Int((codePointSize * 2).rounded()),
            showCodeBackground: showCodeBackground
        )

        cache.lock.lock()
        if let hit = cache.attributedEntries[key] {
            cache.lock.unlock()
            return hit
        }
        cache.lock.unlock()

        let tokens = cachedTokens(for: text)
        let built = assembleAttributed(
            tokens: tokens,
            isHighContrast: isHighContrast,
            inlineCodeInk: EditorialAdaptiveColors.inlineCodeInk(highContrast: isHighContrast),
            inlineCodeBackground: .clear,
            codePointSize: codePointSize,
            showCodeBackground: showCodeBackground
        )

        cache.lock.lock()
        if cache.attributedEntries.count >= maxAttributedEntries {
            cache.attributedEntries.removeAll(keepingCapacity: true)
        }
        cache.attributedEntries[key] = built
        cache.lock.unlock()

        return built
    }

    /// Backwards-compatible inline markdown renderer.
    /// When no custom color overrides are provided, routes straight to the dynamic Light/Dark theme-invariant cache.
    public static func render(
        _ text: String,
        palette: EditorialPalette,
        codePointSize: CGFloat = 14.5,
        showCodeBackground: Bool = true,
        inlineCodeInkOverride: Color? = nil,
        inlineCodeBackgroundOverride: Color? = nil
    ) -> AttributedString {
        guard !text.isEmpty else { return AttributedString("") }

        // Fast path: if text has neither backtick nor `**`, skip tokenization and cache overhead.
        if !text.contains("`") && !text.contains("**") {
            return AttributedString(text)
        }

        let hasCustomOverrides = inlineCodeInkOverride != nil
            || inlineCodeBackgroundOverride != nil
            || palette.inlineCodeBackground != .clear

        if !hasCustomOverrides {
            return attributedString(
                text,
                isHighContrast: palette.isHighContrast,
                codePointSize: codePointSize,
                showCodeBackground: showCodeBackground
            )
        }

        let tokens = cachedTokens(for: text)
        return assembleAttributed(
            tokens: tokens,
            isHighContrast: palette.isHighContrast,
            inlineCodeInk: inlineCodeInkOverride ?? palette.inlineCodeInk,
            inlineCodeBackground: inlineCodeBackgroundOverride ?? palette.inlineCodeBackground,
            codePointSize: codePointSize,
            showCodeBackground: showCodeBackground
        )
    }

    private static func cachedTokens(for input: String) -> [InlineToken] {
        cache.lock.lock()
        if let hit = cache.tokenEntries[input] {
            cache.lock.unlock()
            return hit
        }
        cache.lock.unlock()

        let parsed = tokenize(input)

        cache.lock.lock()
        if cache.tokenEntries.count >= maxTokenEntries {
            cache.tokenEntries.removeAll(keepingCapacity: true)
        }
        cache.tokenEntries[input] = parsed
        cache.lock.unlock()

        return parsed
    }

    private static func tokenize(_ input: String) -> [InlineToken] {
        let chars = Array(input)
        let n = chars.count
        var tokens: [InlineToken] = []
        tokens.reserveCapacity(8)
        var plainBuffer = ""
        var i = 0

        func flushPlain() {
            guard !plainBuffer.isEmpty else { return }
            tokens.append(.plain(plainBuffer))
            plainBuffer.removeAll(keepingCapacity: true)
        }

        func appendCodeToken(
            _ code: String,
            bold: Bool,
            prevChar: Character?,
            nextChar: Character?
        ) {
            // Prevent CoreText from splitting short no-space Haskell operators (e.g. `/=`, `!=`, `>>=`, `<*>`) across lines.
            let protectedCode: String
            if code.count >= 2 && code.count <= 6 && !code.contains(" ") {
                protectedCode = code.map(String.init).joined(separator: "\u{2060}")
            } else {
                protectedCode = code
            }
            tokens.append(
                .code(
                    protectedText: protectedCode,
                    isBold: bold,
                    needsLeadingHair: needsOpticalHairSpace(adjacentTo: prevChar, isLeading: true),
                    needsTrailingHair: needsOpticalHairSpace(adjacentTo: nextChar, isLeading: false)
                )
            )
        }

        while i < n {
            let c = chars[i]

            // Inline code span: supports CommonMark multi-backtick spans (`` ` ``, ``4 `elem` xs``)
            // and single-backtick spans containing Haskell infix operators (`92 `div` 10`, `tx1 `orElse` tx2`).
            if c == "`" {
                if let span = parseCodeSpan(in: chars, from: i, limit: n) {
                    let prevChar = i > 0 ? chars[i - 1] : nil
                    let nextChar = span.nextIndex < n ? chars[span.nextIndex] : nil
                    flushPlain()
                    appendCodeToken(span.code, bold: false, prevChar: prevChar, nextChar: nextChar)
                    i = span.nextIndex
                    continue
                }
            }

            // Bold span: **...** (supports nested `code` inside bold)
            if c == "*", i + 1 < n, chars[i + 1] == "*" {
                var j = i + 2
                var foundClose = false
                while j + 1 < n {
                    if chars[j] == "*" && chars[j + 1] == "*" {
                        foundClose = true
                        break
                    }
                    j += 1
                }
                if foundClose && j > i + 2 {
                    flushPlain()
                    var k = i + 2
                    var boldPlain = ""
                    while k < j {
                        if chars[k] == "`", let span = parseCodeSpan(in: chars, from: k, limit: j) {
                            let prevChar: Character? = k > i + 2 ? chars[k - 1] : (i > 0 ? chars[i - 1] : nil)
                            let nextChar: Character? = span.nextIndex < j
                                ? chars[span.nextIndex]
                                : (j + 2 < n ? chars[j + 2] : nil)
                            if !boldPlain.isEmpty {
                                tokens.append(.bold(boldPlain))
                                boldPlain.removeAll(keepingCapacity: true)
                            }
                            appendCodeToken(span.code, bold: true, prevChar: prevChar, nextChar: nextChar)
                            k = span.nextIndex
                            continue
                        }
                        boldPlain.append(chars[k])
                        k += 1
                    }
                    if !boldPlain.isEmpty {
                        tokens.append(.bold(boldPlain))
                    }
                    i = j + 2
                    continue
                }
            }

            plainBuffer.append(c)
            i += 1
        }

        flushPlain()
        return tokens
    }

    private static func assembleAttributed(
        tokens: [InlineToken],
        isHighContrast: Bool,
        inlineCodeInk: Color,
        inlineCodeBackground: Color,
        codePointSize: CGFloat,
        showCodeBackground: Bool
    ) -> AttributedString {
        var result = AttributedString()
        let usesBackground = showCodeBackground && inlineCodeBackground != .clear
        let regularCodeFont = Font.system(
            size: codePointSize,
            weight: isHighContrast ? .semibold : .medium,
            design: .monospaced
        )
        let boldCodeFont = Font.system(
            size: codePointSize,
            weight: .semibold,
            design: .monospaced
        )

        for token in tokens {
            switch token {
            case .plain(let text):
                result.append(AttributedString(text))
            case .bold(let text):
                var run = AttributedString(text)
                run.inlinePresentationIntent = .stronglyEmphasized
                result.append(run)
            case .code(let protectedText, let isBold, let needsLeadingHair, let needsTrailingHair):
                // Stripe Press / Apple Swift Book fine-press inline code:
                // Crisp monospaced ink with optical hair-space breathing against adjacent CJK/prose characters.
                let leadingHair = usesBackground || needsLeadingHair
                let trailingHair = usesBackground || needsTrailingHair
                let prefix = leadingHair ? "\u{200A}\u{2060}" : ""
                let suffix = trailingHair ? "\u{2060}\u{200A}" : ""
                var run = AttributedString("\(prefix)\(protectedText)\(suffix)")
                run.font = isBold ? boldCodeFont : regularCodeFont
                run.foregroundColor = inlineCodeInk
                if usesBackground {
                    run.backgroundColor = inlineCodeBackground
                }
                result.append(run)
            }
        }
        return result
    }

    private static func parseCodeSpan(
        in chars: [Character],
        from start: Int,
        limit: Int
    ) -> (code: String, nextIndex: Int)? {
        guard start < limit, chars[start] == "`" else { return nil }

        var ticks = 0
        while start + ticks < limit && chars[start + ticks] == "`" {
            ticks += 1
        }
        let bodyStart = start + ticks

        // CommonMark multi-backtick code span (`N >= 2` ticks match exact `N` closing ticks)
        if ticks >= 2 {
            var j = bodyStart
            while j < limit {
                if chars[j] == "`" {
                    var run = 0
                    while j + run < limit && chars[j + run] == "`" {
                        run += 1
                    }
                    if run == ticks {
                        var raw = String(chars[bodyStart..<j])
                        if raw.count >= 2 && raw.first == " " && raw.last == " " && raw.contains(where: { $0 != " " }) {
                            raw.removeFirst()
                            raw.removeLast()
                        }
                        guard !raw.isEmpty else { return nil }
                        return (raw, j + ticks)
                    }
                    j += run
                    continue
                }
                j += 1
            }
            return nil
        }

        // Single-backtick span with embedded Haskell infix backtick awareness (e.g. `92 `div` 10`)
        var j = bodyStart
        while j < limit {
            if chars[j] == "`" {
                if j > bodyStart && chars[j - 1] == " " {
                    let opStart = j + 1
                    if opStart < limit && isHaskellIdentStart(chars[opStart]) {
                        var k = opStart + 1
                        while k < limit && isHaskellIdentContinue(chars[k]) {
                            k += 1
                        }
                        if k < limit && chars[k] == "`" && (k + 1) < limit && chars[k + 1] == " " {
                            var look = k + 2
                            var hasLaterCloser = false
                            while look < limit && !isInlineSpanBarrier(chars[look]) {
                                if chars[look] == "`" {
                                    hasLaterCloser = true
                                    break
                                }
                                look += 1
                            }
                            if hasLaterCloser {
                                j = k + 2
                                continue
                            }
                        }
                    }
                }
                guard j > bodyStart else { return nil }
                return (String(chars[bodyStart..<j]), j + 1)
            }
            j += 1
        }

        return nil
    }

    private static func isHaskellIdentStart(_ c: Character) -> Bool {
        guard c.unicodeScalars.count == 1, let scalar = c.unicodeScalars.first else { return false }
        return (scalar >= "a" && scalar <= "z") || (scalar >= "A" && scalar <= "Z") || scalar == "_"
    }

    private static func isHaskellIdentContinue(_ c: Character) -> Bool {
        guard c.unicodeScalars.count == 1, let scalar = c.unicodeScalars.first else { return false }
        return isHaskellIdentStart(c) || (scalar >= "0" && scalar <= "9") || scalar == "'"
    }

    private static func isInlineSpanBarrier(_ c: Character) -> Bool {
        if c == "\n" || c == "\r" { return true }
        guard let scalar = c.unicodeScalars.first else { return false }
        let v = scalar.value
        if (0x4E00...0x9FFF).contains(v) || (0x3000...0x303F).contains(v) || (0xFF00...0xFFEF).contains(v) {
            return true
        }
        return c == "“" || c == "”" || c == "‘" || c == "’"
    }

    /// Returns true when a fine-press hair space (`\u{200A}`) improves optical separation between
    /// inline monospaced code and adjacent CJK/prose characters without adding awkward gaps beside punctuation.
    private static func needsOpticalHairSpace(adjacentTo char: Character?, isLeading: Bool) -> Bool {
        guard let c = char else { return false }
        if c.isWhitespace || c.isNewline { return false }
        if isLeading {
            switch c {
            case "(", "[", "{", "（", "「", "『", "【", "《", "“", "‘", "、", "，", "。", "：", "；", "·", "/", "-":
                return false
            default:
                return true
            }
        } else {
            switch c {
            case ")", "]", "}", "）", "」", "』", "】", "》", "”", "’", "、", "，", "。", "：", "；", "？", "！", ",", ".", ":", ";", "?", "!", "·", "/":
                return false
            default:
                return true
            }
        }
    }
}

/// Drop-in SwiftUI text component that renders `` `inline code` `` and `**bold**` cleanly with O(n) caching
/// and automatic `@Environment(\.studioFontScale)` typography scaling.
public struct EditorialInlineText: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    public let text: String
    public var font: Font
    public var color: Color?
    public var codePointSize: CGFloat
    public var lineSpacing: CGFloat
    public var lineLimit: Int?
    public var alignment: TextAlignment
    public var showCodeBackground: Bool
    public var scalesWithEnvironment: Bool
    public var inlineCodeInk: Color?
    public var inlineCodeBackground: Color?

    public init(
        _ text: String,
        font: Font = EditorialFonts.bodyProse,
        color: Color? = nil,
        codePointSize: CGFloat = 14.5,
        lineSpacing: CGFloat = 4,
        lineLimit: Int? = nil,
        alignment: TextAlignment = .leading,
        showCodeBackground: Bool = true,
        scalesWithEnvironment: Bool = true,
        inlineCodeInk: Color? = nil,
        inlineCodeBackground: Color? = nil
    ) {
        self.text = text
        self.font = font
        self.color = color
        self.codePointSize = codePointSize
        self.lineSpacing = lineSpacing
        self.lineLimit = lineLimit
        self.alignment = alignment
        self.showCodeBackground = showCodeBackground
        self.scalesWithEnvironment = scalesWithEnvironment
        self.inlineCodeInk = inlineCodeInk
        self.inlineCodeBackground = inlineCodeBackground
    }

    public var body: some View {
        let resolvedFont = scalesWithEnvironment
            ? EditorialFonts.resolveScaled(font, scale: fontScale)
            : font
        let resolvedCodeSize = scalesWithEnvironment
            ? fontScale.scaledCodePoints(codePointSize)
            : codePointSize
        let resolvedLineSpacing = scalesWithEnvironment
            ? (lineSpacing * fontScale.scaleMultiplier)
            : lineSpacing

        let renderedText = Text(
            EditorialInlineMarkdown.render(
                text,
                palette: palette,
                codePointSize: resolvedCodeSize,
                showCodeBackground: showCodeBackground,
                inlineCodeInkOverride: inlineCodeInk,
                inlineCodeBackgroundOverride: inlineCodeBackground
            )
        )
        .font(resolvedFont)
        .foregroundStyle(color ?? palette.ink)
        .lineSpacing(resolvedLineSpacing)
        .lineLimit(lineLimit)
        .multilineTextAlignment(alignment)

        if lineLimit == nil {
            renderedText
                .fixedSize(horizontal: false, vertical: true)
        } else {
            renderedText
        }
    }
}

// MARK: - Statically Cached Opaque 128x128 Paper Grain Tile & Architectural Shader Surfaces

/// Generates and caches deterministic, seamlessly tileable **100% OPAQUE** (`noneSkipLast`,
/// zero alpha channel) 128×128 cotton-rag paper-grain RGB textures pre-composited onto the exact
/// `EditorialRasterColors.canvas` colors (`#FAF9F6` Light / `#0B0D12` Dark).
/// Rendering a single opaque tiled `UIImage` (`opacity = 1.0`, zero full-screen alpha blending,
/// zero live 3.71M-pixel Metal `.colorEffect` shader) minimizes PowerVR TBDR bandwidth on A10X 120Hz.
private enum StudioPaperGrainTileCache {
    private static let tilePixels: Int = 128

    static let opaqueLightCanvasTile: UIImage = makeOpaqueCanvasGrainTile(
        baseColor: EditorialRasterColors.resolve(isDark: false, isHighContrast: false).canvas,
        amplitude: 2.4
    )
    static let opaqueDarkCanvasTile: UIImage = makeOpaqueCanvasGrainTile(
        baseColor: EditorialRasterColors.resolve(isDark: true, isHighContrast: false).canvas,
        amplitude: 2.4
    )

    static func opaqueCanvasTile(isDark: Bool) -> UIImage {
        isDark ? opaqueDarkCanvasTile : opaqueLightCanvasTile
    }

    private static func hash2D(_ x: Int, _ y: Int, seed: UInt32) -> Float {
        var h = UInt32(bitPattern: Int32(x & 127)) &* 374761393
        h = h &+ UInt32(bitPattern: Int32(y & 127)) &* 668265263
        h = h ^ (seed &* 2246822519)
        h = (h ^ (h >> 13)) &* 1274126177
        h = h ^ (h >> 16)
        return Float(h & 0x00FF_FFFF) / Float(0x0100_0000)
    }

    private static func periodicValueNoise(
        x: Int,
        y: Int,
        periodX: Int,
        periodY: Int,
        seed: UInt32
    ) -> Float {
        let fx = Float(x) * Float(periodX) / Float(tilePixels)
        let fy = Float(y) * Float(periodY) / Float(tilePixels)
        let ix = Int(floorf(fx))
        let iy = Int(floorf(fy))
        let tx = fx - Float(ix)
        let ty = fy - Float(iy)
        let ux = tx * tx * (3.0 - 2.0 * tx)
        let uy = ty * ty * (3.0 - 2.0 * ty)

        let x0 = ((ix % periodX) + periodX) % periodX
        let x1 = (x0 + 1) % periodX
        let y0 = ((iy % periodY) + periodY) % periodY
        let y1 = (y0 + 1) % periodY

        let a = hash2D(x0, y0, seed: seed)
        let b = hash2D(x1, y0, seed: seed)
        let c = hash2D(x0, y1, seed: seed)
        let d = hash2D(x1, y1, seed: seed)

        let top = a + (b - a) * ux
        let bottom = c + (d - c) * ux
        return top + (bottom - top) * uy
    }

    private static func clampByte(_ value: Float) -> UInt8 {
        UInt8(max(0.0, min(255.0, value.rounded())))
    }

    private static func makeOpaqueCanvasGrainTile(
        baseColor: UIColor,
        amplitude: Float
    ) -> UIImage {
        var rComp: CGFloat = 0
        var gComp: CGFloat = 0
        var bComp: CGFloat = 0
        var aComp: CGFloat = 1
        baseColor.getRed(&rComp, green: &gComp, blue: &bComp, alpha: &aComp)

        let width = tilePixels
        let height = tilePixels
        let bytesPerRow = width * 4
        var rgbx = [UInt8](repeating: 255, count: width * height * 4)

        let r0 = Float(rComp * 255.0)
        let g0 = Float(gComp * 255.0)
        let b0 = Float(bComp * 255.0)

        for y in 0..<height {
            for x in 0..<width {
                let fineTooth = hash2D(x, y, seed: 11) - 0.5
                let softFiber = periodicValueNoise(x: x, y: y, periodX: 16, periodY: 16, seed: 29) - 0.5
                let directionalWeave = periodicValueNoise(x: x, y: y, periodX: 8, periodY: 32, seed: 53) - 0.5

                let delta = (fineTooth * 0.50 + softFiber * 0.35 + directionalWeave * 0.15) * (amplitude * 2.0)
                let offset = y * bytesPerRow + x * 4
                rgbx[offset] = clampByte(r0 + delta)
                rgbx[offset + 1] = clampByte(g0 + delta)
                rgbx[offset + 2] = clampByte(b0 + delta)
                rgbx[offset + 3] = 255
            }
        }

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue)
        let cgImage: CGImage? = rgbx.withUnsafeMutableBytes { buffer in
            guard let baseAddress = buffer.baseAddress,
                  let ctx = CGContext(
                    data: baseAddress,
                    width: width,
                    height: height,
                    bitsPerComponent: 8,
                    bytesPerRow: bytesPerRow,
                    space: colorSpace,
                    bitmapInfo: bitmapInfo.rawValue
                  ) else {
                return nil
            }
            return ctx.makeImage()
        }

        guard let cgImage else {
            return UIImage()
        }
        return UIImage(cgImage: cgImage, scale: 2.0, orientation: .up)
    }
}

/// Single-layer opaque tactile paper / obsidian micro-grain backdrop using a statically cached
/// 128×128 opaque RGB `UIImage` tile pre-composited onto `palette.canvas` (zero alpha blending,
/// zero per-frame full-screen Metal shader overhead on A10X 120Hz displays).
public struct StudioCanvasBackdrop: View {
    @Environment(\.editorialPalette) private var palette

    public var baseColor: Color?
    public var grainIntensity: Float?

    public init(baseColor: Color? = nil, grainIntensity: Float? = nil) {
        self.baseColor = baseColor
        self.grainIntensity = grainIntensity
    }

    private var usesOpaqueDefaultTile: Bool {
        guard baseColor == nil, !palette.isHighContrast else { return false }
        if let grainIntensity {
            return grainIntensity > 0.0005
        }
        return true
    }

    public var body: some View {
        Group {
            if usesOpaqueDefaultTile {
                Image(uiImage: StudioPaperGrainTileCache.opaqueCanvasTile(isDark: palette.isDark))
                    .resizable(resizingMode: .tile)
            } else {
                (baseColor ?? palette.canvas)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Clean flat directional architectural wash modifier backed by `architecturalField` in `StudioShaders.metal`.
/// Strictly ring-free: zero concentric circles, zero radial spotlights, zero idle timers.
private struct ArchitecturalFieldModifier: ViewModifier {
    let accent: StudioRGBA
    let secondary: StudioRGBA
    let isDark: Bool

    func body(content: Content) -> some View {
        if #available(iOS 17.0, *) {
            content.visualEffect { effectContent, proxy in
                effectContent.colorEffect(
                    ShaderLibrary.default.architecturalField(
                        .float2(Float(max(proxy.size.width, 1)), Float(max(proxy.size.height, 1))),
                        .float4(accent.r, accent.g, accent.b, accent.a),
                        .float4(secondary.r, secondary.g, secondary.b, secondary.a),
                        .float(isDark ? 1.0 : 0.0)
                    )
                )
            }
        } else {
            content
        }
    }
}

/// Ultra-subtle architectural studio backdrop backed by `architecturalField` in `StudioShaders.metal`.
/// Zero concentric circles, zero target bullseyes, zero idle timers.
public struct ArchitecturalShaderSurface: View {
    @Environment(\.editorialPalette) private var palette

    public let accentColor: Color?
    public let secondaryColor: Color?
    public let baseColor: Color?

    public init(
        accentColor: Color? = nil,
        secondaryColor: Color? = nil,
        baseColor: Color? = nil
    ) {
        self.accentColor = accentColor
        self.secondaryColor = secondaryColor
        self.baseColor = baseColor
    }

    public var body: some View {
        let accent = accentColor?.studioRGBA ?? palette.accentRGBA
        let secondary = secondaryColor?.studioRGBA ?? palette.jadeRGBA

        (baseColor ?? palette.canvas)
            .modifier(
                ArchitecturalFieldModifier(
                    accent: accent,
                    secondary: secondary,
                    isDark: palette.isDark
                )
            )
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Backwards-compatible studio surface delegating strictly to the clean, ring-free `ArchitecturalShaderSurface`.
public struct ConstellationShaderSurface: View {
    public let focus: CGPoint
    public let accentColor: Color?
    public let secondaryColor: Color?
    public let baseColor: Color?
    public let phase: Double

    public init(
        focus: CGPoint = CGPoint(x: 0.5, y: 0.45),
        accentColor: Color? = nil,
        secondaryColor: Color? = nil,
        baseColor: Color? = nil,
        phase: Double = 0.0
    ) {
        self.focus = focus
        self.accentColor = accentColor
        self.secondaryColor = secondaryColor
        self.baseColor = baseColor
        self.phase = phase
    }

    public var body: some View {
        ArchitecturalShaderSurface(
            accentColor: accentColor,
            secondaryColor: secondaryColor,
            baseColor: baseColor
        )
    }
}

// MARK: - Dark-Mode Top Inner Specular Highlight

public extension View {
    /// Renders a single crisp `0.5pt` top-edge inner specular hairline in Dark Mode (and dynamic `.adaptive` Dark Mode)
    /// to separate elevated surfaces cleanly from the obsidian canvas; strict no-op in Light Mode.
    @ViewBuilder
    func studioTopHighlight(cornerRadius: CGFloat = StudioRadius.md, palette: EditorialPalette) -> some View {
        if !palette.isAdaptive && !palette.isDark {
            self
        } else {
            self.overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            stops: [
                                .init(color: palette.cardTopHighlight, location: 0.0),
                                .init(color: palette.cardTopHighlight.opacity(0.32), location: 0.14),
                                .init(color: .clear, location: 0.36)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.5
                    )
                    .allowsHitTesting(false)
            )
        }
    }
}

// MARK: - Native-Grade Pure-GPU Gliding Segmented Control (Converged to StudioLiquidSegmentedControl)

/// Layout style for `StudioSlidingSegmentedControl` and `StudioLiquidSegmentedControl`.
public enum StudioSegmentedControlStyle: Sendable, Equatable {
    /// Stretches segments evenly across available width (ideal for sidebars & stacked mode bars).
    case fullWidth
    /// Intrinsic-width compact pill capsule (ideal for inline headers & toolbars).
    case compact
}

/// Crisp Apple-studio sliding segmented control converged onto `StudioLiquidSegmentedControl`'s
/// pure-GPU liquid-stretch thumb, track, specular rim, typography, and interactive scrub physics
/// (zero `matchedGeometryEffect`, 100% backwards-compatible public API).
public struct StudioSlidingSegmentedControl<Option: Hashable & Identifiable>: View {
    public let options: [Option]
    @Binding public var selection: Option
    public var style: StudioSegmentedControlStyle
    public var accessibilityTitle: String?
    private let titleProvider: (Option) -> String
    private let systemImageProvider: ((Option) -> String?)?
    private let badgeProvider: ((Option) -> String?)?

    public init(
        options: [Option],
        selection: Binding<Option>,
        style: StudioSegmentedControlStyle = .fullWidth,
        accessibilityTitle: String? = nil,
        title: @escaping (Option) -> String,
        systemImage: ((Option) -> String?)? = nil,
        badge: ((Option) -> String?)? = nil
    ) {
        self.options = options
        self._selection = selection
        self.style = style
        self.accessibilityTitle = accessibilityTitle
        self.titleProvider = title
        self.systemImageProvider = systemImage
        self.badgeProvider = badge
    }

    public var body: some View {
        StudioLiquidSegmentedControl(
            options: options,
            selection: selection,
            style: style,
            accessibilityTitle: accessibilityTitle,
            title: titleProvider,
            systemImage: systemImageProvider,
            badge: badgeProvider
        ) { next in
            selection = next
        }
    }
}

private struct OptionalAccessibilityLabelModifier: ViewModifier {
    let label: String?

    func body(content: Content) -> some View {
        if let label, !label.isEmpty {
            content.accessibilityLabel(label)
        } else {
            content
        }
    }
}

// MARK: - 120fps Pure-GPU Liquid Sub-Tab Controls (Zero matchedGeometryEffect)

private struct StudioLiquidSegmentRectSnapshot: Equatable {
    let minX: CGFloat
    let width: CGFloat
}

/// Pure-GPU `Animatable` liquid-stretch sliding capsule thumb for `StudioLiquidSegmentedControl`.
/// Physically elongates along velocity (`scaleX` up to `1.14`, `scaleY` down to `0.94`) during
/// both tap-flight glides and interactive finger drag-scrubbing, settling crisply back to `1.0`.
private struct StudioLiquidSegmentedThumb: View, Animatable {
    var centerX: CGFloat
    var width: CGFloat
    var stretchFactor: CGFloat

    let height: CGFloat
    let travelFromX: CGFloat
    let travelToX: CGFloat
    let fillColor: Color
    let borderColor: Color
    let isDark: Bool
    let isHighContrast: Bool
    let reduceMotion: Bool

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, CGFloat> {
        get {
            AnimatablePair(AnimatablePair(centerX, width), stretchFactor)
        }
        set {
            centerX = newValue.first.first
            width = newValue.first.second
            stretchFactor = newValue.second
        }
    }

    private var effectiveStretch: CGFloat {
        guard !reduceMotion else { return 0 }
        let travelSpan = abs(travelToX - travelFromX)
        let glideStretch: CGFloat
        if travelSpan > 2.0 {
            let rawProgress = (centerX - travelFromX) / (travelToX - travelFromX)
            let clamped = min(max(rawProgress, 0.0), 1.0)
            let bell = CGFloat(sin(Double.pi * Double(clamped)))
            let distanceWeight = min(max(travelSpan / 130.0, 0.54), 1.0)
            glideStretch = bell * distanceWeight
        } else {
            glideStretch = 0
        }
        return min(max(glideStretch, stretchFactor), 1.0)
    }

    var body: some View {
        let stretch = effectiveStretch
        let scaleX = 1.0 + 0.14 * stretch
        let scaleY = 1.0 - 0.06 * stretch
        let safeWidth = max(width, 28)

        Capsule(style: .continuous)
            .fill(fillColor)
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: isHighContrast
                                ? [borderColor, borderColor]
                                : [
                                    isDark ? Color.white.opacity(0.16) : Color.white.opacity(0.85),
                                    borderColor,
                                    borderColor.opacity(0.75)
                                ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: isHighContrast ? 1.0 : 0.6
                    )
            )
            .shadow(
                color: Color.black.opacity(isDark ? 0.30 : 0.08),
                radius: 3.5,
                x: 0,
                y: 1.0
            )
            .frame(width: safeWidth, height: height)
            .scaleEffect(x: scaleX, y: scaleY, anchor: .center)
            .offset(x: centerX - safeWidth * 0.5)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// 120fps pure-GPU liquid-stretch segmented sub-tab control matching `StudioModeSwitcherCapsule`.
/// Supports instant tap-flight glide AND 1:1 interactive finger drag-scrubbing with rubber-band
/// edge resistance, boundary haptic ticks (`UISelectionFeedbackGenerator`), and decoupled
/// non-animated downstream `onSelect` dispatch so heavy `List`/detail mutations never hitch the pill.
public struct StudioLiquidSegmentedControl<Option: Hashable & Identifiable>: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let options: [Option]
    public let selection: Option
    public let style: StudioSegmentedControlStyle
    public let accessibilityTitle: String?
    private let titleProvider: (Option) -> String
    private let systemImageProvider: ((Option) -> String?)?
    private let badgeProvider: ((Option) -> String?)?
    private let accessibilityIdProvider: ((Option) -> String)?
    private let onSelect: (Option) -> Void

    private static var trackPadding: CGFloat { 3 }
    private static var segmentSpacing: CGFloat { 2 }
    private var pillHeight: CGFloat { style == .fullWidth ? 34 : 30 }
    private var segmentHorizontalPadding: CGFloat { style == .fullWidth ? 10 : 12 }
    private var segmentFontBaseSize: CGFloat { style == .fullWidth ? 13 : 12.5 }
    private static var liquidSpring: Animation { .interactiveSpring(response: 0.30, dampingFraction: 0.80) }
    private static var scrubSpring: Animation { .interactiveSpring(response: 0.12, dampingFraction: 0.85) }

    private struct ThumbAnimKey: Equatable {
        let selectionId: Option.ID
        let isScrubbing: Bool
        let dragCenterX: CGFloat
        let dragWidth: CGFloat
        let dragStretch: CGFloat
    }

    @State private var visualSelection: Option
    @State private var trackSpaceId: UUID = UUID()
    @State private var segmentRects: [Option.ID: CGRect] = [:]
    @State private var measuredTrackWidth: CGFloat = 0

    // Interactive drag-scrub & tap-flight physics state
    @State private var isScrubbing: Bool = false
    @State private var scrubbingOption: Option? = nil
    @State private var pressedOption: Option? = nil
    @State private var dragStartLocation: CGPoint? = nil
    @State private var dragCancelledByVerticalScroll: Bool = false
    @State private var dragCenterX: CGFloat = 0
    @State private var dragWidth: CGFloat = 64
    @State private var dragStretch: CGFloat = 0
    @State private var lastDragSampleX: CGFloat = 0
    @State private var lastDragSampleTime: TimeInterval = 0
    @State private var travelFromX: CGFloat = 0
    @State private var travelToX: CGFloat = 0

    public init(
        options: [Option],
        selection: Option,
        title: @escaping (Option) -> String,
        accessibilityId: ((Option) -> String)? = nil,
        onSelect: @escaping (Option) -> Void
    ) {
        self.options = options
        self.selection = selection
        self.style = .fullWidth
        self.accessibilityTitle = nil
        self.titleProvider = title
        self.systemImageProvider = nil
        self.badgeProvider = nil
        self.accessibilityIdProvider = accessibilityId
        self.onSelect = onSelect
        self._visualSelection = State(initialValue: selection)
    }

    public init(
        options: [Option],
        selection: Option,
        style: StudioSegmentedControlStyle = .fullWidth,
        accessibilityTitle: String? = nil,
        title: @escaping (Option) -> String,
        systemImage: ((Option) -> String?)? = nil,
        badge: ((Option) -> String?)? = nil,
        accessibilityId: ((Option) -> String)? = nil,
        onSelect: @escaping (Option) -> Void
    ) {
        self.options = options
        self.selection = selection
        self.style = style
        self.accessibilityTitle = accessibilityTitle
        self.titleProvider = title
        self.systemImageProvider = systemImage
        self.badgeProvider = badge
        self.accessibilityIdProvider = accessibilityId
        self.onSelect = onSelect
        self._visualSelection = State(initialValue: selection)
    }

    private var highlightedOption: Option {
        isScrubbing ? (scrubbingOption ?? visualSelection) : visualSelection
    }

    private var trackFill: Color {
        palette.segmentedTrack
    }

    private var thumbFill: Color {
        palette.segmentedThumb
    }

    private var thumbBorder: Color {
        palette.segmentedThumbBorder
    }

    public var body: some View {
        let thumbAnimKey = ThumbAnimKey(
            selectionId: visualSelection.id,
            isScrubbing: isScrubbing,
            dragCenterX: dragCenterX,
            dragWidth: dragWidth,
            dragStretch: dragStretch
        )

        HStack(spacing: Self.segmentSpacing) {
            ForEach(options) { option in
                segmentLabel(for: option)
            }
        }
        .padding(Self.trackPadding)
        .coordinateSpace(name: trackSpaceId)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { newWidth in
            updateTrackWidthIfNeeded(newWidth)
        }
        .background(alignment: .leading) {
            GeometryReader { proxy in
                let trackWidth = proxy.size.width
                let restingRect = resolvedRect(for: visualSelection, trackWidth: trackWidth)
                let thumbCenterX = isScrubbing ? dragCenterX : restingRect.midX
                let thumbWidth = isScrubbing ? dragWidth : restingRect.width
                let thumbStretch = isScrubbing ? dragStretch : 0

                if !options.isEmpty && thumbWidth > 1 {
                    StudioLiquidSegmentedThumb(
                        centerX: thumbCenterX,
                        width: thumbWidth,
                        stretchFactor: thumbStretch,
                        height: pillHeight,
                        travelFromX: isScrubbing ? 0 : travelFromX,
                        travelToX: isScrubbing ? 0 : travelToX,
                        fillColor: thumbFill,
                        borderColor: thumbBorder,
                        isDark: palette.isDark,
                        isHighContrast: palette.isHighContrast,
                        reduceMotion: reduceMotion
                    )
                    .frame(maxHeight: .infinity, alignment: .center)
                    .transaction(value: thumbAnimKey) { tx in
                        if reduceMotion {
                            tx.animation = nil
                        } else {
                            tx.disablesAnimations = false
                            tx.animation = isScrubbing ? Self.scrubSpring : Self.liquidSpring
                        }
                    }
                }
            }
        }
        .background(
            Capsule(style: .continuous)
                .fill(trackFill)
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(
                    palette.isHighContrast ? palette.structuralRule : palette.hairline,
                    lineWidth: palette.isHighContrast ? 1.0 : 0.5
                )
                .allowsHitTesting(false)
        )
        .frame(maxWidth: style == .fullWidth ? .infinity : nil, minHeight: EditorialMetrics.minTapTarget)
        .fixedSize(horizontal: style == .compact, vertical: false)
        .contentShape(Capsule(style: .continuous))
        .gesture(liquidScrubGesture)
        .accessibilityElement(children: .contain)
        .modifier(OptionalAccessibilityLabelModifier(label: accessibilityTitle))
        .onAppear {
            if visualSelection != selection {
                var instant = Transaction()
                instant.disablesAnimations = true
                withTransaction(instant) {
                    visualSelection = selection
                }
            }
        }
        .onChange(of: selection) { _, newSelection in
            guard !isScrubbing, visualSelection != newSelection else { return }
            let fromRect = resolvedRect(for: visualSelection, trackWidth: measuredTrackWidth)
            let toRect = resolvedRect(for: newSelection, trackWidth: measuredTrackWidth)
            travelFromX = fromRect.midX
            travelToX = toRect.midX
            if reduceMotion {
                visualSelection = newSelection
            } else {
                withAnimation(Self.liquidSpring) {
                    visualSelection = newSelection
                }
            }
        }
        .onDisappear {
            isScrubbing = false
            scrubbingOption = nil
            pressedOption = nil
            dragStartLocation = nil
            dragCancelledByVerticalScroll = false
        }
    }

    private func segmentLabel(for option: Option) -> some View {
        let isHighlighted = highlightedOption == option
        let isPressed = !isScrubbing && pressedOption == option && !isHighlighted
        let labelText = titleProvider(option)
        let iconName = systemImageProvider?(option)
        let badgeText = badgeProvider?(option)
        let resolvedId = accessibilityIdProvider?(option)

        return HStack(spacing: 5) {
            if let iconName, !iconName.isEmpty {
                Image(systemName: iconName)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(isHighlighted ? palette.accent : palette.mutedInk)
                    .symbolEffect(.bounce.up.byLayer, value: isHighlighted)
                    .symbolEffectsRemoved(reduceMotion)
                    .accessibilityHidden(true)
            }

            ZStack {
                // Invisible semibold reference locks horizontal width so selection swaps cause 0.0pt jitter.
                Text(labelText)
                    .font(
                        EditorialFonts.scaled(
                            segmentFontBaseSize,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        )
                    )
                    .lineLimit(1)
                    .minimumScaleFactor(0.84)
                    .opacity(0)
                    .accessibilityHidden(true)

                Text(labelText)
                    .font(
                        EditorialFonts.scaled(
                            segmentFontBaseSize,
                            weight: EditorialFonts.weight(
                                for: legibilityWeight,
                                regular: isHighlighted ? .semibold : .medium,
                                bold: .bold
                            ),
                            scale: fontScale
                        )
                    )
                    .foregroundStyle(isHighlighted ? palette.ink : palette.secondaryInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.84)
            }

            if let badgeText, !badgeText.isEmpty {
                Text(badgeText)
                    .font(EditorialFonts.monoBadge.monospacedDigit())
                    .foregroundStyle(isHighlighted ? palette.accent : palette.mutedInk)
                    .contentTransition(.numericText())
                    .animation(
                        EditorialMotion.resolve(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion),
                        value: badgeText
                    )
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: isHighlighted)
        .padding(.horizontal, segmentHorizontalPadding)
        .frame(
            maxWidth: style == .fullWidth ? .infinity : nil,
            minHeight: pillHeight
        )
        .scaleEffect(reduceMotion ? 1.0 : (isPressed ? 0.97 : 1.0))
        .animation(
            EditorialMotion.resolve(EditorialMotion.tactilePress, reduceMotion: reduceMotion),
            value: isPressed
        )
        .onGeometryChange(for: StudioLiquidSegmentRectSnapshot.self) { proxy in
            let frame = proxy.frame(in: .named(trackSpaceId))
            return StudioLiquidSegmentRectSnapshot(minX: frame.minX, width: frame.width)
        } action: { snapshot in
            updateMeasuredRectIfNeeded(id: option.id, snapshot: snapshot)
        }
        .contentShape(Capsule(style: .continuous))
        .hoverEffect(.highlight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(badgeText.map { "\(labelText)，\($0)" } ?? labelText)
        .modifier(OptionalAccessibilityIdentifierModifier(identifier: resolvedId))
        .accessibilityAddTraits(visualSelection == option ? [.isButton, .isSelected] : [.isButton])
        .accessibilityAction {
            commitSelection(option, fromScrub: false)
        }
    }

    // MARK: - Unified Tap + 1:1 Interactive Finger Drag-Scrub Gesture

    private var liquidScrubGesture: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(trackSpaceId))
            .onChanged { value in
                guard !options.isEmpty else { return }
                let x = value.location.x
                let now = value.time.timeIntervalSinceReferenceDate

                if dragStartLocation == nil {
                    dragStartLocation = value.startLocation
                    dragCancelledByVerticalScroll = false
                    lastDragSampleX = x
                    lastDragSampleTime = now
                    pressedOption = option(atX: value.startLocation.x)
                }

                guard !dragCancelledByVerticalScroll else { return }

                let startLocation = dragStartLocation ?? value.startLocation
                let dx = abs(x - startLocation.x)
                let dy = abs(value.location.y - startLocation.y)

                if !isScrubbing && dy > 16.0 && dy > dx * 1.35 {
                    dragCancelledByVerticalScroll = true
                    pressedOption = nil
                    return
                }

                let startOption = option(atX: startLocation.x)
                let currentOption = option(atX: x)

                if !isScrubbing && (dx > 6.5 || currentOption != startOption) {
                    let initialRect = resolvedRect(for: visualSelection, trackWidth: measuredTrackWidth)
                    dragCenterX = initialRect.midX
                    dragWidth = initialRect.width
                    scrubbingOption = visualSelection
                    pressedOption = nil
                    isScrubbing = true
                }

                guard isScrubbing else { return }

                let dt = max(now - lastDragSampleTime, 1.0 / 240.0)
                let instantSpeed = abs(x - lastDragSampleX) / CGFloat(dt)
                lastDragSampleX = x
                lastDragSampleTime = now

                let clamped = clampedThumbPosition(forFingerX: x)
                let velocityStretch = min(instantSpeed / 780.0, 1.0)
                let edgeStretch = clamped.overshootRatio * 0.65
                let nextStretch = reduceMotion ? 0 : min(max(0.24, max(velocityStretch, edgeStretch)), 1.0)

                if currentOption != scrubbingOption {
                    scrubbingOption = currentOption
                    StudioHaptics.selection()
                }

                if reduceMotion {
                    dragCenterX = clamped.centerX
                    dragWidth = interpolatedWidth(atX: clamped.centerX)
                    dragStretch = 0
                } else {
                    withAnimation(Self.scrubSpring) {
                        dragCenterX = clamped.centerX
                        dragWidth = interpolatedWidth(atX: clamped.centerX)
                        dragStretch = nextStretch
                    }
                }
            }
            .onEnded { value in
                let wasScrubbing = isScrubbing
                let wasCancelled = dragCancelledByVerticalScroll
                let finalOption = wasScrubbing
                    ? (scrubbingOption ?? option(atX: value.location.x))
                    : option(atX: value.location.x)

                dragStartLocation = nil
                dragCancelledByVerticalScroll = false
                pressedOption = nil
                scrubbingOption = nil

                guard !wasCancelled, !options.isEmpty else { return }
                commitSelection(finalOption, fromScrub: wasScrubbing)
            }
    }

    private func commitSelection(_ targetOption: Option, fromScrub: Bool) {
        let targetRect = resolvedRect(for: targetOption, trackWidth: measuredTrackWidth)

        if fromScrub {
            travelFromX = dragCenterX
            travelToX = targetRect.midX

            if reduceMotion {
                isScrubbing = false
                dragStretch = 0
                visualSelection = targetOption
            } else {
                withAnimation(Self.liquidSpring) {
                    isScrubbing = false
                    dragStretch = 0
                    visualSelection = targetOption
                }
            }
            dispatchSelectIfNeeded(targetOption)
            return
        }

        if visualSelection != targetOption {
            StudioHaptics.selection()
            let fromRect = resolvedRect(for: visualSelection, trackWidth: measuredTrackWidth)
            travelFromX = fromRect.midX
            travelToX = targetRect.midX

            if reduceMotion {
                visualSelection = targetOption
            } else {
                withAnimation(Self.liquidSpring) {
                    visualSelection = targetOption
                }
            }
        }
        dispatchSelectIfNeeded(targetOption)
    }

    private func dispatchSelectIfNeeded(_ targetOption: Option) {
        guard selection != targetOption else { return }
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            onSelect(targetOption)
        }
    }

    // MARK: - Geometry & Rubber-Band Helpers

    private func fallbackRect(for option: Option, trackWidth: CGFloat) -> CGRect {
        let count = max(options.count, 1)
        let effectiveTrack = max(trackWidth, CGFloat(count) * 56.0)
        let usableWidth = max(
            effectiveTrack - Self.trackPadding * 2 - Self.segmentSpacing * CGFloat(count - 1),
            1
        )
        let segmentWidth = usableWidth / CGFloat(count)
        let idx = options.firstIndex(of: option) ?? 0
        let minX = Self.trackPadding + CGFloat(idx) * (segmentWidth + Self.segmentSpacing)
        return CGRect(x: minX, y: 0, width: segmentWidth, height: pillHeight)
    }

    private func resolvedRect(for option: Option, trackWidth: CGFloat) -> CGRect {
        if let measured = segmentRects[option.id], measured.width > 1 {
            return measured
        }
        return fallbackRect(for: option, trackWidth: trackWidth)
    }

    private func updateTrackWidthIfNeeded(_ width: CGFloat) {
        guard width >= 1, !isScrubbing else { return }
        guard abs(measuredTrackWidth - width) >= 0.5 else { return }
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            measuredTrackWidth = width
        }
    }

    private func updateMeasuredRectIfNeeded(id: Option.ID, snapshot: StudioLiquidSegmentRectSnapshot) {
        guard !isScrubbing, snapshot.width >= 1 else { return }
        let measured = CGRect(x: snapshot.minX, y: 0, width: snapshot.width, height: pillHeight)
        if let existing = segmentRects[id],
           abs(existing.minX - measured.minX) < 0.5 && abs(existing.width - measured.width) < 0.5 {
            return
        }
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            segmentRects[id] = measured
        }
    }

    private func option(atX x: CGFloat) -> Option {
        guard let first = options.first, let last = options.last else { return visualSelection }
        if x <= resolvedRect(for: first, trackWidth: measuredTrackWidth).maxX { return first }
        if x >= resolvedRect(for: last, trackWidth: measuredTrackWidth).minX { return last }

        var nearest = visualSelection
        var bestDistance = CGFloat.greatestFiniteMagnitude
        for candidate in options {
            let rect = resolvedRect(for: candidate, trackWidth: measuredTrackWidth)
            if x >= rect.minX && x <= rect.maxX {
                return candidate
            }
            let distance = abs(x - rect.midX)
            if distance < bestDistance {
                bestDistance = distance
                nearest = candidate
            }
        }
        return nearest
    }

    private func clampedThumbPosition(forFingerX x: CGFloat) -> (centerX: CGFloat, overshootRatio: CGFloat) {
        guard let first = options.first, let last = options.last else {
            return (x, 0)
        }
        let minCenter = resolvedRect(for: first, trackWidth: measuredTrackWidth).midX
        let maxCenter = resolvedRect(for: last, trackWidth: measuredTrackWidth).midX
        let maxRubber: CGFloat = 8.0

        if x < minCenter {
            let excess = minCenter - x
            let damped = maxRubber * (1.0 - exp(-excess / 26.0))
            return (minCenter - damped, min(damped / maxRubber, 1.0))
        } else if x > maxCenter {
            let excess = x - maxCenter
            let damped = maxRubber * (1.0 - exp(-excess / 26.0))
            return (maxCenter + damped, min(damped / maxRubber, 1.0))
        }
        return (x, 0)
    }

    private func interpolatedWidth(atX x: CGFloat) -> CGFloat {
        guard let first = options.first else { return 64 }
        var prevRect = resolvedRect(for: first, trackWidth: measuredTrackWidth)
        if x <= prevRect.midX { return prevRect.width }

        for idx in 1..<options.count {
            let nextRect = resolvedRect(for: options[idx], trackWidth: measuredTrackWidth)
            if x <= nextRect.midX {
                let span = max(nextRect.midX - prevRect.midX, 1.0)
                let t = (x - prevRect.midX) / span
                return prevRect.width + (nextRect.width - prevRect.width) * t
            }
            prevRect = nextRect
        }
        return prevRect.width
    }
}

/// Pure-GPU `Animatable` sliding capsule pill behind horizontal filter chips (`AnimatablePair<CGFloat, CGFloat>`
/// for `minX` & `width`) with subtle organic velocity stretch along its spring glide arc.
private struct StudioLiquidChipThumb: View, Animatable {
    var minX: CGFloat
    var width: CGFloat

    let height: CGFloat
    let travelFromMinX: CGFloat
    let travelToMinX: CGFloat
    let accentColor: Color
    let isDark: Bool
    let reduceMotion: Bool

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(minX, width) }
        set {
            minX = newValue.first
            width = newValue.second
        }
    }

    private var effectiveStretch: CGFloat {
        guard !reduceMotion else { return 0 }
        let travelSpan = abs(travelToMinX - travelFromMinX)
        guard travelSpan > 2.0 else { return 0 }
        let rawProgress = (minX - travelFromMinX) / (travelToMinX - travelFromMinX)
        let clamped = min(max(rawProgress, 0.0), 1.0)
        let bell = CGFloat(sin(Double.pi * Double(clamped)))
        let distanceWeight = min(max(travelSpan / 130.0, 0.48), 1.0)
        return bell * distanceWeight
    }

    var body: some View {
        let stretch = effectiveStretch
        let scaleX = 1.0 + 0.13 * stretch
        let scaleY = 1.0 - 0.06 * stretch
        let safeWidth = max(width, 24)

        Capsule(style: .continuous)
            .fill(
                LinearGradient(
                    colors: [
                        accentColor.opacity(isDark ? 1.0 : 0.96),
                        accentColor
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(isDark ? 0.30 : 0.40),
                                Color.white.opacity(0.05),
                                Color.clear
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.7
                    )
            )
            .shadow(
                color: Color.black.opacity(isDark ? 0.26 : 0.10),
                radius: 3.5,
                x: 0,
                y: 1.0
            )
            .frame(width: safeWidth, height: height)
            .scaleEffect(x: scaleX, y: scaleY, anchor: .center)
            .offset(x: minX)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// 120fps pure-GPU liquid-glide horizontal filter chip bar (`0` `matchedGeometryEffect`, `0` `.numericText()` churn).
/// Features a 22pt trailing alpha fade mask, `28pt` compact editorial chips, optional icon & count badge,
/// lightweight `.onGeometryChange` frame tracking, `ScrollViewReader` active-chip centering, and decoupled
/// non-animated `onSelect` dispatch so filtering never stutters the gliding pill.
public struct StudioLiquidFilterChipBar<Item: Hashable & Identifiable>: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let items: [Item]
    public let selection: Item.ID
    private let titleProvider: (Item) -> String
    private let badgeCountProvider: ((Item) -> Int?)?
    private let iconProvider: ((Item) -> String?)?
    private let accessibilityIdProvider: ((Item) -> String)?
    private let onSelect: (Item) -> Void

    private static var chipHeight: CGFloat { 28 }
    private static var chipSpacing: CGFloat { 6 }
    private static var chipSpring: Animation { .interactiveSpring(response: 0.28, dampingFraction: 0.82) }

    @State private var visualSelection: Item.ID
    @State private var chipSpaceId: UUID = UUID()
    @State private var chipFrames: [Item.ID: CGRect] = [:]
    @State private var travelFromMinX: CGFloat = 0
    @State private var travelToMinX: CGFloat = 0

    public init(
        items: [Item],
        selection: Item.ID,
        title: @escaping (Item) -> String,
        badgeCount: ((Item) -> Int?)? = nil,
        icon: ((Item) -> String?)? = nil,
        accessibilityId: ((Item) -> String)? = nil,
        onSelect: @escaping (Item) -> Void
    ) {
        self.items = items
        self.selection = selection
        self.titleProvider = title
        self.badgeCountProvider = badgeCount
        self.iconProvider = icon
        self.accessibilityIdProvider = accessibilityId
        self.onSelect = onSelect
        self._visualSelection = State(initialValue: selection)
    }

    private var itemIds: [Item.ID] {
        items.map(\.id)
    }

    public var body: some View {
        ScrollViewReader { scrollProxy in
            ScrollView(.horizontal, showsIndicators: false) {
                ZStack(alignment: .leading) {
                    // Layer 1: Resting chip capsules behind the gliding liquid pill so the active pill
                    // always slides cleanly OVER inactive tracks and UNDER foreground labels.
                    ForEach(items) { item in
                        if let frame = chipFrames[item.id], frame.width > 1 {
                            Capsule(style: .continuous)
                                .fill(palette.linen)
                                .overlay(
                                    Capsule(style: .continuous)
                                        .strokeBorder(
                                            palette.isHighContrast ? palette.structuralRule : palette.hairline,
                                            lineWidth: palette.isHighContrast ? 1.0 : 0.5
                                        )
                                )
                                .frame(width: frame.width, height: Self.chipHeight)
                                .offset(x: frame.minX)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }

                    // Layer 2: Single pure-GPU Animatable liquid-stretch sliding accent capsule.
                    if let activeFrame = chipFrames[visualSelection], activeFrame.width > 1 {
                        StudioLiquidChipThumb(
                            minX: activeFrame.minX,
                            width: activeFrame.width,
                            height: Self.chipHeight,
                            travelFromMinX: travelFromMinX,
                            travelToMinX: travelToMinX,
                            accentColor: palette.accent,
                            isDark: palette.isDark,
                            reduceMotion: reduceMotion
                        )
                        .transaction(value: visualSelection) { tx in
                            if reduceMotion {
                                tx.animation = nil
                            } else {
                                tx.disablesAnimations = false
                                tx.animation = Self.chipSpring
                            }
                        }
                    }

                    // Layer 3: Foreground interactive chips.
                    HStack(spacing: Self.chipSpacing) {
                        ForEach(items) { item in
                            chipButton(for: item, scrollProxy: scrollProxy)
                                .id(item.id)
                        }
                    }
                    .padding(.trailing, 24)
                }
                .padding(.vertical, 2)
                .coordinateSpace(name: chipSpaceId)
            }
            .mask(
                HStack(spacing: 0) {
                    Color.black
                    LinearGradient(
                        stops: [
                            .init(color: .black, location: 0.0),
                            .init(color: .black.opacity(0.60), location: 0.52),
                            .init(color: .clear, location: 1.0)
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(width: 24)
                }
            )
            .onAppear {
                if visualSelection != selection {
                    var instant = Transaction()
                    instant.disablesAnimations = true
                    withTransaction(instant) {
                        visualSelection = selection
                    }
                }
            }
            .onChange(of: selection) { _, newSelection in
                guard visualSelection != newSelection else { return }
                let fromX = chipFrames[visualSelection]?.minX ?? chipFrames[newSelection]?.minX ?? 0
                let toX = chipFrames[newSelection]?.minX ?? fromX
                travelFromMinX = fromX
                travelToMinX = toX
                if reduceMotion {
                    visualSelection = newSelection
                } else {
                    withAnimation(Self.chipSpring) {
                        visualSelection = newSelection
                    }
                }
                scrollToActiveChip(newSelection, proxy: scrollProxy)
            }
            .onChange(of: itemIds) { _, newIds in
                let valid = Set(newIds)
                let pruned = chipFrames.filter { valid.contains($0.key) }
                if pruned.count != chipFrames.count {
                    var instant = Transaction()
                    instant.disablesAnimations = true
                    withTransaction(instant) {
                        chipFrames = pruned
                    }
                }
            }
        }
    }

    private func chipButton(for item: Item, scrollProxy: ScrollViewProxy) -> some View {
        let isSelected = visualSelection == item.id
        let labelText = titleProvider(item)
        let iconName = iconProvider?(item)
        let count = badgeCountProvider?(item)
        let resolvedId = accessibilityIdProvider?(item)
        let hasMeasuredFrame = (chipFrames[item.id]?.width ?? 0) > 1

        return Button {
            selectChip(item, scrollProxy: scrollProxy)
        } label: {
            HStack(spacing: 4) {
                if let iconName, !iconName.isEmpty {
                    Image(systemName: iconName)
                        .font(.system(size: 10.5, weight: .semibold))
                        .accessibilityHidden(true)
                }

                ZStack {
                    // Invisible semibold reference prevents horizontal width jitter when toggled.
                    Text(labelText)
                        .font(
                            EditorialFonts.scaled(
                                12,
                                weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                scale: fontScale
                            )
                        )
                        .lineLimit(1)
                        .opacity(0)
                        .accessibilityHidden(true)

                    Text(labelText)
                        .font(
                            EditorialFonts.scaled(
                                12,
                                weight: EditorialFonts.weight(
                                    for: legibilityWeight,
                                    regular: isSelected ? .semibold : .medium,
                                    bold: .bold
                                ),
                                scale: fontScale
                            )
                        )
                        .lineLimit(1)
                }

                if let count {
                    Text("\(count)")
                        .font(EditorialFonts.scaledCode(10.5, weight: .medium, scale: fontScale).monospacedDigit())
                        .opacity(isSelected ? 0.90 : 0.72)
                }
            }
            .foregroundStyle(isSelected ? palette.accentForeground : palette.secondaryInk)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: isSelected)
            .padding(.horizontal, 10.5)
            .frame(height: Self.chipHeight)
            .background {
                // Frame-0 fallback strictly before initial `.onGeometryChange` resolves.
                if !hasMeasuredFrame {
                    Capsule(style: .continuous)
                        .fill(isSelected ? palette.accent : palette.linen)
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(
                                    isSelected
                                        ? Color.clear
                                        : (palette.isHighContrast ? palette.structuralRule : palette.hairline),
                                    lineWidth: palette.isHighContrast ? 1.0 : 0.5
                                )
                        )
                }
            }
            .onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: .named(chipSpaceId))
            } action: { newFrame in
                updateChipFrameIfNeeded(id: item.id, newFrame: newFrame)
            }
            .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.96, pressedOpacity: 0.92))
        .hoverEffect(.highlight)
        .accessibilityLabel(count.map { "\(labelText)，\($0) 项" } ?? labelText)
        .modifier(OptionalAccessibilityIdentifierModifier(identifier: resolvedId))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func selectChip(_ item: Item, scrollProxy: ScrollViewProxy) {
        if visualSelection != item.id {
            StudioHaptics.selection()
            let fromX = chipFrames[visualSelection]?.minX ?? chipFrames[item.id]?.minX ?? 0
            let toX = chipFrames[item.id]?.minX ?? fromX
            travelFromMinX = fromX
            travelToMinX = toX

            if reduceMotion {
                visualSelection = item.id
            } else {
                withAnimation(Self.chipSpring) {
                    visualSelection = item.id
                }
            }
            scrollToActiveChip(item.id, proxy: scrollProxy)
        }

        guard selection != item.id else { return }
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            onSelect(item)
        }
    }

    private func scrollToActiveChip(_ id: Item.ID, proxy: ScrollViewProxy) {
        if reduceMotion {
            proxy.scrollTo(id, anchor: .center)
        } else {
            withAnimation(.easeOut(duration: 0.22)) {
                proxy.scrollTo(id, anchor: .center)
            }
        }
    }

    private func updateChipFrameIfNeeded(id: Item.ID, newFrame: CGRect) {
        guard newFrame.width > 1 else { return }
        if let existing = chipFrames[id],
           abs(existing.minX - newFrame.minX) < 0.5 && abs(existing.width - newFrame.width) < 0.5 {
            return
        }
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            chipFrames[id] = newFrame
            if id == visualSelection && abs(travelToMinX - travelFromMinX) < 0.5 {
                travelFromMinX = newFrame.minX
                travelToMinX = newFrame.minX
            }
        }
    }
}

// MARK: - Unified Studio Settings Control (Identical Across All 5 Modules)

/// Single unified Settings button (`设置`) shared across Reader, Reduction, Typeclass, Hackage & Patterns.
/// Styled as a crisp icon-only native toolbar action matching the top-left sidebar toggle
/// and Reader's sibling `涂鸦` (`pencil.tip`) button.
/// - When `usesRootOverlay == true` (Regular `RootShellView`), toggles `store.isAppearancePopoverPresented`
///   with zero `UIPopoverPresentationController` / `UIHostingController` instantiation overhead.
/// - When `usesRootOverlay == false` (Compact / standalone chapter window), presents a deterministically
///   sized `.popover` with explicit height and opaque `.presentationBackground(palette.elevatedSurface)`.
public struct StudioAppearanceButton: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public var usesRootOverlay: Bool
    @State private var isLocalPopoverPresented: Bool = false

    public init(usesRootOverlay: Bool = false) {
        self.usesRootOverlay = usesRootOverlay
    }

    private var isActive: Bool {
        usesRootOverlay ? store.isAppearancePopoverPresented : isLocalPopoverPresented
    }

    private var localPopoverHeight: CGFloat {
        StudioAppearancePopover.fixedHeight(
            showsFocusToggle: store.activeMode == .reader && horizontalSizeClass == .regular
        )
    }

    public var body: some View {
        let isCompactWidth = horizontalSizeClass == .compact
        let triggerButton = Button {
            StudioHaptics.selection()
            if usesRootOverlay {
                let willPresent = !store.isAppearancePopoverPresented
                if willPresent {
                    dismissStudioKeyboard()
                }
                EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                    store.isAppearancePopoverPresented = willPresent
                }
            } else {
                if !isLocalPopoverPresented {
                    dismissStudioKeyboard()
                }
                isLocalPopoverPresented.toggle()
            }
        } label: {
            Group {
                if isCompactWidth {
                    DuolingoTactileIconView(
                        kind: .settings,
                        isActive: isActive,
                        isDark: palette.isDark,
                        size: 22
                    )
                } else {
                    Image(systemName: "gearshape")
                        .font(.body.weight(.medium))
                        .foregroundStyle(isActive ? palette.accent : palette.ink)
                }
            }
            .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
            .accessibilityHidden(true)
        }
        .buttonStyle(.plain)
        .tint(palette.ink)
        .hoverEffect(.highlight)
        .accessibilityLabel("设置")
        .accessibilityValue("\(palette.theme.displayName)，字号\(store.readerFontScale.displayName)")
        .accessibilityHint("切换柔白或墨夜外观、调节全局字号或开启专注阅读")

        if usesRootOverlay {
            triggerButton
        } else if isCompactWidth {
            triggerButton
                .sheet(isPresented: $isLocalPopoverPresented) {
                    StudioAppearancePopover(onDismiss: {
                        isLocalPopoverPresented = false
                    })
                    .environment(store)
                    .environment(\.editorialPalette, palette)
                    .environment(\.studioFontScale, store.readerFontScale)
                    .environment(\.horizontalSizeClass, horizontalSizeClass)
                    .preferredColorScheme(store.readerAppearance.preferredColorScheme)
                    .presentationDetents([.height(350)])
                    .presentationDragIndicator(.visible)
                    .presentationBackground(palette.folio)
                }
                .onAppear {
                    if store.debugShowAppearancePopover {
                        store.debugShowAppearancePopover = false
                        Task { @MainActor in
                            try? await Task.sleep(nanoseconds: 250_000_000)
                            isLocalPopoverPresented = true
                        }
                    }
                }
                .onChange(of: store.debugShowAppearancePopover) { _, shouldShow in
                    if shouldShow {
                        store.debugShowAppearancePopover = false
                        isLocalPopoverPresented = true
                    }
                }
        } else {
            triggerButton
                .popover(isPresented: $isLocalPopoverPresented, arrowEdge: .top) {
                    StudioAppearancePopover(onDismiss: {
                        isLocalPopoverPresented = false
                    })
                    .frame(width: StudioAppearancePopover.fixedWidth, height: localPopoverHeight)
                    .environment(store)
                    .environment(\.editorialPalette, palette)
                    .environment(\.studioFontScale, store.readerFontScale)
                    .environment(\.horizontalSizeClass, horizontalSizeClass)
                    .preferredColorScheme(store.readerAppearance.preferredColorScheme)
                    .presentationBackground(palette.elevatedSurface)
                    .presentationCompactAdaptation(.popover)
                }
                .onAppear {
                    if store.debugShowAppearancePopover {
                        store.debugShowAppearancePopover = false
                        Task { @MainActor in
                            try? await Task.sleep(nanoseconds: 250_000_000)
                            isLocalPopoverPresented = true
                        }
                    }
                }
                .onChange(of: store.debugShowAppearancePopover) { _, shouldShow in
                    if shouldShow {
                        store.debugShowAppearancePopover = false
                        isLocalPopoverPresented = true
                    }
                }
        }
    }
}

/// Pure-GPU `Animatable` equal-width sliding thumb for `StudioAppearancePopover`'s 5-step font bar
/// (`小` | `标准` | `偏大` | `大` | `特大`). Uses a single GPU offset tween with zero `matchedGeometryEffect`.
private struct StudioFontScaleSlidingThumb: View, Animatable {
    var normalizedIndex: CGFloat
    let slotCount: Int
    let fillColor: Color
    let borderColor: Color
    let isDark: Bool
    let isHighContrast: Bool

    var animatableData: CGFloat {
        get { normalizedIndex }
        set { normalizedIndex = newValue }
    }

    var body: some View {
        GeometryReader { proxy in
            let spacing: CGFloat = 3
            let totalSpacing = spacing * CGFloat(max(slotCount - 1, 0))
            let slotWidth = max((proxy.size.width - totalSpacing) / CGFloat(max(slotCount, 1)), 20)
            let xOffset = normalizedIndex * (slotWidth + spacing)

            Capsule(style: .continuous)
                .fill(fillColor)
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(borderColor, lineWidth: isHighContrast ? 1.0 : 0.5)
                )
                .shadow(
                    color: Color.black.opacity(isDark ? 0.24 : 0.06),
                    radius: 2.5,
                    x: 0,
                    y: 1
                )
                .frame(width: slotWidth, height: proxy.size.height)
                .offset(x: xOffset)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Lightweight opacity-only tactile press style for appearance popover controls so
/// button presses never fight window-snapshot cross-dissolves.
private struct StudioPopoverControlButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.78 : 1.0)
    }
}

/// Minimal, cohesive Apple Books × Craft/Duolingo Settings sheet & popover (`阅读外观`):
///   1. Top header bar with `"阅读外观"` title & explicit `44×44` close button (`完成` / `xmark`).
///   2. Two sculpted studio surface swatches (`柔白` | `墨夜`) paired with a non-blocking 220ms
///      GPU IOSurface snapshot cross-dissolve around a single atomic root commit.
///   3. 5-step global font-scale selector (`小 / 标准 / 偏大 / 大 / 特大`) + tactile `A-` / `A+`
///      steppers with live `pt` readout and pure-GPU `Animatable` sliding thumb.
///   4. Native `专注阅读` toggle shown exclusively in Reader mode on Regular width.
public struct StudioAppearancePopover: View {
    public static let fixedWidth: CGFloat = 312

    public static func fixedHeight(showsFocusToggle: Bool) -> CGFloat {
        showsFocusToggle ? 364 : 302
    }

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dismiss) private var dismiss

    public var usesCardChrome: Bool
    public var onDismiss: (() -> Void)?

    public init(usesCardChrome: Bool = false, onDismiss: (() -> Void)? = nil) {
        self.usesCardChrome = usesCardChrome
        self.onDismiss = onDismiss
    }

    private var isCompactSheetPresentation: Bool {
        horizontalSizeClass == .compact && !usesCardChrome
    }

    private var focusReadingBinding: Binding<Bool> {
        Binding(
            get: { store.isFocusReadingMode },
            set: { newValue in
                guard store.isFocusReadingMode != newValue else { return }
                StudioHaptics.selection()
                store.isFocusReadingMode = newValue
            }
        )
    }

    private static func scaleIndex(for scale: ReaderFontScale) -> CGFloat {
        CGFloat(scale.stepIndex)
    }

    private func closeAppearancePanel() {
        StudioHaptics.selection()
        if let onDismiss {
            onDismiss()
        } else if usesCardChrome {
            EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                store.isAppearancePopoverPresented = false
            }
        } else {
            dismiss()
        }
    }

    private func commitFontScale(_ targetScale: ReaderFontScale) {
        guard store.readerFontScale != targetScale else { return }
        StudioHaptics.selection()
        StudioWindowTransition.crossDissolve(duration: 0.18, reduceMotion: reduceMotion) {
            store.readerFontScale = targetScale
        }
    }

    public var body: some View {
        let currentAppearance = store.readerAppearance
        let currentFontScale = store.readerFontScale
        let thumbFill = palette.segmentedThumb
        let thumbBorder = palette.segmentedThumbBorder

        VStack(alignment: .leading, spacing: 14) {
            // 0. Top header bar with title & explicit 44×44 close button
            HStack(spacing: 10) {
                DuolingoTactileIconView(
                    kind: .settings,
                    isActive: true,
                    isDark: palette.isDark,
                    size: 20
                )

                Text("阅读外观")
                    .font(.system(size: 16, weight: .semibold, design: .default))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)

                Spacer(minLength: 8)

                Button {
                    closeAppearancePanel()
                } label: {
                    Group {
                        if isCompactSheetPresentation {
                            Text("完成")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(DuolingoTactileIconKind.reader.foregroundAccent(isDark: palette.isDark))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(DuolingoTactileIconKind.reader.tintFill(isDark: palette.isDark))
                                )
                        } else {
                            Image(systemName: "xmark")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(palette.secondaryInk)
                                .frame(width: 28, height: 28)
                                .background(Circle().fill(palette.linen))
                        }
                    }
                    .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget, alignment: .trailing)
                    .contentShape(Rectangle())
                }
                .buttonStyle(StudioPopoverControlButtonStyle())
                .hoverEffect(.highlight)
                .accessibilityLabel("完成并关闭阅读外观")
            }

            // 1. Two calm sculpted studio swatches (柔白 | 墨夜) — Craft/Duolingo 2-surface selector
            HStack(spacing: 12) {
                ForEach(ReaderAppearance.studioSwatches) { swatch in
                    surfaceSwatchButton(swatch, isSelected: currentAppearance == swatch)
                }
            }

            HairlineDivider()

            // 2. 5-step global font-scale selector (小 / 标准 / 偏大 / 大 / 特大) + tactile A- / A+ steppers & live pt readout
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text("字号")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(palette.secondaryInk)

                    Text("\(Int(currentFontScale.bodyPointSize))pt · \(currentFontScale.displayName)")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced).monospacedDigit())
                        .foregroundStyle(DuolingoTactileIconKind.reader.foregroundAccent(isDark: palette.isDark))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(
                            Capsule(style: .continuous)
                                .fill(DuolingoTactileIconKind.reader.tintFill(isDark: palette.isDark))
                        )

                    Spacer(minLength: 4)

                    HStack(spacing: 6) {
                        fontStepperButton(
                            title: "A-",
                            fontSize: 13.5,
                            enabled: currentFontScale.canStepDown,
                            accessibilityLabelText: "缩小字号"
                        ) {
                            commitFontScale(currentFontScale.steppedDown())
                        }

                        fontStepperButton(
                            title: "A+",
                            fontSize: 15.5,
                            enabled: currentFontScale.canStepUp,
                            accessibilityLabelText: "放大字号"
                        ) {
                            commitFontScale(currentFontScale.steppedUp())
                        }
                    }
                }

                ZStack {
                    StudioFontScaleSlidingThumb(
                        normalizedIndex: Self.scaleIndex(for: currentFontScale),
                        slotCount: ReaderFontScale.allCases.count,
                        fillColor: thumbFill,
                        borderColor: thumbBorder,
                        isDark: palette.isDark,
                        isHighContrast: palette.isHighContrast
                    )
                    .transaction(value: currentFontScale) { tx in
                        if reduceMotion {
                            tx.animation = nil
                        } else {
                            tx.disablesAnimations = false
                            tx.animation = .spring(response: 0.26, dampingFraction: 0.84)
                        }
                    }

                    HStack(spacing: 3) {
                        ForEach(ReaderFontScale.allCases) { scaleOption in
                            fontScaleSegmentButton(
                                title: scaleOption.displayName,
                                targetScale: scaleOption,
                                isSelected: currentFontScale == scaleOption,
                                fontSize: 12.5,
                                fontDesign: .default,
                                accessibilityHintText: "切换为\(scaleOption.displayName)字号（\(Int(scaleOption.bodyPointSize))pt）"
                            )
                        }
                    }
                }
                .frame(height: EditorialMetrics.minTapTarget)
                .padding(3)
                .background(
                    Capsule(style: .continuous)
                        .fill(palette.linen)
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
                        .allowsHitTesting(false)
                )
            }

            // 3. 专注阅读 (visible exclusively in 精读 Reader mode on Regular width where a persistent sidebar exists)
            if store.activeMode == .reader && horizontalSizeClass == .regular {
                HairlineDivider()

                Toggle(isOn: focusReadingBinding) {
                    Text("专注阅读")
                        .font(.subheadline)
                        .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .semibold))
                        .foregroundStyle(palette.ink)
                        .lineLimit(1)
                }
                .tint(palette.accent)
                .accessibilityLabel("专注阅读，隐藏侧栏")
            }
        }
        .padding(.horizontal, isCompactSheetPresentation ? 20 : 16)
        .padding(.vertical, isCompactSheetPresentation ? 14 : 14)
        .frame(
            maxWidth: isCompactSheetPresentation ? .infinity : Self.fixedWidth,
            alignment: .topLeading
        )
        .background {
            if usesCardChrome {
                // Opaque rounded-rect fill + shape-attached shadow: zero `.clipShape` offscreen mask
                // and zero composite-tree shadow rasterization on A10X PowerVR GPU.
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .fill(palette.elevatedSurface)
                    .shadow(
                        color: Color.black.opacity(palette.isDark ? 0.34 : 0.11),
                        radius: 8,
                        x: 0,
                        y: 4
                    )
            } else if isCompactSheetPresentation {
                palette.folio
            } else {
                palette.elevatedSurface
            }
        }
        .overlay {
            if usesCardChrome {
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .strokeBorder(
                        palette.isHighContrast ? palette.structuralRule : palette.hairline,
                        lineWidth: palette.isHighContrast ? 1.0 : 0.6
                    )
                    .allowsHitTesting(false)
            }
        }
        .studioTopHighlight(
            cornerRadius: StudioRadius.md,
            palette: usesCardChrome ? palette : .light
        )
    }

    private func fontStepperButton(
        title: String,
        fontSize: CGFloat,
        enabled: Bool,
        accessibilityLabelText: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: fontSize, weight: .semibold, design: .serif))
                .foregroundStyle(enabled ? palette.ink : palette.mutedInk.opacity(0.5))
                .frame(width: 44, height: 34)
                .background {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(palette.isDark ? Color.black.opacity(0.45) : Color.black.opacity(0.10))
                            .offset(y: 2)
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(enabled ? palette.elevatedSurface : palette.linen)
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(palette.hairline, lineWidth: 0.75)
                            )
                    }
                }
                .padding(.bottom, 2)
                .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(StudioPopoverControlButtonStyle())
        .disabled(!enabled)
        .hoverEffect(.highlight)
        .accessibilityLabel(accessibilityLabelText)
    }

    private func fontScaleSegmentButton(
        title: String,
        targetScale: ReaderFontScale,
        isSelected: Bool,
        fontSize: CGFloat,
        fontDesign: Font.Design,
        accessibilityHintText: String
    ) -> some View {
        Button {
            commitFontScale(targetScale)
        } label: {
            Text(title)
                .font(.system(size: fontSize, weight: isSelected ? .semibold : .medium, design: fontDesign))
                .foregroundStyle(isSelected ? palette.accent : palette.secondaryInk)
                .lineLimit(1)
                .minimumScaleFactor(0.84)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(StudioPopoverControlButtonStyle())
        .hoverEffect(.highlight)
        .accessibilityLabel(title)
        .accessibilityHint(accessibilityHintText)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func surfaceSwatchButton(_ appearance: ReaderAppearance, isSelected: Bool) -> some View {
        let spec = swatchVisuals(for: appearance)

        return Button {
            guard store.readerAppearance != appearance else { return }
            StudioHaptics.selection()
            // Single-pass commit: let SwiftUI's `.preferredColorScheme` flip UIKit traits in the same
            // CA::Transaction::commit() (avoiding synchronous `keyWindow.overrideUserInterfaceStyle`
            // double-layout passes that stall A10X by 500ms+).
            StudioWindowTransition.crossDissolve(duration: 0.22, reduceMotion: reduceMotion) {
                store.readerAppearance = appearance
            }
        } label: {
            VStack(spacing: 8) {
                ZStack(alignment: .topTrailing) {
                    ZStack {
                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                            .fill(isSelected ? DuolingoTactileIconKind.reader.lipColor.opacity(0.65) : spec.border.opacity(0.55))
                            .frame(height: 54)
                            .offset(y: 2)

                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                            .fill(spec.bg)
                            .frame(height: 54)
                            .overlay(
                                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                    .strokeBorder(
                                        isSelected ? palette.accent : spec.border,
                                        lineWidth: isSelected ? 2 : 0.75
                                    )
                            )

                        VStack(spacing: 4) {
                            Text("λ")
                                .font(.system(size: 18, weight: .semibold, design: .serif))
                                .foregroundStyle(spec.fg)
                            HStack(spacing: 3) {
                                Capsule()
                                    .fill(spec.accent)
                                    .frame(width: 14, height: 2.5)
                                Capsule()
                                    .fill(spec.fg.opacity(0.28))
                                    .frame(width: 10, height: 2.5)
                            }
                        }
                    }

                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(palette.accent)
                            .background(Circle().fill(spec.bg).padding(1))
                            .padding(6)
                            .accessibilityHidden(true)
                    }
                }

                HStack(spacing: 4) {
                    Image(systemName: appearance.iconName)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(isSelected ? palette.accent : palette.mutedInk)
                        .accessibilityHidden(true)

                    Text(appearance.displayName)
                        .font(EditorialFonts.footnote)
                        .fontWeight(isSelected ? .semibold : .medium)
                        .foregroundStyle(isSelected ? palette.accent : palette.secondaryInk)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(StudioPopoverControlButtonStyle())
        .hoverEffect(.highlight)
        .accessibilityLabel(appearance.displayName)
        .accessibilityHint("切换\(appearance.displayName)外观主题")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func swatchVisuals(for appearance: ReaderAppearance) -> (bg: Color, fg: Color, accent: Color, border: Color) {
        let swatchPalette = EditorialPalette.forTheme(appearance.theme)
        return (swatchPalette.canvas, swatchPalette.ink, swatchPalette.accent, swatchPalette.structuralRule)
    }
}

// MARK: - Static Editorial Brand Mark (Zero Idle Animation)

public struct EditorialStaticBrandMark: View {
    @Environment(\.editorialPalette) private var palette

    public var size: CGFloat

    public init(size: CGFloat = 36) {
        self.size = size
    }

    public var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                .fill(palette.accentTint)
            Text("λ")
                .font(.system(size: size * 0.56, weight: .semibold, design: .serif))
                .foregroundStyle(palette.accent)
                .offset(y: -size * 0.02)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Unified Native iPadOS Sidebar Primitives (`.listStyle(.sidebar)`)

public struct StudioSidebarStyleModifier: ViewModifier {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.isCompactSidebarSheet) private var isCompactSidebarSheet
    public let title: String?

    public init(title: String? = nil) {
        self.title = title
    }

    public func body(content: Content) -> some View {
        // Deliberately omits `.navigationTitle` so keep-alive sidebars hosted inside
        // RootShellView's persistent ZStack never emit competing UINavigationItem title preferences.
        if isCompactSidebarSheet {
            content
                .listStyle(.insetGrouped)
                .contentMargins(.bottom, 24, for: .scrollContent)
                .scrollContentBackground(.hidden)
                .background(palette.sidebarBackground.ignoresSafeArea())
        } else {
            content
                .listStyle(.sidebar)
                .scrollContentBackground(.hidden)
                .background(palette.sidebarBackground.ignoresSafeArea())
        }
    }
}

public extension View {
    /// Applies the unified native iPadOS sidebar styling used identically across all 5 workspace sidebars.
    func studioSidebarStyle(title: String? = nil) -> some View {
        modifier(StudioSidebarStyleModifier(title: title))
    }
}

/// Lightweight, pinned native Apple-style search field for all 5 workspace sidebars.
/// Replaces `.searchable` / `UISearchController` so keep-alive tab switches never tear down
/// navigation search bars and typing never triggers `List` header relayout.
/// When left idle and unfocused on the active workspace, gently reveals a crisp 32-bit
/// frosted-rink pixel-art easter egg (`StudioPixelSearchEasterEgg`) that freezes its 60fps
/// timeline on Frame 0 and dissolves via pure-GPU alpha (zero `UITextField` live blur!)
/// immediately on pointer hover, touch-down, focus, typing, or workspace switch.
public struct StudioSidebarSearchField: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.isStudioSidebarVisible) private var isStudioSidebarVisible
    @Environment(AppStateStore.self) private var store: AppStateStore?
    @FocusState private var isFocused: Bool

    @State private var isHovered: Bool = false
    @GestureState private var isPointerDown: Bool = false
    @State private var isEasterEggMounted: Bool = false
    @State private var isEasterEggRunning: Bool = false
    @State private var isDismissingEasterEgg: Bool = false
    @State private var easterEggOpacity: Double = 0.0
    @State private var unmountTask: Task<Void, Never>? = nil
    @State private var interactionNonce: Int = 0

    @Binding public var text: String
    public let prompt: String
    public let accessibilityIdentifier: String?
    public let isActiveWorkspace: Bool

    public init(
        text: Binding<String>,
        prompt: String,
        accessibilityIdentifier: String? = nil,
        isActiveWorkspace: Bool = true
    ) {
        self._text = text
        self.prompt = prompt
        self.accessibilityIdentifier = accessibilityIdentifier
        self.isActiveWorkspace = isActiveWorkspace
    }

    private struct IdleTriggerKey: Equatable {
        let canShow: Bool
        let isDebugFast: Bool
        let nonce: Int
    }

    private var isDebugFastEasterEgg: Bool {
        #if DEBUG
        return store?.debugShowPixelEasterEgg ?? false
        #else
        return false
        #endif
    }

    private var debugEasterEggScene: String? {
        #if DEBUG
        return store?.debugPixelEasterEggScene
        #else
        return nil
        #endif
    }

    private var debugEasterEggOffset: Double? {
        #if DEBUG
        return store?.debugPixelEasterEggOffset
        #else
        return nil
        #endif
    }

    private var canShowEasterEgg: Bool {
        isActiveWorkspace
            && isStudioSidebarVisible
            && text.isEmpty
            && !isFocused
            && !isHovered
            && !isPointerDown
            && !reduceMotion
            && scenePhase == .active
    }

    private var isOverlayVisiblyShown: Bool {
        isEasterEggMounted && !isDismissingEasterEgg && easterEggOpacity > 0.01
    }

    private var idleTriggerKey: IdleTriggerKey {
        IdleTriggerKey(
            canShow: canShowEasterEgg,
            isDebugFast: isDebugFastEasterEgg,
            nonce: canShowEasterEgg ? interactionNonce : 0
        )
    }

    private func unmountEasterEggImmediately(resetTimer: Bool = true) {
        if resetTimer {
            interactionNonce &+= 1
        }
        unmountTask?.cancel()
        unmountTask = nil
        guard isEasterEggMounted || isEasterEggRunning || isDismissingEasterEgg || easterEggOpacity > 0 else {
            return
        }
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            isEasterEggRunning = false
            easterEggOpacity = 0.0
            isEasterEggMounted = false
            isDismissingEasterEgg = false
        }
    }

    /// Zero-hitch interrupt dismissal:
    /// 1. Deduplicated via `guard isEasterEggMounted && !isDismissingEasterEgg` so touch-down,
    ///    hover, focus, and `canShowEasterEgg` never fire competing transactions on the same frame.
    /// 2. Immediately freezes `isEasterEggRunning = false` (0 more 60fps `TimelineView` ticks).
    /// 3. Fades ONLY `.opacity(0)` on a `.compositingGroup()` layer over `0.15s .easeOut`
    ///    (pure GPU alpha, zero CoreAnimation blur on `UITextField`) and unmounts cleanly 180ms later.
    private func dismissEasterEggImmediately(resetTimer: Bool = true) {
        if resetTimer {
            interactionNonce &+= 1
        }

        let requiresInstantTearDown = reduceMotion
            || !isActiveWorkspace
            || !isStudioSidebarVisible
            || scenePhase != .active

        if requiresInstantTearDown {
            unmountEasterEggImmediately(resetTimer: false)
            return
        }

        guard isEasterEggMounted && !isDismissingEasterEgg else { return }

        if easterEggOpacity <= 0.001 {
            unmountEasterEggImmediately(resetTimer: false)
            return
        }

        unmountTask?.cancel()
        unmountTask = nil

        // Frame 0: Freeze 60fps TimelineView immediately inside a non-animated transaction,
        // then start the pure-GPU 0.15s alpha dissolve on the composited overlay layer.
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            isDismissingEasterEgg = true
            isEasterEggRunning = false
        }
        easterEggOpacity = 0.0

        unmountTask = Task { @MainActor in
            do {
                try await Task.sleep(nanoseconds: 180_000_000)
            } catch {
                return
            }
            guard !Task.isCancelled, isDismissingEasterEgg else { return }
            var teardown = Transaction()
            teardown.disablesAnimations = true
            withTransaction(teardown) {
                isEasterEggMounted = false
                isDismissingEasterEgg = false
            }
            unmountTask = nil
        }
    }

    public var body: some View {
        let fieldShape = RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)

        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .font(.footnote.weight(.medium))
                .foregroundStyle(isFocused ? palette.accent : palette.mutedInk)
                .accessibilityHidden(true)
                .onTapGesture {
                    dismissEasterEggImmediately()
                    isFocused = true
                }

            TextField(prompt, text: $text)
                .font(EditorialFonts.scaled(13.5, scale: fontScale))
                .foregroundStyle(palette.ink)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
                .submitLabel(.search)
                .focused($isFocused)
                .accessibilityLabel(prompt)
                .modifier(OptionalAccessibilityIdentifierModifier(identifier: accessibilityIdentifier))

            if !text.isEmpty {
                Button {
                    StudioHaptics.selection()
                    dismissEasterEggImmediately()
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.footnote)
                        .foregroundStyle(palette.mutedInk)
                        .frame(minWidth: 28, minHeight: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel("清除搜索")
            }
        }
        // Strictly 100% unblurred at all times (zero live CoreAnimation Gaussian blur on UITextField!).
        // Only pure-GPU opacity softens the resting prompt behind the translucent frosted glass.
        .opacity(isOverlayVisiblyShown ? 0.42 : 1.0)
        .transaction(value: isOverlayVisiblyShown) { tx in
            if reduceMotion {
                tx.animation = nil
            } else {
                tx.disablesAnimations = false
                tx.animation = isOverlayVisiblyShown
                    ? .easeOut(duration: 0.45)
                    : .easeOut(duration: 0.15)
            }
        }
        .padding(.horizontal, 10)
        .frame(minHeight: 40)
        .background(
            fieldShape
                .fill(palette.linen)
        )
        .overlay(
            fieldShape
                .strokeBorder(
                    isFocused
                        ? palette.accent.opacity(0.65)
                        : (palette.isHighContrast ? palette.structuralRule : palette.hairline),
                    lineWidth: isFocused ? 1.0 : (palette.isHighContrast ? 1.0 : 0.5)
                )
                .allowsHitTesting(false)
        )
        .overlay {
            if isEasterEggMounted {
                StudioPixelSearchEasterEgg(
                    isDark: palette.isDark,
                    isHighContrast: palette.isHighContrast,
                    isRunning: isEasterEggRunning,
                    debugScene: debugEasterEggScene,
                    debugOffset: debugEasterEggOffset
                )
                .clipShape(fieldShape)
                .compositingGroup()
                .opacity(easterEggOpacity)
                .transaction(value: easterEggOpacity) { tx in
                    if reduceMotion {
                        tx.animation = nil
                    } else if easterEggOpacity == 0 {
                        tx.disablesAnimations = false
                        tx.animation = .easeOut(duration: 0.15)
                    } else {
                        tx.disablesAnimations = false
                        tx.animation = .easeOut(duration: 0.55)
                    }
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        .contentShape(fieldShape)
        .onHover { hovering in
            isHovered = hovering
            if hovering {
                dismissEasterEggImmediately()
            } else if canShowEasterEgg {
                interactionNonce &+= 1
            }
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .updating($isPointerDown) { _, state, _ in
                    if !state {
                        state = true
                    }
                }
                .onEnded { _ in
                    if canShowEasterEgg {
                        interactionNonce &+= 1
                    }
                }
        )
        .onChange(of: isPointerDown) { _, down in
            if down {
                dismissEasterEggImmediately()
            }
        }
        .onChange(of: isFocused) { _, focused in
            if focused {
                dismissEasterEggImmediately()
            }
        }
        .onChange(of: text) { _, newValue in
            if !newValue.isEmpty {
                dismissEasterEggImmediately()
            }
        }
        .onChange(of: canShowEasterEgg) { _, allowed in
            if !allowed {
                dismissEasterEggImmediately(resetTimer: false)
            }
        }
        .onDisappear {
            unmountEasterEggImmediately()
        }
        .task(id: idleTriggerKey) {
            guard idleTriggerKey.canShow else {
                dismissEasterEggImmediately(resetTimer: false)
                return
            }
            guard !isEasterEggMounted || isDismissingEasterEgg else { return }

            let delayNanoseconds: UInt64 = idleTriggerKey.isDebugFast
                ? 150_000_000
                : 45_000_000_000
            do {
                try await Task.sleep(nanoseconds: delayNanoseconds)
            } catch {
                return
            }
            // Wait quietly if the Reader is mid-scroll when the 45s idle timer expires so
            // mounting the pixel diorama never steals a frame from 120Hz scrolling.
            while !Task.isCancelled && (store?.isReaderActivelyScrolling ?? false) {
                try? await Task.sleep(nanoseconds: 250_000_000)
            }
            guard !Task.isCancelled, canShowEasterEgg else { return }

            unmountTask?.cancel()
            unmountTask = nil

            // Mount invisibly on Frame 0 so the static frosted texture rasterizes once before fade-in.
            var mountTx = Transaction()
            mountTx.disablesAnimations = true
            withTransaction(mountTx) {
                isDismissingEasterEgg = false
                isEasterEggRunning = true
                if !isEasterEggMounted {
                    easterEggOpacity = 0.0
                    isEasterEggMounted = true
                }
            }

            try? await Task.sleep(nanoseconds: 16_000_000)
            guard !Task.isCancelled, canShowEasterEgg, isEasterEggMounted, !isDismissingEasterEgg else {
                return
            }
            easterEggOpacity = 1.0
        }
    }
}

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
private struct StudioPixelSearchEasterEgg: View {
    @Environment(AppStateStore.self) private var store: AppStateStore?

    let isDark: Bool
    let isHighContrast: Bool
    let isRunning: Bool
    let debugScene: String?
    let debugOffset: Double?

    @State private var startDate: Date = .now
    @State private var clockBox = EasterEggFrozenClock()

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

private struct OptionalAccessibilityIdentifierModifier: ViewModifier {
    let identifier: String?

    func body(content: Content) -> some View {
        if let identifier, !identifier.isEmpty {
            content.accessibilityIdentifier(identifier)
        } else {
            content
        }
    }
}

/// Compact summary/controls header block placed in the first ungrouped section of a unified native sidebar.
public struct StudioSidebarHeader<Accessory: View, Controls: View>: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let subtitle: String?
    public let progress: Double?
    private let accessory: Accessory
    private let controls: Controls

    public init(
        subtitle: String? = nil,
        progress: Double? = nil,
        @ViewBuilder accessory: () -> Accessory,
        @ViewBuilder controls: () -> Controls
    ) {
        self.subtitle = subtitle
        self.progress = progress
        self.accessory = accessory()
        self.controls = controls()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if subtitle != nil || Accessory.self != EmptyView.self {
                HStack(alignment: .center, spacing: 8) {
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(EditorialFonts.scaledFootnote(fontScale))
                            .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .semibold))
                            .foregroundStyle(palette.mutedInk)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    accessory
                }
            }

            if let progress {
                let clamped = min(max(progress, 0.0), 1.0)
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(palette.linen)
                        Capsule()
                            .fill(palette.accent)
                            .frame(width: max(0, proxy.size.width * clamped))
                    }
                    .animation(
                        EditorialMotion.resolve(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion),
                        value: clamped
                    )
                }
                .frame(height: 3)
                .accessibilityHidden(true)
            }

            controls
        }
        .padding(.vertical, 2)
    }
}

public extension StudioSidebarHeader where Accessory == EmptyView, Controls == EmptyView {
    init(subtitle: String? = nil, progress: Double? = nil) {
        self.init(subtitle: subtitle, progress: progress, accessory: { EmptyView() }, controls: { EmptyView() })
    }
}

public extension StudioSidebarHeader where Controls == EmptyView {
    init(
        subtitle: String? = nil,
        progress: Double? = nil,
        @ViewBuilder accessory: () -> Accessory
    ) {
        self.init(subtitle: subtitle, progress: progress, accessory: accessory, controls: { EmptyView() })
    }
}

public extension StudioSidebarHeader where Accessory == EmptyView {
    init(
        subtitle: String? = nil,
        progress: Double? = nil,
        @ViewBuilder controls: () -> Controls
    ) {
        self.init(subtitle: subtitle, progress: progress, accessory: { EmptyView() }, controls: controls)
    }
}

/// Filter option descriptor for `StudioSidebarFilterStrip`.
public struct StudioSidebarFilterOption: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let count: Int?
    public let systemImage: String?

    public init(id: String, title: String, count: Int? = nil, systemImage: String? = nil) {
        self.id = id
        self.title = title
        self.count = count
        self.systemImage = systemImage
    }
}

/// Borderless Apple-native tonal filter chip with pure-GPU spring pill fill (zero `matchedGeometryEffect`).
public struct StudioSidebarFilterChip: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let title: String
    public let count: Int?
    public let systemImage: String?
    public let isSelected: Bool
    public let action: () -> Void

    public init(
        title: String,
        count: Int? = nil,
        systemImage: String? = nil,
        isSelected: Bool,
        glideNamespace: Namespace.ID? = nil,
        glideID: String = "studioSidebarFilterActivePill",
        action: @escaping () -> Void
    ) {
        _ = glideNamespace
        _ = glideID
        self.title = title
        self.count = count
        self.systemImage = systemImage
        self.isSelected = isSelected
        self.action = action
    }

    public var body: some View {
        Button {
            if !isSelected {
                StudioHaptics.selection()
            }
            EditorialMotion.perform(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion) {
                action()
            }
        } label: {
            HStack(spacing: 4) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.caption2.weight(.semibold))
                        .symbolEffect(.bounce.up.byLayer, value: isSelected)
                        .symbolEffectsRemoved(reduceMotion)
                        .accessibilityHidden(true)
                }
                Text(title)
                    .font(EditorialFonts.footnote)
                    .fontWeight(EditorialFonts.weight(
                        for: legibilityWeight,
                        regular: isSelected ? .semibold : .medium,
                        bold: .bold
                    ))
                    .lineLimit(1)
                if let count {
                    Text("\(count)")
                        .font(EditorialFonts.monoBadge.monospacedDigit())
                        .opacity(isSelected ? 0.92 : 0.78)
                        .contentTransition(.numericText())
                        .animation(
                            EditorialMotion.resolve(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion),
                            value: count
                        )
                }
            }
            .foregroundStyle(isSelected ? palette.accentForeground : palette.secondaryInk)
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background {
                ZStack {
                    Capsule(style: .continuous)
                        .fill(palette.linen)
                    Capsule(style: .continuous)
                        .fill(palette.accent)
                        .opacity(isSelected ? 1 : 0)
                }
            }
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(
                        isSelected ? Color.clear : (palette.isHighContrast ? palette.structuralRule : palette.hairline),
                        lineWidth: palette.isHighContrast ? 1.0 : 0.5
                    )
            )
            .animation(
                EditorialMotion.resolve(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion),
                value: isSelected
            )
            .frame(minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.96, pressedOpacity: 0.90))
        .hoverEffect(.highlight)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Horizontal scrollable strip of unified sidebar filter chips with pure-GPU spring pill transitions.
public struct StudioSidebarFilterStrip: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public let options: [StudioSidebarFilterOption]
    @Binding public var selection: String

    public init(options: [StudioSidebarFilterOption], selection: Binding<String>) {
        self.options = options
        self._selection = selection
    }

    public var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(options) { option in
                    StudioSidebarFilterChip(
                        title: option.title,
                        count: option.count,
                        systemImage: option.systemImage,
                        isSelected: selection == option.id
                    ) {
                        selection = option.id
                    }
                }
            }
            .animation(
                EditorialMotion.resolve(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion),
                value: selection
            )
            .padding(.trailing, 24)
            .padding(.vertical, 1)
        }
        .mask(
            HStack(spacing: 0) {
                Color.black
                LinearGradient(
                    stops: [
                        .init(color: .black, location: 0.0),
                        .init(color: .black.opacity(0.60), location: 0.52),
                        .init(color: .clear, location: 1.0)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(width: 24)
            }
        )
    }
}

/// Unified native section header inside every sidebar `List`.
public struct StudioSidebarSectionHeader: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    public let title: String
    public let countText: String?

    public init(_ title: String, countText: String? = nil) {
        self.title = title
        self.countText = countText
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(title)
                .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
                .foregroundStyle(palette.mutedInk)
                .lineLimit(1)
                .minimumScaleFactor(0.86)

            Spacer(minLength: 4)

            if let countText, !countText.isEmpty {
                Text(countText)
                    .font(EditorialFonts.scaledCode(11.5, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.mutedInk)
            }
        }
        .textCase(nil)
    }
}

/// Unified native iPadOS sidebar row shared identically across all 5 workspace sidebars.
/// Soft tonal selection highlight, inline-markdown title (zero raw backticks), concise 1-line subtitle,
/// automatic `@Environment(\.studioFontScale)` typography scaling, zero CSS borders, zero shadows, zero blur layers.
public struct StudioSidebarRow<Leading: View, Trailing: View>: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let title: String
    public let subtitle: String?
    public let isSelected: Bool
    public let isMonospacedTitle: Bool
    public let titleLineLimit: Int?
    public let action: () -> Void
    private let leading: Leading
    private let trailing: Trailing

    public init(
        title: String,
        subtitle: String? = nil,
        isSelected: Bool,
        isMonospacedTitle: Bool = false,
        titleLineLimit: Int? = 2,
        action: @escaping () -> Void,
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.title = title
        self.subtitle = subtitle
        self.isSelected = isSelected
        self.isMonospacedTitle = isMonospacedTitle
        self.titleLineLimit = titleLineLimit
        self.action = action
        self.leading = leading()
        self.trailing = trailing()
    }

    public var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 8) {
                leading

                VStack(alignment: .leading, spacing: 2.5) {
                    if isMonospacedTitle {
                        Text(title)
                            .font(EditorialFonts.scaledCode(
                                14,
                                weight: EditorialFonts.weight(
                                    for: legibilityWeight,
                                    regular: isSelected ? .semibold : .medium,
                                    bold: .bold
                                ),
                                scale: fontScale
                            ))
                            .foregroundStyle(isSelected ? palette.accent : palette.ink)
                            .lineLimit(1)
                    } else {
                        EditorialInlineText(
                            title,
                            font: EditorialFonts.scaled(
                                14,
                                weight: EditorialFonts.weight(
                                    for: legibilityWeight,
                                    regular: isSelected ? .semibold : .medium,
                                    bold: .bold
                                ),
                                scale: fontScale
                            ),
                            color: isSelected ? palette.accent : palette.ink,
                            codePointSize: 12.5,
                            lineSpacing: 1.5,
                            lineLimit: titleLineLimit,
                            showCodeBackground: false
                        )
                        .fixedSize(horizontal: false, vertical: true)
                    }

                    if let subtitle, !subtitle.isEmpty {
                        EditorialInlineText(
                            subtitle,
                            font: EditorialFonts.scaled(12, scale: fontScale),
                            color: isSelected ? palette.secondaryInk : palette.mutedInk,
                            codePointSize: 11.5,
                            lineSpacing: 1,
                            lineLimit: 1,
                            showCodeBackground: false
                        )
                        .minimumScaleFactor(0.90)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                trailing
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: EditorialMetrics.sidebarRowCornerRadius, style: .continuous)
                    .fill(isSelected ? palette.accentTint : Color.clear)
            )
            .overlay(alignment: .leading) {
                StudioSidebarSelectionRail(isSelected: isSelected, reduceMotion: reduceMotion)
                    .padding(.leading, 2.5)
            }
            .contentShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
        }
        .buttonStyle(StudioSidebarRowButtonStyle(reduceMotion: reduceMotion))
        .hoverEffect(.highlight)
        .listRowInsets(EdgeInsets(top: 2, leading: 8, bottom: 2, trailing: 8))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

public extension StudioSidebarRow where Leading == EmptyView, Trailing == EmptyView {
    init(
        title: String,
        subtitle: String? = nil,
        isSelected: Bool,
        isMonospacedTitle: Bool = false,
        titleLineLimit: Int? = 2,
        action: @escaping () -> Void
    ) {
        self.init(
            title: title,
            subtitle: subtitle,
            isSelected: isSelected,
            isMonospacedTitle: isMonospacedTitle,
            titleLineLimit: titleLineLimit,
            action: action,
            leading: { EmptyView() },
            trailing: { EmptyView() }
        )
    }
}

public extension StudioSidebarRow where Trailing == EmptyView {
    init(
        title: String,
        subtitle: String? = nil,
        isSelected: Bool,
        isMonospacedTitle: Bool = false,
        titleLineLimit: Int? = 2,
        action: @escaping () -> Void,
        @ViewBuilder leading: () -> Leading
    ) {
        self.init(
            title: title,
            subtitle: subtitle,
            isSelected: isSelected,
            isMonospacedTitle: isMonospacedTitle,
            titleLineLimit: titleLineLimit,
            action: action,
            leading: leading,
            trailing: { EmptyView() }
        )
    }
}

public extension StudioSidebarRow where Leading == EmptyView {
    init(
        title: String,
        subtitle: String? = nil,
        isSelected: Bool,
        isMonospacedTitle: Bool = false,
        titleLineLimit: Int? = 2,
        action: @escaping () -> Void,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.init(
            title: title,
            subtitle: subtitle,
            isSelected: isSelected,
            isMonospacedTitle: isMonospacedTitle,
            titleLineLimit: titleLineLimit,
            action: action,
            leading: { EmptyView() },
            trailing: trailing
        )
    }
}

/// Compact tabular monospace index badge for `StudioSidebarRow` (e.g., "01", "P1", "λ").
public struct StudioSidebarIndexBadge: View {
    @Environment(\.editorialPalette) private var palette

    public let text: String
    public let isSelected: Bool
    public let isCompleted: Bool

    public init(_ text: String, isSelected: Bool = false, isCompleted: Bool = false) {
        self.text = text
        self.isSelected = isSelected
        self.isCompleted = isCompleted
    }

    public var body: some View {
        Text(text)
            .font(EditorialFonts.monoNumeral)
            .fontWeight(.semibold)
            .foregroundStyle(
                isSelected
                    ? palette.accentForeground
                    : (isCompleted ? palette.verified : palette.mutedInk)
            )
            .frame(minWidth: 26, minHeight: 24)
            .padding(.horizontal, 4)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                    .fill(
                        isSelected
                            ? palette.accent
                            : (isCompleted ? palette.verifiedTint : palette.linen)
                    )
            )
    }
}

/// Unified empty state for sidebar search/filter misses.
public struct StudioSidebarEmptyState: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    public let systemImage: String
    public let title: String
    public let message: String
    public let resetLabel: String?
    public let onReset: (() -> Void)?

    public init(
        systemImage: String = "magnifyingglass",
        title: String,
        message: String = "",
        resetLabel: String? = "重置筛选",
        onReset: (() -> Void)? = nil
    ) {
        self.systemImage = systemImage
        self.title = title
        self.message = message
        self.resetLabel = resetLabel
        self.onReset = onReset
    }

    public var body: some View {
        VStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.system(size: fontScale.scaledPoints(20), weight: .regular))
                .foregroundStyle(palette.mutedInk)
                .accessibilityHidden(true)

            Text(title)
                .font(EditorialFonts.scaled(13.5, weight: .semibold, scale: fontScale))
                .foregroundStyle(palette.secondaryInk)
                .multilineTextAlignment(.center)

            if !message.isEmpty {
                Text(message)
                    .font(EditorialFonts.scaled(12, scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
                    .multilineTextAlignment(.center)
            }

            if let resetLabel, let onReset {
                Button(resetLabel, action: onReset)
                    .buttonStyle(EditorialOutlineButtonStyle(compact: true))
                    .padding(.top, 4)
            }
        }
        .padding(.vertical, 28)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }
}

// MARK: - Wave 29 Unified Sidebar Motion Primitives (Rail, Pure-GPU Pulse, Filter Settle)

/// Constant-topology `2.5×18pt` sidebar selection rail that blooms vertically (`scaleY: 0.2→1.0`)
/// with a crisp `spring(0.28, 0.84)` — zero structural insert/remove churn across all 5 sidebars.
public struct StudioSidebarSelectionRail: View {
    @Environment(\.editorialPalette) private var palette

    public let isSelected: Bool
    public let reduceMotion: Bool
    public var accentColor: Color?

    public init(
        isSelected: Bool,
        reduceMotion: Bool = false,
        accentColor: Color? = nil
    ) {
        self.isSelected = isSelected
        self.reduceMotion = reduceMotion
        self.accentColor = accentColor
    }

    public var body: some View {
        Capsule(style: .continuous)
            .fill(accentColor ?? palette.accent)
            .frame(width: 2.5, height: 18)
            .scaleEffect(x: 1.0, y: isSelected ? 1.0 : 0.2, anchor: .center)
            .opacity(isSelected ? 1.0 : 0.0)
            .animation(
                reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.84),
                value: isSelected
            )
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct StudioSidebarPulseKeyframe {
    var innerScale: CGFloat = 0.65
    var innerOpacity: Double = 0.0
    var outerScale: CGFloat = 0.82
    var outerOpacity: Double = 0.0
}

/// Unified one-shot ~280ms pure-GPU dual-ring selection pulse (0% idle CPU, zero Lottie overhead).
public struct StudioSidebarSelectPulse: View {
    @Environment(\.editorialPalette) private var palette

    public let trigger: Int
    public let reduceMotion: Bool
    public var accentColor: Color?
    public var baseSize: CGFloat

    public init(
        trigger: Int,
        reduceMotion: Bool = false,
        accentColor: Color? = nil,
        baseSize: CGFloat = 9
    ) {
        self.trigger = trigger
        self.reduceMotion = reduceMotion
        self.accentColor = accentColor
        self.baseSize = baseSize
    }

    public var body: some View {
        let color = accentColor ?? palette.accent
        let effectiveTrigger = reduceMotion ? 0 : trigger

        ZStack {
            Circle()
                .strokeBorder(color, lineWidth: 1.1)
                .frame(width: baseSize, height: baseSize)
                .keyframeAnimator(
                    initialValue: StudioSidebarPulseKeyframe(),
                    trigger: effectiveTrigger
                ) { view, frame in
                    view
                        .scaleEffect(frame.innerScale)
                        .opacity(frame.innerOpacity)
                } keyframes: { _ in
                    KeyframeTrack(\.innerScale) {
                        CubicKeyframe(1.92, duration: 0.26)
                    }
                    KeyframeTrack(\.innerOpacity) {
                        LinearKeyframe(0.56, duration: 0.045)
                        CubicKeyframe(0.0, duration: 0.215)
                    }
                }

            Circle()
                .strokeBorder(color, lineWidth: 0.75)
                .frame(width: baseSize, height: baseSize)
                .keyframeAnimator(
                    initialValue: StudioSidebarPulseKeyframe(),
                    trigger: effectiveTrigger
                ) { view, frame in
                    view
                        .scaleEffect(frame.outerScale)
                        .opacity(frame.outerOpacity)
                } keyframes: { _ in
                    KeyframeTrack(\.outerScale) {
                        LinearKeyframe(0.82, duration: 0.035)
                        CubicKeyframe(2.15, duration: 0.245)
                    }
                    KeyframeTrack(\.outerOpacity) {
                        LinearKeyframe(0.0, duration: 0.035)
                        LinearKeyframe(0.30, duration: 0.045)
                        CubicKeyframe(0.0, duration: 0.20)
                    }
                }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct StudioSidebarFilterSettleKeyframe {
    var opacity: Double = 1.0
    var offsetY: CGFloat = 0.0
}

/// Reusable pure-GPU 240ms editorial cross-fade (`0.78→1.0`) + `4pt` vertical spring settle
/// when switching sidebar filter chips, categories, or scopes (0% idle CPU after completion).
public struct StudioSidebarFilterSettleModifier<Trigger: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var envReduceMotion

    public let trigger: Trigger
    public let reduceMotion: Bool

    @State private var settleNonce: Int = 0

    public init(trigger: Trigger, reduceMotion: Bool = false) {
        self.trigger = trigger
        self.reduceMotion = reduceMotion
    }

    public func body(content: Content) -> some View {
        let disabled = reduceMotion || envReduceMotion

        content
            .keyframeAnimator(
                initialValue: StudioSidebarFilterSettleKeyframe(),
                trigger: disabled ? 0 : settleNonce
            ) { view, frame in
                view
                    .opacity(frame.opacity)
                    .offset(y: frame.offsetY)
            } keyframes: { _ in
                KeyframeTrack(\.opacity) {
                    LinearKeyframe(0.78, duration: 0.001)
                    CubicKeyframe(1.0, duration: 0.20)
                }
                KeyframeTrack(\.offsetY) {
                    LinearKeyframe(4.0, duration: 0.001)
                    SpringKeyframe(0.0, duration: 0.24, spring: Spring(response: 0.24, dampingRatio: 0.88))
                }
            }
            .onChange(of: trigger) { _, _ in
                guard !disabled else { return }
                settleNonce &+= 1
            }
    }
}

public extension View {
    /// Applies the unified pure-GPU 240ms sidebar filter settle whenever `trigger` changes.
    func studioSidebarFilterSettle<Trigger: Equatable>(
        trigger: Trigger,
        reduceMotion: Bool = false
    ) -> some View {
        modifier(StudioSidebarFilterSettleModifier(trigger: trigger, reduceMotion: reduceMotion))
    }
}

// MARK: - Wave 29 Unified Signature Bookmark System (`精读` & `Hackage`)

/// Shared bookmark choreography tokens (`scale 1.28→0.90→1.05→1.0`, `rotation -8°→+4°→0°`, 0.30s).
public enum StudioBookmarkMotion {
    public static let duration: Double = 0.30
    public static let peakScale: CGFloat = 1.28
    public static let squashScale: CGFloat = 0.90
    public static let settleScale: CGFloat = 1.05
    public static let leftTiltDegrees: Double = -8.0
    public static let rightTiltDegrees: Double = 4.0
    public static let stateSpring: Animation = .spring(response: 0.28, dampingFraction: 0.80)
}

private struct StudioBookmarkPopKeyframe {
    var scale: CGFloat = 1.0
    var rotationDegrees: Double = 0.0
}

private struct StudioBookmarkPopModifier: ViewModifier {
    let trigger: Int
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        content.keyframeAnimator(
            initialValue: StudioBookmarkPopKeyframe(),
            trigger: reduceMotion ? 0 : trigger
        ) { view, frame in
            view
                .scaleEffect(frame.scale)
                .rotationEffect(.degrees(frame.rotationDegrees))
        } keyframes: { _ in
            KeyframeTrack(\.scale) {
                CubicKeyframe(StudioBookmarkMotion.peakScale, duration: 0.09)
                CubicKeyframe(StudioBookmarkMotion.squashScale, duration: 0.08)
                CubicKeyframe(StudioBookmarkMotion.settleScale, duration: 0.07)
                CubicKeyframe(1.0, duration: 0.06)
            }
            KeyframeTrack(\.rotationDegrees) {
                CubicKeyframe(StudioBookmarkMotion.leftTiltDegrees, duration: 0.09)
                CubicKeyframe(StudioBookmarkMotion.rightTiltDegrees, duration: 0.08)
                CubicKeyframe(0.0, duration: 0.13)
            }
        }
    }
}

public extension View {
    /// Applies the unified 4-keyframe pure-GPU bookmark pop + tilt (`0.30s`) whenever `trigger` increments.
    func studioBookmarkPop(trigger: Int, reduceMotion: Bool = false) -> some View {
        modifier(StudioBookmarkPopModifier(trigger: trigger, reduceMotion: reduceMotion))
    }
}

/// Unified bookmark HUD helper guaranteeing `.vermilion` tone, `bookmark.fill` on add, and `bookmark.slash` on remove.
@MainActor
public enum StudioBookmarkFeedback {
    public static func showHud(
        store: AppStateStore,
        isBookmarked: Bool,
        addedMessage: String = "已加入收藏",
        removedMessage: String = "已取消收藏",
        badge: String? = nil
    ) {
        store.showHud(
            icon: isBookmarked ? "bookmark.fill" : "bookmark.slash",
            message: isBookmarked ? addedMessage : removedMessage,
            badge: badge,
            tone: .vermilion
        )
    }
}

/// Shared vermilion bookmark glyph with pure-GPU 4-keyframe pop+tilt on `false → true` (for Reader & Hackage sidebar rows).
public struct StudioBookmarkGlyph: View {
    @Environment(\.editorialPalette) private var palette

    public let isBookmarked: Bool
    public var size: CGFloat
    public var reduceMotion: Bool
    public var showWhenUnbookmarked: Bool
    public var bounceTrigger: Int

    @State private var popNonce: Int = 0

    public init(
        isBookmarked: Bool = true,
        size: CGFloat = 11,
        reduceMotion: Bool = false,
        showWhenUnbookmarked: Bool = false,
        bounceTrigger: Int = 0
    ) {
        self.isBookmarked = isBookmarked
        self.size = size
        self.reduceMotion = reduceMotion
        self.showWhenUnbookmarked = showWhenUnbookmarked
        self.bounceTrigger = bounceTrigger
    }

    public var body: some View {
        if isBookmarked || showWhenUnbookmarked {
            Image(systemName: isBookmarked ? "bookmark.fill" : "bookmark")
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(isBookmarked ? palette.vermilion : palette.secondaryInk)
                .contentTransition(.symbolEffect(.replace))
                .symbolEffectsRemoved(reduceMotion)
                .studioBookmarkPop(trigger: popNonce &+ bounceTrigger, reduceMotion: reduceMotion)
                .onChange(of: isBookmarked) { oldValue, newValue in
                    if !oldValue && newValue {
                        popNonce &+= 1
                    }
                }
                .accessibilityHidden(true)
        }
    }
}

/// Presentation style for `StudioBookmarkButton`.
public enum StudioBookmarkButtonStyle: Equatable, Sendable {
    /// `36×36pt` circle inside a `44×44pt` HIG hit target (Hackage detail headers).
    case circle
    /// Compact capsule pill with label (Reader folio popover).
    case pill(title: String)
}

/// Unified vermilion bookmark button with 4-keyframe pop+tilt on `false → true`, `.symbolEffect(.replace)`,
/// and built-in `StudioHaptics.tap()`.
public struct StudioBookmarkButton: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var envReduceMotion

    public let isBookmarked: Bool
    public let style: StudioBookmarkButtonStyle
    public var accessibilityItemName: String?
    public var reduceMotion: Bool?
    public let action: () -> Void

    @State private var popNonce: Int = 0

    public init(
        isBookmarked: Bool,
        style: StudioBookmarkButtonStyle = .circle,
        accessibilityItemName: String? = nil,
        reduceMotion: Bool? = nil,
        action: @escaping () -> Void
    ) {
        self.isBookmarked = isBookmarked
        self.style = style
        self.accessibilityItemName = accessibilityItemName
        self.reduceMotion = reduceMotion
        self.action = action
    }

    private var resolvedAccessibilityLabel: String {
        if let name = accessibilityItemName, !name.isEmpty {
            return isBookmarked ? "取消收藏 \(name)" : "收藏 \(name)"
        }
        switch style {
        case .circle:
            return isBookmarked ? "取消收藏" : "收藏"
        case .pill(let title):
            return title
        }
    }

    public var body: some View {
        let effectiveReduceMotion = reduceMotion ?? envReduceMotion
        let toggleSpring: Animation? = effectiveReduceMotion ? nil : StudioBookmarkMotion.stateSpring
        let activeBorder = palette.vermilion.opacity(palette.isHighContrast ? 0.72 : 0.34)

        Button {
            StudioHaptics.tap()
            action()
        } label: {
            switch style {
            case .circle:
                Image(systemName: isBookmarked ? "bookmark.fill" : "bookmark")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(isBookmarked ? palette.vermilion : palette.secondaryInk)
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffectsRemoved(effectiveReduceMotion)
                    .studioBookmarkPop(trigger: popNonce, reduceMotion: effectiveReduceMotion)
                    .frame(width: 36, height: 36)
                    .background(
                        Circle()
                            .fill(isBookmarked ? palette.vermilionTint : palette.folio)
                            .animation(toggleSpring, value: isBookmarked)
                    )
                    .overlay(
                        Circle()
                            .strokeBorder(
                                isBookmarked ? activeBorder : (palette.isHighContrast ? palette.structuralRule : palette.hairline),
                                lineWidth: palette.isHighContrast ? 1.0 : 0.5
                            )
                            .animation(toggleSpring, value: isBookmarked)
                    )
                    .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Circle())

            case .pill(let title):
                HStack(spacing: 6) {
                    Image(systemName: isBookmarked ? "bookmark.fill" : "bookmark")
                        .font(.system(size: 12.5, weight: .semibold))
                        .contentTransition(.symbolEffect(.replace))
                        .symbolEffectsRemoved(effectiveReduceMotion)
                        .studioBookmarkPop(trigger: popNonce, reduceMotion: effectiveReduceMotion)

                    Text(title)
                        .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                        .lineLimit(1)
                }
                .foregroundStyle(isBookmarked ? palette.vermilion : palette.secondaryInk)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .frame(minHeight: 36)
                .background(
                    Capsule(style: .continuous)
                        .fill(isBookmarked ? palette.vermilionTint : palette.folio)
                        .animation(toggleSpring, value: isBookmarked)
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(
                            isBookmarked ? activeBorder : (palette.isHighContrast ? palette.structuralRule : palette.hairline),
                            lineWidth: palette.isHighContrast ? 1.0 : 0.5
                        )
                        .animation(toggleSpring, value: isBookmarked)
                )
                .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Capsule())
            }
        }
        .buttonStyle(
            StudioLiteTactileButtonStyle(
                reduceMotion: effectiveReduceMotion,
                pressedScale: style == .circle ? 0.92 : 0.96,
                pressedOpacity: style == .circle ? 0.86 : 0.88
            )
        )
        .hoverEffect(.highlight)
        .onChange(of: isBookmarked) { oldValue, newValue in
            if !oldValue && newValue {
                popNonce &+= 1
            }
        }
        .accessibilityLabel(resolvedAccessibilityLabel)
        .accessibilityAddTraits(isBookmarked ? .isSelected : [])
    }
}

// MARK: - Wave 29 Unified Reset, Disclosure Chip, Cross-Link Pill & Share Sheet Primitives

/// Unified reset button across all 5 workspaces (`EditorialOutlineButtonStyle(compact: true)`,
/// `.symbolEffect(.bounce)`, unified `0.42` disabled opacity, and `StudioHaptics.tap()`).
public struct StudioResetButton: View {
    @Environment(\.accessibilityReduceMotion) private var envReduceMotion

    public let title: String?
    public let isDisabled: Bool
    public let reduceMotion: Bool
    public var tint: Color?
    public var accessibilityLabelText: String?
    public let action: () -> Void

    @State private var bounceNonce: Int = 0

    public init(
        title: String? = nil,
        isDisabled: Bool = false,
        reduceMotion: Bool = false,
        tint: Color? = nil,
        accessibilityLabel: String? = nil,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.isDisabled = isDisabled
        self.reduceMotion = reduceMotion
        self.tint = tint
        self.accessibilityLabelText = accessibilityLabel
        self.action = action
    }

    public var body: some View {
        let effectiveReduceMotion = reduceMotion || envReduceMotion

        Button {
            StudioHaptics.tap()
            bounceNonce &+= 1
            action()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 12.5, weight: .semibold))
                    .symbolEffect(.bounce, value: bounceNonce)
                    .symbolEffectsRemoved(effectiveReduceMotion)

                if let title, !title.isEmpty {
                    Text(title)
                        .lineLimit(1)
                }
            }
        }
        .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: tint))
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.42 : 1.0)
        .accessibilityLabel(accessibilityLabelText ?? ((title?.isEmpty == false) ? title! : "重置"))
    }
}

/// Unified Capsule disclosure chip (`minHeight: 44`, `StudioLiteTactileButtonStyle`,
/// rotating `EditorialDisclosureChevron`, and `StudioHaptics.selection()`).
public struct StudioDisclosureChip: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var envReduceMotion

    public let title: String
    public var expandedTitle: String?
    public var systemImage: String?
    @Binding public var isExpanded: Bool
    public var tint: Color?
    public var reduceMotion: Bool?
    public var onToggle: ((Bool) -> Void)?

    public init(
        title: String,
        expandedTitle: String? = nil,
        systemImage: String? = nil,
        isExpanded: Binding<Bool>,
        tint: Color? = nil,
        reduceMotion: Bool? = nil,
        onToggle: ((Bool) -> Void)? = nil
    ) {
        self.title = title
        self.expandedTitle = expandedTitle
        self.systemImage = systemImage
        self._isExpanded = isExpanded
        self.tint = tint
        self.reduceMotion = reduceMotion
        self.onToggle = onToggle
    }

    public var body: some View {
        let effectiveReduceMotion = reduceMotion ?? envReduceMotion
        let activeTint = tint ?? palette.accent
        let fg = isExpanded ? activeTint : (tint ?? palette.secondaryInk)
        let fillColor = isExpanded
            ? activeTint.opacity(palette.isDark ? 0.16 : 0.10)
            : palette.folio
        let borderColor = isExpanded
            ? activeTint.opacity(palette.isHighContrast ? 0.68 : 0.30)
            : (palette.isHighContrast ? palette.structuralRule : palette.hairline)
        let displayTitle = (isExpanded ? expandedTitle : nil) ?? title

        Button {
            StudioHaptics.selection()
            if effectiveReduceMotion {
                isExpanded.toggle()
            } else {
                withAnimation(EditorialMotion.disclosure) {
                    isExpanded.toggle()
                }
            }
            onToggle?(isExpanded)
        } label: {
            HStack(spacing: 6) {
                if let systemImage, !systemImage.isEmpty {
                    Image(systemName: systemImage)
                        .font(.system(size: 12, weight: .semibold))
                }

                Text(displayTitle)
                    .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                    .lineLimit(1)

                EditorialDisclosureChevron(isExpanded: isExpanded, tint: fg)
            }
            .foregroundStyle(fg)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .frame(minHeight: 36)
            .background(
                Capsule(style: .continuous)
                    .fill(fillColor)
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(borderColor, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
            )
            .frame(minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Capsule())
        }
        .buttonStyle(
            StudioLiteTactileButtonStyle(
                reduceMotion: effectiveReduceMotion,
                pressedScale: 0.96,
                pressedOpacity: 0.88
            )
        )
        .hoverEffect(.highlight)
        .accessibilityAddTraits(isExpanded ? .isSelected : [])
    }
}

/// Destination workspace category for `StudioCrossLinkPill`.
public enum StudioCrossLinkDestination: String, CaseIterable, Equatable, Hashable, Sendable {
    case chapter
    case hackage
    case typeclass
    case reduction
    case playground
    case pattern

    public var systemImage: String {
        switch self {
        case .chapter: return "book.closed"
        case .hackage: return "books.vertical"
        case .typeclass: return "point.3.connected.trianglepath.dotted"
        case .reduction: return "arrow.triangle.branch"
        case .playground: return "slider.horizontal.3"
        case .pattern: return "square.stack.3d.up"
        }
    }
}

/// Visual hierarchy level for `StudioCrossLinkPill`.
public enum StudioCrossLinkProminence: String, Equatable, Hashable, Sendable {
    case primary
    case secondary
    case subtle
}

/// Unified cross-module navigation pill (leading destination glyph, consistent trailing `arrow.up.right`,
/// guaranteed `44pt` HIG hit target, and built-in `StudioHaptics.tap()`).
public struct StudioCrossLinkPill: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var envReduceMotion

    public let destination: StudioCrossLinkDestination
    public let title: String
    public let prominence: StudioCrossLinkProminence
    public let reduceMotion: Bool
    public var tint: Color?
    public let action: () -> Void

    public init(
        destination: StudioCrossLinkDestination,
        title: String,
        prominence: StudioCrossLinkProminence = .secondary,
        reduceMotion: Bool = false,
        tint: Color? = nil,
        action: @escaping () -> Void
    ) {
        self.destination = destination
        self.title = title
        self.prominence = prominence
        self.reduceMotion = reduceMotion
        self.tint = tint
        self.action = action
    }

    public var body: some View {
        let effectiveReduceMotion = reduceMotion || envReduceMotion

        switch prominence {
        case .primary:
            Button {
                StudioHaptics.tap()
                action()
            } label: {
                pillLabel(arrowOpacity: 0.90)
            }
            .buttonStyle(EditorialPrimaryButtonStyle(compact: true))

        case .secondary:
            Button {
                StudioHaptics.tap()
                action()
            } label: {
                pillLabel(arrowOpacity: 0.72)
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: tint))

        case .subtle:
            let fg = tint ?? palette.secondaryInk
            Button {
                StudioHaptics.tap()
                action()
            } label: {
                pillLabel(arrowOpacity: 0.68)
                    .font(EditorialFonts.scaled(12.5, weight: .medium, scale: fontScale))
                    .foregroundStyle(fg)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .frame(minHeight: 36)
                    .background(
                        Capsule(style: .continuous)
                            .fill(tint?.opacity(0.11) ?? palette.folio)
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(
                                palette.isHighContrast ? (tint ?? palette.structuralRule) : palette.hairline,
                                lineWidth: palette.isHighContrast ? 1.0 : 0.5
                            )
                    )
                    .frame(minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Capsule())
            }
            .buttonStyle(
                StudioLiteTactileButtonStyle(
                    reduceMotion: effectiveReduceMotion,
                    pressedScale: 0.96,
                    pressedOpacity: 0.88
                )
            )
            .hoverEffect(.highlight)
        }
    }

    private func pillLabel(arrowOpacity: Double) -> some View {
        HStack(spacing: 6) {
            Image(systemName: destination.systemImage)
                .font(.system(size: 12, weight: .semibold))
                .accessibilityHidden(true)

            Text(title)
                .font(EditorialFonts.scaled(12.5, weight: prominence == .primary ? .semibold : .medium, scale: fontScale))
                .lineLimit(1)

            Image(systemName: "arrow.up.right")
                .font(.system(size: 10, weight: .semibold))
                .opacity(arrowOpacity)
                .accessibilityHidden(true)
        }
    }
}

/// Unified UIKit `UIActivityViewController` wrapper replacing feature-local `ActivityShareSheet` and `StudioWAVShareSheet`.
public struct StudioActivityShareSheet: UIViewControllerRepresentable {
    public let items: [Any]
    public var excludedActivityTypes: [UIActivity.ActivityType]?

    public init(
        items: [Any],
        excludedActivityTypes: [UIActivity.ActivityType]? = nil
    ) {
        self.items = items
        self.excludedActivityTypes = excludedActivityTypes
    }

    public init(
        url: URL,
        excludedActivityTypes: [UIActivity.ActivityType]? = nil
    ) {
        self.items = [url]
        self.excludedActivityTypes = excludedActivityTypes
    }

    public func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        controller.excludedActivityTypes = excludedActivityTypes
        return controller
    }

    public func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

// MARK: - Quiet 3-Tone Editorial Monograph Haskell Syntax Palette & Highlighter
// Inspired by Linear / Stripe / Apple Developer Docs / iA Writer (every token verified >= 4.8:1 WCAG AA).

public struct EditorialSyntaxPalette: Sendable, Equatable {
    /// Identifiers & punctuation (primary ink).
    public let ink: Color
    /// Language keywords (`let`, `in`, `where`, `data`, `newtype`, `class`, `instance`, `case`, `of`, `deriving`).
    public let keyword: Color
    /// Types & data constructors (`Maybe`, `Int`, `Functor`, `Just`, `String`).
    public let typeName: Color
    /// Strings, characters & numeric literals (quiet cohesive warm umber/sand).
    public let literal: Color
    /// Symbolic Haskell operators (`::`, `->`, `=>`, `>>=`, `<$>`, `<*>`).
    public let `operator`: Color
    /// Line/block comments & GHC pragmas (calm muted slate).
    public let comment: Color

    public init(
        ink: Color,
        keyword: Color,
        typeName: Color,
        literal: Color,
        operator: Color,
        comment: Color
    ) {
        self.ink = ink
        self.keyword = keyword
        self.typeName = typeName
        self.literal = literal
        self.operator = `operator`
        self.comment = comment
    }

    /// Quiet 3-Tone Monograph Syntax for Light alabaster code wells (`#F2F1EC`).
    /// Routed directly through `EditorialRasterColors` single source of truth (WCAG >= 4.8:1 verified).
    public static let light: EditorialSyntaxPalette = {
        let r = EditorialRasterColors.resolve(isDark: false, isHighContrast: false)
        return EditorialSyntaxPalette(
            ink: Color(uiColor: r.codeInk),
            keyword: Color(uiColor: r.keyword),
            typeName: Color(uiColor: r.typeName),
            literal: Color(uiColor: r.literal),
            operator: Color(uiColor: r.operatorColor),
            comment: Color(uiColor: r.comment)
        )
    }()

    /// Quiet 3-Tone Monograph Syntax for Dark obsidian code wells (`#11151E`).
    /// Routed directly through `EditorialRasterColors` single source of truth (WCAG >= 4.8:1 verified).
    public static let dark: EditorialSyntaxPalette = {
        let r = EditorialRasterColors.resolve(isDark: true, isHighContrast: false)
        return EditorialSyntaxPalette(
            ink: Color(uiColor: r.codeInk),
            keyword: Color(uiColor: r.keyword),
            typeName: Color(uiColor: r.typeName),
            literal: Color(uiColor: r.literal),
            operator: Color(uiColor: r.operatorColor),
            comment: Color(uiColor: r.comment)
        )
    }()

    /// Dynamic Light/Dark & High-Contrast adaptive syntax palette backed by `EditorialAdaptiveColors`.
    /// Resolved natively by UIKit/CoreAnimation in < 1 frame with ZERO `AttributedString` rebuilds.
    public static let adaptive = EditorialSyntaxPalette(
        ink: EditorialAdaptiveColors.codeInk,
        keyword: EditorialAdaptiveColors.syntaxKeyword,
        typeName: EditorialAdaptiveColors.syntaxType,
        literal: EditorialAdaptiveColors.syntaxLiteral,
        operator: EditorialAdaptiveColors.syntaxOperator,
        comment: EditorialAdaptiveColors.syntaxComment
    )

    public static func resolved(onDarkWell: Bool) -> EditorialSyntaxPalette {
        onDarkWell ? .dark : .light
    }
}

public enum HaskellSyntaxHighlighter {
    public enum SyntaxTokenKind: Hashable, Sendable {
        case plain
        case keyword
        case typeName
        case literal
        case `operator`
        case comment
    }

    public struct SyntaxToken: Hashable, Sendable {
        public let kind: SyntaxTokenKind
        public let text: String

        public init(kind: SyntaxTokenKind, text: String) {
            self.kind = kind
            self.text = text
        }
    }

    private final class CacheBox: @unchecked Sendable {
        let lock = NSLock()
        var tokenCache: [String: [SyntaxToken]] = [:]
        var tokenOrder: [String] = []
        var adaptiveCache: [String: AttributedString] = [:]
        var adaptiveOrder: [String] = []
    }

    private static let cache = CacheBox()
    private static let maxEntries = 1024
    private static let evictionBatchSize = 256

    /// Returns the calibrated Quiet 3-Tone Editorial Monograph syntax palette for the given well polarity.
    public static func syntaxPalette(onDarkWell: Bool) -> EditorialSyntaxPalette {
        EditorialSyntaxPalette.resolved(onDarkWell: onDarkWell)
    }

    /// Returns the dynamic Light/Dark theme-invariant syntax palette.
    public static var adaptiveSyntaxPalette: EditorialSyntaxPalette {
        .adaptive
    }

    private static let keywords: Set<String> = [
        "module", "where", "import", "qualified", "as", "hiding",
        "data", "newtype", "type", "class", "instance", "deriving",
        "stock", "anyclass", "via",
        "let", "in", "case", "of", "if", "then", "else", "do", "forall",
        "infix", "infixl", "infixr", "family", "default"
    ]

    private static let operatorScalars: Set<Character> = [
        ":", "!", "#", "$", "%", "&", "*", "+", ".", "/",
        "<", "=", ">", "?", "@", "\\", "^", "|", "-", "~"
    ]

    /// Lexes Haskell source into cached `[SyntaxToken]` ONCE per unique snippet (independent of theme & font size).
    public static func tokenize(_ code: String) -> [SyntaxToken] {
        guard !code.isEmpty else { return [] }

        cache.lock.lock()
        if let hit = cache.tokenCache[code] {
            cache.lock.unlock()
            return hit
        }
        cache.lock.unlock()

        let parsed = lexTokens(code)

        cache.lock.lock()
        if cache.tokenCache[code] == nil {
            if cache.tokenCache.count >= maxEntries {
                let removeCount = min(evictionBatchSize, cache.tokenOrder.count)
                if removeCount > 0 {
                    for idx in 0..<removeCount {
                        cache.tokenCache.removeValue(forKey: cache.tokenOrder[idx])
                    }
                    cache.tokenOrder.removeFirst(removeCount)
                } else {
                    for staleKey in cache.tokenCache.keys.prefix(evictionBatchSize) {
                        cache.tokenCache.removeValue(forKey: staleKey)
                    }
                }
            }
            cache.tokenOrder.append(code)
        }
        cache.tokenCache[code] = parsed
        cache.lock.unlock()

        return parsed
    }

    /// Returns a dynamic Light/Dark & font-scale invariant `AttributedString` for Haskell source.
    /// - Uses dynamic `UIColor`-backed `EditorialSyntaxPalette.adaptive` (0ms Light ↔ Dark switch, zero cache eviction).
    /// - Never bakes a fixed `.font` size into token runs so enclosing `Text.font(...)` scales instantaneously on `A- / 标准 / A+`.
    /// - Pass `bypassCache: true` for transient live-edited code (e.g. sequencer previews) so edits never evict cached Reader/Hackage highlights.
    public static func highlight(
        _ code: String,
        onDarkWell _: Bool = true,
        bypassCache: Bool = false
    ) -> AttributedString {
        guard !code.isEmpty else { return AttributedString("") }

        if bypassCache {
            return assembleAdaptiveAttributed(tokens: lexTokens(code))
        }

        cache.lock.lock()
        if let hit = cache.adaptiveCache[code] {
            cache.lock.unlock()
            return hit
        }
        cache.lock.unlock()

        let tokens = tokenize(code)
        let rendered = assembleAdaptiveAttributed(tokens: tokens)

        cache.lock.lock()
        if cache.adaptiveCache[code] == nil {
            if cache.adaptiveCache.count >= maxEntries {
                let removeCount = min(evictionBatchSize, cache.adaptiveOrder.count)
                if removeCount > 0 {
                    for idx in 0..<removeCount {
                        cache.adaptiveCache.removeValue(forKey: cache.adaptiveOrder[idx])
                    }
                    cache.adaptiveOrder.removeFirst(removeCount)
                } else {
                    for staleKey in cache.adaptiveCache.keys.prefix(evictionBatchSize) {
                        cache.adaptiveCache.removeValue(forKey: staleKey)
                    }
                }
            }
            cache.adaptiveOrder.append(code)
        }
        cache.adaptiveCache[code] = rendered
        cache.lock.unlock()

        return rendered
    }

    private static func assembleAdaptiveAttributed(tokens: [SyntaxToken]) -> AttributedString {
        let syntax = EditorialSyntaxPalette.adaptive
        var result = AttributedString()

        for token in tokens {
            var run = AttributedString(token.text)
            switch token.kind {
            case .plain:
                run.foregroundColor = syntax.ink
            case .keyword:
                run.foregroundColor = syntax.keyword
                run.inlinePresentationIntent = .stronglyEmphasized
            case .typeName:
                run.foregroundColor = syntax.typeName
            case .literal:
                run.foregroundColor = syntax.literal
            case .operator:
                run.foregroundColor = syntax.operator
            case .comment:
                run.foregroundColor = syntax.comment
            }
            result.append(run)
        }

        return result
    }

    private static func lexTokens(_ code: String) -> [SyntaxToken] {
        let chars = Array(code)
        let n = chars.count
        var tokens: [SyntaxToken] = []
        tokens.reserveCapacity(max(8, n / 6))
        var plainStart: Int? = nil
        var i = 0

        func flushPlain(upTo end: Int) {
            guard let start = plainStart, start < end else {
                plainStart = nil
                return
            }
            tokens.append(SyntaxToken(kind: .plain, text: String(chars[start..<end])))
            plainStart = nil
        }

        while i < n {
            let c = chars[i]

            // Line comment `-- ...`
            if c == "-", i + 1 < n, chars[i + 1] == "-" {
                flushPlain(upTo: i)
                let start = i
                while i < n && chars[i] != "\n" { i += 1 }
                tokens.append(SyntaxToken(kind: .comment, text: String(chars[start..<i])))
                continue
            }

            // Nested block comment `{- ... -}` or GHC pragma `{-# ... #-}`
            if c == "{", i + 1 < n, chars[i + 1] == "-" {
                flushPlain(upTo: i)
                let start = i
                var depth = 1
                i += 2
                while i < n && depth > 0 {
                    if chars[i] == "{", i + 1 < n, chars[i + 1] == "-" {
                        depth += 1
                        i += 2
                    } else if chars[i] == "-", i + 1 < n, chars[i + 1] == "}" {
                        depth -= 1
                        i += 2
                    } else {
                        i += 1
                    }
                }
                tokens.append(SyntaxToken(kind: .comment, text: String(chars[start..<i])))
                continue
            }

            // String literal `"..."`
            if c == "\"" {
                flushPlain(upTo: i)
                let start = i
                i += 1
                while i < n {
                    if chars[i] == "\\", i + 1 < n {
                        i += 2
                        continue
                    }
                    if chars[i] == "\"" {
                        i += 1
                        break
                    }
                    i += 1
                }
                tokens.append(SyntaxToken(kind: .literal, text: String(chars[start..<i])))
                continue
            }

            // Character literal `'a'`, `'@'`, `'\n'` (safe for DataKinds promoted constructors like `'True`)
            if c == "'" {
                if i + 2 < n, chars[i + 1] != "'", chars[i + 1] != "\n", chars[i + 1] != "\\", chars[i + 2] == "'" {
                    flushPlain(upTo: i)
                    tokens.append(SyntaxToken(kind: .literal, text: String(chars[i..<(i + 3)])))
                    i += 3
                    continue
                }
                if i + 3 < n, chars[i + 1] == "\\", chars[i + 2] != "\n", chars[i + 3] == "'" {
                    flushPlain(upTo: i)
                    tokens.append(SyntaxToken(kind: .literal, text: String(chars[i..<(i + 4)])))
                    i += 4
                    continue
                }
            }

            // Identifier / Keyword / Type constructor
            if c.isLetter || c == "_" {
                let start = i
                i += 1
                while i < n && (chars[i].isLetter || chars[i].isNumber || chars[i] == "_" || chars[i] == "'") {
                    i += 1
                }
                let word = String(chars[start..<i])
                if keywords.contains(word) {
                    flushPlain(upTo: start)
                    tokens.append(SyntaxToken(kind: .keyword, text: word))
                } else if let first = word.first, first.isUppercase {
                    flushPlain(upTo: start)
                    tokens.append(SyntaxToken(kind: .typeName, text: word))
                } else if plainStart == nil {
                    plainStart = start
                }
                continue
            }

            // Numeric literal
            if c.isNumber {
                flushPlain(upTo: i)
                let start = i
                i += 1
                while i < n && (chars[i].isNumber || chars[i] == ".") {
                    i += 1
                }
                tokens.append(SyntaxToken(kind: .literal, text: String(chars[start..<i])))
                continue
            }

            // Symbolic Haskell operators (`::`, `->`, `=>`, `<-`, `>>=`, `<$>`, `<*>`, `<|>`, `++`, `|`, `\`, etc.)
            if operatorScalars.contains(c) {
                flushPlain(upTo: i)
                let start = i
                i += 1
                while i < n && operatorScalars.contains(chars[i]) {
                    if chars[i] == "-", i + 1 < n, chars[i + 1] == "-" {
                        break
                    }
                    i += 1
                }
                tokens.append(SyntaxToken(kind: .operator, text: String(chars[start..<i])))
                continue
            }

            if plainStart == nil {
                plainStart = i
            }
            i += 1
        }

        flushPlain(upTo: n)
        return tokens
    }
}

// MARK: - Editorial Badge (Calm Monochrome Neutral by Default, Functional Semantics Only on Request)

public enum EditorialBadgeTone: Sendable {
    case neutral
    case accent
    case warn
    case fault
    case verified
}

public struct EditorialBadge: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let text: String
    public var tone: EditorialBadgeTone
    public var systemImage: String?

    public init(_ text: String, tone: EditorialBadgeTone = .neutral, systemImage: String? = nil) {
        self.text = text
        self.tone = tone
        self.systemImage = systemImage
    }

    public var body: some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.caption2)
            }
            Text(text)
                .font(EditorialFonts.monoBadge)
                .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .bold))
                .lineLimit(1)
        }
        .foregroundStyle(foregroundColor)
        .padding(.horizontal, 8.5)
        .padding(.vertical, 3.5)
        .background(
            Capsule()
                .fill(backgroundColor)
        )
        .overlay(
            Capsule()
                .strokeBorder(borderColor, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
        )
    }

    private var foregroundColor: Color {
        switch tone {
        case .neutral: return palette.secondaryInk
        case .accent: return palette.accent
        case .warn: return palette.warn
        case .fault: return palette.fault
        case .verified: return palette.verified
        }
    }

    private var backgroundColor: Color {
        switch tone {
        case .neutral: return palette.folio
        case .accent: return palette.accentTint
        case .warn: return palette.warnTint
        case .fault: return palette.faultTint
        case .verified: return palette.verifiedTint
        }
    }

    private var borderColor: Color {
        if palette.isHighContrast {
            return foregroundColor.opacity(0.55)
        }
        switch tone {
        case .neutral: return palette.hairline
        case .accent: return palette.accent.opacity(0.22)
        case .warn: return palette.warn.opacity(0.24)
        case .fault: return palette.fault.opacity(0.24)
        case .verified: return palette.verified.opacity(0.24)
        }
    }
}

// MARK: - Delicate 0.5pt Apple Hairline Divider

public struct HairlineDivider: View {
    @Environment(\.editorialPalette) private var palette

    public var structural: Bool
    public var color: Color?

    public init(structural: Bool = false, color: Color? = nil) {
        self.structural = structural
        self.color = color
    }

    public var body: some View {
        Rectangle()
            .fill(color ?? (structural ? palette.structuralRule : palette.hairline))
            .frame(height: palette.isHighContrast ? 1.0 : 0.5)
            .accessibilityHidden(true)
    }
}

// MARK: - Editorial Section Header

public struct EditorialSectionHeader<Accessory: View>: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let eyebrow: String?
    public let title: String
    public let subtitle: String?
    private let accessory: Accessory

    public init(
        eyebrow: String? = nil,
        title: String,
        subtitle: String? = nil,
        @ViewBuilder accessory: () -> Accessory
    ) {
        self.eyebrow = eyebrow
        self.title = title
        self.subtitle = subtitle
        self.accessory = accessory()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    if let eyebrow, !eyebrow.isEmpty {
                        Text(eyebrow)
                            .font(EditorialFonts.scaledCode(
                                11,
                                weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                scale: fontScale
                            ))
                            .foregroundStyle(palette.accent)
                            .textCase(.uppercase)
                    }

                    EditorialInlineText(
                        title,
                        font: EditorialFonts.scaledHeading(fontScale),
                        color: palette.ink,
                        codePointSize: 18,
                        lineSpacing: 2,
                        showCodeBackground: false
                    )
                }

                Spacer(minLength: 8)

                accessory
            }

            if let subtitle, !subtitle.isEmpty {
                EditorialInlineText(
                    subtitle,
                    font: EditorialFonts.scaledCaption(fontScale),
                    color: palette.secondaryInk,
                    codePointSize: 13.5,
                    lineSpacing: 3
                )
            }

            HairlineDivider()
                .padding(.top, 4)
        }
    }
}

public extension EditorialSectionHeader where Accessory == EmptyView {
    init(eyebrow: String? = nil, title: String, subtitle: String? = nil) {
        self.init(eyebrow: eyebrow, title: title, subtitle: subtitle) {
            EmptyView()
        }
    }
}

// MARK: - Horizontal Overflow Hint (Right-Edge Gradient Fade + Scroll Micro-Pill)

/// Subtle non-interactive trailing gradient fade (`28pt`) paired with an optional `"滑动 →"` micro-pill
/// that visually signals horizontal scrolling on overflowing code wells & wide strips, fading out once
/// the user reaches the trailing edge.
public struct StudioHorizontalOverflowHintView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public let fadeColor: Color
    public let tintColor: Color
    public let isVisible: Bool
    public let showPill: Bool
    public let fadeWidth: CGFloat

    public init(
        fadeColor: Color,
        tintColor: Color,
        isVisible: Bool,
        showPill: Bool = true,
        fadeWidth: CGFloat = 28
    ) {
        self.fadeColor = fadeColor
        self.tintColor = tintColor
        self.isVisible = isVisible
        self.showPill = showPill
        self.fadeWidth = fadeWidth
    }

    public var body: some View {
        ZStack(alignment: .topTrailing) {
            LinearGradient(
                stops: [
                    .init(color: fadeColor.opacity(0.0), location: 0.0),
                    .init(color: fadeColor.opacity(0.72), location: 0.55),
                    .init(color: fadeColor.opacity(0.96), location: 1.0)
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(width: fadeWidth)
            .frame(maxHeight: .infinity)

            if showPill {
                HStack(spacing: 2) {
                    Text("滑动")
                        .font(.system(size: 9.5, weight: .semibold))
                    Image(systemName: "arrow.right")
                        .font(.system(size: 8.5, weight: .bold))
                }
                .foregroundStyle(tintColor)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(
                    Capsule(style: .continuous)
                        .fill(fadeColor.opacity(0.92))
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(tintColor.opacity(0.28), lineWidth: 0.6)
                        )
                )
                .padding(.top, 6)
                .padding(.trailing, 6)
            }
        }
        .opacity(isVisible ? 1.0 : 0.0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: isVisible)
    }
}

// MARK: - Code Plate View (Sculpted Architectural Code Well — Zero Copy-Button Clutter)

public struct CodePlateView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight

    @State private var codeScrollSpaceId: UUID = UUID()
    @State private var codeViewportWidth: CGFloat = 0
    @State private var codeContentWidth: CGFloat = 0
    @State private var codeContentMaxX: CGFloat = 0

    public let title: String?
    public let code: String
    public let displayCode: String?
    public let description: String?
    public let expectedOutput: String?
    public let typeQuery: String?
    public let languageLabel: String
    public let codeFont: Font?
    public let showLineNumbers: Bool
    public let railColor: Color?
    public let onLookupTypeQuery: ((String) -> Void)?

    public init(
        title: String? = nil,
        code: String,
        displayCode: String? = nil,
        description: String? = nil,
        expectedOutput: String? = nil,
        typeQuery: String? = nil,
        languageLabel: String = "Haskell",
        codeFont: Font? = nil,
        showLineNumbers: Bool = true,
        railColor: Color? = nil,
        onLookupTypeQuery: ((String) -> Void)? = nil
    ) {
        self.title = title
        self.code = code
        self.displayCode = displayCode
        self.description = description
        self.expectedOutput = expectedOutput
        self.typeQuery = typeQuery
        self.languageLabel = languageLabel
        self.codeFont = codeFont
        self.showLineNumbers = showLineNumbers
        self.railColor = railColor
        self.onLookupTypeQuery = onLookupTypeQuery
    }

    public init(
        snippet: CodeSnippet,
        codeFont: Font? = nil,
        showLineNumbers: Bool = true,
        railColor: Color? = nil,
        onLookupTypeQuery: ((String) -> Void)? = nil
    ) {
        self.init(
            title: snippet.title,
            code: snippet.code,
            displayCode: snippet.displayCode,
            description: snippet.description,
            expectedOutput: snippet.expectedOutput,
            typeQuery: snippet.typeQuery,
            languageLabel: "Haskell",
            codeFont: codeFont,
            showLineNumbers: showLineNumbers,
            railColor: railColor,
            onLookupTypeQuery: onLookupTypeQuery
        )
    }

    private var normalizedTypeQuery: String? {
        guard let raw = typeQuery?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else {
            return nil
        }
        return raw
    }

    private var visibleCode: String {
        if let displayCode, !displayCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return displayCode
        }
        return code
    }

    private var lineCount: Int {
        var count = 1
        for scalar in visibleCode.unicodeScalars where scalar == "\n" {
            count += 1
        }
        return count
    }

    private var lineNumberText: String {
        (1...lineCount).map(String.init).joined(separator: "\n")
    }

    public var body: some View {
        let resolvedFont = codeFont ?? EditorialFonts.scaledCodeBody(fontScale)
        let resolvedLineSpacing = 4.5 * fontScale.codeScaleMultiplier
        let resolvedRail = railColor ?? palette.subtleCodeRail
        let shouldShowGutter = showLineNumbers && lineCount >= 2
        let highlighted = languageLabel.lowercased().contains("haskell")
            ? HaskellSyntaxHighlighter.highlight(visibleCode)
            : AttributedString(visibleCode)

        HStack(alignment: .top, spacing: 0) {
            // Sculptural architectural left accent rail
            Rectangle()
                .fill(resolvedRail)
                .frame(width: 2.5)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 0) {
                // Quiet architectural title bar (shown when a title, typeQuery lookup pill, or non-default language label adds meaning)
                let hasHeaderTitle = title != nil && !(title?.isEmpty ?? true)
                let lookupQuery = (onLookupTypeQuery != nil) ? normalizedTypeQuery : nil
                let isDefaultHaskell = languageLabel.lowercased().contains("haskell")
                if hasHeaderTitle || lookupQuery != nil || !isDefaultHaskell {
                    HStack(spacing: 8) {
                        if let title, !title.isEmpty {
                            EditorialInlineText(
                                title,
                                font: EditorialFonts.scaled(
                                    13,
                                    weight: EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .semibold),
                                    scale: fontScale
                                ),
                                color: palette.secondaryInk,
                                codePointSize: 12,
                                lineSpacing: 1,
                                lineLimit: 1,
                                showCodeBackground: false
                            )
                        } else if !languageLabel.isEmpty {
                            Text(languageLabel)
                                .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                                .foregroundStyle(palette.codeMuted)
                        }

                        Spacer(minLength: 8)

                        if let query = lookupQuery, let onLookupTypeQuery {
                            Button {
                                StudioHaptics.selection()
                                onLookupTypeQuery(query)
                            } label: {
                                HStack(spacing: 4) {
                                    Text("λ")
                                        .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale))
                                    Text(query)
                                        .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                }
                                .foregroundStyle(palette.accent)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(palette.accentTint, in: Capsule(style: .continuous))
                                .overlay(
                                    Capsule(style: .continuous)
                                        .strokeBorder(
                                            palette.accent.opacity(palette.isHighContrast ? 0.55 : 0.24),
                                            lineWidth: palette.isHighContrast ? 1.0 : 0.5
                                        )
                                )
                                .frame(maxWidth: 210, alignment: .trailing)
                                .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget, alignment: .trailing)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.96, pressedOpacity: 0.88))
                            .hoverEffect(.highlight)
                            .accessibilityLabel("在 Hackage 查询 \(query) 的类型签名")
                            .accessibilityHint("轻点跳转到 Hackage 类型检索")
                        }

                        if !languageLabel.isEmpty, hasHeaderTitle, !isDefaultHaskell {
                            Text(languageLabel)
                                .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                                .foregroundStyle(palette.codeMuted)
                                .lineLimit(1)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, lookupQuery != nil ? 3 : 9)
                    .background(palette.codeHeader)

                    HairlineDivider()
                }

                // Code surface with optional fixed monospace line-number margin (keeps .textSelection pure)
                HStack(alignment: .top, spacing: 0) {
                    if shouldShowGutter {
                        Text(lineNumberText)
                            .font(resolvedFont.monospacedDigit())
                            .foregroundStyle(palette.codeMuted.opacity(palette.isHighContrast ? 1.0 : 0.78))
                            .lineSpacing(resolvedLineSpacing)
                            .multilineTextAlignment(.trailing)
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.leading, 14)
                            .padding(.trailing, 10)
                            .padding(.vertical, 15)
                            .frame(maxHeight: .infinity, alignment: .topTrailing)
                            .background(palette.codeGutterBackground)
                            .accessibilityHidden(true)

                        Rectangle()
                            .fill(palette.hairline)
                            .frame(width: 0.5)
                            .accessibilityHidden(true)
                    }

                    // Horizontally scrollable code well (text remains selectable on long-press)
                    let showsOverflowHint =
                        codeViewportWidth > 1 &&
                        codeContentWidth > codeViewportWidth + 6 &&
                        codeContentMaxX > codeViewportWidth + 6

                    ScrollView(.horizontal, showsIndicators: true) {
                        Text(highlighted)
                            .font(resolvedFont)
                            .foregroundStyle(palette.codeInk)
                            .lineSpacing(resolvedLineSpacing)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.leading, shouldShowGutter ? 14 : 18)
                            .padding(.trailing, 18)
                            .padding(.vertical, 15)
                            .onGeometryChange(for: CGRect.self) { proxy in
                                proxy.frame(in: .named(codeScrollSpaceId))
                            } action: { newFrame in
                                if abs(codeContentWidth - newFrame.width) >= 1 {
                                    codeContentWidth = newFrame.width
                                }
                                if abs(codeContentMaxX - newFrame.maxX) >= 1 {
                                    codeContentMaxX = newFrame.maxX
                                }
                            }
                    }
                    .coordinateSpace(name: codeScrollSpaceId)
                    .onGeometryChange(for: CGFloat.self) { proxy in
                        proxy.size.width
                    } action: { newWidth in
                        if abs(codeViewportWidth - newWidth) >= 1 {
                            codeViewportWidth = newWidth
                        }
                    }
                    .overlay(alignment: .trailing) {
                        StudioHorizontalOverflowHintView(
                            fadeColor: palette.codeWell,
                            tintColor: palette.codeMuted,
                            isVisible: showsOverflowHint,
                            showPill: true,
                            fadeWidth: 28
                        )
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .fixedSize(horizontal: false, vertical: true)

                // Optional expected output or concise description footer
                if (expectedOutput != nil && !(expectedOutput?.isEmpty ?? true)) ||
                    (description != nil && !(description?.isEmpty ?? true)) {
                    HairlineDivider()

                    VStack(alignment: .leading, spacing: 6) {
                        if let expectedOutput, !expectedOutput.isEmpty {
                            HStack(alignment: .top, spacing: 8) {
                                Text("输出")
                                    .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale))
                                    .foregroundStyle(palette.jade)
                                    .padding(.top, 2)
                                ScrollView(.horizontal, showsIndicators: false) {
                                    Text(expectedOutput)
                                        .font(EditorialFonts.scaledCodeCaption(fontScale))
                                        .foregroundStyle(palette.codeInk.opacity(0.92))
                                        .textSelection(.enabled)
                                }
                            }
                        }

                        if let description, !description.isEmpty {
                            EditorialInlineText(
                                description,
                                font: EditorialFonts.scaledFootnote(fontScale),
                                color: palette.codeMuted,
                                codePointSize: 12.5,
                                lineSpacing: 3
                            )
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(palette.codeHeader.opacity(0.38))
                }
            }
        }
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .fill(palette.codeWell)
        )
        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [palette.adaptiveCardTopBorder, palette.hairline],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: palette.isHighContrast ? 1.25 : 0.5
                )
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        .draggable(code)
    }
}

// MARK: - Pitfall Callout View (Editorial 3pt Vermilion Rail — Zero Copy-Button Clutter)

public struct PitfallCalloutView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let title: String
    public let bodyText: String
    public let wrongCode: String?
    public let rightCode: String?

    public init(
        title: String,
        body: String,
        wrongCode: String? = nil,
        rightCode: String? = nil
    ) {
        self.title = title
        self.bodyText = body
        self.wrongCode = wrongCode
        self.rightCode = rightCode
    }

    public init(pitfall: PitfallCallout) {
        self.init(
            title: pitfall.title,
            body: pitfall.body,
            wrongCode: pitfall.wrongCode,
            rightCode: pitfall.rightCode
        )
    }

    public var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Rectangle()
                .fill(palette.vermilion)
                .frame(width: 2.5)

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 7) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(palette.vermilion)
                        .accessibilityHidden(true)

                    EditorialInlineText(
                        "易错点 · \(title)",
                        font: EditorialFonts.scaled(
                            16.5,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        ),
                        color: palette.ink,
                        codePointSize: 14,
                        lineSpacing: 2,
                        showCodeBackground: false
                    )
                }

                EditorialInlineText(
                    bodyText,
                    font: EditorialFonts.scaledBody(fontScale),
                    color: palette.secondaryInk,
                    codePointSize: 14.5,
                    lineSpacing: 5
                )

                if hasContrastCode {
                    contrastCodeSection
                        .padding(.top, 2)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(palette.antiPatternSurface)
        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(palette.antiPatternBorder, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
    }

    private var hasContrastCode: Bool {
        let hasWrong = !(wrongCode?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        let hasRight = !(rightCode?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        return hasWrong || hasRight
    }

    @ViewBuilder
    private var contrastCodeSection: some View {
        if horizontalSizeClass == .regular,
           let wrongCode, !wrongCode.isEmpty,
           let rightCode, !rightCode.isEmpty {
            HStack(alignment: .top, spacing: 12) {
                contrastBlock(label: "常见误写", code: wrongCode, isWrong: true)
                contrastBlock(label: "地道写法", code: rightCode, isWrong: false)
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                if let wrongCode, !wrongCode.isEmpty {
                    contrastBlock(label: "常见误写", code: wrongCode, isWrong: true)
                }
                if let rightCode, !rightCode.isEmpty {
                    contrastBlock(label: "地道写法", code: rightCode, isWrong: false)
                }
            }
        }
    }

    private func contrastBlock(label: String, code: String, isWrong: Bool) -> some View {
        let accent = isWrong ? palette.vermilion : palette.jade

        return VStack(alignment: .leading, spacing: 8) {
            Label(label, systemImage: isWrong ? "xmark.circle.fill" : "checkmark.circle.fill")
                .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale))
                .foregroundStyle(accent)

            ScrollView(.horizontal, showsIndicators: false) {
                Text(HaskellSyntaxHighlighter.highlight(code))
                    .font(EditorialFonts.scaledCodeInline(fontScale))
                    .foregroundStyle(palette.ink)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                .fill(palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: EditorialMetrics.chipCornerRadius, style: .continuous)
                .strokeBorder(accent.opacity(palette.isHighContrast ? 0.55 : 0.22), lineWidth: palette.isHighContrast ? 1.25 : 0.5)
        )
        .draggable(code)
    }
}

// MARK: - Silky Fluid Disclosure Choreography (Reduce-Motion Safe)

/// Smoothly rotating disclosure chevron calibrated to `EditorialMotion.disclosure`.
public struct EditorialDisclosureChevron: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public let isExpanded: Bool
    public var tint: Color?

    public init(isExpanded: Bool, tint: Color? = nil) {
        self.isExpanded = isExpanded
        self.tint = tint
    }

    public var body: some View {
        Image(systemName: "chevron.down")
            .font(.caption.weight(.semibold))
            .foregroundStyle(tint ?? palette.mutedInk)
            .rotationEffect(.degrees(isExpanded ? 180 : 0))
            .animation(
                EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion),
                value: isExpanded
            )
            .accessibilityHidden(true)
    }
}

/// Standalone masked fluid reveal container for custom headers, sidebar outlines, and quiz explanations.
/// Uses `.clipped()` + weighted `EditorialMotion.disclosure` spring for silky height/opacity/offset reveals.
public struct EditorialFluidReveal<Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public let isExpanded: Bool
    private let content: () -> Content

    public init(
        isExpanded: Bool,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.isExpanded = isExpanded
        self.content = content
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if isExpanded {
                content()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .asymmetric(
                                insertion: .opacity
                                    .combined(with: .offset(y: -8))
                                    .combined(with: .scale(scale: 0.985, anchor: .top)),
                                removal: .opacity
                                    .combined(with: .offset(y: -6))
                            )
                    )
            }
        }
        .clipped()
        .animation(
            EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion),
            value: isExpanded
        )
    }
}

/// Reusable Apple-grade fluid disclosure combining a tactile >=44pt header button, smoothly rotating chevron,
/// built-in `StudioHaptics.selection()`, and masked `.clipped()` spring height/opacity/offset reveal
/// (with optional `instantBodySwap` for heavy video/Lottie drawers like `原理动态演示`).
public struct EditorialFluidDisclosure<Header: View, Content: View>: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Binding public var isExpanded: Bool
    public var showChevron: Bool
    public var chevronTint: Color?
    public var headerPadding: EdgeInsets
    public var contentSpacing: CGFloat
    public var showDividerWhenExpanded: Bool
    public var instantBodySwap: Bool
    public var accessibilityExpandLabel: String?
    public var accessibilityCollapseLabel: String?

    private let header: (Bool) -> Header
    private let content: () -> Content

    public init(
        isExpanded: Binding<Bool>,
        showChevron: Bool = true,
        chevronTint: Color? = nil,
        headerPadding: EdgeInsets = EdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14),
        contentSpacing: CGFloat = 0,
        showDividerWhenExpanded: Bool = false,
        instantBodySwap: Bool = false,
        accessibilityExpandLabel: String? = nil,
        accessibilityCollapseLabel: String? = nil,
        @ViewBuilder header: @escaping (Bool) -> Header,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self._isExpanded = isExpanded
        self.showChevron = showChevron
        self.chevronTint = chevronTint
        self.headerPadding = headerPadding
        self.contentSpacing = contentSpacing
        self.showDividerWhenExpanded = showDividerWhenExpanded
        self.instantBodySwap = instantBodySwap
        self.accessibilityExpandLabel = accessibilityExpandLabel
        self.accessibilityCollapseLabel = accessibilityCollapseLabel
        self.header = header
        self.content = content
    }

    public init(
        isExpanded: Binding<Bool>,
        showChevron: Bool = true,
        chevronTint: Color? = nil,
        headerPadding: EdgeInsets = EdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14),
        contentSpacing: CGFloat = 0,
        showDividerWhenExpanded: Bool = false,
        instantBodySwap: Bool = false,
        accessibilityExpandLabel: String? = nil,
        accessibilityCollapseLabel: String? = nil,
        @ViewBuilder header: @escaping () -> Header,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.init(
            isExpanded: isExpanded,
            showChevron: showChevron,
            chevronTint: chevronTint,
            headerPadding: headerPadding,
            contentSpacing: contentSpacing,
            showDividerWhenExpanded: showDividerWhenExpanded,
            instantBodySwap: instantBodySwap,
            accessibilityExpandLabel: accessibilityExpandLabel,
            accessibilityCollapseLabel: accessibilityCollapseLabel,
            header: { _ in header() },
            content: content
        )
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: contentSpacing) {
            Button {
                StudioHaptics.selection()
                if reduceMotion || instantBodySwap {
                    isExpanded.toggle()
                } else {
                    withAnimation(EditorialMotion.disclosure) {
                        isExpanded.toggle()
                    }
                }
            } label: {
                HStack(alignment: .center, spacing: 10) {
                    header(isExpanded)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if showChevron {
                        EditorialDisclosureChevron(
                            isExpanded: isExpanded,
                            tint: chevronTint ?? palette.mutedInk
                        )
                    }
                }
                .padding(headerPadding)
                .frame(minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.985, pressedOpacity: 0.88))
            .hoverEffect(.highlight)
            .modifier(DisclosureAccessibilityLabelModifier(
                isExpanded: isExpanded,
                expandLabel: accessibilityExpandLabel,
                collapseLabel: accessibilityCollapseLabel
            ))

            if instantBodySwap {
                if isExpanded {
                    VStack(alignment: .leading, spacing: 0) {
                        if showDividerWhenExpanded {
                            HairlineDivider()
                        }
                        content()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transaction { tx in
                        tx.animation = nil
                    }
                }
            } else {
                EditorialFluidReveal(isExpanded: isExpanded) {
                    VStack(alignment: .leading, spacing: 0) {
                        if showDividerWhenExpanded {
                            HairlineDivider()
                        }
                        content()
                    }
                }
            }
        }
        .animation(
            instantBodySwap ? nil : EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion),
            value: isExpanded
        )
    }
}

private struct DisclosureAccessibilityLabelModifier: ViewModifier {
    let isExpanded: Bool
    let expandLabel: String?
    let collapseLabel: String?

    func body(content: Content) -> some View {
        if let label = isExpanded ? collapseLabel : expandLabel {
            content.accessibilityLabel(label)
        } else {
            content
        }
    }
}

// MARK: - Paused-By-Default Museum-Grade Concept Media Card (Lottie + Manim HD Video)

/// Thread-safe async thumbnail cache for Manim HD videos.
/// Generates crisp static preview frames off-main-thread so `AVPlayer` is NEVER mounted during scrolling.
private enum ManimVideoPosterCache {
    private final class CacheBox: @unchecked Sendable {
        let cache: NSCache<NSString, UIImage> = {
            let c = NSCache<NSString, UIImage>()
            c.countLimit = 16
            return c
        }()
    }

    private static let box = CacheBox()

    static func cachedPoster(for url: URL) -> UIImage? {
        box.cache.object(forKey: url.path as NSString)
    }

    static func generatePoster(for url: URL) async -> UIImage? {
        let key = url.path as NSString
        if let existing = box.cache.object(forKey: key) {
            return existing
        }

        let generated: UIImage? = await Task.detached(priority: .utility) {
            let asset = AVURLAsset(url: url)
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 1920, height: 1080)
            generator.requestedTimeToleranceBefore = CMTime(seconds: 0.25, preferredTimescale: 600)
            generator.requestedTimeToleranceAfter = CMTime(seconds: 0.25, preferredTimescale: 600)

            let durationSeconds: Double
            if let duration = try? await asset.load(.duration), duration.isNumeric, duration.seconds.isFinite {
                durationSeconds = max(duration.seconds, 1.0)
            } else {
                durationSeconds = 36.0
            }

            // Sample ~21% into the 3-act 36s explainer video (~7.6s, right when Act 1's diagram and
            // numbered ① ② ③ callout badges are fully visible) so the static poster explains at a glance.
            let sampleSeconds = min(max(durationSeconds * 0.21, 3.0), max(durationSeconds - 1.0, 0.5))
            let targetTime = CMTime(seconds: sampleSeconds, preferredTimescale: 600)

            if let cg = try? await generator.image(at: targetTime).image {
                return UIImage(cgImage: cg)
            }
            if let fallback = try? await generator.image(at: .zero).image {
                return UIImage(cgImage: fallback)
            }
            return nil
        }.value

        if let generated {
            box.cache.setObject(generated, forKey: key)
        }
        return generated
    }
}

/// Calm, paused-by-default Swiss-Japanese monograph figure card rendering BOTH:
/// - Interactive Lottie concept diagrams (zero `TimelineView` when paused, play/pause + scrubber on demand)
/// - Manim HD concept videos (off-main-thread static poster thumbnail when idle; mounts `AVPlayer`/`VideoPlayer`
///   ONLY when tapped and releases it immediately on pause, `.onDisappear`, tab switch via `WorkspaceActiveModeGuard`, or backgrounding).
public struct EditorialConceptMediaCard: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.owningWorkspaceMode) private var owningWorkspaceMode
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let item: AnimationManifestItem
    public var mediaURL: URL?
    public var showDescription: Bool
    public var compact: Bool

    // Lottie interactive playback state (paused by default -> 0 idle CPU/GPU)
    @State private var isLottiePlaying: Bool = false
    @State private var lottieProgress: Double = 0.56
    @State private var lottieSpeedIndex: Int = 1
    @State private var wasLottiePlayingBeforeScrub: Bool = false
    @State private var lottieMeta: LottieAnimationData?
    @State private var lottieJumpTask: Task<Void, Never>?

    // Video lazy-mount state (AVPlayer is strictly nil unless actively playing!)
    @State private var videoPoster: UIImage?
    @State private var activePlayer: AVPlayer?
    @State private var videoEndTask: Task<Void, Never>?
    @State private var videoTimeObserver: Any?
    @State private var activeStoryBeatId: String?
    @State private var videoSessionToken: Int = 0

    // Calm educational playback speeds defaulting to 0.65× so learners can read each moving step unhurriedly
    private static let speedOptions: [Double] = [0.5, 0.65, 1.0]

    public init(
        item: AnimationManifestItem,
        mediaURL: URL? = nil,
        showDescription: Bool = true,
        compact: Bool = false
    ) {
        self.item = item
        self.mediaURL = mediaURL
        self.showDescription = showDescription
        self.compact = compact
        if item.isLottie {
            let loop: LottieLoopMode = item.resourceName.contains("seal") ? .playOnce : .loop
            _lottieProgress = State(initialValue: LottieAnimationView.representativeStaticProgress(
                for: item.resourceName,
                loopMode: loop
            ))
            if let cached = LottieCache.shared.cachedAnimation(named: item.resourceName) {
                _lottieMeta = State(initialValue: cached)
            }
        }
    }

    private var resolvedVideoURL: URL? {
        if let mediaURL { return mediaURL }
        guard item.isVideo else { return nil }
        return CurriculumRepository.resolveMediaURL(forResource: item.resourceName)
    }

    private var lottieLoopMode: LottieLoopMode {
        item.resourceName.contains("seal") ? .playOnce : .loop
    }

    private var lottieSpeed: Double {
        Self.speedOptions[lottieSpeedIndex % Self.speedOptions.count]
    }

    private var lottieSpeedLabel: String {
        Self.speedLabel(for: lottieSpeed)
    }

    private static func speedLabel(for speed: Double) -> String {
        if abs(speed - 0.5) < 0.01 { return "0.5×" }
        if abs(speed - 0.65) < 0.01 { return "0.65×" }
        return "1.0×"
    }

    private func activeLottieBeatIndex(in beats: [ConceptStoryBeat]) -> Int {
        guard !beats.isEmpty else { return 0 }
        let clamped = min(max(lottieProgress, 0.0), 1.0)
        var matched = 0
        for (idx, beat) in beats.enumerated() where clamped + 0.005 >= beat.startSeconds {
            matched = idx
        }
        return matched
    }

    private var lottieAspectRatio: CGFloat {
        guard let meta = lottieMeta, meta.height > 0 else { return 16.0 / 9.0 }
        return CGFloat(meta.width / meta.height)
    }

    private var isActivelyPlaying: Bool {
        item.isVideo ? (activePlayer != nil) : isLottiePlaying
    }

    private var railAccent: Color {
        isActivelyPlaying ? palette.accent : palette.subtleCodeRail
    }

    public var body: some View {
        if item.isMastheadOrChromeAsset {
            EmptyView()
        } else {
            VStack(alignment: .leading, spacing: compact ? 12 : 14) {
                headerSection

                if item.isVideo {
                    manimVideoStage
                } else {
                    lottieFigureStage
                    if let beats = item.storyBeats, !beats.isEmpty {
                        lottieSynchronizedCaptionStrip(beats)
                    }
                    lottieControlsBar
                }

                if let takeaway = item.keyTakeaway, !takeaway.isEmpty {
                    keyTakeawaySection(takeaway)
                }

                if let beats = item.storyBeats, !beats.isEmpty {
                    storyBeatsSection(beats)
                } else if showDescription && !item.description.isEmpty {
                    EditorialInlineText(
                        item.description,
                        font: EditorialFonts.scaledFootnote(fontScale),
                        color: palette.secondaryInk,
                        codePointSize: 12.5,
                        lineSpacing: 4,
                        showCodeBackground: false
                    )
                    .fixedSize(horizontal: false, vertical: true)
                }

                if !item.concepts.isEmpty {
                    conceptTagsStrip
                }
            }
            .padding(compact ? 14 : 18)
            .padding(.leading, 2.5)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .overlay(alignment: .leading) {
                Rectangle()
                    .fill(railAccent)
                    .frame(width: 2.5)
                    .animation(
                        EditorialMotion.resolve(EditorialMotion.heroMorph, reduceMotion: reduceMotion),
                        value: isActivelyPlaying
                    )
                    .accessibilityHidden(true)
            }
            .background(palette.folio)
            .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
            )
            .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
            .task(id: item.id) {
                lottieJumpTask?.cancel()
                lottieJumpTask = nil
                isLottiePlaying = false
                teardownVideoPlayer()

                if item.isLottie {
                    if let cached = LottieCache.shared.cachedAnimation(named: item.resourceName) {
                        lottieMeta = cached
                    } else {
                        lottieMeta = await LottieCache.shared.animationAsync(named: item.resourceName)
                    }
                    lottieProgress = LottieAnimationView.representativeStaticProgress(
                        for: item.resourceName,
                        loopMode: lottieLoopMode
                    )
                } else if item.isVideo, let url = resolvedVideoURL {
                    if let cached = ManimVideoPosterCache.cachedPoster(for: url) {
                        videoPoster = cached
                    } else {
                        videoPoster = await ManimVideoPosterCache.generatePoster(for: url)
                    }
                }
            }
            .background {
                if activePlayer != nil || isLottiePlaying {
                    WorkspaceActiveModeGuard(owningMode: owningWorkspaceMode) {
                        pauseAndReleaseActivePlayback()
                    }
                }
            }
            .onDisappear {
                pauseAndReleaseActivePlayback()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active {
                    pauseAndReleaseActivePlayback()
                }
            }
            .accessibilityElement(children: .contain)
        }
    }

    // MARK: Header

    private var cleanedSubtitle: String {
        item.subtitle
            .replacingOccurrences(of: " · 三幕慢速高清精讲（含画内标注）", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var headerSection: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                EditorialInlineText(
                    item.title,
                    font: EditorialFonts.scaled(
                        compact ? 15.5 : 17,
                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                        design: .serif,
                        scale: fontScale
                    ),
                    color: palette.ink,
                    codePointSize: compact ? 14 : 15,
                    lineSpacing: 2,
                    showCodeBackground: false
                )

                if !cleanedSubtitle.isEmpty {
                    EditorialInlineText(
                        cleanedSubtitle,
                        font: EditorialFonts.scaledFootnote(fontScale),
                        color: palette.secondaryInk,
                        codePointSize: 12,
                        lineSpacing: 2,
                        showCodeBackground: false
                    )
                }
            }

            Spacer(minLength: 8)

            if item.isVideo && activePlayer != nil {
                Button {
                    teardownVideoPlayer()
                } label: {
                    Label("收起", systemImage: "stop.circle")
                        .font(EditorialFonts.scaled(12.5, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(palette.linen, in: Capsule())
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.96, pressedOpacity: 0.88))
                .hoverEffect(.highlight)
                .accessibilityLabel("停止并释放视频播放器")
            } else if !item.durationLabel.isEmpty {
                Text(item.durationLabel)
                    .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.mutedInk)
                    .padding(.top, 3)
            }
        }
    }

    // MARK: Manim HD Video Stage (Zero AVPlayer Until Tapped, Strictly Locked 16:9)

    private var manimVideoStage: some View {
        Color.clear
            .aspectRatio(16.0 / 9.0, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .overlay {
                if let player = activePlayer {
                    VideoPlayer(player: player)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    Button {
                        startVideoPlayback()
                    } label: {
                        ZStack {
                            Color(uiColor: EditorialRasterColors.resolve(isDark: true, isHighContrast: false).canvas)

                            if let poster = videoPoster {
                                Image(uiImage: poster)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                    .clipped()
                            } else {
                                VStack(spacing: 8) {
                                    Image(systemName: "film")
                                        .font(.title2)
                                        .foregroundStyle(Color.white.opacity(0.45))
                                    Text(item.subtitle)
                                        .font(EditorialFonts.scaledCode(12, scale: fontScale))
                                        .foregroundStyle(Color.white.opacity(0.65))
                                        .lineLimit(1)
                                }
                                .padding(20)
                            }

                            // Subtle dark vignette at bottom edge for crisp contrast on duration pill
                            LinearGradient(
                                colors: [.clear, Color.black.opacity(0.42)],
                                startPoint: .center,
                                endPoint: .bottom
                            )
                            .allowsHitTesting(false)

                            // Sculpted center Play medallion
                            ZStack {
                                Circle()
                                    .fill(Color.black.opacity(0.56))
                                    .frame(width: compact ? 50 : 58, height: compact ? 50 : 58)
                                    .overlay(
                                        Circle()
                                            .strokeBorder(Color.white.opacity(0.32), lineWidth: 1)
                                    )
                                Image(systemName: "play.fill")
                                    .font(.system(size: compact ? 19 : 22, weight: .semibold))
                                    .foregroundStyle(Color.white)
                                    .offset(x: 2)
                            }
                            .accessibilityHidden(true)

                            // Bottom-right quiet duration badge (center Play medallion already signals tap-to-play)
                            if !item.durationLabel.isEmpty {
                                VStack {
                                    Spacer()
                                    HStack {
                                        Spacer()
                                        Text(item.durationLabel)
                                            .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale).monospacedDigit())
                                            .foregroundStyle(Color.white.opacity(0.92))
                                            .padding(.horizontal, 9)
                                            .padding(.vertical, 4)
                                            .background(Color.black.opacity(0.58), in: Capsule())
                                            .overlay(
                                                Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
                                            )
                                    }
                                    .padding(10)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
                    }
                    .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.985, pressedOpacity: 0.90))
                    .hoverEffect(.highlight)
                    .disabled(resolvedVideoURL == nil)
                    .accessibilityLabel("播放 \(item.title)，时长 \(item.durationLabel)")
                    .accessibilityHint("轻点开始播放 Manim 高清概念短片")
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: 0.5)
            )
            .frame(maxWidth: compact ? .infinity : 676)
            .frame(maxWidth: .infinity, alignment: .center)
    }

    // MARK: Lottie Concept Stage (Zero TimelineView When Paused)

    private var lottieFigureStage: some View {
        Color.clear
            .aspectRatio(lottieAspectRatio, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .overlay {
                ZStack(alignment: .bottomTrailing) {
                    AdaptiveConceptLottieLeaf(
                        resourceName: item.resourceName,
                        loopMode: lottieLoopMode,
                        speed: lottieSpeed,
                        isPlaying: isLottiePlaying,
                        fallbackIsDark: palette.isDark,
                        isAdaptivePalette: palette.isAdaptive,
                        progress: $lottieProgress
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        toggleLottiePlayback()
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(item.title) 交互动效图解")
                    .accessibilityValue(item.subtitle)
                    .accessibilityHint(isLottiePlaying ? "轻点暂停动效" : "轻点播放动效")

                    if reduceMotion {
                        Label("减弱动态", systemImage: "hand.draw")
                            .font(EditorialFonts.scaled(11, weight: .medium, scale: fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(palette.folio.opacity(0.92), in: Capsule())
                            .overlay(Capsule().strokeBorder(palette.hairline, lineWidth: 0.5))
                            .padding(10)
                            .allowsHitTesting(false)
                    }
                }
            }
            .background(palette.codeWell)
            .clipShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: 0.5)
            )
            .frame(maxWidth: compact ? .infinity : 676)
            .frame(maxWidth: .infinity, alignment: .center)
    }

    private func lottieSynchronizedCaptionStrip(_ beats: [ConceptStoryBeat]) -> some View {
        let activeIdx = activeLottieBeatIndex(in: beats)
        let activeBeat = beats[activeIdx]

        return VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .center, spacing: 8) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(palette.accent)
                        .frame(width: 6, height: 6)
                        .accessibilityHidden(true)

                    Text("\(activeBeat.timeRange) / \(beats.count)")
                        .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(palette.accent)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(palette.folio.opacity(0.84), in: Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(palette.accent.opacity(0.28), lineWidth: 0.5)
                )

                Spacer(minLength: 6)

                Text("\(Int((lottieProgress * 100).rounded()))%")
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.mutedInk)
            }

            EditorialInlineText(
                activeBeat.title,
                font: EditorialFonts.scaled(
                    compact ? 13 : 13.5,
                    weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                    scale: fontScale
                ),
                color: palette.accent,
                codePointSize: compact ? 12.5 : 13,
                lineSpacing: 2,
                alignment: .leading,
                showCodeBackground: false
            )
            .fixedSize(horizontal: false, vertical: true)

            EditorialInlineText(
                activeBeat.explanation,
                font: EditorialFonts.scaled(compact ? 12 : 12.5, scale: fontScale),
                color: palette.ink,
                codePointSize: compact ? 11.5 : 12,
                lineSpacing: 3,
                alignment: .leading,
                showCodeBackground: false
            )
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, 14)
        .padding(.trailing, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .leading) {
            Capsule()
                .fill(palette.accent)
                .frame(width: 3)
                .padding(.vertical, 8)
                .padding(.leading, 4)
                .accessibilityHidden(true)
        }
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(palette.accentTint)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(palette.accent.opacity(0.24), lineWidth: 0.75)
        )
        .frame(maxWidth: compact ? .infinity : 676)
        .frame(maxWidth: .infinity, alignment: .center)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("当前动态解说，\(activeBeat.timeRange)，\(activeBeat.title)，\(activeBeat.explanation)")
    }

    private var lottieControlsBar: some View {
        HStack(spacing: 8) {
            Button(action: toggleLottiePlayback) {
                Image(systemName: isLottiePlaying && !reduceMotion ? "pause.fill" : "play.fill")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentForeground)
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffectsRemoved(reduceMotion)
                    .frame(width: 34, height: 34)
                    .background(palette.accent, in: Circle())
                    .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.93, pressedOpacity: 0.90))
            .hoverEffect(.highlight)
            .disabled(reduceMotion)
            .accessibilityLabel(isLottiePlaying ? "暂停动态图解" : "播放动态图解")

            Button {
                StudioHaptics.selection()
                stepLottieFrame(delta: -12)
            } label: {
                Image(systemName: "backward.frame.fill")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(palette.ink)
                    .frame(width: 32, height: 32)
                    .background(palette.linen, in: Circle())
                    .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.93, pressedOpacity: 0.85))
            .hoverEffect(.highlight)
            .accessibilityLabel("后退步进")

            Button {
                StudioHaptics.selection()
                stepLottieFrame(delta: 12)
            } label: {
                Image(systemName: "forward.frame.fill")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(palette.ink)
                    .frame(width: 32, height: 32)
                    .background(palette.linen, in: Circle())
                    .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.93, pressedOpacity: 0.85))
            .hoverEffect(.highlight)
            .accessibilityLabel("前进步进")

            Slider(
                value: $lottieProgress,
                in: 0.0...1.0,
                onEditingChanged: { editing in
                    if editing {
                        lottieJumpTask?.cancel()
                        lottieJumpTask = nil
                        wasLottiePlayingBeforeScrub = isLottiePlaying
                        isLottiePlaying = false
                    } else if wasLottiePlayingBeforeScrub && !reduceMotion {
                        isLottiePlaying = true
                    }
                }
            )
            .tint(palette.accent)
            .accessibilityLabel("动态图解时间轴")
            .accessibilityValue("\(Int((lottieProgress * 100).rounded()))%")

            ViewThatFits(in: .horizontal) {
                lottieSpeedSelector
                lottieCompactSpeedPill
            }
        }
        .frame(maxWidth: compact ? .infinity : 676)
        .frame(maxWidth: .infinity, alignment: .center)
    }

    private var lottieCompactSpeedPill: some View {
        Button {
            StudioHaptics.selection()
            EditorialMotion.perform(EditorialMotion.tactilePress, reduceMotion: reduceMotion) {
                lottieSpeedIndex = (lottieSpeedIndex + 1) % Self.speedOptions.count
            }
        } label: {
            Text(lottieSpeedLabel)
                .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
                .foregroundStyle(palette.accent)
                .lineLimit(1)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(palette.linen, in: Capsule(style: .continuous))
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(palette.hairline, lineWidth: 0.5)
                )
                .frame(minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.95, pressedOpacity: 0.88))
        .hoverEffect(.highlight)
        .accessibilityLabel("切换倍速，当前 \(lottieSpeedLabel)")
    }

    private var lottieSpeedSelector: some View {
        HStack(spacing: 2) {
            ForEach(Array(Self.speedOptions.enumerated()), id: \.offset) { idx, option in
                let isSelected = (lottieSpeedIndex % Self.speedOptions.count) == idx
                let label = Self.speedLabel(for: option)

                Button {
                    guard lottieSpeedIndex != idx else { return }
                    StudioHaptics.selection()
                    EditorialMotion.perform(EditorialMotion.tactilePress, reduceMotion: reduceMotion) {
                        lottieSpeedIndex = idx
                    }
                } label: {
                    Text(label)
                        .font(
                            EditorialFonts.scaledCode(
                                compact ? 10.5 : 11,
                                weight: isSelected ? .semibold : .medium,
                                scale: fontScale
                            ).monospacedDigit()
                        )
                        .foregroundStyle(isSelected ? palette.accent : palette.secondaryInk)
                        .lineLimit(1)
                        .padding(.horizontal, compact ? 6 : 8)
                        .padding(.vertical, 5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(isSelected ? palette.folio : Color.clear)
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(isSelected ? palette.accent.opacity(0.32) : Color.clear, lineWidth: 0.5)
                        )
                        .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.95, pressedOpacity: 0.88))
                .hoverEffect(.highlight)
                .accessibilityLabel("播放速度 \(label)")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(palette.linen, in: Capsule(style: .continuous))
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.5)
        )
        .frame(minHeight: EditorialMetrics.minTapTarget)
        .fixedSize(horizontal: true, vertical: false)
    }

    // MARK: Synchronized Chinese Key Takeaway & Interactive 3-Act Breakdown

    private func keyTakeawaySection(_ takeaway: String) -> some View {
        EditorialInlineText(
            takeaway,
            font: EditorialFonts.scaled(compact ? 13 : 13.5, weight: .medium, scale: fontScale),
            color: palette.ink,
            codePointSize: compact ? 12.5 : 13,
            lineSpacing: 3.5,
            alignment: .leading,
            showCodeBackground: false
        )
        .fixedSize(horizontal: false, vertical: true)
        .padding(.leading, 11)
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .leading) {
            Capsule()
                .fill(item.isVideo ? palette.accent : palette.jade)
                .frame(width: 2.5)
                .padding(.vertical, 3)
                .accessibilityHidden(true)
        }
    }

    private func storyBeatsSection(_ beats: [ConceptStoryBeat]) -> some View {
        let activeVideoIndex = beats.firstIndex { $0.id == activeStoryBeatId }
        let activeLottieIndex = activeLottieBeatIndex(in: beats)

        return VStack(alignment: .leading, spacing: 0) {
            HairlineDivider()
                .padding(.bottom, 10)

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                HStack(spacing: 5) {
                    Image(systemName: item.isVideo ? "text.alignleft" : "list.number")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(palette.secondaryInk)
                        .accessibilityHidden(true)

                    Text(item.isVideo ? "分幕讲解" : "分步讲解")
                        .font(
                            EditorialFonts.scaled(
                                12,
                                weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                scale: fontScale
                            )
                        )
                        .foregroundStyle(palette.secondaryInk)
                }

                Spacer(minLength: 8)

                if item.isVideo, let activeVideoIndex, activePlayer != nil {
                    Text("\(activeVideoIndex + 1) / \(beats.count)")
                        .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(palette.accent)
                        .lineLimit(1)
                } else if !item.isVideo && isLottiePlaying {
                    Text("\(activeLottieIndex + 1) / \(beats.count)")
                        .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(palette.accent)
                        .lineLimit(1)
                }
            }
            .padding(.bottom, 8)

            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(beats.enumerated()), id: \.element.id) { idx, beat in
                    let isActive = item.isVideo
                        ? ((activePlayer != nil) && (activeStoryBeatId == beat.id))
                        : (idx == activeLottieIndex)

                    if idx > 0 {
                        HairlineDivider()
                    }

                    Button {
                        if item.isVideo {
                            seekAndPlayVideo(to: beat.startSeconds)
                        } else {
                            jumpLottie(to: beat)
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(alignment: .center, spacing: 6) {
                                Text(beat.timeRange)
                                    .font(
                                        EditorialFonts.scaledCode(
                                            11,
                                            weight: isActive ? .semibold : .medium,
                                            scale: fontScale
                                        ).monospacedDigit()
                                    )
                                    .foregroundStyle(isActive ? palette.accent : palette.mutedInk)

                                Spacer(minLength: 6)

                                Image(systemName: isActive ? (item.isVideo || isLottiePlaying ? "waveform" : "scope") : (item.isVideo ? "play.circle" : "arrow.right.circle"))
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(isActive ? palette.accent : palette.mutedInk.opacity(0.8))
                                    .accessibilityHidden(true)
                            }

                            EditorialInlineText(
                                beat.title,
                                font: EditorialFonts.scaled(
                                    compact ? 13 : 13.5,
                                    weight: EditorialFonts.weight(
                                        for: legibilityWeight,
                                        regular: .semibold,
                                        bold: .bold
                                    ),
                                    scale: fontScale
                                ),
                                color: isActive ? palette.accent : palette.ink,
                                codePointSize: compact ? 12.5 : 13,
                                lineSpacing: 2.5,
                                alignment: .leading,
                                showCodeBackground: false
                            )
                            .fixedSize(horizontal: false, vertical: true)

                            if let formula = beat.formula, !formula.isEmpty {
                                Text(formula)
                                    .font(
                                        EditorialFonts.scaledCode(
                                            compact ? 11.5 : 12,
                                            weight: .medium,
                                            scale: fontScale
                                        )
                                    )
                                    .foregroundStyle(isActive ? palette.accent : palette.codeAccent)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                            }

                            EditorialInlineText(
                                beat.explanation,
                                font: EditorialFonts.scaled(compact ? 12.5 : 13, scale: fontScale),
                                color: isActive ? palette.ink : palette.secondaryInk,
                                codePointSize: compact ? 12 : 12.5,
                                lineSpacing: 3.5,
                                alignment: .leading,
                                showCodeBackground: false
                            )
                            .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.leading, 13)
                        .padding(.trailing, 8)
                        .padding(.vertical, compact ? 10 : 11)
                        .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
                        .overlay(alignment: .leading) {
                            Capsule()
                                .fill(isActive ? palette.accent : Color.clear)
                                .frame(width: 2.5)
                                .padding(.vertical, 9)
                                .padding(.leading, 3)
                                .accessibilityHidden(true)
                        }
                        .background(
                            RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                .fill(isActive ? palette.accentTint : Color.clear)
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.99, pressedOpacity: 0.90))
                    .hoverEffect(.highlight)
                    .disabled(item.isVideo && resolvedVideoURL == nil)
                    .accessibilityLabel("\(beat.timeRange)，\(beat.title)")
                    .accessibilityValue(isActive ? (item.isVideo ? "正在播放" : "当前阶段") : beat.explanation)
                    .accessibilityHint(item.isVideo ? "轻点从 \(beat.timeRange) 开始播放本幕" : "轻点跳转到\(beat.timeRange)对应画面")
                }
            }
        }
    }

    private var conceptTagsStrip: some View {
        EditorialFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
            ForEach(item.concepts, id: \.self) { concept in
                Text(concept)
                    .font(EditorialFonts.scaledCode(11.5, scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(palette.canvas, in: Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
                    )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Playback Actions

    private func pauseAndReleaseActivePlayback() {
        lottieJumpTask?.cancel()
        lottieJumpTask = nil
        isLottiePlaying = false
        teardownVideoPlayer()
    }

    private func toggleLottiePlayback() {
        guard !reduceMotion else { return }
        lottieJumpTask?.cancel()
        lottieJumpTask = nil
        StudioHaptics.tap()
        if !isLottiePlaying && lottieLoopMode == .playOnce && lottieProgress >= 0.995 {
            lottieProgress = 0.0
        }
        EditorialMotion.perform(EditorialMotion.tactilePress, reduceMotion: reduceMotion) {
            isLottiePlaying.toggle()
        }
    }

    private func stepLottieFrame(delta: Double) {
        lottieJumpTask?.cancel()
        lottieJumpTask = nil
        isLottiePlaying = false
        let total = max(1.0, lottieMeta?.totalFrames ?? 240.0)
        let next = lottieProgress + (delta / total)
        if lottieLoopMode == .playOnce {
            lottieProgress = min(1.0, max(0.0, next))
        } else {
            var wrapped = next.truncatingRemainder(dividingBy: 1.0)
            if wrapped < 0.0 { wrapped += 1.0 }
            lottieProgress = wrapped
        }
    }

    private func jumpLottie(to beat: ConceptStoryBeat) {
        guard item.isLottie else { return }
        StudioHaptics.selection()
        lottieJumpTask?.cancel()
        lottieJumpTask = nil

        let wasPlaying = isLottiePlaying && !reduceMotion
        if wasPlaying {
            let playStart = min(max(beat.startSeconds, 0.0), 0.96)
            isLottiePlaying = false
            lottieJumpTask = Task { @MainActor in
                await Task.yield()
                guard !Task.isCancelled else { return }
                lottieProgress = playStart
                await Task.yield()
                guard !Task.isCancelled else { return }
                isLottiePlaying = true
                lottieJumpTask = nil
            }
        } else {
            // Land cleanly inside the peak visual showcase moment of the selected stage while staying paused.
            let showcaseOffset = 0.14
            lottieProgress = min(max(beat.startSeconds + showcaseOffset, 0.0), 0.96)
        }
    }

    private func resolvedStoryBeatId(for seconds: Double) -> String? {
        guard let beats = item.storyBeats, !beats.isEmpty else { return nil }
        guard seconds.isFinite else { return beats.first?.id }
        var matched = beats[0]
        for beat in beats where seconds + 0.15 >= beat.startSeconds {
            matched = beat
        }
        return matched.id
    }

    private func seekAndPlayVideo(to startSeconds: Double) {
        guard item.isVideo, resolvedVideoURL != nil else { return }
        StudioHaptics.selection()
        let clamped = max(0.0, startSeconds)
        if let player = activePlayer {
            activeStoryBeatId = resolvedStoryBeatId(for: clamped)
            let target = CMTime(seconds: clamped, preferredTimescale: 600)
            player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero)
            player.play()
        } else {
            startVideoPlayback(initialSeekSeconds: clamped)
        }
    }

    private func startVideoPlayback(initialSeekSeconds: Double? = nil) {
        guard let url = resolvedVideoURL else { return }
        teardownVideoPlayer()

        videoSessionToken &+= 1
        let sessionToken = videoSessionToken

        let playerItem = AVPlayerItem(url: url)
        let player = AVPlayer(playerItem: playerItem)
        player.actionAtItemEnd = .pause
        activePlayer = player

        let initialSeconds = max(0.0, initialSeekSeconds ?? 0.0)
        activeStoryBeatId = resolvedStoryBeatId(for: initialSeconds)

        if let beats = item.storyBeats, !beats.isEmpty {
            let beatsSnapshot = beats
            videoTimeObserver = player.addPeriodicTimeObserver(
                forInterval: CMTime(seconds: 0.25, preferredTimescale: 600),
                queue: .main
            ) { time in
                let sec = time.seconds
                guard sec.isFinite else { return }
                var matched = beatsSnapshot[0]
                for beat in beatsSnapshot where sec + 0.15 >= beat.startSeconds {
                    matched = beat
                }
                let matchedId = matched.id
                Task { @MainActor in
                    guard videoSessionToken == sessionToken, activePlayer != nil else { return }
                    if activeStoryBeatId != matchedId {
                        activeStoryBeatId = matchedId
                    }
                }
            }
        }

        if initialSeconds > 0.05 {
            let target = CMTime(seconds: initialSeconds, preferredTimescale: 600)
            player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero)
        }
        player.play()

        videoEndTask = Task { @MainActor in
            for await _ in NotificationCenter.default.notifications(
                named: .AVPlayerItemDidPlayToEndTime,
                object: playerItem
            ) {
                guard !Task.isCancelled, videoSessionToken == sessionToken else { return }
                teardownVideoPlayer()
                break
            }
        }
    }

    private func teardownVideoPlayer() {
        videoSessionToken &+= 1
        videoEndTask?.cancel()
        videoEndTask = nil
        if let player = activePlayer {
            if let observer = videoTimeObserver {
                player.removeTimeObserver(observer)
            }
            videoTimeObserver = nil
            player.pause()
            player.replaceCurrentItem(with: nil)
            activePlayer = nil
        } else {
            videoTimeObserver = nil
        }
        activeStoryBeatId = nil
    }
}

// MARK: - Responsive Wrapping Flow Layout (Zero Tag Clipping)

public struct EditorialFlowLayout: Layout {
    public var horizontalSpacing: CGFloat
    public var verticalSpacing: CGFloat

    public init(horizontalSpacing: CGFloat = 6, verticalSpacing: CGFloat = 6) {
        self.horizontalSpacing = horizontalSpacing
        self.verticalSpacing = verticalSpacing
    }

    public func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var rowHeight: CGFloat = 0
        var measuredWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(
                ProposedViewSize(width: maxWidth.isFinite ? maxWidth : nil, height: nil)
            )
            if currentX > 0 && currentX + size.width > maxWidth {
                currentX = 0
                currentY += rowHeight + verticalSpacing
                rowHeight = 0
            }
            measuredWidth = max(measuredWidth, currentX + size.width)
            rowHeight = max(rowHeight, size.height)
            currentX += size.width + horizontalSpacing
        }

        let totalHeight = subviews.isEmpty ? 0 : (currentY + rowHeight)
        let finalWidth = maxWidth.isFinite ? maxWidth : measuredWidth
        return CGSize(width: finalWidth, height: totalHeight)
    }

    public func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        let maxWidth = bounds.width
        var currentX = bounds.minX
        var currentY = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(ProposedViewSize(width: maxWidth, height: nil))
            if currentX > bounds.minX && currentX + size.width > bounds.maxX + 0.5 {
                currentX = bounds.minX
                currentY += rowHeight + verticalSpacing
                rowHeight = 0
            }
            subview.place(
                at: CGPoint(x: currentX, y: currentY),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: min(size.width, maxWidth), height: size.height)
            )
            rowHeight = max(rowHeight, size.height)
            currentX += size.width + horizontalSpacing
        }
    }
}

/// Isolated Lottie leaf resolving live dark mode when hosted inside an adaptive `EditorialPalette`
/// without forcing parent `ConceptMediaPlayerView` / `ChapterReaderView` rows to re-evaluate on theme switch.
private struct AdaptiveConceptLottieLeaf: View {
    @Environment(\.colorScheme) private var colorScheme

    let resourceName: String
    let loopMode: LottieLoopMode
    let speed: Double
    let isPlaying: Bool
    let fallbackIsDark: Bool
    let isAdaptivePalette: Bool
    @Binding var progress: Double

    var body: some View {
        LottieAnimationView(
            name: resourceName,
            loopMode: loopMode,
            speed: speed,
            isPlaying: isPlaying,
            isDarkTheme: isAdaptivePalette ? (colorScheme == .dark) : fallbackIsDark,
            progress: $progress
        )
    }
}

// MARK: - Raycast Floating Bottom HUD Toast (Non-Blocking Tactile Pill)

public struct StudioHudToastView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let toast: StudioHudToast

    @State private var didAppear: Bool = false

    public init(toast: StudioHudToast) {
        self.toast = toast
    }

    private var toneColor: Color {
        switch toast.tone {
        case .neutral: return palette.ink
        case .accent: return palette.accent
        case .jade: return palette.jade
        case .vermilion: return palette.vermilion
        }
    }

    private var iconWash: Color {
        switch toast.tone {
        case .neutral: return palette.linen
        case .accent: return palette.accentTint
        case .jade: return palette.jadeTint
        case .vermilion: return palette.vermilionTint
        }
    }

    private var badgeForeground: Color {
        switch toast.tone {
        case .jade: return palette.jade
        case .vermilion: return palette.vermilion
        case .accent: return palette.accent
        case .neutral: return palette.secondaryInk
        }
    }

    private var badgeBackground: Color {
        switch toast.tone {
        case .jade: return palette.jadeTint
        case .vermilion: return palette.vermilionTint
        case .accent: return palette.accentTint
        case .neutral: return palette.linen
        }
    }

    public var body: some View {
        let pillContent = HStack(spacing: 9) {
            ZStack {
                Circle()
                    .fill(iconWash)
                    .frame(width: 24, height: 24)
                Image(systemName: toast.icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(toneColor)
                    .symbolEffect(.bounce.up, value: didAppear)
                    .symbolEffectsRemoved(reduceMotion)
            }
            .accessibilityHidden(true)

            Text(toast.message)
                .font(EditorialFonts.captionProse)
                .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .semibold))
                .foregroundStyle(palette.ink)
                .lineLimit(1)

            if let badge = toast.badge, !badge.isEmpty {
                Text(badge)
                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced).monospacedDigit())
                    .foregroundStyle(badgeForeground)
                    .padding(.horizontal, 7.5)
                    .padding(.vertical, 3)
                    .background(badgeBackground, in: Capsule())
                    .lineLimit(1)
            }
        }
        .padding(.leading, 10)
        .padding(.trailing, toast.badge == nil ? 16 : 11)
        .padding(.vertical, 8)

        Group {
            if #available(iOS 26.0, *) {
                pillContent
                    .background(
                        palette.elevatedSurface.opacity(palette.isDark ? 0.62 : 0.72),
                        in: Capsule()
                    )
                    .glassEffect(.regular, in: Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(palette.hairline, lineWidth: 0.5)
                    )
                    .shadow(
                        color: Color.black.opacity(palette.isDark ? 0.42 : 0.14),
                        radius: 16,
                        x: 0,
                        y: 8
                    )
            } else {
                // Opaque sculpted studio capsule on iPadOS 17 with shape-attached shadow
                // (avoids live CABackdropLayer blur and offscreen composite shadow rasterization on A10X).
                pillContent
                    .background(
                        Capsule()
                            .fill(palette.elevatedSurface)
                            .shadow(
                                color: Color.black.opacity(palette.isDark ? 0.30 : 0.10),
                                radius: 6,
                                x: 0,
                                y: 3
                            )
                    )
                    .overlay(
                        Capsule()
                            .strokeBorder(
                                palette.isHighContrast ? palette.structuralRule : palette.hairline,
                                lineWidth: palette.isHighContrast ? 1.0 : 0.5
                            )
                    )
                    .studioTopHighlight(cornerRadius: StudioRadius.pill, palette: palette)
            }
        }
        .allowsHitTesting(false)
        .transition(
            reduceMotion
                ? .opacity
                : .asymmetric(
                    insertion: .move(edge: .bottom)
                        .combined(with: .opacity)
                        .combined(with: .scale(scale: 0.94)),
                    removal: .opacity
                        .combined(with: .scale(scale: 0.97))
                )
        )
        .onAppear {
            didAppear = true
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(toast.badge.map { "\(toast.message)，\($0)" } ?? toast.message)
    }
}

// MARK: - Raycast-Inspired Native iPadOS Tactile Haptic Engine

@MainActor
public enum StudioHaptics {
    private static let lightImpact = UIImpactFeedbackGenerator(style: .light)
    private static let mediumImpact = UIImpactFeedbackGenerator(style: .medium)
    private static let selectionGenerator = UISelectionFeedbackGenerator()
    private static let notificationGenerator = UINotificationFeedbackGenerator()

    /// Crisp light physical tap (bookmark ribbon, highlight, card flip, control toggle).
    public static func tap() {
        lightImpact.impactOccurred(intensity: 0.72)
    }

    /// Slightly fuller tactile confirmation (chapter jump, mode shift, drawer expansion).
    public static func impact() {
        mediumImpact.impactOccurred(intensity: 0.65)
    }

    /// Subtle detent tick (segmented toggle, filter chip, scrubber tick, step advance).
    public static func selection() {
        selectionGenerator.selectionChanged()
    }

    /// Celebratory tactile feedback (checkpoint solved, prediction correct, Typed Hole unified, card mastered).
    public static func success() {
        notificationGenerator.notificationOccurred(.success)
    }

    /// Gentle non-punitive tactile nudge paired with `EditorialShakeEffect` on an incorrect guess.
    public static func softError() {
        notificationGenerator.notificationOccurred(.warning)
    }
}

// MARK: - Brilliant Gentle Horizontal Shake Effect (Respects Reduce Motion)

public struct EditorialShakeEffect: GeometryEffect {
    public var animatableData: CGFloat
    public var amplitude: CGFloat
    public var shakesPerUnit: CGFloat

    public init(trigger: Int, amplitude: CGFloat = 7, shakesPerUnit: CGFloat = 3) {
        self.animatableData = CGFloat(trigger)
        self.amplitude = amplitude
        self.shakesPerUnit = shakesPerUnit
    }

    public init(animatableData: CGFloat, amplitude: CGFloat = 7, shakesPerUnit: CGFloat = 3) {
        self.animatableData = animatableData
        self.amplitude = amplitude
        self.shakesPerUnit = shakesPerUnit
    }

    public func effectValue(size: CGSize) -> ProjectionTransform {
        let translation = amplitude * sin(animatableData * .pi * 2 * shakesPerUnit)
        return ProjectionTransform(CGAffineTransform(translationX: translation, y: 0))
    }
}

private struct EditorialShakeModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let trigger: Int
    let amplitude: CGFloat

    func body(content: Content) -> some View {
        content
            .modifier(
                EditorialShakeEffect(
                    trigger: reduceMotion ? 0 : trigger,
                    amplitude: amplitude
                )
            )
            .animation(
                EditorialMotion.resolve(EditorialMotion.gentleShake, reduceMotion: reduceMotion),
                value: trigger
            )
    }
}

public extension View {
    /// Applies a gentle, non-punitive Brilliant-style horizontal spring shake when `trigger` increments.
    /// Automatically disables motion when `@Environment(\.accessibilityReduceMotion)` is enabled.
    func editorialShake(trigger: Int, amplitude: CGFloat = 7) -> some View {
        modifier(EditorialShakeModifier(trigger: trigger, amplitude: amplitude))
    }
}

// MARK: - Studio Architectural Motion Primitives (GPU-Composited, 60/120fps, Reduce-Motion Aware)

/// Subtle GPU-composited content-change settle modifier driven by `EditorialMotion.heroMorph`.
/// Makes switching chapters, patterns, Hackage symbols, scenarios, or cards feel weightlessly choreographed
/// without ever slowing down rapid browsing. Automatically degrades to an instant swap under Reduce Motion.
public struct StudioArchitecturalSettle<Key: Hashable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public let key: Key
    public let offsetY: CGFloat
    public let animation: Animation

    public init(
        key: Key,
        offsetY: CGFloat = 6,
        animation: Animation = EditorialMotion.heroMorph
    ) {
        self.key = key
        self.offsetY = offsetY
        self.animation = animation
    }

    public func body(content: Content) -> some View {
        ZStack(alignment: .topLeading) {
            content
                .id(key)
                .transition(
                    reduceMotion
                        ? .opacity
                        : .asymmetric(
                            insertion: .opacity.combined(with: .offset(y: offsetY)),
                            removal: .opacity
                        )
                )
        }
        .animation(
            EditorialMotion.resolve(animation, reduceMotion: reduceMotion),
            value: key
        )
    }
}

/// Crisp GPU-composited directional slide transition (`±14pt` + opacity) for stepping forward (`direction >= 0`)
/// or backward (`direction < 0`) in Reduction Lab expressions and Flashcard decks.
/// Falls back to a calm opacity crossfade when `reduceMotion` is enabled.
public struct StudioDirectionalSlideTransition: Transition {
    public let direction: Int
    public let distance: CGFloat
    public let reduceMotion: Bool

    public init(
        direction: Int,
        distance: CGFloat = 14,
        reduceMotion: Bool = false
    ) {
        self.direction = direction
        self.distance = distance
        self.reduceMotion = reduceMotion
    }

    public func body(content: Content, phase: TransitionPhase) -> some View {
        let sign: CGFloat = direction < 0 ? -1.0 : 1.0
        let xOffset: CGFloat = {
            guard !reduceMotion else { return 0 }
            switch phase {
            case .willAppear:
                return sign * distance
            case .identity:
                return 0
            case .didDisappear:
                return -sign * distance
            }
        }()

        content
            .offset(x: xOffset)
            .opacity(phase.isIdentity ? 1.0 : 0.0)
    }

    /// Convenience `AnyTransition` bridge for contexts that compose with `AnyTransition`.
    public static func anyTransition(
        direction: Int,
        distance: CGFloat = 14,
        reduceMotion: Bool = false
    ) -> AnyTransition {
        guard !reduceMotion else { return .opacity }
        let sign: CGFloat = direction < 0 ? -1.0 : 1.0
        return .asymmetric(
            insertion: .opacity.combined(with: .offset(x: sign * distance)),
            removal: .opacity.combined(with: .offset(x: -sign * distance))
        )
    }
}

/// Modifier pairing `.id(key)` + `StudioDirectionalSlideTransition` inside a top-leading `ZStack`,
/// reading `@Environment(\.accessibilityReduceMotion)` automatically.
public struct StudioDirectionalSlideModifier<Key: Hashable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public let key: Key
    public let direction: Int
    public let distance: CGFloat
    public let animation: Animation

    public init(
        key: Key,
        direction: Int,
        distance: CGFloat = 14,
        animation: Animation = EditorialMotion.heroMorph
    ) {
        self.key = key
        self.direction = direction
        self.distance = distance
        self.animation = animation
    }

    public func body(content: Content) -> some View {
        ZStack(alignment: .topLeading) {
            content
                .id(key)
                .transition(
                    StudioDirectionalSlideTransition(
                        direction: direction,
                        distance: distance,
                        reduceMotion: reduceMotion
                    )
                )
        }
        .animation(
            EditorialMotion.resolve(animation, reduceMotion: reduceMotion),
            value: key
        )
    }
}

public extension View {
    /// Applies a subtle GPU-composited architectural settle (`+6pt` vertical fade-in, pure fade-out)
    /// driven by `EditorialMotion.heroMorph` whenever `key` changes.
    func studioArchitecturalSettle<Key: Hashable>(
        _ key: Key,
        offsetY: CGFloat = 6,
        animation: Animation = EditorialMotion.heroMorph
    ) -> some View {
        modifier(StudioArchitecturalSettle(key: key, offsetY: offsetY, animation: animation))
    }

    /// Applies a crisp GPU-composited directional slide (`±14pt` + opacity) whenever `key` changes.
    /// Pass `direction >= 0` (`+1`) for forward motion (right-to-left) and `direction < 0` (`-1`) for backward motion.
    func studioDirectionalSlide<Key: Hashable>(
        _ key: Key,
        direction: Int,
        distance: CGFloat = 14,
        animation: Animation = EditorialMotion.heroMorph
    ) -> some View {
        modifier(
            StudioDirectionalSlideModifier(
                key: key,
                direction: direction,
                distance: distance,
                animation: animation
            )
        )
    }
}

// MARK: - Brilliant Segmented Progress Track

public struct EditorialSegmentedProgressTrack: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public let total: Int
    public let completedIndices: Set<Int>
    public let activeIndex: Int?
    public let compact: Bool

    public init(
        total: Int,
        completedIndices: Set<Int>,
        activeIndex: Int? = nil,
        compact: Bool = false
    ) {
        self.total = max(total, 0)
        self.completedIndices = completedIndices
        self.activeIndex = activeIndex
        self.compact = compact
    }

    public var body: some View {
        if total > 0 {
            let segmentSpacing: CGFloat = total > 10 ? 3 : (compact ? 4 : 5)
            let segmentHeight: CGFloat = compact ? 5 : 6

            HStack(spacing: segmentSpacing) {
                ForEach(0..<total, id: \.self) { index in
                    let isCompleted = completedIndices.contains(index)
                    let isActive = activeIndex == index

                    Capsule(style: .continuous)
                        .fill(segmentFill(isCompleted: isCompleted, isActive: isActive))
                        .frame(maxWidth: .infinity)
                        .frame(height: segmentHeight)
                        .scaleEffect(y: (!reduceMotion && isActive) ? 1.24 : 1.0, anchor: .center)
                        .overlay {
                            if isActive && !isCompleted {
                                Capsule(style: .continuous)
                                    .strokeBorder(palette.accent.opacity(0.45), lineWidth: 0.75)
                            } else if !isCompleted && !isActive && palette.isHighContrast {
                                Capsule(style: .continuous)
                                    .strokeBorder(palette.structuralRule, lineWidth: 0.75)
                            }
                        }
                }
            }
            .animation(
                EditorialMotion.resolve(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion),
                value: completedIndices
            )
            .animation(
                EditorialMotion.resolve(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion),
                value: activeIndex
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("分段学习进度")
            .accessibilityValue("已完成 \(completedIndices.count) / \(total)")
        }
    }

    private func segmentFill(isCompleted: Bool, isActive: Bool) -> Color {
        if isCompleted {
            return palette.jade
        }
        if isActive {
            return palette.accent
        }
        return palette.linen
    }
}

// MARK: - SwiftUI Path Helpers for Precomputed Typeclass DAG Edges

public extension PrecomputedTypeclassEdge {
    var curvePath: Path {
        var path = Path()
        path.move(to: start)
        path.addCurve(to: end, control1: control1, control2: control2)
        return path
    }

    var arrowPath: Path {
        var path = Path()
        path.move(to: arrowTip)
        path.addLine(to: arrowLeft)
        path.addLine(to: arrowRight)
        path.closeSubpath()
        return path
    }
}
