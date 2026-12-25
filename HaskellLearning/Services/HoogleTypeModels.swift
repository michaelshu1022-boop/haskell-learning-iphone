import Foundation

// MARK: - Pure-Swift Hoogle α-Equivalent & Argument-Order-Independent Type Canonicalizer

public struct HoogleCanonicalType: Equatable, Hashable, Sendable {
    public let alphaSkeleton: String
    public let alphaSkeletonUTF8: [UInt8]
    public let reorderedFingerprint: String?
    public let constraints: [String]
    public let arity: Int

    public init(
        alphaSkeleton: String,
        reorderedFingerprint: String?,
        constraints: [String],
        arity: Int
    ) {
        self.alphaSkeleton = alphaSkeleton
        self.alphaSkeletonUTF8 = Array(alphaSkeleton.utf8)
        self.reorderedFingerprint = reorderedFingerprint
        self.constraints = constraints
        self.arity = arity
    }
}

public enum HoogleTypeCanonicalizer {
    enum Token: Equatable {
        case arrow          // ->
        case fatArrow       // =>
        case doubleColon    // ::
        case forallKw       // forall
        case lparen         // (
        case rparen         // )
        case lbracket       // [
        case rbracket       // ]
        case lbrace         // {
        case rbrace         // }
        case comma          // ,
        case dot            // .
        case typeVar(String)
        case typeCon(String)
        case symbol(String)
    }

    /// Returns true when the user query looks like a Haskell type signature query
    /// (containing `->`, `=>`, `::`, or Unicode equivalents `→`, `⇒`, `∷`).
    public static func isTypeSignatureQuery(_ raw: String) -> Bool {
        raw.contains("->")
            || raw.contains("=>")
            || raw.contains("::")
            || raw.contains("→")
            || raw.contains("⇒")
            || raw.contains("∷")
    }

    /// Extracts and canonicalizes all individual Haskell type signatures from a potentially
    /// multi-line curated signature block (e.g. `class Functor f where\n  fmap :: ...`).
    public static func canonicalizeAll(from rawBlock: String) -> [HoogleCanonicalType] {
        guard !rawBlock.isEmpty else { return [] }
        let lines = rawBlock.split(whereSeparator: \.isNewline)
        var results: [HoogleCanonicalType] = []
        var seenSkeletons: Set<String> = []

        if lines.count <= 1 {
            if let single = canonicalize(rawBlock) {
                return [single]
            }
            return []
        }

        for rawLine in lines {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty, !line.hasPrefix("--"), !line.hasPrefix("class "), !line.hasPrefix("data "),
                  !line.hasPrefix("newtype "), !line.hasPrefix("type ") else { continue }
            guard line.contains("::") || line.contains("->") || line.contains("=>") else { continue }
            if let canonical = canonicalize(line), seenSkeletons.insert(canonical.alphaSkeleton).inserted {
                results.append(canonical)
            }
        }
        return results
    }

    /// Canonicalizes a single Haskell type signature into:
    /// 1. Deterministic left-to-right α-normalized skeleton (`($0->$1)->[$0]->[$1]`).
    /// 2. Variable-order-independent argument-multiset fingerprint for `flip` / reordered-argument queries.
    /// 3. Lowercased constraint class names for optional tie-breaking bonus.
    public static func canonicalize(_ raw: String) -> HoogleCanonicalType? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        var tokens = tokenize(trimmed)
        guard !tokens.isEmpty else { return nil }

        // 1. Strip leading `name ::` or `(op) ::` at depth 0 before any `->`, `=>`, or `forall`.
        tokens = stripLeadingNameDoubleColon(tokens)
        guard !tokens.isEmpty else { return nil }

        // 2. Strip `forall ... .` quantifiers (both top-level and higher-rank).
        tokens = stripForallClauses(tokens)
        guard !tokens.isEmpty else { return nil }

        // 3. Strip top-level `Constraint =>` context while preserving constraint names for bonus scoring.
        let (constraints, bodyTokens) = extractConstraintsAndBody(tokens)
        guard !bodyTokens.isEmpty else { return nil }

        // 4. Split top-level `->` respecting nested `(...)`, `[...]`, `{...}` and right-associativity.
        let rawParts = splitTopLevelArrows(bodyTokens)
        guard !rawParts.isEmpty else { return nil }

        let cleanedParts: [[Token]] = rawParts.enumerated().map { idx, part in
            let isReturn = (idx == rawParts.count - 1)
            let unwrapped = unwrapRedundantOuterParens(part)
            if !isReturn && containsTopLevelArrow(unwrapped) {
                var wrapped: [Token] = []
                wrapped.reserveCapacity(unwrapped.count + 2)
                wrapped.append(.lparen)
                wrapped.append(contentsOf: unwrapped)
                wrapped.append(.rparen)
                return wrapped
            }
            return unwrapped
        }

        // 5. Left-to-right α-normalization (`$0`, `$1`, `$2`, ...).
        var alphaVarMap: [String: Int] = [:]
        var alphaParts: [String] = []
        alphaParts.reserveCapacity(cleanedParts.count)
        for part in cleanedParts {
            alphaParts.append(renderTokens(part, varMap: &alphaVarMap, bindNewVars: true))
        }
        let alphaSkeleton = alphaParts.joined(separator: "->")
        guard !alphaSkeleton.isEmpty else { return nil }

        let arity = max(0, cleanedParts.count - 1)

        // 6. Argument-order-independent fingerprint (for >= 2 arguments, e.g. `flip` or reordered params).
        let reorderedFingerprint: String?
        if arity >= 2, let returnTokens = cleanedParts.last {
            let argTokensList = Array(cleanedParts.dropLast())
            var rMap: [String: Int] = [:]
            let renderedRet = renderTokens(returnTokens, varMap: &rMap, bindNewVars: true)

            let shapedArgs: [(shape: String, tokens: [Token])] = argTokensList.map { arg in
                var readOnlyMap = rMap
                let shape = renderTokens(arg, varMap: &readOnlyMap, bindNewVars: false)
                return (shape, arg)
            }
            let sortedArgs = shapedArgs.sorted { $0.shape < $1.shape }

            var renderedArgs: [String] = []
            renderedArgs.reserveCapacity(sortedArgs.count)
            for item in sortedArgs {
                renderedArgs.append(renderTokens(item.tokens, varMap: &rMap, bindNewVars: true))
            }
            renderedArgs.sort()
            reorderedFingerprint = "\(renderedRet)||\(renderedArgs.joined(separator: "|"))"
        } else {
            reorderedFingerprint = nil
        }

        return HoogleCanonicalType(
            alphaSkeleton: alphaSkeleton,
            reorderedFingerprint: reorderedFingerprint,
            constraints: constraints,
            arity: arity
        )
    }
}
