import Foundation

// MARK: - Reverse Cross-Link & Symbol Index Precomputation Helpers

extension CurriculumRepository {
    nonisolated static func normalizeReverseLookupKey(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if trimmed.count >= 2, trimmed.first == "(", trimmed.last == ")" {
            let inner = String(trimmed.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
            if !inner.isEmpty, !inner.contains(" ") {
                return inner
            }
        }
        return trimmed
    }

    nonisolated static func extractReverseLookupTokens(from raw: String) -> [String] {
        let separators = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "(),/[]{}&;\""))
        var tokens: [String] = []
        var seen: Set<String> = []
        for piece in raw.lowercased().components(separatedBy: separators) {
            let cleaned = piece.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleaned.isEmpty else { continue }
            if seen.insert(cleaned).inserted {
                tokens.append(cleaned)
            }
        }
        return tokens
    }

    nonisolated static let qualifiedModulePrefixMap: [String: [String]] = [
        "M": ["Data.Map.Strict", "Data.Map", "Data.Map.Lazy"],
        "Map": ["Data.Map.Strict", "Data.Map", "Data.Map.Lazy"],
        "IM": ["Data.IntMap.Strict", "Data.IntMap", "Data.IntMap.Lazy"],
        "IntMap": ["Data.IntMap.Strict", "Data.IntMap", "Data.IntMap.Lazy"],
        "S": ["Data.Set"],
        "Set": ["Data.Set"],
        "IS": ["Data.IntSet"],
        "IntSet": ["Data.IntSet"],
        "Seq": ["Data.Sequence"],
        "T": ["Data.Text"],
        "TL": ["Data.Text.Lazy"],
        "TIO": ["Data.Text.IO"],
        "TLIO": ["Data.Text.Lazy.IO"],
        "TE": ["Data.Text.Encoding"],
        "BS": ["Data.ByteString"],
        "B": ["Data.ByteString"],
        "BL": ["Data.ByteString.Lazy"],
        "BSC": ["Data.ByteString.Char8"],
        "V": ["Data.Vector"],
        "VU": ["Data.Vector.Unboxed"],
        "VS": ["Data.Vector.Storable"],
        "L": ["Data.List"],
        "List": ["Data.List"],
        "NE": ["Data.List.NonEmpty"],
        "NonEmpty": ["Data.List.NonEmpty"],
        "C": ["Data.Char"],
        "Char": ["Data.Char"],
        "F": ["Data.Foldable"],
        "Foldable": ["Data.Foldable"],
        "Gen": ["Hedgehog.Gen"],
        "Range": ["Hedgehog.Range"],
        "QC": ["Test.QuickCheck"],
        "A": ["Data.Aeson"],
        "Aeson": ["Data.Aeson"],
        "STM": ["Control.Concurrent.STM"],
        "Async": ["Control.Concurrent.Async"],
    ]

    nonisolated static func stripOuterParens(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count >= 2 && trimmed.first == "(" && trimmed.last == ")" {
            let inner = String(trimmed.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
            if !inner.isEmpty && !inner.contains(" ") {
                return inner
            }
        }
        return trimmed
    }

    nonisolated static func sharesLeadingCaseClass(_ lhs: String, _ rhs: String) -> Bool {
        guard let lChar = lhs.first, let rChar = rhs.first else { return false }
        let lIsLetter = lChar.isLetter
        let rIsLetter = rChar.isLetter
        if !lIsLetter && !rIsLetter { return true }
        guard lIsLetter && rIsLetter else { return false }
        return lChar.isUppercase == rChar.isUppercase
    }

    nonisolated static func splitQualifiedTapToken(_ raw: String) -> (qualifier: String, bare: String)? {
        var working = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if working.count >= 2 && working.first == "`" && working.last == "`" {
            working = String(working.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        working = stripOuterParens(working)
        guard working.count > 2,
              let first = working.first,
              first.isUppercase,
              let dotIdx = working.lastIndex(of: "."),
              dotIdx > working.startIndex,
              dotIdx < working.index(before: working.endIndex) else {
            return nil
        }
        let qualifier = String(working[..<dotIdx])
        let bare = String(working[working.index(after: dotIdx)...])
        guard !qualifier.isEmpty, !bare.isEmpty else { return nil }
        return (qualifier, bare)
    }

    nonisolated static func normalizeTapTokenCandidates(_ raw: String) -> [String] {
        var result: [String] = []
        var seen: Set<String> = []
        func push(_ token: String) {
            let clean = token.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty else { return }
            if seen.insert(clean).inserted {
                result.append(clean)
            }
        }

        var working = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        push(working)

        if working.count >= 2 && working.first == "`" && working.last == "`" {
            working = String(working.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
            push(working)
        }
        let stripped = stripOuterParens(working)
        if stripped != working {
            push(stripped)
            working = stripped
        }
        // Handle qualified names like `Map.lookup` or `Data.Text.pack` (while keeping `.` operator intact)
        if working.count > 1, let dotIdx = working.lastIndex(of: "."), dotIdx < working.index(before: working.endIndex) {
            let suffix = String(working[working.index(after: dotIdx)...])
            if !suffix.isEmpty {
                push(suffix)
            }
        }
        return result
    }

    nonisolated static func buildCuratedSymbolLookupMaps(
        signatures: [HackageSignature]
    ) -> (
        exact: [String: HackageSignature],
        exactBucket: [String: [HackageSignature]],
        lower: [String: HackageSignature]
    ) {
        var exact: [String: HackageSignature] = [:]
        var exactBucket: [String: [HackageSignature]] = [:]
        var exactBucketSeen: [String: Set<String>] = [:]
        var lower: [String: HackageSignature] = [:]
        exact.reserveCapacity(signatures.count * 2)
        exactBucket.reserveCapacity(signatures.count * 2)
        lower.reserveCapacity(signatures.count * 2)

        func register(_ token: String, sig: HackageSignature, overwrite: Bool = false) {
            let clean = token.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty else { return }
            if overwrite || exact[clean] == nil {
                exact[clean] = sig
            }
            if exactBucketSeen[clean, default: []].insert(sig.id).inserted {
                exactBucket[clean, default: []].append(sig)
            }
            let lc = clean.lowercased()
            if overwrite || lower[lc] == nil {
                lower[lc] = sig
            }
        }

        let separators = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "(),/"))
        for sig in signatures {
            let trimmedName = sig.name.trimmingCharacters(in: .whitespacesAndNewlines)
            register(trimmedName, sig: sig, overwrite: true)
            let stripped = stripOuterParens(trimmedName)
            if stripped != trimmedName {
                register(stripped, sig: sig, overwrite: true)
            }
            for piece in trimmedName.components(separatedBy: separators) {
                let clean = piece.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !clean.isEmpty else { continue }
                register(clean, sig: sig)
            }
        }

        return (exact, exactBucket, lower)
    }

    private nonisolated static func indexSymbolPriority(_ sig: HackageIndexSignature) -> Int {
        var score = 0
        if sig.packageName == "base" {
            score += 100
        } else if sig.packageName == "containers" || sig.packageName == "text" || sig.packageName == "mtl"
                    || sig.packageName == "transformers" || sig.packageName == "stm" || sig.packageName == "bytestring"
                    || sig.packageName == "vector" {
            score += 45
        }
        if sig.moduleName == "Prelude" {
            score += 60
        } else if sig.moduleName == "Data.List" || sig.moduleName == "Data.Maybe" || sig.moduleName == "Data.Either"
                    || sig.moduleName == "Control.Monad" || sig.moduleName == "Data.Foldable"
                    || sig.moduleName == "Data.Traversable" || sig.moduleName == "Control.Applicative" {
            score += 35
        }
        if sig.kind == "function" {
            score += 12
        } else if sig.kind == "class" || sig.kind == "typeclass" {
            score += 10
        }
        if !sig.typeSignature.isEmpty {
            score += 6
        }
        if let doc = sig.docSummary, !doc.isEmpty {
            score += 4
        }
        return score
    }

    nonisolated static func buildIndexSymbolLookupMaps(
        signatures: [HackageIndexSignature]
    ) -> (
        exact: [String: HackageIndexSignature],
        exactBucket: [String: [HackageIndexSignature]],
        lower: [String: HackageIndexSignature]
    ) {
        var exact: [String: HackageIndexSignature] = [:]
        var exactScores: [String: Int] = [:]
        var exactBucketScored: [String: [(sig: HackageIndexSignature, score: Int)]] = [:]
        var lower: [String: HackageIndexSignature] = [:]
        var lowerScores: [String: Int] = [:]

        exact.reserveCapacity(min(signatures.count, 8192))
        exactBucketScored.reserveCapacity(min(signatures.count, 8192))
        lower.reserveCapacity(min(signatures.count, 8192))

        for sig in signatures {
            let name = sig.symbolName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { continue }
            let priority = indexSymbolPriority(sig)

            var keys: [String] = [name]
            let stripped = stripOuterParens(name)
            if stripped != name {
                keys.append(stripped)
            }

            for key in keys {
                exactBucketScored[key, default: []].append((sig, priority))

                if let prev = exactScores[key] {
                    if priority > prev {
                        exact[key] = sig
                        exactScores[key] = priority
                    }
                } else {
                    exact[key] = sig
                    exactScores[key] = priority
                }

                let lc = key.lowercased()
                if let prev = lowerScores[lc] {
                    if priority > prev {
                        lower[lc] = sig
                        lowerScores[lc] = priority
                    }
                } else {
                    lower[lc] = sig
                    lowerScores[lc] = priority
                }
            }
        }

        var exactBucket: [String: [HackageIndexSignature]] = [:]
        exactBucket.reserveCapacity(exactBucketScored.count)
        for (key, list) in exactBucketScored {
            if list.count <= 1 {
                exactBucket[key] = list.map(\.sig)
            } else {
                exactBucket[key] = list
                    .sorted { lhs, rhs in
                        if lhs.score != rhs.score { return lhs.score > rhs.score }
                        return lhs.sig.moduleName.count < rhs.sig.moduleName.count
                    }
                    .map(\.sig)
            }
        }

        return (exact, exactBucket, lower)
    }

    nonisolated static func buildHackageReverseChapterMaps(
        chapters: [Chapter],
        hackageSignaturesById: [String: HackageSignature]
    ) -> (byId: [String: [Chapter]], byToken: [String: [Chapter]]) {
        var byId: [String: [Chapter]] = [:]
        var byIdSeen: [String: Set<Int>] = [:]
        var byToken: [String: [Chapter]] = [:]
        var byTokenSeen: [String: Set<Int>] = [:]

        func appendChapter(_ chapter: Chapter, forToken token: String) {
            guard !token.isEmpty else { return }
            if byTokenSeen[token, default: []].insert(chapter.id).inserted {
                byToken[token, default: []].append(chapter)
            }
        }

        for chapter in chapters {
            for refId in chapter.hackageRefs {
                if byIdSeen[refId, default: []].insert(chapter.id).inserted {
                    byId[refId, default: []].append(chapter)
                }
                if let sig = hackageSignaturesById[refId] {
                    appendChapter(chapter, forToken: normalizeReverseLookupKey(sig.name))
                    for token in extractReverseLookupTokens(from: sig.name) where token.count >= 2 || token == "." || token == "$" {
                        appendChapter(chapter, forToken: token)
                    }
                }
            }
        }

        return (byId, byToken)
    }

    nonisolated static func buildHackageReverseTypeclassMap(
        nodes: [TypeclassNode]
    ) -> [String: [TypeclassNode]] {
        let stopWords: Set<String> = [
            "class", "where", "minimal", "type", "data", "newtype", "forall", "constraint",
            "default", "deriving", "instance", "infix", "infixl", "infixr",
            "a", "b", "c", "d", "e", "f", "g", "k", "m", "p", "q", "r", "s", "t", "w", "x", "y", "z",
            "int", "bool", "char", "string", "maybe", "either", "io", "ordering",
            "->", "=>", "::", "|", "#", "-", "--", "{-#", "#-}", "."
        ]

        let nodesById = Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, $0) })
        var map: [String: [TypeclassNode]] = [:]
        var seenPerToken: [String: Set<String>] = [:]

        func register(_ token: String, node: TypeclassNode) {
            let key = normalizeReverseLookupKey(token)
            guard !key.isEmpty, !stopWords.contains(key) else { return }
            if seenPerToken[key, default: []].insert(node.id).inserted {
                map[key, default: []].append(node)
            }
        }

        for node in nodes {
            register(node.id, node: node)

            // Parse symbols from `minimalDefinition` (e.g. `{-# MINIMAL pure, ((<*>) | liftA2) #-}`)
            for token in extractReverseLookupTokens(from: node.minimalDefinition) {
                register(token, node: node)
            }

            // Parse declared method names from lines containing `::` in `coreSignature`
            for line in node.coreSignature.split(separator: "\n") {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                guard !trimmed.hasPrefix("class "), !trimmed.hasPrefix("--"),
                      let range = trimmed.range(of: "::") else { continue }
                let lhs = String(trimmed[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
                for token in extractReverseLookupTokens(from: lhs) {
                    register(token, node: node)
                }
            }
        }

        // High-signal package & combinator aliases so curated/index Hackage items cross-link cleanly
        let aliases: [(String, String)] = [
            ("join", "Monad"),
            ("liftm", "Monad"),
            ("filterm", "Monad"),
            ("foldm", "Monad"),
            ("<=<", "Monad"),
            (">=>", "Monad"),
            ("return", "Monad"),
            (">>", "Monad"),
            ("<$>", "Functor"),
            ("foldl", "Foldable"),
            ("foldl'", "Foldable"),
            ("foldr1", "Foldable"),
            ("foldl1", "Foldable"),
            ("reader", "MonadReader"),
            ("runreader", "MonadReader"),
            ("asks", "MonadReader"),
            ("state", "MonadState"),
            ("runstate", "MonadState"),
            ("modify", "MonadState"),
            ("modify'", "MonadState"),
            ("writer", "MonadWriter"),
            ("runwriter", "MonadWriter"),
            ("exceptt", "MonadError"),
            ("profunctors", "Profunctor"),
            ("bifunctors", "Bifunctor"),
            ("contravariant", "Contravariant"),
        ]
        for (token, nodeId) in aliases {
            if let node = nodesById[nodeId] {
                register(token, node: node)
            }
        }

        return map
    }
}
