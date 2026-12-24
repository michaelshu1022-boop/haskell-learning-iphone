import SwiftUI

// MARK: - GeckoGraph (2024) Visual Type-Language AST & O(n) Parser

/// Structural AST for Haskell type signatures powering `GeckoTypeSignatureDiagram`.
/// Expresses polymorphic type variables, functorial/monadic containers, right-associative
/// curried function arrows, higher-order function slots, tuples, lists, and typed holes.
indirect enum GeckoTypeNode: Equatable, Hashable, Sendable {
    case typeVar(String)
    case concrete(String)
    case container(wrapper: String, args: [GeckoTypeNode])
    case function(from: GeckoTypeNode, to: GeckoTypeNode)
    case hole
    case tuple([GeckoTypeNode])
    case list(GeckoTypeNode)

    /// Exact lambda-calculus / Haskell function order:
    /// - `0`: value (`a`, `[a]`, `m a`, `Int`)
    /// - `1`: first-order function (`a -> b`, `Int -> Int -> Int`, `m a -> t m a`)
    /// - `2`: higher-order function (`(a -> b) -> f a -> f b`, `f (a -> b) -> f a -> f b`, `m a -> (a -> m b) -> m b`)
    /// - `3+`: higher-order combinator (`((a -> b) -> c) -> d`)
    var functionOrder: Int {
        switch self {
        case .typeVar, .concrete, .hole:
            return 0
        case .list(let element):
            return element.functionOrder
        case .tuple(let elements):
            return elements.map(\.functionOrder).max() ?? 0
        case .container(_, let args):
            return args.map(\.functionOrder).max() ?? 0
        case .function(let from, let to):
            return max(from.functionOrder + 1, to.functionOrder)
        }
    }

    var functionOrderLabel: String {
        switch functionOrder {
        case 0: return "0阶 值"
        case 1: return "1阶 函数"
        case 2: return "2阶 高阶函数"
        case 3: return "3阶 组合子"
        default: return "\(functionOrder)阶 组合子"
        }
    }

    /// Flattens a right-associative arrow chain (`A -> B -> C`) into curried parameter sockets and return node.
    var curriedChain: (arguments: [GeckoTypeNode], result: GeckoTypeNode) {
        var args: [GeckoTypeNode] = []
        var cursor = self
        while case .function(let from, let to) = cursor {
            args.append(from)
            cursor = to
        }
        return (args, cursor)
    }

    /// True if this node is itself a function or wraps a function (e.g., `f (a -> b)` or `m (a, w -> w)`).
    var containsFunction: Bool {
        switch self {
        case .typeVar, .concrete, .hole:
            return false
        case .function:
            return true
        case .list(let element):
            return element.containsFunction
        case .tuple(let elements):
            return elements.contains(where: \.containsFunction)
        case .container(_, let args):
            return args.contains(where: \.containsFunction)
        }
    }

    /// Collects distinct value-level polymorphic type variables in left-to-right appearance order.
    func collectTypeVariables(into result: inout [String], seen: inout Set<String>) {
        switch self {
        case .typeVar(let name):
            if seen.insert(name).inserted {
                result.append(name)
            }
        case .concrete, .hole:
            break
        case .list(let element):
            element.collectTypeVariables(into: &result, seen: &seen)
        case .tuple(let elements):
            for elem in elements {
                elem.collectTypeVariables(into: &result, seen: &seen)
            }
        case .container(_, let args):
            for arg in args {
                arg.collectTypeVariables(into: &result, seen: &seen)
            }
        case .function(let from, let to):
            from.collectTypeVariables(into: &result, seen: &seen)
            to.collectTypeVariables(into: &result, seen: &seen)
        }
    }

    var distinctTypeVariables: [String] {
        var result: [String] = []
        var seen: Set<String> = []
        collectTypeVariables(into: &result, seen: &seen)
        return result
    }

    var compactSummary: String {
        switch self {
        case .typeVar(let name), .concrete(let name):
            return name
        case .hole:
            return "_"
        case .list(let element):
            return "[\(element.compactSummary)]"
        case .tuple(let elements):
            return "(\(elements.map(\.compactSummary).joined(separator: ", ")))"
        case .container(let wrapper, let args):
            let renderedArgs = args.map { arg -> String in
                switch arg {
                case .function, .container:
                    return "(\(arg.compactSummary))"
                default:
                    return arg.compactSummary
                }
            }.joined(separator: " ")
            return "\(wrapper) \(renderedArgs)"
        case .function(let from, let to):
            let lhs: String = {
                if case .function = from { return "(\(from.compactSummary))" }
                return from.compactSummary
            }()
            return "\(lhs) -> \(to.compactSummary)"
        }
    }
}

struct ParsedGeckoSignature: Equatable, Sendable {
    let methodName: String?
    let constraint: String?
    let root: GeckoTypeNode
}

struct TypeclassPrimaryMethod: Equatable, Sendable {
    let methodName: String
    let typeSignature: String
}

/// Deterministic, linear-time O(n) lexer and recursive-descent parser for Haskell type signatures.
/// Thread-safe memoization guarantees O(1) lookups across theme toggles, font-scale changes, and candidate taps.
enum GeckoTypeSignatureParser {
    private final class CacheBox: @unchecked Sendable {
        let lock = NSLock()
        var parsedSignatures: [String: ParsedGeckoSignature] = [:]
        var primaryMethods: [String: TypeclassPrimaryMethod?] = [:]
        var didPrewarm: Bool = false
    }

    private static let cache = CacheBox()

    /// Pre-parses all 24 typeclass primary signatures and all 20 Typed Hole + candidate signatures
    /// once off-main-thread so switching holes or opening the specimen sheet hits 100% O(1) cache.
    static func prewarm(dataset: TypeclassGraphDataset) {
        cache.lock.lock()
        let alreadyDone = cache.didPrewarm
        if !alreadyDone {
            cache.didPrewarm = true
        }
        cache.lock.unlock()
        guard !alreadyDone else { return }

        for node in dataset.nodes {
            if let primary = extractPrimaryMethod(for: node) {
                _ = parse(primary.typeSignature)
            }
        }
        for hole in dataset.typedHoles {
            _ = parse(hole.inferredHoleType)
            for candidate in hole.candidates {
                _ = parse(candidate.typeSignature)
            }
        }
    }

    private enum Token: Equatable {
        case arrow
        case lParen
        case rParen
        case lBracket
        case rBracket
        case comma
        case underscore
        case ident(String)
    }

    /// Preferred canonical defining combinator for each Typeclassopedia node so the visual diagram
    /// immediately contrasts `Functor`, `Applicative`, `Monad`, `Contravariant`, `Bifunctor`, `Traversable`, etc.
    private static let preferredPrimaryMethodByTypeclass: [String: String] = [
        "Eq": "(==)",
        "Ord": "compare",
        "Show": "show",
        "Semigroup": "(<>)",
        "Monoid": "mempty",
        "Functor": "fmap",
        "Applicative": "(<*>)",
        "Alternative": "(<|>)",
        "Monad": "(>>=)",
        "MonadFail": "fail",
        "MonadPlus": "mplus",
        "MonadFix": "mfix",
        "MonadTrans": "lift",
        "MonadIO": "liftIO",
        "MonadReader": "local",
        "MonadState": "state",
        "MonadWriter": "listen",
        "MonadError": "catchError",
        "Contravariant": "contramap",
        "Bifunctor": "bimap",
        "Foldable": "foldMap",
        "Bifoldable": "bifoldMap",
        "Traversable": "traverse",
        "Bitraversable": "bitraverse",
        "Category": "(.)",
        "Arrow": "arr",
        "Profunctor": "dimap",
        "Comonad": "extend"
    ]

    /// Extracts the primary defining method signature from a `TypeclassNode`'s `coreSignature`.
    static func extractPrimaryMethod(for node: TypeclassNode) -> TypeclassPrimaryMethod? {
        cache.lock.lock()
        if let hit = cache.primaryMethods[node.id] {
            cache.lock.unlock()
            return hit
        }
        cache.lock.unlock()

        let computed = computePrimaryMethod(for: node)

        cache.lock.lock()
        cache.primaryMethods[node.id] = computed
        cache.lock.unlock()
        return computed
    }

    private static func computePrimaryMethod(for node: TypeclassNode) -> TypeclassPrimaryMethod? {
        let lines = node.coreSignature.split(separator: "\n", omittingEmptySubsequences: true)
        var candidates: [TypeclassPrimaryMethod] = []

        for rawLine in lines {
            let trimmed = stripLineComment(String(rawLine)).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty,
                  !trimmed.hasPrefix("class "),
                  !trimmed.hasPrefix("instance "),
                  !trimmed.hasPrefix("type "),
                  !trimmed.hasPrefix("data "),
                  let split = splitTopLevel(trimmed, delimiter: "::") else {
                continue
            }

            let rawNames = split.left.trimmingCharacters(in: .whitespacesAndNewlines)
            let sig = split.right.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !rawNames.isEmpty, !sig.isEmpty else { continue }

            // Handle grouped method declarations like `(<), (<=), (>), (>=) :: a -> a -> Bool`
            let firstMethodName = rawNames
                .split(separator: ",", maxSplits: 1)
                .first
                .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) } ?? rawNames

            candidates.append(TypeclassPrimaryMethod(methodName: firstMethodName, typeSignature: sig))
        }

        guard !candidates.isEmpty else { return nil }

        if let preferred = preferredPrimaryMethodByTypeclass[node.id],
           let matched = candidates.first(where: { $0.methodName == preferred }) {
            return matched
        }

        // Deterministic fallback: pick the structurally richest (highest function order) method, preserving order on ties.
        return candidates.max { lhs, rhs in
            parse(lhs.typeSignature).root.functionOrder < parse(rhs.typeSignature).root.functionOrder
        } ?? candidates.first
    }

    static func parse(_ rawInput: String) -> ParsedGeckoSignature {
        cache.lock.lock()
        if let hit = cache.parsedSignatures[rawInput] {
            cache.lock.unlock()
            return hit
        }
        cache.lock.unlock()

        let parsed = computeParsedSignature(rawInput)

        cache.lock.lock()
        if cache.parsedSignatures.count >= 512 {
            cache.parsedSignatures.removeAll(keepingCapacity: true)
        }
        cache.parsedSignatures[rawInput] = parsed
        cache.lock.unlock()
        return parsed
    }

    private static func computeParsedSignature(_ rawInput: String) -> ParsedGeckoSignature {
        let cleaned = stripTrailingProseAnnotation(stripLineComment(rawInput))
            .trimmingCharacters(in: .whitespacesAndNewlines)

        var methodName: String? = nil
        var remainder = cleaned

        if let colonSplit = splitTopLevel(remainder, delimiter: "::") {
            let lhs = colonSplit.left.trimmingCharacters(in: .whitespacesAndNewlines)
            let rhs = colonSplit.right.trimmingCharacters(in: .whitespacesAndNewlines)
            if !lhs.isEmpty, !rhs.isEmpty {
                methodName = lhs
                remainder = rhs
            }
        }

        var constraints: [String] = []
        while let arrowSplit = splitTopLevel(remainder, delimiter: "=>") {
            let lhs = arrowSplit.left.trimmingCharacters(in: .whitespacesAndNewlines)
            let rhs = arrowSplit.right.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !lhs.isEmpty, !rhs.isEmpty else { break }
            constraints.append(lhs)
            remainder = rhs
        }
        let constraint = constraints.isEmpty ? nil : constraints.joined(separator: " => ")

        let tokens = tokenize(remainder)
        guard !tokens.isEmpty else {
            let fallback: GeckoTypeNode = remainder == "_" ? .hole : .concrete(remainder.isEmpty ? "()" : remainder)
            return ParsedGeckoSignature(methodName: methodName, constraint: constraint, root: fallback)
        }

        var cursor = 0
        let root = parseType(tokens: tokens, cursor: &cursor)
        return ParsedGeckoSignature(methodName: methodName, constraint: constraint, root: root)
    }

    // MARK: - Preprocessing (Strictly O(n))

    private static func stripLineComment(_ text: String) -> String {
        let chars = Array(text)
        var i = 0
        while i + 1 < chars.count {
            if chars[i] == "-" && chars[i + 1] == "-" {
                return String(chars[0..<i])
            }
            i += 1
        }
        return text
    }

    /// Removes trailing Chinese prose annotations such as `a -> a  (统一为 e ~ String)` while
    /// preserving real Haskell tuple or parenthesized type expressions.
    private static func stripTrailingProseAnnotation(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.last == ")" else { return trimmed }
        let chars = Array(trimmed)
        var depth = 0
        var openIndex: Int? = nil
        for i in stride(from: chars.count - 1, through: 0, by: -1) {
            if chars[i] == ")" {
                depth += 1
            } else if chars[i] == "(" {
                depth -= 1
                if depth == 0 {
                    openIndex = i
                    break
                }
            }
        }
        guard let start = openIndex, start > 0 else { return trimmed }
        let inner = chars[(start + 1)..<(chars.count - 1)]
        let containsNonASCII = inner.contains { scalarChar in
            scalarChar.unicodeScalars.contains { $0.value > 0x7F }
        }
        if containsNonASCII {
            return String(chars[0..<start]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return trimmed
    }

    private static func splitTopLevel(_ text: String, delimiter: String) -> (left: String, right: String)? {
        let chars = Array(text)
        let delim = Array(delimiter)
        guard delim.count == 2, chars.count >= 2 else { return nil }
        var parenDepth = 0
        var bracketDepth = 0
        var i = 0
        while i < chars.count {
            let ch = chars[i]
            if ch == "(" {
                parenDepth += 1
            } else if ch == ")" {
                parenDepth = max(0, parenDepth - 1)
            } else if ch == "[" {
                bracketDepth += 1
            } else if ch == "]" {
                bracketDepth = max(0, bracketDepth - 1)
            } else if parenDepth == 0 && bracketDepth == 0 && i + 1 < chars.count &&
                        ch == delim[0] && chars[i + 1] == delim[1] {
                return (
                    left: String(chars[0..<i]),
                    right: String(chars[(i + 2)..<chars.count])
                )
            }
            i += 1
        }
        return nil
    }

    // MARK: - Single-Pass O(n) Tokenizer

    private static func tokenize(_ source: String) -> [Token] {
        let chars = Array(source)
        var tokens: [Token] = []
        tokens.reserveCapacity(max(8, chars.count / 2))

        var i = 0
        while i < chars.count {
            let ch = chars[i]
            if ch.isWhitespace {
                i += 1
                continue
            }
            if ch == "-" && i + 1 < chars.count && chars[i + 1] == ">" {
                tokens.append(.arrow)
                i += 2
                continue
            }
            if ch == "→" {
                tokens.append(.arrow)
                i += 1
                continue
            }
            switch ch {
            case "(":
                tokens.append(.lParen)
                i += 1
            case ")":
                tokens.append(.rParen)
                i += 1
            case "[":
                tokens.append(.lBracket)
                i += 1
            case "]":
                tokens.append(.rBracket)
                i += 1
            case ",":
                tokens.append(.comma)
                i += 1
            case "_":
                // Standalone `_` is a typed hole; `_foo` is a named hole/ident
                let start = i
                i += 1
                while i < chars.count && isIdentContinuation(chars[i]) {
                    i += 1
                }
                if i == start + 1 {
                    tokens.append(.underscore)
                } else {
                    tokens.append(.ident(String(chars[start..<i])))
                }
            default:
                if isIdentStart(ch) {
                    let start = i
                    i += 1
                    while i < chars.count && isIdentContinuation(chars[i]) {
                        i += 1
                    }
                    tokens.append(.ident(String(chars[start..<i])))
                } else {
                    // Gracefully skip unrecognized punctuation so we always terminate in O(n)
                    i += 1
                }
            }
        }
        return tokens
    }

    private static func isIdentStart(_ ch: Character) -> Bool {
        guard let scalar = ch.unicodeScalars.first, ch.unicodeScalars.count == 1 else { return false }
        let v = scalar.value
        return (v >= 65 && v <= 90) || (v >= 97 && v <= 122)
    }

    private static func isIdentContinuation(_ ch: Character) -> Bool {
        guard let scalar = ch.unicodeScalars.first, ch.unicodeScalars.count == 1 else { return false }
        let v = scalar.value
        return (v >= 65 && v <= 90) || (v >= 97 && v <= 122) || (v >= 48 && v <= 57) || v == 39 || v == 95
    }

    // MARK: - O(n) Recursive-Descent Parser

    private static func parseType(tokens: [Token], cursor: inout Int, depth: Int = 0) -> GeckoTypeNode {
        guard depth < 16 else {
            if cursor < tokens.count { cursor += 1 }
            return .concrete("…")
        }
        let lhs = parseApp(tokens: tokens, cursor: &cursor, depth: depth + 1)
        if cursor < tokens.count && tokens[cursor] == .arrow {
            cursor += 1
            let rhs = parseType(tokens: tokens, cursor: &cursor, depth: depth + 1)
            return .function(from: lhs, to: rhs)
        }
        return lhs
    }

    private static func parseApp(tokens: [Token], cursor: inout Int, depth: Int = 0) -> GeckoTypeNode {
        guard depth < 16 else {
            if cursor < tokens.count { cursor += 1 }
            return .concrete("…")
        }
        var atoms: [GeckoTypeNode] = []
        while cursor < tokens.count {
            switch tokens[cursor] {
            case .arrow, .rParen, .rBracket, .comma:
                break
            default:
                if let atom = parseAtom(tokens: tokens, cursor: &cursor, depth: depth + 1) {
                    atoms.append(atom)
                    continue
                }
            }
            break
        }

        guard let first = atoms.first else {
            return .concrete("()")
        }
        if atoms.count == 1 {
            return first
        }
        let args = Array(atoms.dropFirst())
        switch first {
        case .typeVar(let wrapper), .concrete(let wrapper):
            return .container(wrapper: wrapper, args: args)
        default:
            return .container(wrapper: first.compactSummary, args: args)
        }
    }

    private static func parseAtom(tokens: [Token], cursor: inout Int, depth: Int = 0) -> GeckoTypeNode? {
        guard cursor < tokens.count, depth < 16 else { return nil }
        switch tokens[cursor] {
        case .underscore:
            cursor += 1
            return .hole

        case .ident(let name):
            cursor += 1
            if let first = name.first, first.isLowercase {
                return .typeVar(name)
            }
            if name.hasPrefix("_") {
                return .hole
            }
            return .concrete(name)

        case .lParen:
            cursor += 1
            if cursor < tokens.count && tokens[cursor] == .rParen {
                cursor += 1
                return .concrete("()")
            }
            // Handle `(->)` operator type if encountered
            if cursor < tokens.count && tokens[cursor] == .arrow {
                cursor += 1
                if cursor < tokens.count && tokens[cursor] == .rParen {
                    cursor += 1
                }
                return .concrete("(->)")
            }
            let first = parseType(tokens: tokens, cursor: &cursor, depth: depth + 1)
            if cursor < tokens.count && tokens[cursor] == .comma {
                var elements: [GeckoTypeNode] = [first]
                while cursor < tokens.count && tokens[cursor] == .comma {
                    cursor += 1
                    elements.append(parseType(tokens: tokens, cursor: &cursor, depth: depth + 1))
                }
                if cursor < tokens.count && tokens[cursor] == .rParen {
                    cursor += 1
                }
                return .tuple(elements)
            }
            if cursor < tokens.count && tokens[cursor] == .rParen {
                cursor += 1
            }
            return first

        case .lBracket:
            cursor += 1
            if cursor < tokens.count && tokens[cursor] == .rBracket {
                cursor += 1
                return .concrete("[]")
            }
            let element = parseType(tokens: tokens, cursor: &cursor, depth: depth + 1)
            if cursor < tokens.count && tokens[cursor] == .rBracket {
                cursor += 1
            }
            return .list(element)

        case .arrow, .rParen, .rBracket, .comma:
            return nil
        }
    }
}

// MARK: - GeckoGraph Geometric Variable Identity System (Strictly Monochrome Shapes)

private enum GeckoVarGlyphKind: Int, CaseIterable, Sendable {
    case circle         // ● (a)
    case diamond        // ◆ (b)
    case triangle       // ▲ (c)
    case square         // ■ (r / e / d / s / w)
    case ring           // ○ (5th distinct var fallback)
    case hollowDiamond  // ◇ (6th distinct var fallback)
}

/// Deterministic geometric identity assignment so every distinct polymorphic variable (`a`, `b`, `c`, `r`/`e`, ...)
/// carries a unique, consistent vector shape across the entire signature without rainbow colors.
private struct GeckoTypeVarRegistry: Sendable {
    private let mapping: [String: GeckoVarGlyphKind]
    let orderedVars: [String]

    init(variables: [String]) {
        self.orderedVars = variables
        var assigned: [String: GeckoVarGlyphKind] = [:]
        var used: Set<GeckoVarGlyphKind> = []

        // Pin canonical GeckoGraph anchors first (`a -> ●`, `b -> ◆`, `c -> ▲`, `r/e -> ■`)
        let pinned: [(String, GeckoVarGlyphKind)] = [
            ("a", .circle),
            ("b", .diamond),
            ("c", .triangle),
            ("r", .square),
            ("e", .square)
        ]
        for (name, glyph) in pinned where variables.contains(name) {
            if !used.contains(glyph) {
                assigned[name] = glyph
                used.insert(glyph)
            }
        }

        // Assign remaining distinct variables deterministically in appearance order without shape collision
        let fallbackOrder: [GeckoVarGlyphKind] = [.square, .circle, .diamond, .triangle, .ring, .hollowDiamond]
        for name in variables where assigned[name] == nil {
            if let next = fallbackOrder.first(where: { !used.contains($0) }) {
                assigned[name] = next
                used.insert(next)
            } else {
                let idx = abs(name.hashValue) % GeckoVarGlyphKind.allCases.count
                assigned[name] = GeckoVarGlyphKind(rawValue: idx) ?? .square
            }
        }

        self.mapping = assigned
    }

    func glyph(for name: String) -> GeckoVarGlyphKind {
        if let mapped = mapping[name] { return mapped }
        switch name {
        case "a": return .circle
        case "b": return .diamond
        case "c": return .triangle
        case "r", "e", "s", "w", "d": return .square
        default: return .ring
        }
    }
}

private struct GeckoDiamondShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
        path.closeSubpath()
        return path
    }
}

private struct GeckoTriangleShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

private struct GeckoVarGlyphView: View {
    let kind: GeckoVarGlyphKind
    let size: CGFloat
    let color: Color

    var body: some View {
        Group {
            switch kind {
            case .circle:
                Circle()
                    .fill(color)
            case .diamond:
                GeckoDiamondShape()
                    .fill(color)
            case .triangle:
                GeckoTriangleShape()
                    .fill(color)
            case .square:
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(color)
            case .ring:
                Circle()
                    .strokeBorder(color, lineWidth: 1.45)
            case .hollowDiamond:
                GeckoDiamondShape()
                    .stroke(color, lineWidth: 1.35)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Vertically-Centered Wrapping Blueprint Flow Layout

/// Precision wrapping flow layout that vertically centers every stage in each row along one optical
/// baseline, preventing any horizontal clipping across `.compact / .standard / .large` font scales.
struct GeckoCenteredFlowLayout: Layout {
    var horizontalSpacing: CGFloat = 7
    var verticalSpacing: CGFloat = 9

    private struct Row {
        var items: [(subview: LayoutSubview, size: CGSize)] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func computeRows(maxWidth: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var current = Row()

        for subview in subviews {
            let size = subview.sizeThatFits(ProposedViewSize(width: maxWidth.isFinite ? maxWidth : nil, height: nil))
            let proposedWidth = current.items.isEmpty ? size.width : (current.width + horizontalSpacing + size.width)
            if !current.items.isEmpty && proposedWidth > maxWidth {
                rows.append(current)
                current = Row(items: [(subview, size)], width: size.width, height: size.height)
            } else {
                current.items.append((subview, size))
                current.width = proposedWidth
                current.height = max(current.height, size.height)
            }
        }
        if !current.items.isEmpty {
            rows.append(current)
        }
        return rows
    }

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        let rows = computeRows(maxWidth: maxWidth, subviews: subviews)
        let widestRow = rows.map(\.width).max() ?? 0
        let totalHeight = rows.enumerated().reduce(CGFloat(0)) { acc, entry in
            acc + entry.element.height + (entry.offset > 0 ? verticalSpacing : 0)
        }
        return CGSize(
            width: proposal.width ?? widestRow,
            height: totalHeight
        )
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        let maxWidth = bounds.width > 0 ? bounds.width : .infinity
        let rows = computeRows(maxWidth: maxWidth, subviews: subviews)
        var y = bounds.minY

        for row in rows {
            var x = bounds.minX
            let rowMidY = y + row.height * 0.5
            for item in row.items {
                let itemY = rowMidY - item.size.height * 0.5
                item.subview.place(
                    at: CGPoint(x: x, y: itemY),
                    anchor: .topLeading,
                    proposal: ProposedViewSize(item.size)
                )
                x += item.size.width + horizontalSpacing
            }
            y += row.height + verticalSpacing
        }
    }
}

// MARK: - GeckoGraph Visual Signature Blueprint (`GeckoTypeSignatureDiagram`)

enum GeckoHoleSocketState: Equatable {
    case none
    case open(placeholder: String)
    case unified(code: String)
    case mismatch(placeholder: String, attemptedCode: String)

    var isUnified: Bool {
        if case .unified = self { return true }
        return false
    }

    var isOpenOrMismatch: Bool {
        switch self {
        case .open, .mismatch: return true
        case .none, .unified: return false
        }
    }
}

struct GeckoCandidateComparison: Equatable {
    let code: String
    let typeSignature: String
    let isValid: Bool
}

struct GeckoContextBlueprint: Equatable {
    let typeclassName: String
    let methodName: String
    let typeSignature: String
}

enum GeckoPlateSurface {
    case workbench
    case sheet
}

/// Pure Visual Polymorphism & Currying Blueprint inspired by GeckoGraph (2024):
/// - Geometric identity markers (`● a`, `◆ b`, `▲ c`, `■ r/e`) track polymorphic flow in 2+1 monochrome style.
/// - Architectural capsule frames (`f [ ● a ]`, `m [ ◆ b ]`) visualize functorial / monadic contexts.
/// - Recessed nested socket plates (`[ λ ● a → ◆ b ]`) expose higher-order function slots & exact function order.
/// - Open dashed Signature Indigo hole sockets (`_`) animate shut into solid Muted Sage upon valid unification.
struct GeckoTypeSignatureDiagram: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    let title: String
    let methodName: String?
    let signature: String
    let holeState: GeckoHoleSocketState
    let candidateComparison: GeckoCandidateComparison?
    let contextBlueprint: GeckoContextBlueprint?
    let surfaceStyle: GeckoPlateSurface

    init(
        title: String,
        methodName: String?,
        signature: String,
        holeState: GeckoHoleSocketState,
        candidateComparison: GeckoCandidateComparison?,
        contextBlueprint: GeckoContextBlueprint?,
        surfaceStyle: GeckoPlateSurface
    ) {
        self.title = title
        self.methodName = methodName
        self.signature = signature
        self.holeState = holeState
        self.candidateComparison = candidateComparison
        self.contextBlueprint = contextBlueprint
        self.surfaceStyle = surfaceStyle
    }

    private var parsed: ParsedGeckoSignature {
        GeckoTypeSignatureParser.parse(signature)
    }

    private var leftRailColor: Color {
        switch holeState {
        case .unified:
            return palette.jade
        case .mismatch:
            return palette.vermilion
        case .open:
            return palette.accent
        case .none:
            return parsed.root.functionOrder >= 2 ? palette.accent : palette.structuralRule
        }
    }

    private var plateBackground: Color {
        switch surfaceStyle {
        case .workbench: return palette.folio
        case .sheet: return palette.canvas
        }
    }

    private var stageBackground: Color {
        switch surfaceStyle {
        case .workbench:
            return palette.codeWell.opacity(palette.isDark ? 0.72 : 0.62)
        case .sheet:
            return palette.codeWell.opacity(palette.isDark ? 0.85 : 0.72)
        }
    }

    var body: some View {
        let parsedSig = parsed
        let root = parsedSig.root
        let chain = root.curriedChain
        let registry = GeckoTypeVarRegistry(variables: root.distinctTypeVariables)
        let order = root.functionOrder
        let showOrderBadge = order >= 2
        let orderTone: EditorialBadgeTone = holeState.isUnified ? .verified : .accent
        let resolvedMethodName = methodName ?? parsedSig.methodName
        let candidateParsed: ParsedGeckoSignature? = candidateComparison.map {
            GeckoTypeSignatureParser.parse($0.typeSignature)
        }

        HStack(alignment: .top, spacing: 0) {
            Rectangle()
                .fill(leftRailColor)
                .frame(width: 2.5)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 0) {
                // Header strip (wrapping cleanly across all 3 font scales with zero clipping)
                headerBar(
                    constraint: parsedSig.constraint,
                    orderLabel: showOrderBadge ? root.functionOrderLabel : nil,
                    orderTone: orderTone
                )

                HairlineDivider()

                // Blueprint stage: method/hole anchor + right-associative curried chain
                VStack(alignment: .leading, spacing: 10) {
                    GeckoCenteredFlowLayout(horizontalSpacing: 7, verticalSpacing: 9) {
                        switch holeState {
                        case .none:
                            if let name = resolvedMethodName, !name.isEmpty {
                                methodAnchorChip(name)
                                doubleColonSeparator
                            }
                        case .open(let placeholder):
                            typedHoleSocketChip(
                                isUnified: false,
                                isMismatch: false,
                                label: placeholder
                            )
                            doubleColonSeparator
                        case .unified(let code):
                            typedHoleSocketChip(
                                isUnified: true,
                                isMismatch: false,
                                label: code
                            )
                            doubleColonSeparator
                        case .mismatch(let placeholder, _):
                            typedHoleSocketChip(
                                isUnified: false,
                                isMismatch: true,
                                label: placeholder
                            )
                            doubleColonSeparator
                        }

                        if chain.arguments.isEmpty {
                            GeckoTypeNodeView(
                                node: chain.result,
                                registry: registry,
                                depth: 0,
                                isInsideHigherOrderSlot: false
                            )
                        } else {
                            ForEach(Array(chain.arguments.enumerated()), id: \.offset) { _, arg in
                                GeckoTypeNodeView(
                                    node: arg,
                                    registry: registry,
                                    depth: 0,
                                    isInsideHigherOrderSlot: false
                                )

                                curriedArrowSeparator
                            }

                            GeckoTypeNodeView(
                                node: chain.result,
                                registry: registry,
                                depth: 0,
                                isInsideHigherOrderSlot: false
                            )
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                            .fill(stageBackground)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                            .strokeBorder(
                                holeState.isUnified
                                    ? palette.jade.opacity(0.40)
                                    : palette.hairline,
                                lineWidth: holeState.isUnified ? 1.0 : 0.5
                            )
                    )

                    // Optional compact polymorphic context blueprint (links concrete hole to enclosing typeclass)
                    if let contextBlueprint {
                        enclosingContextStrip(contextBlueprint)
                    }

                    // Smoothly revealed candidate unification strip inside Typed Holes Workbench
                    if let comparison = candidateComparison, let candParsed = candidateParsed {
                        candidateUnificationStrip(
                            comparison: comparison,
                            candidateParsed: candParsed
                        )
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .fill(plateBackground)
        )
        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(
                    holeState.isUnified
                        ? palette.jade.opacity(0.45)
                        : palette.hairline,
                    lineWidth: palette.isHighContrast ? 1.25 : (holeState.isUnified ? 1.0 : 0.5)
                )
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilitySummary(parsed: parsedSig))
    }

    // MARK: - Subcomponents

    private func headerBar(
        constraint: String?,
        orderLabel: String?,
        orderTone: EditorialBadgeTone
    ) -> some View {
        let titleContent = HStack(spacing: 6) {
            Image(systemName: "point.topleft.down.to.point.bottomright.curvepath")
                .font(.system(size: max(11, round(11 * fontScale.scaleMultiplier)), weight: .semibold))
                .foregroundStyle(holeState.isUnified ? palette.jade : palette.secondaryInk)
                .accessibilityHidden(true)

            Text(title)
                .font(
                    EditorialFonts.scaled(
                        13,
                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                        scale: fontScale
                    )
                )
                .foregroundStyle(palette.ink)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)

            if let constraint, !constraint.isEmpty {
                Text("\(constraint) ⇒")
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(palette.linen, in: Capsule())
                    .overlay(Capsule().strokeBorder(palette.hairline, lineWidth: 0.5))
            }
        }

        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 8) {
                titleContent
                Spacer(minLength: 8)
                if let orderLabel {
                    EditorialBadge(orderLabel, tone: orderTone)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                titleContent
                if let orderLabel {
                    EditorialBadge(orderLabel, tone: orderTone)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(palette.codeHeader.opacity(0.68))
    }

    private func methodAnchorChip(_ name: String) -> some View {
        Text(name)
            .font(EditorialFonts.scaledCode(13, weight: .bold, scale: fontScale))
            .foregroundStyle(palette.ink)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                    .fill(palette.elevatedSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                    .strokeBorder(palette.structuralRule, lineWidth: 0.75)
            )
    }

    private func typedHoleSocketChip(
        isUnified: Bool,
        isMismatch: Bool,
        label: String
    ) -> some View {
        let fg: Color = isUnified ? palette.jade : (isMismatch ? palette.vermilion : palette.tintedSelectionInk)
        let bg: Color = isUnified ? palette.jadeTint : (isMismatch ? palette.vermilionTint : palette.tintedSelectionFill)
        let iconName: String = isUnified
            ? "checkmark.circle.fill"
            : (isMismatch ? "exclamationmark.circle" : "square.dashed")
        let shape = RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)

        return HStack(spacing: 5) {
            Image(systemName: iconName)
                .font(.system(size: max(12, round(12.5 * fontScale.scaleMultiplier)), weight: .semibold))
                .foregroundStyle(fg)
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.bounce, value: isUnified)
                .symbolEffectsRemoved(reduceMotion)
                .accessibilityHidden(true)

            Text(label)
                .font(EditorialFonts.scaledCode(13, weight: .bold, scale: fontScale))
                .foregroundStyle(fg)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5.5)
        .background(shape.fill(bg))
        .overlay(
            ZStack {
                // Open dashed Signature Indigo / Rose socket while awaiting valid unification
                shape
                    .strokeBorder(
                        fg,
                        style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [4.5, 3.5])
                    )
                    .opacity(isUnified ? 0 : 1)

                // Solid closed Muted Sage socket once unified
                shape
                    .strokeBorder(palette.jade, lineWidth: 1.5)
                    .opacity(isUnified ? 1 : 0)
            }
        )
    }

    private var doubleColonSeparator: some View {
        Text("::")
            .font(EditorialFonts.scaledCode(12.5, weight: .semibold, scale: fontScale))
            .foregroundStyle(palette.mutedInk)
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityHidden(true)
    }

    private var curriedArrowSeparator: some View {
        Image(systemName: "arrow.right")
            .font(.system(size: max(10.5, round(11 * fontScale.scaleMultiplier)), weight: .semibold))
            .foregroundStyle(palette.mutedInk)
            .accessibilityHidden(true)
    }

    private func enclosingContextStrip(_ context: GeckoContextBlueprint) -> some View {
        let ctxParsed = GeckoTypeSignatureParser.parse(context.typeSignature)
        let ctxChain = ctxParsed.root.curriedChain
        let ctxRegistry = GeckoTypeVarRegistry(variables: ctxParsed.root.distinctTypeVariables)

        return VStack(alignment: .leading, spacing: 7) {
            Text(context.typeclassName)
                .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale))
                .foregroundStyle(palette.mutedInk)
                .lineLimit(1)

            GeckoCenteredFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                Text(context.methodName)
                    .font(EditorialFonts.scaledCode(12, weight: .bold, scale: fontScale))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)

                Text("::")
                    .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
                    .accessibilityHidden(true)

                if let constraint = ctxParsed.constraint {
                    Text("\(constraint) ⇒")
                        .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }

                if ctxChain.arguments.isEmpty {
                    GeckoTypeNodeView(
                        node: ctxChain.result,
                        registry: ctxRegistry,
                        depth: 1,
                        isInsideHigherOrderSlot: false
                    )
                } else {
                    ForEach(Array(ctxChain.arguments.enumerated()), id: \.offset) { _, arg in
                        GeckoTypeNodeView(
                            node: arg,
                            registry: ctxRegistry,
                            depth: 1,
                            isInsideHigherOrderSlot: false
                        )
                        Image(systemName: "arrow.right")
                            .font(.system(size: max(9.5, round(10 * fontScale.scaleMultiplier)), weight: .semibold))
                            .foregroundStyle(palette.mutedInk)
                            .accessibilityHidden(true)
                    }
                    GeckoTypeNodeView(
                        node: ctxChain.result,
                        registry: ctxRegistry,
                        depth: 1,
                        isInsideHigherOrderSlot: false
                    )
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.canvas.opacity(palette.isDark ? 0.55 : 0.72), in: RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.5)
        )
    }

    private func candidateUnificationStrip(
        comparison: GeckoCandidateComparison,
        candidateParsed: ParsedGeckoSignature
    ) -> some View {
        let statusColor = comparison.isValid ? palette.jade : palette.vermilion
        let statusBg = comparison.isValid ? palette.jadeTint : palette.vermilionTint
        let candChain = candidateParsed.root.curriedChain
        let candRegistry = GeckoTypeVarRegistry(variables: candidateParsed.root.distinctTypeVariables)

        return GeckoCenteredFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
            Image(systemName: comparison.isValid ? "checkmark.circle.fill" : "xmark.circle.fill")
                .font(.system(size: max(12, round(12.5 * fontScale.scaleMultiplier)), weight: .semibold))
                .foregroundStyle(statusColor)
                .symbolEffect(.bounce, value: comparison.isValid)
                .symbolEffectsRemoved(reduceMotion)
                .accessibilityHidden(true)

            Text(comparison.code)
                .font(EditorialFonts.scaledCode(12, weight: .bold, scale: fontScale))
                .foregroundStyle(palette.ink)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)

            Text("::")
                .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale))
                .foregroundStyle(palette.mutedInk)

            if let constraint = candidateParsed.constraint {
                Text("\(constraint) ⇒")
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }

            if candChain.arguments.isEmpty {
                GeckoTypeNodeView(
                    node: candChain.result,
                    registry: candRegistry,
                    depth: 1,
                    isInsideHigherOrderSlot: false
                )
            } else {
                ForEach(Array(candChain.arguments.enumerated()), id: \.offset) { _, arg in
                    GeckoTypeNodeView(
                        node: arg,
                        registry: candRegistry,
                        depth: 1,
                        isInsideHigherOrderSlot: false
                    )
                    Image(systemName: "arrow.right")
                        .font(.system(size: max(9.5, round(10 * fontScale.scaleMultiplier)), weight: .semibold))
                        .foregroundStyle(palette.mutedInk)
                        .accessibilityHidden(true)
                }
                GeckoTypeNodeView(
                    node: candChain.result,
                    registry: candRegistry,
                    depth: 1,
                    isInsideHigherOrderSlot: false
                )
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(statusBg.opacity(0.65), in: RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(statusColor.opacity(0.32), lineWidth: 0.75)
        )
        .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
    }

    private func accessibilitySummary(parsed: ParsedGeckoSignature) -> String {
        let prefix = methodName ?? parsed.methodName ?? "类型空洞"
        let status: String = {
            switch holeState {
            case .none: return ""
            case .open: return "，待统一"
            case .unified(let code): return "，已由 \(code) 统一闭合"
            case .mismatch(_, let code): return "，候选 \(code) 未匹配"
            }
        }()
        return "\(title)，\(prefix) 的签名为 \(signature)，\(parsed.root.functionOrderLabel)\(status)"
    }
}

// MARK: - Recursive Visual Node Renderer (`GeckoTypeNodeView`)

private struct GeckoTypeNodeView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    let node: GeckoTypeNode
    let registry: GeckoTypeVarRegistry
    let depth: Int
    let isInsideHigherOrderSlot: Bool

    private var glyphSize: CGFloat {
        max(6.5, round((depth > 0 ? 6.8 : 7.6) * fontScale.scaleMultiplier))
    }

    private var tokenFontSize: CGFloat {
        depth > 0 ? 12.0 : 13.0
    }

    var body: some View {
        if depth >= 10 {
            Text(node.compactSummary)
                .font(EditorialFonts.scaledCode(tokenFontSize, weight: .medium, scale: fontScale))
                .foregroundStyle(palette.secondaryInk)
                .lineLimit(1)
        } else {
            nodeContent
        }
    }

    @ViewBuilder
    private var nodeContent: some View {
        switch node {
        case .typeVar(let name):
            HStack(spacing: 4.5) {
                GeckoVarGlyphView(
                    kind: registry.glyph(for: name),
                    size: glyphSize,
                    color: palette.ink
                )
                Text(name)
                    .font(EditorialFonts.scaledCode(tokenFontSize, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.horizontal, depth > 0 ? 7 : 8.5)
            .padding(.vertical, depth > 0 ? 3.5 : 4.5)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                    .fill(palette.elevatedSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                    .strokeBorder(
                        palette.structuralRule.opacity(palette.isHighContrast ? 0.95 : 0.78),
                        lineWidth: palette.isHighContrast ? 1.0 : 0.65
                    )
            )

        case .concrete(let name):
            Text(name)
                .font(EditorialFonts.scaledCode(tokenFontSize, weight: .medium, scale: fontScale))
                .foregroundStyle(palette.isHighContrast ? palette.ink : palette.secondaryInk)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, depth > 0 ? 7 : 8.5)
                .padding(.vertical, depth > 0 ? 3.5 : 4.5)
                .background(
                    RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                        .fill(palette.linen)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                        .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
                )

        case .hole:
            HStack(spacing: 4) {
                Image(systemName: "square.dashed")
                    .font(.system(size: max(10.5, round(11 * fontScale.scaleMultiplier)), weight: .semibold))
                    .foregroundStyle(palette.tintedSelectionInk)
                    .accessibilityHidden(true)
                Text("_")
                    .font(EditorialFonts.scaledCode(tokenFontSize, weight: .bold, scale: fontScale))
                    .foregroundStyle(palette.tintedSelectionInk)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                    .fill(palette.tintedSelectionFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                    .strokeBorder(
                        palette.tintedSelectionBorder,
                        style: StrokeStyle(lineWidth: 1.35, lineCap: .round, dash: [4, 3])
                    )
            )

        case .list(let element):
            architecturalCapsuleFrame(wrapperLabel: "[]", args: [element])

        case .container(let wrapper, let args):
            architecturalCapsuleFrame(wrapperLabel: wrapper, args: args)

        case .tuple(let elements):
            HStack(spacing: 4) {
                Text("(")
                    .font(EditorialFonts.scaledCode(tokenFontSize, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
                ForEach(Array(elements.enumerated()), id: \.offset) { idx, elem in
                    if idx > 0 {
                        Text(",")
                            .font(EditorialFonts.scaledCode(tokenFontSize - 1, weight: .medium, scale: fontScale))
                            .foregroundStyle(palette.mutedInk)
                    }
                    GeckoTypeNodeView(
                        node: elem,
                        registry: registry,
                        depth: depth + 1,
                        isInsideHigherOrderSlot: isInsideHigherOrderSlot
                    )
                }
                Text(")")
                    .font(EditorialFonts.scaledCode(tokenFontSize, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(depth.isMultiple(of: 2) ? palette.folio : palette.canvas)
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .strokeBorder(palette.structuralRule.opacity(0.70), lineWidth: 0.65)
            )

        case .function:
            // Recessed nested socket plate clearly denoting a higher-order function parameter `(a -> b)`
            let chain = node.curriedChain
            HStack(spacing: 5) {
                Text("λ")
                    .font(EditorialFonts.scaledCode(10.5, weight: .bold, scale: fontScale))
                    .foregroundStyle(palette.tintedSelectionInk)
                    .padding(.horizontal, 4.5)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                            .fill(palette.tintedSelectionFill)
                    )
                    .accessibilityHidden(true)

                ForEach(Array(chain.arguments.enumerated()), id: \.offset) { _, arg in
                    GeckoTypeNodeView(
                        node: arg,
                        registry: registry,
                        depth: depth + 1,
                        isInsideHigherOrderSlot: true
                    )
                    Image(systemName: "arrow.right")
                        .font(.system(size: max(9, round(9.5 * fontScale.scaleMultiplier)), weight: .semibold))
                        .foregroundStyle(palette.tintedSelectionInk.opacity(0.85))
                        .accessibilityHidden(true)
                }

                GeckoTypeNodeView(
                    node: chain.result,
                    registry: registry,
                    depth: depth + 1,
                    isInsideHigherOrderSlot: true
                )
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(palette.codeWell)
            )
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(palette.tintedSelectionFill.opacity(palette.isDark ? 0.55 : 0.65))
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .strokeBorder(
                        palette.tintedSelectionBorder,
                        lineWidth: palette.isHighContrast ? 1.25 : 0.9
                    )
            )
        }
    }

    /// Crisp architectural capsule frame (`f [ ● a ]`, `m [ ◆ b ]`, `Maybe [ Int ]`, `[] [ ● a ]`)
    /// showing values and nested functions living inside a functorial/monadic context.
    private func architecturalCapsuleFrame(wrapperLabel: String, args: [GeckoTypeNode]) -> some View {
        let outerFill: Color = depth.isMultiple(of: 2) ? palette.folio : palette.canvas
        let chamberFill: Color = depth.isMultiple(of: 2) ? palette.canvas : palette.folio

        return HStack(spacing: 5.5) {
            Text(wrapperLabel)
                .font(EditorialFonts.scaledCode(tokenFontSize, weight: .bold, scale: fontScale))
                .foregroundStyle(palette.ink)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.leading, 2)

            HStack(spacing: 4.5) {
                ForEach(Array(args.enumerated()), id: \.offset) { idx, arg in
                    if idx > 0 {
                        Text("·")
                            .font(EditorialFonts.scaledCode(11, weight: .bold, scale: fontScale))
                            .foregroundStyle(palette.mutedInk)
                            .accessibilityHidden(true)
                    }
                    GeckoTypeNodeView(
                        node: arg,
                        registry: registry,
                        depth: depth + 1,
                        isInsideHigherOrderSlot: isInsideHigherOrderSlot
                    )
                }
            }
            .padding(.horizontal, 5.5)
            .padding(.vertical, 3.5)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                    .fill(chamberFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: 0.5)
            )
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(outerFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(
                    palette.structuralRule.opacity(palette.isHighContrast ? 0.95 : 0.80),
                    lineWidth: palette.isHighContrast ? 1.1 : 0.75
                )
        )
    }
}
