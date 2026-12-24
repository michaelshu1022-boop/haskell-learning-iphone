import Foundation
import SwiftUI
import UIKit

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
