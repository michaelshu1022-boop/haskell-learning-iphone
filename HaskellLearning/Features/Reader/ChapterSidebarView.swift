import Foundation
import SwiftUI
import UIKit

// MARK: - Chapter Sidebar Filter

private enum ChapterFilterKind: String, CaseIterable, Identifiable, Hashable {
    case all
    case bookmarked
    case unread

    var id: String { rawValue }

    var label: String {
        switch self {
        case .all: return "全部"
        case .bookmarked: return "已收藏"
        case .unread: return "未读"
        }
    }
}

// MARK: - Precomputed Lightweight Sidebar Models (Zero `Chapter` Structs or Markdown Parsing in `body`)

private struct ChapterSidebarIndexKey: Equatable, Hashable, Sendable {
    let chapterCount: Int
    let fontScale: ReaderFontScale
    let isHighContrast: Bool
}

private struct PreparedSidebarSectionMeta: Identifiable, Equatable, Sendable {
    let id: String
    let chapterId: Int
    let index: Int
    let indexText: String
    let cleanTitle: String
    let hasInlineMarkdown: Bool
    let attributedTitle: AttributedString
    let accessibilityLabel: String
    let indexKey: ChapterSidebarIndexKey

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.id == rhs.id && lhs.chapterId == rhs.chapterId && lhs.indexKey == rhs.indexKey
    }
}

private struct PreparedSidebarChapterMeta: Identifiable, Equatable, Sendable {
    let id: Int
    let numberText: String
    let title: String
    let subtitle: String
    let readingMinutes: Int
    let readingTimeText: String
    let sectionCount: Int
    let difficulty: String
    let stageTitle: String
    let searchHaystack: String
    let accessibilitySummary: String
    let sections: [PreparedSidebarSectionMeta]
    let indexKey: ChapterSidebarIndexKey

    var hasSections: Bool {
        !sections.isEmpty
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.id == rhs.id && lhs.indexKey == rhs.indexKey
    }
}

private struct PreparedSidebarStageGroup: Identifiable, Equatable, Sendable {
    let id: String
    let stageLabel: String
    let countText: String
    let chapters: [PreparedSidebarChapterMeta]
}

/// Thread-safe static sidebar index cache keyed by `(chapterCount, fontScale, isHighContrast)`.
/// Off-main-thread prewarm populates the other 2 `ReaderFontScale` buckets after launch settle
/// so toggling `A-` / `标准` / `A+` is a 0ms main-thread cache hit.
private enum ChapterSidebarPreparedIndexCache {
    private final class CacheBox: @unchecked Sendable {
        let lock = NSLock()
        var groupsByKey: [ChapterSidebarIndexKey: [PreparedSidebarStageGroup]] = [:]
    }

    private static let cache = CacheBox()

    static func groups(
        from stageGroups: [ChapterStageGroup],
        chapterCount: Int,
        fontScale: ReaderFontScale,
        isHighContrast: Bool
    ) -> [PreparedSidebarStageGroup] {
        guard !stageGroups.isEmpty else { return [] }

        let key = ChapterSidebarIndexKey(
            chapterCount: chapterCount,
            fontScale: fontScale,
            isHighContrast: isHighContrast
        )
        cache.lock.lock()
        if let cached = cache.groupsByKey[key] {
            cache.lock.unlock()
            return cached
        }
        cache.lock.unlock()

        let builtGroups = buildGroups(
            from: stageGroups,
            indexKey: key
        )

        cache.lock.lock()
        if cache.groupsByKey.count >= 8 {
            cache.groupsByKey.removeAll(keepingCapacity: true)
        }
        cache.groupsByKey[key] = builtGroups
        cache.lock.unlock()
        return builtGroups
    }

    /// Calmly builds the remaining `ReaderFontScale` sidebar indices on a background `.utility` core.
    static func prewarmOtherScales(
        stageGroups: [ChapterStageGroup],
        chapterCount: Int,
        activeFontScale: ReaderFontScale,
        isHighContrast: Bool
    ) {
        guard !stageGroups.isEmpty else { return }
        for scale in ReaderFontScale.allCases where scale != activeFontScale {
            let key = ChapterSidebarIndexKey(
                chapterCount: chapterCount,
                fontScale: scale,
                isHighContrast: isHighContrast
            )
            cache.lock.lock()
            let alreadyWarm = cache.groupsByKey[key] != nil
            cache.lock.unlock()
            if alreadyWarm { continue }

            let built = buildGroups(
                from: stageGroups,
                indexKey: key
            )
            cache.lock.lock()
            if cache.groupsByKey.count >= 8 {
                cache.groupsByKey.removeAll(keepingCapacity: true)
            }
            cache.groupsByKey[key] = built
            cache.lock.unlock()
        }
    }

    private static func shortStageTitle(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let range = trimmed.range(of: "·") {
            let suffix = trimmed[range.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
            if !suffix.isEmpty {
                return suffix
            }
        }
        return trimmed
    }

    private static func buildGroups(
        from stageGroups: [ChapterStageGroup],
        indexKey: ChapterSidebarIndexKey
    ) -> [PreparedSidebarStageGroup] {
        let codePointSize = indexKey.fontScale.scaledCodePoints(11.5)
        var builtGroups: [PreparedSidebarStageGroup] = []
        builtGroups.reserveCapacity(stageGroups.count)

        for group in stageGroups {
            var chaptersMeta: [PreparedSidebarChapterMeta] = []
            chaptersMeta.reserveCapacity(group.chapters.count)

            for chapter in group.chapters {
                let preparedSections = buildPreparedSections(
                    for: chapter,
                    codePointSize: codePointSize,
                    indexKey: indexKey
                )
                let readingTimeText = "\(chapter.readingMinutes) 分钟"
                let sectionCount = preparedSections.count
                let subtitle = "\(readingTimeText) · \(sectionCount) 节"
                let sectionHeadings = chapter.sections.map(\.heading).joined(separator: " ")
                let haystack = [
                    chapter.title,
                    chapter.subtitle,
                    chapter.lyahTitle,
                    chapter.partNumber,
                    chapter.formattedNumber,
                    chapter.stageLabel,
                    sectionHeadings
                ].joined(separator: " ").lowercased()

                let summary = "第 \(chapter.id) 章，\(chapter.title)，\(chapter.difficulty)，预计阅读 \(chapter.readingMinutes) 分钟，共 \(sectionCount) 节"

                chaptersMeta.append(
                    PreparedSidebarChapterMeta(
                        id: chapter.id,
                        numberText: chapter.formattedNumber,
                        title: chapter.title,
                        subtitle: subtitle,
                        readingMinutes: chapter.readingMinutes,
                        readingTimeText: readingTimeText,
                        sectionCount: sectionCount,
                        difficulty: chapter.difficulty,
                        stageTitle: chapter.stageLabel,
                        searchHaystack: haystack,
                        accessibilitySummary: summary,
                        sections: preparedSections,
                        indexKey: indexKey
                    )
                )
            }

            builtGroups.append(
                PreparedSidebarStageGroup(
                    id: group.stage,
                    stageLabel: shortStageTitle(group.stageLabel),
                    countText: "\(chaptersMeta.count) 章",
                    chapters: chaptersMeta
                )
            )
        }
        return builtGroups
    }

    private static func buildPreparedSections(
        for chapter: Chapter,
        codePointSize: CGFloat,
        indexKey: ChapterSidebarIndexKey
    ) -> [PreparedSidebarSectionMeta] {
        chapter.sections.enumerated().map { idx, section in
            let cleaned = cleanedSectionOutlineTitle(section.heading)
            let hasInline = cleaned.contains("`") || cleaned.contains("**")
            let attributed = hasInline
                ? EditorialInlineMarkdown.attributedString(
                    cleaned,
                    isHighContrast: indexKey.isHighContrast,
                    codePointSize: codePointSize,
                    showCodeBackground: false
                )
                : AttributedString(cleaned)
            return PreparedSidebarSectionMeta(
                id: section.id,
                chapterId: chapter.id,
                index: idx,
                indexText: String(format: "%02d", idx + 1),
                cleanTitle: cleaned,
                hasInlineMarkdown: hasInline,
                attributedTitle: attributed,
                accessibilityLabel: "第 \(idx + 1) 节：\(cleaned)",
                indexKey: indexKey
            )
        }
    }

    /// Strips redundant leading Chinese numeral prefixes (e.g. "一、", "二、") beside our `01`..`06` index badge.
    private static func cleanedSectionOutlineTitle(_ heading: String) -> String {
        let trimmed = heading.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefixes = ["一、", "二、", "三、", "四、", "五、", "六、", "七、", "八、", "九、", "十、"]
        for prefix in prefixes where trimmed.hasPrefix(prefix) {
            return String(trimmed.dropFirst(prefix.count))
        }
        return trimmed
    }
}

// MARK: - Per-Row Isolated `@Observable` State (Wave 22/23 Proven Pattern)

/// Narrowly-scoped per-chapter observable state so tapping Chapter B while Chapter A is active
/// invalidates ONLY those 2 chapters (18 of 20 chapter rows execute ZERO `body` evaluations).
@MainActor
@Observable
private final class ChapterRowState {
    var isSelected: Bool
    var isExpanded: Bool
    var selectPulseTrigger: Int = 0

    init(isSelected: Bool = false, isExpanded: Bool = false) {
        self.isSelected = isSelected
        self.isExpanded = isExpanded
    }
}

/// Narrowly-scoped per-chapter completion/bookmark leaf state so toggling status updates ONLY
/// the affected chapter's leading badge & trailing icons without touching titles or section rows.
@MainActor
@Observable
private final class ChapterStatusState {
    var isCompleted: Bool
    var isBookmarked: Bool

    init(isCompleted: Bool = false, isBookmarked: Bool = false) {
        self.isCompleted = isCompleted
        self.isBookmarked = isBookmarked
    }
}

/// Narrowly-scoped per-section observable state so tapping or scrolling between sections updates
/// ONLY the 2 transitioning section rows (never the chapter rows or sidebar root).
@MainActor
@Observable
private final class SectionRowState {
    var isActive: Bool

    init(isActive: Bool = false) {
        self.isActive = isActive
    }
}

/// Isolated sidebar selection coordinator & two-phase tap choreography engine.
/// All lookup dictionaries are `@ObservationIgnored` so `ChapterSidebarView.body` NEVER registers
/// a broad dependency on active chapter, expansion, or section changes.
@MainActor
@Observable
private final class ChapterSidebarSelectionStore {
    static let accordionSpring: Animation = .spring(response: 0.24, dampingFraction: 0.86)

    @ObservationIgnored private var chapterStates: [Int: ChapterRowState] = [:]
    @ObservationIgnored private var statusStates: [Int: ChapterStatusState] = [:]
    @ObservationIgnored private var sectionStates: [String: SectionRowState] = [:]

    @ObservationIgnored private(set) var currentChapterId: Int = 1
    @ObservationIgnored private var expandedChapterId: Int? = 1
    @ObservationIgnored private var chapterHasSectionsById: [Int: Bool] = [:]

    @ObservationIgnored private var activeSectionIdByChapter: [Int: String] = [:]
    @ObservationIgnored private var syncedStoreLastReadByChapter: [Int: String] = [:]
    @ObservationIgnored private var syncedCompletedIds: Set<Int> = []
    @ObservationIgnored private var syncedBookmarkedIds: Set<Int> = []
    @ObservationIgnored private var didInitialSync: Bool = false

    @ObservationIgnored private var pendingCommitToken: UInt64 = 0
    @ObservationIgnored private var pendingCommitWorkItem: DispatchWorkItem? = nil
    @ObservationIgnored private var pendingExternalSyncToken: UInt64 = 0
    @ObservationIgnored private var pendingExternalSyncWorkItem: DispatchWorkItem? = nil
    @ObservationIgnored private var chapterOrderIndexById: [Int: Int] = [:]
    @ObservationIgnored private var totalIndexedChapters: Int = 20

    @ObservationIgnored let scrollHelper = SidebarScrollAnchorHelper()
    @ObservationIgnored lazy var actionRouter = ChapterSidebarActionRouter(selectionStore: self)

    func updateChapterOrderIndex(from groups: [PreparedSidebarStageGroup]) {
        var total = 0
        for group in groups {
            total += group.chapters.count
        }
        guard total > 0, chapterOrderIndexById.count != total else { return }
        var map: [Int: Int] = [:]
        map.reserveCapacity(total)
        var idx = 0
        for group in groups {
            for chapter in group.chapters {
                map[chapter.id] = idx
                idx += 1
            }
        }
        chapterOrderIndexById = map
        totalIndexedChapters = total
    }

    func chapterState(for chapterId: Int, hasSections: Bool) -> ChapterRowState {
        chapterHasSectionsById[chapterId] = hasSections
        if let existing = chapterStates[chapterId] {
            return existing
        }
        let isSelected = (chapterId == currentChapterId)
        let isExpanded = isSelected && hasSections && (expandedChapterId == chapterId)
        let created = ChapterRowState(isSelected: isSelected, isExpanded: isExpanded)
        chapterStates[chapterId] = created
        return created
    }

    func statusState(for chapterId: Int) -> ChapterStatusState {
        if let existing = statusStates[chapterId] {
            return existing
        }
        let created = ChapterStatusState(
            isCompleted: syncedCompletedIds.contains(chapterId),
            isBookmarked: syncedBookmarkedIds.contains(chapterId)
        )
        statusStates[chapterId] = created
        return created
    }

    func sectionState(chapterId: Int, sectionId: String) -> SectionRowState {
        let key = sectionKey(chapterId: chapterId, sectionId: sectionId)
        if let existing = sectionStates[key] {
            return existing
        }
        let isActive = (activeSectionIdByChapter[chapterId] == sectionId)
        let created = SectionRowState(isActive: isActive)
        sectionStates[key] = created
        return created
    }

    // MARK: Frame 0 Tactile Chapter Tap + Frame 1 Decoupled Reader Commit

    func handleChapterTap(
        chapterId: Int,
        hasSections: Bool,
        store: AppStateStore?,
        reduceMotion: Bool,
        commitImmediately: Bool = false
    ) {
        chapterHasSectionsById[chapterId] = hasSections
        cancelPendingExternalSync()

        if chapterId == currentChapterId {
            if commitImmediately {
                if let store, store.activeMode != .reader {
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        store.activeMode = .reader
                    }
                }
                return
            }
            toggleExpanded(for: chapterId, hasSections: hasSections, reduceMotion: reduceMotion)
            return
        }

        StudioHaptics.selection()

        let previousChapterId = currentChapterId
        let previousExpandedId = expandedChapterId
        currentChapterId = chapterId
        expandedChapterId = hasSections ? chapterId : nil

        // Frame 0 (synchronous, < 1ms): flip ONLY the 2 affected leaf `ChapterRowState` boxes
        // so highlight & 4-6 lightweight section rows glide at 120fps on the very first vsync.
        let applyVisualTransition = { [self] in
            if let prevBox = chapterStates[previousChapterId] {
                if prevBox.isSelected { prevBox.isSelected = false }
                if prevBox.isExpanded { prevBox.isExpanded = false }
            }
            if let prevExpanded = previousExpandedId,
               prevExpanded != previousChapterId,
               let prevExpBox = chapterStates[prevExpanded],
               prevExpBox.isExpanded {
                prevExpBox.isExpanded = false
            }

            let targetBox = chapterState(for: chapterId, hasSections: hasSections)
            if !targetBox.isSelected { targetBox.isSelected = true }
            if targetBox.isExpanded != hasSections { targetBox.isExpanded = hasSections }
            if !reduceMotion {
                targetBox.selectPulseTrigger &+= 1
            }
        }

        if reduceMotion || commitImmediately {
            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant, applyVisualTransition)
        } else {
            withAnimation(Self.accordionSpring, applyVisualTransition)
        }

        pendingCommitWorkItem?.cancel()
        pendingCommitWorkItem = nil
        pendingCommitToken &+= 1

        if commitImmediately {
            guard let store else { return }
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                if store.activeChapterId != chapterId {
                    store.activeChapterId = chapterId
                }
                if store.activeMode != .reader {
                    store.activeMode = .reader
                }
            }
            return
        }

        // Frame 1 (next runloop turn): commit `store.activeChapterId` asynchronously so sidebar
        // feedback never competes with Reader's transition; supersedes prior tokens on rapid taps.
        let token = pendingCommitToken
        let targetId = chapterId

        let work = DispatchWorkItem { [weak self, weak store] in
            guard let self, self.pendingCommitToken == token else { return }
            self.pendingCommitWorkItem = nil
            guard let store else { return }
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                if store.activeChapterId != targetId {
                    store.activeChapterId = targetId
                }
                if store.activeMode != .reader {
                    store.activeMode = .reader
                }
            }
        }
        pendingCommitWorkItem = work
        DispatchQueue.main.async(execute: work)
    }

    func toggleExpanded(for chapterId: Int, hasSections: Bool, reduceMotion: Bool) {
        guard hasSections else { return }
        StudioHaptics.selection()

        let box = chapterState(for: chapterId, hasSections: hasSections)
        let nextExpanded = !box.isExpanded
        expandedChapterId = nextExpanded ? chapterId : nil

        if reduceMotion {
            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) {
                box.isExpanded = nextExpanded
            }
        } else {
            withAnimation(Self.accordionSpring) {
                box.isExpanded = nextExpanded
            }
        }
    }

    // MARK: Frame 0 Instant Section Tap

    func handleSectionTap(
        chapterId: Int,
        sectionId: String,
        store: AppStateStore?,
        reduceMotion: Bool
    ) {
        StudioHaptics.selection()

        // Cancel any in-flight deferred chapter commit or external sync since section tap commits immediately.
        cancelPendingExternalSync()
        pendingCommitWorkItem?.cancel()
        pendingCommitWorkItem = nil
        pendingCommitToken &+= 1

        if currentChapterId != chapterId {
            applyChapterSelection(to: chapterId, expandIfPossible: true, reduceMotion: reduceMotion)
        }

        setActiveSection(sectionId, for: chapterId, animated: !reduceMotion)

        guard let store else { return }
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            if store.activeMode != .reader {
                store.activeMode = .reader
            }
            store.requestReaderScroll(chapterId: chapterId, anchorId: sectionId)
        }
    }

    // MARK: External Store Synchronization (Deep Links, Hackage/Typeclass Jumps, Scroll Persistence)

    func syncInitialStateIfNeeded(
        activeChapterId: Int,
        pendingRequest: ReaderScrollRequest?
    ) {
        guard !didInitialSync else { return }
        didInitialSync = true

        let targetChapterId = pendingRequest?.chapterId ?? activeChapterId
        if targetChapterId != currentChapterId {
            applyChapterSelection(to: targetChapterId, expandIfPossible: true, reduceMotion: true)
            scheduleExternalScrollIfNeeded(for: targetChapterId)
        } else if let box = chapterStates[targetChapterId] {
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                if !box.isSelected { box.isSelected = true }
                let canExpand = chapterHasSectionsById[targetChapterId] ?? true
                if canExpand && !box.isExpanded {
                    box.isExpanded = true
                    expandedChapterId = targetChapterId
                }
            }
        }

        if let pendingRequest {
            setActiveSection(pendingRequest.anchorId, for: pendingRequest.chapterId, animated: false)
        }
    }

    func syncExternalActiveChapter(_ newChapterId: Int) {
        // Ignore stale notifications while a newer user sidebar tap commit is in flight.
        guard pendingCommitWorkItem == nil else { return }
        guard newChapterId != currentChapterId else {
            cancelPendingExternalSync()
            return
        }

        // Defer sidebar accordion update & off-screen snap until AFTER Reader's 240ms GPU
        // chapter-switch transition settles, preventing main-thread layout collision on Frame 0
        // and canceling superseded updates during rapid switching.
        scheduleDeferredExternalSync(chapterId: newChapterId, sectionId: nil)
    }

    func syncExternalScrollRequest(_ request: ReaderScrollRequest) {
        guard pendingCommitWorkItem == nil else { return }
        if request.chapterId == currentChapterId && activeSectionIdByChapter[request.chapterId] == request.anchorId {
            return
        }
        scheduleDeferredExternalSync(chapterId: request.chapterId, sectionId: request.anchorId)
    }

    private func cancelPendingExternalSync() {
        pendingExternalSyncWorkItem?.cancel()
        pendingExternalSyncWorkItem = nil
        pendingExternalSyncToken &+= 1
    }

    private func scheduleDeferredExternalSync(chapterId: Int, sectionId: String?) {
        pendingExternalSyncWorkItem?.cancel()
        pendingExternalSyncToken &+= 1
        let token = pendingExternalSyncToken

        let work = DispatchWorkItem { [weak self] in
            guard let self, self.pendingExternalSyncToken == token else { return }
            self.pendingExternalSyncWorkItem = nil
            guard self.pendingCommitWorkItem == nil else { return }

            let chapterChanged = (chapterId != self.currentChapterId)
            if chapterChanged {
                // Non-animated single-frame swap after Reader settles (zero spring frames / zero hitch).
                self.applyChapterSelection(to: chapterId, expandIfPossible: true, reduceMotion: true)
            }
            if let sectionId {
                self.setActiveSection(sectionId, for: chapterId, animated: false)
            }
            if chapterChanged {
                self.scheduleExternalScrollIfNeeded(for: chapterId)
            }
        }
        pendingExternalSyncWorkItem = work
        // 450ms settle debounce coalesces rapid external/keyboard switches cleanly so only the
        // final resting chapter expands & snaps with zero mid-switch accordion reflows.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: work)
    }

    private func scheduleExternalScrollIfNeeded(for chapterId: Int) {
        let index = chapterOrderIndexById[chapterId] ?? max(0, chapterId - 1)
        scrollHelper.snapChapterIntoViewIfNeeded(
            chapterIndex: index,
            totalChapters: totalIndexedChapters
        )
    }

    func syncChapterStatuses(completedIds: Set<Int>, bookmarkedIds: Set<Int>) {
        let completedDelta = syncedCompletedIds.symmetricDifference(completedIds)
        let bookmarkedDelta = syncedBookmarkedIds.symmetricDifference(bookmarkedIds)
        guard !completedDelta.isEmpty || !bookmarkedDelta.isEmpty else { return }

        let affectedIds = completedDelta.union(bookmarkedDelta)
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            for chapterId in affectedIds {
                guard let statusBox = statusStates[chapterId] else { continue }
                let nextCompleted = completedIds.contains(chapterId)
                let nextBookmarked = bookmarkedIds.contains(chapterId)
                if statusBox.isCompleted != nextCompleted {
                    statusBox.isCompleted = nextCompleted
                }
                if statusBox.isBookmarked != nextBookmarked {
                    statusBox.isBookmarked = nextBookmarked
                }
            }
        }

        syncedCompletedIds = completedIds
        syncedBookmarkedIds = bookmarkedIds
    }

    func syncLastReadSections(_ newMap: [Int: String], isInitialSync: Bool = false) {
        guard newMap != syncedStoreLastReadByChapter else { return }

        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            for (chapterId, newSectionId) in newMap {
                if syncedStoreLastReadByChapter[chapterId] != newSectionId {
                    if isInitialSync && activeSectionIdByChapter[chapterId] != nil {
                        continue
                    }
                    setActiveSection(newSectionId, for: chapterId, animated: false)
                }
            }
            for chapterId in syncedStoreLastReadByChapter.keys where newMap[chapterId] == nil {
                setActiveSection(nil, for: chapterId, animated: false)
            }
        }

        syncedStoreLastReadByChapter = newMap
    }

    // MARK: Private Helpers

    private func applyChapterSelection(
        to chapterId: Int,
        expandIfPossible: Bool,
        reduceMotion: Bool
    ) {
        let previousChapterId = currentChapterId
        let previousExpandedId = expandedChapterId
        let hasSections = chapterHasSectionsById[chapterId] ?? true
        let shouldExpand = expandIfPossible && hasSections

        currentChapterId = chapterId
        expandedChapterId = shouldExpand ? chapterId : nil

        let mutate = { [self] in
            if let prevBox = chapterStates[previousChapterId] {
                if prevBox.isSelected { prevBox.isSelected = false }
                if prevBox.isExpanded { prevBox.isExpanded = false }
            }
            if let prevExpanded = previousExpandedId,
               prevExpanded != previousChapterId,
               let prevExpBox = chapterStates[prevExpanded],
               prevExpBox.isExpanded {
                prevExpBox.isExpanded = false
            }

            let targetBox = chapterState(for: chapterId, hasSections: hasSections)
            if !targetBox.isSelected { targetBox.isSelected = true }
            if targetBox.isExpanded != shouldExpand { targetBox.isExpanded = shouldExpand }
        }

        if reduceMotion {
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx, mutate)
        } else {
            withAnimation(Self.accordionSpring, mutate)
        }
    }

    private func setActiveSection(_ sectionId: String?, for chapterId: Int, animated: Bool) {
        let previousSectionId = activeSectionIdByChapter[chapterId]
        guard previousSectionId != sectionId else { return }

        activeSectionIdByChapter[chapterId] = sectionId

        let mutate = { [self] in
            if let previousSectionId,
               let oldBox = sectionStates[sectionKey(chapterId: chapterId, sectionId: previousSectionId)],
               oldBox.isActive {
                oldBox.isActive = false
            }
            if let sectionId {
                let newBox = sectionState(chapterId: chapterId, sectionId: sectionId)
                if !newBox.isActive {
                    newBox.isActive = true
                }
            }
        }

        if animated {
            withAnimation(.easeOut(duration: 0.14), mutate)
        } else {
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx, mutate)
        }
    }

    private func sectionKey(chapterId: Int, sectionId: String) -> String {
        "\(chapterId)::\(sectionId)"
    }
}

// MARK: - Reference-Stable Action Router (Zero Fresh Closures in `Equatable` Rows)

@MainActor
private final class ChapterSidebarActionRouter {
    weak var store: AppStateStore?
    private unowned let selectionStore: ChapterSidebarSelectionStore
    var reduceMotion: Bool = false
    var isCompactSidebarSheet: Bool = false
    var dismissCompactDirectorySheet: (() -> Void)?
    var openChapterWindow: ((Int) -> Void)?

    init(selectionStore: ChapterSidebarSelectionStore) {
        self.selectionStore = selectionStore
    }

    func bind(
        store: AppStateStore,
        reduceMotion: Bool,
        isCompactSidebarSheet: Bool,
        dismissCompactDirectorySheet: (() -> Void)?,
        openChapterWindow: @escaping (Int) -> Void
    ) {
        self.store = store
        self.reduceMotion = reduceMotion
        self.isCompactSidebarSheet = isCompactSidebarSheet
        self.dismissCompactDirectorySheet = dismissCompactDirectorySheet
        self.openChapterWindow = openChapterWindow
    }

    func selectChapter(id: Int, hasSections: Bool) {
        selectionStore.handleChapterTap(
            chapterId: id,
            hasSections: hasSections,
            store: store,
            reduceMotion: reduceMotion,
            commitImmediately: isCompactSidebarSheet
        )
        if isCompactSidebarSheet {
            dismissCompactDirectorySheet?()
        }
    }

    func toggleExpand(chapterId: Int, hasSections: Bool) {
        selectionStore.toggleExpanded(
            for: chapterId,
            hasSections: hasSections,
            reduceMotion: reduceMotion
        )
    }

    func selectSection(chapterId: Int, sectionId: String) {
        selectionStore.handleSectionTap(
            chapterId: chapterId,
            sectionId: sectionId,
            store: store,
            reduceMotion: reduceMotion
        )
        dismissCompactDirectorySheet?()
    }

    func toggleCompleted(chapterId: Int, title: String) {
        guard let store else { return }
        let willBeCompleted = !store.completedChapterIds.contains(chapterId)
        if willBeCompleted {
            StudioHaptics.success()
        } else {
            StudioHaptics.tap()
        }
        store.toggleChapterCompleted(chapterId, chapterTitle: title)
    }

    func toggleBookmarked(chapterId: Int, numberText: String) {
        guard let store else { return }
        StudioHaptics.tap()
        let nowBookmarked = store.toggleChapterBookmarked(chapterId)
        StudioBookmarkFeedback.showHud(
            store: store,
            isBookmarked: nowBookmarked,
            addedMessage: "第 \(numberText) 章已夹好书签！",
            removedMessage: "已取下第 \(numberText) 章书签"
        )
    }

    func openInNewWindow(chapterId: Int) {
        StudioHaptics.tap()
        openChapterWindow?(chapterId)
    }
}

// MARK: - Pre-Blended 100% Opaque Adaptive Sidebar Fills (Zero Transparency Layers During 120Hz Scroll)

private enum SidebarOpaqueColors {
    private static func dynamicOpaque(light: UInt32, dark: UInt32) -> Color {
        let l = UIColor(
            red: CGFloat((light >> 16) & 0xFF) / 255.0,
            green: CGFloat((light >> 8) & 0xFF) / 255.0,
            blue: CGFloat(light & 0xFF) / 255.0,
            alpha: 1.0
        )
        let d = UIColor(
            red: CGFloat((dark >> 16) & 0xFF) / 255.0,
            green: CGFloat((dark >> 8) & 0xFF) / 255.0,
            blue: CGFloat(dark & 0xFF) / 255.0,
            alpha: 1.0
        )
        return Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? d : l
        })
    }

    static let selectedRowStd = dynamicOpaque(light: 0xE2E4EB, dark: 0x1D2436)
    static let selectedRowHC = dynamicOpaque(light: 0xD5D8E5, dark: 0x2E3649)

    static let activeSectionStd = dynamicOpaque(light: 0xE6E7EC, dark: 0x1A1F2F)
    static let activeSectionHC = dynamicOpaque(light: 0xDDDEE7, dark: 0x272D3C)

    static let completedBadgeStd = dynamicOpaque(light: 0xE3E9E3, dark: 0x152727)
    static let completedBadgeHC = dynamicOpaque(light: 0xD5DED7, dark: 0x213A37)

    static let inactiveSectionRailStd = dynamicOpaque(light: 0xDFDEDB, dark: 0x23262C)
    static let inactiveSectionRailHC = dynamicOpaque(light: 0xBCBBB9, dark: 0x484B51)

    static func selectedRowFill(isHighContrast: Bool) -> Color {
        isHighContrast ? selectedRowHC : selectedRowStd
    }

    static func activeSectionFill(isHighContrast: Bool) -> Color {
        isHighContrast ? activeSectionHC : activeSectionStd
    }

    static func completedBadgeFill(isHighContrast: Bool) -> Color {
        isHighContrast ? completedBadgeHC : completedBadgeStd
    }

    static func inactiveSectionRail(isHighContrast: Bool) -> Color {
        isHighContrast ? inactiveSectionRailHC : inactiveSectionRailStd
    }
}

// MARK: - Chapter Sidebar View (120fps Opaque Flat ScrollView + Isolated Per-Row State)

public struct ChapterSidebarView: View {
    // Kept as a non-tracking `let` solely for backwards-compatible initializer parity;
    // section navigation commits directly via `store.requestReaderScroll(chapterId:anchorId:)`.
    private let legacySelectedSectionId: Binding<String?>

    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.isCompactSidebarSheet) private var isCompactSidebarSheet
    @Environment(\.dismissCompactDirectorySheet) private var dismissCompactDirectorySheet

    @State private var searchText: String = ""
    @State private var activeFilterId: String = ChapterFilterKind.all.rawValue
    @State private var cachedFilteredGroups: [PreparedSidebarStageGroup] = []
    @State private var selectionStore = ChapterSidebarSelectionStore()

    public init(selectedSectionId: Binding<String?> = .constant(nil)) {
        self.legacySelectedSectionId = selectedSectionId
    }

    private var activeFilter: ChapterFilterKind {
        ChapterFilterKind(rawValue: activeFilterId) ?? .all
    }

    private var isUnfiltered: Bool {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && activeFilter == .all
    }

    private var basePreparedGroups: [PreparedSidebarStageGroup] {
        ChapterSidebarPreparedIndexCache.groups(
            from: repository.chapterStageGroups,
            chapterCount: repository.chapters.count,
            fontScale: fontScale,
            isHighContrast: palette.isHighContrast
        )
    }

    private var displayedGroups: [PreparedSidebarStageGroup] {
        if isUnfiltered {
            return basePreparedGroups
        }
        return cachedFilteredGroups
    }

    /// Deliberately avoids reading `store.completedChapterCount` or `store.bookmarkedChapterIds`
    /// while unfiltered so bookmark/completion/font-scale updates never trigger redundant filter tasks.
    private var filterSignature: String {
        if isUnfiltered {
            return "all"
        }
        let baseSig = "\(repository.chapters.count)|\(fontScale.rawValue)|\(palette.isHighContrast)"
        return "\(searchText)|\(activeFilterId)|\(baseSig)|\(store.completedChapterCount)|\(store.bookmarkedChapterIds.count)"
    }

    private var prewarmSignature: String {
        "\(repository.chapters.count)|\(palette.isHighContrast)"
    }

    public var body: some View {
        let groups = displayedGroups
        let firstGroupId = groups.first?.id
        let isCompactLandscape = verticalSizeClass == .compact

        VStack(spacing: 0) {
            // Pinned top header keeps `StudioLiquidFilterChipBar` (offscreen `.mask`, nested horizontal
            // `ScrollView`, and `.onGeometryChange`) completely outside the vertical scrolling TOC!
            StudioSearchTransitionGuard { onFocusTransitionChange in
                VStack(alignment: .leading, spacing: isCompactLandscape ? 5 : 8) {
                    ChapterSidebarSearchBar(
                        text: $searchText,
                        onFocusTransitionChange: onFocusTransitionChange
                    )

                    ChapterSidebarHeaderPanel(
                        totalChapters: repository.chapters.count,
                        activeFilterId: $activeFilterId
                    )
                }
                .padding(.horizontal, 12)
                .padding(.top, isCompactLandscape ? 4 : (isCompactSidebarSheet ? 6 : 8))
                .padding(.bottom, isCompactLandscape ? 5 : 8)
            }

            HairlineDivider()

            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 0) {
                    if !repository.isCoreLoaded && groups.isEmpty {
                        HStack(spacing: 10) {
                            ProgressView()
                                .tint(palette.accent)
                            Text("正在翻开精读目录…")
                                .font(EditorialFonts.scaledCaption(fontScale))
                                .foregroundStyle(palette.secondaryInk)
                        }
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 28)
                    } else if groups.isEmpty {
                        let hasSearchQuery = !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        let emptyTitle: String = {
                            if hasSearchQuery {
                                return CompanionVoice.emptySearchTitle(domain: "20 章目录")
                            }
                            switch activeFilter {
                            case .bookmarked:
                                return "书签夹还空着呢"
                            case .unread:
                                return "20 章全读完啦！"
                            case .all:
                                return CompanionVoice.emptySearchTitle(domain: "20 章目录")
                            }
                        }()
                        let emptySubtitle: String = {
                            if hasSearchQuery {
                                return CompanionVoice.emptySearchSubtitle(hint: "比如搜 Monad、递归或类型类")
                            }
                            switch activeFilter {
                            case .bookmarked:
                                return "读到喜欢的章节，点一下右上角小丝带就能夹进来！"
                            case .unread:
                                return "未读列表已经清空，整本 Haskell 专著都被你啃透啦！"
                            case .all:
                                return CompanionVoice.emptySearchSubtitle(hint: "试试清空筛选看看全部章节")
                            }
                        }()
                        VStack(spacing: 12) {
                            StudioEmptyStateLottieView(size: 64)

                            Text(emptyTitle)
                                .font(EditorialFonts.scaled(14, weight: .semibold, scale: fontScale))
                                .foregroundStyle(palette.secondaryInk)
                                .multilineTextAlignment(.center)

                            Text(emptySubtitle)
                                .font(EditorialFonts.scaled(12, scale: fontScale))
                                .foregroundStyle(palette.mutedInk)
                                .multilineTextAlignment(.center)

                            Button("看回全部章节") {
                                StudioHaptics.tap()
                                searchText = ""
                                activeFilterId = ChapterFilterKind.all.rawValue
                            }
                            .buttonStyle(EditorialOutlineButtonStyle(compact: true))
                            .frame(minHeight: EditorialMetrics.minTapTarget)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 20)
                        .padding(.vertical, isCompactLandscape ? 20 : 36)
                    } else {
                        ForEach(groups) { group in
                            ChapterSidebarStageSection(
                                group: group,
                                isFirstGroup: group.id == firstGroupId,
                                selectionStore: selectionStore,
                                actionRouter: selectionStore.actionRouter,
                                palette: palette,
                                fontScale: fontScale,
                                legibilityWeight: legibilityWeight,
                                reduceMotion: reduceMotion
                            )
                        }
                    }
                }
                .padding(.top, 4)
                .padding(.bottom, 24)
                .studioSidebarFilterSettle(trigger: activeFilterId, reduceMotion: reduceMotion)
                .background {
                    SidebarScrollViewProbe(
                        helper: selectionStore.scrollHelper,
                        backgroundUIColor: UIColor(palette.sidebarBackground)
                    )
                }
            }
            .background(palette.sidebarBackground)
            .scrollDismissesKeyboard(.interactively)
            .background {
                // Isolated zero-layout observers keep `store.activeChapterId`,
                // `store.completedChapterIds`, `store.bookmarkedChapterIds`, and
                // `store.lastReadSectionIdByChapter` completely out of `ChapterSidebarView.body`.
                ChapterSidebarActiveChapterObserver(selectionStore: selectionStore)
                ChapterSidebarStatusSyncObserver(selectionStore: selectionStore)
                ChapterSidebarLastReadSyncObserver(selectionStore: selectionStore)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.sidebarBackground.ignoresSafeArea())
        .onAppear {
            selectionStore.updateChapterOrderIndex(from: basePreparedGroups)
        }
        .onChange(of: repository.chapters.count) { _, _ in
            selectionStore.updateChapterOrderIndex(from: basePreparedGroups)
        }
        .task(id: prewarmSignature) {
            let stageGroups = repository.chapterStageGroups
            let chapterCount = repository.chapters.count
            guard !stageGroups.isEmpty else { return }
            let activeScale = fontScale
            let highContrast = palette.isHighContrast
            // Wait calmly past initial launch paint before prewarming the other 2 font scales off-main-thread.
            try? await Task.sleep(nanoseconds: 950_000_000)
            guard !Task.isCancelled else { return }
            await Task.detached(priority: .utility) {
                ChapterSidebarPreparedIndexCache.prewarmOtherScales(
                    stageGroups: stageGroups,
                    chapterCount: chapterCount,
                    activeFontScale: activeScale,
                    isHighContrast: highContrast
                )
            }.value
        }
        .task(id: filterSignature) {
            let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                try? await Task.sleep(nanoseconds: 90_000_000)
                guard !Task.isCancelled else { return }
            }
            rebuildFilteredGroups()
        }
    }

    private func rebuildFilteredGroups() {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filter = activeFilter

        if query.isEmpty && filter == .all {
            if !cachedFilteredGroups.isEmpty {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    cachedFilteredGroups = []
                }
            }
            return
        }

        let bookmarked = store.bookmarkedChapterIds
        let completed = store.completedChapterIds
        let sourceGroups = basePreparedGroups

        var filtered: [PreparedSidebarStageGroup] = []
        filtered.reserveCapacity(sourceGroups.count)

        for group in sourceGroups {
            let matched = group.chapters.filter { chapter in
                switch filter {
                case .all:
                    break
                case .bookmarked:
                    guard bookmarked.contains(chapter.id) else { return false }
                case .unread:
                    guard !completed.contains(chapter.id) else { return false }
                }

                guard !query.isEmpty else { return true }
                return chapter.searchHaystack.contains(query)
            }

            if !matched.isEmpty {
                filtered.append(
                    PreparedSidebarStageGroup(
                        id: group.id,
                        stageLabel: group.stageLabel,
                        countText: "\(matched.count) 章",
                        chapters: matched
                    )
                )
            }
        }

        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            cachedFilteredGroups = filtered
        }
    }
}

// MARK: - Isolated Zero-Layout Store Observers

private struct ChapterSidebarActiveChapterObserver: View {
    let selectionStore: ChapterSidebarSelectionStore

    @Environment(AppStateStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isCompactSidebarSheet) private var isCompactSidebarSheet
    @Environment(\.dismissCompactDirectorySheet) private var dismissCompactDirectorySheet
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let activeChapterId = store.activeChapterId
        let scrollRequestNonce = store.readerScrollRequest?.nonce

        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                selectionStore.actionRouter.bind(
                    store: store,
                    reduceMotion: reduceMotion,
                    isCompactSidebarSheet: isCompactSidebarSheet,
                    dismissCompactDirectorySheet: dismissCompactDirectorySheet,
                    openChapterWindow: { chapterId in
                        openWindow(id: "chapter-window", value: chapterId)
                    }
                )
                selectionStore.syncInitialStateIfNeeded(
                    activeChapterId: activeChapterId,
                    pendingRequest: store.readerScrollRequest
                )
            }
            .onChange(of: reduceMotion) { _, newValue in
                selectionStore.actionRouter.reduceMotion = newValue
            }
            .onChange(of: isCompactSidebarSheet) { _, newValue in
                selectionStore.actionRouter.isCompactSidebarSheet = newValue
                selectionStore.actionRouter.dismissCompactDirectorySheet = dismissCompactDirectorySheet
            }
            .onChange(of: activeChapterId) { _, newChapterId in
                selectionStore.syncExternalActiveChapter(newChapterId)
            }
            .onChange(of: scrollRequestNonce) { _, _ in
                if let request = store.readerScrollRequest {
                    selectionStore.syncExternalScrollRequest(request)
                }
            }
    }
}

/// Zero-KVO, zero-callback helper holding a weak reference to the sidebar's `UIScrollView`.
/// External chapter jumps snap off-screen chapters directly via `UIScrollView.setContentOffset(..., animated: false)`
/// in <0.1ms (ZERO `ScrollViewReader` layout pass and ZERO `UIScrollViewScrollAnimation` ticks).
@MainActor
private final class SidebarScrollAnchorHelper {
    weak var scrollView: UIScrollView?
    private var pendingSnap: (chapterIndex: Int, totalChapters: Int)? = nil

    func snapChapterIntoViewIfNeeded(chapterIndex: Int, totalChapters: Int) {
        guard totalChapters > 0 else { return }
        guard let scrollView,
              scrollView.bounds.height > 120,
              scrollView.contentSize.height > 0 else {
            pendingSnap = (chapterIndex, totalChapters)
            return
        }
        pendingSnap = nil

        let viewportHeight = scrollView.bounds.height
        let contentHeight = scrollView.contentSize.height
        guard contentHeight > viewportHeight else { return }

        let topInset = scrollView.adjustedContentInset.top
        let bottomInset = scrollView.adjustedContentInset.bottom
        let minY = -topInset
        let maxY = max(minY, contentHeight - viewportHeight + bottomInset)

        let headerHeight: CGFloat = 8
        let usableHeight = max(contentHeight - headerHeight - 24, CGFloat(totalChapters) * 56)
        let estimatedCenterY = headerHeight + (CGFloat(chapterIndex) + 0.5) * (usableHeight / CGFloat(totalChapters))

        let visibleTop = scrollView.contentOffset.y + topInset + 36
        let visibleBottom = scrollView.contentOffset.y + viewportHeight - 64
        guard estimatedCenterY < visibleTop || estimatedCenterY > visibleBottom else {
            return
        }

        let targetY = min(max(estimatedCenterY - viewportHeight * 0.42, minY), maxY)
        guard abs(targetY - scrollView.contentOffset.y) > 4 else { return }
        scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: targetY), animated: false)
    }

    func flushPendingSnapIfReady() {
        guard let pending = pendingSnap else { return }
        snapChapterIntoViewIfNeeded(chapterIndex: pending.chapterIndex, totalChapters: pending.totalChapters)
    }
}

private struct SidebarScrollViewProbe: UIViewRepresentable {
    let helper: SidebarScrollAnchorHelper
    let backgroundUIColor: UIColor

    func makeUIView(context: Context) -> ProbeView {
        let view = ProbeView()
        view.helper = helper
        view.backgroundUIColor = backgroundUIColor
        view.isHidden = true
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ uiView: ProbeView, context: Context) {
        uiView.helper = helper
        uiView.backgroundUIColor = backgroundUIColor
        uiView.attachIfNeeded()
        uiView.applyOpaqueScrollStyle()
    }

    final class ProbeView: UIView {
        weak var helper: SidebarScrollAnchorHelper?
        var backgroundUIColor: UIColor = .systemBackground

        override init(frame: CGRect) {
            super.init(frame: frame)
            registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (self: ProbeView, _) in
                self.applyOpaqueScrollStyle()
            }
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            attachIfNeeded()
            applyOpaqueScrollStyle()
        }

        override func didMoveToSuperview() {
            super.didMoveToSuperview()
            attachIfNeeded()
            applyOpaqueScrollStyle()
        }

        func applyOpaqueScrollStyle() {
            guard let scrollView = helper?.scrollView else { return }
            scrollView.backgroundColor = backgroundUIColor
            if !scrollView.isOpaque {
                scrollView.isOpaque = true
            }
            if !scrollView.canCancelContentTouches {
                scrollView.canCancelContentTouches = true
            }
        }

        func attachIfNeeded() {
            guard let helper, helper.scrollView == nil else { return }
            var cursor = superview
            while let current = cursor {
                if let scrollView = current as? UIScrollView {
                    helper.scrollView = scrollView
                    scrollView.backgroundColor = backgroundUIColor
                    scrollView.isOpaque = true
                    scrollView.canCancelContentTouches = true
                    DispatchQueue.main.async { [weak helper] in
                        helper?.flushPendingSnapIfReady()
                    }
                    return
                }
                cursor = current.superview
            }
        }
    }
}

private struct ChapterSidebarStatusSyncObserver: View {
    let selectionStore: ChapterSidebarSelectionStore
    @Environment(AppStateStore.self) private var store

    var body: some View {
        let completedIds = store.completedChapterIds
        let bookmarkedIds = store.bookmarkedChapterIds

        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                selectionStore.syncChapterStatuses(
                    completedIds: completedIds,
                    bookmarkedIds: bookmarkedIds
                )
            }
            .onChange(of: completedIds) { _, newCompleted in
                selectionStore.syncChapterStatuses(
                    completedIds: newCompleted,
                    bookmarkedIds: store.bookmarkedChapterIds
                )
            }
            .onChange(of: bookmarkedIds) { _, newBookmarked in
                selectionStore.syncChapterStatuses(
                    completedIds: store.completedChapterIds,
                    bookmarkedIds: newBookmarked
                )
            }
    }
}

private struct ChapterSidebarLastReadSyncObserver: View {
    let selectionStore: ChapterSidebarSelectionStore
    @Environment(AppStateStore.self) private var store

    var body: some View {
        let lastReadMap = store.lastReadSectionIdByChapter

        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                selectionStore.syncLastReadSections(lastReadMap, isInitialSync: true)
            }
            .onChange(of: lastReadMap) { _, newMap in
                selectionStore.syncLastReadSections(newMap, isInitialSync: false)
            }
    }
}

// MARK: - Calm Lightweight Sidebar Header (120fps Liquid Filter Chip Bar)

private struct ChapterSidebarHeaderPanel: View {
    let totalChapters: Int
    @Binding var activeFilterId: String

    @Environment(AppStateStore.self) private var store

    var body: some View {
        let completedCount = store.completedChapterCount
        let bookmarkedCount = store.bookmarkedChapterIds.count
        let unreadCount = max(0, totalChapters - completedCount)

        // Pure-GPU 120fps liquid-glide filter chips (全部 | 已收藏 | 未读, ZERO matchedGeometryEffect)
        StudioLiquidFilterChipBar(
            items: ChapterFilterKind.allCases,
            selection: activeFilterId,
            title: \.label,
            badgeCount: { kind in
                switch kind {
                case .all: return totalChapters
                case .bookmarked: return bookmarkedCount
                case .unread: return unreadCount
                }
            },
            accessibilityId: { "chapter_filter_\($0.rawValue)" },
            onSelect: { kind in
                guard activeFilterId != kind.rawValue else { return }
                activeFilterId = kind.rawValue
            }
        )
        .padding(.vertical, 2)
    }
}

// MARK: - Stage Section & Per-Chapter Isolated Block

/// Zero-`@Environment`, single-pass stage section header (no `.minimumScaleFactor` double-pass text fitting).
private struct ChapterSidebarStageHeaderLeaf: View, Equatable {
    let stageLabel: String
    let countText: String
    let palette: EditorialPalette
    let fontScale: ReaderFontScale

    var body: some View {
        Text(stageLabel)
            .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
            .foregroundStyle(palette.mutedInk)
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct ChapterSidebarStageSection: View {
    let group: PreparedSidebarStageGroup
    let isFirstGroup: Bool
    let selectionStore: ChapterSidebarSelectionStore
    let actionRouter: ChapterSidebarActionRouter
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?
    let reduceMotion: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ChapterSidebarStageHeaderLeaf(
                stageLabel: group.stageLabel,
                countText: group.countText,
                palette: palette,
                fontScale: fontScale
            )
            .equatable()
            .padding(.horizontal, 14)
            .padding(.top, isFirstGroup ? 6 : 16)
            .padding(.bottom, 4)

            ForEach(group.chapters) { chapterMeta in
                ChapterSidebarChapterBlock(
                    meta: chapterMeta,
                    rowState: selectionStore.chapterState(
                        for: chapterMeta.id,
                        hasSections: chapterMeta.hasSections
                    ),
                    statusState: selectionStore.statusState(for: chapterMeta.id),
                    selectionStore: selectionStore,
                    actionRouter: actionRouter,
                    palette: palette,
                    fontScale: fontScale,
                    legibilityWeight: legibilityWeight,
                    reduceMotion: reduceMotion
                )
            }
        }
    }
}

/// Observes ONLY its own `ChapterRowState` leaf box (`isSelected`, `isExpanded`).
/// Tapping another chapter never touches this block unless it is the outgoing or incoming chapter.
private struct ChapterSidebarChapterBlock: View {
    let meta: PreparedSidebarChapterMeta
    let rowState: ChapterRowState
    let statusState: ChapterStatusState
    let selectionStore: ChapterSidebarSelectionStore
    let actionRouter: ChapterSidebarActionRouter
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?
    let reduceMotion: Bool

    var body: some View {
        let isSelected = rowState.isSelected
        let isExpanded = rowState.isExpanded
        let selectPulseTrigger = rowState.selectPulseTrigger

        VStack(alignment: .leading, spacing: 0) {
            ChapterSidebarChapterRow(
                meta: meta,
                isSelected: isSelected,
                isExpanded: isExpanded,
                selectPulseTrigger: selectPulseTrigger,
                statusState: statusState,
                actionRouter: actionRouter,
                palette: palette,
                fontScale: fontScale,
                legibilityWeight: legibilityWeight,
                reduceMotion: reduceMotion
            )
            .equatable()
            .padding(.horizontal, 8)

            if isExpanded && meta.hasSections {
                ChapterSidebarSectionList(
                    chapterId: meta.id,
                    sections: meta.sections,
                    selectionStore: selectionStore,
                    actionRouter: actionRouter,
                    palette: palette,
                    fontScale: fontScale,
                    legibilityWeight: legibilityWeight,
                    reduceMotion: reduceMotion
                )
                .transition(
                    reduceMotion
                        ? .identity
                        : .opacity.combined(with: .scale(scale: 0.985, anchor: .top))
                )
            }
        }
    }
}

// MARK: - Equatable Chapter Row + Isolated Status Leaves

private struct ChapterSidebarChapterRow: View, Equatable {
    let meta: PreparedSidebarChapterMeta
    let isSelected: Bool
    let isExpanded: Bool
    let selectPulseTrigger: Int
    let statusState: ChapterStatusState
    let actionRouter: ChapterSidebarActionRouter
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?
    let reduceMotion: Bool

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.meta == rhs.meta
            && lhs.isSelected == rhs.isSelected
            && lhs.isExpanded == rhs.isExpanded
            && lhs.selectPulseTrigger == rhs.selectPulseTrigger
            && lhs.statusState === rhs.statusState
            && lhs.actionRouter === rhs.actionRouter
            && lhs.palette == rhs.palette
            && lhs.fontScale == rhs.fontScale
            && lhs.legibilityWeight == rhs.legibilityWeight
            && lhs.reduceMotion == rhs.reduceMotion
    }

    var body: some View {
        HStack(alignment: .center, spacing: 4) {
            Button {
                actionRouter.selectChapter(id: meta.id, hasSections: meta.hasSections)
            } label: {
                HStack(alignment: .center, spacing: 8) {
                    ChapterSidebarNumberBadge(
                        numberText: meta.numberText,
                        isSelected: isSelected,
                        statusState: statusState,
                        palette: palette
                    )

                    ChapterSidebarChapterTitleColumn(
                        title: meta.title,
                        subtitle: meta.subtitle,
                        accessibilitySummary: meta.accessibilitySummary,
                        isSelected: isSelected,
                        palette: palette,
                        fontScale: fontScale,
                        legibilityWeight: legibilityWeight
                    )
                    .equatable()

                    ChapterSidebarStatusBadges(
                        chapterId: meta.id,
                        statusState: statusState,
                        palette: palette,
                        reduceMotion: reduceMotion
                    )
                }
                .padding(.leading, 9)
                .padding(.trailing, (isSelected && meta.hasSections) ? 2 : 9)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(StudioSidebarRowButtonStyle(reduceMotion: reduceMotion))
            .accessibilityHint("轻点阅读本章，长按或右键打开章节操作菜单")
            .accessibilityAddTraits(isSelected ? .isSelected : [])

            if isSelected && meta.hasSections {
                Button {
                    actionRouter.toggleExpand(chapterId: meta.id, hasSections: meta.hasSections)
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.accent)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .frame(width: 30, height: EditorialMetrics.minTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                .accessibilityLabel(isExpanded ? "折叠本章小节目录" : "展开本章小节目录")
            }
        }
        .background {
            if isSelected {
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(SidebarOpaqueColors.selectedRowFill(isHighContrast: palette.isHighContrast))
            }
        }
        .overlay(alignment: .leading) {
            ZStack {
                StudioSidebarSelectionRail(
                    isSelected: isSelected,
                    reduceMotion: reduceMotion,
                    accentColor: palette.accent
                )
                StudioSidebarSelectPulse(
                    trigger: selectPulseTrigger,
                    reduceMotion: reduceMotion,
                    accentColor: palette.accent
                )
            }
            .padding(.leading, 2.5)
        }
        .contextMenu {
            ChapterSidebarContextMenuContent(
                meta: meta,
                statusState: statusState,
                actionRouter: actionRouter
            )
        }
    }
}

private struct ChapterSidebarChapterTitleColumn: View, Equatable {
    let title: String
    let subtitle: String
    let accessibilitySummary: String
    let isSelected: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?

    var body: some View {
        Text(title)
            .font(
                EditorialFonts.scaled(
                    14,
                    weight: EditorialFonts.weight(
                        for: legibilityWeight,
                        regular: isSelected ? .semibold : .medium,
                        bold: .bold
                    ),
                    scale: fontScale
                )
            )
            .foregroundStyle(isSelected ? palette.accent : palette.ink)
            .lineSpacing(1.5)
            .lineLimit(2)
            .truncationMode(.tail)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilitySummary)
    }
}

/// Tiny leaf observing ONLY `statusState.isCompleted` for the chapter numeral pill.
private struct ChapterSidebarNumberBadge: View {
    let numberText: String
    let isSelected: Bool
    let statusState: ChapterStatusState
    let palette: EditorialPalette

    var body: some View {
        let isCompleted = statusState.isCompleted

        Text(numberText)
            .font(EditorialFonts.monoNumeral)
            .fontWeight(.semibold)
            .foregroundStyle(
                isSelected
                    ? palette.accentForeground
                    : (isCompleted ? palette.verified : palette.mutedInk)
            )
            .frame(minWidth: 26, minHeight: 24)
            .padding(.horizontal, 4)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                    .fill(
                        isSelected
                            ? palette.accent
                            : (isCompleted
                                ? SidebarOpaqueColors.completedBadgeFill(isHighContrast: palette.isHighContrast)
                                : palette.linen)
                    )
            )
            .accessibilityHidden(true)
    }
}

/// Tiny leaf observing ONLY this chapter's bookmark/completion flags so toggling status never
/// rebuilds chapter titles or expanded section lists.
private struct ChapterSidebarStatusBadges: View {
    let chapterId: Int
    let statusState: ChapterStatusState
    let palette: EditorialPalette
    let reduceMotion: Bool

    var body: some View {
        let isBookmarked = statusState.isBookmarked
        let isCompleted = statusState.isCompleted

        if isBookmarked || isCompleted {
            HStack(spacing: 5) {
                if isBookmarked {
                    StudioBookmarkGlyph(
                        isBookmarked: isBookmarked,
                        size: 11,
                        reduceMotion: reduceMotion
                    )
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("已收藏")
                }

                if isCompleted {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(palette.verified)
                        .symbolEffect(.bounce, value: isCompleted)
                        .symbolEffectsRemoved(reduceMotion)
                        .accessibilityLabel("已精读")
                }
            }
        }
    }
}

private struct ChapterSidebarContextMenuContent: View {
    let meta: PreparedSidebarChapterMeta
    let statusState: ChapterStatusState
    let actionRouter: ChapterSidebarActionRouter

    var body: some View {
        let isCompleted = statusState.isCompleted
        let isBookmarked = statusState.isBookmarked

        Button {
            actionRouter.toggleCompleted(chapterId: meta.id, title: meta.title)
        } label: {
            Label(
                isCompleted ? "取消已精读标记" : "标记本章已精读",
                systemImage: isCompleted ? "xmark.circle" : "checkmark.circle"
            )
        }

        Button {
            actionRouter.toggleBookmarked(chapterId: meta.id, numberText: meta.numberText)
        } label: {
            Label(
                isBookmarked ? "取消收藏" : "收藏本章",
                systemImage: isBookmarked ? "bookmark.slash" : "bookmark"
            )
        }

        Divider()

        Button {
            actionRouter.openInNewWindow(chapterId: meta.id)
        } label: {
            Label("在新窗口打开", systemImage: "macwindow.badge.plus")
        }
    }
}

// MARK: - Precomputed Equatable Section List & Rows (Zero Markdown Parsing, Zero `.fixedSize`)

private struct ChapterSidebarSectionList: View {
    let chapterId: Int
    let sections: [PreparedSidebarSectionMeta]
    let selectionStore: ChapterSidebarSelectionStore
    let actionRouter: ChapterSidebarActionRouter
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?
    let reduceMotion: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(sections) { section in
                ChapterSidebarSectionRow(
                    chapterId: chapterId,
                    section: section,
                    rowState: selectionStore.sectionState(
                        chapterId: chapterId,
                        sectionId: section.id
                    ),
                    actionRouter: actionRouter,
                    palette: palette,
                    fontScale: fontScale,
                    legibilityWeight: legibilityWeight,
                    reduceMotion: reduceMotion
                )
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 8)
        .padding(.top, 2)
        .padding(.bottom, 4)
    }
}

private struct ChapterSidebarSectionRow: View {
    let chapterId: Int
    let section: PreparedSidebarSectionMeta
    let rowState: SectionRowState
    let actionRouter: ChapterSidebarActionRouter
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?
    let reduceMotion: Bool

    var body: some View {
        let isActive = rowState.isActive

        Button {
            actionRouter.selectSection(chapterId: chapterId, sectionId: section.id)
        } label: {
            ChapterSidebarSectionRowContent(
                section: section,
                isActive: isActive,
                palette: palette,
                fontScale: fontScale,
                legibilityWeight: legibilityWeight
            )
            .equatable()
        }
        .buttonStyle(StudioSidebarRowButtonStyle(reduceMotion: reduceMotion))
        .accessibilityLabel(section.accessibilityLabel)
        .accessibilityHint("轻点跳转至正文对应小节")
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }
}

private struct ChapterSidebarSectionRowContent: View, Equatable {
    let section: PreparedSidebarSectionMeta
    let isActive: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.section == rhs.section
            && lhs.isActive == rhs.isActive
            && lhs.palette == rhs.palette
            && lhs.fontScale == rhs.fontScale
            && lhs.legibilityWeight == rhs.legibilityWeight
    }

    var body: some View {
        HStack(alignment: .center, spacing: 7) {
            Capsule(style: .continuous)
                .fill(
                    isActive
                        ? palette.accent
                        : SidebarOpaqueColors.inactiveSectionRail(isHighContrast: palette.isHighContrast)
                )
                .frame(width: isActive ? 2.5 : 1.5, height: 18)
                .accessibilityHidden(true)

            Text(section.indexText)
                .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale).monospacedDigit())
                .foregroundStyle(isActive ? palette.accent : palette.mutedInk)
                .frame(minWidth: 16, alignment: .leading)
                .accessibilityHidden(true)

            Group {
                if section.hasInlineMarkdown {
                    Text(section.attributedTitle)
                } else {
                    Text(section.cleanTitle)
                }
            }
            .font(
                EditorialFonts.scaled(
                    12.5,
                    weight: EditorialFonts.weight(
                        for: legibilityWeight,
                        regular: isActive ? .semibold : .regular,
                        bold: .bold
                    ),
                    scale: fontScale
                )
            )
            .foregroundStyle(isActive ? palette.accent : palette.secondaryInk)
            .lineSpacing(1.5 * fontScale.scaleMultiplier)
            .lineLimit(2)
            .truncationMode(.tail)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
        .background {
            if isActive {
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(SidebarOpaqueColors.activeSectionFill(isHighContrast: palette.isHighContrast))
            }
        }
        .contentShape(Rectangle())
    }
}

// MARK: - Isolated Sidebar Search Leaf (Zero Sidebar Body Re-Evaluation on Tab Switch)

private struct ChapterSidebarSearchBar: View {
    @Environment(AppStateStore.self) private var store
    @Binding var text: String
    var onFocusTransitionChange: ((Bool) -> Void)? = nil

    var body: some View {
        StudioSidebarSearchField(
            text: $text,
            prompt: "搜章节、关键词（如 Functor）",
            accessibilityIdentifier: "chapter-sidebar-search",
            isActiveWorkspace: store.activeMode == .reader,
            onFocusTransitionChange: onFocusTransitionChange
        )
    }
}
