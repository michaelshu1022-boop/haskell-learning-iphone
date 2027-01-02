import SwiftUI

// MARK: - Per-Row Isolated Fluid 120fps Sidebar Cells (Zero Whole-Sidebar Invalidation, Zero matchedGeometryEffect)

/// Thin selection-observer leaf for an equational scenario row.
/// Evaluates `isSelected` and forwards to `.equatable()` `ReductionFluidSidebarRow` so ONLY the
/// 2 transitioning rows animate when tapping a scenario.
struct ReductionEquationalSidebarRowCell: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let entry: IndexedReductionScenario
    let defaultScenarioId: String?
    let onSelect: () -> Void

    init(
        entry: IndexedReductionScenario,
        defaultScenarioId: String?,
        onSelect: @escaping () -> Void
    ) {
        self.entry = entry
        self.defaultScenarioId = defaultScenarioId
        self.onSelect = onSelect
    }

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
struct ReductionPlaygroundSidebarRowCell: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let kind: InteractivePlaygroundKind
    let onSelect: () -> Void

    init(
        kind: InteractivePlaygroundKind,
        onSelect: @escaping () -> Void
    ) {
        self.kind = kind
        self.onSelect = onSelect
    }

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

// MARK: - Lightweight Classification & Cached Sidebar Models

enum ReductionScenarioCategory: String, CaseIterable, Identifiable, Hashable {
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

struct IndexedReductionScenario: Identifiable {
    let scenario: ReductionScenario
    let category: ReductionScenarioCategory
    let compactSubtitle: String

    var id: String { scenario.id }
}

struct ReductionScenarioGroup: Identifiable {
    let category: ReductionScenarioCategory
    let items: [IndexedReductionScenario]

    var id: String { category.id }
}

enum ReductionScenarioClassifier {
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
    /// truncation across every scenario in the 296pt iPad sidebar at every font scale.
    static func compactSubtitle(for scenario: ReductionScenario) -> String {
        switch scenario.id {
        case "substitution-basics": return "等号左右互换"
        case "first-expressions": return "运算与列表入门"
        case "types-in-motion": return "签名逐步对照"
        case "branches-and-recursion": return "匹配与停手条件"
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
            let steps = scenario.variants.first?.rewriteCount ?? 0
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
        case "lazy-sharing", "whnf-seq-deepseq",
             "substitution-basics", "first-expressions", "types-in-motion", "branches-and-recursion":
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
