import Foundation
import SwiftUI

// MARK: - Isolated Keep-Alive Scope Lists (Zero Cross-Scope & Zero Full-List Selection Invalidation)

struct HackageCuratedScopeList: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let results: [HackageSignature]
    let resultsVersion: Int
    let matchTiersById: [String: HoogleMatchTier]
    let selectedCategory: String
    let searchText: String
    let selectionStore: HackageSidebarSelectionStore
    let filterSettleToken: UInt64
    let jumpScrollToken: Int
    let jumpScrollTargetId: String?
    let onSelect: (String) -> Void
    let onToggleBookmark: (String, String) -> Void
    let onResetCategory: () -> Void
    let onSwitchToFullIndex: () -> Void

    @State private var lastScrolledJumpToken: Int = 0

    init(
        results: [HackageSignature],
        resultsVersion: Int,
        matchTiersById: [String: HoogleMatchTier],
        selectedCategory: String,
        searchText: String,
        selectionStore: HackageSidebarSelectionStore,
        filterSettleToken: UInt64,
        jumpScrollToken: Int,
        jumpScrollTargetId: String?,
        onSelect: @escaping (String) -> Void,
        onToggleBookmark: @escaping (String, String) -> Void,
        onResetCategory: @escaping () -> Void,
        onSwitchToFullIndex: @escaping () -> Void
    ) {
        self.results = results
        self.resultsVersion = resultsVersion
        self.matchTiersById = matchTiersById
        self.selectedCategory = selectedCategory
        self.searchText = searchText
        self.selectionStore = selectionStore
        self.filterSettleToken = filterSettleToken
        self.jumpScrollToken = jumpScrollToken
        self.jumpScrollTargetId = jumpScrollTargetId
        self.onSelect = onSelect
        self.onToggleBookmark = onToggleBookmark
        self.onResetCategory = onResetCategory
        self.onSwitchToFullIndex = onSwitchToFullIndex
    }

    private func curatedSubtitle(for sig: HackageSignature) -> String {
        if let complexity = sig.complexity, !complexity.isEmpty {
            let shortComplexity = HackageLabels.conciseComplexity(complexity)
            return "\(sig.module) · \(shortComplexity)"
        }
        return sig.module
    }

    private func scrollToJumpTargetIfPresent(proxy: ScrollViewProxy) {
        guard jumpScrollToken != 0,
              jumpScrollToken != lastScrolledJumpToken,
              let targetId = jumpScrollTargetId,
              results.contains(where: { $0.id == targetId }) else { return }
        lastScrolledJumpToken = jumpScrollToken
        if reduceMotion {
            proxy.scrollTo(targetId, anchor: .center)
        } else {
            withAnimation(.easeInOut(duration: 0.24)) {
                proxy.scrollTo(targetId, anchor: .center)
            }
        }
    }

    var body: some View {
        ScrollViewReader { proxy in
            List {
                if results.isEmpty {
                    Section {
                        if selectedCategory == HackageBookmarkKey.filterId {
                            HackageSidebarEmptyStateView(
                                title: "口袋里还没收藏呢",
                                message: "长按任意喜欢的签名，就能把它收进口袋～",
                                resetLabel: "先逛逛全部"
                            ) {
                                onResetCategory()
                            }
                        } else {
                            HackageSidebarEmptyStateView(
                                title: CompanionVoice.emptySearchTitle(domain: "精选签名库"),
                                message: searchText.isEmpty
                                    ? "这个分类里暂时空荡荡的，换个看看？"
                                    : CompanionVoice.emptySearchSubtitle(hint: "也可以去全量 Hoogle 索引里继续翻翻！"),
                                resetLabel: searchText.isEmpty ? "看全部" : "去全量索引找找"
                            ) {
                                if searchText.isEmpty {
                                    onResetCategory()
                                } else {
                                    onSwitchToFullIndex()
                                }
                            }
                        }
                    }
                } else {
                    Section {
                        ForEach(results) { sig in
                            HackageSidebarRow(
                                title: sig.name,
                                subtitle: curatedSubtitle(for: sig),
                                trailingText: nil,
                                matchTier: matchTiersById[sig.id] ?? .standard,
                                rowState: selectionStore.rowState(scope: .curated, id: sig.id),
                                paginationRevealRank: nil,
                                action: { onSelect(sig.id) },
                                onToggleBookmark: { onToggleBookmark(sig.id, sig.name) }
                            )
                            .id(sig.id)
                        }
                    }
                }
            }
            .studioSidebarStyle()
            .studioSidebarFilterSettle(trigger: filterSettleToken, reduceMotion: reduceMotion)
            .onAppear {
                scrollToJumpTargetIfPresent(proxy: proxy)
            }
            .onChange(of: jumpScrollToken) { _, _ in
                scrollToJumpTargetIfPresent(proxy: proxy)
            }
            .onChange(of: resultsVersion) { _, _ in
                scrollToJumpTargetIfPresent(proxy: proxy)
            }
        }
    }
}

struct HackageIndexSignaturesScopeList: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let isIndexLoaded: Bool
    let results: [HackageIndexSignature]
    let resultsVersion: Int
    let matchTiersById: [String: HoogleMatchTier]
    let totalCount: Int
    let selectedPackage: String
    let searchText: String
    let selectionStore: HackageSidebarSelectionStore
    let filterSettleToken: UInt64
    let jumpScrollToken: Int
    let jumpScrollTargetId: String?
    let paginationRevealRanks: [String: Int]
    let onSelect: (HackageIndexSignature) -> Void
    let onToggleBookmark: (String, String) -> Void
    let onLoadMore: () -> Void
    let onResetBookmarks: () -> Void
    let onResetFilters: () -> Void

    @State private var lastScrolledJumpToken: Int = 0

    init(
        isIndexLoaded: Bool,
        results: [HackageIndexSignature],
        resultsVersion: Int,
        matchTiersById: [String: HoogleMatchTier],
        totalCount: Int,
        selectedPackage: String,
        searchText: String,
        selectionStore: HackageSidebarSelectionStore,
        filterSettleToken: UInt64,
        jumpScrollToken: Int,
        jumpScrollTargetId: String?,
        paginationRevealRanks: [String: Int],
        onSelect: @escaping (HackageIndexSignature) -> Void,
        onToggleBookmark: @escaping (String, String) -> Void,
        onLoadMore: @escaping () -> Void,
        onResetBookmarks: @escaping () -> Void,
        onResetFilters: @escaping () -> Void
    ) {
        self.isIndexLoaded = isIndexLoaded
        self.results = results
        self.resultsVersion = resultsVersion
        self.matchTiersById = matchTiersById
        self.totalCount = totalCount
        self.selectedPackage = selectedPackage
        self.searchText = searchText
        self.selectionStore = selectionStore
        self.filterSettleToken = filterSettleToken
        self.jumpScrollToken = jumpScrollToken
        self.jumpScrollTargetId = jumpScrollTargetId
        self.paginationRevealRanks = paginationRevealRanks
        self.onSelect = onSelect
        self.onToggleBookmark = onToggleBookmark
        self.onLoadMore = onLoadMore
        self.onResetBookmarks = onResetBookmarks
        self.onResetFilters = onResetFilters
    }

    private func indexSignatureSubtitle(for item: HackageIndexSignature) -> String {
        if item.typeSignature.isEmpty {
            return "\(item.packageName) · \(item.moduleName)"
        }
        return "\(item.packageName) · \(item.typeSignature)"
    }

    private func shortKindTag(_ kind: String) -> String {
        switch kind.lowercased() {
        case "function": return "fn"
        case "class", "typeclass": return "class"
        case "data": return "data"
        default: return kind
        }
    }

    private func scrollToJumpTargetIfPresent(proxy: ScrollViewProxy) {
        guard jumpScrollToken != 0,
              jumpScrollToken != lastScrolledJumpToken,
              let targetId = jumpScrollTargetId,
              results.contains(where: { $0.id == targetId }) else { return }
        lastScrolledJumpToken = jumpScrollToken
        if reduceMotion {
            proxy.scrollTo(targetId, anchor: .center)
        } else {
            withAnimation(.easeInOut(duration: 0.24)) {
                proxy.scrollTo(targetId, anchor: .center)
            }
        }
    }

    var body: some View {
        ScrollViewReader { proxy in
            List {
                if !isIndexLoaded {
                    Section {
                        HackageSidebarLoadingRow(
                            message: "正在搬运全量索引…",
                            palette: palette,
                            fontScale: fontScale
                        )
                    }
                } else if results.isEmpty {
                    Section {
                        if selectedPackage == HackageBookmarkKey.filterId {
                            HackageSidebarEmptyStateView(
                                title: "口袋里还没收藏呢",
                                message: "长按全量索引里的任意签名就能顺手收藏～",
                                resetLabel: "先逛逛全部"
                            ) {
                                onResetBookmarks()
                            }
                        } else {
                            HackageSidebarEmptyStateView(
                                title: CompanionVoice.emptySearchTitle(domain: "全量 Hoogle 索引"),
                                message: CompanionVoice.emptySearchSubtitle(hint: "或者把包和种类筛选先清掉吧～"),
                                resetLabel: "清空再找"
                            ) {
                                onResetFilters()
                            }
                        }
                    }
                } else {
                    Section {
                        ForEach(results) { item in
                            HackageSidebarRow(
                                title: item.symbolName,
                                subtitle: indexSignatureSubtitle(for: item),
                                trailingText: shortKindTag(item.kind),
                                matchTier: matchTiersById[item.id] ?? .standard,
                                rowState: selectionStore.rowState(scope: .indexSignatures, id: item.id),
                                paginationRevealRank: paginationRevealRanks[item.id],
                                action: { onSelect(item) },
                                onToggleBookmark: { onToggleBookmark(item.id, item.symbolName) }
                            )
                            .id(item.id)
                        }

                        if results.count < totalCount {
                            HackageLoadMoreRow(
                                shownCount: results.count,
                                totalCount: totalCount,
                                action: onLoadMore
                            )
                        }
                    }
                }
            }
            .studioSidebarStyle()
            .studioSidebarFilterSettle(trigger: filterSettleToken, reduceMotion: reduceMotion)
            .onAppear {
                scrollToJumpTargetIfPresent(proxy: proxy)
            }
            .onChange(of: jumpScrollToken) { _, _ in
                scrollToJumpTargetIfPresent(proxy: proxy)
            }
            .onChange(of: resultsVersion) { _, _ in
                scrollToJumpTargetIfPresent(proxy: proxy)
            }
        }
    }
}

struct HackagePackagesScopeList: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let isIndexLoaded: Bool
    let results: [HackageIndexPackage]
    let totalCount: Int
    let selectedCategory: String
    let searchText: String
    let selectionStore: HackageSidebarSelectionStore
    let filterSettleToken: UInt64
    let paginationRevealRanks: [String: Int]
    let onSelect: (HackageIndexPackage) -> Void
    let onToggleBookmark: (String, String) -> Void
    let onLoadMore: () -> Void
    let onResetBookmarks: () -> Void
    let onResetFilters: () -> Void

    init(
        isIndexLoaded: Bool,
        results: [HackageIndexPackage],
        totalCount: Int,
        selectedCategory: String,
        searchText: String,
        selectionStore: HackageSidebarSelectionStore,
        filterSettleToken: UInt64,
        paginationRevealRanks: [String: Int],
        onSelect: @escaping (HackageIndexPackage) -> Void,
        onToggleBookmark: @escaping (String, String) -> Void,
        onLoadMore: @escaping () -> Void,
        onResetBookmarks: @escaping () -> Void,
        onResetFilters: @escaping () -> Void
    ) {
        self.isIndexLoaded = isIndexLoaded
        self.results = results
        self.totalCount = totalCount
        self.selectedCategory = selectedCategory
        self.searchText = searchText
        self.selectionStore = selectionStore
        self.filterSettleToken = filterSettleToken
        self.paginationRevealRanks = paginationRevealRanks
        self.onSelect = onSelect
        self.onToggleBookmark = onToggleBookmark
        self.onLoadMore = onLoadMore
        self.onResetBookmarks = onResetBookmarks
        self.onResetFilters = onResetFilters
    }

    var body: some View {
        List {
            if !isIndexLoaded {
                Section {
                    HackageSidebarLoadingRow(
                        message: "正在搬运生态包…",
                        palette: palette,
                        fontScale: fontScale
                    )
                }
            } else if results.isEmpty {
                Section {
                    if selectedCategory == HackageBookmarkKey.filterId {
                        HackageSidebarEmptyStateView(
                            title: "还没收藏生态包呢",
                            message: "长按常用依赖包就能收进随身工具箱～",
                            resetLabel: "先逛逛全部"
                        ) {
                            onResetBookmarks()
                        }
                    } else {
                        HackageSidebarEmptyStateView(
                            title: CompanionVoice.emptySearchTitle(domain: "生态包目录"),
                            message: CompanionVoice.emptySearchSubtitle(hint: "切回全部分类也许马上就冒出来啦！"),
                            resetLabel: "清空再找"
                        ) {
                            onResetFilters()
                        }
                    }
                }
            } else {
                Section {
                    ForEach(results) { pkg in
                        HackageSidebarRow(
                            title: pkg.name,
                            subtitle: pkg.synopsis.isEmpty ? pkg.category : pkg.synopsis,
                            trailingText: "v\(pkg.version)",
                            rowState: selectionStore.rowState(scope: .packages, id: pkg.id),
                            paginationRevealRank: paginationRevealRanks[pkg.id],
                            action: { onSelect(pkg) },
                            onToggleBookmark: { onToggleBookmark(pkg.id, pkg.name) }
                        )
                    }

                    if results.count < totalCount {
                        HackageLoadMoreRow(
                            shownCount: results.count,
                            totalCount: totalCount,
                            action: onLoadMore
                        )
                    }
                }
            }
        }
        .studioSidebarStyle()
        .studioSidebarFilterSettle(trigger: filterSettleToken, reduceMotion: reduceMotion)
    }
}
