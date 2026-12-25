import Foundation

// MARK: - Pre-Indexed Off-Main-Thread Hackage Search

extension CurriculumRepository {
    /// Instant O(N) search over the 62 curated `HackageSignature` items with true Hoogle
    /// α-equivalence, argument-order-independent (`flip`) matching, and substructure ranking.
    public nonisolated func searchCuratedSignatures(
        query: String,
        category: String = "ALL"
    ) -> [HackageSignature] {
        searchCuratedSignaturesWithTiers(query: query, category: category).items
    }

    /// Tier-aware curated search returning both ranked `HackageSignature` items and a map of
    /// non-`.standard` `HoogleMatchTier` badges (`α-等价` / `参数重排`) keyed by signature ID.
    public nonisolated func searchCuratedSignaturesWithTiers(
        query: String,
        category: String = "ALL"
    ) -> (items: [HackageSignature], matchTiersById: [String: HoogleMatchTier]) {
        let index = hackageSearchBox.snapshot()
        return index.searchCuratedSignaturesWithTiers(query: query, category: category)
    }

    /// Off-main-thread, cancellation-friendly search over all 13,336 `HackageIndexSignature` entries
    /// using `PreindexedHackageSearch` + `HoogleTypeCanonicalizer`.
    public nonisolated func searchIndexSignaturesAsync(
        query: String,
        package: String = "ALL",
        kind: String = "ALL",
        limit: Int = 60
    ) async -> (items: [HackageIndexSignature], totalCount: Int) {
        let result = await searchIndexSignaturesWithTiersAsync(
            query: query,
            package: package,
            kind: kind,
            limit: limit
        )
        return (result.items, result.totalCount)
    }

    /// Tier-aware off-main-thread Hoogle search over all 13,336 `HackageIndexSignature` entries
    /// returning ranked items, non-`.standard` `HoogleMatchTier` map by ID, and total match count.
    public nonisolated func searchIndexSignaturesWithTiersAsync(
        query: String,
        package: String = "ALL",
        kind: String = "ALL",
        limit: Int = 60
    ) async -> (items: [HackageIndexSignature], matchTiersById: [String: HoogleMatchTier], totalCount: Int) {
        guard !Task.isCancelled else { return ([], [:], 0) }
        let index = hackageSearchBox.snapshot()
        guard !index.indexSignatures.isEmpty else { return ([], [:], 0) }

        return await Task.detached(priority: .userInitiated) {
            index.searchIndexSignaturesWithTiers(
                query: query,
                package: package,
                kind: kind,
                limit: limit
            )
        }.value
    }

    /// Off-main-thread, cancellation-friendly search over all 1,500 `HackageIndexPackage` entries
    /// using `PreindexedHackageSearch` (< 1ms with zero per-entry `.lowercased()` allocations).
    public nonisolated func searchIndexPackagesAsync(
        query: String,
        category: String = "ALL",
        limit: Int = 60
    ) async -> (items: [HackageIndexPackage], totalCount: Int) {
        guard !Task.isCancelled else { return ([], 0) }
        let index = hackageSearchBox.snapshot()
        guard !index.indexPackages.isEmpty else { return ([], 0) }

        return await Task.detached(priority: .userInitiated) {
            index.searchIndexPackages(
                query: query,
                category: category,
                limit: limit
            )
        }.value
    }

    /// Legacy compatibility wrapper forwarding to `searchIndexSignaturesAsync`.
    public nonisolated func searchHackageSignatures(
        query: String,
        package: String = "ALL",
        kind: String = "ALL",
        limit: Int = 100
    ) async -> (matches: [HackageIndexSignature], totalCount: Int) {
        let result = await searchIndexSignaturesAsync(
            query: query,
            package: package,
            kind: kind,
            limit: limit
        )
        return (result.items, result.totalCount)
    }

    /// Legacy compatibility wrapper forwarding to `searchIndexPackagesAsync`.
    public nonisolated func searchHackagePackages(
        query: String,
        category: String = "ALL",
        limit: Int = 100
    ) async -> (matches: [HackageIndexPackage], totalCount: Int) {
        let result = await searchIndexPackagesAsync(
            query: query,
            category: category,
            limit: limit
        )
        return (result.items, result.totalCount)
    }

    // MARK: - O(1) Indexed Queries

    public func chapter(id: Int) -> Chapter? {
        chaptersById[id]
    }

    public func knowledge(forChapter id: Int) -> ChapterKnowledge? {
        knowledgeByChapterId[id]
    }

    public func reductionScenario(id: String) -> ReductionScenario? {
        reductionsById[id]
    }

    public func typeclassNode(id: String) -> TypeclassNode? {
        typeclassNodesById[id]
    }

    public func typeclassCluster(id: String) -> TypeclassCluster? {
        typeclassClustersById[id]
    }

    public func typeclassAncestors(for id: String) -> Set<String> {
        typeclassAncestorsById[id] ?? []
    }

    public func typeclassDescendants(for id: String) -> Set<String> {
        typeclassDescendantsById[id] ?? []
    }

    public func typeclassOrderedAncestors(for id: String) -> [String] {
        typeclassOrderedAncestorsById[id] ?? []
    }

    public func typeclassCompanions(for id: String) -> Set<String> {
        typeclassCompanionsById[id] ?? []
    }

    public func typeclassClusterNodeCount(for clusterId: String) -> Int {
        typeclassClusterNodeCounts[clusterId] ?? 0
    }

    public func typedHole(id: String) -> TypedHoleChallenge? {
        typedHolesById[id]
    }

    public func typedHoles(relatedToTypeclass typeclassId: String) -> [TypedHoleChallenge] {
        typedHolesByRelatedTypeclass[typeclassId] ?? []
    }

    /// O(1) lookup backed by process-wide `TypeclassLayoutCache.shared` (~0.05ms warm hit on tab & cluster filter switches).
    /// Strictly side-effect-free on `@Observable` properties so calling it inside SwiftUI `body` never triggers state-update warnings.
    public func precomputedTypeclassLayout(forClusterFilter filter: String) -> PrecomputedTypeclassLayout {
        if let hit = typeclassLayoutsByFilter[filter] {
            return hit
        }
        let resolved = TypeclassLayoutCache.shared.layout(for: typeclassGraph, clusterFilter: filter)
        typeclassLayoutsByFilter[filter] = resolved
        return resolved
    }

    /// Backwards-compatible alias forwarding to `precomputedTypeclassLayout(forClusterFilter:)`.
    public func typeclassLayout(clusterFilter: String = "ALL") -> PrecomputedTypeclassLayout {
        precomputedTypeclassLayout(forClusterFilter: clusterFilter)
    }

    /// Mode-aware O(1) typeclass layout lookup supporting both Regular spatial DAGs and Compact phone-width
    /// cluster / effect-spine canvases, cached by `mode.cacheKey` in `typeclassLayoutsByFilter` and `TypeclassLayoutCache.shared`.
    public func typeclassLayout(mode: TypeclassCanvasPresentationMode) -> PrecomputedTypeclassLayout {
        let key = mode.cacheKey
        if let hit = typeclassLayoutsByFilter[key] {
            return hit
        }
        let resolved = TypeclassLayoutCache.shared.layout(for: typeclassGraph, mode: mode)
        if !resolved.nodes.isEmpty {
            typeclassLayoutsByFilter[key] = resolved
        }
        return resolved
    }

    /// Returns all cross-cluster edges (both superclass and conceptual) connecting `nodeId` to a neighbor
    /// in a different cluster, powering Layer 3 Specimen Sheet "跨簇关联" jumps.
    public func crossClusterConceptualEdges(
        for nodeId: String
    ) -> [(edge: TypeclassEdge, neighbor: TypeclassNode, isOutgoing: Bool)] {
        if let cached = crossClusterEdgesByNodeId[nodeId] {
            return cached.map { (edge: $0.edge, neighbor: $0.neighbor, isOutgoing: $0.isOutgoing) }
        }
        guard let node = typeclassNodesById[nodeId] else { return [] }
        var result: [(edge: TypeclassEdge, neighbor: TypeclassNode, isOutgoing: Bool)] = []
        for edge in typeclassGraph.edges {
            if edge.from == nodeId,
               let neighbor = typeclassNodesById[edge.to],
               neighbor.cluster != node.cluster {
                result.append((edge: edge, neighbor: neighbor, isOutgoing: true))
            } else if edge.to == nodeId,
                      let neighbor = typeclassNodesById[edge.from],
                      neighbor.cluster != node.cluster {
                result.append((edge: edge, neighbor: neighbor, isOutgoing: false))
            }
        }
        return result
    }

    /// Returns the canonical top-down effect spine node IDs present in `typeclassGraph.nodes`.
    public func effectSpineNodeIds() -> [String] {
        TypeclassLayoutEngine.canonicalEffectSpineNodeIds.filter { typeclassNodesById[$0] != nil }
    }

    public func fpPattern(id: String) -> FPPatternItem? {
        fpPatternsById[id]
    }

    public func flashcard(id: String) -> FlashcardItem? {
        flashcardsById[id]
    }

    public func flashcards(forChapterId chapterId: Int) -> [FlashcardItem] {
        flashcardsByChapterId[chapterId] ?? []
    }

    // MARK: - Pre-Warmed Typed Holes Queries (Theme-Invariant 0ms Main-Thread Lookup)

    /// Theme-invariant cache key for `PreparedTypedHole` (identical across Light `柔白` and Dark `墨夜`).
    public nonisolated static func typedHoleCacheKey(
        isHighContrast: Bool,
        fontScale: ReaderFontScale
    ) -> String {
        "\(isHighContrast ? "hc" : "std")::\(fontScale.rawValue)"
    }

    public func preparedTypedHoles(
        isHighContrast: Bool = false,
        fontScale: ReaderFontScale
    ) -> [PreparedTypedHole] {
        let key = Self.typedHoleCacheKey(isHighContrast: isHighContrast, fontScale: fontScale)
        if let hit = preparedTypedHolesByCacheKey[key] {
            return hit
        }
        let palette = EditorialPalette.forTheme(.light, highContrast: isHighContrast)
        let built = PreparedTypedHoleBuilder.buildAll(
            holes: typeclassGraph.typedHoles,
            palette: palette,
            fontScale: fontScale
        )
        preparedTypedHolesByCacheKey[key] = built
        preparedTypedHolesMapByCacheKey[key] = Dictionary(uniqueKeysWithValues: built.map { ($0.id, $0) })
        return built
    }

    public func preparedTypedHoles(
        palette: EditorialPalette,
        fontScale: ReaderFontScale
    ) -> [PreparedTypedHole] {
        preparedTypedHoles(isHighContrast: palette.isHighContrast, fontScale: fontScale)
    }

    /// Strictly non-blocking O(1) lookup for an already-prewarmed `PreparedTypedHole`.
    /// Returns `nil` on a cold cache miss so the UI can show `EditorialLottieLoadingView` on Frame 1
    /// while `prewarmTypedHoles(...)` prepares all 20 holes asynchronously off-main-thread.
    public func cachedPreparedTypedHole(
        id: String,
        isHighContrast: Bool = false,
        fontScale: ReaderFontScale
    ) -> PreparedTypedHole? {
        _ = preparedTypedHolesRevision
        let key = Self.typedHoleCacheKey(isHighContrast: isHighContrast, fontScale: fontScale)
        return preparedTypedHolesMapByCacheKey[key]?[id]
    }

    public func preparedTypedHole(
        id: String,
        isHighContrast: Bool = false,
        fontScale: ReaderFontScale
    ) -> PreparedTypedHole? {
        let key = Self.typedHoleCacheKey(isHighContrast: isHighContrast, fontScale: fontScale)
        if let hit = preparedTypedHolesMapByCacheKey[key]?[id] {
            return hit
        }
        let all = preparedTypedHoles(isHighContrast: isHighContrast, fontScale: fontScale)
        return all.first { $0.id == id }
    }

    public func preparedTypedHole(
        id: String,
        palette: EditorialPalette,
        fontScale: ReaderFontScale
    ) -> PreparedTypedHole? {
        preparedTypedHole(id: id, isHighContrast: palette.isHighContrast, fontScale: fontScale)
    }

    public func prewarmTypedHoles(
        isHighContrast: Bool = false,
        fontScale: ReaderFontScale,
        priorityHoleId: String? = nil
    ) async {
        let key = Self.typedHoleCacheKey(isHighContrast: isHighContrast, fontScale: fontScale)
        guard preparedTypedHolesByCacheKey[key] == nil else { return }
        let holes = typeclassGraph.typedHoles
        guard !holes.isEmpty else { return }

        let palette = EditorialPalette.forTheme(.light, highContrast: isHighContrast)

        // If a specific hole is currently on screen and not yet cached, build THAT hole first (~2-3ms off-main-thread)
        // so the calm Lottie loader swaps to the active hole immediately while the remaining 19 finish warming.
        if let priorityHoleId,
           preparedTypedHolesMapByCacheKey[key]?[priorityHoleId] == nil,
           let priorityHole = typedHolesById[priorityHoleId] ?? holes.first(where: { $0.id == priorityHoleId }) {
            let singleBuilt = await Task.detached(priority: .userInitiated) {
                PreparedTypedHoleBuilder.build(hole: priorityHole, palette: palette, fontScale: fontScale)
            }.value
            guard !Task.isCancelled else { return }
            if preparedTypedHolesMapByCacheKey[key]?[priorityHoleId] == nil {
                var existing = preparedTypedHolesMapByCacheKey[key] ?? [:]
                existing[priorityHoleId] = singleBuilt
                preparedTypedHolesMapByCacheKey[key] = existing
                incrementPreparedTypedHolesRevision()
            }
        }

        guard preparedTypedHolesByCacheKey[key] == nil,
              inFlightTypedHolePrewarmKeys.insert(key).inserted else { return }
        defer { inFlightTypedHolePrewarmKeys.remove(key) }

        let built = await Task.detached(priority: .userInitiated) {
            PreparedTypedHoleBuilder.buildAll(holes: holes, palette: palette, fontScale: fontScale)
        }.value
        guard !Task.isCancelled else { return }

        preparedTypedHolesByCacheKey[key] = built
        preparedTypedHolesMapByCacheKey[key] = Dictionary(uniqueKeysWithValues: built.map { ($0.id, $0) })
        incrementPreparedTypedHolesRevision()
    }

    public func prewarmTypedHoles(
        palette: EditorialPalette,
        fontScale: ReaderFontScale
    ) async {
        await prewarmTypedHoles(isHighContrast: palette.isHighContrast, fontScale: fontScale)
    }

    // MARK: - Concept Animations & Manim Media Queries

    public func animation(id: String) -> AnimationManifestItem? {
        animationsById[id]
    }

    public func animations(forChapter chapterId: Int) -> [AnimationManifestItem] {
        animationsByChapterId[chapterId] ?? []
    }

    /// Returns chapter concept figures (Manim HD videos + interactive Lottie diagrams),
    /// strictly excluding `lambda_masthead_pulse` so no spinning header icon ever appears.
    public func chapterConceptAnimations(forChapter chapterId: Int) -> [AnimationManifestItem] {
        conceptAnimationsByChapterId[chapterId] ?? []
    }

    /// Returns curated Manim / Lottie concept animations paired with a Reduction Lab scenario ID.
    /// Reads explicit `relatedReductionIds` from `animations_manifest.json` FIRST, falling back
    /// cleanly to keyword matching only when no explicit manifest entry claims `scenarioId`.
    public func conceptAnimations(forReductionScenarioId scenarioId: String) -> [AnimationManifestItem] {
        let lower = scenarioId.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let explicit = conceptAnimationsByReductionId[lower], !explicit.isEmpty {
            return explicit
        }

        let ids: [String]
        if lower.contains("lazy") {
            ids = ["lottie-lazy-thunk-sharing"]
        } else if lower.contains("fold") {
            ids = ["video-fold-reduction", "lottie-fold-reduction-flow"]
        } else if lower.contains("monad") || lower.contains("applicative") {
            ids = ["video-functor-applicative-monad", "lottie-functor-applicative-monad"]
        } else if lower.contains("zipper") {
            ids = ["video-zipper-navigation", "lottie-zipper-tree-focus"]
        } else {
            ids = []
        }
        return ids.compactMap { animationsById[$0] }.filter { !$0.isMastheadOrChromeAsset }
    }

    public func mediaURL(forResource resourceName: String, withExtension ext: String = "mp4") -> URL? {
        Self.resolveMediaURL(forResource: resourceName, withExtension: ext, in: bundle)
    }

    public nonisolated static func resolveMediaURL(
        forResource resourceName: String,
        withExtension ext: String = "mp4",
        in bundle: Bundle = .main
    ) -> URL? {
        let stripped = resourceName.hasSuffix(".\(ext)")
            ? String(resourceName.dropLast(ext.count + 1))
            : resourceName

        return bundle.url(forResource: stripped, withExtension: ext, subdirectory: "Media")
            ?? bundle.url(forResource: stripped, withExtension: ext, subdirectory: "Resources/Media")
            ?? bundle.url(forResource: stripped, withExtension: ext)
    }
}
