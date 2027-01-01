import Foundation

// MARK: - Internal Bundle Loading Payloads

struct HackageIndexLoadPayload: Sendable {
    let dataset: HackageIndexDataset
    let indexedSignatures: [PreindexedHackageSearch.IndexSignatureEntry]
    let indexedPackages: [PreindexedHackageSearch.IndexPackageEntry]
    let indexSignatureByExactSymbol: [String: HackageIndexSignature]
    let indexSignaturesByExactSymbolBucket: [String: [HackageIndexSignature]]
    let indexSignatureByLowerSymbol: [String: HackageIndexSignature]
    let warnings: [String]
}

struct PrimaryCoreLoadPayload: Sendable {
    let chapters: [Chapter]
    let chapterKnowledge: [ChapterKnowledge]
    let reductionScenarios: [ReductionScenario]
    let sectionDrills: [SectionDrill]
    let hackageSignatures: [HackageSignature]
    let animationsManifest: [AnimationManifestItem]
    let flashcards: [FlashcardItem]
    let chapterStageGroups: [ChapterStageGroup]
    let hackageCuratedCategories: [String]
    let lottieAnimations: [AnimationManifestItem]
    let videoAnimations: [AnimationManifestItem]
    let chaptersById: [Int: Chapter]
    let knowledgeByChapterId: [Int: ChapterKnowledge]
    let reductionsById: [String: ReductionScenario]
    let sectionDrillsById: [String: SectionDrill]
    let hackageSignaturesById: [String: HackageSignature]
    let curatedHackageByExactSymbol: [String: HackageSignature]
    let curatedHackageByExactSymbolBucket: [String: [HackageSignature]]
    let curatedHackageByLowerSymbol: [String: HackageSignature]
    let relatedChaptersByHackageId: [String: [Chapter]]
    let relatedChaptersByHackageToken: [String: [Chapter]]
    let indexedCuratedSignatures: [PreindexedHackageSearch.CuratedEntry]
    let animationsById: [String: AnimationManifestItem]
    let animationsByChapterId: [Int: [AnimationManifestItem]]
    let conceptAnimationsByChapterId: [Int: [AnimationManifestItem]]
    let conceptAnimationsByReductionId: [String: [AnimationManifestItem]]
    let flashcardsById: [String: FlashcardItem]
    let flashcardsByChapterId: [Int: [FlashcardItem]]
    let warnings: [String]
}

struct CrossClusterEdgeEntry: Sendable {
    let edge: TypeclassEdge
    let neighbor: TypeclassNode
    let isOutgoing: Bool
}

struct SecondaryCoreLoadPayload: Sendable {
    let typeclassGraph: TypeclassGraphDataset
    let fpPatterns: [FPPatternItem]
    let fpPatternCategories: [String]
    let typeclassNodesById: [String: TypeclassNode]
    let typeclassNodesByLowerId: [String: TypeclassNode]
    let typeclassClustersById: [String: TypeclassCluster]
    let typeclassAncestorsById: [String: Set<String>]
    let typeclassDescendantsById: [String: Set<String>]
    let typeclassOrderedAncestorsById: [String: [String]]
    let typeclassCompanionsById: [String: Set<String>]
    let typeclassClusterNodeCounts: [String: Int]
    let crossClusterEdgesByNodeId: [String: [CrossClusterEdgeEntry]]
    let typedHolesById: [String: TypedHoleChallenge]
    let typedHolesByRelatedTypeclass: [String: [TypedHoleChallenge]]
    let typeclassLayoutsByFilter: [String: PrecomputedTypeclassLayout]
    let precomputedTypeclassLayout: PrecomputedTypeclassLayout
    let relatedTypeclassesByToken: [String: [TypeclassNode]]
    let fpPatternsById: [String: FPPatternItem]
    let warnings: [String]
}

// MARK: - Off-Main-Thread Curriculum Bundle Loader

enum CurriculumBundleLoader {
    /// Phase 1: Decode Reader-critical JSONs in parallel (`async let` across cores with `.mappedIfSafe`).
    /// `chapters.json` (571 KB) is the sole wall-clock critical path; `chapter_knowledge`, `animations_manifest`,
    /// `reduction_scenarios` (needed by Ch.01 inline embeds), and `hackage_signatures` (needed by Ch.01 refs)
    /// complete concurrently behind `chapters.json` with 0ms added latency so Reader's first snapshot is 100% complete.
    static func loadPrimaryCore(in targetBundle: Bundle) async -> PrimaryCoreLoadPayload {
        async let chaptersRes = decodeResourceResult("chapters", as: [Chapter].self, in: targetBundle)
        async let knowledgeRes = decodeResourceResult("chapter_knowledge", as: [ChapterKnowledge].self, in: targetBundle)
        async let animationsRes = decodeResourceResult("animations_manifest", as: [AnimationManifestItem].self, in: targetBundle)
        async let reductionsRes = decodeResourceResult("reduction_scenarios", as: [ReductionScenario].self, in: targetBundle)
        async let drillsRes = decodeResourceResult("section_drills", as: SectionDrillDataset.self, in: targetBundle)
        async let hackageRes = decodeResourceResult("hackage_signatures", as: [HackageSignature].self, in: targetBundle)
        async let flashcardsRes = decodeResourceResult("flashcards", as: [FlashcardItem].self, in: targetBundle)

        let (cRes, kRes, aRes, rRes, dRes, hRes, fRes) = await (
            chaptersRes,
            knowledgeRes,
            animationsRes,
            reductionsRes,
            drillsRes,
            hackageRes,
            flashcardsRes
        )

        var warnings: [String] = []
        for w in [cRes.warning, kRes.warning, aRes.warning, rRes.warning, dRes.warning, hRes.warning, fRes.warning].compactMap({ $0 }) {
            warnings.append(w)
        }

        let chapters = (cRes.value ?? []).sorted { $0.id < $1.id }
        let knowledge = kRes.value ?? []
        let animationsManifest = aRes.value ?? []
        let reductions = rRes.value ?? []
        let sectionDrills = dRes.value?.drills ?? []
        let hackageSignatures = hRes.value ?? []
        let flashcards = fRes.value ?? []

        let chaptersById = Dictionary(uniqueKeysWithValues: chapters.map { ($0.id, $0) })
        let knowledgeByChapterId = Dictionary(uniqueKeysWithValues: knowledge.map { ($0.chapterId, $0) })
        let reductionsById = Dictionary(uniqueKeysWithValues: reductions.map { ($0.id, $0) })
        let sectionDrillsById = Dictionary(uniqueKeysWithValues: sectionDrills.map { ($0.id, $0) })
        let hackageSignaturesById = Dictionary(uniqueKeysWithValues: hackageSignatures.map { ($0.id, $0) })
        let animationsById = Dictionary(uniqueKeysWithValues: animationsManifest.map { ($0.id, $0) })
        let flashcardsById = Dictionary(
            flashcards.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        var flashcardsByChapterId: [Int: [FlashcardItem]] = [:]
        for card in flashcards {
            flashcardsByChapterId[card.chapterId, default: []].append(card)
        }

        var stageOrder: [String] = []
        var stageLabels: [String: String] = [:]
        var stageBuckets: [String: [Chapter]] = [:]
        for ch in chapters {
            if stageBuckets[ch.stage] == nil {
                stageOrder.append(ch.stage)
                stageLabels[ch.stage] = ch.stageLabel
                stageBuckets[ch.stage] = []
            }
            stageBuckets[ch.stage, default: []].append(ch)
        }
        let chapterStageGroups = stageOrder.map { stage in
            ChapterStageGroup(
                stage: stage,
                stageLabel: stageLabels[stage] ?? stage,
                chapters: stageBuckets[stage] ?? []
            )
        }

        let preferredOrder = ["function", "typeclass", "foldable", "monad", "containers", "text", "concurrency"]
        let existingCats = Set(hackageSignatures.map { $0.category })
        let orderedCats = preferredOrder.filter { existingCats.contains($0) }
        let remainingCats = existingCats.subtracting(orderedCats).sorted()
        let hackageCuratedCategories = orderedCats + remainingCats
        let indexedCuratedSignatures = PreindexedHackageSearch.buildCuratedEntries(from: hackageSignatures)

        // Precompute O(1) reverse cross-link lookup from Hackage ID & symbol tokens -> Chapters
        let (relatedById, relatedByToken) = CurriculumRepository.buildHackageReverseChapterMaps(
            chapters: chapters,
            hackageSignaturesById: hackageSignaturesById
        )
        let (curatedByExactSymbol, curatedByExactBucket, curatedByLowerSymbol) = CurriculumRepository.buildCuratedSymbolLookupMaps(
            signatures: hackageSignatures
        )

        var animationsByChapterId: [Int: [AnimationManifestItem]] = [:]
        var animationsSeenByChapter: [Int: Set<String>] = [:]
        var conceptAnimationsByChapterId: [Int: [AnimationManifestItem]] = [:]
        var conceptSeenByChapter: [Int: Set<String>] = [:]
        var conceptAnimationsByReductionId: [String: [AnimationManifestItem]] = [:]
        var conceptSeenByReduction: [String: Set<String>] = [:]

        for anim in animationsManifest {
            for chId in anim.effectiveChapterIds {
                if animationsSeenByChapter[chId, default: []].insert(anim.id).inserted {
                    animationsByChapterId[chId, default: []].append(anim)
                }
                if !anim.isMastheadOrChromeAsset,
                   conceptSeenByChapter[chId, default: []].insert(anim.id).inserted {
                    conceptAnimationsByChapterId[chId, default: []].append(anim)
                }
            }
            if !anim.isMastheadOrChromeAsset, let reductionIds = anim.relatedReductionIds {
                for rawReductionId in reductionIds {
                    let key = rawReductionId.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    guard !key.isEmpty else { continue }
                    if conceptSeenByReduction[key, default: []].insert(anim.id).inserted {
                        conceptAnimationsByReductionId[key, default: []].append(anim)
                    }
                }
            }
        }
        for (chId, items) in conceptAnimationsByChapterId {
            conceptAnimationsByChapterId[chId] = items.sorted { lhs, rhs in
                if lhs.isVideo != rhs.isVideo { return lhs.isVideo }
                return false
            }
        }
        for (redId, items) in conceptAnimationsByReductionId {
            conceptAnimationsByReductionId[redId] = items.sorted { lhs, rhs in
                if lhs.isVideo != rhs.isVideo { return lhs.isVideo }
                return false
            }
        }

        return PrimaryCoreLoadPayload(
            chapters: chapters,
            chapterKnowledge: knowledge,
            reductionScenarios: reductions,
            sectionDrills: sectionDrills,
            hackageSignatures: hackageSignatures,
            animationsManifest: animationsManifest,
            flashcards: flashcards,
            chapterStageGroups: chapterStageGroups,
            hackageCuratedCategories: hackageCuratedCategories,
            lottieAnimations: animationsManifest.filter { $0.isLottie && !$0.isMastheadOrChromeAsset },
            videoAnimations: animationsManifest.filter { $0.isVideo },
            chaptersById: chaptersById,
            knowledgeByChapterId: knowledgeByChapterId,
            reductionsById: reductionsById,
            sectionDrillsById: sectionDrillsById,
            hackageSignaturesById: hackageSignaturesById,
            curatedHackageByExactSymbol: curatedByExactSymbol,
            curatedHackageByExactSymbolBucket: curatedByExactBucket,
            curatedHackageByLowerSymbol: curatedByLowerSymbol,
            relatedChaptersByHackageId: relatedById,
            relatedChaptersByHackageToken: relatedByToken,
            indexedCuratedSignatures: indexedCuratedSignatures,
            animationsById: animationsById,
            animationsByChapterId: animationsByChapterId,
            conceptAnimationsByChapterId: conceptAnimationsByChapterId,
            conceptAnimationsByReductionId: conceptAnimationsByReductionId,
            flashcardsById: flashcardsById,
            flashcardsByChapterId: flashcardsByChapterId,
            warnings: warnings
        )
    }

    static func loadSecondaryCore(in targetBundle: Bundle) async -> SecondaryCoreLoadPayload {
        async let typeclassRes = decodeResourceResult("typeclass_graph", as: TypeclassGraphDataset.self, in: targetBundle)
        async let patternsRes = decodeResourceResult("fp_patterns", as: [FPPatternItem].self, in: targetBundle)

        let (tcRes, fpRes) = await (typeclassRes, patternsRes)

        var warnings: [String] = []
        for w in [tcRes.warning, fpRes.warning].compactMap({ $0 }) {
            warnings.append(w)
        }

        let typeclassGraph = tcRes.value ?? .empty
        let fpPatterns = fpRes.value ?? []

        let typeclassNodesById = Dictionary(uniqueKeysWithValues: typeclassGraph.nodes.map { ($0.id, $0) })
        let typeclassNodesByLowerId = Dictionary(uniqueKeysWithValues: typeclassGraph.nodes.map { ($0.id.lowercased(), $0) })
        let typeclassClustersById = Dictionary(uniqueKeysWithValues: typeclassGraph.clusters.map { ($0.id, $0) })
        let fpPatternsById = Dictionary(uniqueKeysWithValues: fpPatterns.map { ($0.id, $0) })

        // Precompute transitive ancestors, descendants, ordered ancestors, companions & cluster counts ONCE.
        var ancestorsById: [String: Set<String>] = [:]
        ancestorsById.reserveCapacity(typeclassGraph.nodes.count)
        var descendantsById: [String: Set<String>] = [:]
        descendantsById.reserveCapacity(typeclassGraph.nodes.count)
        var orderedAncestorsById: [String: [String]] = [:]
        orderedAncestorsById.reserveCapacity(typeclassGraph.nodes.count)
        var companionsById: [String: Set<String>] = [:]
        companionsById.reserveCapacity(typeclassGraph.nodes.count)
        var clusterNodeCounts: [String: Int] = [:]
        let orderedNodeIds = typeclassGraph.nodes.map(\.id)

        for node in typeclassGraph.nodes {
            clusterNodeCounts[node.cluster, default: 0] += 1
            companionsById[node.id] = Set(node.companions ?? [])

            var anc: Set<String> = []
            var queue = node.superclasses
            while let cur = queue.popLast() {
                if anc.insert(cur).inserted, let target = typeclassNodesById[cur] {
                    queue.append(contentsOf: target.superclasses)
                }
            }
            ancestorsById[node.id] = anc
            orderedAncestorsById[node.id] = anc.isEmpty ? [] : orderedNodeIds.filter { anc.contains($0) }

            var desc: Set<String> = []
            var dQueue = node.subclasses
            while let cur = dQueue.popLast() {
                if desc.insert(cur).inserted, let target = typeclassNodesById[cur] {
                    dQueue.append(contentsOf: target.subclasses)
                }
            }
            descendantsById[node.id] = desc
        }

        var crossClusterEdgesByNodeId: [String: [CrossClusterEdgeEntry]] = [:]
        crossClusterEdgesByNodeId.reserveCapacity(typeclassGraph.nodes.count)
        for edge in typeclassGraph.edges {
            guard let fromNode = typeclassNodesById[edge.from],
                  let toNode = typeclassNodesById[edge.to],
                  fromNode.cluster != toNode.cluster else {
                continue
            }
            crossClusterEdgesByNodeId[fromNode.id, default: []].append(
                CrossClusterEdgeEntry(edge: edge, neighbor: toNode, isOutgoing: true)
            )
            crossClusterEdgesByNodeId[toNode.id, default: []].append(
                CrossClusterEdgeEntry(edge: edge, neighbor: fromNode, isOutgoing: false)
            )
        }

        let typedHolesById = Dictionary(uniqueKeysWithValues: typeclassGraph.typedHoles.map { ($0.id, $0) })
        var typedHolesByRelatedTypeclass: [String: [TypedHoleChallenge]] = [:]
        for hole in typeclassGraph.typedHoles {
            if let related = hole.relatedTypeclass {
                typedHolesByRelatedTypeclass[related, default: []].append(hole)
            }
        }

        var typeclassLayoutsByFilter: [String: PrecomputedTypeclassLayout] = [:]
        let nodeCount = typeclassGraph.nodes.count
        let edgeCount = typeclassGraph.edges.count
        let warmAllLayout = TypeclassLayoutCache.shared.cachedLayout(
            forClusterFilter: "ALL",
            nodeCount: nodeCount,
            edgeCount: edgeCount
        )
        if let warmAllLayout {
            typeclassLayoutsByFilter["ALL"] = warmAllLayout
        }
        for cluster in typeclassGraph.clusters {
            if let warmCluster = TypeclassLayoutCache.shared.cachedLayout(
                forClusterFilter: cluster.id,
                nodeCount: nodeCount,
                edgeCount: edgeCount
            ) {
                typeclassLayoutsByFilter[cluster.id] = warmCluster
            }
        }

        var seenPatternCats: Set<String> = []
        var fpPatternCategories: [String] = []
        for item in fpPatterns where seenPatternCats.insert(item.category).inserted {
            fpPatternCategories.append(item.category)
        }

        let relatedTypeclassesByToken = CurriculumRepository.buildHackageReverseTypeclassMap(nodes: typeclassGraph.nodes)

        return SecondaryCoreLoadPayload(
            typeclassGraph: typeclassGraph,
            fpPatterns: fpPatterns,
            fpPatternCategories: fpPatternCategories,
            typeclassNodesById: typeclassNodesById,
            typeclassNodesByLowerId: typeclassNodesByLowerId,
            typeclassClustersById: typeclassClustersById,
            typeclassAncestorsById: ancestorsById,
            typeclassDescendantsById: descendantsById,
            typeclassOrderedAncestorsById: orderedAncestorsById,
            typeclassCompanionsById: companionsById,
            typeclassClusterNodeCounts: clusterNodeCounts,
            crossClusterEdgesByNodeId: crossClusterEdgesByNodeId,
            typedHolesById: typedHolesById,
            typedHolesByRelatedTypeclass: typedHolesByRelatedTypeclass,
            typeclassLayoutsByFilter: typeclassLayoutsByFilter,
            precomputedTypeclassLayout: warmAllLayout ?? .empty,
            relatedTypeclassesByToken: relatedTypeclassesByToken,
            fpPatternsById: fpPatternsById,
            warnings: warnings
        )
    }

    static func loadHackageIndex(in targetBundle: Bundle) -> HackageIndexLoadPayload {
        var localWarnings: [String] = []
        let decoded = decodeResource(
            "hackage_index",
            as: HackageIndexDataset.self,
            in: targetBundle,
            warnings: &localWarnings
        ) ?? .empty

        let indexedSigs = PreindexedHackageSearch.buildIndexSignatureEntries(from: decoded.signatures)
        let indexedPkgs = PreindexedHackageSearch.buildIndexPackageEntries(from: decoded.packages)
        let (indexByExactSymbol, indexByExactBucket, indexByLowerSymbol) = CurriculumRepository.buildIndexSymbolLookupMaps(
            signatures: decoded.signatures
        )

        return HackageIndexLoadPayload(
            dataset: decoded,
            indexedSignatures: indexedSigs,
            indexedPackages: indexedPkgs,
            indexSignatureByExactSymbol: indexByExactSymbol,
            indexSignaturesByExactSymbolBucket: indexByExactBucket,
            indexSignatureByLowerSymbol: indexByLowerSymbol,
            warnings: localWarnings
        )
    }

    // MARK: - Bundled JSON Decoding

    static func locateJSON(named name: String, in bundle: Bundle) -> URL? {
        bundle.url(forResource: name, withExtension: "json", subdirectory: "Data")
            ?? bundle.url(forResource: name, withExtension: "json", subdirectory: "Resources/Data")
            ?? bundle.url(forResource: name, withExtension: "json")
    }

    static func decodeResource<T: Decodable>(
        _ resourceName: String,
        as type: T.Type,
        in bundle: Bundle,
        warnings: inout [String]
    ) -> T? {
        let result = decodeResourceResult(resourceName, as: type, in: bundle)
        if let warning = result.warning {
            warnings.append(warning)
        }
        return result.value
    }

    static func decodeResourceResult<T: Decodable>(
        _ resourceName: String,
        as type: T.Type,
        in bundle: Bundle
    ) -> (value: T?, warning: String?) {
        guard let url = locateJSON(named: resourceName, in: bundle) else {
            return (nil, "Missing bundled dataset: \(resourceName).json")
        }

        do {
            let data = try Data(contentsOf: url, options: .mappedIfSafe)
            return (try JSONDecoder().decode(T.self, from: data), nil)
        } catch {
            return (nil, "Failed to decode \(resourceName).json: \(error.localizedDescription)")
        }
    }
}
