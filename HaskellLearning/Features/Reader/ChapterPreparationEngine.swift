import SwiftUI
import UIKit

// MARK: - Subtle Warm-Editorial Archival Highlight Palette (Adaptive Dynamic Tokens, Zero `palette.isDark` Branch)

struct ArchivalHighlightStyle: Sendable {
    let wash: Color
    let rail: Color
    let border: Color
    let icon: Color

    static func resolve(for palette: EditorialPalette) -> ArchivalHighlightStyle {
        ArchivalHighlightStyle(
            wash: palette.archivalHighlightWash,
            rail: palette.archivalHighlightRail,
            border: palette.archivalHighlightBorder,
            icon: palette.archivalHighlightIcon
        )
    }
}


// MARK: - Off-Main-Thread Pre-Rendered Chapter Model & LRU Cache

/// Theme-invariant (`light`/`dark` share ONE cached entry via dynamic adaptive colors!) so switching
/// `柔白` ↔ `墨夜` performs ZERO `PreparedChapterBuilder` work and ZERO scroll reset.
struct PreparedChapterCacheKey: Hashable, Sendable {
    let chapterId: Int
    let isHighContrast: Bool
    let fontScale: ReaderFontScale
    let dynamicTypeBucket: Int

    init(
        chapterId: Int,
        isHighContrast: Bool,
        fontScale: ReaderFontScale,
        dynamicTypeBucket: Int = 100
    ) {
        self.chapterId = chapterId
        self.isHighContrast = isHighContrast
        self.fontScale = fontScale
        self.dynamicTypeBucket = dynamicTypeBucket
    }
}

struct PreparedChapterNavTarget: Equatable, Sendable {
    let id: Int
    let formattedNumber: String
    let title: AttributedString
    let rawTitle: String
}

struct PreparedLearningGoal: Identifiable, Equatable, Sendable {
    let id: String
    let indexLabel: String
    let text: AttributedString
}

struct PreparedOpener: Equatable, Sendable {
    let chapterId: Int
    let formattedNumber: String
    let chapterNumberLabel: String
    let rawTitle: String
    let stageLabel: String
    let difficulty: String
    let readingMinutesLabel: String
    let title: AttributedString
    let subtitle: AttributedString?
    let epigraphQuote: AttributedString?
    let epigraphQuoteWideSurface: PreparedProseSurface?
    let epigraphQuoteNarrowSurface: PreparedProseSurface?
    let epigraphSource: String?
    let epigraphHighlightKey: String
    let learningGoals: [PreparedLearningGoal]
}

struct PreparedSectionMeta: Identifiable, Equatable, Sendable {
    let id: String
    let index: Int
    let indexLabel: String
    let rawHeading: String
    let heading: AttributedString
    let blockFraction: Double
}

struct PreparedSectionHeading: Equatable, Sendable {
    let sectionId: String
    let indexLabel: String
    let index: Int
    let totalSections: Int
    let heading: AttributedString
    let headingSurface: PreparedProseSurface
}

struct PreparedKeyPointItem: Identifiable, Equatable, Sendable {
    let id: String
    let indexLabel: String
    let text: AttributedString
    let surface: PreparedProseSurface
    let rawText: String
}

struct PreparedKeyPoints: Equatable, Sendable {
    let chapterId: Int
    let sectionId: String
    let items: [PreparedKeyPointItem]
}

struct CodeTokenHitRect: Equatable, Sendable {
    let rect: CGRect
    let token: String
}

struct PreparedCodeSurface: Equatable, Sendable {
    let cacheId: String
    let rawCode: String
    let tokens: [HaskellSyntaxHighlighter.SyntaxToken]
    let tokenHitRects: [CodeTokenHitRect]
    let isSyntaxHighlighted: Bool
    let fontSize: CGFloat
    let lineSpacing: CGFloat
    let baseLineHeight: CGFloat
    let lineCount: Int
    let maxVisualColumns: Int
    let contentWidth: CGFloat
    let contentHeight: CGFloat
    let showsLeftRail: Bool
    let showsGutter: Bool
    let gutterWidth: CGFloat
    let leadingPadding: CGFloat
    let trailingPadding: CGFloat
    let topPadding: CGFloat
    let bottomPadding: CGFloat
    let showsScrollIndicators: Bool
    let usesHeaderBackground: Bool

    var totalHeight: CGFloat {
        ceil(topPadding + contentHeight + bottomPadding)
    }

    var codeCanvasWidth: CGFloat {
        ceil(leadingPadding + contentWidth + trailingPadding)
    }

    var fixedLeadingChromeWidth: CGFloat {
        (showsLeftRail ? 7.0 : 0.0) + (showsGutter ? (gutterWidth + 0.5) : 0.0)
    }

    var naturalTotalWidth: CGFloat {
        fixedLeadingChromeWidth + codeCanvasWidth
    }

    var isTinySyncCandidate: Bool {
        lineCount <= 2 && rawCode.utf8.count <= 96
    }

    static func == (lhs: PreparedCodeSurface, rhs: PreparedCodeSurface) -> Bool {
        lhs.cacheId == rhs.cacheId
    }

    private static let skippedSyntaxKeywords: Set<String> = [
        "module", "where", "import", "qualified", "as", "hiding",
        "data", "newtype", "type", "class", "instance", "deriving",
        "stock", "anyclass", "via",
        "let", "in", "case", "of", "if", "then", "else", "do", "forall",
        "infix", "infixl", "infixr", "family", "default"
    ]

    private static let skippedSyntaxOperators: Set<String> = [
        "=", "::", "->", "<-", "=>", "|", "\\", "@", "~", "..", "_", ",", ";", "!", "?", "#"
    ]

    /// Computes exact hit-test rectangles for meaningful Haskell identifiers, typeclasses, constructors,
    /// and operators off-main-thread during `PreparedChapterBuilder.build` (zero runtime layout cost!).
    private static func buildTokenHitRects(
        tokens: [HaskellSyntaxHighlighter.SyntaxToken],
        regularFont: UIFont,
        baseLineHeight: CGFloat,
        lineSpacing: CGFloat,
        leadingPadding: CGFloat,
        topPadding: CGFloat,
        tabInterval: CGFloat
    ) -> [CodeTokenHitRect] {
        guard !tokens.isEmpty else { return [] }
        let cellWidth = ("M" as NSString).size(withAttributes: [.font: regularFont]).width
        let measureAttrs: [NSAttributedString.Key: Any] = [.font: regularFont]
        let lineStep = baseLineHeight + lineSpacing

        var rects: [CodeTokenHitRect] = []
        rects.reserveCapacity(min(tokens.count, 48))

        var lineIdx = 0
        var cursorX: CGFloat = 0

        func advanceWidth(for text: String) -> CGFloat {
            var width: CGFloat = 0
            var hasNonAscii = false
            for scalar in text.unicodeScalars {
                if scalar == "\t" {
                    let nextTab = (floor((cursorX + width) / tabInterval) + 1.0) * tabInterval
                    width = nextTab - cursorX
                } else if scalar.value > 0x7F {
                    hasNonAscii = true
                    break
                } else {
                    width += cellWidth
                }
            }
            if !hasNonAscii {
                return width
            }
            return (text as NSString).size(withAttributes: measureAttrs).width
        }

        func appendRect(token: String, x: CGFloat, width: CGFloat, line: Int) {
            guard width >= 2 else { return }
            let rect = CGRect(
                x: leadingPadding + x,
                y: topPadding + CGFloat(line) * lineStep,
                width: width,
                height: baseLineHeight
            )
            rects.append(CodeTokenHitRect(rect: rect, token: token))
        }

        func scanPlainLineSegment(_ segment: String) {
            let chars = Array(segment)
            let count = chars.count
            var i = 0
            var segX = cursorX

            while i < count {
                let c = chars[i]
                if c == "`" {
                    // Backtick infix identifier like `div` or `mod`
                    var j = i + 1
                    while j < count && chars[j] != "`" && !chars[j].isWhitespace {
                        j += 1
                    }
                    if j < count && chars[j] == "`" && j > i + 1 {
                        let inner = String(chars[(i + 1)..<j])
                        let full = String(chars[i...j])
                        let w = advanceWidth(for: full)
                        if inner.count >= 2 && !skippedSyntaxKeywords.contains(inner) {
                            appendRect(token: inner, x: segX, width: w, line: lineIdx)
                        }
                        segX += w
                        i = j + 1
                        continue
                    }
                }

                if c.isASCII && (c.isLetter || c == "_") {
                    let start = i
                    i += 1
                    while i < count {
                        let ch = chars[i]
                        if ch.isASCII && (ch.isLetter || ch.isNumber || ch == "_" || ch == "'") {
                            i += 1
                        } else {
                            break
                        }
                    }
                    let word = String(chars[start..<i])
                    let w = CGFloat(word.count) * cellWidth
                    // Skip 1-char lowercase variables (x, y, n, f, g...) and keywords
                    let isSingleLower = word.count == 1 && (word.first?.isLowercase == true || word == "_")
                    if !isSingleLower && !skippedSyntaxKeywords.contains(word) {
                        appendRect(token: word, x: segX, width: w, line: lineIdx)
                    }
                    segX += w
                    continue
                }

                // Advance single character
                if c == "\t" {
                    segX = (floor(segX / tabInterval) + 1.0) * tabInterval
                } else if c.isASCII {
                    segX += cellWidth
                } else {
                    segX += (String(c) as NSString).size(withAttributes: measureAttrs).width
                }
                i += 1
            }
            cursorX = segX
        }

        var idx = 0
        while idx < tokens.count {
            let token = tokens[idx]

            // Combine adjacent qualified identifier like `Map.lookup` / `T.pack` into one tap target
            if token.kind == .typeName,
               idx + 2 < tokens.count,
               tokens[idx + 1].kind == .operator,
               tokens[idx + 1].text == ".",
               tokens[idx + 2].kind == .plain,
               let firstChar = tokens[idx + 2].text.first,
               firstChar.isASCII && firstChar.isLetter {
                let plainChars = Array(tokens[idx + 2].text)
                var wordEnd = 0
                while wordEnd < plainChars.count {
                    let ch = plainChars[wordEnd]
                    if ch.isASCII && (ch.isLetter || ch.isNumber || ch == "_" || ch == "'") {
                        wordEnd += 1
                    } else {
                        break
                    }
                }
                if wordEnd >= 2 {
                    let memberName = String(plainChars[0..<wordEnd])
                    let combined = "\(token.text).\(memberName)"
                    let totalW = CGFloat(combined.count) * cellWidth
                    appendRect(token: combined, x: cursorX, width: totalW, line: lineIdx)
                    cursorX += totalW
                    if wordEnd < plainChars.count {
                        let remainder = String(plainChars[wordEnd..<plainChars.count])
                        let remLines = remainder.split(separator: "\n", omittingEmptySubsequences: false)
                        for (rIdx, sub) in remLines.enumerated() {
                            if rIdx > 0 {
                                lineIdx += 1
                                cursorX = 0
                            }
                            if !sub.isEmpty {
                                scanPlainLineSegment(String(sub))
                            }
                        }
                    }
                    idx += 3
                    continue
                }
            }

            let lines = token.text.split(separator: "\n", omittingEmptySubsequences: false)
            for (lIdx, sub) in lines.enumerated() {
                if lIdx > 0 {
                    lineIdx += 1
                    cursorX = 0
                }
                let text = String(sub)
                guard !text.isEmpty else { continue }

                switch token.kind {
                case .comment, .literal, .keyword:
                    cursorX += advanceWidth(for: text)

                case .typeName:
                    let w = advanceWidth(for: text)
                    if text.count >= 2 && !skippedSyntaxKeywords.contains(text) {
                        appendRect(token: text, x: cursorX, width: w, line: lineIdx)
                    }
                    cursorX += w

                case .operator:
                    let w = advanceWidth(for: text)
                    if !skippedSyntaxOperators.contains(text) {
                        appendRect(token: text, x: cursorX, width: w, line: lineIdx)
                    }
                    cursorX += w

                case .plain:
                    scanPlainLineSegment(text)
                }
            }

            idx += 1
        }

        return rects
    }

    static func make(
        rawCode: String,
        isSyntaxHighlighted: Bool,
        fontSize: CGFloat,
        lineSpacing: CGFloat,
        showsLeftRail: Bool = false,
        showsGutter: Bool = false,
        leadingPadding: CGFloat = 0,
        trailingPadding: CGFloat = 0,
        topPadding: CGFloat = 0,
        bottomPadding: CGFloat = 0,
        showsScrollIndicators: Bool = true,
        usesHeaderBackground: Bool = false
    ) -> PreparedCodeSurface {
        let tokens = isSyntaxHighlighted ? HaskellSyntaxHighlighter.tokenize(rawCode) : []
        let regularFont = UIFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        let baseLineHeight = ceil(regularFont.lineHeight)

        let asciiAdvance = fontSize * 0.615
        let wideAdvance = fontSize * 1.04

        var lineCount = 1
        var maxCols = 0
        var curCols = 0
        var maxWidth: CGFloat = 0
        var curWidth: CGFloat = 0

        for scalar in rawCode.unicodeScalars {
            if scalar == "\n" {
                lineCount += 1
                if curCols > maxCols { maxCols = curCols }
                if curWidth > maxWidth { maxWidth = curWidth }
                curCols = 0
                curWidth = 0
            } else if scalar == "\t" {
                curCols += 4
                curWidth += asciiAdvance * 4.0
            } else if scalar.value >= 0x2E80 {
                curCols += 2
                curWidth += wideAdvance
            } else if scalar.value >= 0x2190 {
                curCols += 2
                curWidth += wideAdvance
            } else {
                curCols += 1
                curWidth += asciiAdvance
            }
        }
        maxCols = max(maxCols, curCols)
        maxWidth = max(maxWidth, curWidth)

        let resolvedShowsGutter = showsGutter && lineCount >= 2
        let digitsCount = resolvedShowsGutter ? String(lineCount).count : 0
        let gutterWidth: CGFloat = resolvedShowsGutter
            ? ceil(20.0 + CGFloat(digitsCount) * (fontSize * 0.63))
            : 0
        let contentWidth = ceil(max(12.0, maxWidth + 6.0))
        let contentHeight = ceil(
            CGFloat(lineCount) * baseLineHeight
                + CGFloat(max(0, lineCount - 1)) * lineSpacing
                + 2.0
        )

        let hitRects: [CodeTokenHitRect] = isSyntaxHighlighted
            ? buildTokenHitRects(
                tokens: tokens,
                regularFont: regularFont,
                baseLineHeight: baseLineHeight,
                lineSpacing: lineSpacing,
                leadingPadding: leadingPadding,
                topPadding: topPadding,
                tabInterval: fontSize * 0.615 * 4.0
            )
            : []

        // Deterministic dual 64-bit FNV-1a fingerprint (zero Hasher random seed, O(1) Equatable)
        var h1: UInt64 = 14_695_981_039_346_656_037
        var h2: UInt64 = 10_995_116_282_11
        for byte in rawCode.utf8 {
            h1 ^= UInt64(byte)
            h1 = h1 &* 1_099_511_628_211
            h2 = ((h2 << 5) &+ h2) ^ UInt64(byte)
        }
        let fsBucket = Int((fontSize * 2).rounded())
        let lsBucket = Int((lineSpacing * 2).rounded())
        let flags = (isSyntaxHighlighted ? 1 : 0)
            | (showsLeftRail ? 2 : 0)
            | (resolvedShowsGutter ? 4 : 0)
            | (showsScrollIndicators ? 8 : 0)
            | (usesHeaderBackground ? 16 : 0)
        let padKey = "\(Int(leadingPadding))_\(Int(trailingPadding))_\(Int(topPadding))_\(Int(bottomPadding))"
        let cacheId = "\(rawCode.utf8.count)_\(String(h1, radix: 16))_\(String(h2, radix: 16))_\(fsBucket)_\(lsBucket)_\(flags)_\(padKey)"

        return PreparedCodeSurface(
            cacheId: cacheId,
            rawCode: rawCode,
            tokens: tokens,
            tokenHitRects: hitRects,
            isSyntaxHighlighted: isSyntaxHighlighted,
            fontSize: fontSize,
            lineSpacing: lineSpacing,
            baseLineHeight: baseLineHeight,
            lineCount: lineCount,
            maxVisualColumns: maxCols,
            contentWidth: contentWidth,
            contentHeight: contentHeight,
            showsLeftRail: showsLeftRail,
            showsGutter: resolvedShowsGutter,
            gutterWidth: gutterWidth,
            leadingPadding: leadingPadding,
            trailingPadding: trailingPadding,
            topPadding: topPadding,
            bottomPadding: bottomPadding,
            showsScrollIndicators: showsScrollIndicators,
            usesHeaderBackground: usesHeaderBackground
        )
    }
}

// MARK: - Pre-Tokenized Off-Main-Thread Prose Surface Model (Zero Main-Thread CoreText During 120Hz Scroll)

enum ProseTypographyStyle: UInt8, Hashable, Sendable {
    case body
    case bodyTight
    case lead
    case sectionHeading
    case keyPoint
    case caption
    case captionAiry
    case footnote
    case footnoteStep
    case cardTitle
    case epigraphWide
    case epigraphNarrow

    func basePointSize(for scale: ReaderFontScale) -> CGFloat {
        switch self {
        case .body, .bodyTight:
            return scale.bodyPointSize
        case .lead:
            return round(18.5 * scale.scaleFactor)
        case .sectionHeading:
            return round(22 * scale.scaleFactor)
        case .keyPoint:
            return scale.scaledPoints(16)
        case .caption, .captionAiry:
            return scale.scaledPoints(14.5)
        case .footnote, .footnoteStep:
            return scale.scaledPoints(13)
        case .cardTitle:
            return scale.scaledPoints(16.5)
        case .epigraphWide:
            return round(16.5 * scale.scaleFactor)
        case .epigraphNarrow:
            return round(16.0 * scale.scaleFactor)
        }
    }

    func lineSpacing(for scale: ReaderFontScale) -> CGFloat {
        switch self {
        case .body:
            return scale.lineSpacing
        case .bodyTight:
            return max(2.0, scale.lineSpacing - 1.5)
        case .lead:
            return scale.lineSpacing + 0.5
        case .sectionHeading:
            return 6.0
        case .keyPoint:
            return 7.0 * scale.scaleMultiplier
        case .caption:
            return 5.0 * scale.scaleMultiplier
        case .captionAiry:
            return 6.5 * scale.scaleMultiplier
        case .footnote:
            return 4.5 * scale.scaleMultiplier
        case .footnoteStep:
            return 5.5 * scale.scaleMultiplier
        case .cardTitle:
            return 6.0 * scale.scaleMultiplier
        case .epigraphWide:
            return 8.0
        case .epigraphNarrow:
            return 7.5
        }
    }
}

enum ProseInkTone: UInt8, Hashable, Sendable {
    case ink
    case secondaryInk
    case codeMuted
}

enum ProseBackgroundKind: UInt8, Hashable, Sendable {
    case canvas
    case folio
    case pitfallBackground
    case codeHeader
}

enum ProseInlineToken: Sendable {
    case plain(String)
    case bold(String)
    case code(
        protectedText: String,
        isBold: Bool,
        needsLeadingHair: Bool,
        needsTrailingHair: Bool
    )
}

struct PreparedProseSurface: Equatable, Sendable {
    let cacheId: String
    let rawText: String
    let accessibilityText: String
    let tokens: [ProseInlineToken]
    let style: ProseTypographyStyle
    let inkTone: ProseInkTone
    let background: ProseBackgroundKind
    let fontScale: ReaderFontScale
    let dynamicTypeMultiplier: CGFloat
    let codePointSize: CGFloat
    let isHighContrast: Bool
    let isHeaderTrait: Bool
    let usesBreakoutWidth: Bool
    let widthInset: CGFloat
    let defaultWidthHint: CGFloat

    static func == (lhs: PreparedProseSurface, rhs: PreparedProseSurface) -> Bool {
        lhs.cacheId == rhs.cacheId
    }

    var effectivePointSize: CGFloat {
        let base = style.basePointSize(for: fontScale)
        guard dynamicTypeMultiplier != 1.0 else { return base }
        return (base * dynamicTypeMultiplier * 2.0).rounded() / 2.0
    }

    var effectiveLineSpacing: CGFloat {
        let base = style.lineSpacing(for: fontScale)
        guard dynamicTypeMultiplier != 1.0 else { return base }
        return (base * (1.0 + (dynamicTypeMultiplier - 1.0) * 0.65) * 2.0).rounded() / 2.0
    }

    func estimatedHeight(forColumnWidth columnWidth: CGFloat = 700) -> CGFloat {
        let usableWidth = max(160, columnWidth - widthInset)
        let fontSize = effectivePointSize
        let lineSpacing = effectiveLineSpacing
        let avgCharWidth: CGFloat = fontSize * 0.92
        let charsPerLine = max(8.0, Double(usableWidth / avgCharWidth))
        let visualUnits = Self.estimateVisualUnits(accessibilityText)
        let lines = max(1, Int(ceil(visualUnits / charsPerLine)))
        let lineH = ceil(fontSize * 1.32)
        return ceil(CGFloat(lines) * lineH + CGFloat(max(0, lines - 1)) * lineSpacing + 2.0)
    }

    private static func estimateVisualUnits(_ text: String) -> Double {
        var units: Double = 0
        for scalar in text.unicodeScalars {
            if scalar == "\n" {
                units += 28.0
            } else if scalar.value >= 0x2E80 {
                units += 1.0
            } else {
                units += 0.54
            }
        }
        return max(1.0, units)
    }

    static func make(
        rawText: String,
        style: ProseTypographyStyle,
        inkTone: ProseInkTone,
        background: ProseBackgroundKind,
        fontScale: ReaderFontScale,
        dynamicTypeMultiplier: CGFloat = 1.0,
        codePointSize: CGFloat,
        isHighContrast: Bool,
        isHeaderTrait: Bool = false,
        usesBreakoutWidth: Bool = false,
        widthInset: CGFloat = 0,
        defaultWidthHint: CGFloat = 700
    ) -> PreparedProseSurface {
        let tokens = tokenizeInlineMarkdown(rawText)
        let accessibilityText: String
        if rawText.contains("`") || rawText.contains("**") {
            var plain = ""
            plain.reserveCapacity(rawText.count)
            for token in tokens {
                switch token {
                case .plain(let s), .bold(let s):
                    plain.append(s)
                case .code(let protectedText, _, _, _):
                    plain.append(protectedText.replacingOccurrences(of: "\u{2060}", with: ""))
                }
            }
            accessibilityText = plain
        } else {
            accessibilityText = rawText
        }

        // Deterministic dual 64-bit FNV-1a fingerprint (zero Hasher random seed, O(1) Equatable)
        var h1: UInt64 = 14_695_981_039_346_656_037
        var h2: UInt64 = 10_995_116_282_11
        for byte in rawText.utf8 {
            h1 ^= UInt64(byte)
            h1 = h1 &* 1_099_511_628_211
            h2 = ((h2 << 5) &+ h2) ^ UInt64(byte)
        }
        let codeBucket = Int((codePointSize * 2).rounded())
        let dtBucket = Int((dynamicTypeMultiplier * 100.0).rounded())
        let scaleIdx: UInt8 = UInt8(fontScale.stepIndex)
        let dtSuffix = dtBucket == 100 ? "" : "_dt\(dtBucket)"
        let cacheId = "p_\(rawText.utf8.count)_\(String(h1, radix: 16))_\(String(h2, radix: 16))_\(style.rawValue)_\(inkTone.rawValue)_\(background.rawValue)_\(scaleIdx)_\(codeBucket)_\(isHighContrast ? 1 : 0)\(dtSuffix)"

        return PreparedProseSurface(
            cacheId: cacheId,
            rawText: rawText,
            accessibilityText: accessibilityText,
            tokens: tokens,
            style: style,
            inkTone: inkTone,
            background: background,
            fontScale: fontScale,
            dynamicTypeMultiplier: dynamicTypeMultiplier,
            codePointSize: codePointSize,
            isHighContrast: isHighContrast,
            isHeaderTrait: isHeaderTrait,
            usesBreakoutWidth: usesBreakoutWidth,
            widthInset: widthInset,
            defaultWidthHint: max(120, defaultWidthHint - widthInset)
        )
    }

    /// Mirrors `EditorialInlineMarkdown.tokenize` with 100% parity (CommonMark multi-backtick spans,
    /// Haskell infix backticks like `` `92 `div` 10` ``, `**bold**`, nested `**`code`**`, and optical hair spaces).
    private static func tokenizeInlineMarkdown(_ input: String) -> [ProseInlineToken] {
        guard !input.isEmpty else { return [] }
        if !input.contains("`") && !input.contains("**") {
            return [.plain(input)]
        }

        let chars = Array(input)
        let n = chars.count
        var tokens: [ProseInlineToken] = []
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
            if c == "`", let span = parseCodeSpan(in: chars, from: i, limit: n) {
                let prevChar = i > 0 ? chars[i - 1] : nil
                let nextChar = span.nextIndex < n ? chars[span.nextIndex] : nil
                flushPlain()
                appendCodeToken(span.code, bold: false, prevChar: prevChar, nextChar: nextChar)
                i = span.nextIndex
                continue
            }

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

struct PreparedContrast: Equatable, Sendable {
    let title: AttributedString
    let imperativeLabel: String
    let imperativeSurface: PreparedCodeSurface
    let haskellSurface: PreparedCodeSurface
    let insight: AttributedString
    let insightSurface: PreparedProseSurface
}

struct PreparedDerivationHeader: Equatable, Sendable {
    let title: AttributedString
}

struct PreparedDerivationStepRow: Equatable, Sendable {
    let indexLabel: String
    let expressionSurface: PreparedCodeSurface
    let rawExpression: String
    let note: AttributedString
    let noteSurface: PreparedProseSurface
    let rawNote: String
    let isLast: Bool
}

struct PreparedPitfall: Equatable, Sendable {
    let title: AttributedString
    let body: AttributedString
    let bodySurface: PreparedProseSurface
    let wrongSurface: PreparedCodeSurface?
    let rightSurface: PreparedCodeSurface?
}

struct PreparedCodePlate: Equatable, Sendable {
    let title: AttributedString?
    let codeSurface: PreparedCodeSurface
    let lineCount: Int
    let outputSurface: PreparedCodeSurface?
    let description: AttributedString?
    let descriptionSurface: PreparedProseSurface?
    let typeQuery: String?
}

struct PreparedReductionHandoff: Equatable, Sendable {
    let scenarioId: String
    let num: String
    let totalSteps: Int
    let title: AttributedString
    let rawTitle: String
    let tagline: AttributedString?
    let expressionSurface: PreparedCodeSurface?
}

struct PreparedPlaygroundBridge: Equatable, Sendable {
    let kind: InteractivePlaygroundKind
    let badgeText: String
    let subtitleTag: String
    let title: String
    let description: String
    let highlightedSample: AttributedString
    let ctaLabel: String
    let iconName: String
}

struct PreparedCrossLinkItem: Identifiable, Equatable, Sendable {
    let id: String
    let label: String
    let target: String
}

struct PreparedPlaygroundCrossLink: Identifiable, Equatable, Sendable {
    let id: String
    let kind: InteractivePlaygroundKind
    let label: String
    let iconName: String
}

struct PreparedCrossLinks: Equatable, Sendable {
    let reductions: [PreparedCrossLinkItem]
    let typeclasses: [PreparedCrossLinkItem]
    let playgrounds: [PreparedPlaygroundCrossLink]
    let hackageRefs: [PreparedCrossLinkItem]
}

struct PreparedGhcExtension: Equatable, Sendable {
    let name: String
    let status: String
    let since: String
    let isDefault: Bool
    let pragma: String
    let summary: AttributedString
    let summarySurface: PreparedProseSurface
    let example: PreparedCodePlate
}

struct PreparedDeepInsight: Equatable, Sendable {
    let tag: String
    let source: String
    let title: AttributedString
    let body: AttributedString
    let bodySurface: PreparedProseSurface
    let code: PreparedCodePlate?
}

struct PreparedPitfallSummaryItem: Equatable, Sendable {
    let indexLabel: String
    let title: AttributedString
    let detail: AttributedString
    let detailSurface: PreparedProseSurface
}

struct PreparedTakeawayItem: Identifiable, Equatable, Sendable {
    let id: String
    let index: Int
    let text: AttributedString
    let surface: PreparedProseSurface
    let rawText: String
}

struct PreparedTakeaways: Equatable, Sendable {
    let chapterId: Int
    let items: [PreparedTakeawayItem]
}

struct PreparedQuizOption: Identifiable, Equatable, Sendable {
    let id: Int
    let letter: String
    let text: AttributedString
    let surface: PreparedProseSurface
    let rawText: String
}

struct PreparedQuiz: Equatable, Sendable {
    let chapterId: Int
    let quizId: String
    let quizIndex: Int
    let chapterQuizIds: [String]
    let numberLabel: String
    let isInlinePulse: Bool
    let nextScrollAnchorId: String?
    let nextScrollLabel: String?
    let question: AttributedString
    let questionSurface: PreparedProseSurface
    let options: [PreparedQuizOption]
    let correctIndex: Int
    let hint: AttributedString
    let explanation: AttributedString
    let codeCheckSurface: PreparedCodeSurface?
}

struct PreparedQuizHeader: Equatable, Sendable {
    let chapterId: Int
    let chapterQuizIds: [String]
    let quizAnswerMap: [String: Int]
    let hasInlinePreCheckpoint: Bool
}

struct PreparedExerciseBlankSegment: Identifiable, Equatable, Sendable {
    let id: Int
    let text: String
    let blankIndex: Int?
}

struct PreparedExercisePracticeLine: Identifiable, Equatable, Sendable {
    let id: Int
    let segments: [PreparedExerciseBlankSegment]
}

struct PreparedExerciseTokenChoice: Identifiable, Equatable, Sendable {
    let id: String
    let text: String
    let isDistractor: Bool
}

struct PreparedExercisePractice: Equatable, Sendable {
    let lines: [PreparedExercisePracticeLine]
    let expectedTokens: [String]
    let choices: [PreparedExerciseTokenChoice]
}

struct PreparedExercise: Equatable, Sendable {
    let exerciseId: String
    let numberLabel: String
    let prompt: AttributedString
    let promptSurface: PreparedProseSurface
    let hint: AttributedString
    let solutionPlate: PreparedCodePlate
    let practice: PreparedExercisePractice
}

/// Deterministic off-main-thread blank-slot & distractor extractor covering all 58 chapter exercises
/// (both pure Haskell solutions and mixed prose+code diagnostic solutions).
private enum ExercisePracticeExtractor {
    private struct CandidateSpan {
        let start: Int
        let end: Int
        let text: String
        let priority: Int
    }

    private static let priorityTokens: Set<String> = [
        "foldr", "foldl", "foldl'", "foldM", "fmap", "pure", "return", "map", "filter",
        "zip", "take", "takeWhile", "iterate", "sum", "length", "maximum", "compare",
        "fromIntegral", "show", "pred", "succ", "even", "odd", "mod", "div", "words",
        "lines", "unlines", "intercalate", "chr", "ord", "toUpper", "putStrLn",
        "replicate", "guard", "break", "flip", "id", "head", "tail", "fst", "snd",
        "Just", "Nothing", "Left", "Right", "EmptyTree", "Node", "Empty", "True", "False",
        "Folder", "Ordering", "ExceptT", "State", "StateT", "Either", "ReaderT", "TVar",
        "STM", "IO", "Text", "Map", "DList", "Property", "Expr", "Pair", "Fst",
        "Concurrently", "MonadUnliftIO", "IOE", "modify'", "throwError", "readTVar",
        "writeTVar", "check", "race", "threadDelay", "runConcurrently", "forAll",
        "property", "bracket", "withFile", "mask", "build", "UNPACK", "StrictData",
        "DerivingVia", "DeriveFunctor", "GeneralizedNewtypeDeriving", "moveKnight",
        "quicksortDesc", "inorder", "treeMap", "safeDiv", "roadStepFast", "goUp",
        "deleteCur", "safeFsTo", "takeToken", "timeoutEither", "sumAndLen", "wordFreq",
        "emptyDL", "singletonDL", "prodLimit", "inMany", "step",
        ">>=", "<$>", "<*>", "<>", "<=<", ">=>", ">>", "++", "&&", "||", ">=", "<=", "==", "/=", "$"
    ]

    private static let excludedKeywords: Set<String> = [
        "module", "where", "import", "qualified", "as", "hiding", "data", "newtype",
        "type", "class", "instance", "deriving", "stock", "anyclass", "via",
        "let", "in", "case", "of", "if", "then", "else", "do", "forall", "infix",
        "infixl", "infixr", "family", "default", "LANGUAGE"
    ]

    private static let relatedDistractors: [String: [String]] = [
        "foldr": ["foldl'", "scanl", "traverse"],
        "foldl": ["foldr", "foldl'", "zipWith"],
        "foldl'": ["foldr", "foldl", "scanr"],
        "foldM": ["foldr", "mapM", "traverse"],
        "fmap": ["pure", "traverse", "bind"],
        "map": ["filter", "foldr", "concatMap"],
        "filter": ["takeWhile", "partition", "map"],
        "take": ["drop", "takeWhile", "splitAt"],
        "takeWhile": ["dropWhile", "filter", "take"],
        "zip": ["zipWith", "unzip", "concat"],
        "sum": ["product", "length", "foldl'"],
        "Just": ["Nothing", "Right", "Left"],
        "Nothing": ["Just", "Left", "Empty"],
        "Left": ["Right", "Nothing", "Just"],
        "Right": ["Left", "Just", "Nothing"],
        "EmptyTree": ["Node", "Nothing", "Empty"],
        "Node": ["EmptyTree", "Leaf", "Just"],
        ">>=": ["<$>", "<*>", ">>"],
        "<$>": ["<*>", ">>=", "."],
        "<*>": ["<$>", ">>=", "<>"],
        "<>": ["++", ">>=", "<*>"],
        "<=<": [">=>", ">>=", "."],
        ">>": [">>=", "<*>", "<>"],
        "++": [":", "<>", "concat"],
        "return": ["pure", "join", "lift"],
        "pure": ["return", "fmap", "empty"],
        "guard": ["when", "unless", "filter"],
        "TVar": ["MVar", "IORef", "TMVar"],
        "STM": ["IO", "ReaderT", "ExceptT"],
        "readTVar": ["writeTVar", "retry", "atomically"],
        "writeTVar": ["modifyTVar'", "readTVar", "retry"],
        "check": ["retry", "guard", "when"],
        "race": ["concurrently", "forkIO", "async"],
        "ExceptT": ["StateT", "ReaderT", "MaybeT"],
        "StateT": ["ReaderT", "ExceptT", "WriterT"],
        "ReaderT": ["StateT", "ExceptT", "Identity"],
        "modify'": ["put", "get", "asks"],
        "throwError": ["catchError", "fail", "retry"],
        "bracket": ["finally", "mask", "onException"],
        "MonadUnliftIO": ["MonadIO", "MonadBase", "MonadFix"],
        "fromIntegral": ["realToFrac", "truncate", "round"],
        "compare": ["ordering", "min", "max"],
        "even": ["odd", "null", "not"],
        "odd": ["even", "elem", "any"],
        "mod": ["div", "rem", "quot"],
        "div": ["mod", "quot", "rem"],
        "pred": ["succ", "head", "init"],
        "succ": ["pred", "last", "tail"],
        "words": ["lines", "unwords", "intercalate"],
        "lines": ["unlines", "words", "splitAt"],
        "unlines": ["unwords", "lines", "concat"],
        "intercalate": ["intersperse", "concat", "unwords"],
        "iterate": ["repeat", "cycle", "unfoldr"],
        "flip": ["const", "curry", "id"],
        "id": ["const", "flip", "fix"],
        "build": ["augment", "foldr", "unfoldr"],
        "StrictData": ["BangPatterns", "UnboxedTuples", "OverloadedStrings"],
        "UNPACK": ["INLINE", "SPECIALIZE", "NOINLINE"],
        "-O2": ["-O0", "-Wall", "-threaded"],
        "+RTS": ["-rtsopts", "-prof", "-ddump-simpl"]
    ]

    private static let fallbackPool: [String] = [
        "foldr", "foldl'", "fmap", "pure", "map", "filter", "Just", "Nothing",
        "Left", "Right", ">>=", "<$>", "<*>", "return", "traverse", "mconcat"
    ]

    static func extractChapterVocabulary(from chapter: Chapter) -> [String] {
        var vocab: [String] = []
        var seen = Set<String>()
        func harvest(_ code: String) {
            for token in HaskellSyntaxHighlighter.tokenize(code) {
                switch token.kind {
                case .typeName:
                    if token.text.count >= 2 && !excludedKeywords.contains(token.text) && seen.insert(token.text).inserted {
                        vocab.append(token.text)
                    }
                case .operator:
                    if priorityTokens.contains(token.text) && seen.insert(token.text).inserted {
                        vocab.append(token.text)
                    }
                case .plain:
                    for word in extractAsciiIdentifiers(from: token.text) where word.count >= 3 && !excludedKeywords.contains(word) {
                        if seen.insert(word).inserted {
                            vocab.append(word)
                        }
                    }
                case .comment, .keyword, .literal:
                    break
                }
            }
        }
        for section in chapter.sections {
            if let c = section.code { harvest(c.renderedCode) }
            if let extras = section.extraCodes {
                for extra in extras { harvest(extra.renderedCode) }
            }
            if let contrast = section.imperativeContrast { harvest(contrast.haskell) }
        }
        return vocab
    }

    private static func extractAsciiIdentifiers(from text: String) -> [String] {
        var result: [String] = []
        let chars = Array(text)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c.isASCII && c.isLetter {
                let start = i
                i += 1
                while i < chars.count {
                    let ch = chars[i]
                    if ch.isASCII && (ch.isLetter || ch.isNumber || ch == "_" || ch == "'") {
                        i += 1
                    } else {
                        break
                    }
                }
                result.append(String(chars[start..<i]))
            } else {
                i += 1
            }
        }
        return result
    }

    static func build(
        solution: String,
        chapterVocabulary: [String],
        seedKey: String
    ) -> PreparedExercisePractice {
        // Keep the interactive template compact (max 6 core non-empty lines) so it never scrolls or overwhelms iPad layout
        let rawLines = solution.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var keptLines: [String] = []
        keptLines.reserveCapacity(min(rawLines.count, 6))
        for rawLine in rawLines {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { continue }
            if trimmed.hasPrefix("--") && keptLines.count >= 1 { continue }
            if trimmed.hasPrefix("import ") && rawLines.count > 5 { continue }
            keptLines.append(rawLine)
            if keptLines.count >= 6 { break }
        }
        if keptLines.isEmpty {
            keptLines = [solution.trimmingCharacters(in: .whitespacesAndNewlines)]
        }
        let template = keptLines.joined(separator: "\n")
        let chars = Array(template)
        let n = chars.count

        // Scan candidate tokens across the template (handles both Haskell source, GHCi `:t` commands, and prose+code explanations)
        func scanCandidates(includeComments: Bool) -> [CandidateSpan] {
            var found: [CandidateSpan] = []
            var i = 0
            while i < n {
                let c = chars[i]

                // Skip Haskell line comments `-- ...` unless fallback scan is requested (e.g. `:t filter -- filter :: ...`)
                if c == "-", i + 1 < n, chars[i + 1] == "-" {
                    if !includeComments {
                        while i < n && chars[i] != "\n" { i += 1 }
                        continue
                    } else {
                        i += 2
                        continue
                    }
                }
                // Skip string literals `"..."`
                if c == "\"" {
                    i += 1
                    while i < n && chars[i] != "\"" {
                        if chars[i] == "\\" && i + 1 < n { i += 2 } else { i += 1 }
                    }
                    if i < n { i += 1 }
                    continue
                }
                // GHCi commands like `:t`, `:type`, `:i`, `:k` at start of line
                if c == ":", i + 1 < n, chars[i + 1].isASCII && chars[i + 1].isLetter {
                    let prevIsStart = (i == 0) || chars[i - 1] == "\n" || chars[i - 1].isWhitespace
                    if prevIsStart {
                        let start = i
                        i += 2
                        while i < n && chars[i].isASCII && chars[i].isLetter { i += 1 }
                        let cmd = String(chars[start..<i])
                        found.append(CandidateSpan(start: start, end: i, text: cmd, priority: 3))
                        continue
                    }
                }
                // CLI flags like `-O2` or `+RTS` (e.g. Ch.20.3)
                if (c == "-" || c == "+"), i + 1 < n, chars[i + 1].isASCII && chars[i + 1].isLetter {
                    let prevIsSpaceOrTick = (i == 0) || chars[i - 1].isWhitespace || chars[i - 1] == "`"
                    if prevIsSpaceOrTick {
                        let start = i
                        i += 2
                        while i < n && chars[i].isASCII && (chars[i].isLetter || chars[i].isNumber || chars[i] == "-") {
                            i += 1
                        }
                        let flag = String(chars[start..<i])
                        found.append(CandidateSpan(start: start, end: i, text: flag, priority: 3))
                        continue
                    }
                }
                // ASCII Haskell identifier / constructor
                if c.isASCII && c.isLetter {
                    let start = i
                    i += 1
                    while i < n {
                        let ch = chars[i]
                        if ch.isASCII && (ch.isLetter || ch.isNumber || ch == "_" || ch == "'") {
                            i += 1
                        } else {
                            break
                        }
                    }
                    let word = String(chars[start..<i])
                    if !excludedKeywords.contains(word) {
                        if priorityTokens.contains(word) {
                            found.append(CandidateSpan(start: start, end: i, text: word, priority: 4))
                        } else if word.count >= 3 {
                            let isUpper = word.first?.isUppercase == true
                            found.append(CandidateSpan(start: start, end: i, text: word, priority: isUpper ? 3 : 2))
                        }
                    }
                    continue
                }
                // Multi-char iconic Haskell operators (`>>=`, `<$>`, `<*>`, `<>`, `<=<`, `++`, `&&`, `||`, `>=`, `<=`, `==`)
                let opSet: Set<Character> = [">", "<", "=", "$", "+", "&", "|", "/", ".", ":"]
                if opSet.contains(c) {
                    let start = i
                    i += 1
                    while i < n && opSet.contains(chars[i]) {
                        i += 1
                    }
                    let op = String(chars[start..<i])
                    if priorityTokens.contains(op) {
                        found.append(CandidateSpan(start: start, end: i, text: op, priority: 4))
                    } else if op == "." || op == ":" {
                        // Only treat isolated `.` or `:` with surrounding whitespace as operator candidates
                        let leftOk = start > 0 && chars[start - 1] == " "
                        let rightOk = i < n && chars[i] == " "
                        if leftOk && rightOk {
                            found.append(CandidateSpan(start: start, end: i, text: op, priority: 2))
                        }
                    }
                    continue
                }

                i += 1
            }
            return found
        }

        var candidates = scanCandidates(includeComments: false)
        if candidates.count < 2 {
            candidates = scanCandidates(includeComments: true)
        }

        // Choose 2..4 well-spaced distinct-preferring target blanks
        let targetCount = min(4, max(2, candidates.count >= 6 ? 3 : candidates.count))
        var chosen: [CandidateSpan] = []
        var usedTexts = Set<String>()

        let ranked = candidates.sorted { lhs, rhs in
            if lhs.priority != rhs.priority { return lhs.priority > rhs.priority }
            if lhs.text.count != rhs.text.count { return lhs.text.count > rhs.text.count }
            return lhs.start < rhs.start
        }

        for cand in ranked {
            if chosen.count >= targetCount { break }
            if usedTexts.contains(cand.text) { continue }
            let overlaps = chosen.contains { abs($0.start - cand.start) < 4 }
            if overlaps { continue }
            chosen.append(cand)
            usedTexts.insert(cand.text)
        }

        // If fewer than 2 distinct candidates, allow distinct positions
        if chosen.count < 2 {
            for cand in ranked {
                if chosen.count >= 2 { break }
                let overlaps = chosen.contains { !($0.end <= cand.start || cand.end <= $0.start) }
                if !overlaps {
                    chosen.append(cand)
                    usedTexts.insert(cand.text)
                }
            }
        }

        // Sort chosen blanks left-to-right so learner fills them in reading order
        chosen.sort { $0.start < $1.start }

        // Split template into line-by-line literal & blank segments
        var lines: [PreparedExercisePracticeLine] = []
        var expectedTokens: [String] = []
        var segmentIdCounter = 0

        var currentLineSegments: [PreparedExerciseBlankSegment] = []
        func pushLiteral(_ slice: String) {
            let sublines = slice.split(separator: "\n", omittingEmptySubsequences: false)
            for (sIdx, sub) in sublines.enumerated() {
                if sIdx > 0 {
                    lines.append(PreparedExercisePracticeLine(id: lines.count, segments: currentLineSegments))
                    currentLineSegments.removeAll(keepingCapacity: true)
                }
                let text = String(sub)
                if !text.isEmpty {
                    currentLineSegments.append(
                        PreparedExerciseBlankSegment(id: segmentIdCounter, text: text, blankIndex: nil)
                    )
                    segmentIdCounter += 1
                }
            }
        }

        var cursor = 0
        for (blankIdx, span) in chosen.enumerated() {
            if span.start > cursor {
                pushLiteral(String(chars[cursor..<span.start]))
            }
            currentLineSegments.append(
                PreparedExerciseBlankSegment(id: segmentIdCounter, text: span.text, blankIndex: blankIdx)
            )
            segmentIdCounter += 1
            expectedTokens.append(span.text)
            cursor = span.end
        }
        if cursor < n {
            pushLiteral(String(chars[cursor..<n]))
        }
        if !currentLineSegments.isEmpty || lines.isEmpty {
            lines.append(PreparedExercisePracticeLine(id: lines.count, segments: currentLineSegments))
        }

        // Pick 2..3 plausible distractors (domain-related first -> chapter vocabulary -> curated fallback)
        let expectedSet = Set(expectedTokens)
        let distractorTarget = expectedTokens.count >= 3 ? 3 : 2
        var distractors: [String] = []
        var seenDistractors = expectedSet

        for target in expectedTokens {
            guard distractors.count < distractorTarget else { break }
            if let candidatesForToken = relatedDistractors[target] {
                for d in candidatesForToken where seenDistractors.insert(d).inserted {
                    distractors.append(d)
                    if distractors.count >= distractorTarget { break }
                }
            }
        }

        // Deterministic hash seed from seedKey
        var rngState: UInt64 = 14_695_981_039_346_656_037
        for byte in seedKey.utf8 {
            rngState ^= UInt64(byte)
            rngState = rngState &* 1_099_511_628_211
        }
        func nextRand() -> UInt64 {
            rngState = rngState &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return rngState
        }

        if distractors.count < distractorTarget && !chapterVocabulary.isEmpty {
            let offset = Int(nextRand() % UInt64(chapterVocabulary.count))
            for step in 0..<chapterVocabulary.count {
                let candidate = chapterVocabulary[(offset + step) % chapterVocabulary.count]
                if seenDistractors.insert(candidate).inserted {
                    distractors.append(candidate)
                    if distractors.count >= distractorTarget { break }
                }
            }
        }

        if distractors.count < distractorTarget {
            for candidate in fallbackPool where seenDistractors.insert(candidate).inserted {
                distractors.append(candidate)
                if distractors.count >= distractorTarget { break }
            }
        }

        var choices: [PreparedExerciseTokenChoice] = []
        choices.reserveCapacity(expectedTokens.count + distractors.count)
        for (idx, token) in expectedTokens.enumerated() {
            choices.append(PreparedExerciseTokenChoice(id: "e_\(idx)_\(token)", text: token, isDistractor: false))
        }
        for (idx, token) in distractors.enumerated() {
            choices.append(PreparedExerciseTokenChoice(id: "d_\(idx)_\(token)", text: token, isDistractor: true))
        }

        // Deterministic Fisher-Yates shuffle
        if choices.count > 1 {
            for idx in stride(from: choices.count - 1, through: 1, by: -1) {
                let swapIdx = Int(nextRand() % UInt64(idx + 1))
                if swapIdx != idx {
                    choices.swapAt(idx, swapIdx)
                }
            }
        }

        return PreparedExercisePractice(
            lines: lines,
            expectedTokens: expectedTokens,
            choices: choices
        )
    }
}

struct PreparedNextPreview: Equatable, Sendable {
    let nextNumber: String?
    let nextTitle: AttributedString?
    let previewText: AttributedString
    let previewSurface: PreparedProseSurface
}

struct PreparedChapterFooter: Equatable, Sendable {
    let chapterId: Int
    let chapterTitle: String
    let previous: PreparedChapterNavTarget?
    let next: PreparedChapterNavTarget?
    let preview: PreparedNextPreview?
}

struct PreparedConceptMediaItem: Identifiable, Equatable, Sendable {
    let id: String
    let item: AnimationManifestItem
    let mediaURL: URL?
}

struct PreparedConceptMedia: Equatable, Sendable {
    let chapterId: Int
    let items: [PreparedConceptMediaItem]
}

enum PreparedReaderBlockKind: Equatable, Sendable {
    case topAnchor(chapterId: Int)
    case opener(PreparedOpener)
    case conceptMedia(PreparedConceptMedia)
    case sectionHeading(PreparedSectionHeading)
    case leadParagraph(PreparedProseSurface)
    case bodyParagraph(PreparedProseSurface)
    case keyPoints(PreparedKeyPoints)
    case imperativeContrast(PreparedContrast)
    case derivationHeader(PreparedDerivationHeader)
    case derivationStep(PreparedDerivationStepRow)
    case pitfall(PreparedPitfall)
    case codePlate(PreparedCodePlate)
    case reductionHandoff(PreparedReductionHandoff)
    case playgroundBridge(PreparedPlaygroundBridge)
    case monographDivision(anchorId: String, indexLabel: String, title: String, subtitle: String?)
    case crossLinks(PreparedCrossLinks)
    case minorSubheading(String)
    case ghcExtension(PreparedGhcExtension)
    case deepInsight(PreparedDeepInsight)
    case pitfallSummaryItem(PreparedPitfallSummaryItem)
    case takeaways(PreparedTakeaways)
    case quizzesHeader(PreparedQuizHeader)
    case quiz(PreparedQuiz)
    case exercise(PreparedExercise)
    case notes(chapterId: Int)
    case footer(PreparedChapterFooter)
}

struct PreparedReaderBlock: Identifiable, Equatable, Sendable {
    let id: String
    let isBreakout: Bool
    let topSpacing: CGFloat
    let kind: PreparedReaderBlockKind
    var blockIndex: Int = 0
    var estimatedHeight: CGFloat = 96
    var cacheKey: PreparedChapterCacheKey = PreparedChapterCacheKey(
        chapterId: 0,
        isHighContrast: false,
        fontScale: .standard
    )

    /// O(1) structural identity comparison (zero deep `AttributedString` equality overhead during scroll/font-scale!)
    static func == (lhs: PreparedReaderBlock, rhs: PreparedReaderBlock) -> Bool {
        lhs.id == rhs.id
            && lhs.blockIndex == rhs.blockIndex
            && lhs.cacheKey == rhs.cacheKey
    }

    init(
        id: String,
        isBreakout: Bool = false,
        topSpacing: CGFloat = 18,
        scrollAnchorId: String? = nil,
        kind: PreparedReaderBlockKind
    ) {
        // Assign anchor ID directly as Identifiable `id` so ForEach serves ScrollViewReader natively with 0 extra `.id()` wrappers
        self.id = scrollAnchorId ?? id
        self.isBreakout = isBreakout
        self.topSpacing = topSpacing
        self.kind = kind
    }

    static func estimateHeight(for kind: PreparedReaderBlockKind, scaleFactor: CGFloat) -> CGFloat {
        let s = scaleFactor
        switch kind {
        case .topAnchor:
            return 1
        case .opener(let o):
            return round((o.epigraphQuote != nil ? 390 : 270) * s)
        case .conceptMedia(let m):
            return CGFloat(max(m.items.count, 1)) * 280
        case .sectionHeading(let h):
            return round(32 * s + h.headingSurface.estimatedHeight())
        case .leadParagraph(let surface):
            return surface.estimatedHeight()
        case .bodyParagraph(let surface):
            return surface.estimatedHeight()
        case .keyPoints(let kp):
            let itemsH = kp.items.reduce(CGFloat(0)) { $0 + $1.surface.estimatedHeight() + 18 }
            return round((54 * s) + itemsH)
        case .imperativeContrast(let c):
            let codeH = max(c.imperativeSurface.totalHeight, c.haskellSurface.totalHeight)
            return round((170 * s) + codeH)
        case .derivationHeader:
            return round(64 * s)
        case .derivationStep(let step):
            return round(step.expressionSurface.totalHeight + (52 * s))
        case .pitfall(let p):
            let codeH = max(p.wrongSurface?.totalHeight ?? 0, p.rightSurface?.totalHeight ?? 0)
            let extra: CGFloat = codeH > 0 ? (codeH + 54) : 0
            return round((148 * s) + extra)
        case .codePlate(let plate):
            let headerH: CGFloat = plate.title != nil ? 40 : 0
            let outputH: CGFloat = plate.outputSurface.map { $0.totalHeight + 24 } ?? 0
            let descH: CGFloat = plate.description != nil ? 44 : 0
            return round(headerH + plate.codeSurface.totalHeight + outputH + descH)
        case .reductionHandoff:
            return round(220 * s)
        case .playgroundBridge:
            return round(185 * s)
        case .monographDivision(_, _, _, let sub):
            return round((sub != nil ? 96 : 64) * s)
        case .crossLinks:
            return round(160 * s)
        case .minorSubheading:
            return round(36 * s)
        case .ghcExtension(let ext):
            return round((150 * s) + ext.example.codeSurface.totalHeight)
        case .deepInsight(let ins):
            let codeH: CGFloat = ins.code.map { 44 + $0.codeSurface.totalHeight } ?? 0
            return round((170 * s) + codeH)
        case .pitfallSummaryItem:
            return round(88 * s)
        case .takeaways(let t):
            return round((84 + CGFloat(t.items.count) * 64) * s)
        case .quizzesHeader:
            return round(82 * s)
        case .quiz(let q):
            return round((160 + CGFloat(q.options.count) * 62) * s)
        case .exercise:
            return round(154 * s)
        case .notes:
            return round(260 * s)
        case .footer:
            return round(280 * s)
        }
    }
}

struct PreparedChapterContent: Equatable, Sendable {
    let key: PreparedChapterCacheKey
    let chapterId: Int
    let formattedNumber: String
    let rawTitle: String
    let title: AttributedString
    let readingMinutes: Int
    let sectionsMeta: [PreparedSectionMeta]
    let sectionFractions: [Double]
    let checkpointAnchorId: String?
    let totalCheckpoints: Int
    let hasAppendix: Bool
    let blocks: [PreparedReaderBlock]
    let blockIndexById: [String: Int]
    let cumulativeEstimatedOffsets: [CGFloat]
    let codeSurfaces: [PreparedCodeSurface]
    let proseSurfaces: [PreparedProseSurface]

    /// O(1) deterministic equality via immutable cache key (eliminates `Array<PreparedReaderBlock>.==` / `AttributedString.==`!)
    static func == (lhs: PreparedChapterContent, rhs: PreparedChapterContent) -> Bool {
        lhs.key == rhs.key
    }
}

/// Bounded in-memory LRU cache keeping up to 48 theme-invariant prepared chapters (full 20-chapter book + multi-scale warm entries).
@MainActor
final class ReaderChapterPreparationCache {
    static let shared = ReaderChapterPreparationCache()

    private let maxEntries = 48
    private var entries: [PreparedChapterCacheKey: PreparedChapterContent] = [:]
    private var order: [PreparedChapterCacheKey] = []

    func contains(_ key: PreparedChapterCacheKey) -> Bool {
        entries[key] != nil
    }

    func get(_ key: PreparedChapterCacheKey) -> PreparedChapterContent? {
        guard let hit = entries[key] else { return nil }
        if let idx = order.firstIndex(of: key) {
            order.remove(at: idx)
            order.append(key)
        }
        return hit
    }

    func set(_ content: PreparedChapterContent, for key: PreparedChapterCacheKey) {
        entries[key] = content
        if let idx = order.firstIndex(of: key) {
            order.remove(at: idx)
        }
        order.append(key)
        while order.count > maxEntries {
            let evicted = order.removeFirst()
            entries.removeValue(forKey: evicted)
        }
    }
}

/// Pure off-main-thread builder producing flat pre-rendered `AttributedString` blocks.
/// Zero UIKit/MainActor access; safe inside `Task.detached(priority: .userInitiated)`.
enum PreparedChapterBuilder {
    private static let quizLetters = ["A", "B", "C", "D", "E", "F"]

    struct Snapshot: Sendable {
        let chapter: Chapter
        let knowledge: ChapterKnowledge?
        let conceptMediaItems: [PreparedConceptMediaItem]
        let previousChapter: (id: Int, formattedNumber: String, title: String)?
        let nextChapter: (id: Int, formattedNumber: String, title: String)?
        let reductionsById: [String: ReductionScenario]
        let hackageItems: [HackageSignature]
        let isHighContrast: Bool
        let fontScale: ReaderFontScale
        let dynamicTypeSize: DynamicTypeSize
    }

    static func build(from snapshot: Snapshot) -> PreparedChapterContent {
        BuildContext(snapshot: snapshot).build()
    }

    private final class BuildContext {
        let snapshot: Snapshot
        let chapter: Chapter
        let isHighContrast: Bool
        let fontScale: ReaderFontScale
        let dynamicTypeSize: DynamicTypeSize
        let dynamicTypeMultiplier: CGFloat
        let dynamicTypeBucket: Int

        let bodyCodeSize: CGFloat
        let smallCodeSize: CGFloat
        let headingCodeSize: CGFloat
        let titleCodeSize: CGFloat
        let cardTitleCodeSize: CGFloat
        let bridgeTitleCodeSize: CGFloat
        let plateTitleCodeSize: CGFloat
        let hintCodeSize: CGFloat
        let navTitleCodeSize: CGFloat
        let outputCodeSize: CGFloat

        let allChapterQuizIds: [String]
        let inlineFirstQuiz: QuizQuestion?
        let checkpointAnchorId: String?

        var collectedCodeSurfaces: [PreparedCodeSurface] = []
        var collectedProseSurfaces: [PreparedProseSurface] = []

        init(snapshot: Snapshot) {
            self.snapshot = snapshot
            self.chapter = snapshot.chapter
            self.isHighContrast = snapshot.isHighContrast
            self.fontScale = snapshot.fontScale
            self.dynamicTypeSize = snapshot.dynamicTypeSize
            self.dynamicTypeMultiplier = ReaderFontScale.dynamicTypeMultiplier(for: snapshot.dynamicTypeSize)
            self.dynamicTypeBucket = ReaderFontScale.dynamicTypeBucket(for: snapshot.dynamicTypeSize)

            let bodyCodeSize = snapshot.fontScale.codePointSize(for: snapshot.dynamicTypeSize)
            self.bodyCodeSize = bodyCodeSize
            self.smallCodeSize = max(12.5, bodyCodeSize - 1.0)
            self.headingCodeSize = round(18 * snapshot.fontScale.scaleFactor * dynamicTypeMultiplier)
            self.titleCodeSize = round(24 * snapshot.fontScale.scaleFactor * dynamicTypeMultiplier)
            self.cardTitleCodeSize = snapshot.fontScale.scaledCodePoints(14, dynamicTypeSize: snapshot.dynamicTypeSize)
            self.bridgeTitleCodeSize = snapshot.fontScale.scaledCodePoints(14.5, dynamicTypeSize: snapshot.dynamicTypeSize)
            self.plateTitleCodeSize = snapshot.fontScale.scaledCodePoints(12, dynamicTypeSize: snapshot.dynamicTypeSize)
            self.hintCodeSize = snapshot.fontScale.scaledCodePoints(12.5, dynamicTypeSize: snapshot.dynamicTypeSize)
            self.navTitleCodeSize = snapshot.fontScale.scaledCodePoints(13, dynamicTypeSize: snapshot.dynamicTypeSize)
            self.outputCodeSize = snapshot.fontScale.scaledCodePoints(12.5, dynamicTypeSize: snapshot.dynamicTypeSize)

            self.allChapterQuizIds = snapshot.chapter.quizzes.map(\.id)
            self.inlineFirstQuiz = (snapshot.chapter.sections.count >= 2 && !snapshot.chapter.quizzes.isEmpty)
                ? snapshot.chapter.quizzes[0]
                : nil
            self.checkpointAnchorId = snapshot.chapter.quizzes.isEmpty ? nil : "chapter-\(snapshot.chapter.id)-checkpoint"

            self.collectedCodeSurfaces.reserveCapacity(32)
            self.collectedProseSurfaces.reserveCapacity(96)
        }

        func build() -> PreparedChapterContent {
            var blocks: [PreparedReaderBlock] = []
            blocks.reserveCapacity(64)

            let openerTitle = appendOpenerAndBridges(to: &blocks)
            let sectionBlockPositions = appendSections(to: &blocks)
            let hasAppendix = appendKnowledgeAppendix(to: &blocks)
            appendPitfallsSummary(to: &blocks)
            appendTakeaways(to: &blocks)
            appendFinaleQuizzes(to: &blocks)
            appendExercises(to: &blocks)
            appendNotesAndFooter(to: &blocks)

            return assemblePreparedContent(
                blocks: blocks,
                sectionBlockPositions: sectionBlockPositions,
                openerTitle: openerTitle,
                hasAppendix: hasAppendix
            )
        }

        private func inline(_ text: String, codeSize: CGFloat, showBackground: Bool = true) -> AttributedString {
            EditorialInlineMarkdown.attributedString(
                text,
                isHighContrast: isHighContrast,
                codePointSize: codeSize,
                showCodeBackground: showBackground
            )
        }

        private func highlight(_ code: String) -> AttributedString {
            HaskellSyntaxHighlighter.highlight(code)
        }

        private func registerSurface(_ surface: PreparedCodeSurface, prewarm: Bool = true) -> PreparedCodeSurface {
            if prewarm {
                collectedCodeSurfaces.append(surface)
            }
            return surface
        }

        private func registerProse(
            _ rawText: String,
            style: ProseTypographyStyle,
            inkTone: ProseInkTone,
            background: ProseBackgroundKind,
            codeSize: CGFloat,
            isHeaderTrait: Bool = false,
            usesBreakoutWidth: Bool = false,
            widthInset: CGFloat = 0,
            prewarm: Bool = true
        ) -> PreparedProseSurface {
            let surface = PreparedProseSurface.make(
                rawText: rawText,
                style: style,
                inkTone: inkTone,
                background: background,
                fontScale: fontScale,
                dynamicTypeMultiplier: dynamicTypeMultiplier,
                codePointSize: codeSize,
                isHighContrast: isHighContrast,
                isHeaderTrait: isHeaderTrait,
                usesBreakoutWidth: usesBreakoutWidth,
                widthInset: widthInset,
                defaultWidthHint: usesBreakoutWidth ? 816 : 700
            )
            if prewarm {
                collectedProseSurfaces.append(surface)
            }
            return surface
        }

        private func buildCodePlate(
            title: String?,
            code: String,
            displayCode: String? = nil,
            expectedOutput: String? = nil,
            description: String? = nil,
            typeQuery: String? = nil,
            prewarm: Bool = true
        ) -> PreparedCodePlate {
            let visible: String
            if let displayCode, !displayCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                visible = displayCode
            } else {
                visible = code
            }
            let renderedTitle: AttributedString? = {
                guard let title, !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
                return inline(title, codeSize: plateTitleCodeSize, showBackground: false)
            }()
            let renderedDesc: AttributedString? = {
                guard let description, !description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
                return inline(description, codeSize: smallCodeSize)
            }()
            let descSurface: PreparedProseSurface? = {
                guard let description, !description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
                return registerProse(
                    description,
                    style: .footnote,
                    inkTone: .codeMuted,
                    background: .codeHeader,
                    codeSize: smallCodeSize,
                    widthInset: 32,
                    prewarm: prewarm
                )
            }()
            let trimmedOutput = expectedOutput?.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedOutput = (trimmedOutput?.isEmpty == false) ? expectedOutput : nil
            let trimmedTypeQuery = typeQuery?.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedTypeQuery = (trimmedTypeQuery?.isEmpty == false) ? trimmedTypeQuery : nil
            var count = 1
            for scalar in visible.unicodeScalars where scalar == "\n" {
                count += 1
            }
            let showsGutter = count >= 2
            let codeSurface = registerSurface(
                PreparedCodeSurface.make(
                    rawCode: visible,
                    isSyntaxHighlighted: true,
                    fontSize: bodyCodeSize,
                    lineSpacing: 5.5,
                    showsLeftRail: true,
                    showsGutter: showsGutter,
                    leadingPadding: showsGutter ? 14 : 13,
                    trailingPadding: 18,
                    topPadding: 16,
                    bottomPadding: 16,
                    showsScrollIndicators: true,
                    usesHeaderBackground: false
                ),
                prewarm: prewarm
            )
            let outputSurface: PreparedCodeSurface? = resolvedOutput.map { output in
                registerSurface(
                    PreparedCodeSurface.make(
                        rawCode: output,
                        isSyntaxHighlighted: false,
                        fontSize: outputCodeSize,
                        lineSpacing: 3.5,
                        showsLeftRail: false,
                        showsGutter: false,
                        leadingPadding: 0,
                        trailingPadding: 8,
                        topPadding: 1,
                        bottomPadding: 1,
                        showsScrollIndicators: false,
                        usesHeaderBackground: true
                    ),
                    prewarm: prewarm
                )
            }
            return PreparedCodePlate(
                title: renderedTitle,
                codeSurface: codeSurface,
                lineCount: count,
                outputSurface: outputSurface,
                description: renderedDesc,
                descriptionSurface: descSurface,
                typeQuery: resolvedTypeQuery
            )
        }

        private func appendOpenerAndBridges(to blocks: inout [PreparedReaderBlock]) -> AttributedString {
            // 0. Top scroll anchor
            blocks.append(
                PreparedReaderBlock(
                    id: "ch\(chapter.id)-top",
                    topSpacing: 0,
                    scrollAnchorId: "chapter-top-\(chapter.id)",
                    kind: .topAnchor(chapterId: chapter.id)
                )
            )

        // 1. Sculptural Swiss-Japanese Monograph Opener
        let openerTitle = inline(chapter.title, codeSize: titleCodeSize, showBackground: false)
        let openerSubtitle: AttributedString? = chapter.subtitle.isEmpty
            ? nil
            : inline(chapter.subtitle, codeSize: max(14, fontScale.codePointSize), showBackground: false)
        let epigraphQuote: AttributedString? = chapter.epigraph.map {
            inline($0.quote, codeSize: bodyCodeSize, showBackground: false)
        }
        let epigraphQuoteWideSurface: PreparedProseSurface? = chapter.epigraph.map {
            registerProse(
                $0.quote,
                style: .epigraphWide,
                inkTone: .secondaryInk,
                background: .canvas,
                codeSize: bodyCodeSize,
                widthInset: 185,
                prewarm: true
            )
        }
        let epigraphQuoteNarrowSurface: PreparedProseSurface? = chapter.epigraph.map {
            registerProse(
                $0.quote,
                style: .epigraphNarrow,
                inkTone: .secondaryInk,
                background: .canvas,
                codeSize: bodyCodeSize,
                widthInset: 70,
                prewarm: false
            )
        }
        let epigraphSource: String? = {
            guard let source = chapter.epigraph?.source, !source.isEmpty else { return nil }
            return source
        }()

        let goals: [PreparedLearningGoal] = chapter.learningGoals.enumerated().map { idx, goal in
            PreparedLearningGoal(
                id: "ch\(chapter.id)-goal-\(idx)",
                indexLabel: String(format: "%02d", idx + 1),
                text: inline(goal, codeSize: smallCodeSize)
            )
        }

        let shortStageLabel: String = {
            let trimmed = chapter.stageLabel.trimmingCharacters(in: .whitespacesAndNewlines)
            if let range = trimmed.range(of: "·") {
                let suffix = trimmed[range.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
                if !suffix.isEmpty { return suffix }
            }
            return trimmed
        }()

        blocks.append(
            PreparedReaderBlock(
                id: "ch\(chapter.id)-opener",
                topSpacing: 0,
                kind: .opener(
                    PreparedOpener(
                        chapterId: chapter.id,
                        formattedNumber: chapter.formattedNumber,
                        chapterNumberLabel: "第 \(chapter.formattedNumber) 章",
                        rawTitle: chapter.title,
                        stageLabel: shortStageLabel,
                        difficulty: chapter.difficulty.trimmingCharacters(in: .whitespacesAndNewlines),
                        readingMinutesLabel: "\(chapter.readingMinutes) 分钟",
                        title: openerTitle,
                        subtitle: openerSubtitle,
                        epigraphQuote: epigraphQuote,
                        epigraphQuoteWideSurface: epigraphQuoteWideSurface,
                        epigraphQuoteNarrowSurface: epigraphQuoteNarrowSurface,
                        epigraphSource: epigraphSource,
                        epigraphHighlightKey: "ch\(chapter.id)::epigraph",
                        learningGoals: goals
                    )
                )
            )
        )

        // 1.25 Quiet Museum-Grade Interactive Playground Deep-Link Bridge (Ch. 06 / 07 / 11 / 12 / 13)
        if let playgroundBridge = resolvePlaygroundBridge() {
            blocks.append(
                PreparedReaderBlock(
                    id: "ch\(chapter.id)-playground-bridge-\(playgroundBridge.kind.rawValue)",
                    topSpacing: 22,
                    scrollAnchorId: "chapter-\(chapter.id)-playground-bridge",
                    kind: .playgroundBridge(playgroundBridge)
                )
            )
        }

        // 1.5 Inline Concept Explainer Video Plate (Paused-by-default Manim HD Video on Ch.06 / Ch.11 / Ch.14)
        if !snapshot.conceptMediaItems.isEmpty {
            blocks.append(
                PreparedReaderBlock(
                    id: "ch\(chapter.id)-concept-media",
                    isBreakout: snapshot.conceptMediaItems.count > 1,
                    topSpacing: 26,
                    scrollAnchorId: "chapter-\(chapter.id)-media",
                    kind: .conceptMedia(
                        PreparedConceptMedia(
                            chapterId: chapter.id,
                            items: snapshot.conceptMediaItems
                        )
                    )
                )
            )
        }

        return openerTitle
        }

        private func resolvePlaygroundBridge() -> PreparedPlaygroundBridge? {
            switch chapter.id {
            case 6:
                let kind: InteractivePlaygroundKind = .cubeComposer
                return PreparedPlaygroundBridge(
                    kind: kind,
                    badgeText: "交互工坊",
                    subtitleTag: "",
                    title: "Cube Composer · 高阶函数流水线",
                    description: "亲手拼接 map / filter / reverse 流水线，直观观察每步中间状态",
                    highlightedSample: highlight("reverse . filter even . map (+1) $ [1..5]"),
                    ctaLabel: "进入工坊",
                    iconName: kind.iconName
                )
            case 11, 12:
                let kind: InteractivePlaygroundKind = .ensoDataflow
                return PreparedPlaygroundBridge(
                    kind: kind,
                    badgeText: "交互工坊",
                    subtitleTag: "",
                    title: "Enso · 类型自适应数据流",
                    description: "调节 Maybe / Either 输入，观察短路效应沿连线实时传播",
                    highlightedSample: highlight("Just 12 >>= pure . (* 2) >>= safeDiv 2"),
                    ctaLabel: "进入工坊",
                    iconName: kind.iconName
                )
            case 7, 13:
                let kind: InteractivePlaygroundKind = .strudelRhythm
                return PreparedPlaygroundBridge(
                    kind: kind,
                    badgeText: "交互工坊",
                    subtitleTag: "",
                    title: "Strudel · 纯函数节奏工坊",
                    description: "用 fast / rev / every 2 纯函数变换实时编排循环节拍",
                    highlightedSample: highlight("every 2 rev . fast 2 $ sound \"bd ~ sn ~\""),
                    ctaLabel: "进入工坊",
                    iconName: kind.iconName
                )
            case 14:
                let kind: InteractivePlaygroundKind = .opticsLens
                return PreparedPlaygroundBridge(
                    kind: kind,
                    badgeText: "交互工坊",
                    subtitleTag: "",
                    title: "Optics / Lens · 不可变嵌套焦点镜",
                    description: "组合 Lens / Prism / Traversal 聚焦深层不可变记录并验证三条光学定律",
                    highlightedSample: highlight("user & address . city .~ \"Kyoto\""),
                    ctaLabel: "进入工坊",
                    iconName: kind.iconName
                )
            default:
                return nil
            }
        }

        // Precompute quiz helper so Quiz 0 can be interwoven right after Section 2 (Brilliant active pulse)
        // while remaining quizzes form the chapter mastery finale — strictly ZERO quiz duplication!
        private func buildPreparedQuiz(
            _ quiz: QuizQuestion,
            quizIndex: Int,
            isInlinePulse: Bool,
            nextScrollAnchorId: String?,
            nextScrollLabel: String?
        ) -> PreparedQuiz {
            let options = quiz.options.enumerated().map { optIdx, optText in
                let letter = optIdx < PreparedChapterBuilder.quizLetters.count ? PreparedChapterBuilder.quizLetters[optIdx] : "\(optIdx + 1)"
                let optCodeSize = max(13, bodyCodeSize)
                return PreparedQuizOption(
                    id: optIdx,
                    letter: letter,
                    text: inline(optText, codeSize: optCodeSize),
                    surface: registerProse(
                        optText,
                        style: .caption,
                        inkTone: .ink,
                        background: .canvas,
                        codeSize: optCodeSize,
                        usesBreakoutWidth: true,
                        widthInset: 116.5
                    ),
                    rawText: optText
                )
            }
            let trimmedCheck = quiz.codeCheck?.trimmingCharacters(in: .whitespacesAndNewlines)
            let hasCodeCheck = trimmedCheck?.isEmpty == false
            let questionCodeSize = max(13.5, bodyCodeSize)
            return PreparedQuiz(
                chapterId: chapter.id,
                quizId: quiz.id,
                quizIndex: quizIndex,
                chapterQuizIds: allChapterQuizIds,
                numberLabel: String(format: "%02d", quizIndex + 1),
                isInlinePulse: isInlinePulse,
                nextScrollAnchorId: nextScrollAnchorId,
                nextScrollLabel: nextScrollLabel,
                question: inline(quiz.question, codeSize: questionCodeSize),
                questionSurface: registerProse(
                    quiz.question,
                    style: .cardTitle,
                    inkTone: .ink,
                    background: .folio,
                    codeSize: questionCodeSize,
                    usesBreakoutWidth: true,
                    widthInset: 42.5
                ),
                options: options,
                correctIndex: quiz.correctIndex,
                hint: inline(quiz.hint, codeSize: hintCodeSize),
                explanation: inline(quiz.explanation, codeSize: smallCodeSize),
                codeCheckSurface: hasCodeCheck
                    ? registerSurface(
                        PreparedCodeSurface.make(
                            rawCode: quiz.codeCheck!,
                            isSyntaxHighlighted: true,
                            fontSize: bodyCodeSize,
                            lineSpacing: 4.5,
                            showsScrollIndicators: false
                        ),
                        prewarm: false
                    )
                    : nil
            )
        }

        // 2. Main Sections — 100% flattened 1-to-1 blocks for locked 120fps LazyVStack virtualization
        private func appendSections(
            to blocks: inout [PreparedReaderBlock]
        ) -> [(section: ChapterSection, index: Int, blockIndex: Int)] {
            let totalSections = chapter.sections.count
            var sectionBlockPositions: [(section: ChapterSection, index: Int, blockIndex: Int)] = []
            sectionBlockPositions.reserveCapacity(totalSections)

        for (sectionIdx, section) in chapter.sections.enumerated() {
            let secPrefix = "ch\(chapter.id)-sec-\(section.id)"
            sectionBlockPositions.append((section: section, index: sectionIdx, blockIndex: blocks.count))

            blocks.append(
                PreparedReaderBlock(
                    id: "\(secPrefix)-heading",
                    topSpacing: sectionIdx == 0 ? 40 : 54,
                    scrollAnchorId: section.id,
                    kind: .sectionHeading(
                        PreparedSectionHeading(
                            sectionId: section.id,
                            indexLabel: String(format: "%02d", sectionIdx + 1),
                            index: sectionIdx,
                            totalSections: totalSections,
                            heading: inline(section.heading, codeSize: headingCodeSize, showBackground: false),
                            headingSurface: registerProse(
                                section.heading,
                                style: .sectionHeading,
                                inkTone: .ink,
                                background: .canvas,
                                codeSize: headingCodeSize,
                                isHeaderTrait: true,
                                widthInset: 0
                            )
                        )
                    )
                )
            )

            let hasLead = section.lead.map { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } ?? false
            if let lead = section.lead, hasLead {
                blocks.append(
                    PreparedReaderBlock(
                        id: "\(secPrefix)-lead",
                        topSpacing: 18,
                        kind: .leadParagraph(
                            registerProse(
                                lead,
                                style: .lead,
                                inkTone: .ink,
                                background: .canvas,
                                codeSize: fontScale.codePointSize,
                                widthInset: 0
                            )
                        )
                    )
                )
            }

            for (pIdx, paragraph) in section.content.enumerated() {
                blocks.append(
                    PreparedReaderBlock(
                        id: "\(secPrefix)-p-\(pIdx)",
                        topSpacing: pIdx == 0 ? (hasLead ? 22 : 20) : 26,
                        kind: .bodyParagraph(
                            registerProse(
                                paragraph,
                                style: .body,
                                inkTone: .ink,
                                background: .canvas,
                                codeSize: bodyCodeSize,
                                widthInset: 0
                            )
                        )
                    )
                )
            }

            if let keyPoints = section.keyPoints, !keyPoints.isEmpty {
                let items = keyPoints.enumerated().map { idx, text in
                    PreparedKeyPointItem(
                        id: "ch\(chapter.id)::\(section.id)::kp::\(idx)",
                        indexLabel: String(format: "%02d", idx + 1),
                        text: inline(text, codeSize: smallCodeSize),
                        surface: registerProse(
                            text,
                            style: .keyPoint,
                            inkTone: .secondaryInk,
                            background: .folio,
                            codeSize: smallCodeSize,
                            widthInset: 137.5
                        ),
                        rawText: text
                    )
                }
                blocks.append(
                    PreparedReaderBlock(
                        id: "\(secPrefix)-keypoints",
                        topSpacing: 28,
                        kind: .keyPoints(
                            PreparedKeyPoints(
                                chapterId: chapter.id,
                                sectionId: section.id,
                                items: items
                            )
                        )
                    )
                )
            }

            if let contrast = section.imperativeContrast {
                blocks.append(
                    PreparedReaderBlock(
                        id: "\(secPrefix)-contrast",
                        isBreakout: true,
                        topSpacing: 32,
                        kind: .imperativeContrast(
                            PreparedContrast(
                                title: inline(contrast.title, codeSize: cardTitleCodeSize, showBackground: false),
                                imperativeLabel: contrast.imperativeLabel ?? "命令式写法",
                                imperativeSurface: registerSurface(
                                    PreparedCodeSurface.make(
                                        rawCode: contrast.imperative,
                                        isSyntaxHighlighted: false,
                                        fontSize: bodyCodeSize,
                                        lineSpacing: 5.5,
                                        leadingPadding: 14,
                                        trailingPadding: 14,
                                        topPadding: 14,
                                        bottomPadding: 14,
                                        showsScrollIndicators: true
                                    )
                                ),
                                haskellSurface: registerSurface(
                                    PreparedCodeSurface.make(
                                        rawCode: contrast.haskell,
                                        isSyntaxHighlighted: true,
                                        fontSize: bodyCodeSize,
                                        lineSpacing: 5.5,
                                        leadingPadding: 14,
                                        trailingPadding: 14,
                                        topPadding: 14,
                                        bottomPadding: 14,
                                        showsScrollIndicators: true
                                    )
                                ),
                                insight: inline(contrast.insight, codeSize: smallCodeSize),
                                insightSurface: registerProse(
                                    contrast.insight,
                                    style: .captionAiry,
                                    inkTone: .secondaryInk,
                                    background: .canvas,
                                    codeSize: smallCodeSize,
                                    usesBreakoutWidth: true,
                                    widthInset: 14
                                )
                            )
                        )
                    )
                )
            }

            if let derivation = section.derivation, !derivation.steps.isEmpty {
                // Flattened into atomic header + individual step blocks so long 6-10 step proofs virtualize 1 step per frame
                blocks.append(
                    PreparedReaderBlock(
                        id: "\(secPrefix)-derivation-header",
                        topSpacing: 32,
                        kind: .derivationHeader(
                            PreparedDerivationHeader(
                                title: inline(derivation.title, codeSize: cardTitleCodeSize, showBackground: false)
                            )
                        )
                    )
                )

                let lastStepIdx = derivation.steps.count - 1
                for (idx, step) in derivation.steps.enumerated() {
                    let noteCodeSize = max(12, smallCodeSize - 0.5)
                    blocks.append(
                        PreparedReaderBlock(
                            id: "\(secPrefix)-deriv-step-\(idx)",
                            topSpacing: idx == 0 ? 18 : 0,
                            kind: .derivationStep(
                                PreparedDerivationStepRow(
                                    indexLabel: String(format: "%02d", idx + 1),
                                    expressionSurface: registerSurface(
                                        PreparedCodeSurface.make(
                                            rawCode: step.expression,
                                            isSyntaxHighlighted: true,
                                            fontSize: bodyCodeSize,
                                            lineSpacing: 4.5,
                                            leadingPadding: 10,
                                            trailingPadding: 14,
                                            topPadding: 10,
                                            bottomPadding: 10,
                                            showsScrollIndicators: false
                                        )
                                    ),
                                    rawExpression: step.expression,
                                    note: inline(step.note, codeSize: noteCodeSize),
                                    noteSurface: registerProse(
                                        step.note,
                                        style: .footnoteStep,
                                        inkTone: .secondaryInk,
                                        background: .canvas,
                                        codeSize: noteCodeSize,
                                        widthInset: 40
                                    ),
                                    rawNote: step.note,
                                    isLast: idx == lastStepIdx
                                )
                            )
                        )
                    )
                }
            }

            if let pitfall = section.pitfall {
                let wrong = pitfall.wrongCode?.trimmingCharacters(in: .whitespacesAndNewlines)
                let right = pitfall.rightCode?.trimmingCharacters(in: .whitespacesAndNewlines)
                let hasWrong = wrong?.isEmpty == false
                let hasRight = right?.isEmpty == false
                blocks.append(
                    PreparedReaderBlock(
                        id: "\(secPrefix)-pitfall",
                        topSpacing: 28,
                        kind: .pitfall(
                            PreparedPitfall(
                                title: inline(pitfall.title, codeSize: cardTitleCodeSize, showBackground: false),
                                body: inline(pitfall.body, codeSize: bodyCodeSize),
                                bodySurface: registerProse(
                                    pitfall.body,
                                    style: .bodyTight,
                                    inkTone: .secondaryInk,
                                    background: .pitfallBackground,
                                    codeSize: bodyCodeSize,
                                    widthInset: 43
                                ),
                                wrongSurface: hasWrong
                                    ? registerSurface(
                                        PreparedCodeSurface.make(
                                            rawCode: pitfall.wrongCode!,
                                            isSyntaxHighlighted: true,
                                            fontSize: bodyCodeSize,
                                            lineSpacing: 5.0,
                                            showsScrollIndicators: false
                                        )
                                    )
                                    : nil,
                                rightSurface: hasRight
                                    ? registerSurface(
                                        PreparedCodeSurface.make(
                                            rawCode: pitfall.rightCode!,
                                            isSyntaxHighlighted: true,
                                            fontSize: bodyCodeSize,
                                            lineSpacing: 5.0,
                                            showsScrollIndicators: false
                                        )
                                    )
                                    : nil
                            )
                        )
                    )
                )
            }

            if let code = section.code {
                blocks.append(
                    PreparedReaderBlock(
                        id: "\(secPrefix)-code-\(code.id)",
                        topSpacing: 28,
                        kind: .codePlate(
                            buildCodePlate(
                                title: code.title,
                                code: code.code,
                                displayCode: code.displayCode,
                                expectedOutput: code.expectedOutput,
                                description: code.description,
                                typeQuery: code.typeQuery
                            )
                        )
                    )
                )
            }

            if let extraCodes = section.extraCodes, !extraCodes.isEmpty {
                for (eIdx, extra) in extraCodes.enumerated() {
                    blocks.append(
                        PreparedReaderBlock(
                            id: "\(secPrefix)-extra-\(extra.id)-\(eIdx)",
                            topSpacing: 22,
                            kind: .codePlate(
                                buildCodePlate(
                                    title: extra.title,
                                    code: extra.code,
                                    displayCode: extra.displayCode,
                                    expectedOutput: extra.expectedOutput,
                                    description: extra.description,
                                    typeQuery: extra.typeQuery
                                )
                            )
                        )
                    )
                }
            }

            if let reductionId = section.embedReduction,
               let scenario = snapshot.reductionsById[reductionId] {
                let primary = scenario.variants.first
                let expr = primary?.expression.trimmingCharacters(in: .whitespacesAndNewlines)
                let hasExpr = expr?.isEmpty == false
                blocks.append(
                    PreparedReaderBlock(
                        id: "\(secPrefix)-reduction-\(scenario.id)",
                        topSpacing: 30,
                        kind: .reductionHandoff(
                            PreparedReductionHandoff(
                                scenarioId: scenario.id,
                                num: scenario.num,
                                totalSteps: primary?.steps.count ?? 0,
                                title: inline(scenario.title, codeSize: bridgeTitleCodeSize, showBackground: false),
                                rawTitle: scenario.title,
                                tagline: scenario.tagline.isEmpty ? nil : inline(scenario.tagline, codeSize: smallCodeSize),
                                expressionSurface: hasExpr
                                    ? registerSurface(
                                        PreparedCodeSurface.make(
                                            rawCode: primary!.expression,
                                            isSyntaxHighlighted: true,
                                            fontSize: bodyCodeSize,
                                            lineSpacing: 4.5,
                                            showsScrollIndicators: false
                                        )
                                    )
                                    : nil
                            )
                        )
                    )
                )
            }

            // Brilliant.org Mid-Chapter Active Checkpoint Pulse right after Section 2 (index 1)
            if sectionIdx == 1, let firstQuiz = inlineFirstQuiz {
                let nextSectionAnchor = chapter.sections.count > 2 ? chapter.sections[2].id : nil
                let nextSectionLabel = chapter.sections.count > 2 ? "继续下一节" : nil
                blocks.append(
                    PreparedReaderBlock(
                        id: "ch\(chapter.id)-quiz-\(firstQuiz.id)",
                        isBreakout: true,
                        topSpacing: 38,
                        scrollAnchorId: "chapter-\(chapter.id)-checkpoint",
                        kind: .quiz(
                            buildPreparedQuiz(
                                firstQuiz,
                                quizIndex: 0,
                                isInlinePulse: true,
                                nextScrollAnchorId: nextSectionAnchor,
                                nextScrollLabel: nextSectionLabel
                            )
                        )
                    )
                )
            }
        }

            return sectionBlockPositions
        }

        // 3. Chapter Knowledge Appendix
        private func appendKnowledgeAppendix(to blocks: inout [PreparedReaderBlock]) -> Bool {
            let knowledge = snapshot.knowledge
            let playgroundLinks = PreparedChapterBuilder.resolveRelatedLabPlaygrounds(for: chapter)
        let hasExtensions = !(knowledge?.ghcExtensions.isEmpty ?? true)
        let hasInsights = !(knowledge?.deepInsights.isEmpty ?? true)
        let hasLinks = !(knowledge?.relatedReductionIds.isEmpty ?? true)
            || !(knowledge?.relatedTypeclassIds.isEmpty ?? true)
            || !playgroundLinks.isEmpty
            || !snapshot.hackageItems.isEmpty
        let hasAppendix = hasExtensions || hasInsights || hasLinks

        if hasAppendix {
            blocks.append(
                PreparedReaderBlock(
                    id: "ch\(chapter.id)-appendix-header",
                    topSpacing: 56,
                    scrollAnchorId: "chapter-\(chapter.id)-appendix",
                    kind: .monographDivision(
                        anchorId: "chapter-\(chapter.id)-appendix",
                        indexLabel: "附",
                        title: "延伸典籍与生态联动",
                        subtitle: nil
                    )
                )
            )

            if hasLinks {
                let reductionLinks = (knowledge?.relatedReductionIds ?? []).map { rid in
                    PreparedCrossLinkItem(
                        id: "red-\(rid)",
                        label: snapshot.reductionsById[rid]?.shortTitle ?? rid,
                        target: rid
                    )
                }
                let typeclassLinks = (knowledge?.relatedTypeclassIds ?? []).map { tid in
                    PreparedCrossLinkItem(id: "tc-\(tid)", label: tid, target: tid)
                }
                let hackageLinks = snapshot.hackageItems.map { sig in
                    PreparedCrossLinkItem(
                        id: "hack-\(sig.id)",
                        label: sig.name,
                        target: sig.id
                    )
                }
                blocks.append(
                    PreparedReaderBlock(
                        id: "ch\(chapter.id)-crosslinks",
                        topSpacing: 18,
                        kind: .crossLinks(
                            PreparedCrossLinks(
                                reductions: reductionLinks,
                                typeclasses: typeclassLinks,
                                playgrounds: playgroundLinks,
                                hackageRefs: hackageLinks
                            )
                        )
                    )
                )
            }

            if hasExtensions, let extensions = knowledge?.ghcExtensions {
                blocks.append(
                    PreparedReaderBlock(
                        id: "ch\(chapter.id)-ext-subhead",
                        topSpacing: 28,
                        kind: .minorSubheading("GHC 语言扩展")
                    )
                )

                for (idx, ext) in extensions.enumerated() {
                    blocks.append(
                        PreparedReaderBlock(
                            id: "ch\(chapter.id)-ext-\(idx)-\(ext.name)",
                            topSpacing: idx == 0 ? 14 : 20,
                            kind: .ghcExtension(
                                PreparedGhcExtension(
                                    name: ext.name,
                                    status: ext.status,
                                    since: ext.since,
                                    isDefault: ext.status.contains("默认"),
                                    pragma: ext.pragma,
                                    summary: inline(ext.summary, codeSize: smallCodeSize),
                                    summarySurface: registerProse(
                                        ext.summary,
                                        style: .caption,
                                        inkTone: .secondaryInk,
                                        background: .canvas,
                                        codeSize: smallCodeSize,
                                        widthInset: 0
                                    ),
                                    example: buildCodePlate(title: nil, code: ext.example)
                                )
                            )
                        )
                    )
                }
            }

            if hasInsights, let insights = knowledge?.deepInsights {
                blocks.append(
                    PreparedReaderBlock(
                        id: "ch\(chapter.id)-insight-subhead",
                        topSpacing: 32,
                        kind: .minorSubheading("深度洞察")
                    )
                )

                for (idx, insight) in insights.enumerated() {
                    let trimmedCode = insight.code?.trimmingCharacters(in: .whitespacesAndNewlines)
                    let codePlate: PreparedCodePlate? = (trimmedCode?.isEmpty == false)
                        ? buildCodePlate(title: nil, code: insight.code!)
                        : nil
                    blocks.append(
                        PreparedReaderBlock(
                            id: "ch\(chapter.id)-insight-\(idx)-\(insight.title)",
                            topSpacing: idx == 0 ? 14 : 24,
                            kind: .deepInsight(
                                PreparedDeepInsight(
                                    tag: insight.tag,
                                    source: insight.source,
                                    title: inline(insight.title, codeSize: bridgeTitleCodeSize, showBackground: false),
                                    body: inline(insight.body, codeSize: bodyCodeSize),
                                    bodySurface: registerProse(
                                        insight.body,
                                        style: .body,
                                        inkTone: .secondaryInk,
                                        background: .canvas,
                                        codeSize: bodyCodeSize,
                                        widthInset: 0
                                    ),
                                    code: codePlate
                                )
                            )
                        )
                    )
                }
            }
        }

            return hasAppendix
        }

        // 4. Pitfalls Summary
        private func appendPitfallsSummary(to blocks: inout [PreparedReaderBlock]) {
            if let pitfalls = chapter.pitfallsSummary, !pitfalls.isEmpty {
            blocks.append(
                PreparedReaderBlock(
                    id: "ch\(chapter.id)-pitfalls-header",
                    topSpacing: 56,
                    scrollAnchorId: "chapter-\(chapter.id)-pitfalls",
                    kind: .monographDivision(
                        anchorId: "chapter-\(chapter.id)-pitfalls",
                        indexLabel: "辨",
                        title: "高频易错点速览",
                        subtitle: nil
                    )
                )
            )

            for (idx, item) in pitfalls.enumerated() {
                blocks.append(
                    PreparedReaderBlock(
                        id: "ch\(chapter.id)-pitfall-summary-\(idx)",
                        topSpacing: idx == 0 ? 16 : 12,
                        kind: .pitfallSummaryItem(
                            PreparedPitfallSummaryItem(
                                indexLabel: String(format: "%02d", idx + 1),
                                title: inline(item.title, codeSize: cardTitleCodeSize, showBackground: false),
                                detail: inline(item.detail, codeSize: smallCodeSize),
                                detailSurface: registerProse(
                                    item.detail,
                                    style: .caption,
                                    inkTone: .secondaryInk,
                                    background: .canvas,
                                    codeSize: smallCodeSize,
                                    widthInset: 36
                                )
                            )
                        )
                    )
                )
            }
        }

        }

        // 5. Takeaways Self-Check Checklist
        private func appendTakeaways(to blocks: inout [PreparedReaderBlock]) {
            if let takeaways = chapter.takeaways, !takeaways.isEmpty {
            let items = takeaways.enumerated().map { idx, text in
                PreparedTakeawayItem(
                    id: "\(chapter.id)::\(idx)",
                    index: idx,
                    text: inline(text, codeSize: bodyCodeSize),
                    surface: registerProse(
                        text,
                        style: .bodyTight,
                        inkTone: .ink,
                        background: .canvas,
                        codeSize: bodyCodeSize,
                        widthInset: 50
                    ),
                    rawText: text
                )
            }
            blocks.append(
                PreparedReaderBlock(
                    id: "ch\(chapter.id)-takeaways",
                    topSpacing: 56,
                    scrollAnchorId: "chapter-\(chapter.id)-takeaways",
                    kind: .takeaways(PreparedTakeaways(chapterId: chapter.id, items: items))
                )
            )
        }

        }

        // 6. Chapter Mastery Finale Checkpoints (remaining quizzes after mid-chapter inline pulse — ZERO duplication)
        private func appendFinaleQuizzes(to blocks: inout [PreparedReaderBlock]) {
            let finaleQuizzes: [(Int, QuizQuestion)] = inlineFirstQuiz != nil
            ? Array(chapter.quizzes.enumerated().dropFirst())
            : Array(chapter.quizzes.enumerated())

        if !finaleQuizzes.isEmpty {
            let answerMap = Dictionary(uniqueKeysWithValues: chapter.quizzes.map { ($0.id, $0.correctIndex) })
            blocks.append(
                PreparedReaderBlock(
                    id: "ch\(chapter.id)-quizzes-header",
                    isBreakout: true,
                    topSpacing: 56,
                    scrollAnchorId: "chapter-\(chapter.id)-quizzes",
                    kind: .quizzesHeader(
                        PreparedQuizHeader(
                            chapterId: chapter.id,
                            chapterQuizIds: allChapterQuizIds,
                            quizAnswerMap: answerMap,
                            hasInlinePreCheckpoint: inlineFirstQuiz != nil
                        )
                    )
                )
            )

            for (localPos, pair) in finaleQuizzes.enumerated() {
                let (quizIdx, quiz) = pair
                let nextAnchor: String?
                let nextLabel: String?
                if localPos + 1 < finaleQuizzes.count {
                    nextAnchor = "ch\(chapter.id)-quiz-\(finaleQuizzes[localPos + 1].1.id)"
                    nextLabel = "继续下一检查点"
                } else if !chapter.exercises.isEmpty {
                    nextAnchor = "chapter-\(chapter.id)-exercises"
                    nextLabel = "前往实战练习"
                } else {
                    nextAnchor = "chapter-\(chapter.id)-notes"
                    nextLabel = "前往批注与草稿纸"
                }

                blocks.append(
                    PreparedReaderBlock(
                        id: "ch\(chapter.id)-quiz-\(quiz.id)",
                        isBreakout: true,
                        topSpacing: localPos == 0 ? 22 : 24,
                        scrollAnchorId: (inlineFirstQuiz == nil && localPos == 0) ? "chapter-\(chapter.id)-checkpoint" : nil,
                        kind: .quiz(
                            buildPreparedQuiz(
                                quiz,
                                quizIndex: quizIdx,
                                isInlinePulse: false,
                                nextScrollAnchorId: nextAnchor,
                                nextScrollLabel: nextLabel
                            )
                        )
                    )
                )
            }
        }

        }

        // 7. Interactive Exercises (flattened 1 block per exercise!)
        private func appendExercises(to blocks: inout [PreparedReaderBlock]) {
            if !chapter.exercises.isEmpty {
            blocks.append(
                PreparedReaderBlock(
                    id: "ch\(chapter.id)-exercises-header",
                    isBreakout: true,
                    topSpacing: 56,
                    scrollAnchorId: "chapter-\(chapter.id)-exercises",
                    kind: .monographDivision(
                        anchorId: "chapter-\(chapter.id)-exercises",
                        indexLabel: "练",
                        title: "章节实战练习",
                        subtitle: nil
                    )
                )
            )

            let chapterVocabulary = ExercisePracticeExtractor.extractChapterVocabulary(from: chapter)
            for (idx, exercise) in chapter.exercises.enumerated() {
                let practice = ExercisePracticeExtractor.build(
                    solution: exercise.solution,
                    chapterVocabulary: chapterVocabulary,
                    seedKey: "ch\(chapter.id)-ex\(idx)-\(exercise.id)"
                )
                blocks.append(
                    PreparedReaderBlock(
                        id: "ch\(chapter.id)-exercise-\(idx)",
                        isBreakout: true,
                        topSpacing: idx == 0 ? 22 : 20,
                        kind: .exercise(
                            PreparedExercise(
                                exerciseId: exercise.id,
                                numberLabel: String(format: "%02d", idx + 1),
                                prompt: inline(exercise.prompt, codeSize: bodyCodeSize),
                                promptSurface: registerProse(
                                    exercise.prompt,
                                    style: .bodyTight,
                                    inkTone: .ink,
                                    background: .folio,
                                    codeSize: bodyCodeSize,
                                    usesBreakoutWidth: true,
                                    widthInset: 76
                                ),
                                hint: inline(exercise.hint, codeSize: smallCodeSize),
                                solutionPlate: buildCodePlate(title: nil, code: exercise.solution, prewarm: false),
                                practice: practice
                            )
                        )
                    )
                )
            }
        }

        }

        // 8. Marginalia Notes & Apple Pencil Scratchpad + 9. Expressive Architectural Spread Footer
        private func appendNotesAndFooter(to blocks: inout [PreparedReaderBlock]) {
            blocks.append(
                PreparedReaderBlock(
                    id: "ch\(chapter.id)-notes",
                topSpacing: 56,
                scrollAnchorId: "chapter-\(chapter.id)-notes",
                kind: .notes(chapterId: chapter.id)
            )
        )

        // 9. Expressive Architectural Spread Footer (+ optional Next Preview)
        let prevTarget = snapshot.previousChapter.map { prev in
            PreparedChapterNavTarget(
                id: prev.id,
                formattedNumber: prev.formattedNumber,
                title: inline(prev.title, codeSize: navTitleCodeSize, showBackground: false),
                rawTitle: prev.title
            )
        }
        let nextTarget = snapshot.nextChapter.map { next in
            PreparedChapterNavTarget(
                id: next.id,
                formattedNumber: next.formattedNumber,
                title: inline(next.title, codeSize: navTitleCodeSize, showBackground: false),
                rawTitle: next.title
            )
        }
        let nextPreview: PreparedNextPreview? = {
            guard let text = chapter.nextChapterPreview,
                  !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return nil
            }
            return PreparedNextPreview(
                nextNumber: nextTarget?.formattedNumber,
                nextTitle: nextTarget?.title,
                previewText: inline(text, codeSize: smallCodeSize),
                previewSurface: registerProse(
                    text,
                    style: .captionAiry,
                    inkTone: .secondaryInk,
                    background: .canvas,
                    codeSize: smallCodeSize,
                    widthInset: 16
                )
            )
        }()

        blocks.append(
            PreparedReaderBlock(
                id: "ch\(chapter.id)-footer",
                topSpacing: 52,
                kind: .footer(
                    PreparedChapterFooter(
                        chapterId: chapter.id,
                        chapterTitle: chapter.title,
                        previous: prevTarget,
                        next: nextTarget,
                        preview: nextPreview
                    )
                )
            )
        )

        }

        private func assemblePreparedContent(
            blocks rawBlocks: [PreparedReaderBlock],
            sectionBlockPositions: [(section: ChapterSection, index: Int, blockIndex: Int)],
            openerTitle: AttributedString,
            hasAppendix: Bool
        ) -> PreparedChapterContent {
            var blocks = rawBlocks
            let cacheKey = PreparedChapterCacheKey(
            chapterId: chapter.id,
            isHighContrast: isHighContrast,
            fontScale: fontScale,
            dynamicTypeBucket: dynamicTypeBucket
        )

        let scaleFactor = fontScale.scaleFactor * dynamicTypeMultiplier
        var blockIndexById: [String: Int] = [:]
        blockIndexById.reserveCapacity(blocks.count)
        var cumulativeOffsets: [CGFloat] = []
        cumulativeOffsets.reserveCapacity(blocks.count + 1)
        var runningY: CGFloat = 0

        for idx in blocks.indices {
            blocks[idx].blockIndex = idx
            blocks[idx].cacheKey = cacheKey
            let estH = PreparedReaderBlock.estimateHeight(for: blocks[idx].kind, scaleFactor: scaleFactor)
            blocks[idx].estimatedHeight = estH
            blockIndexById[blocks[idx].id] = idx
            cumulativeOffsets.append(runningY)
            runningY += blocks[idx].topSpacing + estH
        }
        cumulativeOffsets.append(runningY)

        let totalEstimatedDivisor = Double(max(runningY, 1))
        let sectionsMeta: [PreparedSectionMeta] = sectionBlockPositions.map { entry in
            let offsetAtSection = entry.blockIndex < cumulativeOffsets.count ? cumulativeOffsets[entry.blockIndex] : 0
            let fraction = min(max(Double(offsetAtSection) / totalEstimatedDivisor, 0.0), 0.95)
            return PreparedSectionMeta(
                id: entry.section.id,
                index: entry.index,
                indexLabel: String(format: "%02d", entry.index + 1),
                rawHeading: entry.section.heading,
                heading: inline(entry.section.heading, codeSize: smallCodeSize, showBackground: false),
                blockFraction: fraction
            )
        }
        let sectionFractions = sectionsMeta.map(\.blockFraction)

            return PreparedChapterContent(
                key: cacheKey,
                chapterId: chapter.id,
                formattedNumber: chapter.formattedNumber,
                rawTitle: chapter.title,
                title: openerTitle,
                readingMinutes: max(chapter.readingMinutes, 1),
                sectionsMeta: sectionsMeta,
                sectionFractions: sectionFractions,
                checkpointAnchorId: checkpointAnchorId,
                totalCheckpoints: chapter.quizzes.count,
                hasAppendix: hasAppendix,
                blocks: blocks,
                blockIndexById: blockIndexById,
                cumulativeEstimatedOffsets: cumulativeOffsets,
                codeSurfaces: collectedCodeSurfaces,
                proseSurfaces: collectedProseSurfaces
            )
        }
    }

    /// Maps `Chapter.relatedLab` cleanly across all 5 `InteractivePlaygroundKind` workspaces via `fromRelatedLab`.
    private static func resolveRelatedLabPlaygrounds(for chapter: Chapter) -> [PreparedPlaygroundCrossLink] {
        var links: [PreparedPlaygroundCrossLink] = []
        var seen = Set<InteractivePlaygroundKind>()

        func appendLink(_ kind: InteractivePlaygroundKind, idSuffix: String) {
            guard seen.insert(kind).inserted else { return }
            let detail: String
            switch kind {
            case .cubeComposer:
                detail = "高阶流水线"
            case .ensoDataflow:
                detail = chapter.id == 14 ? "Maybe 安全导航流" : "Maybe / Either 数据流"
            case .opticsLens:
                detail = "不可变嵌套焦点镜"
            case .strudelRhythm:
                detail = "纯函数节奏工坊"
            case .songStudio:
                detail = "多乐器纯函数编曲台"
            }
            links.append(
                PreparedPlaygroundCrossLink(
                    id: "lab-\(idSuffix)-\(kind.rawValue)",
                    kind: kind,
                    label: "\(kind.title) · \(detail)",
                    iconName: kind.iconName
                )
            )
        }

        if let primary = ChapterReaderView.relatedPlayground(for: chapter) {
            appendLink(primary, idSuffix: chapter.relatedLab ?? primary.rawValue)
        }

        // Ch.14 Zippers bridges directly into Optics / Lens as well
        if chapter.id == InteractivePlaygroundKind.opticsLens.relatedChapterId {
            appendLink(.opticsLens, idSuffix: "ch14")
        }

        return links
    }
}

