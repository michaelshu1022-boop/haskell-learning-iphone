import Foundation
import SwiftUI

// MARK: - ====================================================================
// MARK: - INSTRUMENT 1: CUBE COMPOSER (Pure-Haskell Higher-Order Pipeline)
// MARK: - ====================================================================

private struct CubeToken: Identifiable, Equatable, Hashable {
    let id: String
    let value: Int
}

private enum CubeOperation: String, CaseIterable, Identifiable, Hashable, Sendable {
    case mapAdd1
    case mapMul2
    case mapSub1
    case filterEven
    case filterGt3
    case reverse
    case take3
    case drop1
    case concatStep
    case concatDup
    case zipWithAddIdx
    case zipWithMulIdx

    var id: String { rawValue }

    var haskellCode: String {
        switch self {
        case .mapAdd1: return "map (+1)"
        case .mapMul2: return "map (*2)"
        case .mapSub1: return "map (subtract 1)"
        case .filterEven: return "filter even"
        case .filterGt3: return "filter (>3)"
        case .reverse: return "reverse"
        case .take3: return "take 3"
        case .drop1: return "drop 1"
        case .concatStep: return "concatMap (\\x -> [x, x+1])"
        case .concatDup: return "concatMap (\\x -> [x, x])"
        case .zipWithAddIdx: return "zipWith (+) [1..]"
        case .zipWithMulIdx: return "zipWith (*) [1..]"
        }
    }

    var shortLabel: String {
        switch self {
        case .mapAdd1: return "map (+1)"
        case .mapMul2: return "map (*2)"
        case .mapSub1: return "map (-1)"
        case .filterEven: return "filter even"
        case .filterGt3: return "filter (>3)"
        case .reverse: return "reverse"
        case .take3: return "take 3"
        case .drop1: return "drop 1"
        case .concatStep: return "concatMap [x,x+1]"
        case .concatDup: return "concatMap [x,x]"
        case .zipWithAddIdx: return "zipWith (+) [1..]"
        case .zipWithMulIdx: return "zipWith (*) [1..]"
        }
    }

    var categoryNote: String {
        switch self {
        case .mapAdd1, .mapMul2, .mapSub1: return "映射"
        case .filterEven, .filterGt3: return "过滤"
        case .reverse, .take3, .drop1: return "结构"
        case .concatStep, .concatDup: return "展开"
        case .zipWithAddIdx, .zipWithMulIdx: return "配对"
        }
    }

    /// Transforms token sequences while preserving semantic token IDs for spatial choreography.
    func apply(to input: [CubeToken]) -> [CubeToken] {
        switch self {
        case .mapAdd1:
            return input.map { CubeToken(id: $0.id, value: $0.value + 1) }
        case .mapMul2:
            return input.map { CubeToken(id: $0.id, value: $0.value * 2) }
        case .mapSub1:
            return input.map { CubeToken(id: $0.id, value: $0.value - 1) }
        case .filterEven:
            return input.filter { $0.value % 2 == 0 }
        case .filterGt3:
            return input.filter { $0.value > 3 }
        case .reverse:
            return Array(input.reversed())
        case .take3:
            return Array(input.prefix(3))
        case .drop1:
            return Array(input.dropFirst(1))
        case .concatStep:
            return input.flatMap { token in
                [
                    CubeToken(id: "\(token.id).0", value: token.value),
                    CubeToken(id: "\(token.id).1", value: token.value + 1)
                ]
            }
        case .concatDup:
            return input.flatMap { token in
                [
                    CubeToken(id: "\(token.id).0", value: token.value),
                    CubeToken(id: "\(token.id).1", value: token.value)
                ]
            }
        case .zipWithAddIdx:
            return input.enumerated().map { idx, token in
                CubeToken(id: token.id, value: token.value + (idx + 1))
            }
        case .zipWithMulIdx:
            return input.enumerated().map { idx, token in
                CubeToken(id: token.id, value: token.value * (idx + 1))
            }
        }
    }
}

private struct CubeStageItem: Identifiable, Equatable {
    let id: UUID
    let operation: CubeOperation

    init(id: UUID = UUID(), operation: CubeOperation) {
        self.id = id
        self.operation = operation
    }
}

private struct CubeComposerPuzzle: Identifiable, Equatable {
    let id: String
    let indexLabel: String
    let title: String
    let subtitle: String
    let input: [Int]
    let target: [Int]
    let initialOperations: [CubeOperation]
    let availableOperations: [CubeOperation]
    let hint: String

    var initialTokens: [CubeToken] {
        input.enumerated().map { idx, val in
            CubeToken(id: "\(id)-in-\(idx)", value: val)
        }
    }

    var targetTokens: [CubeToken] {
        target.enumerated().map { idx, val in
            CubeToken(id: "\(id)-goal-\(idx)", value: val)
        }
    }

    static let all: [CubeComposerPuzzle] = [
        CubeComposerPuzzle(
            id: "cube-01",
            indexLabel: "01",
            title: "映射与翻转",
            subtitle: "将每个元素加 1 并逆序排列，体验 map 与 reverse 的自由组合",
            input: [1, 2, 3, 4],
            target: [5, 4, 3, 2],
            initialOperations: [.mapAdd1],
            availableOperations: [.mapAdd1, .mapMul2, .reverse, .drop1, .take3],
            hint: "在 map (+1) 之后接上 reverse（或先 reverse 再 map (+1)）即可得到 [5, 4, 3, 2]。"
        ),
        CubeComposerPuzzle(
            id: "cube-02",
            indexLabel: "02",
            title: "过滤与截断",
            subtitle: "筛选偶数并取前 3 项后反转，观察惰性流水线中的长度收缩",
            input: [1, 2, 3, 4, 5, 6, 7, 8],
            target: [6, 4, 2],
            initialOperations: [.filterEven],
            availableOperations: [.filterEven, .filterGt3, .take3, .drop1, .reverse],
            hint: "先 filter even 得到 [2, 4, 6, 8]，再 take 3 截断为 [2, 4, 6]，最后 reverse。"
        ),
        CubeComposerPuzzle(
            id: "cube-03",
            indexLabel: "03",
            title: "组合变换",
            subtitle: "串联 map、filter 与 reverse，对比数学右向左组合记法 (.)",
            input: [1, 2, 3, 4, 5],
            target: [12, 8, 4],
            initialOperations: [.mapAdd1],
            availableOperations: [.mapAdd1, .mapMul2, .filterEven, .filterGt3, .reverse, .take3],
            hint: "尝试 map (+1) → filter even → map (*2) → reverse。"
        ),
        CubeComposerPuzzle(
            id: "cube-04",
            indexLabel: "04",
            title: "扁平展开 concatMap",
            subtitle: "用列表单子绑定 concatMap 扩增元素，再筛选并翻倍",
            input: [1, 3, 5],
            target: [4, 8, 12],
            initialOperations: [.concatStep],
            availableOperations: [.concatStep, .concatDup, .filterEven, .mapMul2, .take3, .reverse],
            hint: "concatMap (\\x -> [x, x+1]) 会展开出 [1, 2, 3, 4, 5, 6]，接着 filter even 再 map (*2)。"
        ),
        CubeComposerPuzzle(
            id: "cube-05",
            indexLabel: "05",
            title: "拉链配对 zipWith",
            subtitle: "按位置与无限列表 [1..] 逐项相加，再截断并翻转",
            input: [2, 4, 6, 8],
            target: [9, 6, 3],
            initialOperations: [.zipWithAddIdx],
            availableOperations: [.zipWithAddIdx, .zipWithMulIdx, .take3, .reverse, .filterGt3, .mapSub1],
            hint: "zipWith (+) [1..] 产生 [3, 6, 9, 12]，接上 take 3 与 reverse 即可匹配目标。"
        ),
    ]
}

public struct CubeComposerLabView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.studioPlaygroundWidth) private var playgroundWidth
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    @State private var puzzleIndex: Int = 0
    @State private var isSandboxMode: Bool = false
    @State private var sandboxInput: [Int] = [1, 2, 3, 4]
    @State private var stages: [CubeStageItem] = CubeComposerPuzzle.all[0].initialOperations.map { CubeStageItem(operation: $0) }
    @State private var showHint: Bool = false
    @State private var completionBloomProgress: CGFloat = 0
    @State private var pipelineFlowProgress: CGFloat = 0

    private let maxStages = 6
    private let maxSandboxTokens = 8
    private static let choreographySpring: Animation = .spring(response: 0.38, dampingFraction: 0.82)
    private static let sandboxPresets: [(label: String, values: [Int])] = [
        ("[1..4]", [1, 2, 3, 4]),
        ("[1..6]", [1, 2, 3, 4, 5, 6]),
        ("偶数", [2, 4, 6, 8]),
        ("斐波", [1, 1, 2, 3, 5, 8]),
    ]

    public init() {}

    private var isWideLandscape: Bool {
        playgroundWidth >= 900 && horizontalSizeClass != .compact
    }

    private var puzzle: CubeComposerPuzzle {
        CubeComposerPuzzle.all[min(max(puzzleIndex, 0), CubeComposerPuzzle.all.count - 1)]
    }

    private var activeInputValues: [Int] {
        isSandboxMode ? sandboxInput : puzzle.input
    }

    private var activeInitialTokens: [CubeToken] {
        if isSandboxMode {
            return sandboxInput.enumerated().map { idx, val in
                CubeToken(id: "sandbox-in-\(idx)", value: val)
            }
        }
        return puzzle.initialTokens
    }

    private var activeAvailableOperations: [CubeOperation] {
        isSandboxMode ? CubeOperation.allCases : puzzle.availableOperations
    }

    private func computeIntermediateSnapshots() -> [(stage: CubeStageItem, tokens: [CubeToken])] {
        var current = activeInitialTokens
        var result: [(CubeStageItem, [CubeToken])] = []
        result.reserveCapacity(stages.count)
        for stage in stages {
            current = stage.operation.apply(to: current)
            result.append((stage, current))
        }
        return result
    }

    private var composedHaskellExpression: String {
        let inputLiteral = "[\(activeInputValues.map(String.init).joined(separator: ", "))]"
        guard !stages.isEmpty else {
            return "id $ \(inputLiteral)"
        }
        let chain = stages.reversed().map(\.operation.haskellCode).joined(separator: " . ")
        return "\(chain) $ \(inputLiteral)"
    }

    public var body: some View {
        let snapshots = computeIntermediateSnapshots()
        let finalTokens = snapshots.last?.tokens ?? activeInitialTokens
        let finalOutput = finalTokens.map(\.value)
        let isMatched = !isSandboxMode && finalOutput == puzzle.target

        VStack(alignment: .leading, spacing: 18) {
            puzzleSelectorStrip
            puzzleHeaderSection(isMatched: isMatched)
            HairlineDivider()

            if isWideLandscape {
                HStack(alignment: .top, spacing: 24) {
                    pipelineFlowColumn(snapshots: snapshots, isMatched: isMatched)
                        .frame(maxWidth: .infinity, alignment: .topLeading)

                    Rectangle()
                        .fill(palette.hairline)
                        .frame(width: 0.5)

                    VStack(alignment: .leading, spacing: 18) {
                        if isSandboxMode {
                            sandboxSummarySection(finalTokens: finalTokens, finalOutput: finalOutput)
                        } else {
                            targetComparisonSection(finalTokens: finalTokens, isMatched: isMatched)
                        }
                        HairlineDivider()
                        functionPaletteSection
                        HairlineDivider()
                        haskellExpressionSection(finalOutput: finalOutput, isMatched: isMatched)
                    }
                    .frame(width: min(max(playgroundWidth * 0.39, 344), 424), alignment: .topLeading)
                }
            } else {
                VStack(alignment: .leading, spacing: 18) {
                    pipelineFlowColumn(snapshots: snapshots, isMatched: isMatched)
                    HairlineDivider()
                    if isSandboxMode {
                        sandboxSummarySection(finalTokens: finalTokens, finalOutput: finalOutput)
                    } else {
                        targetComparisonSection(finalTokens: finalTokens, isMatched: isMatched)
                    }
                    HairlineDivider()
                    functionPaletteSection
                    HairlineDivider()
                    haskellExpressionSection(finalOutput: finalOutput, isMatched: isMatched)
                }
            }
        }
        .onChange(of: finalOutput) { _, newValue in
            if !isSandboxMode && newValue == puzzle.target {
                StudioHaptics.success()
                triggerCompletionBloom()
            }
        }
    }

    private func triggerCompletionBloom() {
        guard !reduceMotion else { return }
        let next = floor(completionBloomProgress) + 1.0
        withAnimation(.easeOut(duration: 0.78)) {
            completionBloomProgress = next
        }
    }

    private func triggerPipelineFlow() {
        guard !reduceMotion else { return }
        let next = floor(pipelineFlowProgress) + 1.0
        withAnimation(.easeOut(duration: 0.58)) {
            pipelineFlowProgress = next
        }
    }

    // MARK: Puzzle Selector Strip

    private var puzzleSelectorStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(CubeComposerPuzzle.all.enumerated()), id: \.element.id) { idx, item in
                    let isSelected = !isSandboxMode && idx == puzzleIndex

                    Button {
                        selectPuzzle(at: idx)
                    } label: {
                        HStack(spacing: 6) {
                            Text(item.indexLabel)
                                .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale).monospacedDigit())
                                .foregroundStyle(isSelected ? palette.tintedSelectionInk : palette.mutedInk)

                            Text(item.title)
                                .font(EditorialFonts.scaled(13, weight: isSelected ? .bold : .medium, scale: fontScale))
                                .foregroundStyle(isSelected ? palette.tintedSelectionInk : palette.ink)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 12)
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .background(
                            Capsule(style: .continuous)
                                .fill(isSelected ? palette.tintedSelectionFill : palette.elevatedSurface)
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(
                                    isSelected ? palette.tintedSelectionBorder : palette.hairline,
                                    lineWidth: isSelected ? 1.0 : 0.75
                                )
                        )
                    }
                    .buttonStyle(StudioTactileButtonStyle())
                    .accessibilityLabel("关卡 \(item.indexLabel) \(item.title)")
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }

                // Free Sandbox Mode toggle pill
                Button {
                    enterSandboxMode()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(isSandboxMode ? palette.tintedSelectionInk : palette.accent)

                        Text("自由沙盒")
                            .font(EditorialFonts.scaled(13, weight: isSandboxMode ? .bold : .medium, scale: fontScale))
                            .foregroundStyle(isSandboxMode ? palette.tintedSelectionInk : palette.ink)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 13)
                    .frame(minHeight: EditorialMetrics.minTapTarget)
                    .background(
                        Capsule(style: .continuous)
                            .fill(isSandboxMode ? palette.tintedSelectionFill : palette.elevatedSurface)
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(
                                isSandboxMode ? palette.tintedSelectionBorder : palette.hairline,
                                lineWidth: isSandboxMode ? 1.0 : 0.75
                            )
                    )
                }
                .buttonStyle(StudioTactileButtonStyle())
                .accessibilityIdentifier("cube_sandbox_toggle")
                .accessibilityLabel("自由沙盒模式")
                .accessibilityAddTraits(isSandboxMode ? .isSelected : [])
            }
            .padding(.vertical, 2)
        }
    }

    // MARK: Open Architectural Puzzle Header

    private func puzzleHeaderSection(isMatched: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 10) {
                HStack(spacing: 8) {
                    Text(isSandboxMode ? "自由沙盒 · 任意组合 (\(stages.count)/\(maxStages))" : "\(puzzle.indexLabel) · \(puzzle.title)")
                        .font(EditorialFonts.scaledSubhead(fontScale))
                        .foregroundStyle(palette.ink)

                    if isMatched {
                        EditorialBadge("序列匹配", tone: .verified, systemImage: "checkmark.seal.fill")
                            .transition(.scale(scale: 0.84).combined(with: .opacity))
                    } else if isSandboxMode {
                        EditorialBadge("Free Sandbox", tone: .accent)
                    }
                }
                .animation(
                    EditorialMotion.resolve(Self.choreographySpring, reduceMotion: reduceMotion),
                    value: isMatched
                )

                Spacer(minLength: 8)

                HStack(spacing: 6) {
                    if !isSandboxMode {
                        Button {
                            StudioHaptics.tap()
                            EditorialMotion.perform(EditorialMotion.disclosure, reduceMotion: reduceMotion) {
                                showHint.toggle()
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "lightbulb")
                                    .font(.caption.weight(.semibold))
                                Text("提示")
                                    .font(EditorialFonts.scaled(12.5, weight: .medium, scale: fontScale))
                            }
                        }
                        .buttonStyle(EditorialOutlineButtonStyle(compact: true))
                        .accessibilityLabel("显示或隐藏解题提示")
                    }

                    StudioResetButton(
                        isDisabled: stages.isEmpty,
                        reduceMotion: reduceMotion,
                        accessibilityLabel: "清空已拼接函数"
                    ) {
                        EditorialMotion.perform(Self.choreographySpring, reduceMotion: reduceMotion) {
                            stages.removeAll()
                        }
                        triggerPipelineFlow()
                    }
                }
            }

            if showHint {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.accent)
                    Text(puzzle.hint)
                        .font(EditorialFonts.scaledFootnote(fontScale))
                        .foregroundStyle(palette.secondaryInk)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.accentTint, in: RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    // MARK: Left Column — Open Live Pipeline Stages with Spatial Token Choreography

    private func pipelineFlowColumn(
        snapshots: [(stage: CubeStageItem, tokens: [CubeToken])],
        isMatched: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("转换流水线")
                .font(EditorialFonts.scaledCardTitle(fontScale))
                .foregroundStyle(palette.ink)

            inputSequenceCard

            // User-composed intermediate stages
            if snapshots.isEmpty {
                emptyPipelinePlaceholder
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(snapshots.enumerated()), id: \.element.stage.id) { idx, entry in
                        let isLast = idx == snapshots.count - 1
                        CubeStageRowView(
                            index: idx,
                            totalStages: snapshots.count,
                            stage: entry.stage,
                            intermediateTokens: entry.tokens,
                            isLast: isLast,
                            isVerifiedEnd: isLast && isMatched,
                            flowProgress: pipelineFlowProgress,
                            onMoveUp: { moveStage(at: idx, delta: -1) },
                            onMoveDown: { moveStage(at: idx, delta: 1) },
                            onRemove: { removeStage(at: idx) }
                        )
                        .transition(
                            .asymmetric(
                                insertion: .opacity
                                    .combined(with: .scale(scale: 0.94, anchor: .top))
                                    .combined(with: .offset(y: -10)),
                                removal: .opacity
                                    .combined(with: .scale(scale: 0.92, anchor: .center))
                                    .combined(with: .offset(y: -6))
                            )
                        )
                    }
                }
                .animation(
                    EditorialMotion.resolve(Self.choreographySpring, reduceMotion: reduceMotion),
                    value: stages
                )
            }
        }
    }

    private var inputSequenceCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 12) {
                    EditorialBadge("输入序列", tone: .neutral)
                    inputSequenceTokenStrip
                    Spacer(minLength: 4)
                    Text("[\(activeInputValues.map(String.init).joined(separator: ", "))]")
                        .font(EditorialFonts.scaledCode(12, weight: .medium, scale: fontScale).monospacedDigit())
                        .foregroundStyle(palette.mutedInk)
                        .lineLimit(1)
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        EditorialBadge("输入序列", tone: .neutral)
                        Spacer(minLength: 4)
                        Text("[\(activeInputValues.map(String.init).joined(separator: ", "))]")
                            .font(EditorialFonts.scaledCode(12, weight: .medium, scale: fontScale).monospacedDigit())
                            .foregroundStyle(palette.mutedInk)
                            .lineLimit(1)
                    }
                    inputSequenceTokenStrip
                }
            }

            if isSandboxMode {
                sandboxInputControlsBar
            }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 11)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .fill(palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.7)
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
    }

    @ViewBuilder
    private var inputSequenceTokenStrip: some View {
        if isSandboxMode {
            EditorialFlowLayout(horizontalSpacing: 7, verticalSpacing: 7) {
                ForEach(Array(sandboxInput.enumerated()), id: \.offset) { idx, val in
                    Button {
                        cycleSandboxToken(at: idx)
                    } label: {
                        CubeGeometricTile(value: val, verified: false)
                    }
                    .buttonStyle(StudioTactileButtonStyle())
                    .accessibilityLabel("第 \(idx + 1) 个输入方块，当前值 \(val)，轻点递增")
                }
            }
        } else {
            CubeTokenStripView(
                tokens: activeInitialTokens,
                verified: false
            )
        }
    }

    private var sandboxInputControlsBar: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Self.sandboxPresets, id: \.label) { preset in
                        let selected = sandboxInput == preset.values
                        Button {
                            applySandboxPreset(preset.values)
                        } label: {
                            Text(preset.label)
                                .font(EditorialFonts.scaledCode(11.5, weight: selected ? .bold : .medium, scale: fontScale))
                                .foregroundStyle(selected ? palette.tintedSelectionInk : palette.secondaryInk)
                                .padding(.horizontal, 11)
                                .frame(minHeight: EditorialMetrics.minTapTarget)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(selected ? palette.tintedSelectionFill : palette.linen)
                                )
                                .overlay(
                                    Capsule(style: .continuous)
                                        .strokeBorder(
                                            selected ? palette.tintedSelectionBorder : Color.clear,
                                            lineWidth: 1.0
                                        )
                                )
                        }
                        .buttonStyle(StudioTactileButtonStyle())
                    }
                }
            }

            Button {
                removeLastSandboxToken()
            } label: {
                Image(systemName: "minus")
                    .font(.caption.weight(.bold))
                    .frame(minWidth: EditorialMetrics.minTapTarget - 16, minHeight: EditorialMetrics.minTapTarget - 14)
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: true))
            .disabled(sandboxInput.count <= 1)
            .accessibilityLabel("减少输入元素")

            Button {
                appendSandboxToken()
            } label: {
                Image(systemName: "plus")
                    .font(.caption.weight(.bold))
                    .frame(minWidth: EditorialMetrics.minTapTarget - 16, minHeight: EditorialMetrics.minTapTarget - 14)
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: true))
            .disabled(sandboxInput.count >= maxSandboxTokens)
            .accessibilityLabel("追加输入元素")
        }
    }

    private var emptyPipelinePlaceholder: some View {
        HStack(spacing: 8) {
            Image(systemName: "arrow.down")
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.mutedInk)
            Text("从函数积木添加步骤")
                .font(EditorialFonts.scaledFootnote(fontScale))
                .foregroundStyle(palette.mutedInk)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                .foregroundStyle(palette.hairline)
        )
        .transition(.opacity.combined(with: .scale(scale: 0.96)))
    }

    // MARK: Right Column Top — Target Comparison + Muted Sage Completion Bloom

    private func targetComparisonSection(
        finalTokens: [CubeToken],
        isMatched: Bool
    ) -> some View {
        ZStack {
            // One-shot Muted Sage celebratory completion bloom (zero idle loop)
            CubeCompletionBloomCanvas(
                progress: completionBloomProgress,
                color: palette.verified
            )
            .allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    EditorialBadge(
                        isMatched ? "目标已匹配" : "目标序列",
                        tone: isMatched ? .verified : .accent,
                        systemImage: isMatched ? "checkmark.circle.fill" : "flag.checkered"
                    )

                    Spacer(minLength: 4)
                }

                VStack(alignment: .leading, spacing: 8) {
                    comparisonSequenceRow(
                        label: "目标",
                        labelColor: palette.mutedInk,
                        tokens: puzzle.targetTokens,
                        isMatched: isMatched,
                        showEmptyLiteral: false
                    )

                    comparisonSequenceRow(
                        label: "当前",
                        labelColor: isMatched ? palette.verified : palette.accent,
                        tokens: finalTokens,
                        isMatched: isMatched,
                        showEmptyLiteral: true
                    )
                }

                if isMatched {
                    let hasNext = puzzleIndex + 1 < CubeComposerPuzzle.all.count
                    Button {
                        StudioHaptics.impact()
                        selectPuzzle(at: hasNext ? puzzleIndex + 1 : 0)
                    } label: {
                        HStack(spacing: 6) {
                            Text(hasNext ? "下一关" : "重温第 01 关")
                            Image(systemName: hasNext ? "arrow.right" : "arrow.counterclockwise")
                                .font(.caption.weight(.bold))
                        }
                    }
                    .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
                    .accessibilityLabel(hasNext ? "前往下一关" : "返回第一关")
                    .transition(.scale(scale: 0.92).combined(with: .opacity))
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .fill(isMatched ? palette.idiomaticSurface : palette.folio)
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .strokeBorder(
                        isMatched ? palette.verified.opacity(0.60) : palette.hairline,
                        lineWidth: isMatched ? 1.25 : 0.65
                    )
            )
            .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        }
        .animation(EditorialMotion.resolve(Self.choreographySpring, reduceMotion: reduceMotion), value: isMatched)
    }

    private func comparisonSequenceRow(
        label: String,
        labelColor: Color,
        tokens: [CubeToken],
        isMatched: Bool,
        showEmptyLiteral: Bool
    ) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale))
                .foregroundStyle(labelColor)
                .lineLimit(1)
                .frame(width: max(32, fontScale.scaledCodePoints(28)), alignment: .leading)

            if showEmptyLiteral && tokens.isEmpty {
                Text("[]")
                    .font(EditorialFonts.scaledCode(12.5, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
            } else {
                CubeTokenStripView(
                    tokens: tokens,
                    verified: isMatched
                )
            }
        }
    }

    private func sandboxSummarySection(
        finalTokens: [CubeToken],
        finalOutput: [Int]
    ) -> some View {
        let sumVal = finalOutput.reduce(0, +)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                EditorialBadge("实时输出", tone: .accent, systemImage: "waveform.path.ecg")
                Spacer(minLength: 4)
                Text("len \(sandboxInput.count) → \(finalOutput.count)  ·  sum = \(sumVal)")
                    .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
            }

            if finalTokens.isEmpty {
                Text("[]")
                    .font(EditorialFonts.scaledCode(13, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
            } else {
                CubeTokenStripView(
                    tokens: finalTokens,
                    verified: false
                )
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .fill(palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.7)
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
    }

    // MARK: Right Column Mid — Open Function Block Palette (No Nested Outer Card)

    private var functionPaletteSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("高阶函数积木")
                .font(EditorialFonts.scaledCardTitle(fontScale))
                .foregroundStyle(palette.ink)

            EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(activeAvailableOperations) { op in
                    Button {
                        appendStage(op)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "plus")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(palette.accent)

                            Text(op.shortLabel)
                                .font(EditorialFonts.scaledCode(12.5, weight: .semibold, scale: fontScale))
                                .foregroundStyle(palette.ink)
                        }
                        .padding(.horizontal, 11)
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .background(
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .fill(palette.elevatedSurface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .strokeBorder(palette.hairline, lineWidth: 0.75)
                        )
                    }
                    .buttonStyle(StudioTactileButtonStyle())
                    .disabled(stages.count >= maxStages)
                    .opacity(stages.count >= maxStages ? 0.45 : 1.0)
                    .accessibilityLabel("追加 \(op.haskellCode)")
                }
            }
        }
    }

    // MARK: Right Column Bottom — Live Composed Haskell Formula

    private func haskellExpressionSection(
        finalOutput: [Int],
        isMatched: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Haskell 函数组合")
                .font(EditorialFonts.scaled(
                    12.5,
                    weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                    scale: fontScale
                ))
                .foregroundStyle(palette.secondaryInk)

            VStack(alignment: .leading, spacing: 5) {
                Text(HaskellSyntaxHighlighter.highlight(composedHaskellExpression))
                    .font(EditorialFonts.scaledCode(13, weight: .medium, scale: fontScale))
                    .fixedSize(horizontal: false, vertical: true)

                Text("-- => [\(finalOutput.map(String.init).joined(separator: ", "))]")
                    .font(EditorialFonts.scaledCode(12.5, weight: .semibold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(isMatched ? palette.verified : palette.mutedInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .fill(palette.codeWell)
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: 0.75)
            )
            .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        }
    }

    // MARK: Actions

    private func selectPuzzle(at idx: Int) {
        guard (isSandboxMode || idx != puzzleIndex), CubeComposerPuzzle.all.indices.contains(idx) else { return }
        StudioHaptics.selection()
        EditorialMotion.perform(Self.choreographySpring, reduceMotion: reduceMotion) {
            isSandboxMode = false
            puzzleIndex = idx
            stages = CubeComposerPuzzle.all[idx].initialOperations.map { CubeStageItem(operation: $0) }
            showHint = false
        }
        triggerPipelineFlow()
    }

    private func enterSandboxMode() {
        guard !isSandboxMode else { return }
        StudioHaptics.selection()
        EditorialMotion.perform(Self.choreographySpring, reduceMotion: reduceMotion) {
            isSandboxMode = true
            showHint = false
            if stages.isEmpty {
                stages = [CubeStageItem(operation: .mapAdd1), CubeStageItem(operation: .filterEven)]
            }
        }
        triggerPipelineFlow()
    }

    private func cycleSandboxToken(at idx: Int) {
        guard sandboxInput.indices.contains(idx) else { return }
        StudioHaptics.selection()
        let next = (sandboxInput[idx] % 9) + 1
        EditorialMotion.perform(Self.choreographySpring, reduceMotion: reduceMotion) {
            sandboxInput[idx] = next
        }
        triggerPipelineFlow()
    }

    private func applySandboxPreset(_ values: [Int]) {
        guard sandboxInput != values else { return }
        StudioHaptics.selection()
        EditorialMotion.perform(Self.choreographySpring, reduceMotion: reduceMotion) {
            sandboxInput = values
        }
        triggerPipelineFlow()
    }

    private func appendSandboxToken() {
        guard sandboxInput.count < maxSandboxTokens else { return }
        StudioHaptics.tap()
        let nextVal = min(9, (sandboxInput.last ?? 0) + 1)
        EditorialMotion.perform(Self.choreographySpring, reduceMotion: reduceMotion) {
            sandboxInput.append(nextVal)
        }
        triggerPipelineFlow()
    }

    private func removeLastSandboxToken() {
        guard sandboxInput.count > 1 else { return }
        StudioHaptics.tap()
        EditorialMotion.perform(Self.choreographySpring, reduceMotion: reduceMotion) {
            _ = sandboxInput.popLast()
        }
        triggerPipelineFlow()
    }

    private func appendStage(_ op: CubeOperation) {
        guard stages.count < maxStages else { return }
        StudioHaptics.tap()
        EditorialMotion.perform(Self.choreographySpring, reduceMotion: reduceMotion) {
            stages.append(CubeStageItem(operation: op))
        }
        triggerPipelineFlow()
    }

    private func removeStage(at index: Int) {
        guard stages.indices.contains(index) else { return }
        StudioHaptics.tap()
        EditorialMotion.perform(Self.choreographySpring, reduceMotion: reduceMotion) {
            stages.remove(at: index)
        }
        triggerPipelineFlow()
    }

    private func moveStage(at index: Int, delta: Int) {
        let target = index + delta
        guard stages.indices.contains(index), stages.indices.contains(target) else { return }
        StudioHaptics.selection()
        EditorialMotion.perform(Self.choreographySpring, reduceMotion: reduceMotion) {
            stages.swapAt(index, target)
        }
        triggerPipelineFlow()
    }
}

/// Dedicated pipeline stage row with Canvas-drawn animated vertical flow connector + directional chevron pulse.
private struct CubeStageRowView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let index: Int
    let totalStages: Int
    let stage: CubeStageItem
    let intermediateTokens: [CubeToken]
    let isLast: Bool
    let isVerifiedEnd: Bool
    let flowProgress: CGFloat
    let onMoveUp: () -> Void
    let onMoveDown: () -> Void
    let onRemove: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Animated vertical architectural stem + downward chevron cascade (one-shot, zero idle timers)
            CubeFlowConnectorCanvas(
                stageIndex: index,
                totalStages: totalStages,
                progress: flowProgress,
                accentColor: isVerifiedEnd ? palette.verified : palette.accent,
                hairlineColor: palette.structuralRule.opacity(0.45)
            )
            .frame(width: 28, height: 22)
            .padding(.leading, 8)
            .allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text(String(format: "%02d", index + 1))
                        .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(isVerifiedEnd ? palette.verified : palette.accent)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(
                            RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                .fill(isVerifiedEnd ? palette.verifiedTint : palette.accentTint)
                        )

                    Text(HaskellSyntaxHighlighter.highlight(stage.operation.haskellCode))
                        .font(EditorialFonts.scaledCode(13.5, weight: .semibold, scale: fontScale))
                        .lineLimit(1)
                        .minimumScaleFactor(0.84)

                    Spacer(minLength: 4)

                    HStack(spacing: 2) {
                        Button(action: onMoveUp) {
                            Image(systemName: "arrow.up")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(index > 0 ? palette.secondaryInk : palette.mutedInk.opacity(0.3))
                                .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(StudioTactileButtonStyle())
                        .disabled(index == 0)
                        .accessibilityLabel("上移 \(stage.operation.shortLabel)")

                        Button(action: onMoveDown) {
                            Image(systemName: "arrow.down")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(!isLast ? palette.secondaryInk : palette.mutedInk.opacity(0.3))
                                .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(StudioTactileButtonStyle())
                        .disabled(isLast)
                        .accessibilityLabel("下移 \(stage.operation.shortLabel)")

                        Button(action: onRemove) {
                            Image(systemName: "xmark")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(palette.secondaryInk)
                                .frame(width: EditorialMetrics.minTapTarget, height: EditorialMetrics.minTapTarget)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(StudioTactileButtonStyle())
                        .accessibilityLabel("移除 \(stage.operation.shortLabel)")
                    }
                }

                // Live intermediate geometric tokens with semantic identity choreography
                HStack(alignment: .center, spacing: 10) {
                    Text("→")
                        .font(EditorialFonts.scaledCode(13, weight: .semibold, scale: fontScale))
                        .foregroundStyle(isVerifiedEnd ? palette.verified : palette.accent)

                    if intermediateTokens.isEmpty {
                        Text("[]")
                            .font(EditorialFonts.scaledCode(12.5, weight: .medium, scale: fontScale))
                            .foregroundStyle(palette.mutedInk)
                    } else {
                        CubeTokenStripView(
                            tokens: intermediateTokens,
                            verified: isVerifiedEnd
                        )
                    }

                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .fill(isVerifiedEnd ? palette.idiomaticSurface : palette.folio)
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .strokeBorder(
                        isVerifiedEnd ? palette.verified.opacity(0.55) : palette.hairline,
                        lineWidth: isVerifiedEnd ? 1.15 : 0.7
                    )
            )
            .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
            .animation(
                EditorialMotion.resolve(EditorialMotion.heroMorph, reduceMotion: reduceMotion),
                value: isVerifiedEnd
            )
        }
    }
}

/// One-shot Animatable vertical flow stem with cascading downward directional chevron pulse (zero idle timers).
private struct CubeFlowConnectorCanvas: View, Animatable {
    let stageIndex: Int
    let totalStages: Int
    var progress: CGFloat
    let accentColor: Color
    let hairlineColor: Color

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let cx = size.width * 0.5
            let topY: CGFloat = 1.5
            let bottomY = size.height - 1.5
            let stemHeight = max(1, bottomY - topY)

            // Crisp architectural stem
            var stem = Path()
            stem.move(to: CGPoint(x: cx, y: topY))
            stem.addLine(to: CGPoint(x: cx, y: bottomY))
            context.stroke(
                stem,
                with: .color(hairlineColor),
                style: StrokeStyle(lineWidth: 1.2, lineCap: .round)
            )

            // Resting subtle directional chevron at midpoint
            let restY = topY + stemHeight * 0.56
            var restChevron = Path()
            restChevron.move(to: CGPoint(x: cx - 3.6, y: restY - 2.6))
            restChevron.addLine(to: CGPoint(x: cx, y: restY + 1.4))
            restChevron.addLine(to: CGPoint(x: cx + 3.6, y: restY - 2.6))
            context.stroke(
                restChevron,
                with: .color(accentColor.opacity(0.52)),
                style: StrokeStyle(lineWidth: 1.25, lineCap: .round, lineJoin: .round)
            )

            // One-shot staggered downward flow pulse & gliding chevron
            let rawFrac = progress - floor(progress)
            guard rawFrac > 0.002 && rawFrac < 0.998 else { return }

            let count = max(1, totalStages)
            let span: CGFloat = max(0.36, 1.0 / CGFloat(count) + 0.16)
            let maxStart = max(0, 1.0 - span)
            let start = count > 1 ? (CGFloat(stageIndex) / CGFloat(count - 1)) * maxStart : 0
            let end = min(1.0, start + span)

            guard rawFrac >= start && rawFrac <= end else { return }
            let localT = (rawFrac - start) / max(0.001, end - start)
            let fade = Double(sin(min(max(localT, 0), 1) * .pi))

            let pulseY = topY + localT * stemHeight
            let tailStartY = max(topY, pulseY - stemHeight * 0.48)

            // Illuminated vertical light trail
            var trailPath = Path()
            trailPath.move(to: CGPoint(x: cx, y: tailStartY))
            trailPath.addLine(to: CGPoint(x: cx, y: pulseY))
            context.stroke(
                trailPath,
                with: .color(accentColor.opacity(0.85 * fade)),
                style: StrokeStyle(lineWidth: 2.2, lineCap: .round)
            )

            // Gliding luminous directional chevron head
            var activeChevron = Path()
            activeChevron.move(to: CGPoint(x: cx - 4.4, y: pulseY - 3.2))
            activeChevron.addLine(to: CGPoint(x: cx, y: pulseY + 1.8))
            activeChevron.addLine(to: CGPoint(x: cx + 4.4, y: pulseY - 3.2))
            context.stroke(
                activeChevron,
                with: .color(accentColor.opacity(0.95 * max(0.25, fade))),
                style: StrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round)
            )
        }
    }
}

/// One-shot Muted Sage celebratory architectural bloom + precision corner ticks (strictly zero idle loop).
private struct CubeCompletionBloomCanvas: View, Animatable {
    var progress: CGFloat
    let color: Color

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let frac = progress - floor(progress)
            guard frac > 0.002 && frac < 0.998 else { return }

            // Primary expanding architectural bloom ring
            let inset = -15.0 * frac
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: inset, dy: inset)
            let fade = Double(1.0 - frac)
            let path = Path(roundedRect: rect, cornerRadius: 14 + 6 * frac)
            context.stroke(
                path,
                with: .color(color.opacity(0.46 * fade)),
                style: StrokeStyle(lineWidth: 2.2 * CGFloat(fade) + 0.5)
            )

            // Subtle delayed architectural echo ring
            if frac > 0.16 {
                let echoFrac = (frac - 0.16) / 0.84
                let echoInset = -9.5 * echoFrac
                let echoRect = CGRect(origin: .zero, size: size).insetBy(dx: echoInset, dy: echoInset)
                let echoFade = Double(1.0 - echoFrac)
                let echoPath = Path(roundedRect: echoRect, cornerRadius: 13 + 4 * echoFrac)
                context.stroke(
                    echoPath,
                    with: .color(color.opacity(0.24 * echoFade)),
                    style: StrokeStyle(lineWidth: 1.1 * CGFloat(echoFade) + 0.35)
                )
            }

            // Four subtle radial precision ticks blooming at card corners
            let tickDist = 4.0 + 11.0 * frac
            let tickLen: CGFloat = 5.5 * (1.0 - frac * 0.45)
            let corners: [(CGPoint, CGPoint)] = [
                (CGPoint(x: 4, y: 4), CGPoint(x: -1, y: -1)),
                (CGPoint(x: size.width - 4, y: 4), CGPoint(x: 1, y: -1)),
                (CGPoint(x: 4, y: size.height - 4), CGPoint(x: -1, y: 1)),
                (CGPoint(x: size.width - 4, y: size.height - 4), CGPoint(x: 1, y: 1))
            ]
            for (origin, dir) in corners {
                var tick = Path()
                let p0 = CGPoint(x: origin.x + dir.x * tickDist, y: origin.y + dir.y * tickDist)
                let p1 = CGPoint(x: p0.x + dir.x * tickLen, y: p0.y + dir.y * tickLen)
                tick.move(to: p0)
                tick.addLine(to: p1)
                context.stroke(
                    tick,
                    with: .color(color.opacity(0.55 * fade)),
                    style: StrokeStyle(lineWidth: 1.35, lineCap: .round)
                )
            }
        }
    }
}

// MARK: Cube Sculptural Geometric Tiles (2+1 Monochrome-to-Indigo, Semantic Token IDs)

private struct CubeTokenStripView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let tokens: [CubeToken]
    let verified: Bool

    private static let tokenFlightSpring: Animation = .spring(response: 0.38, dampingFraction: 0.82)

    var body: some View {
        EditorialFlowLayout(horizontalSpacing: 7, verticalSpacing: 7) {
            ForEach(tokens) { token in
                CubeGeometricTile(value: token.value, verified: verified)
                    .transition(
                        .asymmetric(
                            insertion: .scale(scale: 0.72).combined(with: .opacity),
                            removal: .scale(scale: 0.64).combined(with: .opacity)
                        )
                    )
            }
        }
        .animation(
            EditorialMotion.resolve(Self.tokenFlightSpring, reduceMotion: reduceMotion),
            value: tokens
        )
    }
}

private struct CubeGeometricTile: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let value: Int
    let verified: Bool

    private var shapeKind: Int {
        abs(value) % 4
    }

    private var isIndigoTone: Bool {
        value % 2 == 0
    }

    private var fillColor: Color {
        if verified { return palette.verifiedTint }
        return isIndigoTone ? palette.accentTint : palette.elevatedSurface
    }

    private var strokeColor: Color {
        if verified { return palette.verified.opacity(0.68) }
        return isIndigoTone ? palette.accent.opacity(0.58) : palette.structuralRule.opacity(0.62)
    }

    private var innerBevelColor: Color {
        if verified { return palette.verified.opacity(palette.isDark ? 0.28 : 0.20) }
        if isIndigoTone { return palette.accent.opacity(palette.isDark ? 0.26 : 0.18) }
        return palette.plateTopRim.opacity(palette.isDark ? 0.95 : 0.85)
    }

    private var textColor: Color {
        if verified { return palette.verified }
        return isIndigoTone ? palette.accent : palette.ink
    }

    var body: some View {
        let tileSize: CGFloat = fontScale.isLargeText ? 42 : 37
        ZStack {
            tileShape(inset: 0)
                .fill(fillColor)

            // Crisp architectural inner hairline bevel
            tileShape(inset: 2.3)
                .stroke(innerBevelColor, lineWidth: 0.6)

            // Precision outer contour
            tileShape(inset: 0.5)
                .stroke(strokeColor, lineWidth: 1.05)

            Text("\(value)")
                .font(EditorialFonts.scaledCode(13, weight: .bold, scale: fontScale).monospacedDigit())
                .foregroundStyle(textColor)
                .contentTransition(.numericText(value: Double(value)))
                .animation(
                    EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                    value: value
                )
                .minimumScaleFactor(0.75)
                .lineLimit(1)
        }
        .frame(width: tileSize, height: tileSize)
        .accessibilityLabel("数值 \(value)")
    }

    private func tileShape(inset: CGFloat) -> AnyShape {
        switch shapeKind {
        case 0:
            return AnyShape(StudioInsetRoundedSquareShape(cornerRadius: max(4.5, 8.5 - inset * 0.7), insetAmount: inset))
        case 1:
            return AnyShape(StudioDiamondShape(insetAmount: inset))
        case 2:
            return AnyShape(StudioInsetCircleShape(insetAmount: inset))
        default:
            return AnyShape(StudioHexagonShape(insetAmount: inset))
        }
    }
}

private struct StudioInsetRoundedSquareShape: Shape {
    let cornerRadius: CGFloat
    var insetAmount: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
        return Path(roundedRect: r, cornerRadius: cornerRadius, style: .continuous)
    }
}

private struct StudioInsetCircleShape: Shape {
    var insetAmount: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount + 0.5, dy: insetAmount + 0.5)
        return Path(ellipseIn: r)
    }
}

private struct StudioDiamondShape: Shape {
    var insetAmount: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: 1.2 + insetAmount, dy: 1.2 + insetAmount)
        var path = Path()
        path.move(to: CGPoint(x: r.midX, y: r.minY))
        path.addLine(to: CGPoint(x: r.maxX, y: r.midY))
        path.addLine(to: CGPoint(x: r.midX, y: r.maxY))
        path.addLine(to: CGPoint(x: r.minX, y: r.midY))
        path.closeSubpath()
        return path
    }
}

private struct StudioHexagonShape: Shape {
    var insetAmount: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let cx = rect.midX
        let cy = rect.midY
        let radius = max(2, min(rect.width, rect.height) * 0.48 - insetAmount)
        var path = Path()
        for i in 0..<6 {
            let angle = CGFloat(i) * (.pi / 3.0) - (.pi / 6.0)
            let pt = CGPoint(x: cx + cos(angle) * radius, y: cy + sin(angle) * radius)
            if i == 0 {
                path.move(to: pt)
            } else {
                path.addLine(to: pt)
            }
        }
        path.closeSubpath()
        return path
    }
}

