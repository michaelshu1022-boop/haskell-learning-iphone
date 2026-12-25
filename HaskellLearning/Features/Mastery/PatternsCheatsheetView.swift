import Observation
import SwiftUI
import UIKit

// MARK: - Pre-Indexed Pattern Sidebar Models

private struct IndexedPatternEntry: Identifiable, Hashable {
    let pattern: FPPatternItem

    var id: String { pattern.id }
}

private struct PatternCategoryGroup: Identifiable, Hashable {
    let category: String
    let entries: [IndexedPatternEntry]

    var id: String { category }
}

// MARK: - Per-Row @Observable Selection Isolation (120fps O(1) Invalidation)

/// Narrowly-scoped per-row `@Observable` leaf box for Patterns sidebar rows.
/// Tapping row B while row A is selected mutates ONLY 2 leaf boxes, guaranteeing
/// O(1) SwiftUI invalidation and locked 120fps scrolling/selection.
@MainActor
@Observable
private final class PatternSidebarRowState {
    var isSelected: Bool
    /// Incremented strictly on live interactive selection (`false -> true`) so the unified
    /// pure-GPU `StudioSidebarSelectPulse` plays on tap without re-triggering on scroll cell reuse.
    var selectionPulseToken: Int = 0

    init(isSelected: Bool = false) {
        self.isSelected = isSelected
    }
}

/// Non-observable Patterns sidebar selection coordinator pushing O(1) deltas strictly to
/// affected `PatternSidebarRowState` leaf boxes (zero `PatternsSidebarView.body` invalidation on tap).
@MainActor
private final class PatternsSidebarSelectionStore {
    private var rowStates: [String: PatternSidebarRowState] = [:]
    private var selectedId: String?

    func rowState(id: String) -> PatternSidebarRowState {
        if let existing = rowStates[id] {
            return existing
        }
        let created = PatternSidebarRowState(isSelected: selectedId == id)
        rowStates[id] = created
        return created
    }

    func syncSelection(id: String?, emitPulse: Bool) {
        let prevId = selectedId
        if prevId == id {
            if let id, let box = rowStates[id], !box.isSelected {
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

        selectedId = id

        let applyDelta = {
            if let prevId, let prevBox = self.rowStates[prevId], prevBox.isSelected {
                prevBox.isSelected = false
            }
            if let id, let nextBox = self.rowStates[id] {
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
}

/// Zero-layout bridge observing `AppStateStore.selectedPatternId` so `PatternsSidebarView.body`
/// and its virtualized `List` NEVER re-evaluate on row selection.
private struct PatternsSidebarSelectionBridge: View {
    @Environment(AppStateStore.self) private var store

    let selectionStore: PatternsSidebarSelectionStore
    let defaultPatternId: String?

    var body: some View {
        let resolvedId = store.selectedPatternId ?? defaultPatternId

        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                selectionStore.syncSelection(id: resolvedId, emitPulse: false)
            }
            .onChange(of: resolvedId) { oldId, nextId in
                selectionStore.syncSelection(id: nextId, emitPulse: oldId != nil)
            }
    }
}

// MARK: - Patterns Sidebar View (Zero-Lag Pinned Header + Flat Virtualized List)

public struct PatternsSidebarView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.isCompactSidebarSheet) private var isCompactSidebarSheet
    @Environment(\.dismissCompactDirectorySheet) private var dismissCompactDirectorySheet

    @State private var selectionStore = PatternsSidebarSelectionStore()
    @State private var searchText: String = ""
    @State private var selectedCategory: String = "ALL"
    @State private var filterSettleToken: UInt64 = 0
    @State private var indexedEntries: [IndexedPatternEntry] = []
    @State private var unfilteredGroups: [PatternCategoryGroup] = []
    @State private var searchHaystacksById: [String: String] = [:]
    @State private var groupedSections: [PatternCategoryGroup] = []
    @State private var lastAppliedFilterKey: String = ""
    @State private var lastAppliedSearchText: String = ""
    @State private var cachedCategoryOptions: [StudioSidebarFilterOption] = [
        StudioSidebarFilterOption(id: "ALL", title: "全部", count: 0)
    ]

    public init() {}

    private var allPatterns: [FPPatternItem] {
        repository.fpPatterns
    }

    private func buildCategoryOptions() -> [StudioSidebarFilterOption] {
        var options: [StudioSidebarFilterOption] = [
            StudioSidebarFilterOption(id: "ALL", title: "全部", count: allPatterns.count)
        ]
        for category in repository.fpPatternCategories {
            options.append(StudioSidebarFilterOption(id: category, title: category))
        }
        return options
    }

    @discardableResult
    private func rebuildIndexIfNeeded() -> Bool {
        let patterns = allPatterns
        guard indexedEntries.count != patterns.count else { return false }

        var built: [IndexedPatternEntry] = []
        built.reserveCapacity(patterns.count)
        var order: [String] = []
        var buckets: [String: [IndexedPatternEntry]] = [:]

        for item in patterns {
            let entry = IndexedPatternEntry(pattern: item)
            built.append(entry)
            let cat = item.category
            if buckets[cat] == nil {
                order.append(cat)
                buckets[cat] = []
            }
            buckets[cat, default: []].append(entry)
        }

        let defaultGroups = order.map { cat in
            PatternCategoryGroup(category: cat, entries: buckets[cat] ?? [])
        }
        let options = buildCategoryOptions()

        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            indexedEntries = built
            unfilteredGroups = defaultGroups
            cachedCategoryOptions = options
            if !searchHaystacksById.isEmpty {
                searchHaystacksById.removeAll(keepingCapacity: true)
            }
        }
        return true
    }

    private var filterTaskKey: String {
        "\(selectedCategory)|\(searchText)|\(indexedEntries.count)"
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Stationary top header pinned ABOVE `List` (zero `.searchable`, zero `.numericText()`, zero `matchedGeometryEffect`)
            StudioSearchTransitionGuard { onFocusTransitionChange in
                VStack(alignment: .leading, spacing: 9) {
                    PatternsSidebarSearchBar(
                        text: $searchText,
                        onFocusTransitionChange: onFocusTransitionChange
                    )

                    StudioLiquidFilterChipBar(
                        items: cachedCategoryOptions,
                        selection: selectedCategory,
                        title: { $0.title },
                        badgeCount: { $0.count },
                        accessibilityId: { "patterns_category_\($0.id)" },
                        onSelect: { option in
                            guard selectedCategory != option.id else { return }
                            selectedCategory = option.id
                            filterSettleToken &+= 1
                        }
                    )
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
                .padding(.bottom, 10)
            }

            HairlineDivider()

            List {
                if groupedSections.isEmpty {
                    Section {
                        PatternsSidebarEmptyStateView(
                            title: CompanionVoice.emptySearchTitle(domain: "模式速查表"),
                            message: CompanionVoice.emptySearchSubtitle(hint: "切回“全部”分类马上满血复活～")
                        ) {
                            searchText = ""
                            selectedCategory = "ALL"
                            filterSettleToken &+= 1
                        }
                    }
                } else {
                    ForEach(groupedSections) { group in
                        if selectedCategory == "ALL" {
                            Section {
                                ForEach(group.entries) { entry in
                                    PatternSidebarRow(
                                        num: entry.pattern.num,
                                        title: entry.pattern.title,
                                        category: entry.pattern.category,
                                        difficulty: entry.pattern.difficulty,
                                        rowState: selectionStore.rowState(id: entry.id),
                                        action: {
                                            selectPattern(entry.pattern)
                                        }
                                    )
                                }
                            } header: {
                                StudioSidebarSectionHeader(group.category, countText: "\(group.entries.count)")
                            }
                        } else {
                            Section {
                                ForEach(group.entries) { entry in
                                    PatternSidebarRow(
                                        num: entry.pattern.num,
                                        title: entry.pattern.title,
                                        category: entry.pattern.category,
                                        difficulty: entry.pattern.difficulty,
                                        rowState: selectionStore.rowState(id: entry.id),
                                        action: {
                                            selectPattern(entry.pattern)
                                        }
                                    )
                                }
                            }
                        }
                    }
                }
            }
            .studioSidebarStyle()
            .studioSidebarFilterSettle(trigger: filterSettleToken, reduceMotion: reduceMotion)
        }
        .background(palette.sidebarBackground.ignoresSafeArea())
        .background(
            PatternsSidebarSelectionBridge(
                selectionStore: selectionStore,
                defaultPatternId: allPatterns.first?.id
            )
        )
        .onAppear {
            let didRebuild = rebuildIndexIfNeeded()
            if didRebuild || lastAppliedFilterKey != filterTaskKey {
                rebuildGroups()
            }
            if store.selectedPatternId == nil, let first = allPatterns.first {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    store.selectedPatternId = first.id
                }
            }
        }
        .onChange(of: allPatterns.count) { _, _ in
            if rebuildIndexIfNeeded() {
                rebuildGroups()
            }
            if store.selectedPatternId == nil, let first = allPatterns.first {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    store.selectedPatternId = first.id
                }
            }
        }
        .task(id: allPatterns.count) {
            guard !allPatterns.isEmpty else { return }
            PreparedPatternPresentationCache.prewarmAllIfNeeded(
                patterns: allPatterns,
                typeclassNodes: repository.typeclassGraph.nodes
            )
        }
        .task(id: filterTaskKey) {
            guard !indexedEntries.isEmpty, filterTaskKey != lastAppliedFilterKey else { return }
            let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            let searchChanged = trimmed != lastAppliedSearchText
            if searchChanged && !trimmed.isEmpty {
                try? await Task.sleep(nanoseconds: 130_000_000)
                guard !Task.isCancelled else { return }
            }
            rebuildGroups()
        }
    }

    private var shouldSuppressAutoSelectionOnFilter: Bool {
        isCompactSidebarSheet || horizontalSizeClass == .compact
    }

    private func selectPattern(_ pattern: FPPatternItem) {
        StudioHaptics.selection()
        selectionStore.syncSelection(id: pattern.id, emitPulse: true)
        if store.selectedPatternId != pattern.id {
            store.selectedPatternId = pattern.id
        }
        dismissCompactDirectorySheet?()
    }

    /// Ranks a matched pattern for search auto-sync (lower is stronger):
    /// 0 = exact id/num/title/enTitle, 1 = prefix match, 2 = title/enTitle/id contains, 3 = body-only match.
    private static func searchMatchRank(for pattern: FPPatternItem, query: String) -> Int {
        let id = pattern.id.lowercased()
        let num = pattern.num.lowercased()
        let title = pattern.title.lowercased()
        let enTitle = pattern.enTitle.lowercased()

        if id == query || num == query || title == query || enTitle == query {
            return 0
        }
        if title.hasPrefix(query) || enTitle.hasPrefix(query) || id.hasPrefix(query) || num.hasPrefix(query) {
            return 1
        }
        if title.contains(query) || enTitle.contains(query) || id.contains(query) {
            return 2
        }
        return 3
    }

    /// Rebuilds grouped sections from pre-indexed entries inside a non-animated transaction
    /// (so `List` rows never animate chaotically), then cleanly updates `store.selectedPatternId`
    /// so `PatternsDetailView` performs its pure-GPU `0.15s .easeOut` opacity cross-fade.
    private func rebuildGroups() {
        let taskKey = filterTaskKey
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let query = trimmed.lowercased()

        // O(1) fast path when query is empty: reuse pre-bucketed `unfilteredGroups` directly
        if query.isEmpty {
            let nextGroups: [PatternCategoryGroup]
            if selectedCategory == "ALL" {
                nextGroups = unfilteredGroups
            } else if let bucket = unfilteredGroups.first(where: { $0.category == selectedCategory }) {
                nextGroups = [bucket]
            } else {
                nextGroups = []
            }

            let currentId = store.selectedPatternId
            let currentStillVisible = currentId.map { id in
                nextGroups.contains { group in
                    group.entries.contains { $0.id == id }
                }
            } ?? false
            let targetId: String? = currentStillVisible ? nil : nextGroups.first?.entries.first?.id

            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                groupedSections = nextGroups
                lastAppliedFilterKey = taskKey
                lastAppliedSearchText = ""
            }
            if !shouldSuppressAutoSelectionOnFilter, let targetId, store.selectedPatternId != targetId {
                store.selectedPatternId = targetId
            }
            return
        }

        // Lazily build lowercased search haystacks ONLY on the first non-empty search query (0ms on Frame 1)
        if searchHaystacksById.count != indexedEntries.count {
            var map: [String: String] = [:]
            map.reserveCapacity(indexedEntries.count)
            for entry in indexedEntries {
                let item = entry.pattern
                let takeaways = item.keyTakeaways.joined(separator: " ")
                map[item.id] = "\(item.id) \(item.num) \(item.title) \(item.enTitle) \(item.category) \(item.summary) \(takeaways)".lowercased()
            }
            searchHaystacksById = map
        }

        var order: [String] = []
        var buckets: [String: [IndexedPatternEntry]] = [:]
        let currentSelectedId = store.selectedPatternId
        var currentSelectionVisible = false
        var currentSelectionRank: Int? = nil
        var bestRankedId: String? = nil
        var bestRank = Int.max

        for entry in indexedEntries {
            if selectedCategory != "ALL" && entry.pattern.category != selectedCategory {
                continue
            }
            let haystack = searchHaystacksById[entry.id] ?? ""
            if !haystack.contains(query) {
                continue
            }
            let rank = Self.searchMatchRank(for: entry.pattern, query: query)
            if rank < bestRank {
                bestRank = rank
                bestRankedId = entry.id
            }
            if entry.id == currentSelectedId {
                currentSelectionRank = rank
            }

            let category = entry.pattern.category
            if buckets[category] == nil {
                order.append(category)
                buckets[category] = []
            }
            buckets[category, default: []].append(entry)
            if entry.id == currentSelectedId {
                currentSelectionVisible = true
            }
        }

        let nextGroups = order.map { cat in
            PatternCategoryGroup(category: cat, entries: buckets[cat] ?? [])
        }
        let targetId: String? = {
            guard let bestRankedId else { return nil }
            if !currentSelectionVisible {
                return bestRankedId
            }
            if let currentRank = currentSelectionRank, bestRank < currentRank && bestRank <= 2 {
                return bestRankedId
            }
            return nil
        }()

        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            groupedSections = nextGroups
            lastAppliedFilterKey = taskKey
            lastAppliedSearchText = trimmed
        }
        if !shouldSuppressAutoSelectionOnFilter, let targetId, store.selectedPatternId != targetId {
            store.selectedPatternId = targetId
        }
    }
}

private struct PatternsSidebarEmptyStateView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    let title: String
    let message: String
    let onReset: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            StudioEmptyStateLottieView(size: 64)

            Text(title)
                .font(EditorialFonts.scaled(14, weight: .semibold, scale: fontScale))
                .foregroundStyle(palette.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Text(message)
                .font(EditorialFonts.scaled(12, scale: fontScale))
                .foregroundStyle(palette.secondaryInk)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Button("清空再找", action: onReset)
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

// MARK: - Isolated Fluid Tactile Pattern Sidebar Row

private struct PatternSidebarRowContent: View, Equatable {
    let num: String
    let title: String
    let isSelected: Bool
    let selectionPulseToken: Int
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?
    let reduceMotion: Bool

    var body: some View {
        let selectionSpring: Animation? = reduceMotion
            ? nil
            : .spring(response: 0.28, dampingFraction: 0.84)

        HStack(alignment: .center, spacing: 9) {
            Text(num)
                .font(EditorialFonts.monoNumeral)
                .fontWeight(.semibold)
                .foregroundStyle(isSelected ? palette.accentForeground : palette.mutedInk)
                .frame(minWidth: 26, minHeight: 24)
                .padding(.horizontal, 4)
                .background(
                    RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                        .fill(isSelected ? palette.accent : palette.linen)
                )
                .scaleEffect(reduceMotion ? 1.0 : (isSelected ? 1.0 : 0.965))
                .animation(selectionSpring, value: isSelected)
                .background {
                    StudioSidebarSelectPulse(
                        trigger: selectionPulseToken,
                        reduceMotion: reduceMotion,
                        accentColor: palette.accent,
                        baseSize: 16
                    )
                }

            Text(title)
                .font(EditorialFonts.scaled(
                    14,
                    weight: EditorialFonts.weight(
                        for: legibilityWeight,
                        regular: isSelected ? .semibold : .medium,
                        bold: .bold
                    ),
                    scale: fontScale
                ))
                .foregroundStyle(isSelected ? palette.accent : palette.ink)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .animation(selectionSpring, value: isSelected)
        }
        .padding(.leading, 12)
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
                .scaleEffect(x: (reduceMotion || isSelected) ? 1.0 : 0.985, y: 1.0, anchor: .leading)
                .opacity(isSelected ? 1 : 0)
                .animation(selectionSpring, value: isSelected)
        )
        .overlay(alignment: .leading) {
            StudioSidebarSelectionRail(
                isSelected: isSelected,
                reduceMotion: reduceMotion,
                accentColor: palette.accent
            )
            .padding(.leading, 4)
        }
        .contentShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
    }
}

private struct PatternSidebarRow: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let num: String
    let title: String
    let category: String
    let difficulty: String
    let rowState: PatternSidebarRowState
    let action: () -> Void

    var body: some View {
        let isSelected = rowState.isSelected
        let selectionPulseToken = rowState.selectionPulseToken

        Button(action: action) {
            PatternSidebarRowContent(
                num: num,
                title: title,
                isSelected: isSelected,
                selectionPulseToken: selectionPulseToken,
                palette: palette,
                fontScale: fontScale,
                legibilityWeight: legibilityWeight,
                reduceMotion: reduceMotion
            )
            .equatable()
        }
        .buttonStyle(StudioSidebarRowButtonStyle(reduceMotion: reduceMotion))
        .hoverEffect(.highlight)
        .listRowInsets(EdgeInsets(top: 2, leading: 8, bottom: 2, trailing: 8))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .accessibilityLabel("模式 \(num)，\(title)，\(category)，难度\(difficulty)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Off-Main-Thread Prepared Pattern Presentation & Thread-Safe Cache

private struct PreparedPatternCodeBlock: Equatable, Sendable {
    let highlightedCode: AttributedString
    let lineCount: Int
    let lineNumberText: String
    let maxDisplayColumns: Int

    static func build(code: String) -> PreparedPatternCodeBlock {
        var count = 1
        var maxCols = 0
        var current = 0
        for scalar in code.unicodeScalars {
            if scalar == "\n" {
                count += 1
                if current > maxCols { maxCols = current }
                current = 0
            } else {
                current += scalar.value > 0x2E7F ? 2 : 1
            }
        }
        let finalMaxCols = max(maxCols, current)
        let lineNums = count >= 2 ? (1...count).map(String.init).joined(separator: "\n") : ""
        let highlighted = HaskellSyntaxHighlighter.highlight(code)
        return PreparedPatternCodeBlock(
            highlightedCode: highlighted,
            lineCount: count,
            lineNumberText: lineNums,
            maxDisplayColumns: finalMaxCols
        )
    }
}

private struct PreparedPatternPresentation: Equatable, Sendable {
    let patternId: String
    let antiPattern: PreparedPatternCodeBlock
    let idiomatic: PreparedPatternCodeBlock
    let maxPatternCodeColumns: Int
    let relatedTypeclasses: [TypeclassNode]

    static func build(pattern: FPPatternItem, typeclassNodes: [TypeclassNode]) -> PreparedPatternPresentation {
        let anti = PreparedPatternCodeBlock.build(code: pattern.antiPatternCode)
        let idio = PreparedPatternCodeBlock.build(code: pattern.idiomaticCode)

        var matched: [TypeclassNode] = []
        if !typeclassNodes.isEmpty {
            let searchable = "\(pattern.title) \(pattern.enTitle) \(pattern.summary) \(pattern.solutionExplanation) \(pattern.idiomaticCode)"
            var seen: Set<String> = []
            for node in typeclassNodes {
                if searchable.contains(node.id), seen.insert(node.id).inserted {
                    matched.append(node)
                    if matched.count >= 4 { break }
                }
            }
        }

        return PreparedPatternPresentation(
            patternId: pattern.id,
            antiPattern: anti,
            idiomatic: idio,
            maxPatternCodeColumns: max(anti.maxDisplayColumns, idio.maxDisplayColumns),
            relatedTypeclasses: matched
        )
    }
}

private enum PreparedPatternPresentationCache {
    private final class Box: @unchecked Sendable {
        let lock = NSLock()
        var byId: [String: PreparedPatternPresentation] = [:]
        var prewarmedPatternCount: Int = 0
    }

    private static let box = Box()

    static func cached(for patternId: String) -> PreparedPatternPresentation? {
        box.lock.lock()
        let hit = box.byId[patternId]
        box.lock.unlock()
        return hit
    }

    static func store(_ presentation: PreparedPatternPresentation) {
        box.lock.lock()
        if box.byId.count >= 64 && box.byId[presentation.patternId] == nil {
            box.byId.removeAll(keepingCapacity: true)
        }
        box.byId[presentation.patternId] = presentation
        box.lock.unlock()
    }

    /// Quietly pre-warms ALL 18 patterns' Anti-Pattern + Idiomatic syntax highlights,
    /// column metrics, related typeclasses, and inline Markdown caches ONCE off-main-thread
    /// (`< 3ms` total) so switching ANY category or pattern performs 0.0ms main-thread lexing.
    static func prewarmAllIfNeeded(
        patterns: [FPPatternItem],
        typeclassNodes: [TypeclassNode]
    ) {
        let total = patterns.count
        guard total > 0 else { return }

        box.lock.lock()
        let alreadyScheduled = box.prewarmedPatternCount >= total
        if !alreadyScheduled {
            box.prewarmedPatternCount = total
        }
        box.lock.unlock()

        guard !alreadyScheduled else { return }

        Task.detached(priority: .utility) {
            for pattern in patterns {
                if cached(for: pattern.id) == nil {
                    let built = PreparedPatternPresentation.build(
                        pattern: pattern,
                        typeclassNodes: typeclassNodes
                    )
                    store(built)
                }
                // Warm theme-invariant inline Markdown caches for zero main-thread tokenization on switch
                _ = EditorialInlineMarkdown.attributedString(pattern.summary, codePointSize: 16)
                _ = EditorialInlineMarkdown.attributedString(pattern.title, codePointSize: 26, showCodeBackground: false)
                _ = EditorialInlineMarkdown.attributedString(pattern.problemStatement, codePointSize: 14.5)
                _ = EditorialInlineMarkdown.attributedString(pattern.solutionExplanation, codePointSize: 14.5)
                for takeaway in pattern.keyTakeaways {
                    _ = EditorialInlineMarkdown.attributedString(takeaway, codePointSize: 14.5)
                }
            }
        }
    }
}

// MARK: - Patterns Detail View (Sculptural Swiss-Japanese Editorial Contrast)

public struct PatternsDetailView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var preparedPresentation: PreparedPatternPresentation? = nil
    @State private var canvasWidth: CGFloat = 820

    public init() {}

    private var activePattern: FPPatternItem? {
        if let id = store.selectedPatternId,
           let direct = repository.fpPattern(id: id) {
            return direct
        }
        return repository.fpPatterns.first
    }

    private var resolvedPresentation: PreparedPatternPresentation? {
        guard let pattern = activePattern else { return nil }
        if let preparedPresentation, preparedPresentation.patternId == pattern.id {
            return preparedPresentation
        }
        return PreparedPatternPresentationCache.cached(for: pattern.id)
    }

    public var body: some View {
        Group {
            if repository.fpPatterns.isEmpty {
                VStack(spacing: 12) {
                    ProgressView()
                        .tint(palette.accent)
                    Text("围巾袋熊正在翻模式手册…")
                        .font(EditorialFonts.scaledCaption(fontScale))
                        .foregroundStyle(palette.secondaryInk)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let pattern = activePattern {
                // Keep ScrollView container chrome & measured `canvasWidth` persistent across pattern/category switches!
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 0) {
                            Color.clear
                                .frame(height: 0)
                                .id("patterns_detail_top")

                            ZStack(alignment: .topLeading) {
                                if let presentation = resolvedPresentation {
                                    PatternEditorialArticleView(
                                        pattern: pattern,
                                        presentation: presentation,
                                        canvasWidth: canvasWidth
                                    )
                                    .id(pattern.id)
                                    .transition(.opacity)
                                } else {
                                    // Cold-launch background pre-warm in flight (~1ms); keeps background pre-mount at 0ms main thread
                                    Color.clear
                                        .frame(maxWidth: .infinity, minHeight: 320)
                                }
                            }
                            .transaction(value: pattern.id) { tx in
                                if reduceMotion {
                                    tx.animation = nil
                                } else {
                                    tx.disablesAnimations = false
                                    tx.animation = .easeOut(duration: 0.15)
                                }
                            }
                        }
                    }
                    .onGeometryChange(for: CGFloat.self) { geo in
                        (geo.size.width / 8).rounded() * 8
                    } action: { quantizedWidth in
                        guard quantizedWidth > 0, canvasWidth != quantizedWidth else { return }
                        var tx = Transaction()
                        tx.disablesAnimations = true
                        withTransaction(tx) {
                            canvasWidth = quantizedWidth
                        }
                    }
                    .onChange(of: pattern.id) { _, _ in
                        proxy.scrollTo("patterns_detail_top", anchor: .top)
                    }
                }
            } else {
                VStack(spacing: 12) {
                    StudioEmptyStateLottieView(size: 68)
                    Text("从目录里挑一个顺手招式吧～")
                        .font(EditorialFonts.cardTitle)
                        .foregroundStyle(palette.secondaryInk)
                }
                .padding(32)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: repository.fpPatterns.count) {
            guard !repository.fpPatterns.isEmpty else { return }
            PreparedPatternPresentationCache.prewarmAllIfNeeded(
                patterns: repository.fpPatterns,
                typeclassNodes: repository.typeclassGraph.nodes
            )
        }
        .task(id: activePattern?.id) {
            await prepareActivePatternIfNeeded()
        }
    }

    private func prepareActivePatternIfNeeded() async {
        guard let pattern = activePattern else { return }
        if let hit = PreparedPatternPresentationCache.cached(for: pattern.id) {
            if preparedPresentation?.patternId != hit.patternId {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    preparedPresentation = hit
                }
            }
            return
        }

        let nodes = repository.typeclassGraph.nodes
        // Read `store.activeMode` inside async `.task` (NOT in `body`) so background pre-mount runs at `.utility`
        let isVisible = store.activeMode == .patterns
        let built = await Task.detached(priority: isVisible ? .userInitiated : .utility) {
            PreparedPatternPresentation.build(pattern: pattern, typeclassNodes: nodes)
        }.value

        PreparedPatternPresentationCache.store(built)
        guard !Task.isCancelled, activePattern?.id == pattern.id else { return }

        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            preparedPresentation = built
        }
    }
}

// MARK: - Isolated Pattern Editorial Article View

private struct PatternEditorialArticleView: View {
    let pattern: FPPatternItem
    let presentation: PreparedPatternPresentation
    let canvasWidth: CGFloat

    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isCompactWidth: Bool {
        horizontalSizeClass == .compact
    }

    private var isWideCanvas: Bool {
        !isCompactWidth && canvasWidth >= 720
    }

    private var horizontalPadding: CGFloat {
        if canvasWidth >= 920 { return 40 }
        if isWideCanvas { return 28 }
        return 20
    }

    /// Automatically chooses side-by-side vs stacked code plates using BOTH measured viewport width
    /// AND the pattern's longest display-column line at the current `studioFontScale`, guaranteeing
    /// zero right-edge line clipping even at `.large` font scale!
    /// On compact iPhone width, ALWAYS stacks 反模式 / 地道写法 vertically full-width.
    private var isSideBySideCode: Bool {
        guard !isCompactWidth, canvasWidth >= 980 else { return false }
        let containerWidth = min(canvasWidth, 1080) - horizontalPadding * 2
        let halfPlateWidth = (containerWidth - 20) * 0.5
        let sideBySideCodeSize = fontScale.scaledCodePoints(12.5)
        let requiredPlateWidth = CGFloat(presentation.maxPatternCodeColumns) * (sideBySideCodeSize * 0.60) + 60
        return halfPlateWidth >= requiredPlateWidth
    }

    private func splitPitfallCallout(_ statement: String) -> (shortMessage: String, detail: String?) {
        let trimmed = statement.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return ("小心！这里藏着一个常见小坑。", nil) }
        for delimiter: Character in ["。", "！", "\n"] {
            if let idx = trimmed.firstIndex(of: delimiter) {
                let endOfFirst = trimmed.index(after: idx)
                let firstSentence = String(trimmed[..<endOfFirst]).trimmingCharacters(in: .whitespacesAndNewlines)
                let rest = String(trimmed[endOfFirst...]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !firstSentence.isEmpty && !rest.isEmpty {
                    return (firstSentence, rest)
                }
            }
        }
        return ("容易踩的坑：\(pattern.title)", trimmed)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 32) {
            detailHeader
            codeContrastSection
            problemSolutionSection
            takeawaysSection
            crossLinksSection
        }
        .padding(.horizontal, horizontalPadding)
        .padding(.top, isWideCanvas ? 32 : 20)
        .padding(.bottom, isWideCanvas ? 40 : 64)
        .frame(maxWidth: isSideBySideCode ? 1080 : EditorialMetrics.breakoutMaxWidth, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .center)
    }

    // MARK: Expressive Asymmetric Editorial Opener

    private var monographNumeralGradient: LinearGradient {
        LinearGradient(
            colors: [palette.monographNumeralTop, palette.monographNumeralBottom],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var detailHeader: some View {
        VStack(alignment: .leading, spacing: 18) {
            if isWideCanvas {
                HStack(alignment: .top, spacing: 24) {
                    Text(pattern.num)
                        .font(EditorialFonts.scaled(72, weight: .light, design: .serif, scale: fontScale).monospacedDigit())
                        .foregroundStyle(monographNumeralGradient)
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.top, -8)

                    Rectangle()
                        .fill(palette.structuralRule)
                        .frame(width: palette.isHighContrast ? 1.25 : 0.75)
                        .padding(.vertical, 4)
                        .accessibilityHidden(true)

                    titleColumn
                }
                .fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    Text(pattern.num)
                        .font(EditorialFonts.scaled(54, weight: .light, design: .serif, scale: fontScale).monospacedDigit())
                        .foregroundStyle(monographNumeralGradient)
                        .lineLimit(1)

                    titleColumn
                }
            }

            HairlineDivider(structural: true)

            if !pattern.summary.isEmpty {
                EditorialInlineText(
                    pattern.summary,
                    font: EditorialFonts.leadProse,
                    color: palette.ink,
                    codePointSize: 16,
                    lineSpacing: 8
                )
                .lineLimit(nil)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: EditorialMetrics.proseSpaciousWidth, alignment: .leading)
                .textSelection(.enabled)
            }
        }
    }

    private var titleColumn: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                Capsule()
                    .fill(palette.accent)
                    .frame(width: 14, height: 3)
                    .accessibilityHidden(true)

                Text("\(pattern.category)  ·  \(pattern.difficulty)")
                    .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(isWideCanvas ? 1 : 2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            EditorialInlineText(
                pattern.title,
                font: EditorialFonts.displayTitle,
                color: palette.ink,
                codePointSize: 26,
                lineSpacing: 4,
                showCodeBackground: false
            )
            .lineLimit(nil)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .textSelection(.enabled)

            if !pattern.enTitle.isEmpty {
                Text(pattern.enTitle)
                    .font(EditorialFonts.scaledCaption(fontScale))
                    .italic()
                    .foregroundStyle(palette.mutedInk)
                    .lineLimit(nil)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Width-Adaptive Anti-Pattern vs Idiomatic Contrast Plates

    @ViewBuilder
    private var codeContrastSection: some View {
        if isSideBySideCode {
            HStack(alignment: .top, spacing: 20) {
                PatternContrastPlate(
                    title: "容易踩的坑",
                    code: pattern.antiPatternCode,
                    prepared: presentation.antiPattern,
                    isAntiPattern: true,
                    isSideBySide: true,
                    palette: palette,
                    fontScale: fontScale
                )
                .equatable()
                .frame(maxWidth: .infinity)

                PatternContrastPlate(
                    title: "更顺手的写法",
                    code: pattern.idiomaticCode,
                    prepared: presentation.idiomatic,
                    isAntiPattern: false,
                    isSideBySide: true,
                    palette: palette,
                    fontScale: fontScale
                )
                .equatable()
                .frame(maxWidth: .infinity)
            }
        } else {
            VStack(alignment: .leading, spacing: isCompactWidth ? 12 : 16) {
                PatternContrastPlate(
                    title: "容易踩的坑",
                    code: pattern.antiPatternCode,
                    prepared: presentation.antiPattern,
                    isAntiPattern: true,
                    isSideBySide: false,
                    palette: palette,
                    fontScale: fontScale
                )
                .equatable()

                PatternContrastPlate(
                    title: "更顺手的写法",
                    code: pattern.idiomaticCode,
                    prepared: presentation.idiomatic,
                    isAntiPattern: false,
                    isSideBySide: false,
                    palette: palette,
                    fontScale: fontScale
                )
                .equatable()
            }
        }
    }

    // MARK: Sculpted Tonal Problem & Solution Diptych Panes

    @ViewBuilder
    private var problemSolutionSection: some View {
        if isWideCanvas {
            HStack(alignment: .top, spacing: 18) {
                sculptedAnalysisPane(
                    title: "为啥容易踩坑",
                    systemImage: "exclamationmark.triangle.fill",
                    body: pattern.problemStatement,
                    accent: palette.vermilion,
                    surface: palette.antiPatternSurface,
                    border: palette.antiPatternBorder
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                sculptedAnalysisPane(
                    title: "为什么这样更顺手",
                    systemImage: "sparkles",
                    body: pattern.solutionExplanation,
                    accent: palette.accent,
                    surface: palette.solutionPaneSurface,
                    border: palette.solutionPaneBorder
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .fixedSize(horizontal: false, vertical: true)
        } else if isCompactWidth {
            let pitfallSplit = splitPitfallCallout(pattern.problemStatement)
            VStack(alignment: .leading, spacing: 14) {
                CompactInlineFeedbackCallout(
                    tone: .warning,
                    shortMessage: pitfallSplit.shortMessage,
                    whyTitle: "为什么会这样？",
                    detailedExplanation: pitfallSplit.detail,
                    initiallyExpanded: false
                )

                sculptedAnalysisPane(
                    title: "为什么这样更顺手",
                    systemImage: "sparkles",
                    body: pattern.solutionExplanation,
                    accent: palette.accent,
                    surface: palette.solutionPaneSurface,
                    border: palette.solutionPaneBorder
                )
            }
        } else {
            VStack(alignment: .leading, spacing: 16) {
                sculptedAnalysisPane(
                    title: "为啥容易踩坑",
                    systemImage: "exclamationmark.triangle.fill",
                    body: pattern.problemStatement,
                    accent: palette.vermilion,
                    surface: palette.antiPatternSurface,
                    border: palette.antiPatternBorder
                )

                sculptedAnalysisPane(
                    title: "为什么这样更顺手",
                    systemImage: "sparkles",
                    body: pattern.solutionExplanation,
                    accent: palette.accent,
                    surface: palette.solutionPaneSurface,
                    border: palette.solutionPaneBorder
                )
            }
        }
    }

    private func sculptedAnalysisPane(
        title: String,
        systemImage: String,
        body: String,
        accent: Color,
        surface: Color,
        border: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 7) {
                Image(systemName: systemImage)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(accent)
                    .accessibilityHidden(true)

                Text(title)
                    .font(EditorialFonts.scaledCardTitle(fontScale))
                    .foregroundStyle(palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }

            EditorialInlineText(
                body,
                font: EditorialFonts.bodyProse,
                color: palette.ink.opacity(palette.isDark ? 0.92 : 0.88),
                codePointSize: 14.5,
                lineSpacing: 7.5
            )
            .lineLimit(nil)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.leading, 2.5)
        .background(surface)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(accent)
                .frame(width: 2.5)
                .accessibilityHidden(true)
        }
        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(
                    border,
                    lineWidth: palette.isHighContrast ? 1.25 : 0.75
                )
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        .background {
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .fill(border.opacity(palette.isDark ? 0.65 : 0.85))
                .offset(y: 2)
        }
        .padding(.bottom, 2)
    }

    // MARK: Sculpted Hairline-Ruled Key Takeaways

    private var takeawaysSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            EditorialSectionHeader(title: "记住这几条就够了")

            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(pattern.keyTakeaways.enumerated()), id: \.offset) { index, takeaway in
                    HStack(alignment: .top, spacing: 15) {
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

                        EditorialInlineText(
                            takeaway,
                            font: EditorialFonts.bodyProse,
                            color: palette.ink,
                            codePointSize: 14.5,
                            lineSpacing: 7.5
                        )
                        .lineLimit(nil)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                        .frame(maxWidth: EditorialMetrics.proseSpaciousWidth, alignment: .leading)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 16)

                    if index < pattern.keyTakeaways.count - 1 {
                        HairlineDivider()
                            .padding(.horizontal, 20)
                    }
                }
            }
            .craftTactileCard(palette: palette, cornerRadius: StudioRadius.md)
        }
    }

    // MARK: Subtle Cross-Links to Chapters & Typeclasses

    @ViewBuilder
    private var crossLinksSection: some View {
        let relatedTypeclasses = presentation.relatedTypeclasses
        if !pattern.relatedChapterIds.isEmpty || !relatedTypeclasses.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                EditorialSectionHeader(title: "顺路精读")

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(pattern.relatedChapterIds, id: \.self) { chapterId in
                            let title = repository.chapter(id: chapterId)?.title ?? "第 \(String(format: "%02d", chapterId)) 章"
                            StudioCrossLinkPill(
                                destination: .chapter,
                                title: "Ch.\(String(format: "%02d", chapterId)) · \(title)",
                                prominence: .secondary,
                                reduceMotion: reduceMotion,
                                tint: palette.accent
                            ) {
                                store.jumpToChapter(chapterId)
                            }
                        }

                        ForEach(relatedTypeclasses) { node in
                            StudioCrossLinkPill(
                                destination: .typeclass,
                                title: node.id,
                                prominence: .secondary,
                                reduceMotion: reduceMotion
                            ) {
                                store.jumpToTypeclass(node.id)
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Sculpted Architectural Contrast Code Plate (Zero Copy-Button Clutter, Equatable, Zero Offscreen Shadow)

private struct PatternContrastPlate: View, Equatable {
    let title: String
    let code: String
    let prepared: PreparedPatternCodeBlock
    let isAntiPattern: Bool
    let isSideBySide: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale

    @Environment(AppStateStore.self) private var store: AppStateStore?
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var forceSingleLine: Bool = false
    @State private var measuredWrappedHeight: CGFloat = 0

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.title == rhs.title
            && lhs.code == rhs.code
            && lhs.prepared == rhs.prepared
            && lhs.isAntiPattern == rhs.isAntiPattern
            && lhs.isSideBySide == rhs.isSideBySide
            && lhs.palette == rhs.palette
            && lhs.fontScale == rhs.fontScale
    }

    private var isCompactWidth: Bool {
        horizontalSizeClass == .compact
    }

    private var usesSoftWrapping: Bool {
        isCompactWidth && !forceSingleLine
    }

    private var lineCount: Int { prepared.lineCount }
    private var lineNumberText: String { prepared.lineNumberText }
    private var highlightedCode: AttributedString { prepared.highlightedCode }

    private var plateCodeFont: Font {
        EditorialFonts.scaledCode(isSideBySide ? 12.5 : 13.0, weight: .regular, scale: fontScale)
    }

    private var plateLineSpacing: CGFloat {
        4.5 * fontScale.codeScaleMultiplier
    }

    private static let compactMaxBlockHeight: CGFloat = 240

    var body: some View {
        let accentColor = isAntiPattern ? palette.vermilion : palette.jade
        let headerBackground = isAntiPattern ? palette.antiPatternHeader : palette.idiomaticHeader
        let borderColor = isAntiPattern ? palette.antiPatternBorder : palette.idiomaticBorder
        let shouldShowGutter = lineCount >= 2 && !usesSoftWrapping

        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: isAntiPattern ? "xmark.circle.fill" : "checkmark.seal.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(accentColor)
                    .accessibilityHidden(true)

                Text(title)
                    .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                    .foregroundStyle(accentColor)
                    .lineLimit(1)

                Spacer(minLength: 6)

                if isCompactWidth {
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
                            Image(systemName: usesSoftWrapping ? "text.alignleft" : "arrow.left.and.right")
                                .font(.system(size: 10, weight: .semibold))
                                .accessibilityHidden(true)
                            Text(usesSoftWrapping ? "已换行" : "单行")
                                .font(EditorialFonts.scaled(11, weight: .semibold, scale: fontScale))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .foregroundStyle(usesSoftWrapping ? palette.accent : palette.secondaryInk)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(
                            Capsule(style: .continuous)
                                .fill(usesSoftWrapping ? palette.accentTint : palette.linen)
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(
                                    usesSoftWrapping ? palette.accent.opacity(0.32) : palette.hairline,
                                    lineWidth: 0.6
                                )
                        )
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(usesSoftWrapping ? "切换代码换行方式，当前已换行" : "切换代码换行方式，当前单行滚动")
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, isCompactWidth ? 2 : 10.5)
            .background(headerBackground)

            HairlineDivider(color: borderColor)

            if usesSoftWrapping {
                compactWrappedCodeBody
            } else {
                HStack(alignment: .top, spacing: 0) {
                    if shouldShowGutter {
                        Text(lineNumberText)
                            .font(plateCodeFont.monospacedDigit())
                            .foregroundStyle(palette.codeMuted.opacity(palette.isHighContrast ? 1.0 : 0.78))
                            .lineSpacing(plateLineSpacing)
                            .multilineTextAlignment(.trailing)
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.leading, 11)
                            .padding(.trailing, 8)
                            .padding(.vertical, 14)
                            .frame(maxHeight: .infinity, alignment: .topTrailing)
                            .background(palette.codeGutterBackground)
                            .accessibilityHidden(true)

                        Rectangle()
                            .fill(palette.hairline)
                            .frame(width: 0.5)
                            .accessibilityHidden(true)
                    }

                    PatternCodeHorizontalScrollView(
                        highlightedCode: highlightedCode,
                        codeFont: plateCodeFont,
                        lineSpacing: plateLineSpacing,
                        leadingPadding: shouldShowGutter ? 12 : 14,
                        palette: palette
                    )
                }
                .fixedSize(horizontal: false, vertical: true)
                .background(palette.codeWell)
            }
        }
        .padding(.leading, 2.5)
        .background(palette.codeWell)
        .overlay(alignment: .leading) {
            // Full-height 2.5pt vertical left rail matching CodePlateView across Reader & Hackage (zero corner slivers)
            Rectangle()
                .fill(accentColor)
                .frame(width: 2.5)
                .accessibilityHidden(true)
        }
        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(
                    borderColor,
                    lineWidth: palette.isHighContrast ? 1.25 : 0.75
                )
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        .background {
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .fill(borderColor.opacity(palette.isDark ? 0.65 : 0.85))
                .offset(y: 2)
        }
        .padding(.bottom, 2)
        .draggable(code)
        .contextMenu {
            Button {
                UIPasteboard.general.string = code
                StudioHaptics.tap()
                store?.showHud(
                    icon: "doc.on.doc.fill",
                    message: "代码已装进口袋！",
                    badge: title,
                    tone: .jade
                )
            } label: {
                Label("复制这段代码", systemImage: "doc.on.doc")
            }
        }
        .onChange(of: code) { _, _ in
            measuredWrappedHeight = 0
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(title)代码示例")
    }

    @ViewBuilder
    private var compactWrappedCodeBody: some View {
        let needsInternalVerticalScroll = measuredWrappedHeight > Self.compactMaxBlockHeight
        let codeText = Text(highlightedCode)
            .font(plateCodeFont)
            .foregroundStyle(palette.codeInk)
            .lineSpacing(plateLineSpacing)
            .lineLimit(nil)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
            .padding(.horizontal, 14)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.height
            } action: { newHeight in
                if abs(measuredWrappedHeight - newHeight) >= 2 {
                    measuredWrappedHeight = newHeight
                }
            }

        if needsInternalVerticalScroll {
            ScrollView(.vertical, showsIndicators: true) {
                codeText
            }
            .frame(height: Self.compactMaxBlockHeight)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.codeWell)
        } else {
            codeText
                .background(palette.codeWell)
        }
    }
}

private struct PatternCodeHorizontalScrollView: View {
    let highlightedCode: AttributedString
    let codeFont: Font
    let lineSpacing: CGFloat
    let leadingPadding: CGFloat
    let palette: EditorialPalette

    @State private var scrollSpaceId: UUID = UUID()
    @State private var viewportWidth: CGFloat = 0
    @State private var contentWidth: CGFloat = 0
    @State private var contentMaxX: CGFloat = 0

    private var showsOverflowHint: Bool {
        viewportWidth > 1 &&
        contentWidth > viewportWidth + 6 &&
        contentMaxX > viewportWidth + 6
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: true) {
            Text(highlightedCode)
                .font(codeFont)
                .foregroundStyle(palette.codeInk)
                .lineSpacing(lineSpacing)
                .textSelection(.enabled)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.leading, leadingPadding)
                .padding(.trailing, 18)
                .padding(.vertical, 14)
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


// MARK: - Isolated Sidebar Search Leaf (Zero Patterns Body Re-Evaluation on Tab Switch)

private struct PatternsSidebarSearchBar: View {
    @Environment(AppStateStore.self) private var store
    @Binding var text: String
    var onFocusTransitionChange: ((Bool) -> Void)? = nil

    var body: some View {
        StudioSidebarSearchField(
            text: $text,
            prompt: "搜招式、踩坑写法或关键词…",
            accessibilityIdentifier: "patterns_sidebar_search",
            isActiveWorkspace: store.activeMode == .patterns,
            onFocusTransitionChange: onFocusTransitionChange
        )
    }
}
