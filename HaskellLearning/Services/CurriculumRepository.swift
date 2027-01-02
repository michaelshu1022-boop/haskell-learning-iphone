import Foundation
import Observation
import UIKit

// MARK: - Pre-Grouped Chapter Stage

public struct ChapterStageGroup: Identifiable, Hashable, Sendable {
    public let stage: String
    public let stageLabel: String
    public let chapters: [Chapter]

    public var id: String { stage }

    public init(stage: String, stageLabel: String, chapters: [Chapter]) {
        self.stage = stage
        self.stageLabel = stageLabel
        self.chapters = chapters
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
    public private(set) var sectionDrills: [SectionDrill] = []
    public private(set) var typeclassGraph: TypeclassGraphDataset = .empty
    public private(set) var hackageSignatures: [HackageSignature] = []
    public private(set) var fpPatterns: [FPPatternItem] = []
    public private(set) var animationsManifest: [AnimationManifestItem] = []
    public private(set) var flashcards: [FlashcardItem] = []
    /// Additive end-of-season mini projects (never replace drills / daily paths).
    public private(set) var seasonProjects: [SeasonProject] = []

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

    // Fast O(1) lookup caches rebuilt off-main-thread (internal for sibling CurriculumRepository extensions)
    @ObservationIgnored var chaptersById: [Int: Chapter] = [:]
    @ObservationIgnored var knowledgeByChapterId: [Int: ChapterKnowledge] = [:]
    @ObservationIgnored var reductionsById: [String: ReductionScenario] = [:]
    @ObservationIgnored var sectionDrillsById: [String: SectionDrill] = [:]
    @ObservationIgnored var typeclassNodesById: [String: TypeclassNode] = [:]
    @ObservationIgnored var typeclassClustersById: [String: TypeclassCluster] = [:]
    @ObservationIgnored var typeclassAncestorsById: [String: Set<String>] = [:]
    @ObservationIgnored var typeclassDescendantsById: [String: Set<String>] = [:]
    @ObservationIgnored var typeclassOrderedAncestorsById: [String: [String]] = [:]
    @ObservationIgnored var typeclassCompanionsById: [String: Set<String>] = [:]
    @ObservationIgnored var typeclassClusterNodeCounts: [String: Int] = [:]
    @ObservationIgnored var crossClusterEdgesByNodeId: [String: [CrossClusterEdgeEntry]] = [:]
    @ObservationIgnored var typedHolesById: [String: TypedHoleChallenge] = [:]
    @ObservationIgnored var typedHolesByRelatedTypeclass: [String: [TypedHoleChallenge]] = [:]
    @ObservationIgnored var typeclassLayoutsByFilter: [String: PrecomputedTypeclassLayout] = [:]
    @ObservationIgnored var hackageSignaturesById: [String: HackageSignature] = [:]
    @ObservationIgnored var curatedHackageByExactSymbol: [String: HackageSignature] = [:]
    @ObservationIgnored var curatedHackageByExactSymbolBucket: [String: [HackageSignature]] = [:]
    @ObservationIgnored var curatedHackageByLowerSymbol: [String: HackageSignature] = [:]
    @ObservationIgnored var indexSignatureByExactSymbol: [String: HackageIndexSignature] = [:]
    @ObservationIgnored var indexSignaturesByExactSymbolBucket: [String: [HackageIndexSignature]] = [:]
    @ObservationIgnored var indexSignatureByLowerSymbol: [String: HackageIndexSignature] = [:]
    @ObservationIgnored var typeclassNodesByLowerId: [String: TypeclassNode] = [:]
    @ObservationIgnored var relatedChaptersByHackageId: [String: [Chapter]] = [:]
    @ObservationIgnored var relatedChaptersByHackageToken: [String: [Chapter]] = [:]
    @ObservationIgnored var relatedTypeclassesByToken: [String: [TypeclassNode]] = [:]
    @ObservationIgnored var fpPatternsById: [String: FPPatternItem] = [:]
    @ObservationIgnored var animationsById: [String: AnimationManifestItem] = [:]
    @ObservationIgnored var animationsByChapterId: [Int: [AnimationManifestItem]] = [:]
    @ObservationIgnored var conceptAnimationsByChapterId: [Int: [AnimationManifestItem]] = [:]
    @ObservationIgnored var conceptAnimationsByReductionId: [String: [AnimationManifestItem]] = [:]
    @ObservationIgnored var flashcardsById: [String: FlashcardItem] = [:]
    @ObservationIgnored var flashcardsByChapterId: [Int: [FlashcardItem]] = [:]
    @ObservationIgnored var preparedTypedHolesByCacheKey: [String: [PreparedTypedHole]] = [:]
    @ObservationIgnored var preparedTypedHolesMapByCacheKey: [String: [String: PreparedTypedHole]] = [:]
    @ObservationIgnored var inFlightTypedHolePrewarmKeys: Set<String> = []

    // Lifecycle & background loading tasks
    @ObservationIgnored private var coreLoadTask: Task<Void, Never>?
    @ObservationIgnored private var coreSecondaryLoadTask: Task<Void, Never>?
    @ObservationIgnored private var preferredPrewarmFontScale: ReaderFontScale?
    @ObservationIgnored private var backgroundTypeclassPrewarmTask: Task<Void, Never>?
    @ObservationIgnored private var backgroundHackagePrewarmTask: Task<Void, Never>?
    @ObservationIgnored private var hackageIndexLoadTask: Task<Void, Never>?
    @ObservationIgnored private var didScheduleFirstLaunchPrewarm: Bool = false

    // Thread-safe pre-lowercased search index for curated & full Hackage catalogs (accessible from nonisolated async APIs)
    @ObservationIgnored let hackageSearchBox = HackageSearchIndexBox()

    @ObservationIgnored let bundle: Bundle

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

    func incrementPreparedTypedHolesRevision() {
        preparedTypedHolesRevision &+= 1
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

            let loaded = await Task.detached(priority: .userInitiated) {
                await CurriculumBundleLoader.loadPrimaryCore(in: targetBundle)
            }.value

            guard let self else { return }

            self.chapters = loaded.chapters
            self.chapterKnowledge = loaded.chapterKnowledge
            self.reductionScenarios = loaded.reductionScenarios
            self.sectionDrills = loaded.sectionDrills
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
            self.sectionDrillsById = loaded.sectionDrillsById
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

            let seasonLoad = SeasonProjectLoader.load(from: targetBundle)
            self.seasonProjects = seasonLoad.projects
            if let seasonWarning = seasonLoad.warning {
                self.loadWarnings.append(seasonWarning)
            }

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

            let loaded = await Task.detached(priority: .userInitiated) {
                await CurriculumBundleLoader.loadSecondaryCore(in: targetBundle)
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

        let storedFontScale = activeFontScale
            ?? preferredPrewarmFontScale
            ?? UserDefaults.standard.string(forKey: "haskell.readerFontScale").map(ReaderFontScale.fromStored)
            ?? .standard
        let resolvedFontScale = storedFontScale.applying(UIApplication.shared.preferredContentSizeCategory)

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

            let payload = await Task.detached(priority: .utility) {
                CurriculumBundleLoader.loadHackageIndex(in: targetBundle)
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
}
