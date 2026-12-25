import Foundation

// MARK: - Hoogle Tiered Type & Symbol Matching

extension PreindexedHackageSearch {
    public func searchCuratedSignatures(
        query: String,
        category: String = "ALL"
    ) -> [HackageSignature] {
        searchCuratedSignaturesWithTiers(query: query, category: category).items
    }

    public func searchCuratedSignaturesWithTiers(
        query: String,
        category: String = "ALL"
    ) -> (items: [HackageSignature], matchTiersById: [String: HoogleMatchTier]) {
        guard !curatedSignatures.isEmpty else { return ([], [:]) }
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let matcher = QueryMatcher(query: trimmed)
        let filterCategory = category != "ALL"

        let queryCanonical: HoogleCanonicalType? = HoogleTypeCanonicalizer.isTypeSignatureQuery(trimmed)
            ? HoogleTypeCanonicalizer.canonicalize(trimmed)
            : nil

        guard let queryCanonical else {
            var results: [HackageSignature] = []
            results.reserveCapacity(curatedSignatures.count)
            for entry in curatedSignatures {
                if filterCategory && entry.item.category != category { continue }
                if !matcher.matches(utf8: entry.searchUTF8, normalizedSigUTF8: entry.normalizedSigUTF8) { continue }
                results.append(entry.item)
            }
            return (results, [:])
        }

        // Tiered Hoogle Type Search:
        // 0: Exact α-equivalent (.alphaEquivalent)
        // 1: Return-type + argument-multiset match (.reorderedArgs)
        // 2: Structural α-substring match (.standard)
        // 3: Standard text / arrow-normalized fallback (.standard)
        struct RankedCuratedHit {
            let item: HackageSignature
            let rankTier: Int
            let matchTier: HoogleMatchTier
            let constraintBonus: Int
            let originalIndex: Int
        }

        var hits: [RankedCuratedHit] = []
        hits.reserveCapacity(16)

        for (idx, entry) in curatedSignatures.enumerated() {
            if filterCategory && entry.item.category != category { continue }

            var bestRankTier: Int? = nil
            var bestMatchTier: HoogleMatchTier = .standard
            var bestConstraintBonus = 0

            for candidate in entry.canonicalTypes {
                let cBonus = Self.constraintMatchBonus(query: queryCanonical, candidate: candidate)
                if candidate.alphaSkeleton == queryCanonical.alphaSkeleton {
                    if bestRankTier == nil || 0 < bestRankTier! || (bestRankTier == 0 && cBonus > bestConstraintBonus) {
                        bestRankTier = 0
                        bestMatchTier = .alphaEquivalent
                        bestConstraintBonus = cBonus
                    }
                } else if let qFP = queryCanonical.reorderedFingerprint,
                          let cFP = candidate.reorderedFingerprint,
                          qFP == cFP {
                    if bestRankTier == nil || 1 < bestRankTier! || (bestRankTier == 1 && cBonus > bestConstraintBonus) {
                        bestRankTier = 1
                        bestMatchTier = .reorderedArgs
                        bestConstraintBonus = cBonus
                    }
                } else if queryCanonical.alphaSkeletonUTF8.count >= 4,
                          QueryMatcher.containsBytes(queryCanonical.alphaSkeletonUTF8, in: candidate.alphaSkeletonUTF8) {
                    if bestRankTier == nil || 2 < bestRankTier! {
                        bestRankTier = 2
                        bestMatchTier = .standard
                        bestConstraintBonus = cBonus
                    }
                }
            }

            if bestRankTier == nil,
               matcher.matches(utf8: entry.searchUTF8, normalizedSigUTF8: entry.normalizedSigUTF8) {
                bestRankTier = 3
                bestMatchTier = .standard
            }

            if let rank = bestRankTier {
                hits.append(
                    RankedCuratedHit(
                        item: entry.item,
                        rankTier: rank,
                        matchTier: bestMatchTier,
                        constraintBonus: bestConstraintBonus,
                        originalIndex: idx
                    )
                )
            }
        }

        hits.sort { lhs, rhs in
            if lhs.rankTier != rhs.rankTier { return lhs.rankTier < rhs.rankTier }
            if lhs.constraintBonus != rhs.constraintBonus { return lhs.constraintBonus > rhs.constraintBonus }
            return lhs.originalIndex < rhs.originalIndex
        }

        var items: [HackageSignature] = []
        items.reserveCapacity(hits.count)
        var tiers: [String: HoogleMatchTier] = [:]
        for hit in hits {
            items.append(hit.item)
            if hit.matchTier != .standard {
                tiers[hit.item.id] = hit.matchTier
            }
        }
        return (items, tiers)
    }

    public func searchIndexSignatures(
        query: String,
        package: String = "ALL",
        kind: String = "ALL",
        limit: Int = 60
    ) -> (items: [HackageIndexSignature], totalCount: Int) {
        let result = searchIndexSignaturesWithTiers(
            query: query,
            package: package,
            kind: kind,
            limit: limit
        )
        return (result.items, result.totalCount)
    }

    public func searchIndexSignaturesWithTiers(
        query: String,
        package: String = "ALL",
        kind: String = "ALL",
        limit: Int = 60
    ) -> (items: [HackageIndexSignature], matchTiersById: [String: HoogleMatchTier], totalCount: Int) {
        guard !indexSignatures.isEmpty else { return ([], [:], 0) }
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let matcher = QueryMatcher(query: trimmed)
        let filterPackage = package != "ALL"
        let normalizedKind = kind == "ALL" ? "ALL" : kind.lowercased()
        let filterKind = normalizedKind != "ALL"
        let effectiveLimit = max(0, limit)

        let queryCanonical: HoogleCanonicalType? = HoogleTypeCanonicalizer.isTypeSignatureQuery(trimmed)
            ? HoogleTypeCanonicalizer.canonicalize(trimmed)
            : nil

        guard let queryCanonical else {
            // Fast path for empty query: preserve natural catalog browse order.
            if trimmed.isEmpty {
                var results: [HackageIndexSignature] = []
                results.reserveCapacity(min(effectiveLimit, 128))
                var total = 0

                for idx in indexSignatures.indices {
                    if (idx & 255) == 0 && Task.isCancelled {
                        return ([], [:], 0)
                    }
                    let entry = indexSignatures[idx]
                    if filterPackage && entry.item.packageName != package { continue }
                    if filterKind && !(entry.kindLower == normalizedKind || (normalizedKind == "typeclass" && entry.kindLower == "class")) { continue }
                    total += 1
                    if results.count < effectiveLimit {
                        results.append(entry.item)
                    }
                }
                return (results, [:], total)
            }

            // 4-Tier Symbol-Name Ranking (single-pass <1ms over all 13,336 entries):
            //   Tier 0a: Case-sensitive exact symbolName (or stripped parens `"(+)"` == `"+"`)
            //   Tier 0b: Case-insensitive exact symbolName
            //   Tier 1:  symbolName prefix match
            //   Tier 2:  symbolName substring match
            //   Tier 3:  signature / module / doc substring match
            // Within each tier: packagePriority (Prelude 300 > Data.List/Control.Monad 240 > base 180 > core 90 > other 20)
            //                   + shorter symbolName + originalIndex.
            struct RankedNameHit {
                let item: HackageIndexSignature
                let priority: Int
                let originalIndex: Int
            }

            let queryBare: String = {
                if trimmed.count >= 2 && trimmed.first == "(" && trimmed.last == ")" {
                    let inner = String(trimmed.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
                    if !inner.isEmpty && !inner.contains(" ") { return inner }
                }
                return trimmed
            }()
            let queryLower = trimmed.lowercased()
            let queryBareLower = queryBare.lowercased()

            var tier0a: [RankedNameHit] = []
            var tier0b: [RankedNameHit] = []
            var tier1: [RankedNameHit] = []
            var tier2: [RankedNameHit] = []
            var tier3: [RankedNameHit] = []
            var total = 0

            let lowerTierCap = max(effectiveLimit * 6, 360)

            for idx in indexSignatures.indices {
                if (idx & 255) == 0 && Task.isCancelled {
                    return ([], [:], 0)
                }
                let entry = indexSignatures[idx]
                if filterPackage && entry.item.packageName != package { continue }
                if filterKind && !(entry.kindLower == normalizedKind || (normalizedKind == "typeclass" && entry.kindLower == "class")) { continue }
                if !matcher.matches(utf8: entry.searchUTF8, normalizedSigUTF8: entry.normalizedSigUTF8) { continue }

                total += 1
                let hit = RankedNameHit(item: entry.item, priority: entry.packagePriority, originalIndex: idx)

                if entry.item.symbolName == trimmed || entry.symbolBare == queryBare {
                    tier0a.append(hit)
                } else if entry.symbolLower == queryLower || entry.symbolBareLower == queryBareLower {
                    tier0b.append(hit)
                } else if entry.symbolLower.hasPrefix(queryLower) || entry.symbolBareLower.hasPrefix(queryBareLower) {
                    if tier1.count < lowerTierCap || entry.packagePriority >= 180 {
                        tier1.append(hit)
                    }
                } else if entry.symbolLower.contains(queryLower) || entry.symbolBareLower.contains(queryBareLower) {
                    if (tier0a.count + tier0b.count + tier1.count < effectiveLimit) && (tier2.count < lowerTierCap || entry.packagePriority >= 180) {
                        tier2.append(hit)
                    }
                } else {
                    if (tier0a.count + tier0b.count + tier1.count + tier2.count < effectiveLimit) && (tier3.count < lowerTierCap || entry.packagePriority >= 180) {
                        tier3.append(hit)
                    }
                }
            }

            let sortNameHits: (RankedNameHit, RankedNameHit) -> Bool = { lhs, rhs in
                if lhs.priority != rhs.priority { return lhs.priority > rhs.priority }
                if lhs.item.symbolName.count != rhs.item.symbolName.count {
                    return lhs.item.symbolName.count < rhs.item.symbolName.count
                }
                return lhs.originalIndex < rhs.originalIndex
            }

            tier0a.sort(by: sortNameHits)
            tier0b.sort(by: sortNameHits)
            tier1.sort(by: sortNameHits)
            tier2.sort(by: sortNameHits)
            tier3.sort(by: sortNameHits)

            var results: [HackageIndexSignature] = []
            results.reserveCapacity(min(effectiveLimit, total))

            func appendBucket(_ bucket: [RankedNameHit]) {
                for hit in bucket {
                    guard results.count < effectiveLimit else { return }
                    results.append(hit.item)
                }
            }

            appendBucket(tier0a)
            if results.count < effectiveLimit { appendBucket(tier0b) }
            if results.count < effectiveLimit { appendBucket(tier1) }
            if results.count < effectiveLimit { appendBucket(tier2) }
            if results.count < effectiveLimit { appendBucket(tier3) }

            return (results, [:], total)
        }

        // Ranked Hoogle Type Search across all 13,336 signatures:
        // Tier 0: Exact α-equivalent (.alphaEquivalent)
        // Tier 1: Return-type + argument-multiset match (.reorderedArgs)
        // Tier 2: Structural α-substring match (.standard)
        // Tier 3: Standard text / arrow-normalized fallback (.standard)
        struct RankedIndexHit {
            let item: HackageIndexSignature
            let rankTier: Int
            let matchTier: HoogleMatchTier
            let score: Int
            let originalIndex: Int
        }

        var tier0: [RankedIndexHit] = []
        var tier1: [RankedIndexHit] = []
        var tier2: [RankedIndexHit] = []
        var tier3: [RankedIndexHit] = []
        var total = 0

        let queryFP = queryCanonical.reorderedFingerprint
        let querySkel = queryCanonical.alphaSkeleton
        let querySkelUTF8 = queryCanonical.alphaSkeletonUTF8
        let allowSubstructure = querySkelUTF8.count >= 4

        for idx in indexSignatures.indices {
            if (idx & 255) == 0 && Task.isCancelled {
                return ([], [:], 0)
            }
            let entry = indexSignatures[idx]
            if filterPackage && entry.item.packageName != package { continue }
            if filterKind && !(entry.kindLower == normalizedKind || (normalizedKind == "typeclass" && entry.kindLower == "class")) { continue }

            if let candidate = entry.canonicalType {
                if candidate.alphaSkeleton == querySkel {
                    total += 1
                    let cBonus = Self.constraintMatchBonus(query: queryCanonical, candidate: candidate)
                    tier0.append(
                        RankedIndexHit(
                            item: entry.item,
                            rankTier: 0,
                            matchTier: .alphaEquivalent,
                            score: entry.packagePriority + cBonus,
                            originalIndex: idx
                        )
                    )
                    continue
                }
                if let qFP = queryFP, let cFP = candidate.reorderedFingerprint, qFP == cFP {
                    total += 1
                    let cBonus = Self.constraintMatchBonus(query: queryCanonical, candidate: candidate)
                    tier1.append(
                        RankedIndexHit(
                            item: entry.item,
                            rankTier: 1,
                            matchTier: .reorderedArgs,
                            score: entry.packagePriority + cBonus,
                            originalIndex: idx
                        )
                    )
                    continue
                }
                if allowSubstructure && QueryMatcher.containsBytes(querySkelUTF8, in: candidate.alphaSkeletonUTF8) {
                    total += 1
                    if tier2.count < max(effectiveLimit * 3, 240) {
                        let cBonus = Self.constraintMatchBonus(query: queryCanonical, candidate: candidate)
                        let lengthPenalty = min(candidate.alphaSkeletonUTF8.count - querySkelUTF8.count, 120)
                        tier2.append(
                            RankedIndexHit(
                                item: entry.item,
                                rankTier: 2,
                                matchTier: .standard,
                                score: entry.packagePriority + cBonus - lengthPenalty,
                                originalIndex: idx
                            )
                        )
                    }
                    continue
                }
            }

            if matcher.matches(utf8: entry.searchUTF8, normalizedSigUTF8: entry.normalizedSigUTF8) {
                total += 1
                if tier3.count < max(effectiveLimit * 2, 160) {
                    tier3.append(
                        RankedIndexHit(
                            item: entry.item,
                            rankTier: 3,
                            matchTier: .standard,
                            score: entry.packagePriority,
                            originalIndex: idx
                        )
                    )
                }
            }
        }

        let sortHits: (RankedIndexHit, RankedIndexHit) -> Bool = { lhs, rhs in
            if lhs.score != rhs.score { return lhs.score > rhs.score }
            if lhs.item.symbolName.count != rhs.item.symbolName.count {
                return lhs.item.symbolName.count < rhs.item.symbolName.count
            }
            return lhs.originalIndex < rhs.originalIndex
        }

        tier0.sort(by: sortHits)
        tier1.sort(by: sortHits)
        tier2.sort(by: sortHits)
        tier3.sort(by: sortHits)

        var results: [HackageIndexSignature] = []
        results.reserveCapacity(min(effectiveLimit, total))
        var matchTiersById: [String: HoogleMatchTier] = [:]

        func appendFrom(_ bucket: [RankedIndexHit]) {
            for hit in bucket {
                guard results.count < effectiveLimit else { return }
                results.append(hit.item)
                if hit.matchTier != .standard {
                    matchTiersById[hit.item.id] = hit.matchTier
                }
            }
        }

        appendFrom(tier0)
        if results.count < effectiveLimit { appendFrom(tier1) }
        if results.count < effectiveLimit { appendFrom(tier2) }
        if results.count < effectiveLimit { appendFrom(tier3) }

        return (results, matchTiersById, total)
    }

    private static func constraintMatchBonus(
        query: HoogleCanonicalType,
        candidate: HoogleCanonicalType
    ) -> Int {
        guard !query.constraints.isEmpty else {
            // Slight preference for unconstrained / simpler signatures when user omitted constraints
            return candidate.constraints.isEmpty ? 20 : 0
        }
        var matched = 0
        for qc in query.constraints {
            if candidate.constraints.contains(qc) {
                matched += 1
            }
        }
        if matched == query.constraints.count {
            return 160
        }
        return matched * 60
    }

    public func searchIndexPackages(
        query: String,
        category: String = "ALL",
        limit: Int = 60
    ) -> (items: [HackageIndexPackage], totalCount: Int) {
        guard !indexPackages.isEmpty else { return ([], 0) }
        let matcher = QueryMatcher(query: query)
        let normalizedCategory = category == "ALL" ? "ALL" : category.lowercased()
        let filterCategory = normalizedCategory != "ALL"
        let effectiveLimit = max(0, limit)

        var results: [HackageIndexPackage] = []
        results.reserveCapacity(min(effectiveLimit, 128))
        var total = 0

        for idx in indexPackages.indices {
            if (idx & 255) == 0 && Task.isCancelled {
                return ([], 0)
            }
            let entry = indexPackages[idx]
            if filterCategory && !entry.categoryLower.contains(normalizedCategory) { continue }
            if !matcher.matches(utf8: entry.searchUTF8, normalizedSigUTF8: nil) { continue }
            total += 1
            if results.count < effectiveLimit {
                results.append(entry.item)
            }
        }
        return (results, total)
    }
}
