import Foundation

// MARK: - Hoogle Type Tokenizer & AST Helpers

extension HoogleTypeCanonicalizer {
    static func tokenize(_ raw: String) -> [Token] {
        let bytes = Array(raw.utf8)
        let count = bytes.count
        var tokens: [Token] = []
        tokens.reserveCapacity(min(count / 2 + 4, 64))

        var i = 0

        @inline(__always)
        func isASCIIWhitespace(_ b: UInt8) -> Bool {
            b == 0x20 || b == 0x09 || b == 0x0A || b == 0x0D
        }

        @inline(__always)
        func isLowerASCII(_ b: UInt8) -> Bool {
            b >= 0x61 && b <= 0x7A
        }

        @inline(__always)
        func isUpperASCII(_ b: UInt8) -> Bool {
            b >= 0x41 && b <= 0x5A
        }

        @inline(__always)
        func isDigitASCII(_ b: UInt8) -> Bool {
            b >= 0x30 && b <= 0x39
        }

        @inline(__always)
        func isIdentContinue(_ b: UInt8) -> Bool {
            isLowerASCII(b) || isUpperASCII(b) || isDigitASCII(b) || b == 0x5F /* _ */ || b == 0x27 /* ' */
        }

        while i < count {
            let b = bytes[i]
            if isASCIIWhitespace(b) {
                i += 1
                continue
            }

            // Unicode Haskell math symbols: → (E2 86 92), ⇒ (E2 87 92), ∷ (E2 88 B7), ∀ (E2 88 80)
            if b == 0xE2, i + 2 < count {
                let b1 = bytes[i + 1]
                let b2 = bytes[i + 2]
                if b1 == 0x86 && b2 == 0x92 {
                    tokens.append(.arrow); i += 3; continue
                } else if b1 == 0x87 && b2 == 0x92 {
                    tokens.append(.fatArrow); i += 3; continue
                } else if b1 == 0x88 && b2 == 0xB7 {
                    tokens.append(.doubleColon); i += 3; continue
                } else if b1 == 0x88 && b2 == 0x80 {
                    tokens.append(.forallKw); i += 3; continue
                }
            }

            // Two-byte ASCII operators: ->, =>, ::
            if i + 1 < count {
                let b1 = bytes[i + 1]
                if b == 0x2D && b1 == 0x3E { // ->
                    tokens.append(.arrow); i += 2; continue
                }
                if b == 0x3D && b1 == 0x3E { // =>
                    tokens.append(.fatArrow); i += 2; continue
                }
                if b == 0x3A && b1 == 0x3A { // ::
                    tokens.append(.doubleColon); i += 2; continue
                }
            }

            switch b {
            case 0x28: tokens.append(.lparen); i += 1; continue      // (
            case 0x29: tokens.append(.rparen); i += 1; continue      // )
            case 0x5B: tokens.append(.lbracket); i += 1; continue    // [
            case 0x5D: tokens.append(.rbracket); i += 1; continue    // ]
            case 0x7B: tokens.append(.lbrace); i += 1; continue      // {
            case 0x7D: tokens.append(.rbrace); i += 1; continue      // }
            case 0x2C: tokens.append(.comma); i += 1; continue       // ,
            case 0x2E: tokens.append(.dot); i += 1; continue         // .
            case 0x21: i += 1; continue                              // ! (strictness bang)
            default: break
            }

            if isLowerASCII(b) || b == 0x5F {
                let start = i
                i += 1
                while i < count && isIdentContinue(bytes[i]) {
                    i += 1
                }
                let word = String(decoding: bytes[start..<i], as: UTF8.self)
                if word == "forall" {
                    tokens.append(.forallKw)
                } else {
                    tokens.append(.typeVar(word))
                }
                continue
            }

            if isUpperASCII(b) {
                let start = i
                i += 1
                while i < count && isIdentContinue(bytes[i]) {
                    i += 1
                }
                let word = String(decoding: bytes[start..<i], as: UTF8.self)
                tokens.append(.typeCon(word))
                continue
            }

            if isDigitASCII(b) {
                let start = i
                i += 1
                while i < count && isDigitASCII(bytes[i]) {
                    i += 1
                }
                tokens.append(.symbol(String(decoding: bytes[start..<i], as: UTF8.self)))
                continue
            }

            // Symbolic type operator or miscellaneous punctuation
            let start = i
            i += 1
            while i < count {
                let c = bytes[i]
                if isASCIIWhitespace(c) || isIdentContinue(c)
                    || c == 0x28 || c == 0x29 || c == 0x5B || c == 0x5D
                    || c == 0x7B || c == 0x7D || c == 0x2C || c == 0x2E || c == 0x21 {
                    break
                }
                if i + 1 < count {
                    let next = bytes[i + 1]
                    if (c == 0x2D && next == 0x3E) || (c == 0x3D && next == 0x3E) || (c == 0x3A && next == 0x3A) {
                        break
                    }
                }
                i += 1
            }
            tokens.append(.symbol(String(decoding: bytes[start..<i], as: UTF8.self)))
        }

        return tokens
    }

    static func stripLeadingNameDoubleColon(_ tokens: [Token]) -> [Token] {
        var depth = 0
        for (idx, tok) in tokens.enumerated() {
            switch tok {
            case .lparen, .lbracket, .lbrace:
                depth += 1
            case .rparen, .rbracket, .rbrace:
                depth = max(0, depth - 1)
            case .arrow, .fatArrow, .forallKw:
                if depth == 0 {
                    return tokens
                }
            case .doubleColon:
                if depth == 0 && idx + 1 < tokens.count {
                    return Array(tokens[(idx + 1)...])
                }
            default:
                break
            }
        }
        return tokens
    }

    static func stripForallClauses(_ tokens: [Token]) -> [Token] {
        var out: [Token] = []
        out.reserveCapacity(tokens.count)
        var i = 0
        var depth = 0
        let n = tokens.count

        while i < n {
            let tok = tokens[i]
            if tok == .forallKw {
                let startDepth = depth
                var j = i + 1
                var scanDepth = startDepth
                var foundDot = false
                while j < n {
                    switch tokens[j] {
                    case .lparen, .lbracket, .lbrace:
                        scanDepth += 1
                    case .rparen, .rbracket, .rbrace:
                        scanDepth = max(0, scanDepth - 1)
                    case .dot:
                        if scanDepth == startDepth {
                            foundDot = true
                        }
                    default:
                        break
                    }
                    j += 1
                    if foundDot { break }
                }
                if foundDot {
                    i = j
                    continue
                }
            }

            switch tok {
            case .lparen, .lbracket, .lbrace:
                depth += 1
            case .rparen, .rbracket, .rbrace:
                depth = max(0, depth - 1)
            default:
                break
            }
            out.append(tok)
            i += 1
        }
        return out
    }

    static func extractConstraintsAndBody(_ tokens: [Token]) -> (constraints: [String], body: [Token]) {
        var depth = 0
        var lastFatArrowIdx: Int? = nil

        for (idx, tok) in tokens.enumerated() {
            switch tok {
            case .lparen, .lbracket, .lbrace:
                depth += 1
            case .rparen, .rbracket, .rbrace:
                depth = max(0, depth - 1)
            case .fatArrow:
                if depth == 0 {
                    lastFatArrowIdx = idx
                }
            default:
                break
            }
        }

        guard let arrowIdx = lastFatArrowIdx else {
            return ([], tokens)
        }

        var constraints: [String] = []
        var seen: Set<String> = []
        for idx in 0..<arrowIdx {
            if case .typeCon(let name) = tokens[idx] {
                let lower = name.lowercased()
                if seen.insert(lower).inserted {
                    constraints.append(lower)
                }
            }
        }
        let body = arrowIdx + 1 < tokens.count ? Array(tokens[(arrowIdx + 1)...]) : []
        return (constraints, body)
    }

    static func unwrapRedundantOuterParens(_ tokens: [Token]) -> [Token] {
        var current = tokens
        while current.count > 2 && current.first == .lparen && current.last == .rparen {
            var depth = 0
            var closesEarly = false
            var hasTopLevelComma = false

            for idx in 0..<(current.count - 1) {
                switch current[idx] {
                case .lparen, .lbracket, .lbrace:
                    depth += 1
                case .rparen, .rbracket, .rbrace:
                    depth -= 1
                    if depth == 0 {
                        closesEarly = true
                    }
                case .comma:
                    if depth == 1 {
                        hasTopLevelComma = true
                    }
                default:
                    break
                }
                if closesEarly || hasTopLevelComma { break }
            }

            if closesEarly || hasTopLevelComma {
                break
            }
            current = Array(current.dropFirst().dropLast())
        }
        return current
    }

    static func containsTopLevelArrow(_ tokens: [Token]) -> Bool {
        var depth = 0
        for tok in tokens {
            switch tok {
            case .lparen, .lbracket, .lbrace: depth += 1
            case .rparen, .rbracket, .rbrace: depth = max(0, depth - 1)
            case .arrow:
                if depth == 0 { return true }
            default: break
            }
        }
        return false
    }

    static func splitTopLevelArrows(_ tokens: [Token]) -> [[Token]] {
        var parts: [[Token]] = []
        var remainder = unwrapRedundantOuterParens(tokens)

        while !remainder.isEmpty {
            var depth = 0
            var current: [Token] = []
            var didSplit = false

            for (idx, tok) in remainder.enumerated() {
                switch tok {
                case .lparen, .lbracket, .lbrace:
                    depth += 1
                    current.append(tok)
                case .rparen, .rbracket, .rbrace:
                    depth = max(0, depth - 1)
                    current.append(tok)
                case .arrow where depth == 0:
                    if !current.isEmpty {
                        parts.append(current)
                    }
                    remainder = idx + 1 < remainder.count
                        ? unwrapRedundantOuterParens(Array(remainder[(idx + 1)...]))
                        : []
                    didSplit = true
                default:
                    current.append(tok)
                }
                if didSplit { break }
            }

            if !didSplit {
                if !current.isEmpty {
                    parts.append(current)
                }
                break
            }
        }

        return parts
    }

    static func renderTokens(
        _ tokens: [Token],
        varMap: inout [String: Int],
        bindNewVars: Bool
    ) -> String {
        var out = ""
        out.reserveCapacity(tokens.count * 3)
        var prevEndsAtom = false

        for tok in tokens {
            let currStartsAtom: Bool
            let currEndsAtom: Bool
            let piece: String

            switch tok {
            case .arrow:
                piece = "->"
                currStartsAtom = false
                currEndsAtom = false
            case .fatArrow:
                piece = "=>"
                currStartsAtom = false
                currEndsAtom = false
            case .doubleColon:
                piece = "::"
                currStartsAtom = false
                currEndsAtom = false
            case .forallKw:
                continue
            case .lparen:
                piece = "("
                currStartsAtom = true
                currEndsAtom = false
            case .rparen:
                piece = ")"
                currStartsAtom = false
                currEndsAtom = true
            case .lbracket:
                piece = "["
                currStartsAtom = true
                currEndsAtom = false
            case .rbracket:
                piece = "]"
                currStartsAtom = false
                currEndsAtom = true
            case .lbrace:
                piece = "{"
                currStartsAtom = true
                currEndsAtom = false
            case .rbrace:
                piece = "}"
                currStartsAtom = false
                currEndsAtom = true
            case .comma:
                piece = ","
                currStartsAtom = false
                currEndsAtom = false
            case .dot:
                piece = "."
                currStartsAtom = false
                currEndsAtom = false
            case .typeVar(let name):
                if let existing = varMap[name] {
                    piece = "$\(existing)"
                } else if bindNewVars {
                    let nextId = varMap.count
                    varMap[name] = nextId
                    piece = "$\(nextId)"
                } else {
                    piece = "_"
                }
                currStartsAtom = true
                currEndsAtom = true
            case .typeCon(let name):
                piece = name
                currStartsAtom = true
                currEndsAtom = true
            case .symbol(let sym):
                piece = sym
                currStartsAtom = true
                currEndsAtom = true
            }

            if prevEndsAtom && currStartsAtom {
                out.append(" ")
            }
            out.append(piece)
            prevEndsAtom = currEndsAtom
        }

        return out
    }
}
