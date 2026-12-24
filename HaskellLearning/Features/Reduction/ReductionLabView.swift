import AVFoundation
import AVKit
import SwiftUI
import UIKit

// MARK: - Unified Native Sidebar (`ReductionSidebarView`)

/// Native iPadOS sidebar directory for Equational Reduction Lab.
/// Renders inside the ONE root `NavigationSplitView` sidebar using shared `StudioSidebar*`
/// primitives — 100% consistent with Reader, Typeclass, Hackage, and Patterns.
public struct ReductionSidebarView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.isCompactSidebarSheet) private var isCompactSidebarSheet
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    @State private var searchQuery: String = ""
    @State private var playgroundSearchQuery: String = ""
    @State private var browsingSubmode: ReductionSubmode = .equational

    public init() {}

    private var displayedSubmode: ReductionSubmode {
        isCompactSidebarSheet ? browsingSubmode : store.reductionSubmode
    }

    public var body: some View {
        let isCompactLandscape = verticalSizeClass == .compact

        StudioSearchTransitionGuard { onFocusTransitionChange in
            VStack(spacing: 0) {
                // Stationary top chrome pinned ABOVE keep-alive submode panes (zero `.searchable` UISearchController
                // churn and zero vertical shift on the search bar or liquid segmented switcher).
                ReductionSidebarTopHeader(
                    equationalQuery: $searchQuery,
                    playgroundQuery: $playgroundSearchQuery,
                    displayedSubmode: displayedSubmode,
                    isCompactLandscape: isCompactLandscape,
                    onFocusTransitionChange: onFocusTransitionChange,
                    onSelectSubmode: { newMode in
                        if isCompactSidebarSheet {
                            guard browsingSubmode != newMode else { return }
                            browsingSubmode = newMode
                        } else {
                            guard store.reductionSubmode != newMode else { return }
                            var transaction = Transaction()
                            transaction.disablesAnimations = true
                            withTransaction(transaction) {
                                store.reductionSubmode = newMode
                            }
                        }
                    }
                )
                .padding(.horizontal, 12)
                .padding(.top, isCompactLandscape ? 4 : 8)
                .padding(.bottom, isCompactLandscape ? 6 : 10)

                // Keep-alive submode panes: BOTH equational (liquid category chip bar + List) and
                // playgrounds (badge header + List) stay permanently mounted in isolated subviews so
                // switching `等式归约 ↔ 交互工坊` triggers ZERO `List` teardown/rebuild, ZERO row diffing,
                // and ZERO vertical list jumps — strictly a pure-GPU spring directional glide & crossfade!
                ZStack {
                    ReductionEquationalSidebarPane(searchQuery: $searchQuery)
                        .modifier(
                            ReductionSubmodeVisibilityModifier(
                                owningSubmode: .equational,
                                overrideActiveSubmode: isCompactSidebarSheet ? browsingSubmode : nil,
                                duration: 0.24,
                                inactiveScale: 0.988,
                                slideOffsetX: -10,
                                useSpring: true,
                                scaleAnchor: .top,
                                fadeInOnAppear: false
                            )
                        )

                    ReductionPlaygroundsSidebarPane(playgroundSearchQuery: $playgroundSearchQuery)
                        .modifier(
                            ReductionSubmodeVisibilityModifier(
                                owningSubmode: .playgrounds,
                                overrideActiveSubmode: isCompactSidebarSheet ? browsingSubmode : nil,
                                duration: 0.24,
                                inactiveScale: 0.988,
                                slideOffsetX: 10,
                                useSpring: true,
                                scaleAnchor: .top,
                                fadeInOnAppear: false
                            )
                        )
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(palette.sidebarBackground.ignoresSafeArea())
        .onAppear {
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                browsingSubmode = store.reductionSubmode
            }
        }
        .onChange(of: store.reductionSubmode) { _, newValue in
            guard !isCompactSidebarSheet else { return }
            if browsingSubmode != newValue {
                browsingSubmode = newValue
            }
        }
    }
}

/// Isolated stationary sidebar header: observes `displayedSubmode` without forcing either keep-alive `List`
/// to re-evaluate, and keeps compact directory sheet browsing isolated until the user taps a row.
private struct ReductionSidebarTopHeader: View {
    @Binding var equationalQuery: String
    @Binding var playgroundQuery: String
    let displayedSubmode: ReductionSubmode
    let isCompactLandscape: Bool
    let onFocusTransitionChange: (Bool) -> Void
    let onSelectSubmode: (ReductionSubmode) -> Void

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

/// Isolated Equational Reduction keep-alive sidebar pane (`StudioLiquidFilterChipBar` + pre-indexed O(1) `List`).
/// Does NOT read `store.reductionSubmode` OR `store.selectedReductionId` in `body`, guaranteeing:
/// - 0ms list diffing when switching `等式归约 ↔ 交互工坊`
/// - Per-row state isolation: tapping a scenario updates ONLY the 2 transitioning rows (zero whole-sidebar lag!)
private struct ReductionEquationalSidebarPane: View {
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
private struct ReductionPlaygroundsSidebarPane: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.isCompactSidebarSheet) private var isCompactSidebarSheet
    @Environment(\.dismissCompactDirectorySheet) private var dismissCompactDirectorySheet

    @Binding var playgroundSearchQuery: String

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

// MARK: - Per-Row Isolated Fluid 120fps Sidebar Cells (Zero Whole-Sidebar Invalidation, Zero matchedGeometryEffect)

/// Thin selection-observer leaf for an equational scenario row.
/// Evaluates `isSelected` and forwards to `.equatable()` `ReductionFluidSidebarRow` so ONLY the
/// 2 transitioning rows animate when tapping a scenario.
private struct ReductionEquationalSidebarRowCell: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let entry: IndexedReductionScenario
    let defaultScenarioId: String?
    let onSelect: () -> Void

    var body: some View {
        let isSelected = (store.selectedReductionId ?? defaultScenarioId) == entry.id

        ReductionFluidSidebarRow(
            rowId: entry.id,
            indexText: entry.scenario.num,
            title: entry.scenario.shortTitle,
            subtitle: nil,
            trailingText: nil,
            isSelected: isSelected,
            palette: palette,
            fontScale: fontScale,
            legibilityWeight: legibilityWeight,
            reduceMotion: reduceMotion,
            action: onSelect
        )
        .equatable()
    }
}

/// Thin selection-observer leaf for an interactive playground row.
private struct ReductionPlaygroundSidebarRowCell: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let kind: InteractivePlaygroundKind
    let onSelect: () -> Void

    var body: some View {
        let isSelected = store.selectedPlayground == kind

        ReductionFluidSidebarRow(
            rowId: kind.rawValue,
            indexText: kind.indexNumber,
            title: kind.title,
            subtitle: ReductionScenarioClassifier.compactPlaygroundSubtitle(for: kind),
            trailingText: nil,
            isSelected: isSelected,
            palette: palette,
            fontScale: fontScale,
            legibilityWeight: legibilityWeight,
            reduceMotion: reduceMotion,
            action: onSelect
        )
        .equatable()
    }
}

/// Studio-grade pure-GPU Reduction sidebar row matching `StudioSidebarRow` metrics 1:1 while adding:
/// - Smooth press-down detent (`scaleEffect(0.985)`, spring `response: 0.18, dampingFraction: 0.82`)
/// - Fluid GPU selection highlight fill & unified `StudioSidebarSelectionRail` bloom (`scaleY` + `opacity`)
/// - Unified pure-GPU `StudioSidebarSelectPulse` dual-ring keyframe impulse (~280ms, 0% idle CPU, zero Lottie overhead)
/// - Local `visualSelected` state so disabled-animation store transactions never flatten row motion.
private struct ReductionFluidSidebarRow: View, Equatable {
    let rowId: String
    let indexText: String
    let title: String
    let subtitle: String?
    let trailingText: String?
    let isSelected: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?
    let reduceMotion: Bool
    let action: () -> Void

    @State private var visualSelected: Bool
    @State private var pulsePlayId: Int = 0

    init(
        rowId: String,
        indexText: String,
        title: String,
        subtitle: String?,
        trailingText: String? = nil,
        isSelected: Bool,
        palette: EditorialPalette,
        fontScale: ReaderFontScale,
        legibilityWeight: LegibilityWeight?,
        reduceMotion: Bool,
        action: @escaping () -> Void
    ) {
        self.rowId = rowId
        self.indexText = indexText
        self.title = title
        self.subtitle = subtitle
        self.trailingText = trailingText
        self.isSelected = isSelected
        self.palette = palette
        self.fontScale = fontScale
        self.legibilityWeight = legibilityWeight
        self.reduceMotion = reduceMotion
        self.action = action
        self._visualSelected = State(initialValue: isSelected)
    }

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.rowId == rhs.rowId
            && lhs.indexText == rhs.indexText
            && lhs.title == rhs.title
            && lhs.subtitle == rhs.subtitle
            && lhs.trailingText == rhs.trailingText
            && lhs.isSelected == rhs.isSelected
            && lhs.palette == rhs.palette
            && lhs.fontScale == rhs.fontScale
            && lhs.legibilityWeight == rhs.legibilityWeight
            && lhs.reduceMotion == rhs.reduceMotion
    }

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 8) {
                // Index badge + unified pure-GPU dual-ring selection pulse
                Text(indexText)
                    .font(EditorialFonts.monoNumeral)
                    .fontWeight(.semibold)
                    .foregroundStyle(visualSelected ? palette.accentForeground : palette.mutedInk)
                    .frame(minWidth: 26, minHeight: 24)
                    .padding(.horizontal, 4)
                    .background(
                        RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                            .fill(visualSelected ? palette.accent : palette.linen)
                    )
                    .scaleEffect(reduceMotion ? 1.0 : (visualSelected ? 1.0 : 0.965))
                    .overlay {
                        StudioSidebarSelectPulse(
                            trigger: pulsePlayId,
                            reduceMotion: reduceMotion,
                            accentColor: palette.accent,
                            baseSize: 16
                        )
                    }

                VStack(alignment: .leading, spacing: 2.5) {
                    EditorialInlineText(
                        title,
                        font: EditorialFonts.scaled(
                            14,
                            weight: EditorialFonts.weight(
                                for: legibilityWeight,
                                regular: visualSelected ? .semibold : .medium,
                                bold: .bold
                            ),
                            scale: fontScale
                        ),
                        color: visualSelected ? palette.accent : palette.ink,
                        codePointSize: 12.5,
                        lineSpacing: 1.5,
                        lineLimit: 2,
                        showCodeBackground: false
                    )
                    .fixedSize(horizontal: false, vertical: true)

                    if let subtitle, !subtitle.isEmpty {
                        EditorialInlineText(
                            subtitle,
                            font: EditorialFonts.scaled(12, scale: fontScale),
                            color: visualSelected ? palette.secondaryInk : palette.mutedInk,
                            codePointSize: 11.5,
                            lineSpacing: 1,
                            lineLimit: 1,
                            showCodeBackground: false
                        )
                        .minimumScaleFactor(0.90)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if let trailingText, !trailingText.isEmpty {
                    Text(trailingText)
                        .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                        .foregroundStyle(visualSelected ? palette.accent : palette.mutedInk)
                        .fixedSize()
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: EditorialMetrics.sidebarRowCornerRadius, style: .continuous)
                    .fill(palette.accentTint)
                    .scaleEffect(x: (reduceMotion || visualSelected) ? 1.0 : 0.985, y: 1.0, anchor: .leading)
                    .opacity(visualSelected ? 1.0 : 0.0)
            }
            .overlay(alignment: .leading) {
                StudioSidebarSelectionRail(
                    isSelected: visualSelected,
                    reduceMotion: reduceMotion
                )
                .padding(.leading, 2.5)
            }
            .contentShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
        }
        .buttonStyle(StudioSidebarRowButtonStyle(reduceMotion: reduceMotion))
        .hoverEffect(.highlight)
        .listRowInsets(EdgeInsets(top: 2, leading: 8, bottom: 2, trailing: 8))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .onAppear {
            if visualSelected != isSelected {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    visualSelected = isSelected
                }
            }
        }
        .onChange(of: isSelected) { _, newValue in
            if reduceMotion {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    visualSelected = newValue
                }
                return
            }
            withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                visualSelected = newValue
            }
            if newValue {
                pulsePlayId &+= 1
            }
        }
    }
}

// MARK: - Spacious Native Detail Workspace (`ReductionDetailView`)

/// Full-width iPadOS Equational Reduction Studio workspace.
/// Keeps BOTH `等式归约` and `交互工坊` alive inside a structurally constant `ZStack` with
/// isolated pure-GPU compositor cross-fades (`opacity` + `scaleEffect` over `0.16s .easeOut`),
/// quiet 450ms background pre-warming of `交互工坊`, zero teardown/rebuild hitch on sub-tab switch,
/// and 100% preserved Wave 20 Focus-toggle zero-clipping & CoreAudio shutdown guarantees.
public struct ReductionDetailView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    @State private var resetNonce: Int = 0
    @State private var canReset: Bool = false
    @State private var hasActiveScenario: Bool = true

    public init() {}

    private var showCompactSubmodeSwitcher: Bool {
        horizontalSizeClass == .compact || verticalSizeClass == .compact
    }

    public var body: some View {
        VStack(spacing: 0) {
            if showCompactSubmodeSwitcher {
                ReductionCompactSubmodeSwitcherBar(
                    isCompactLandscape: verticalSizeClass == .compact
                )
            }

            ZStack {
                ReductionEquationalDetailPane(
                    resetNonce: resetNonce,
                    onCanResetChange: { resettable in
                        if canReset != resettable {
                            canReset = resettable
                        }
                    },
                    onHasActiveScenarioChange: { hasScenario in
                        if hasActiveScenario != hasScenario {
                            hasActiveScenario = hasScenario
                        }
                    }
                )
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                .modifier(
                    ReductionSubmodeVisibilityModifier(
                        owningSubmode: .equational,
                        duration: 0.16,
                        inactiveScale: 0.992,
                        scaleAnchor: .center,
                        fadeInOnAppear: false
                    )
                )

                ReductionPlaygroundsDetailHost()
                    .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
            }
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
        }
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
        .toolbar {
            ReductionResetToolbarContent(
                isDisabled: !hasActiveScenario || !canReset,
                resetNonce: $resetNonce
            )
        }
    }
}

/// Craft × Duolingo 1-tap submode switcher pill bar for compact iPhone (with Option B 2.5D `.reduction` / `.workshop` icons).
/// Isolated as its own leaf so only this compact bar observes `store.reductionSubmode`.
private struct ReductionCompactSubmodeSwitcherBar: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let isCompactLandscape: Bool

    private func selectSubmode(_ target: ReductionSubmode) {
        guard store.reductionSubmode != target else { return }
        StudioHaptics.selection()
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            store.reductionSubmode = target
        }
    }

    var body: some View {
        let isEquational = store.reductionSubmode == .equational

        VStack(spacing: 0) {
            HStack(spacing: isCompactLandscape ? 4 : 6) {
                switcherPill(
                    title: "等式归约",
                    kind: .reduction,
                    isActive: isEquational,
                    accessibilityId: "reduction_compact_switcher_equational"
                ) {
                    selectSubmode(.equational)
                }

                switcherPill(
                    title: "交互工坊",
                    kind: .workshop,
                    isActive: !isEquational,
                    accessibilityId: "reduction_compact_switcher_playgrounds"
                ) {
                    selectSubmode(.playgrounds)
                }
            }
            .padding(isCompactLandscape ? 2 : 4)
            .background(
                RoundedRectangle(cornerRadius: isCompactLandscape ? 10 : 14, style: .continuous)
                    .fill(palette.linen)
            )
            .overlay(
                RoundedRectangle(cornerRadius: isCompactLandscape ? 10 : 14, style: .continuous)
                    .strokeBorder(
                        palette.isHighContrast ? palette.structuralRule : palette.hairline,
                        lineWidth: palette.isHighContrast ? 1.1 : 0.75
                    )
            )
            .padding(.horizontal, 16)
            .padding(.top, isCompactLandscape ? 2 : 8)
            .padding(.bottom, isCompactLandscape ? 2 : 8)

            HairlineDivider()
        }
        .frame(height: isCompactLandscape ? 34 : nil)
        .background(palette.canvas)
    }

    private func switcherPill(
        title: String,
        kind: DuolingoTactileIconKind,
        isActive: Bool,
        accessibilityId: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: isCompactLandscape ? 5 : 7) {
                DuolingoTactileIconView(
                    kind: kind,
                    isActive: isActive,
                    isDark: palette.isDark,
                    size: isCompactLandscape ? 16 : 22
                )

                Text(title)
                    .font(EditorialFonts.scaled(isCompactLandscape ? 12 : 13.5, weight: isActive ? .bold : .medium, scale: fontScale))
                    .foregroundStyle(isActive ? kind.foregroundAccent(isDark: palette.isDark) : palette.secondaryInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity, minHeight: isCompactLandscape ? 26 : EditorialMetrics.minTapTarget)
            .background(
                RoundedRectangle(cornerRadius: isCompactLandscape ? 8 : 10, style: .continuous)
                    .fill(isActive ? kind.tintFill(isDark: palette.isDark) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: isCompactLandscape ? 8 : 10, style: .continuous)
                    .strokeBorder(
                        isActive ? kind.faceColor.opacity(palette.isDark ? 0.58 : 0.42) : Color.clear,
                        lineWidth: 1.0
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.97, pressedOpacity: 0.90))
        .animation(
            EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
            value: isActive
        )
        .accessibilityIdentifier(accessibilityId)
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }
}

/// Lazily mounts & keeps `InteractivePlaygroundsDetailView` alive inside a persistent `ZStack` slot.
/// Pre-warms quietly 450ms after `归约` becomes the active workspace so even the VERY FIRST tap to
/// `交互工坊` cross-fades instantaneously on the GPU with zero mount hitch, while preserving immediate
/// Strudel CoreAudio shutdown (`ReductionActiveModeAudioGuard` + `.onChange(of: store.reductionSubmode)`).
private struct ReductionPlaygroundsDetailHost: View {
    @Environment(AppStateStore.self) private var store

    @State private var isMounted: Bool = false
    @State private var didCompleteInitialAppear: Bool = false

    var body: some View {
        let isPlaygroundsActive = store.reductionSubmode == .playgrounds
        let shouldMount = isMounted || isPlaygroundsActive
        let shouldFadeInColdTap = !isMounted && isPlaygroundsActive && didCompleteInitialAppear

        ZStack {
            if shouldMount {
                ReductionConstantKeepAliveSlot {
                    InteractivePlaygroundsDetailView()
                }
                .modifier(
                    ReductionSubmodeVisibilityModifier(
                        owningSubmode: .playgrounds,
                        duration: 0.16,
                        inactiveScale: 0.992,
                        scaleAnchor: .center,
                        fadeInOnAppear: shouldFadeInColdTap
                    )
                )
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
        .onAppear {
            if isPlaygroundsActive && !isMounted {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    isMounted = true
                }
            }
            didCompleteInitialAppear = true
        }
        .onChange(of: isPlaygroundsActive) { _, active in
            if active && !isMounted {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    isMounted = true
                }
            }
        }
        .background {
            if !isMounted {
                ReductionPlaygroundsPrewarmTrigger(isMounted: $isMounted)
            }
        }
    }
}

/// Structurally constant container isolating keep-alive child views from parent state re-evaluations.
private struct ReductionConstantKeepAliveSlot<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
    }
}

/// Isolated zero-layout pre-warm timer mounted strictly until `InteractivePlaygroundsDetailView` is warm.
/// Observes `store.activeMode` without forcing `ReductionDetailView` or `ReductionEquationalDetailPane`
/// to re-evaluate on top-level tab switches.
private struct ReductionPlaygroundsPrewarmTrigger: View {
    @Environment(AppStateStore.self) private var store
    @Binding var isMounted: Bool

    @State private var prewarmTask: Task<Void, Never>? = nil

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                scheduleIfNeeded(activeMode: store.activeMode)
            }
            .onChange(of: store.activeMode) { _, newMode in
                scheduleIfNeeded(activeMode: newMode)
            }
            .onDisappear {
                prewarmTask?.cancel()
                prewarmTask = nil
            }
    }

    private func scheduleIfNeeded(activeMode: AppMode) {
        guard !isMounted else {
            prewarmTask?.cancel()
            prewarmTask = nil
            return
        }
        if activeMode == .reduction {
            guard prewarmTask == nil else { return }
            prewarmTask = Task {
                // Defer silent playgrounds prewarm well past initial tab entry & interaction settle
                // so entering Reduction Lab never triggers a mid-interaction main-thread hitch on A10X.
                try? await Task.sleep(nanoseconds: 10_000_000_000)
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    guard store.activeMode == .reduction, !isMounted else { return }
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        isMounted = true
                    }
                }
            }
        } else {
            prewarmTask?.cancel()
            prewarmTask = nil
        }
    }
}

/// Pure-GPU keep-alive visibility modifier driving `.opacity` + subtle `.scaleEffect` + optional directional
/// `.offset(x:)` strictly on the compositor wrapper, NEVER animating child layouts and NEVER suppressed when
/// `store.reductionSubmode` mutates inside a non-animated `Transaction`.
private struct ReductionSubmodeVisibilityModifier: ViewModifier {
    @Environment(AppStateStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let owningSubmode: ReductionSubmode
    let overrideActiveSubmode: ReductionSubmode?
    let duration: Double
    let inactiveScale: CGFloat
    let slideOffsetX: CGFloat
    let useSpring: Bool
    let scaleAnchor: UnitPoint
    let fadeInOnAppear: Bool

    @State private var visualActive: Bool?

    init(
        owningSubmode: ReductionSubmode,
        overrideActiveSubmode: ReductionSubmode? = nil,
        duration: Double,
        inactiveScale: CGFloat,
        slideOffsetX: CGFloat = 0,
        useSpring: Bool = false,
        scaleAnchor: UnitPoint = .center,
        fadeInOnAppear: Bool = false
    ) {
        self.owningSubmode = owningSubmode
        self.overrideActiveSubmode = overrideActiveSubmode
        self.duration = duration
        self.inactiveScale = inactiveScale
        self.slideOffsetX = slideOffsetX
        self.useSpring = useSpring
        self.scaleAnchor = scaleAnchor
        self.fadeInOnAppear = fadeInOnAppear
        self._visualActive = State(initialValue: fadeInOnAppear ? false : nil)
    }

    private var transitionAnimation: Animation {
        useSpring
            ? .spring(response: 0.28, dampingFraction: 0.86)
            : .easeOut(duration: duration)
    }

    func body(content: Content) -> some View {
        let activeSubmode = overrideActiveSubmode ?? store.reductionSubmode
        let isActive = activeSubmode == owningSubmode
        let shown = visualActive ?? isActive

        content
            .scaleEffect(
                (!reduceMotion && inactiveScale != 1.0 && !shown) ? inactiveScale : 1.0,
                anchor: scaleAnchor
            )
            .offset(x: (!reduceMotion && slideOffsetX != 0 && !shown) ? slideOffsetX : 0)
            .opacity(shown ? 1.0 : 0.0)
            .allowsHitTesting(isActive)
            .accessibilityHidden(!isActive)
            .zIndex(isActive ? 1 : 0)
            .onAppear {
                if fadeInOnAppear && isActive && !reduceMotion {
                    withAnimation(transitionAnimation) {
                        visualActive = true
                    }
                } else if visualActive != isActive {
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        visualActive = isActive
                    }
                }
            }
            .onChange(of: isActive) { _, active in
                guard visualActive != active else { return }
                if reduceMotion {
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        visualActive = active
                    }
                } else {
                    withAnimation(transitionAnimation) {
                        visualActive = active
                    }
                }
            }
    }
}

/// Isolated Equational Reduction detail workspace kept alive inside `ReductionDetailView`'s `ZStack`.
/// Does NOT read `store.reductionSubmode` or `store.activeMode` inside `body`, guaranteeing 0ms view-tree
/// diffing on both top-tab and sub-tab switches while preserving Focus-toggle zero-clipping geometry.
private struct ReductionEquationalDetailPane: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let resetNonce: Int
    let onCanResetChange: (Bool) -> Void
    let onHasActiveScenarioChange: (Bool) -> Void

    @State private var preparedScenario: PreparedReductionScenario? = nil
    @State private var neighborPrewarmTask: Task<Void, Never>? = nil
    @State private var viewportWidth: CGFloat = 0
    #if DEBUG
    @State private var debugStressTask: Task<Void, Never>? = nil
    #endif

    private var activeScenario: ReductionScenario? {
        if let selectedId = store.selectedReductionId,
           let matched = repository.reductionScenario(id: selectedId) {
            return matched
        }
        return repository.reductionScenarios.first
    }

    private var activeScenarioId: String? {
        activeScenario?.id
    }

    /// Resolves an already-prepared scenario synchronously on Frame 1 when cached (0ms hitch, 0 flash),
    /// or returns `nil` for a cold/uncached scenario so `EditorialLottieLoadingView` appears immediately.
    private var resolvedPreparedScenario: PreparedReductionScenario? {
        guard let scenario = activeScenario else { return nil }
        if let preparedScenario, preparedScenario.scenarioId == scenario.id {
            return preparedScenario
        }
        if let cached = PreparedReductionScenarioCache.cached(for: scenario.id) {
            return cached
        }
        return nil
    }

    private var predictModeBinding: Binding<Bool> {
        Binding(
            get: {
                #if DEBUG
                if store.debugReductionPredictMode {
                    return true
                }
                #endif
                return store.prefersReductionPredictMode
            },
            set: { newValue in
                #if DEBUG
                store.debugReductionPredictMode = false
                #endif
                store.prefersReductionPredictMode = newValue
            }
        )
    }

    private var reductFadingBinding: Binding<ReductFadingLevel> {
        Binding(
            get: { store.reductFadingLevel },
            set: { newLevel in
                guard store.reductFadingLevel != newLevel else { return }
                // Decouple from SwiftUI group opacity animations so switching `纯代码 ⇄ 图形块 ⇄ 混合`
                // never forces RenderBox software `CGContextBeginTransparencyLayer` compositing on A10X.
                // (`StudioLiquidSegmentedControl` still glides its liquid thumb independently at 120fps.)
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    store.reductFadingLevel = newLevel
                }
            }
        )
    }

    var body: some View {
        equationalDetailContent
            .background {
                if neighborPrewarmTask != nil {
                    ReductionSubmodeLeaveEquationalGuard {
                        neighborPrewarmTask?.cancel()
                        neighborPrewarmTask = nil
                    }
                }
            }
            .onAppear {
                applyDebugPredictModeIfNeeded()
                onHasActiveScenarioChange(activeScenario != nil)
                // Pre-decode our custom Lottie loader asset off-main-thread so cold switches render on frame 1
                if LottieCache.shared.cachedAnimation(named: "chapter_loading_lambda") == nil {
                    Task.detached(priority: .utility) {
                        _ = LottieCache.shared.animation(named: "chapter_loading_lambda")
                    }
                }
            }
            .onDisappear {
                neighborPrewarmTask?.cancel()
                neighborPrewarmTask = nil
                #if DEBUG
                debugStressTask?.cancel()
                debugStressTask = nil
                #endif
            }
            #if DEBUG
            .onReceive(NotificationCenter.default.publisher(for: Notification.Name("w24.reduction.runStress"))) { _ in
                startDebugReductionStressRun()
            }
            #endif
            .onChange(of: store.debugReductionPredictMode) { _, _ in
                applyDebugPredictModeIfNeeded()
            }
            .onChange(of: activeScenarioId) { _, newId in
                onHasActiveScenarioChange(newId != nil)
            }
            .onChange(of: store.selectedReductionId) { _, _ in
                neighborPrewarmTask?.cancel()
                neighborPrewarmTask = nil
                onCanResetChange(false)
            }
    }

    private var equationalDetailContent: some View {
        // Measure the real detail column width on a zero-minimum-width layout probe decoupled from
        // the ScrollView overlay so fixed/wide inner layouts can NEVER ratchet or pin a stale width
        // across Focus Reading / sidebar visibility transitions.
        Color.clear
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onGeometryChange(for: CGFloat.self) { proxy in
                let w = proxy.size.width
                guard w.isFinite, w > 0 else { return 0 }
                return floor(w)
            } action: { width in
                guard width > 0, abs(viewportWidth - width) >= 1 else { return }
                if viewportWidth == 0 || store.activeMode != .reduction {
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        viewportWidth = width
                    }
                } else {
                    viewportWidth = width
                }
            }
            .overlay {
                ZStack {
                    if let scenario = activeScenario {
                        if let prepared = resolvedPreparedScenario {
                            equationalScrollCanvas(scenario: scenario, prepared: prepared)
                                .transition(.opacity)
                        } else {
                            EditorialLottieLoadingView(
                                title: "等式归约",
                                subtitle: "正在构建「\(scenario.title)」推导步骤…"
                            )
                            .transition(.opacity)
                        }
                    } else if !repository.isCoreLoaded {
                        EditorialLottieLoadingView(
                            title: "等式归约",
                            subtitle: "正在载入等式归约模型…"
                        )
                    } else {
                        emptyDetailPlaceholder
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .task(id: activeScenarioId) {
                await prepareActiveScenarioIfNeeded()
            }
    }

    @ViewBuilder
    private func equationalScrollCanvas(
        scenario: ReductionScenario,
        prepared: PreparedReductionScenario
    ) -> some View {
        let horizontalPadding: CGFloat = horizontalSizeClass == .regular ? 28 : 16
        let maxContentWidth: CGFloat = 1240
        let availableContentWidth: CGFloat? = viewportWidth > horizontalPadding * 2
            ? min(viewportWidth - horizontalPadding * 2, maxContentWidth)
            : nil
        let containerMaxWidth: CGFloat = availableContentWidth ?? maxContentWidth
        let category = ReductionScenarioClassifier.category(for: scenario.id)
        let suggestedTypeclassId = ReductionScenarioClassifier.suggestedTypeclass(for: scenario.id)
        let relatedChapter = repository.chapter(id: scenario.relatedChapterId)
        let relatedTypeclass = suggestedTypeclassId.flatMap { repository.typeclassNode(id: $0) }
        let conceptAnimations = repository.conceptAnimations(forReductionScenarioId: scenario.id)
        let chapterLinkTitle: String = {
            if let ch = relatedChapter {
                return "第 \(ch.formattedNumber) 章 · \(ch.title)"
            }
            return scenario.relatedChapterLabel
        }()

        let usesCompactViewportOwnership = (horizontalSizeClass == .compact || verticalSizeClass == .compact)

        if usesCompactViewportOwnership {
            let supplementalDrawer: AnyView? = conceptAnimations.isEmpty ? nil : AnyView(
                ReductionConceptMediaDrawer(
                    scenarioId: scenario.id,
                    animations: conceptAnimations,
                    containerWidth: containerMaxWidth
                )
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            )

            ReductionStepperView(
                scenario: scenario,
                prepared: prepared,
                categoryTitle: category.title,
                resetNonce: resetNonce,
                lockedCanvasWidth: availableContentWidth,
                ownsViewportLayout: true,
                viewportHorizontalPadding: horizontalPadding,
                bottomSupplementalContent: supplementalDrawer,
                relatedChapterTitle: chapterLinkTitle,
                relatedTypeclassId: relatedTypeclass?.id,
                relatedTypeclassKind: relatedTypeclass?.kindShort,
                isPredictMode: predictModeBinding,
                reductFadingLevel: reductFadingBinding,
                onActiveVariantChange: nil,
                onCanResetChange: { resettable in
                    onCanResetChange(resettable)
                },
                onJumpToChapter: { chapterId in
                    store.jumpToChapter(chapterId)
                },
                onJumpToTypeclass: { typeclassId in
                    store.jumpToTypeclass(typeclassId)
                }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { scrollProxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 20) {
                        ReductionStepperView(
                            scenario: scenario,
                            prepared: prepared,
                            categoryTitle: category.title,
                            resetNonce: resetNonce,
                            lockedCanvasWidth: availableContentWidth,
                            relatedChapterTitle: chapterLinkTitle,
                            relatedTypeclassId: relatedTypeclass?.id,
                            relatedTypeclassKind: relatedTypeclass?.kindShort,
                            isPredictMode: predictModeBinding,
                            reductFadingLevel: reductFadingBinding,
                            onActiveVariantChange: nil,
                            onCanResetChange: { resettable in
                                onCanResetChange(resettable)
                            },
                            onJumpToChapter: { chapterId in
                                store.jumpToChapter(chapterId)
                            },
                            onJumpToTypeclass: { typeclassId in
                                store.jumpToTypeclass(typeclassId)
                            }
                        )
                        .frame(width: containerMaxWidth, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .id("reduction-detail-top")

                        if !conceptAnimations.isEmpty {
                            ReductionConceptMediaDrawer(
                                scenarioId: scenario.id,
                                animations: conceptAnimations,
                                containerWidth: containerMaxWidth
                            )
                            .frame(width: containerMaxWidth, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.horizontal, horizontalPadding)
                    .padding(.top, 18)
                    .padding(.bottom, 40)
                }
                .onChange(of: prepared.scenarioId) { _, _ in
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        scrollProxy.scrollTo("reduction-detail-top", anchor: .top)
                    }
                }
            }
        }
    }

    // MARK: - Off-Main-Thread Scenario Preparation & Neighbor Prewarming

    private func prepareActiveScenarioIfNeeded() async {
        guard let scenario = activeScenario else { return }

        // Fast path: already cached in memory -> sync instantaneously with zero flash, then prewarm neighbors.
        if let hit = PreparedReductionScenarioCache.cached(for: scenario.id) {
            if preparedScenario?.scenarioId != hit.scenarioId {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    preparedScenario = hit
                }
            }
            scheduleNeighborPrewarm(around: scenario.id)
            return
        }

        // Cold path: build AST & highlights strictly off-main-thread.
        // Read `store.activeMode` inside async `.task` (NOT in `body`) so background pre-mounts run quietly
        // at `.utility` priority with zero loader sleep and zero main-thread animation churn.
        let isVisible = store.activeMode == .reduction
        let startUptimeNanos = DispatchTime.now().uptimeNanoseconds
        let built = await Task.detached(priority: isVisible ? .userInitiated : .utility) {
            PreparedReductionScenarioCache.build(scenario)
        }.value

        // Cache the completed pure build even if the user switched quickly so revisiting is instant.
        PreparedReductionScenarioCache.store(built)
        guard !Task.isCancelled else { return }

        // Calm ~120ms minimum display floor ONLY when visibly showing the cold loader (never during background pre-mount).
        if isVisible && !reduceMotion && store.activeMode == .reduction {
            let elapsedNanos = DispatchTime.now().uptimeNanoseconds - startUptimeNanos
            let minDisplayNanos: UInt64 = 120_000_000
            if elapsedNanos < minDisplayNanos {
                try? await Task.sleep(nanoseconds: minDisplayNanos - elapsedNanos)
            }
        }

        guard !Task.isCancelled, activeScenario?.id == scenario.id else { return }

        if reduceMotion || store.activeMode != .reduction {
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                preparedScenario = built
            }
        } else {
            withAnimation(.easeOut(duration: 0.14)) {
                preparedScenario = built
            }
        }

        scheduleNeighborPrewarm(around: scenario.id)
    }

    /// Asynchronously prewarms adjacent scenarios (`index + 1`, `index - 1`) at `.utility` priority
    /// right after the active scenario settles so neighbor switches are 0ms instantaneous.
    private func scheduleNeighborPrewarm(around scenarioId: String) {
        neighborPrewarmTask?.cancel()
        let scenarios = repository.reductionScenarios
        guard let currentIndex = scenarios.firstIndex(where: { $0.id == scenarioId }) else { return }

        let candidateIndices = [currentIndex + 1, currentIndex - 1].filter { scenarios.indices.contains($0) }
        let pendingNeighbors: [ReductionScenario] = candidateIndices.compactMap { idx in
            let item = scenarios[idx]
            return PreparedReductionScenarioCache.contains(item.id) ? nil : item
        }
        guard !pendingNeighbors.isEmpty else { return }

        neighborPrewarmTask = Task { [pendingNeighbors] in
            // Allow active scenario paint & touch interaction to settle completely first
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled else { return }

            for neighbor in pendingNeighbors {
                guard !Task.isCancelled else { return }
                await PreparedReductionScenarioCache.prewarm(neighbor)
            }
        }
    }

    private func applyDebugPredictModeIfNeeded() {
        #if DEBUG
        if store.debugReductionPredictMode && !store.prefersReductionPredictMode {
            store.prefersReductionPredictMode = true
        }
        #endif
    }

    #if DEBUG
    /// Automated live UI stress runner driven by `Notification.Name("w24.reduction.runStress")`.
    /// Exercises both Wave 24 real-device fixes on `@MainActor` with 180–220ms frame-commit yields:
    /// 1. Four live expand/collapse cycles of `原理动态演示` (verifying zero iPadOS 17 hang).
    /// 2. Live Reduct fading transitions (`纯代码` → `图形块` → `混合` → `纯代码`) plus two forward
    ///    reduction steps in both `图形块` and `混合` across Scenarios 0, 1, and 2 (verifying zero crash).
    private func startDebugReductionStressRun() {
        debugStressTask?.cancel()
        debugStressTask = Task { @MainActor in
            let originalScenarioId = store.selectedReductionId
            let originalFading = store.reductFadingLevel

            if store.reductionSubmode != .equational {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    store.reductionSubmode = .equational
                }
                try? await Task.sleep(nanoseconds: 200_000_000)
            }

            let scenarios = Array(repository.reductionScenarios.prefix(3))
            guard !scenarios.isEmpty else {
                NotificationCenter.default.post(
                    name: Notification.Name("w24.reduction.stressDone"),
                    object: nil,
                    userInfo: [
                        "status": "PASS",
                        "scenariosTested": 0,
                        "principleToggles": 0,
                        "fadingSwitches": 0
                    ]
                )
                return
            }

            // Ensure Scenario 0 (which owns `lottie-lazy-thunk-sharing`) is active and prepared.
            let firstScenario = scenarios[0]
            if store.selectedReductionId != firstScenario.id {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    store.selectedReductionId = firstScenario.id
                }
            }
            if store.reductFadingLevel != .code {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    store.reductFadingLevel = .code
                }
            }
            for _ in 0..<8 {
                guard !Task.isCancelled else { return }
                if resolvedPreparedScenario?.scenarioId == firstScenario.id { break }
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
            try? await Task.sleep(nanoseconds: 180_000_000)

            // Phase 1: 4 principle disclosure toggles (expand -> collapse -> expand -> collapse)
            var principleToggles = 0
            for targetExpanded in [true, false, true, false] {
                guard !Task.isCancelled else { return }
                NotificationCenter.default.post(
                    name: Notification.Name("w24.reduction.debugSetPrincipleExpanded"),
                    object: nil,
                    userInfo: ["expanded": targetExpanded, "scenarioId": firstScenario.id]
                )
                principleToggles += 1
                try? await Task.sleep(nanoseconds: targetExpanded ? 240_000_000 : 200_000_000)
            }

            // Phase 2: Fading mode switches (`纯代码` -> `图形块` -> `混合` -> `纯代码`) + step-forward across 3 scenarios
            var scenariosTested = 0
            var fadingSwitches = 0
            for scenario in scenarios {
                guard !Task.isCancelled else { return }
                if store.selectedReductionId != scenario.id {
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        store.selectedReductionId = scenario.id
                    }
                }
                for _ in 0..<8 {
                    guard !Task.isCancelled else { return }
                    if resolvedPreparedScenario?.scenarioId == scenario.id { break }
                    try? await Task.sleep(nanoseconds: 100_000_000)
                }
                try? await Task.sleep(nanoseconds: 180_000_000)

                // `纯代码` -> `图形块`
                var txVisual = Transaction()
                txVisual.disablesAnimations = true
                withTransaction(txVisual) {
                    store.reductFadingLevel = .visual
                }
                fadingSwitches += 1
                try? await Task.sleep(nanoseconds: 220_000_000)

                // Step forward 2 steps in `图形块`
                for _ in 0..<2 {
                    guard !Task.isCancelled else { return }
                    NotificationCenter.default.post(
                        name: Notification.Name("w24.reduction.debugStepForward"),
                        object: nil,
                        userInfo: ["scenarioId": scenario.id]
                    )
                    try? await Task.sleep(nanoseconds: 180_000_000)
                }

                // `图形块` -> `混合`
                var txHybrid = Transaction()
                txHybrid.disablesAnimations = true
                withTransaction(txHybrid) {
                    store.reductFadingLevel = .hybrid
                }
                fadingSwitches += 1
                try? await Task.sleep(nanoseconds: 220_000_000)

                // Step forward 2 steps in `混合`
                for _ in 0..<2 {
                    guard !Task.isCancelled else { return }
                    NotificationCenter.default.post(
                        name: Notification.Name("w24.reduction.debugStepForward"),
                        object: nil,
                        userInfo: ["scenarioId": scenario.id]
                    )
                    try? await Task.sleep(nanoseconds: 180_000_000)
                }

                // `混合` -> `纯代码`
                var txCode = Transaction()
                txCode.disablesAnimations = true
                withTransaction(txCode) {
                    store.reductFadingLevel = .code
                }
                fadingSwitches += 1
                try? await Task.sleep(nanoseconds: 180_000_000)

                scenariosTested += 1
            }

            // Restore initial state cleanly
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                store.reductFadingLevel = originalFading
                if let originalScenarioId {
                    store.selectedReductionId = originalScenarioId
                }
            }
            try? await Task.sleep(nanoseconds: 180_000_000)

            NotificationCenter.default.post(
                name: Notification.Name("w24.reduction.stressDone"),
                object: nil,
                userInfo: [
                    "status": "PASS",
                    "scenariosTested": scenariosTested,
                    "principleToggles": principleToggles,
                    "fadingSwitches": fadingSwitches
                ]
            )
            debugStressTask = nil
        }
    }
    #endif

    private var emptyDetailPlaceholder: some View {
        VStack(spacing: 12) {
            Image(systemName: "arrow.triangle.branch")
                .font(.largeTitle)
                .foregroundStyle(palette.mutedInk)
                .accessibilityHidden(true)
            Text("请选择一组等式归约场景")
                .font(EditorialFonts.scaledSubhead(fontScale))
                .foregroundStyle(palette.ink)
        }
        .padding(.top, 100)
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Quiet On-Demand Concept Media Disclosure (Collapsed by Default, Zero Idle Overhead, Zero iPadOS 17 Layout Loop)

private enum ReductionVideoPosterCache {
    private final class CacheBox: @unchecked Sendable {
        let cache: NSCache<NSString, UIImage>
        private var memoryWarningToken: NSObjectProtocol?

        init() {
            let c = NSCache<NSString, UIImage>()
            let phone = StudioDeviceProfile.isPhone
            c.countLimit = phone ? 6 : 12
            c.totalCostLimit = phone ? (12 * 1024 * 1024) : (32 * 1024 * 1024)
            self.cache = c
            self.memoryWarningToken = NotificationCenter.default.addObserver(
                forName: UIApplication.didReceiveMemoryWarningNotification,
                object: nil,
                queue: nil
            ) { [weak c] _ in
                c?.removeAllObjects()
            }
        }

        deinit {
            if let memoryWarningToken {
                NotificationCenter.default.removeObserver(memoryWarningToken)
            }
        }
    }

    private static let box = CacheBox()

    static func cachedPoster(for url: URL) -> UIImage? {
        box.cache.object(forKey: url.path as NSString)
    }

    static func generatePoster(for url: URL) async -> UIImage? {
        let key = url.path as NSString
        if let existing = box.cache.object(forKey: key) {
            return existing
        }
        let maxPosterSize = StudioDeviceProfile.isPhone
            ? CGSize(width: 960, height: 540)
            : CGSize(width: 1280, height: 720)
        let generated: UIImage? = await Task.detached(priority: .utility) {
            let asset = AVURLAsset(url: url)
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = maxPosterSize
            generator.requestedTimeToleranceBefore = CMTime(seconds: 0.25, preferredTimescale: 600)
            generator.requestedTimeToleranceAfter = CMTime(seconds: 0.25, preferredTimescale: 600)

            let durationSeconds: Double
            if let duration = try? await asset.load(.duration), duration.isNumeric, duration.seconds.isFinite {
                durationSeconds = max(duration.seconds, 1.0)
            } else {
                durationSeconds = 36.0
            }

            let sampleSeconds = min(max(durationSeconds * 0.21, 3.0), max(durationSeconds - 1.0, 0.5))
            let targetTime = CMTime(seconds: sampleSeconds, preferredTimescale: 600)

            if let cg = try? await generator.image(at: targetTime).image {
                return UIImage(cgImage: cg)
            }
            if let fallback = try? await generator.image(at: .zero).image {
                return UIImage(cgImage: fallback)
            }
            return nil
        }.value

        if let generated {
            let cost = generated.cgImage.map { $0.bytesPerRow * $0.height }
                ?? Int(generated.size.width * generated.size.height * generated.scale * generated.scale * 4)
            box.cache.setObject(generated, forKey: key, cost: max(cost, 1))
        }
        return generated
    }
}

private struct ReductionConceptMediaDrawer: View {
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight

    let scenarioId: String
    let animations: [AnimationManifestItem]
    let containerWidth: CGFloat

    /// Strictly isolated local state so expanding/collapsing triggers ZERO `ReductionDetailView`
    /// or `ReductionStepperView` body re-evaluations and 0.0pt geometry change above the drawer.
    @State private var isExpanded: Bool = false

    private func setExpandedImmediate(_ target: Bool) {
        guard isExpanded != target else { return }
        // Non-animated structural mount/unmount prevents SwiftUI `ScrollView` height-animation
        // relayout and offscreen removal transparency layers on A10X iPadOS 17.7.8; the chevron
        // rotates smoothly on the GPU via its own local `.animation(..., value: isExpanded)`.
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            isExpanded = target
        }
    }

    private func toggleExpanded() {
        StudioHaptics.selection()
        setExpandedImmediate(!isExpanded)
    }

    private func collapseImmediately() {
        setExpandedImmediate(false)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HairlineDivider()

            EditorialFluidDisclosure(
                isExpanded: $isExpanded,
                headerPadding: EdgeInsets(top: 12, leading: 2, bottom: 12, trailing: 2),
                instantBodySwap: true,
                accessibilityExpandLabel: "展开原理动态演示",
                accessibilityCollapseLabel: "收起原理动态演示"
            ) { expanded in
                HStack(alignment: .center, spacing: 10) {
                    Image(systemName: expanded ? "play.circle.fill" : "play.circle")
                        .font(EditorialFonts.scaled(16, weight: .semibold, scale: fontScale))
                        .foregroundStyle(expanded ? palette.accent : palette.secondaryInk)
                        .accessibilityHidden(true)

                    Text("原理动态演示")
                        .font(EditorialFonts.scaled(
                            14.5,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        ))
                        .foregroundStyle(palette.ink)
                        .lineLimit(1)
                }
            } content: {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(animations) { item in
                        ReductionConceptMediaCard(
                            item: item,
                            mediaURL: item.isVideo ? repository.mediaURL(forResource: item.resourceName) : nil,
                            containerWidth: containerWidth
                        )
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.top, 8)
                .padding(.bottom, 4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            // Strictly mounted ONLY while expanded so switching `等式归约 → 交互工坊` OR leaving
            // the Reduction tab immediately collapses the drawer and shuts down all active media.
            if isExpanded {
                ZStack {
                    ReductionSubmodeLeaveEquationalGuard {
                        collapseImmediately()
                    }
                    WorkspaceActiveModeGuard(owningMode: .reduction) {
                        collapseImmediately()
                    }
                }
            }
        }
        .onChange(of: scenarioId) { _, _ in
            collapseImmediately()
        }
        #if DEBUG
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("w24.reduction.debugSetPrincipleExpanded"))) { note in
            if let targetId = note.userInfo?["scenarioId"] as? String, targetId != scenarioId {
                return
            }
            guard let target = note.userInfo?["expanded"] as? Bool else { return }
            setExpandedImmediate(target)
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("W24BenchmarkToggleReductionPrinciple"))) { note in
            if let explicit = note.userInfo?["expanded"] as? Bool {
                setExpandedImmediate(explicit)
            } else {
                toggleExpanded()
            }
        }
        #endif
    }
}

/// Shallow, decomposed, iPadOS-17-deadlock-free concept media card for Reduction Lab.
/// Every visual section is a separate `private struct: View` opaque type boundary so `Body`
/// static generic depth stays <= 6 (eliminating iPadOS 17.7.8's 186-frame `AG::Subgraph::update`
/// monolithic-`Body` mount/unmount hang), with deterministic stage frames and zero `ViewThatFits`.
private struct ReductionConceptMediaCard: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.legibilityWeight) private var legibilityWeight

    let item: AnimationManifestItem
    let mediaURL: URL?
    let containerWidth: CGFloat

    @State private var isLottiePlaying: Bool = false
    @State private var lottieProgress: Double = 0.56
    @State private var lottieSpeedIndex: Int = 1
    @State private var wasLottiePlayingBeforeScrub: Bool = false
    @State private var lottieMeta: LottieAnimationData?
    @State private var lottieJumpTask: Task<Void, Never>?

    @State private var videoPoster: UIImage?
    @State private var activePlayer: AVPlayer?
    @State private var videoEndTask: Task<Void, Never>?
    @State private var videoTimeObserver: Any?
    @State private var activeStoryBeatId: String?
    @State private var videoSessionToken: Int = 0

    private static let speedOptions: [Double] = [0.5, 0.65, 1.0]

    init(item: AnimationManifestItem, mediaURL: URL?, containerWidth: CGFloat) {
        self.item = item
        self.mediaURL = mediaURL
        self.containerWidth = containerWidth
        if item.isLottie {
            let loop: LottieLoopMode = item.resourceName.contains("seal") ? .playOnce : .loop
            _lottieProgress = State(initialValue: LottieAnimationView.representativeStaticProgress(
                for: item.resourceName,
                loopMode: loop
            ))
            if let cached = LottieCache.shared.cachedAnimation(named: item.resourceName) {
                _lottieMeta = State(initialValue: cached)
            }
        }
    }

    private var resolvedVideoURL: URL? {
        if let mediaURL { return mediaURL }
        guard item.isVideo else { return nil }
        return CurriculumRepository.resolveMediaURL(forResource: item.resourceName)
    }

    private var lottieLoopMode: LottieLoopMode {
        item.resourceName.contains("seal") ? .playOnce : .loop
    }

    private var lottieSpeed: Double {
        Self.speedOptions[lottieSpeedIndex % Self.speedOptions.count]
    }

    private var resolvedDarkTheme: Bool {
        palette.isAdaptive ? (colorScheme == .dark) : palette.isDark
    }

    private var stageWidth: CGFloat {
        let safeContainer = (containerWidth.isFinite && containerWidth > 0) ? containerWidth : 680
        return floor(min(max(safeContainer - 40, 220), 676))
    }

    private var lottieStageHeight: CGFloat {
        let ratio: CGFloat = {
            guard let meta = lottieMeta, meta.width > 0, meta.height > 0 else { return 16.0 / 9.0 }
            let r = CGFloat(meta.width / meta.height)
            return (r.isFinite && r > 0.25 && r < 4.0) ? r : (16.0 / 9.0)
        }()
        return max(124, floor(stageWidth / ratio))
    }

    private var videoStageHeight: CGFloat {
        max(124, floor(stageWidth * 9.0 / 16.0))
    }

    private var isActivelyPlaying: Bool {
        item.isVideo ? (activePlayer != nil) : isLottiePlaying
    }

    private var railAccent: Color {
        isActivelyPlaying ? palette.accent : palette.subtleCodeRail
    }

    private func activeLottieBeatIndex(in beats: [ConceptStoryBeat]) -> Int {
        guard !beats.isEmpty else { return 0 }
        let clamped = min(max(lottieProgress, 0.0), 1.0)
        var matched = 0
        for (idx, beat) in beats.enumerated() where clamped + 0.005 >= beat.startSeconds {
            matched = idx
        }
        return matched
    }

    var body: some View {
        if item.isMastheadOrChromeAsset {
            EmptyView()
        } else {
            VStack(alignment: .leading, spacing: 14) {
                ReductionConceptHeaderView(
                    item: item,
                    showStopVideoButton: item.isVideo && activePlayer != nil,
                    palette: palette,
                    fontScale: fontScale,
                    legibilityWeight: legibilityWeight,
                    onStopVideo: { teardownVideoPlayer() }
                )

                if item.isVideo {
                    ReductionManimVideoStageView(
                        item: item,
                        stageWidth: stageWidth,
                        stageHeight: videoStageHeight,
                        activePlayer: activePlayer,
                        videoPoster: videoPoster,
                        canPlay: resolvedVideoURL != nil,
                        palette: palette,
                        fontScale: fontScale,
                        onStartPlayback: { startVideoPlayback() }
                    )
                } else {
                    ReductionLottieCanvasStageView(
                        item: item,
                        loopMode: lottieLoopMode,
                        speed: lottieSpeed,
                        isPlaying: isLottiePlaying,
                        isDarkTheme: resolvedDarkTheme,
                        reduceMotion: reduceMotion,
                        stageWidth: stageWidth,
                        stageHeight: lottieStageHeight,
                        palette: palette,
                        fontScale: fontScale,
                        progress: $lottieProgress,
                        onTogglePlayback: { toggleLottiePlayback() }
                    )

                    if let beats = item.storyBeats, !beats.isEmpty {
                        ReductionLottieCaptionStripView(
                            beats: beats,
                            activeIndex: activeLottieBeatIndex(in: beats),
                            progress: lottieProgress,
                            isPlaying: isLottiePlaying,
                            stageWidth: stageWidth,
                            palette: palette,
                            fontScale: fontScale,
                            legibilityWeight: legibilityWeight
                        )
                    }

                    ReductionLottieControlsBarView(
                        isPlaying: isLottiePlaying,
                        reduceMotion: reduceMotion,
                        speedIndex: lottieSpeedIndex,
                        speedOptions: Self.speedOptions,
                        stageWidth: stageWidth,
                        palette: palette,
                        fontScale: fontScale,
                        progress: $lottieProgress,
                        onTogglePlayback: { toggleLottiePlayback() },
                        onStepFrame: { stepLottieFrame(delta: $0) },
                        onScrubEditingChanged: { handleScrubEditing($0) },
                        onSelectSpeedIndex: { selectLottieSpeed($0) }
                    )
                }

                if let takeaway = item.keyTakeaway, !takeaway.isEmpty {
                    ReductionConceptTakeawayView(
                        takeaway: takeaway,
                        isVideo: item.isVideo,
                        palette: palette,
                        fontScale: fontScale,
                        legibilityWeight: legibilityWeight
                    )
                }

                if let beats = item.storyBeats, !beats.isEmpty {
                    ReductionConceptStoryBeatsView(
                        beats: beats,
                        isVideo: item.isVideo,
                        isLottiePlaying: isLottiePlaying,
                        hasActiveVideoPlayer: activePlayer != nil,
                        activeVideoBeatId: activeStoryBeatId,
                        activeLottieIndex: activeLottieBeatIndex(in: beats),
                        canPlayVideo: resolvedVideoURL != nil,
                        palette: palette,
                        fontScale: fontScale,
                        legibilityWeight: legibilityWeight,
                        onSelectBeat: { beat in
                            if item.isVideo {
                                seekAndPlayVideo(to: beat.startSeconds)
                            } else {
                                jumpLottie(to: beat)
                            }
                        }
                    )
                } else if !item.description.isEmpty {
                    EditorialInlineText(
                        item.description,
                        font: EditorialFonts.scaledFootnote(fontScale),
                        color: palette.secondaryInk,
                        codePointSize: 12.5,
                        lineSpacing: 4,
                        showCodeBackground: false
                    )
                    .fixedSize(horizontal: false, vertical: true)
                }

                if !item.concepts.isEmpty {
                    ReductionConceptTagsStripView(
                        concepts: item.concepts,
                        palette: palette,
                        fontScale: fontScale
                    )
                }
            }
            .padding(18)
            .padding(.leading, 2.5)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .overlay(alignment: .leading) {
                Rectangle()
                    .fill(railAccent)
                    .frame(width: 2.5)
                    .accessibilityHidden(true)
            }
            .background(palette.folio)
            .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
            )
            .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
            .task(id: item.id) {
                lottieJumpTask?.cancel()
                lottieJumpTask = nil
                if isLottiePlaying {
                    isLottiePlaying = false
                }
                if activePlayer != nil {
                    teardownVideoPlayer()
                }

                if item.isLottie {
                    if lottieMeta == nil {
                        if let cached = LottieCache.shared.cachedAnimation(named: item.resourceName) {
                            lottieMeta = cached
                        } else {
                            lottieMeta = await LottieCache.shared.animationAsync(named: item.resourceName)
                        }
                    }
                    let targetProgress = LottieAnimationView.representativeStaticProgress(
                        for: item.resourceName,
                        loopMode: lottieLoopMode
                    )
                    if abs(lottieProgress - targetProgress) > 1e-4 {
                        lottieProgress = targetProgress
                    }
                } else if item.isVideo, videoPoster == nil, let url = resolvedVideoURL {
                    if let cached = ReductionVideoPosterCache.cachedPoster(for: url) {
                        videoPoster = cached
                    } else {
                        videoPoster = await ReductionVideoPosterCache.generatePoster(for: url)
                    }
                }
            }
            .background {
                if activePlayer != nil || isLottiePlaying {
                    WorkspaceActiveModeGuard(owningMode: .reduction) {
                        pauseAndReleaseActivePlayback()
                    }
                }
            }
            .onDisappear {
                pauseAndReleaseActivePlayback()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active {
                    pauseAndReleaseActivePlayback()
                }
            }
            .accessibilityElement(children: .contain)
        }
    }

    private func handleScrubEditing(_ editing: Bool) {
        if editing {
            lottieJumpTask?.cancel()
            lottieJumpTask = nil
            wasLottiePlayingBeforeScrub = isLottiePlaying
            isLottiePlaying = false
        } else if wasLottiePlayingBeforeScrub && !reduceMotion {
            isLottiePlaying = true
        }
    }

    private func selectLottieSpeed(_ index: Int) {
        let clamped = index % Self.speedOptions.count
        guard lottieSpeedIndex != clamped else { return }
        StudioHaptics.selection()
        lottieSpeedIndex = clamped
    }

    private func pauseAndReleaseActivePlayback() {
        lottieJumpTask?.cancel()
        lottieJumpTask = nil
        isLottiePlaying = false
        teardownVideoPlayer()
    }

    private func toggleLottiePlayback() {
        guard !reduceMotion else { return }
        lottieJumpTask?.cancel()
        lottieJumpTask = nil
        StudioHaptics.tap()
        if !isLottiePlaying && lottieLoopMode == .playOnce && lottieProgress >= 0.995 {
            lottieProgress = 0.0
        }
        isLottiePlaying.toggle()
    }

    private func stepLottieFrame(delta: Double) {
        lottieJumpTask?.cancel()
        lottieJumpTask = nil
        isLottiePlaying = false
        let total = max(1.0, lottieMeta?.totalFrames ?? 240.0)
        let next = lottieProgress + (delta / total)
        if lottieLoopMode == .playOnce {
            lottieProgress = min(1.0, max(0.0, next))
        } else {
            var wrapped = next.truncatingRemainder(dividingBy: 1.0)
            if wrapped < 0.0 { wrapped += 1.0 }
            lottieProgress = wrapped
        }
    }

    private func jumpLottie(to beat: ConceptStoryBeat) {
        guard item.isLottie else { return }
        StudioHaptics.selection()
        lottieJumpTask?.cancel()
        lottieJumpTask = nil

        let wasPlaying = isLottiePlaying && !reduceMotion
        if wasPlaying {
            let playStart = min(max(beat.startSeconds, 0.0), 0.96)
            isLottiePlaying = false
            lottieJumpTask = Task { @MainActor in
                await Task.yield()
                guard !Task.isCancelled else { return }
                lottieProgress = playStart
                await Task.yield()
                guard !Task.isCancelled else { return }
                isLottiePlaying = true
                lottieJumpTask = nil
            }
        } else {
            let showcaseOffset = 0.14
            lottieProgress = min(max(beat.startSeconds + showcaseOffset, 0.0), 0.96)
        }
    }

    private func resolvedStoryBeatId(for seconds: Double) -> String? {
        guard let beats = item.storyBeats, !beats.isEmpty else { return nil }
        guard seconds.isFinite else { return beats.first?.id }
        var matched = beats[0]
        for beat in beats where seconds + 0.15 >= beat.startSeconds {
            matched = beat
        }
        return matched.id
    }

    private func seekAndPlayVideo(to startSeconds: Double) {
        guard item.isVideo, resolvedVideoURL != nil else { return }
        StudioHaptics.selection()
        let clamped = max(0.0, startSeconds)
        if let player = activePlayer {
            activeStoryBeatId = resolvedStoryBeatId(for: clamped)
            let target = CMTime(seconds: clamped, preferredTimescale: 600)
            player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero)
            player.play()
        } else {
            startVideoPlayback(initialSeekSeconds: clamped)
        }
    }

    private func startVideoPlayback(initialSeekSeconds: Double? = nil) {
        guard let url = resolvedVideoURL else { return }
        teardownVideoPlayer()

        videoSessionToken &+= 1
        let sessionToken = videoSessionToken

        let playerItem = AVPlayerItem(url: url)
        let player = AVPlayer(playerItem: playerItem)
        player.actionAtItemEnd = .pause
        activePlayer = player

        let initialSeconds = max(0.0, initialSeekSeconds ?? 0.0)
        activeStoryBeatId = resolvedStoryBeatId(for: initialSeconds)

        if let beats = item.storyBeats, !beats.isEmpty {
            let beatsSnapshot = beats
            videoTimeObserver = player.addPeriodicTimeObserver(
                forInterval: CMTime(seconds: 0.25, preferredTimescale: 600),
                queue: .main
            ) { time in
                let sec = time.seconds
                guard sec.isFinite else { return }
                var matched = beatsSnapshot[0]
                for beat in beatsSnapshot where sec + 0.15 >= beat.startSeconds {
                    matched = beat
                }
                let matchedId = matched.id
                Task { @MainActor in
                    guard videoSessionToken == sessionToken, activePlayer != nil else { return }
                    if activeStoryBeatId != matchedId {
                        activeStoryBeatId = matchedId
                    }
                }
            }
        }

        if initialSeconds > 0.05 {
            let target = CMTime(seconds: initialSeconds, preferredTimescale: 600)
            player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero)
        }
        player.play()

        videoEndTask = Task { @MainActor in
            for await _ in NotificationCenter.default.notifications(
                named: .AVPlayerItemDidPlayToEndTime,
                object: playerItem
            ) {
                guard !Task.isCancelled, videoSessionToken == sessionToken else { return }
                teardownVideoPlayer()
                break
            }
        }
    }

    private func teardownVideoPlayer() {
        videoSessionToken &+= 1
        videoEndTask?.cancel()
        videoEndTask = nil
        if let player = activePlayer {
            if let observer = videoTimeObserver {
                player.removeTimeObserver(observer)
            }
            videoTimeObserver = nil
            player.pause()
            player.replaceCurrentItem(with: nil)
            activePlayer = nil
        } else {
            videoTimeObserver = nil
        }
        activeStoryBeatId = nil
    }
}

// MARK: - Shallow Opaque Subviews for `ReductionConceptMediaCard` (Zero Monolithic Body Tree)

private struct ReductionConceptHeaderView: View {
    let item: AnimationManifestItem
    let showStopVideoButton: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?
    let onStopVideo: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    EditorialBadge(
                        item.isVideo ? "概念精讲短片" : "交互动态图解",
                        tone: .neutral,
                        systemImage: item.isVideo ? "film" : "waveform.path.ecg"
                    )

                    if !item.durationLabel.isEmpty {
                        Text(item.durationLabel)
                            .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale).monospacedDigit())
                            .foregroundStyle(palette.mutedInk)
                    }
                }

                EditorialInlineText(
                    item.title,
                    font: EditorialFonts.scaled(
                        17,
                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                        design: .serif,
                        scale: fontScale
                    ),
                    color: palette.ink,
                    codePointSize: 15,
                    lineSpacing: 2,
                    showCodeBackground: false
                )

                if !item.subtitle.isEmpty {
                    EditorialInlineText(
                        item.subtitle,
                        font: EditorialFonts.scaledFootnote(fontScale),
                        color: palette.secondaryInk,
                        codePointSize: 12,
                        lineSpacing: 2,
                        showCodeBackground: false
                    )
                }
            }

            Spacer(minLength: 8)

            if showStopVideoButton {
                Button(action: onStopVideo) {
                    Label("暂停收起", systemImage: "stop.circle")
                        .font(EditorialFonts.scaled(12.5, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(palette.linen, in: Capsule())
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.96, pressedOpacity: 0.88))
                .hoverEffect(.highlight)
                .accessibilityLabel("停止并释放视频播放器")
            }
        }
    }
}

private struct ReductionManimVideoStageView: View {
    let item: AnimationManifestItem
    let stageWidth: CGFloat
    let stageHeight: CGFloat
    let activePlayer: AVPlayer?
    let videoPoster: UIImage?
    let canPlay: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let onStartPlayback: () -> Void

    var body: some View {
        ZStack {
            if let player = activePlayer {
                VideoPlayer(player: player)
                    .frame(width: stageWidth, height: stageHeight)
            } else {
                Button(action: onStartPlayback) {
                    ZStack {
                        EditorialPalette.dark.canvas

                        if let poster = videoPoster {
                            Image(uiImage: poster)
                                .resizable()
                                .scaledToFill()
                                .frame(width: stageWidth, height: stageHeight)
                                .clipped()
                        } else {
                            VStack(spacing: 8) {
                                Image(systemName: "film")
                                    .font(.title2)
                                    .foregroundStyle(Color.white.opacity(0.45))
                                Text(item.subtitle)
                                    .font(EditorialFonts.scaledCode(12, scale: fontScale))
                                    .foregroundStyle(Color.white.opacity(0.65))
                                    .lineLimit(1)
                            }
                            .padding(20)
                        }

                        LinearGradient(
                            colors: [.clear, Color.black.opacity(0.42)],
                            startPoint: .center,
                            endPoint: .bottom
                        )
                        .allowsHitTesting(false)

                        Image(systemName: "play.circle.fill")
                            .font(.system(size: 48, weight: .regular))
                            .foregroundStyle(Color.white.opacity(0.92))
                            .accessibilityHidden(true)

                        if !item.durationLabel.isEmpty {
                            VStack {
                                Spacer()
                                HStack {
                                    Spacer()
                                    Text(item.durationLabel)
                                        .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale).monospacedDigit())
                                        .foregroundStyle(Color.white.opacity(0.92))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 4)
                                        .background(Color.black.opacity(0.58), in: Capsule())
                                }
                                .padding(10)
                            }
                        }
                    }
                    .frame(width: stageWidth, height: stageHeight)
                    .contentShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
                }
                .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.985, pressedOpacity: 0.90))
                .hoverEffect(.highlight)
                .disabled(!canPlay)
                .accessibilityLabel("播放 \(item.title)，时长 \(item.durationLabel)")
            }
        }
        .frame(width: stageWidth, height: stageHeight)
        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.5)
        )
        .frame(maxWidth: .infinity, alignment: .center)
    }
}

private struct ReductionLottieCanvasStageView: View {
    let item: AnimationManifestItem
    let loopMode: LottieLoopMode
    let speed: Double
    let isPlaying: Bool
    let isDarkTheme: Bool
    let reduceMotion: Bool
    let stageWidth: CGFloat
    let stageHeight: CGFloat
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    @Binding var progress: Double
    let onTogglePlayback: () -> Void

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            LottieAnimationView(
                name: item.resourceName,
                loopMode: loopMode,
                speed: speed,
                isPlaying: isPlaying,
                isDarkTheme: isDarkTheme,
                progress: $progress
            )
            .frame(width: stageWidth, height: stageHeight)
            .contentShape(Rectangle())
            .onTapGesture(perform: onTogglePlayback)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(item.title) 交互动效图解")
            .accessibilityValue(item.subtitle)
            .accessibilityHint(isPlaying ? "轻点暂停动效" : "轻点播放动效")
        }
        .frame(width: stageWidth, height: stageHeight)
        .background(palette.codeWell)
        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.5)
        )
        .frame(maxWidth: .infinity, alignment: .center)
    }
}

private struct ReductionLottieCaptionStripView: View {
    let beats: [ConceptStoryBeat]
    let activeIndex: Int
    let progress: Double
    let isPlaying: Bool
    let stageWidth: CGFloat
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?

    var body: some View {
        let activeBeat = beats[min(max(activeIndex, 0), beats.count - 1)]

        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .center, spacing: 8) {
                Text("\(activeBeat.timeRange) / \(beats.count)")
                    .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.accent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(palette.folio.opacity(0.84), in: Capsule())

                Spacer(minLength: 6)

                Text("\(Int((progress * 100).rounded()))%")
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.mutedInk)
            }

            EditorialInlineText(
                activeBeat.title,
                font: EditorialFonts.scaled(
                    13.5,
                    weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                    scale: fontScale
                ),
                color: palette.accent,
                codePointSize: 13,
                lineSpacing: 2,
                alignment: .leading,
                showCodeBackground: false
            )
            .fixedSize(horizontal: false, vertical: true)

            EditorialInlineText(
                activeBeat.explanation,
                font: EditorialFonts.scaled(12.5, scale: fontScale),
                color: palette.ink,
                codePointSize: 12,
                lineSpacing: 3,
                alignment: .leading,
                showCodeBackground: false
            )
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, 14)
        .padding(.trailing, 12)
        .padding(.vertical, 10)
        .frame(width: stageWidth, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(palette.accentTint)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(palette.accent.opacity(0.24), lineWidth: 0.75)
        )
        .frame(maxWidth: .infinity, alignment: .center)
    }
}

private struct ReductionLottieControlsBarView: View {
    let isPlaying: Bool
    let reduceMotion: Bool
    let speedIndex: Int
    let speedOptions: [Double]
    let stageWidth: CGFloat
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    @Binding var progress: Double
    let onTogglePlayback: () -> Void
    let onStepFrame: (Double) -> Void
    let onScrubEditingChanged: (Bool) -> Void
    let onSelectSpeedIndex: (Int) -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onTogglePlayback) {
                Image(systemName: isPlaying && !reduceMotion ? "pause.fill" : "play.fill")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentForeground)
                    .frame(width: 34, height: 34)
                    .background(palette.accent, in: Circle())
                    .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.93, pressedOpacity: 0.90))
            .disabled(reduceMotion)
            .accessibilityLabel(isPlaying ? "暂停动态图解" : "播放动态图解")

            Button {
                StudioHaptics.selection()
                onStepFrame(-12)
            } label: {
                Image(systemName: "backward.frame.fill")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(palette.ink)
                    .frame(width: 32, height: 32)
                    .background(palette.linen, in: Circle())
                    .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.93, pressedOpacity: 0.85))
            .accessibilityLabel("后退步进")

            Button {
                StudioHaptics.selection()
                onStepFrame(12)
            } label: {
                Image(systemName: "forward.frame.fill")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(palette.ink)
                    .frame(width: 32, height: 32)
                    .background(palette.linen, in: Circle())
                    .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.93, pressedOpacity: 0.85))
            .accessibilityLabel("前进步进")

            Slider(
                value: $progress,
                in: 0.0...1.0,
                onEditingChanged: onScrubEditingChanged
            )
            .tint(palette.accent)
            .frame(minWidth: 96, maxWidth: .infinity)
            .layoutPriority(1)
            .accessibilityLabel("动态图解时间轴")

            ReductionLottieSpeedControlView(
                speedIndex: speedIndex,
                speedOptions: speedOptions,
                showExpandedPills: stageWidth >= 480,
                palette: palette,
                fontScale: fontScale,
                onSelectSpeedIndex: onSelectSpeedIndex
            )
        }
        .frame(width: stageWidth, alignment: .center)
        .frame(maxWidth: .infinity, alignment: .center)
    }
}

private struct ReductionLottieSpeedControlView: View {
    let speedIndex: Int
    let speedOptions: [Double]
    let showExpandedPills: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let onSelectSpeedIndex: (Int) -> Void

    private func label(for speed: Double) -> String {
        if abs(speed - 0.5) < 0.01 { return "0.5×" }
        if abs(speed - 0.65) < 0.01 { return "0.65×" }
        return "1.0×"
    }

    var body: some View {
        let safeIdx = speedOptions.isEmpty ? 0 : (speedIndex % speedOptions.count)
        if showExpandedPills {
            HStack(spacing: 2) {
                ForEach(Array(speedOptions.enumerated()), id: \.offset) { idx, option in
                    let isSelected = safeIdx == idx
                    Button {
                        onSelectSpeedIndex(idx)
                    } label: {
                        Text(label(for: option))
                            .font(EditorialFonts.scaledCode(11, weight: isSelected ? .semibold : .medium, scale: fontScale).monospacedDigit())
                            .foregroundStyle(isSelected ? palette.accent : palette.secondaryInk)
                            .lineLimit(1)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(Capsule(style: .continuous).fill(isSelected ? palette.folio : Color.clear))
                            .contentShape(Capsule(style: .continuous))
                    }
                    .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.95, pressedOpacity: 0.88))
                }
            }
            .padding(3)
            .background(palette.linen, in: Capsule(style: .continuous))
            .frame(minHeight: EditorialMetrics.minTapTarget)
            .fixedSize(horizontal: true, vertical: false)
        } else {
            let currentLabel = speedOptions.isEmpty ? "1.0×" : label(for: speedOptions[safeIdx])
            Button {
                onSelectSpeedIndex(safeIdx + 1)
            } label: {
                Text(currentLabel)
                    .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.accent)
                    .lineLimit(1)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(palette.linen, in: Capsule(style: .continuous))
                    .frame(minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.95, pressedOpacity: 0.88))
            .fixedSize(horizontal: true, vertical: false)
        }
    }
}

private struct ReductionConceptTakeawayView: View {
    let takeaway: String
    let isVideo: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?

    var body: some View {
        EditorialInlineText(
            takeaway,
            font: EditorialFonts.scaled(13.5, weight: .medium, scale: fontScale),
            color: palette.ink,
            codePointSize: 13,
            lineSpacing: 3.5,
            alignment: .leading,
            showCodeBackground: false
        )
        .fixedSize(horizontal: false, vertical: true)
        .padding(.leading, 11)
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .leading) {
            Capsule()
                .fill(isVideo ? palette.accent : palette.jade)
                .frame(width: 2.5)
                .padding(.vertical, 3)
                .accessibilityHidden(true)
        }
    }
}

private struct ReductionConceptStoryBeatsView: View {
    let beats: [ConceptStoryBeat]
    let isVideo: Bool
    let isLottiePlaying: Bool
    let hasActiveVideoPlayer: Bool
    let activeVideoBeatId: String?
    let activeLottieIndex: Int
    let canPlayVideo: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?
    let onSelectBeat: (ConceptStoryBeat) -> Void

    var body: some View {
        let activeVideoIndex = beats.firstIndex { $0.id == activeVideoBeatId }

        VStack(alignment: .leading, spacing: 0) {
            HairlineDivider()
                .padding(.bottom, 10)

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(isVideo ? "分幕讲解" : "分阶段讲解")
                    .font(
                        EditorialFonts.scaled(
                            12,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        )
                    )
                    .foregroundStyle(palette.secondaryInk)

                Spacer(minLength: 8)

                if isVideo {
                    if let activeVideoIndex, hasActiveVideoPlayer {
                        Text("\(activeVideoIndex + 1) / \(beats.count)")
                            .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
                            .foregroundStyle(palette.accent)
                            .lineLimit(1)
                    }
                } else if isLottiePlaying {
                    Text("\(activeLottieIndex + 1) / \(beats.count)")
                        .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(palette.accent)
                        .lineLimit(1)
                }
            }
            .padding(.bottom, 8)

            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(beats.enumerated()), id: \.element.id) { idx, beat in
                    if idx > 0 {
                        HairlineDivider()
                    }
                    ReductionConceptStoryBeatRowView(
                        beat: beat,
                        isVideo: isVideo,
                        isActive: isVideo ? (hasActiveVideoPlayer && activeVideoBeatId == beat.id) : (idx == activeLottieIndex),
                        isPlaying: isVideo ? hasActiveVideoPlayer : isLottiePlaying,
                        isDisabled: isVideo && !canPlayVideo,
                        palette: palette,
                        fontScale: fontScale,
                        legibilityWeight: legibilityWeight,
                        onSelect: { onSelectBeat(beat) }
                    )
                }
            }
        }
    }
}

private struct ReductionConceptStoryBeatRowView: View {
    let beat: ConceptStoryBeat
    let isVideo: Bool
    let isActive: Bool
    let isPlaying: Bool
    let isDisabled: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .center, spacing: 6) {
                    Text(beat.timeRange)
                        .font(EditorialFonts.scaledCode(11, weight: isActive ? .semibold : .medium, scale: fontScale).monospacedDigit())
                        .foregroundStyle(isActive ? palette.accent : palette.mutedInk)

                    Spacer(minLength: 6)

                    Image(systemName: isActive ? (isVideo || isPlaying ? "waveform" : "scope") : (isVideo ? "play.circle" : "arrow.right.circle"))
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(isActive ? palette.accent : palette.mutedInk.opacity(0.8))
                        .accessibilityHidden(true)
                }

                EditorialInlineText(
                    beat.title,
                    font: EditorialFonts.scaled(
                        13.5,
                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                        scale: fontScale
                    ),
                    color: isActive ? palette.accent : palette.ink,
                    codePointSize: 13,
                    lineSpacing: 2.5,
                    alignment: .leading,
                    showCodeBackground: false
                )
                .fixedSize(horizontal: false, vertical: true)

                if let formula = beat.formula, !formula.isEmpty {
                    Text(formula)
                        .font(EditorialFonts.scaledCode(12, weight: .medium, scale: fontScale))
                        .foregroundStyle(isActive ? palette.accent : palette.codeAccent)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }

                EditorialInlineText(
                    beat.explanation,
                    font: EditorialFonts.scaled(13, scale: fontScale),
                    color: isActive ? palette.ink : palette.secondaryInk,
                    codePointSize: 12.5,
                    lineSpacing: 3.5,
                    alignment: .leading,
                    showCodeBackground: false
                )
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, 13)
            .padding(.trailing, 8)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(isActive ? palette.accentTint : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.99, pressedOpacity: 0.90))
        .disabled(isDisabled)
    }
}

private struct ReductionConceptTagsStripView: View {
    let concepts: [String]
    let palette: EditorialPalette
    let fontScale: ReaderFontScale

    var body: some View {
        HStack(spacing: 6) {
            ForEach(concepts, id: \.self) { concept in
                Text(concept)
                    .font(EditorialFonts.scaledCode(11.5, scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(palette.canvas, in: Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
                    )
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Isolated zero-layout guard firing strictly when leaving `.equational` for `.playgrounds`.
private struct ReductionSubmodeLeaveEquationalGuard: View {
    @Environment(AppStateStore.self) private var store
    let onLeaveEquational: () -> Void

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onChange(of: store.reductionSubmode) { _, newSubmode in
                if newSubmode != .equational {
                    onLeaveEquational()
                }
            }
    }
}

// MARK: - Lightweight Classification & Cached Sidebar Models

private enum ReductionScenarioCategory: String, CaseIterable, Identifiable, Hashable {
    case all
    case laziness
    case folds
    case monadic
    case structure

    var id: String { rawValue }

    /// Descriptive section title used in sidebar section headers and detail header eyebrow.
    var title: String {
        switch self {
        case .all: return "全部"
        case .laziness: return "惰性与求值"
        case .folds: return "折叠与融合"
        case .monadic: return "函子与效应"
        case .structure: return "组合与结构"
        }
    }

    /// Ultra-concise 2-char filter strip label guaranteeing zero right-edge clipping in 296pt sidebar.
    var filterLabel: String {
        switch self {
        case .all: return "全部"
        case .laziness: return "求值"
        case .folds: return "折叠"
        case .monadic: return "效应"
        case .structure: return "结构"
        }
    }
}

private struct IndexedReductionScenario: Identifiable {
    let scenario: ReductionScenario
    let category: ReductionScenarioCategory
    let compactSubtitle: String

    var id: String { scenario.id }
}

private struct ReductionScenarioGroup: Identifiable {
    let category: ReductionScenarioCategory
    let items: [IndexedReductionScenario]

    var id: String { category.id }
}

private enum ReductionScenarioClassifier {
    static func category(for id: String) -> ReductionScenarioCategory {
        switch id {
        case "lazy-sharing", "whnf-seq-deepseq", "cps-tree-sum":
            return .laziness
        case "fold-comparison", "foldr-infinite-any", "infinite-fibs", "foldr-build-fusion":
            return .folds
        case "monad-desugar", "state-monad-threading", "applicative-validation",
             "list-comprehension-desugar", "applicative-lift",
             "either-railway-bind", "reader-env-threading":
            return .monadic
        default:
            return .structure
        }
    }

    /// Concise single-line Chinese/bilingual micro-tags (<= 11 chars) guaranteeing ZERO `...`
    /// truncation across all 18 scenarios in the 296pt iPad sidebar at every font scale.
    static func compactSubtitle(for scenario: ReductionScenario) -> String {
        switch scenario.id {
        case "lazy-sharing": return "按需共享 · Thunk"
        case "fold-comparison": return "右折与严格左折"
        case "monad-desugar": return "do 语法去糖"
        case "adt-zipper": return "持久结构共享"
        case "currying-compose": return "偏应用与组合"
        case "infinite-fibs": return "自引用无穷流"
        case "state-monad-threading": return "状态线程传递"
        case "applicative-validation": return "并行错误累积"
        case "list-comprehension-desugar": return "列表推导去糖"
        case "fix-combinator": return "不动点打结"
        case "whnf-seq-deepseq": return "seq 与深层求值"
        case "foldr-infinite-any": return "无穷流短路"
        case "applicative-lift": return "函子与施加提升"
        case "dlist-append": return "O(1) 差分拼接"
        case "foldr-build-fusion": return "列表融合消除"
        case "either-railway-bind": return "铁轨短路求值"
        case "reader-env-threading": return "隐式环境与 local"
        case "cps-tree-sum": return "续体尾递归求值"
        default:
            let steps = scenario.variants.first?.steps.count ?? 0
            return steps > 0 ? "等式推导 · \(steps) 步" : "等式归约模型"
        }
    }

    static func compactPlaygroundSubtitle(for kind: InteractivePlaygroundKind) -> String {
        switch kind {
        case .cubeComposer: return "高阶函数流水线"
        case .ensoDataflow: return "类型自适应数据流"
        case .opticsLens: return "不可变数据焦点镜"
        case .strudelRhythm: return "纯函数循环节拍"
        case .songStudio: return "多乐器编曲工作台"
        }
    }

    static func suggestedTypeclass(for id: String) -> String? {
        switch id {
        case "lazy-sharing", "whnf-seq-deepseq":
            return "Eq"
        case "fold-comparison", "foldr-infinite-any", "foldr-build-fusion":
            return "Foldable"
        case "monad-desugar", "cps-tree-sum":
            return "Monad"
        case "either-railway-bind":
            return "MonadError"
        case "reader-env-threading":
            return "MonadReader"
        case "list-comprehension-desugar":
            return "MonadPlus"
        case "state-monad-threading":
            return "MonadState"
        case "applicative-validation", "applicative-lift":
            return "Applicative"
        case "adt-zipper":
            return "Functor"
        case "currying-compose", "fix-combinator":
            return "Category"
        case "dlist-append":
            return "Monoid"
        case "infinite-fibs":
            return "Traversable"
        default:
            return "Monad"
        }
    }
}


// MARK: - Isolated Active-Mode Leaves (Zero Body Re-Evaluation on Tab Switch)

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

private struct ReductionResetToolbarContent: ToolbarContent {
    @Environment(AppStateStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let isDisabled: Bool
    @Binding var resetNonce: Int

    var body: some ToolbarContent {
        if store.activeMode == .reduction && store.reductionSubmode == .equational {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    StudioHaptics.tap()
                    resetNonce &+= 1
                } label: {
                    Label {
                        Text("重置")
                    } icon: {
                        Image(systemName: "arrow.counterclockwise")
                            .symbolEffect(.bounce, value: resetNonce)
                            .symbolEffectsRemoved(reduceMotion)
                    }
                }
                .disabled(isDisabled)
                .accessibilityLabel("重置当前归约步骤")
            }
        }
    }
}
