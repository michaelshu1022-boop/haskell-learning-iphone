import Foundation

// MARK: - Hackage Cross-Links & Tap-to-Inspect Symbol Lookup

extension CurriculumRepository {
    public func hackageSignature(id: String) -> HackageSignature? {
        hackageSignaturesById[id]
    }

    public func hackageSignatures(for ids: [String]) -> [HackageSignature] {
        ids.compactMap { hackageSignaturesById[$0] }
    }

    /// Cached O(1) reverse cross-link lookup from a curated/index Hackage signature or package
    /// back to related Reader chapters.
    public func relatedChapters(forHackageId id: String, name: String) -> [Chapter] {
        if let direct = relatedChaptersByHackageId[id], !direct.isEmpty {
            return direct
        }

        let normalized = Self.normalizeReverseLookupKey(name)
        if !normalized.isEmpty, let byName = relatedChaptersByHackageToken[normalized], !byName.isEmpty {
            return byName
        }

        let tokens = Self.extractReverseLookupTokens(from: name)
        guard !tokens.isEmpty else { return [] }

        var seenIds: Set<Int> = []
        var matches: [Chapter] = []
        for token in tokens {
            guard let candidates = relatedChaptersByHackageToken[token] else { continue }
            for chapter in candidates where seenIds.insert(chapter.id).inserted {
                matches.append(chapter)
            }
        }
        matches.sort { $0.id < $1.id }
        return matches.count > 6 ? Array(matches.prefix(6)) : matches
    }

    /// Cached O(1) reverse cross-link lookup from a Hackage symbol, signature, or package name
    /// back to related Typeclass Graph nodes.
    public func relatedTypeclasses(forHackageQuery name: String) -> [TypeclassNode] {
        let normalized = Self.normalizeReverseLookupKey(name)
        if !normalized.isEmpty, let direct = relatedTypeclassesByToken[normalized], !direct.isEmpty {
            return direct
        }

        let tokens = Self.extractReverseLookupTokens(from: name)
        guard !tokens.isEmpty else { return [] }

        var seenIds: Set<String> = []
        var matched: [TypeclassNode] = []
        for token in tokens {
            guard let nodes = relatedTypeclassesByToken[token] else { continue }
            for node in nodes where seenIds.insert(node.id).inserted {
                matched.append(node)
                if matched.count >= 4 {
                    return matched
                }
            }
        }
        return matched
    }

    /// Returns the highest-priority exact-symbol full-index signature (Prelude > base > core > other).
    public func bestExactIndexSignature(for token: String) -> HackageIndexSignature? {
        if let direct = indexSignatureByExactSymbol[token] {
            return direct
        }
        let stripped = Self.stripOuterParens(token)
        if stripped != token, let byBare = indexSignatureByExactSymbol[stripped] {
            return byBare
        }
        return nil
    }

    /// O(1) Tap-to-Inspect lookup across curated `hackageSignatures`, `typeclassGraph.nodes`,
    /// and loaded `hackageIndex.signatures` (supporting operators with/without parens, backtick infix,
    /// and module-disambiguated qualified names such as `M.fromList`, `T.toUpper`, `TIO.readFile`, `Gen.list`).
    @MainActor
    public func lookupSymbolForTap(_ rawToken: String) -> ReaderSymbolInspectionResult? {
        let trimmed = rawToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // If user taps a symbol during the brief cold-launch prewarm window, trigger index loading immediately.
        if !isHackageIndexLoaded {
            Task { [weak self] in
                await self?.loadHackageIndexIfNeeded()
            }
        }

        func primaryTypeclassId(for token: String) -> String? {
            if let exact = typeclassNodesById[token] {
                return exact.id
            }
            let lower = token.lowercased()
            if let exactLower = typeclassNodesByLowerId[lower],
               Self.sharesLeadingCaseClass(token, exactLower.id) {
                return exactLower.id
            }
            // Avoid falsely binding `Data.Char.ord` to `Ord` typeclass while preserving methods like `show`, `==`, `compare`.
            if let related = relatedTypeclassesByToken[Self.normalizeReverseLookupKey(token)]?.first {
                if related.id.lowercased() == lower && !Self.sharesLeadingCaseClass(token, related.id) {
                    let isDeclaredMethod = related.minimalDefinition.contains(token)
                        || related.coreSignature.contains("\(token) ::")
                    if !isDeclaredMethod {
                        return nil
                    }
                }
                return related.id
            }
            return nil
        }

        func moduleMatches(_ moduleName: String, prefixes: [String]) -> Int? {
            for (idx, prefix) in prefixes.enumerated() {
                if moduleName == prefix {
                    return idx * 2
                }
                if moduleName.hasPrefix(prefix + ".") {
                    return idx * 2 + 1
                }
            }
            return nil
        }

        func curatedModuleMatches(_ curatedModule: String, prefixes: [String]) -> Bool {
            for prefix in prefixes {
                if curatedModule == prefix
                    || curatedModule.hasPrefix(prefix + " ")
                    || curatedModule.hasPrefix(prefix + ".")
                    || curatedModule.hasPrefix(prefix + "/")
                    || curatedModule.contains(prefix) {
                    return true
                }
            }
            return false
        }

        // 0. Disambiguate qualified tokens (`M.fromList`, `Map.fromList`, `T.toUpper`, `TIO.readFile`, `Gen.list`, etc.)
        // against the exact-symbol index bucket and curated module metadata BEFORE bare symbol fallback.
        if let (qualifier, bare) = Self.splitQualifiedTapToken(trimmed) {
            let mappedPrefixes = Self.qualifiedModulePrefixMap[qualifier]
            let targetPrefixes = mappedPrefixes ?? [qualifier]
            let bareStripped = Self.stripOuterParens(bare)
            let lookupKeys = bareStripped == bare ? [bare] : [bare, bareStripped]

            var bestQualifiedIndexSig: HackageIndexSignature? = nil
            var bestMatchRank = Int.max
            for key in lookupKeys {
                if let bucket = indexSignaturesByExactSymbolBucket[key] {
                    for sig in bucket {
                        if let rank = moduleMatches(sig.moduleName, prefixes: targetPrefixes), rank < bestMatchRank {
                            bestMatchRank = rank
                            bestQualifiedIndexSig = sig
                            if rank == 0 { break }
                        }
                    }
                }
                if bestMatchRank == 0 { break }
            }

            var matchingCurated: HackageSignature? = nil
            for key in lookupKeys {
                if let curatedBucket = curatedHackageByExactSymbolBucket[key],
                   let hit = curatedBucket.first(where: { curatedModuleMatches($0.module, prefixes: targetPrefixes) }) {
                    matchingCurated = hit
                    break
                }
            }

            if let sig = bestQualifiedIndexSig {
                let tcId: String? = {
                    guard let candidateId = primaryTypeclassId(for: bare),
                          let tcNode = typeclassNodesById[candidateId],
                          tcNode.module.contains(sig.moduleName) || sig.moduleName == "Prelude" else {
                        return nil
                    }
                    return candidateId
                }()
                let doc = sig.docSummary?.trimmingCharacters(in: .whitespacesAndNewlines)
                let summary = (doc?.isEmpty == false) ? doc! : "\(sig.packageName) · \(sig.moduleName)"
                let signature = sig.typeSignature.isEmpty ? "\(sig.kind) \(sig.symbolName)" : sig.typeSignature
                return ReaderSymbolInspectionResult(
                    symbol: sig.symbolName,
                    moduleName: sig.moduleName,
                    signature: signature,
                    summary: summary,
                    hackageCuratedId: matchingCurated?.id,
                    typeclassId: tcId,
                    hackageIndexSignature: sig
                )
            }

            if let curated = matchingCurated {
                let tcId = primaryTypeclassId(for: bare) ?? primaryTypeclassId(for: curated.name)
                return ReaderSymbolInspectionResult(
                    symbol: bare,
                    moduleName: curated.module,
                    signature: curated.signature,
                    summary: curated.summary,
                    hackageCuratedId: curated.id,
                    typeclassId: tcId,
                    hackageIndexSignature: nil
                )
            }

            // If qualifier is a known module alias (e.g. M/T/TIO/Gen/Range) and the full index is already loaded
            // without a matching symbol in that module, do NOT fall back to an unrelated module's bare symbol.
            if mappedPrefixes != nil && isHackageIndexLoaded {
                return nil
            }
        }

        let candidates = Self.normalizeTapTokenCandidates(trimmed)
        guard !candidates.isEmpty else { return nil }

        // 1. Exact Typeclass match (e.g. Functor, Monad, Show, Eq, Ord, Foldable)
        // Always attaches `bestExactIndexSignature(for:)` so Show/Eq/Ord/Foldable get direct Hackage jump!
        for token in candidates {
            if let node = typeclassNodesById[token] {
                let curated = curatedHackageByExactSymbol[token]
                let indexSig = bestExactIndexSignature(for: token)
                let signatureText = node.coreSignature.trimmingCharacters(in: .whitespacesAndNewlines)
                return ReaderSymbolInspectionResult(
                    symbol: node.id,
                    moduleName: node.module,
                    signature: signatureText.isEmpty ? node.minimalDefinition : signatureText,
                    summary: node.intuition,
                    hackageCuratedId: curated?.id,
                    typeclassId: node.id,
                    hackageIndexSignature: indexSig
                )
            }
        }

        // 2. Exact curated Hackage match (e.g. map, fmap, <$>, >>=, foldr, foldl', pure, <*>, ., $)
        for token in candidates {
            if let sig = curatedHackageByExactSymbol[token] {
                let tcId = primaryTypeclassId(for: token) ?? primaryTypeclassId(for: sig.name)
                let indexSig = bestExactIndexSignature(for: token)
                return ReaderSymbolInspectionResult(
                    symbol: token,
                    moduleName: sig.module,
                    signature: sig.signature,
                    summary: sig.summary,
                    hackageCuratedId: sig.id,
                    typeclassId: tcId,
                    hackageIndexSignature: indexSig
                )
            }
        }

        // 3. Exact loaded Hackage full-index match (13,336 symbols, Prelude/base prioritized).
        // Never attach case-mismatched curated IDs (e.g. `Maybe` must NEVER wire to curated `maybe`).
        for token in candidates {
            if let sig = bestExactIndexSignature(for: token) {
                let tcId = primaryTypeclassId(for: token)
                let doc = sig.docSummary?.trimmingCharacters(in: .whitespacesAndNewlines)
                let summary = (doc?.isEmpty == false) ? doc! : "\(sig.packageName) · \(sig.moduleName)"
                let signature = sig.typeSignature.isEmpty ? "\(sig.kind) \(sig.symbolName)" : sig.typeSignature
                return ReaderSymbolInspectionResult(
                    symbol: sig.symbolName,
                    moduleName: sig.moduleName,
                    signature: signature,
                    summary: summary,
                    hackageCuratedId: nil,
                    typeclassId: tcId,
                    hackageIndexSignature: sig
                )
            }
        }

        // 4. Same-case-class case-insensitive fallback ONLY (upper↔upper or lower↔lower).
        // Eliminates bogus local-var cards (`bs→BS`, `rs→RS`, `d1→D1`, `num→Num`).
        for token in candidates {
            let lower = token.lowercased()
            if let sig = curatedHackageByLowerSymbol[lower],
               Self.sharesLeadingCaseClass(token, sig.name) {
                let tcId = primaryTypeclassId(for: token) ?? primaryTypeclassId(for: sig.name)
                return ReaderSymbolInspectionResult(
                    symbol: token,
                    moduleName: sig.module,
                    signature: sig.signature,
                    summary: sig.summary,
                    hackageCuratedId: sig.id,
                    typeclassId: tcId,
                    hackageIndexSignature: bestExactIndexSignature(for: token)
                )
            }
            if let node = typeclassNodesByLowerId[lower],
               Self.sharesLeadingCaseClass(token, node.id) {
                let signatureText = node.coreSignature.trimmingCharacters(in: .whitespacesAndNewlines)
                return ReaderSymbolInspectionResult(
                    symbol: node.id,
                    moduleName: node.module,
                    signature: signatureText.isEmpty ? node.minimalDefinition : signatureText,
                    summary: node.intuition,
                    hackageCuratedId: curatedHackageByExactSymbol[node.id]?.id,
                    typeclassId: node.id,
                    hackageIndexSignature: bestExactIndexSignature(for: node.id)
                )
            }
            if let sig = indexSignatureByLowerSymbol[lower],
               Self.sharesLeadingCaseClass(token, Self.stripOuterParens(sig.symbolName)) {
                let tcId = primaryTypeclassId(for: token)
                let doc = sig.docSummary?.trimmingCharacters(in: .whitespacesAndNewlines)
                let summary = (doc?.isEmpty == false) ? doc! : "\(sig.packageName) · \(sig.moduleName)"
                let signature = sig.typeSignature.isEmpty ? "\(sig.kind) \(sig.symbolName)" : sig.typeSignature
                return ReaderSymbolInspectionResult(
                    symbol: sig.symbolName,
                    moduleName: sig.moduleName,
                    signature: signature,
                    summary: summary,
                    hackageCuratedId: nil,
                    typeclassId: tcId,
                    hackageIndexSignature: sig
                )
            }
        }

        return nil
    }
}
