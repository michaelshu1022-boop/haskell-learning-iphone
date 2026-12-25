import SwiftUI

// MARK: - Unified Native Sidebar (`TypeclassSidebarView`)

/// Native iPadOS sidebar for the Typeclass Graph & Typed Holes studio.
/// Pinned stationary header (search field + submode switch + lightweight cluster chips) sits ABOVE `List`
/// so scrolling and searching stay locked at 120fps with zero `.searchable` / `UISearchController` churn,
/// zero synchronous filtering in `var body`, and zero auto-selection mutations while typing.
public struct TypeclassSidebarView: View {
    @Environment(AppStateStore.self) var store
    @Environment(CurriculumRepository.self) var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isCompactSidebarSheet) private var isCompactSidebarSheet
    @Environment(\.dismissCompactDirectorySheet) private var dismissCompactDirectorySheet
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    @State var studio = TypeclassStudioCoordinator.shared
    @State var switchController = TypeclassSwitchController()
    @State var selectionStore = TypeclassSidebarSelectionStore()
    @State private var browsingSubmode: TypeclassSubmode = .graph
    @State var localClusterFilter: String = TypeclassStudioCoordinator.shared.selectedClusterFilter
    @State var graphSearchQuery: String = ""
    @State var holeSearchQuery: String = ""
    @State var graphFilterSettleToken: Int = 0

    // Pre-indexed sidebar caches updated strictly once on mount & on debounced search changes
    // (NEVER filtered inside `var body`; cluster chip switching is O(1) dictionary lookup < 0.05ms)
    @State var indexedNodes: [IndexedTypeclassSidebarNode] = []
    @State var unfilteredNodeGroups: [TypeclassSidebarGroup] = []
    @State var unfilteredGroupsByClusterId: [String: (groups: [TypeclassSidebarGroup], visibleCount: Int)] = [:]
    @State var indexedHoles: [IndexedTypedHoleSidebarItem] = []
    @State var filteredNodeGroups: [TypeclassSidebarGroup] = []
    @State var filteredHoles: [IndexedTypedHoleSidebarItem] = []
    @State var cachedClusterFilterOptions: [StudioSidebarFilterOption] = []
    @State var lastAppliedGraphQuery: String = ""
    @State var lastAppliedHoleQuery: String = ""
    @State var lastAppliedGraphTaskKey: String = ""
    @State var lastAppliedHoleTaskKey: String = ""
    @State var hasInitializedCache: Bool = false

    public init() {}

    var dataset: TypeclassGraphDataset {
        repository.typeclassGraph
    }

    var defaultNodeId: String? {
        repository.typeclassNode(id: "Monad")?.id ?? dataset.nodes.first?.id
    }

    var defaultHoleId: String? {
        dataset.typedHoles.first?.id
    }

    private var displayedSubmode: TypeclassSubmode {
        isCompactSidebarSheet ? browsingSubmode : store.typeclassSubmode
    }

    private var activeSearchBinding: Binding<String> {
        Binding(
            get: { displayedSubmode == .graph ? graphSearchQuery : holeSearchQuery },
            set: { newValue in
                if displayedSubmode == .graph {
                    graphSearchQuery = newValue
                } else {
                    holeSearchQuery = newValue
                }
            }
        )
    }

    var graphFilterTaskKey: String {
        "\(graphSearchQuery)|\(localClusterFilter)|\(dataset.nodes.count)"
    }

    var holeFilterTaskKey: String {
        "\(holeSearchQuery)|\(dataset.typedHoles.count)"
    }

    public var body: some View {
        let isGraphSubmode = displayedSubmode == .graph
        let isCompactLandscape = verticalSizeClass == .compact

        StudioSearchTransitionGuard { onFocusTransitionChange in
            VStack(spacing: 0) {
                // Stationary fixed-height top chrome: never changes vertical height on submode toggle
                // so BOTH keep-alive sidebar `List`s experience 0.0pt frame jump and 0 UICollectionView relayout.
                sidebarTopChrome(
                    isGraphSubmode: isGraphSubmode,
                    isCompactLandscape: isCompactLandscape,
                    onFocusTransitionChange: onFocusTransitionChange
                )

                // Keep-alive sub-tab ZStack: both `代数图谱` and `Typed Holes` sidebar Lists stay
                // mounted permanently and glide purely on GPU (opacity + 4pt vertical settle, zero List teardown!).
                sidebarKeepAliveContent(isGraphSubmode: isGraphSubmode)
            }
        }
        .studioSidebarStyle()
        .background {
            TypeclassSidebarSelectionBridge(
                selectionStore: selectionStore,
                defaultNodeId: defaultNodeId,
                defaultHoleId: defaultHoleId
            )
        }
        .onAppear {
            browsingSubmode = store.typeclassSubmode
            rebuildInitialSidebarCache()
        }
        .onChange(of: store.typeclassSubmode) { _, nextSubmode in
            if browsingSubmode != nextSubmode {
                browsingSubmode = nextSubmode
            }
        }
        .onDisappear {
            switchController.cancelAll()
        }
        .task(id: graphFilterTaskKey) {
            await applyDebouncedGraphFilter()
        }
        .task(id: holeFilterTaskKey) {
            await applyDebouncedHoleFilter()
        }
        .onChange(of: studio.selectedClusterFilter) { _, newFilter in
            handleExternalClusterFilterChange(newFilter)
        }
    }

    private func sidebarTopChrome(
        isGraphSubmode: Bool,
        isCompactLandscape: Bool,
        onFocusTransitionChange: @escaping (Bool) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: isCompactLandscape ? 6 : 10) {
            TypeclassSidebarSearchBar(
                text: activeSearchBinding,
                prompt: isGraphSubmode
                    ? "找找 Functor、Monad 或模块…"
                    : "搜搜空洞类型或侦探线索…",
                onFocusTransitionChange: onFocusTransitionChange
            )

            StudioLiquidSegmentedControl(
                options: TypeclassSubmode.allCases,
                selection: displayedSubmode,
                title: \.title,
                accessibilityId: { "typeclass_submode_\($0.rawValue)" },
                onSelect: { newMode in
                    if isCompactSidebarSheet {
                        guard browsingSubmode != newMode else { return }
                        browsingSubmode = newMode
                    } else {
                        guard store.typeclassSubmode != newMode else { return }
                        var transaction = Transaction()
                        transaction.disablesAnimations = true
                        withTransaction(transaction) {
                            store.typeclassSubmode = newMode
                        }
                    }
                }
            )
        }
        .padding(.horizontal, 12)
        .padding(.top, isCompactLandscape ? 4 : 8)
        .padding(.bottom, isCompactLandscape ? 6 : 10)
        .background(palette.sidebarBackground)
    }

    private func sidebarKeepAliveContent(isGraphSubmode: Bool) -> some View {
        ZStack {
            TypeclassCrossfadeLayer(
                isActive: isGraphSubmode,
                duration: 0.20,
                inactiveScale: 1.0,
                inactiveOffsetY: 4.0,
                useSpringSettle: true,
                disableWhenInactive: true
            ) {
                VStack(spacing: 0) {
                    graphSubheaderStrip
                    HairlineDivider()
                    List {
                        graphDirectorySections(groups: filteredNodeGroups)
                    }
                    .studioSidebarFilterSettle(trigger: graphFilterSettleToken, reduceMotion: reduceMotion)
                }
            }

            TypeclassCrossfadeLayer(
                isActive: !isGraphSubmode,
                duration: 0.20,
                inactiveScale: 1.0,
                inactiveOffsetY: 4.0,
                useSpringSettle: true,
                disableWhenInactive: true
            ) {
                VStack(spacing: 0) {
                    HairlineDivider()
                    List {
                        typedHolesDirectorySections(items: filteredHoles)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var graphSubheaderStrip: some View {
        if !cachedClusterFilterOptions.isEmpty {
            StudioLiquidFilterChipBar(
                items: cachedClusterFilterOptions,
                selection: localClusterFilter,
                title: \.title,
                badgeCount: \.count,
                icon: nil,
                accessibilityId: { "typeclass_cluster_chip_\($0.id)" },
                onSelect: { option in
                    selectClusterFilter(option.id)
                }
            )
            .padding(.horizontal, 12)
            .padding(.bottom, verticalSizeClass == .compact ? 6 : 10)
            .background(palette.sidebarBackground)
        }
    }

    @ViewBuilder
    private func typeclassSidebarLottieEmptyState(
        title: String,
        message: String,
        onReset: @escaping () -> Void
    ) -> some View {
        VStack(spacing: 10) {
            StudioEmptyStateLottieView(size: 64)

            Text(title)
                .font(EditorialFonts.scaled(13.5, weight: .semibold, scale: fontScale))
                .foregroundStyle(palette.secondaryInk)
                .multilineTextAlignment(.center)

            if !message.isEmpty {
                Text(message)
                    .font(EditorialFonts.scaled(12, scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
                    .multilineTextAlignment(.center)
            }

            Button("清空再找", action: onReset)
                .buttonStyle(EditorialOutlineButtonStyle(compact: true))
                .padding(.top, 4)
        }
        .padding(.vertical, verticalSizeClass == .compact ? 14 : 24)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    @ViewBuilder
    private func graphDirectorySections(groups: [TypeclassSidebarGroup]) -> some View {
        if dataset.nodes.isEmpty {
            Section {
                StudioSidebarEmptyState(
                    systemImage: "point.3.connected.trianglepath.dotted",
                    title: "围巾袋熊正在铺开类型类地图",
                    message: "马上就能看到大家的亲戚关系啦～",
                    resetLabel: nil,
                    onReset: nil
                )
            }
        } else if groups.isEmpty {
            Section {
                typeclassSidebarLottieEmptyState(
                    title: CompanionVoice.emptySearchTitle(domain: "类型类地图"),
                    message: CompanionVoice.emptySearchSubtitle(hint: "说不定它躲在别的家族簇里哦！")
                ) {
                    resetGraphFilters()
                }
            }
        } else {
            ForEach(groups) { group in
                Section {
                    ForEach(group.items) { entry in
                        TypeclassGraphSidebarRow(
                            node: entry.node,
                            rowState: selectionStore.graphRowState(for: entry.node.id),
                            selectionStore: selectionStore,
                            studio: studio
                        )
                    }
                } header: {
                    StudioSidebarSectionHeader(group.cluster.labelZh, countText: "\(group.items.count)")
                }
            }
        }
    }

    @ViewBuilder
    private func typedHolesDirectorySections(items: [IndexedTypedHoleSidebarItem]) -> some View {
        if dataset.typedHoles.isEmpty {
            Section {
                StudioSidebarEmptyState(
                    systemImage: "questionmark.square.dashed",
                    title: "类型空洞题库还在路上",
                    message: "稍等片刻，侦探破案题马上送到～",
                    resetLabel: nil,
                    onReset: nil
                )
            }
        } else if items.isEmpty {
            Section {
                typeclassSidebarLottieEmptyState(
                    title: CompanionVoice.emptySearchTitle(domain: "空洞题库"),
                    message: CompanionVoice.emptySearchSubtitle(hint: "清空搜索词就能看到全部破案题～")
                ) {
                    holeSearchQuery = ""
                }
            }
        } else {
            Section {
                ForEach(items) { entry in
                    TypedHoleSidebarRow(
                        item: entry,
                        rowState: selectionStore.holeRowState(for: entry.holeId),
                        selectionStore: selectionStore
                    )
                }
            } header: {
                StudioSidebarSectionHeader("类型侦探破案题", countText: "\(items.count)")
            }
        }
    }
}

// MARK: - Isolated Active-Mode Sidebar Search Leaf

private struct TypeclassSidebarSearchBar: View {
    @Environment(AppStateStore.self) private var store
    @Binding var text: String
    let prompt: String
    let onFocusTransitionChange: ((Bool) -> Void)?

    var body: some View {
        StudioSidebarSearchField(
            text: $text,
            prompt: prompt,
            accessibilityIdentifier: "typeclass_sidebar_search_field",
            isActiveWorkspace: store.activeMode == .typeclass,
            onFocusTransitionChange: onFocusTransitionChange
        )
    }
}
