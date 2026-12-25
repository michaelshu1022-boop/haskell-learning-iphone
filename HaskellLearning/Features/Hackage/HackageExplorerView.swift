import Observation
import SwiftUI
import UIKit

// MARK: - Namespaced Hackage Bookmark Keys & Cross-Column Jump Coordinator

private enum HackageBookmarkKey {
    static let filterId = "__BOOKMARKED__"

    static func curated(_ id: String) -> String { "curated::\(id)" }
    static func indexSignature(_ id: String) -> String { "index::\(id)" }
    static func package(_ id: String) -> String { "pkg::\(id)" }

    static func count(in bookmarks: Set<String>, for scope: HackageBrowseScope) -> Int {
        let prefix: String
        switch scope {
        case .curated: prefix = "curated::"
        case .indexSignatures: prefix = "index::"
        case .packages: prefix = "pkg::"
        }
        var total = 0
        for key in bookmarks where key.hasPrefix(prefix) {
            total += 1
        }
        return total
    }
}

/// Shared `@MainActor` coordinator unifying incoming Hackage cross-links and Detail actions
/// across BOTH Regular Split View (Sidebar + Detail mounted) and Compact width (Detail-only
/// Slide Over / 1/3 Split View where `HackageSidebarView` is not mounted).
@MainActor
@Observable
private final class HackageJumpCoordinator {
    static let shared = HackageJumpCoordinator()

    @ObservationIgnored private var lastConsumedNonce: Int = 0
    @ObservationIgnored private var activeTask: Task<Void, Never>?
    @ObservationIgnored var pinnedIndexSignature: HackageIndexSignature?

    var sidebarSyncToken: Int = 0
    var syncedSearchText: String = ""
    var syncedCuratedCategory: String = "ALL"
    var syncedIndexPackage: String = "ALL"
    var syncedIndexKind: String = "ALL"
    var syncedPackageCategory: String = "ALL"
    var syncedCuratedTargetId: String?
    var syncedIndexSignatureTargetId: String?

    private init() {}

    func clearPinnedIndexSignature() {
        pinnedIndexSignature = nil
    }

    private static func strippedOuterParens(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count >= 2 && trimmed.first == "(" && trimmed.last == ")" {
            let inner = String(trimmed.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
            if !inner.isEmpty && !inner.contains(" ") {
                return inner
            }
        }
        return trimmed
    }

    private static func parsedCuratedSymbolTokens(from name: String) -> [String] {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        var tokens: [String] = [trimmed]
        let unwrapped = strippedOuterParens(trimmed)
        if unwrapped != trimmed {
            tokens.append(unwrapped)
        }
        let separators = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "(),/"))
        for piece in trimmed.components(separatedBy: separators) {
            let clean = piece.trimmingCharacters(in: .whitespacesAndNewlines)
            if !clean.isEmpty {
                tokens.append(clean)
            }
        }
        return tokens
    }

    private static func sharesLeadingCaseClass(_ lhs: String, _ rhs: String) -> Bool {
        guard let a = lhs.first, let b = rhs.first else { return false }
        if a.isLetter && b.isLetter {
            return a.isUppercase == b.isUppercase
        }
        return !a.isLetter && !b.isLetter
    }

    /// Strict curated jump matcher for incoming `jumpToHackage(query:)` calls:
    /// matches ONLY curated `id`, `name`, or parsed symbol tokens (NEVER incidental substrings
    /// inside `signature` or `summary` such as `"take"` inside `takeExtension`).
    static func bestExactCuratedMatch(for query: String, in items: [HackageSignature]) -> HackageSignature? {
        guard !items.isEmpty else { return nil }
        let qRaw = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !qRaw.isEmpty else { return nil }
        let qStripped = strippedOuterParens(qRaw)
        let qLower = qStripped.lowercased()

        // 1. Exact ID match
        if let idMatch = items.first(where: { $0.id.lowercased() == qLower }) {
            return idMatch
        }
        // 2. Case-sensitive exact name or stripped outer parens
        if let exactName = items.first(where: { sig in
            let trimmed = sig.name.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed == qRaw || strippedOuterParens(trimmed) == qStripped
        }) {
            return exactName
        }
        // 3. Case-sensitive exact parsed symbol token
        if let exactToken = items.first(where: { sig in
            parsedCuratedSymbolTokens(from: sig.name).contains(where: { $0 == qRaw || $0 == qStripped })
        }) {
            return exactToken
        }
        // 4. Case-insensitive exact parsed symbol token ONLY when leading character shares case class
        if let ciToken = items.first(where: { sig in
            parsedCuratedSymbolTokens(from: sig.name).contains(where: { token in
                let tokStripped = strippedOuterParens(token)
                return tokStripped.lowercased() == qLower && sharesLeadingCaseClass(tokStripped, qStripped)
            })
        }) {
            return ciToken
        }
        return nil
    }

    static func bestCuratedMatch(for query: String, in items: [HackageSignature]) -> HackageSignature? {
        guard !items.isEmpty else { return nil }
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return items.first }
        if let exact = bestExactCuratedMatch(for: query, in: items) {
            return exact
        }
        if let prefixed = items.first(where: { $0.name.lowercased().hasPrefix(q) }) {
            return prefixed
        }
        return items.first
    }

    static func bestIndexSignatureMatch(for query: String, in items: [HackageIndexSignature]) -> HackageIndexSignature? {
        guard !items.isEmpty else { return nil }
        let qRaw = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !qRaw.isEmpty else { return items.first }
        let qStripped = strippedOuterParens(qRaw)
        let qLower = qStripped.lowercased()

        func isExactCaseSensitive(_ sig: HackageIndexSignature) -> Bool {
            sig.symbolName == qRaw || strippedOuterParens(sig.symbolName) == qStripped
        }

        func isExactCaseInsensitive(_ sig: HackageIndexSignature) -> Bool {
            strippedOuterParens(sig.symbolName).lowercased() == qLower
        }

        func isPrefix(_ sig: HackageIndexSignature) -> Bool {
            let lower = strippedOuterParens(sig.symbolName).lowercased()
            return lower.hasPrefix(qLower)
        }

        // Case-sensitive exact: Prelude > base > any
        if let hit = items.first(where: { isExactCaseSensitive($0) && $0.moduleName == "Prelude" }) {
            return hit
        }
        if let hit = items.first(where: { isExactCaseSensitive($0) && $0.packageName == "base" }) {
            return hit
        }
        if let hit = items.first(where: { isExactCaseSensitive($0) }) {
            return hit
        }

        // Case-insensitive exact: Prelude > base > any
        if let hit = items.first(where: { isExactCaseInsensitive($0) && $0.moduleName == "Prelude" }) {
            return hit
        }
        if let hit = items.first(where: { isExactCaseInsensitive($0) && $0.packageName == "base" }) {
            return hit
        }
        if let hit = items.first(where: { isExactCaseInsensitive($0) }) {
            return hit
        }

        // Prefix: Prelude > base > any
        if let hit = items.first(where: { isPrefix($0) && $0.moduleName == "Prelude" }) {
            return hit
        }
        if let hit = items.first(where: { isPrefix($0) && $0.packageName == "base" }) {
            return hit
        }
        if let hit = items.first(where: { isPrefix($0) }) {
            return hit
        }
        return items.first
    }

    static func bestPackageMatch(for query: String, in items: [HackageIndexPackage]) -> HackageIndexPackage? {
        guard !items.isEmpty else { return nil }
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return items.first }
        if let exact = items.first(where: { $0.name.lowercased() == q }) {
            return exact
        }
        if let prefixed = items.first(where: { $0.name.lowercased().hasPrefix(q) }) {
            return prefixed
        }
        return items.first
    }

    private func publishSidebarSync(
        searchText: String,
        curatedCategory: String = "ALL",
        indexPackage: String = "ALL",
        indexKind: String = "ALL",
        packageCategory: String = "ALL",
        curatedTargetId: String? = nil,
        indexSignatureTargetId: String? = nil
    ) {
        syncedSearchText = searchText
        syncedCuratedCategory = curatedCategory
        syncedIndexPackage = indexPackage
        syncedIndexKind = indexKind
        syncedPackageCategory = packageCategory
        syncedCuratedTargetId = curatedTargetId
        syncedIndexSignatureTargetId = indexSignatureTargetId
        sidebarSyncToken &+= 1
    }

    func consumeIfNeeded(store: AppStateStore, repository: CurriculumRepository) {
        let directSig = store.pendingDirectIndexSignature
        let incoming = store.hackageSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let nonceChanged = store.hackageJumpNonce != lastConsumedNonce
        guard directSig != nil || nonceChanged || !incoming.isEmpty else { return }

        lastConsumedNonce = store.hackageJumpNonce

        // 1. Direct index signature jump (e.g. Reader inspector -> `Prelude.take`):
        //    always handled FIRST so curated substring matches or unranked pagination can never hijack it.
        if let directSig {
            store.pendingDirectIndexSignature = nil
            store.clearHackageSearchQuery()
            activeTask?.cancel()

            pinnedIndexSignature = directSig
            store.hackageScope = .indexSignatures
            store.selectedIndexSignature = directSig
            publishSidebarSync(
                searchText: directSig.symbolName,
                indexPackage: "ALL",
                indexKind: "ALL",
                indexSignatureTargetId: directSig.id
            )

            // Cold-mount guard: if `hackage_index.json` is still decoding, await load and re-assert pin & sync.
            if !repository.isHackageIndexLoaded {
                activeTask = Task { @MainActor [weak self] in
                    guard let self else { return }
                    await repository.loadHackageIndexIfNeeded()
                    guard !Task.isCancelled, self.pinnedIndexSignature?.id == directSig.id else { return }
                    store.hackageScope = .indexSignatures
                    store.selectedIndexSignature = directSig
                    self.publishSidebarSync(
                        searchText: directSig.symbolName,
                        indexPackage: "ALL",
                        indexKind: "ALL",
                        indexSignatureTargetId: directSig.id
                    )
                }
            }
            return
        }

        let requestedScope = store.hackageScope
        store.clearHackageSearchQuery()
        pinnedIndexSignature = nil
        activeTask?.cancel()

        // 2. Direct curated ID jump (e.g. `store.jumpToHackageCurated(id:)` from Reader):
        //    clear any stale sidebar filter so the selected signature is visible, highlighted, and scrolled into view.
        if incoming.isEmpty {
            if requestedScope == .curated {
                publishSidebarSync(
                    searchText: "",
                    curatedTargetId: store.selectedCuratedSignatureId
                )
            }
            return
        }

        // 3. Special package filter prefix `pkg:<name>` from Detail views
        if incoming.hasPrefix("pkg:") {
            let pkgName = String(incoming.dropFirst(4)).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !pkgName.isEmpty else { return }
            activeTask = Task { @MainActor [weak self] in
                guard let self else { return }
                if !repository.isHackageIndexLoaded {
                    await repository.loadHackageIndexIfNeeded()
                }
                guard !Task.isCancelled else { return }

                let pkgResult = await repository.searchIndexSignaturesAsync(
                    query: "",
                    package: pkgName,
                    kind: "ALL",
                    limit: 60
                )
                guard !Task.isCancelled else { return }

                if let first = pkgResult.items.first {
                    store.hackageScope = .indexSignatures
                    store.selectedIndexSignature = first
                    publishSidebarSync(
                        searchText: "",
                        indexPackage: pkgName,
                        indexSignatureTargetId: first.id
                    )
                    return
                }

                // Non-core package: fall back to searching the package name across all indexed signatures
                let fallback = await repository.searchIndexSignaturesAsync(
                    query: pkgName,
                    package: "ALL",
                    kind: "ALL",
                    limit: 60
                )
                guard !Task.isCancelled else { return }
                store.hackageScope = .indexSignatures
                let best = Self.bestIndexSignatureMatch(for: pkgName, in: fallback.items)
                if let best {
                    store.selectedIndexSignature = best
                }
                if !fallback.items.isEmpty {
                    publishSidebarSync(searchText: pkgName, indexSignatureTargetId: best?.id)
                } else {
                    publishSidebarSync(searchText: "", indexPackage: pkgName)
                }
            }
            return
        }

        // 4. Synchronous fast path when `.curated` matches an exact curated ID, name, or parsed symbol token
        if requestedScope == .curated,
           let bestCurated = Self.bestExactCuratedMatch(for: incoming, in: repository.hackageSignatures) {
            store.hackageScope = .curated
            store.selectedCuratedSignatureId = bestCurated.id
            let curatedSearchHits = repository.searchCuratedSignatures(query: incoming, category: "ALL")
            let syncQuery = curatedSearchHits.contains(where: { $0.id == bestCurated.id }) ? incoming : ""
            publishSidebarSync(searchText: syncQuery, curatedTargetId: bestCurated.id)
            return
        }

        // 5. Async resolution for `.indexSignatures`, `.packages`, or `.curated` misses (e.g. `take`, `drop`, `Profunctor`)
        activeTask = Task { @MainActor [weak self] in
            guard let self else { return }

            if requestedScope == .curated && repository.hackageSignatures.isEmpty {
                await repository.ensureCoreSecondaryLoaded()
                guard !Task.isCancelled else { return }
                if let bestCurated = Self.bestExactCuratedMatch(for: incoming, in: repository.hackageSignatures) {
                    store.hackageScope = .curated
                    store.selectedCuratedSignatureId = bestCurated.id
                    let curatedSearchHits = repository.searchCuratedSignatures(query: incoming, category: "ALL")
                    let syncQuery = curatedSearchHits.contains(where: { $0.id == bestCurated.id }) ? incoming : ""
                    publishSidebarSync(searchText: syncQuery, curatedTargetId: bestCurated.id)
                    return
                }
            }

            if !repository.isHackageIndexLoaded {
                await repository.loadHackageIndexIfNeeded()
            }
            guard !Task.isCancelled else { return }

            if requestedScope == .packages {
                let pkgResult = await repository.searchIndexPackagesAsync(
                    query: incoming,
                    category: "ALL",
                    limit: 60
                )
                guard !Task.isCancelled else { return }
                store.hackageScope = .packages
                if let best = Self.bestPackageMatch(for: incoming, in: pkgResult.items) {
                    store.selectedIndexPackage = best
                }
                publishSidebarSync(searchText: incoming)
                return
            }

            // Try full Hoogle signature index first
            let idxResult = await repository.searchIndexSignaturesAsync(
                query: incoming,
                package: "ALL",
                kind: "ALL",
                limit: 60
            )
            guard !Task.isCancelled else { return }

            if let bestSig = Self.bestIndexSignatureMatch(for: incoming, in: idxResult.items) {
                pinnedIndexSignature = bestSig
                store.hackageScope = .indexSignatures
                store.selectedIndexSignature = bestSig
                publishSidebarSync(searchText: incoming, indexSignatureTargetId: bestSig.id)
                return
            }

            // Automatic fallback to `.packages` when `.indexSignatures` has 0 hits (e.g. `Profunctor` -> `profunctors`)
            let pkgFallback = await repository.searchIndexPackagesAsync(
                query: incoming,
                category: "ALL",
                limit: 60
            )
            guard !Task.isCancelled else { return }

            if let bestPkg = Self.bestPackageMatch(for: incoming, in: pkgFallback.items) {
                store.hackageScope = .packages
                store.selectedIndexPackage = bestPkg
                publishSidebarSync(searchText: incoming)
                return
            }

            // No matches in any scope: land cleanly on `.indexSignatures` with query visible
            store.hackageScope = .indexSignatures
            publishSidebarSync(searchText: incoming)
        }
    }
}

// MARK: - Per-Row @Observable Selection & Bookmark Isolation (120fps O(1) Invalidation)

/// Narrowly-scoped per-row `@Observable` leaf box for Hackage sidebar rows.
/// Tapping row B while row A is selected mutates ONLY 2 leaf boxes out of 60–1,500 rows,
/// guaranteeing O(1) SwiftUI invalidation and locked 120fps scrolling/selection.
@MainActor
@Observable
private final class HackageSidebarRowState {
    var isSelected: Bool
    var isBookmarked: Bool
    /// Incremented strictly on live interactive selection (`false -> true`) so the one-shot
    /// concentric architectural pulse fires on tap without re-triggering on cell reuse.
    var selectionPulseToken: Int = 0
    /// Incremented strictly on live bookmark addition (`false -> true`) so the bookmark glyph
    /// plays its crisp micro-bounce spring without bouncing during scroll reuse.
    var bookmarkBounceToken: Int = 0

    init(isSelected: Bool = false, isBookmarked: Bool = false) {
        self.isSelected = isSelected
        self.isBookmarked = isBookmarked
    }
}

/// Non-observable Hackage sidebar selection & bookmark coordinator.
/// Never triggers `HackageSidebarView.body` or scope `List` re-evaluation on row tap or bookmark toggle;
/// pushes O(1) delta updates strictly to affected `HackageSidebarRowState` leaf boxes.
@MainActor
private final class HackageSidebarSelectionStore {
    private var rowStates: [String: HackageSidebarRowState] = [:]
    private var selectedKeyByScope: [HackageBrowseScope: String] = [:]
    private var syncedBookmarks: Set<String> = []
    private var hasHydratedBookmarks: Bool = false

    static func namespacedKey(scope: HackageBrowseScope, id: String) -> String {
        switch scope {
        case .curated:
            return HackageBookmarkKey.curated(id)
        case .indexSignatures:
            return HackageBookmarkKey.indexSignature(id)
        case .packages:
            return HackageBookmarkKey.package(id)
        }
    }

    func rowState(scope: HackageBrowseScope, id: String) -> HackageSidebarRowState {
        let key = Self.namespacedKey(scope: scope, id: id)
        if let existing = rowStates[key] {
            return existing
        }
        let created = HackageSidebarRowState(
            isSelected: selectedKeyByScope[scope] == key,
            isBookmarked: syncedBookmarks.contains(key)
        )
        rowStates[key] = created
        return created
    }

    func syncSelection(scope: HackageBrowseScope, id: String?, emitPulse: Bool) {
        let nextKey = id.map { Self.namespacedKey(scope: scope, id: $0) }
        let prevKey = selectedKeyByScope[scope]

        if prevKey == nextKey {
            if let nextKey, let box = rowStates[nextKey], !box.isSelected {
                if !emitPulse {
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        box.isSelected = true
                    }
                } else {
                    box.isSelected = true
                }
            }
            return
        }

        selectedKeyByScope[scope] = nextKey

        let applyDelta = {
            if let prevKey, let prevBox = self.rowStates[prevKey], prevBox.isSelected {
                prevBox.isSelected = false
            }
            if let nextKey, let nextBox = self.rowStates[nextKey] {
                if !nextBox.isSelected {
                    nextBox.isSelected = true
                }
                if emitPulse {
                    nextBox.selectionPulseToken &+= 1
                }
            }
        }

        if emitPulse {
            applyDelta()
        } else {
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                applyDelta()
            }
        }
    }

    func syncBookmarks(_ nextBookmarks: Set<String>, emitBounce: Bool) {
        if !hasHydratedBookmarks {
            syncedBookmarks = nextBookmarks
            hasHydratedBookmarks = true
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                for (key, box) in rowStates {
                    let bookmarked = nextBookmarks.contains(key)
                    if box.isBookmarked != bookmarked {
                        box.isBookmarked = bookmarked
                    }
                }
            }
            return
        }

        let delta = syncedBookmarks.symmetricDifference(nextBookmarks)
        guard !delta.isEmpty else { return }
        syncedBookmarks = nextBookmarks

        for key in delta {
            guard let box = rowStates[key] else { continue }
            let nowBookmarked = nextBookmarks.contains(key)
            if box.isBookmarked != nowBookmarked {
                box.isBookmarked = nowBookmarked
            }
            if emitBounce && nowBookmarked {
                box.bookmarkBounceToken &+= 1
            }
        }
    }
}

/// Zero-layout bridge observing `AppStateStore` Hackage selections & bookmarks so
/// `HackageSidebarView.body` and its 3 keep-alive `List`s NEVER invalidate on row tap.
private struct HackageSidebarSelectionBridge: View {
    @Environment(AppStateStore.self) private var store

    let selectionStore: HackageSidebarSelectionStore
    let defaultCuratedId: String?
    let defaultIndexSignatureId: String?
    let defaultIndexPackageId: String?

    var body: some View {
        let resolvedCuratedId = store.selectedCuratedSignatureId ?? defaultCuratedId
        let resolvedIndexSignatureId = store.selectedIndexSignature?.id ?? defaultIndexSignatureId
        let resolvedIndexPackageId = store.selectedIndexPackage?.id ?? defaultIndexPackageId
        let bookmarks = store.bookmarkedHackageIds

        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                selectionStore.syncBookmarks(bookmarks, emitBounce: false)
                selectionStore.syncSelection(scope: .curated, id: resolvedCuratedId, emitPulse: false)
                selectionStore.syncSelection(scope: .indexSignatures, id: resolvedIndexSignatureId, emitPulse: false)
                selectionStore.syncSelection(scope: .packages, id: resolvedIndexPackageId, emitPulse: false)
            }
            .onChange(of: resolvedCuratedId) { _, nextId in
                selectionStore.syncSelection(scope: .curated, id: nextId, emitPulse: true)
            }
            .onChange(of: resolvedIndexSignatureId) { _, nextId in
                selectionStore.syncSelection(scope: .indexSignatures, id: nextId, emitPulse: true)
            }
            .onChange(of: resolvedIndexPackageId) { _, nextId in
                selectionStore.syncSelection(scope: .packages, id: nextId, emitPulse: true)
            }
            .onChange(of: bookmarks) { _, nextBookmarks in
                selectionStore.syncBookmarks(nextBookmarks, emitBounce: true)
            }
    }
}

// MARK: - Hackage Sidebar View (120fps Keep-Alive Scope Lists + Per-Row Selection Isolation)

public struct HackageSidebarView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.isCompactSidebarSheet) private var isCompactSidebarSheet
    @Environment(\.dismissCompactDirectorySheet) private var dismissCompactDirectorySheet

    @State private var jumpCoordinator = HackageJumpCoordinator.shared
    @State private var selectionStore = HackageSidebarSelectionStore()
    @State private var lastHandledSidebarSyncToken: Int = 0
    @State private var mountedSidebarScopes: Set<HackageBrowseScope> = [.curated]

    // Local search & filter state (keeps keystrokes from invalidating the root store)
    @State private var searchText: String = ""
    @State private var selectedCuratedCategory: String = "ALL"
    @State private var selectedIndexPackage: String = "ALL"
    @State private var selectedIndexKind: String = "ALL"
    @State private var selectedPackageCategory: String = "ALL"
    @State private var indexSignatureVisibleLimit: Int = 60
    @State private var indexPackageVisibleLimit: Int = 60

    // One-shot GPU filter-settle tokens, jump-scroll requests & incremental `+60` pagination entrance ranks
    @State private var curatedFilterSettleToken: UInt64 = 0
    @State private var indexSignatureFilterSettleToken: UInt64 = 0
    @State private var indexPackageFilterSettleToken: UInt64 = 0
    @State private var curatedJumpScrollToken: Int = 0
    @State private var curatedJumpScrollTargetId: String? = nil
    @State private var curatedResultsVersion: Int = 0
    @State private var indexSignatureJumpScrollToken: Int = 0
    @State private var indexSignatureJumpScrollTargetId: String? = nil
    @State private var indexSignatureResultsVersion: Int = 0
    @State private var indexSignaturePaginationRevealRanks: [String: Int] = [:]
    @State private var indexPackagePaginationRevealRanks: [String: Int] = [:]

    // Pre-cached default unfiltered first-60 pages populated immediately upon `isHackageIndexLoaded`
    @State private var defaultIndexSignaturesPage: [HackageIndexSignature] = []
    @State private var defaultIndexSignaturesTotal: Int = 0
    @State private var defaultIndexPackagesPage: [HackageIndexPackage] = []
    @State private var defaultIndexPackagesTotal: Int = 0

    // Per-scope cached results & filter keys (zero cross-scope clobbering or redundant async hops)
    @State private var curatedResults: [HackageSignature] = []
    @State private var curatedMatchTiersById: [String: HoogleMatchTier] = [:]
    @State private var indexSignatureResults: [HackageIndexSignature] = []
    @State private var indexSignatureMatchTiersById: [String: HoogleMatchTier] = [:]
    @State private var indexSignatureTotalCount: Int = 0
    @State private var indexPackageResults: [HackageIndexPackage] = []
    @State private var indexPackageTotalCount: Int = 0
    @State private var lastAppliedCuratedKey: String = ""
    @State private var lastAppliedIndexSignatureKey: String = ""
    @State private var lastAppliedIndexSignatureBaseKey: String = ""
    @State private var lastAppliedIndexPackageKey: String = ""
    @State private var lastAppliedIndexPackageBaseKey: String = ""
    @State private var lastDebouncedSearchText: String = ""

    @State private var cachedCuratedCategoryOptions: [StudioSidebarFilterOption] = [
        StudioSidebarFilterOption(id: "ALL", title: "全部")
    ]
    @State private var cachedCorePackageOptions: [StudioSidebarFilterOption] = [
        StudioSidebarFilterOption(id: "ALL", title: "全部包")
    ]
    @State private var cachedPackageCategoryOptions: [StudioSidebarFilterOption] = [
        StudioSidebarFilterOption(id: "ALL", title: "全部分类")
    ]

    private static let pageSize = 60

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

    private func populateDefaultIndexCachesIfNeeded() {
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

    private func rebuildFilterOptions() {
        let curatedBookmarkCount = HackageBookmarkKey.count(in: store.bookmarkedHackageIds, for: .curated)
        let indexBookmarkCount = HackageBookmarkKey.count(in: store.bookmarkedHackageIds, for: .indexSignatures)
        let pkgBookmarkCount = HackageBookmarkKey.count(in: store.bookmarkedHackageIds, for: .packages)

        var curatedOpts: [StudioSidebarFilterOption] = [
            StudioSidebarFilterOption(id: "ALL", title: "全部"),
            StudioSidebarFilterOption(
                id: HackageBookmarkKey.filterId,
                title: "已收藏",
                count: curatedBookmarkCount > 0 ? curatedBookmarkCount : nil,
                systemImage: "bookmark.fill"
            )
        ]
        for category in repository.hackageCuratedCategories {
            curatedOpts.append(
                StudioSidebarFilterOption(id: category, title: HackageLabels.curatedCategory(category))
            )
        }

        let fromDataset = repository.hackageIndex.corePackages.map(\.name)
        let names = fromDataset.isEmpty
            ? ["base", "containers", "text", "bytestring", "mtl", "transformers", "vector", "aeson"]
            : Array(fromDataset.prefix(12))

        var coreOpts: [StudioSidebarFilterOption] = [
            StudioSidebarFilterOption(id: "ALL", title: "全部包"),
            StudioSidebarFilterOption(
                id: HackageBookmarkKey.filterId,
                title: "已收藏",
                count: indexBookmarkCount > 0 ? indexBookmarkCount : nil,
                systemImage: "bookmark.fill"
            )
        ]
        for name in names {
            coreOpts.append(StudioSidebarFilterOption(id: name, title: name))
        }
        if selectedIndexPackage != "ALL",
           selectedIndexPackage != HackageBookmarkKey.filterId,
           !coreOpts.contains(where: { $0.id == selectedIndexPackage }) {
            coreOpts.insert(
                StudioSidebarFilterOption(id: selectedIndexPackage, title: selectedIndexPackage),
                at: 2
            )
        }

        var pkgCatOpts: [StudioSidebarFilterOption] = [
            StudioSidebarFilterOption(id: "ALL", title: "全部分类"),
            StudioSidebarFilterOption(
                id: HackageBookmarkKey.filterId,
                title: "已收藏",
                count: pkgBookmarkCount > 0 ? pkgBookmarkCount : nil,
                systemImage: "bookmark.fill"
            )
        ]
        for cat in (repository.hackageIndex.categories ?? []).prefix(12) {
            pkgCatOpts.append(
                StudioSidebarFilterOption(id: cat.category, title: cat.category, count: cat.count)
            )
        }

        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            if cachedCuratedCategoryOptions != curatedOpts {
                cachedCuratedCategoryOptions = curatedOpts
            }
            if cachedCorePackageOptions != coreOpts {
                cachedCorePackageOptions = coreOpts
            }
            if cachedPackageCategoryOptions != pkgCatOpts {
                cachedPackageCategoryOptions = pkgCatOpts
            }
        }
    }

    private var curatedFilterBaseKey: String {
        "\(searchText)|\(selectedCuratedCategory)"
    }

    private var curatedTaskKey: String {
        let bookmarkToken = selectedCuratedCategory == HackageBookmarkKey.filterId ? store.bookmarkedHackageIds.count : 0
        return "\(curatedFilterBaseKey)|\(repository.hackageSignatures.count)|\(bookmarkToken)"
    }

    private var indexSignatureFilterBaseKey: String {
        "\(searchText)|\(selectedIndexPackage)|\(selectedIndexKind)"
    }

    private var indexSignatureTaskKey: String {
        let bookmarkToken = selectedIndexPackage == HackageBookmarkKey.filterId ? store.bookmarkedHackageIds.count : 0
        return "\(indexSignatureFilterBaseKey)|\(repository.isHackageIndexLoaded)|\(indexSignatureVisibleLimit)|\(bookmarkToken)"
    }

    private var indexPackageFilterBaseKey: String {
        "\(searchText)|\(selectedPackageCategory)"
    }

    private var indexPackageTaskKey: String {
        let bookmarkToken = selectedPackageCategory == HackageBookmarkKey.filterId ? store.bookmarkedHackageIds.count : 0
        return "\(indexPackageFilterBaseKey)|\(repository.isHackageIndexLoaded)|\(indexPackageVisibleLimit)|\(bookmarkToken)"
    }

    private var activeSearchTaskKey: String {
        switch store.hackageScope {
        case .curated:
            return "c::\(curatedTaskKey)"
        case .indexSignatures:
            return "i::\(indexSignatureTaskKey)"
        case .packages:
            return "p::\(indexPackageTaskKey)"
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

    // MARK: - Contextual Filters & Kind Selector

    private var indexKindFilterMenu: some View {
        Menu {
            ForEach(["ALL", "function", "class", "data"], id: \.self) { kind in
                Button {
                    guard selectedIndexKind != kind else { return }
                    StudioHaptics.selection()
                    jumpCoordinator.clearPinnedIndexSignature()
                    selectedIndexKind = kind
                    indexSignatureFilterSettleToken &+= 1
                } label: {
                    if selectedIndexKind == kind {
                        Label(kindLabel(kind), systemImage: "checkmark")
                    } else {
                        Text(kindLabel(kind))
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(kindLabel(selectedIndexKind))
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .accessibilityHidden(true)
            }
            .foregroundStyle(selectedIndexKind == "ALL" ? palette.secondaryInk : palette.tintedSelectionInk)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(
                Capsule()
                    .fill(selectedIndexKind == "ALL" ? palette.linen : palette.tintedSelectionFill)
            )
            .overlay(
                Capsule()
                    .strokeBorder(
                        selectedIndexKind == "ALL" ? palette.hairline : palette.tintedSelectionBorder,
                        lineWidth: palette.isHighContrast ? 1.0 : 0.5
                    )
            )
            .frame(minHeight: 30, alignment: .trailing)
            .contentShape(Rectangle())
        }
        .fixedSize(horizontal: true, vertical: false)
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.96, pressedOpacity: 0.88))
        .hoverEffect(.highlight)
        .accessibilityLabel("按符号种类筛选")
        .accessibilityValue(kindLabel(selectedIndexKind))
        .animation(
            EditorialMotion.resolve(.spring(response: 0.24, dampingFraction: 0.86), reduceMotion: reduceMotion),
            value: selectedIndexKind
        )
    }

    private var contextualFilterStrip: some View {
        ZStack {
            StudioLiquidFilterChipBar(
                items: cachedCuratedCategoryOptions,
                selection: selectedCuratedCategory,
                title: { $0.title },
                badgeCount: { $0.count },
                icon: { $0.systemImage },
                accessibilityId: { "hackage_curated_filter_\($0.id)" },
                onSelect: { option in
                    guard selectedCuratedCategory != option.id else { return }
                    selectedCuratedCategory = option.id
                    curatedFilterSettleToken &+= 1
                }
            )
            .opacity(store.hackageScope == .curated ? 1 : 0)
            .offset(y: (!reduceMotion && store.hackageScope != .curated) ? 3 : 0)
            .allowsHitTesting(store.hackageScope == .curated)
            .accessibilityHidden(store.hackageScope != .curated)
            .zIndex(store.hackageScope == .curated ? 1 : 0)

            HStack(spacing: 6) {
                StudioLiquidFilterChipBar(
                    items: cachedCorePackageOptions,
                    selection: selectedIndexPackage,
                    title: { $0.title },
                    badgeCount: { $0.count },
                    icon: { $0.systemImage },
                    accessibilityId: { "hackage_index_filter_\($0.id)" },
                    onSelect: { option in
                        guard selectedIndexPackage != option.id else { return }
                        jumpCoordinator.clearPinnedIndexSignature()
                        selectedIndexPackage = option.id
                        indexSignatureFilterSettleToken &+= 1
                    }
                )

                indexKindFilterMenu
            }
            .opacity(store.hackageScope == .indexSignatures ? 1 : 0)
            .offset(y: (!reduceMotion && store.hackageScope != .indexSignatures) ? 3 : 0)
            .allowsHitTesting(store.hackageScope == .indexSignatures)
            .accessibilityHidden(store.hackageScope != .indexSignatures)
            .zIndex(store.hackageScope == .indexSignatures ? 1 : 0)

            StudioLiquidFilterChipBar(
                items: cachedPackageCategoryOptions,
                selection: selectedPackageCategory,
                title: { $0.title },
                badgeCount: { $0.count },
                icon: { $0.systemImage },
                accessibilityId: { "hackage_package_filter_\($0.id)" },
                onSelect: { option in
                    guard selectedPackageCategory != option.id else { return }
                    selectedPackageCategory = option.id
                    indexPackageFilterSettleToken &+= 1
                }
            )
            .opacity(store.hackageScope == .packages ? 1 : 0)
            .offset(y: (!reduceMotion && store.hackageScope != .packages) ? 3 : 0)
            .allowsHitTesting(store.hackageScope == .packages)
            .accessibilityHidden(store.hackageScope != .packages)
            .zIndex(store.hackageScope == .packages ? 1 : 0)
        }
        .transaction(value: store.hackageScope) { tx in
            if reduceMotion {
                tx.animation = nil
            } else {
                tx.disablesAnimations = false
                tx.animation = .spring(response: 0.24, dampingFraction: 0.88)
            }
        }
    }

    // MARK: - Explicit Row Selection & Quick Bookmark Toggle

    /// In compact directory sheets (iPhone / Slide Over), typing search queries must NEVER
    /// auto-mutate the active detail selection or trigger sheet dismissal; only an explicit row tap selects & dismisses.
    private var shouldSuppressAutoSelectionOnFilter: Bool {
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

    // MARK: - Off-Main-Thread Pre-Indexed Debounced Search (180ms Typing, <1ms Cached Default)

    private func applyPendingSidebarSyncIfNeeded() {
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

    private func performDebouncedSearch() async {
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

    private func refreshCuratedResults(appliedKey: String, shouldAutoSync: Bool) {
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

    private func kindLabel(_ kind: String) -> String {
        switch kind {
        case "ALL": return "全种类"
        case "function": return "function"
        case "class", "typeclass": return "typeclass"
        case "data": return "data"
        default: return kind
        }
    }
}

// MARK: - Isolated Pure-GPU Scope Visibility & Pagination Entrance Modifiers

private struct HackageScopeVisibilityModifier: ViewModifier {
    @Environment(AppStateStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let scope: HackageBrowseScope
    let isDetail: Bool

    func body(content: Content) -> some View {
        let isActive = store.hackageScope == scope

        content
            .opacity(isActive ? 1 : 0)
            .scaleEffect(isDetail && !reduceMotion ? (isActive ? 1.0 : 0.992) : 1.0)
            .offset(y: (!isDetail && !reduceMotion) ? (isActive ? 0 : 4) : 0)
            .allowsHitTesting(isActive)
            .accessibilityHidden(!isActive)
            .zIndex(isActive ? 1 : 0)
            .transaction(value: isActive) { tx in
                if reduceMotion {
                    tx.animation = nil
                } else {
                    tx.disablesAnimations = false
                    tx.animation = isDetail
                        ? .easeOut(duration: 0.16)
                        : .spring(response: 0.25, dampingFraction: 0.88)
                }
            }
    }
}

/// Smooth one-shot GPU entrance fade + 5pt rise strictly for newly appended `+60` paginated rows.
/// Uses a capped micro-stagger (<= 150ms) and settles to 0% idle CPU immediately after appearing.
private struct HackagePaginationEntranceModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let revealRank: Int?
    @State private var isRevealed: Bool

    init(revealRank: Int?) {
        self.revealRank = revealRank
        self._isRevealed = State(initialValue: revealRank == nil)
    }

    func body(content: Content) -> some View {
        let visible = isRevealed || reduceMotion || revealRank == nil

        content
            .opacity(visible ? 1 : 0)
            .offset(y: visible ? 0 : 5)
            .onAppear {
                guard !isRevealed else { return }
                guard !reduceMotion, let rank = revealRank else {
                    isRevealed = true
                    return
                }
                let delay = Double(min(rank, 10)) * 0.015
                withAnimation(.easeOut(duration: 0.22).delay(delay)) {
                    isRevealed = true
                }
            }
    }
}

// MARK: - Isolated Keep-Alive Scope Lists (Zero Cross-Scope & Zero Full-List Selection Invalidation)

private struct HackageCuratedScopeList: View {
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

private struct HackageIndexSignaturesScopeList: View {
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

private struct HackagePackagesScopeList: View {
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

private struct HackageSidebarEmptyStateView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    let title: String
    let message: String
    let resetLabel: String
    let onReset: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            StudioEmptyStateLottieView(size: 64)

            Text(title)
                .font(EditorialFonts.scaled(14, weight: .semibold, scale: fontScale))
                .foregroundStyle(palette.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            if !message.isEmpty {
                Text(message)
                    .font(EditorialFonts.scaled(12, scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Button(resetLabel, action: onReset)
                .buttonStyle(EditorialOutlineButtonStyle(compact: true))
                .padding(.top, 4)
        }
        .padding(.vertical, 24)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }
}

private struct HackageSidebarLoadingRow: View {
    let message: String
    let palette: EditorialPalette
    let fontScale: ReaderFontScale

    var body: some View {
        HStack(spacing: 10) {
            ProgressView()
                .controlSize(.small)
                .tint(palette.accent)
            Text(message)
                .font(EditorialFonts.scaledFootnote(fontScale))
                .foregroundStyle(palette.secondaryInk)
        }
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }
}

private struct HackageLoadMoreRow: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let shownCount: Int
    let totalCount: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "plus.circle")
                    .font(.system(size: 12, weight: .semibold))
                    .accessibilityHidden(true)

                Text("加载更多 · \(shownCount) / \(totalCount)")
                    .font(EditorialFonts.scaledFootnote(fontScale).monospacedDigit())
                    .fontWeight(.medium)
                    .lineLimit(1)
            }
            .foregroundStyle(palette.accent)
            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
            .padding(.horizontal, 12)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(palette.linen)
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
            )
            .contentShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
        }
        .buttonStyle(StudioSidebarRowButtonStyle(reduceMotion: reduceMotion))
        .hoverEffect(.highlight)
        .listRowInsets(EdgeInsets(top: 6, leading: 8, bottom: 8, trailing: 8))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .accessibilityLabel("加载更多结果，当前已显示 \(shownCount) 项，共 \(totalCount) 项")
    }
}

private struct HackageSidebarRowContent: View, Equatable {
    let title: String
    let subtitle: String
    let trailingText: String?
    let matchTier: HoogleMatchTier
    let isSelected: Bool
    let isBookmarked: Bool
    let selectionPulseToken: Int
    let bookmarkBounceToken: Int
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?
    let reduceMotion: Bool

    private static func matchTagLabel(for tier: HoogleMatchTier) -> String? {
        switch tier {
        case .standard: return nil
        case .alphaEquivalent: return "α-等价"
        case .reorderedArgs: return "参数重排"
        }
    }

    var body: some View {
        let selectionSpring: Animation? = reduceMotion
            ? nil
            : .spring(response: 0.28, dampingFraction: 0.84)

        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2.5) {
                Text(title)
                    .font(EditorialFonts.scaledCode(
                        14,
                        weight: EditorialFonts.weight(
                            for: legibilityWeight,
                            regular: isSelected ? .semibold : .medium,
                            bold: .bold
                        ),
                        scale: fontScale
                    ))
                    .foregroundStyle(isSelected ? palette.accent : palette.ink)
                    .lineLimit(1)
                    .animation(selectionSpring, value: isSelected)

                Text(subtitle)
                    .font(EditorialFonts.scaled(12, scale: fontScale))
                    .foregroundStyle(isSelected ? palette.secondaryInk : palette.mutedInk)
                    .lineLimit(1)
                    .animation(selectionSpring, value: isSelected)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if let matchTag = Self.matchTagLabel(for: matchTier) {
                let isAlpha = matchTier == .alphaEquivalent
                Text(matchTag)
                    .font(EditorialFonts.scaled(10, weight: isAlpha ? .semibold : .medium, scale: fontScale))
                    .foregroundStyle(isAlpha ? palette.tintedSelectionInk : palette.tintedSelectionInk.opacity(0.88))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        Capsule()
                            .fill(isAlpha ? palette.tintedSelectionFill : palette.tintedSelectionFill.opacity(0.72))
                    )
                    .overlay(
                        Capsule()
                            .strokeBorder(
                                isAlpha
                                    ? palette.tintedSelectionBorder
                                    : palette.tintedSelectionBorder.opacity(0.78),
                                lineWidth: palette.isHighContrast ? 1.0 : 0.5
                            )
                    )
                    .fixedSize()
            }

            if isBookmarked {
                StudioBookmarkGlyph(
                    isBookmarked: true,
                    size: 10,
                    reduceMotion: reduceMotion,
                    bounceTrigger: bookmarkBounceToken
                )
                .transition(.scale(scale: 0.35).combined(with: .opacity))
            }

            if let trailingText, !trailingText.isEmpty {
                Text(trailingText)
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    .foregroundStyle(isSelected ? palette.accent : palette.mutedInk)
                    .fixedSize()
                    .animation(selectionSpring, value: isSelected)
            }
        }
        .animation(
            reduceMotion ? nil : .spring(response: 0.30, dampingFraction: 0.56),
            value: isBookmarked
        )
        .padding(.leading, 16)
        .padding(.trailing, 10)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(palette.accentTint)
                .overlay(
                    RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                        .strokeBorder(
                            palette.tintedSelectionBorder.opacity(palette.isHighContrast ? 1.0 : 0.55),
                            lineWidth: palette.isHighContrast ? 1.0 : 0.5
                        )
                )
                .opacity(isSelected ? 1 : 0)
                .animation(selectionSpring, value: isSelected)
        )
        .overlay(alignment: .leading) {
            // Always mounted for invariant cell topology; pure-GPU vertical rail bloom + one-shot concentric pulse
            ZStack {
                StudioSidebarSelectPulse(
                    trigger: selectionPulseToken,
                    reduceMotion: reduceMotion
                )

                StudioSidebarSelectionRail(
                    isSelected: isSelected,
                    reduceMotion: reduceMotion
                )
            }
            .frame(width: 2.5, height: 18)
            .padding(.leading, 4)
            .accessibilityHidden(true)
        }
        .contentShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
    }
}

private struct HackageSidebarRow: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let title: String
    let subtitle: String
    let trailingText: String?
    var matchTier: HoogleMatchTier = .standard
    let rowState: HackageSidebarRowState
    let paginationRevealRank: Int?
    let action: () -> Void
    let onToggleBookmark: () -> Void

    var body: some View {
        let isSelected = rowState.isSelected
        let isBookmarked = rowState.isBookmarked

        Button(action: action) {
            HackageSidebarRowContent(
                title: title,
                subtitle: subtitle,
                trailingText: trailingText,
                matchTier: matchTier,
                isSelected: isSelected,
                isBookmarked: isBookmarked,
                selectionPulseToken: rowState.selectionPulseToken,
                bookmarkBounceToken: rowState.bookmarkBounceToken,
                palette: palette,
                fontScale: fontScale,
                legibilityWeight: legibilityWeight,
                reduceMotion: reduceMotion
            )
            .equatable()
        }
        .buttonStyle(StudioSidebarRowButtonStyle(reduceMotion: reduceMotion))
        .hoverEffect(.highlight)
        .modifier(HackagePaginationEntranceModifier(revealRank: paginationRevealRank))
        .contextMenu {
            Button(action: onToggleBookmark) {
                Label(
                    isBookmarked ? "取消收藏" : "收藏",
                    systemImage: isBookmarked ? "bookmark.slash" : "bookmark"
                )
            }
        }
        .listRowInsets(EdgeInsets(top: 2, leading: 8, bottom: 2, trailing: 8))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Process-Wide Thread-Safe Syntax Warm Tracker (Zero Cold Highlight Spike on Pre-Mount or Category Switch)

private enum HackageSyntaxWarmTracker {
    private final class Box: @unchecked Sendable {
        let lock = NSLock()
        var warmedKeys: Set<String> = []
        var warmedCuratedBatchCount: Int = 0
    }

    private static let box = Box()

    static func isWarm(_ key: String) -> Bool {
        box.lock.lock()
        let hit = box.warmedKeys.contains(key)
        box.lock.unlock()
        return hit
    }

    static func markWarm(_ key: String) {
        box.lock.lock()
        if box.warmedKeys.count > 512 {
            box.warmedKeys.removeAll(keepingCapacity: true)
        }
        box.warmedKeys.insert(key)
        box.lock.unlock()
    }

    /// Quietly pre-warms curated Hackage syntax highlights (declaration, example code, and laws)
    /// plus inline Markdown summaries off-main-thread when Hackage opens, prioritizing the first
    /// visible curated entries so tapping curated items or switching categories never blocks `@MainActor`.
    static func prewarmCuratedBatchIfNeeded(signatures: [HackageSignature]) {
        let total = signatures.count
        guard total > 0 else { return }

        box.lock.lock()
        let alreadyScheduled = box.warmedCuratedBatchCount >= total
        if !alreadyScheduled {
            box.warmedCuratedBatchCount = total
        }
        box.lock.unlock()

        guard !alreadyScheduled else { return }

        Task.detached(priority: .utility) {
            for sig in signatures {
                let key = "curated-\(sig.id)"
                if !isWarm(key) {
                    _ = HaskellSyntaxHighlighter.highlight(sig.signature)
                    if let example = sig.example, !example.isEmpty {
                        _ = HaskellSyntaxHighlighter.highlight(example)
                    }
                    if let laws = sig.laws {
                        for law in laws where !law.equation.isEmpty {
                            _ = HaskellSyntaxHighlighter.highlight(law.equation)
                        }
                    }
                    _ = EditorialInlineMarkdown.attributedString(sig.summary, codePointSize: 16)
                    if let pitfall = sig.pitfall, !pitfall.isEmpty {
                        _ = EditorialInlineMarkdown.attributedString(pitfall, codePointSize: 14.5)
                    }
                    markWarm(key)
                }
            }
        }
    }

    /// Quietly pre-warms the default first full-index signature once `hackage_index.json` finishes loading.
    static func prewarmIndexSignatureIfNeeded(_ item: HackageIndexSignature?) {
        guard let item else { return }
        let key = "index-\(item.id)"
        guard !isWarm(key) else { return }

        let decl = item.typeSignature.isEmpty
            ? "\(item.kind) \(item.symbolName)"
            : "\(item.symbolName) :: \(item.typeSignature)"
        Task.detached(priority: .utility) {
            _ = HaskellSyntaxHighlighter.highlight(decl)
            markWarm(key)
        }
    }
}

// MARK: - Hackage Detail View (Keep-Alive Scope ZStack + Pure-GPU 0.16s Cross-Fade)

public struct HackageDetailView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var jumpCoordinator = HackageJumpCoordinator.shared
    @State private var mountedScopes: Set<HackageBrowseScope> = [.curated]

    public init() {}

    public var body: some View {
        ZStack {
            if mountedScopes.contains(.curated) || store.hackageScope == .curated {
                HackageCuratedDetailSlot()
                    .modifier(HackageScopeVisibilityModifier(scope: .curated, isDetail: true))
                    .transition(.opacity)
            }

            if mountedScopes.contains(.indexSignatures) || store.hackageScope == .indexSignatures {
                HackageIndexSignatureDetailSlot()
                    .modifier(HackageScopeVisibilityModifier(scope: .indexSignatures, isDetail: true))
                    .transition(.opacity)
            }

            if mountedScopes.contains(.packages) || store.hackageScope == .packages {
                HackagePackageDetailSlot()
                    .modifier(HackageScopeVisibilityModifier(scope: .packages, isDetail: true))
                    .transition(.opacity)
            }
        }
        .transaction(value: store.hackageScope) { tx in
            if reduceMotion {
                tx.animation = nil
            } else {
                tx.disablesAnimations = false
                tx.animation = .easeOut(duration: 0.16)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .toolbar {
            HackageWebToolbarContent()
        }
        .onAppear {
            if !mountedScopes.contains(store.hackageScope) {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    _ = mountedScopes.insert(store.hackageScope)
                }
            }
            jumpCoordinator.consumeIfNeeded(store: store, repository: repository)
        }
        .onChange(of: store.hackageScope) { _, newScope in
            if !mountedScopes.contains(newScope) {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    _ = mountedScopes.insert(newScope)
                }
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
        .task(id: repository.hackageSignatures.count) {
            guard !repository.hackageSignatures.isEmpty else { return }
            HackageSyntaxWarmTracker.prewarmCuratedBatchIfNeeded(signatures: repository.hackageSignatures)
        }
        .task(id: store.hackageScope) {
            if store.hackageScope != .curated,
               !repository.isHackageIndexLoaded,
               !repository.isLoadingHackageIndex {
                await repository.loadHackageIndexIfNeeded()
            }
        }
    }
}

// MARK: - Isolated Keep-Alive Detail Slots (Zero Cross-Scope Invalidation & Persistent Scroll Chrome)

private struct HackageCuratedDetailSlot: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var warmedKey: String? = nil

    private var selectedCurated: HackageSignature? {
        if let id = store.selectedCuratedSignatureId,
           let direct = repository.hackageSignature(id: id) {
            return direct
        }
        return repository.hackageSignatures.first
    }

    private func toggleBookmark(key: String, displayName: String) {
        store.toggleHackageBookmark(key)
        let nowBookmarked = store.isHackageBookmarked(key)
        StudioBookmarkFeedback.showHud(
            store: store,
            isBookmarked: nowBookmarked,
            addedMessage: "已把 \(displayName) 收进口袋！",
            removedMessage: "已从口袋拿出 \(displayName)"
        )
    }

    var body: some View {
        Group {
            if let sig = selectedCurated {
                let key = "curated-\(sig.id)"
                let isReady = warmedKey != nil || HackageSyntaxWarmTracker.isWarm(key)
                if isReady {
                    let bookmarkKey = HackageBookmarkKey.curated(sig.id)
                    ScrollViewReader { proxy in
                        ScrollView {
                            VStack(spacing: 0) {
                                Color.clear
                                    .frame(height: 0)
                                    .id("hackage_curated_top")

                                ZStack(alignment: .topLeading) {
                                    CuratedSignatureDocView(
                                        signature: sig,
                                        isBookmarked: store.isHackageBookmarked(bookmarkKey),
                                        relatedChapters: repository.relatedChapters(forHackageId: sig.id, name: sig.name),
                                        relatedTypeclasses: repository.relatedTypeclasses(forHackageQuery: sig.name),
                                        onToggleBookmark: {
                                            toggleBookmark(key: bookmarkKey, displayName: sig.name)
                                        },
                                        onOpenChapter: { chapterId in
                                            store.jumpToChapter(chapterId)
                                        },
                                        onOpenTypeclass: { nodeId in
                                            store.jumpToTypeclass(nodeId)
                                        },
                                        onExploreFullIndex: {
                                            StudioHaptics.tap()
                                            store.hackageScope = .indexSignatures
                                            store.hackageSearchQuery = sig.name
                                            store.hackageJumpNonce &+= 1
                                            store.showHud(
                                                icon: "magnifyingglass",
                                                message: "正在全量索引里翻找 \(sig.name)…",
                                                tone: .accent
                                            )
                                        }
                                    )
                                    .id(sig.id)
                                    .transition(.opacity)
                                }
                                .transaction(value: sig.id) { tx in
                                    if reduceMotion {
                                        tx.animation = nil
                                    } else {
                                        tx.disablesAnimations = false
                                        tx.animation = .easeOut(duration: 0.15)
                                    }
                                }
                            }
                        }
                        .onChange(of: sig.id) { _, _ in
                            proxy.scrollTo("hackage_curated_top", anchor: .top)
                        }
                    }
                } else {
                    // Cold background pre-mount in flight (~1ms); keeps launch at 0ms main thread
                    Color.clear
                }
            } else {
                HackageEmptyDetailView(
                    title: "从目录里挑一个签名看看吧～",
                    systemImage: "books.vertical",
                    palette: palette
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: selectedCurated?.id) {
            await prewarmCuratedIfNeeded()
        }
    }

    private func prewarmCuratedIfNeeded() async {
        guard let sig = selectedCurated else { return }
        let key = "curated-\(sig.id)"
        if HackageSyntaxWarmTracker.isWarm(key) {
            if warmedKey != key {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    warmedKey = key
                }
            }
            return
        }

        var snippets: [String] = [sig.signature]
        if let example = sig.example, !example.isEmpty {
            snippets.append(example)
        }
        if let laws = sig.laws {
            for law in laws where !law.equation.isEmpty {
                snippets.append(law.equation)
            }
        }

        let isVisible = store.activeMode == .hackage && store.hackageScope == .curated
        await Task.detached(priority: isVisible ? .userInitiated : .utility) {
            for snippet in snippets {
                _ = HaskellSyntaxHighlighter.highlight(snippet)
            }
        }.value

        HackageSyntaxWarmTracker.markWarm(key)
        guard !Task.isCancelled, selectedCurated?.id == sig.id else { return }
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            warmedKey = key
        }
    }
}

private struct HackageIndexSignatureDetailSlot: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var selectedIndexSignature: HackageIndexSignature? {
        store.selectedIndexSignature ?? repository.hackageIndex.signatures.first
    }

    private func toggleBookmark(key: String, displayName: String) {
        store.toggleHackageBookmark(key)
        let nowBookmarked = store.isHackageBookmarked(key)
        StudioBookmarkFeedback.showHud(
            store: store,
            isBookmarked: nowBookmarked,
            addedMessage: "已把 \(displayName) 收进口袋！",
            removedMessage: "已从口袋拿出 \(displayName)"
        )
    }

    var body: some View {
        Group {
            if let item = selectedIndexSignature {
                let bookmarkKey = HackageBookmarkKey.indexSignature(item.id)
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 0) {
                            Color.clear
                                .frame(height: 0)
                                .id("hackage_index_top")

                            ZStack(alignment: .topLeading) {
                                IndexSignatureDocView(
                                    item: item,
                                    isBookmarked: store.isHackageBookmarked(bookmarkKey),
                                    relatedChapters: repository.relatedChapters(forHackageId: item.symbolName, name: item.symbolName),
                                    relatedTypeclasses: repository.relatedTypeclasses(forHackageQuery: item.symbolName),
                                    onToggleBookmark: {
                                        toggleBookmark(key: bookmarkKey, displayName: item.symbolName)
                                    },
                                    onOpenChapter: { chapterId in
                                        store.jumpToChapter(chapterId)
                                    },
                                    onOpenTypeclass: { nodeId in
                                        store.jumpToTypeclass(nodeId)
                                    },
                                    onFilterPackage: { pkgName in
                                        StudioHaptics.tap()
                                        store.hackageScope = .indexSignatures
                                        store.hackageSearchQuery = "pkg:\(pkgName)"
                                        store.hackageJumpNonce &+= 1
                                        store.showHud(
                                            icon: "line.3.horizontal.decrease.circle",
                                            message: "只看 \(pkgName) 包里的签名啦",
                                            tone: .accent
                                        )
                                    }
                                )
                                .id(item.id)
                                .transition(.opacity)
                            }
                            .transaction(value: item.id) { tx in
                                if reduceMotion {
                                    tx.animation = nil
                                } else {
                                    tx.disablesAnimations = false
                                    tx.animation = .easeOut(duration: 0.15)
                                }
                            }
                        }
                    }
                    .onChange(of: item.id) { _, _ in
                        proxy.scrollTo("hackage_index_top", anchor: .top)
                    }
                }
            } else if !repository.isHackageIndexLoaded {
                HackageLoadingDetailView(
                    message: "正在搬运全量索引…",
                    palette: palette,
                    fontScale: fontScale
                )
            } else {
                HackageEmptyDetailView(
                    title: CompanionVoice.emptySearchTitle(domain: "索引"),
                    systemImage: "books.vertical",
                    palette: palette
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct HackagePackageDetailSlot: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var selectedIndexPackage: HackageIndexPackage? {
        store.selectedIndexPackage ?? repository.hackageIndex.packages.first
    }

    private func toggleBookmark(key: String, displayName: String) {
        store.toggleHackageBookmark(key)
        let nowBookmarked = store.isHackageBookmarked(key)
        StudioBookmarkFeedback.showHud(
            store: store,
            isBookmarked: nowBookmarked,
            addedMessage: "已把 \(displayName) 收进口袋！",
            removedMessage: "已从口袋拿出 \(displayName)"
        )
    }

    var body: some View {
        Group {
            if let pkg = selectedIndexPackage {
                let bookmarkKey = HackageBookmarkKey.package(pkg.id)
                let hasIndexedPackageSigs = repository.hackageIndex.corePackages.contains(where: { $0.name == pkg.name })
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 0) {
                            Color.clear
                                .frame(height: 0)
                                .id("hackage_package_top")

                            ZStack(alignment: .topLeading) {
                                IndexPackageDocView(
                                    package: pkg,
                                    isBookmarked: store.isHackageBookmarked(bookmarkKey),
                                    hasIndexedSignatures: hasIndexedPackageSigs,
                                    relatedChapters: repository.relatedChapters(forHackageId: pkg.name, name: pkg.name),
                                    relatedTypeclasses: repository.relatedTypeclasses(forHackageQuery: pkg.name),
                                    onToggleBookmark: {
                                        toggleBookmark(key: bookmarkKey, displayName: pkg.name)
                                    },
                                    onOpenChapter: { chapterId in
                                        store.jumpToChapter(chapterId)
                                    },
                                    onOpenTypeclass: { nodeId in
                                        store.jumpToTypeclass(nodeId)
                                    },
                                    onBrowsePackageSignatures: { pkgName in
                                        StudioHaptics.tap()
                                        store.hackageScope = .indexSignatures
                                        store.hackageSearchQuery = "pkg:\(pkgName)"
                                        store.hackageJumpNonce &+= 1
                                        store.showHud(
                                            icon: "function",
                                            message: "切到 \(pkgName) 的签名清单啦",
                                            tone: .accent
                                        )
                                    }
                                )
                                .id(pkg.id)
                                .transition(.opacity)
                            }
                            .transaction(value: pkg.id) { tx in
                                if reduceMotion {
                                    tx.animation = nil
                                } else {
                                    tx.disablesAnimations = false
                                    tx.animation = .easeOut(duration: 0.15)
                                }
                            }
                        }
                    }
                    .onChange(of: pkg.id) { _, _ in
                        proxy.scrollTo("hackage_package_top", anchor: .top)
                    }
                }
            } else if !repository.isHackageIndexLoaded {
                HackageLoadingDetailView(
                    message: "正在搬运生态包…",
                    palette: palette,
                    fontScale: fontScale
                )
            } else {
                HackageEmptyDetailView(
                    title: CompanionVoice.emptySearchTitle(domain: "生态包"),
                    systemImage: "shippingbox",
                    palette: palette
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct HackageLoadingDetailView: View {
    let message: String
    let palette: EditorialPalette
    let fontScale: ReaderFontScale

    var body: some View {
        VStack(spacing: 12) {
            ProgressView()
                .tint(palette.accent)
            Text(message)
                .font(EditorialFonts.scaledCaption(fontScale))
                .foregroundStyle(palette.secondaryInk)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct HackageEmptyDetailView: View {
    let title: String
    let systemImage: String
    let palette: EditorialPalette

    var body: some View {
        VStack(spacing: 12) {
            StudioEmptyStateLottieView(size: 68)

            Text(title)
                .font(EditorialFonts.cardTitle)
                .foregroundStyle(palette.secondaryInk)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Reverse Cross-Links Section

private struct HackageReverseLinksSection: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let chapters: [Chapter]
    let typeclasses: [TypeclassNode]
    let onOpenChapter: (Int) -> Void
    let onOpenTypeclass: (String) -> Void

    var body: some View {
        if !chapters.isEmpty || !typeclasses.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                EditorialSectionHeader(title: "顺路精读")

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(chapters) { chapter in
                            StudioCrossLinkPill(
                                destination: .chapter,
                                title: "Ch.\(String(format: "%02d", chapter.id)) · \(chapter.title)",
                                prominence: .secondary,
                                reduceMotion: reduceMotion,
                                tint: palette.accent
                            ) {
                                onOpenChapter(chapter.id)
                            }
                        }

                        ForEach(typeclasses) { node in
                            StudioCrossLinkPill(
                                destination: .typeclass,
                                title: node.id,
                                prominence: .secondary,
                                reduceMotion: reduceMotion
                            ) {
                                onOpenTypeclass(node.id)
                            }
                        }
                    }
                    .padding(.trailing, 16)
                }
            }
        }
    }
}

// MARK: - Studio Reference View: Curated Signature

private struct CuratedSignatureDocView: View {
    let signature: HackageSignature
    let isBookmarked: Bool
    let relatedChapters: [Chapter]
    let relatedTypeclasses: [TypeclassNode]
    let onToggleBookmark: () -> Void
    let onOpenChapter: (Int) -> Void
    let onOpenTypeclass: (String) -> Void
    let onExploreFullIndex: () -> Void
    private let highlightedLawsById: [String: AttributedString]

    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    init(
        signature: HackageSignature,
        isBookmarked: Bool,
        relatedChapters: [Chapter],
        relatedTypeclasses: [TypeclassNode],
        onToggleBookmark: @escaping () -> Void,
        onOpenChapter: @escaping (Int) -> Void,
        onOpenTypeclass: @escaping (String) -> Void,
        onExploreFullIndex: @escaping () -> Void
    ) {
        self.signature = signature
        self.isBookmarked = isBookmarked
        self.relatedChapters = relatedChapters
        self.relatedTypeclasses = relatedTypeclasses
        self.onToggleBookmark = onToggleBookmark
        self.onOpenChapter = onOpenChapter
        self.onOpenTypeclass = onOpenTypeclass
        self.onExploreFullIndex = onExploreFullIndex
        if let laws = signature.laws, !laws.isEmpty {
            var map: [String: AttributedString] = [:]
            map.reserveCapacity(laws.count)
            for law in laws {
                map[law.id] = HaskellSyntaxHighlighter.highlight(law.equation)
            }
            self.highlightedLawsById = map
        } else {
            self.highlightedLawsById = [:]
        }
    }

    private var importStatement: String {
        HackageLabels.importStatement(module: signature.module, symbol: signature.name)
    }

    private var isRegularWidth: Bool {
        horizontalSizeClass == .regular
    }

    private var metadataLine: String {
        var parts: [String] = [
            HackageLabels.curatedCategory(signature.category),
            signature.module
        ]
        if !isRegularWidth, let complexity = signature.complexity, !complexity.isEmpty {
            parts.append(HackageLabels.conciseComplexity(complexity))
        }
        return parts.joined(separator: "  ·  ")
    }

    private var heroTitleSize: CGFloat {
        let count = signature.name.count
        if count <= 14 {
            return isRegularWidth ? 42 : 30
        } else if count <= 26 {
            return isRegularWidth ? 32 : 24
        } else {
            return isRegularWidth ? 24 : 20
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 32) {
            // Sculpted Architectural Header & Hero Signature Plate
                VStack(alignment: .leading, spacing: 18) {
                    HStack(alignment: .firstTextBaseline, spacing: 16) {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                Capsule()
                                    .fill(palette.accent)
                                    .frame(width: 14, height: 3)
                                    .accessibilityHidden(true)

                                Text(metadataLine)
                                    .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                                    .foregroundStyle(palette.secondaryInk)
                                    .lineLimit(isRegularWidth ? 1 : 2)
                                    .fixedSize(horizontal: false, vertical: true)
                            }

                            Text(signature.name)
                                .font(EditorialFonts.scaledCode(heroTitleSize, weight: .bold, scale: fontScale))
                                .foregroundStyle(palette.ink)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        Spacer(minLength: 12)

                        HStack(alignment: .center, spacing: 10) {
                            if isRegularWidth, let complexity = signature.complexity, !complexity.isEmpty {
                                VStack(alignment: .trailing, spacing: 3) {
                                    Text("复杂度")
                                        .font(EditorialFonts.scaledCode(10.5, weight: .medium, scale: fontScale))
                                        .foregroundStyle(palette.mutedInk)
                                    Text(HackageLabels.conciseComplexity(complexity))
                                        .font(EditorialFonts.scaledCode(13.5, weight: .semibold, scale: fontScale).monospacedDigit())
                                        .foregroundStyle(palette.ink)
                                        .contentTransition(.numericText())
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(palette.folio, in: RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                        .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
                                )
                                .studioTopHighlight(cornerRadius: StudioRadius.sm, palette: palette)
                                .fixedSize(horizontal: true, vertical: false)
                            }

                            StudioBookmarkButton(
                                isBookmarked: isBookmarked,
                                style: .circle,
                                accessibilityItemName: signature.name,
                                action: onToggleBookmark
                            )
                        }
                    }

                    HeroDeclarationPlate(
                        declaration: signature.signature,
                        importLine: importStatement
                    )
                }

                // Semantic intuition lead prose directly beneath hero declaration
                EditorialInlineText(
                    signature.summary,
                    font: EditorialFonts.leadProse,
                    color: palette.ink,
                    codePointSize: 16,
                    lineSpacing: 8
                )
                .lineLimit(nil)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)

                // 范式示例
                if let example = signature.example, !example.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        EditorialSectionHeader(title: "顺手怎么用（示例）")

                        CodePlateView(code: example)
                    }
                }

                // 工程避坑 (Overlay vertical rail — prevents HStack from vertically crushing pitfall prose)
                if let pitfall = signature.pitfall, !pitfall.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        EditorialSectionHeader(title: "小心踩坑")

                        EditorialInlineText(
                            pitfall,
                            font: EditorialFonts.scaledBody(fontScale),
                            color: palette.ink.opacity(palette.isDark ? 0.92 : 0.88),
                            codePointSize: 14.5,
                            lineSpacing: 6
                        )
                        .lineLimit(nil)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                        .padding(.leading, 20.5)
                        .padding(.trailing, 18)
                        .padding(.vertical, 15)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(palette.antiPatternSurface)
                        .overlay(alignment: .leading) {
                            Rectangle()
                                .fill(palette.vermilion)
                                .frame(width: 2.5)
                                .accessibilityHidden(true)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                                .strokeBorder(palette.antiPatternBorder, lineWidth: palette.isHighContrast ? 1.25 : 0.65)
                        )
                        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
                        .accessibilityElement(children: .combine)
                    }
                }

                // 代数定律 (Clean hairline-ruled Swiss specification table)
                if let laws = signature.laws, !laws.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        EditorialSectionHeader(title: "背后的代数铁律")

                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(Array(laws.enumerated()), id: \.element.id) { index, law in
                                HStack(alignment: .top, spacing: 16) {
                                    Text(String(format: "%02d", index + 1))
                                        .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale).monospacedDigit())
                                        .foregroundStyle(palette.secondaryInk)
                                        .frame(minWidth: max(26, fontScale.scaledCodePoints(26)), minHeight: 24)
                                        .background(
                                            RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                                .fill(palette.linen)
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 0.9 : 0.5)
                                        )
                                        .padding(.top, 1)

                                    VStack(alignment: .leading, spacing: 10) {
                                        EditorialInlineText(
                                            law.name,
                                            font: EditorialFonts.cardTitle,
                                            color: palette.ink,
                                            codePointSize: 15,
                                            lineSpacing: 2,
                                            showCodeBackground: false
                                        )
                                        .lineLimit(nil)
                                        .fixedSize(horizontal: false, vertical: true)

                                        HackageOverflowingEquationScrollView(
                                            attributedEquation: highlightedLawsById[law.id] ?? AttributedString(law.equation)
                                        )

                                        EditorialInlineText(
                                            law.explanation,
                                            font: EditorialFonts.captionProse,
                                            color: palette.secondaryInk,
                                            codePointSize: 13.5,
                                            lineSpacing: 5.5
                                        )
                                        .lineLimit(nil)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .textSelection(.enabled)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .padding(.horizontal, 18)
                                .padding(.vertical, 16)

                                if index < laws.count - 1 {
                                    HairlineDivider()
                                        .padding(.horizontal, 18)
                                }
                            }
                        }
                        .craftTactileCard(palette: palette, cornerRadius: StudioRadius.md)
                    }
                }

                // Reverse Cross-Links to Reader Chapters & Typeclasses
                HackageReverseLinksSection(
                    chapters: relatedChapters,
                    typeclasses: relatedTypeclasses,
                    onOpenChapter: onOpenChapter,
                    onOpenTypeclass: onOpenTypeclass
                )

                // Quiet Cross-Navigation Footer
                HairlineDivider(structural: true)

                HStack {
                    Spacer(minLength: 0)

                    Button {
                        onExploreFullIndex()
                    } label: {
                        Label("全量索引检索 \(signature.name)", systemImage: "magnifyingglass")
                    }
                    .buttonStyle(EditorialGhostButtonStyle(tint: palette.accent))
                }
            }
            .padding(.horizontal, isRegularWidth ? 40 : 20)
            .padding(.top, isRegularWidth ? 32 : 20)
            .padding(.bottom, isRegularWidth ? 40 : 64)
            .frame(maxWidth: 840, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
    }
}

// MARK: - Studio Reference View: Full Index Signature

private struct IndexSignatureDocView: View {
    let item: HackageIndexSignature
    let isBookmarked: Bool
    let relatedChapters: [Chapter]
    let relatedTypeclasses: [TypeclassNode]
    let onToggleBookmark: () -> Void
    let onOpenChapter: (Int) -> Void
    let onOpenTypeclass: (String) -> Void
    let onFilterPackage: (String) -> Void

    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private var isRegularWidth: Bool {
        horizontalSizeClass == .regular
    }

    private var fullSignature: String {
        item.typeSignature.isEmpty
            ? "\(item.kind) \(item.symbolName)"
            : "\(item.symbolName) :: \(item.typeSignature)"
    }

    private var importStatement: String {
        HackageLabels.importStatement(module: item.moduleName, symbol: item.symbolName)
    }

    private var heroSymbolSize: CGFloat {
        let count = item.symbolName.count
        if count <= 16 {
            return isRegularWidth ? 38 : 28
        } else if count <= 28 {
            return isRegularWidth ? 30 : 23
        } else {
            return isRegularWidth ? 24 : 20
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 32) {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .firstTextBaseline, spacing: 16) {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                Capsule()
                                    .fill(palette.accent)
                                    .frame(width: 14, height: 3)
                                    .accessibilityHidden(true)

                                Text("\(item.packageName)  ·  \(item.moduleName)  ·  \(HackageLabels.indexKindChinese(item.kind))")
                                    .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                                    .foregroundStyle(palette.secondaryInk)
                                    .lineLimit(isRegularWidth ? 1 : 2)
                                    .fixedSize(horizontal: false, vertical: true)
                            }

                            Text(item.symbolName)
                                .font(EditorialFonts.scaledCode(heroSymbolSize, weight: .bold, scale: fontScale))
                                .foregroundStyle(palette.ink)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        Spacer(minLength: 12)

                        StudioBookmarkButton(
                            isBookmarked: isBookmarked,
                            style: .circle,
                            accessibilityItemName: item.symbolName,
                            action: onToggleBookmark
                        )
                    }

                    HeroDeclarationPlate(
                        declaration: fullSignature,
                        importLine: importStatement
                    )
                }

                if let doc = item.docSummary, !doc.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    EditorialInlineText(
                        doc,
                        font: EditorialFonts.leadProse,
                        color: palette.ink,
                        codePointSize: 15.5,
                        lineSpacing: 8
                    )
                    .lineLimit(nil)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                }

                HackageReverseLinksSection(
                    chapters: relatedChapters,
                    typeclasses: relatedTypeclasses,
                    onOpenChapter: onOpenChapter,
                    onOpenTypeclass: onOpenTypeclass
                )

                HairlineDivider(structural: true)

                HStack {
                    Spacer(minLength: 0)

                    Button {
                        onFilterPackage(item.packageName)
                    } label: {
                        Label("查看 \(item.packageName) 全部签名", systemImage: "line.3.horizontal.decrease.circle")
                    }
                    .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: palette.accent))
                }
            }
            .padding(.horizontal, isRegularWidth ? 40 : 20)
            .padding(.top, isRegularWidth ? 32 : 20)
            .padding(.bottom, isRegularWidth ? 40 : 64)
            .frame(maxWidth: 840, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
    }
}

// MARK: - Studio Reference View: Ecosystem Package

private struct IndexPackageDocView: View {
    let package: HackageIndexPackage
    let isBookmarked: Bool
    let hasIndexedSignatures: Bool
    let relatedChapters: [Chapter]
    let relatedTypeclasses: [TypeclassNode]
    let onToggleBookmark: () -> Void
    let onOpenChapter: (Int) -> Void
    let onOpenTypeclass: (String) -> Void
    let onBrowsePackageSignatures: (String) -> Void

    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private var isRegularWidth: Bool {
        horizontalSizeClass == .regular
    }

    private var cabalDependency: String {
        "\(package.name) >= \(package.version)"
    }

    private var metadataLine: String {
        "\(package.category)  ·  v\(package.version)"
    }

    private var heroPackageSize: CGFloat {
        if package.name.count <= 16 {
            return isRegularWidth ? 40 : 28
        }
        return isRegularWidth ? 30 : 23
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 32) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 8) {
                        Capsule()
                            .fill(palette.accent)
                            .frame(width: 14, height: 3)
                            .accessibilityHidden(true)

                        Text(metadataLine)
                            .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .lineLimit(isRegularWidth ? 1 : 2)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if isRegularWidth {
                        HStack(alignment: .center, spacing: 12) {
                            Text(package.name)
                                .font(EditorialFonts.scaledCode(heroPackageSize, weight: .bold, scale: fontScale))
                                .foregroundStyle(palette.ink)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)

                            Spacer(minLength: 12)

                            StudioBookmarkButton(
                                isBookmarked: isBookmarked,
                                style: .circle,
                                accessibilityItemName: package.name,
                                action: onToggleBookmark
                            )

                            if hasIndexedSignatures {
                                Button {
                                    onBrowsePackageSignatures(package.name)
                                } label: {
                                    Label("浏览包内签名", systemImage: "function")
                                }
                                .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
                                .fixedSize()
                            }
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(alignment: .center, spacing: 12) {
                                Text(package.name)
                                    .font(EditorialFonts.scaledCode(heroPackageSize, weight: .bold, scale: fontScale))
                                    .foregroundStyle(palette.ink)
                                    .textSelection(.enabled)
                                    .fixedSize(horizontal: false, vertical: true)

                                Spacer(minLength: 8)

                                StudioBookmarkButton(
                                    isBookmarked: isBookmarked,
                                    style: .circle,
                                    accessibilityItemName: package.name,
                                    action: onToggleBookmark
                                )
                            }

                            if hasIndexedSignatures {
                                Button {
                                    onBrowsePackageSignatures(package.name)
                                } label: {
                                    Label("浏览包内签名", systemImage: "function")
                                }
                                .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
                            }
                        }
                    }

                    HairlineDivider(structural: true)
                        .padding(.top, 4)
                }

                if !package.synopsis.isEmpty {
                    EditorialInlineText(
                        package.synopsis,
                        font: EditorialFonts.leadProse,
                        color: palette.ink,
                        codePointSize: 16,
                        lineSpacing: 8
                    )
                    .lineLimit(nil)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                }

                CodePlateView(
                    code: "build-depends:\n    base >= 4.18,\n    \(cabalDependency)",
                    languageLabel: "Cabal"
                )

                VStack(alignment: .leading, spacing: 14) {
                    EditorialSectionHeader(title: "这个包的档案")

                    VStack(spacing: 0) {
                        specRow(label: "最新版本", value: "v\(package.version)")
                        HairlineDivider()
                            .padding(.horizontal, 18)
                        specRow(label: "历史发布", value: "\(package.versionCount) 个版本")
                        if package.reverseDeps > 0 {
                            HairlineDivider()
                                .padding(.horizontal, 18)
                            specRow(label: "反向依赖", value: "\(package.reverseDeps) 个包")
                        }
                        HairlineDivider()
                            .padding(.horizontal, 18)
                        specRow(label: "生态分类", value: package.category)
                        HairlineDivider()
                            .padding(.horizontal, 18)
                        specRow(label: "开源协议", value: package.license.isEmpty ? "BSD / MIT" : package.license)
                    }
                    .craftTactileCard(palette: palette, cornerRadius: StudioRadius.md)
                }

                HackageReverseLinksSection(
                    chapters: relatedChapters,
                    typeclasses: relatedTypeclasses,
                    onOpenChapter: onOpenChapter,
                    onOpenTypeclass: onOpenTypeclass
                )
            }
            .padding(.horizontal, isRegularWidth ? 40 : 20)
            .padding(.top, isRegularWidth ? 32 : 20)
            .padding(.bottom, isRegularWidth ? 40 : 64)
            .frame(maxWidth: 840, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
    }

    private func specRow(label: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text(label)
                .font(EditorialFonts.scaledFootnote(fontScale))
                .foregroundStyle(palette.mutedInk)
                .frame(width: fontScale == .large ? 104 : 88, alignment: .leading)

            Text(value)
                .font(EditorialFonts.scaledCode(14, weight: .medium, scale: fontScale).monospacedDigit())
                .foregroundStyle(palette.ink)
                .lineLimit(nil)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)

            Spacer(minLength: 8)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 13)
    }
}

// MARK: - Overflow-Aware Algebraic Law Equation Strip

private struct HackageOverflowingEquationScrollView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let attributedEquation: AttributedString

    @State private var forceSingleLine: Bool = false
    @State private var scrollSpaceId: UUID = UUID()
    @State private var viewportWidth: CGFloat = 0
    @State private var contentWidth: CGFloat = 0
    @State private var contentMaxX: CGFloat = 0

    private var isCompactWidth: Bool {
        horizontalSizeClass == .compact
    }

    private var usesWrappedLayout: Bool {
        isCompactWidth && !forceSingleLine
    }

    private var showsCompactWrapToggle: Bool {
        isCompactWidth && String(attributedEquation.characters).count >= 28
    }

    private var showsOverflowHint: Bool {
        !usesWrappedLayout &&
        viewportWidth > 1 &&
        contentWidth > viewportWidth + 6 &&
        contentMaxX > viewportWidth + 6
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if showsCompactWrapToggle {
                HStack(spacing: 6) {
                    Text("定律等式")
                        .font(EditorialFonts.scaledCode(10.5, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.codeMuted)

                    Spacer(minLength: 6)

                    Button {
                        StudioHaptics.selection()
                        if reduceMotion {
                            forceSingleLine.toggle()
                        } else {
                            withAnimation(.easeOut(duration: 0.16)) {
                                forceSingleLine.toggle()
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: usesWrappedLayout ? "text.alignleft" : "arrow.left.and.right")
                                .font(.system(size: 10, weight: .semibold))
                                .accessibilityHidden(true)
                            Text(usesWrappedLayout ? "已换行" : "单行")
                                .font(EditorialFonts.scaled(11, weight: .semibold, scale: fontScale))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .foregroundStyle(usesWrappedLayout ? palette.accent : palette.secondaryInk)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(
                            Capsule(style: .continuous)
                                .fill(usesWrappedLayout ? palette.accentTint : palette.linen)
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(
                                    usesWrappedLayout ? palette.accent.opacity(0.3) : palette.hairline,
                                    lineWidth: 0.6
                                )
                        )
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(usesWrappedLayout ? "切换代码换行方式，当前已换行" : "切换代码换行方式，当前单行滚动")
                }
                .padding(.horizontal, 12)
                .background(palette.codeHeader.opacity(0.72))

                HairlineDivider()
            }

            if usesWrappedLayout {
                Text(attributedEquation)
                    .font(EditorialFonts.scaledCodeInline(fontScale))
                    .foregroundStyle(palette.codeInk)
                    .lineSpacing(4 * fontScale.codeScaleMultiplier)
                    .lineLimit(nil)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(attributedEquation)
                        .font(EditorialFonts.scaledCodeInline(fontScale))
                        .foregroundStyle(palette.codeInk)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .onGeometryChange(for: CGRect.self) { proxy in
                            proxy.frame(in: .named(scrollSpaceId))
                        } action: { newFrame in
                            if abs(contentWidth - newFrame.width) >= 1 {
                                contentWidth = newFrame.width
                            }
                            if abs(contentMaxX - newFrame.maxX) >= 1 {
                                contentMaxX = newFrame.maxX
                            }
                        }
                }
                .coordinateSpace(name: scrollSpaceId)
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.width
                } action: { newWidth in
                    if abs(viewportWidth - newWidth) >= 1 {
                        viewportWidth = newWidth
                    }
                }
                .overlay(alignment: .trailing) {
                    StudioHorizontalOverflowHintView(
                        fadeColor: palette.codeWell,
                        tintColor: palette.codeMuted,
                        isVisible: showsOverflowHint,
                        showPill: true,
                        fadeWidth: 28
                    )
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(palette.codeWell)
        )
        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
        )
    }
}

// MARK: - Sculpted Architectural Type Signature Hero Plate (Zero Copy-Button Clutter)

private struct HeroDeclarationPlate: View {
    let declaration: String
    let importLine: String
    private let highlighted: AttributedString

    @Environment(AppStateStore.self) private var store: AppStateStore?
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var wrapDeclaration: Bool = true
    @State private var declScrollSpaceId: UUID = UUID()
    @State private var declViewportWidth: CGFloat = 0
    @State private var declContentWidth: CGFloat = 0
    @State private var declContentMaxX: CGFloat = 0
    @State private var importScrollSpaceId: UUID = UUID()
    @State private var importViewportWidth: CGFloat = 0
    @State private var importContentWidth: CGFloat = 0
    @State private var importContentMaxX: CGFloat = 0

    init(declaration: String, importLine: String) {
        self.declaration = declaration
        self.importLine = importLine
        self.highlighted = HaskellSyntaxHighlighter.highlight(declaration)
    }

    private var isCompactWidth: Bool {
        horizontalSizeClass == .compact
    }

    private var usesWrappedLayout: Bool {
        isCompactWidth && wrapDeclaration
    }

    private var showsDeclarationOverflowHint: Bool {
        !usesWrappedLayout &&
        declViewportWidth > 1 &&
        declContentWidth > declViewportWidth + 6 &&
        declContentMaxX > declViewportWidth + 6
    }

    private var showsImportOverflowHint: Bool {
        importViewportWidth > 1 &&
        importContentWidth > importViewportWidth + 6 &&
        importContentMaxX > importViewportWidth + 6
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if isCompactWidth {
                HStack(spacing: 8) {
                    Text("类型签名")
                        .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale))
                        .foregroundStyle(palette.codeMuted)

                    Spacer(minLength: 8)

                    Button {
                        StudioHaptics.selection()
                        if reduceMotion {
                            wrapDeclaration.toggle()
                        } else {
                            withAnimation(.easeOut(duration: 0.16)) {
                                wrapDeclaration.toggle()
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: wrapDeclaration ? "text.alignleft" : "arrow.left.and.right")
                                .font(.system(size: 10.5, weight: .semibold))
                                .accessibilityHidden(true)
                            Text(wrapDeclaration ? "已换行" : "单行")
                                .font(EditorialFonts.scaled(11.5, weight: .semibold, scale: fontScale))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .foregroundStyle(palette.accent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(palette.accentTint)
                                .overlay(
                                    Capsule(style: .continuous)
                                        .strokeBorder(palette.tintedSelectionBorder.opacity(0.6), lineWidth: 0.6)
                                )
                        )
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(wrapDeclaration ? "切换代码换行方式，当前已换行" : "切换代码换行方式，当前单行滚动")
                }
                .padding(.horizontal, 16)
                .background(palette.codeHeader.opacity(0.72))

                HairlineDivider()
            }

            if usesWrappedLayout {
                Text(highlighted)
                    .font(EditorialFonts.scaledCode(15.5, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.codeInk)
                    .lineSpacing(6 * fontScale.codeScaleMultiplier)
                    .lineLimit(nil)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 18)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(highlighted)
                        .font(EditorialFonts.scaledCode(isCompactWidth ? 16.0 : 17.5, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.codeInk)
                        .lineSpacing(6 * fontScale.codeScaleMultiplier)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 20)
                        .onGeometryChange(for: CGRect.self) { proxy in
                            proxy.frame(in: .named(declScrollSpaceId))
                        } action: { newFrame in
                            if abs(declContentWidth - newFrame.width) >= 1 {
                                declContentWidth = newFrame.width
                            }
                            if abs(declContentMaxX - newFrame.maxX) >= 1 {
                                declContentMaxX = newFrame.maxX
                            }
                        }
                }
                .coordinateSpace(name: declScrollSpaceId)
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.width
                } action: { newWidth in
                    if abs(declViewportWidth - newWidth) >= 1 {
                        declViewportWidth = newWidth
                    }
                }
                .overlay(alignment: .trailing) {
                    StudioHorizontalOverflowHintView(
                        fadeColor: palette.codeWell,
                        tintColor: palette.codeMuted,
                        isVisible: showsDeclarationOverflowHint,
                        showPill: true,
                        fadeWidth: 28
                    )
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            HairlineDivider()

            if usesWrappedLayout {
                Text(importLine)
                    .font(EditorialFonts.scaledCodeCaption(fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .lineSpacing(3 * fontScale.codeScaleMultiplier)
                    .lineLimit(nil)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 11)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(palette.codeHeader.opacity(0.60))
                    .accessibilityLabel("导入语句：\(importLine)")
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(importLine)
                        .font(EditorialFonts.scaledCodeCaption(fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 11)
                        .accessibilityLabel("导入语句：\(importLine)")
                        .onGeometryChange(for: CGRect.self) { proxy in
                            proxy.frame(in: .named(importScrollSpaceId))
                        } action: { newFrame in
                            if abs(importContentWidth - newFrame.width) >= 1 {
                                importContentWidth = newFrame.width
                            }
                            if abs(importContentMaxX - newFrame.maxX) >= 1 {
                                importContentMaxX = newFrame.maxX
                            }
                        }
                }
                .coordinateSpace(name: importScrollSpaceId)
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.width
                } action: { newWidth in
                    if abs(importViewportWidth - newWidth) >= 1 {
                        importViewportWidth = newWidth
                    }
                }
                .overlay(alignment: .trailing) {
                    StudioHorizontalOverflowHintView(
                        fadeColor: palette.codeHeader,
                        tintColor: palette.secondaryInk,
                        isVisible: showsImportOverflowHint,
                        showPill: false,
                        fadeWidth: 24
                    )
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.codeHeader.opacity(0.60))
            }
        }
        .padding(.leading, 2.5)
        .background(palette.codeWell)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(palette.accent)
                .frame(width: 2.5)
                .accessibilityHidden(true)
        }
        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(
                    palette.hairline,
                    lineWidth: palette.isHighContrast ? 1.25 : 0.75
                )
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        .draggable(declaration)
        .contextMenu {
            Button {
                UIPasteboard.general.string = declaration
                StudioHaptics.tap()
                store?.showHud(
                    icon: "doc.on.doc.fill",
                    message: "签名已复制，拿去用吧",
                    tone: .jade
                )
            } label: {
                Label("复制类型签名", systemImage: "doc.on.doc")
            }

            Button {
                UIPasteboard.general.string = importLine
                StudioHaptics.tap()
                store?.showHud(
                    icon: "doc.on.doc.fill",
                    message: "代码已装进口袋！",
                    badge: "import",
                    tone: .jade
                )
            } label: {
                Label("复制导入语句", systemImage: "square.and.arrow.down.on.square")
            }
        }
    }
}

// MARK: - Hackage Formatting Helpers

private enum HackageLabels {
    static func curatedCategory(_ raw: String) -> String {
        switch raw.lowercased() {
        case "function": return "核心函数"
        case "typeclass": return "类型类"
        case "foldable": return "Foldable 折叠"
        case "monad": return "Monad 与效应"
        case "containers": return "Containers 容器"
        case "text": return "Text / ByteString"
        case "concurrency": return "并发与 STM"
        case "parsing": return "解析与序列化"
        case "optics": return "Optics / Lens"
        default: return raw
        }
    }

    static func indexKindChinese(_ raw: String) -> String {
        switch raw.lowercased() {
        case "function": return "函数"
        case "class", "typeclass": return "类型类"
        case "data": return "数据类型"
        default: return raw
        }
    }

    static func conciseComplexity(_ raw: String) -> String {
        if let range = raw.range(of: "（") {
            return String(raw[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
        }
        if let range = raw.range(of: "("), range.lowerBound > raw.index(raw.startIndex, offsetBy: min(3, raw.count)) {
            // Keep O(n) intact; only strip trailing parenthetical notes like "O(n) (fused)"
            let prefix = String(raw[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
            if prefix.contains(")") {
                return prefix
            }
        }
        return raw
    }

    static func importStatement(module: String, symbol: String) -> String {
        let primaryChunk = module
            .split(separator: "/")
            .first
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) } ?? module
        let primaryModule: String = {
            if let paren = primaryChunk.range(of: "(") {
                return String(primaryChunk[..<paren.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            }
            return primaryChunk
        }()

        let cleanedSymbol = symbol.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanedSymbol.contains(" ") {
            if let open = cleanedSymbol.firstIndex(of: "("),
               let close = cleanedSymbol.lastIndex(of: ")"),
               open < close {
                let inside = cleanedSymbol[cleanedSymbol.index(after: open)..<close]
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let items = inside
                    .split(separator: ",")
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                if !items.isEmpty && items.allSatisfy({ !$0.contains(" ") }) {
                    let formattedItems = items.map { item -> String in
                        let isOp = item.first.map { !($0.isLetter || $0 == "_") } ?? false
                        return (isOp && !item.hasPrefix("(")) ? "(\(item))" : item
                    }
                    return "import \(primaryModule) (\(formattedItems.joined(separator: ", ")))"
                }
            }
            return "import \(primaryModule)"
        }

        let isOperator = cleanedSymbol.first.map { !($0.isLetter || $0 == "_") } ?? false
        let formattedSymbol = isOperator && !cleanedSymbol.hasPrefix("(") ? "(\(cleanedSymbol))" : cleanedSymbol
        return "import \(primaryModule) (\(formattedSymbol))"
    }
}


// MARK: - Isolated Active-Mode Leaves (Zero Hackage Body Re-Evaluation on Tab Switch)

private struct HackageSidebarSearchBar: View {
    @Environment(AppStateStore.self) private var store
    @Binding var text: String
    let prompt: String
    var onFocusTransitionChange: ((Bool) -> Void)? = nil

    var body: some View {
        StudioSidebarSearchField(
            text: $text,
            prompt: prompt,
            accessibilityIdentifier: "hackage_sidebar_search",
            isActiveWorkspace: store.activeMode == .hackage,
            onFocusTransitionChange: onFocusTransitionChange
        )
    }
}

private struct HackageWebToolbarContent: ToolbarContent {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.openURL) private var openURL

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
