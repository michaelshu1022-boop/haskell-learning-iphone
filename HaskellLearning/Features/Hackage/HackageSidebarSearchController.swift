import Foundation
import SwiftUI

// MARK: - Hackage Sidebar Default Caches, Task Keys & Off-Main-Thread Debounced Search

extension HackageSidebarView {
    private var isIndexSignatureUnfiltered: Bool {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && selectedIndexPackage == "ALL"
            && selectedIndexKind == "ALL"
            && indexSignatureVisibleLimit == Self.pageSize
    }

    private var isIndexPackageUnfiltered: Bool {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && selectedPackageCategory == "ALL"
            && indexPackageVisibleLimit == Self.pageSize
    }

    func populateDefaultIndexCachesIfNeeded() {
        guard repository.isHackageIndexLoaded else { return }

        let allSigs = repository.hackageIndex.signatures
        let allPkgs = repository.hackageIndex.packages
        let needsCacheBuild = defaultIndexSignaturesPage.isEmpty
            || defaultIndexSignaturesTotal != allSigs.count
            || defaultIndexPackagesPage.isEmpty
            || defaultIndexPackagesTotal != allPkgs.count

        let sigPage = needsCacheBuild ? Array(allSigs.prefix(Self.pageSize)) : defaultIndexSignaturesPage
        let pkgPage = needsCacheBuild ? Array(allPkgs.prefix(Self.pageSize)) : defaultIndexPackagesPage

        if needsCacheBuild {
            HackageSyntaxWarmTracker.prewarmIndexSignatureIfNeeded(sigPage.first)
        }

        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            if needsCacheBuild {
                defaultIndexSignaturesPage = sigPage
                defaultIndexSignaturesTotal = allSigs.count
                defaultIndexPackagesPage = pkgPage
                defaultIndexPackagesTotal = allPkgs.count
            }

            if indexSignatureResults.isEmpty && isIndexSignatureUnfiltered && !sigPage.isEmpty {
                indexSignatureResults = sigPage
                indexSignatureTotalCount = allSigs.count
                lastAppliedIndexSignatureKey = indexSignatureTaskKey
                lastAppliedIndexSignatureBaseKey = indexSignatureFilterBaseKey
            }

            if indexPackageResults.isEmpty && isIndexPackageUnfiltered && !pkgPage.isEmpty {
                indexPackageResults = pkgPage
                indexPackageTotalCount = allPkgs.count
                lastAppliedIndexPackageKey = indexPackageTaskKey
                lastAppliedIndexPackageBaseKey = indexPackageFilterBaseKey
            }

            // Pre-mount both background scope lists immediately once default 60 rows are cached
            // so switching 精选 ↔ 全量 ↔ 生态包 is a pure-GPU <1ms cross-fade with 0 UITableView creation!
            mountedSidebarScopes.insert(.indexSignatures)
            mountedSidebarScopes.insert(.packages)
        }
    }

    private var curatedFilterBaseKey: String {
        "\(searchText)|\(selectedCuratedCategory)"
    }

    var curatedTaskKey: String {
        let bookmarkToken = selectedCuratedCategory == HackageBookmarkKey.filterId ? store.bookmarkedHackageIds.count : 0
        return "\(curatedFilterBaseKey)|\(repository.hackageSignatures.count)|\(bookmarkToken)"
    }

    var indexSignatureFilterBaseKey: String {
        "\(searchText)|\(selectedIndexPackage)|\(selectedIndexKind)"
    }

    private var indexSignatureTaskKey: String {
        let bookmarkToken = selectedIndexPackage == HackageBookmarkKey.filterId ? store.bookmarkedHackageIds.count : 0
        return "\(indexSignatureFilterBaseKey)|\(repository.isHackageIndexLoaded)|\(indexSignatureVisibleLimit)|\(bookmarkToken)"
    }

    var indexPackageFilterBaseKey: String {
        "\(searchText)|\(selectedPackageCategory)"
    }

    private var indexPackageTaskKey: String {
        let bookmarkToken = selectedPackageCategory == HackageBookmarkKey.filterId ? store.bookmarkedHackageIds.count : 0
        return "\(indexPackageFilterBaseKey)|\(repository.isHackageIndexLoaded)|\(indexPackageVisibleLimit)|\(bookmarkToken)"
    }

    var activeSearchTaskKey: String {
        switch store.hackageScope {
        case .curated:
            return "c::\(curatedTaskKey)"
        case .indexSignatures:
            return "i::\(indexSignatureTaskKey)"
        case .packages:
            return "p::\(indexPackageTaskKey)"
        }
    }

    // MARK: - Off-Main-Thread Pre-Indexed Debounced Search (180ms Typing, <1ms Cached Default)

    func applyPendingSidebarSyncIfNeeded() {
        guard jumpCoordinator.sidebarSyncToken != lastHandledSidebarSyncToken else { return }
        let syncToken = jumpCoordinator.sidebarSyncToken
        lastHandledSidebarSyncToken = syncToken

        let syncedTrimmed = jumpCoordinator.syncedSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            searchText = jumpCoordinator.syncedSearchText
            selectedCuratedCategory = jumpCoordinator.syncedCuratedCategory
            selectedIndexPackage = jumpCoordinator.syncedIndexPackage
            selectedIndexKind = jumpCoordinator.syncedIndexKind
            selectedPackageCategory = jumpCoordinator.syncedPackageCategory
            indexSignatureVisibleLimit = Self.pageSize
            indexPackageVisibleLimit = Self.pageSize
            lastAppliedCuratedKey = ""
            lastAppliedIndexSignatureKey = ""
            lastAppliedIndexPackageKey = ""
            lastDebouncedSearchText = syncedTrimmed
            if let curatedTargetId = jumpCoordinator.syncedCuratedTargetId {
                curatedJumpScrollTargetId = curatedTargetId
                curatedJumpScrollToken = syncToken
            }
            if let indexTargetId = jumpCoordinator.syncedIndexSignatureTargetId {
                indexSignatureJumpScrollTargetId = indexTargetId
                indexSignatureJumpScrollToken = syncToken
            }
        }
        rebuildFilterOptions()
    }

    func performDebouncedSearch() async {
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let searchChanged = trimmed != lastDebouncedSearchText

        switch store.hackageScope {
        case .curated:
            let taskKey = curatedTaskKey
            guard taskKey != lastAppliedCuratedKey else { return }
            if searchChanged && !trimmed.isEmpty {
                try? await Task.sleep(nanoseconds: 180_000_000)
                guard !Task.isCancelled else { return }
            }
            refreshCuratedResults(appliedKey: taskKey, shouldAutoSync: !shouldSuppressAutoSelectionOnFilter)

        case .indexSignatures:
            let taskKey = indexSignatureTaskKey
            guard taskKey != lastAppliedIndexSignatureKey else { return }
            guard repository.isHackageIndexLoaded else { return }

            let activePinned = jumpCoordinator.pinnedIndexSignature
            let isPinnedSelected = activePinned.map { $0.id == store.selectedIndexSignature?.id } ?? false

            // O(1) instant fast path: restore pre-cached default 60 rows with 0 async hops
            if isIndexSignatureUnfiltered && !defaultIndexSignaturesPage.isEmpty {
                var page = defaultIndexSignaturesPage
                var total = defaultIndexSignaturesTotal
                if isPinnedSelected, let pinned = activePinned, !page.contains(where: { $0.id == pinned.id }) {
                    page.insert(pinned, at: 0)
                    total = max(total, page.count)
                }
                let currentId = store.selectedIndexSignature?.id
                let currentStillVisible = isPinnedSelected || (currentId.map { id in
                    page.contains(where: { $0.id == id })
                } ?? false)
                let targetItem = currentStillVisible ? nil : page.first

                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    indexSignatureResults = page
                    indexSignatureResultsVersion &+= 1
                    indexSignatureMatchTiersById = [:]
                    indexSignatureTotalCount = total
                    indexSignaturePaginationRevealRanks = [:]
                    lastAppliedIndexSignatureKey = taskKey
                    lastAppliedIndexSignatureBaseKey = indexSignatureFilterBaseKey
                    lastDebouncedSearchText = ""
                }
                if !shouldSuppressAutoSelectionOnFilter, let targetItem, store.selectedIndexSignature?.id != targetItem.id {
                    store.selectedIndexSignature = targetItem
                }
                return
            }

            let baseKey = indexSignatureFilterBaseKey
            let isPaginationOnly = baseKey == lastAppliedIndexSignatureBaseKey
            if searchChanged && !trimmed.isEmpty && !isPaginationOnly {
                try? await Task.sleep(nanoseconds: 180_000_000)
                guard !Task.isCancelled else { return }
            }

            let result: (items: [HackageIndexSignature], matchTiersById: [String: HoogleMatchTier], totalCount: Int)
            if selectedIndexPackage == HackageBookmarkKey.filterId {
                let bookmarks = store.bookmarkedHackageIds
                let limit = indexSignatureVisibleLimit
                let allHits = await repository.searchIndexSignaturesWithTiersAsync(
                    query: searchText,
                    package: "ALL",
                    kind: selectedIndexKind,
                    limit: max(repository.hackageIndex.signatures.count, 1)
                )
                guard !Task.isCancelled else { return }
                var matches: [HackageIndexSignature] = []
                var tiers: [String: HoogleMatchTier] = [:]
                var total = 0
                for sig in allHits.items {
                    guard bookmarks.contains(HackageBookmarkKey.indexSignature(sig.id)) else { continue }
                    total += 1
                    if matches.count < limit {
                        matches.append(sig)
                        if let tier = allHits.matchTiersById[sig.id] {
                            tiers[sig.id] = tier
                        }
                    }
                }
                result = (matches, tiers, total)
            } else {
                result = await repository.searchIndexSignaturesWithTiersAsync(
                    query: searchText,
                    package: selectedIndexPackage,
                    kind: selectedIndexKind,
                    limit: indexSignatureVisibleLimit
                )
            }
            guard !Task.isCancelled else { return }

            var finalItems = result.items
            var finalTotalCount = result.totalCount
            let latestPinned = jumpCoordinator.pinnedIndexSignature
            let keepPinnedSelected = latestPinned.map { $0.id == store.selectedIndexSignature?.id } ?? false

            // If a direct-jumped signature ever falls beyond the 60-row page, pin it at index 0
            // so the sidebar row stays visible, highlighted, and 100% synchronized with the detail pane.
            if keepPinnedSelected, let pinned = latestPinned, !finalItems.contains(where: { $0.id == pinned.id }) {
                finalItems.insert(pinned, at: 0)
                finalTotalCount = max(finalTotalCount, finalItems.count)
            }

            let targetItem: HackageIndexSignature? = {
                guard !finalItems.isEmpty else { return nil }
                if keepPinnedSelected { return nil }
                let currentId = store.selectedIndexSignature?.id
                let currentStillVisible = currentId.map { id in
                    finalItems.contains(where: { $0.id == id })
                } ?? false
                guard !currentStillVisible else { return nil }
                return trimmed.isEmpty
                    ? finalItems.first
                    : HackageJumpCoordinator.bestIndexSignatureMatch(for: trimmed, in: finalItems)
            }()

            let previousSignatureCount = indexSignatureResults.count
            let nextSignatureRevealRanks: [String: Int] = {
                guard isPaginationOnly, finalItems.count > previousSignatureCount else { return [:] }
                let addedCount = min(16, finalItems.count - previousSignatureCount)
                var ranks: [String: Int] = [:]
                ranks.reserveCapacity(addedCount)
                for offset in 0..<addedCount {
                    ranks[finalItems[previousSignatureCount + offset].id] = offset
                }
                return ranks
            }()

            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                indexSignatureResults = finalItems
                indexSignatureResultsVersion &+= 1
                indexSignatureMatchTiersById = result.matchTiersById
                indexSignatureTotalCount = finalTotalCount
                indexSignaturePaginationRevealRanks = nextSignatureRevealRanks
                lastAppliedIndexSignatureKey = taskKey
                lastAppliedIndexSignatureBaseKey = baseKey
                lastDebouncedSearchText = trimmed
            }
            if !shouldSuppressAutoSelectionOnFilter, let targetItem, store.selectedIndexSignature?.id != targetItem.id {
                store.selectedIndexSignature = targetItem
            }

        case .packages:
            let taskKey = indexPackageTaskKey
            guard taskKey != lastAppliedIndexPackageKey else { return }
            guard repository.isHackageIndexLoaded else { return }

            // O(1) instant fast path: restore pre-cached default 60 packages with 0 async hops
            if isIndexPackageUnfiltered && !defaultIndexPackagesPage.isEmpty {
                let page = defaultIndexPackagesPage
                let total = defaultIndexPackagesTotal
                let currentId = store.selectedIndexPackage?.id
                let currentStillVisible = currentId.map { id in
                    page.contains(where: { $0.id == id })
                } ?? false
                let targetPkg = currentStillVisible ? nil : page.first

                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    indexPackageResults = page
                    indexPackageTotalCount = total
                    indexPackagePaginationRevealRanks = [:]
                    lastAppliedIndexPackageKey = taskKey
                    lastAppliedIndexPackageBaseKey = indexPackageFilterBaseKey
                    lastDebouncedSearchText = ""
                }
                if !shouldSuppressAutoSelectionOnFilter, let targetPkg, store.selectedIndexPackage?.id != targetPkg.id {
                    store.selectedIndexPackage = targetPkg
                }
                return
            }

            let baseKey = indexPackageFilterBaseKey
            let isPaginationOnly = baseKey == lastAppliedIndexPackageBaseKey
            if searchChanged && !trimmed.isEmpty && !isPaginationOnly {
                try? await Task.sleep(nanoseconds: 180_000_000)
                guard !Task.isCancelled else { return }
            }

            let result: (items: [HackageIndexPackage], totalCount: Int)
            if selectedPackageCategory == HackageBookmarkKey.filterId {
                let bookmarks = store.bookmarkedHackageIds
                let allPackages = repository.hackageIndex.packages
                let queryLower = trimmed.lowercased()
                let limit = indexPackageVisibleLimit
                result = await Task.detached(priority: .userInitiated) {
                    var matches: [HackageIndexPackage] = []
                    var total = 0
                    for pkg in allPackages {
                        guard bookmarks.contains(HackageBookmarkKey.package(pkg.id)) else { continue }
                        if !queryLower.isEmpty {
                            let hay = "\(pkg.name) \(pkg.synopsis) \(pkg.category)".lowercased()
                            if !hay.contains(queryLower) { continue }
                        }
                        total += 1
                        if matches.count < limit {
                            matches.append(pkg)
                        }
                    }
                    return (matches, total)
                }.value
            } else {
                result = await repository.searchIndexPackagesAsync(
                    query: searchText,
                    category: selectedPackageCategory,
                    limit: indexPackageVisibleLimit
                )
            }
            guard !Task.isCancelled else { return }

            let targetPkg: HackageIndexPackage? = {
                guard !result.items.isEmpty else { return nil }
                let currentId = store.selectedIndexPackage?.id
                let currentStillVisible = currentId.map { id in
                    result.items.contains(where: { $0.id == id })
                } ?? false
                guard !currentStillVisible else { return nil }
                return trimmed.isEmpty
                    ? result.items.first
                    : HackageJumpCoordinator.bestPackageMatch(for: trimmed, in: result.items)
            }()

            let previousPackageCount = indexPackageResults.count
            let nextPackageRevealRanks: [String: Int] = {
                guard isPaginationOnly, result.items.count > previousPackageCount else { return [:] }
                let addedCount = min(16, result.items.count - previousPackageCount)
                var ranks: [String: Int] = [:]
                ranks.reserveCapacity(addedCount)
                for offset in 0..<addedCount {
                    ranks[result.items[previousPackageCount + offset].id] = offset
                }
                return ranks
            }()

            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                indexPackageResults = result.items
                indexPackageTotalCount = result.totalCount
                indexPackagePaginationRevealRanks = nextPackageRevealRanks
                lastAppliedIndexPackageKey = taskKey
                lastAppliedIndexPackageBaseKey = baseKey
                lastDebouncedSearchText = trimmed
            }
            if !shouldSuppressAutoSelectionOnFilter, let targetPkg, store.selectedIndexPackage?.id != targetPkg.id {
                store.selectedIndexPackage = targetPkg
            }
        }
    }

    func refreshCuratedResults(appliedKey: String, shouldAutoSync: Bool) {
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered: [HackageSignature]
        let matchTiers: [String: HoogleMatchTier]
        if selectedCuratedCategory == HackageBookmarkKey.filterId {
            let baseResult = repository.searchCuratedSignaturesWithTiers(query: searchText, category: "ALL")
            filtered = baseResult.items.filter { store.isHackageBookmarked(HackageBookmarkKey.curated($0.id)) }
            matchTiers = baseResult.matchTiersById
        } else {
            let result = repository.searchCuratedSignaturesWithTiers(
                query: searchText,
                category: selectedCuratedCategory
            )
            filtered = result.items
            matchTiers = result.matchTiersById
        }

        let targetId: String? = {
            guard shouldAutoSync && !shouldSuppressAutoSelectionOnFilter, !filtered.isEmpty else { return nil }
            let currentId = store.selectedCuratedSignatureId
            let currentStillVisible = currentId.map { id in
                filtered.contains(where: { $0.id == id })
            } ?? false
            guard !currentStillVisible else { return nil }
            return trimmed.isEmpty
                ? filtered.first?.id
                : HackageJumpCoordinator.bestCuratedMatch(for: trimmed, in: filtered)?.id
        }()

        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            curatedResults = filtered
            curatedResultsVersion &+= 1
            curatedMatchTiersById = matchTiers
            lastAppliedCuratedKey = appliedKey
            lastDebouncedSearchText = trimmed
        }
        if !shouldSuppressAutoSelectionOnFilter, let targetId, store.selectedCuratedSignatureId != targetId {
            store.selectedCuratedSignatureId = targetId
        }
    }
}
