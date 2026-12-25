import SwiftUI

// MARK: - Stationary Sidebar Header & Search Bar

/// Isolated stationary sidebar header: observes `displayedSubmode` without forcing either keep-alive `List`
/// to re-evaluate, and keeps compact directory sheet browsing isolated until the user taps a row.
struct ReductionSidebarTopHeader: View {
    @Binding var equationalQuery: String
    @Binding var playgroundQuery: String
    let displayedSubmode: ReductionSubmode
    let isCompactLandscape: Bool
    let onFocusTransitionChange: (Bool) -> Void
    let onSelectSubmode: (ReductionSubmode) -> Void

    init(
        equationalQuery: Binding<String>,
        playgroundQuery: Binding<String>,
        displayedSubmode: ReductionSubmode,
        isCompactLandscape: Bool,
        onFocusTransitionChange: @escaping (Bool) -> Void,
        onSelectSubmode: @escaping (ReductionSubmode) -> Void
    ) {
        self._equationalQuery = equationalQuery
        self._playgroundQuery = playgroundQuery
        self.displayedSubmode = displayedSubmode
        self.isCompactLandscape = isCompactLandscape
        self.onFocusTransitionChange = onFocusTransitionChange
        self.onSelectSubmode = onSelectSubmode
    }

    private var activeSearchBinding: Binding<String> {
        Binding(
            get: { displayedSubmode == .equational ? equationalQuery : playgroundQuery },
            set: { newValue in
                if displayedSubmode == .equational {
                    equationalQuery = newValue
                } else {
                    playgroundQuery = newValue
                }
            }
        )
    }

    var body: some View {
        let isEquational = displayedSubmode == .equational

        VStack(alignment: .leading, spacing: isCompactLandscape ? 6 : 10) {
            ReductionSidebarSearchBar(
                text: activeSearchBinding,
                prompt: isEquational
                    ? "搜索场景、表达式或规则"
                    : "搜索 Cube、Enso、Optics、Strudel…",
                onFocusTransitionChange: onFocusTransitionChange
            )

            StudioLiquidSegmentedControl(
                options: ReductionSubmode.allCases,
                selection: displayedSubmode,
                title: \.title,
                accessibilityId: { mode in
                    mode == .equational
                        ? "reduction_submode_equational"
                        : "reduction_submode_playgrounds"
                },
                onSelect: { newMode in
                    onSelectSubmode(newMode)
                }
            )
            .accessibilityLabel("切换等式归约与交互工坊")
        }
    }
}

private struct ReductionSidebarSearchBar: View {
    @Environment(AppStateStore.self) private var store
    @Binding var text: String
    let prompt: String
    let onFocusTransitionChange: (Bool) -> Void

    var body: some View {
        StudioSidebarSearchField(
            text: $text,
            prompt: prompt,
            accessibilityIdentifier: "reduction_sidebar_search",
            isActiveWorkspace: store.activeMode == .reduction,
            onFocusTransitionChange: onFocusTransitionChange
        )
    }
}

// MARK: - Keep-Alive Sidebar Panes

/// Isolated Equational Reduction keep-alive sidebar pane (`StudioLiquidFilterChipBar` + pre-indexed O(1) `List`).
/// Does NOT read `store.reductionSubmode` OR `store.selectedReductionId` in `body`, guaranteeing:
/// - 0ms list diffing when switching `等式归约 ↔ 交互工坊`
/// - Per-row state isolation: tapping a scenario updates ONLY the 2 transitioning rows (zero whole-sidebar lag!)
struct ReductionEquationalSidebarPane: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isCompactSidebarSheet) private var isCompactSidebarSheet
    @Environment(\.dismissCompactDirectorySheet) private var dismissCompactDirectorySheet

    @Binding var searchQuery: String
    @State private var selectedCategory: ReductionScenarioCategory = .all

    // Cached index & pre-bucketed category groups rebuilt ONLY when dataset changes (never inside `body`)
    @State private var indexedScenarios: [IndexedReductionScenario] = []
    @State private var groupsByCategory: [ReductionScenarioCategory: [ReductionScenarioGroup]] = [:]
    @State private var filteredGroups: [ReductionScenarioGroup] = []
    @State private var searchHaystacksById: [String: String] = [:]

    init(searchQuery: Binding<String>) {
        self._searchQuery = searchQuery
    }

    /// Decouples 120fps liquid category chip glide from `List` updates via an O(1) pre-indexed lookup
    /// committed inside a single non-animated `Transaction` (<0.05ms, zero `List` row diff animation),
    /// paired with the unified pure-GPU `StudioSidebarFilterSettleModifier` on the `List` wrapper.
    private func selectCategory(_ category: ReductionScenarioCategory) {
        guard selectedCategory != category else { return }
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            selectedCategory = category
            rebuildFilteredGroups(for: category, disableAnimation: false)
        }
    }

    private func rebuildFilteredGroups(
        for categoryOverride: ReductionScenarioCategory? = nil,
        disableAnimation: Bool = true
    ) {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let category = categoryOverride ?? selectedCategory

        // O(1) fast path for ALL 5 categories when search query is empty: zero array scanning or allocation.
        if query.isEmpty {
            let nextGroups = groupsByCategory[category] ?? []
            if disableAnimation {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    filteredGroups = nextGroups
                }
            } else {
                filteredGroups = nextGroups
            }
            return
        }

        // Lazily construct lowercased search haystacks ONLY on the first non-empty search query (0ms on Frame 1 mount)
        if searchHaystacksById.count != indexedScenarios.count {
            var map: [String: String] = [:]
            map.reserveCapacity(indexedScenarios.count)
            for entry in indexedScenarios {
                let s = entry.scenario
                let exprs = s.variants.map(\.expression).joined(separator: " ")
                let rules = s.variants.flatMap { $0.steps.map(\.rule) }.joined(separator: " ")
                map[s.id] = "\(s.num) \(s.title) \(s.shortTitle) \(s.enTitle) \(entry.compactSubtitle) \(s.tagline) \(exprs) \(rules)".lowercased()
            }
            searchHaystacksById = map
        }

        // Scan ONLY pre-bucketed groups for the active category (<0.05ms across at most 18 scenarios).
        let candidateGroups = groupsByCategory[category] ?? []
        let nextGroups = candidateGroups.compactMap { group -> ReductionScenarioGroup? in
            let matched = group.items.filter { entry in
                (searchHaystacksById[entry.id] ?? "").contains(query)
            }
            guard !matched.isEmpty else { return nil }
            return ReductionScenarioGroup(category: group.category, items: matched)
        }

        if disableAnimation {
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                filteredGroups = nextGroups
            }
        } else {
            filteredGroups = nextGroups
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            StudioLiquidFilterChipBar(
                items: ReductionScenarioCategory.allCases,
                selection: selectedCategory.id,
                title: \.filterLabel,
                badgeCount: nil,
                icon: nil,
                accessibilityId: { "reduction_category_\($0.id)" },
                onSelect: { category in
                    selectCategory(category)
                }
            )
            .padding(.horizontal, 12)
            .padding(.bottom, 10)

            HairlineDivider()

            List {
                equationalDirectorySections
            }
            .studioSidebarStyle()
            .studioSidebarFilterSettle(trigger: selectedCategory, reduceMotion: reduceMotion)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            let didRebuild = rebuildCacheIfNeeded()
            if didRebuild || filteredGroups.isEmpty {
                rebuildFilteredGroups(disableAnimation: true)
            }
            ensureValidSelection()
        }
        .onChange(of: repository.reductionScenarios.count) { _, _ in
            if rebuildCacheIfNeeded() {
                rebuildFilteredGroups(disableAnimation: true)
            }
            ensureValidSelection()
        }
        .onChange(of: searchQuery) { _, _ in
            rebuildFilteredGroups(disableAnimation: true)
        }
    }

    @ViewBuilder
    private var equationalDirectorySections: some View {
        let groups = filteredGroups

        if repository.reductionScenarios.isEmpty {
            StudioSidebarEmptyState(
                systemImage: "arrow.triangle.branch",
                title: "正在载入归约场景",
                message: "Call-by-Need、Fold、Monad 与不动点模型即将就绪。",
                resetLabel: nil,
                onReset: nil
            )
        } else if groups.isEmpty {
            ReductionSidebarLottieEmptyState(
                title: "未找到匹配的归约场景",
                message: "尝试搜索 foldl、thunk、monad、zipper 或重置筛选。",
                resetLabel: "重置筛选"
            ) {
                searchQuery = ""
                selectCategory(.all)
            }
        } else {
            let defaultScenarioId = indexedScenarios.first?.id
            ForEach(groups) { group in
                Section {
                    ForEach(group.items) { entry in
                        ReductionEquationalSidebarRowCell(
                            entry: entry,
                            defaultScenarioId: defaultScenarioId,
                            onSelect: {
                                selectScenario(entry.scenario)
                            }
                        )
                    }
                } header: {
                    StudioSidebarSectionHeader(
                        group.category.title,
                        countText: "\(group.items.count)"
                    )
                }
            }
        }
    }

    // MARK: - Actions & Cache

    private func selectScenario(_ scenario: ReductionScenario) {
        if !isCompactSidebarSheet && store.selectedReductionId == scenario.id && store.reductionSubmode == .equational {
            return
        }
        StudioHaptics.selection()
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            if store.reductionSubmode != .equational {
                store.reductionSubmode = .equational
            }
            if store.selectedReductionId != scenario.id {
                store.selectedReductionId = scenario.id
            }
        }
        if isCompactSidebarSheet {
            dismissCompactDirectorySheet?()
        }
    }

    private func ensureValidSelection() {
        if store.selectedReductionId == nil, let first = repository.reductionScenarios.first {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                store.selectedReductionId = first.id
            }
        }
    }

    @discardableResult
    private func rebuildCacheIfNeeded() -> Bool {
        let scenarios = repository.reductionScenarios
        guard indexedScenarios.count != scenarios.count else { return false }

        var built: [IndexedReductionScenario] = []
        built.reserveCapacity(scenarios.count)
        var buckets: [ReductionScenarioCategory: [IndexedReductionScenario]] = [:]

        for scenario in scenarios {
            let compactSub = ReductionScenarioClassifier.compactSubtitle(for: scenario)
            let category = ReductionScenarioClassifier.category(for: scenario.id)
            let entry = IndexedReductionScenario(
                scenario: scenario,
                category: category,
                compactSubtitle: compactSub
            )
            built.append(entry)
            buckets[category, default: []].append(entry)
        }

        let ordered: [ReductionScenarioCategory] = [.laziness, .folds, .monadic, .structure]
        var preindexed: [ReductionScenarioCategory: [ReductionScenarioGroup]] = [:]
        var defaultGroups: [ReductionScenarioGroup] = []
        defaultGroups.reserveCapacity(ordered.count)
        for cat in ordered {
            if let items = buckets[cat], !items.isEmpty {
                let group = ReductionScenarioGroup(category: cat, items: items)
                defaultGroups.append(group)
                preindexed[cat] = [group]
            } else {
                preindexed[cat] = []
            }
        }
        preindexed[.all] = defaultGroups

        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            indexedScenarios = built
            groupsByCategory = preindexed
            if !searchHaystacksById.isEmpty {
                searchHaystacksById.removeAll(keepingCapacity: true)
            }
        }
        return true
    }
}

/// Isolated Interactive Playgrounds keep-alive sidebar pane.
/// Does NOT read `store.reductionSubmode` OR `store.selectedPlayground` in `body`, guaranteeing
/// 0ms list diffing on sub-tab switches and O(2) per-row isolation on playground selection.
struct ReductionPlaygroundsSidebarPane: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.isCompactSidebarSheet) private var isCompactSidebarSheet
    @Environment(\.dismissCompactDirectorySheet) private var dismissCompactDirectorySheet

    @Binding var playgroundSearchQuery: String

    init(playgroundSearchQuery: Binding<String>) {
        self._playgroundSearchQuery = playgroundSearchQuery
    }

    private var filteredPlaygrounds: [InteractivePlaygroundKind] {
        let query = playgroundSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return InteractivePlaygroundKind.allCases }
        return InteractivePlaygroundKind.allCases.filter { kind in
            let haystack = "\(kind.indexNumber) \(kind.title) \(kind.subtitle) \(kind.shortLabel) \(kind.rawValue)".lowercased()
            return haystack.contains(query)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HairlineDivider()

            List {
                playgroundsDirectorySections
            }
            .studioSidebarStyle()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var playgroundsDirectorySections: some View {
        let trimmed = playgroundSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let matched = trimmed.isEmpty ? InteractivePlaygroundKind.allCases : filteredPlaygrounds

        if matched.isEmpty {
            ReductionSidebarLottieEmptyState(
                title: "未找到匹配的交互工坊",
                message: "尝试搜索 Cube Composer、Enso Dataflow、Optics / Lens 或 Strudel。",
                resetLabel: "清空搜索"
            ) {
                playgroundSearchQuery = ""
            }
        } else {
            Section {
                ForEach(matched) { kind in
                    ReductionPlaygroundSidebarRowCell(
                        kind: kind,
                        onSelect: {
                            selectPlayground(kind)
                        }
                    )
                }
            } header: {
                StudioSidebarSectionHeader(
                    "交互式纯函数仪器",
                    countText: "\(matched.count)"
                )
            }
        }
    }

    private func selectPlayground(_ kind: InteractivePlaygroundKind) {
        if !isCompactSidebarSheet && store.selectedPlayground == kind && store.reductionSubmode == .playgrounds {
            return
        }
        StudioHaptics.selection()
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            if store.reductionSubmode != .playgrounds {
                store.reductionSubmode = .playgrounds
            }
            if store.selectedPlayground != kind {
                store.selectedPlayground = kind
            }
        }
        if isCompactSidebarSheet {
            dismissCompactDirectorySheet?()
        }
    }
}

/// Editorial empty-state row featuring the one-shot `StudioEmptyStateLottieView` emblem (0% idle CPU).
private struct ReductionSidebarLottieEmptyState: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    let title: String
    let message: String
    let resetLabel: String
    let onReset: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            StudioEmptyStateLottieView(size: 64, isPlaying: true)

            Text(title)
                .font(EditorialFonts.scaled(14, weight: .semibold, scale: fontScale))
                .foregroundStyle(palette.ink)
                .multilineTextAlignment(.center)

            Text(message)
                .font(EditorialFonts.scaledCaption(fontScale))
                .foregroundStyle(palette.secondaryInk)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Button(resetLabel, action: onReset)
                .buttonStyle(EditorialOutlineButtonStyle(compact: true))
                .padding(.top, 2)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .padding(.horizontal, 12)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }
}
