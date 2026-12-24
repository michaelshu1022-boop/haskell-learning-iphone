import SwiftUI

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
    let onSelectRelatedNode: (String) -> Void
    let onOpenChapter: (Int) -> Void
    let onOpenHackage: (String) -> Void
    let onOpenPattern: (String) -> Void
    let onOpenTypedHole: (String) -> Void

    init(
        dataset: TypeclassGraphDataset,
        onSelectRelatedNode: @escaping (String) -> Void,
        onOpenChapter: @escaping (Int) -> Void,
        onOpenHackage: @escaping (String) -> Void,
        onOpenPattern: @escaping (String) -> Void,
        onOpenTypedHole: @escaping (String) -> Void
    ) {
        self.dataset = dataset
        self.onSelectRelatedNode = onSelectRelatedNode
        self.onOpenChapter = onOpenChapter
        self.onOpenHackage = onOpenHackage
        self.onOpenPattern = onOpenPattern
        self.onOpenTypedHole = onOpenTypedHole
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

        TypeclassSpecimenSheetView(
            node: node,
            dataset: dataset,
            repository: repository,
            orderedAncestors: orderedAncestors,
            activeDescendantsCount: descendantsCount,
            onSelectRelatedNode: onSelectRelatedNode,
            onOpenChapter: onOpenChapter,
            onOpenHackage: onOpenHackage,
            onOpenPattern: onOpenPattern,
            onOpenTypedHole: onOpenTypedHole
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
        case "Eq": return "定义值之间的等价关系 · (==) 与 (/=)"
        case "Ord": return "在等价之上建立全序 · 排序与有序集合"
        case "Show": return "将值序列化为合法 Haskell 表达式"
        case "Semigroup": return "满足结合律的二元合并操作 (<>)"
        case "Monoid": return "带单位元 mempty 的可结合二元合并"
        case "Functor": return "不破坏结构，在上下文中映射纯函数"
        case "Applicative": return "将多元纯函数提升到独立上下文组合"
        case "Alternative": return "Applicative 维度上的 Monoid · (<|>)"
        case "Monad": return "支持“值依赖控制流”的顺序计算抽象"
        case "MonadFail": return "do 块可失败模式匹配的安全收尾协议"
        case "MonadPlus": return "兼具顺序依赖与选择/失败分支的抽象"
        case "MonadTrans": return "Monad 变换器的统一提升接口 · lift"
        case "MonadIO": return "将底层 IO 动作直接嵌入 Monad 栈"
        case "MonadReader": return "以约束声明只读环境依赖与局部覆写"
        case "MonadState": return "纯函数式可组合的状态读写接口"
        case "MonadWriter": return "沿计算流只追加累积 Monoid 日志"
        case "MonadError": return "把可预期业务错误显式编码进类型"
        case "Contravariant": return "预处理输入以适配消费者的逆变函子"
        case "Bifunctor": return "双类型参数的协变函子 · bimap"
        case "Foldable": return "可逐元素压扁为单一汇总值的容器"
        case "Traversable": return "保持形状并带效应遍历翻转上下文"
        case "Category": return "推广恒等态射 id 与复合 (.) 的抽象"
        case "Arrow": return "可分叉、可并行分轨的静态数据流管道"
        case "Profunctor": return "带逆变输入与协变输出的转换器抽象"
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
                        Text("定律与定义")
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
                    if slimLandscape {
                        let currentScale = CGFloat(camera.hud.zoomPercent) / 100.0
                        let delta = max(-0.2, 0.78 - currentScale)
                        if delta < -0.01 {
                            camera.zoomBy(delta)
                        }
                    } else {
                        camera.zoomBy(-0.2)
                    }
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
                        Text("详情")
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

/// Compact iPhone default view for the Typeclass studio (Evaluation §3):
/// Single-column Craft × Duolingo **「今日相关类型类」** list showing 3–4 curated nodes relevant to
/// today's active chapter (falling back smoothly to `Functor`, `Applicative`, `Monad`, `Foldable`),
/// with tap-to-open `TypeclassSpecimenSheetView` and a prominent bottom CTA into the fullscreen GPU graph.
struct TypeclassCompactCuratedNodesView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    let dataset: TypeclassGraphDataset
    let onSelectNodeAndOpenSheet: (String) -> Void
    let onEnterFullscreenGraph: () -> Void
    let onSwitchToTypedHoles: () -> Void

    init(
        dataset: TypeclassGraphDataset,
        onSelectNodeAndOpenSheet: @escaping (String) -> Void,
        onEnterFullscreenGraph: @escaping () -> Void,
        onSwitchToTypedHoles: @escaping () -> Void
    ) {
        self.dataset = dataset
        self.onSelectNodeAndOpenSheet = onSelectNodeAndOpenSheet
        self.onEnterFullscreenGraph = onEnterFullscreenGraph
        self.onSwitchToTypedHoles = onSwitchToTypedHoles
    }

    private var activeChapter: Chapter? {
        repository.chapter(id: store.activeChapterId)
    }

    private var curatedResult: (nodes: [TypeclassNode], matchedActiveChapter: Bool) {
        let allNodes = dataset.nodes
        guard !allNodes.isEmpty else { return ([], false) }

        let canonicalPriority = ["Functor", "Applicative", "Monad", "Foldable"]
        let activeChapterId = store.activeChapterId
        let directMatches = allNodes.filter { $0.chapterId == activeChapterId }

        var chosen: [TypeclassNode] = []
        var seen: Set<String> = []

        func appendNode(_ node: TypeclassNode) {
            guard chosen.count < 4, seen.insert(node.id).inserted else { return }
            chosen.append(node)
        }

        if !directMatches.isEmpty {
            // Prioritize canonical spine nodes first if a chapter maps to many typeclasses (e.g. Ch. 11)
            let directIds = Set(directMatches.map(\.id))
            for priorityId in canonicalPriority where directIds.contains(priorityId) {
                if let match = directMatches.first(where: { $0.id == priorityId }) {
                    appendNode(match)
                }
            }
            for node in directMatches {
                appendNode(node)
            }

            // If chapter only defines 1-2 nodes (e.g. Ch. 6 Category or Ch. 14 Comonad), include immediate lineage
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
        } else if let selectedId = store.selectedTypeclassId,
                  !canonicalPriority.contains(selectedId),
                  let selectedNode = repository.typeclassNode(id: selectedId) {
            appendNode(selectedNode)
        }

        // Smooth fallback to Functor / Applicative / Monad / Foldable
        if chosen.count < 3 {
            for fallbackId in canonicalPriority {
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

    private func categoryBadgeTitle(for node: TypeclassNode) -> String {
        switch node.cluster {
        case "value-algebra": return "代数"
        case "container-effect": return "效应脊柱"
        case "mtl-effects": return "MTL"
        case "traversal-dual": return "遍历/对偶"
        case "generalised-morphism": return "范畴/态射"
        default:
            return repository.typeclassCluster(id: node.cluster)?.labelZh ?? "核心"
        }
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

        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: isCompactLandscape ? 12 : 16) {
                    // Header: 今日相关类型类
                    HStack(alignment: .center, spacing: 10) {
                        DuolingoTactileIconView(
                            kind: .graph,
                            isActive: true,
                            isDark: effectiveDark,
                            size: isCompactLandscape ? 28 : 32
                        )

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text("今日相关类型类")
                                    .font(
                                        EditorialFonts.scaled(
                                            isCompactLandscape ? 16 : 18,
                                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .bold, bold: .bold),
                                            scale: fontScale
                                        )
                                    )
                                    .foregroundStyle(palette.ink)

                                Text("\(curated.nodes.count) 节点")
                                    .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
                                    .foregroundStyle(graphAccent)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(graphTint))
                            }

                            Text(curatedHeaderSubtitle(matchedActiveChapter: curated.matchedActiveChapter))
                                .font(EditorialFonts.scaledCaption(fontScale))
                                .foregroundStyle(palette.secondaryInk)
                                .lineLimit(1)
                        }

                        Spacer(minLength: 0)
                    }
                    .padding(.top, isCompactLandscape ? 2 : 4)

                    // Curated 3–4 node cards
                    VStack(spacing: isCompactLandscape ? 9 : 12) {
                        ForEach(curated.nodes) { node in
                            curatedNodeCard(
                                node: node,
                                effectiveDark: effectiveDark,
                                graphKind: graphKind,
                                graphAccent: graphAccent,
                                graphTint: graphTint,
                                bevelTint: bevelTint
                            )
                        }
                    }

                    // Secondary quick path to Typed Holes (keeps single primary CTA in pinned bottom dock)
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
                                Text("切换到 Typed Holes 类型推导")
                                    .font(EditorialFonts.scaled(13.5, weight: .semibold, scale: fontScale))
                                    .foregroundStyle(palette.ink)
                                    .lineLimit(1)

                                Text("共 \(dataset.typedHoles.count) 道 Hindley-Milner 空洞实战")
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
                    onEnterFullscreenGraph()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "point.3.connected.trianglepath.dotted")
                            .font(.system(size: 14, weight: .bold))
                            .accessibilityHidden(true)

                        Text("进入全屏代数图谱")
                            .font(
                                EditorialFonts.scaled(
                                    15,
                                    weight: EditorialFonts.weight(for: legibilityWeight, regular: .bold, bold: .bold),
                                    scale: fontScale
                                )
                            )
                            .lineLimit(1)

                        Text("(\(dataset.nodes.count))")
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
                .accessibilityLabel("进入全屏代数图谱，浏览全部 \(dataset.nodes.count) 个类型类节点")
            }
            .background(palette.canvas)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.canvas)
    }

    private func curatedHeaderSubtitle(matchedActiveChapter: Bool) -> String {
        if matchedActiveChapter, let chapter = activeChapter {
            return "配合第 \(chapter.formattedNumber) 章《\(chapter.title)》精读 · 轻点卡片查定律"
        }
        if let chapter = activeChapter {
            return "核心代数脊柱（衔接第 \(chapter.formattedNumber) 章）· 轻点卡片查定律"
        }
        return "核心代数脊柱 · 轻点任一卡片查看最小定义与定律"
    }

    private func curatedNodeCard(
        node: TypeclassNode,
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

        return Button {
            StudioHaptics.tap()
            onSelectNodeAndOpenSheet(node.id)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center, spacing: 7) {
                    Capsule()
                        .fill(graphKind.faceColor)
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

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isSelected ? graphAccent : palette.mutedInk)
                        .accessibilityHidden(true)
                }

                Text(summary)
                    .font(EditorialFonts.scaledFootnote(fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
                    .truncationMode(.tail)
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
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .craftTactileCard(
                palette: palette,
                cornerRadius: StudioRadius.md,
                bevelColor: isSelected ? graphKind.lipColor.opacity(effectiveDark ? 0.55 : 0.36) : bevelTint
            )
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.985, pressedOpacity: 0.90))
        .accessibilityIdentifier("typeclass_curated_node_\(node.id)")
        .accessibilityLabel("\(node.id)，\(categoryTitle)，\(summary)，签名 \(signaturePreview)")
        .accessibilityHint("轻点查看 \(node.id) 的定律与定义详情")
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
    let onSelectRelatedNode: (String) -> Void
    let onOpenChapter: (Int) -> Void
    let onOpenHackage: (String) -> Void
    let onOpenPattern: (String) -> Void
    let onOpenTypedHole: (String) -> Void

    @State private var relatedHoles: [TypedHoleChallenge] = []
    @State private var relatedPatterns: [FPPatternItem] = []

    init(
        node: TypeclassNode?,
        dataset: TypeclassGraphDataset,
        repository: CurriculumRepository,
        orderedAncestors: [String],
        activeDescendantsCount: Int,
        onSelectRelatedNode: @escaping (String) -> Void,
        onOpenChapter: @escaping (Int) -> Void,
        onOpenHackage: @escaping (String) -> Void,
        onOpenPattern: @escaping (String) -> Void,
        onOpenTypedHole: @escaping (String) -> Void
    ) {
        self.node = node
        self.dataset = dataset
        self.repository = repository
        self.orderedAncestors = orderedAncestors
        self.activeDescendantsCount = activeDescendantsCount
        self.onSelectRelatedNode = onSelectRelatedNode
        self.onOpenChapter = onOpenChapter
        self.onOpenHackage = onOpenHackage
        self.onOpenPattern = onOpenPattern
        self.onOpenTypedHole = onOpenTypedHole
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

                            // 3. Interactive Wrapping Lineage Matrix & Minimal Complete Definition
                            specimenLineageMatrixSection(
                                node: node,
                                hasExtendedDescendants: hasExtendedDescendants,
                                lineageLabelWidth: lineageLabelWidth
                            )

                            if !node.minimalDefinition.isEmpty {
                                monographCodePlate(
                                    title: "最小完整定义",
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
                    "轻点任一类型类节点",
                    systemImage: "point.3.connected.trianglepath.dotted",
                    description: Text("查看超类约束链、最小完整定义、代数定律与经典实例。")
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

            Text(node.id)
                .font(EditorialFonts.scaledCode(28, weight: .bold, scale: fontScale))
                .foregroundStyle(palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            Text(node.kind)
                .font(EditorialFonts.scaledCodeCaption(fontScale))
                .foregroundStyle(palette.mutedInk)
                .fixedSize(horizontal: false, vertical: true)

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
                Text("关系谱系")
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

    private func specimenAlgebraicLawsSection(laws: [TypeclassLaw]) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            sheetSectionHeader("代数定律", count: laws.count)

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
            sheetSectionHeader("常见容器实例", count: instances.count)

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
            sheetSectionHeader("深入探索", count: nil)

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
