import Foundation
import Observation
import SwiftUI

// MARK: - Namespaced Hackage Bookmark Keys & Cross-Column Jump Coordinator

enum HackageBookmarkKey {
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
final class HackageJumpCoordinator {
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
