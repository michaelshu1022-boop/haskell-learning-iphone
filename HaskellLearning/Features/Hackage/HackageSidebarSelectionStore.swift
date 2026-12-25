import Foundation
import Observation
import SwiftUI

// MARK: - Per-Row @Observable Selection & Bookmark Isolation (120fps O(1) Invalidation)

/// Narrowly-scoped per-row `@Observable` leaf box for Hackage sidebar rows.
/// Tapping row B while row A is selected mutates ONLY 2 leaf boxes out of 60–1,500 rows,
/// guaranteeing O(1) SwiftUI invalidation and locked 120fps scrolling/selection.
@MainActor
@Observable
final class HackageSidebarRowState {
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
final class HackageSidebarSelectionStore {
    private var rowStates: [String: HackageSidebarRowState] = [:]
    private var selectedKeyByScope: [HackageBrowseScope: String] = [:]
    private var syncedBookmarks: Set<String> = []
    private var hasHydratedBookmarks: Bool = false

    init() {}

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
struct HackageSidebarSelectionBridge: View {
    @Environment(AppStateStore.self) private var store

    let selectionStore: HackageSidebarSelectionStore
    let defaultCuratedId: String?
    let defaultIndexSignatureId: String?
    let defaultIndexPackageId: String?

    init(
        selectionStore: HackageSidebarSelectionStore,
        defaultCuratedId: String?,
        defaultIndexSignatureId: String?,
        defaultIndexPackageId: String?
    ) {
        self.selectionStore = selectionStore
        self.defaultCuratedId = defaultCuratedId
        self.defaultIndexSignatureId = defaultIndexSignatureId
        self.defaultIndexPackageId = defaultIndexPackageId
    }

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

// MARK: - Isolated Pure-GPU Scope Visibility Modifier

struct HackageScopeVisibilityModifier: ViewModifier {
    @Environment(AppStateStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let scope: HackageBrowseScope
    let isDetail: Bool

    init(scope: HackageBrowseScope, isDetail: Bool) {
        self.scope = scope
        self.isDetail = isDetail
    }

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

// MARK: - Process-Wide Thread-Safe Syntax Warm Tracker (Zero Cold Highlight Spike on Pre-Mount or Category Switch)

enum HackageSyntaxWarmTracker {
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
