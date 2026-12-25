import SwiftUI

// MARK: - Shared Compact Canvas Target, Cluster Labels & Single-Primary Progress Resolver

public enum CompactGraphCanvasTarget: Equatable, Hashable, Sendable {
    case spine
    case cluster(String)

    public var chipId: String {
        switch self {
        case .spine: return "SPINE"
        case .cluster(let clusterId): return clusterId
        }
    }

    public init(chipId: String) {
        if chipId == "SPINE" {
            self = .spine
        } else {
            self = .cluster(chipId)
        }
    }
}

enum TypeclassClusterChipLabel {
    static func compactTitle(for cluster: TypeclassCluster) -> String {
        switch cluster.id {
        case "value-algebra": return "值代数"
        case "container-effect": return "容器效应"
        case "mtl-effects": return "MTL"
        case "traversal-dual": return "遍历对偶"
        case "generalised-morphism": return "范畴态射"
        default: return cluster.labelZh
        }
    }

    static func regularTitle(for cluster: TypeclassCluster) -> String {
        switch cluster.id {
        case "value-algebra": return "代数"
        case "container-effect": return "效应脊柱"
        case "mtl-effects": return "MTL"
        case "traversal-dual": return "遍历/对偶"
        case "generalised-morphism": return "范畴/态射"
        default: return cluster.labelZh
        }
    }
}

@MainActor
enum TypeclassProgressResolver {
    static let canonicalTodayFallbackIds: [String] = ["Functor", "Applicative", "Monad", "Foldable"]

    static func todayCuratedNodes(
        dataset: TypeclassGraphDataset,
        repository: CurriculumRepository,
        activeChapterId: Int
    ) -> (nodes: [TypeclassNode], matchedActiveChapter: Bool) {
        let allNodes = dataset.nodes
        guard !allNodes.isEmpty else { return ([], false) }

        let directMatches = allNodes.filter { $0.chapterId == activeChapterId }
        var chosen: [TypeclassNode] = []
        var seen: Set<String> = []

        func appendNode(_ node: TypeclassNode) {
            guard chosen.count < 4, seen.insert(node.id).inserted else { return }
            chosen.append(node)
        }

        if !directMatches.isEmpty {
            let directIds = Set(directMatches.map(\.id))
            for priorityId in canonicalTodayFallbackIds where directIds.contains(priorityId) {
                if let match = directMatches.first(where: { $0.id == priorityId }) {
                    appendNode(match)
                }
            }
            for node in directMatches {
                appendNode(node)
            }

            if chosen.count < 3 {
                let seedNodes = chosen
                for seed in seedNodes {
                    for relatedId in seed.superclasses + seed.subclasses + (seed.companions ?? []) {
                        if let related = repository.typeclassNode(id: relatedId) {
                            appendNode(related)
                        }
                    }
                }
            }
        }

        if chosen.count < 3 {
            for fallbackId in canonicalTodayFallbackIds {
                if let node = repository.typeclassNode(id: fallbackId) {
                    appendNode(node)
                }
            }
        }

        if chosen.count < 3 {
            for node in allNodes {
                appendNode(node)
            }
        }

        return (chosen, !directMatches.isEmpty)
    }

    static func resolve(
        dataset: TypeclassGraphDataset,
        store: AppStateStore,
        repository: CurriculumRepository
    ) -> (states: [String: TypeclassNodeProgressState], signature: String, todayNodeIds: Set<String>) {
        let curated = todayCuratedNodes(
            dataset: dataset,
            repository: repository,
            activeChapterId: store.activeChapterId
        )
        let todayIds = Set(curated.nodes.map(\.id))
        let signature = store.typeclassProgressSignature(
            todayChapterId: store.activeChapterId,
            todayNodeIds: todayIds
        )
        var states: [String: TypeclassNodeProgressState] = [:]
        states.reserveCapacity(dataset.nodes.count)
        let chapters = repository.chapters
        let holes = dataset.typedHoles
        let flashcards = repository.flashcards
        for node in dataset.nodes {
            states[node.id] = store.typeclassProgressState(
                for: node,
                todayChapterId: store.activeChapterId,
                todayNodeIds: todayIds,
                chapters: chapters,
                typedHoles: holes,
                flashcards: flashcards
            )
        }
        return (states, signature, todayIds)
    }
}

/// Calm single-primary-state badge used in Layer 1 cards and Layer 3 Specimen Sheet header (zero XP / zero stacking).
struct TypeclassProgressStatusPill: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    let state: TypeclassNodeProgressState
    let showNotStarted: Bool

    init(state: TypeclassNodeProgressState, showNotStarted: Bool = false) {
        self.state = state
        self.showNotStarted = showNotStarted
    }

    var body: some View {
        if state != .notStarted || showNotStarted {
            pillBody
        }
    }

    @ViewBuilder
    private var pillBody: some View {
        let style: (fg: Color, bg: Color, border: Color) = {
            switch state {
            case .todayRelevant:
                return (palette.accent, palette.accentTint, palette.accent.opacity(0.32))
            case .holeSolved:
                return (palette.jade, palette.jadeTint, palette.jade.opacity(0.32))
            case .chapterRead:
                return (palette.jade, palette.jadeTint.opacity(0.82), palette.jade.opacity(0.24))
            case .dueReview:
                return (palette.warn, palette.warnTint, palette.warn.opacity(0.32))
            case .notStarted:
                return (palette.mutedInk, palette.linen, palette.hairline)
            }
        }()

        HStack(spacing: 4) {
            switch state {
            case .todayRelevant:
                Circle()
                    .strokeBorder(style.fg, lineWidth: 1.5)
                    .frame(width: 7, height: 7)
                    .accessibilityHidden(true)
            case .holeSolved:
                Image(systemName: "checkmark")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(style.fg)
                    .accessibilityHidden(true)
            case .chapterRead:
                Circle()
                    .fill(style.fg)
                    .frame(width: 6, height: 6)
                    .accessibilityHidden(true)
            case .dueReview:
                Circle()
                    .fill(style.fg)
                    .frame(width: 5.5, height: 5.5)
                    .accessibilityHidden(true)
            case .notStarted:
                Circle()
                    .fill(palette.structuralRule.opacity(0.55))
                    .frame(width: 5, height: 5)
                    .accessibilityHidden(true)
            }

            Text(state.accessibilityLabel)
                .font(EditorialFonts.scaled(11, weight: .semibold, scale: fontScale))
                .foregroundStyle(style.fg)
                .lineLimit(1)
        }
        .padding(.horizontal, 7.5)
        .padding(.vertical, 2.5)
        .background(Capsule().fill(style.bg))
        .overlay(Capsule().strokeBorder(style.border, lineWidth: palette.isHighContrast ? 1.0 : 0.6))
        .accessibilityLabel("学习进度：\(state.accessibilityLabel)")
    }
}

/// Compact progress dot strip rendered on Layer 1 Cluster & Spine cards (1 tiny dot per node, zero clutter).
struct TypeclassClusterProgressDots: View {
    @Environment(\.editorialPalette) private var palette

    let nodeIds: [String]
    let nodeProgressStates: [String: TypeclassNodeProgressState]

    init(nodeIds: [String], nodeProgressStates: [String: TypeclassNodeProgressState]) {
        self.nodeIds = nodeIds
        self.nodeProgressStates = nodeProgressStates
    }

    var body: some View {
        HStack(spacing: 4) {
            ForEach(nodeIds, id: \.self) { id in
                let state = nodeProgressStates[id] ?? .notStarted
                dotView(for: state)
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func dotView(for state: TypeclassNodeProgressState) -> some View {
        switch state {
        case .todayRelevant:
            Circle()
                .fill(palette.accent)
                .frame(width: 6.5, height: 6.5)
        case .holeSolved:
            Circle()
                .fill(palette.jade)
                .frame(width: 6.5, height: 6.5)
        case .chapterRead:
            Circle()
                .fill(palette.jade.opacity(0.68))
                .frame(width: 6, height: 6)
        case .dueReview:
            Circle()
                .fill(palette.warn)
                .frame(width: 6, height: 6)
        case .notStarted:
            Circle()
                .fill(palette.structuralRule.opacity(0.45))
                .frame(width: 5.5, height: 5.5)
        }
    }
}

/// Layer 2 Compact top switcher bar: `"今日地图"` back pill + scrollable `效应脊柱` & 5-cluster chip bar.
struct TypeclassCompactClusterSwitcherBar: View {
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.legibilityWeight) private var legibilityWeight

    let dataset: TypeclassGraphDataset
    let activeTarget: CompactGraphCanvasTarget
    let slimLandscape: Bool
    let onBackToTodayMap: () -> Void
    let onSelectTarget: (CompactGraphCanvasTarget) -> Void

    init(
        dataset: TypeclassGraphDataset,
        activeTarget: CompactGraphCanvasTarget,
        slimLandscape: Bool,
        onBackToTodayMap: @escaping () -> Void,
        onSelectTarget: @escaping (CompactGraphCanvasTarget) -> Void
    ) {
        self.dataset = dataset
        self.activeTarget = activeTarget
        self.slimLandscape = slimLandscape
        self.onBackToTodayMap = onBackToTodayMap
        self.onSelectTarget = onSelectTarget
    }

    private var switcherItems: [StudioSidebarFilterOption] {
        let spineCount = repository.effectSpineNodeIds().count
        var options: [StudioSidebarFilterOption] = [
            StudioSidebarFilterOption(
                id: "SPINE",
                title: "效应脊柱",
                count: spineCount > 0 ? spineCount : nil,
                systemImage: nil
            )
        ]
        var seen: Set<String> = ["SPINE"]
        for cluster in dataset.clusters {
            let count = repository.typeclassClusterNodeCount(for: cluster.id)
            guard count > 0, seen.insert(cluster.id).inserted else { continue }
            options.append(
                StudioSidebarFilterOption(
                    id: cluster.id,
                    title: TypeclassClusterChipLabel.compactTitle(for: cluster),
                    count: count,
                    systemImage: nil
                )
            )
        }
        return options
    }

    var body: some View {
        let effectiveDark = palette.isDark || (palette.isAdaptive && colorScheme == .dark)
        let bevelTint = effectiveDark
            ? Color(red: 0.145, green: 0.165, blue: 0.285)
            : Color(red: 0.855, green: 0.835, blue: 0.935)

        HStack(spacing: 8) {
            Button {
                StudioHaptics.selection()
                onBackToTodayMap()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: slimLandscape ? 11 : 12, weight: .bold))
                        .accessibilityHidden(true)

                    Text("今日地图")
                        .font(
                            EditorialFonts.scaled(
                                slimLandscape ? 12 : 12.5,
                                weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                scale: fontScale
                            )
                        )
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .foregroundStyle(palette.ink)
                .padding(.horizontal, slimLandscape ? 9 : 10)
                .frame(minHeight: slimLandscape ? 30 : 34)
                .craftTactileCard(
                    palette: palette,
                    cornerRadius: 10,
                    bevelColor: bevelTint
                )
                .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: slimLandscape ? 36 : EditorialMetrics.minTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.96, pressedOpacity: 0.86))
            .accessibilityIdentifier("typeclass_back_to_curated_list")
            .accessibilityLabel("返回今日地图")

            StudioLiquidFilterChipBar(
                items: switcherItems,
                selection: activeTarget.chipId,
                title: \.title,
                badgeCount: \.count,
                icon: nil,
                accessibilityId: { "typeclass_compact_target_\($0.id)" },
                onSelect: { option in
                    onSelectTarget(CompactGraphCanvasTarget(chipId: option.id))
                }
            )
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, slimLandscape ? 2 : 4)
        .background(palette.canvas)
    }
}

/// Step 4 Regular iPad top floating 5-cluster quick chip bar (`全部 28` + 5 clusters) synced with sidebar filter.
struct TypeclassRegularClusterChipBar: View {
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    let dataset: TypeclassGraphDataset
    let selectedClusterFilter: String
    let onSelectCluster: (String) -> Void

    init(
        dataset: TypeclassGraphDataset,
        selectedClusterFilter: String,
        onSelectCluster: @escaping (String) -> Void
    ) {
        self.dataset = dataset
        self.selectedClusterFilter = selectedClusterFilter
        self.onSelectCluster = onSelectCluster
    }

    private var options: [StudioSidebarFilterOption] {
        var list: [StudioSidebarFilterOption] = [
            StudioSidebarFilterOption(
                id: "ALL",
                title: "全部",
                count: dataset.nodes.count,
                systemImage: nil
            )
        ]
        var seen: Set<String> = ["ALL"]
        for cluster in dataset.clusters {
            let count = repository.typeclassClusterNodeCount(for: cluster.id)
            guard count > 0, seen.insert(cluster.id).inserted else { continue }
            list.append(
                StudioSidebarFilterOption(
                    id: cluster.id,
                    title: TypeclassClusterChipLabel.regularTitle(for: cluster),
                    count: count,
                    systemImage: nil
                )
            )
        }
        return list
    }

    var body: some View {
        let barContent = StudioLiquidFilterChipBar(
            items: options,
            selection: selectedClusterFilter,
            title: \.title,
            badgeCount: \.count,
            icon: nil,
            accessibilityId: { "typeclass_regular_quick_cluster_\($0.id)" },
            onSelect: { option in
                onSelectCluster(option.id)
            }
        )
        .padding(.horizontal, 8)
        .padding(.vertical, 5)

        Group {
            if reduceTransparency {
                barContent
                    .background(palette.elevatedSurface, in: Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(palette.structuralRule, lineWidth: palette.isHighContrast ? 1.25 : 0.75)
                    )
            } else if #available(iOS 26.0, *) {
                barContent
                    .glassEffect(.regular, in: Capsule())
            } else {
                barContent
                    .background(.regularMaterial, in: Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(palette.hairline, lineWidth: 0.5)
                    )
            }
        }
    }
}

// MARK: - Compact iPhone Submode Switcher & Floating Spatial Specimen / Camera Docks

/// Compact iPhone top segmented switcher (`代数图谱` | `Typed Holes`) with Original Option B
/// (`Duolingo 轻立体积木`) `.graph` tactile badge so iPhone users can switch submodes in 1 tap.
struct TypeclassCompactSubmodeBar: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    let isCompactLandscape: Bool

    init(isCompactLandscape: Bool) {
        self.isCompactLandscape = isCompactLandscape
    }

    var body: some View {
        let effectiveDark = palette.isDark || (palette.isAdaptive && colorScheme == .dark)
        let graphKind = DuolingoTactileIconKind.graph
        let trackFill = effectiveDark ? palette.elevatedSurface : palette.linen

        VStack(spacing: 0) {
            HStack(spacing: 10) {
                DuolingoTactileIconView(
                    kind: .graph,
                    isActive: true,
                    isDark: effectiveDark,
                    size: isCompactLandscape ? 24 : 28
                )

                HStack(spacing: 4) {
                    ForEach(TypeclassSubmode.allCases) { mode in
                        let isSelected = (store.typeclassSubmode == mode)
                        Button {
                            guard store.typeclassSubmode != mode else { return }
                            StudioHaptics.selection()
                            var tx = Transaction()
                            tx.disablesAnimations = true
                            withTransaction(tx) {
                                store.typeclassSubmode = mode
                            }
                        } label: {
                            Text(mode.title)
                                .font(
                                    EditorialFonts.scaled(
                                        13,
                                        weight: EditorialFonts.weight(
                                            for: legibilityWeight,
                                            regular: isSelected ? .semibold : .medium,
                                            bold: .bold
                                        ),
                                        scale: fontScale
                                    )
                                )
                                .foregroundStyle(isSelected ? Color.white : palette.secondaryInk)
                                .lineLimit(1)
                                .minimumScaleFactor(0.82)
                                .frame(maxWidth: .infinity)
                                .frame(minHeight: isCompactLandscape ? 32 : 36)
                                .background {
                                    if isSelected {
                                        ZStack {
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .fill(graphKind.lipColor)
                                                .offset(y: 2)

                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .fill(graphKind.faceColor)
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                        .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.75)
                                                )
                                        }
                                        .padding(.bottom, 2)
                                    }
                                }
                                .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.97, pressedOpacity: 0.90))
                        .accessibilityIdentifier("typeclass_compact_submode_\(mode.rawValue)")
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
                .padding(3)
                .background(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(trackFill)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .strokeBorder(
                            palette.isHighContrast ? palette.structuralRule : palette.hairline,
                            lineWidth: palette.isHighContrast ? 1.0 : 0.65
                        )
                )
                .animation(
                    EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                    value: store.typeclassSubmode
                )
            }
            .padding(.horizontal, 12)
            .padding(.vertical, isCompactLandscape ? 5 : 8)
            .frame(maxWidth: .infinity)
            .background(palette.canvas)

            HairlineDivider()
        }
    }
}

/// Isolated sheet content leaf so `TypeclassGraphStageHost.body` never observes `store.selectedTypeclassId`
/// while the monograph sheet is closed.
struct TypeclassSpecimenSheetHost: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository

    let dataset: TypeclassGraphDataset
    let nodeProgressStates: [String: TypeclassNodeProgressState]
    let isCompactLayout: Bool
    let onSelectRelatedNode: (String) -> Void
    let onSelectCrossClusterNode: (TypeclassNode) -> Void
    let onViewInCluster: (TypeclassNode) -> Void
    let onOpenChapter: (Int) -> Void
    let onOpenHackage: (String) -> Void
    let onOpenPattern: (String) -> Void
    let onOpenTypedHole: (String) -> Void
    let onStartChapterReview: (Int) -> Void

    init(
        dataset: TypeclassGraphDataset,
        nodeProgressStates: [String: TypeclassNodeProgressState] = [:],
        isCompactLayout: Bool = false,
        onSelectRelatedNode: @escaping (String) -> Void,
        onSelectCrossClusterNode: @escaping (TypeclassNode) -> Void,
        onViewInCluster: @escaping (TypeclassNode) -> Void,
        onOpenChapter: @escaping (Int) -> Void,
        onOpenHackage: @escaping (String) -> Void,
        onOpenPattern: @escaping (String) -> Void,
        onOpenTypedHole: @escaping (String) -> Void,
        onStartChapterReview: @escaping (Int) -> Void
    ) {
        self.dataset = dataset
        self.nodeProgressStates = nodeProgressStates
        self.isCompactLayout = isCompactLayout
        self.onSelectRelatedNode = onSelectRelatedNode
        self.onSelectCrossClusterNode = onSelectCrossClusterNode
        self.onViewInCluster = onViewInCluster
        self.onOpenChapter = onOpenChapter
        self.onOpenHackage = onOpenHackage
        self.onOpenPattern = onOpenPattern
        self.onOpenTypedHole = onOpenTypedHole
        self.onStartChapterReview = onStartChapterReview
    }

    private var selectedNode: TypeclassNode? {
        if let id = store.selectedTypeclassId, let node = repository.typeclassNode(id: id) {
            return node
        }
        return repository.typeclassNode(id: "Monad") ?? dataset.nodes.first
    }

    var body: some View {
        let node = selectedNode
        let orderedAncestors = node.map { repository.typeclassOrderedAncestors(for: $0.id) } ?? []
        let descendantsCount = node.map { repository.typeclassDescendants(for: $0.id).count } ?? 0
        let progressState: TypeclassNodeProgressState = node.map { nodeProgressStates[$0.id] ?? .notStarted } ?? .notStarted
        let dueCount: Int = {
            guard let node, node.chapterId > 0 else { return 0 }
            let chapterCards = repository.flashcards.filter { $0.chapterId == node.chapterId }
            return store.dueFlashcardCount(in: chapterCards)
        }()

        TypeclassSpecimenSheetView(
            node: node,
            dataset: dataset,
            repository: repository,
            orderedAncestors: orderedAncestors,
            activeDescendantsCount: descendantsCount,
            progressState: progressState,
            dueFlashcardCount: dueCount,
            isCompactLayout: isCompactLayout,
            onSelectRelatedNode: onSelectRelatedNode,
            onSelectCrossClusterNode: onSelectCrossClusterNode,
            onViewInCluster: onViewInCluster,
            onOpenChapter: onOpenChapter,
            onOpenHackage: onOpenHackage,
            onOpenPattern: onOpenPattern,
            onOpenTypedHole: onOpenTypedHole,
            onStartChapterReview: onStartChapterReview
        )
    }
}

/// Isolated floating specimen card leaf observing ONLY `store.selectedTypeclassId`.
/// Uses plain `Text` for all 24 curated 1-line summaries (zero synchronous markdown parsing on tap)
/// and crisp immediate lineage counts (zero 45-frame Liquid Glass `.contentTransition` animation churn).
struct TypeclassFloatingSpecimenCardHost: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.legibilityWeight) private var legibilityWeight

    let compact: Bool
    let isSheetOpen: Bool
    let onOpenDetailSheet: () -> Void

    init(
        compact: Bool,
        isSheetOpen: Bool,
        onOpenDetailSheet: @escaping () -> Void
    ) {
        self.compact = compact
        self.isSheetOpen = isSheetOpen
        self.onOpenDetailSheet = onOpenDetailSheet
    }

    private var selectedNode: TypeclassNode? {
        if let id = store.selectedTypeclassId, let node = repository.typeclassNode(id: id) {
            return node
        }
        return repository.typeclassNode(id: "Monad") ?? repository.typeclassGraph.nodes.first
    }

    private func specimenLineageReadout(for node: TypeclassNode) -> String {
        let anc = repository.typeclassAncestors(for: node.id).count
        let desc = repository.typeclassDescendants(for: node.id).count
        if anc > 0 || desc > 0 {
            return "超类 \(anc) · 子类 \(desc)"
        }
        let comp = repository.typeclassCompanions(for: node.id).count
        if comp > 0 {
            return "关联 \(comp) · \(node.laws.count) 定律"
        }
        return "\(node.laws.count) 条定律"
    }

    /// Crisp summary tailored for the bottom floating specimen dock so text never
    /// clips mid-parenthesis (e.g., `通过 (...`); the full intuition prose remains inside the sheet.
    static func conciseSpecimenSummary(for node: TypeclassNode) -> String {
        switch node.id {
        case "Eq": return "判断两个值相不相等 · (==) 与 (/=)"
        case "Ord": return "能比大小、排先后 · 排序与有序集合"
        case "Show": return "把值变成看得懂的字符串 · show"
        case "Semigroup": return "两个同类型值按结合律粘一起 · (<>)"
        case "Monoid": return "自带空盒子 mempty 的可结合拼接"
        case "Functor": return "不拆盒子，把函数送进去改值 · fmap"
        case "Applicative": return "盒子里装的函数也能套进盒子里的参数"
        case "Alternative": return "带失败备选分支的 Applicative · (<|>)"
        case "Monad": return "上一步拆出的值，能决定下一步咋走"
        case "MonadFail": return "do 块模式匹配失败时的安全兜底"
        case "MonadPlus": return "既能顺着走、又能分支回溯的 Monad"
        case "MonadTrans": return "把里层效应抬到外层的统一电梯 · lift"
        case "MonadIO": return "在 Monad 栈里随时接入真实 IO"
        case "MonadReader": return "一路透传只读配置，还能局部覆写"
        case "MonadState": return "纯函数式地带着状态跑、随时读写"
        case "MonadWriter": return "一边算结果，一边顺手记流水账日志"
        case "MonadError": return "把会出错的分支光明正大写进类型里"
        case "Contravariant": return "在入口先预处理输入再交给消费者"
        case "Bifunctor": return "左右两边各自映射的双面盒子 · bimap"
        case "Foldable": return "把一串元素折叠成单一汇总值的容器"
        case "Traversable": return "保住形状，把里面的效应翻到最外层"
        case "Category": return "把恒等 id 和串接 (.) 推广到更广管道"
        case "Arrow": return "可分叉、可并行分轨的静态数据流"
        case "Profunctor": return "入口逆变、出口协变的双头适配器"
        default:
            let raw = node.intuition.trimmingCharacters(in: .whitespacesAndNewlines)
            for separator in ["：", "；", "。"] {
                if let range = raw.range(of: separator) {
                    let prefix = String(raw[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                    if prefix.count >= 6 {
                        return prefix
                    }
                }
            }
            return raw
        }
    }

    var body: some View {
        if let node = selectedNode {
            let shape = RoundedRectangle(cornerRadius: StudioRadius.lg, style: .continuous)
            let lineageText = specimenLineageReadout(for: node)
            let summaryText = Self.conciseSpecimenSummary(for: node)
            let hasInlineMarkdown = summaryText.contains("`") || summaryText.contains("**")

            let cardBody = HStack(alignment: .center, spacing: compact ? 10 : 12) {
                VStack(alignment: .leading, spacing: 5) {
                    if compact {
                        HStack(alignment: .center, spacing: 7) {
                            Capsule()
                                .fill(palette.accent)
                                .frame(width: 3, height: 14)
                                .accessibilityHidden(true)

                            Text(node.id)
                                .font(EditorialFonts.scaledCode(15.5, weight: .bold, scale: fontScale))
                                .foregroundStyle(palette.ink)
                                .lineLimit(1)
                                .minimumScaleFactor(0.82)
                                .layoutPriority(2)

                            specimenKindCapsule(node.kindShort, shrinkable: true)
                                .layoutPriority(1)
                        }
                    } else {
                        // Zero-truncation header: renders full `node.id + kindShort + lineageText` whenever all 3
                        // fit untruncated, cleanly falling back without ever clipping `超类...` at tighter widths.
                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .center, spacing: 7) {
                                Capsule()
                                    .fill(palette.accent)
                                    .frame(width: 3, height: 14)
                                    .accessibilityHidden(true)

                                Text(node.id)
                                    .font(EditorialFonts.scaledCode(16.5, weight: .bold, scale: fontScale))
                                    .foregroundStyle(palette.ink)
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)

                                specimenKindCapsule(node.kindShort, shrinkable: false)

                                Text(lineageText)
                                    .font(EditorialFonts.scaled(12, scale: fontScale).monospacedDigit())
                                    .foregroundStyle(palette.mutedInk)
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                            }

                            HStack(alignment: .center, spacing: 7) {
                                Capsule()
                                    .fill(palette.accent)
                                    .frame(width: 3, height: 14)
                                    .accessibilityHidden(true)

                                Text(node.id)
                                    .font(EditorialFonts.scaledCode(16.0, weight: .bold, scale: fontScale))
                                    .foregroundStyle(palette.ink)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.82)
                                    .layoutPriority(2)

                                specimenKindCapsule(node.kindShort, shrinkable: true)
                                    .layoutPriority(1)
                            }
                        }
                    }

                    if hasInlineMarkdown {
                        EditorialInlineText(
                            summaryText,
                            font: EditorialFonts.scaledFootnote(fontScale),
                            color: palette.secondaryInk,
                            codePointSize: 12,
                            lineSpacing: 1,
                            lineLimit: 1,
                            showCodeBackground: false
                        )
                        .minimumScaleFactor(0.88)
                        .allowsTightening(true)
                    } else {
                        Text(summaryText)
                            .font(EditorialFonts.scaledFootnote(fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .lineLimit(1)
                            .minimumScaleFactor(0.88)
                            .allowsTightening(true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                // Weighted Spring Primary Capsule Action (>= 44pt tap target) opening the Spatial Detail Sheet
                Button {
                    onOpenDetailSheet()
                } label: {
                    HStack(spacing: 4) {
                        Text("看看详情")
                            .font(
                                EditorialFonts.scaled(
                                    13,
                                    weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                    scale: fontScale
                                )
                            )
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)

                        Image(systemName: "chevron.up")
                            .font(.system(size: max(10, round(10 * fontScale.scaleMultiplier)), weight: .bold))
                            .rotationEffect(.degrees(isSheetOpen ? 180 : 0))
                            .animation(
                                EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion),
                                value: isSheetOpen
                            )
                            .accessibilityHidden(true)
                    }
                    .foregroundStyle(palette.accentForeground)
                    .padding(.horizontal, compact ? 12 : 14)
                    .frame(minHeight: EditorialMetrics.minTapTarget)
                    .background(
                        Capsule()
                            .fill(palette.accent)
                    )
                    .contentShape(Capsule())
                }
                .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.965, pressedOpacity: 0.88))
                .hoverEffect(.highlight)
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityLabel("查看 \(node.id) 的定律与定义")
                .accessibilityHint("打开悬浮详情抽屉，查看超类关系、最小完整定义、代数定律与经典实例")
            }
            .padding(.horizontal, compact ? 12 : 14)
            .padding(.vertical, 10)

            Group {
                if reduceTransparency {
                    cardBody
                        .background(palette.elevatedSurface, in: shape)
                        .overlay(
                            shape
                                .strokeBorder(palette.structuralRule, lineWidth: palette.isHighContrast ? 1.25 : 0.75)
                        )
                } else if #available(iOS 26.0, *) {
                    cardBody
                        .glassEffect(.regular, in: shape)
                } else {
                    cardBody
                        .background(.regularMaterial, in: shape)
                        .overlay(
                            shape
                                .strokeBorder(palette.hairline, lineWidth: 0.5)
                        )
                }
            }
            .studioTopHighlight(cornerRadius: StudioRadius.lg, palette: palette)
            .accessibilityElement(children: .contain)
        }
    }

    @ViewBuilder
    private func specimenKindCapsule(_ text: String, shrinkable: Bool) -> some View {
        let label = Text(text)
            .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
            .foregroundStyle(palette.secondaryInk)
            .lineLimit(1)

        Group {
            if shrinkable {
                label.minimumScaleFactor(0.80)
            } else {
                label.fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 2.5)
        .background(
            Capsule()
                .fill(palette.linen)
        )
        .overlay(
            Capsule()
                .strokeBorder(palette.hairline, lineWidth: 0.5)
        )
    }
}

/// Isolated bottom-right floating camera control pill with ZERO observation of `store.selectedTypeclassId`
/// or `camera.scale`/`camera.offset`, so tapping sidebar rows or dragging the graph triggers ZERO pill redraws.
struct TypeclassFloatingCameraPill: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    let layout: PrecomputedTypeclassLayout
    let camera: TypeclassCameraState
    @Binding var showConceptualEdges: Bool
    let compactLabels: Bool
    let iconOnlyConceptual: Bool

    init(
        layout: PrecomputedTypeclassLayout,
        camera: TypeclassCameraState,
        showConceptualEdges: Binding<Bool>,
        compactLabels: Bool,
        iconOnlyConceptual: Bool
    ) {
        self.layout = layout
        self.camera = camera
        self._showConceptualEdges = showConceptualEdges
        self.compactLabels = compactLabels
        self.iconOnlyConceptual = iconOnlyConceptual
    }

    @State private var zoomOutBounceCount: Int = 0
    @State private var zoomInBounceCount: Int = 0
    @State private var focusBounceCount: Int = 0
    @State private var fitBounceCount: Int = 0

    var body: some View {
        let controlLabelFont = EditorialFonts.scaled(12, weight: .medium, scale: fontScale)
        let activeLabelFont = EditorialFonts.scaled(12, weight: .semibold, scale: fontScale)

        let controlsRow = HStack(spacing: 1) {
            // Conceptual edges toggle (>= 44x44pt hit target) — calm architectural monochrome
            Button {
                StudioHaptics.selection()
                EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                    showConceptualEdges.toggle()
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "link")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(showConceptualEdges ? palette.tintedSelectionInk : palette.mutedInk)
                        .symbolEffect(.bounce, value: showConceptualEdges)
                        .symbolEffectsRemoved(reduceMotion)
                        .accessibilityHidden(true)

                    if !iconOnlyConceptual {
                        Text("概念边")
                            .font(showConceptualEdges ? activeLabelFont : controlLabelFont)
                            .foregroundStyle(showConceptualEdges ? palette.tintedSelectionInk : palette.mutedInk)
                            .lineLimit(1)
                            .minimumScaleFactor(0.86)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .padding(.horizontal, 10)
                .frame(height: 34)
                .background(
                    Capsule()
                        .fill(showConceptualEdges ? palette.tintedSelectionFill : Color.clear)
                )
                .overlay(
                    Capsule()
                        .strokeBorder(showConceptualEdges ? palette.tintedSelectionBorder : Color.clear, lineWidth: 0.5)
                )
                .animation(
                    EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                    value: showConceptualEdges
                )
                .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Capsule())
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.955, pressedOpacity: 0.80))
            .hoverEffect(.highlight)
            .accessibilityLabel(showConceptualEdges ? "隐藏概念关联连线" : "显示概念关联连线")
            .accessibilityAddTraits(showConceptualEdges ? .isSelected : [])

            hudDivider

            // Zoom out (>= 44x44pt hit target)
            Button {
                StudioHaptics.selection()
                zoomOutBounceCount &+= 1
                camera.zoomBy(-0.2)
            } label: {
                Image(systemName: "minus")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.ink)
                    .symbolEffect(.bounce, value: zoomOutBounceCount)
                    .symbolEffectsRemoved(reduceMotion)
                    .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.955, pressedOpacity: 0.80))
            .hoverEffect(.highlight)
            .accessibilityLabel("缩小图谱")

            // Isolated 120fps zoom percentage readout leaf
            TypeclassZoomPercentReadout(hud: camera.hud)

            // Zoom in (>= 44x44pt hit target)
            Button {
                StudioHaptics.selection()
                zoomInBounceCount &+= 1
                camera.zoomBy(0.2)
            } label: {
                Image(systemName: "plus")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.ink)
                    .symbolEffect(.bounce, value: zoomInBounceCount)
                    .symbolEffectsRemoved(reduceMotion)
                    .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.955, pressedOpacity: 0.80))
            .hoverEffect(.highlight)
            .accessibilityLabel("放大图谱")

            hudDivider

            // Focus selected node (>= 44x44pt hit target) — reads selectedTypeclassId ONLY on tap (0 body tracking!)
            Button {
                StudioHaptics.selection()
                focusBounceCount &+= 1
                let fallbackId = repository.typeclassNode(id: "Monad")?.id ?? layout.nodes.first?.id
                if let targetId = store.selectedTypeclassId ?? fallbackId,
                   layout.nodesById[targetId] != nil {
                    camera.focusNode(targetId, forceCenter: true)
                } else if let firstId = layout.nodes.first?.id {
                    camera.focusNode(firstId, forceCenter: true)
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "scope")
                        .font(.caption.weight(.semibold))
                        .symbolEffect(.bounce, value: focusBounceCount)
                        .symbolEffectsRemoved(reduceMotion)
                        .accessibilityHidden(!compactLabels)
                    if !compactLabels {
                        Text("聚焦")
                            .font(controlLabelFont)
                            .lineLimit(1)
                            .minimumScaleFactor(0.86)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .foregroundStyle(palette.accent)
                .padding(.horizontal, compactLabels ? 0 : 8)
                .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Capsule())
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.955, pressedOpacity: 0.80))
            .hoverEffect(.highlight)
            .accessibilityLabel("将视图聚焦到当前选中类型类")

            // Fit panorama (>= 44x44pt hit target)
            Button {
                StudioHaptics.selection()
                fitBounceCount &+= 1
                camera.fitToScreen(animated: true)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.up.left.and.down.right.magnifyingglass")
                        .font(.caption.weight(.semibold))
                        .symbolEffect(.bounce, value: fitBounceCount)
                        .symbolEffectsRemoved(reduceMotion)
                        .accessibilityHidden(!compactLabels)
                    if !compactLabels {
                        Text("全景")
                            .font(controlLabelFont)
                            .lineLimit(1)
                            .minimumScaleFactor(0.86)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .foregroundStyle(palette.ink)
                .padding(.horizontal, compactLabels ? 0 : 8)
                .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Capsule())
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.955, pressedOpacity: 0.80))
            .hoverEffect(.highlight)
            .accessibilityLabel("缩放图谱以完整显示全景")
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 2)
        .fixedSize(horizontal: true, vertical: false)

        Group {
            if reduceTransparency {
                controlsRow
                    .background(palette.elevatedSurface, in: Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(palette.structuralRule, lineWidth: palette.isHighContrast ? 1.25 : 0.75)
                    )
            } else if #available(iOS 26.0, *) {
                controlsRow
                    .glassEffect(.regular, in: Capsule())
            } else {
                controlsRow
                    .background(.regularMaterial, in: Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(palette.hairline, lineWidth: 0.5)
                    )
            }
        }
        .overlay {
            if palette.isAdaptive || palette.isDark {
                Capsule()
                    .strokeBorder(
                        LinearGradient(
                            stops: [
                                .init(color: palette.cardTopHighlight, location: 0.0),
                                .init(color: palette.cardTopHighlight.opacity(0.32), location: 0.18),
                                .init(color: .clear, location: 0.42)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.5
                    )
                    .allowsHitTesting(false)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private var hudDivider: some View {
        Rectangle()
            .fill(palette.hairline)
            .frame(width: 1, height: 18)
            .padding(.horizontal, 2)
            .accessibilityHidden(true)
    }
}

// MARK: - Compact iPhone Craft × Duolingo Tactile Graph Dock Components

/// Compact Craft × Duolingo Camera Bar strictly sized to fit inside `<= 351pt` (375pt iPhone SE
/// & 402pt iPhone 18 Pro) with ZERO `.fixedSize` overflow and `>= 40–44pt` touch targets.
struct TypeclassCompactMobileCameraBar: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let layout: PrecomputedTypeclassLayout
    let camera: TypeclassCameraState
    @Binding var showConceptualEdges: Bool
    let slimLandscape: Bool

    init(
        layout: PrecomputedTypeclassLayout,
        camera: TypeclassCameraState,
        showConceptualEdges: Binding<Bool>,
        slimLandscape: Bool
    ) {
        self.layout = layout
        self.camera = camera
        self._showConceptualEdges = showConceptualEdges
        self.slimLandscape = slimLandscape
    }

    @State private var zoomOutBounceCount: Int = 0
    @State private var zoomInBounceCount: Int = 0
    @State private var focusBounceCount: Int = 0
    @State private var fitBounceCount: Int = 0

    var body: some View {
        let effectiveDark = palette.isDark || (palette.isAdaptive && colorScheme == .dark)
        let graphKind = DuolingoTactileIconKind.graph
        let graphAccent = graphKind.foregroundAccent(isDark: effectiveDark)
        let graphTint = graphKind.tintFill(isDark: effectiveDark)
        let bevelTint = effectiveDark
            ? Color(red: 0.145, green: 0.165, blue: 0.285)
            : Color(red: 0.855, green: 0.835, blue: 0.935)
        let actionFont = EditorialFonts.scaled(12, weight: .semibold, scale: fontScale)
        let tapHeight: CGFloat = slimLandscape ? 34 : 42

        HStack(spacing: 4) {
            // Cluster 1: Zoom controls ([−] [zoom%] [+])
            HStack(spacing: 0) {
                Button {
                    StudioHaptics.selection()
                    zoomOutBounceCount &+= 1
                    camera.zoomBy(-0.2)
                } label: {
                    Image(systemName: "minus")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(palette.ink)
                        .symbolEffect(.bounce, value: zoomOutBounceCount)
                        .symbolEffectsRemoved(reduceMotion)
                        .frame(width: slimLandscape ? 34 : 40, height: tapHeight)
                        .contentShape(Rectangle())
                }
                .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.94, pressedOpacity: 0.80))
                .accessibilityLabel("缩小图谱")

                TypeclassZoomPercentReadout(hud: camera.hud, frameWidth: slimLandscape ? 36 : 38)

                Button {
                    StudioHaptics.selection()
                    zoomInBounceCount &+= 1
                    camera.zoomBy(0.2)
                } label: {
                    Image(systemName: "plus")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(palette.ink)
                        .symbolEffect(.bounce, value: zoomInBounceCount)
                        .symbolEffectsRemoved(reduceMotion)
                        .frame(width: slimLandscape ? 34 : 40, height: tapHeight)
                        .contentShape(Rectangle())
                }
                .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.94, pressedOpacity: 0.80))
                .accessibilityLabel("放大图谱")
            }

            Rectangle()
                .fill(palette.hairline)
                .frame(width: 1, height: slimLandscape ? 16 : 20)
                .accessibilityHidden(true)

            if !slimLandscape {
                Spacer(minLength: 0)
            }

            // Cluster 2: Navigation ([聚焦] + [全景] + optional conceptual edges icon)
            HStack(spacing: 4) {
                if !slimLandscape {
                    Button {
                        StudioHaptics.selection()
                        focusBounceCount &+= 1
                        let fallbackId = repository.typeclassNode(id: "Monad")?.id ?? layout.nodes.first?.id
                        if let targetId = store.selectedTypeclassId ?? fallbackId,
                           layout.nodesById[targetId] != nil {
                            camera.focusNode(targetId, forceCenter: true)
                        } else if let firstId = layout.nodes.first?.id {
                            camera.focusNode(firstId, forceCenter: true)
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "scope")
                                .font(.system(size: 12, weight: .semibold))
                                .symbolEffect(.bounce, value: focusBounceCount)
                                .symbolEffectsRemoved(reduceMotion)
                                .accessibilityHidden(true)
                            Text("聚焦")
                                .font(actionFont)
                                .lineLimit(1)
                                .minimumScaleFactor(0.78)
                        }
                        .foregroundStyle(graphAccent)
                        .padding(.horizontal, 9)
                        .frame(minWidth: 44, minHeight: tapHeight)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(graphTint)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.95, pressedOpacity: 0.82))
                    .accessibilityLabel("聚焦到当前选中类型类")
                }

                Button {
                    StudioHaptics.selection()
                    fitBounceCount &+= 1
                    camera.fitToScreen(animated: true)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.up.left.and.down.right.magnifyingglass")
                            .font(.system(size: slimLandscape ? 11 : 12, weight: .semibold))
                            .symbolEffect(.bounce, value: fitBounceCount)
                            .symbolEffectsRemoved(reduceMotion)
                            .accessibilityHidden(true)
                        Text("全景")
                            .font(actionFont)
                            .lineLimit(1)
                            .minimumScaleFactor(0.78)
                    }
                    .foregroundStyle(palette.ink)
                    .padding(.horizontal, slimLandscape ? 8 : 9)
                    .frame(minWidth: 44, minHeight: tapHeight)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(effectiveDark ? palette.elevatedSurface : palette.linen)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.95, pressedOpacity: 0.82))
                .accessibilityLabel("回到整张图全景视图")

                if !slimLandscape {
                    Button {
                        StudioHaptics.selection()
                        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                            showConceptualEdges.toggle()
                        }
                    } label: {
                        Image(systemName: "link")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(showConceptualEdges ? graphAccent : palette.mutedInk)
                            .symbolEffect(.bounce, value: showConceptualEdges)
                            .symbolEffectsRemoved(reduceMotion)
                            .frame(width: 40, height: tapHeight)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(showConceptualEdges ? graphTint : Color.clear)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(
                                        showConceptualEdges ? graphKind.faceColor.opacity(effectiveDark ? 0.45 : 0.30) : Color.clear,
                                        lineWidth: 0.75
                                    )
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.94, pressedOpacity: 0.80))
                    .accessibilityLabel(showConceptualEdges ? "隐藏概念关联连线" : "显示概念关联连线")
                    .accessibilityAddTraits(showConceptualEdges ? .isSelected : [])
                }
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, slimLandscape ? 3 : 4)
        .frame(maxWidth: slimLandscape ? nil : .infinity)
        .craftTactileCard(
            palette: palette,
            cornerRadius: StudioRadius.md,
            bevelColor: bevelTint
        )
    }
}

/// Full-width Craft × Duolingo Specimen Card for compact iPhone portrait & slim landscape docks,
/// styled with `#7A5AF8` graph accent, untruncated 2–3 line summary, and `>= 44pt` tactile `"详情"` CTA.
struct TypeclassCompactMobileSpecimenCard: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    let isSheetOpen: Bool
    let slimLandscape: Bool
    let onOpenDetailSheet: () -> Void

    init(
        isSheetOpen: Bool,
        slimLandscape: Bool,
        onOpenDetailSheet: @escaping () -> Void
    ) {
        self.isSheetOpen = isSheetOpen
        self.slimLandscape = slimLandscape
        self.onOpenDetailSheet = onOpenDetailSheet
    }

    private var selectedNode: TypeclassNode? {
        if let id = store.selectedTypeclassId, let node = repository.typeclassNode(id: id) {
            return node
        }
        return repository.typeclassNode(id: "Monad") ?? repository.typeclassGraph.nodes.first
    }

    var body: some View {
        if let node = selectedNode {
            let effectiveDark = palette.isDark || (palette.isAdaptive && colorScheme == .dark)
            let graphKind = DuolingoTactileIconKind.graph
            let graphAccent = graphKind.foregroundAccent(isDark: effectiveDark)
            let graphTint = graphKind.tintFill(isDark: effectiveDark)
            let bevelTint = effectiveDark
                ? Color(red: 0.145, green: 0.165, blue: 0.285)
                : Color(red: 0.855, green: 0.835, blue: 0.935)
            let summaryText = TypeclassFloatingSpecimenCardHost.conciseSpecimenSummary(for: node)

            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: slimLandscape ? 2 : 5) {
                    HStack(alignment: .center, spacing: 6) {
                        Capsule()
                            .fill(graphKind.faceColor)
                            .frame(width: 3.5, height: 15)
                            .accessibilityHidden(true)

                        Text(node.id)
                            .font(EditorialFonts.scaledCode(slimLandscape ? 14.5 : 16, weight: .bold, scale: fontScale))
                            .foregroundStyle(palette.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.78)
                            .layoutPriority(2)

                        Text(node.kindShort)
                            .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale))
                            .foregroundStyle(graphAccent)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(Capsule().fill(graphTint))
                            .overlay(
                                Capsule()
                                    .strokeBorder(
                                        graphKind.faceColor.opacity(effectiveDark ? 0.35 : 0.22),
                                        lineWidth: 0.6
                                    )
                            )
                            .layoutPriority(1)
                    }

                    if slimLandscape {
                        Text(summaryText)
                            .font(EditorialFonts.scaledCaption(fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    } else {
                        Text(summaryText)
                            .font(EditorialFonts.scaledFootnote(fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .multilineTextAlignment(.leading)
                            .lineSpacing(2)
                            .lineLimit(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Button {
                    onOpenDetailSheet()
                } label: {
                    HStack(spacing: 4) {
                        Text("看详情")
                            .font(
                                EditorialFonts.scaled(
                                    13,
                                    weight: EditorialFonts.weight(for: legibilityWeight, regular: .bold, bold: .bold),
                                    scale: fontScale
                                )
                            )
                            .lineLimit(1)

                        Image(systemName: "chevron.up")
                            .font(.system(size: 10, weight: .bold))
                            .rotationEffect(.degrees(isSheetOpen ? 180 : 0))
                            .animation(
                                EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion),
                                value: isSheetOpen
                            )
                            .accessibilityHidden(true)
                    }
                }
                .buttonStyle(
                    DuolingoTactileButtonStyle(
                        kind: .graph,
                        cornerRadius: 12,
                        lipHeight: 3,
                        compact: true
                    )
                )
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityLabel("查看 \(node.id) 的定律与定义详情")
                .accessibilityHint("打开详情抽屉，查看超类关系、最小完整定义、代数定律与经典实例")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, slimLandscape ? 5 : 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .craftTactileCard(
                palette: palette,
                cornerRadius: StudioRadius.md,
                bevelColor: bevelTint
            )
            .accessibilityElement(children: .contain)
        }
    }
}

// MARK: - Compact iPhone Curated Today Nodes View & Fullscreen Canvas Top Pill

/// Clean floating pill (`34pt` slim or `38pt` regular, `>= 44pt` hit target) for compact fullscreen
/// graph navigation (`"返回节点列表"` / `"返回列表"` / `"Typed Holes"`).
struct TypeclassCompactCanvasTopPill: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.legibilityWeight) private var legibilityWeight

    let title: String
    let systemImage: String
    let isAccent: Bool
    let slim: Bool
    let accessibilityIdentifier: String
    let action: () -> Void

    init(
        title: String,
        systemImage: String,
        isAccent: Bool = false,
        slim: Bool = false,
        accessibilityIdentifier: String,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.isAccent = isAccent
        self.slim = slim
        self.accessibilityIdentifier = accessibilityIdentifier
        self.action = action
    }

    var body: some View {
        let effectiveDark = palette.isDark || (palette.isAdaptive && colorScheme == .dark)
        let graphKind = DuolingoTactileIconKind.graph
        let graphAccent = graphKind.foregroundAccent(isDark: effectiveDark)
        let bevelTint = effectiveDark
            ? Color(red: 0.145, green: 0.165, blue: 0.285)
            : Color(red: 0.855, green: 0.835, blue: 0.935)
        let pillHeight: CGFloat = slim ? 34 : 38

        Button {
            StudioHaptics.selection()
            action()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: systemImage)
                    .font(.system(size: slim ? 11.5 : 12.5, weight: .bold))
                    .accessibilityHidden(true)

                Text(title)
                    .font(
                        EditorialFonts.scaled(
                            slim ? 12.5 : 13,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        )
                    )
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .foregroundStyle(isAccent ? graphAccent : palette.ink)
            .padding(.horizontal, slim ? 11 : 13)
            .frame(minHeight: pillHeight)
            .craftTactileCard(
                palette: palette,
                cornerRadius: 12,
                bevelColor: bevelTint
            )
            .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.96, pressedOpacity: 0.86))
        .accessibilityIdentifier(accessibilityIdentifier)
    }
}

/// Layer 1 Compact「今日地图」(Plan §2.2):
/// - Section A: 「今日相关类型类」(3–4 nodes) with single-primary progress state visual,
///   tap to open Specimen Sheet, and crisp `"在簇中查看"` action opening Layer 2 on `node.cluster`.
/// - Section B: 「效应脊柱（Functor → Monad）」card + all 5 algebraic cluster cards with
///   node counts and compact progress dots opening Layer 2 cluster/spine canvases.
/// - Quick switch to `Typed Holes` preserved.
struct TypeclassCompactCuratedNodesView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    let dataset: TypeclassGraphDataset
    let nodeProgressStates: [String: TypeclassNodeProgressState]
    let onSelectNodeAndOpenSheet: (String) -> Void
    let onOpenClusterCanvas: (String, String?) -> Void
    let onOpenSpineCanvas: () -> Void
    let onSwitchToTypedHoles: () -> Void

    init(
        dataset: TypeclassGraphDataset,
        nodeProgressStates: [String: TypeclassNodeProgressState],
        onSelectNodeAndOpenSheet: @escaping (String) -> Void,
        onOpenClusterCanvas: @escaping (String, String?) -> Void,
        onOpenSpineCanvas: @escaping () -> Void,
        onSwitchToTypedHoles: @escaping () -> Void
    ) {
        self.dataset = dataset
        self.nodeProgressStates = nodeProgressStates
        self.onSelectNodeAndOpenSheet = onSelectNodeAndOpenSheet
        self.onOpenClusterCanvas = onOpenClusterCanvas
        self.onOpenSpineCanvas = onOpenSpineCanvas
        self.onSwitchToTypedHoles = onSwitchToTypedHoles
    }

    private var activeChapter: Chapter? {
        repository.chapter(id: store.activeChapterId)
    }

    private var curatedResult: (nodes: [TypeclassNode], matchedActiveChapter: Bool) {
        TypeclassProgressResolver.todayCuratedNodes(
            dataset: dataset,
            repository: repository,
            activeChapterId: store.activeChapterId
        )
    }

    private func categoryBadgeTitle(for node: TypeclassNode) -> String {
        if let cluster = repository.typeclassCluster(id: node.cluster) {
            return TypeclassClusterChipLabel.compactTitle(for: cluster)
        }
        return "核心"
    }

    private func keySignaturePreview(for node: TypeclassNode) -> String {
        if let primary = GeckoTypeSignatureParser.extractPrimaryMethod(for: node) {
            return "\(primary.methodName) :: \(primary.typeSignature)"
        }
        let minimalLine = node.minimalDefinition
            .split(separator: "\n", omittingEmptySubsequences: true)
            .first
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
        if !minimalLine.isEmpty {
            return minimalLine
        }
        return node.coreSignature
            .split(separator: "\n", omittingEmptySubsequences: true)
            .first
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) } ?? node.kind
    }

    private func learnedCount(for nodeIds: [String]) -> Int {
        nodeIds.reduce(0) { acc, id in
            let state = nodeProgressStates[id] ?? .notStarted
            return acc + ((state == .holeSolved || state == .chapterRead) ? 1 : 0)
        }
    }

    var body: some View {
        let effectiveDark = palette.isDark || (palette.isAdaptive && colorScheme == .dark)
        let isCompactLandscape = verticalSizeClass == .compact
        let graphKind = DuolingoTactileIconKind.graph
        let graphAccent = graphKind.foregroundAccent(isDark: effectiveDark)
        let graphTint = graphKind.tintFill(isDark: effectiveDark)
        let bevelTint = effectiveDark
            ? Color(red: 0.145, green: 0.165, blue: 0.285)
            : Color(red: 0.855, green: 0.835, blue: 0.935)
        let curated = curatedResult
        let spineNodeIds = repository.effectSpineNodeIds()

        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: isCompactLandscape ? 14 : 18) {
                    // Section A — 今日相关类型类 (3–4 nodes)
                    VStack(alignment: .leading, spacing: isCompactLandscape ? 9 : 12) {
                        HStack(alignment: .center, spacing: 10) {
                            DuolingoTactileIconView(
                                kind: .graph,
                                isActive: true,
                                isDark: effectiveDark,
                                size: isCompactLandscape ? 28 : 32
                            )

                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text("今天要认识的几位类型类好朋友")
                                        .font(
                                            EditorialFonts.scaled(
                                                isCompactLandscape ? 15.5 : 17.5,
                                                weight: EditorialFonts.weight(for: legibilityWeight, regular: .bold, bold: .bold),
                                                scale: fontScale
                                            )
                                        )
                                        .foregroundStyle(palette.ink)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.82)

                                    Text("\(curated.nodes.count) 位")
                                        .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
                                        .foregroundStyle(graphAccent)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill(graphTint))
                                        .fixedSize()
                                }

                                Text(curatedHeaderSubtitle(matchedActiveChapter: curated.matchedActiveChapter))
                                    .font(EditorialFonts.scaledCaption(fontScale))
                                    .foregroundStyle(palette.secondaryInk)
                                    .lineLimit(1)
                            }

                            Spacer(minLength: 0)
                        }
                        .padding(.top, isCompactLandscape ? 2 : 4)

                        VStack(spacing: isCompactLandscape ? 9 : 12) {
                            ForEach(curated.nodes) { node in
                                curatedNodeCard(
                                    node: node,
                                    progressState: nodeProgressStates[node.id] ?? .notStarted,
                                    effectiveDark: effectiveDark,
                                    graphKind: graphKind,
                                    graphAccent: graphAccent,
                                    graphTint: graphTint,
                                    bevelTint: bevelTint
                                )
                            }
                        }
                    }

                    // Section B — 效应脊柱 & 五大代数簇入口
                    VStack(alignment: .leading, spacing: isCompactLandscape ? 9 : 11) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text("效应脊柱与五大家族")
                                .font(
                                    EditorialFonts.scaled(
                                        isCompactLandscape ? 15 : 16.5,
                                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .bold, bold: .bold),
                                        scale: fontScale
                                    )
                                )
                                .foregroundStyle(palette.ink)

                            Spacer(minLength: 4)

                            Text("共 \(dataset.nodes.count) 位")
                                .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale).monospacedDigit())
                                .foregroundStyle(palette.mutedInk)
                        }

                        // Highlighted Effect Spine entry card
                        spineEntryCard(
                            spineNodeIds: spineNodeIds,
                            effectiveDark: effectiveDark,
                            graphKind: graphKind,
                            graphAccent: graphAccent,
                            graphTint: graphTint,
                            bevelTint: bevelTint
                        )

                        // All 5 Cluster Cards with node counts and compact progress dots
                        VStack(spacing: isCompactLandscape ? 8 : 10) {
                            ForEach(dataset.clusters) { cluster in
                                let clusterNodes = dataset.nodes.filter { $0.cluster == cluster.id }
                                if !clusterNodes.isEmpty {
                                    clusterEntryCard(
                                        cluster: cluster,
                                        nodeIds: clusterNodes.map(\.id),
                                        effectiveDark: effectiveDark,
                                        bevelTint: bevelTint
                                    )
                                }
                            }
                        }
                    }

                    // Secondary quick path to Typed Holes
                    Button {
                        StudioHaptics.selection()
                        onSwitchToTypedHoles()
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "questionmark.square.dashed")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(graphAccent)
                                .frame(width: 28, height: 28)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(graphTint)
                                )
                                .accessibilityHidden(true)

                            VStack(alignment: .leading, spacing: 1) {
                                Text("去玩 Typed Holes 类型侦探")
                                    .font(EditorialFonts.scaled(13.5, weight: .semibold, scale: fontScale))
                                    .foregroundStyle(palette.ink)
                                    .lineLimit(1)

                                Text("顺着类型线索填拼图，共 \(dataset.typedHoles.count) 道破案题")
                                    .font(EditorialFonts.scaledCaption(fontScale))
                                    .foregroundStyle(palette.mutedInk)
                                    .lineLimit(1)
                            }

                            Spacer(minLength: 4)

                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(palette.mutedInk)
                                .accessibilityHidden(true)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                                .fill(effectiveDark ? palette.elevatedSurface : palette.linen.opacity(0.75))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                                .strokeBorder(palette.hairline, lineWidth: 0.75)
                        )
                    }
                    .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.985, pressedOpacity: 0.88))
                    .accessibilityIdentifier("typeclass_curated_switch_holes")
                }
                .padding(.horizontal, 16)
                .padding(.top, isCompactLandscape ? 10 : 14)
                .padding(.bottom, 18)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Pinned bottom single primary CTA cleanly above the Tab Bar
            VStack(spacing: 0) {
                HairlineDivider()

                Button {
                    StudioHaptics.impact()
                    onOpenSpineCanvas()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "point.3.connected.trianglepath.dotted")
                            .font(.system(size: 14, weight: .bold))
                            .accessibilityHidden(true)

                        Text("进效应脊柱画布逛逛")
                            .font(
                                EditorialFonts.scaled(
                                    15,
                                    weight: EditorialFonts.weight(for: legibilityWeight, regular: .bold, bold: .bold),
                                    scale: fontScale
                                )
                            )
                            .lineLimit(1)

                        Text("(\(spineNodeIds.count))")
                            .font(EditorialFonts.scaledCode(12.5, weight: .semibold, scale: fontScale).monospacedDigit())
                            .opacity(0.88)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(
                    DuolingoTactileButtonStyle(
                        kind: .graph,
                        cornerRadius: 14,
                        lipHeight: 3,
                        compact: isCompactLandscape
                    )
                )
                .padding(.horizontal, 16)
                .padding(.top, isCompactLandscape ? 6 : 10)
                .padding(.bottom, isCompactLandscape ? 6 : 12)
                .accessibilityIdentifier("typeclass_enter_fullscreen_graph_cta")
                .accessibilityLabel("打开效应脊柱图谱，从 Functor 到 Monad 完整浏览")
            }
            .background(palette.canvas)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.canvas)
    }

    private func curatedHeaderSubtitle(matchedActiveChapter: Bool) -> String {
        if matchedActiveChapter, let chapter = activeChapter {
            return "配合第 \(chapter.formattedNumber) 章《\(chapter.title)》· 点一张卡片，进画布看它们的亲戚关系"
        }
        if let chapter = activeChapter {
            return "衔接第 \(chapter.formattedNumber) 章 · 点一张卡片，进画布看它们的亲戚关系"
        }
        return "点一张卡片，进画布看它们的亲戚关系"
    }

    @ViewBuilder
    private func curatedNodeCard(
        node: TypeclassNode,
        progressState: TypeclassNodeProgressState,
        effectiveDark: Bool,
        graphKind: DuolingoTactileIconKind,
        graphAccent: Color,
        graphTint: Color,
        bevelTint: Color
    ) -> some View {
        let isSelected = (store.selectedTypeclassId == node.id)
        let summary = TypeclassFloatingSpecimenCardHost.conciseSpecimenSummary(for: node)
        let signaturePreview = keySignaturePreview(for: node)
        let categoryTitle = categoryBadgeTitle(for: node)

        VStack(alignment: .leading, spacing: 8) {
            Button {
                StudioHaptics.tap()
                onSelectNodeAndOpenSheet(node.id)
            } label: {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .center, spacing: 7) {
                        Capsule()
                            .fill(progressState == .todayRelevant ? palette.accent : graphKind.faceColor)
                            .frame(width: 3.5, height: 16)
                            .accessibilityHidden(true)

                        Text(node.id)
                            .font(EditorialFonts.scaledCode(16.5, weight: .bold, scale: fontScale))
                            .foregroundStyle(palette.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.82)

                        Text(categoryTitle)
                            .font(EditorialFonts.scaled(11, weight: .semibold, scale: fontScale))
                            .foregroundStyle(graphAccent)
                            .lineLimit(1)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(Capsule().fill(graphTint))
                            .overlay(
                                Capsule()
                                    .strokeBorder(
                                        graphKind.faceColor.opacity(effectiveDark ? 0.35 : 0.22),
                                        lineWidth: 0.6
                                    )
                            )

                        Spacer(minLength: 4)

                        TypeclassProgressStatusPill(state: progressState, showNotStarted: false)
                    }

                    Text(summary)
                        .font(EditorialFonts.scaledFootnote(fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Text(signaturePreview)
                        .font(EditorialFonts.scaledCode(12, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.codeInk)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                .fill(palette.codeWell)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                .strokeBorder(palette.hairline, lineWidth: 0.5)
                        )
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.99, pressedOpacity: 0.92))
            .accessibilityIdentifier("typeclass_curated_node_\(node.id)")
            .accessibilityLabel("\(node.id)，\(categoryTitle)，\(progressState.accessibilityLabel)，\(summary)")
            .accessibilityHint("轻点查看 \(node.id) 的定律与定义详情")

            HStack(spacing: 8) {
                Text(node.kindShort)
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
                    .lineLimit(1)

                Spacer(minLength: 4)

                Button {
                    StudioHaptics.selection()
                    onOpenClusterCanvas(node.cluster, node.id)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "point.3.connected.trianglepath.dotted")
                            .font(.system(size: 11, weight: .semibold))
                            .accessibilityHidden(true)

                        Text("进画布看关系")
                            .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
                            .lineLimit(1)
                    }
                    .foregroundStyle(palette.accent)
                    .padding(.horizontal, 10)
                    .frame(minHeight: 32)
                    .background(Capsule().fill(palette.accentTint))
                    .overlay(Capsule().strokeBorder(palette.accent.opacity(0.28), lineWidth: 0.6))
                    .frame(minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.95, pressedOpacity: 0.84))
                .accessibilityIdentifier("typeclass_view_in_cluster_\(node.id)")
                .accessibilityLabel("在\(categoryTitle)簇画布中查看 \(node.id)")
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .craftTactileCard(
            palette: palette,
            cornerRadius: StudioRadius.md,
            bevelColor: isSelected ? graphKind.lipColor.opacity(effectiveDark ? 0.55 : 0.36) : bevelTint
        )
        .overlay {
            if progressState == .todayRelevant {
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .strokeBorder(palette.accent.opacity(effectiveDark ? 0.85 : 0.75), lineWidth: 1.75)
                    .allowsHitTesting(false)
            }
        }
    }

    @ViewBuilder
    private func spineEntryCard(
        spineNodeIds: [String],
        effectiveDark: Bool,
        graphKind: DuolingoTactileIconKind,
        graphAccent: Color,
        graphTint: Color,
        bevelTint: Color
    ) -> some View {
        let learned = learnedCount(for: spineNodeIds)

        Button {
            StudioHaptics.selection()
            onOpenSpineCanvas()
        } label: {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 7) {
                        Text("效应脊柱")
                            .font(
                                EditorialFonts.scaled(
                                    15,
                                    weight: EditorialFonts.weight(for: legibilityWeight, regular: .bold, bold: .bold),
                                    scale: fontScale
                                )
                            )
                            .foregroundStyle(palette.ink)

                        Text("Functor → Monad")
                            .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale))
                            .foregroundStyle(palette.accent)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(palette.accentTint))
                    }

                    Text("最常打交道的主干亲戚链：Functor → Applicative → Monad 等 \(spineNodeIds.count) 位")
                        .font(EditorialFonts.scaledCaption(fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .lineLimit(2)

                    HStack(spacing: 8) {
                        TypeclassClusterProgressDots(
                            nodeIds: spineNodeIds,
                            nodeProgressStates: nodeProgressStates
                        )

                        if learned > 0 {
                            Text("已学 \(learned)/\(spineNodeIds.count)")
                                .font(EditorialFonts.scaledCode(10.5, weight: .medium, scale: fontScale).monospacedDigit())
                                .foregroundStyle(palette.jade)
                        }
                    }
                    .padding(.top, 2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(graphAccent)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
            .craftTactileCard(
                palette: palette,
                cornerRadius: StudioRadius.md,
                bevelColor: bevelTint
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .strokeBorder(graphKind.faceColor.opacity(effectiveDark ? 0.42 : 0.28), lineWidth: 1.0)
                    .allowsHitTesting(false)
            )
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.985, pressedOpacity: 0.90))
        .accessibilityIdentifier("typeclass_today_map_spine_card")
        .accessibilityLabel("效应脊柱画布，Functor 到 Monad 共 \(spineNodeIds.count) 个节点，已学 \(learned) 个")
    }

    @ViewBuilder
    private func clusterEntryCard(
        cluster: TypeclassCluster,
        nodeIds: [String],
        effectiveDark: Bool,
        bevelTint: Color
    ) -> some View {
        let learned = learnedCount(for: nodeIds)
        let hasToday = nodeIds.contains { nodeProgressStates[$0] == .todayRelevant }

        Button {
            StudioHaptics.selection()
            onOpenClusterCanvas(cluster.id, nil)
        } label: {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .center, spacing: 6) {
                        Text(cluster.labelZh)
                            .font(
                                EditorialFonts.scaled(
                                    14.5,
                                    weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                    scale: fontScale
                                )
                            )
                            .foregroundStyle(palette.ink)
                            .lineLimit(1)

                        Text("\(nodeIds.count) 节点")
                            .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale).monospacedDigit())
                            .foregroundStyle(palette.mutedInk)

                        if hasToday {
                            Text("今日")
                                .font(EditorialFonts.scaled(10.5, weight: .semibold, scale: fontScale))
                                .foregroundStyle(palette.accent)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(palette.accentTint))
                        }
                    }

                    HStack(spacing: 8) {
                        TypeclassClusterProgressDots(
                            nodeIds: nodeIds,
                            nodeProgressStates: nodeProgressStates
                        )

                        if learned > 0 {
                            Text("已学 \(learned)/\(nodeIds.count)")
                                .font(EditorialFonts.scaledCode(10.5, weight: .medium, scale: fontScale).monospacedDigit())
                                .foregroundStyle(palette.jade)
                        } else {
                            Text(cluster.labelEn)
                                .font(EditorialFonts.scaledCode(10.5, weight: .regular, scale: fontScale))
                                .foregroundStyle(palette.mutedInk)
                                .lineLimit(1)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.mutedInk)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
            .craftTactileCard(
                palette: palette,
                cornerRadius: StudioRadius.md,
                bevelColor: bevelTint
            )
            .overlay {
                if hasToday {
                    RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                        .strokeBorder(palette.accent.opacity(effectiveDark ? 0.52 : 0.36), lineWidth: 1.0)
                        .allowsHitTesting(false)
                }
            }
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.985, pressedOpacity: 0.90))
        .accessibilityIdentifier("typeclass_today_map_cluster_\(cluster.id)")
        .accessibilityLabel("\(cluster.labelZh)，共 \(nodeIds.count) 个类型类，已学 \(learned) 个\(hasToday ? "，含今日相关" : "")")
    }
}

// MARK: - Native Spatial Detent Monograph Sheet (`TypeclassSpecimenSheetView`)

struct TypeclassSpecimenSheetView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.dismiss) private var dismiss

    let node: TypeclassNode?
    let dataset: TypeclassGraphDataset
    let repository: CurriculumRepository
    let orderedAncestors: [String]
    let activeDescendantsCount: Int
    let progressState: TypeclassNodeProgressState
    let dueFlashcardCount: Int
    let isCompactLayout: Bool
    let onSelectRelatedNode: (String) -> Void
    let onSelectCrossClusterNode: (TypeclassNode) -> Void
    let onViewInCluster: (TypeclassNode) -> Void
    let onOpenChapter: (Int) -> Void
    let onOpenHackage: (String) -> Void
    let onOpenPattern: (String) -> Void
    let onOpenTypedHole: (String) -> Void
    let onStartChapterReview: (Int) -> Void

    @State private var relatedHoles: [TypedHoleChallenge] = []
    @State private var relatedPatterns: [FPPatternItem] = []

    init(
        node: TypeclassNode?,
        dataset: TypeclassGraphDataset,
        repository: CurriculumRepository,
        orderedAncestors: [String],
        activeDescendantsCount: Int,
        progressState: TypeclassNodeProgressState = .notStarted,
        dueFlashcardCount: Int = 0,
        isCompactLayout: Bool = false,
        onSelectRelatedNode: @escaping (String) -> Void,
        onSelectCrossClusterNode: @escaping (TypeclassNode) -> Void,
        onViewInCluster: @escaping (TypeclassNode) -> Void,
        onOpenChapter: @escaping (Int) -> Void,
        onOpenHackage: @escaping (String) -> Void,
        onOpenPattern: @escaping (String) -> Void,
        onOpenTypedHole: @escaping (String) -> Void,
        onStartChapterReview: @escaping (Int) -> Void
    ) {
        self.node = node
        self.dataset = dataset
        self.repository = repository
        self.orderedAncestors = orderedAncestors
        self.activeDescendantsCount = activeDescendantsCount
        self.progressState = progressState
        self.dueFlashcardCount = dueFlashcardCount
        self.isCompactLayout = isCompactLayout
        self.onSelectRelatedNode = onSelectRelatedNode
        self.onSelectCrossClusterNode = onSelectCrossClusterNode
        self.onViewInCluster = onViewInCluster
        self.onOpenChapter = onOpenChapter
        self.onOpenHackage = onOpenHackage
        self.onOpenPattern = onOpenPattern
        self.onOpenTypedHole = onOpenTypedHole
        self.onStartChapterReview = onStartChapterReview
    }



    var body: some View {
        Group {
            if let node {
                let hasExtendedDescendants = activeDescendantsCount > node.subclasses.count
                let baseLabelWidth: CGFloat = hasExtendedDescendants ? 58 : 36
                let lineageLabelWidth: CGFloat = ceil(baseLabelWidth * fontScale.scaleMultiplier)

                ScrollViewReader { scrollProxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 20) {
                            Color.clear
                                .frame(height: 0)
                                .id("specimen-top")

                            // 1. Magazine-Grade Monograph Header (Monochrome Neutral + Signature Indigo Anchor)
                            specimenHeaderSection(node: node)

                            HairlineDivider()

                            // 2. GeckoGraph Visual Polymorphism Blueprint & Core Class Definition (Above the Fold)
                            specimenBlueprintAndCoreSection(node: node)

                            // 3. Interactive Wrapping Lineage Matrix & Cross-Cluster Conceptual Jumps
                            specimenLineageMatrixSection(
                                node: node,
                                hasExtendedDescendants: hasExtendedDescendants,
                                lineageLabelWidth: lineageLabelWidth
                            )

                            specimenCrossClusterSection(node: node)

                            if !node.minimalDefinition.isEmpty {
                                monographCodePlate(
                                    title: "最少要写什么（最小完整定义）",
                                    code: node.minimalDefinition,
                                    accentColor: palette.accent
                                )
                            }

                            // 4. Algebraic Laws (Clean Hairline-Ruled Editorial Rhythm)
                            if !node.laws.isEmpty {
                                HairlineDivider()
                                specimenAlgebraicLawsSection(laws: node.laws)
                            }

                            // 5. Canonical Container Instance Matrix (Wave 27 Restrained Tabular Plate)
                            if !node.instances.isEmpty {
                                HairlineDivider()
                                specimenContainerInstancesSection(instances: node.instances)
                            }

                            HairlineDivider()

                            // 6. Cross-Module Deep Links (Chapters, Hackage, Typed Holes, FP Patterns)
                            specimenDeepLinksSection(node: node)
                        }
                        .frame(maxWidth: EditorialMetrics.proseFocusedWidth, alignment: .leading)
                        .padding(.horizontal, 24)
                        .padding(.top, 14)
                        .padding(.bottom, 32)
                        .frame(maxWidth: .infinity, alignment: .center)
                    }
                    .onChange(of: node.id) { _, _ in
                        var tx = Transaction()
                        tx.disablesAnimations = true
                        withTransaction(tx) {
                            scrollProxy.scrollTo("specimen-top", anchor: .top)
                        }
                    }
                }
            } else {
                ContentUnavailableView(
                    "点画布里任意一位类型类好友",
                    systemImage: "point.3.connected.trianglepath.dotted",
                    description: Text("立刻查看它的亲戚关系、最小定义、代数定律和日常例子～")
                )
            }
        }
        .background(palette.folio.ignoresSafeArea())
        .task(id: node?.id) {
            if let node {
                relatedHoles = repository.typedHoles(relatedToTypeclass: node.id)
                relatedPatterns = matchingPatterns(for: node)
            } else {
                relatedHoles = []
                relatedPatterns = []
            }
        }
    }

    private func specimenHeaderSection(node: TypeclassNode) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .center, spacing: 10) {
                Capsule()
                    .fill(palette.accent)
                    .frame(width: 22, height: 3)
                    .accessibilityHidden(true)

                HStack(spacing: 6) {
                    if let cluster = repository.typeclassCluster(id: node.cluster) {
                        Text(cluster.labelZh)
                            .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                            .foregroundStyle(palette.secondaryInk)
                    }

                    Text("·")
                        .foregroundStyle(palette.mutedInk)
                        .accessibilityHidden(true)

                    Text(node.module)
                        .font(EditorialFonts.scaledCodeCaption(fontScale))
                        .foregroundStyle(palette.mutedInk)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(palette.secondaryInk)
                        .frame(width: 32, height: 32)
                        .background(palette.linen, in: Circle())
                        .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
                        .contentShape(Circle())
                }
                .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.955, pressedOpacity: 0.80))
                .hoverEffect(.highlight)
                .accessibilityLabel("关闭类型类详情")
            }

            HStack(alignment: .center, spacing: 10) {
                Text(node.id)
                    .font(EditorialFonts.scaledCode(28, weight: .bold, scale: fontScale))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                TypeclassProgressStatusPill(state: progressState, showNotStarted: true)

                Spacer(minLength: 4)
            }

            HStack(alignment: .center, spacing: 8) {
                Text(node.kind)
                    .font(EditorialFonts.scaledCodeCaption(fontScale))
                    .foregroundStyle(palette.mutedInk)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 4)

                Button {
                    StudioHaptics.selection()
                    onViewInCluster(node)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "point.3.connected.trianglepath.dotted")
                            .font(.system(size: 11, weight: .semibold))
                            .accessibilityHidden(true)

                        Text(isCompactLayout ? "进画布看它" : "在图谱定位")
                            .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
                            .lineLimit(1)
                    }
                    .foregroundStyle(palette.accent)
                    .padding(.horizontal, 10)
                    .frame(minHeight: 32)
                    .background(Capsule().fill(palette.accentTint))
                    .overlay(Capsule().strokeBorder(palette.accent.opacity(0.28), lineWidth: 0.6))
                    .frame(minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.955, pressedOpacity: 0.84))
                .accessibilityIdentifier("typeclass_sheet_view_in_cluster_\(node.id)")
                .accessibilityLabel(isCompactLayout ? "在所属簇画布中查看 \(node.id)" : "在图谱中定位 \(node.id)")
            }

            EditorialInlineText(
                node.intuition,
                font: EditorialFonts.scaledBody(fontScale),
                color: palette.secondaryInk,
                codePointSize: 14,
                lineSpacing: 5.5 * fontScale.scaleMultiplier
            )
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func specimenBlueprintAndCoreSection(node: TypeclassNode) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if let primaryMethod = GeckoTypeSignatureParser.extractPrimaryMethod(for: node) {
                GeckoTypeSignatureDiagram(
                    title: "类型结构图谱",
                    methodName: primaryMethod.methodName,
                    signature: primaryMethod.typeSignature,
                    holeState: .none,
                    candidateComparison: nil,
                    contextBlueprint: nil,
                    surfaceStyle: .sheet
                )
            }

            if !node.coreSignature.isEmpty {
                monographCodePlate(
                    title: "核心类定义",
                    code: node.coreSignature,
                    accentColor: palette.structuralRule
                )
            }
        }
    }

    @ViewBuilder
    private func specimenLineageMatrixSection(
        node: TypeclassNode,
        hasExtendedDescendants: Bool,
        lineageLabelWidth: CGFloat
    ) -> some View {
        if !orderedAncestors.isEmpty || !node.subclasses.isEmpty || !(node.companions?.isEmpty ?? true) {
            VStack(alignment: .leading, spacing: 11) {
                Text("它的亲戚关系")
                    .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.ink)

                VStack(alignment: .leading, spacing: 8) {
                    if !orderedAncestors.isEmpty {
                        lineageChipRow(
                            title: "超类",
                            ids: orderedAncestors,
                            tone: .accent,
                            labelWidth: lineageLabelWidth
                        )
                    }
                    if !node.subclasses.isEmpty {
                        lineageChipRow(
                            title: hasExtendedDescendants ? "直属子类" : "子类",
                            ids: node.subclasses,
                            tone: .verified,
                            labelWidth: lineageLabelWidth
                        )
                    }
                    if let companions = node.companions, !companions.isEmpty {
                        lineageChipRow(
                            title: "关联",
                            ids: companions,
                            tone: .neutral,
                            labelWidth: lineageLabelWidth
                        )
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.canvas, in: RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: 0.5)
            )
            .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        }
    }

    @ViewBuilder
    private func specimenCrossClusterSection(node: TypeclassNode) -> some View {
        let crossEdges = repository.crossClusterConceptualEdges(for: node.id)
        if !crossEdges.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("隔壁家族的好友")
                        .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                        .foregroundStyle(palette.ink)

                    Text("\(crossEdges.count)")
                        .font(EditorialFonts.scaledCode(11.5, scale: fontScale).monospacedDigit())
                        .foregroundStyle(palette.mutedInk)

                    Spacer(minLength: 4)

                    Text(isCompactLayout ? "点一下飞去隔壁簇" : "点一下定位过去")
                        .font(EditorialFonts.scaledCaption(fontScale))
                        .foregroundStyle(palette.mutedInk)
                }

                TypeclassChipFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                    ForEach(Array(crossEdges.enumerated()), id: \.offset) { _, entry in
                        let neighbor = entry.neighbor
                        let clusterShort = repository.typeclassCluster(id: neighbor.cluster)
                            .map { TypeclassClusterChipLabel.compactTitle(for: $0) } ?? neighbor.cluster
                        let relationHint: String = {
                            if let label = entry.edge.label, !label.isEmpty {
                                return label
                            }
                            return entry.isOutgoing ? "→" : "←"
                        }()

                        Button {
                            StudioHaptics.selection()
                            onSelectCrossClusterNode(neighbor)
                        } label: {
                            HStack(spacing: 5) {
                                Text(relationHint)
                                    .font(EditorialFonts.scaledCode(10.5, weight: .medium, scale: fontScale))
                                    .foregroundStyle(palette.mutedInk)
                                    .lineLimit(1)

                                Text(neighbor.id)
                                    .font(
                                        EditorialFonts.scaledCode(
                                            12.5,
                                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                            scale: fontScale
                                        )
                                    )
                                    .foregroundStyle(palette.accent)
                                    .lineLimit(1)

                                Text("· \(clusterShort)")
                                    .font(EditorialFonts.scaled(11, weight: .medium, scale: fontScale))
                                    .foregroundStyle(palette.secondaryInk)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .frame(minHeight: 34)
                            .background(Capsule().fill(palette.linen))
                            .overlay(
                                Capsule()
                                    .strokeBorder(
                                        palette.isHighContrast ? palette.structuralRule : palette.hairline,
                                        lineWidth: palette.isHighContrast ? 1.0 : 0.65
                                    )
                            )
                            .frame(minHeight: EditorialMetrics.minTapTarget)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.955, pressedOpacity: 0.82))
                        .hoverEffect(.highlight)
                        .accessibilityIdentifier("typeclass_cross_cluster_jump_\(neighbor.id)")
                        .accessibilityLabel("跨簇关联 \(neighbor.id)，所属 \(clusterShort)，关系 \(relationHint)")
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.canvas, in: RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: 0.5)
            )
            .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        }
    }

    private func specimenAlgebraicLawsSection(laws: [TypeclassLaw]) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            sheetSectionHeader("必须遵守的铁律（代数定律）", count: laws.count)

            ForEach(Array(laws.enumerated()), id: \.element.id) { idx, law in
                VStack(alignment: .leading, spacing: 9) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(String(format: "%02d", idx + 1))
                            .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale).monospacedDigit())
                            .foregroundStyle(palette.mutedInk)

                        Text(law.name)
                            .font(EditorialFonts.scaledCardTitle(fontScale))
                            .foregroundStyle(palette.ink)
                    }

                    HStack(spacing: 0) {
                        Rectangle()
                            .fill(palette.accent.opacity(palette.isDark ? 0.55 : 0.45))
                            .frame(width: 2)
                            .accessibilityHidden(true)

                        Text(HaskellSyntaxHighlighter.highlight(law.equation))
                            .font(EditorialFonts.scaledCodeInline(fontScale))
                            .lineSpacing(4.5 * fontScale.scaleMultiplier)
                            .multilineTextAlignment(.leading)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .background(palette.codeWell)
                    .clipShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                            .strokeBorder(palette.hairline, lineWidth: 0.5)
                    )
                    .studioTopHighlight(cornerRadius: StudioRadius.sm, palette: palette)

                    EditorialInlineText(
                        law.explanation,
                        font: EditorialFonts.scaledCaption(fontScale),
                        color: palette.secondaryInk,
                        codePointSize: 13,
                        lineSpacing: 5 * fontScale.scaleMultiplier
                    )
                    .fixedSize(horizontal: false, vertical: true)
                }

                if idx < laws.count - 1 {
                    HairlineDivider()
                }
            }
        }
    }

    private func specimenContainerInstancesSection(instances: [TypeclassInstanceExample]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            sheetSectionHeader("常见好搭档（容器实例）", count: instances.count)

            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(instances.enumerated()), id: \.element.id) { idx, inst in
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(inst.container)
                                .font(
                                    EditorialFonts.scaledCode(
                                        12,
                                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                        scale: fontScale
                                    )
                                )
                                .foregroundStyle(palette.tintedSelectionInk)
                                .lineLimit(1)
                                .minimumScaleFactor(0.82)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3.5)
                                .background(
                                    palette.tintedSelectionFill,
                                    in: RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                        .strokeBorder(
                                            palette.tintedSelectionBorder,
                                            lineWidth: palette.isHighContrast ? 1.0 : 0.5
                                        )
                                )

                            Spacer(minLength: 4)
                        }

                        if !inst.note.isEmpty {
                            EditorialInlineText(
                                inst.note,
                                font: EditorialFonts.scaledCaption(fontScale),
                                color: palette.secondaryInk,
                                codePointSize: 12.5,
                                lineSpacing: 4.2 * fontScale.scaleMultiplier
                            )
                            .fixedSize(horizontal: false, vertical: true)
                        }

                        if !inst.snippet.isEmpty {
                            Text(HaskellSyntaxHighlighter.highlight(inst.snippet))
                                .font(EditorialFonts.scaledCodeCaption(fontScale))
                                .lineSpacing(4.0 * fontScale.scaleMultiplier)
                                .multilineTextAlignment(.leading)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    palette.codeWell,
                                    in: RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                        .strokeBorder(palette.hairline, lineWidth: 0.5)
                                )
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)

                    if idx < instances.count - 1 {
                        HairlineDivider()
                            .padding(.horizontal, 14)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.canvas, in: RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .strokeBorder(
                        palette.hairline,
                        lineWidth: palette.isHighContrast ? 1.0 : 0.5
                    )
            )
            .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        }
    }

    private func specimenDeepLinksSection(node: TypeclassNode) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            sheetSectionHeader("顺藤摸瓜继续学", count: nil)

            TypeclassChipFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                StudioCrossLinkPill(
                    destination: .chapter,
                    title: "第 \(node.chapterId) 章",
                    prominence: .primary,
                    reduceMotion: reduceMotion
                ) {
                    onOpenChapter(node.chapterId)
                }
                .accessibilityLabel("跳转至\(node.chapterLabel)")

                StudioCrossLinkPill(
                    destination: .hackage,
                    title: "Hackage",
                    prominence: .secondary,
                    reduceMotion: reduceMotion,
                    tint: palette.accent
                ) {
                    onOpenHackage(node.id)
                }
                .accessibilityLabel("在 Hackage 中检索 \(node.id)")

                if dueFlashcardCount > 0 && node.chapterId > 0 {
                    Button {
                        StudioHaptics.tap()
                        onStartChapterReview(node.chapterId)
                    } label: {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(palette.warn)
                                .frame(width: 6, height: 6)
                                .accessibilityHidden(true)

                            Text("抢救本章闪卡（\(dueFlashcardCount) 张到期）")
                                .font(
                                    EditorialFonts.scaled(
                                        12.5,
                                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                        scale: fontScale
                                    )
                                )
                                .foregroundStyle(palette.warn)
                                .lineLimit(1)

                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(palette.warn.opacity(0.85))
                                .accessibilityHidden(true)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .background(Capsule().fill(palette.warnTint))
                        .overlay(
                            Capsule()
                                .strokeBorder(
                                    palette.warn.opacity(palette.isHighContrast ? 0.65 : 0.30),
                                    lineWidth: palette.isHighContrast ? 1.15 : 0.7
                                )
                        )
                        .contentShape(Capsule())
                    }
                    .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.96, pressedOpacity: 0.84))
                    .hoverEffect(.highlight)
                    .accessibilityIdentifier("typeclass_sheet_review_chapter_\(node.chapterId)")
                    .accessibilityLabel("去复习第 \(node.chapterId) 章闪卡，共 \(dueFlashcardCount) 张到期")
                }

                if let firstHole = relatedHoles.first {
                    StudioCrossLinkPill(
                        destination: .typeclass,
                        title: firstHole.title,
                        prominence: .secondary,
                        reduceMotion: reduceMotion
                    ) {
                        onOpenTypedHole(firstHole.id)
                    }
                    .accessibilityLabel("前往 Typed Hole 推导题：\(firstHole.title)")
                }

                ForEach(relatedPatterns) { pattern in
                    StudioCrossLinkPill(
                        destination: .pattern,
                        title: pattern.title,
                        prominence: .secondary,
                        reduceMotion: reduceMotion
                    ) {
                        onOpenPattern(pattern.id)
                    }
                }
            }
        }
    }

    private func sheetSectionHeader(_ title: String, count: Int?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .font(EditorialFonts.scaledSubhead(fontScale))
                .foregroundStyle(palette.ink)
            if let count {
                Text("\(count)")
                    .font(EditorialFonts.scaledCode(12.5, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.mutedInk)
            }
            Spacer(minLength: 4)
        }
    }

    private func monographCodePlate(
        title: String,
        code: String,
        accentColor: Color
    ) -> some View {
        HStack(alignment: .top, spacing: 0) {
            Rectangle()
                .fill(accentColor)
                .frame(width: 2.5)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Text(title)
                        .font(
                            EditorialFonts.scaled(
                                13,
                                weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                scale: fontScale
                            )
                        )
                        .foregroundStyle(palette.secondaryInk)
                        .lineLimit(1)

                    Spacer(minLength: 8)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(palette.codeHeader.opacity(0.68))

                HairlineDivider()

                Text(HaskellSyntaxHighlighter.highlight(code))
                    .font(EditorialFonts.scaledCodeInline(fontScale))
                    .foregroundStyle(palette.codeInk)
                    .lineSpacing(4.5 * fontScale.scaleMultiplier)
                    .multilineTextAlignment(.leading)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 13)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .fill(palette.codeWell)
        )
        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        .draggable(code)
    }

    private func lineageChipRow(
        title: String,
        ids: [String],
        tone: EditorialBadgeTone,
        labelWidth: CGFloat
    ) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(title)
                .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale))
                .foregroundStyle(palette.mutedInk)
                .frame(width: labelWidth, alignment: .leading)
                .padding(.top, 6)

            TypeclassChipFlowLayout(horizontalSpacing: 7, verticalSpacing: 6) {
                ForEach(ids, id: \.self) { targetId in
                    Button {
                        onSelectRelatedNode(targetId)
                    } label: {
                        lineageChipPill(targetId, tone: tone)
                    }
                    .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.955, pressedOpacity: 0.80))
                    .hoverEffect(.highlight)
                    .accessibilityLabel("切换焦点至\(title)节点 \(targetId)")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func lineageChipPill(_ text: String, tone: EditorialBadgeTone) -> some View {
        let fg: Color = {
            switch tone {
            case .accent: return palette.accent
            case .verified: return palette.verified
            case .warn: return palette.warn
            case .fault: return palette.fault
            case .neutral: return palette.secondaryInk
            }
        }()
        let bg: Color = {
            switch tone {
            case .accent: return palette.accentTint
            case .verified: return palette.verifiedTint
            case .warn: return palette.warnTint
            case .fault: return palette.faultTint
            case .neutral: return palette.linen
            }
        }()

        return Text(text)
            .font(
                EditorialFonts.scaledCode(
                    12.5,
                    weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                    scale: fontScale
                )
            )
            .foregroundStyle(fg)
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .frame(minHeight: 32)
            .background(Capsule().fill(bg))
            .overlay(
                Capsule()
                    .strokeBorder(
                        palette.isHighContrast ? fg.opacity(0.6) : fg.opacity(0.22),
                        lineWidth: palette.isHighContrast ? 1.25 : 0.6
                    )
            )
            .contentShape(Capsule())
    }

    private func matchingPatterns(for node: TypeclassNode) -> [FPPatternItem] {
        let key = node.id.lowercased()
        let matches = repository.fpPatterns.filter { pattern in
            pattern.relatedChapterIds.contains(node.chapterId)
                || pattern.title.lowercased().contains(key)
                || pattern.summary.lowercased().contains(key)
                || pattern.enTitle.lowercased().contains(key)
        }
        return Array(matches.prefix(4))
    }
}

// MARK: - Lightweight Wrapping Flow Layout for Sheet Lineage & Pattern Chips

struct TypeclassChipFlowLayout: Layout {
    var horizontalSpacing: CGFloat = 6
    var verticalSpacing: CGFloat = 6

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var rowHeight: CGFloat = 0
        var measuredWidth: CGFloat = 0

        for subview in subviews {
            let constrainedProposal = ProposedViewSize(
                width: maxWidth.isFinite ? maxWidth : nil,
                height: nil
            )
            let rawSize = subview.sizeThatFits(constrainedProposal)
            let size = CGSize(
                width: maxWidth.isFinite ? min(rawSize.width, maxWidth) : rawSize.width,
                height: rawSize.height
            )
            if currentX > 0 && currentX + size.width > maxWidth {
                currentX = 0
                currentY += rowHeight + verticalSpacing
                rowHeight = 0
            }
            measuredWidth = max(measuredWidth, currentX + size.width)
            currentX += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }

        let totalHeight = rowHeight > 0 ? (currentY + rowHeight) : 0
        let finalWidth = proposal.width ?? measuredWidth
        return CGSize(width: finalWidth, height: totalHeight)
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        let maxWidth = bounds.width > 0 ? bounds.width : .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let constrainedProposal = ProposedViewSize(
                width: maxWidth.isFinite ? maxWidth : nil,
                height: nil
            )
            let rawSize = subview.sizeThatFits(constrainedProposal)
            let size = CGSize(
                width: maxWidth.isFinite ? min(rawSize.width, maxWidth) : rawSize.width,
                height: rawSize.height
            )
            if currentX > 0 && currentX + size.width > maxWidth {
                currentX = 0
                currentY += rowHeight + verticalSpacing
                rowHeight = 0
            }
            subview.place(
                at: CGPoint(x: bounds.minX + currentX, y: bounds.minY + currentY),
                anchor: .topLeading,
                proposal: ProposedViewSize(size)
            )
            currentX += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
