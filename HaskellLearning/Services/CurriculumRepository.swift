import Foundation
import Observation
import UIKit

// MARK: - Pre-Grouped Chapter Stage

public struct ChapterStageGroup: Identifiable, Hashable, Sendable {
    public let stage: String
    public let stageLabel: String
    public let chapters: [Chapter]

    public var id: String { stage }
}

// MARK: - Permanent Process-Wide Typeclass DAG Layout Cache

/// Thread-safe static layout cache keyed by `(clusterFilter, nodeCount, edgeCount)`.
/// Re-entering `图谱` or switching cluster filters hits ~0.05ms warm lookups process-wide
/// instead of recomputing `TypeclassLayoutEngine` on every view mount.
public final class TypeclassLayoutCache: @unchecked Sendable {
    public static let shared = TypeclassLayoutCache()

    private let lock = NSLock()
    private var layoutsByKey: [String: PrecomputedTypeclassLayout] = [:]

    private init() {}

    public func cacheKey(clusterFilter: String, nodeCount: Int, edgeCount: Int) -> String {
        "\(clusterFilter)::\(nodeCount)::\(edgeCount)"
    }

    public func cachedLayout(
        forClusterFilter clusterFilter: String,
        nodeCount: Int,
        edgeCount: Int
    ) -> PrecomputedTypeclassLayout? {
        let key = cacheKey(clusterFilter: clusterFilter, nodeCount: nodeCount, edgeCount: edgeCount)
        lock.lock()
        let hit = layoutsByKey[key]
        lock.unlock()
        return hit
    }

    public func store(
        _ layout: PrecomputedTypeclassLayout,
        forClusterFilter clusterFilter: String,
        nodeCount: Int,
        edgeCount: Int
    ) {
        let key = cacheKey(clusterFilter: clusterFilter, nodeCount: nodeCount, edgeCount: edgeCount)
        lock.lock()
        layoutsByKey[key] = layout
        lock.unlock()
    }

    public func layout(
        for dataset: TypeclassGraphDataset,
        clusterFilter: String
    ) -> PrecomputedTypeclassLayout {
        let nodeCount = dataset.nodes.count
        let edgeCount = dataset.edges.count
        if let hit = cachedLayout(
            forClusterFilter: clusterFilter,
            nodeCount: nodeCount,
            edgeCount: edgeCount
        ) {
            return hit
        }
        let computed = TypeclassLayoutEngine.compute(dataset: dataset, clusterFilter: clusterFilter)
        store(computed, forClusterFilter: clusterFilter, nodeCount: nodeCount, edgeCount: edgeCount)
        return computed
    }

    public func cacheKey(
        mode: TypeclassCanvasPresentationMode,
        nodeCount: Int,
        edgeCount: Int
    ) -> String {
        "\(mode.cacheKey)::\(nodeCount)::\(edgeCount)"
    }

    public func cachedLayout(
        for mode: TypeclassCanvasPresentationMode,
        nodeCount: Int,
        edgeCount: Int
    ) -> PrecomputedTypeclassLayout? {
        let key = cacheKey(mode: mode, nodeCount: nodeCount, edgeCount: edgeCount)
        lock.lock()
        let hit = layoutsByKey[key]
        lock.unlock()
        return hit
    }

    public func store(
        _ layout: PrecomputedTypeclassLayout,
        for mode: TypeclassCanvasPresentationMode,
        nodeCount: Int,
        edgeCount: Int
    ) {
        let key = cacheKey(mode: mode, nodeCount: nodeCount, edgeCount: edgeCount)
        lock.lock()
        layoutsByKey[key] = layout
        lock.unlock()
    }

    public func layout(
        for dataset: TypeclassGraphDataset,
        mode: TypeclassCanvasPresentationMode
    ) -> PrecomputedTypeclassLayout {
        let nodeCount = dataset.nodes.count
        let edgeCount = dataset.edges.count
        if let hit = cachedLayout(for: mode, nodeCount: nodeCount, edgeCount: edgeCount) {
            return hit
        }
        let computed = TypeclassLayoutEngine.compute(dataset: dataset, mode: mode)
        store(computed, for: mode, nodeCount: nodeCount, edgeCount: edgeCount)
        return computed
    }
}

// MARK: - Curriculum Repository

@MainActor
@Observable
public final class CurriculumRepository {
    // Core eagerly loaded datasets (8 bundled JSON files; flashcards also shared with WidgetKit extension)
    public private(set) var chapters: [Chapter] = []
    public private(set) var chapterKnowledge: [ChapterKnowledge] = []
    public private(set) var reductionScenarios: [ReductionScenario] = []
    public private(set) var typeclassGraph: TypeclassGraphDataset = .empty
    public private(set) var hackageSignatures: [HackageSignature] = []
    public private(set) var fpPatterns: [FPPatternItem] = []
    public private(set) var animationsManifest: [AnimationManifestItem] = []
    public private(set) var flashcards: [FlashcardItem] = []

    // Pre-derived collections (computed once off the main thread)
    public private(set) var chapterStageGroups: [ChapterStageGroup] = []
    public private(set) var hackageCuratedCategories: [String] = []
    public private(set) var fpPatternCategories: [String] = []
    public private(set) var lottieAnimations: [AnimationManifestItem] = []
    public private(set) var videoAnimations: [AnimationManifestItem] = []
    public private(set) var precomputedTypeclassLayout: PrecomputedTypeclassLayout = .empty

    // Lazily loaded large index (~2.8 MB)
    public private(set) var hackageIndex: HackageIndexDataset = .empty

    // Loading status
    public private(set) var isCoreLoaded: Bool = false
    public private(set) var isCoreSecondaryLoaded: Bool = false
    public private(set) var isLoadingCore: Bool = false
    public private(set) var isHackageIndexLoaded: Bool = false
    public private(set) var isLoadingHackageIndex: Bool = false
    public private(set) var loadWarnings: [String] = []
    public private(set) var preparedTypedHolesRevision: Int = 0

    // Fast O(1) lookup caches rebuilt off-main-thread
    @ObservationIgnored private var chaptersById: [Int: Chapter] = [:]
    @ObservationIgnored private var knowledgeByChapterId: [Int: ChapterKnowledge] = [:]
    @ObservationIgnored private var reductionsById: [String: ReductionScenario] = [:]
    @ObservationIgnored private var typeclassNodesById: [String: TypeclassNode] = [:]
    @ObservationIgnored private var typeclassClustersById: [String: TypeclassCluster] = [:]
    @ObservationIgnored private var typeclassAncestorsById: [String: Set<String>] = [:]
    @ObservationIgnored private var typeclassDescendantsById: [String: Set<String>] = [:]
    @ObservationIgnored private var typeclassOrderedAncestorsById: [String: [String]] = [:]
    @ObservationIgnored private var typeclassCompanionsById: [String: Set<String>] = [:]
    @ObservationIgnored private var typeclassClusterNodeCounts: [String: Int] = [:]
    @ObservationIgnored private var crossClusterEdgesByNodeId: [String: [CrossClusterEdgeEntry]] = [:]
    @ObservationIgnored private var typedHolesById: [String: TypedHoleChallenge] = [:]
    @ObservationIgnored private var typedHolesByRelatedTypeclass: [String: [TypedHoleChallenge]] = [:]
    @ObservationIgnored private var typeclassLayoutsByFilter: [String: PrecomputedTypeclassLayout] = [:]
    @ObservationIgnored private var hackageSignaturesById: [String: HackageSignature] = [:]
    @ObservationIgnored private var curatedHackageByExactSymbol: [String: HackageSignature] = [:]
    @ObservationIgnored private var curatedHackageByExactSymbolBucket: [String: [HackageSignature]] = [:]
    @ObservationIgnored private var curatedHackageByLowerSymbol: [String: HackageSignature] = [:]
    @ObservationIgnored private var indexSignatureByExactSymbol: [String: HackageIndexSignature] = [:]
    @ObservationIgnored private var indexSignaturesByExactSymbolBucket: [String: [HackageIndexSignature]] = [:]
    @ObservationIgnored private var indexSignatureByLowerSymbol: [String: HackageIndexSignature] = [:]
    @ObservationIgnored private var typeclassNodesByLowerId: [String: TypeclassNode] = [:]
    @ObservationIgnored private var relatedChaptersByHackageId: [String: [Chapter]] = [:]
    @ObservationIgnored private var relatedChaptersByHackageToken: [String: [Chapter]] = [:]
    @ObservationIgnored private var relatedTypeclassesByToken: [String: [TypeclassNode]] = [:]
    @ObservationIgnored private var fpPatternsById: [String: FPPatternItem] = [:]
    @ObservationIgnored private var animationsById: [String: AnimationManifestItem] = [:]
    @ObservationIgnored private var animationsByChapterId: [Int: [AnimationManifestItem]] = [:]
    @ObservationIgnored private var conceptAnimationsByChapterId: [Int: [AnimationManifestItem]] = [:]
    @ObservationIgnored private var conceptAnimationsByReductionId: [String: [AnimationManifestItem]] = [:]
    @ObservationIgnored private var flashcardsById: [String: FlashcardItem] = [:]
    @ObservationIgnored private var flashcardsByChapterId: [Int: [FlashcardItem]] = [:]
    @ObservationIgnored private var preparedTypedHolesByCacheKey: [String: [PreparedTypedHole]] = [:]
    @ObservationIgnored private var preparedTypedHolesMapByCacheKey: [String: [String: PreparedTypedHole]] = [:]
    @ObservationIgnored private var inFlightTypedHolePrewarmKeys: Set<String> = []
    @ObservationIgnored private var coreLoadTask: Task<Void, Never>?
    @ObservationIgnored private var coreSecondaryLoadTask: Task<Void, Never>?
    @ObservationIgnored private var preferredPrewarmFontScale: ReaderFontScale?
    @ObservationIgnored private var backgroundTypeclassPrewarmTask: Task<Void, Never>?
    @ObservationIgnored private var backgroundHackagePrewarmTask: Task<Void, Never>?
    @ObservationIgnored private var hackageIndexLoadTask: Task<Void, Never>?
    @ObservationIgnored private var didScheduleFirstLaunchPrewarm: Bool = false

    // Thread-safe pre-lowercased search index for curated & full Hackage catalogs (accessible from nonisolated async APIs)
    @ObservationIgnored private let hackageSearchBox = HackageSearchIndexBox()

    @ObservationIgnored private let bundle: Bundle

    public init(bundle: Bundle = .main, autoLoad: Bool = true) {
        self.bundle = bundle
        NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.handleMemoryWarning()
            }
        }
        if autoLoad {
            Task {
                await loadCoreDatasetsIfNeeded()
            }
        }
    }

    public func handleMemoryWarning() {
        preparedTypedHolesByCacheKey.removeAll(keepingCapacity: false)
        preparedTypedHolesMapByCacheKey.removeAll(keepingCapacity: false)
        inFlightTypedHolePrewarmKeys.removeAll(keepingCapacity: false)
    }

    // MARK: - Async Parallel Two-Phase Cold-Launch Loading

    public func loadCoreDatasetsIfNeeded() async {
        if isCoreLoaded {
            startCoreSecondaryLoadIfNeeded()
            return
        }
        if let existingTask = coreLoadTask {
            await existingTask.value
            return
        }

        isLoadingCore = true
        let targetBundle = self.bundle

        let task = Task { @MainActor [weak self] in
            defer {
                self?.isLoadingCore = false
                self?.coreLoadTask = nil
            }

            // Phase 1: Decode Reader-critical JSONs in parallel (`async let` across cores with `.mappedIfSafe`).
            // `chapters.json` (571 KB) is the sole wall-clock critical path; `chapter_knowledge`, `animations_manifest`,
            // `reduction_scenarios` (needed by Ch.01 inline embeds), and `hackage_signatures` (needed by Ch.01 refs)
            // complete concurrently behind `chapters.json` with 0ms added latency so Reader's first snapshot is 100% complete.
            let loaded = await Task.detached(priority: .userInitiated) { () async -> PrimaryCoreLoadPayload in
                async let chaptersRes = Self.decodeResourceResult("chapters", as: [Chapter].self, in: targetBundle)
                async let knowledgeRes = Self.decodeResourceResult("chapter_knowledge", as: [ChapterKnowledge].self, in: targetBundle)
                async let animationsRes = Self.decodeResourceResult("animations_manifest", as: [AnimationManifestItem].self, in: targetBundle)
                async let reductionsRes = Self.decodeResourceResult("reduction_scenarios", as: [ReductionScenario].self, in: targetBundle)
                async let hackageRes = Self.decodeResourceResult("hackage_signatures", as: [HackageSignature].self, in: targetBundle)
                async let flashcardsRes = Self.decodeResourceResult("flashcards", as: [FlashcardItem].self, in: targetBundle)

                let (cRes, kRes, aRes, rRes, hRes, fRes) = await (
                    chaptersRes,
                    knowledgeRes,
                    animationsRes,
                    reductionsRes,
                    hackageRes,
                    flashcardsRes
                )

                var warnings: [String] = []
                for w in [cRes.warning, kRes.warning, aRes.warning, rRes.warning, hRes.warning, fRes.warning].compactMap({ $0 }) {
                    warnings.append(w)
                }

                let chapters = (cRes.value ?? []).sorted { $0.id < $1.id }
                let knowledge = kRes.value ?? []
                let animationsManifest = aRes.value ?? []
                let reductions = rRes.value ?? []
                let hackageSignatures = hRes.value ?? []
                let flashcards = fRes.value ?? []

                let chaptersById = Dictionary(uniqueKeysWithValues: chapters.map { ($0.id, $0) })
                let knowledgeByChapterId = Dictionary(uniqueKeysWithValues: knowledge.map { ($0.chapterId, $0) })
                let reductionsById = Dictionary(uniqueKeysWithValues: reductions.map { ($0.id, $0) })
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
                let (relatedById, relatedByToken) = Self.buildHackageReverseChapterMaps(
                    chapters: chapters,
                    hackageSignaturesById: hackageSignaturesById
                )
                let (curatedByExactSymbol, curatedByExactBucket, curatedByLowerSymbol) = Self.buildCuratedSymbolLookupMaps(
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
            }.value

            guard let self else { return }

            self.chapters = loaded.chapters
            self.chapterKnowledge = loaded.chapterKnowledge
            self.reductionScenarios = loaded.reductionScenarios
            self.hackageSignatures = loaded.hackageSignatures
            self.animationsManifest = loaded.animationsManifest
            self.flashcards = loaded.flashcards

            self.chapterStageGroups = loaded.chapterStageGroups
            self.hackageCuratedCategories = loaded.hackageCuratedCategories
            self.lottieAnimations = loaded.lottieAnimations
            self.videoAnimations = loaded.videoAnimations

            self.chaptersById = loaded.chaptersById
            self.knowledgeByChapterId = loaded.knowledgeByChapterId
            self.reductionsById = loaded.reductionsById
            self.hackageSignaturesById = loaded.hackageSignaturesById
            self.curatedHackageByExactSymbol = loaded.curatedHackageByExactSymbol
            self.curatedHackageByExactSymbolBucket = loaded.curatedHackageByExactSymbolBucket
            self.curatedHackageByLowerSymbol = loaded.curatedHackageByLowerSymbol
            self.relatedChaptersByHackageId = loaded.relatedChaptersByHackageId
            self.relatedChaptersByHackageToken = loaded.relatedChaptersByHackageToken
            self.hackageSearchBox.updateCurated(loaded.indexedCuratedSignatures)
            self.animationsById = loaded.animationsById
            self.animationsByChapterId = loaded.animationsByChapterId
            self.conceptAnimationsByChapterId = loaded.conceptAnimationsByChapterId
            self.conceptAnimationsByReductionId = loaded.conceptAnimationsByReductionId
            self.flashcardsById = loaded.flashcardsById
            self.flashcardsByChapterId = loaded.flashcardsByChapterId

            if !loaded.warnings.isEmpty {
                self.loadWarnings.append(contentsOf: loaded.warnings)
            }
            self.isCoreLoaded = true

            // Immediately launch Phase 2 (`typeclass_graph` + `fp_patterns`) concurrently in the background
            // while Reader paints Ch.01 immediately.
            self.startCoreSecondaryLoadIfNeeded()
        }

        coreLoadTask = task
        await task.value
    }

    /// Awaits completion of Phase 2 core datasets (`typeclass_graph.json` and `fp_patterns.json`),
    /// which decode concurrently right after Reader readiness is published.
    public func ensureCoreSecondaryLoaded() async {
        if !isCoreLoaded {
            await loadCoreDatasetsIfNeeded()
        }
        if isCoreSecondaryLoaded { return }
        startCoreSecondaryLoadIfNeeded()
        if let task = coreSecondaryLoadTask {
            await task.value
        }
    }

    private func startCoreSecondaryLoadIfNeeded() {
        guard !isCoreSecondaryLoaded, coreSecondaryLoadTask == nil else { return }
        let targetBundle = self.bundle

        coreSecondaryLoadTask = Task(priority: .userInitiated) { @MainActor [weak self] in
            defer { self?.coreSecondaryLoadTask = nil }

            let loaded = await Task.detached(priority: .userInitiated) { () async -> SecondaryCoreLoadPayload in
                async let typeclassRes = Self.decodeResourceResult("typeclass_graph", as: TypeclassGraphDataset.self, in: targetBundle)
                async let patternsRes = Self.decodeResourceResult("fp_patterns", as: [FPPatternItem].self, in: targetBundle)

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

                let relatedTypeclassesByToken = Self.buildHackageReverseTypeclassMap(nodes: typeclassGraph.nodes)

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
            }.value

            guard let self else { return }

            self.typeclassGraph = loaded.typeclassGraph
            self.fpPatterns = loaded.fpPatterns
            self.fpPatternCategories = loaded.fpPatternCategories
            self.precomputedTypeclassLayout = loaded.precomputedTypeclassLayout

            self.typeclassNodesById = loaded.typeclassNodesById
            self.typeclassNodesByLowerId = loaded.typeclassNodesByLowerId
            self.typeclassClustersById = loaded.typeclassClustersById
            self.typeclassAncestorsById = loaded.typeclassAncestorsById
            self.typeclassDescendantsById = loaded.typeclassDescendantsById
            self.typeclassOrderedAncestorsById = loaded.typeclassOrderedAncestorsById
            self.typeclassCompanionsById = loaded.typeclassCompanionsById
            self.typeclassClusterNodeCounts = loaded.typeclassClusterNodeCounts
            self.crossClusterEdgesByNodeId = loaded.crossClusterEdgesByNodeId
            self.typedHolesById = loaded.typedHolesById
            self.typedHolesByRelatedTypeclass = loaded.typedHolesByRelatedTypeclass
            self.typeclassLayoutsByFilter = loaded.typeclassLayoutsByFilter
            self.relatedTypeclassesByToken = loaded.relatedTypeclassesByToken
            self.fpPatternsById = loaded.fpPatternsById

            if !loaded.warnings.isEmpty {
                self.loadWarnings.append(contentsOf: loaded.warnings)
            }
            self.isCoreSecondaryLoaded = true

            // Schedule targeted post-launch off-main-thread warm-up now that secondary datasets are live.
            self.prewarmFirstLaunchCaches(activeFontScale: self.preferredPrewarmFontScale)
        }
    }

    /// Idempotent low-priority post-launch warm-up for heavy caches (`TypeclassLayoutCache` `"ALL"`
    /// & cluster layouts, active-fontScale Typed Holes syntax highlighting, and deferred 2.7 MB
    /// `hackage_index.json` + 13,336-entry `PreindexedHackageSearch`). Runs strictly off-main-thread
    /// at `.utility` QoS after calm settle delays so Ch.01 first-second scroll stays 120fps uncontested.
    public func prewarmFirstLaunchCaches(activeFontScale: ReaderFontScale? = nil) {
        if let activeFontScale {
            preferredPrewarmFontScale = activeFontScale
        }
        guard isCoreLoaded, isCoreSecondaryLoaded, !didScheduleFirstLaunchPrewarm else { return }
        didScheduleFirstLaunchPrewarm = true

        let resolvedFontScale = activeFontScale
            ?? preferredPrewarmFontScale
            ?? UserDefaults.standard.string(forKey: "haskell.readerFontScale").map(ReaderFontScale.fromStored)
            ?? .standard

        scheduleBackgroundTypeclassPrewarm(activeFontScale: resolvedFontScale)
        // On iPhone, keep the 2.7 MB `hackage_index.json` + 13,336-entry search index strictly
        // on-demand (loaded automatically when entering Hackage or inspecting a Reader symbol)
        // to keep launch & navigation RSS lean.
        if UIDevice.current.userInterfaceIdiom != .phone {
            scheduleBackgroundHackagePrewarm()
        }
    }

    private func scheduleBackgroundTypeclassPrewarm(activeFontScale: ReaderFontScale) {
        backgroundTypeclassPrewarmTask?.cancel()
        let dataset = self.typeclassGraph
        guard !dataset.nodes.isEmpty else { return }

        backgroundTypeclassPrewarmTask = Task(priority: .utility) { [weak self] in
            // Calm settle pause so Ch.01's initial launch frame gets 100% uncontested CPU & MainActor.
            try? await Task.sleep(nanoseconds: 160_000_000)
            guard !Task.isCancelled else { return }

            // 1. Prewarm `"ALL"` DAG layout into the permanent static cache FIRST
            let allLayout = await Task.detached(priority: .utility) {
                TypeclassLayoutCache.shared.layout(for: dataset, clusterFilter: "ALL")
            }.value
            guard !Task.isCancelled else { return }
            if let self {
                self.typeclassLayoutsByFilter["ALL"] = allLayout
                if self.precomputedTypeclassLayout.nodes.isEmpty {
                    self.precomputedTypeclassLayout = allLayout
                }
            }

            // 2. Prewarm all individual cluster layouts into `TypeclassLayoutCache.shared`
            let clusterLayouts = await Task.detached(priority: .utility) { () -> [String: PrecomputedTypeclassLayout] in
                var map: [String: PrecomputedTypeclassLayout] = [:]
                map.reserveCapacity(dataset.clusters.count)
                for cluster in dataset.clusters {
                    if Task.isCancelled { break }
                    map[cluster.id] = TypeclassLayoutCache.shared.layout(for: dataset, clusterFilter: cluster.id)
                }
                return map
            }.value
            guard !Task.isCancelled else { return }
            if let self {
                for (cid, layout) in clusterLayouts {
                    self.typeclassLayoutsByFilter[cid] = layout
                }
            }

            // 3. Pre-decode the calm lambda Lottie loader off-main-thread so cold loaders render on Frame 1
            await Task.detached(priority: .utility) {
                if LottieCache.shared.cachedAnimation(named: "chapter_loading_lambda") == nil {
                    _ = LottieCache.shared.animation(named: "chapter_loading_lambda")
                }
            }.value
            guard !Task.isCancelled else { return }

            // 4. Targeted Prewarm: build PreparedTypedHole ONLY for the user's active `fontScale`
            // (other font scales warm lazily on demand if the learner switches font scale).
            guard !Task.isCancelled, let self else { return }
            let key = Self.typedHoleCacheKey(isHighContrast: false, fontScale: activeFontScale)
            guard self.preparedTypedHolesByCacheKey[key] == nil else { return }

            let holes = dataset.typedHoles
            let built = await Task.detached(priority: .utility) {
                PreparedTypedHoleBuilder.buildAll(
                    holes: holes,
                    palette: .light,
                    fontScale: activeFontScale
                )
            }.value
            guard !Task.isCancelled else { return }

            self.preparedTypedHolesByCacheKey[key] = built
            self.preparedTypedHolesMapByCacheKey[key] = Dictionary(uniqueKeysWithValues: built.map { ($0.id, $0) })
            self.preparedTypedHolesRevision &+= 1
        }
    }

    private func scheduleBackgroundHackagePrewarm() {
        guard !isHackageIndexLoaded, hackageIndexLoadTask == nil else { return }
        backgroundHackagePrewarmTask?.cancel()
        backgroundHackagePrewarmTask = Task(priority: .utility) { [weak self] in
            // Calm 0.9s settle pause after Frame-0 so Ch.01 first paint is uncontested while
            // ensuring full-index symbol taps resolve cleanly almost immediately after launch.
            try? await Task.sleep(nanoseconds: 900_000_000)
            guard !Task.isCancelled, let self else { return }
            await self.loadHackageIndexIfNeeded()
        }
    }

    public func loadHackageIndexIfNeeded() async {
        guard !isHackageIndexLoaded else { return }
        if let existingTask = hackageIndexLoadTask {
            await existingTask.value
            return
        }

        backgroundHackagePrewarmTask?.cancel()
        backgroundHackagePrewarmTask = nil
        isLoadingHackageIndex = true
        let targetBundle = self.bundle

        let loadTask = Task { @MainActor [weak self] in
            defer {
                self?.isLoadingHackageIndex = false
                self?.hackageIndexLoadTask = nil
            }

            let payload = await Task.detached(priority: .utility) { () -> HackageIndexLoadPayload in
                var localWarnings: [String] = []
                let decoded = Self.decodeResource(
                    "hackage_index",
                    as: HackageIndexDataset.self,
                    in: targetBundle,
                    warnings: &localWarnings
                ) ?? .empty

                let indexedSigs = PreindexedHackageSearch.buildIndexSignatureEntries(from: decoded.signatures)
                let indexedPkgs = PreindexedHackageSearch.buildIndexPackageEntries(from: decoded.packages)
                let (indexByExactSymbol, indexByExactBucket, indexByLowerSymbol) = Self.buildIndexSymbolLookupMaps(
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
            }.value

            guard let self else { return }
            self.hackageIndex = payload.dataset
            self.indexSignatureByExactSymbol = payload.indexSignatureByExactSymbol
            self.indexSignaturesByExactSymbolBucket = payload.indexSignaturesByExactSymbolBucket
            self.indexSignatureByLowerSymbol = payload.indexSignatureByLowerSymbol
            self.hackageSearchBox.updateFullIndex(
                signatures: payload.indexedSignatures,
                packages: payload.indexedPackages
            )
            if !payload.warnings.isEmpty {
                self.loadWarnings.append(contentsOf: payload.warnings)
            }
            self.isHackageIndexLoaded = true
        }

        hackageIndexLoadTask = loadTask
        await loadTask.value
    }

    // MARK: - Pre-Indexed Off-Main-Thread Hackage Search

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
                preparedTypedHolesRevision &+= 1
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
        preparedTypedHolesRevision &+= 1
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

    // MARK: - Private JSON Loading

    private nonisolated static func locateJSON(named name: String, in bundle: Bundle) -> URL? {
        bundle.url(forResource: name, withExtension: "json", subdirectory: "Data")
            ?? bundle.url(forResource: name, withExtension: "json", subdirectory: "Resources/Data")
            ?? bundle.url(forResource: name, withExtension: "json")
    }

    private nonisolated static func decodeResource<T: Decodable>(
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

    private nonisolated static func decodeResourceResult<T: Decodable>(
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

    // MARK: - Reverse Cross-Link Precomputation Helpers

    private nonisolated static func normalizeReverseLookupKey(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if trimmed.count >= 2, trimmed.first == "(", trimmed.last == ")" {
            let inner = String(trimmed.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
            if !inner.isEmpty, !inner.contains(" ") {
                return inner
            }
        }
        return trimmed
    }

    private nonisolated static func extractReverseLookupTokens(from raw: String) -> [String] {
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

    private nonisolated static let qualifiedModulePrefixMap: [String: [String]] = [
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

    private nonisolated static func stripOuterParens(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count >= 2 && trimmed.first == "(" && trimmed.last == ")" {
            let inner = String(trimmed.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
            if !inner.isEmpty && !inner.contains(" ") {
                return inner
            }
        }
        return trimmed
    }

    private nonisolated static func sharesLeadingCaseClass(_ lhs: String, _ rhs: String) -> Bool {
        guard let lChar = lhs.first, let rChar = rhs.first else { return false }
        let lIsLetter = lChar.isLetter
        let rIsLetter = rChar.isLetter
        if !lIsLetter && !rIsLetter { return true }
        guard lIsLetter && rIsLetter else { return false }
        return lChar.isUppercase == rChar.isUppercase
    }

    private nonisolated static func splitQualifiedTapToken(_ raw: String) -> (qualifier: String, bare: String)? {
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

    private nonisolated static func normalizeTapTokenCandidates(_ raw: String) -> [String] {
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

    private nonisolated static func buildCuratedSymbolLookupMaps(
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

    private nonisolated static func buildIndexSymbolLookupMaps(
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

    private nonisolated static func buildHackageReverseChapterMaps(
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

    private nonisolated static func buildHackageReverseTypeclassMap(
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
    private enum Token: Equatable {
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

    // MARK: - Tokenizer & AST Helpers

    private static func tokenize(_ raw: String) -> [Token] {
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

    private static func stripLeadingNameDoubleColon(_ tokens: [Token]) -> [Token] {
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

    private static func stripForallClauses(_ tokens: [Token]) -> [Token] {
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

    private static func extractConstraintsAndBody(_ tokens: [Token]) -> (constraints: [String], body: [Token]) {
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

    private static func unwrapRedundantOuterParens(_ tokens: [Token]) -> [Token] {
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

    private static func containsTopLevelArrow(_ tokens: [Token]) -> Bool {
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

    private static func splitTopLevelArrows(_ tokens: [Token]) -> [[Token]] {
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

    private static func renderTokens(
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

// MARK: - Pre-Indexed Sendable Hackage Search Engine

public struct PreindexedHackageSearch: Sendable {
    fileprivate struct CuratedEntry: Sendable {
        let item: HackageSignature
        let searchUTF8: [UInt8]
        let normalizedSigUTF8: [UInt8]
        let canonicalTypes: [HoogleCanonicalType]
    }

    fileprivate struct IndexSignatureEntry: Sendable {
        let item: HackageIndexSignature
        let symbolBare: String
        let symbolLower: String
        let symbolBareLower: String
        let kindLower: String
        let searchUTF8: [UInt8]
        let normalizedSigUTF8: [UInt8]
        let canonicalType: HoogleCanonicalType?
        let packagePriority: Int
    }

    fileprivate struct IndexPackageEntry: Sendable {
        let item: HackageIndexPackage
        let categoryLower: String
        let searchUTF8: [UInt8]
    }

    fileprivate let curatedSignatures: [CuratedEntry]
    fileprivate let indexSignatures: [IndexSignatureEntry]
    fileprivate let indexPackages: [IndexPackageEntry]

    public static let empty = PreindexedHackageSearch(
        curatedSignatures: [],
        indexSignatures: [],
        indexPackages: []
    )

    fileprivate static func buildCuratedEntries(from signatures: [HackageSignature]) -> [CuratedEntry] {
        var result: [CuratedEntry] = []
        result.reserveCapacity(signatures.count)
        for sig in signatures {
            let text = "\(sig.name) \(sig.module) \(sig.signature) \(sig.summary) \(sig.category)".lowercased()
            let normSig = normalizeTypeQuery("\(sig.name) :: \(sig.signature)")
            let canonicals = HoogleTypeCanonicalizer.canonicalizeAll(from: sig.signature)
            result.append(
                CuratedEntry(
                    item: sig,
                    searchUTF8: Array(text.utf8),
                    normalizedSigUTF8: Array(normSig.utf8),
                    canonicalTypes: canonicals
                )
            )
        }
        return result
    }

    fileprivate static func buildIndexSignatureEntries(from signatures: [HackageIndexSignature]) -> [IndexSignatureEntry] {
        var result: [IndexSignatureEntry] = []
        result.reserveCapacity(signatures.count)
        for sig in signatures {
            let text = "\(sig.symbolName) \(sig.typeSignature) \(sig.moduleName) \(sig.packageName) \(sig.docSummary ?? "")".lowercased()
            let normSig = normalizeTypeQuery("\(sig.symbolName) :: \(sig.typeSignature)")
            let canonical = sig.typeSignature.isEmpty ? nil : HoogleTypeCanonicalizer.canonicalize(sig.typeSignature)
            let priority: Int
            if sig.packageName == "base" {
                if sig.moduleName == "Prelude" {
                    priority = 300
                } else if sig.moduleName == "Data.List" || sig.moduleName == "Control.Monad"
                            || sig.moduleName == "Data.Foldable" || sig.moduleName == "Data.Traversable"
                            || sig.moduleName == "Data.Maybe" || sig.moduleName == "Data.Either"
                            || sig.moduleName == "Data.Functor" || sig.moduleName == "Control.Applicative" {
                    priority = 240
                } else {
                    priority = 180
                }
            } else if sig.packageName == "containers" || sig.packageName == "text" || sig.packageName == "mtl"
                        || sig.packageName == "transformers" || sig.packageName == "bytestring"
                        || sig.packageName == "vector" || sig.packageName == "stm" {
                priority = 90
            } else {
                priority = 20
            }
            let kindBonus = sig.kind == "function" ? 15 : ((sig.kind == "class" || sig.kind == "typeclass") ? 10 : 0)
            let symBare: String = {
                let s = sig.symbolName
                if s.count >= 2 && s.first == "(" && s.last == ")" {
                    let inner = String(s.dropFirst().dropLast())
                    if !inner.isEmpty && !inner.contains(" ") { return inner }
                }
                return s
            }()
            result.append(
                IndexSignatureEntry(
                    item: sig,
                    symbolBare: symBare,
                    symbolLower: sig.symbolName.lowercased(),
                    symbolBareLower: symBare.lowercased(),
                    kindLower: sig.kind.lowercased(),
                    searchUTF8: Array(text.utf8),
                    normalizedSigUTF8: Array(normSig.utf8),
                    canonicalType: canonical,
                    packagePriority: priority + kindBonus
                )
            )
        }
        return result
    }

    fileprivate static func buildIndexPackageEntries(from packages: [HackageIndexPackage]) -> [IndexPackageEntry] {
        var result: [IndexPackageEntry] = []
        result.reserveCapacity(packages.count)
        for pkg in packages {
            let text = "\(pkg.name) \(pkg.synopsis) \(pkg.category)".lowercased()
            result.append(
                IndexPackageEntry(
                    item: pkg,
                    categoryLower: pkg.category.lowercased(),
                    searchUTF8: Array(text.utf8)
                )
            )
        }
        return result
    }

    /// Normalizes Haskell type signatures and queries by lowercasing, collapsing internal whitespace,
    /// and stripping excess spaces around `->`, `=>`, `::`, `(`, `)`, `[`, `]`, and `,`.
    /// Examples:
    /// - `"(a -> b) -> [a] -> [b]"` and `"(a->b)->[a]->[b]"` both normalize to `"(a->b)->[a]->[b]"`.
    /// - `"Monad m => m a"` and `"Monad m=>m a"` both normalize to `"monad m=>m a"`.
    public static func normalizeTypeQuery(_ raw: String) -> String {
        let bytes = Array(raw.lowercased().utf8)
        guard !bytes.isEmpty else { return "" }

        // Single-pass UTF-8 byte normalization (zero regex overhead across 13,336 signatures).
        var out: [UInt8] = []
        out.reserveCapacity(bytes.count)
        let count = bytes.count
        var i = 0
        var pendingSpace = false

        @inline(__always)
        func isWhitespace(_ b: UInt8) -> Bool {
            b == 0x20 || b == 0x09 || b == 0x0A || b == 0x0D
        }

        @inline(__always)
        func isSinglePunct(_ b: UInt8) -> Bool {
            b == 0x28 /* ( */ || b == 0x29 /* ) */ || b == 0x5B /* [ */ || b == 0x5D /* ] */ || b == 0x2C /* , */
        }

        @inline(__always)
        func isTwoByteOp(at idx: Int) -> Bool {
            guard idx + 1 < count else { return false }
            let a = bytes[idx]
            let b = bytes[idx + 1]
            return (a == 0x2D && b == 0x3E) // ->
                || (a == 0x3D && b == 0x3E) // =>
                || (a == 0x3A && b == 0x3A) // ::
        }

        var lastWasSyntaxToken = true

        while i < count {
            let b = bytes[i]
            if isWhitespace(b) {
                pendingSpace = true
                i += 1
                continue
            }

            if isTwoByteOp(at: i) {
                pendingSpace = false
                out.append(bytes[i])
                out.append(bytes[i + 1])
                lastWasSyntaxToken = true
                i += 2
                continue
            }

            if isSinglePunct(b) {
                pendingSpace = false
                out.append(b)
                lastWasSyntaxToken = true
                i += 1
                continue
            }

            if pendingSpace && !lastWasSyntaxToken && !out.isEmpty {
                out.append(0x20)
            }
            pendingSpace = false
            out.append(b)
            lastWasSyntaxToken = false
            i += 1
        }

        return String(decoding: out, as: UTF8.self)
    }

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

    /// Allocation-free UTF-8 byte-scan matcher supporting exact substring matching,
    /// arrow/punctuation-normalized type-signature matching, and multi-token queries.
    /// UTF-8 is self-synchronizing, so direct byte scanning works accurately for both ASCII and CJK queries
    /// with zero redundant `String` storage.
    private struct QueryMatcher {
        let isEmpty: Bool
        let rawUTF8: [UInt8]
        let normalizedSigNeedle: [UInt8]?
        let tokenNeedles: [[UInt8]]

        init(query: String) {
            let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if trimmed.isEmpty {
                self.isEmpty = true
                self.rawUTF8 = []
                self.normalizedSigNeedle = nil
                self.tokenNeedles = []
            } else {
                self.isEmpty = false
                let rawBytes = Array(trimmed.utf8)
                self.rawUTF8 = rawBytes

                let normalized = PreindexedHackageSearch.normalizeTypeQuery(trimmed)
                let normBytes = Array(normalized.utf8)
                let hasTypeSyntax = trimmed.contains("->")
                    || trimmed.contains("=>")
                    || trimmed.contains("::")
                    || trimmed.contains("(")
                    || trimmed.contains(")")
                    || trimmed.contains("[")
                    || trimmed.contains("]")
                self.normalizedSigNeedle = (hasTypeSyntax || normBytes != rawBytes) ? normBytes : nil

                let parts = trimmed.split(whereSeparator: \.isWhitespace)
                if parts.count >= 2 && !hasTypeSyntax {
                    self.tokenNeedles = parts.map { Array($0.utf8) }
                } else {
                    self.tokenNeedles = []
                }
            }
        }

        @inline(__always)
        func matches(utf8 haystack: [UInt8], normalizedSigUTF8: [UInt8]?) -> Bool {
            if isEmpty { return true }
            if Self.containsBytes(rawUTF8, in: haystack) {
                return true
            }
            if let normNeedle = normalizedSigNeedle, let normSig = normalizedSigUTF8,
               Self.containsBytes(normNeedle, in: normSig) {
                return true
            }
            if !tokenNeedles.isEmpty {
                for token in tokenNeedles {
                    if !Self.containsBytes(token, in: haystack) {
                        return false
                    }
                }
                return true
            }
            return false
        }

        @inline(__always)
        static func containsBytes(_ needle: [UInt8], in haystack: [UInt8]) -> Bool {
            let needleCount = needle.count
            let haystackCount = haystack.count
            guard needleCount > 0 else { return true }
            guard needleCount <= haystackCount else { return false }

            let firstByte = needle[0]
            let lastStart = haystackCount - needleCount

            return haystack.withUnsafeBufferPointer { hBuf in
                needle.withUnsafeBufferPointer { nBuf in
                    guard let hBase = hBuf.baseAddress, let nBase = nBuf.baseAddress else { return false }
                    var i = 0
                    while i <= lastStart {
                        if hBase[i] == firstByte {
                            var j = 1
                            while j < needleCount && hBase[i + j] == nBase[j] {
                                j += 1
                            }
                            if j == needleCount {
                                return true
                            }
                        }
                        i += 1
                    }
                    return false
                }
            }
        }
    }
}

private final class HackageSearchIndexBox: @unchecked Sendable {
    private let lock = NSLock()
    private var current: PreindexedHackageSearch = .empty

    func snapshot() -> PreindexedHackageSearch {
        lock.lock()
        let copy = current
        lock.unlock()
        return copy
    }

    func updateCurated(_ curated: [PreindexedHackageSearch.CuratedEntry]) {
        lock.lock()
        current = PreindexedHackageSearch(
            curatedSignatures: curated,
            indexSignatures: current.indexSignatures,
            indexPackages: current.indexPackages
        )
        lock.unlock()
    }

    func updateFullIndex(
        signatures: [PreindexedHackageSearch.IndexSignatureEntry],
        packages: [PreindexedHackageSearch.IndexPackageEntry]
    ) {
        lock.lock()
        current = PreindexedHackageSearch(
            curatedSignatures: current.curatedSignatures,
            indexSignatures: signatures,
            indexPackages: packages
        )
        lock.unlock()
    }
}

// MARK: - Private Payloads

private struct HackageIndexLoadPayload: Sendable {
    let dataset: HackageIndexDataset
    let indexedSignatures: [PreindexedHackageSearch.IndexSignatureEntry]
    let indexedPackages: [PreindexedHackageSearch.IndexPackageEntry]
    let indexSignatureByExactSymbol: [String: HackageIndexSignature]
    let indexSignaturesByExactSymbolBucket: [String: [HackageIndexSignature]]
    let indexSignatureByLowerSymbol: [String: HackageIndexSignature]
    let warnings: [String]
}

private struct PrimaryCoreLoadPayload: Sendable {
    let chapters: [Chapter]
    let chapterKnowledge: [ChapterKnowledge]
    let reductionScenarios: [ReductionScenario]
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

private struct CrossClusterEdgeEntry: Sendable {
    let edge: TypeclassEdge
    let neighbor: TypeclassNode
    let isOutgoing: Bool
}

private struct SecondaryCoreLoadPayload: Sendable {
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
