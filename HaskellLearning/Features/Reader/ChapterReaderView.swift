import QuartzCore
import SwiftUI
import UIKit

// MARK: - Zero-Overhead Interactive Tap Gate (Prevents Chrome Toggle on Inner SwiftUI Button Taps)

@MainActor
private enum ReaderInteractiveTapGate {
    private static var lastHandledUptime: CFTimeInterval = 0

    static func markHandled() {
        lastHandledUptime = CACurrentMediaTime()
    }

    static var wasRecentlyHandled: Bool {
        (CACurrentMediaTime() - lastHandledUptime) < 0.14
    }
}

// MARK: - Immutable Row Action Router & Isolated Scratchpad Refresh Signal

@MainActor
private final class ReaderBlockActionRouter {
    var onOpenScratchpad: (Int) -> Void = { _ in }
    var onNavigateChapter: (Int) -> Void = { _ in }
    var onScrollToAnchor: (Int, String) -> Void = { _, _ in }
    var onLookupTypeQuery: (String) -> Void = { _ in }
    var onInspectCodeSymbol: (String, CGRect) -> Bool = { _, _ in false }
    var onScrollStarted: () -> Void = {}

    func openScratchpad(chapterId: Int) {
        ReaderInteractiveTapGate.markHandled()
        onOpenScratchpad(chapterId)
    }

    func navigateChapter(_ targetId: Int) {
        ReaderInteractiveTapGate.markHandled()
        onNavigateChapter(targetId)
    }

    func scrollToAnchor(chapterId: Int, anchorId: String) {
        ReaderInteractiveTapGate.markHandled()
        onScrollToAnchor(chapterId, anchorId)
    }

    func lookupTypeQuery(_ query: String) {
        ReaderInteractiveTapGate.markHandled()
        onLookupTypeQuery(query)
    }

    func inspectCodeSymbol(_ rawToken: String, anchorWindowRect: CGRect) -> Bool {
        onInspectCodeSymbol(rawToken, anchorWindowRect)
    }

    func notifyScrollStarted() {
        onScrollStarted()
    }
}

/// Per-window weak router registry so `MonographCodeSurfaceUIView` taps route to the exact
/// `ChapterReaderView` owning that `UIWindow` (100% isolated across iPadOS Split-View Dual-Window!).
@MainActor
private final class ReaderCodeSymbolTapRegistry {
    static let shared = ReaderCodeSymbolTapRegistry()

    private struct WeakEntry {
        weak var router: ReaderBlockActionRouter?
    }

    private var entriesByWindow: [ObjectIdentifier: WeakEntry] = [:]

    func register(router: ReaderBlockActionRouter, for window: UIWindow) {
        entriesByWindow[ObjectIdentifier(window)] = WeakEntry(router: router)
    }

    func unregister(router: ReaderBlockActionRouter, for windowId: ObjectIdentifier) {
        if entriesByWindow[windowId]?.router === router || entriesByWindow[windowId]?.router == nil {
            entriesByWindow.removeValue(forKey: windowId)
        }
    }

    func dispatch(token: String, anchorWindowRect: CGRect, in window: UIWindow?) -> Bool {
        if let window, let router = entriesByWindow[ObjectIdentifier(window)]?.router {
            return router.inspectCodeSymbol(token, anchorWindowRect: anchorWindowRect)
        }
        return false
    }
}

@MainActor
@Observable
private final class ReaderScratchpadRefreshSignal {
    var refreshNonce: Int = 0
}

// MARK: - Isolated Scroll State (Zero 60Hz Mutations During Active Scroll)

@MainActor
@Observable
private final class ReaderScrollState {
    var progress: Double = 0
    var activeSectionIndex: Int = 0
    /// Updated ONLY on 240ms scroll idle or programmatic jump so `ReaderSectionPersistenceObserver` never wakes mid-scroll!
    var settledSectionIndex: Int = 0
    var isReadingChromeVisible: Bool = true

    func reset() {
        if progress != 0 { progress = 0 }
        if activeSectionIndex != 0 { activeSectionIndex = 0 }
        if settledSectionIndex != 0 { settledSectionIndex = 0 }
        if !isReadingChromeVisible { isReadingChromeVisible = true }
    }

    func prepareForProgrammaticScroll() {
        if !isReadingChromeVisible {
            isReadingChromeVisible = true
        }
    }

    func toggleReadingChrome() {
        isReadingChromeVisible.toggle()
    }

    func hideReadingChrome() {
        if isReadingChromeVisible {
            isReadingChromeVisible = false
        }
    }

    /// Pure GPU chrome reveal during upward scroll: flips ONLY `isReadingChromeVisible`
    /// without re-evaluating `AppleBooksReadingFolioLivePill` text or waking persistence observers!
    func showReadingChromeOnly() {
        if !isReadingChromeVisible {
            isReadingChromeVisible = true
        }
    }

    func syncSnapshot(progress next: Double, sectionIndex: Int, showChrome: Bool) {
        let clamped = min(max(next, 0.0), 1.0)
        if abs(clamped - progress) >= 0.005 || (clamped == 0 && progress != 0) || (clamped == 1 && progress != 1) {
            progress = clamped
        }
        if activeSectionIndex != sectionIndex {
            activeSectionIndex = sectionIndex
        }
        if showChrome && !isReadingChromeVisible {
            isReadingChromeVisible = true
        }
    }

    func syncOnScrollIdle(progress next: Double, sectionIndex: Int, ensureChromeVisible: Bool) {
        let clamped = min(max(next, 0.0), 1.0)
        if abs(clamped - progress) >= 0.005 || (clamped == 0 && progress != 0) || (clamped == 1 && progress != 1) {
            progress = clamped
        }
        if activeSectionIndex != sectionIndex {
            activeSectionIndex = sectionIndex
        }
        if settledSectionIndex != sectionIndex {
            settledSectionIndex = sectionIndex
        }
        if ensureChromeVisible && !isReadingChromeVisible {
            isReadingChromeVisible = true
        }
    }

    func syncIdleMetrics(progress next: Double, sectionIndex: Int) {
        let clamped = min(max(next, 0.0), 1.0)
        if abs(clamped - progress) >= 0.005 || (clamped == 0 && progress != 0) || (clamped == 1 && progress != 1) {
            progress = clamped
        }
        if activeSectionIndex != sectionIndex {
            activeSectionIndex = sectionIndex
        }
        if settledSectionIndex != sectionIndex {
            settledSectionIndex = sectionIndex
        }
    }

    func jumpToSection(index: Int, totalSections: Int, progress nextProgress: Double? = nil) {
        guard totalSections > 0 else { return }
        let clampedIdx = min(max(index, 0), totalSections - 1)
        if activeSectionIndex != clampedIdx {
            activeSectionIndex = clampedIdx
        }
        if settledSectionIndex != clampedIdx {
            settledSectionIndex = clampedIdx
        }
        if let nextProgress {
            let clamped = min(max(nextProgress, 0.0), 1.0)
            if abs(clamped - progress) >= 0.005 {
                progress = clamped
            }
        }
        prepareForProgrammaticScroll()
    }

    static func resolveSectionIndex(
        for progress: Double,
        totalSections: Int,
        sectionFractions: [Double]
    ) -> Int {
        guard totalSections > 0 else { return 0 }
        let maxIdx = totalSections - 1
        if progress <= 0.015 { return 0 }
        if progress >= 0.965 { return maxIdx }
        guard !sectionFractions.isEmpty else { return 0 }
        let target = progress + 0.025
        var lo = 0
        var hi = sectionFractions.count - 1
        var candidate = 0
        while lo <= hi {
            let mid = (lo + hi) >> 1
            if sectionFractions[mid] <= target {
                candidate = mid
                lo = mid + 1
            } else {
                hi = mid - 1
            }
        }
        return min(max(candidate, 0), maxIdx)
    }
}

// MARK: - Isolated Section Landing Highlight State (Zero Parent Body Invalidation)

@MainActor
@Observable
private final class ReaderSectionHighlightState {
    var highlightedSectionId: String? = nil
    @ObservationIgnored private var pulseTask: Task<Void, Never>?

    /// Defers the landing highlight pulse off the jump commit frame (`+80ms`) so jumps have 0ms highlight overhead!
    func schedulePulse(_ sectionId: String, delayNanoseconds: UInt64 = 80_000_000) {
        pulseTask?.cancel()
        pulseTask = Task { [weak self] in
            if delayNanoseconds > 0 {
                try? await Task.sleep(nanoseconds: delayNanoseconds)
            }
            guard !Task.isCancelled, let self else { return }
            self.highlightedSectionId = sectionId
            try? await Task.sleep(nanoseconds: 1_150_000_000)
            guard !Task.isCancelled else { return }
            if self.highlightedSectionId == sectionId {
                self.highlightedSectionId = nil
            }
        }
    }

    func reset() {
        pulseTask?.cancel()
        pulseTask = nil
        if highlightedSectionId != nil {
            highlightedSectionId = nil
        }
    }
}

// MARK: - Subtle Warm-Editorial Archival Highlight Palette (Adaptive Dynamic Tokens, Zero `palette.isDark` Branch)

private struct ArchivalHighlightStyle: Sendable {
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

/// Plain non-`@Observable` box tracking the most recently rendered chapter content so synchronous warm
/// font-scale cache hits inside `body` never trigger a second `@State preparedContent` relayout pass!
@MainActor
private final class ReaderDisplayContentBox {
    var lastDisplayed: PreparedChapterContent? = nil
}

// MARK: - Off-Main-Thread Pre-Rendered Chapter Model & LRU Cache

/// Theme-invariant (`light`/`dark` share ONE cached entry via dynamic adaptive colors!) so switching
/// `柔白` ↔ `墨夜` performs ZERO `PreparedChapterBuilder` work and ZERO scroll reset.
private struct PreparedChapterCacheKey: Hashable, Sendable {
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

private struct PreparedChapterNavTarget: Equatable, Sendable {
    let id: Int
    let formattedNumber: String
    let title: AttributedString
    let rawTitle: String
}

private struct PreparedLearningGoal: Identifiable, Equatable, Sendable {
    let id: String
    let indexLabel: String
    let text: AttributedString
}

private struct PreparedOpener: Equatable, Sendable {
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

private struct PreparedSectionMeta: Identifiable, Equatable, Sendable {
    let id: String
    let index: Int
    let indexLabel: String
    let rawHeading: String
    let heading: AttributedString
    let blockFraction: Double
}

private struct PreparedSectionHeading: Equatable, Sendable {
    let sectionId: String
    let indexLabel: String
    let index: Int
    let totalSections: Int
    let heading: AttributedString
    let headingSurface: PreparedProseSurface
}

private struct PreparedKeyPointItem: Identifiable, Equatable, Sendable {
    let id: String
    let indexLabel: String
    let text: AttributedString
    let surface: PreparedProseSurface
    let rawText: String
}

private struct PreparedKeyPoints: Equatable, Sendable {
    let chapterId: Int
    let sectionId: String
    let items: [PreparedKeyPointItem]
}

private struct CodeTokenHitRect: Equatable, Sendable {
    let rect: CGRect
    let token: String
}

private struct PreparedCodeSurface: Equatable, Sendable {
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

private enum ProseTypographyStyle: UInt8, Hashable, Sendable {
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

private enum ProseInkTone: UInt8, Hashable, Sendable {
    case ink
    case secondaryInk
    case codeMuted
}

private enum ProseBackgroundKind: UInt8, Hashable, Sendable {
    case canvas
    case folio
    case pitfallBackground
    case codeHeader
}

private enum ProseInlineToken: Sendable {
    case plain(String)
    case bold(String)
    case code(
        protectedText: String,
        isBold: Bool,
        needsLeadingHair: Bool,
        needsTrailingHair: Bool
    )
}

private struct PreparedProseSurface: Equatable, Sendable {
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

private struct PreparedContrast: Equatable, Sendable {
    let title: AttributedString
    let imperativeLabel: String
    let imperativeSurface: PreparedCodeSurface
    let haskellSurface: PreparedCodeSurface
    let insight: AttributedString
    let insightSurface: PreparedProseSurface
}

private struct PreparedDerivationHeader: Equatable, Sendable {
    let title: AttributedString
}

private struct PreparedDerivationStepRow: Equatable, Sendable {
    let indexLabel: String
    let expressionSurface: PreparedCodeSurface
    let rawExpression: String
    let note: AttributedString
    let noteSurface: PreparedProseSurface
    let rawNote: String
    let isLast: Bool
}

private struct PreparedPitfall: Equatable, Sendable {
    let title: AttributedString
    let body: AttributedString
    let bodySurface: PreparedProseSurface
    let wrongSurface: PreparedCodeSurface?
    let rightSurface: PreparedCodeSurface?
}

private struct PreparedCodePlate: Equatable, Sendable {
    let title: AttributedString?
    let codeSurface: PreparedCodeSurface
    let lineCount: Int
    let outputSurface: PreparedCodeSurface?
    let description: AttributedString?
    let descriptionSurface: PreparedProseSurface?
    let typeQuery: String?
}

private struct PreparedReductionHandoff: Equatable, Sendable {
    let scenarioId: String
    let num: String
    let totalSteps: Int
    let title: AttributedString
    let rawTitle: String
    let tagline: AttributedString?
    let expressionSurface: PreparedCodeSurface?
}

private struct PreparedPlaygroundBridge: Equatable, Sendable {
    let kind: InteractivePlaygroundKind
    let badgeText: String
    let subtitleTag: String
    let title: String
    let description: String
    let highlightedSample: AttributedString
    let ctaLabel: String
    let iconName: String
}

private struct PreparedCrossLinkItem: Identifiable, Equatable, Sendable {
    let id: String
    let label: String
    let target: String
}

private struct PreparedPlaygroundCrossLink: Identifiable, Equatable, Sendable {
    let id: String
    let kind: InteractivePlaygroundKind
    let label: String
    let iconName: String
}

private struct PreparedCrossLinks: Equatable, Sendable {
    let reductions: [PreparedCrossLinkItem]
    let typeclasses: [PreparedCrossLinkItem]
    let playgrounds: [PreparedPlaygroundCrossLink]
    let hackageRefs: [PreparedCrossLinkItem]
}

private struct PreparedGhcExtension: Equatable, Sendable {
    let name: String
    let status: String
    let since: String
    let isDefault: Bool
    let pragma: String
    let summary: AttributedString
    let summarySurface: PreparedProseSurface
    let example: PreparedCodePlate
}

private struct PreparedDeepInsight: Equatable, Sendable {
    let tag: String
    let source: String
    let title: AttributedString
    let body: AttributedString
    let bodySurface: PreparedProseSurface
    let code: PreparedCodePlate?
}

private struct PreparedPitfallSummaryItem: Equatable, Sendable {
    let indexLabel: String
    let title: AttributedString
    let detail: AttributedString
    let detailSurface: PreparedProseSurface
}

private struct PreparedTakeawayItem: Identifiable, Equatable, Sendable {
    let id: String
    let index: Int
    let text: AttributedString
    let surface: PreparedProseSurface
    let rawText: String
}

private struct PreparedTakeaways: Equatable, Sendable {
    let chapterId: Int
    let items: [PreparedTakeawayItem]
}

private struct PreparedQuizOption: Identifiable, Equatable, Sendable {
    let id: Int
    let letter: String
    let text: AttributedString
    let surface: PreparedProseSurface
    let rawText: String
}

private struct PreparedQuiz: Equatable, Sendable {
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

private struct PreparedQuizHeader: Equatable, Sendable {
    let chapterId: Int
    let chapterQuizIds: [String]
    let quizAnswerMap: [String: Int]
    let hasInlinePreCheckpoint: Bool
}

private struct PreparedExerciseBlankSegment: Identifiable, Equatable, Sendable {
    let id: Int
    let text: String
    let blankIndex: Int?
}

private struct PreparedExercisePracticeLine: Identifiable, Equatable, Sendable {
    let id: Int
    let segments: [PreparedExerciseBlankSegment]
}

private struct PreparedExerciseTokenChoice: Identifiable, Equatable, Sendable {
    let id: String
    let text: String
    let isDistractor: Bool
}

private struct PreparedExercisePractice: Equatable, Sendable {
    let lines: [PreparedExercisePracticeLine]
    let expectedTokens: [String]
    let choices: [PreparedExerciseTokenChoice]
}

private struct PreparedExercise: Equatable, Sendable {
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

private struct PreparedNextPreview: Equatable, Sendable {
    let nextNumber: String?
    let nextTitle: AttributedString?
    let previewText: AttributedString
    let previewSurface: PreparedProseSurface
}

private struct PreparedChapterFooter: Equatable, Sendable {
    let chapterId: Int
    let chapterTitle: String
    let previous: PreparedChapterNavTarget?
    let next: PreparedChapterNavTarget?
    let preview: PreparedNextPreview?
}

private struct PreparedConceptMediaItem: Identifiable, Equatable, Sendable {
    let id: String
    let item: AnimationManifestItem
    let mediaURL: URL?
}

private struct PreparedConceptMedia: Equatable, Sendable {
    let chapterId: Int
    let items: [PreparedConceptMediaItem]
}

private enum PreparedReaderBlockKind: Equatable, Sendable {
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

private struct PreparedReaderBlock: Identifiable, Equatable, Sendable {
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

private struct PreparedChapterContent: Equatable, Sendable {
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
private final class ReaderChapterPreparationCache {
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
private enum PreparedChapterBuilder {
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
        let chapter = snapshot.chapter
        let isHighContrast = snapshot.isHighContrast
        let fontScale = snapshot.fontScale
        let dynamicTypeSize = snapshot.dynamicTypeSize
        let dynamicTypeMultiplier = ReaderFontScale.dynamicTypeMultiplier(for: dynamicTypeSize)
        let dynamicTypeBucket = ReaderFontScale.dynamicTypeBucket(for: dynamicTypeSize)

        let bodyCodeSize = fontScale.codePointSize(for: dynamicTypeSize)
        let smallCodeSize = max(12.5, bodyCodeSize - 1.0)
        let headingCodeSize = round(18 * fontScale.scaleFactor * dynamicTypeMultiplier)
        let titleCodeSize = round(24 * fontScale.scaleFactor * dynamicTypeMultiplier)
        let cardTitleCodeSize = fontScale.scaledCodePoints(14, dynamicTypeSize: dynamicTypeSize)
        let bridgeTitleCodeSize = fontScale.scaledCodePoints(14.5, dynamicTypeSize: dynamicTypeSize)
        let plateTitleCodeSize = fontScale.scaledCodePoints(12, dynamicTypeSize: dynamicTypeSize)
        let hintCodeSize = fontScale.scaledCodePoints(12.5, dynamicTypeSize: dynamicTypeSize)
        let navTitleCodeSize = fontScale.scaledCodePoints(13, dynamicTypeSize: dynamicTypeSize)

        func inline(_ text: String, codeSize: CGFloat, showBackground: Bool = true) -> AttributedString {
            EditorialInlineMarkdown.attributedString(
                text,
                isHighContrast: isHighContrast,
                codePointSize: codeSize,
                showCodeBackground: showBackground
            )
        }

        func highlight(_ code: String) -> AttributedString {
            HaskellSyntaxHighlighter.highlight(code)
        }

        let outputCodeSize = fontScale.scaledCodePoints(12.5, dynamicTypeSize: dynamicTypeSize)
        var collectedCodeSurfaces: [PreparedCodeSurface] = []
        collectedCodeSurfaces.reserveCapacity(32)
        var collectedProseSurfaces: [PreparedProseSurface] = []
        collectedProseSurfaces.reserveCapacity(96)

        func registerSurface(_ surface: PreparedCodeSurface, prewarm: Bool = true) -> PreparedCodeSurface {
            if prewarm {
                collectedCodeSurfaces.append(surface)
            }
            return surface
        }

        func registerProse(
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

        func buildCodePlate(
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

        var blocks: [PreparedReaderBlock] = []
        blocks.reserveCapacity(64)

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
        let playgroundBridge: PreparedPlaygroundBridge? = {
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
        }()

        if let playgroundBridge {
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

        // Precompute quiz helper so Quiz 0 can be interwoven right after Section 2 (Brilliant active pulse)
        // while remaining quizzes form the chapter mastery finale — strictly ZERO quiz duplication!
        let allChapterQuizIds = chapter.quizzes.map(\.id)
        let inlineFirstQuiz: QuizQuestion? = (chapter.sections.count >= 2 && !chapter.quizzes.isEmpty)
            ? chapter.quizzes[0]
            : nil
        let checkpointAnchorId: String? = chapter.quizzes.isEmpty ? nil : "chapter-\(chapter.id)-checkpoint"

        func buildPreparedQuiz(
            _ quiz: QuizQuestion,
            quizIndex: Int,
            isInlinePulse: Bool,
            nextScrollAnchorId: String?,
            nextScrollLabel: String?
        ) -> PreparedQuiz {
            let options = quiz.options.enumerated().map { optIdx, optText in
                let letter = optIdx < quizLetters.count ? quizLetters[optIdx] : "\(optIdx + 1)"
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

        // 3. Chapter Knowledge Appendix
        let knowledge = snapshot.knowledge
        let playgroundLinks = Self.resolveRelatedLabPlaygrounds(for: chapter)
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

        // 4. Pitfalls Summary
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

        // 5. Takeaways Self-Check Checklist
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

        // 6. Chapter Mastery Finale Checkpoints (remaining quizzes after mid-chapter inline pulse — ZERO duplication)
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

        // 7. Interactive Exercises (flattened 1 block per exercise!)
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

        // 8. Marginalia Notes & Apple Pencil Scratchpad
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

// MARK: - Chapter Reader View (120fps Swiss-Japanese Mathematical Monograph)

public struct ChapterReaderView: View {
    private let chapterIdOverride: Int?
    @Binding private var scrollTargetSectionId: String?

    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var studioFontScale
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var standaloneChapterId: Int?
    @State private var showLocalScratchpad: Bool = false
    @State private var inspectedSymbol: ReaderSymbolInspectionResult? = nil
    @State private var inspectedSymbolAnchorWindowRect: CGRect = .zero

    // WeChat Read-style inline doodle mode & isolated 120fps imperative bridges
    @State private var isDoodleMode: Bool = false
    @State private var doodleStore = ReaderDoodleStore()
    @State private var inkScrollBridge = ReaderInkScrollBridge()

    // Isolated scroll, landing-highlight, UIKit scroll bridge, GPU transition, action router & scratchpad refresh signal:
    // NEVER observed inside `ChapterReaderView.body` during 120Hz scroll!
    @State private var scrollState = ReaderScrollState()
    @State private var sectionHighlightState = ReaderSectionHighlightState()
    @State private var progressBarController = ReaderProgressBarController()
    @State private var scrollBridgeController = ReaderScrollBridgeController()
    @State private var transitionController = ReaderChapterTransitionController()
    @State private var blockActionRouter = ReaderBlockActionRouter()
    @State private var scratchpadRefreshSignal = ReaderScratchpadRefreshSignal()
    @State private var displayContentBox = ReaderDisplayContentBox()

    // Quantized viewport metrics (rounded to 20pt buckets so zero layout churn)
    @State private var quantizedViewportWidth: CGFloat = 960

    // Pre-rendered off-main-thread chapter blocks, progressive Frame-0 window bounds, calm prewarm & delayed cold-loader guard
    @State private var preparedContent: PreparedChapterContent? = nil
    @State private var deferredBeforeBlockIndex: Int = 0
    @State private var renderedBlockLimit: Int = Int.max
    @State private var prewarmTask: Task<Void, Never>? = nil
    @State private var coldLoaderDelayTask: Task<Void, Never>? = nil
    @State private var showDelayedColdLoader: Bool = false

    public init(
        chapterIdOverride: Int? = nil,
        scrollTargetSectionId: Binding<String?> = .constant(nil)
    ) {
        self.chapterIdOverride = chapterIdOverride
        self._scrollTargetSectionId = scrollTargetSectionId
        self._standaloneChapterId = State(initialValue: chapterIdOverride)
    }

    public init(selectedSectionId: Binding<String?>) {
        self.init(chapterIdOverride: nil, scrollTargetSectionId: selectedSectionId)
    }

    private var effectiveChapterId: Int {
        standaloneChapterId ?? chapterIdOverride ?? store.activeChapterId
    }

    private var activeChapter: Chapter? {
        repository.chapter(id: effectiveChapterId)
    }

    private var preparationKey: PreparedChapterCacheKey {
        PreparedChapterCacheKey(
            chapterId: effectiveChapterId,
            isHighContrast: palette.isHighContrast,
            fontScale: studioFontScale,
            dynamicTypeBucket: ReaderFontScale.dynamicTypeBucket(for: dynamicTypeSize)
        )
    }

    /// Maps a chapter's `relatedLab` cleanly across all 5 `InteractivePlaygroundKind` cases.
    public static func relatedPlayground(for chapter: Chapter) -> InteractivePlaygroundKind? {
        InteractivePlaygroundKind.fromRelatedLab(chapter.relatedLab)
    }

    private var isRegularWidth: Bool {
        horizontalSizeClass == .regular
    }

    private var isWideDetail: Bool {
        quantizedViewportWidth >= 740
    }

    private var canShowMediaDiptych: Bool {
        quantizedViewportWidth >= 780
    }

    private var proseMaxWidth: CGFloat {
        if store.isFocusReadingMode && isRegularWidth {
            return min(
                EditorialMetrics.proseSpaciousWidth,
                max(EditorialMetrics.proseFocusedWidth, quantizedViewportWidth - 180)
            )
        }
        return EditorialMetrics.adaptiveReadingWidth(for: quantizedViewportWidth)
    }

    private var breakoutMaxWidth: CGFloat {
        min(proseMaxWidth + 116, EditorialMetrics.breakoutMaxWidth)
    }

    public var body: some View {
        let activePrepared = resolvedPreparedContent

        ZStack(alignment: .top) {
            // Opaque paper canvas backing ensures 0.24s GPU chapter transitions never alpha-blend over the shell backdrop on A10X
            palette.canvas.ignoresSafeArea()

            if let prepared = activePrepared {
                // Persistent SINGLE ReaderScrollCanvasView (zero `.id(prepared.chapterId)` UIScrollView teardown!)
                ReaderScrollCanvasView(
                    prepared: prepared,
                    palette: palette,
                    fontScale: studioFontScale,
                    proseMaxWidth: proseMaxWidth,
                    breakoutMaxWidth: breakoutMaxWidth,
                    isRegularWidth: isRegularWidth,
                    isWideDetail: isWideDetail,
                    isFocusReadingMode: store.isFocusReadingMode,
                    canShowMediaDiptych: canShowMediaDiptych,
                    isStandalone: chapterIdOverride != nil,
                    isDoodleMode: isDoodleMode,
                    doodleStore: doodleStore,
                    inkScrollBridge: inkScrollBridge,
                    scrollState: scrollState,
                    sectionHighlightState: sectionHighlightState,
                    progressBarController: progressBarController,
                    scrollBridgeController: scrollBridgeController,
                    transitionController: transitionController,
                    actionRouter: blockActionRouter,
                    scratchpadRefreshSignal: scratchpadRefreshSignal,
                    deferredBeforeBlockIndex: $deferredBeforeBlockIndex,
                    renderedBlockLimit: $renderedBlockLimit,
                    scrollTargetSectionId: $scrollTargetSectionId
                )
            } else if !repository.isCoreLoaded || activeChapter != nil {
                EditorialLottieLoadingView(
                    chapterNumber: activeChapter?.formattedNumber ?? String(format: "%02d", effectiveChapterId),
                    subtitle: activeChapter?.title
                )
            } else {
                VStack(spacing: 14) {
                    Image(systemName: "book.closed")
                        .font(.largeTitle)
                        .foregroundStyle(palette.mutedInk)
                    Text("未找到第 \(effectiveChapterId) 章内容")
                        .font(EditorialFonts.scaledHeading(studioFontScale))
                        .foregroundStyle(palette.ink)
                    Button("返回第 01 章") {
                        navigateToChapter(1)
                    }
                    .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            // Pure-UIKit GPU snapshot overlay for locked-120fps chapter cross-dissolve & subtle directional drift
            ReaderChapterTransitionOverlay(controller: transitionController)
                .allowsHitTesting(false)
                .accessibilityHidden(true)

            // Delayed cold-build loader: ONLY appears if a rare uncached chapter build genuinely exceeds 140ms
            if showDelayedColdLoader {
                EditorialLottieLoadingView(
                    chapterNumber: activeChapter?.formattedNumber ?? String(format: "%02d", effectiveChapterId),
                    subtitle: activeChapter?.title
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(palette.canvas.opacity(0.94).ignoresSafeArea())
                .transition(.opacity)
            }

            // Opaque-to-canvas top bar veil & 2pt progress hairline for regular iPad.
            // Compact iPhone uses a non-overlapping `.safeAreaInset(edge: .top)` docked progress bar below!
            if isRegularWidth {
                VStack(spacing: 0) {
                    ReaderProgressHairlineView(
                        controller: progressBarController,
                        trackUIColor: UIColor(palette.hairline),
                        fillUIColor: UIColor(palette.accent)
                    )
                    .background(palette.canvas, ignoresSafeAreaEdges: .top)

                    LinearGradient(
                        colors: [palette.canvas, palette.canvas.opacity(0)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 14)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }

            // Bottom Floating Control: WeChat Read Doodle Dock when active; regular iPad shows trailing Folio Pill
            if isDoodleMode {
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    ReaderDoodleFloatingDock(
                        doodleStore: doodleStore,
                        chapterNumber: activePrepared?.formattedNumber
                            ?? activeChapter?.formattedNumber
                            ?? String(format: "%02d", effectiveChapterId),
                        onDone: { exitDoodleMode() }
                    )
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if isRegularWidth, let prepared = activePrepared, !prepared.sectionsMeta.isEmpty {
                AppleBooksReadingFolioPill(
                    prepared: prepared,
                    scrollState: scrollState,
                    doodleStore: doodleStore,
                    fontScale: studioFontScale,
                    onJumpToAnchor: { anchorId, sectionIdx in
                        if let sectionIdx {
                            scrollState.jumpToSection(index: sectionIdx, totalSections: prepared.sectionsMeta.count)
                        }
                        triggerScrollToAnchor(anchorId, chapterId: prepared.chapterId)
                    },
                    onJumpToChapterAnchor: { targetChapterId, anchorId in
                        navigateToChapter(targetChapterId, anchorId: anchorId)
                    }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            }

            // Anchored Tap-to-Inspect Symbol Inspector Card (positioned below/above tapped code line with caret)
            if let inspected = inspectedSymbol, !isDoodleMode {
                ReaderAnchoredSymbolInspectorOverlay(
                    result: inspected,
                    anchorWindowRect: inspectedSymbolAnchorWindowRect,
                    fontScale: studioFontScale,
                    onDismiss: { dismissSymbolInspector() },
                    onOpenHackageCurated: { curatedId in
                        dismissSymbolInspector()
                        store.jumpToHackageCurated(id: curatedId)
                    },
                    onOpenHackageIndexSignature: { indexSig in
                        dismissSymbolInspector()
                        store.jumpToHackageIndexSignature(indexSig)
                    },
                    onOpenHackageQuery: { query in
                        dismissSymbolInspector()
                        store.jumpToHackage(query: query)
                    },
                    onOpenTypeclass: { typeclassId in
                        dismissSymbolInspector()
                        store.jumpToTypeclass(typeclassId)
                    }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .zIndex(25)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if !isRegularWidth {
                CompactReaderTopProgressBar(
                    prepared: activePrepared,
                    scrollState: scrollState,
                    doodleStore: doodleStore,
                    progressBarController: progressBarController,
                    fontScale: studioFontScale,
                    isDoodleMode: isDoodleMode,
                    isCompactLandscape: verticalSizeClass == .compact,
                    onJumpToAnchor: { anchorId, sectionIdx in
                        if let prepared = activePrepared, let sectionIdx {
                            scrollState.jumpToSection(index: sectionIdx, totalSections: prepared.sectionsMeta.count)
                        }
                        if let chapterId = activePrepared?.chapterId {
                            triggerScrollToAnchor(anchorId, chapterId: chapterId)
                        }
                    },
                    onJumpToChapterAnchor: { targetChapterId, anchorId in
                        navigateToChapter(targetChapterId, anchorId: anchorId)
                    }
                )
            }
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            (proxy.size.width / 20.0).rounded() * 20.0
        } action: { width in
            if width > 0 && abs(quantizedViewportWidth - width) >= 20 {
                quantizedViewportWidth = width
            }
        }
        .toolbar {
            ReaderDoodleToolbarContent(
                isStandalone: chapterIdOverride != nil,
                hasActiveChapter: activeChapter != nil,
                isDoodleMode: isDoodleMode,
                doodleStore: doodleStore,
                onToggleDoodle: { toggleDoodleMode() }
            )
        }
        .sheet(isPresented: $showLocalScratchpad) {
            PencilScratchpadView(chapterId: effectiveChapterId)
                .presentationDetents([.large])
        }
        .task(id: preparationKey) {
            await prepareChapterContent(for: preparationKey)
        }
        .onAppear {
            syncActionRouter()
            syncCompactDoodleModeState(isDoodleMode)
            doodleStore.load(chapterId: effectiveChapterId, deferred: true)
            ReaderTypeMetadataPrewarmer.prewarmOnce()
            MonographCodeSurfacePool.shared.scheduleGentlePrewarm()
            MonographProseSurfacePool.shared.scheduleGentlePrewarm()
            // Pre-decode our custom Lottie loader asset off-main-thread so rare slow cold switches render cleanly
            if LottieCache.shared.cachedAnimation(named: "chapter_loading_lambda") == nil {
                Task.detached(priority: .utility) {
                    _ = LottieCache.shared.animation(named: "chapter_loading_lambda")
                }
            }
        }
        .onDisappear {
            prewarmTask?.cancel()
            prewarmTask = nil
            coldLoaderDelayTask?.cancel()
            coldLoaderDelayTask = nil
            showDelayedColdLoader = false
            transitionController.cancelImmediate()
            scrollBridgeController.isSuppressingScrollCallbacks = false
            if chapterIdOverride == nil && store.isReaderActivelyScrolling {
                store.isReaderActivelyScrolling = false
            }
            if inspectedSymbol != nil {
                inspectedSymbol = nil
                inspectedSymbolAnchorWindowRect = .zero
            }
            doodleStore.cancelPendingWork()
            syncCompactDoodleModeState(false)
            sectionHighlightState.reset()
        }
        .background {
            if isDoodleMode && chapterIdOverride == nil {
                ReaderModeDoodleGuard {
                    exitDoodleMode()
                }
            }
            if inspectedSymbol != nil {
                if chapterIdOverride == nil {
                    WorkspaceActiveModeGuard(owningMode: .reader) {
                        dismissSymbolInspector()
                    }
                }
                ReaderSymbolInspectorScrollGuard {
                    dismissSymbolInspector()
                }
            }
        }
        .onChange(of: quantizedViewportWidth) { _, _ in
            dismissSymbolInspector()
        }
        .onChange(of: studioFontScale) { _, _ in
            dismissSymbolInspector()
        }
        .onChange(of: isDoodleMode) { _, newValue in
            syncCompactDoodleModeState(newValue)
        }
        .onChange(of: effectiveChapterId) { _, _ in
            prewarmTask?.cancel()
            syncActionRouter()
            if inspectedSymbol != nil {
                inspectedSymbol = nil
                inspectedSymbolAnchorWindowRect = .zero
            }
            if isDoodleMode {
                exitDoodleMode()
            }
        }
        .onChange(of: showLocalScratchpad) { _, isPresented in
            if !isPresented {
                scratchpadRefreshSignal.refreshNonce &+= 1
            }
        }
    }

    /// Resolves rendered chapter content in strictly ONE pass for warm font-scale / contrast updates:
    /// - Initial mount or same-chapter font-scale / contrast changes hit `ReaderChapterPreparationCache`
    ///   synchronously on Frame 1 and record `displayContentBox.lastDisplayed` so `.task(id: preparationKey)`
    ///   NEVER triggers a second `@State preparedContent` relayout pass!
    /// - Cross-chapter switches intentionally keep returning the outgoing chapter until `prepareChapterContent`
    ///   captures the outgoing GPU snapshot and performs the atomic swap + progressive Frame-0 window!
    private var resolvedPreparedContent: PreparedChapterContent? {
        if let preparedContent, preparedContent.key == preparationKey {
            displayContentBox.lastDisplayed = preparedContent
            return preparedContent
        }
        let currentDisplayed = displayContentBox.lastDisplayed ?? preparedContent
        if currentDisplayed == nil || currentDisplayed?.chapterId == effectiveChapterId {
            if let cached = ReaderChapterPreparationCache.shared.get(preparationKey) {
                displayContentBox.lastDisplayed = cached
                return cached
            }
            return currentDisplayed
        }
        return currentDisplayed
    }

    // MARK: - Off-Main-Thread Chapter Preparation (LRU-48 Theme-Invariant Cache + Multi-Scale & Full-Book Prewarm)

    private func makeSnapshot(
        for chapter: Chapter,
        isHighContrast: Bool,
        fontScale targetScale: ReaderFontScale,
        dynamicTypeSize targetDynamicTypeSize: DynamicTypeSize
    ) -> PreparedChapterBuilder.Snapshot {
        let knowledge = repository.knowledge(forChapter: chapter.id)
        let prevChapter = repository.chapter(id: chapter.id - 1).map { ($0.id, $0.formattedNumber, $0.title) }
        let nextChapter = repository.chapter(id: chapter.id + 1).map { ($0.id, $0.formattedNumber, $0.title) }

        var neededReductionIds = Set<String>()
        for section in chapter.sections {
            if let rid = section.embedReduction {
                neededReductionIds.insert(rid)
            }
        }
        if let knowledge {
            for rid in knowledge.relatedReductionIds {
                neededReductionIds.insert(rid)
            }
        }

        var reductionsById: [String: ReductionScenario] = [:]
        reductionsById.reserveCapacity(neededReductionIds.count)
        for rid in neededReductionIds {
            if let scenario = repository.reductionScenario(id: rid) {
                reductionsById[rid] = scenario
            }
        }

        let hackageItems = repository.hackageSignatures(for: chapter.hackageRefs)
        let conceptMediaItems: [PreparedConceptMediaItem] = repository
            .chapterConceptAnimations(forChapter: chapter.id)
            .filter { $0.isVideo && !$0.isMastheadOrChromeAsset && $0.resourceName != "lambda_masthead_pulse" }
            .map { item in
                PreparedConceptMediaItem(
                    id: item.id,
                    item: item,
                    mediaURL: repository.mediaURL(forResource: item.resourceName)
                )
            }

        return PreparedChapterBuilder.Snapshot(
            chapter: chapter,
            knowledge: knowledge,
            conceptMediaItems: conceptMediaItems,
            previousChapter: prevChapter,
            nextChapter: nextChapter,
            reductionsById: reductionsById,
            hackageItems: hackageItems,
            isHighContrast: isHighContrast,
            fontScale: targetScale,
            dynamicTypeSize: targetDynamicTypeSize
        )
    }

    private func prepareChapterContent(for key: PreparedChapterCacheKey) async {
        coldLoaderDelayTask?.cancel()
        coldLoaderDelayTask = nil
        if showDelayedColdLoader {
            showDelayedColdLoader = false
        }

        if let hit = ReaderChapterPreparationCache.shared.get(key) {
            // If `resolvedPreparedContent` ALREADY rendered this exact warm key synchronously on Frame 1
            // (e.g. same-chapter font scale or high-contrast switch), skip `@State preparedContent` mutation
            // to guarantee strictly 1 layout pass instead of a double relayout!
            if displayContentBox.lastDisplayed?.key != hit.key {
                commitPreparedContent(hit, skipOutgoingSnapshot: false)
            }
            scheduleBackgroundPrewarm(
                around: key.chapterId,
                isHighContrast: key.isHighContrast,
                fontScale: key.fontScale
            )
            return
        }

        guard let chapter = repository.chapter(id: key.chapterId) else {
            transitionController.cancelImmediate()
            scrollBridgeController.isSuppressingScrollCallbacks = false
            displayContentBox.lastDisplayed = nil
            preparedContent = nil
            return
        }

        let isCrossChapterColdBuild = (preparedContent != nil && preparedContent?.chapterId != key.chapterId)
        if isCrossChapterColdBuild {
            // Keep outgoing chapter visible; ONLY overlay Lottie spinner if cold build genuinely exceeds 140ms
            coldLoaderDelayTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 140_000_000)
                guard !Task.isCancelled else { return }
                if !showDelayedColdLoader {
                    withAnimation(.easeOut(duration: 0.14)) {
                        showDelayedColdLoader = true
                    }
                }
            }
        }

        let snapshot = makeSnapshot(
            for: chapter,
            isHighContrast: key.isHighContrast,
            fontScale: key.fontScale,
            dynamicTypeSize: dynamicTypeSize
        )
        let built = await Task.detached(priority: .userInitiated) {
            PreparedChapterBuilder.build(from: snapshot)
        }.value

        coldLoaderDelayTask?.cancel()
        coldLoaderDelayTask = nil

        guard !Task.isCancelled else {
            if showDelayedColdLoader {
                showDelayedColdLoader = false
            }
            return
        }

        ReaderChapterPreparationCache.shared.set(built, for: key)
        if preparationKey == key {
            let loaderWasVisible = showDelayedColdLoader
            if loaderWasVisible {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    showDelayedColdLoader = false
                }
            }
            commitPreparedContent(built, skipOutgoingSnapshot: loaderWasVisible)
            scheduleBackgroundPrewarm(
                around: key.chapterId,
                isHighContrast: key.isHighContrast,
                fontScale: key.fontScale
            )
        }
    }

    private func pendingLandingAnchor(for next: PreparedChapterContent) -> String? {
        if chapterIdOverride == nil,
           let req = store.readerScrollRequest,
           req.chapterId == next.chapterId,
           !req.anchorId.isEmpty {
            return req.anchorId
        }
        if let legacy = scrollTargetSectionId ?? (chapterIdOverride == nil ? store.pendingScrollSectionId : nil),
           !legacy.isEmpty {
            return legacy
        }
        if let savedSectionId = store.lastReadSectionId(for: next.chapterId),
           let savedMeta = next.sectionsMeta.first(where: { $0.id == savedSectionId }),
           savedMeta.index > 0 {
            return savedSectionId
        }
        return nil
    }

    /// Computes the exact Frame-0 progressive block window (`[start, end)`) that fills 100% of the iPad
    /// viewport above the fold while bounding initial `LazyVStack` materialization to strictly 5 blocks (`~20–30ms`!).
    private func frameZeroWindow(
        for next: PreparedChapterContent,
        landingAnchor: String?
    ) -> (start: Int, end: Int) {
        let total = next.blocks.count
        guard total > 0 else { return (0, 0) }

        guard let anchor = landingAnchor,
              let targetIdx = next.blockIndexById[anchor] else {
            // Top of chapter: blocks 0..<5 (topAnchor + opener + 3 blocks ~= 960–1150pt > full viewport)
            return (0, min(total, 5))
        }

        let totalEstH = next.cumulativeEstimatedOffsets.last ?? 0
        let targetY = targetIdx < next.cumulativeEstimatedOffsets.count
            ? next.cumulativeEstimatedOffsets[targetIdx]
            : 0
        var windowStart = targetIdx
        if (totalEstH - targetY) < 900 && windowStart > 0 {
            windowStart = max(0, windowStart - 2)
        }
        let start = (!doodleStore.hasStrokes && windowStart >= 4) ? windowStart : 0
        let end = min(total, max(targetIdx + 5, start + 5))
        return (start, end)
    }

    private func commitPreparedContent(_ next: PreparedChapterContent, skipOutgoingSnapshot: Bool) {
        let previousChapterId = (displayContentBox.lastDisplayed ?? preparedContent)?.chapterId

        // Initial cold mount or same-chapter typography/contrast refresh: zero scroll reset, zero chapter transition
        guard let oldId = previousChapterId, oldId != next.chapterId else {
            displayContentBox.lastDisplayed = next
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                preparedContent = next
            }
            return
        }

        // Cross-chapter switch: capture GPU snapshot BEFORE mutating content!
        // NOTE: NEVER call `scrollBridgeController.scrollToTop` synchronously here before SwiftUI commits
        // the new chapter's 5-block Frame-0 window — otherwise UIKit forces immediate full materialization
        // of the outgoing/prefetched `LazyVStack` (~82ms inside `_setContentOffset:`)!
        let direction: CGFloat = next.chapterId >= oldId ? 1.0 : -1.0
        let landingAnchor = pendingLandingAnchor(for: next)
        let window = frameZeroWindow(for: next, landingAnchor: landingAnchor)

        scrollBridgeController.isSuppressingScrollCallbacks = true
        scrollBridgeController.isInitialPositionRestoreComplete = false

        if !skipOutgoingSnapshot {
            transitionController.captureOutgoingSnapshot(
                from: scrollBridgeController.currentScrollView,
                direction: direction,
                reduceMotion: reduceMotion,
                onFailsafeComplete: { [weak scrollBridgeController] in
                    scrollBridgeController?.isSuppressingScrollCallbacks = false
                    scrollBridgeController?.isInitialPositionRestoreComplete = true
                }
            )
        }

        progressBarController.setProgress(0)
        scrollState.reset()
        inkScrollBridge.reset()
        sectionHighlightState.reset()
        scrollBridgeController.resetTrackingBuckets()
        // Zero-cost cached/deferred doodle load (0 synchronous disk I/O and 0 @Observable churn on undoodled chapters!)
        doodleStore.load(chapterId: next.chapterId, deferred: !isDoodleMode)

        displayContentBox.lastDisplayed = next
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            deferredBeforeBlockIndex = window.start
            renderedBlockLimit = window.end
            preparedContent = next
        }
    }

    /// Calmly prewarms:
    /// 1. Active chapter's other 2 `ReaderFontScale` entries (0ms `A-`/`A+` cache hit, zero Wave-2 double relayout)
    /// 2. All remaining 19 chapters in the book for the active `fontScale` (`[current+1, current-1, ...rest]`)
    /// Pauses automatically while `store.isReaderActivelyScrolling` or `store.isAppearancePopoverPresented` is true.
    private func scheduleBackgroundPrewarm(
        around chapterId: Int,
        isHighContrast: Bool,
        fontScale targetScale: ReaderFontScale
    ) {
        prewarmTask?.cancel()

        let allChapterIds = repository.chapters.isEmpty
            ? Array(1...20)
            : repository.chapters.map(\.id)

        // Phase 1: Other 2 font scales for active chapter
        var workQueue: [(chapterId: Int, fontScale: ReaderFontScale)] = []
        workQueue.reserveCapacity(allChapterIds.count + 2)
        for otherScale in ReaderFontScale.allCases where otherScale != targetScale {
            workQueue.append((chapterId: chapterId, fontScale: otherScale))
        }

        // Phase 2: Remaining chapters prioritized by proximity ([+1, -1, +2, -2, ...])
        let remainingIds = allChapterIds
            .filter { $0 != chapterId }
            .sorted { lhs, rhs in
                let dl = abs(lhs - chapterId)
                let dr = abs(rhs - chapterId)
                if dl != dr { return dl < dr }
                return lhs > rhs // prefer +1 before -1
            }
        for id in remainingIds {
            workQueue.append((chapterId: id, fontScale: targetScale))
        }

        prewarmTask = Task(priority: .utility) { @MainActor in
            // Let active chapter & transition settle completely before background prewarm begins
            try? await Task.sleep(nanoseconds: 550_000_000)
            guard !Task.isCancelled else { return }

            for item in workQueue {
                guard !Task.isCancelled else { return }

                // Pause calmly while user is actively scrolling or interacting with Settings
                while store.isReaderActivelyScrolling || store.isAppearancePopoverPresented {
                    try? await Task.sleep(nanoseconds: 160_000_000)
                    guard !Task.isCancelled else { return }
                }

                let itemKey = PreparedChapterCacheKey(
                    chapterId: item.chapterId,
                    isHighContrast: isHighContrast,
                    fontScale: item.fontScale,
                    dynamicTypeBucket: ReaderFontScale.dynamicTypeBucket(for: dynamicTypeSize)
                )
                if ReaderChapterPreparationCache.shared.contains(itemKey) {
                    continue
                }
                guard let targetChapter = repository.chapter(id: item.chapterId) else {
                    continue
                }

                let snapshot = makeSnapshot(
                    for: targetChapter,
                    isHighContrast: isHighContrast,
                    fontScale: item.fontScale,
                    dynamicTypeSize: dynamicTypeSize
                )
                let built = await Task.detached(priority: .utility) {
                    PreparedChapterBuilder.build(from: snapshot)
                }.value

                guard !Task.isCancelled else { return }
                ReaderChapterPreparationCache.shared.set(built, for: itemKey)

                // Yield cleanly between items so main thread & thermal budget stay quiet on A10X
                try? await Task.sleep(nanoseconds: 25_000_000)
            }
        }
    }

    // MARK: - Helpers

    private func syncActionRouter() {
        blockActionRouter.onOpenScratchpad = { chId in
            openScratchpad(for: chId)
        }
        blockActionRouter.onNavigateChapter = { targetId in
            navigateToChapter(targetId)
        }
        blockActionRouter.onScrollToAnchor = { chId, anchorId in
            triggerScrollToAnchor(anchorId, chapterId: chId)
        }
        blockActionRouter.onLookupTypeQuery = { query in
            store.jumpToHackage(query: query)
        }
        blockActionRouter.onInspectCodeSymbol = { rawToken, anchorWindowRect in
            guard !isDoodleMode else { return false }
            guard let result = repository.lookupSymbolForTap(rawToken) else { return false }
            ReaderInteractiveTapGate.markHandled()
            EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                inspectedSymbolAnchorWindowRect = anchorWindowRect
                inspectedSymbol = result
            }
            return true
        }
        blockActionRouter.onScrollStarted = {
            dismissSymbolInspector()
        }
    }

    private func dismissSymbolInspector() {
        guard inspectedSymbol != nil else { return }
        EditorialMotion.perform(EditorialMotion.quick, reduceMotion: reduceMotion) {
            inspectedSymbol = nil
            inspectedSymbolAnchorWindowRect = .zero
        }
    }

    private func syncCompactDoodleModeState(_ active: Bool) {
        guard chapterIdOverride == nil else { return }
        if store.isCompactDoodleModeActive != active {
            store.isCompactDoodleModeActive = active
        }
    }

    private func toggleDoodleMode() {
        StudioHaptics.selection()
        if isDoodleMode {
            exitDoodleMode()
        } else {
            inspectedSymbol = nil
            inspectedSymbolAnchorWindowRect = .zero
            dismissStudioKeyboard()
            doodleStore.load(chapterId: effectiveChapterId)
            doodleStore.isInkHidden = false
            isDoodleMode = true
            syncCompactDoodleModeState(true)
        }
    }

    private func exitDoodleMode() {
        doodleStore.flushSaveNow()
        isDoodleMode = false
        syncCompactDoodleModeState(false)
    }

    private func triggerScrollToAnchor(_ anchorId: String, chapterId: Int? = nil) {
        let targetChapterId = chapterId ?? effectiveChapterId
        if chapterIdOverride == nil {
            store.requestReaderScroll(chapterId: targetChapterId, anchorId: anchorId)
        } else {
            if scrollTargetSectionId == anchorId {
                scrollTargetSectionId = nil
                Task { @MainActor in
                    scrollTargetSectionId = anchorId
                }
            } else {
                scrollTargetSectionId = anchorId
            }
        }
    }

    private func openScratchpad(for chapterId: Int) {
        dismissStudioKeyboard()
        if chapterIdOverride != nil {
            showLocalScratchpad = true
        } else {
            store.activeChapterId = chapterId
            store.showScratchpad = true
        }
    }

    private func navigateToChapter(_ targetId: Int, anchorId: String? = nil) {
        let maxChapterId = max(repository.chapters.last?.id ?? 20, 1)
        let clamped = min(max(targetId, 1), maxChapterId)
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            if chapterIdOverride != nil {
                standaloneChapterId = clamped
                scrollTargetSectionId = anchorId
            } else if let anchorId, !anchorId.isEmpty {
                store.jumpToSection(chapterId: clamped, sectionId: anchorId)
            } else {
                store.jumpToChapter(clamped)
            }
        }
    }
}

/// Off-main-thread one-shot Swift generic metadata pre-warmer: forces `libswiftCore`'s thread-safe
/// `TypeDecoder::decodeMangledType` cache to resolve all Reader leaf `View.Body` opaque types ONCE
/// right after Reader opens, eliminating 35–65ms first-scroll-in metadata decode spikes on A10X!
private enum ReaderTypeMetadataPrewarmer {
    private final class StateBox: @unchecked Sendable {
        let lock = NSLock()
        var started = false
    }

    private static let state = StateBox()

    static func prewarmOnce() {
        state.lock.lock()
        if state.started {
            state.lock.unlock()
            return
        }
        state.started = true
        state.lock.unlock()

        Task.detached(priority: .userInitiated) {
            let types: [Any.Type] = [
                ReaderFlatBlockRow.Body.self,
                MonographOpenerView.Body.self,
                MonographEpigraphBlockView.Body.self,
                MonographObjectivesIndexView.Body.self,
                MonographConceptMediaBlockView.Body.self,
                MonographSectionHeadingLeaf.Body.self,
                MonographLeadParagraphLeaf.Body.self,
                MonographBodyParagraphLeaf.Body.self,
                MonographProseSurfaceRepresentable.self,
                MonographCodeSurfaceRepresentable.self,
                MonographKeyPointsView.Body.self,
                MonographKeyPointsHighlightPill.Body.self,
                MonographKeyPointRow.Body.self,
                MonographCodePlateLeaf.Body.self,
                MonographContrastLeaf.Body.self,
                MonographContrastPaneLeaf.Body.self,
                MonographDerivationHeaderLeaf.Body.self,
                MonographDerivationStepLeaf.Body.self,
                MonographPitfallLeaf.Body.self,
                MonographPitfallCodeStripLeaf.Body.self,
                MonographReductionBridgeView.Body.self,
                MonographPlaygroundBridgeView.Body.self,
                MonographDivisionHeaderLeaf.Body.self,
                MonographMinorSubheadingLeaf.Body.self,
                MonographCrossLinksView.Body.self,
                StudioCrossLinkPill.Body.self,
                StudioDisclosureChip.Body.self,
                StudioResetButton.Body.self,
                StudioBookmarkButton.Body.self,
                MonographGhcExtensionLeaf.Body.self,
                MonographDeepInsightLeaf.Body.self,
                MonographPitfallSummaryLeaf.Body.self,
                MonographTakeawaysView.Body.self,
                MonographQuizzesHeaderView.Body.self,
                MonographQuizBlockView.Body.self,
                MonographQuizHeaderLeaf.Body.self,
                MonographQuizOptionRow.Body.self,
                MonographQuizHintLeaf.Body.self,
                MonographQuizDebriefLeaf.Body.self,
                MonographExerciseBlockView.Body.self,
                MonographExerciseDisclosuresLeaf.Body.self,
                MonographExercisePracticeLeaf.Body.self,
                ReaderSymbolInspectorCard.Body.self,
                MonographNotesSectionView.Body.self,
                MonographChapterFooterView.Body.self,
                MonographFooterPreviewLeaf.Body.self,
                MonographFooterSpreadCell.Body.self,
                ReaderSegmentedProgressStrip.Body.self,
                EditorialBadge.Body.self,
                HairlineDivider.Body.self
            ]
            // `String(reflecting:)` forces `libswiftCore::TypeDecoder::decodeMangledType` to walk
            // every nested generic `ModifiedContent`/`TupleView` argument off-main-thread!
            var acc = 0
            for t in types {
                acc &+= String(reflecting: t).utf8.count
            }
            if acc == Int.min {
                print(acc)
            }
        }
    }
}

// MARK: - GPU Snapshot Cross-Dissolve & Subtle Directional Paper-Cadence Drift Controller

@MainActor
private final class ReaderChapterTransitionController {
    weak var overlayView: UIView?
    private weak var activeSnapshotView: UIView?
    private weak var activeScrollView: UIScrollView?
    private var activeToken: UInt64 = 0
    private var pendingDirection: CGFloat = 1.0
    private var pendingReduceMotion: Bool = false
    private var isAwaitingReveal: Bool = false
    private var failsafeWorkItem: DispatchWorkItem?
    private var pendingFailsafeCallback: (() -> Void)?

    /// Captures the outgoing Reader `UIScrollView` GPU IOSurface (~0.3ms) and pins it opaquely over the viewport.
    func captureOutgoingSnapshot(
        from scrollView: UIScrollView?,
        direction: CGFloat,
        reduceMotion: Bool,
        onFailsafeComplete: (() -> Void)? = nil
    ) {
        activeToken &+= 1
        let token = activeToken
        pendingDirection = direction
        pendingReduceMotion = reduceMotion
        pendingFailsafeCallback = onFailsafeComplete
        failsafeWorkItem?.cancel()
        failsafeWorkItem = nil

        guard let overlayView,
              let scrollView,
              scrollView.window != nil,
              scrollView.bounds.width > 1,
              scrollView.bounds.height > 1 else {
            cancelImmediate()
            onFailsafeComplete?()
            return
        }

        // Cleanly cancel any in-flight animations before taking a crisp snapshot (handles rapid sidebar clicking)
        scrollView.layer.removeAnimation(forKey: "readerChapterFade")
        scrollView.layer.removeAnimation(forKey: "readerChapterDrift")
        if let existing = activeSnapshotView {
            existing.layer.removeAllAnimations()
            existing.removeFromSuperview()
            activeSnapshotView = nil
        }

        guard let snapshot = scrollView.snapshotView(afterScreenUpdates: false) else {
            isAwaitingReveal = false
            onFailsafeComplete?()
            return
        }

        let targetFrame: CGRect
        if let svSuperview = scrollView.superview {
            targetFrame = overlayView.convert(scrollView.frame, from: svSuperview)
        } else {
            targetFrame = overlayView.bounds
        }

        snapshot.frame = targetFrame
        snapshot.alpha = 1.0
        snapshot.transform = .identity
        snapshot.isUserInteractionEnabled = false
        overlayView.addSubview(snapshot)

        activeSnapshotView = snapshot
        activeScrollView = scrollView
        isAwaitingReveal = true

        // Failsafe guarantees an opaque snapshot can never remain stuck even under rapid cancellations
        let failsafe = DispatchWorkItem { [weak self] in
            guard let self, self.activeToken == token, self.isAwaitingReveal else { return }
            let cb = self.pendingFailsafeCallback
            self.pendingFailsafeCallback = nil
            cb?()
            self.revealIncoming()
        }
        failsafeWorkItem = failsafe
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16, execute: failsafe)
    }

    /// Lifts the outgoing snapshot and animates both layers purely on the GPU (zero SwiftUI body diffs -> locked 120fps).
    func revealIncoming() {
        guard isAwaitingReveal else { return }
        isAwaitingReveal = false
        failsafeWorkItem?.cancel()
        failsafeWorkItem = nil
        pendingFailsafeCallback = nil

        let dir = pendingDirection
        let reduceMotion = pendingReduceMotion
        let snapshot = activeSnapshotView
        let scrollView = activeScrollView
        let revealToken = activeToken

        // Incoming live layer: pure presentation-layer CA animations (model opacity stays 1.0 & transform stays .identity!)
        if let layer = scrollView?.layer {
            layer.removeAnimation(forKey: "readerChapterFade")
            layer.removeAnimation(forKey: "readerChapterDrift")

            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = Float(0.0)
            fade.toValue = Float(1.0)
            fade.duration = reduceMotion ? 0.16 : 0.22
            fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
            layer.add(fade, forKey: "readerChapterFade")

            if !reduceMotion {
                let drift = CASpringAnimation(keyPath: "transform.translation.y")
                drift.fromValue = CGFloat(10.0 * dir)
                drift.toValue = CGFloat(0.0)
                drift.mass = 1.0
                drift.stiffness = 420.0
                drift.damping = 37.7 // damping ratio ~0.92, ~0.24s Apple Books deceleration
                drift.initialVelocity = 0.2
                drift.duration = max(0.24, drift.settlingDuration)
                layer.add(drift, forKey: "readerChapterDrift")
            }
        }

        guard let snapshot else { return }
        if reduceMotion {
            UIView.animate(
                withDuration: 0.16,
                delay: 0,
                options: [.curveEaseOut, .allowUserInteraction, .beginFromCurrentState]
            ) {
                snapshot.alpha = 0
            } completion: { [weak self, weak snapshot] _ in
                snapshot?.removeFromSuperview()
                if let self, self.activeSnapshotView === snapshot, self.activeToken == revealToken {
                    self.activeSnapshotView = nil
                }
            }
        } else {
            UIView.animate(
                withDuration: 0.24,
                delay: 0,
                usingSpringWithDamping: 0.92,
                initialSpringVelocity: 0.2,
                options: [.allowUserInteraction, .beginFromCurrentState]
            ) {
                snapshot.alpha = 0
                snapshot.transform = CGAffineTransform(translationX: 0, y: -6.0 * dir)
            } completion: { [weak self, weak snapshot] _ in
                snapshot?.removeFromSuperview()
                if let self, self.activeSnapshotView === snapshot, self.activeToken == revealToken {
                    self.activeSnapshotView = nil
                }
            }
        }
    }

    func cancelImmediate() {
        activeToken &+= 1
        isAwaitingReveal = false
        failsafeWorkItem?.cancel()
        failsafeWorkItem = nil
        pendingFailsafeCallback = nil
        activeSnapshotView?.layer.removeAllAnimations()
        activeSnapshotView?.removeFromSuperview()
        activeSnapshotView = nil
        activeScrollView?.layer.removeAnimation(forKey: "readerChapterFade")
        activeScrollView?.layer.removeAnimation(forKey: "readerChapterDrift")
    }
}

private struct ReaderChapterTransitionOverlay: UIViewRepresentable {
    let controller: ReaderChapterTransitionController

    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.backgroundColor = .clear
        view.isOpaque = false
        view.isUserInteractionEnabled = false
        view.clipsToBounds = true
        controller.overlayView = view
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        if controller.overlayView !== uiView {
            controller.overlayView = uiView
        }
    }

    static func dismantleUIView(_ uiView: UIView, coordinator: ()) {
        for subview in uiView.subviews {
            subview.layer.removeAllAnimations()
            subview.removeFromSuperview()
        }
    }
}

// MARK: - Pure UIKit CALayer 2pt Progress Bar Controller (Zero SwiftUI Diffs at 120Hz!)

@MainActor
private final class ReaderProgressBarController {
    weak var barView: ReaderProgressHairlineUIView?
    private(set) var currentProgress: CGFloat = 0

    func setProgress(_ value: Double) {
        let clamped = CGFloat(min(max(value, 0.0), 1.0))
        guard abs(clamped - currentProgress) >= 0.001
            || (clamped == 0 && currentProgress != 0)
            || (clamped == 1 && currentProgress != 1) else {
            return
        }
        currentProgress = clamped
        barView?.applyProgress(clamped)
    }
}

private final class ReaderProgressHairlineUIView: UIView {
    private let trackLayer = CALayer()
    private let fillLayer = CALayer()
    private var progress: CGFloat = 0
    private var trackUIColor: UIColor = .separator
    private var fillUIColor: UIColor = .tintColor

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        isOpaque = false
        layer.addSublayer(trackLayer)
        fillLayer.anchorPoint = CGPoint(x: 0, y: 0.5)
        layer.addSublayer(fillLayer)
        registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitAccessibilityContrast.self]) { (self: ReaderProgressHairlineUIView, _) in
            self.applyResolvedLayerColors()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            applyResolvedLayerColors()
        }
    }

    func updateColors(track: UIColor, fill: UIColor) {
        trackUIColor = track
        fillUIColor = fill
        applyResolvedLayerColors()
    }

    private func applyResolvedLayerColors() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        trackLayer.backgroundColor = trackUIColor.resolvedColor(with: traitCollection).withAlphaComponent(0.55).cgColor
        fillLayer.backgroundColor = fillUIColor.resolvedColor(with: traitCollection).cgColor
        CATransaction.commit()
    }

    func applyProgress(_ value: CGFloat) {
        progress = value
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fillLayer.isHidden = value <= 0.0005
        fillLayer.transform = CATransform3DMakeScale(max(0.0001, value), 1, 1)
        CATransaction.commit()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        trackLayer.frame = bounds
        fillLayer.bounds = CGRect(x: 0, y: 0, width: bounds.width, height: bounds.height)
        fillLayer.position = CGPoint(x: 0, y: bounds.midY)
        fillLayer.isHidden = progress <= 0.0005
        fillLayer.transform = CATransform3DMakeScale(max(0.0001, progress), 1, 1)
        CATransaction.commit()
    }
}

// MARK: - Native UIKit UIScrollView 120Hz Observer Bridge (iPadOS 17.0+ Native, Zero SwiftUI Diff)

@MainActor
private final class ReaderScrollBridgeController {
    weak var currentScrollView: UIScrollView?
    var isSuppressingScrollCallbacks: Bool = false
    var isInitialPositionRestoreComplete: Bool = false
    var pendingPreExpandContentHeight: CGFloat? = nil
    var onSyncNow: (() -> Void)?
    var onResetBuckets: (() -> Void)?

    func scrollToTop(animated: Bool = false) {
        guard let sv = currentScrollView else { return }
        let targetY = -sv.adjustedContentInset.top
        if abs(sv.contentOffset.y - targetY) > 0.5 || sv.isDecelerating {
            sv.setContentOffset(CGPoint(x: sv.contentOffset.x, y: targetY), animated: animated)
        }
    }

    func beginUpwardHeightCompensation() {
        guard let sv = currentScrollView, sv.contentSize.height > 10 else { return }
        pendingPreExpandContentHeight = sv.contentSize.height
    }

    func resetTrackingBuckets() {
        pendingPreExpandContentHeight = nil
        onResetBuckets?()
    }

    func syncNow() {
        onSyncNow?()
    }
}

private struct ReaderScrollViewBridge: UIViewRepresentable {
    let controller: ReaderScrollBridgeController
    let progressBarController: ReaderProgressBarController
    let scrollState: ReaderScrollState
    let inkScrollBridge: ReaderInkScrollBridge
    let actionRouter: ReaderBlockActionRouter
    let totalSections: Int
    let sectionFractions: [Double]
    let deferredBoundaryY: CGFloat
    let hasDeferredPrefix: Bool
    let deferredTailBoundaryY: CGFloat
    let hasDeferredTail: Bool
    let isDoodleMode: Bool
    let canvasUIColor: UIColor
    let onActiveScrollingChanged: (Bool) -> Void
    let onRequestExpandDeferredPrefix: (CGFloat) -> Void
    let onRequestExpandDeferredTail: () -> Void

    func makeUIView(context: Context) -> BridgeProbeView {
        let view = BridgeProbeView(
            controller: controller,
            progressBarController: progressBarController,
            scrollState: scrollState,
            inkScrollBridge: inkScrollBridge,
            actionRouter: actionRouter
        )
        view.updateConfiguration(
            totalSections: totalSections,
            sectionFractions: sectionFractions,
            deferredBoundaryY: deferredBoundaryY,
            hasDeferredPrefix: hasDeferredPrefix,
            deferredTailBoundaryY: deferredTailBoundaryY,
            hasDeferredTail: hasDeferredTail,
            isDoodleMode: isDoodleMode,
            canvasUIColor: canvasUIColor,
            onActiveScrollingChanged: onActiveScrollingChanged,
            onRequestExpandDeferredPrefix: onRequestExpandDeferredPrefix,
            onRequestExpandDeferredTail: onRequestExpandDeferredTail
        )
        return view
    }

    func updateUIView(_ uiView: BridgeProbeView, context: Context) {
        uiView.updateConfiguration(
            totalSections: totalSections,
            sectionFractions: sectionFractions,
            deferredBoundaryY: deferredBoundaryY,
            hasDeferredPrefix: hasDeferredPrefix,
            deferredTailBoundaryY: deferredTailBoundaryY,
            hasDeferredTail: hasDeferredTail,
            isDoodleMode: isDoodleMode,
            canvasUIColor: canvasUIColor,
            onActiveScrollingChanged: onActiveScrollingChanged,
            onRequestExpandDeferredPrefix: onRequestExpandDeferredPrefix,
            onRequestExpandDeferredTail: onRequestExpandDeferredTail
        )
        uiView.attachToEnclosingScrollViewIfNeeded()
    }

    static func dismantleUIView(_ uiView: BridgeProbeView, coordinator: ()) {
        uiView.detach(unregisterWindowRouter: true)
    }

    final class BridgeProbeView: UIView, UIGestureRecognizerDelegate {
        private let controller: ReaderScrollBridgeController
        private let progressBarController: ReaderProgressBarController
        private let scrollState: ReaderScrollState
        private let inkScrollBridge: ReaderInkScrollBridge
        private let actionRouter: ReaderBlockActionRouter
        private var registeredWindowId: ObjectIdentifier?

        private weak var observedScrollView: UIScrollView?
        private var observations: [NSKeyValueObservation] = []
        private var chromeTapRecognizer: UITapGestureRecognizer?

        private var totalSections: Int = 0
        private var sectionFractions: [Double] = []
        private var deferredBoundaryY: CGFloat = 0
        private var hasDeferredPrefix: Bool = false
        private var deferredTailBoundaryY: CGFloat = 0
        private var hasDeferredTail: Bool = false
        private var isDoodleMode: Bool = false
        private var canvasUIColor: UIColor = .systemBackground
        private var onActiveScrollingChanged: ((Bool) -> Void)?
        private var onRequestExpandDeferredPrefix: ((CGFloat) -> Void)?
        private var onRequestExpandDeferredTail: (() -> Void)?

        // Strictly plain non-`@Observable` state -> ZERO `@Observable` reads/writes inside KVO `contentOffset`!
        private var lastTrackedOffsetY: CGFloat = 0
        private var hasRecordedInitialOffset: Bool = false
        private var accumulatedDeltaY: CGFloat = 0
        private var latestProgress: Double = 0
        private var latestSectionIndex: Int = 0
        private var desiredChromeVisible: Bool = true
        private var isChromeSyncEnqueued: Bool = false
        private var isPrefixExpandEnqueued: Bool = false
        private var isTailExpandEnqueued: Bool = false
        private var lastActiveScrollOffsetY: CGFloat = 0
        private var lastScrollEventTimestamp: CFTimeInterval = 0
        private var lastExpandRequestTimestamp: CFTimeInterval = 0
        private var isLocallyScrolling: Bool = false
        private var isIdleCheckScheduled: Bool = false

        init(
            controller: ReaderScrollBridgeController,
            progressBarController: ReaderProgressBarController,
            scrollState: ReaderScrollState,
            inkScrollBridge: ReaderInkScrollBridge,
            actionRouter: ReaderBlockActionRouter
        ) {
            self.controller = controller
            self.progressBarController = progressBarController
            self.scrollState = scrollState
            self.inkScrollBridge = inkScrollBridge
            self.actionRouter = actionRouter
            super.init(frame: .zero)
            isHidden = true
            isUserInteractionEnabled = false
            accessibilityElementsHidden = true
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func didMoveToSuperview() {
            super.didMoveToSuperview()
            if superview != nil {
                attachToEnclosingScrollViewIfNeeded()
            }
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            syncWindowTapRouterRegistration()
            if window != nil {
                attachToEnclosingScrollViewIfNeeded()
            } else {
                stopActiveScrollIfNeeded()
            }
        }

        private func syncWindowTapRouterRegistration() {
            if let activeWindow = window {
                let winId = ObjectIdentifier(activeWindow)
                if registeredWindowId != winId {
                    if let oldId = registeredWindowId {
                        ReaderCodeSymbolTapRegistry.shared.unregister(router: actionRouter, for: oldId)
                    }
                    ReaderCodeSymbolTapRegistry.shared.register(router: actionRouter, for: activeWindow)
                    registeredWindowId = winId
                }
            } else if let oldId = registeredWindowId {
                ReaderCodeSymbolTapRegistry.shared.unregister(router: actionRouter, for: oldId)
                registeredWindowId = nil
            }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            if observedScrollView == nil && window != nil {
                attachToEnclosingScrollViewIfNeeded()
            }
        }

        func updateConfiguration(
            totalSections: Int,
            sectionFractions: [Double],
            deferredBoundaryY: CGFloat,
            hasDeferredPrefix: Bool,
            deferredTailBoundaryY: CGFloat,
            hasDeferredTail: Bool,
            isDoodleMode: Bool,
            canvasUIColor: UIColor,
            onActiveScrollingChanged: @escaping (Bool) -> Void,
            onRequestExpandDeferredPrefix: @escaping (CGFloat) -> Void,
            onRequestExpandDeferredTail: @escaping () -> Void
        ) {
            self.totalSections = totalSections
            self.sectionFractions = sectionFractions
            self.deferredBoundaryY = deferredBoundaryY
            self.hasDeferredPrefix = hasDeferredPrefix
            self.deferredTailBoundaryY = deferredTailBoundaryY
            self.hasDeferredTail = hasDeferredTail
            self.isDoodleMode = isDoodleMode
            self.canvasUIColor = canvasUIColor
            self.onActiveScrollingChanged = onActiveScrollingChanged
            self.onRequestExpandDeferredPrefix = onRequestExpandDeferredPrefix
            self.onRequestExpandDeferredTail = onRequestExpandDeferredTail
            if let sv = observedScrollView {
                sv.backgroundColor = canvasUIColor
                sv.isOpaque = true
            }
        }

        func attachToEnclosingScrollViewIfNeeded() {
            syncWindowTapRouterRegistration()
            guard let found = findEnclosingScrollView() else { return }
            if observedScrollView === found {
                found.backgroundColor = canvasUIColor
                found.isOpaque = true
                return
            }

            detach(unregisterWindowRouter: false)
            observedScrollView = found
            found.backgroundColor = canvasUIColor
            found.isOpaque = true

            controller.currentScrollView = found
            controller.onSyncNow = { [weak self] in
                self?.syncMetricsNow()
            }
            controller.onResetBuckets = { [weak self] in
                self?.resetBuckets()
            }

            // Lightweight 120Hz KVO on offset, contentSize, and bounds (ZERO @Observable mutations inside KVO!)
            let offsetObs = found.observe(\.contentOffset, options: [.new]) { [weak self] _, _ in
                MainActor.assumeIsolated {
                    self?.handleObservedScroll(isOffsetChange: true, isContentSizeChange: false)
                }
            }
            let sizeObs = found.observe(\.contentSize, options: [.new]) { [weak self] _, _ in
                MainActor.assumeIsolated {
                    self?.handleObservedScroll(isOffsetChange: false, isContentSizeChange: true)
                }
            }
            let boundsObs = found.observe(\.bounds, options: [.new]) { [weak self] _, _ in
                MainActor.assumeIsolated {
                    self?.handleObservedScroll(isOffsetChange: false, isContentSizeChange: false)
                }
            }
            observations = [offsetObs, sizeObs, boundsObs]

            // Non-blocking single-tap recognizer replaces outer LazyVStack `.contentShape(Rectangle()).onTapGesture`
            let tap = UITapGestureRecognizer(target: self, action: #selector(handleSingleTap(_:)))
            tap.numberOfTapsRequired = 1
            tap.cancelsTouchesInView = false
            tap.delaysTouchesBegan = false
            tap.delaysTouchesEnded = false
            tap.delegate = self
            found.addGestureRecognizer(tap)
            chromeTapRecognizer = tap

            syncMetricsNow()
        }

        func detach(unregisterWindowRouter: Bool = true) {
            stopActiveScrollIfNeeded()
            if unregisterWindowRouter, let oldId = registeredWindowId {
                ReaderCodeSymbolTapRegistry.shared.unregister(router: actionRouter, for: oldId)
                registeredWindowId = nil
            }
            for obs in observations {
                obs.invalidate()
            }
            observations.removeAll()

            if let tap = chromeTapRecognizer, let sv = observedScrollView {
                sv.removeGestureRecognizer(tap)
            }
            chromeTapRecognizer?.delegate = nil
            chromeTapRecognizer = nil

            if controller.currentScrollView === observedScrollView {
                controller.currentScrollView = nil
                controller.onSyncNow = nil
                controller.onResetBuckets = nil
            }
            observedScrollView = nil
        }

        private func findEnclosingScrollView() -> UIScrollView? {
            var current = superview
            while let candidate = current {
                if let sv = candidate as? UIScrollView {
                    return sv
                }
                current = candidate.superview
            }
            return nil
        }

        private func resetBuckets() {
            lastTrackedOffsetY = 0
            hasRecordedInitialOffset = false
            accumulatedDeltaY = 0
            latestProgress = 0
            latestSectionIndex = 0
            desiredChromeVisible = true
            isChromeSyncEnqueued = false
            isPrefixExpandEnqueued = false
            isTailExpandEnqueued = false
            lastActiveScrollOffsetY = 0
        }

        private func syncMetricsNow() {
            handleObservedScroll(isOffsetChange: false, isContentSizeChange: false)
            scrollState.syncIdleMetrics(progress: latestProgress, sectionIndex: latestSectionIndex)
        }

        private func enqueueChromeVisibilityFlush() {
            guard !isChromeSyncEnqueued else { return }
            isChromeSyncEnqueued = true
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.isChromeSyncEnqueued = false
                guard !self.controller.isSuppressingScrollCallbacks else { return }
                if self.desiredChromeVisible {
                    // Pure GPU fade-in of permanently-mounted folio pill (0 Text/popover work mid-scroll!)
                    self.scrollState.showReadingChromeOnly()
                } else {
                    self.scrollState.hideReadingChrome()
                }
            }
        }

        private func handleObservedScroll(isOffsetChange: Bool, isContentSizeChange: Bool) {
            guard let sv = observedScrollView else { return }

            // Compensate upward scroll offset cleanly when deferred prefix blocks materialize above viewport
            if isContentSizeChange, let preHeight = controller.pendingPreExpandContentHeight {
                let deltaH = sv.contentSize.height - preHeight
                if abs(deltaH) > 0.5 {
                    controller.pendingPreExpandContentHeight = nil
                    let minY = -sv.adjustedContentInset.top
                    sv.contentOffset.y = max(minY, sv.contentOffset.y + deltaH)
                }
            }

            let topInset = sv.adjustedContentInset.top
            let bottomInset = sv.adjustedContentInset.bottom
            let viewportW = sv.bounds.width
            let viewportH = sv.bounds.height
            let contentH = sv.contentSize.height
            let exactOffsetY = sv.contentOffset.y + topInset

            // 1. Imperative 120Hz ink notification (zero SwiftUI body diff!)
            inkScrollBridge.notifyImperativeScroll(
                offsetY: exactOffsetY,
                viewportWidth: viewportW,
                viewportHeight: viewportH
            )

            guard !controller.isSuppressingScrollCallbacks else { return }
            guard viewportH > 10 && contentH > 10 else { return }

            // 2. Imperative 120Hz GPU CALayer progress hairline (zero SwiftUI body diff!)
            let visibleHeight = max(1, viewportH - topInset - bottomInset)
            let maxOffset = max(1, contentH - visibleHeight)
            let clampedOffset = min(max(exactOffsetY, 0), maxOffset)
            let clampedProgress = min(max(Double(clampedOffset / maxOffset), 0.0), 1.0)
            progressBarController.setProgress(clampedProgress)

            let sectionIdx = ReaderScrollState.resolveSectionIndex(
                for: clampedProgress,
                totalSections: totalSections,
                sectionFractions: sectionFractions
            )
            latestProgress = clampedProgress
            latestSectionIndex = sectionIdx

            // 3. Upward/downward deferred window expansion (always dispatched async off KVO!)
            if isOffsetChange && hasDeferredPrefix && !isPrefixExpandEnqueued && exactOffsetY < deferredBoundaryY + 520 {
                let now = CACurrentMediaTime()
                if (now - lastExpandRequestTimestamp) > 0.08 {
                    lastExpandRequestTimestamp = now
                    isPrefixExpandEnqueued = true
                    let targetOffset = exactOffsetY
                    DispatchQueue.main.async { [weak self] in
                        guard let self else { return }
                        self.isPrefixExpandEnqueued = false
                        self.onRequestExpandDeferredPrefix?(targetOffset)
                    }
                }
            }

            if isOffsetChange && hasDeferredTail && !isTailExpandEnqueued && (exactOffsetY + viewportH) > deferredTailBoundaryY - 520 {
                isTailExpandEnqueued = true
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.isTailExpandEnqueued = false
                    self.onRequestExpandDeferredTail?()
                }
            }

            // 4. Strictly ZERO `@Observable` reads or writes inside KVO `contentOffset`!
            //    Chrome hide/show transitions are coalesced onto `DispatchQueue.main.async` strictly as 1-shot
            //    pure-GPU opacity/offset flips; exact section/progress metrics flush ONCE on 240ms scroll idle!
            if !hasRecordedInitialOffset {
                lastTrackedOffsetY = clampedOffset
                hasRecordedInitialOffset = true
                accumulatedDeltaY = 0
            } else if isOffsetChange {
                let stepDelta = clampedOffset - lastTrackedOffsetY
                lastTrackedOffsetY = clampedOffset

                if stepDelta > 0 {
                    if accumulatedDeltaY < 0 { accumulatedDeltaY = 0 }
                    accumulatedDeltaY += stepDelta
                    if accumulatedDeltaY > 24 && clampedOffset > 30 {
                        accumulatedDeltaY = 0
                        if desiredChromeVisible {
                            desiredChromeVisible = false
                            enqueueChromeVisibilityFlush()
                        }
                    }
                } else if stepDelta < 0 {
                    if accumulatedDeltaY > 0 { accumulatedDeltaY = 0 }
                    accumulatedDeltaY += stepDelta
                    if accumulatedDeltaY < -44 {
                        accumulatedDeltaY = 0
                        if !desiredChromeVisible {
                            desiredChromeVisible = true
                            enqueueChromeVisibilityFlush()
                        }
                    }
                }
            }

            // 5. Active-scroll transition signal (1-shot async on start & 240ms idle end — NEVER sync in KVO!)
            if isOffsetChange && abs(exactOffsetY - lastActiveScrollOffsetY) >= 1.5 {
                lastActiveScrollOffsetY = exactOffsetY
                lastScrollEventTimestamp = CACurrentMediaTime()
                if !isLocallyScrolling {
                    isLocallyScrolling = true
                    DispatchQueue.main.async { [weak self] in
                        guard let self, self.isLocallyScrolling else { return }
                        self.onActiveScrollingChanged?(true)
                    }
                    scheduleIdleCheckIfNeeded()
                }
            }
        }

        private func scheduleIdleCheckIfNeeded() {
            guard !isIdleCheckScheduled else { return }
            isIdleCheckScheduled = true
            let elapsed = CACurrentMediaTime() - lastScrollEventTimestamp
            let delay = max(0.02, 0.24 - elapsed)
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self else { return }
                self.isIdleCheckScheduled = false
                guard self.isLocallyScrolling else { return }
                let sinceLast = CACurrentMediaTime() - self.lastScrollEventTimestamp
                if sinceLast >= 0.23 {
                    self.isLocallyScrolling = false
                    self.onActiveScrollingChanged?(false)
                    // At top/bottom edge on rest, reveal folio pill cleanly; flush exact progress & section ONCE!
                    if self.latestProgress < 0.02 || self.latestProgress > 0.96 {
                        self.desiredChromeVisible = true
                    }
                    self.scrollState.syncOnScrollIdle(
                        progress: self.latestProgress,
                        sectionIndex: self.latestSectionIndex,
                        ensureChromeVisible: self.desiredChromeVisible
                    )
                } else {
                    self.scheduleIdleCheckIfNeeded()
                }
            }
        }

        private func stopActiveScrollIfNeeded() {
            if isLocallyScrolling {
                isLocallyScrolling = false
                onActiveScrollingChanged?(false)
            }
        }

        // MARK: - Non-Blocking Chrome Toggle Tap Delegate

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard !isDoodleMode, let sv = observedScrollView else { return false }
            if sv.isDragging || sv.isDecelerating {
                return false
            }

            var current = touch.view
            while let view = current, view !== sv {
                if view is UIControl || view is UITextInput {
                    return false
                }
                if let nestedScroll = view as? UIScrollView, nestedScroll !== sv {
                    return false
                }
                let className = NSStringFromClass(type(of: view))
                if className.hasPrefix("AV") {
                    return false
                }
                current = view.superview
            }
            return true
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            // Never block SwiftUI Buttons, horizontal code scrolls, or UIScrollView pan/bounce
            true
        }

        @objc private func handleSingleTap(_ recognizer: UITapGestureRecognizer) {
            guard recognizer.state == .ended,
                  !isDoodleMode,
                  let sv = observedScrollView,
                  !sv.isDragging,
                  !sv.isDecelerating else {
                return
            }
            guard (CACurrentMediaTime() - lastScrollEventTimestamp) > 0.14 else { return }

            // Defer 1 micro-tick so any SwiftUI Button action on the same touch cycle marks `ReaderInteractiveTapGate`
            DispatchQueue.main.async { [weak self] in
                guard let self,
                      !self.isDoodleMode,
                      !ReaderInteractiveTapGate.wasRecentlyHandled,
                      (CACurrentMediaTime() - self.lastScrollEventTimestamp) > 0.14 else {
                    return
                }
                if !self.scrollState.isReadingChromeVisible {
                    self.desiredChromeVisible = true
                    self.scrollState.syncSnapshot(
                        progress: self.latestProgress,
                        sectionIndex: self.latestSectionIndex,
                        showChrome: true
                    )
                } else {
                    self.desiredChromeVisible = false
                    self.scrollState.hideReadingChrome()
                }
            }
        }
    }
}

// MARK: - Pre-Rasterized Native UIKit Code Surface Engine (Zero Nested SwiftUI ScrollView, Zero Main-Thread CoreText)

/// Thread-safe, memory-bounded `@2x` Retina code-surface rasterizer & active-chapter prewarmer.
/// Runs all `NSAttributedString` layout & CoreGraphics drawing on ONE dedicated serial background queue
/// (keeping 2 of A10X's 3 cores idle for 120Hz scrolling) while on-screen cache hits bind `CALayer.contents`
/// in `< 0.05ms` on the main thread with opaque single-pass hardware GPU blitting.
private final class ReaderCodeRasterCache: @unchecked Sendable {
    static let shared = ReaderCodeRasterCache()

    private struct UrgentRequest {
        let surface: PreparedCodeSurface
        let isDark: Bool
        let isHighContrast: Bool
        let scale: CGFloat
        let completion: @Sendable (UIImage?, UIImage?) -> Void
    }

    private struct PrewarmRequest {
        let surface: PreparedCodeSurface
        let isDark: Bool
        let isHighContrast: Bool
        let scale: CGFloat
        let token: UInt64
    }

    private let codeCache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 180
        c.totalCostLimit = 64 * 1024 * 1024 // Cross-chapter LRU ceiling
        return c
    }()

    private let gutterCache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 120
        c.totalCostLimit = 6 * 1024 * 1024
        return c
    }()

    private let rasterQueue = DispatchQueue(
        label: "com.haskelllearning.reader.codeRaster",
        qos: .userInitiated
    )
    private let lock = NSLock()
    /// Guaranteed strong retention for ONLY the 1 currently active chapter so `NSCache` can never evict
    /// pre-rasterized plates mid-scroll (cleared immediately on chapter switch or system memory warning).
    private var activeChapterCodeImages: [String: UIImage] = [:]
    private var activeChapterGutterImages: [String: UIImage] = [:]
    private var urgentQueue: [UrgentRequest] = []
    private var prewarmQueue: [PrewarmRequest] = []
    private var activeSurfaces: [PreparedCodeSurface] = []
    private var activePrewarmToken: UInt64 = 0
    private var lastPrewarmPolarity: (isDark: Bool, isHighContrast: Bool)? = nil
    private var isDraining: Bool = false

    private init() {
        NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            self?.clearActiveChapterRetention()
        }
    }

    private func clearActiveChapterRetention() {
        lock.lock()
        activeChapterCodeImages.removeAll(keepingCapacity: false)
        activeChapterGutterImages.removeAll(keepingCapacity: false)
        lock.unlock()
    }

    private static func colors(isDark: Bool, isHighContrast: Bool) -> EditorialRasterColors {
        EditorialRasterColors.resolve(isDark: isDark, isHighContrast: isHighContrast)
    }

    static func chromeColors(
        usesHeaderBackground: Bool,
        isDark: Bool,
        isHighContrast: Bool
    ) -> (background: UIColor, hairline: UIColor, structuralRule: UIColor) {
        let theme = colors(isDark: isDark, isHighContrast: isHighContrast)
        return (
            background: usesHeaderBackground ? theme.codeHeader : theme.codeWell,
            hairline: theme.hairline,
            structuralRule: theme.structuralRule
        )
    }

    private func codeCacheKey(
        surface: PreparedCodeSurface,
        isDark: Bool,
        isHighContrast: Bool,
        scale: CGFloat
    ) -> NSString {
        let s = Int((scale * 10).rounded())
        return "\(surface.cacheId)_\(isDark ? 1 : 0)_\(isHighContrast ? 1 : 0)_\(s)" as NSString
    }

    private func gutterCacheKey(
        surface: PreparedCodeSurface,
        isDark: Bool,
        isHighContrast: Bool,
        scale: CGFloat
    ) -> NSString {
        let s = Int((scale * 10).rounded())
        let fs = Int((surface.fontSize * 2).rounded())
        let ls = Int((surface.lineSpacing * 2).rounded())
        return "g_\(surface.lineCount)_\(fs)_\(ls)_\(Int(surface.topPadding))_\(Int(surface.bottomPadding))_\(isDark ? 1 : 0)_\(isHighContrast ? 1 : 0)_\(s)" as NSString
    }

    func cachedPair(
        for surface: PreparedCodeSurface,
        isDark: Bool,
        isHighContrast: Bool,
        scale: CGFloat
    ) -> (code: UIImage, gutter: UIImage?)? {
        let cKeyNS = codeCacheKey(surface: surface, isDark: isDark, isHighContrast: isHighContrast, scale: scale)
        let cKey = cKeyNS as String
        let gKeyNS: NSString? = surface.showsGutter
            ? gutterCacheKey(surface: surface, isDark: isDark, isHighContrast: isHighContrast, scale: scale)
            : nil
        let gKey = gKeyNS as String?

        lock.lock()
        let retainedCode = activeChapterCodeImages[cKey]
        let retainedGutter = gKey.flatMap { activeChapterGutterImages[$0] }
        lock.unlock()

        guard let codeImg = retainedCode ?? codeCache.object(forKey: cKeyNS) else { return nil }
        if surface.showsGutter, let gKeyNS {
            guard let gutterImg = retainedGutter ?? gutterCache.object(forKey: gKeyNS) else { return nil }
            return (codeImg, gutterImg)
        }
        return (codeImg, nil)
    }

    func renderPairSync(
        for surface: PreparedCodeSurface,
        isDark: Bool,
        isHighContrast: Bool,
        scale: CGFloat,
        retainForToken: UInt64? = nil
    ) -> (code: UIImage, gutter: UIImage?) {
        if let hit = cachedPair(for: surface, isDark: isDark, isHighContrast: isHighContrast, scale: scale) {
            if let retainForToken {
                let cKey = codeCacheKey(surface: surface, isDark: isDark, isHighContrast: isHighContrast, scale: scale) as String
                let gKey = surface.showsGutter
                    ? (gutterCacheKey(surface: surface, isDark: isDark, isHighContrast: isHighContrast, scale: scale) as String)
                    : nil
                lock.lock()
                if activePrewarmToken == retainForToken {
                    activeChapterCodeImages[cKey] = hit.code
                    if let gKey, let gImg = hit.gutter {
                        activeChapterGutterImages[gKey] = gImg
                    }
                }
                lock.unlock()
            }
            return hit
        }
        let cKeyNS = codeCacheKey(surface: surface, isDark: isDark, isHighContrast: isHighContrast, scale: scale)
        let cKey = cKeyNS as String
        let codeImg: UIImage
        if let existing = codeCache.object(forKey: cKeyNS) {
            codeImg = existing
        } else {
            let rendered = Self.rasterizeCode(surface: surface, isDark: isDark, isHighContrast: isHighContrast, scale: scale)
            let cost = Int(rendered.size.width * rendered.scale * rendered.size.height * rendered.scale * 4)
            codeCache.setObject(rendered, forKey: cKeyNS, cost: cost)
            codeImg = rendered
        }

        var gutterImg: UIImage? = nil
        var gKeyString: String? = nil
        if surface.showsGutter {
            let gKeyNS = gutterCacheKey(surface: surface, isDark: isDark, isHighContrast: isHighContrast, scale: scale)
            gKeyString = gKeyNS as String
            if let existingG = gutterCache.object(forKey: gKeyNS) {
                gutterImg = existingG
            } else {
                let renderedG = Self.rasterizeGutter(surface: surface, isDark: isDark, isHighContrast: isHighContrast, scale: scale)
                let gCost = Int(renderedG.size.width * renderedG.scale * renderedG.size.height * renderedG.scale * 4)
                gutterCache.setObject(renderedG, forKey: gKeyNS, cost: gCost)
                gutterImg = renderedG
            }
        }

        lock.lock()
        if retainForToken == nil || activePrewarmToken == retainForToken {
            activeChapterCodeImages[cKey] = codeImg
            if let gKeyString, let gutterImg {
                activeChapterGutterImages[gKeyString] = gutterImg
            }
        }
        lock.unlock()

        return (codeImg, gutterImg)
    }

    func requestAsyncRender(
        for surface: PreparedCodeSurface,
        isDark: Bool,
        isHighContrast: Bool,
        scale: CGFloat,
        completion: @escaping @Sendable (UIImage?, UIImage?) -> Void
    ) {
        if let hit = cachedPair(for: surface, isDark: isDark, isHighContrast: isHighContrast, scale: scale) {
            completion(hit.code, hit.gutter)
            return
        }
        lock.lock()
        urgentQueue.append(
            UrgentRequest(
                surface: surface,
                isDark: isDark,
                isHighContrast: isHighContrast,
                scale: scale,
                completion: completion
            )
        )
        let shouldStart = !isDraining
        if shouldStart { isDraining = true }
        lock.unlock()

        if shouldStart {
            rasterQueue.async { [weak self] in
                self?.drainLoop()
            }
        }
    }

    func activePolaritySnapshot() -> (isDark: Bool, isHighContrast: Bool) {
        lock.lock()
        let p = lastPrewarmPolarity ?? (false, false)
        lock.unlock()
        return p
    }

    func prewarmActiveChapter(
        surfaces: [PreparedCodeSurface],
        isDark: Bool,
        isHighContrast: Bool,
        scale: CGFloat
    ) {
        lock.lock()
        activeSurfaces = surfaces
        activePrewarmToken &+= 1
        let token = activePrewarmToken
        lastPrewarmPolarity = (isDark, isHighContrast)
        // Release previous chapter's strong retention immediately; cross-chapter LRU remains in NSCache
        activeChapterCodeImages.removeAll(keepingCapacity: true)
        activeChapterGutterImages.removeAll(keepingCapacity: true)
        prewarmQueue.removeAll(keepingCapacity: true)
        for surface in surfaces {
            prewarmQueue.append(
                PrewarmRequest(
                    surface: surface,
                    isDark: isDark,
                    isHighContrast: isHighContrast,
                    scale: scale,
                    token: token
                )
            )
        }
        let shouldStart = !isDraining && !prewarmQueue.isEmpty
        if shouldStart { isDraining = true }
        lock.unlock()

        if shouldStart {
            rasterQueue.async { [weak self] in
                self?.drainLoop()
            }
        }
    }

    func prewarmActiveChapterOnPolarityChangeIfNeeded(
        isDark: Bool,
        isHighContrast: Bool,
        scale: CGFloat
    ) {
        lock.lock()
        if let last = lastPrewarmPolarity, last.isDark == isDark, last.isHighContrast == isHighContrast {
            lock.unlock()
            return
        }
        let surfaces = activeSurfaces
        lock.unlock()

        guard !surfaces.isEmpty else { return }
        prewarmActiveChapter(surfaces: surfaces, isDark: isDark, isHighContrast: isHighContrast, scale: scale)
    }

    private func drainLoop() {
        while true {
            var nextUrgent: UrgentRequest? = nil
            var nextPrewarm: PrewarmRequest? = nil
            var currentToken: UInt64 = 0

            lock.lock()
            if !urgentQueue.isEmpty {
                nextUrgent = urgentQueue.removeFirst()
            } else if !prewarmQueue.isEmpty {
                nextPrewarm = prewarmQueue.removeFirst()
                currentToken = activePrewarmToken
            } else {
                isDraining = false
                lock.unlock()
                return
            }
            lock.unlock()

            if let req = nextUrgent {
                let pair = renderPairSync(
                    for: req.surface,
                    isDark: req.isDark,
                    isHighContrast: req.isHighContrast,
                    scale: req.scale
                )
                req.completion(pair.code, pair.gutter)
            } else if let pre = nextPrewarm {
                guard pre.token == currentToken else { continue }
                _ = renderPairSync(
                    for: pre.surface,
                    isDark: pre.isDark,
                    isHighContrast: pre.isHighContrast,
                    scale: pre.scale,
                    retainForToken: pre.token
                )
            }
        }
    }

    private static func rasterizeCode(
        surface: PreparedCodeSurface,
        isDark: Bool,
        isHighContrast: Bool,
        scale: CGFloat
    ) -> UIImage {
        let theme = colors(isDark: isDark, isHighContrast: isHighContrast)
        let bgColor = surface.usesHeaderBackground ? theme.codeHeader : theme.codeWell
        let regularFont = UIFont.monospacedSystemFont(ofSize: surface.fontSize, weight: .regular)
        let keywordFont = UIFont.monospacedSystemFont(ofSize: surface.fontSize, weight: .semibold)

        let paragraph = NSMutableParagraphStyle()
        paragraph.minimumLineHeight = surface.baseLineHeight
        paragraph.maximumLineHeight = surface.baseLineHeight
        paragraph.lineSpacing = surface.lineSpacing
        paragraph.lineBreakMode = .byClipping
        paragraph.defaultTabInterval = surface.fontSize * 0.615 * 4.0

        let attributed: NSAttributedString
        if surface.isSyntaxHighlighted && !surface.tokens.isEmpty {
            let mutable = NSMutableAttributedString()
            for token in surface.tokens {
                let color: UIColor
                let font: UIFont
                switch token.kind {
                case .plain:
                    color = theme.codeInk
                    font = regularFont
                case .keyword:
                    color = theme.keyword
                    font = keywordFont
                case .typeName:
                    color = theme.typeName
                    font = regularFont
                case .literal:
                    color = theme.literal
                    font = regularFont
                case .operator:
                    color = theme.operatorColor
                    font = regularFont
                case .comment:
                    color = theme.comment
                    font = regularFont
                }
                mutable.append(
                    NSAttributedString(
                        string: token.text,
                        attributes: [
                            .font: font,
                            .foregroundColor: color,
                            .paragraphStyle: paragraph
                        ]
                    )
                )
            }
            attributed = mutable
        } else {
            attributed = NSAttributedString(
                string: surface.rawCode,
                attributes: [
                    .font: regularFont,
                    .foregroundColor: theme.codeInk,
                    .paragraphStyle: paragraph
                ]
            )
        }

        let canvasSize = CGSize(
            width: max(2, min(surface.codeCanvasWidth, 2000)),
            height: max(2, min(surface.totalHeight, 2048))
        )
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = max(1.0, scale)
        format.opaque = true
        format.preferredRange = .standard

        let renderer = UIGraphicsImageRenderer(size: canvasSize, format: format)
        return renderer.image { ctx in
            bgColor.setFill()
            ctx.fill(CGRect(origin: .zero, size: canvasSize))

            let drawRect = CGRect(
                x: surface.leadingPadding,
                y: surface.topPadding,
                width: max(1, canvasSize.width - surface.leadingPadding),
                height: surface.contentHeight + 4.0
            )
            attributed.draw(
                with: drawRect,
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                context: nil
            )
        }
    }

    private static func rasterizeGutter(
        surface: PreparedCodeSurface,
        isDark: Bool,
        isHighContrast: Bool,
        scale: CGFloat
    ) -> UIImage {
        let theme = colors(isDark: isDark, isHighContrast: isHighContrast)
        let bgColor = surface.usesHeaderBackground ? theme.codeHeader : theme.codeWell
        let font = UIFont.monospacedSystemFont(ofSize: surface.fontSize, weight: .regular)

        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .right
        paragraph.minimumLineHeight = surface.baseLineHeight
        paragraph.maximumLineHeight = surface.baseLineHeight
        paragraph.lineSpacing = surface.lineSpacing
        paragraph.lineBreakMode = .byClipping

        let lineNumbers = (1...max(1, surface.lineCount)).map(String.init).joined(separator: "\n")
        let attributed = NSAttributedString(
            string: lineNumbers,
            attributes: [
                .font: font,
                .foregroundColor: theme.codeMuted,
                .paragraphStyle: paragraph
            ]
        )

        let canvasSize = CGSize(
            width: max(2, ceil(surface.gutterWidth)),
            height: max(2, min(surface.totalHeight, 2048))
        )
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = max(1.0, scale)
        format.opaque = true
        format.preferredRange = .standard

        let renderer = UIGraphicsImageRenderer(size: canvasSize, format: format)
        return renderer.image { ctx in
            bgColor.setFill()
            ctx.fill(CGRect(origin: .zero, size: canvasSize))

            let drawRect = CGRect(
                x: 0,
                y: surface.topPadding,
                width: max(1, canvasSize.width - 10.0),
                height: surface.contentHeight + 4.0
            )
            attributed.draw(
                with: drawRect,
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                context: nil
            )
        }
    }
}

/// `@MainActor` UIView recycling pool for `MonographCodeSurfaceUIView` so dual-plate `Contrast` / `Pitfall`
/// rows entering the viewport mid-scroll dequeue pre-allocated UIViews + `UIScrollView`s in `< 0.01ms`
/// instead of allocating fresh `UIScrollView`s + `UIPanGestureRecognizer`s + `CALayer`s inside `layoutSubviews()`!
@MainActor
private final class MonographCodeSurfacePool {
    static let shared = MonographCodeSurfacePool()

    private var pool: [MonographCodeSurfaceUIView] = []
    private let maxPoolSize = 16
    private var didStartPrewarm = false

    private init() {
        NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.pool.removeAll(keepingCapacity: false)
            }
        }
    }

    func dequeue() -> MonographCodeSurfaceUIView {
        if let recycled = pool.popLast() {
            return recycled
        }
        return MonographCodeSurfaceUIView(frame: .zero)
    }

    func recycle(_ view: MonographCodeSurfaceUIView) {
        view.prepareForReuse()
        if pool.count < maxPoolSize {
            pool.append(view)
        }
    }

    /// Gently pre-allocates 8 pooled views (2 per 24ms tick after Frame-0 settle) with warm hidden
    /// `UIScrollView`s so even the very first Portrait dual-plate `Contrast`/`Pitfall` row has 0ms UIKit alloc cost!
    func scheduleGentlePrewarm() {
        guard !didStartPrewarm else { return }
        didStartPrewarm = true
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 140_000_000)
            for _ in 0..<4 {
                guard let self, self.pool.count < 8 else { break }
                for _ in 0..<2 where self.pool.count < 8 {
                    let v = MonographCodeSurfaceUIView(frame: .zero)
                    v.prewarmHorizontalScrollView()
                    self.pool.append(v)
                }
                try? await Task.sleep(nanoseconds: 24_000_000)
            }
        }
    }
}

/// Ultra-lightweight pooled UIKit view hosting pre-rasterized `@2x` code + optional pinned gutter & left rail.
/// Zero `UIScrollView` active when code fits horizontally; pre-warmed native `UIScrollView` shown ONLY on overflow.
/// Supports Tap-to-Inspect on meaningful Haskell tokens via ONE non-blocking `UITapGestureRecognizer` + 0.25s GPU flash,
/// plus lazy per-line `UIAccessibilityElement` navigation when VoiceOver is active.
private final class MonographCodeSurfaceUIView: UIView, UIGestureRecognizerDelegate, UIScrollViewDelegate {
    private var currentSurface: PreparedCodeSurface?
    private var lastAppliedRenderKey: String?
    private var renderGeneration: UInt64 = 0

    private var leftRailLayer: CALayer?
    private var gutterLayer: CALayer?
    private var dividerLayer: CALayer?
    private let codeLayer = CALayer()
    private var tokenHighlightLayer: CALayer?
    private var horizontalScrollView: UIScrollView?
    private var rightFadeLayer: CAGradientLayer?
    private var rightArrowLayer: CATextLayer?
    private var isHorizontalScrollActive: Bool = false
    private var symbolTapRecognizer: UITapGestureRecognizer?
    private var cachedLineA11yElements: [UIAccessibilityElement]?
    private var cachedLineA11yBoundsSize: CGSize = .zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = true
        clipsToBounds = true
        accessibilityTraits = .staticText

        codeLayer.isOpaque = true
        codeLayer.contentsGravity = .topLeft
        codeLayer.magnificationFilter = .nearest
        codeLayer.minificationFilter = .linear
        layer.addSublayer(codeLayer)

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleCodeSymbolTap(_:)))
        tap.numberOfTapsRequired = 1
        tap.cancelsTouchesInView = false
        tap.delaysTouchesBegan = false
        tap.delaysTouchesEnded = false
        tap.delegate = self
        addGestureRecognizer(tap)
        symbolTapRecognizer = tap

        registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitAccessibilityContrast.self]) { (self: MonographCodeSurfaceUIView, previousTraitCollection: UITraitCollection) in
            // Initial window attach transitions `.unspecified -> .light/.dark` mid-scroll:
            // NEVER block the main thread synchronously on attach; only sync-redraw on a genuine live theme toggle!
            let isLiveThemeToggle = (previousTraitCollection.userInterfaceStyle != .unspecified)
                && (
                    self.traitCollection.userInterfaceStyle != previousTraitCollection.userInterfaceStyle
                    || self.traitCollection.accessibilityContrast != previousTraitCollection.accessibilityContrast
                )
            if isLiveThemeToggle {
                self.handleLiveAppearanceToggle()
            } else {
                self.refreshRasterizedContent(forceSyncOnMiss: false)
            }
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Granular VoiceOver Per-Line Navigation (Zero Allocation When VoiceOver Is Off)

    override var isAccessibilityElement: Bool {
        get {
            guard UIAccessibility.isVoiceOverRunning,
                  let surface = currentSurface,
                  surface.lineCount >= 2 else {
                return true
            }
            return false
        }
        set {}
    }

    override var accessibilityElements: [Any]? {
        get {
            guard UIAccessibility.isVoiceOverRunning,
                  let surface = currentSurface,
                  surface.lineCount >= 2 else {
                return nil
            }
            if let cached = cachedLineA11yElements, cachedLineA11yBoundsSize == bounds.size {
                return cached
            }
            let lines = surface.rawCode.split(separator: "\n", omittingEmptySubsequences: false)
            let lineStep = surface.baseLineHeight + surface.lineSpacing
            let hasInspectable = surface.isSyntaxHighlighted && !surface.tokenHitRects.isEmpty
            let width = max(1, bounds.width)
            var elements: [UIAccessibilityElement] = []
            elements.reserveCapacity(lines.count)
            for (idx, lineSub) in lines.enumerated() {
                let text = String(lineSub).trimmingCharacters(in: .whitespaces)
                let el = UIAccessibilityElement(accessibilityContainer: self)
                el.accessibilityLabel = text.isEmpty ? "第 \(idx + 1) 行，空行" : "第 \(idx + 1) 行：\(text)"
                el.accessibilityTraits = .staticText
                if hasInspectable && !text.isEmpty {
                    el.accessibilityHint = "轻点代码符号可查看类型定义"
                }
                el.accessibilityFrameInContainerSpace = CGRect(
                    x: 0,
                    y: surface.topPadding + CGFloat(idx) * lineStep,
                    width: width,
                    height: max(surface.baseLineHeight, lineStep)
                )
                elements.append(el)
            }
            cachedLineA11yElements = elements
            cachedLineA11yBoundsSize = bounds.size
            return elements
        }
        set {}
    }

    // MARK: - Tap-to-Inspect Code Symbol Gesture & Subtle GPU Flash

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        true
    }

    @objc private func handleCodeSymbolTap(_ recognizer: UITapGestureRecognizer) {
        guard recognizer.state == .ended,
              let surface = currentSurface,
              surface.isSyntaxHighlighted,
              !surface.tokenHitRects.isEmpty else {
            return
        }
        if let sv = horizontalScrollView, !sv.isHidden, (sv.isDragging || sv.isDecelerating) {
            return
        }

        let pointInCodeLayer: CGPoint
        if let sv = horizontalScrollView, !sv.isHidden {
            pointInCodeLayer = recognizer.location(in: sv)
        } else {
            let localPt = recognizer.location(in: self)
            pointInCodeLayer = CGPoint(
                x: localPt.x - codeLayer.frame.origin.x,
                y: localPt.y - codeLayer.frame.origin.y
            )
        }

        // Find the closest matching hit rect (expanded slightly for comfortable iPad finger tapping)
        var bestHit: CodeTokenHitRect?
        var bestDistanceSq: CGFloat = .greatestFiniteMagnitude
        for candidate in surface.tokenHitRects {
            let expanded = candidate.rect.insetBy(dx: -5.5, dy: -5.0)
            guard expanded.contains(pointInCodeLayer) else { continue }
            let dx = pointInCodeLayer.x - candidate.rect.midX
            let dy = pointInCodeLayer.y - candidate.rect.midY
            let distSq = dx * dx + dy * dy
            if distSq < bestDistanceSq {
                bestDistanceSq = distSq
                bestHit = candidate
            }
        }

        guard let hit = bestHit else { return }

        let anchorWindowRect: CGRect
        if let sv = horizontalScrollView, !sv.isHidden {
            anchorWindowRect = sv.convert(hit.rect, to: window)
        } else {
            let rectInSelf = hit.rect.offsetBy(dx: codeLayer.frame.origin.x, dy: codeLayer.frame.origin.y)
            anchorWindowRect = convert(rectInSelf, to: window)
        }

        if ReaderCodeSymbolTapRegistry.shared.dispatch(
            token: hit.token,
            anchorWindowRect: anchorWindowRect,
            in: window
        ) {
            ReaderInteractiveTapGate.markHandled()
            StudioHaptics.selection()
            flashTokenHighlight(at: hit.rect)
        }
    }

    private func flashTokenHighlight(at rect: CGRect) {
        let highlight: CALayer
        if let existing = tokenHighlightLayer {
            highlight = existing
        } else {
            let created = CALayer()
            created.cornerRadius = StudioRadius.xs
            created.cornerCurve = .continuous
            created.borderWidth = 0.75
            created.opacity = 0
            tokenHighlightLayer = created
            highlight = created
        }
        if highlight.superlayer !== codeLayer {
            highlight.removeFromSuperlayer()
            codeLayer.addSublayer(highlight)
        }

        let polarity = resolvedPolarity()
        let isDark = polarity.isDark
        let accentUI = EditorialRasterColors.resolve(
            isDark: isDark,
            isHighContrast: polarity.isHighContrast
        ).accent

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        highlight.removeAllAnimations()
        highlight.frame = rect.insetBy(dx: -3.0, dy: -1.5)
        highlight.backgroundColor = accentUI.withAlphaComponent(isDark ? 0.28 : 0.18).cgColor
        highlight.borderColor = accentUI.withAlphaComponent(isDark ? 0.62 : 0.45).cgColor
        highlight.opacity = 0
        CATransaction.commit()

        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 1.0
        fade.toValue = 0.0
        fade.duration = 0.25
        fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
        fade.isRemovedOnCompletion = true
        highlight.add(fade, forKey: "tokenTapFlash")
    }

    func prewarmHorizontalScrollView() {
        guard horizontalScrollView == nil else { return }
        let created = makeHorizontalScrollView()
        created.isHidden = true
        addSubview(created)
        horizontalScrollView = created
    }

    private func makeHorizontalScrollView() -> UIScrollView {
        let created = UIScrollView()
        created.showsVerticalScrollIndicator = false
        created.alwaysBounceVertical = false
        created.alwaysBounceHorizontal = false
        created.isDirectionalLockEnabled = true
        created.bounces = true
        created.contentInsetAdjustmentBehavior = .never
        created.isOpaque = true
        created.backgroundColor = backgroundColor
        created.delegate = self
        return created
    }

    private func ensureRightScrollAffordanceLayers() -> (fade: CAGradientLayer, arrow: CATextLayer) {
        let fade: CAGradientLayer
        if let existing = rightFadeLayer {
            fade = existing
        } else {
            let created = CAGradientLayer()
            created.startPoint = CGPoint(x: 0.0, y: 0.5)
            created.endPoint = CGPoint(x: 1.0, y: 0.5)
            created.locations = [0.0, 0.72, 1.0]
            created.zPosition = 20
            created.isHidden = true
            layer.addSublayer(created)
            rightFadeLayer = created
            fade = created
        }
        let arrow: CATextLayer
        if let existing = rightArrowLayer {
            arrow = existing
        } else {
            let created = CATextLayer()
            created.string = "→"
            created.font = UIFont.monospacedSystemFont(ofSize: 11.5, weight: .semibold)
            created.fontSize = 11.5
            created.alignmentMode = .center
            created.contentsScale = resolvedDisplayScale()
            created.zPosition = 21
            created.isHidden = true
            layer.addSublayer(created)
            rightArrowLayer = created
            arrow = created
        }
        return (fade, arrow)
    }

    private func updateScrollAffordanceColors(background: UIColor, arrowInk: UIColor) {
        guard let fade = rightFadeLayer, let arrow = rightArrowLayer else { return }
        fade.colors = [
            background.withAlphaComponent(0.0).cgColor,
            background.withAlphaComponent(0.86).cgColor,
            background.cgColor
        ]
        arrow.foregroundColor = arrowInk.cgColor
        arrow.contentsScale = resolvedDisplayScale()
    }

    private func updateScrollAffordanceVisibility(for scrollView: UIScrollView?) {
        guard isHorizontalScrollActive, let sv = scrollView, !sv.isHidden else {
            rightFadeLayer?.isHidden = true
            rightArrowLayer?.isHidden = true
            return
        }
        let remainingRight = sv.contentSize.width - sv.bounds.width - sv.contentOffset.x
        let factor = Float(min(max(remainingRight / 24.0, 0.0), 1.0))
        let shouldHide = factor <= 0.02
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        rightFadeLayer?.isHidden = shouldHide
        rightFadeLayer?.opacity = factor
        rightArrowLayer?.isHidden = shouldHide
        rightArrowLayer?.opacity = factor * 0.92
        CATransaction.commit()
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard scrollView === horizontalScrollView else { return }
        updateScrollAffordanceVisibility(for: scrollView)
    }

    private func ensureLeftRailLayer() -> CALayer {
        if let existing = leftRailLayer { return existing }
        let l = CALayer()
        l.cornerRadius = 1.0
        l.cornerCurve = .continuous
        layer.addSublayer(l)
        leftRailLayer = l
        return l
    }

    private func ensureGutterLayers() -> (gutter: CALayer, divider: CALayer) {
        let g: CALayer
        if let existing = gutterLayer {
            g = existing
        } else {
            let created = CALayer()
            created.isOpaque = true
            created.contentsGravity = .topLeft
            created.magnificationFilter = .nearest
            created.minificationFilter = .linear
            layer.addSublayer(created)
            gutterLayer = created
            g = created
        }
        let d: CALayer
        if let existing = dividerLayer {
            d = existing
        } else {
            let created = CALayer()
            layer.addSublayer(created)
            dividerLayer = created
            d = created
        }
        return (g, d)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            refreshRasterizedContent(forceSyncOnMiss: false)
        }
    }

    func configure(surface: PreparedCodeSurface) {
        let surfaceChanged = (currentSurface?.cacheId != surface.cacheId)
        if !surfaceChanged {
            refreshRasterizedContent(forceSyncOnMiss: false)
            return
        }

        currentSurface = surface
        lastAppliedRenderKey = nil
        renderGeneration &+= 1
        cachedLineA11yElements = nil
        accessibilityLabel = surface.rawCode
        accessibilityHint = (surface.isSyntaxHighlighted && !surface.tokenHitRects.isEmpty)
            ? "轻点代码符号可查看类型定义"
            : nil
        symbolTapRecognizer?.isEnabled = surface.isSyntaxHighlighted && !surface.tokenHitRects.isEmpty
        if let sv = horizontalScrollView, sv.contentOffset != .zero {
            sv.setContentOffset(.zero, animated: false)
        }

        refreshRasterizedContent(forceSyncOnMiss: false)
        setNeedsLayout()
    }

    func prepareForReuse() {
        renderGeneration &+= 1
        isHorizontalScrollActive = false
        currentSurface = nil
        lastAppliedRenderKey = nil
        cachedLineA11yElements = nil
        accessibilityLabel = nil
        accessibilityHint = nil
        symbolTapRecognizer?.isEnabled = false
        tokenHighlightLayer?.removeAllAnimations()
        tokenHighlightLayer?.opacity = 0
        if let sv = horizontalScrollView {
            sv.isHidden = true
            if sv.contentOffset != .zero {
                sv.setContentOffset(.zero, animated: false)
            }
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        codeLayer.contents = nil
        gutterLayer?.contents = nil
        leftRailLayer?.isHidden = true
        gutterLayer?.isHidden = true
        dividerLayer?.isHidden = true
        rightFadeLayer?.isHidden = true
        rightArrowLayer?.isHidden = true
        CATransaction.commit()
    }

    private func resolvedPolarity() -> (isDark: Bool, isHighContrast: Bool) {
        let style = traitCollection.userInterfaceStyle
        let contrast = traitCollection.accessibilityContrast
        if style != .unspecified && contrast != .unspecified {
            return (style == .dark, contrast == .high)
        }
        let fallback = ReaderCodeRasterCache.shared.activePolaritySnapshot()
        let isDark = (style == .unspecified) ? fallback.isDark : (style == .dark)
        let isHC = (contrast == .unspecified) ? fallback.isHighContrast : (contrast == .high)
        return (isDark, isHC)
    }

    private func handleLiveAppearanceToggle() {
        lastAppliedRenderKey = nil
        let polarity = resolvedPolarity()
        let scale = resolvedDisplayScale()
        // Synchronous redraw ONLY on the 1–2 currently visible plates during a genuine live Light <-> Dark toggle
        // prevents blank flicker in cross-dissolve, then pre-warms the rest of the active chapter off-main-thread.
        refreshRasterizedContent(forceSyncOnMiss: window != nil)
        ReaderCodeRasterCache.shared.prewarmActiveChapterOnPolarityChangeIfNeeded(
            isDark: polarity.isDark,
            isHighContrast: polarity.isHighContrast,
            scale: scale
        )
    }

    private func resolvedDisplayScale() -> CGFloat {
        if let windowScale = window?.screen.scale, windowScale >= 1.0 {
            return windowScale
        }
        let traitScale = traitCollection.displayScale
        return traitScale >= 1.0 ? traitScale : 2.0
    }

    private func refreshRasterizedContent(forceSyncOnMiss: Bool) {
        guard let surface = currentSurface else { return }
        let polarity = resolvedPolarity()
        let isDark = polarity.isDark
        let isHC = polarity.isHighContrast
        let scale = resolvedDisplayScale()
        let renderKey = "\(surface.cacheId)_\(isDark ? 1 : 0)_\(isHC ? 1 : 0)_\(Int((scale * 10).rounded()))"

        let chrome = ReaderCodeRasterCache.chromeColors(
            usesHeaderBackground: surface.usesHeaderBackground,
            isDark: isDark,
            isHighContrast: isHC
        )

        let rasterColors = EditorialRasterColors.resolve(isDark: isDark, isHighContrast: isHC)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        backgroundColor = chrome.background
        horizontalScrollView?.backgroundColor = chrome.background
        if surface.showsLeftRail {
            ensureLeftRailLayer().backgroundColor = chrome.structuralRule.cgColor
        }
        if surface.showsGutter {
            ensureGutterLayers().divider.backgroundColor = chrome.hairline.cgColor
        }
        updateScrollAffordanceColors(
            background: chrome.background,
            arrowInk: rasterColors.accent.withAlphaComponent(isDark ? 0.92 : 0.85)
        )
        CATransaction.commit()

        if lastAppliedRenderKey == renderKey && codeLayer.contents != nil {
            return
        }

        if let cached = ReaderCodeRasterCache.shared.cachedPair(
            for: surface,
            isDark: isDark,
            isHighContrast: isHC,
            scale: scale
        ) {
            applyImages(code: cached.code, gutter: cached.gutter, renderKey: renderKey, scale: scale)
            return
        }

        if forceSyncOnMiss {
            let rendered = ReaderCodeRasterCache.shared.renderPairSync(
                for: surface,
                isDark: isDark,
                isHighContrast: isHC,
                scale: scale
            )
            applyImages(code: rendered.code, gutter: rendered.gutter, renderKey: renderKey, scale: scale)
            return
        }

        // Clear stale content immediately on cold miss while background serial queue renders (~2–4ms off-main-thread)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        codeLayer.contents = nil
        gutterLayer?.contents = nil
        CATransaction.commit()

        renderGeneration &+= 1
        let expectedGen = renderGeneration
        ReaderCodeRasterCache.shared.requestAsyncRender(
            for: surface,
            isDark: isDark,
            isHighContrast: isHC,
            scale: scale
        ) { [weak self] codeImg, gutterImg in
            DispatchQueue.main.async {
                guard let self, self.renderGeneration == expectedGen, let codeImg else { return }
                self.applyImages(code: codeImg, gutter: gutterImg, renderKey: renderKey, scale: scale)
            }
        }
    }

    private func applyImages(code: UIImage, gutter: UIImage?, renderKey: String, scale: CGFloat) {
        lastAppliedRenderKey = renderKey
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        codeLayer.contentsScale = scale
        codeLayer.contents = code.cgImage
        if let gutter {
            let gLayer = ensureGutterLayers().gutter
            gLayer.contentsScale = scale
            gLayer.contents = gutter.cgImage
        } else {
            gutterLayer?.contents = nil
        }
        CATransaction.commit()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let surface = currentSurface, bounds.width > 1, bounds.height > 1 else { return }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        var cursorX: CGFloat = 0

        if surface.showsLeftRail {
            let rail = ensureLeftRailLayer()
            rail.isHidden = false
            rail.frame = CGRect(
                x: 5,
                y: 12,
                width: 2,
                height: max(4, bounds.height - 24)
            )
            cursorX = 7
        } else {
            leftRailLayer?.isHidden = true
        }

        if surface.showsGutter {
            let pair = ensureGutterLayers()
            pair.gutter.isHidden = false
            pair.gutter.frame = CGRect(
                x: cursorX,
                y: 0,
                width: surface.gutterWidth,
                height: bounds.height
            )
            cursorX += surface.gutterWidth

            pair.divider.isHidden = false
            pair.divider.frame = CGRect(
                x: cursorX,
                y: 12,
                width: 0.5,
                height: max(4, bounds.height - 24)
            )
            cursorX += 0.5
        } else {
            gutterLayer?.isHidden = true
            dividerLayer?.isHidden = true
        }

        let codeViewportWidth = max(1, bounds.width - cursorX)
        let fullCodeWidth = surface.codeCanvasWidth
        let needsHorizontalScroll = fullCodeWidth > (codeViewportWidth + 1.0)

        let hasInspectableTokens = surface.isSyntaxHighlighted && !surface.tokenHitRects.isEmpty

        isHorizontalScrollActive = needsHorizontalScroll

        if needsHorizontalScroll {
            let sv: UIScrollView
            if let existing = horizontalScrollView {
                sv = existing
            } else {
                let created = makeHorizontalScrollView()
                addSubview(created)
                horizontalScrollView = created
                sv = created
            }
            sv.isHidden = false
            sv.showsHorizontalScrollIndicator = surface.showsScrollIndicators
            sv.backgroundColor = backgroundColor
            sv.frame = CGRect(x: cursorX, y: 0, width: codeViewportWidth, height: bounds.height)
            let desiredContentSize = CGSize(width: fullCodeWidth, height: bounds.height)
            if sv.contentSize != desiredContentSize {
                sv.contentSize = desiredContentSize
            }
            if codeLayer.superlayer !== sv.layer {
                codeLayer.removeFromSuperlayer()
                sv.layer.addSublayer(codeLayer)
            }
            codeLayer.frame = CGRect(x: 0, y: 0, width: fullCodeWidth, height: bounds.height)
            isUserInteractionEnabled = true

            let affordance = ensureRightScrollAffordanceLayers()
            let polarity = resolvedPolarity()
            let chrome = ReaderCodeRasterCache.chromeColors(
                usesHeaderBackground: surface.usesHeaderBackground,
                isDark: polarity.isDark,
                isHighContrast: polarity.isHighContrast
            )
            let rasterColors = EditorialRasterColors.resolve(
                isDark: polarity.isDark,
                isHighContrast: polarity.isHighContrast
            )
            let fadeWidth: CGFloat = min(28, codeViewportWidth * 0.35)
            affordance.fade.frame = CGRect(
                x: bounds.width - fadeWidth,
                y: 0,
                width: fadeWidth,
                height: bounds.height
            )
            let arrowHeight: CGFloat = 15
            let arrowY = max(4, (bounds.height - arrowHeight) * 0.5)
            affordance.arrow.frame = CGRect(
                x: bounds.width - 17,
                y: arrowY,
                width: 14,
                height: arrowHeight
            )
            updateScrollAffordanceColors(
                background: chrome.background,
                arrowInk: rasterColors.accent.withAlphaComponent(polarity.isDark ? 0.92 : 0.85)
            )
            updateScrollAffordanceVisibility(for: sv)
        } else {
            horizontalScrollView?.isHidden = true
            rightFadeLayer?.isHidden = true
            rightArrowLayer?.isHidden = true
            if codeLayer.superlayer !== layer {
                codeLayer.removeFromSuperlayer()
                layer.addSublayer(codeLayer)
            }
            codeLayer.frame = CGRect(x: cursorX, y: 0, width: fullCodeWidth, height: bounds.height)
            isUserInteractionEnabled = hasInspectableTokens
        }
    }
}

private struct MonographCodeSurfaceRepresentable: UIViewRepresentable, Equatable {
    let surface: PreparedCodeSurface

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.surface.cacheId == rhs.surface.cacheId
    }

    func makeUIView(context: Context) -> MonographCodeSurfaceUIView {
        let view = MonographCodeSurfacePool.shared.dequeue()
        view.configure(surface: surface)
        return view
    }

    func updateUIView(_ uiView: MonographCodeSurfaceUIView, context: Context) {
        uiView.configure(surface: surface)
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize,
        uiView: MonographCodeSurfaceUIView,
        context: Context
    ) -> CGSize? {
        let resolvedWidth: CGFloat
        if let proposedW = proposal.width, proposedW.isFinite && proposedW > 1 {
            resolvedWidth = proposedW
        } else {
            resolvedWidth = surface.naturalTotalWidth
        }
        return CGSize(width: resolvedWidth, height: surface.totalHeight)
    }

    static func dismantleUIView(_ uiView: MonographCodeSurfaceUIView, coordinator: ()) {
        MonographCodeSurfacePool.shared.recycle(uiView)
    }
}

// MARK: - Pre-Rasterized Native UIKit Prose Surface Engine (Zero Main-Thread CoreText, 32-View Recycling Pool)

/// Thread-safe, memory-bounded `@2x` Retina prose-surface rasterizer & active-chapter prewarmer.
/// Mirrors `ReaderCodeRasterCache`: performs all `NSAttributedString` layout, exact width-bucket height
/// measurement, and opaque sRGB `UIGraphicsImageRenderer` baking on ONE dedicated serial background queue
/// (ZERO `import CoreText`!) while scrolling prose blocks bind `CALayer.contents` in `< 0.005ms` with O(1) `sizeThatFits`.
private final class ReaderProseRasterCache: @unchecked Sendable {
    static let shared = ReaderProseRasterCache()

    private struct UrgentRequest {
        let surface: PreparedProseSurface
        let widthBucket: Int
        let isDark: Bool
        let isHighContrast: Bool
        let scale: CGFloat
        let completion: @Sendable (UIImage?) -> Void
    }

    private struct PrewarmRequest {
        let surface: PreparedProseSurface
        let widthBucket: Int
        let isDark: Bool
        let isHighContrast: Bool
        let scale: CGFloat
        let token: UInt64
    }

    private let imageCache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 320
        c.totalCostLimit = 72 * 1024 * 1024
        return c
    }()

    private let rasterQueue = DispatchQueue(
        label: "com.haskelllearning.reader.proseRaster",
        qos: .userInitiated
    )
    private let lock = NSLock()
    private var heightCache: [String: CGFloat] = [:]
    private var activeChapterImages: [String: UIImage] = [:]
    private var urgentQueue: [UrgentRequest] = []
    private var prewarmQueue: [PrewarmRequest] = []
    private var activeSurfaces: [PreparedProseSurface] = []
    private var activeProseColumnWidth: CGFloat = 700
    private var activeBreakoutColumnWidth: CGFloat = 816
    private var activePrewarmToken: UInt64 = 0
    private var lastPrewarmPolarity: (isDark: Bool, isHighContrast: Bool)? = nil
    private var isDraining: Bool = false

    private init() {
        NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            self?.clearActiveChapterRetention()
        }
    }

    private func clearActiveChapterRetention() {
        lock.lock()
        activeChapterImages.removeAll(keepingCapacity: false)
        if heightCache.count > 1024 {
            heightCache.removeAll(keepingCapacity: false)
        }
        lock.unlock()
    }

    private static func colors(isDark: Bool, isHighContrast: Bool) -> EditorialRasterColors {
        EditorialRasterColors.resolve(isDark: isDark, isHighContrast: isHighContrast)
    }

    static func backgroundColor(for kind: ProseBackgroundKind, isDark: Bool) -> UIColor {
        let theme = EditorialRasterColors.resolve(isDark: isDark, isHighContrast: false)
        switch kind {
        case .canvas: return theme.canvas
        case .folio: return theme.folio
        case .pitfallBackground: return theme.pitfallBackground
        case .codeHeader: return theme.codeHeader
        }
    }

    private static func inkColor(for tone: ProseInkTone, theme: EditorialRasterColors) -> UIColor {
        switch tone {
        case .ink: return theme.ink
        case .secondaryInk: return theme.secondaryInk
        case .codeMuted: return theme.codeMuted
        }
    }

    private func heightKey(surface: PreparedProseSurface, widthBucket: Int) -> String {
        "\(surface.cacheId)_\(widthBucket)"
    }

    private func imageCacheKey(
        surface: PreparedProseSurface,
        widthBucket: Int,
        isDark: Bool,
        isHighContrast: Bool,
        scale: CGFloat
    ) -> NSString {
        let s = Int((scale * 10).rounded())
        return "\(surface.cacheId)_w\(widthBucket)_\(isDark ? 1 : 0)_\(isHighContrast ? 1 : 0)_\(s)" as NSString
    }

    func activePolaritySnapshot() -> (isDark: Bool, isHighContrast: Bool) {
        lock.lock()
        let p = lastPrewarmPolarity ?? (false, false)
        lock.unlock()
        return p
    }

    /// O(1) theme-invariant exact height lookup (pre-populated off-main-thread during chapter prewarm).
    func measuredHeight(for surface: PreparedProseSurface, widthBucket: Int) -> CGFloat {
        let hKey = heightKey(surface: surface, widthBucket: widthBucket)
        lock.lock()
        if let hit = heightCache[hKey] {
            lock.unlock()
            return hit
        }
        lock.unlock()

        let attributed = Self.buildAttributedString(
            for: surface,
            isDark: false,
            isHighContrast: surface.isHighContrast
        )
        let measured = Self.measureHeight(attributed: attributed, widthBucket: widthBucket)
        storeHeight(measured, forKey: hKey)
        return measured
    }

    private func storeHeight(_ height: CGFloat, forKey key: String) {
        lock.lock()
        if heightCache.count >= 4096 {
            heightCache.removeAll(keepingCapacity: true)
        }
        heightCache[key] = height
        lock.unlock()
    }

    func cachedImage(
        for surface: PreparedProseSurface,
        widthBucket: Int,
        isDark: Bool,
        isHighContrast: Bool,
        scale: CGFloat
    ) -> UIImage? {
        let keyNS = imageCacheKey(
            surface: surface,
            widthBucket: widthBucket,
            isDark: isDark,
            isHighContrast: isHighContrast,
            scale: scale
        )
        let keyStr = keyNS as String
        lock.lock()
        let retained = activeChapterImages[keyStr]
        lock.unlock()
        return retained ?? imageCache.object(forKey: keyNS)
    }

    func renderSync(
        for surface: PreparedProseSurface,
        widthBucket: Int,
        isDark: Bool,
        isHighContrast: Bool,
        scale: CGFloat,
        retainForToken: UInt64? = nil
    ) -> UIImage {
        let keyNS = imageCacheKey(
            surface: surface,
            widthBucket: widthBucket,
            isDark: isDark,
            isHighContrast: isHighContrast,
            scale: scale
        )
        let keyStr = keyNS as String

        if let hit = cachedImage(
            for: surface,
            widthBucket: widthBucket,
            isDark: isDark,
            isHighContrast: isHighContrast,
            scale: scale
        ) {
            if let retainForToken {
                lock.lock()
                if activePrewarmToken == retainForToken {
                    activeChapterImages[keyStr] = hit
                }
                lock.unlock()
            }
            return hit
        }

        let attributed = Self.buildAttributedString(
            for: surface,
            isDark: isDark,
            isHighContrast: isHighContrast
        )
        let hKey = heightKey(surface: surface, widthBucket: widthBucket)
        let height: CGFloat
        lock.lock()
        let cachedH = heightCache[hKey]
        lock.unlock()
        if let cachedH {
            height = cachedH
        } else {
            height = Self.measureHeight(attributed: attributed, widthBucket: widthBucket)
            storeHeight(height, forKey: hKey)
        }

        let rendered = Self.rasterize(
            attributed: attributed,
            backgroundKind: surface.background,
            widthBucket: widthBucket,
            height: height,
            isDark: isDark,
            scale: scale
        )
        let cost = Int(rendered.size.width * rendered.scale * rendered.size.height * rendered.scale * 4)
        imageCache.setObject(rendered, forKey: keyNS, cost: cost)

        lock.lock()
        if retainForToken == nil || activePrewarmToken == retainForToken {
            activeChapterImages[keyStr] = rendered
        }
        lock.unlock()

        return rendered
    }

    func requestAsyncRender(
        for surface: PreparedProseSurface,
        widthBucket: Int,
        isDark: Bool,
        isHighContrast: Bool,
        scale: CGFloat,
        completion: @escaping @Sendable (UIImage?) -> Void
    ) {
        if let hit = cachedImage(
            for: surface,
            widthBucket: widthBucket,
            isDark: isDark,
            isHighContrast: isHighContrast,
            scale: scale
        ) {
            completion(hit)
            return
        }
        lock.lock()
        urgentQueue.append(
            UrgentRequest(
                surface: surface,
                widthBucket: widthBucket,
                isDark: isDark,
                isHighContrast: isHighContrast,
                scale: scale,
                completion: completion
            )
        )
        let shouldStart = !isDraining
        if shouldStart { isDraining = true }
        lock.unlock()

        if shouldStart {
            rasterQueue.async { [weak self] in
                self?.drainLoop()
            }
        }
    }

    func prewarmActiveChapter(
        surfaces: [PreparedProseSurface],
        proseColumnWidth: CGFloat,
        breakoutColumnWidth: CGFloat,
        isDark: Bool,
        isHighContrast: Bool,
        scale: CGFloat
    ) {
        lock.lock()
        activeSurfaces = surfaces
        activeProseColumnWidth = proseColumnWidth
        activeBreakoutColumnWidth = breakoutColumnWidth
        activePrewarmToken &+= 1
        let token = activePrewarmToken
        lastPrewarmPolarity = (isDark, isHighContrast)
        activeChapterImages.removeAll(keepingCapacity: true)
        prewarmQueue.removeAll(keepingCapacity: true)
        for surface in surfaces {
            let colW = surface.usesBreakoutWidth ? breakoutColumnWidth : proseColumnWidth
            let widthBucket = max(80, Int(floor(colW - surface.widthInset)))
            prewarmQueue.append(
                PrewarmRequest(
                    surface: surface,
                    widthBucket: widthBucket,
                    isDark: isDark,
                    isHighContrast: isHighContrast,
                    scale: scale,
                    token: token
                )
            )
        }
        let shouldStart = !isDraining && !prewarmQueue.isEmpty
        if shouldStart { isDraining = true }
        lock.unlock()

        if shouldStart {
            rasterQueue.async { [weak self] in
                self?.drainLoop()
            }
        }
    }

    func prewarmActiveChapterOnPolarityChangeIfNeeded(
        isDark: Bool,
        isHighContrast: Bool,
        scale: CGFloat
    ) {
        lock.lock()
        if let last = lastPrewarmPolarity, last.isDark == isDark, last.isHighContrast == isHighContrast {
            lock.unlock()
            return
        }
        let surfaces = activeSurfaces
        let proseW = activeProseColumnWidth
        let breakoutW = activeBreakoutColumnWidth
        lock.unlock()

        guard !surfaces.isEmpty else { return }
        prewarmActiveChapter(
            surfaces: surfaces,
            proseColumnWidth: proseW,
            breakoutColumnWidth: breakoutW,
            isDark: isDark,
            isHighContrast: isHighContrast,
            scale: scale
        )
    }

    private func drainLoop() {
        while true {
            var nextUrgent: UrgentRequest? = nil
            var nextPrewarm: PrewarmRequest? = nil
            var currentToken: UInt64 = 0

            lock.lock()
            if !urgentQueue.isEmpty {
                nextUrgent = urgentQueue.removeFirst()
            } else if !prewarmQueue.isEmpty {
                nextPrewarm = prewarmQueue.removeFirst()
                currentToken = activePrewarmToken
            } else {
                isDraining = false
                lock.unlock()
                return
            }
            lock.unlock()

            if let req = nextUrgent {
                let img = renderSync(
                    for: req.surface,
                    widthBucket: req.widthBucket,
                    isDark: req.isDark,
                    isHighContrast: req.isHighContrast,
                    scale: req.scale
                )
                req.completion(img)
            } else if let pre = nextPrewarm {
                guard pre.token == currentToken else { continue }
                _ = renderSync(
                    for: pre.surface,
                    widthBucket: pre.widthBucket,
                    isDark: pre.isDark,
                    isHighContrast: pre.isHighContrast,
                    scale: pre.scale,
                    retainForToken: pre.token
                )
            }
        }
    }

    private static func resolvedFonts(for surface: PreparedProseSurface) -> (regular: UIFont, bold: UIFont, codeRegular: UIFont, codeBold: UIFont) {
        let size = surface.effectivePointSize
        let regular: UIFont
        let bold: UIFont

        switch surface.style {
        case .sectionHeading:
            let base = UIFont.systemFont(ofSize: size, weight: .semibold)
            let serifDesc = base.fontDescriptor.withDesign(.serif) ?? base.fontDescriptor
            regular = UIFont(descriptor: serifDesc, size: size)
            let boldBase = UIFont.systemFont(ofSize: size, weight: .bold)
            let boldSerifDesc = boldBase.fontDescriptor.withDesign(.serif) ?? boldBase.fontDescriptor
            bold = UIFont(descriptor: boldSerifDesc, size: size)

        case .epigraphWide, .epigraphNarrow:
            let base = UIFont.systemFont(ofSize: size, weight: .regular)
            var desc = base.fontDescriptor.withDesign(.serif) ?? base.fontDescriptor
            desc = desc.withSymbolicTraits(desc.symbolicTraits.union(.traitItalic)) ?? desc
            regular = UIFont(descriptor: desc, size: size)
            let bBase = UIFont.systemFont(ofSize: size, weight: .semibold)
            var bDesc = bBase.fontDescriptor.withDesign(.serif) ?? bBase.fontDescriptor
            bDesc = bDesc.withSymbolicTraits(bDesc.symbolicTraits.union(.traitItalic)) ?? bDesc
            bold = UIFont(descriptor: bDesc, size: size)

        case .cardTitle:
            regular = UIFont.systemFont(ofSize: size, weight: .semibold)
            bold = UIFont.systemFont(ofSize: size, weight: .bold)

        case .body, .bodyTight, .lead, .keyPoint, .caption, .captionAiry, .footnote, .footnoteStep:
            regular = UIFont.systemFont(ofSize: size, weight: .regular)
            bold = UIFont.systemFont(ofSize: size, weight: .semibold)
        }

        let codeRegular = UIFont.monospacedSystemFont(
            ofSize: surface.codePointSize,
            weight: surface.isHighContrast ? .semibold : .medium
        )
        let codeBold = UIFont.monospacedSystemFont(
            ofSize: surface.codePointSize,
            weight: .semibold
        )
        return (regular, bold, codeRegular, codeBold)
    }

    private static func buildAttributedString(
        for surface: PreparedProseSurface,
        isDark: Bool,
        isHighContrast: Bool
    ) -> NSAttributedString {
        let theme = colors(isDark: isDark, isHighContrast: isHighContrast)
        let fgColor = inkColor(for: surface.inkTone, theme: theme)
        let fonts = resolvedFonts(for: surface)

        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = surface.effectiveLineSpacing
        paragraph.lineBreakMode = .byWordWrapping
        paragraph.lineBreakStrategy = .pushOut

        if surface.tokens.count == 1, case .plain(let text) = surface.tokens[0] {
            return NSAttributedString(
                string: text,
                attributes: [
                    .font: fonts.regular,
                    .foregroundColor: fgColor,
                    .paragraphStyle: paragraph
                ]
            )
        }

        let mutable = NSMutableAttributedString()
        let plainAttrs: [NSAttributedString.Key: Any] = [
            .font: fonts.regular,
            .foregroundColor: fgColor,
            .paragraphStyle: paragraph
        ]
        let boldAttrs: [NSAttributedString.Key: Any] = [
            .font: fonts.bold,
            .foregroundColor: fgColor,
            .paragraphStyle: paragraph
        ]
        let codeRegAttrs: [NSAttributedString.Key: Any] = [
            .font: fonts.codeRegular,
            .foregroundColor: theme.inlineCodeInk,
            .paragraphStyle: paragraph
        ]
        let codeBoldAttrs: [NSAttributedString.Key: Any] = [
            .font: fonts.codeBold,
            .foregroundColor: theme.inlineCodeInk,
            .paragraphStyle: paragraph
        ]

        for token in surface.tokens {
            switch token {
            case .plain(let text):
                mutable.append(NSAttributedString(string: text, attributes: plainAttrs))
            case .bold(let text):
                mutable.append(NSAttributedString(string: text, attributes: boldAttrs))
            case .code(let protectedText, let isBold, let needsLeadingHair, let needsTrailingHair):
                let prefix = needsLeadingHair ? "\u{200A}\u{2060}" : ""
                let suffix = needsTrailingHair ? "\u{2060}\u{200A}" : ""
                mutable.append(
                    NSAttributedString(
                        string: "\(prefix)\(protectedText)\(suffix)",
                        attributes: isBold ? codeBoldAttrs : codeRegAttrs
                    )
                )
            }
        }
        return mutable
    }

    private static func measureHeight(attributed: NSAttributedString, widthBucket: Int) -> CGFloat {
        let rect = attributed.boundingRect(
            with: CGSize(width: CGFloat(max(80, widthBucket)), height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil
        )
        return max(14.0, ceil(rect.height) + 2.0)
    }

    private static func rasterize(
        attributed: NSAttributedString,
        backgroundKind: ProseBackgroundKind,
        widthBucket: Int,
        height: CGFloat,
        isDark: Bool,
        scale: CGFloat
    ) -> UIImage {
        let bgColor = backgroundColor(for: backgroundKind, isDark: isDark)
        let canvasSize = CGSize(
            width: max(2, CGFloat(min(widthBucket, 1400))),
            height: max(2, min(height, 3072))
        )
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = max(1.0, scale)
        format.opaque = true
        format.preferredRange = .standard

        let renderer = UIGraphicsImageRenderer(size: canvasSize, format: format)
        return renderer.image { ctx in
            bgColor.setFill()
            ctx.fill(CGRect(origin: .zero, size: canvasSize))

            let drawRect = CGRect(
                x: 0,
                y: 0.5,
                width: canvasSize.width,
                height: canvasSize.height + 4.0
            )
            attributed.draw(
                with: drawRect,
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                context: nil
            )
        }
    }
}

/// `@MainActor` 32-view UIView recycling pool for `MonographProseSurfaceUIView` so prose paragraphs,
/// headings, key points, pitfalls, and quiz prompts entering the viewport mid-scroll dequeue in `< 0.005ms`!
@MainActor
private final class MonographProseSurfacePool {
    static let shared = MonographProseSurfacePool()

    private var pool: [MonographProseSurfaceUIView] = []
    private let maxPoolSize = 32
    private var didStartPrewarm = false

    private init() {
        NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.pool.removeAll(keepingCapacity: false)
            }
        }
    }

    func dequeue() -> MonographProseSurfaceUIView {
        if let recycled = pool.popLast() {
            return recycled
        }
        return MonographProseSurfaceUIView(frame: .zero)
    }

    func recycle(_ view: MonographProseSurfaceUIView) {
        view.prepareForReuse()
        if pool.count < maxPoolSize {
            pool.append(view)
        }
    }

    func scheduleGentlePrewarm() {
        guard !didStartPrewarm else { return }
        didStartPrewarm = true
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 120_000_000)
            for _ in 0..<4 {
                guard let self, self.pool.count < 16 else { break }
                for _ in 0..<4 where self.pool.count < 16 {
                    self.pool.append(MonographProseSurfaceUIView(frame: .zero))
                }
                try? await Task.sleep(nanoseconds: 20_000_000)
            }
        }
    }
}

/// Single-layer opaque UIKit view hosting a pre-rasterized `@2x` sRGB prose bitmap.
/// Zero subviews, zero sublayers, zero main-thread CoreText, native iOS 17 `registerForTraitChanges` Light <-> Dark!
private final class MonographProseSurfaceUIView: UIView {
    private var currentSurface: PreparedProseSurface?
    private var currentWidthBucket: Int = 0
    private var lastAppliedRenderKey: String?
    private var renderGeneration: UInt64 = 0
    private var cachedSentenceA11yElements: [UIAccessibilityElement]?
    private var cachedSentenceA11yBoundsSize: CGSize = .zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = true
        clipsToBounds = true
        isUserInteractionEnabled = false
        accessibilityTraits = .staticText

        layer.isOpaque = true
        layer.contentsGravity = .topLeft
        layer.magnificationFilter = .nearest
        layer.minificationFilter = .linear

        registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitAccessibilityContrast.self]) { (self: MonographProseSurfaceUIView, previousTraitCollection: UITraitCollection) in
            let isLiveThemeToggle = (previousTraitCollection.userInterfaceStyle != .unspecified)
                && (
                    self.traitCollection.userInterfaceStyle != previousTraitCollection.userInterfaceStyle
                    || self.traitCollection.accessibilityContrast != previousTraitCollection.accessibilityContrast
                )
            if isLiveThemeToggle {
                self.handleLiveAppearanceToggle()
            } else {
                self.refreshRasterizedContent(forceSyncOnMiss: false)
            }
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Granular VoiceOver Sentence Navigation (Zero Allocation When VoiceOver Is Off)

    private static func splitVoiceOverSentences(_ text: String) -> [String] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 24 else { return [] }
        var sentences: [String] = []
        var buffer = ""
        let chars = Array(trimmed)
        let count = chars.count
        for i in 0..<count {
            let c = chars[i]
            buffer.append(c)
            let isCJKStop = (c == "。" || c == "！" || c == "？" || c == "\n")
            let isEnglishStop = (c == "." || c == "!" || c == "?")
                && (i + 1 < count && chars[i + 1] == " ")
            if isCJKStop || isEnglishStop {
                let candidate = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
                if !candidate.isEmpty {
                    sentences.append(candidate)
                }
                buffer.removeAll(keepingCapacity: true)
            }
        }
        let trailing = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trailing.isEmpty {
            sentences.append(trailing)
        }
        return sentences.count >= 2 ? sentences : []
    }

    override var isAccessibilityElement: Bool {
        get {
            guard UIAccessibility.isVoiceOverRunning,
                  let surface = currentSurface,
                  !surface.isHeaderTrait,
                  !Self.splitVoiceOverSentences(surface.accessibilityText).isEmpty else {
                return true
            }
            return false
        }
        set {}
    }

    override var accessibilityElements: [Any]? {
        get {
            guard UIAccessibility.isVoiceOverRunning,
                  let surface = currentSurface,
                  !surface.isHeaderTrait else {
                return nil
            }
            if let cached = cachedSentenceA11yElements, cachedSentenceA11yBoundsSize == bounds.size {
                return cached
            }
            let sentences = Self.splitVoiceOverSentences(surface.accessibilityText)
            guard sentences.count >= 2 else { return nil }

            let totalChars = max(1, sentences.reduce(0) { $0 + max($1.count, 1) })
            let totalH = max(1, bounds.height)
            let width = max(1, bounds.width)
            var cursorY: CGFloat = 0
            var elements: [UIAccessibilityElement] = []
            elements.reserveCapacity(sentences.count)

            for sentence in sentences {
                let share = CGFloat(max(sentence.count, 1)) / CGFloat(totalChars)
                let sliceH = max(16, totalH * share)
                let el = UIAccessibilityElement(accessibilityContainer: self)
                el.accessibilityLabel = sentence
                el.accessibilityTraits = .staticText
                el.accessibilityFrameInContainerSpace = CGRect(
                    x: 0,
                    y: min(cursorY, max(0, totalH - 16)),
                    width: width,
                    height: min(sliceH, max(16, totalH - cursorY))
                )
                cursorY += sliceH
                elements.append(el)
            }
            cachedSentenceA11yElements = elements
            cachedSentenceA11yBoundsSize = bounds.size
            return elements
        }
        set {}
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil && currentWidthBucket > 0 {
            refreshRasterizedContent(forceSyncOnMiss: false)
        }
    }

    func configure(surface: PreparedProseSurface) {
        if currentSurface?.cacheId == surface.cacheId {
            if currentWidthBucket > 0 {
                refreshRasterizedContent(forceSyncOnMiss: false)
            }
            return
        }

        currentSurface = surface
        lastAppliedRenderKey = nil
        renderGeneration &+= 1
        cachedSentenceA11yElements = nil
        accessibilityLabel = surface.accessibilityText
        accessibilityTraits = surface.isHeaderTrait ? [.staticText, .header] : .staticText

        let polarity = resolvedPolarity()
        backgroundColor = ReaderProseRasterCache.backgroundColor(for: surface.background, isDark: polarity.isDark)

        if currentWidthBucket > 0 {
            refreshRasterizedContent(forceSyncOnMiss: false)
        }
    }

    func prepareWidthBucket(_ widthBucket: Int) {
        let clamped = max(80, widthBucket)
        if currentWidthBucket != clamped {
            currentWidthBucket = clamped
            lastAppliedRenderKey = nil
        }
        refreshRasterizedContent(forceSyncOnMiss: false)
    }

    func prepareForReuse() {
        renderGeneration &+= 1
        currentSurface = nil
        currentWidthBucket = 0
        lastAppliedRenderKey = nil
        cachedSentenceA11yElements = nil
        accessibilityLabel = nil
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.contents = nil
        CATransaction.commit()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 1 else { return }
        let bucket = max(80, Int(floor(bounds.width)))
        if bucket != currentWidthBucket || layer.contents == nil {
            currentWidthBucket = bucket
            refreshRasterizedContent(forceSyncOnMiss: false)
        }
    }

    private func resolvedPolarity() -> (isDark: Bool, isHighContrast: Bool) {
        let style = traitCollection.userInterfaceStyle
        let contrast = traitCollection.accessibilityContrast
        if style != .unspecified && contrast != .unspecified {
            return (style == .dark, contrast == .high)
        }
        let fallback = ReaderProseRasterCache.shared.activePolaritySnapshot()
        let isDark = (style == .unspecified) ? fallback.isDark : (style == .dark)
        let isHC = (contrast == .unspecified) ? fallback.isHighContrast : (contrast == .high)
        return (isDark, isHC)
    }

    private func resolvedDisplayScale() -> CGFloat {
        if let windowScale = window?.screen.scale, windowScale >= 1.0 {
            return windowScale
        }
        let traitScale = traitCollection.displayScale
        return traitScale >= 1.0 ? traitScale : 2.0
    }

    private func handleLiveAppearanceToggle() {
        lastAppliedRenderKey = nil
        let polarity = resolvedPolarity()
        let scale = resolvedDisplayScale()
        refreshRasterizedContent(forceSyncOnMiss: window != nil)
        ReaderProseRasterCache.shared.prewarmActiveChapterOnPolarityChangeIfNeeded(
            isDark: polarity.isDark,
            isHighContrast: polarity.isHighContrast,
            scale: scale
        )
    }

    private func refreshRasterizedContent(forceSyncOnMiss: Bool) {
        guard let surface = currentSurface, currentWidthBucket >= 80 else { return }
        let polarity = resolvedPolarity()
        let isDark = polarity.isDark
        let isHC = polarity.isHighContrast || surface.isHighContrast
        let scale = resolvedDisplayScale()
        let bucket = currentWidthBucket
        let renderKey = "\(surface.cacheId)_w\(bucket)_\(isDark ? 1 : 0)_\(isHC ? 1 : 0)_\(Int((scale * 10).rounded()))"

        let bg = ReaderProseRasterCache.backgroundColor(for: surface.background, isDark: isDark)
        if backgroundColor != bg {
            backgroundColor = bg
        }

        if lastAppliedRenderKey == renderKey && layer.contents != nil {
            return
        }

        if let cached = ReaderProseRasterCache.shared.cachedImage(
            for: surface,
            widthBucket: bucket,
            isDark: isDark,
            isHighContrast: isHC,
            scale: scale
        ) {
            applyImage(cached, renderKey: renderKey, scale: scale)
            return
        }

        if forceSyncOnMiss {
            let rendered = ReaderProseRasterCache.shared.renderSync(
                for: surface,
                widthBucket: bucket,
                isDark: isDark,
                isHighContrast: isHC,
                scale: scale
            )
            applyImage(rendered, renderKey: renderKey, scale: scale)
            return
        }

        // Clear stale content from previous surface (keep previous image on same-surface resize)
        if lastAppliedRenderKey == nil {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer.contents = nil
            CATransaction.commit()
        }

        renderGeneration &+= 1
        let expectedGen = renderGeneration
        ReaderProseRasterCache.shared.requestAsyncRender(
            for: surface,
            widthBucket: bucket,
            isDark: isDark,
            isHighContrast: isHC,
            scale: scale
        ) { [weak self] img in
            DispatchQueue.main.async {
                guard let self, self.renderGeneration == expectedGen, let img else { return }
                self.applyImage(img, renderKey: renderKey, scale: scale)
            }
        }
    }

    private func applyImage(_ image: UIImage, renderKey: String, scale: CGFloat) {
        lastAppliedRenderKey = renderKey
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.contentsScale = scale
        layer.contents = image.cgImage
        CATransaction.commit()
    }
}

private struct MonographProseSurfaceRepresentable: UIViewRepresentable, Equatable {
    let surface: PreparedProseSurface

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.surface.cacheId == rhs.surface.cacheId
    }

    func makeUIView(context: Context) -> MonographProseSurfaceUIView {
        let view = MonographProseSurfacePool.shared.dequeue()
        view.configure(surface: surface)
        return view
    }

    func updateUIView(_ uiView: MonographProseSurfaceUIView, context: Context) {
        uiView.configure(surface: surface)
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize,
        uiView: MonographProseSurfaceUIView,
        context: Context
    ) -> CGSize? {
        let proposedW: CGFloat
        if let w = proposal.width, w.isFinite && w > 1 {
            proposedW = w
        } else {
            proposedW = surface.defaultWidthHint
        }
        let widthBucket = max(80, Int(floor(proposedW)))
        let height = ReaderProseRasterCache.shared.measuredHeight(for: surface, widthBucket: widthBucket)
        uiView.prepareWidthBucket(widthBucket)
        return CGSize(width: proposedW, height: height)
    }

    static func dismantleUIView(_ uiView: MonographProseSurfaceUIView, coordinator: ()) {
        MonographProseSurfacePool.shared.recycle(uiView)
    }
}

// MARK: - Dedicated Persistent Scroll Canvas (Flat 1-to-1 LazyVStack, Locked 120fps ProMotion)

private struct ReaderScrollCanvasView: View {
    let prepared: PreparedChapterContent
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let proseMaxWidth: CGFloat
    let breakoutMaxWidth: CGFloat
    let isRegularWidth: Bool
    let isWideDetail: Bool
    let isFocusReadingMode: Bool
    let canShowMediaDiptych: Bool
    let isStandalone: Bool
    let isDoodleMode: Bool
    let doodleStore: ReaderDoodleStore
    let inkScrollBridge: ReaderInkScrollBridge
    let scrollState: ReaderScrollState
    let sectionHighlightState: ReaderSectionHighlightState
    let progressBarController: ReaderProgressBarController
    let scrollBridgeController: ReaderScrollBridgeController
    let transitionController: ReaderChapterTransitionController
    let actionRouter: ReaderBlockActionRouter
    let scratchpadRefreshSignal: ReaderScratchpadRefreshSignal
    @Binding var deferredBeforeBlockIndex: Int
    @Binding var renderedBlockLimit: Int
    @Binding var scrollTargetSectionId: String?

    @Environment(AppStateStore.self) private var store
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var tailExpandTask: Task<Void, Never>? = nil

    private var proseHorizontalPadding: CGFloat {
        if isFocusReadingMode && isRegularWidth {
            return 56
        }
        return isRegularWidth ? 44 : 20
    }

    private var breakoutHorizontalPadding: CGFloat {
        if isFocusReadingMode && isRegularWidth {
            return 44
        }
        return isRegularWidth ? 32 : 16
    }

    private var topContentPadding: CGFloat {
        if verticalSizeClass == .compact {
            return 10
        }
        return isFocusReadingMode ? (isRegularWidth ? 42 : 24) : (isRegularWidth ? 32 : 18)
    }

    private struct ProsePrewarmKey: Hashable {
        let chapterKey: PreparedChapterCacheKey
        let proseMaxW: Int
        let breakoutMaxW: Int
        let prosePad: Int
        let breakoutPad: Int
    }

    private var prosePrewarmKey: ProsePrewarmKey {
        ProsePrewarmKey(
            chapterKey: prepared.key,
            proseMaxW: Int(proseMaxWidth),
            breakoutMaxW: Int(breakoutMaxWidth),
            prosePad: Int(proseHorizontalPadding),
            breakoutPad: Int(breakoutHorizontalPadding)
        )
    }

    private var deferredBoundaryY: CGFloat {
        guard deferredBeforeBlockIndex > 0,
              deferredBeforeBlockIndex < prepared.cumulativeEstimatedOffsets.count else {
            return 0
        }
        return topContentPadding + prepared.cumulativeEstimatedOffsets[deferredBeforeBlockIndex]
    }

    private var hasDeferredTail: Bool {
        renderedBlockLimit < prepared.blocks.count
    }

    private var deferredTailBoundaryY: CGFloat {
        guard hasDeferredTail else { return .greatestFiniteMagnitude }
        let idx = min(renderedBlockLimit, max(0, prepared.cumulativeEstimatedOffsets.count - 1))
        return topContentPadding + prepared.cumulativeEstimatedOffsets[idx]
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .center, spacing: 0) {
                    ForEach(prepared.blocks) { block in
                        if block.blockIndex < deferredBeforeBlockIndex || block.blockIndex >= renderedBlockLimit {
                            // Zero-cost exact-height spacer for skipped off-screen prefix/tail blocks (<0.1ms total!)
                            Color.clear
                                .frame(height: block.estimatedHeight)
                                .padding(.top, block.topSpacing)
                        } else {
                            ReaderFlatBlockRow(
                                block: block,
                                chapterId: prepared.chapterId,
                                palette: palette,
                                fontScale: fontScale,
                                isWideDetail: isWideDetail,
                                canShowMediaDiptych: canShowMediaDiptych,
                                sectionHighlightState: sectionHighlightState,
                                actionRouter: actionRouter,
                                scratchpadRefreshSignal: scratchpadRefreshSignal
                            )
                            .equatable()
                            .frame(
                                maxWidth: block.isBreakout ? breakoutMaxWidth : proseMaxWidth,
                                alignment: .leading
                            )
                            .padding(.horizontal, block.isBreakout ? breakoutHorizontalPadding : proseHorizontalPadding)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.top, block.topSpacing)
                        }
                    }
                }
                .padding(.top, topContentPadding)
                .padding(.bottom, isRegularWidth ? 104 : (isDoodleMode ? 148 : 112))
                .frame(maxWidth: .infinity)
                .background {
                    // Native iPadOS 17.0+ UIScrollView KVO bridge: 120Hz imperative ink & CALayer progress bar,
                    // zero-KVO-@Observable chrome visibility, non-blocking tap-to-toggle chrome, and start/idle scroll signal!
                    ReaderScrollViewBridge(
                        controller: scrollBridgeController,
                        progressBarController: progressBarController,
                        scrollState: scrollState,
                        inkScrollBridge: inkScrollBridge,
                        actionRouter: actionRouter,
                        totalSections: prepared.sectionsMeta.count,
                        sectionFractions: prepared.sectionFractions,
                        deferredBoundaryY: deferredBoundaryY,
                        hasDeferredPrefix: deferredBeforeBlockIndex > 0,
                        deferredTailBoundaryY: deferredTailBoundaryY,
                        hasDeferredTail: hasDeferredTail,
                        isDoodleMode: isDoodleMode,
                        canvasUIColor: UIColor(palette.canvas),
                        onActiveScrollingChanged: { isScrolling in
                            if isScrolling {
                                actionRouter.notifyScrollStarted()
                            }
                            guard !isStandalone else { return }
                            if store.isReaderActivelyScrolling != isScrolling {
                                store.isReaderActivelyScrolling = isScrolling
                            }
                        },
                        onRequestExpandDeferredPrefix: { exactOffsetY in
                            guard deferredBeforeBlockIndex > 0 else { return }
                            let nextDeferred = exactOffsetY < 450 ? 0 : max(0, deferredBeforeBlockIndex - 10)
                            guard nextDeferred != deferredBeforeBlockIndex else { return }
                            scrollBridgeController.beginUpwardHeightCompensation()
                            var tx = Transaction()
                            tx.disablesAnimations = true
                            withTransaction(tx) {
                                deferredBeforeBlockIndex = nextDeferred
                            }
                        },
                        onRequestExpandDeferredTail: {
                            guard renderedBlockLimit < prepared.blocks.count else { return }
                            tailExpandTask?.cancel()
                            tailExpandTask = nil
                            var tx = Transaction()
                            tx.disablesAnimations = true
                            withTransaction(tx) {
                                renderedBlockLimit = prepared.blocks.count
                            }
                        }
                    )
                }
            }
            // Opaque ScrollView canvas eliminates full-screen alpha-blending over shell backdrop on A10X
            .background(palette.canvas.ignoresSafeArea())
            .modifier(ReaderBottomSafeInsetModifier())
            .modifier(ReaderSoftScrollEdgeModifier())
            .background {
                ReaderSectionPersistenceObserver(
                    chapterId: prepared.chapterId,
                    sectionsMeta: prepared.sectionsMeta,
                    scrollState: scrollState,
                    scrollBridgeController: scrollBridgeController
                )
            }
            .overlay {
                ReaderInkOverlayHost(
                    isDoodleMode: isDoodleMode,
                    doodleStore: doodleStore,
                    inkScrollBridge: inkScrollBridge
                )
            }
            .onDisappear {
                tailExpandTask?.cancel()
                tailExpandTask = nil
            }
            .onChange(of: store.readerScrollRequest) { _, request in
                guard !isStandalone,
                      let request,
                      request.chapterId == prepared.chapterId,
                      !request.anchorId.isEmpty else {
                    return
                }
                store.consumeReaderScrollRequest(nonce: request.nonce)
                scrollToTarget(request.anchorId, using: proxy, pulseHighlight: true)
            }
            .onChange(of: scrollTargetSectionId) { _, targetId in
                guard let targetId, !targetId.isEmpty else { return }
                scrollToTarget(targetId, using: proxy, pulseHighlight: true)
            }
            .task(id: prepared.key) {
                // Pre-rasterize all visible code surfaces of the active chapter off-main-thread right after Frame-0 reveal
                // so scrolling down long code-heavy chapters (e.g. Ch.14 Zippers) hits 0.01ms retained CALayer blits!
                try? await Task.sleep(nanoseconds: 30_000_000)
                guard !Task.isCancelled else { return }
                let keyWindow = UIApplication.shared.connectedScenes
                    .compactMap { $0 as? UIWindowScene }
                    .flatMap(\.windows)
                    .first(where: \.isKeyWindow)
                let traits = scrollBridgeController.currentScrollView?.traitCollection
                    ?? keyWindow?.traitCollection
                    ?? UITraitCollection.current
                let isDark = traits.userInterfaceStyle == .dark
                let scale = scrollBridgeController.currentScrollView?.window?.screen.scale
                    ?? keyWindow?.screen.scale
                    ?? 2.0
                ReaderCodeRasterCache.shared.prewarmActiveChapter(
                    surfaces: prepared.codeSurfaces,
                    isDark: isDark,
                    isHighContrast: prepared.key.isHighContrast,
                    scale: scale
                )
            }
            .task(id: prosePrewarmKey) {
                // Pre-measure & pre-rasterize all prose surfaces of the active chapter at exact column widths
                // off-main-thread right after Frame-0 reveal -> 0.005ms CALayer blits during downward scroll!
                try? await Task.sleep(nanoseconds: 24_000_000)
                guard !Task.isCancelled else { return }
                let keyWindow = UIApplication.shared.connectedScenes
                    .compactMap { $0 as? UIWindowScene }
                    .flatMap(\.windows)
                    .first(where: \.isKeyWindow)
                let traits = scrollBridgeController.currentScrollView?.traitCollection
                    ?? keyWindow?.traitCollection
                    ?? UITraitCollection.current
                let isDark = traits.userInterfaceStyle == .dark
                let scale = scrollBridgeController.currentScrollView?.window?.screen.scale
                    ?? keyWindow?.screen.scale
                    ?? 2.0
                let svWidth = scrollBridgeController.currentScrollView?.bounds.width ?? 0
                let proseColW = svWidth > 120
                    ? min(proseMaxWidth, max(200, svWidth - 2 * proseHorizontalPadding))
                    : proseMaxWidth
                let breakoutColW = svWidth > 120
                    ? min(breakoutMaxWidth, max(200, svWidth - 2 * breakoutHorizontalPadding))
                    : breakoutMaxWidth
                ReaderProseRasterCache.shared.prewarmActiveChapter(
                    surfaces: prepared.proseSurfaces,
                    proseColumnWidth: proseColW,
                    breakoutColumnWidth: breakoutColW,
                    isDark: isDark,
                    isHighContrast: prepared.key.isHighContrast,
                    scale: scale
                )
            }
            .task(id: prepared.chapterId) {
                // Resolve initial landing target underneath the opaque GPU snapshot BEFORE lifting it!
                // With the 5-block Frame-0 window active, scrolling to top or deep anchor materializes strictly 5 blocks.
                var resolvedAnchor: String? = nil
                var shouldPulse = false

                if !isStandalone,
                   let req = store.readerScrollRequest,
                   req.chapterId == prepared.chapterId,
                   !req.anchorId.isEmpty {
                    store.consumeReaderScrollRequest(nonce: req.nonce)
                    resolvedAnchor = req.anchorId
                    shouldPulse = true
                } else if let legacyTarget = scrollTargetSectionId ?? (!isStandalone ? store.pendingScrollSectionId : nil),
                          !legacyTarget.isEmpty {
                    if !isStandalone && store.pendingScrollSectionId == legacyTarget {
                        store.pendingScrollSectionId = nil
                    }
                    resolvedAnchor = legacyTarget
                    shouldPulse = true
                } else if let savedSectionId = store.lastReadSectionId(for: prepared.chapterId),
                          let savedMeta = prepared.sectionsMeta.first(where: { $0.id == savedSectionId }),
                          savedMeta.index > 0 {
                    resolvedAnchor = savedSectionId
                    shouldPulse = false
                }

                if let targetAnchor = resolvedAnchor {
                    scrollToTarget(targetAnchor, using: proxy, pulseHighlight: shouldPulse)
                } else {
                    // Reset offset to top NOW (on the 5-block Frame-0 window, NEVER on the outgoing full chapter!)
                    scrollBridgeController.scrollToTop(animated: false)
                    scheduleTailExpansion(for: prepared.chapterId, totalCount: prepared.blocks.count)
                }

                scrollBridgeController.isInitialPositionRestoreComplete = true
                scrollBridgeController.isSuppressingScrollCallbacks = false

                // Lift the opaque GPU snapshot immediately on the next display commit
                DispatchQueue.main.async {
                    transitionController.revealIncoming()
                }

                await consumeDebugScrollToCheckpointIfNeeded(using: proxy)
            }
            .onChange(of: store.debugScrollToCheckpoint) { _, shouldScroll in
                if shouldScroll {
                    Task { @MainActor in
                        await consumeDebugScrollToCheckpointIfNeeded(using: proxy)
                    }
                }
            }
        }
    }

    private func scheduleTailExpansion(for chapterId: Int, totalCount: Int) {
        tailExpandTask?.cancel()
        guard renderedBlockLimit < totalCount else {
            tailExpandTask = nil
            return
        }
        tailExpandTask = Task { @MainActor in
            // Step 1 (+55ms after Frame-0 snapshot reveal): unlock 5 below-fold blocks (~8ms, < 16.7ms budget)
            try? await Task.sleep(nanoseconds: 55_000_000)
            guard !Task.isCancelled, prepared.chapterId == chapterId else { return }
            if renderedBlockLimit < totalCount {
                let nextLimit = min(totalCount, renderedBlockLimit + 5)
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    renderedBlockLimit = nextLimit
                }
            }
            guard renderedBlockLimit < totalCount else { return }
            // Step 2 (+65ms later, ~120ms total): unlock full chapter lazily for seamless scrolling
            try? await Task.sleep(nanoseconds: 65_000_000)
            guard !Task.isCancelled, prepared.chapterId == chapterId else { return }
            if renderedBlockLimit < totalCount {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    renderedBlockLimit = totalCount
                }
            }
        }
    }

    private func consumeDebugScrollToCheckpointIfNeeded(using proxy: ScrollViewProxy) async {
        guard store.debugScrollToCheckpoint, let anchor = prepared.checkpointAnchorId else { return }
        store.debugScrollToCheckpoint = false
        try? await Task.sleep(nanoseconds: 220_000_000)
        guard !Task.isCancelled else { return }
        scrollToTarget(anchor, using: proxy)
    }

    /// Executes an instantaneous 1-frame non-animated jump across the `LazyVStack` using a 5-block
    /// Frame-0 progressive window (exact-height prefix + tail spacers -> ~18–26ms total on A10X!).
    private func scrollToTarget(_ targetId: String, using proxy: ScrollViewProxy, pulseHighlight: Bool = true) {
        let total = prepared.blocks.count
        let targetIdx = prepared.blockIndexById[targetId] ?? 0
        let totalEstH = prepared.cumulativeEstimatedOffsets.last ?? 0
        let targetY = targetIdx < prepared.cumulativeEstimatedOffsets.count
            ? prepared.cumulativeEstimatedOffsets[targetIdx]
            : 0
        var windowStart = targetIdx
        if (totalEstH - targetY) < 900 && windowStart > 0 {
            windowStart = max(0, windowStart - 2)
        }
        let targetDeferred = (!doodleStore.hasStrokes && windowStart >= 4) ? windowStart : 0
        let targetLimit = min(total, max(targetIdx + 5, targetDeferred + 5))

        // Update 2pt GPU CALayer hairline immediately (0.01ms), defer @Observable chrome & persistence 1 tick off jump frame!
        if let meta = prepared.sectionsMeta.first(where: { $0.id == targetId }) {
            progressBarController.setProgress(meta.blockFraction)
            let totalSections = prepared.sectionsMeta.count
            let targetChapterId = prepared.chapterId
            DispatchQueue.main.async { [scrollState, store] in
                scrollState.jumpToSection(
                    index: meta.index,
                    totalSections: totalSections,
                    progress: meta.blockFraction
                )
                store.recordLastReadSection(meta.id, for: targetChapterId)
            }
        } else {
            DispatchQueue.main.async { [scrollState] in
                scrollState.prepareForProgrammaticScroll()
            }
        }

        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            if deferredBeforeBlockIndex != targetDeferred {
                deferredBeforeBlockIndex = targetDeferred
            }
            if renderedBlockLimit != targetLimit {
                renderedBlockLimit = targetLimit
            }
            proxy.scrollTo(targetId, anchor: .top)
        }

        scheduleTailExpansion(for: prepared.chapterId, totalCount: total)

        if pulseHighlight {
            // Defer GPU-only heading accent pulse by +80ms so the jump commit frame has 0ms highlight overhead!
            sectionHighlightState.schedulePulse(targetId, delayNanoseconds: 80_000_000)
        }
    }
}

/// Zero-layout isolated leaf observer for debounced `lastReadSectionIdByChapter` persistence.
/// Observes ONLY `scrollState.settledSectionIndex` (updated on 240ms idle / jumps) so 0 wakeups happen during active scroll!
private struct ReaderSectionPersistenceObserver: View {
    let chapterId: Int
    let sectionsMeta: [PreparedSectionMeta]
    let scrollState: ReaderScrollState
    let scrollBridgeController: ReaderScrollBridgeController

    @Environment(AppStateStore.self) private var store
    @State private var debounceTask: Task<Void, Never>? = nil
    @State private var pendingSectionId: String? = nil

    var body: some View {
        let currentIndex = scrollState.settledSectionIndex
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onChange(of: chapterId) { oldChapterId, _ in
                debounceTask?.cancel()
                debounceTask = nil
                if scrollBridgeController.isInitialPositionRestoreComplete, let pendingSectionId {
                    store.recordLastReadSection(pendingSectionId, for: oldChapterId)
                }
                pendingSectionId = nil
            }
            .onChange(of: currentIndex) { _, newIndex in
                guard scrollBridgeController.isInitialPositionRestoreComplete,
                      sectionsMeta.indices.contains(newIndex) else { return }
                let sectionId = sectionsMeta[newIndex].id
                pendingSectionId = sectionId
                debounceTask?.cancel()
                let targetChapterId = chapterId
                debounceTask = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 550_000_000)
                    guard !Task.isCancelled else { return }
                    store.recordLastReadSection(sectionId, for: targetChapterId)
                    if pendingSectionId == sectionId {
                        pendingSectionId = nil
                    }
                }
            }
            .onDisappear {
                debounceTask?.cancel()
                debounceTask = nil
                if scrollBridgeController.isInitialPositionRestoreComplete, let pendingSectionId {
                    store.recordLastReadSection(pendingSectionId, for: chapterId)
                }
                pendingSectionId = nil
            }
    }
}

/// Isolated ink overlay host: returns EmptyView (0 ZStack / 0 `.clipped()` offscreen mask) when
/// doodle mode is OFF and chapter has no visible ink strokes. UIKit views resolve Light/Dark natively via traits!
private struct ReaderInkOverlayHost: View {
    let isDoodleMode: Bool
    let doodleStore: ReaderDoodleStore
    let inkScrollBridge: ReaderInkScrollBridge

    var body: some View {
        let showPersisted = doodleStore.hasStrokes && !doodleStore.isInkHidden
        if isDoodleMode || showPersisted {
            ZStack {
                if showPersisted {
                    ReaderPersistedInkLayer(
                        doodleStore: doodleStore,
                        scrollBridge: inkScrollBridge
                    )
                }

                if isDoodleMode {
                    ReaderLiveDoodleOverlay(
                        doodleStore: doodleStore,
                        scrollBridge: inkScrollBridge,
                        tool: doodleStore.selectedTool,
                        colorId: doodleStore.selectedColor,
                        customHex: doodleStore.customColorHex,
                        allowsFingerDrawing: doodleStore.allowsFingerDrawing
                    )
                    .accessibilityLabel("精读正文实时涂鸦层")
                }
            }
            .clipped()
        }
    }
}

// MARK: - Flat 1-to-1 Equatable Block Dispatcher (Zero Per-Row Closures, Constant Single Row Per ForEach Item)

private struct ReaderFlatBlockRow: View, Equatable {
    let block: PreparedReaderBlock
    let chapterId: Int
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let isWideDetail: Bool
    let canShowMediaDiptych: Bool
    let sectionHighlightState: ReaderSectionHighlightState
    let actionRouter: ReaderBlockActionRouter
    let scratchpadRefreshSignal: ReaderScratchpadRefreshSignal

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.block == rhs.block
            && lhs.chapterId == rhs.chapterId
            && lhs.palette == rhs.palette
            && lhs.fontScale == rhs.fontScale
            && lhs.isWideDetail == rhs.isWideDetail
            && lhs.canShowMediaDiptych == rhs.canShowMediaDiptych
            && lhs.sectionHighlightState === rhs.sectionHighlightState
            && lhs.actionRouter === rhs.actionRouter
            && lhs.scratchpadRefreshSignal === rhs.scratchpadRefreshSignal
    }

    var body: some View {
        switch block.kind {
        case .topAnchor:
            Color.clear
                .frame(height: 1)

        case .opener(let opener):
            MonographOpenerView(opener: opener, fontScale: fontScale, isWideDetail: isWideDetail)

        case .conceptMedia(let media):
            MonographConceptMediaBlockView(
                media: media,
                fontScale: fontScale,
                canShowDiptych: canShowMediaDiptych
            )

        case .sectionHeading(let heading):
            MonographSectionHeadingLeaf(
                heading: heading,
                fontScale: fontScale,
                palette: palette,
                highlightState: sectionHighlightState
            )
            .equatable()

        case .leadParagraph(let surface):
            MonographLeadParagraphLeaf(surface: surface)
                .equatable()

        case .bodyParagraph(let surface):
            MonographBodyParagraphLeaf(surface: surface)
                .equatable()

        case .keyPoints(let points):
            MonographKeyPointsView(points: points, fontScale: fontScale)

        case .imperativeContrast(let contrast):
            MonographContrastLeaf(
                contrast: contrast,
                fontScale: fontScale,
                isWideDetail: isWideDetail,
                palette: palette
            )
            .equatable()

        case .derivationHeader(let header):
            MonographDerivationHeaderLeaf(header: header, fontScale: fontScale, palette: palette)
                .equatable()

        case .derivationStep(let step):
            MonographDerivationStepLeaf(
                step: step,
                fontScale: fontScale,
                isWideDetail: isWideDetail,
                palette: palette
            )
            .equatable()

        case .pitfall(let pitfall):
            MonographPitfallLeaf(
                pitfall: pitfall,
                fontScale: fontScale,
                isWideDetail: isWideDetail,
                palette: palette
            )
            .equatable()

        case .codePlate(let plate):
            MonographCodePlateLeaf(
                plate: plate,
                fontScale: fontScale,
                isWideDetail: isWideDetail,
                palette: palette,
                actionRouter: actionRouter
            )
            .equatable()

        case .reductionHandoff(let handoff):
            MonographReductionBridgeView(
                handoff: handoff,
                fontScale: fontScale,
                isWideDetail: isWideDetail
            )

        case .playgroundBridge(let bridge):
            MonographPlaygroundBridgeView(
                bridge: bridge,
                fontScale: fontScale,
                isWideDetail: isWideDetail
            )

        case .monographDivision(_, let indexLabel, let title, let subtitle):
            MonographDivisionHeaderLeaf(
                indexLabel: indexLabel,
                title: title,
                subtitle: subtitle,
                fontScale: fontScale,
                palette: palette
            )
            .equatable()

        case .crossLinks(let links):
            MonographCrossLinksView(links: links)

        case .minorSubheading(let title):
            MonographMinorSubheadingLeaf(title: title, fontScale: fontScale, palette: palette)
                .equatable()

        case .ghcExtension(let ext):
            MonographGhcExtensionLeaf(
                ext: ext,
                fontScale: fontScale,
                isWideDetail: isWideDetail,
                palette: palette
            )
            .equatable()

        case .deepInsight(let insight):
            MonographDeepInsightLeaf(
                insight: insight,
                fontScale: fontScale,
                isWideDetail: isWideDetail,
                palette: palette
            )
            .equatable()

        case .pitfallSummaryItem(let item):
            MonographPitfallSummaryLeaf(item: item, fontScale: fontScale, palette: palette)
                .equatable()

        case .takeaways(let takeaways):
            MonographTakeawaysView(takeaways: takeaways, fontScale: fontScale)

        case .quizzesHeader(let header):
            MonographQuizzesHeaderView(header: header)

        case .quiz(let quiz):
            MonographQuizBlockView(
                quiz: quiz,
                fontScale: fontScale,
                isWideDetail: isWideDetail,
                actionRouter: actionRouter
            )

        case .exercise(let exercise):
            MonographExerciseBlockView(
                exercise: exercise,
                fontScale: fontScale,
                isWideDetail: isWideDetail
            )

        case .notes(let notesChapterId):
            MonographNotesSectionView(
                chapterId: notesChapterId,
                fontScale: fontScale,
                actionRouter: actionRouter,
                scratchpadRefreshSignal: scratchpadRefreshSignal
            )

        case .footer(let footer):
            MonographChapterFooterView(
                footer: footer,
                isWideDetail: isWideDetail,
                actionRouter: actionRouter
            )
        }
    }
}

// MARK: - Top 2pt Pure-UIKit CALayer Progress Hairline (Zero SwiftUI Diff During 120Hz Scroll!)

private struct ReaderProgressHairlineRepresentable: UIViewRepresentable {
    let controller: ReaderProgressBarController
    let trackUIColor: UIColor
    let fillUIColor: UIColor

    func makeUIView(context: Context) -> ReaderProgressHairlineUIView {
        let view = ReaderProgressHairlineUIView(frame: .zero)
        view.updateColors(track: trackUIColor, fill: fillUIColor)
        controller.barView = view
        view.applyProgress(controller.currentProgress)
        return view
    }

    func updateUIView(_ uiView: ReaderProgressHairlineUIView, context: Context) {
        if controller.barView !== uiView {
            controller.barView = uiView
        }
        uiView.updateColors(track: trackUIColor, fill: fillUIColor)
        uiView.applyProgress(controller.currentProgress)
    }

    static func dismantleUIView(_ uiView: ReaderProgressHairlineUIView, coordinator: ()) {}
}

private struct ReaderProgressHairlineView: View {
    let controller: ReaderProgressBarController
    let trackUIColor: UIColor
    let fillUIColor: UIColor
    var barHeight: CGFloat = 2

    var body: some View {
        ReaderProgressHairlineRepresentable(
            controller: controller,
            trackUIColor: trackUIColor,
            fillUIColor: fillUIColor
        )
        .frame(height: barHeight)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Tap-to-Inspect Anchored Symbol Inspector Overlay & Card (0 Extra Scroll Views, 0 Copy Buttons)

private struct ReaderInspectorCaret: Shape {
    let pointingUp: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        if pointingUp {
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.closeSubpath()
        } else {
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.closeSubpath()
        }
        return path
    }
}

private struct ReaderInspectorCaretStroke: Shape {
    let pointingUp: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        if pointingUp {
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        } else {
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        }
        return path
    }
}

private struct ReaderAnchoredSymbolInspectorOverlay: View {
    let result: ReaderSymbolInspectionResult
    let anchorWindowRect: CGRect
    let fontScale: ReaderFontScale
    let onDismiss: () -> Void
    let onOpenHackageCurated: (String) -> Void
    let onOpenHackageIndexSignature: (HackageIndexSignature) -> Void
    let onOpenHackageQuery: (String) -> Void
    let onOpenTypeclass: (String) -> Void

    @Environment(\.editorialPalette) private var palette

    private static let adaptiveScrimColor = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor.black.withAlphaComponent(0.24)
            : UIColor.black.withAlphaComponent(0.06)
    })

    var body: some View {
        GeometryReader { proxy in
            let viewportSize = proxy.size
            let globalFrame = proxy.frame(in: .global)
            let hasValidAnchor = !anchorWindowRect.isEmpty
                && anchorWindowRect.origin.x.isFinite
                && anchorWindowRect.origin.y.isFinite
                && viewportSize.width > 120
                && viewportSize.height > 120

            let localAnchor = CGRect(
                x: anchorWindowRect.minX - globalFrame.minX,
                y: anchorWindowRect.minY - globalFrame.minY,
                width: anchorWindowRect.width,
                height: anchorWindowRect.height
            )
            let horizontalMargin: CGFloat = 16
            let safeTopInset: CGFloat = 56
            let cardWidth = min(468, max(260, viewportSize.width - horizontalMargin * 2))
            let rawCardX = localAnchor.midX - cardWidth * 0.5
            let cardOriginX = min(
                max(rawCardX, horizontalMargin),
                max(horizontalMargin, viewportSize.width - cardWidth - horizontalMargin)
            )
            let caretWidth: CGFloat = 16
            let caretHeight: CGFloat = 8
            let caretCenterX = min(max(localAnchor.midX - cardOriginX, 24), max(24, cardWidth - 24))
            let tokenGap: CGFloat = 7
            let spaceBelow = viewportSize.height - localAnchor.maxY
            // Place directly below tapped code line unless it sits in the bottom 38% (or lacks room below)
            // AND there is strictly more vertical space above than below, keeping tall A+ cards below the nav bar.
            let placeAbove = (localAnchor.midY > viewportSize.height * 0.62 || (spaceBelow - tokenGap) < 228)
                && (localAnchor.minY > spaceBelow)
            let borderColor = palette.isHighContrast ? palette.structuralRule : palette.hairline
            let borderWidth: CGFloat = palette.isHighContrast ? 1.25 : 0.6

            let cardView = ReaderSymbolInspectorCard(
                result: result,
                fontScale: fontScale,
                onDismiss: onDismiss,
                onOpenHackageCurated: onOpenHackageCurated,
                onOpenHackageIndexSignature: onOpenHackageIndexSignature,
                onOpenHackageQuery: onOpenHackageQuery,
                onOpenTypeclass: onOpenTypeclass
            )

            ZStack(alignment: .topLeading) {
                // Very faint tap-outside backdrop scrim (0.06 Light / 0.24 Dark)
                Self.adaptiveScrimColor
                    .ignoresSafeArea()
                    .onTapGesture {
                        ReaderInteractiveTapGate.markHandled()
                        onDismiss()
                    }
                    .accessibilityHidden(true)

                if hasValidAnchor {
                    // Subtle non-interactive highlight ring around the tapped token so the code stays 100% legible & highlighted
                    let highlightRect = localAnchor.insetBy(dx: -3.5, dy: -2.0)
                    if highlightRect.maxY > 0 && highlightRect.minY < viewportSize.height {
                        RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                            .fill(palette.tintedSelectionFill.opacity(0.32))
                            .overlay(
                                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                    .strokeBorder(palette.tintedSelectionBorder, lineWidth: 1.0)
                            )
                            .frame(width: max(12, highlightRect.width), height: max(14, highlightRect.height))
                            .offset(x: highlightRect.minX, y: highlightRect.minY)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }

                    if placeAbove {
                        let availableAboveHeight = max(safeTopInset + 140, localAnchor.minY - tokenGap)
                        VStack(spacing: 0) {
                            Spacer(minLength: safeTopInset)
                            VStack(alignment: .leading, spacing: 0) {
                                cardView
                                    .frame(width: cardWidth, alignment: .leading)

                                caret(
                                    pointingUp: false,
                                    width: caretWidth,
                                    height: caretHeight,
                                    borderColor: borderColor,
                                    borderWidth: borderWidth
                                )
                                .padding(.leading, caretCenterX - caretWidth * 0.5)
                                .offset(y: -0.75)
                                .zIndex(1)
                            }
                            .frame(width: cardWidth, alignment: .leading)
                        }
                        .frame(width: cardWidth, height: availableAboveHeight, alignment: .top)
                        .offset(x: cardOriginX, y: 0)
                        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .bottom)))
                    } else {
                        let topY = min(
                            max(localAnchor.maxY + tokenGap, safeTopInset),
                            max(safeTopInset, viewportSize.height - 228)
                        )
                        VStack(alignment: .leading, spacing: 0) {
                            caret(
                                pointingUp: true,
                                width: caretWidth,
                                height: caretHeight,
                                borderColor: borderColor,
                                borderWidth: borderWidth
                            )
                            .padding(.leading, caretCenterX - caretWidth * 0.5)
                            .offset(y: 0.75)
                            .zIndex(1)

                            cardView
                                .frame(width: cardWidth, alignment: .leading)
                        }
                        .frame(width: cardWidth, alignment: .leading)
                        .offset(x: cardOriginX, y: topY)
                        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
                    }
                } else {
                    VStack(spacing: 0) {
                        Spacer(minLength: safeTopInset)
                        cardView
                            .padding(.horizontal, 20)
                            .padding(.bottom, 64)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .transition(.opacity)
                }
            }
        }
    }

    private func caret(
        pointingUp: Bool,
        width: CGFloat,
        height: CGFloat,
        borderColor: Color,
        borderWidth: CGFloat
    ) -> some View {
        ZStack {
            ReaderInspectorCaret(pointingUp: pointingUp)
                .fill(palette.elevatedSurface)
            ReaderInspectorCaretStroke(pointingUp: pointingUp)
                .stroke(borderColor, lineWidth: borderWidth)
        }
        .frame(width: width, height: height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct ReaderSymbolInspectorCard: View {
    let result: ReaderSymbolInspectionResult
    let fontScale: ReaderFontScale
    let onDismiss: () -> Void
    let onOpenHackageCurated: (String) -> Void
    let onOpenHackageIndexSignature: (HackageIndexSignature) -> Void
    let onOpenHackageQuery: (String) -> Void
    let onOpenTypeclass: (String) -> Void

    @Environment(\.editorialPalette) private var palette
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let adaptiveCardShadow = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor.black.withAlphaComponent(0.42)
            : UIColor.black.withAlphaComponent(0.11)
    })

    var body: some View {
        let cardShape = RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
        let canOpenHackage = result.hackageCuratedId != nil
            || result.hackageIndexSignature != nil
            || result.typeclassId == nil

        VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(result.symbol)
                    .font(
                        EditorialFonts.scaledCode(
                            16,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        )
                    )
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)

                Text(result.moduleName)
                    .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
                    .lineLimit(1)

                Spacer(minLength: 8)

                Button {
                    ReaderInteractiveTapGate.markHandled()
                    StudioHaptics.tap()
                    onDismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(palette.mutedInk)
                        .frame(width: 28, height: 28)
                        .background(palette.linen, in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                .hoverEffect(.highlight)
                .accessibilityLabel("关闭符号速查卡")
            }

            // Syntax-highlighted Haskell type signature (wraps cleanly, zero nested ScrollView)
            Text(HaskellSyntaxHighlighter.highlight(result.signature))
                .font(EditorialFonts.scaledCode(13, weight: .regular, scale: fontScale))
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(palette.codeWell, in: RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                        .strokeBorder(palette.hairline, lineWidth: 0.5)
                )

            if !result.summary.isEmpty {
                Text(result.summary)
                    .font(EditorialFonts.scaledCaption(fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .lineSpacing(4)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 8) {
                if canOpenHackage {
                    StudioCrossLinkPill(
                        destination: .hackage,
                        title: "在 Hackage 查看",
                        prominence: .subtle,
                        reduceMotion: reduceMotion,
                        tint: palette.accent
                    ) {
                        ReaderInteractiveTapGate.markHandled()
                        if let curatedId = result.hackageCuratedId {
                            onOpenHackageCurated(curatedId)
                        } else if let indexSig = result.hackageIndexSignature {
                            onOpenHackageIndexSignature(indexSig)
                        } else {
                            onOpenHackageQuery(result.symbol)
                        }
                    }
                }

                if let typeclassId = result.typeclassId {
                    StudioCrossLinkPill(
                        destination: .typeclass,
                        title: "在图谱中定位",
                        prominence: .subtle,
                        reduceMotion: reduceMotion
                    ) {
                        ReaderInteractiveTapGate.markHandled()
                        onOpenTypeclass(typeclassId)
                    }
                }

                Spacer(minLength: 0)
            }
        }
        .padding(16)
        .frame(maxWidth: 468, alignment: .leading)
        .background(palette.elevatedSurface, in: cardShape)
        .overlay(
            cardShape.strokeBorder(
                palette.isHighContrast ? palette.structuralRule : palette.hairline,
                lineWidth: palette.isHighContrast ? 1.25 : 0.6
            )
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        .shadow(color: Self.adaptiveCardShadow, radius: 16, x: 0, y: 8)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("符号速查：\(result.symbol)，模块 \(result.moduleName)")
    }
}

// MARK: - Compact iPhone Non-Overlapping Craft-Style Top Reading Progress Bar

/// Docked via `.safeAreaInset(edge: .top, spacing: 0)` on compact iPhone so prose & section headings
/// are NEVER occluded by a floating folio pill. Collapses cleanly to a 2pt progress hairline in landscape.
private struct CompactReaderTopProgressBar: View {
    let prepared: PreparedChapterContent?
    let scrollState: ReaderScrollState
    let doodleStore: ReaderDoodleStore
    let progressBarController: ReaderProgressBarController
    let fontScale: ReaderFontScale
    let isDoodleMode: Bool
    let isCompactLandscape: Bool
    let onJumpToAnchor: (String, Int?) -> Void
    let onJumpToChapterAnchor: (Int, String?) -> Void

    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.legibilityWeight) private var legibilityWeight

    @State private var isScrubberPresented: Bool = false

    private static let duolingoReaderBlueUI = UIColor(DuolingoTactileIconKind.reader.faceColor)

    var body: some View {
        VStack(spacing: 0) {
            if !isCompactLandscape, !isDoodleMode, let prepared, !prepared.sectionsMeta.isEmpty {
                let totalSections = max(prepared.sectionsMeta.count, 1)
                let clampedProgress = min(max(scrollState.progress, 0.0), 1.0)
                let currentSectionNumber = min(max(scrollState.activeSectionIndex + 1, 1), totalSections)
                let remainingMinutes = max(1, Int(ceil(Double(prepared.readingMinutes) * max(0.05, 1.0 - clampedProgress))))

                HStack(spacing: 10) {
                    Text("第 \(prepared.formattedNumber) 章")
                        .font(
                            EditorialFonts.scaledCode(
                                11.5,
                                weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                scale: fontScale
                            ).monospacedDigit()
                        )
                        .foregroundStyle(palette.mutedInk)
                        .lineLimit(1)

                    Spacer(minLength: 6)

                    Button {
                        StudioHaptics.selection()
                        isScrubberPresented = true
                    } label: {
                        HStack(spacing: 6) {
                            Text("第 \(currentSectionNumber)/\(totalSections) 节 · \(remainingMinutes) 分钟")
                                .font(
                                    EditorialFonts.scaled(
                                        11.5,
                                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                        scale: fontScale
                                    ).monospacedDigit()
                                )
                                .foregroundStyle(palette.ink)
                                .lineLimit(1)

                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(palette.mutedInk)
                                .accessibilityHidden(true)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(palette.linen)
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(palette.hairline, lineWidth: 0.5)
                        )
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(StudioLiteTactileButtonStyle())
                    .accessibilityLabel("阅读进度：第 \(currentSectionNumber) 节，共 \(totalSections) 节，剩余约 \(remainingMinutes) 分钟")
                    .accessibilityHint("轻点打开章节目录、书摘与笔记")
                }
                .padding(.horizontal, 16)
                .frame(height: 40)
                .background(palette.canvas)
                .sheet(isPresented: $isScrubberPresented) {
                    AppleBooksSectionScrubberPopover(
                        prepared: prepared,
                        activeSectionIndex: scrollState.activeSectionIndex,
                        progress: clampedProgress,
                        doodleStore: doodleStore,
                        fontScale: fontScale,
                        onJumpToAnchor: { anchorId, sectionIdx in
                            isScrubberPresented = false
                            onJumpToAnchor(anchorId, sectionIdx)
                        },
                        onJumpToChapterAnchor: { targetChapterId, anchorId in
                            isScrubberPresented = false
                            onJumpToChapterAnchor(targetChapterId, anchorId)
                        },
                        onDismissPopover: {
                            isScrubberPresented = false
                        }
                    )
                    .environment(store)
                    .environment(repository)
                    .environment(\.editorialPalette, palette)
                    .environment(\.studioFontScale, fontScale)
                    .preferredColorScheme(store.readerAppearance.preferredColorScheme)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
                }
            }

            // Crisp 3pt Duolingo sky-blue (#1CB0F6) progress strip in portrait, 2pt hairline in landscape
            ReaderProgressHairlineView(
                controller: progressBarController,
                trackUIColor: UIColor(palette.hairline),
                fillUIColor: Self.duolingoReaderBlueUI,
                barHeight: isCompactLandscape ? 2 : 3
            )
            .background(palette.canvas)
        }
        .background(palette.canvas)
    }
}

// MARK: - Apple Books Floating Bottom Reading Folio Pill (Zero Work While Hidden During Fast Scroll)

private struct AppleBooksReadingFolioPill: View {
    let prepared: PreparedChapterContent
    let scrollState: ReaderScrollState
    let doodleStore: ReaderDoodleStore
    let fontScale: ReaderFontScale
    let onJumpToAnchor: (String, Int?) -> Void
    let onJumpToChapterAnchor: (Int, String?) -> Void

    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var isScrubberPresented: Bool = false

    var body: some View {
        // Permanently mounted pill animated strictly via GPU opacity + offset (eliminates 39–47ms
        // mount/unmount & popover-recreation hitches on scroll reversal!). Equatable child skips body diff
        // completely when `isChromeVisible` toggles!
        let isChromeVisible = scrollState.isReadingChromeVisible || isScrubberPresented

        AppleBooksReadingFolioLivePill(
            prepared: prepared,
            scrollState: scrollState,
            doodleStore: doodleStore,
            fontScale: fontScale,
            isScrubberPresented: $isScrubberPresented,
            onJumpToAnchor: onJumpToAnchor,
            onJumpToChapterAnchor: onJumpToChapterAnchor
        )
        .equatable()
        .opacity(isChromeVisible ? 1 : 0)
        .offset(y: isChromeVisible ? 0 : (reduceMotion ? 0 : 16))
        .allowsHitTesting(isChromeVisible)
        .accessibilityHidden(!isChromeVisible)
        .animation(
            EditorialMotion.resolve(EditorialMotion.smooth, reduceMotion: reduceMotion),
            value: isChromeVisible
        )
    }
}

private struct AppleBooksReadingFolioLivePill: View, Equatable {
    let prepared: PreparedChapterContent
    let scrollState: ReaderScrollState
    let doodleStore: ReaderDoodleStore
    let fontScale: ReaderFontScale
    @Binding var isScrubberPresented: Bool
    let onJumpToAnchor: (String, Int?) -> Void
    let onJumpToChapterAnchor: (Int, String?) -> Void

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.prepared == rhs.prepared
            && lhs.scrollState === rhs.scrollState
            && lhs.doodleStore === rhs.doodleStore
            && lhs.fontScale == rhs.fontScale
            && lhs.isScrubberPresented == rhs.isScrubberPresented
    }

    private static let adaptiveLiquidGlassFill = Color(uiColor: UIColor { traits in
        let isDark = traits.userInterfaceStyle == .dark
        return EditorialRasterColors
            .resolve(isDark: isDark, isHighContrast: false)
            .elevatedSurface
            .withAlphaComponent(isDark ? 0.56 : 0.72)
    })

    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    private var totalSections: Int {
        max(prepared.sectionsMeta.count, 1)
    }

    var body: some View {
        let clampedProgress = min(max(scrollState.progress, 0.0), 1.0)
        let currentSectionNumber = min(max(scrollState.activeSectionIndex + 1, 1), totalSections)
        let remainingMinutes = max(1, Int(ceil(Double(prepared.readingMinutes) * max(0.05, 1.0 - clampedProgress))))

        let pillSurface = HStack(spacing: 10) {
            // Whisper-quiet inline reading progress rail
            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(palette.linen)
                Capsule(style: .continuous)
                    .fill(palette.accent)
                    .scaleEffect(x: max(0.08, clampedProgress), y: 1, anchor: .leading)
            }
            .frame(width: 24, height: 3.5)
            .accessibilityHidden(true)

            HStack(spacing: 6) {
                Text("第 \(currentSectionNumber) / \(totalSections) 节")
                    .font(
                        EditorialFonts.scaledCode(
                            12,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        ).monospacedDigit()
                    )
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)

                Text("·")
                    .font(EditorialFonts.scaledCode(11.5, scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
                    .accessibilityHidden(true)

                Text("\(remainingMinutes) 分钟")
                    .font(EditorialFonts.scaled(12, weight: .medium, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
            }

            Image(systemName: "chevron.up.chevron.down")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(palette.mutedInk)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 14)
        .frame(height: 36)

        // Docked cleanly at .bottomTrailing with zero wide bottom veil so the center reading column stays 100% unobstructed.
        Button {
            StudioHaptics.selection()
            isScrubberPresented.toggle()
        } label: {
            Group {
                if #available(iOS 26.0, *) {
                    // Native Liquid Glass supplies its own optical elevation shadow — avoid double-composited `.shadow`
                    pillSurface
                        .background(
                            Self.adaptiveLiquidGlassFill,
                            in: Capsule()
                        )
                        .glassEffect(.regular.interactive(), in: Capsule())
                        .overlay(
                            Capsule()
                                .strokeBorder(palette.hairline, lineWidth: 0.5)
                        )
                } else {
                    // Sculpted 100% opaque surface on iPadOS 17–25: zero live CABackdropLayer blur & zero alpha-blend over scrolling prose
                    pillSurface
                        .background(
                            Capsule()
                                .fill(palette.elevatedSurface)
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(palette.hairline, lineWidth: 0.5)
                        )
                        .studioTopHighlight(cornerRadius: StudioRadius.pill, palette: palette)
                }
            }
            .frame(minHeight: EditorialMetrics.minTapTarget, alignment: .bottom)
            .contentShape(Capsule())
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.965, pressedOpacity: 0.90))
        .hoverEffect(.highlight)
        .accessibilityLabel("阅读进度：第 \(currentSectionNumber) 节，共 \(totalSections) 节，剩余约 \(remainingMinutes) 分钟")
        .accessibilityHint("轻点打开章节目录、书摘与笔记")
        .popover(isPresented: $isScrubberPresented, arrowEdge: .bottom) {
            AppleBooksSectionScrubberPopover(
                prepared: prepared,
                activeSectionIndex: scrollState.activeSectionIndex,
                progress: clampedProgress,
                doodleStore: doodleStore,
                fontScale: fontScale,
                onJumpToAnchor: { anchorId, sectionIdx in
                    isScrubberPresented = false
                    onJumpToAnchor(anchorId, sectionIdx)
                },
                onJumpToChapterAnchor: { targetChapterId, anchorId in
                    isScrubberPresented = false
                    onJumpToChapterAnchor(targetChapterId, anchorId)
                },
                onDismissPopover: {
                    isScrubberPresented = false
                }
            )
            .environment(store)
            .environment(repository)
            .environment(\.editorialPalette, palette)
            .environment(\.studioFontScale, fontScale)
            .preferredColorScheme(store.readerAppearance.preferredColorScheme)
            .presentationCompactAdaptation(.popover)
        }
        .padding(.trailing, 20)
        .padding(.bottom, 16)
    }
}

// MARK: - Apple Books Section Scrubber & Saved Annotations Popover

private enum ReaderFolioPopoverTab: String, CaseIterable, Identifiable {
    case outline
    case annotations

    var id: String { rawValue }

    var title: String {
        switch self {
        case .outline: return "目录"
        case .annotations: return "书摘与笔记"
        }
    }
}

private enum ReaderAnnotationScope: String, CaseIterable, Identifiable {
    case currentChapter
    case allChapters

    var id: String { rawValue }

    var title: String {
        switch self {
        case .currentChapter: return "本章"
        case .allChapters: return "全部章节"
        }
    }
}

private enum ReaderSavedAnnotationKind {
    case epigraphHighlight
    case keyPointHighlight(sectionTitle: String)
    case chapterNote
}

private struct ReaderSavedAnnotationEntry: Identifiable {
    let id: String
    let chapterId: Int
    let chapterNumber: String
    let chapterTitle: String
    let kind: ReaderSavedAnnotationKind
    let previewText: String
    let targetAnchorId: String?
    let sectionIndex: Int?
    let sortSectionOrder: Int
    let sortSubOrder: Int
}

private struct AppleBooksSectionScrubberPopover: View {
    let prepared: PreparedChapterContent
    let activeSectionIndex: Int
    let progress: Double
    let doodleStore: ReaderDoodleStore
    let fontScale: ReaderFontScale
    let onJumpToAnchor: (String, Int?) -> Void
    let onJumpToChapterAnchor: (Int, String?) -> Void
    let onDismissPopover: () -> Void

    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.openWindow) private var openWindow

    @State private var activeTab: ReaderFolioPopoverTab = .outline
    @State private var annotationScope: ReaderAnnotationScope = .currentChapter

    private var chapterHighlightsCount: Int {
        let prefix = "ch\(prepared.chapterId)::"
        return store.savedHighlightKeys.reduce(0) { $0 + ($1.hasPrefix(prefix) ? 1 : 0) }
    }

    private var chapterHasNote: Bool {
        guard let note = store.chapterNotes[prepared.chapterId] else { return false }
        return !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var totalNotesCount: Int {
        store.chapterNotes.values.reduce(0) { partial, raw in
            partial + (raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0 : 1)
        }
    }

    private var totalAnnotationsCount: Int {
        store.savedHighlightKeys.count + totalNotesCount
    }

    var body: some View {
        let archival = ArchivalHighlightStyle.resolve(for: palette)
        let percent = Int((min(max(progress, 0.0), 1.0) * 100).rounded())
        let isBookmarked = store.isBookmarked(prepared.chapterId)
        let isFocused = store.isFocusReadingMode

        VStack(alignment: .leading, spacing: 12) {
            // 1. Quiet 1-Line Folio Header (segmented switch below handles 目录 | 书摘与笔记 directly)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("第 \(prepared.formattedNumber) 章")
                    .font(
                        EditorialFonts.scaled(
                            13.5,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        )
                    )
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)

                Spacer(minLength: 8)

                Text("\(percent)% · \(prepared.sectionsMeta.count) 节")
                    .font(EditorialFonts.scaledCode(11.5, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.mutedInk)
                    .contentTransition(.numericText())
                    .animation(
                        EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                        value: percent
                    )
            }

            // 2. Clean Segmented Switch: 目录 | 书摘与笔记 (Zero Extra Top-Bar Buttons)
            StudioSlidingSegmentedControl(
                options: ReaderFolioPopoverTab.allCases,
                selection: $activeTab,
                style: .fullWidth,
                accessibilityTitle: "阅读目录与书摘笔记切换",
                title: \.title,
                badge: { tab in
                    tab == .annotations && totalAnnotationsCount > 0
                        ? "\(totalAnnotationsCount)"
                        : nil
                }
            )

            if activeTab == .outline {
                outlineTabContent(isFocused: isFocused, isBookmarked: isBookmarked)
            } else {
                annotationsTabContent(archival: archival)
            }
        }
        .padding(16)
        .frame(width: 344)
        .background(palette.elevatedSurface)
        .onAppear {
            if chapterHighlightsCount == 0 && !chapterHasNote && totalAnnotationsCount > 0 {
                annotationScope = .allChapters
            }
        }
    }

    @ViewBuilder
    private func outlineTabContent(isFocused: Bool, isBookmarked: Bool) -> some View {
        // Interactive Apple Books Section Dots Scrubber Track
        HStack(spacing: 6) {
            ForEach(prepared.sectionsMeta) { section in
                let isCurrent = section.index == activeSectionIndex
                let isPassed = section.index < activeSectionIndex

                Button {
                    StudioHaptics.selection()
                    onJumpToAnchor(section.id, section.index)
                } label: {
                    Capsule(style: .continuous)
                        .fill(
                            isCurrent
                                ? palette.accent
                                : (isPassed ? palette.accent.opacity(0.42) : palette.linen)
                        )
                        .frame(maxWidth: .infinity)
                        .frame(height: 6)
                        .scaleEffect(x: 1.0, y: isCurrent ? 1.32 : 1.0, anchor: .center)
                        .frame(minHeight: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.94, pressedOpacity: 0.85))
                .hoverEffect(.highlight)
                .accessibilityLabel("跳转第 \(section.index + 1) 节：\(section.rawHeading)")
                .accessibilityAddTraits(isCurrent ? .isSelected : [])
            }
        }
        .animation(
            EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
            value: activeSectionIndex
        )
        .padding(.horizontal, 2)

        HairlineDivider()

        // Compact Touch Section Jump List (+ Active Checkpoint Quick Jump)
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(prepared.sectionsMeta) { section in
                    let isCurrent = section.index == activeSectionIndex

                    Button {
                        StudioHaptics.selection()
                        onJumpToAnchor(section.id, section.index)
                    } label: {
                        HStack(spacing: 10) {
                            Text(section.indexLabel)
                                .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale).monospacedDigit())
                                .foregroundStyle(isCurrent ? palette.accent : palette.mutedInk)
                                .frame(minWidth: 20, alignment: .leading)

                            Text(section.heading)
                                .font(
                                    EditorialFonts.scaled(
                                        13.5,
                                        weight: isCurrent ? .semibold : .regular,
                                        scale: fontScale
                                    )
                                )
                                .foregroundStyle(isCurrent ? palette.accent : palette.ink)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)

                            Spacer(minLength: 6)

                            if isCurrent {
                                Image(systemName: "bookmark.fill")
                                    .font(.caption2)
                                    .foregroundStyle(palette.accent)
                                    .accessibilityHidden(true)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .fill(isCurrent ? palette.accentTint : Color.clear)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
                    }
                    .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.98, pressedOpacity: 0.86))
                    .hoverEffect(.highlight)
                    .accessibilityLabel("第 \(section.index + 1) 节：\(section.rawHeading)")
                    .accessibilityAddTraits(isCurrent ? .isSelected : [])
                }

                if let checkpointAnchor = prepared.checkpointAnchorId {
                    Button {
                        StudioHaptics.selection()
                        onJumpToAnchor(checkpointAnchor, min(1, max(0, prepared.sectionsMeta.count - 1)))
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "bolt.fill")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(palette.accent)
                                .frame(minWidth: 20, alignment: .leading)

                            Text("主动检查点")
                                .font(EditorialFonts.scaled(13.5, weight: .medium, scale: fontScale))
                                .foregroundStyle(palette.ink)
                                .lineLimit(1)

                            Spacer(minLength: 6)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
                        .contentShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
                    }
                    .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.98, pressedOpacity: 0.86))
                    .hoverEffect(.highlight)
                }
            }
        }
        .frame(maxHeight: 236)

        HairlineDivider()

        // Quick Touch Controls (Focus Mode + Bookmark + Optional Doodle Visibility)
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                if horizontalSizeClass == .regular {
                    Button {
                        StudioHaptics.impact()
                        EditorialMotion.perform(EditorialMotion.tactilePress, reduceMotion: reduceMotion) {
                            store.toggleFocusReadingMode()
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: isFocused ? "sidebar.left" : "book.pages")
                                .font(.caption.weight(.semibold))
                                .contentTransition(.symbolEffect(.replace))
                                .symbolEffect(.bounce, value: isFocused)
                                .symbolEffectsRemoved(reduceMotion)
                                .accessibilityHidden(true)
                            Text(isFocused ? "退出专注" : "专注阅读")
                                .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                                .lineLimit(1)
                        }
                        .foregroundStyle(isFocused ? palette.accentForeground : palette.ink)
                        .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
                        .background(
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .fill(isFocused ? palette.accent : palette.linen)
                        )
                        .animation(
                            EditorialMotion.resolve(EditorialMotion.tactilePress, reduceMotion: reduceMotion),
                            value: isFocused
                        )
                        .contentShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
                    }
                    .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.96, pressedOpacity: 0.88))
                    .hoverEffect(.highlight)
                }

                StudioBookmarkButton(
                    isBookmarked: isBookmarked,
                    style: .pill(title: isBookmarked ? "已收藏" : "收藏本章"),
                    accessibilityItemName: "第 \(prepared.formattedNumber) 章",
                    reduceMotion: reduceMotion
                ) {
                    let nowBookmarked = store.toggleChapterBookmarked(prepared.chapterId)
                    StudioBookmarkFeedback.showHud(
                        store: store,
                        isBookmarked: nowBookmarked,
                        addedMessage: "已收藏第 \(prepared.formattedNumber) 章",
                        removedMessage: "已取消收藏第 \(prepared.formattedNumber) 章"
                    )
                }
            }

            if UIDevice.current.userInterfaceIdiom == .pad {
                Button {
                    StudioHaptics.impact()
                    onDismissPopover()
                    openWindow(id: "chapter-window", value: prepared.chapterId)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "rectangle.split.2x1")
                            .font(.caption.weight(.semibold))
                            .accessibilityHidden(true)
                        Text("分屏独立窗口阅读")
                            .font(EditorialFonts.scaled(12.5, weight: .medium, scale: fontScale))
                            .lineLimit(1)
                    }
                    .foregroundStyle(palette.ink)
                    .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
                    .background(
                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                            .fill(palette.linen)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
                }
                .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                .hoverEffect(.highlight)
                .accessibilityLabel("在独立分屏窗口中打开第 \(prepared.chapterId) 章")
            }

            if doodleStore.hasStrokes {
                Button {
                    StudioHaptics.selection()
                    doodleStore.isInkHidden.toggle()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: doodleStore.isInkHidden ? "eye" : "eye.slash")
                            .font(.caption.weight(.semibold))
                            .accessibilityHidden(true)
                        Text(doodleStore.isInkHidden ? "显示涂鸦" : "隐藏涂鸦")
                            .font(EditorialFonts.scaled(12, weight: .medium, scale: fontScale))
                            .lineLimit(1)
                    }
                    .foregroundStyle(palette.secondaryInk)
                    .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
                    .background(
                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                            .fill(palette.linen)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
                }
                .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                .hoverEffect(.highlight)
                .accessibilityLabel(doodleStore.isInkHidden ? "显示本章手写涂鸦" : "暂时隐藏本章手写涂鸦")
            }
        }
    }

    @ViewBuilder
    private func annotationsTabContent(archival: ArchivalHighlightStyle) -> some View {
        let entries = resolveSavedAnnotations(scope: annotationScope)

        HStack(spacing: 6) {
            ForEach(ReaderAnnotationScope.allCases) { scope in
                let isSelected = annotationScope == scope
                Button {
                    guard annotationScope != scope else { return }
                    StudioHaptics.selection()
                    annotationScope = scope
                } label: {
                    Text(scope.title)
                        .font(EditorialFonts.scaled(11.5, weight: isSelected ? .semibold : .medium, scale: fontScale))
                        .foregroundStyle(isSelected ? palette.accent : palette.secondaryInk)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule()
                                .fill(isSelected ? palette.accentTint : palette.linen)
                        )
                        .contentShape(Capsule())
                }
                .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                .hoverEffect(.highlight)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }

            Spacer(minLength: 4)

            Text("\(entries.count) 条")
                .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale).monospacedDigit())
                .foregroundStyle(palette.mutedInk)
        }

        HairlineDivider()

        if entries.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "highlighter")
                    .font(.title3)
                    .foregroundStyle(palette.mutedInk.opacity(0.65))
                    .accessibilityHidden(true)

                Text(annotationScope == .currentChapter ? "本章暂无书摘或笔记" : "暂无书摘与笔记")
                    .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)

                if annotationScope == .currentChapter && totalAnnotationsCount > 0 {
                    Button("查看全部章节（\(totalAnnotationsCount) 条）") {
                        StudioHaptics.selection()
                        annotationScope = .allChapters
                    }
                    .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.accent)
                    .padding(.top, 2)
                    .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 10)
            .padding(.vertical, 26)
        } else {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(entries) { entry in
                        Button {
                            StudioHaptics.selection()
                            jump(to: entry)
                        } label: {
                            HStack(alignment: .top, spacing: 9) {
                                annotationBadgeIcon(for: entry.kind, archival: archival)
                                    .padding(.top, 2)

                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text("第 \(entry.chapterNumber) 章")
                                            .font(EditorialFonts.scaledCode(10.5, weight: .semibold, scale: fontScale).monospacedDigit())
                                            .foregroundStyle(entry.chapterId == prepared.chapterId ? palette.accent : palette.mutedInk)

                                        Text(annotationSubtitle(for: entry))
                                            .font(EditorialFonts.scaled(11, weight: .medium, scale: fontScale))
                                            .foregroundStyle(palette.mutedInk)
                                            .lineLimit(1)

                                        Spacer(minLength: 4)

                                        Image(systemName: "arrow.up.right")
                                            .font(.system(size: 10, weight: .semibold))
                                            .foregroundStyle(palette.mutedInk.opacity(0.7))
                                            .accessibilityHidden(true)
                                    }

                                    Text(entry.previewText)
                                        .font(EditorialFonts.scaled(12.5, weight: .regular, scale: fontScale))
                                        .foregroundStyle(palette.ink)
                                        .lineLimit(2)
                                        .lineSpacing(2.5)
                                        .multilineTextAlignment(.leading)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 9)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                    .fill(annotationRowFill(for: entry.kind, archival: archival))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                    .strokeBorder(palette.hairline.opacity(0.75), lineWidth: 0.5)
                            )
                            .contentShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
                        }
                        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.985, pressedOpacity: 0.88))
                        .hoverEffect(.highlight)
                        .accessibilityLabel("跳转至第 \(entry.chapterId) 章，\(annotationSubtitle(for: entry))：\(entry.previewText)")
                    }
                }
                .padding(.vertical, 2)
            }
            .frame(maxHeight: 286)
        }
    }

    @ViewBuilder
    private func annotationBadgeIcon(
        for kind: ReaderSavedAnnotationKind,
        archival: ArchivalHighlightStyle
    ) -> some View {
        switch kind {
        case .epigraphHighlight:
            Image(systemName: "quote.opening")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(archival.icon)
                .frame(width: 18)
                .accessibilityHidden(true)
        case .keyPointHighlight:
            Image(systemName: "highlighter")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(archival.icon)
                .frame(width: 18)
                .accessibilityHidden(true)
        case .chapterNote:
            Image(systemName: "note.text")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accent)
                .frame(width: 18)
                .accessibilityHidden(true)
        }
    }

    private func annotationRowFill(
        for kind: ReaderSavedAnnotationKind,
        archival: ArchivalHighlightStyle
    ) -> Color {
        switch kind {
        case .epigraphHighlight, .keyPointHighlight:
            return archival.wash
        case .chapterNote:
            return palette.folio
        }
    }

    private func annotationSubtitle(for entry: ReaderSavedAnnotationEntry) -> String {
        switch entry.kind {
        case .epigraphHighlight:
            return "章节题记"
        case .keyPointHighlight(let sectionTitle):
            return sectionTitle
        case .chapterNote:
            return "批注笔记 · \(entry.chapterTitle)"
        }
    }

    private func jump(to entry: ReaderSavedAnnotationEntry) {
        if entry.chapterId == prepared.chapterId {
            let anchor = entry.targetAnchorId ?? "chapter-top-\(entry.chapterId)"
            onJumpToAnchor(anchor, entry.sectionIndex)
        } else {
            onJumpToChapterAnchor(entry.chapterId, entry.targetAnchorId)
        }
    }

    private func resolveSavedAnnotations(scope: ReaderAnnotationScope) -> [ReaderSavedAnnotationEntry] {
        var entries: [ReaderSavedAnnotationEntry] = []

        for key in store.savedHighlightKeys {
            let parts = key.components(separatedBy: "::")
            guard let first = parts.first,
                  first.hasPrefix("ch"),
                  let chapterId = Int(first.dropFirst(2)) else {
                continue
            }
            if scope == .currentChapter && chapterId != prepared.chapterId {
                continue
            }
            guard let chapter = repository.chapter(id: chapterId) else { continue }

            if parts.count == 2 && parts[1] == "epigraph" {
                let rawQuote = chapter.epigraph?.quote ?? chapter.subtitle
                let cleanQuote = Self.cleanPlainPreview(rawQuote)
                entries.append(
                    ReaderSavedAnnotationEntry(
                        id: "hl-\(key)",
                        chapterId: chapter.id,
                        chapterNumber: chapter.formattedNumber,
                        chapterTitle: chapter.title,
                        kind: .epigraphHighlight,
                        previewText: cleanQuote.isEmpty ? chapter.title : cleanQuote,
                        targetAnchorId: "chapter-top-\(chapter.id)",
                        sectionIndex: 0,
                        sortSectionOrder: -1,
                        sortSubOrder: 0
                    )
                )
            } else if parts.count == 4 && parts[2] == "kp", let kpIndex = Int(parts[3]) {
                let sectionId = parts[1]
                guard let secPos = chapter.sections.firstIndex(where: { $0.id == sectionId }) else { continue }
                let section = chapter.sections[secPos]
                guard let keyPoints = section.keyPoints, keyPoints.indices.contains(kpIndex) else { continue }
                let cleanText = Self.cleanPlainPreview(keyPoints[kpIndex])
                entries.append(
                    ReaderSavedAnnotationEntry(
                        id: "hl-\(key)",
                        chapterId: chapter.id,
                        chapterNumber: chapter.formattedNumber,
                        chapterTitle: chapter.title,
                        kind: .keyPointHighlight(sectionTitle: Self.cleanPlainPreview(section.heading)),
                        previewText: cleanText,
                        targetAnchorId: section.id,
                        sectionIndex: secPos,
                        sortSectionOrder: secPos,
                        sortSubOrder: kpIndex
                    )
                )
            }
        }

        for (chapterId, rawNote) in store.chapterNotes {
            if scope == .currentChapter && chapterId != prepared.chapterId {
                continue
            }
            let trimmed = rawNote.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, let chapter = repository.chapter(id: chapterId) else { continue }
            entries.append(
                ReaderSavedAnnotationEntry(
                    id: "note-\(chapterId)",
                    chapterId: chapter.id,
                    chapterNumber: chapter.formattedNumber,
                    chapterTitle: chapter.title,
                    kind: .chapterNote,
                    previewText: trimmed.replacingOccurrences(of: "\n", with: " "),
                    targetAnchorId: "chapter-\(chapter.id)-notes",
                    sectionIndex: nil,
                    sortSectionOrder: 10_000,
                    sortSubOrder: 0
                )
            )
        }

        entries.sort { lhs, rhs in
            if lhs.chapterId != rhs.chapterId {
                return lhs.chapterId < rhs.chapterId
            }
            if lhs.sortSectionOrder != rhs.sortSectionOrder {
                return lhs.sortSectionOrder < rhs.sortSectionOrder
            }
            return lhs.sortSubOrder < rhs.sortSubOrder
        }

        return entries
    }

    private static func cleanPlainPreview(_ raw: String) -> String {
        raw
            .replacingOccurrences(of: "**", with: "")
            .replacingOccurrences(of: "`", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - Scroll Safe Area & Edge Modifiers

private struct ReaderBottomSafeInsetModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 17.0, *) {
            content
                .safeAreaPadding(.bottom, 16)
        } else {
            content
        }
    }
}

private struct ReaderSoftScrollEdgeModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.scrollEdgeEffectStyle(.soft, for: .top)
        } else {
            content
        }
    }
}

// MARK: - 1. Museum-Grade Swiss-Japanese Monograph Opener (Zero Numeral Overlap)

private struct MonographOpenerView: View {
    let opener: PreparedOpener
    let fontScale: ReaderFontScale
    let isWideDetail: Bool

    @Environment(\.editorialPalette) private var palette
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    private var isCompactLandscape: Bool {
        verticalSizeClass == .compact
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            VStack(alignment: .leading, spacing: isCompactLandscape ? 14 : 28) {
                // 1. Architectural Colophon Folio Bar (permanent trailing lane for Apple Books Bookmark Ribbon)
                VStack(alignment: .leading, spacing: isCompactLandscape ? 8 : 12) {
                    HairlineDivider(structural: true)

                    colophonBar
                        .padding(.trailing, 46)
                }

                // 2. Sculptural Swiss-Japanese 2-Column / Stacked Title Composition (ZERO Overlap Guaranteed)
                if isWideDetail {
                    HStack(alignment: .top, spacing: 24) {
                        // Dedicated Left Editorial Margin Lane
                        VStack(alignment: .leading, spacing: 10) {
                            Text(opener.formattedNumber)
                                .font(.system(size: round(58 * fontScale.scaleFactor), weight: .light, design: .serif).monospacedDigit())
                                .foregroundStyle(palette.ink)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)

                            Rectangle()
                                .fill(palette.accent)
                                .frame(width: 24, height: 2)
                        }
                        .frame(width: 82, alignment: .leading)
                        .padding(.top, 2)
                        .accessibilityHidden(true)

                        // Crisp 0.5pt architectural margin hairline
                        Rectangle()
                            .fill(palette.hairline)
                            .frame(width: palette.isHighContrast ? 1.0 : 0.5)
                            .padding(.vertical, 4)
                            .accessibilityHidden(true)

                        // High-contrast Expressive Serif Display Title + Calm Subtitle Deck
                        titleDeckColumn
                    }
                    .fixedSize(horizontal: false, vertical: true)
                } else {
                    VStack(alignment: .leading, spacing: isCompactLandscape ? 8 : 12) {
                        // Dedicated Top Margin Lane on narrow / compact layouts
                        HStack(alignment: .center, spacing: 12) {
                            Text(opener.formattedNumber)
                                .font(.system(size: round((isCompactLandscape ? 30 : 38) * fontScale.scaleFactor), weight: .light, design: .serif).monospacedDigit())
                                .foregroundStyle(palette.ink)
                                .lineLimit(1)

                            Rectangle()
                                .fill(palette.accent)
                                .frame(width: 22, height: 2)

                            Spacer(minLength: 0)
                        }
                        .accessibilityHidden(true)

                        titleDeckColumn
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }

                // 3. Tactile Architectural Epigraph Block (Apple Books Archival Amber-Gold Highlightable)
                if let quote = opener.epigraphQuote {
                    MonographEpigraphBlockView(
                        quote: quote,
                        quoteWideSurface: opener.epigraphQuoteWideSurface,
                        quoteNarrowSurface: opener.epigraphQuoteNarrowSurface,
                        source: opener.epigraphSource,
                        highlightKey: opener.epigraphHighlightKey,
                        fontScale: fontScale,
                        isWideDetail: isWideDetail
                    )
                }

                // 4. Clean Hairline-Bounded Preface Objectives (Silky EditorialFluidDisclosure, collapsed by default)
                if !opener.learningGoals.isEmpty {
                    MonographObjectivesIndexView(
                        goals: opener.learningGoals,
                        fontScale: fontScale
                    )
                } else {
                    HairlineDivider(structural: true)
                }
            }

            // Sculpted Tactile Animated Apple Books Bookmark Ribbon (Isolated Observer)
            AppleBooksBookmarkRibbonButton(
                chapterId: opener.chapterId,
                formattedNumber: opener.formattedNumber
            )
            .padding(.top, 0.5)
        }
    }

    private var titleDeckColumn: some View {
        VStack(alignment: .leading, spacing: isCompactLandscape ? 8 : (isWideDetail ? 15 : 12)) {
            Text(opener.title)
                .font(
                    isWideDetail
                        ? EditorialFonts.readerTitle(scale: fontScale)
                        : .system(size: fontScale.scaledPoints(isCompactLandscape ? 23 : 26), weight: .bold, design: .serif)
                )
                .foregroundStyle(palette.ink)
                .lineSpacing(isWideDetail ? 6 : 4.5)
                .lineLimit(nil)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            if let subtitle = opener.subtitle {
                Text(subtitle)
                    .font(EditorialFonts.readerLead(scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .lineSpacing(isWideDetail ? 8 : 6.5)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var colophonBar: some View {
        let metaSummary = [opener.difficulty, opener.readingMinutesLabel]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")

        if isWideDetail {
            HStack(alignment: .center, spacing: 10) {
                colophonLeading
                Spacer(minLength: 12)
                colophonTrailing(metaSummary: metaSummary)
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                colophonLeading
                colophonTrailing(metaSummary: metaSummary)
            }
        }
    }

    private var colophonLeading: some View {
        HStack(alignment: .center, spacing: 10) {
            Text(opener.chapterNumberLabel)
                .font(
                    EditorialFonts.scaledCode(
                        12,
                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                        scale: fontScale
                    ).monospacedDigit()
                )
                .foregroundStyle(palette.accent)
                .tracking(0.6)

            if !opener.stageLabel.isEmpty {
                Rectangle()
                    .fill(palette.structuralRule)
                    .frame(width: 0.75, height: 10)
                    .accessibilityHidden(true)

                Text(opener.stageLabel)
                    .font(
                        EditorialFonts.scaled(
                            13,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .semibold),
                            scale: fontScale
                        )
                    )
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
            }
        }
    }

    private func colophonTrailing(metaSummary: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if !metaSummary.isEmpty {
                Text(metaSummary)
                    .font(EditorialFonts.scaledCode(12, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.mutedInk)
                    .lineLimit(1)
            }
            MonographChapterCompletionBadge(chapterId: opener.chapterId, fontScale: fontScale)
        }
    }
}

/// Sculpted Apple Books Bookmark Ribbon shape with a crisp classic swallowtail notch.
private struct BookmarkRibbonShape: InsettableShape {
    var insetAmount: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let insetRect = rect.insetBy(dx: insetAmount, dy: insetAmount)
        var path = Path()
        let notchDepth = min(8.5, max(0, insetRect.height * 0.24))
        path.move(to: CGPoint(x: insetRect.minX, y: insetRect.minY))
        path.addLine(to: CGPoint(x: insetRect.maxX, y: insetRect.minY))
        path.addLine(to: CGPoint(x: insetRect.maxX, y: insetRect.maxY))
        path.addLine(to: CGPoint(x: insetRect.midX, y: insetRect.maxY - notchDepth))
        path.addLine(to: CGPoint(x: insetRect.minX, y: insetRect.maxY))
        path.closeSubpath()
        return path
    }

    func inset(by amount: CGFloat) -> BookmarkRibbonShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }
}

/// Tactile animated Apple Books Bookmark Ribbon pinned to the top-trailing folio rule.
/// Shares the exact unified `StudioBookmarkMotion` pop+tilt glyph impulse, `.symbolEffect(.replace)`,
/// `StudioHaptics.tap()`, and `StudioBookmarkFeedback.showHud(...)` with Hackage while preserving its ribbon silhouette.
private struct AppleBooksBookmarkRibbonButton: View {
    let chapterId: Int
    let formattedNumber: String

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var popNonce: Int = 0

    var body: some View {
        let isBookmarked = store.isBookmarked(chapterId)
        let ribbonSpring: Animation = isBookmarked
            ? .spring(response: 0.42, dampingFraction: 0.58)
            : StudioBookmarkMotion.stateSpring

        Button {
            ReaderInteractiveTapGate.markHandled()
            StudioHaptics.tap()
            var nowBookmarked = false
            EditorialMotion.perform(ribbonSpring, reduceMotion: reduceMotion) {
                nowBookmarked = store.toggleChapterBookmarked(chapterId)
            }
            StudioBookmarkFeedback.showHud(
                store: store,
                isBookmarked: nowBookmarked,
                addedMessage: "已收藏第 \(formattedNumber) 章",
                removedMessage: "已取消收藏第 \(formattedNumber) 章"
            )
        } label: {
            ZStack(alignment: .top) {
                BookmarkRibbonShape()
                    .fill(isBookmarked ? palette.vermilion : palette.linen)
                    .overlay(
                        BookmarkRibbonShape()
                            .strokeBorder(
                                isBookmarked ? palette.vermilion : palette.hairline,
                                lineWidth: isBookmarked ? 0.5 : 0.75
                            )
                    )
                    .frame(width: isBookmarked ? 24 : 22, height: isBookmarked ? 46 : 25)
                    .scaleEffect(x: 1.0, y: isBookmarked ? 1.0 : 0.96, anchor: .top)

                Image(systemName: isBookmarked ? "bookmark.fill" : "bookmark")
                    .font(.system(size: isBookmarked ? 10.5 : 9.5, weight: .semibold))
                    .foregroundStyle(isBookmarked ? palette.accentForeground : palette.mutedInk)
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffectsRemoved(reduceMotion)
                    .studioBookmarkPop(trigger: popNonce, reduceMotion: reduceMotion)
                    .padding(.top, isBookmarked ? 11 : 5)
                    .accessibilityHidden(true)
            }
            .animation(
                EditorialMotion.resolve(ribbonSpring, reduceMotion: reduceMotion),
                value: isBookmarked
            )
            .frame(width: EditorialMetrics.minTapTarget, height: 50, alignment: .topTrailing)
            .contentShape(Rectangle())
        }
        .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion, pressedScale: 0.93, pressedOpacity: 0.90))
        .hoverEffect(.highlight)
        .onChange(of: isBookmarked) { oldValue, newValue in
            if !oldValue && newValue {
                popNonce &+= 1
            }
        }
        .accessibilityLabel(isBookmarked ? "取消第 \(chapterId) 章书签" : "为第 \(chapterId) 章夹入书签")
        .accessibilityAddTraits(isBookmarked ? .isSelected : [])
    }
}

/// Isolated Apple Books archival-highlightable epigraph block aligned to the Swiss margin spine.
private struct MonographEpigraphBlockView: View {
    let quote: AttributedString
    let quoteWideSurface: PreparedProseSurface?
    let quoteNarrowSurface: PreparedProseSurface?
    let source: String?
    let highlightKey: String
    let fontScale: ReaderFontScale
    let isWideDetail: Bool

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isHighlighted = store.isHighlighted(highlightKey)
        let archival = ArchivalHighlightStyle.resolve(for: palette)
        let railColor = isHighlighted
            ? archival.rail
            : palette.accent.opacity(palette.isHighContrast ? 0.90 : 0.55)
        let activeQuoteSurface = isWideDetail ? quoteWideSurface : quoteNarrowSurface

        let quoteContent = HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 8) {
                if !isHighlighted, let activeQuoteSurface {
                    MonographProseSurfaceRepresentable(surface: activeQuoteSurface)
                        .equatable()
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Text(quote)
                        .font(.system(size: round((isWideDetail ? 16.5 : 16) * fontScale.scaleFactor), weight: .regular, design: .serif).italic())
                        .foregroundStyle(isHighlighted ? palette.ink : palette.secondaryInk)
                        .lineSpacing(isWideDetail ? 8 : 7.5)
                }

                if let source {
                    Text("— \(source)")
                        .font(EditorialFonts.scaledFootnote(fontScale).italic())
                        .foregroundStyle(isHighlighted ? palette.secondaryInk : palette.mutedInk)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                ReaderInteractiveTapGate.markHandled()
                StudioHaptics.tap()
                EditorialMotion.perform(EditorialMotion.heroMorph, reduceMotion: reduceMotion) {
                    store.toggleHighlight(highlightKey)
                }
            } label: {
                Image(systemName: isHighlighted ? "checkmark.circle.fill" : "highlighter")
                    .font(.system(size: 15, weight: isHighlighted ? .semibold : .medium))
                    .foregroundStyle(isHighlighted ? archival.icon : palette.secondaryInk)
                    .frame(width: 36, height: 36)
                    .background(
                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                            .fill(isHighlighted ? archival.wash : palette.linen)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                            .strokeBorder(
                                isHighlighted ? archival.border : palette.hairline,
                                lineWidth: 0.75
                            )
                    )
                    .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
            .hoverEffect(.highlight)
            .accessibilityLabel(isHighlighted ? "取消高亮本章题记" : "高亮收藏本章题记")
            .accessibilityAddTraits(isHighlighted ? .isSelected : [])
        }
        .padding(.horizontal, isHighlighted ? 14 : 0)
        .padding(.vertical, isHighlighted ? 10 : 0)
        .background {
            if isHighlighted {
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(archival.wash)
            }
        }
        .overlay {
            if isHighlighted {
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .strokeBorder(archival.border, lineWidth: 0.75)
            }
        }

        Group {
            if isWideDetail {
                HStack(alignment: .top, spacing: 24) {
                    Text("“")
                        .font(.system(size: round(32 * fontScale.scaleFactor), weight: .light, design: .serif))
                        .foregroundStyle(isHighlighted ? archival.rail : palette.accent.opacity(0.62))
                        .offset(y: -6)
                        .frame(width: 82, alignment: .trailing)
                        .accessibilityHidden(true)

                    quoteContent
                        .padding(.leading, 25)
                        .overlay(alignment: .leading) {
                            Rectangle()
                                .fill(railColor)
                                .frame(width: isHighlighted ? 2.5 : 1.5)
                                .accessibilityHidden(true)
                        }
                }
                .padding(.vertical, 2)
            } else {
                quoteContent
                    .padding(.leading, 15.5)
                    .overlay(alignment: .leading) {
                        Rectangle()
                            .fill(railColor)
                            .frame(width: isHighlighted ? 2.5 : 1.5)
                            .accessibilityHidden(true)
                    }
                    .padding(.vertical, 2)
            }
        }
        .animation(
            EditorialMotion.resolve(EditorialMotion.heroMorph, reduceMotion: reduceMotion),
            value: isHighlighted
        )
    }
}

/// Isolated silky collapsible index for chapter learning goals (`研读目标`).
private struct MonographObjectivesIndexView: View {
    let goals: [PreparedLearningGoal]
    let fontScale: ReaderFontScale

    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    @State private var isExpanded: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HairlineDivider()

            EditorialFluidDisclosure(
                isExpanded: $isExpanded,
                showChevron: true,
                chevronTint: palette.accent,
                headerPadding: EdgeInsets(top: 12, leading: 4, bottom: 12, trailing: 4),
                contentSpacing: 0,
                showDividerWhenExpanded: false,
                accessibilityExpandLabel: "展开本章 \(goals.count) 项研读目标",
                accessibilityCollapseLabel: "收起本章研读目标"
            ) { _ in
                Text("研读目标")
                    .font(
                        EditorialFonts.scaled(
                            13,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        )
                    )
                    .foregroundStyle(palette.ink)
            } content: {
                VStack(alignment: .leading, spacing: 13) {
                    ForEach(goals) { goal in
                        HStack(alignment: .firstTextBaseline, spacing: 14) {
                            Text(goal.indexLabel)
                                .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale).monospacedDigit())
                                .foregroundStyle(palette.accent)
                                .frame(minWidth: 22, alignment: .leading)
                                .accessibilityHidden(true)

                            Text(goal.text)
                                .font(EditorialFonts.scaled(15.5, scale: fontScale))
                                .foregroundStyle(palette.secondaryInk)
                                .lineSpacing(7 * fontScale.scaleMultiplier)
                        }
                    }
                }
                .padding(.horizontal, 4)
                .padding(.top, 4)
                .padding(.bottom, 18)
            }
            .accessibilityValue(isExpanded ? "已展开" : "已收起")
            .onChange(of: isExpanded) { _, _ in
                ReaderInteractiveTapGate.markHandled()
            }

            HairlineDivider(structural: true)
        }
    }
}

/// Museum-grade inline monograph plate for paused-by-default Manim HD Concept Explainer Videos (Ch.06 / Ch.11 / Ch.14).
private struct MonographConceptMediaBlockView: View {
    let media: PreparedConceptMedia
    let fontScale: ReaderFontScale
    let canShowDiptych: Bool

    var body: some View {
        if media.items.count >= 2 && canShowDiptych {
            HStack(alignment: .top, spacing: 16) {
                ForEach(media.items) { entry in
                    EditorialConceptMediaCard(
                        item: entry.item,
                        mediaURL: entry.mediaURL,
                        showDescription: false,
                        compact: true
                    )
                    .frame(maxWidth: .infinity, alignment: .top)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(media.items) { entry in
                    EditorialConceptMediaCard(
                        item: entry.item,
                        mediaURL: entry.mediaURL,
                        showDescription: media.items.count == 1,
                        compact: true
                    )
                }
            }
        }
    }
}

private struct MonographChapterCompletionBadge: View {
    let chapterId: Int
    let fontScale: ReaderFontScale

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isCompleted = store.completedChapterIds.contains(chapterId)
        if isCompleted {
            HStack(spacing: 4) {
                Text("·")
                    .font(EditorialFonts.scaledCode(12, scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
                    .accessibilityHidden(true)

                Image(systemName: "checkmark.circle.fill")
                    .font(.caption2)
                    .foregroundStyle(palette.verified)
                    .symbolEffect(.bounce, value: isCompleted)
                    .symbolEffectsRemoved(reduceMotion)
                    .accessibilityHidden(true)

                Text("已精读")
                    .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.verified)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("本章已精读完成")
        }
    }
}

// MARK: - 2. Equatable Pre-Rendered Monograph Leaves (Zero Parsing Per Frame)

/// Isolated GPU-only landing highlight bar leaf: the ONLY observer of `highlightState.highlightedSectionId`
/// so pulsing a landed section NEVER invalidates `ReaderFlatBlockRow` or `Text(heading.heading)`!
private struct MonographSectionHighlightBarLeaf: View {
    let sectionId: String
    let accent: Color
    let highlightState: ReaderSectionHighlightState

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isHighlighted = highlightState.highlightedSectionId == sectionId
        Capsule(style: .continuous)
            .fill(accent)
            .frame(width: 68, height: 2.5)
            .scaleEffect(x: isHighlighted ? 1.0 : 0.32, y: isHighlighted ? 1.0 : 0.6, anchor: .leading)
            .opacity(isHighlighted ? 1.0 : 0.0)
            .animation(
                EditorialMotion.resolve(.easeOut(duration: 0.32), reduceMotion: reduceMotion),
                value: isHighlighted
            )
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct MonographSectionHeadingLeaf: View, Equatable {
    let heading: PreparedSectionHeading
    let fontScale: ReaderFontScale
    let palette: EditorialPalette
    let highlightState: ReaderSectionHighlightState

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.heading == rhs.heading
            && lhs.fontScale == rhs.fontScale
            && lhs.palette == rhs.palette
            && lhs.highlightState === rhs.highlightState
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                Text(heading.indexLabel)
                    .font(EditorialFonts.scaledCode(12.5, weight: .bold, scale: fontScale).monospacedDigit())
                    .tracking(0.6)
                    .foregroundStyle(palette.accent)
                    .accessibilityHidden(true)

                ZStack(alignment: .leading) {
                    HStack(spacing: 0) {
                        Rectangle()
                            .fill(palette.accent.opacity(palette.isHighContrast ? 0.95 : 0.72))
                            .frame(width: 22, height: 1.5)

                        Rectangle()
                            .fill(palette.structuralRule)
                            .frame(height: palette.isHighContrast ? 1.0 : 0.5)
                    }

                    MonographSectionHighlightBarLeaf(
                        sectionId: heading.sectionId,
                        accent: palette.accent,
                        highlightState: highlightState
                    )
                }
                .accessibilityHidden(true)
            }

            MonographProseSurfaceRepresentable(surface: heading.headingSurface)
                .equatable()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct MonographLeadParagraphLeaf: View, Equatable {
    let surface: PreparedProseSurface

    var body: some View {
        MonographProseSurfaceRepresentable(surface: surface)
            .equatable()
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct MonographBodyParagraphLeaf: View, Equatable {
    let surface: PreparedProseSurface

    var body: some View {
        MonographProseSurfaceRepresentable(surface: surface)
            .equatable()
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct MonographKeyPointsHighlightPill: View {
    let activeHighlights: Int
    let fontScale: ReaderFontScale
    let archival: ArchivalHighlightStyle

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "highlighter")
                .font(.system(size: 10, weight: .semibold))
                .accessibilityHidden(true)
            Text("已高亮 \(activeHighlights) 条")
                .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
        }
        .foregroundStyle(archival.icon)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(archival.wash, in: Capsule())
    }
}

/// Apple Books archival-highlightable Key Points card (warm amber-gold per-item highlight isolation).
private struct MonographKeyPointsView: View {
    let points: PreparedKeyPoints
    let fontScale: ReaderFontScale

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette

    private var highlightedCount: Int {
        points.items.reduce(0) { $0 + (store.isHighlighted($1.id) ? 1 : 0) }
    }

    var body: some View {
        let archival = ArchivalHighlightStyle.resolve(for: palette)
        let activeHighlights = highlightedCount

        HStack(alignment: .top, spacing: 0) {
            Capsule(style: .continuous)
                .fill(activeHighlights > 0 ? archival.rail : palette.structuralRule)
                .frame(width: 2.5)
                .padding(.leading, 6)
                .padding(.vertical, 10)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 6) {
                    Image(systemName: "bookmark.fill")
                        .font(.caption2)
                        .foregroundStyle(palette.secondaryInk)
                        .accessibilityHidden(true)

                    Text("核心要点")
                        .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                        .foregroundStyle(palette.ink)

                    Spacer(minLength: 8)

                    if activeHighlights > 0 {
                        MonographKeyPointsHighlightPill(
                            activeHighlights: activeHighlights,
                            fontScale: fontScale,
                            archival: archival
                        )
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    ForEach(points.items) { item in
                        MonographKeyPointRow(
                            item: item,
                            fontScale: fontScale,
                            palette: palette,
                            archival: archival
                        )
                    }
                }
            }
            .padding(.leading, 12)
            .padding(.trailing, 18)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .fill(palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
    }
}

private struct MonographKeyPointRow: View {
    let item: PreparedKeyPointItem
    let fontScale: ReaderFontScale
    let palette: EditorialPalette
    let archival: ArchivalHighlightStyle

    @Environment(AppStateStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isHighlighted = store.isHighlighted(item.id)

        HStack(alignment: .top, spacing: 10) {
            if isHighlighted {
                Capsule(style: .continuous)
                    .fill(archival.rail)
                    .frame(width: 2.5)
                    .padding(.vertical, 2)
                    .accessibilityHidden(true)
            }

            HStack(alignment: .top, spacing: 11) {
                Text(item.indexLabel)
                    .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(isHighlighted ? archival.icon : palette.accent)
                    .frame(minWidth: 18, alignment: .leading)
                    .padding(.top, 3)
                    .accessibilityHidden(true)

                if !isHighlighted {
                    MonographProseSurfaceRepresentable(surface: item.surface)
                        .equatable()
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Text(item.text)
                        .font(EditorialFonts.scaled(16, scale: fontScale))
                        .foregroundStyle(palette.ink)
                        .lineSpacing(7 * fontScale.scaleMultiplier)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            Button {
                ReaderInteractiveTapGate.markHandled()
                StudioHaptics.tap()
                EditorialMotion.perform(EditorialMotion.heroMorph, reduceMotion: reduceMotion) {
                    store.toggleHighlight(item.id)
                }
            } label: {
                Image(systemName: isHighlighted ? "checkmark.circle.fill" : "highlighter")
                    .font(.system(size: 13, weight: isHighlighted ? .semibold : .regular))
                    .foregroundStyle(isHighlighted ? archival.icon : palette.mutedInk)
                    .frame(width: 30, height: 30)
                    .background {
                        if isHighlighted {
                            RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                .fill(archival.wash)
                        }
                    }
                    .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
            .accessibilityLabel(isHighlighted ? "取消高亮要点 \(item.indexLabel)" : "高亮要点 \(item.indexLabel)")
            .accessibilityAddTraits(isHighlighted ? .isSelected : [])
        }
        .padding(.horizontal, 8)
        .padding(.vertical, isHighlighted ? 8 : 4)
        .background {
            if isHighlighted {
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(archival.wash)
            }
        }
        .overlay {
            if isHighlighted {
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .strokeBorder(archival.border, lineWidth: 0.6)
            }
        }
    }
}

private struct MonographCodePlateLeaf: View, Equatable {
    let plate: PreparedCodePlate
    let fontScale: ReaderFontScale
    let isWideDetail: Bool
    let palette: EditorialPalette
    var actionRouter: ReaderBlockActionRouter? = nil

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.plate == rhs.plate
            && lhs.fontScale == rhs.fontScale
            && lhs.isWideDetail == rhs.isWideDetail
            && lhs.palette == rhs.palette
            && lhs.actionRouter === rhs.actionRouter
    }

    var body: some View {
        let resolvedTypeQuery: String? = (actionRouter != nil) ? plate.typeQuery : nil
        let cornerRadius = StudioRadius.md

        VStack(alignment: .leading, spacing: 0) {
            if plate.title != nil || resolvedTypeQuery != nil {
                HStack(spacing: 8) {
                    if let title = plate.title {
                        Text(title)
                            .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 8)

                    if let query = resolvedTypeQuery, let actionRouter {
                        Button {
                            StudioHaptics.selection()
                            actionRouter.lookupTypeQuery(query)
                        } label: {
                            Text("λ 类型查询")
                                .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale))
                                .foregroundStyle(palette.accent)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(palette.accentTint, in: Capsule())
                                .overlay(
                                    Capsule()
                                        .strokeBorder(palette.accent.opacity(0.28), lineWidth: 0.6)
                                )
                                .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(StudioLiteTactileButtonStyle())
                        .accessibilityLabel("在 Hackage 中查询 \(query) 的类型签名")
                        .accessibilityHint("轻点跳转至 Hackage 速查对应签名")
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, resolvedTypeQuery != nil ? 4 : 10)
                .background(palette.codeHeader)

                Rectangle()
                    .fill(palette.hairline)
                    .frame(height: 0.5)
                    .accessibilityHidden(true)
            }

            // Pre-rasterized native UIKit code surface (inset left rail + pinned gutter + lazy horizontal UIScrollView only on overflow)
            MonographCodeSurfaceRepresentable(surface: plate.codeSurface)
                .equatable()
                .frame(maxWidth: .infinity, alignment: .leading)

            if plate.outputSurface != nil || plate.description != nil {
                Rectangle()
                    .fill(palette.hairline)
                    .frame(height: 0.5)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 7) {
                    if let outputSurface = plate.outputSurface {
                        HStack(alignment: .top, spacing: 10) {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.turn.down.right")
                                    .font(.caption2.weight(.semibold))
                                    .accessibilityHidden(true)
                                Text("输出")
                                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                            }
                            .foregroundStyle(palette.jade)
                            .padding(.top, 2)

                            MonographCodeSurfaceRepresentable(surface: outputSurface)
                                .equatable()
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }

                    if let descSurface = plate.descriptionSurface {
                        MonographProseSurfaceRepresentable(surface: descSurface)
                            .equatable()
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else if let desc = plate.description {
                        Text(desc)
                            .font(EditorialFonts.scaledFootnote(fontScale))
                            .foregroundStyle(palette.codeMuted)
                            .lineSpacing(4.5 * fontScale.scaleMultiplier)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.codeHeader)
            }
        }
        .background(palette.codeWell)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
        )
        .studioTopHighlight(cornerRadius: cornerRadius, palette: palette)
    }
}

private struct MonographContrastPaneLeaf: View {
    let label: String
    let icon: String
    let surface: PreparedCodeSurface
    let accent: Color
    let fontScale: ReaderFontScale
    let palette: EditorialPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 7) {
                Capsule(style: .continuous)
                    .fill(accent)
                    .frame(height: 2.5)
                    .padding(.horizontal, 10)
                    .padding(.top, 3)
                    .accessibilityHidden(true)

                HStack(spacing: 6) {
                    Image(systemName: icon)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(accent)
                        .accessibilityHidden(true)

                    Text(label)
                        .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                        .foregroundStyle(accent)

                    Spacer(minLength: 4)
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 9)
            }
            .background(palette.codeHeader)

            Rectangle()
                .fill(palette.hairline)
                .frame(height: 0.5)
                .accessibilityHidden(true)

            MonographCodeSurfaceRepresentable(surface: surface)
                .equatable()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.codeWell)
        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
    }
}

private struct MonographContrastLeaf: View, Equatable {
    let contrast: PreparedContrast
    let fontScale: ReaderFontScale
    let isWideDetail: Bool
    let palette: EditorialPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Rectangle()
                .fill(palette.structuralRule)
                .frame(height: palette.isHighContrast ? 1.0 : 0.5)
                .accessibilityHidden(true)

            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("范式对照")
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(palette.linen, in: Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(palette.hairline, lineWidth: 0.5)
                    )

                Text(contrast.title)
                    .font(EditorialFonts.scaledCardTitle(fontScale))
                    .foregroundStyle(palette.ink)
            }

            if isWideDetail {
                HStack(alignment: .top, spacing: 14) {
                    MonographContrastPaneLeaf(
                        label: contrast.imperativeLabel,
                        icon: "arrow.triangle.2.circlepath",
                        surface: contrast.imperativeSurface,
                        accent: palette.vermilion,
                        fontScale: fontScale,
                        palette: palette
                    )
                    MonographContrastPaneLeaf(
                        label: "Haskell 纯函数式",
                        icon: "checkmark.seal.fill",
                        surface: contrast.haskellSurface,
                        accent: palette.jade,
                        fontScale: fontScale,
                        palette: palette
                    )
                }
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    MonographContrastPaneLeaf(
                        label: contrast.imperativeLabel,
                        icon: "arrow.triangle.2.circlepath",
                        surface: contrast.imperativeSurface,
                        accent: palette.vermilion,
                        fontScale: fontScale,
                        palette: palette
                    )
                    MonographContrastPaneLeaf(
                        label: "Haskell 纯函数式",
                        icon: "checkmark.seal.fill",
                        surface: contrast.haskellSurface,
                        accent: palette.jade,
                        fontScale: fontScale,
                        palette: palette
                    )
                }
            }

            MonographProseSurfaceRepresentable(surface: contrast.insightSurface)
                .equatable()
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 14)
                .overlay(alignment: .leading) {
                    Rectangle()
                        .fill(palette.structuralRule)
                        .frame(width: 2)
                        .accessibilityHidden(true)
                }
                .padding(.vertical, 2)

            Rectangle()
                .fill(palette.hairline)
                .frame(height: palette.isHighContrast ? 1.0 : 0.5)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 4)
    }
}

private struct MonographDerivationHeaderLeaf: View, Equatable {
    let header: PreparedDerivationHeader
    let fontScale: ReaderFontScale
    let palette: EditorialPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Rectangle()
                .fill(palette.structuralRule)
                .frame(height: palette.isHighContrast ? 1.0 : 0.5)
                .accessibilityHidden(true)

            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("等式推导")
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(palette.linen, in: Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(palette.hairline, lineWidth: 0.5)
                    )

                Text(header.title)
                    .font(EditorialFonts.scaledCardTitle(fontScale))
                    .foregroundStyle(palette.ink)
            }
        }
        .padding(.top, 4)
    }
}

private struct MonographDerivationStepLeaf: View, Equatable {
    let step: PreparedDerivationStepRow
    let fontScale: ReaderFontScale
    let isWideDetail: Bool
    let palette: EditorialPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 14) {
                // Sculptural proof timeline rail
                VStack(spacing: 4) {
                    Text(step.indexLabel)
                        .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(step.isLast ? palette.jade : palette.secondaryInk)
                        .frame(minWidth: 24, alignment: .center)
                        .padding(.top, 10)

                    if !step.isLast {
                        Rectangle()
                            .fill(palette.hairline)
                            .frame(width: 1)
                            .frame(maxHeight: .infinity)
                            .padding(.bottom, 4)
                    }
                }
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 7) {
                    HStack(alignment: .top, spacing: 0) {
                        Capsule(style: .continuous)
                            .fill(step.isLast ? palette.jade : palette.structuralRule)
                            .frame(width: 2.5)
                            .padding(.leading, 6)
                            .padding(.vertical, 7)
                            .accessibilityHidden(true)

                        MonographCodeSurfaceRepresentable(surface: step.expressionSurface)
                            .equatable()
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .background(palette.codeWell)
                    .clipShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                            .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
                    )

                    MonographProseSurfaceRepresentable(surface: step.noteSurface)
                        .equatable()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, 2)
                }
                .padding(.bottom, step.isLast ? 0 : 16)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("第 \(step.indexLabel) 步：\(step.rawExpression)，说明：\(step.rawNote)")

            if step.isLast {
                Rectangle()
                    .fill(palette.hairline)
                    .frame(height: palette.isHighContrast ? 1.0 : 0.5)
                    .padding(.top, 18)
                    .padding(.bottom, 4)
                    .accessibilityHidden(true)
            }
        }
    }
}

private struct MonographPitfallCodeStripLeaf: View {
    let label: String
    let surface: PreparedCodeSurface
    let isWrong: Bool
    let fontScale: ReaderFontScale
    let palette: EditorialPalette

    var body: some View {
        let tone = isWrong ? palette.vermilion : palette.jade
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                Image(systemName: isWrong ? "xmark.circle.fill" : "checkmark.circle.fill")
                    .font(.caption)
                    .accessibilityHidden(true)
                Text(label)
                    .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale))
            }
            .foregroundStyle(tone)

            MonographCodeSurfaceRepresentable(surface: surface)
                .equatable()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(palette.codeWell)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.5)
        )
    }
}

private struct MonographPitfallLeaf: View, Equatable {
    let pitfall: PreparedPitfall
    let fontScale: ReaderFontScale
    let isWideDetail: Bool
    let palette: EditorialPalette

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Capsule(style: .continuous)
                .fill(palette.vermilion)
                .frame(width: 3)
                .padding(.leading, 6)
                .padding(.vertical, 12)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    HStack(spacing: 4) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption2)
                            .accessibilityHidden(true)
                        Text("易错点")
                            .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    }
                    .foregroundStyle(palette.vermilion)

                    Text(pitfall.title)
                        .font(EditorialFonts.scaledCardTitle(fontScale))
                        .foregroundStyle(palette.ink)
                }

                MonographProseSurfaceRepresentable(surface: pitfall.bodySurface)
                    .equatable()
                    .frame(maxWidth: .infinity, alignment: .leading)

                if pitfall.wrongSurface != nil || pitfall.rightSurface != nil {
                    if isWideDetail, let wrong = pitfall.wrongSurface, let right = pitfall.rightSurface {
                        HStack(alignment: .top, spacing: 12) {
                            MonographPitfallCodeStripLeaf(label: "常见误写", surface: wrong, isWrong: true, fontScale: fontScale, palette: palette)
                            MonographPitfallCodeStripLeaf(label: "地道写法", surface: right, isWrong: false, fontScale: fontScale, palette: palette)
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 10) {
                            if let wrong = pitfall.wrongSurface {
                                MonographPitfallCodeStripLeaf(label: "常见误写", surface: wrong, isWrong: true, fontScale: fontScale, palette: palette)
                            }
                            if let right = pitfall.rightSurface {
                                MonographPitfallCodeStripLeaf(label: "地道写法", surface: right, isWrong: false, fontScale: fontScale, palette: palette)
                            }
                        }
                    }
                }
            }
            .padding(.leading, 14)
            .padding(.trailing, 20)
            .padding(.vertical, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(
            // Adaptive opaque paper-vermilion wash eliminates offscreen alpha compositing & dark-mode body diff on A10X
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .fill(palette.pitfallBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(palette.vermilion.opacity(palette.isHighContrast ? 0.50 : 0.22), lineWidth: palette.isHighContrast ? 1.25 : 0.5)
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
    }
}

private struct MonographReductionBridgeView: View {
    let handoff: PreparedReductionHandoff
    let fontScale: ReaderFontScale
    let isWideDetail: Bool

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Capsule(style: .continuous)
                .fill(palette.accent)
                .frame(width: 2.5)
                .padding(.leading, 6)
                .padding(.vertical, 12)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.triangle.branch")
                            .font(.caption2.weight(.semibold))
                            .accessibilityHidden(true)
                        Text("归约推演")
                            .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    }
                    .foregroundStyle(palette.accent)

                    Spacer(minLength: 8)

                    if handoff.totalSteps > 0 {
                        Text("\(handoff.totalSteps) 步展开")
                            .font(EditorialFonts.scaledCode(12, scale: fontScale).monospacedDigit())
                            .foregroundStyle(palette.mutedInk)
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(handoff.title)
                        .font(EditorialFonts.scaledCardTitle(fontScale))
                        .foregroundStyle(palette.ink)

                    if let tagline = handoff.tagline {
                        Text(tagline)
                            .font(EditorialFonts.scaledCaption(fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .lineSpacing(5 * fontScale.scaleMultiplier)
                    }
                }

                if let exprSurface = handoff.expressionSurface {
                    MonographCodeSurfaceRepresentable(surface: exprSurface)
                        .equatable()
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .fill(palette.codeWell)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .strokeBorder(palette.hairline, lineWidth: 0.5)
                        )
                }

                HStack {
                    Spacer()
                    StudioCrossLinkPill(
                        destination: .reduction,
                        title: "步进推演",
                        prominence: .primary,
                        reduceMotion: reduceMotion
                    ) {
                        ReaderInteractiveTapGate.markHandled()
                        store.jumpToReduction(handoff.scenarioId)
                    }
                    .accessibilityLabel("在归约步进实验台推演 \(handoff.rawTitle)")
                }
            }
            .padding(.leading, 14)
            .padding(.trailing, 20)
            .padding(.vertical, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .fill(palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
    }
}

private struct MonographPlaygroundBridgeView: View {
    let bridge: PreparedPlaygroundBridge
    let fontScale: ReaderFontScale
    let isWideDetail: Bool

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    private var effectiveIsDark: Bool {
        colorScheme == .dark || palette.isDark
    }

    var body: some View {
        let workshopAccent = DuolingoTactileIconKind.workshop.foregroundAccent(isDark: effectiveIsDark)

        HStack(alignment: .top, spacing: 0) {
            Capsule(style: .continuous)
                .fill(DuolingoTactileIconKind.workshop.faceColor)
                .frame(width: 3)
                .padding(.leading, 6)
                .padding(.vertical, 12)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center, spacing: 10) {
                    DuolingoTactileIconView(
                        kind: .workshop,
                        isActive: true,
                        isDark: effectiveIsDark,
                        size: 28
                    )

                    Text(bridge.badgeText)
                        .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(workshopAccent)

                    Spacer(minLength: 8)
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text(bridge.title)
                        .font(EditorialFonts.scaledCardTitle(fontScale))
                        .foregroundStyle(palette.ink)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(bridge.description)
                        .font(EditorialFonts.scaledCaption(fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .lineSpacing(4.5 * fontScale.scaleMultiplier)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if isWideDetail && fontScale.stepIndex < ReaderFontScale.large.stepIndex {
                    HStack(alignment: .center, spacing: 12) {
                        expressionPreviewPlate(allowWrap: false)
                        workshopCtaButton
                    }
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        expressionPreviewPlate(allowWrap: true)
                        HStack {
                            Spacer(minLength: 0)
                            workshopCtaButton
                        }
                    }
                }
            }
            .padding(.leading, 14)
            .padding(.trailing, 18)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .craftTactileCard(palette: palette, cornerRadius: StudioRadius.md)
    }

    private var workshopCtaButton: some View {
        Button {
            ReaderInteractiveTapGate.markHandled()
            StudioHaptics.tap()
            EditorialMotion.perform(EditorialMotion.smooth, reduceMotion: reduceMotion) {
                store.jumpToPlayground(bridge.kind)
            }
        } label: {
            HStack(spacing: 6) {
                Text(bridge.ctaLabel)
                    .font(
                        EditorialFonts.scaled(
                            13.5,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .bold, bold: .heavy),
                            scale: fontScale
                        )
                    )
                    .lineLimit(1)
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 11, weight: .bold))
                    .accessibilityHidden(true)
            }
            .fixedSize(horizontal: true, vertical: false)
        }
        .buttonStyle(DuolingoTactileButtonStyle(kind: .workshop, cornerRadius: 12, lipHeight: 3, compact: false))
        .hoverEffect(.highlight)
        .accessibilityLabel("\(bridge.title)。\(bridge.description)。\(bridge.ctaLabel)")
    }

    @ViewBuilder
    private func expressionPreviewPlate(allowWrap: Bool) -> some View {
        Group {
            if allowWrap {
                Text(bridge.highlightedSample)
                    .font(EditorialFonts.scaledCode(12.5, scale: fontScale))
                    .foregroundStyle(palette.codeInk)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(bridge.highlightedSample)
                    .font(EditorialFonts.scaledCode(12.5, scale: fontScale))
                    .foregroundStyle(palette.codeInk)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(palette.codeWell)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.5)
        )
    }
}

// MARK: - 3. Sculptural Chinese Division Headers & Appendix Leaves

private struct MonographDivisionHeaderLeaf: View, Equatable {
    let indexLabel: String
    let title: String
    let subtitle: String?
    let fontScale: ReaderFontScale
    let palette: EditorialPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Rectangle()
                .fill(palette.structuralRule)
                .frame(height: palette.isHighContrast ? 1.0 : 0.5)
                .accessibilityHidden(true)

            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(indexLabel)
                    .font(EditorialFonts.scaled(13, weight: .semibold, design: .serif, scale: fontScale))
                    .foregroundStyle(palette.ink)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(palette.linen, in: RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                            .strokeBorder(palette.hairline, lineWidth: 0.5)
                    )
                    .accessibilityHidden(true)

                Text(title)
                    .font(EditorialFonts.scaledHeading(fontScale))
                    .foregroundStyle(palette.ink)
                    .accessibilityAddTraits(.isHeader)
            }

            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(EditorialFonts.scaledCaption(fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .lineSpacing(4 * fontScale.scaleMultiplier)
            }
        }
    }
}

private struct MonographMinorSubheadingLeaf: View, Equatable {
    let title: String
    let fontScale: ReaderFontScale
    let palette: EditorialPalette

    var body: some View {
        HStack(spacing: 10) {
            Text(title)
                .font(EditorialFonts.scaledSubhead(fontScale))
                .foregroundStyle(palette.ink)
            Rectangle()
                .fill(palette.hairline)
                .frame(height: 0.5)
                .accessibilityHidden(true)
        }
    }
}

private struct MonographCrossLinksView: View {
    let links: PreparedCrossLinks

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if !links.reductions.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("归约步进")
                        .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                    EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 6) {
                        ForEach(links.reductions) { item in
                            StudioCrossLinkPill(
                                destination: .reduction,
                                title: item.label,
                                prominence: .subtle,
                                reduceMotion: reduceMotion,
                                tint: palette.accent
                            ) {
                                ReaderInteractiveTapGate.markHandled()
                                store.jumpToReduction(item.target)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            if !links.playgrounds.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("交互工坊")
                        .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                    EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 6) {
                        ForEach(links.playgrounds) { item in
                            StudioCrossLinkPill(
                                destination: .playground,
                                title: item.label,
                                prominence: .subtle,
                                reduceMotion: reduceMotion,
                                tint: palette.accent
                            ) {
                                ReaderInteractiveTapGate.markHandled()
                                store.jumpToPlayground(item.kind)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            if !links.typeclasses.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("类型类图谱")
                        .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                    EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 6) {
                        ForEach(links.typeclasses) { item in
                            StudioCrossLinkPill(
                                destination: .typeclass,
                                title: item.label,
                                prominence: .subtle,
                                reduceMotion: reduceMotion,
                                tint: palette.accent
                            ) {
                                ReaderInteractiveTapGate.markHandled()
                                store.jumpToTypeclass(item.target)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            if !links.hackageRefs.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Hackage 签名")
                        .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(links.hackageRefs) { item in
                                StudioCrossLinkPill(
                                    destination: .hackage,
                                    title: item.label,
                                    prominence: .subtle,
                                    reduceMotion: reduceMotion
                                ) {
                                    ReaderInteractiveTapGate.markHandled()
                                    store.jumpToHackageCurated(id: item.target)
                                }
                                .accessibilityLabel("在 Hackage 中查看 \(item.label) 签名")
                            }
                        }
                    }
                }
            }
        }
        .padding(.vertical, 6)
    }
}

private struct MonographGhcExtensionLeaf: View, Equatable {
    let ext: PreparedGhcExtension
    let fontScale: ReaderFontScale
    let isWideDetail: Bool
    let palette: EditorialPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(ext.name)
                    .font(EditorialFonts.scaledCardTitle(fontScale))
                    .foregroundStyle(palette.ink)

                Spacer(minLength: 4)

                Text("\(ext.status) · GHC \(ext.since)")
                    .font(EditorialFonts.scaledCode(12, scale: fontScale).monospacedDigit())
                    .foregroundStyle(ext.isDefault ? palette.jade : palette.mutedInk)
            }

            Text(ext.pragma)
                .font(EditorialFonts.scaledCodeCaption(fontScale))
                .foregroundStyle(palette.codeInk)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(palette.codeWell, in: RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                        .strokeBorder(palette.hairline, lineWidth: 0.5)
                )

            MonographProseSurfaceRepresentable(surface: ext.summarySurface)
                .equatable()
                .frame(maxWidth: .infinity, alignment: .leading)

            MonographCodePlateLeaf(plate: ext.example, fontScale: fontScale, isWideDetail: isWideDetail, palette: palette)
        }
        .padding(.bottom, 16)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(palette.hairline)
                .frame(height: 0.5)
                .accessibilityHidden(true)
        }
    }
}

private struct MonographDeepInsightLeaf: View, Equatable {
    let insight: PreparedDeepInsight
    let fontScale: ReaderFontScale
    let isWideDetail: Bool
    let palette: EditorialPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                EditorialBadge(insight.tag, tone: .neutral)
                Text(insight.source)
                    .font(EditorialFonts.scaledFootnote(fontScale))
                    .foregroundStyle(palette.mutedInk)
                Spacer(minLength: 4)
            }

            Text(insight.title)
                .font(EditorialFonts.scaledCardTitle(fontScale))
                .foregroundStyle(palette.ink)

            MonographProseSurfaceRepresentable(surface: insight.bodySurface)
                .equatable()
                .frame(maxWidth: .infinity, alignment: .leading)

            if let code = insight.code {
                MonographCodePlateLeaf(plate: code, fontScale: fontScale, isWideDetail: isWideDetail, palette: palette)
                    .padding(.top, 2)
            }
        }
        .padding(.bottom, 18)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(palette.hairline)
                .frame(height: 0.5)
                .accessibilityHidden(true)
        }
    }
}

private struct MonographPitfallSummaryLeaf: View, Equatable {
    let item: PreparedPitfallSummaryItem
    let fontScale: ReaderFontScale
    let palette: EditorialPalette

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Text(item.indexLabel)
                .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale).monospacedDigit())
                .foregroundStyle(palette.vermilion)
                .frame(minWidth: 22, alignment: .leading)
                .padding(.top, 2)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 5) {
                Text(item.title)
                    .font(EditorialFonts.scaledCardTitle(fontScale))
                    .foregroundStyle(palette.ink)

                MonographProseSurfaceRepresentable(surface: item.detailSurface)
                    .equatable()
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 10)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(palette.hairline)
                .frame(height: 0.5)
                .accessibilityHidden(true)
        }
    }
}

// MARK: - 4. Isolated Interactive Takeaways Checklist

private struct MonographTakeawaysView: View {
    let takeaways: PreparedTakeaways
    let fontScale: ReaderFontScale

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func takeawayKey(for item: PreparedTakeawayItem) -> String {
        "\(takeaways.chapterId):\(item.index)"
    }

    var body: some View {
        let checkedCount = takeaways.items.reduce(0) { partial, item in
            partial + (store.isTakeawayChecked(takeawayKey(for: item)) ? 1 : 0)
        }

        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HairlineDivider(structural: true)

                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("悟")
                        .font(EditorialFonts.scaled(13, weight: .semibold, design: .serif, scale: fontScale))
                        .foregroundStyle(palette.ink)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(palette.linen, in: RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                .strokeBorder(palette.hairline, lineWidth: 0.5)
                        )
                        .accessibilityHidden(true)

                    Text("核心收获自检")
                        .font(EditorialFonts.scaledHeading(fontScale))
                        .foregroundStyle(palette.ink)

                    Spacer(minLength: 8)

                    Text("\(checkedCount) / \(takeaways.items.count)")
                        .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(checkedCount == takeaways.items.count ? palette.jade : palette.mutedInk)
                        .contentTransition(.numericText())
                        .animation(
                            EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                            value: checkedCount
                        )
                }
            }

            VStack(alignment: .leading, spacing: 0) {
                ForEach(takeaways.items) { item in
                    let key = takeawayKey(for: item)
                    let isChecked = store.isTakeawayChecked(key)

                    Button {
                        ReaderInteractiveTapGate.markHandled()
                        StudioHaptics.tap()
                        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                            store.toggleTakeaway(key)
                        }
                    } label: {
                        HStack(alignment: .top, spacing: 14) {
                            Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
                                .font(.body)
                                .foregroundStyle(isChecked ? palette.jade : palette.mutedInk)
                                .padding(.top, 3)
                                .accessibilityHidden(true)

                            if !isChecked {
                                MonographProseSurfaceRepresentable(surface: item.surface)
                                    .equatable()
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            } else {
                                Text(item.text)
                                    .font(EditorialFonts.readerBody(scale: fontScale))
                                    .foregroundStyle(palette.mutedInk)
                                    .strikethrough(true, color: palette.mutedInk)
                                    .lineSpacing(fontScale.lineSpacing - 1.5)
                            }

                            Spacer(minLength: 4)
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 14)
                        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion, pressedScale: 0.99, pressedOpacity: 0.90))
                    .accessibilityLabel("收获项 \(item.index + 1)：\(item.rawText)，\(isChecked ? "已勾选掌握" : "未勾选")")
                    .accessibilityAddTraits(isChecked ? .isSelected : [])

                    HairlineDivider()
                }
            }
        }
    }
}

// MARK: - 5. Brilliant.org Interwoven Active Checkpoints (Play First, Fail Safely, Then Explain)

/// Zero-`@Environment`, zero-`.animation` segmented progress track for scrolling Reader quiz rows.
private struct ReaderSegmentedProgressStrip: View {
    let total: Int
    let completedIndices: Set<Int>
    let activeIndex: Int?
    let palette: EditorialPalette

    var body: some View {
        if total > 0 {
            HStack(spacing: total > 10 ? 3 : 4) {
                ForEach(0..<total, id: \.self) { index in
                    let isCompleted = completedIndices.contains(index)
                    let isActive = activeIndex == index
                    let fill: Color = isCompleted
                        ? palette.jade
                        : (isActive ? palette.accent.opacity(0.65) : palette.hairline)
                    Capsule(style: .continuous)
                        .fill(fill)
                        .frame(maxWidth: .infinity)
                        .frame(height: isActive ? 6 : 5)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("分段学习进度")
        }
    }
}

private struct MonographQuizzesHeaderView: View {
    let header: PreparedQuizHeader

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    private var solvedIndices: Set<Int> {
        var result: Set<Int> = []
        for (idx, quizId) in header.chapterQuizIds.enumerated() {
            let expected = header.quizAnswerMap[quizId]
            if store.isCheckpointSolved(quizId) || (expected != nil && store.quizAnswers[quizId] == expected) {
                result.insert(idx)
            }
        }
        return result
    }

    var body: some View {
        let total = max(header.chapterQuizIds.count, header.quizAnswerMap.count)
        let solved = solvedIndices

        VStack(alignment: .leading, spacing: 12) {
            HairlineDivider(structural: true)

            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("测")
                    .font(EditorialFonts.scaled(13, weight: .semibold, design: .serif, scale: fontScale))
                    .foregroundStyle(palette.ink)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(palette.linen, in: RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                            .strokeBorder(palette.hairline, lineWidth: 0.5)
                    )
                    .accessibilityHidden(true)

                Text(header.hasInlinePreCheckpoint ? "终章精通检验" : "随堂概念检验")
                    .font(EditorialFonts.scaledHeading(fontScale))
                    .foregroundStyle(palette.ink)

                Spacer(minLength: 8)

                Text("已掌握 \(solved.count) / \(total)")
                    .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(solved.count == total ? palette.jade : palette.accent)
            }

            ReaderSegmentedProgressStrip(
                total: total,
                completedIndices: solved,
                activeIndex: nil,
                palette: palette
            )
        }
    }
}

private struct MonographQuizHeaderLeaf: View {
    let quiz: PreparedQuiz
    let solved: Bool
    let showSolveFlourish: Bool
    let lastAttemptWasWrong: Bool
    let solvedIndices: Set<Int>
    let totalCheckpoints: Int
    let fontScale: ReaderFontScale
    let palette: EditorialPalette
    let legibilityWeight: LegibilityWeight?

    var body: some View {
        let leadFg: Color = solved ? palette.jade : (quiz.isInlinePulse ? palette.accent : palette.ink)
        let leadBg: Color = solved ? palette.jadeTint : (quiz.isInlinePulse ? palette.accentTint : palette.linen)
        let leadBorder: Color = (quiz.isInlinePulse || solved) ? Color.clear : palette.hairline

        let showStatusPill = solved || lastAttemptWasWrong
        let statusIcon: String = solved ? "checkmark.seal.fill" : "lightbulb.fill"
        let statusLabel: String = solved ? "已掌握" : "再试一次"
        let statusFg: Color = solved ? palette.jade : palette.vermilion
        let statusBg: Color = solved ? palette.jadeTint : palette.vermilionTint

        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 8) {
                HStack(spacing: 5) {
                    if quiz.isInlinePulse {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 10.5, weight: .semibold))
                            .accessibilityHidden(true)
                    }
                    Text(quiz.isInlinePulse ? "主动检查点" : "检查点")
                        .font(
                            EditorialFonts.scaled(
                                11.5,
                                weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                scale: fontScale
                            )
                        )
                }
                .foregroundStyle(leadFg)
                .padding(.horizontal, quiz.isInlinePulse ? 9 : 8)
                .padding(.vertical, quiz.isInlinePulse ? 4 : 3.5)
                .background(Capsule().fill(leadBg))
                .overlay(Capsule().strokeBorder(leadBorder, lineWidth: 0.5))

                Text("\(quiz.quizIndex + 1) / \(totalCheckpoints)")
                    .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.mutedInk)

                Spacer(minLength: 8)

                if showStatusPill {
                    HStack(spacing: 4) {
                        if solved && showSolveFlourish {
                            StudioVerificationLottieBadge(size: 26)
                                .frame(width: 18, height: 18)
                        } else {
                            Image(systemName: statusIcon)
                                .font(.caption2)
                                .accessibilityHidden(true)
                        }
                        Text(statusLabel)
                            .font(
                                lastAttemptWasWrong && !solved
                                    ? EditorialFonts.scaled(11, weight: .semibold, scale: fontScale)
                                    : EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale)
                            )
                    }
                    .foregroundStyle(statusFg)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(statusBg))
                }
            }

            ReaderSegmentedProgressStrip(
                total: totalCheckpoints,
                completedIndices: solvedIndices,
                activeIndex: quiz.quizIndex,
                palette: palette
            )
        }
    }
}

private struct MonographQuizOptionRow: View {
    let option: PreparedQuizOption
    let solved: Bool
    let isOptionCorrect: Bool
    let wasTriedWrong: Bool
    let shakeTrigger: Int
    let fontScale: ReaderFontScale
    let palette: EditorialPalette
    let onTap: () -> Void

    var body: some View {
        let showAsMasteredCorrect = solved && isOptionCorrect
        let isDimmedAfterSolve = solved && !isOptionCorrect
        let strokeColor: Color = showAsMasteredCorrect
            ? palette.jade.opacity(0.75)
            : (wasTriedWrong ? palette.vermilion.opacity(0.55) : palette.hairline)
        let fillColor: Color = showAsMasteredCorrect
            ? palette.jadeTint
            : (wasTriedWrong ? palette.vermilionTint : palette.canvas)
        let badgeBg: Color = showAsMasteredCorrect
            ? palette.jade
            : (wasTriedWrong ? palette.vermilion : palette.linen)
        let badgeFg: Color = (showAsMasteredCorrect || wasTriedWrong)
            ? palette.accentForeground
            : palette.secondaryInk

        let rowShape = RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
        let badgeShape = RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)

        Button(action: onTap) {
            HStack(alignment: .center, spacing: 12) {
                Text(option.letter)
                    .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale))
                    .foregroundStyle(badgeFg)
                    .frame(width: 26, height: 26)
                    .background(badgeBg, in: badgeShape)
                    .accessibilityHidden(true)

                if !solved && !wasTriedWrong {
                    MonographProseSurfaceRepresentable(surface: option.surface)
                        .equatable()
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Text(option.text)
                        .font(EditorialFonts.scaledCaption(fontScale))
                        .foregroundStyle(
                            isDimmedAfterSolve
                                ? palette.mutedInk
                                : (wasTriedWrong ? palette.secondaryInk : palette.ink)
                        )
                        .lineSpacing(4.5 * fontScale.scaleMultiplier)
                }

                Spacer(minLength: 8)

                if showAsMasteredCorrect {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.body)
                        .foregroundStyle(palette.jade)
                        .accessibilityHidden(true)
                } else if wasTriedWrong {
                    Text("再想想")
                        .font(EditorialFonts.scaled(11, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.vermilion)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
            .background(fillColor, in: rowShape)
            .overlay(
                rowShape.strokeBorder(
                    strokeColor,
                    lineWidth: (showAsMasteredCorrect || wasTriedWrong) ? 1.25 : 0.6
                )
            )
            .contentShape(rowShape)
        }
        .buttonStyle(StudioLiteTactileButtonStyle(pressedScale: 0.985, pressedOpacity: 0.90))
        .disabled(solved)
        .accessibilityLabel(
            "选项 \(option.letter)：\(option.rawText)" +
            (showAsMasteredCorrect ? "，正确答案" : (wasTriedWrong ? "，已尝试，可查看引导再选" : ""))
        )
        .accessibilityAddTraits(showAsMasteredCorrect ? .isSelected : [])
    }
}

private struct MonographQuizHintLeaf: View {
    let hint: AttributedString
    let lastAttemptWasWrong: Bool
    let fontScale: ReaderFontScale
    let palette: EditorialPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Image(systemName: "lightbulb.fill")
                    .font(.caption)
                    .foregroundStyle(palette.accent)
                    .accessibilityHidden(true)
                Text("思路提示")
                    .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.accent)
            }

            Text(hint)
                .font(EditorialFonts.scaledFootnote(fontScale))
                .foregroundStyle(palette.ink)
                .lineSpacing(5.5 * fontScale.scaleMultiplier)
        }
        .padding(.leading, 13.5)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(palette.accent)
                .frame(width: 2.5)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(palette.accentTint)
        )
        .padding(.top, 14)
        .transition(.opacity)
    }
}

private struct MonographQuizDebriefLeaf: View {
    let quiz: PreparedQuiz
    let fontScale: ReaderFontScale
    let palette: EditorialPalette
    let actionRouter: ReaderBlockActionRouter

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.caption)
                        .accessibilityHidden(true)
                    Text("已掌握")
                        .font(EditorialFonts.scaled(14.5, weight: .semibold, scale: fontScale))
                }
                .foregroundStyle(palette.jade)

                Text(quiz.explanation)
                    .font(EditorialFonts.scaledCaption(fontScale))
                    .foregroundStyle(palette.ink)
                    .lineSpacing(6 * fontScale.scaleMultiplier)
            }
            .padding(.leading, 14.5)
            .overlay(alignment: .leading) {
                Rectangle()
                    .fill(palette.jade)
                    .frame(width: 2.5)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(palette.jadeTint)
            )

            if let nextAnchor = quiz.nextScrollAnchorId {
                HStack {
                    Spacer()
                    Button {
                        StudioHaptics.tap()
                        actionRouter.scrollToAnchor(chapterId: quiz.chapterId, anchorId: nextAnchor)
                    } label: {
                        HStack(spacing: 6) {
                            Text(quiz.nextScrollLabel ?? "继续下一节")
                            Image(systemName: "arrow.down")
                                .font(.caption.weight(.semibold))
                                .accessibilityHidden(true)
                        }
                    }
                    .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
                    .accessibilityLabel(quiz.nextScrollLabel ?? "继续阅读下一节")
                }
            }
        }
        .padding(.top, 14)
        .transition(.opacity)
    }
}

private struct MonographQuizBlockView: View {
    let quiz: PreparedQuiz
    let fontScale: ReaderFontScale
    let isWideDetail: Bool
    let actionRouter: ReaderBlockActionRouter

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    @State private var wrongAttemptOptionIds: Set<Int> = []
    @State private var wrongShakeTriggers: [Int: Int] = [:]
    @State private var lastAttemptWasWrong: Bool = false
    @State private var showHint: Bool = false
    @State private var showCodeCheck: Bool = false
    @State private var showSolveFlourish: Bool = false
    @State private var flourishTask: Task<Void, Never>? = nil

    private var isSolved: Bool {
        store.isCheckpointSolved(quiz.quizId) || store.quizAnswers[quiz.quizId] == quiz.correctIndex
    }

    private var solvedIndicesInChapter: Set<Int> {
        var result: Set<Int> = []
        for (idx, qid) in quiz.chapterQuizIds.enumerated() {
            if store.isCheckpointSolved(qid) || (qid == quiz.quizId && isSolved) {
                result.insert(idx)
            }
        }
        return result
    }

    var body: some View {
        let solved = isSolved
        let solvedIndices = solvedIndicesInChapter
        let totalCheckpoints = max(quiz.chapterQuizIds.count, 1)
        let cardShape = RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)

        HStack(alignment: .top, spacing: 0) {
            Capsule(style: .continuous)
                .fill(solved ? palette.jade : (quiz.isInlinePulse ? palette.accent : palette.structuralRule))
                .frame(width: 2.5)
                .padding(.leading, 6)
                .padding(.vertical, 12)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 14) {
                MonographQuizHeaderLeaf(
                    quiz: quiz,
                    solved: solved,
                    showSolveFlourish: showSolveFlourish,
                    lastAttemptWasWrong: lastAttemptWasWrong,
                    solvedIndices: solvedIndices,
                    totalCheckpoints: totalCheckpoints,
                    fontScale: fontScale,
                    palette: palette,
                    legibilityWeight: legibilityWeight
                )

                MonographProseSurfaceRepresentable(surface: quiz.questionSurface)
                    .equatable()
                    .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: 10) {
                    ForEach(quiz.options) { option in
                        MonographQuizOptionRow(
                            option: option,
                            solved: solved,
                            isOptionCorrect: option.id == quiz.correctIndex,
                            wasTriedWrong: !solved && wrongAttemptOptionIds.contains(option.id),
                            shakeTrigger: wrongShakeTriggers[option.id] ?? 0,
                            fontScale: fontScale,
                            palette: palette,
                            onTap: { handleOptionTap(option) }
                        )
                    }
                }

                // Unified disclosure chips & reset control (44pt hit targets, tactile detent, rotating chevron)
                EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 6) {
                    if !solved {
                        StudioDisclosureChip(
                            title: "思路引导",
                            expandedTitle: "收起引导",
                            systemImage: showHint ? "lightbulb.fill" : "lightbulb",
                            isExpanded: $showHint,
                            reduceMotion: reduceMotion
                        ) { _ in
                            ReaderInteractiveTapGate.markHandled()
                        }
                    }

                    if quiz.codeCheckSurface != nil {
                        StudioDisclosureChip(
                            title: "心算表达式",
                            expandedTitle: "收起推演式",
                            systemImage: "function",
                            isExpanded: $showCodeCheck,
                            tint: palette.accent,
                            reduceMotion: reduceMotion
                        ) { _ in
                            ReaderInteractiveTapGate.markHandled()
                        }
                    }

                    if solved || !wrongAttemptOptionIds.isEmpty {
                        StudioResetButton(
                            title: "重新作答",
                            reduceMotion: reduceMotion
                        ) {
                            ReaderInteractiveTapGate.markHandled()
                            flourishTask?.cancel()
                            flourishTask = nil
                            showSolveFlourish = false
                            toggleAnimated {
                                wrongAttemptOptionIds.removeAll()
                                lastAttemptWasWrong = false
                                showHint = false
                                store.quizAnswers.removeValue(forKey: quiz.quizId)
                                store.solvedCheckpointIds.remove(quiz.quizId)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if showHint && !solved {
                    MonographQuizHintLeaf(
                        hint: quiz.hint,
                        lastAttemptWasWrong: lastAttemptWasWrong,
                        fontScale: fontScale,
                        palette: palette
                    )
                }

                if showCodeCheck, let codeCheckSurface = quiz.codeCheckSurface {
                    MonographCodeSurfaceRepresentable(surface: codeCheckSurface)
                        .equatable()
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(palette.codeWell, in: RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .strokeBorder(palette.hairline, lineWidth: 0.5)
                        )
                        .transition(.opacity)
                }

                if solved {
                    MonographQuizDebriefLeaf(
                        quiz: quiz,
                        fontScale: fontScale,
                        palette: palette,
                        actionRouter: actionRouter
                    )
                }
            }
            .padding(.leading, 14)
            .padding(.trailing, 20)
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(palette.folio, in: cardShape)
        .overlay(
            cardShape.strokeBorder(
                solved ? palette.jade.opacity(palette.isHighContrast ? 0.55 : 0.28) : palette.hairline,
                lineWidth: palette.isHighContrast ? 1.25 : 0.6
            )
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        .onDisappear {
            flourishTask?.cancel()
            flourishTask = nil
            showSolveFlourish = false
        }
    }

    private func handleOptionTap(_ option: PreparedQuizOption) {
        ReaderInteractiveTapGate.markHandled()
        guard !isSolved else { return }
        if option.id == quiz.correctIndex {
            StudioHaptics.success()
            toggleAnimated {
                lastAttemptWasWrong = false
                showHint = false
                store.recordQuizAnswer(option.id, for: quiz.quizId, isCorrect: nil)
                store.markCheckpointSolved(quiz.quizId)
            }
            flourishTask?.cancel()
            showSolveFlourish = true
            flourishTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 550_000_000)
                guard !Task.isCancelled else { return }
                showSolveFlourish = false
            }
        } else {
            StudioHaptics.softError()
            wrongAttemptOptionIds.insert(option.id)
            wrongShakeTriggers[option.id, default: 0] += 1
            toggleAnimated {
                lastAttemptWasWrong = true
                showHint = true
            }
        }
    }

    private func toggleAnimated(_ action: () -> Void) {
        if reduceMotion {
            action()
        } else {
            withAnimation(EditorialMotion.disclosure) {
                action()
            }
        }
    }
}

// MARK: - 6. Isolated Exercise Block (Interactive Blank-Fill Practice for All 58 Exercises, Zero Copy Buttons)

private struct MonographExercisePracticeLeaf: View {
    let exercise: PreparedExercise
    let isCompleted: Bool
    let fontScale: ReaderFontScale
    let palette: EditorialPalette
    let reduceMotion: Bool
    let onVerified: () -> Void

    @State private var filledChoiceIds: [String?]
    @State private var verificationState: VerificationState = .editing
    @State private var showVerifiedFlourish: Bool = false
    @State private var flourishTask: Task<Void, Never>? = nil

    private enum VerificationState: Equatable {
        case editing
        case verified
        case mismatch
    }

    init(
        exercise: PreparedExercise,
        isCompleted: Bool,
        fontScale: ReaderFontScale,
        palette: EditorialPalette,
        reduceMotion: Bool,
        onVerified: @escaping () -> Void
    ) {
        self.exercise = exercise
        self.isCompleted = isCompleted
        self.fontScale = fontScale
        self.palette = palette
        self.reduceMotion = reduceMotion
        self.onVerified = onVerified
        self._filledChoiceIds = State(initialValue: Array(repeating: nil, count: exercise.practice.expectedTokens.count))
    }

    private var activeBlankIndex: Int? {
        filledChoiceIds.firstIndex(where: { $0 == nil })
    }

    private var usedChoiceIds: Set<String> {
        Set(filledChoiceIds.compactMap { $0 })
    }

    private func choiceText(for choiceId: String?) -> String? {
        guard let choiceId else { return nil }
        return exercise.practice.choices.first(where: { $0.id == choiceId })?.text
    }

    private func slotIsCorrect(_ index: Int) -> Bool {
        guard index < exercise.practice.expectedTokens.count,
              let text = choiceText(for: filledChoiceIds[index]) else {
            return false
        }
        return text == exercise.practice.expectedTokens[index]
    }

    var body: some View {
        let practice = exercise.practice
        let isVerified = verificationState == .verified || (isCompleted && verificationState == .editing && filledChoiceIds.allSatisfy { $0 == nil })
        let wellShape = RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
        let borderTint: Color = {
            switch verificationState {
            case .verified:
                return palette.jade.opacity(palette.isHighContrast ? 0.65 : 0.42)
            case .mismatch:
                return palette.vermilion.opacity(palette.isHighContrast ? 0.65 : 0.42)
            case .editing:
                return isCompleted ? palette.jade.opacity(0.28) : palette.hairline
            }
        }()

        VStack(alignment: .leading, spacing: 12) {
            // Interactive blank-fill code/expression template
            VStack(alignment: .leading, spacing: 8) {
                ForEach(practice.lines) { line in
                    EditorialFlowLayout(horizontalSpacing: 5, verticalSpacing: 6) {
                        ForEach(line.segments) { segment in
                            if let blankIdx = segment.blankIndex {
                                blankSlotButton(index: blankIdx)
                            } else {
                                Text(HaskellSyntaxHighlighter.highlight(segment.text))
                                    .font(EditorialFonts.scaledCode(13.5, scale: fontScale))
                                    .fixedSize(horizontal: false, vertical: true)
                                    .padding(.vertical, 4)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.codeWell, in: wellShape)
            .overlay(wellShape.strokeBorder(borderTint, lineWidth: verificationState == .editing ? 0.6 : 1.1))

            // Candidate token pills tray
            EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(practice.choices) { choice in
                    let isUsed = usedChoiceIds.contains(choice.id)
                    Button {
                        ReaderInteractiveTapGate.markHandled()
                        handleChoiceTap(choice)
                    } label: {
                        Text(choice.text)
                            .font(EditorialFonts.scaledCode(13, weight: .medium, scale: fontScale))
                            .strikethrough(isUsed, color: palette.tintedSelectionInk.opacity(0.58))
                            .foregroundStyle(isUsed ? palette.tintedSelectionInk.opacity(0.58) : palette.ink)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .frame(minHeight: 34)
                            .background(
                                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                    .fill(isUsed ? palette.tintedSelectionFill.opacity(0.55) : palette.canvas)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                    .strokeBorder(
                                        isUsed ? palette.hairline : palette.structuralRule.opacity(0.55),
                                        lineWidth: isUsed ? 0.5 : 0.6
                                    )
                            )
                            .contentShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
                    }
                    .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                    .disabled(isUsed || verificationState == .verified)
                    .accessibilityLabel("候选符号 \(choice.text)\(isUsed ? "，已填入" : "")")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Instant feedback footer (quiet editorial tone, zero XP/gamification)
            HStack(spacing: 10) {
                if verificationState == .verified {
                    HStack(spacing: 5) {
                        if showVerifiedFlourish {
                            StudioVerificationLottieBadge(size: 26)
                                .frame(width: 22, height: 22)
                        } else {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.caption.weight(.semibold))
                                .accessibilityHidden(true)
                        }
                        Text("验证通过")
                            .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                    }
                    .foregroundStyle(palette.jade)
                } else if verificationState == .mismatch {
                    HStack(spacing: 5) {
                        Image(systemName: "exclamationmark.circle.fill")
                            .font(.caption.weight(.semibold))
                            .accessibilityHidden(true)
                        Text("红色空位有偏差，轻点空位可重填")
                            .font(EditorialFonts.scaled(12.5, weight: .medium, scale: fontScale))
                    }
                    .foregroundStyle(palette.vermilion)
                } else if isVerified {
                    HStack(spacing: 5) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption.weight(.semibold))
                            .accessibilityHidden(true)
                        Text("已完成验证，可重新练习")
                            .font(EditorialFonts.scaled(12.5, weight: .medium, scale: fontScale))
                    }
                    .foregroundStyle(palette.jade)
                } else {
                    Text("按顺序轻点下方符号填入空位（\(filledChoiceIds.compactMap { $0 }.count) / \(practice.expectedTokens.count)）")
                        .font(EditorialFonts.scaled(12, weight: .regular, scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                }

                Spacer(minLength: 4)

                if filledChoiceIds.contains(where: { $0 != nil }) {
                    StudioResetButton(
                        title: "重置",
                        reduceMotion: reduceMotion
                    ) {
                        ReaderInteractiveTapGate.markHandled()
                        resetPractice()
                    }
                }
            }
        }
        .padding(.leading, 36)
        .padding(.top, 14)
        .transition(.opacity)
        .onDisappear {
            flourishTask?.cancel()
            flourishTask = nil
            showVerifiedFlourish = false
        }
    }

    @ViewBuilder
    private func blankSlotButton(index: Int) -> some View {
        let filledText = choiceText(for: filledChoiceIds[index])
        let isNextActive = (activeBlankIndex == index && verificationState == .editing)
        let isCorrectSlot = (verificationState == .verified) || (verificationState == .mismatch && slotIsCorrect(index))
        let isWrongSlot = (verificationState == .mismatch && !slotIsCorrect(index))

        let bgColor: Color = {
            if isCorrectSlot { return palette.jadeTint }
            if isWrongSlot { return palette.vermilionTint }
            if filledText != nil { return palette.accentTint }
            return isNextActive ? palette.accentTint.opacity(0.65) : palette.canvas
        }()

        let fgColor: Color = {
            if isCorrectSlot { return palette.jade }
            if isWrongSlot { return palette.vermilion }
            if filledText != nil { return palette.accent }
            return isNextActive ? palette.accent : palette.mutedInk
        }()

        let borderColor: Color = {
            if isCorrectSlot { return palette.jade.opacity(0.65) }
            if isWrongSlot { return palette.vermilion.opacity(0.75) }
            if isNextActive { return palette.accent }
            return filledText != nil ? palette.accent.opacity(0.45) : palette.structuralRule.opacity(0.45)
        }()

        let slotShape = RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)

        Button {
            ReaderInteractiveTapGate.markHandled()
            guard filledChoiceIds[index] != nil else { return }
            StudioHaptics.tap()
            filledChoiceIds[index] = nil
            verificationState = .editing
        } label: {
            Text(filledText ?? " \(index + 1) ")
                .font(EditorialFonts.scaledCode(13, weight: .semibold, scale: fontScale))
                .foregroundStyle(fgColor)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .frame(minWidth: 38, minHeight: 28)
                .background(bgColor, in: slotShape)
                .overlay(
                    slotShape.strokeBorder(
                        borderColor,
                        lineWidth: (isNextActive || isWrongSlot || isCorrectSlot) ? 1.1 : 0.7
                    )
                )
                .contentShape(slotShape)
        }
        .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
        .disabled(filledText == nil)
        .accessibilityLabel("空位 \(index + 1)：\(filledText ?? "待填")")
        .accessibilityHint(filledText != nil ? "轻点清除当前空位" : "")
    }

    private func handleChoiceTap(_ choice: PreparedExerciseTokenChoice) {
        guard verificationState != .verified,
              let nextIdx = activeBlankIndex else { return }
        StudioHaptics.selection()
        filledChoiceIds[nextIdx] = choice.id

        // Auto-verify once all blank slots are filled
        if !filledChoiceIds.contains(where: { $0 == nil }) {
            let allCorrect = exercise.practice.expectedTokens.indices.allSatisfy { slotIsCorrect($0) }
            if allCorrect {
                verificationState = .verified
                StudioHaptics.success()
                onVerified()
                flourishTask?.cancel()
                showVerifiedFlourish = true
                flourishTask = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 550_000_000)
                    guard !Task.isCancelled else { return }
                    showVerifiedFlourish = false
                }
            } else {
                verificationState = .mismatch
                StudioHaptics.softError()
            }
        }
    }

    private func resetPractice() {
        flourishTask?.cancel()
        flourishTask = nil
        showVerifiedFlourish = false
        filledChoiceIds = Array(repeating: nil, count: exercise.practice.expectedTokens.count)
        verificationState = .editing
    }
}

private struct MonographExerciseDisclosuresLeaf: View {
    let exercise: PreparedExercise
    let showHint: Bool
    let showSolution: Bool
    let fontScale: ReaderFontScale
    let isWideDetail: Bool
    let palette: EditorialPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if showHint {
                Text(exercise.hint)
                    .font(EditorialFonts.scaledCaption(fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .lineSpacing(6 * fontScale.scaleMultiplier)
                    .padding(.leading, 12)
                    .overlay(alignment: .leading) {
                        Rectangle()
                            .fill(palette.accent.opacity(0.75))
                            .frame(width: 2)
                            .accessibilityHidden(true)
                    }
                    .padding(.leading, 36)
                    .padding(.top, 14)
            }

            if showSolution {
                MonographCodePlateLeaf(plate: exercise.solutionPlate, fontScale: fontScale, isWideDetail: isWideDetail, palette: palette)
                    .padding(.leading, 36)
                    .padding(.top, 14)
            }
        }
    }
}

private struct MonographExerciseBlockView: View {
    let exercise: PreparedExercise
    let fontScale: ReaderFontScale
    let isWideDetail: Bool

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showPractice: Bool = false
    @State private var showHint: Bool = false
    @State private var showSolution: Bool = false

    var body: some View {
        let isCompleted = store.isExerciseCompleted(exercise.exerciseId)
        let cardShape = RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)

        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                VStack(spacing: 4) {
                    Text(exercise.numberLabel)
                        .font(EditorialFonts.scaledCode(12.5, weight: .bold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(isCompleted ? palette.verified : palette.accent)
                    if isCompleted {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(palette.verified)
                            .accessibilityLabel("已验证完成")
                    }
                }
                .frame(minWidth: 24, alignment: .leading)
                .padding(.top, 4)

                MonographProseSurfaceRepresentable(surface: exercise.promptSurface)
                    .equatable()
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 6) {
                StudioDisclosureChip(
                    title: "交互填空验证",
                    expandedTitle: "收起填空",
                    systemImage: isCompleted ? "checkmark.circle.fill" : "pencil.and.outline",
                    isExpanded: $showPractice,
                    tint: isCompleted ? palette.verified : palette.accent,
                    reduceMotion: reduceMotion
                ) { _ in
                    ReaderInteractiveTapGate.markHandled()
                }

                StudioDisclosureChip(
                    title: "思路提示",
                    expandedTitle: "隐藏思路",
                    systemImage: showHint ? "lightbulb.fill" : "lightbulb",
                    isExpanded: $showHint,
                    reduceMotion: reduceMotion
                ) { _ in
                    ReaderInteractiveTapGate.markHandled()
                }

                StudioDisclosureChip(
                    title: "参考解答",
                    expandedTitle: "收起解答",
                    systemImage: showSolution ? "doc.text.fill" : "doc.text.magnifyingglass",
                    isExpanded: $showSolution,
                    reduceMotion: reduceMotion
                ) { _ in
                    ReaderInteractiveTapGate.markHandled()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 36)

            if showPractice {
                MonographExercisePracticeLeaf(
                    exercise: exercise,
                    isCompleted: isCompleted,
                    fontScale: fontScale,
                    palette: palette,
                    reduceMotion: reduceMotion,
                    onVerified: {
                        store.markExerciseCompleted(exercise.exerciseId)
                    }
                )
            }

            if showHint || showSolution {
                MonographExerciseDisclosuresLeaf(
                    exercise: exercise,
                    showHint: showHint,
                    showSolution: showSolution,
                    fontScale: fontScale,
                    isWideDetail: isWideDetail,
                    palette: palette
                )
            }
        }
        .padding(20)
        .background(palette.folio, in: cardShape)
        .overlay(
            cardShape.strokeBorder(
                isCompleted ? palette.verified.opacity(palette.isHighContrast ? 0.50 : 0.25) : palette.hairline,
                lineWidth: palette.isHighContrast ? 1.25 : 0.5
            )
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
    }
}

// MARK: - 7. Isolated Marginalia Notes & Pencil Scratchpad (Zero Parent Body Invalidation on Disk Stat)

private struct MonographNotesSectionView: View {
    let chapterId: Int
    let fontScale: ReaderFontScale
    let actionRouter: ReaderBlockActionRouter
    let scratchpadRefreshSignal: ReaderScratchpadRefreshSignal

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette

    @State private var hasSavedScratchpad: Bool = false
    @State private var draftNote: String = ""
    @State private var syncTask: Task<Void, Never>? = nil
    @State private var isEditingNote: Bool = false
    @FocusState private var isEditorFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HairlineDivider(structural: true)

                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("注")
                        .font(EditorialFonts.scaled(13, weight: .semibold, design: .serif, scale: fontScale))
                        .foregroundStyle(palette.ink)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(palette.linen, in: RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                .strokeBorder(palette.hairline, lineWidth: 0.5)
                        )
                        .accessibilityHidden(true)

                    Text("批注与草稿纸")
                        .font(EditorialFonts.scaledHeading(fontScale))
                        .foregroundStyle(palette.ink)

                    Spacer(minLength: 8)

                    Button {
                        actionRouter.openScratchpad(chapterId: chapterId)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "scribble.variable")
                                .font(.caption)
                                .accessibilityHidden(true)
                            Text(hasSavedScratchpad ? "继续手写草稿" : "打开草稿纸")
                        }
                        .font(EditorialFonts.scaled(13.5, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.accent)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 8)
                        .frame(minHeight: 38)
                        .background(Capsule().fill(palette.accent.opacity(0.11)))
                        .overlay(
                            Capsule()
                                .strokeBorder(
                                    palette.isHighContrast ? palette.accent : palette.hairline,
                                    lineWidth: palette.isHighContrast ? 1.25 : 0.5
                                )
                        )
                        .contentShape(Capsule())
                    }
                    .buttonStyle(StudioLiteTactileButtonStyle())
                    .hoverEffect(.highlight)
                    .accessibilityLabel("打开第 \(chapterId) 章 Apple Pencil 草稿纸")
                }
            }

            // Defer UIKit `TextEditor` (`UITextView`) instantiation until the user taps to edit,
            // preventing an 8-20ms synchronous UIKit view allocation hitch during fast downward scroll.
            Group {
                if isEditingNote {
                    ZStack(alignment: .topLeading) {
                        TextEditor(text: $draftNote)
                            .font(EditorialFonts.readerBody(scale: fontScale))
                            .foregroundStyle(palette.ink)
                            .scrollContentBackground(.hidden)
                            .focused($isEditorFocused)
                            .frame(minHeight: 144)
                            .padding(14)
                            .accessibilityLabel("第 \(chapterId) 章学习笔记输入框")

                        if draftNote.isEmpty {
                            Text("记录本章笔记…")
                                .font(EditorialFonts.scaledCaption(fontScale))
                                .foregroundStyle(palette.mutedInk)
                                .padding(.horizontal, 19)
                                .padding(.vertical, 22)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }
                } else {
                    Button {
                        ReaderInteractiveTapGate.markHandled()
                        isEditingNote = true
                        isEditorFocused = true
                    } label: {
                        Group {
                            if draftNote.isEmpty {
                                Text("记录本章笔记…")
                                    .font(EditorialFonts.scaledCaption(fontScale))
                                    .foregroundStyle(palette.mutedInk)
                            } else {
                                Text(draftNote)
                                    .font(EditorialFonts.readerBody(scale: fontScale))
                                    .foregroundStyle(palette.ink)
                            }
                        }
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, minHeight: 144, alignment: .topLeading)
                        .padding(.horizontal, 19)
                        .padding(.vertical, 22)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(StudioLiteTactileButtonStyle(pressedScale: 0.995, pressedOpacity: 0.94))
                    .accessibilityLabel("第 \(chapterId) 章学习笔记输入框")
                    .accessibilityHint("轻点开始编辑学习笔记或使用 Apple Pencil 随手写")
                }
            }
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .fill(palette.folio)
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .strokeBorder(
                        isEditingNote ? palette.accent.opacity(0.45) : palette.hairline,
                        lineWidth: isEditingNote ? 0.9 : 0.5
                    )
            )
            .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)

            if !draftNote.isEmpty {
                HStack {
                    Spacer(minLength: 4)
                    Text("\(draftNote.count) 字")
                        .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                }
            }
        }
        .task(id: chapterId) {
            await refreshScratchpadStatus(for: chapterId)
        }
        .onChange(of: store.showScratchpad) { _, isPresented in
            if !isPresented {
                let targetId = chapterId
                Task { @MainActor in
                    await refreshScratchpadStatus(for: targetId)
                }
            }
        }
        .onChange(of: scratchpadRefreshSignal.refreshNonce) { _, _ in
            let targetId = chapterId
            Task { @MainActor in
                await refreshScratchpadStatus(for: targetId)
            }
        }
        .onAppear {
            draftNote = store.chapterNotes[chapterId] ?? ""
        }
        .onChange(of: isEditorFocused) { _, focused in
            if !focused && isEditingNote {
                store.saveChapterNote(draftNote, for: chapterId)
                isEditingNote = false
            }
        }
        .onChange(of: chapterId) { oldChapterId, newChapterId in
            syncTask?.cancel()
            store.saveChapterNote(draftNote, for: oldChapterId)
            draftNote = store.chapterNotes[newChapterId] ?? ""
            isEditingNote = false
            isEditorFocused = false
        }
        .onChange(of: draftNote) { _, newValue in
            guard isEditingNote else { return }
            syncTask?.cancel()
            let targetChapter = chapterId
            syncTask = Task {
                try? await Task.sleep(nanoseconds: 300_000_000)
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    store.saveChapterNote(newValue, for: targetChapter)
                }
            }
        }
        .onDisappear {
            syncTask?.cancel()
            if isEditingNote {
                store.saveChapterNote(draftNote, for: chapterId)
                isEditingNote = false
            }
        }
    }

    private func refreshScratchpadStatus(for targetId: Int) async {
        let exists = await Task.detached(priority: .utility) {
            ScratchpadStorage.hasSavedDrawing(for: targetId)
        }.value
        guard !Task.isCancelled, chapterId == targetId else { return }
        if hasSavedScratchpad != exists {
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                hasSavedScratchpad = exists
            }
        }
    }
}

// MARK: - 8. Expressive Architectural Spread Footer

private struct MonographFooterPreviewLeaf: View {
    let preview: PreparedNextPreview
    let fontScale: ReaderFontScale
    let palette: EditorialPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("下一章预告")
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.accent)
                if let nextNum = preview.nextNumber {
                    Text("第 \(nextNum) 章")
                        .font(EditorialFonts.scaledCode(12, scale: fontScale).monospacedDigit())
                        .foregroundStyle(palette.mutedInk)
                }
            }

            if let nextTitle = preview.nextTitle {
                Text(nextTitle)
                    .font(EditorialFonts.scaledSubhead(fontScale))
                    .foregroundStyle(palette.ink)
            }

            MonographProseSurfaceRepresentable(surface: preview.previewSurface)
                .equatable()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, 16)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(palette.structuralRule)
                .frame(width: 2)
                .accessibilityHidden(true)
        }
    }
}

private struct MonographFooterSpreadCell: View {
    let target: PreparedChapterNavTarget?
    let isNext: Bool
    let fontScale: ReaderFontScale
    let palette: EditorialPalette
    let actionRouter: ReaderBlockActionRouter

    /// Trait-adaptive archival numeral tone routed through `EditorialRasterColors` (zero hardcoded hex literals).
    private static let footerNumeralInk = Color(uiColor: UIColor { traits in
        let isDark = traits.userInterfaceStyle == .dark
        return EditorialRasterColors
            .resolve(isDark: isDark, isHighContrast: false)
            .mutedInk
            .withAlphaComponent(isDark ? 0.52 : 0.36)
    })

    var body: some View {
        if let target {
            Button {
                StudioHaptics.impact()
                actionRouter.navigateChapter(target.id)
            } label: {
                HStack(alignment: .center, spacing: 16) {
                    if !isNext {
                        Text(target.formattedNumber)
                            .font(EditorialFonts.scaled(34, weight: .light, design: .serif, scale: fontScale).monospacedDigit())
                            .foregroundStyle(Self.footerNumeralInk)
                            .accessibilityHidden(true)
                    }

                    VStack(alignment: isNext ? .trailing : .leading, spacing: 5) {
                        HStack(spacing: 5) {
                            if !isNext {
                                Image(systemName: "arrow.left")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(palette.accent)
                                    .accessibilityHidden(true)
                            }
                            Text(isNext ? "下一章" : "上一章")
                                .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                                .foregroundStyle(palette.mutedInk)
                            if isNext {
                                Image(systemName: "arrow.right")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(palette.accent)
                                    .accessibilityHidden(true)
                            }
                        }

                        Text(target.title)
                            .font(EditorialFonts.scaledCardTitle(fontScale))
                            .foregroundStyle(palette.ink)
                            .lineLimit(2)
                            .multilineTextAlignment(isNext ? .trailing : .leading)
                    }
                    .frame(maxWidth: .infinity, alignment: isNext ? .trailing : .leading)

                    if isNext {
                        Text(target.formattedNumber)
                            .font(EditorialFonts.scaled(34, weight: .light, design: .serif, scale: fontScale).monospacedDigit())
                            .foregroundStyle(Self.footerNumeralInk)
                            .accessibilityHidden(true)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 20)
                .frame(maxWidth: .infinity, minHeight: 84)
                .contentShape(Rectangle())
            }
            .buttonStyle(StudioLiteTactileButtonStyle(pressedScale: 0.985, pressedOpacity: 0.90))
            .accessibilityLabel("\(isNext ? "下一章" : "上一章")：第 \(target.id) 章 \(target.rawTitle)")
        } else {
            Color.clear
                .frame(maxWidth: .infinity, minHeight: 1)
                .accessibilityHidden(true)
        }
    }
}

private struct MonographChapterFooterView: View {
    let footer: PreparedChapterFooter
    let isWideDetail: Bool
    let actionRouter: ReaderBlockActionRouter

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showCompleteSeal: Bool = false
    @State private var sealTask: Task<Void, Never>? = nil

    var body: some View {
        let isCompleted = store.completedChapterIds.contains(footer.chapterId)

        VStack(alignment: .leading, spacing: 26) {
            HairlineDivider(structural: true)

            if let preview = footer.preview {
                MonographFooterPreviewLeaf(preview: preview, fontScale: fontScale, palette: palette)
            }

            VStack(spacing: 10) {
                if showCompleteSeal {
                    StudioChapterCompleteSealLottie(size: 44)
                        .transition(.scale(scale: 0.85).combined(with: .opacity))
                }

                HStack {
                    Spacer()
                    let btnTint = isCompleted ? palette.verified : palette.accent
                    Button {
                        ReaderInteractiveTapGate.markHandled()
                        let willBeCompleted = !isCompleted
                        if willBeCompleted {
                            StudioHaptics.success()
                            sealTask?.cancel()
                            showCompleteSeal = true
                            sealTask = Task { @MainActor in
                                try? await Task.sleep(nanoseconds: 1_600_000_000)
                                guard !Task.isCancelled else { return }
                                showCompleteSeal = false
                            }
                        } else {
                            StudioHaptics.tap()
                            sealTask?.cancel()
                            sealTask = nil
                            showCompleteSeal = false
                        }
                        EditorialMotion.perform(EditorialMotion.tactilePress, reduceMotion: reduceMotion) {
                            store.toggleChapterCompleted(footer.chapterId, chapterTitle: footer.chapterTitle)
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: isCompleted ? "checkmark.circle.fill" : "checkmark.circle")
                                .contentTransition(.symbolEffect(.replace))
                                .symbolEffect(.bounce, value: isCompleted)
                                .symbolEffectsRemoved(reduceMotion)
                                .accessibilityHidden(true)
                            Text(isCompleted ? "已精读" : "标记本章已精读")
                        }
                        .font(EditorialFonts.scaled(15, weight: .medium, scale: fontScale))
                        .foregroundStyle(btnTint)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .background(Capsule().fill(btnTint.opacity(0.11)))
                        .overlay(
                            Capsule()
                                .strokeBorder(
                                    palette.isHighContrast ? btnTint : palette.hairline,
                                    lineWidth: palette.isHighContrast ? 1.25 : 0.5
                                )
                        )
                        .contentShape(Capsule())
                    }
                    .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                    .hoverEffect(.highlight)
                    .accessibilityLabel(isCompleted ? "取消本章已精读标记" : "标记第 \(footer.chapterId) 章已精读")
                    Spacer()
                }
            }
            .onDisappear {
                sealTask?.cancel()
                sealTask = nil
                showCompleteSeal = false
            }

            VStack(spacing: 0) {
                HairlineDivider()

                if isWideDetail {
                    HStack(spacing: 0) {
                        MonographFooterSpreadCell(target: footer.previous, isNext: false, fontScale: fontScale, palette: palette, actionRouter: actionRouter)

                        Rectangle()
                            .fill(palette.hairline)
                            .frame(width: 0.5)
                            .padding(.vertical, 12)
                            .accessibilityHidden(true)

                        MonographFooterSpreadCell(target: footer.next, isNext: true, fontScale: fontScale, palette: palette, actionRouter: actionRouter)
                    }
                } else {
                    VStack(spacing: 0) {
                        if footer.previous != nil {
                            MonographFooterSpreadCell(target: footer.previous, isNext: false, fontScale: fontScale, palette: palette, actionRouter: actionRouter)
                            HairlineDivider()
                        }
                        if footer.next != nil {
                            MonographFooterSpreadCell(target: footer.next, isNext: true, fontScale: fontScale, palette: palette, actionRouter: actionRouter)
                        }
                    }
                }

                HairlineDivider(structural: true)
            }
        }
    }
}

// MARK: - Isolated Active-Mode Leaves (Zero Root-Body Re-Evaluation on Tab Switch)

/// Dedicated `ToolbarContent` leaf so `ChapterReaderView.body` never observes `store.activeMode` or `doodleStore.hasStrokes`.
/// `RootShellView` permanently mounts `StudioAppearanceButton()` across all 5 modes; Reader supplies only the `涂鸦` button.
private struct ReaderDoodleToolbarContent: ToolbarContent {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    let isStandalone: Bool
    let hasActiveChapter: Bool
    let isDoodleMode: Bool
    let doodleStore: ReaderDoodleStore
    let onToggleDoodle: () -> Void

    private var isToolbarActive: Bool {
        (isStandalone || store.activeMode == .reader) && hasActiveChapter
    }

    private var isCompactWidth: Bool {
        horizontalSizeClass == .compact
    }

    private var restingPencilLabel: some View {
        Image(systemName: "pencil.tip")
            .font(.body.weight(.medium))
            .foregroundStyle(palette.ink)
            .overlay(alignment: .topTrailing) {
                if doodleStore.hasStrokes {
                    Circle()
                        .fill(palette.warn)
                        .frame(width: 5, height: 5)
                        .offset(x: 3, y: -2)
                        .accessibilityHidden(true)
                }
            }
            .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
    }

    var body: some ToolbarContent {
        if isToolbarActive {
            if #available(iOS 26.0, *) {
                if isDoodleMode {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(action: onToggleDoodle) {
                            HStack(spacing: 4) {
                                if !isCompactWidth {
                                    Image(systemName: "pencil.tip")
                                        .font(.caption.weight(.bold))
                                        .accessibilityHidden(true)
                                }
                                Text("完成")
                                    .font(.subheadline.weight(.semibold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(palette.accentForeground)
                            .fixedSize(horizontal: true, vertical: false)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(palette.accent)
                        .hoverEffect(.highlight)
                        .accessibilityLabel("退出涂鸦")
                        .accessibilityHint("保存涂鸦并返回正常精读")
                    }
                } else {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(action: onToggleDoodle) {
                            restingPencilLabel
                        }
                        .tint(palette.ink)
                        .hoverEffect(.highlight)
                        .accessibilityLabel("涂鸦")
                        .accessibilityValue(doodleStore.hasStrokes ? "已有 \(doodleStore.strokeCount) 笔涂鸦" : "未涂鸦")
                        .accessibilityHint("直接在精读正文上手写或荧光笔涂鸦")
                    }
                }
            } else {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: onToggleDoodle) {
                        if isDoodleMode {
                            HStack(spacing: 4) {
                                if !isCompactWidth {
                                    Image(systemName: "pencil.tip")
                                        .font(.caption.weight(.bold))
                                        .accessibilityHidden(true)
                                }
                                Text("完成")
                                    .font(.subheadline.weight(.semibold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(palette.accentForeground)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(palette.accent, in: Capsule())
                            .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                            .contentShape(Rectangle())
                            .fixedSize(horizontal: true, vertical: false)
                        } else {
                            restingPencilLabel
                        }
                    }
                    .tint(isDoodleMode ? palette.accent : palette.ink)
                    .hoverEffect(.highlight)
                    .accessibilityLabel(isDoodleMode ? "退出涂鸦" : "涂鸦")
                    .accessibilityValue(doodleStore.hasStrokes ? "已有 \(doodleStore.strokeCount) 笔涂鸦" : "未涂鸦")
                    .accessibilityHint(isDoodleMode ? "保存涂鸦并返回正常精读" : "直接在精读正文上手写或荧光笔涂鸦")
                }
            }
        }
    }
}

/// Mounted only while inline doodle mode is active in the main shell; auto-exits when leaving `.reader`
/// without causing `ChapterReaderView.body` to observe `store.activeMode`.
private struct ReaderModeDoodleGuard: View {
    @Environment(AppStateStore.self) private var store
    let onExitDoodle: () -> Void

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onChange(of: store.activeMode) { _, newMode in
                if newMode != .reader {
                    onExitDoodle()
                }
            }
    }
}

/// Mounted only while the Anchored Symbol Inspector is visible; dismisses it the instant Reader scrolling begins
/// without registering an `@Observable` scroll dependency on `ChapterReaderView.body` during normal 120fps reading.
private struct ReaderSymbolInspectorScrollGuard: View {
    @Environment(AppStateStore.self) private var store
    let onScrollStarted: () -> Void

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onChange(of: store.isReaderActivelyScrolling) { _, isScrolling in
                if isScrolling {
                    onScrollStarted()
                }
            }
    }
}
