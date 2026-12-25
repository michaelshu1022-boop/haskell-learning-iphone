import Foundation
import Observation
import SwiftUI

// MARK: - Hackage Sidebar View (120fps Keep-Alive Scope Lists + Per-Row Selection Isolation)

public struct HackageSidebarView: View {
    @Environment(AppStateStore.self) var store
    @Environment(CurriculumRepository.self) var repository
    @Environment(\.editorialPalette) var palette
    @Environment(\.studioFontScale) var fontScale
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    @Environment(\.isCompactSidebarSheet) var isCompactSidebarSheet
    @Environment(\.dismissCompactDirectorySheet) var dismissCompactDirectorySheet

    @State var jumpCoordinator = HackageJumpCoordinator.shared
    @State var selectionStore = HackageSidebarSelectionStore()
    @State var lastHandledSidebarSyncToken: Int = 0
    @State var mountedSidebarScopes: Set<HackageBrowseScope> = [.curated]

    // Local search & filter state (keeps keystrokes from invalidating the root store)
    @State var searchText: String = ""
    @State var selectedCuratedCategory: String = "ALL"
    @State var selectedIndexPackage: String = "ALL"
    @State var selectedIndexKind: String = "ALL"
    @State var selectedPackageCategory: String = "ALL"
    @State var indexSignatureVisibleLimit: Int = 60
    @State var indexPackageVisibleLimit: Int = 60

    // One-shot GPU filter-settle tokens, jump-scroll requests & incremental `+60` pagination entrance ranks
    @State var curatedFilterSettleToken: UInt64 = 0
    @State var indexSignatureFilterSettleToken: UInt64 = 0
    @State var indexPackageFilterSettleToken: UInt64 = 0
    @State var curatedJumpScrollToken: Int = 0
    @State var curatedJumpScrollTargetId: String? = nil
    @State var curatedResultsVersion: Int = 0
    @State var indexSignatureJumpScrollToken: Int = 0
    @State var indexSignatureJumpScrollTargetId: String? = nil
    @State var indexSignatureResultsVersion: Int = 0
    @State var indexSignaturePaginationRevealRanks: [String: Int] = [:]
    @State var indexPackagePaginationRevealRanks: [String: Int] = [:]

    // Pre-cached default unfiltered first-60 pages populated immediately upon `isHackageIndexLoaded`
    @State var defaultIndexSignaturesPage: [HackageIndexSignature] = []
    @State var defaultIndexSignaturesTotal: Int = 0
    @State var defaultIndexPackagesPage: [HackageIndexPackage] = []
    @State var defaultIndexPackagesTotal: Int = 0

    // Per-scope cached results & filter keys (zero cross-scope clobbering or redundant async hops)
    @State var curatedResults: [HackageSignature] = []
    @State var curatedMatchTiersById: [String: HoogleMatchTier] = [:]
    @State var indexSignatureResults: [HackageIndexSignature] = []
    @State var indexSignatureMatchTiersById: [String: HoogleMatchTier] = [:]
    @State var indexSignatureTotalCount: Int = 0
    @State var indexPackageResults: [HackageIndexPackage] = []
    @State var indexPackageTotalCount: Int = 0
    @State var lastAppliedCuratedKey: String = ""
    @State var lastAppliedIndexSignatureKey: String = ""
    @State var lastAppliedIndexSignatureBaseKey: String = ""
    @State var lastAppliedIndexPackageKey: String = ""
    @State var lastAppliedIndexPackageBaseKey: String = ""
    @State var lastDebouncedSearchText: String = ""

    @State var cachedCuratedCategoryOptions: [StudioSidebarFilterOption] = [
        StudioSidebarFilterOption(id: "ALL", title: "全部")
    ]
    @State var cachedCorePackageOptions: [StudioSidebarFilterOption] = [
        StudioSidebarFilterOption(id: "ALL", title: "全部包")
    ]
    @State var cachedPackageCategoryOptions: [StudioSidebarFilterOption] = [
        StudioSidebarFilterOption(id: "ALL", title: "全部分类")
    ]

    static let pageSize = 60

    public init() {}

    private func commitScopeChange(_ newValue: HackageBrowseScope) {
        guard store.hackageScope != newValue else { return }
        if !mountedSidebarScopes.contains(newValue) {
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                _ = mountedSidebarScopes.insert(newValue)
            }
        }
        store.hackageScope = newValue
    }

    private var searchPrompt: String {
        switch store.hackageScope {
        case .curated:
            return "找找常用函数、签名或模块…"
        case .indexSignatures:
            return "搜函数名或类型，比如 (a -> b)"
        case .packages:
            return "搜生态包名、简介或领域…"
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Stationary top header pinned ABOVE keep-alive `List`s (zero `.searchable`, zero `.numericText()`, zero `matchedGeometryEffect`)
            StudioSearchTransitionGuard { onFocusTransitionChange in
                VStack(alignment: .leading, spacing: 9) {
                    HackageSidebarSearchBar(
                        text: $searchText,
                        prompt: searchPrompt,
                        onFocusTransitionChange: onFocusTransitionChange
                    )

                    StudioLiquidSegmentedControl(
                        options: HackageBrowseScope.allCases,
                        selection: store.hackageScope,
                        title: { $0.title },
                        accessibilityId: { "hackage_scope_\($0.rawValue)" },
                        onSelect: { nextScope in
                            commitScopeChange(nextScope)
                        }
                    )
                    .accessibilityLabel("索引范围")

                    contextualFilterStrip
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
                .padding(.bottom, 10)
            }

            HairlineDivider()

            // Keep-alive 3-scope Lists: zero UITableView teardown/rebuild stutter, fluid pure-GPU cross-fade + editorial settle
            ZStack {
                if mountedSidebarScopes.contains(.curated) || store.hackageScope == .curated {
                    HackageCuratedScopeList(
                        results: curatedResults,
                        resultsVersion: curatedResultsVersion,
                        matchTiersById: curatedMatchTiersById,
                        selectedCategory: selectedCuratedCategory,
                        searchText: searchText,
                        selectionStore: selectionStore,
                        filterSettleToken: curatedFilterSettleToken,
                        jumpScrollToken: curatedJumpScrollToken,
                        jumpScrollTargetId: curatedJumpScrollTargetId,
                        onSelect: { selectCuratedSignature($0) },
                        onToggleBookmark: { id, name in
                            toggleSidebarBookmark(key: HackageBookmarkKey.curated(id), displayName: name)
                        },
                        onResetCategory: {
                            selectedCuratedCategory = "ALL"
                            curatedFilterSettleToken &+= 1
                        },
                        onSwitchToFullIndex: { commitScopeChange(.indexSignatures) }
                    )
                    .modifier(HackageScopeVisibilityModifier(scope: .curated, isDetail: false))
                }

                if mountedSidebarScopes.contains(.indexSignatures) || store.hackageScope == .indexSignatures {
                    HackageIndexSignaturesScopeList(
                        isIndexLoaded: repository.isHackageIndexLoaded,
                        results: indexSignatureResults,
                        resultsVersion: indexSignatureResultsVersion,
                        matchTiersById: indexSignatureMatchTiersById,
                        totalCount: indexSignatureTotalCount,
                        selectedPackage: selectedIndexPackage,
                        searchText: searchText,
                        selectionStore: selectionStore,
                        filterSettleToken: indexSignatureFilterSettleToken,
                        jumpScrollToken: indexSignatureJumpScrollToken,
                        jumpScrollTargetId: indexSignatureJumpScrollTargetId,
                        paginationRevealRanks: indexSignaturePaginationRevealRanks,
                        onSelect: { selectIndexSignature($0) },
                        onToggleBookmark: { id, name in
                            toggleSidebarBookmark(key: HackageBookmarkKey.indexSignature(id), displayName: name)
                        },
                        onLoadMore: {
                            StudioHaptics.tap()
                            indexSignatureVisibleLimit += Self.pageSize
                        },
                        onResetBookmarks: {
                            jumpCoordinator.clearPinnedIndexSignature()
                            selectedIndexPackage = "ALL"
                            indexSignatureFilterSettleToken &+= 1
                        },
                        onResetFilters: {
                            jumpCoordinator.clearPinnedIndexSignature()
                            searchText = ""
                            store.clearHackageSearchQuery()
                            selectedIndexPackage = "ALL"
                            selectedIndexKind = "ALL"
                            indexSignatureFilterSettleToken &+= 1
                        }
                    )
                    .modifier(HackageScopeVisibilityModifier(scope: .indexSignatures, isDetail: false))
                }

                if mountedSidebarScopes.contains(.packages) || store.hackageScope == .packages {
                    HackagePackagesScopeList(
                        isIndexLoaded: repository.isHackageIndexLoaded,
                        results: indexPackageResults,
                        totalCount: indexPackageTotalCount,
                        selectedCategory: selectedPackageCategory,
                        searchText: searchText,
                        selectionStore: selectionStore,
                        filterSettleToken: indexPackageFilterSettleToken,
                        paginationRevealRanks: indexPackagePaginationRevealRanks,
                        onSelect: { selectIndexPackage($0) },
                        onToggleBookmark: { id, name in
                            toggleSidebarBookmark(key: HackageBookmarkKey.package(id), displayName: name)
                        },
                        onLoadMore: {
                            StudioHaptics.tap()
                            indexPackageVisibleLimit += Self.pageSize
                        },
                        onResetBookmarks: {
                            selectedPackageCategory = "ALL"
                            indexPackageFilterSettleToken &+= 1
                        },
                        onResetFilters: {
                            searchText = ""
                            store.clearHackageSearchQuery()
                            selectedPackageCategory = "ALL"
                            indexPackageFilterSettleToken &+= 1
                        }
                    )
                    .modifier(HackageScopeVisibilityModifier(scope: .packages, isDetail: false))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(palette.sidebarBackground.ignoresSafeArea())
        .background(
            HackageSidebarSelectionBridge(
                selectionStore: selectionStore,
                defaultCuratedId: searchText.isEmpty ? curatedResults.first?.id : nil,
                defaultIndexSignatureId: searchText.isEmpty ? indexSignatureResults.first?.id : nil,
                defaultIndexPackageId: searchText.isEmpty ? indexPackageResults.first?.id : nil
            )
        )
        .onAppear {
            if !mountedSidebarScopes.contains(store.hackageScope) {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    _ = mountedSidebarScopes.insert(store.hackageScope)
                }
            }
            jumpCoordinator.consumeIfNeeded(store: store, repository: repository)
            applyPendingSidebarSyncIfNeeded()
            rebuildFilterOptions()
            populateDefaultIndexCachesIfNeeded()
            if curatedResults.isEmpty && !repository.hackageSignatures.isEmpty {
                refreshCuratedResults(appliedKey: curatedTaskKey, shouldAutoSync: false)
            }
            if !repository.hackageSignatures.isEmpty {
                HackageSyntaxWarmTracker.prewarmCuratedBatchIfNeeded(signatures: repository.hackageSignatures)
            }
        }
        .onChange(of: searchText) { _, newValue in
            if newValue != jumpCoordinator.syncedSearchText {
                jumpCoordinator.clearPinnedIndexSignature()
            }
        }
        .onChange(of: store.hackageScope) { _, newValue in
            if !mountedSidebarScopes.contains(newValue) {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    _ = mountedSidebarScopes.insert(newValue)
                }
            }
        }
        .onChange(of: indexSignatureFilterBaseKey) { _, _ in
            if indexSignatureVisibleLimit != Self.pageSize {
                indexSignatureVisibleLimit = Self.pageSize
            }
        }
        .onChange(of: indexPackageFilterBaseKey) { _, _ in
            if indexPackageVisibleLimit != Self.pageSize {
                indexPackageVisibleLimit = Self.pageSize
            }
        }
        .onChange(of: selectedIndexPackage) { _, _ in
            rebuildFilterOptions()
        }
        .onChange(of: store.bookmarkedHackageIds) { _, _ in
            rebuildFilterOptions()
        }
        .task(id: store.hackageScope) {
            // Avoid redundant Frame-1 loading on `.curated` (CurriculumRepository background warm-up
            // already decodes `hackage_index.json` off-main-thread); await cleanly only when needed.
            guard store.hackageScope != .curated,
                  !repository.isHackageIndexLoaded,
                  !repository.isLoadingHackageIndex else { return }
            await repository.loadHackageIndexIfNeeded()
        }
        .onChange(of: repository.hackageSignatures.count) { _, _ in
            if !repository.hackageSignatures.isEmpty {
                HackageSyntaxWarmTracker.prewarmCuratedBatchIfNeeded(signatures: repository.hackageSignatures)
            }
        }
        .onChange(of: repository.hackageCuratedCategories.count) { _, _ in
            rebuildFilterOptions()
        }
        .onChange(of: repository.isHackageIndexLoaded) { _, loaded in
            rebuildFilterOptions()
            if loaded {
                populateDefaultIndexCachesIfNeeded()
            }
        }
        .onChange(of: store.pendingDirectIndexSignature?.id) { _, newId in
            if newId != nil {
                jumpCoordinator.consumeIfNeeded(store: store, repository: repository)
            }
        }
        .onChange(of: store.hackageJumpNonce) { _, _ in
            jumpCoordinator.consumeIfNeeded(store: store, repository: repository)
        }
        .onChange(of: store.hackageSearchQuery) { _, newValue in
            if !newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                jumpCoordinator.consumeIfNeeded(store: store, repository: repository)
            }
        }
        .onChange(of: jumpCoordinator.sidebarSyncToken) { _, _ in
            applyPendingSidebarSyncIfNeeded()
        }
        .task(id: activeSearchTaskKey) {
            await performDebouncedSearch()
        }
    }

    // MARK: - Explicit Row Selection & Quick Bookmark Toggle

    /// In compact directory sheets (iPhone / Slide Over), typing search queries must NEVER
    /// auto-mutate the active detail selection or trigger sheet dismissal; only an explicit row tap selects & dismisses.
    var shouldSuppressAutoSelectionOnFilter: Bool {
        isCompactSidebarSheet || horizontalSizeClass == .compact
    }

    private func selectCuratedSignature(_ id: String) {
        StudioHaptics.selection()
        selectionStore.syncSelection(scope: .curated, id: id, emitPulse: true)
        if store.selectedCuratedSignatureId != id {
            store.selectedCuratedSignatureId = id
        }
        dismissCompactDirectorySheet?()
    }

    private func selectIndexSignature(_ item: HackageIndexSignature) {
        StudioHaptics.selection()
        if jumpCoordinator.pinnedIndexSignature?.id != item.id {
            jumpCoordinator.clearPinnedIndexSignature()
        }
        selectionStore.syncSelection(scope: .indexSignatures, id: item.id, emitPulse: true)
        if store.selectedIndexSignature?.id != item.id {
            store.selectedIndexSignature = item
        }
        dismissCompactDirectorySheet?()
    }

    private func selectIndexPackage(_ pkg: HackageIndexPackage) {
        StudioHaptics.selection()
        selectionStore.syncSelection(scope: .packages, id: pkg.id, emitPulse: true)
        if store.selectedIndexPackage?.id != pkg.id {
            store.selectedIndexPackage = pkg
        }
        dismissCompactDirectorySheet?()
    }

    private func toggleSidebarBookmark(key: String, displayName: String) {
        StudioHaptics.tap()
        store.toggleHackageBookmark(key)
        let nowBookmarked = store.isHackageBookmarked(key)
        selectionStore.syncBookmarks(store.bookmarkedHackageIds, emitBounce: true)
        StudioBookmarkFeedback.showHud(
            store: store,
            isBookmarked: nowBookmarked,
            addedMessage: "已把 \(displayName) 收进口袋！",
            removedMessage: "已从口袋拿出 \(displayName)"
        )
    }
}

// MARK: - Isolated Active-Mode Toolbar Leaf (Zero Hackage Body Re-Evaluation on Tab Switch)

struct HackageWebToolbarContent: ToolbarContent {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.openURL) private var openURL

    init() {}

    private var webURL: URL? {
        switch store.hackageScope {
        case .curated:
            let sig: HackageSignature? = {
                if let id = store.selectedCuratedSignatureId,
                   let direct = repository.hackageSignature(id: id) {
                    return direct
                }
                return repository.hackageSignatures.first
            }()
            return sig.flatMap { URL(string: $0.hackageUrl) }
        case .indexSignatures:
            let item = store.selectedIndexSignature ?? repository.hackageIndex.signatures.first
            return item.flatMap { URL(string: $0.hackageUrl) }
        case .packages:
            let pkg = store.selectedIndexPackage ?? repository.hackageIndex.packages.first
            return pkg.flatMap { URL(string: $0.hackageUrl) }
        }
    }

    var body: some ToolbarContent {
        if store.activeMode == .hackage, let url = webURL {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    StudioHaptics.tap()
                    openURL(url)
                } label: {
                    Label("Hackage 文档", systemImage: "safari")
                }
                .accessibilityLabel("在浏览器中打开 Hackage 文档")
            }
        }
    }
}
