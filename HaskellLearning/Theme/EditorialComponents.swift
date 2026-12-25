import Foundation
import SwiftUI
import UIKit

// MARK: - Thread-Safe Device Idiom Profile (Swift 6 Strict-Concurrency Safe)

/// Thread-safe, nonisolated device idiom helper usable from background raster/cache queues
/// without touching `@MainActor`-isolated `UIDevice.current`.
public enum StudioDeviceProfile {
    private final class Storage: @unchecked Sendable {
        let lock = NSLock()
        var explicitIsPhone: Bool? = nil
    }

    private static let storage = Storage()

    @MainActor
    public static func configure(isPhone: Bool) {
        storage.lock.lock()
        storage.explicitIsPhone = isPhone
        storage.lock.unlock()
    }

    public static var isPhone: Bool {
        storage.lock.lock()
        let explicit = storage.explicitIsPhone
        storage.lock.unlock()
        if let explicit {
            return explicit
        }
        if let simModel = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] {
            return simModel.hasPrefix("iPhone")
        }
        var systemInfo = utsname()
        uname(&systemInfo)
        let machine = Mirror(reflecting: systemInfo.machine).children.reduce(into: "") { acc, elem in
            guard let val = elem.value as? Int8, val != 0 else { return }
            acc.append(String(UnicodeScalar(UInt8(val))))
        }
        return machine.hasPrefix("iPhone")
    }
}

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

        init() {
            NotificationCenter.default.addObserver(
                forName: UIApplication.didReceiveMemoryWarningNotification,
                object: nil,
                queue: nil
            ) { [weak self] _ in
                self?.evictAll()
            }
        }

        func evictAll() {
            lock.lock()
            tokenEntries.removeAll(keepingCapacity: false)
            attributedEntries.removeAll(keepingCapacity: false)
            lock.unlock()
        }
    }

    private static let cache = CacheBox()
    private static var maxTokenEntries: Int { StudioDeviceProfile.isPhone ? 768 : 2048 }
    private static var maxAttributedEntries: Int { StudioDeviceProfile.isPhone ? 768 : 2048 }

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
    @Environment(AppStateStore.self) private var store: AppStateStore?
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var codeScrollSpaceId: UUID = UUID()
    @State private var codeViewportWidth: CGFloat = 0
    @State private var codeContentWidth: CGFloat = 0
    @State private var codeContentMaxX: CGFloat = 0
    @State private var compactForceSingleLine: Bool = false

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

    private var isCompactWidth: Bool {
        horizontalSizeClass == .compact
    }

    private var usesSoftWrapping: Bool {
        isCompactWidth && !compactForceSingleLine
    }

    public var body: some View {
        let resolvedFont = codeFont ?? EditorialFonts.scaledCodeBody(fontScale)
        let resolvedLineSpacing = 4.5 * fontScale.codeScaleMultiplier
        let resolvedRail = railColor ?? palette.subtleCodeRail
        let shouldShowGutter = showLineNumbers && lineCount >= 2 && !usesSoftWrapping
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
                // Quiet architectural title bar (shown when a title, typeQuery lookup pill, compact wrap state pill, or non-default language label adds meaning)
                let hasHeaderTitle = title != nil && !(title?.isEmpty ?? true)
                let lookupQuery = (onLookupTypeQuery != nil) ? normalizedTypeQuery : nil
                let isDefaultHaskell = languageLabel.lowercased().contains("haskell")
                if hasHeaderTitle || lookupQuery != nil || !isDefaultHaskell || isCompactWidth {
                    codeHeaderBar(
                        hasHeaderTitle: hasHeaderTitle,
                        lookupQuery: lookupQuery,
                        isDefaultHaskell: isDefaultHaskell
                    )
                }

                // Code surface with optional fixed monospace line-number margin (keeps .textSelection pure)
                codeSurfaceRow(
                    highlighted: highlighted,
                    resolvedFont: resolvedFont,
                    resolvedLineSpacing: resolvedLineSpacing,
                    shouldShowGutter: shouldShowGutter
                )

                // Optional expected output or concise description footer
                if (expectedOutput != nil && !(expectedOutput?.isEmpty ?? true)) ||
                    (description != nil && !(description?.isEmpty ?? true)) {
                    codeFooterSection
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
        .contextMenu {
            Button {
                UIPasteboard.general.string = code
                StudioHaptics.tap()
                store?.showHud(
                    icon: "doc.on.doc.fill",
                    message: "代码已装进口袋！",
                    badge: languageLabel,
                    tone: .jade
                )
            } label: {
                Label("复制这段代码", systemImage: "doc.on.doc")
            }
        }
    }

    @ViewBuilder
    private func codeHeaderBar(
        hasHeaderTitle: Bool,
        lookupQuery: String?,
        isDefaultHaskell: Bool
    ) -> some View {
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
                typeQueryLookupButton(query: query, action: onLookupTypeQuery)
            }

            if isCompactWidth {
                compactWrapToggleButton
            }

            if !languageLabel.isEmpty, hasHeaderTitle, !isDefaultHaskell {
                Text(languageLabel)
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.codeMuted)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, (lookupQuery != nil || isCompactWidth) ? 3 : 9)
        .background(palette.codeHeader)

        HairlineDivider()
    }

    private var compactWrapToggleButton: some View {
        Button {
            StudioHaptics.selection()
            EditorialMotion.perform(EditorialMotion.quick, reduceMotion: reduceMotion) {
                compactForceSingleLine.toggle()
            }
        } label: {
            HStack(spacing: 3.5) {
                Image(systemName: compactForceSingleLine ? "arrow.left.and.right" : "text.alignleft")
                    .font(.system(size: 10, weight: .semibold))
                    .accessibilityHidden(true)
                Text(compactForceSingleLine ? "单行" : "已换行")
                    .font(EditorialFonts.scaled(11, weight: .semibold, scale: fontScale))
                    .lineLimit(1)
            }
            .foregroundStyle(compactForceSingleLine ? palette.accent : palette.secondaryInk)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(
                compactForceSingleLine ? palette.accentTint : palette.linen,
                in: Capsule(style: .continuous)
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(
                        (compactForceSingleLine ? palette.accent : palette.hairline)
                            .opacity(palette.isHighContrast ? 0.65 : 0.35),
                        lineWidth: palette.isHighContrast ? 1.0 : 0.5
                    )
            )
            .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget, alignment: .trailing)
            .contentShape(Rectangle())
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.96, pressedOpacity: 0.88))
        .hoverEffect(.highlight)
        .accessibilityLabel(compactForceSingleLine ? "切换为自动换行" : "切换为单行横向滚动")
        .accessibilityHint("轻点切换代码块在窄屏下的换行方式")
    }

    private func typeQueryLookupButton(query: String, action: @escaping (String) -> Void) -> some View {
        Button {
            StudioHaptics.selection()
            action(query)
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

    @ViewBuilder
    private func codeSurfaceRow(
        highlighted: AttributedString,
        resolvedFont: Font,
        resolvedLineSpacing: CGFloat,
        shouldShowGutter: Bool
    ) -> some View {
        if usesSoftWrapping {
            // Compact phone-width default: soft-wrap code cleanly inside phone width with zero horizontal scrolling.
            Text(highlighted)
                .font(resolvedFont)
                .foregroundStyle(palette.codeInk)
                .lineSpacing(resolvedLineSpacing)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
        } else {
            let showsOverflowHint =
                codeViewportWidth > 1 &&
                codeContentWidth > codeViewportWidth + 6 &&
                codeContentMaxX > codeViewportWidth + 6

            HStack(alignment: .top, spacing: 0) {
                if shouldShowGutter {
                    lineNumberGutter(resolvedFont: resolvedFont, resolvedLineSpacing: resolvedLineSpacing)
                }

                // Horizontally scrollable code well (text remains selectable on long-press)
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
        }
    }

    @ViewBuilder
    private func lineNumberGutter(resolvedFont: Font, resolvedLineSpacing: CGFloat) -> some View {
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

    @ViewBuilder
    private var codeFooterSection: some View {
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

// MARK: - Pitfall Callout View (Editorial 3pt Vermilion Rail — Zero Copy-Button Clutter)

public struct PitfallCalloutView: View {
    @Environment(AppStateStore.self) private var store: AppStateStore?
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var isWhyExpanded: Bool = false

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

    private var isCompactWidth: Bool {
        horizontalSizeClass == .compact
    }

    private var compactProgressiveBody: (lead: String, remainder: String?, usesLineLimitFold: Bool) {
        let trimmed = bodyText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isCompactWidth else {
            return (trimmed, nil, false)
        }

        let chars = Array(trimmed)
        let n = chars.count
        var inBackticks = false
        var splitIndex: Int? = nil

        var i = 0
        while i < n {
            let c = chars[i]
            if c == "`" {
                inBackticks.toggle()
            } else if !inBackticks {
                let isCJKStop = (c == "。" || c == "！" || c == "？")
                let isNewlineStop = (c == "\n")
                let isASCIIStop = (c == "." || c == "!" || c == "?")
                    && i >= 14
                    && (i + 1 < n && chars[i + 1].isWhitespace)
                if isCJKStop || isNewlineStop || isASCIIStop {
                    splitIndex = i + 1
                    break
                }
            }
            i += 1
        }

        if let splitIndex, splitIndex < n {
            let lead = String(chars[0..<splitIndex]).trimmingCharacters(in: .whitespacesAndNewlines)
            let remainder = String(chars[splitIndex..<n]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !lead.isEmpty && !remainder.isEmpty {
                return (lead, remainder, false)
            }
        }

        if n > 70 {
            return (trimmed, nil, true)
        }

        return (trimmed, nil, false)
    }

    public var body: some View {
        let progressive = compactProgressiveBody
        let needsCompactDisclosure = isCompactWidth && (progressive.remainder != nil || progressive.usesLineLimitFold)

        HStack(alignment: .top, spacing: 0) {
            Rectangle()
                .fill(palette.vermilion)
                .frame(width: isCompactWidth ? 3.0 : 2.5)

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 7) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(palette.vermilion)
                        .accessibilityHidden(true)

                    EditorialInlineText(
                        "踩坑预警 · \(title)",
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

                if needsCompactDisclosure {
                    VStack(alignment: .leading, spacing: 6) {
                        if let remainder = progressive.remainder {
                            EditorialInlineText(
                                progressive.lead,
                                font: EditorialFonts.scaledBody(fontScale),
                                color: palette.secondaryInk,
                                codePointSize: 14.5,
                                lineSpacing: 4.5
                            )

                            if isWhyExpanded {
                                EditorialInlineText(
                                    remainder,
                                    font: EditorialFonts.scaledBody(fontScale),
                                    color: palette.secondaryInk,
                                    codePointSize: 14.5,
                                    lineSpacing: 4.5
                                )
                                .transition(
                                    reduceMotion
                                        ? .opacity
                                        : .opacity.combined(with: .move(edge: .top))
                                )
                            }
                        } else {
                            EditorialInlineText(
                                progressive.lead,
                                font: EditorialFonts.scaledBody(fontScale),
                                color: palette.secondaryInk,
                                codePointSize: 14.5,
                                lineSpacing: 4.5,
                                lineLimit: isWhyExpanded ? nil : 2
                            )
                        }

                        Button {
                            StudioHaptics.selection()
                            withAnimation(
                                EditorialMotion.resolve(
                                    .spring(response: 0.28, dampingFraction: 0.84),
                                    reduceMotion: reduceMotion
                                )
                            ) {
                                isWhyExpanded.toggle()
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Text(isWhyExpanded ? "懂啦，收起来" : "为什么会这样？")
                                    .font(
                                        EditorialFonts.scaled(
                                            13,
                                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                            scale: fontScale
                                        )
                                    )
                                    .foregroundStyle(palette.vermilion)

                                EditorialDisclosureChevron(isExpanded: isWhyExpanded, tint: palette.vermilion)

                                Spacer(minLength: 0)
                            }
                            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(isWhyExpanded ? "收起完整易错原因" : "为什么？展开完整易错原因")
                    }
                } else {
                    EditorialInlineText(
                        bodyText,
                        font: EditorialFonts.scaledBody(fontScale),
                        color: palette.secondaryInk,
                        codePointSize: 14.5,
                        lineSpacing: 5
                    )
                }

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
                contrastBlock(label: "容易踩的坑", code: wrongCode, isWrong: true)
                contrastBlock(label: "更顺手的写法", code: rightCode, isWrong: false)
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                if let wrongCode, !wrongCode.isEmpty {
                    contrastBlock(label: "容易踩的坑", code: wrongCode, isWrong: true)
                }
                if let rightCode, !rightCode.isEmpty {
                    contrastBlock(label: "更顺手的写法", code: rightCode, isWrong: false)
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
        .contextMenu {
            Button {
                UIPasteboard.general.string = code
                StudioHaptics.tap()
                store?.showHud(
                    icon: "doc.on.doc.fill",
                    message: "代码已装进口袋！",
                    badge: label,
                    tone: .jade
                )
            } label: {
                Label("复制这段代码", systemImage: "doc.on.doc")
            }
        }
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
                isExpanded.toggle()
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
