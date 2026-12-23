import AVFoundation
import Observation
import SwiftUI
import UIKit
import os

// MARK: - Playground Viewport Width Environment

private struct StudioPlaygroundWidthKey: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}

private extension EnvironmentValues {
    var studioPlaygroundWidth: CGFloat {
        get { self[StudioPlaygroundWidthKey.self] }
        set { self[StudioPlaygroundWidthKey.self] = newValue }
    }
}

// MARK: - Interactive Playgrounds Entry & Sidebar Components

/// Spacious iPadOS detail workspace hosting the 5 tactile FP Instruments:
///   1. Cube Composer (Pure-Haskell Higher-Order Pipeline + Free Sandbox)
///   2. Enso Dataflow (Type-Adaptive Maybe / Either Short-Circuit Graph)
///   3. Optics / Lens (Immutable Nested Record Lens / Prism / Traversal Focal Inspector)
///   4. Strudel Rhythm (Single Signature 16-Step Radial Wheel + Safe Native Percussion Synth)
///   5. Strudel Studio (Multi-Instrument 4-Bar Pure-Functional Song Composer + Polyphonic DSP Synth + WAV Export)
public struct InteractivePlaygroundsDetailView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    /// Quantized to 24pt increments via `.onGeometryChange` so scrolling never triggers layout cascades.
    @State private var quantizedWidth: CGFloat = 0

    public init() {}

    public var body: some View {
        let isCompactHorizontal = horizontalSizeClass == .compact
        let isCompactVertical = verticalSizeClass == .compact
        let horizontalInset: CGFloat = isCompactHorizontal ? 16 : 28

        ZStack {
            ScrollView {
                VStack(alignment: .leading, spacing: isCompactVertical ? 14 : 18) {
                    playgroundMasthead

                    HairlineDivider()

                    Group {
                        switch store.selectedPlayground {
                        case .cubeComposer:
                            CubeComposerLabView()
                        case .ensoDataflow:
                            EnsoDataflowLabView()
                        case .opticsLens:
                            OpticsLensLabView()
                        case .strudelRhythm:
                            StrudelRhythmLabView()
                        case .songStudio:
                            StrudelSongStudioView()
                        }
                    }
                }
                .frame(maxWidth: 1120, alignment: .leading)
                .padding(.horizontal, horizontalInset)
                .padding(.top, isCompactVertical ? 10 : 18)
                .padding(.bottom, isCompactHorizontal ? 56 : 48)
                .frame(maxWidth: .infinity, alignment: .center)
                .studioArchitecturalSettle(store.selectedPlayground)
            }
            .onGeometryChange(for: CGFloat.self) { proxy in
                let raw = proxy.size.width
                guard raw.isFinite, raw > 0 else { return 0 }
                return (raw / 24.0).rounded() * 24.0
            } action: { newWidth in
                if newWidth > 0, quantizedWidth != newWidth {
                    quantizedWidth = newWidth
                }
            }
            .environment(\.studioPlaygroundWidth, quantizedWidth)
        }
    }

    private var playgroundMasthead: some View {
        let kind = store.selectedPlayground
        let titleLockup = HStack(alignment: .top, spacing: 12) {
            DuolingoTactileIconView(
                kind: .workshop,
                isActive: true,
                isDark: palette.isDark,
                size: 32
            )
            .padding(.top, 2)

            VStack(alignment: .leading, spacing: 3) {
                Text(kind.title)
                    .font(EditorialFonts.scaledHeading(fontScale, design: .serif))
                    .foregroundStyle(palette.ink)
                    .fixedSize(horizontal: false, vertical: true)

                if !kind.subtitle.isEmpty {
                    Text(kind.subtitle)
                        .font(EditorialFonts.scaledCaption(fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }

        let chapterButton = Button {
            StudioHaptics.tap()
            store.jumpToChapter(kind.relatedChapterId)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "book.closed")
                    .font(.caption.weight(.semibold))
                Text("第 \(String(format: "%02d", kind.relatedChapterId)) 章")
                    .font(EditorialFonts.scaled(12.5, weight: .medium, scale: fontScale))
                    .lineLimit(1)
            }
            .frame(minHeight: EditorialMetrics.minTapTarget - 14)
        }
        .buttonStyle(EditorialOutlineButtonStyle(compact: true))
        .fixedSize()
        .accessibilityLabel("前往关联章节第 \(kind.relatedChapterId) 章")

        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 12) {
                titleLockup
                Spacer(minLength: 8)
                chapterButton
            }

            VStack(alignment: .leading, spacing: 10) {
                titleLockup
                HStack {
                    chapterButton
                    Spacer(minLength: 0)
                }
            }
        }
    }
}

/// Reusable sidebar rows for the 4 Interactive FP Instruments, ready to embed inside `ReductionSidebarView`.
public struct InteractivePlaygroundSidebarRows: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init() {}

    public var body: some View {
        ForEach(InteractivePlaygroundKind.allCases) { kind in
            let isSelected = store.selectedPlayground == kind
            StudioSidebarRow(
                title: kind.title,
                subtitle: sidebarSubtitle(for: kind),
                isSelected: isSelected,
                action: {
                    guard store.selectedPlayground != kind || store.reductionSubmode != .playgrounds else { return }
                    StudioHaptics.selection()
                    var transaction = Transaction()
                    transaction.disablesAnimations = true
                    withTransaction(transaction) {
                        store.reductionSubmode = .playgrounds
                        store.selectedPlayground = kind
                    }
                },
                leading: {
                    StudioSidebarIndexBadge(kind.indexNumber, isSelected: isSelected)
                },
                trailing: {
                    EmptyView()
                }
            )
        }
    }

    private func sidebarSubtitle(for kind: InteractivePlaygroundKind) -> String {
        switch kind {
        case .cubeComposer:
            return "高阶函数流水线"
        case .ensoDataflow:
            return "类型自适应数据流"
        case .opticsLens:
            return "不可变数据焦点镜"
        case .strudelRhythm:
            return "纯函数循环节拍"
        case .songStudio:
            return "多乐器编曲工作台"
        }
    }
}

// MARK: - Shared Hardware-Grade Tactile Ruler Scrubber

/// Braun / Teenage Engineering inspired precision hardware ruler scrubber.
/// Uses directional-intent `DragGesture(minimumDistance: 4)` so vertical `ScrollView` swipes
/// are never hijacked, paired with direct `SpatialTapGesture` tick snapping, crisp spring thumb
/// expansion, numeric detent bounce, >=44pt touch target, and full VoiceOver support.
private struct StudioPrecisionScrubber: View {
    private enum ScrubDragIntent {
        case undecided
        case horizontal
        case vertical
    }

    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let label: String
    let valueText: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    let accentColor: Color
    var isDisabled: Bool = false
    let accessibilityLabel: String
    var onValueStep: ((Int) -> Void)? = nil

    @State private var isDragging: Bool = false
    @State private var dragIntent: ScrubDragIntent = .undecided
    @State private var trackContainerWidth: CGFloat = 160
    @State private var detentBounceCount: Int = 0

    private var span: Int {
        max(1, range.upperBound - range.lowerBound)
    }

    private var normalizedFraction: CGFloat {
        let clamped = min(max(value, range.lowerBound), range.upperBound)
        return CGFloat(clamped - range.lowerBound) / CGFloat(span)
    }

    private func stepForLocationX(_ x: CGFloat, containerWidth: CGFloat) -> Int {
        let thumbHalfWidth: CGFloat = 11
        let trackLeft = thumbHalfWidth
        let trackWidth = max(1, containerWidth - thumbHalfWidth * 2)
        let clampedX = min(max(x - trackLeft, 0), trackWidth)
        let ratio = clampedX / trackWidth
        let rawStep = range.lowerBound + Int((Double(ratio) * Double(span)).rounded())
        return min(max(rawStep, range.lowerBound), range.upperBound)
    }

    private func commitStep(_ next: Int) {
        guard next != value else { return }
        value = next
        if !reduceMotion {
            detentBounceCount &+= 1
        }
        StudioHaptics.selection()
        onValueStep?(next)
    }

    var body: some View {
        let safeWidth = max(trackContainerWidth, 48)
        let thumbHalfWidth: CGFloat = 11
        let trackLeft = thumbHalfWidth
        let trackWidth = max(1, safeWidth - thumbHalfWidth * 2)
        let thumbX = trackLeft + normalizedFraction * trackWidth
        let centerY = EditorialMetrics.minTapTarget * 0.5
        let isReduceMotionEnabled = reduceMotion

        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(label)
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
                    .lineLimit(1)

                Spacer(minLength: 4)

                Text(valueText)
                    .font(EditorialFonts.scaledCode(13, weight: .bold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(isDisabled ? palette.mutedInk : accentColor)
                    .contentTransition(.numericText(value: Double(value)))
                    .animation(
                        EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                        value: value
                    )
                    .keyframeAnimator(
                        initialValue: CGFloat(1.0),
                        trigger: detentBounceCount
                    ) { content, scale in
                        content.scaleEffect(isReduceMotionEnabled ? 1.0 : scale, anchor: .trailing)
                    } keyframes: { _ in
                        KeyframeTrack {
                            SpringKeyframe(1.13, duration: 0.08, spring: .snappy(duration: 0.14))
                            SpringKeyframe(1.0, duration: 0.18, spring: .smooth(duration: 0.22))
                        }
                    }
                    .lineLimit(1)
            }

            ZStack(alignment: .leading) {
                // Precision hairline ruler ticks + sculpted rail + active fill bar
                Canvas { context, size in
                    let midY = size.height * 0.5
                    let totalSteps = span
                    let localTrackLeft = thumbHalfWidth
                    let localTrackWidth = max(1, size.width - thumbHalfWidth * 2)

                    for stepOffset in 0...totalSteps {
                        let stepValue = range.lowerBound + stepOffset
                        let fraction = CGFloat(stepOffset) / CGFloat(totalSteps)
                        let x = localTrackLeft + fraction * localTrackWidth
                        let isEndpoint = stepOffset == 0 || stepOffset == totalSteps
                        let isZeroDatum = stepValue == 0 && range.lowerBound < 0 && range.upperBound > 0
                        let isSelectedTick = stepValue == value && !isDisabled
                        let isMajor = isEndpoint || isZeroDatum || (totalSteps <= 8) || (stepValue % 4 == 0)

                        let tickHalfH: CGFloat = isSelectedTick ? 10.0 : (isZeroDatum ? 9.0 : (isMajor ? 7.5 : 4.2))
                        var tick = Path()
                        tick.move(to: CGPoint(x: x, y: midY - tickHalfH))
                        tick.addLine(to: CGPoint(x: x, y: midY + tickHalfH))

                        let isCovered = stepValue <= value && !isDisabled
                        let tickColor: Color = {
                            if isSelectedTick {
                                return accentColor.opacity(0.85)
                            }
                            if isZeroDatum {
                                return palette.ink.opacity(isDisabled ? 0.25 : 0.65)
                            }
                            if isCovered {
                                return accentColor.opacity(isMajor ? 0.55 : 0.30)
                            }
                            return isMajor
                                ? palette.structuralRule.opacity(0.65)
                                : palette.hairline.opacity(0.85)
                        }()

                        context.stroke(
                            tick,
                            with: .color(tickColor),
                            style: StrokeStyle(
                                lineWidth: isSelectedTick ? 1.4 : (isZeroDatum ? 1.25 : (isMajor ? 1.0 : 0.65)),
                                lineCap: .round
                            )
                        )

                        if isZeroDatum {
                            let dotR: CGFloat = 1.6
                            let dotRect = CGRect(x: x - dotR, y: midY + tickHalfH + 2.5, width: dotR * 2, height: dotR * 2)
                            context.fill(Path(ellipseIn: dotRect), with: .color(palette.mutedInk.opacity(0.75)))
                        }
                    }

                    // Base architectural rail
                    let railH: CGFloat = 4.0
                    let railRect = CGRect(x: localTrackLeft, y: midY - railH * 0.5, width: localTrackWidth, height: railH)
                    context.fill(
                        Path(roundedRect: railRect, cornerRadius: railH * 0.5),
                        with: .color(palette.linen)
                    )

                    // Sculpted active fill bar
                    let activeW = max(railH, normalizedFraction * localTrackWidth)
                    let activeRect = CGRect(x: localTrackLeft, y: midY - railH * 0.5, width: activeW, height: railH)
                    context.fill(
                        Path(roundedRect: activeRect, cornerRadius: railH * 0.5),
                        with: .color(isDisabled ? palette.mutedInk.opacity(0.35) : accentColor)
                    )
                }
                .allowsHitTesting(false)

                // Sculpted hardware pill thumb (expands with spring on drag; flat machined bevel, zero heavy shadow)
                let thumbW: CGFloat = isDragging ? 22 : 18
                let thumbH: CGFloat = isDragging ? 28 : 24
                ZStack {
                    if isDragging && !isDisabled {
                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                            .fill(accentColor.opacity(0.16))
                            .frame(width: thumbW + 8, height: thumbH + 8)
                            .transition(.scale(scale: 0.78).combined(with: .opacity))
                    }

                    RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                        .fill(palette.elevatedSurface)
                        .frame(width: thumbW, height: thumbH)

                    RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                        .strokeBorder(
                            isDisabled ? palette.hairline : accentColor,
                            lineWidth: isDragging ? 1.9 : 1.35
                        )
                        .frame(width: thumbW, height: thumbH)

                    RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                        .strokeBorder(palette.plateTopRim.opacity(0.8), lineWidth: 0.5)
                        .frame(width: thumbW - 3.5, height: thumbH - 3.5)

                    RoundedRectangle(cornerRadius: 1, style: .continuous)
                        .fill(isDisabled ? palette.mutedInk.opacity(0.35) : accentColor)
                        .frame(width: isDragging ? 2.0 : 1.5, height: isDragging ? 12 : 10)
                }
                .position(x: thumbX, y: centerY)
                .animation(
                    EditorialMotion.resolve(EditorialMotion.tactilePress, reduceMotion: reduceMotion),
                    value: isDragging
                )
                .animation(
                    isDragging ? nil : EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                    value: value
                )
                .allowsHitTesting(false)
            }
            .frame(maxWidth: .infinity)
            .frame(height: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
            .onGeometryChange(for: CGFloat.self) { proxy in
                let w = proxy.size.width
                return (w.isFinite && w > 0) ? w.rounded() : 160
            } action: { newWidth in
                if abs(trackContainerWidth - newWidth) >= 1 {
                    trackContainerWidth = newWidth
                }
            }
            .simultaneousGesture(
                DragGesture(minimumDistance: 4)
                    .onChanged { gesture in
                        guard !isDisabled else { return }
                        let dx = abs(gesture.translation.width)
                        let dy = abs(gesture.translation.height)

                        if dragIntent == .undecided {
                            if dy > dx * 1.1 && dy > 4 {
                                dragIntent = .vertical
                                return
                            }
                            if dx >= 4 && dx >= dy {
                                dragIntent = .horizontal
                                isDragging = true
                            } else {
                                return
                            }
                        }

                        guard dragIntent == .horizontal else { return }
                        let bounded = stepForLocationX(gesture.location.x, containerWidth: safeWidth)
                        commitStep(bounded)
                    }
                    .onEnded { _ in
                        dragIntent = .undecided
                        isDragging = false
                    }
            )
            .simultaneousGesture(
                SpatialTapGesture()
                    .onEnded { tap in
                        guard !isDisabled else { return }
                        let bounded = stepForLocationX(tap.location.x, containerWidth: safeWidth)
                        commitStep(bounded)
                    }
            )
            .opacity(isDisabled ? 0.42 : 1.0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(valueText)
        .accessibilityAdjustableAction { direction in
            guard !isDisabled else { return }
            let delta = direction == .increment ? 1 : -1
            let next = min(max(value + delta, range.lowerBound), range.upperBound)
            commitStep(next)
        }
    }
}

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
        return VStack(alignment: .leading, spacing: 10) {
            Text("转换流水线")
                .font(EditorialFonts.scaledCardTitle(fontScale))
                .foregroundStyle(palette.ink)

            // Input sequence floating cleanly on open canvas (editable in Free Sandbox mode)
            VStack(alignment: .leading, spacing: 10) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .center, spacing: 12) {
                        EditorialBadge("输入序列", tone: .neutral)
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
                }

                if isSandboxMode {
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

            // User-composed intermediate stages
            if snapshots.isEmpty {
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
                    HStack(spacing: 8) {
                        Text("目标")
                            .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale))
                            .foregroundStyle(palette.mutedInk)
                            .frame(width: 32, alignment: .leading)
                        CubeTokenStripView(
                            tokens: puzzle.targetTokens,
                            verified: isMatched
                        )
                    }

                    HStack(spacing: 8) {
                        Text("当前")
                            .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale))
                            .foregroundStyle(isMatched ? palette.verified : palette.accent)
                            .frame(width: 32, alignment: .leading)

                        if finalTokens.isEmpty {
                            Text("[]")
                                .font(EditorialFonts.scaledCode(12.5, weight: .medium, scale: fontScale))
                                .foregroundStyle(palette.mutedInk)
                        } else {
                            CubeTokenStripView(
                                tokens: finalTokens,
                                verified: isMatched
                            )
                        }
                    }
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
        let tileSize: CGFloat = fontScale == .large ? 42 : 37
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

// MARK: - ====================================================================
// MARK: - INSTRUMENT 2: ENSO DATAFLOW (Type-Adaptive Maybe / Either Pipeline)
// MARK: - ====================================================================

private enum EnsoPipelineMode: String, CaseIterable, Identifiable, Hashable, Sendable {
    case maybe
    case either

    var id: String { rawValue }

    var title: String {
        switch self {
        case .maybe: return "Maybe 管道"
        case .either: return "Either 报错传播"
        }
    }

    var typeSignature: String {
        switch self {
        case .maybe: return "Maybe Int"
        case .either: return "Either String Int"
        }
    }
}

private enum EnsoPureMap: String, CaseIterable, Identifiable, Hashable, Sendable {
    case times2
    case plus5
    case absVal
    case square

    var id: String { rawValue }

    var haskellCode: String {
        switch self {
        case .times2: return "(* 2)"
        case .plus5: return "(+ 5)"
        case .absVal: return "abs"
        case .square: return "(^ 2)"
        }
    }

    func apply(_ x: Int) -> Int {
        switch self {
        case .times2: return x * 2
        case .plus5: return x + 5
        case .absVal: return abs(x)
        case .square: return x * x
        }
    }
}

private enum EnsoFlowValue: Equatable {
    case valid(Int)
    case failed(String)

    var isValid: Bool {
        if case .valid = self { return true }
        return false
    }

    func formatted(mode: EnsoPipelineMode) -> String {
        switch (mode, self) {
        case (.maybe, .valid(let v)):
            return "Just \(v < 0 ? "(\(v))" : "\(v)")"
        case (.maybe, .failed):
            return "Nothing"
        case (.either, .valid(let v)):
            return "Right \(v < 0 ? "(\(v))" : "\(v)")"
        case (.either, .failed(let err)):
            return "Left \"\(err)\""
        }
    }
}

private enum EnsoNodeVisualState: Equatable {
    case active
    case faultOrigin
    case shortCircuitSkipped
    case terminalSuccess
    case terminalFault

    var isFaultRelated: Bool {
        switch self {
        case .faultOrigin, .shortCircuitSkipped, .terminalFault:
            return true
        case .active, .terminalSuccess:
            return false
        }
    }
}

public struct EnsoDataflowLabView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.studioPlaygroundWidth) private var playgroundWidth
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    @State private var mode: EnsoPipelineMode = .maybe
    @State private var inputIsPresent: Bool = true
    @State private var inputInt: Int = 12
    @State private var selectedMap: EnsoPureMap = .times2
    @State private var divisor: Int = 2

    /// Monotonic one-shot animation counter for living signal cascade along Bézier wires (ZERO idle loop).
    @State private var signalProgress: CGFloat = 0

    public init() {}

    private var isWideLandscape: Bool {
        playgroundWidth >= 900 && horizontalSizeClass != .compact
    }

    private var isCompactSingleColumn: Bool {
        horizontalSizeClass == .compact || (playgroundWidth > 0 && playgroundWidth < 600)
    }

    // MARK: Pure Monadic Pipeline Evaluation

    private var node1Value: EnsoFlowValue {
        if inputIsPresent {
            return .valid(inputInt)
        }
        return .failed("EmptyInput")
    }

    private var node2Value: EnsoFlowValue {
        switch node1Value {
        case .valid(let x):
            return .valid(selectedMap.apply(x))
        case .failed(let err):
            return .failed(err)
        }
    }

    /// True floor division (rounds toward -∞), matching Haskell's `Prelude.div`.
    private static func floorDiv(_ x: Int, _ y: Int) -> Int {
        let q = x / y
        let r = x % y
        if r != 0 && ((r < 0) != (y < 0)) {
            return q - 1
        }
        return q
    }

    private var node3Value: EnsoFlowValue {
        switch node2Value {
        case .valid(let x):
            if divisor == 0 {
                return .failed("DivByZero")
            }
            return .valid(Self.floorDiv(x, divisor))
        case .failed(let err):
            return .failed(err)
        }
    }

    private var monadicExpression: String {
        let start = node1Value.formatted(mode: mode)
        let divFn = mode == .maybe ? "safeDiv \(divisor)" : "safeDivE \(divisor)"
        return "\(start) >>= pure . \(selectedMap.haskellCode) >>= \(divFn)"
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            modeHeaderBar
            HairlineDivider()
            openDataflowStage
            HairlineDivider()
            monadicCodeSection
        }
        .onChange(of: mode) { _, _ in
            triggerSignalPulse()
        }
    }

    private func triggerSignalPulse() {
        guard !reduceMotion else { return }
        let next = floor(signalProgress) + 1.0
        withAnimation(.timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.76)) {
            signalProgress = next
        }
    }

    // MARK: Header & Mode Switcher

    private var modeHeaderBar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                StudioLiquidSegmentedControl(
                    options: EnsoPipelineMode.allCases,
                    selection: mode,
                    title: \.title,
                    accessibilityId: { "enso_mode_\($0.id)" },
                    onSelect: { nextMode in
                        guard mode != nextMode else { return }
                        StudioHaptics.selection()
                        mode = nextMode
                    }
                )
                .frame(width: 268)
                .accessibilityLabel("选择效应管道类型")

                Spacer(minLength: 8)

                ensoStatusBadge
                quickExperimentButton
            }

            VStack(alignment: .leading, spacing: 10) {
                StudioLiquidSegmentedControl(
                    options: EnsoPipelineMode.allCases,
                    selection: mode,
                    title: \.title,
                    accessibilityId: { "enso_mode_\($0.id)" },
                    onSelect: { nextMode in
                        guard mode != nextMode else { return }
                        StudioHaptics.selection()
                        mode = nextMode
                    }
                )
                .accessibilityLabel("选择效应管道类型")
                HStack(spacing: 8) {
                    ensoStatusBadge
                    Spacer(minLength: 4)
                    quickExperimentButton
                }
            }
        }
        .animation(EditorialMotion.resolve(EditorialMotion.heroMorph, reduceMotion: reduceMotion), value: node3Value.isValid)
    }

    @ViewBuilder
    private var ensoStatusBadge: some View {
        if node3Value.isValid {
            EditorialBadge("通路求值", tone: .verified, systemImage: "checkmark.circle.fill")
                .transition(.scale(scale: 0.88).combined(with: .opacity))
        } else {
            EditorialBadge("短路传播", tone: .fault, systemImage: "exclamationmark.triangle.fill")
                .transition(.scale(scale: 0.88).combined(with: .opacity))
        }
    }

    private var quickExperimentButton: some View {
        let isShortCircuited = !node3Value.isValid
        return Button {
            StudioHaptics.impact()
            EditorialMotion.perform(EditorialMotion.heroMorph, reduceMotion: reduceMotion) {
                if isShortCircuited {
                    inputIsPresent = true
                    divisor = 2
                } else {
                    divisor = 0
                }
            }
            triggerSignalPulse()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: isShortCircuited ? "arrow.counterclockwise" : "bolt.slash")
                    .font(.caption.weight(.semibold))
                Text(isShortCircuited ? "恢复通路 (d = 2)" : "触发除零短路 (d = 0)")
                    .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
            }
        }
        .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: isShortCircuited ? palette.verified : palette.fault))
    }

    // MARK: Open 4-Node Visual Dataflow Stage (Zero Outer Nested Card, Zero GeometryReader)

    private var openDataflowStage: some View {
        Group {
            if isWideLandscape {
                ensoFourColumnGraph
            } else if isCompactSingleColumn {
                ensoVerticalSingleColumnPipeline
            } else {
                ensoTwoByTwoGraph
            }
        }
    }

    private var ensoNodeHeight: CGFloat {
        (fontScale == .large || fontScale == .extraLarge) ? 286 : 262
    }

    /// Crisp single-column vertical Craft × Duolingo monadic pipeline for iPhone (< 600pt / `.compact`):
    /// full-width natural-height node cards connected by centered animated `>>=` flow conduits (zero empty voids).
    private var ensoVerticalSingleColumnPipeline: some View {
        VStack(spacing: 0) {
            ensoNode1
            ensoVerticalSignalConnector(isValid: node1Value.isValid)
            ensoNode2
            ensoVerticalSignalConnector(isValid: node2Value.isValid)
            ensoNode3
            ensoVerticalSignalConnector(isValid: node3Value.isValid)
            ensoNode4
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func ensoVerticalSignalConnector(isValid: Bool) -> some View {
        let strokeColor: Color = isValid ? palette.verified : palette.fault
        let pillBg: Color = isValid ? palette.verifiedTint : palette.faultTint
        let pillBorder: Color = isValid ? palette.verified.opacity(0.42) : palette.fault.opacity(0.48)

        return ZStack {
            // Centered vertical flow wire (solid vibrant Emerald when valid, dashed Vermilion when short-circuited)
            Canvas { context, size in
                let midX = size.width * 0.5
                var line = Path()
                line.move(to: CGPoint(x: midX, y: 0))
                line.addLine(to: CGPoint(x: midX, y: size.height - 6))
                let style = isValid
                    ? StrokeStyle(lineWidth: 2.2, lineCap: .round)
                    : StrokeStyle(lineWidth: 2.0, lineCap: .round, dash: [4, 3.5])
                context.stroke(line, with: .color(strokeColor.opacity(isValid ? 0.78 : 0.72)), style: style)

                // Crisp downward arrowhead tip at bottom of connector
                var arrow = Path()
                arrow.move(to: CGPoint(x: midX - 4.5, y: size.height - 9.5))
                arrow.addLine(to: CGPoint(x: midX, y: size.height - 3.5))
                arrow.addLine(to: CGPoint(x: midX + 4.5, y: size.height - 9.5))
                context.stroke(
                    arrow,
                    with: .color(strokeColor),
                    style: StrokeStyle(lineWidth: 2.0, lineCap: .round, lineJoin: .round)
                )
            }
            .allowsHitTesting(false)

            // Centered `>>=` bind pill badge
            Text(isValid ? ">>=" : "× >>=")
                .font(EditorialFonts.scaledCode(10.5, weight: .bold, scale: fontScale))
                .foregroundStyle(strokeColor)
                .padding(.horizontal, 9)
                .padding(.vertical, 2.5)
                .background {
                    ZStack {
                        Capsule(style: .continuous)
                            .fill(palette.canvas)
                        Capsule(style: .continuous)
                            .fill(pillBg)
                    }
                }
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(pillBorder, lineWidth: 0.9)
                )
                .offset(y: -2)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 36)
        .animation(
            EditorialMotion.resolve(EditorialMotion.heroMorph, reduceMotion: reduceMotion),
            value: isValid
        )
        .accessibilityHidden(true)
    }

    private var ensoFourColumnGraph: some View {
        let nodeGap: CGFloat = 24
        let h = ensoNodeHeight
        return HStack(alignment: .top, spacing: nodeGap) {
            ensoNode1.frame(maxWidth: .infinity, minHeight: h, maxHeight: h)
            ensoNode2.frame(maxWidth: .infinity, minHeight: h, maxHeight: h)
            ensoNode3.frame(maxWidth: .infinity, minHeight: h, maxHeight: h)
            ensoNode4.frame(maxWidth: .infinity, minHeight: h, maxHeight: h)
        }
        .background {
            EnsoWireCanvas(
                isFourColumn: true,
                nodeHeight: h,
                nodeGap: nodeGap,
                rowGap: 0,
                wire1Valid: node1Value.isValid,
                wire2Valid: node2Value.isValid,
                wire3Valid: node3Value.isValid,
                palette: palette,
                signalProgress: signalProgress
            )
            .allowsHitTesting(false)
        }
    }

    private var ensoTwoByTwoGraph: some View {
        let nodeGap: CGFloat = 22
        let rowGap: CGFloat = 42
        let h = ensoNodeHeight
        return VStack(alignment: .leading, spacing: rowGap) {
            HStack(alignment: .top, spacing: nodeGap) {
                ensoNode1.frame(maxWidth: .infinity, minHeight: h, maxHeight: h)
                ensoNode2.frame(maxWidth: .infinity, minHeight: h, maxHeight: h)
            }
            HStack(alignment: .top, spacing: nodeGap) {
                ensoNode3.frame(maxWidth: .infinity, minHeight: h, maxHeight: h)
                ensoNode4.frame(maxWidth: .infinity, minHeight: h, maxHeight: h)
            }
        }
        .background {
            EnsoWireCanvas(
                isFourColumn: false,
                nodeHeight: h,
                nodeGap: nodeGap,
                rowGap: rowGap,
                wire1Valid: node1Value.isValid,
                wire2Valid: node2Value.isValid,
                wire3Valid: node3Value.isValid,
                palette: palette,
                signalProgress: signalProgress
            )
            .allowsHitTesting(false)
        }
    }

    private var ensoNode1: some View {
        let validTitle = mode == .maybe ? "Just" : "Right"
        let failTitle = mode == .maybe ? "Nothing" : "Left"
        let state: EnsoNodeVisualState = node1Value.isValid ? .active : .faultOrigin

        return ensoNodeShell(
            index: "01",
            title: "输入",
            visualState: state,
            statusPillText: node1Value.isValid ? nil : "空值源头",
            preview: node1Value.formatted(mode: mode),
            previewTone: node1Value.isValid ? .accent : .fault
        ) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 4) {
                    ensoMiniToggle(title: validTitle, active: inputIsPresent, tone: .accent) {
                        StudioHaptics.selection()
                        EditorialMotion.perform(EditorialMotion.heroMorph, reduceMotion: reduceMotion) {
                            inputIsPresent = true
                        }
                        triggerSignalPulse()
                    }
                    ensoMiniToggle(title: failTitle, active: !inputIsPresent, tone: .fault) {
                        StudioHaptics.selection()
                        EditorialMotion.perform(EditorialMotion.heroMorph, reduceMotion: reduceMotion) {
                            inputIsPresent = false
                        }
                        triggerSignalPulse()
                    }
                }

                StudioPrecisionScrubber(
                    label: "Int",
                    valueText: "\(inputInt)",
                    value: $inputInt,
                    range: -6...18,
                    accentColor: palette.accent,
                    isDisabled: !inputIsPresent,
                    accessibilityLabel: "输入整数值"
                ) { _ in
                    triggerSignalPulse()
                }
            }
        }
    }

    private var ensoNode2: some View {
        let shortCircuited = !node1Value.isValid
        let state: EnsoNodeVisualState = shortCircuited ? .shortCircuitSkipped : .active

        return ensoNodeShell(
            index: "02",
            title: "纯映射 fmap",
            visualState: state,
            statusPillText: shortCircuited ? "短路跳过" : nil,
            preview: node2Value.formatted(mode: mode),
            previewTone: node2Value.isValid ? .accent : .fault
        ) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 5), GridItem(.flexible(), spacing: 5)], spacing: 5) {
                ForEach(EnsoPureMap.allCases) { fn in
                    let selected = selectedMap == fn
                    Button {
                        StudioHaptics.selection()
                        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                            selectedMap = fn
                        }
                        triggerSignalPulse()
                    } label: {
                        Text(fn.haskellCode)
                            .font(EditorialFonts.scaledCode(12, weight: selected ? .bold : .medium, scale: fontScale))
                            .foregroundStyle(selected ? palette.tintedSelectionInk : palette.ink)
                            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
                            .background(
                                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                    .fill(selected ? palette.tintedSelectionFill : palette.codeWell)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                    .strokeBorder(
                                        selected ? palette.tintedSelectionBorder : palette.hairline,
                                        lineWidth: selected ? 1.0 : 0.75
                                    )
                            )
                    }
                    .buttonStyle(StudioTactileButtonStyle())
                    .accessibilityLabel("选择映射函数 \(fn.haskellCode)")
                }
            }
        }
    }

    private var ensoNode3: some View {
        let upstreamFailed = !node2Value.isValid
        let localFailed = !upstreamFailed && divisor == 0
        let state: EnsoNodeVisualState = {
            if upstreamFailed { return .shortCircuitSkipped }
            if localFailed { return .faultOrigin }
            return .active
        }()
        let pillText: String? = {
            if upstreamFailed { return "短路跳过" }
            if localFailed { return "除零短路" }
            return nil
        }()

        return ensoNodeShell(
            index: "03",
            title: "安全绑定 >>=",
            visualState: state,
            statusPillText: pillText,
            preview: node3Value.formatted(mode: mode),
            previewTone: node3Value.isValid ? .accent : .fault
        ) {
            StudioPrecisionScrubber(
                label: "safeDiv",
                valueText: divisor == 0 ? "d = 0 !" : "d = \(divisor)",
                value: $divisor,
                range: 0...6,
                accentColor: divisor == 0 ? palette.fault : palette.accent,
                isDisabled: upstreamFailed,
                accessibilityLabel: "除数参数"
            ) { _ in
                triggerSignalPulse()
            }
        }
    }

    private var ensoNode4: some View {
        let isValid = node3Value.isValid
        let state: EnsoNodeVisualState = isValid ? .terminalSuccess : .terminalFault

        return ensoNodeShell(
            index: "04",
            title: "输出",
            visualState: state,
            statusPillText: isValid ? nil : "短路终态",
            preview: mode.typeSignature,
            previewTone: .neutral
        ) {
            Text(node3Value.formatted(mode: mode))
                .font(EditorialFonts.scaledCode(19, weight: .bold, scale: fontScale).monospacedDigit())
                .foregroundStyle(isValid ? palette.verified : palette.fault)
                .contentTransition(.numericText())
                .animation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion), value: node3Value)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func ensoNodeShell<Content: View>(
        index: String,
        title: String,
        visualState: EnsoNodeVisualState,
        statusPillText: String?,
        preview: String,
        previewTone: EditorialBadgeTone,
        @ViewBuilder content: () -> Content
    ) -> some View {
        let isSkipped = visualState == .shortCircuitSkipped
        let isFault = visualState.isFaultRelated
        let isSuccess = visualState == .terminalSuccess

        let cardFill: Color = {
            if isSkipped { return palette.antiPatternSurface.opacity(palette.isDark ? 0.85 : 0.72) }
            if isFault { return palette.antiPatternSurface }
            if isSuccess { return palette.idiomaticSurface }
            return palette.folio
        }()

        let borderColor: Color = {
            if isSkipped { return palette.fault.opacity(0.46) }
            if isFault { return palette.fault.opacity(0.56) }
            if isSuccess { return palette.verified.opacity(0.56) }
            return palette.hairline
        }()

        return VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 4) {
                    Text(index)
                        .font(EditorialFonts.scaledCode(10.5, weight: .bold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(isFault ? palette.fault : (isSuccess ? palette.verified : palette.accent))

                    Text(title)
                        .font(EditorialFonts.scaled(
                            13,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        ))
                        .foregroundStyle(isSkipped ? palette.secondaryInk : palette.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.76)

                    Spacer(minLength: 2)

                    if let pill = statusPillText {
                        Text(pill)
                            .font(EditorialFonts.scaled(9.5, weight: .semibold, scale: fontScale))
                            .foregroundStyle(palette.fault)
                            .lineLimit(1)
                            .fixedSize()
                            .padding(.horizontal, 5.5)
                            .padding(.vertical, 2)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(palette.faultTint)
                            )
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(palette.fault.opacity(0.36), lineWidth: 0.6)
                            )
                            .transition(.asymmetric(
                                insertion: .scale(scale: 0.84).combined(with: .opacity),
                                removal: .opacity
                            ))
                    }
                }

                content()
                    .opacity(isSkipped ? 0.42 : 1.0)

                if !isCompactSingleColumn {
                    Spacer(minLength: 0)
                }
            }
            .padding(isCompactSingleColumn ? 14 : 13)
            .frame(maxWidth: .infinity, maxHeight: isCompactSingleColumn ? nil : .infinity, alignment: .topLeading)
            .background {
                if isCompactSingleColumn {
                    let bevelTone: Color = {
                        if isFault { return palette.fault.opacity(palette.isDark ? 0.36 : 0.24) }
                        if isSuccess { return palette.verified.opacity(palette.isDark ? 0.36 : 0.24) }
                        return palette.isDark ? Color(white: 0.14) : Color(red: 0.875, green: 0.863, blue: 0.831)
                    }()
                    ZStack {
                        RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                            .fill(bevelTone)
                            .offset(y: 2.5)

                        RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                            .fill(cardFill)
                    }
                } else {
                    RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                        .fill(cardFill)
                }
            }
            .overlay {
                if isSkipped {
                    RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                        .strokeBorder(
                            borderColor,
                            style: StrokeStyle(lineWidth: 1.05, dash: [5, 3.5])
                        )
                } else {
                    RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                        .strokeBorder(borderColor, lineWidth: isFault || isSuccess ? 1.15 : 0.75)
                }
            }
            .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
            .padding(.bottom, isCompactSingleColumn ? 2.5 : 0)
            .animation(
                EditorialMotion.resolve(EditorialMotion.heroMorph, reduceMotion: reduceMotion),
                value: visualState
            )

            // Signature Enso Live Data Preview Pill directly beneath every node
            HStack(spacing: 5) {
                Circle()
                    .fill(previewDotColor(for: previewTone))
                    .frame(width: 5.5, height: 5.5)

                Text(preview)
                    .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(previewTextColor(for: previewTone))
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.76)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .center)
            .background(
                Capsule(style: .continuous)
                    .fill(previewBackgroundColor(for: previewTone))
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(previewBorderColor(for: previewTone), lineWidth: 0.65)
            )
            .animation(
                EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                value: preview
            )
        }
    }

    private func previewDotColor(for tone: EditorialBadgeTone) -> Color {
        switch tone {
        case .accent: return palette.accent
        case .fault, .warn: return palette.fault
        case .verified: return palette.verified
        case .neutral: return palette.mutedInk
        }
    }

    private func previewTextColor(for tone: EditorialBadgeTone) -> Color {
        switch tone {
        case .accent: return palette.accent
        case .fault, .warn: return palette.fault
        case .verified: return palette.verified
        case .neutral: return palette.secondaryInk
        }
    }

    private func previewBackgroundColor(for tone: EditorialBadgeTone) -> Color {
        switch tone {
        case .accent: return palette.accentTint
        case .fault, .warn: return palette.faultTint
        case .verified: return palette.verifiedTint
        case .neutral: return palette.linen
        }
    }

    private func previewBorderColor(for tone: EditorialBadgeTone) -> Color {
        switch tone {
        case .accent: return palette.accent.opacity(0.28)
        case .fault, .warn: return palette.fault.opacity(0.32)
        case .verified: return palette.verified.opacity(0.32)
        case .neutral: return palette.hairline
        }
    }

    private func ensoMiniToggle(
        title: String,
        active: Bool,
        tone: EditorialBadgeTone,
        action: @escaping () -> Void
    ) -> some View {
        let isFaultTone = (tone == .fault)
        let activeFill = isFaultTone ? palette.faultTint : palette.tintedSelectionFill
        let activeBorder = isFaultTone ? palette.fault.opacity(0.45) : palette.tintedSelectionBorder
        let activeInk = isFaultTone ? palette.fault : palette.tintedSelectionInk
        return Button(action: action) {
            Text(title)
                .font(EditorialFonts.scaledCode(11.5, weight: active ? .bold : .medium, scale: fontScale))
                .foregroundStyle(active ? activeInk : palette.secondaryInk)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
                .background(
                    RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                        .fill(active ? activeFill : palette.codeWell)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                        .strokeBorder(active ? activeBorder : palette.hairline, lineWidth: active ? 1.0 : 0.7)
                )
        }
        .buttonStyle(StudioTactileButtonStyle())
    }

    // MARK: Open Monadic Expression Section

    private var monadicCodeSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(mode == .maybe ? "Monad Maybe" : "Monad (Either String)")
                .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale))
                .foregroundStyle(palette.mutedInk)

            let highlightedMonadic = HaskellSyntaxHighlighter.highlight(
                monadicExpression,
                onDarkWell: true,
                bypassCache: true
            )

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    Text(highlightedMonadic)
                        .font(EditorialFonts.scaledCode(13.5, weight: .medium, scale: fontScale))
                        .fixedSize(horizontal: true, vertical: false)

                    Text("-- => \(node3Value.formatted(mode: mode))")
                        .font(EditorialFonts.scaledCode(13, weight: .bold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(node3Value.isValid ? palette.verified : palette.fault)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .padding(.vertical, 2)

                VStack(alignment: .leading, spacing: 4) {
                    Text(highlightedMonadic)
                        .font(EditorialFonts.scaledCode(13.5, weight: .medium, scale: fontScale))
                        .fixedSize(horizontal: false, vertical: true)

                    Text("-- => \(node3Value.formatted(mode: mode))")
                        .font(EditorialFonts.scaledCode(13, weight: .bold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(node3Value.isValid ? palette.verified : palette.fault)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 2)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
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
}

/// Animatable single-canvas cubic Bézier wire layer with sequential one-shot luminous signal cascade.
/// Computes node geometry directly from Canvas `size` (zero `GeometryReader`).
/// Strictly zero idle loop: renders travelling beads ONLY while `signalProgress` animates between integers.
private struct EnsoWireCanvas: View, Animatable {
    let isFourColumn: Bool
    let nodeHeight: CGFloat
    let nodeGap: CGFloat
    let rowGap: CGFloat
    let wire1Valid: Bool
    let wire2Valid: Bool
    let wire3Valid: Bool
    let palette: EditorialPalette
    var signalProgress: CGFloat

    var animatableData: CGFloat {
        get { signalProgress }
        set { signalProgress = newValue }
    }

    var body: some View {
        Canvas { context, size in
            guard size.width.isFinite, size.width > 40 else { return }

            let portYOffset = (nodeHeight - 36) * 0.5
            let rawFrac = signalProgress - floor(signalProgress)
            let isPulsing = rawFrac > 0.002 && rawFrac < 0.998

            // Sequential staggered wave across Wire 1 -> Wire 2 -> Wire 3
            let wire1Pulse = isPulsing ? segmentProgress(rawFrac, start: 0.00, end: 0.40) : nil
            let wire2Pulse = isPulsing ? segmentProgress(rawFrac, start: 0.28, end: 0.70) : nil
            let wire3Pulse = isPulsing ? segmentProgress(rawFrac, start: 0.58, end: 1.00) : nil

            if isFourColumn {
                let nodeWidth = max(100, (size.width - nodeGap * 3) / 4.0)
                let y = portYOffset

                // Wire 1: Node 1 -> Node 2
                drawHorizontalWire(
                    in: &context,
                    from: CGPoint(x: nodeWidth, y: y),
                    to: CGPoint(x: nodeWidth + nodeGap, y: y),
                    wireColor: wire1Valid ? palette.accent : palette.fault,
                    beadColor: wire1Valid ? palette.accent : palette.fault,
                    dashed: !wire1Valid,
                    pulseT: wire1Pulse
                )

                // Wire 2: Node 2 -> Node 3
                let x2Start = nodeWidth * 2 + nodeGap
                drawHorizontalWire(
                    in: &context,
                    from: CGPoint(x: x2Start, y: y),
                    to: CGPoint(x: x2Start + nodeGap, y: y),
                    wireColor: wire2Valid ? palette.accent : palette.fault,
                    beadColor: wire2Valid ? palette.accent : palette.fault,
                    dashed: !wire2Valid,
                    pulseT: wire2Pulse
                )

                // Wire 3: Node 3 -> Node 4
                let x3Start = nodeWidth * 3 + nodeGap * 2
                drawHorizontalWire(
                    in: &context,
                    from: CGPoint(x: x3Start, y: y),
                    to: CGPoint(x: x3Start + nodeGap, y: y),
                    wireColor: wire3Valid ? palette.verified : palette.fault,
                    beadColor: wire3Valid ? palette.verified : palette.fault,
                    dashed: !wire3Valid,
                    pulseT: wire3Pulse
                )
            } else {
                let nodeWidth = max(120, (size.width - nodeGap) / 2.0)
                let yRow1 = portYOffset
                let yRow2 = nodeHeight + rowGap + portYOffset

                // Node 1 -> Node 2
                drawHorizontalWire(
                    in: &context,
                    from: CGPoint(x: nodeWidth, y: yRow1),
                    to: CGPoint(x: nodeWidth + nodeGap, y: yRow1),
                    wireColor: wire1Valid ? palette.accent : palette.fault,
                    beadColor: wire1Valid ? palette.accent : palette.fault,
                    dashed: !wire1Valid,
                    pulseT: wire1Pulse
                )

                // S-Curve: Node 2 bottom-center -> Node 3 top-center
                let sStart = CGPoint(x: nodeWidth * 1.5 + nodeGap, y: nodeHeight + 6)
                let sEnd = CGPoint(x: nodeWidth * 0.5, y: nodeHeight + rowGap - 6)
                drawSCurveWire(
                    in: &context,
                    from: sStart,
                    to: sEnd,
                    wireColor: wire2Valid ? palette.accent : palette.fault,
                    beadColor: wire2Valid ? palette.accent : palette.fault,
                    dashed: !wire2Valid,
                    pulseT: wire2Pulse
                )

                // Node 3 -> Node 4
                drawHorizontalWire(
                    in: &context,
                    from: CGPoint(x: nodeWidth, y: yRow2),
                    to: CGPoint(x: nodeWidth + nodeGap, y: yRow2),
                    wireColor: wire3Valid ? palette.verified : palette.fault,
                    beadColor: wire3Valid ? palette.verified : palette.fault,
                    dashed: !wire3Valid,
                    pulseT: wire3Pulse
                )
            }
        }
    }

    private func segmentProgress(_ phase: CGFloat, start: CGFloat, end: CGFloat) -> CGFloat? {
        guard phase >= start && phase <= end else { return nil }
        return (phase - start) / max(0.001, end - start)
    }

    private func drawHorizontalWire(
        in context: inout GraphicsContext,
        from start: CGPoint,
        to end: CGPoint,
        wireColor: Color,
        beadColor: Color,
        dashed: Bool,
        pulseT: CGFloat?
    ) {
        let midX = (start.x + end.x) * 0.5
        let c1 = CGPoint(x: midX, y: start.y)
        let c2 = CGPoint(x: midX, y: end.y)
        drawCubicWire(
            in: &context,
            p0: start,
            c1: c1,
            c2: c2,
            p3: end,
            wireColor: wireColor,
            beadColor: beadColor,
            dashed: dashed,
            pulseT: pulseT
        )
    }

    private func drawSCurveWire(
        in context: inout GraphicsContext,
        from start: CGPoint,
        to end: CGPoint,
        wireColor: Color,
        beadColor: Color,
        dashed: Bool,
        pulseT: CGFloat?
    ) {
        let midY = (start.y + end.y) * 0.5
        let c1 = CGPoint(x: start.x, y: midY)
        let c2 = CGPoint(x: end.x, y: midY)
        drawCubicWire(
            in: &context,
            p0: start,
            c1: c1,
            c2: c2,
            p3: end,
            wireColor: wireColor,
            beadColor: beadColor,
            dashed: dashed,
            pulseT: pulseT
        )
    }

    private func drawCubicWire(
        in context: inout GraphicsContext,
        p0: CGPoint,
        c1: CGPoint,
        c2: CGPoint,
        p3: CGPoint,
        wireColor: Color,
        beadColor: Color,
        dashed: Bool,
        pulseT: CGFloat?
    ) {
        var path = Path()
        path.move(to: p0)
        path.addCurve(to: p3, control1: c1, control2: c2)

        // Subtle energized rail wash while pulse traverses this segment
        if let t = pulseT {
            let energy = Double(sin(min(max(t, 0), 1) * .pi))
            context.stroke(
                path,
                with: .color(beadColor.opacity(0.20 * energy)),
                style: StrokeStyle(lineWidth: 6.0, lineCap: .round)
            )
        }

        let style = dashed
            ? StrokeStyle(lineWidth: 1.9, lineCap: .round, dash: [5.5, 4.5])
            : StrokeStyle(lineWidth: 2.15, lineCap: .round)
        context.stroke(path, with: .color(wireColor.opacity(dashed ? 0.78 : 0.88)), style: style)

        // Clean architectural socket dots
        let r: CGFloat = 3.1
        context.fill(Path(ellipseIn: CGRect(x: p0.x - r, y: p0.y - r, width: r * 2, height: r * 2)), with: .color(wireColor))
        context.fill(Path(ellipseIn: CGRect(x: p3.x - r, y: p3.y - r, width: r * 2, height: r * 2)), with: .color(wireColor))

        // Living luminous signal bead gliding along exact cubic Bézier trajectory
        if let t = pulseT {
            let clampedT = min(max(t, 0), 1)
            let edgeFade = Double(sin(clampedT * .pi))

            // Departure & arrival socket halo blooms
            if clampedT < 0.28 {
                let depFrac = clampedT / 0.28
                let ringR = 3.5 + 5.0 * depFrac
                context.stroke(
                    Path(ellipseIn: CGRect(x: p0.x - ringR, y: p0.y - ringR, width: ringR * 2, height: ringR * 2)),
                    with: .color(beadColor.opacity(0.45 * Double(1.0 - depFrac))),
                    style: StrokeStyle(lineWidth: 1.2)
                )
            }
            if clampedT > 0.72 {
                let arrFrac = (clampedT - 0.72) / 0.28
                let ringR = 3.5 + 5.5 * arrFrac
                context.stroke(
                    Path(ellipseIn: CGRect(x: p3.x - ringR, y: p3.y - ringR, width: ringR * 2, height: ringR * 2)),
                    with: .color(beadColor.opacity(0.50 * Double(1.0 - arrFrac))),
                    style: StrokeStyle(lineWidth: 1.25)
                )
            }

            // 10-step tapered luminous comet trail
            let trailSteps = 10
            let trailSpan: CGFloat = 0.40
            for i in 0..<trailSteps {
                let f0 = max(0, clampedT - trailSpan * CGFloat(trailSteps - i) / CGFloat(trailSteps))
                let f1 = max(0, clampedT - trailSpan * CGFloat(trailSteps - i - 1) / CGFloat(trailSteps))
                guard f1 > f0 else { continue }
                var seg = Path()
                seg.move(to: cubicBezierPoint(t: f0, p0: p0, c1: c1, c2: c2, p3: p3))
                seg.addLine(to: cubicBezierPoint(t: f1, p0: p0, c1: c1, c2: c2, p3: p3))
                let ratio = Double(i + 1) / Double(trailSteps)
                let easedRatio = ratio * ratio
                context.stroke(
                    seg,
                    with: .color(beadColor.opacity(0.78 * easedRatio * max(0.35, edgeFade))),
                    style: StrokeStyle(lineWidth: 2.2 + CGFloat(ratio) * 1.8, lineCap: .round)
                )
            }

            let head = cubicBezierPoint(t: clampedT, p0: p0, c1: c1, c2: c2, p3: p3)

            // Restrained luminous halo (zero harsh glare)
            let haloR: CGFloat = 7.6
            context.fill(
                Path(ellipseIn: CGRect(x: head.x - haloR, y: head.y - haloR, width: haloR * 2, height: haloR * 2)),
                with: .color(beadColor.opacity(0.22 * max(0.35, edgeFade)))
            )

            // Crisp solid signal bead
            let coreR: CGFloat = 3.9
            context.fill(
                Path(ellipseIn: CGRect(x: head.x - coreR, y: head.y - coreR, width: coreR * 2, height: coreR * 2)),
                with: .color(beadColor)
            )

            // Crisp center pinpoint
            let pinR: CGFloat = 1.5
            context.fill(
                Path(ellipseIn: CGRect(x: head.x - pinR, y: head.y - pinR, width: pinR * 2, height: pinR * 2)),
                with: .color(palette.accentForeground.opacity(0.92))
            )
        }
    }

    private func cubicBezierPoint(
        t: CGFloat,
        p0: CGPoint,
        c1: CGPoint,
        c2: CGPoint,
        p3: CGPoint
    ) -> CGPoint {
        let u = 1.0 - t
        let tt = t * t
        let uu = u * u
        let uuu = uu * u
        let ttt = tt * t
        let x = uuu * p0.x + 3 * uu * t * c1.x + 3 * u * tt * c2.x + ttt * p3.x
        let y = uuu * p0.y + 3 * uu * t * c1.y + 3 * u * tt * c2.y + ttt * p3.y
        return CGPoint(x: x, y: y)
    }
}

// MARK: - ====================================================================
// MARK: - INSTRUMENT 3: STRUDEL RHYTHM (Single Signature 16-Step Radial Wheel)
// MARK: - ====================================================================

private enum RhythmVoice: Int, CaseIterable, Identifiable, Hashable, Sendable {
    case kick = 0
    case snare = 1
    case hat = 2
    case rim = 3

    var id: Int { rawValue }

    var codeLabel: String {
        switch self {
        case .kick: return "bd"
        case .snare: return "sn"
        case .hat: return "hh"
        case .rim: return "rm"
        }
    }

    var chineseName: String {
        switch self {
        case .kick: return "底鼓"
        case .snare: return "军鼓"
        case .hat: return "踩镲"
        case .rim: return "木鱼"
        }
    }

    /// The 3 primary accent brushes for direct radial wheel editing.
    static let wheelBrushes: [RhythmVoice] = [.kick, .snare, .rim]
}

/// Single calibrated signature Haskell/Tidal groove (eliminates redundant preset style tabs).
private enum StrudelSignaturePattern {
    static let tidalPattern: String = "bd hh sn hh [bd,hh] hh sn hh"

    static let baseSteps: [Set<RhythmVoice>] = [
        [.kick], [], [.hat], [],
        [.snare], [], [.hat], [],
        [.kick, .hat], [], [.hat], [],
        [.snare], [], [.hat], []
    ]
}

private enum StrudelTransform: String, CaseIterable, Identifiable, Hashable, Sendable {
    case fast2
    case rev
    case every2Rev
    case shift2
    case maskEven
    case euclid5

    var id: String { rawValue }

    var haskellCode: String {
        switch self {
        case .fast2: return "fast 2"
        case .rev: return "rev"
        case .every2Rev: return "every 2 rev"
        case .shift2: return "(2/16 ~>)"
        case .maskEven: return "mask even"
        case .euclid5: return "euclid 5 16"
        }
    }

    var shortCaption: String {
        switch self {
        case .fast2: return "倍速"
        case .rev: return "倒放"
        case .every2Rev: return "偶周倒放"
        case .shift2: return "移相 +2"
        case .maskEven: return "偶步掩码"
        case .euclid5: return "欧几里得"
        }
    }

    func apply(to steps: [Set<RhythmVoice>], cycleIndex: Int) -> [Set<RhythmVoice>] {
        guard steps.count == 16 else { return steps }

        switch self {
        case .fast2:
            return (0..<16).map { i in
                let srcA = (i * 2) % 16
                let srcB = (srcA + 1) % 16
                return steps[srcA].union(steps[srcB])
            }
        case .rev:
            return Array(steps.reversed())
        case .every2Rev:
            return (cycleIndex % 2 == 1) ? Array(steps.reversed()) : steps
        case .shift2:
            return (0..<16).map { i in
                steps[(i - 2 + 16) % 16]
            }
        case .maskEven:
            return (0..<16).map { i in
                (i % 2 == 0) ? steps[i] : []
            }
        case .euclid5:
            // Deterministic Bjorklund Euclidean rhythm E(5, 16) -> steps 0, 3, 6, 10, 13
            let euclidIndices: Set<Int> = [0, 3, 6, 10, 13]
            return (0..<16).map { i in
                var cell = steps[i]
                if euclidIndices.contains(i) {
                    cell.insert(.rim)
                }
                return cell
            }
        }
    }
}

/// Safe, zero-dependency pure-Swift procedural percussion synthesizer (`AVAudioEngine`).
/// Strictly STOPPED by default, initialized lazily off-main-actor on a dedicated serial audio queue
/// only when the user explicitly taps Play, and torn down immediately on Pause / disappear / background / workspace switch.
@MainActor
private final class StudioRhythmAudioEngine {
    /// Accessed exclusively on `audioQueue`.
    private final class AudioCore: @unchecked Sendable {
        var engine: AVAudioEngine?
        var playerNodes: [RhythmVoice: AVAudioPlayerNode] = [:]
        var buffers: [RhythmVoice: AVAudioPCMBuffer] = [:]
        var isRunning: Bool = false
    }

    private let audioQueue = DispatchQueue(label: "com.haskelllearning.audio.rhythm", qos: .userInitiated)
    private let core = AudioCore()
    private let generationLock = OSAllocatedUnfairLock(initialState: UInt64(0))
    private var isDesiredActive: Bool = false

    deinit {
        generationLock.withLock { $0 &+= 1 }
        let coreRef = core
        audioQueue.async {
            for node in coreRef.playerNodes.values {
                node.stop()
            }
            coreRef.engine?.stop()
            coreRef.engine?.reset()
            coreRef.engine = nil
            coreRef.playerNodes.removeAll()
            coreRef.buffers.removeAll()
            coreRef.isRunning = false
        }
    }

    func prepareAndStartIfPossible() {
        guard !isDesiredActive else { return }
        isDesiredActive = true
        let startGen = generationLock.withLock { gen -> UInt64 in
            gen &+= 1
            return gen
        }

        let coreRef = core
        let genLock = generationLock
        audioQueue.async {
            guard genLock.withLock({ $0 }) == startGen else { return }
            guard !coreRef.isRunning else { return }

            do {
                let session = AVAudioSession.sharedInstance()
                try session.setCategory(.ambient, options: [.mixWithOthers])
                try session.setActive(true, options: [])
            } catch {
                // Gracefully degrade on Simulator or restricted audio routes without stalling UI
            }

            guard genLock.withLock({ $0 }) == startGen else { return }

            let newEngine = AVAudioEngine()
            guard let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1) else {
                return
            }

            var nodes: [RhythmVoice: AVAudioPlayerNode] = [:]
            var synthesized: [RhythmVoice: AVAudioPCMBuffer] = [:]

            for voice in RhythmVoice.allCases {
                guard genLock.withLock({ $0 }) == startGen else {
                    newEngine.stop()
                    newEngine.reset()
                    return
                }
                let node = AVAudioPlayerNode()
                newEngine.attach(node)
                newEngine.connect(node, to: newEngine.mainMixerNode, format: format)
                nodes[voice] = node
                if let buffer = Self.synthesizeBuffer(for: voice, format: format) {
                    synthesized[voice] = buffer
                }
            }

            newEngine.mainMixerNode.outputVolume = 0.55

            do {
                guard genLock.withLock({ $0 }) == startGen else {
                    newEngine.stop()
                    newEngine.reset()
                    return
                }
                newEngine.prepare()
                try newEngine.start()
                // Guard against a stop/background race that arrived while AVAudioEngine.start() ran
                guard genLock.withLock({ $0 }) == startGen else {
                    newEngine.stop()
                    newEngine.reset()
                    return
                }
                for node in nodes.values {
                    node.play()
                }
                coreRef.engine = newEngine
                coreRef.playerNodes = nodes
                coreRef.buffers = synthesized
                coreRef.isRunning = true
            } catch {
                // Simulator without audio device: release cleanly and allow visual-only playback
                newEngine.stop()
                newEngine.reset()
                coreRef.engine = nil
                coreRef.playerNodes.removeAll()
                coreRef.buffers.removeAll()
                coreRef.isRunning = false
            }
        }
    }

    func trigger(_ voices: Set<RhythmVoice>) {
        guard isDesiredActive, !voices.isEmpty else { return }
        let expectedGen = generationLock.withLock { $0 }
        let coreRef = core
        let genLock = generationLock

        audioQueue.async {
            guard genLock.withLock({ $0 }) == expectedGen, coreRef.isRunning else { return }
            for voice in voices {
                guard let node = coreRef.playerNodes[voice], let buffer = coreRef.buffers[voice] else { continue }
                if !node.isPlaying {
                    node.play()
                }
                node.scheduleBuffer(buffer, at: nil, options: .interrupts, completionHandler: nil)
            }
        }
    }

    func stopAndRelease() {
        isDesiredActive = false
        generationLock.withLock { $0 &+= 1 }
        let coreRef = core
        audioQueue.async {
            for node in coreRef.playerNodes.values {
                node.stop()
            }
            coreRef.engine?.stop()
            coreRef.engine?.reset()
            coreRef.engine = nil
            coreRef.playerNodes.removeAll()
            coreRef.buffers.removeAll()
            coreRef.isRunning = false
        }
    }

    private nonisolated static func synthesizeBuffer(for voice: RhythmVoice, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let sampleRate = format.sampleRate
        let duration: Double = {
            switch voice {
            case .kick: return 0.145
            case .snare: return 0.095
            case .hat: return 0.040
            case .rim: return 0.075
            }
        }()
        let frameCount = AVAudioFrameCount(sampleRate * duration)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else { return nil }
        buffer.frameLength = frameCount
        guard let channel = buffer.floatChannelData?[0] else { return nil }

        var rngState: UInt32 = 0x5EED_1234
        func nextNoise() -> Float {
            rngState = rngState &* 1664525 &+ 1013904223
            let normalized = Float(rngState >> 9) / Float(1 << 23)
            return (normalized * 2.0) - 1.0
        }

        var phase: Double = 0
        for i in 0..<Int(frameCount) {
            let t = Double(i) / sampleRate
            let sample: Float
            switch voice {
            case .kick:
                let freq = 46.0 + 96.0 * exp(-t * 36.0)
                phase += (2.0 * .pi * freq) / sampleRate
                let env = Float(exp(-t * 24.0))
                sample = sin(Float(phase)) * env * 0.72
            case .snare:
                let env = Float(exp(-t * 38.0))
                let body = sin(Float(2.0 * .pi * 188.0 * t)) * Float(exp(-t * 48.0)) * 0.30
                let noise = nextNoise() * env * 0.36
                sample = body + noise
            case .hat:
                let env = Float(exp(-t * 88.0))
                let shimmer = sin(Float(2.0 * .pi * 6420.0 * t)) * 0.12
                sample = (nextNoise() * 0.22 + shimmer) * env
            case .rim:
                // Minimalist marimba / woodblock chime
                let env = Float(exp(-t * 42.0))
                let f1 = sin(Float(2.0 * .pi * 660.0 * t))
                let f2 = sin(Float(2.0 * .pi * 1320.0 * t)) * 0.25
                sample = (f1 + f2) * env * 0.42
            }
            // Gentle 2ms fade-in prevents clicks
            let fadeIn = Float(min(1.0, t / 0.002))
            channel[i] = sample * fadeIn
        }
        return buffer
    }
}

/// Isolated 60/120fps playback & wheel pulse state observed ONLY by `StrudelCycleWheelStage`,
/// `StrudelCycleIndicatorPill`, and `StrudelPlayToggleButton` — guarantees ZERO parent view
/// invalidations across the scrolling workspace while playing or scrolling.
@MainActor
@Observable
private final class StrudelPlaybackState {
    var isPlaying: Bool = false
    var currentStep: Int = 0
    var currentCycle: Int = 0
    var sweepSteps: CGFloat = 0
    var beatPulseProgress: CGFloat = 0
    var tappedStepIndex: Int? = nil
    var tapPulseProgress: CGFloat = 0
    var previewCycleIndex: Int = 0

    @ObservationIgnored private var stepTask: Task<Void, Never>? = nil
    @ObservationIgnored private let audioEngine = StudioRhythmAudioEngine()
    @ObservationIgnored private var liveCycle1Steps: [Set<RhythmVoice>] = StrudelSignaturePattern.baseSteps
    @ObservationIgnored private var liveCycle2Steps: [Set<RhythmVoice>] = StrudelSignaturePattern.baseSteps
    @ObservationIgnored var bpm: Int = 116
    @ObservationIgnored var reduceMotion: Bool = false

    /// Active displayed cycle (`0` = C1, `1` = C2). Auto-switches during playback; user-selectable when paused.
    var activeCycleIndex: Int {
        isPlaying ? (currentCycle % 2) : previewCycleIndex
    }

    func syncPattern(cycle1: [Set<RhythmVoice>], cycle2: [Set<RhythmVoice>], bpm: Int, reduceMotion: Bool) {
        self.liveCycle1Steps = cycle1
        self.liveCycle2Steps = cycle2
        self.bpm = bpm
        self.reduceMotion = reduceMotion
    }

    func selectPreviewCycle(_ index: Int) {
        let clamped = index % 2 == 0 ? 0 : 1
        guard previewCycleIndex != clamped else { return }
        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
            previewCycleIndex = clamped
        }
    }

    func triggerTapPulse(stepIndex: Int) {
        tappedStepIndex = stepIndex
        guard !reduceMotion else { return }
        let nextPulse = floor(tapPulseProgress) + 1.0
        withAnimation(.easeOut(duration: 0.44)) {
            tapPulseProgress = nextPulse
        }
    }

    func start() {
        stop()
        audioEngine.prepareAndStartIfPossible()
        isPlaying = true
        currentStep = 0
        currentCycle = 0
        sweepSteps = 0

        stepTask = Task { @MainActor [weak self] in
            var totalSteps = 0
            while !Task.isCancelled {
                guard let self, self.isPlaying else { break }
                let step = totalSteps % 16
                let cycle = totalSteps / 16
                self.currentStep = step
                self.currentCycle = cycle

                let activeSteps = (cycle % 2 == 0) ? self.liveCycle1Steps : self.liveCycle2Steps
                let voices = activeSteps.indices.contains(step) ? activeSteps[step] : []
                self.audioEngine.trigger(voices)

                let stepSeconds = 60.0 / Double(max(self.bpm, 60)) / 4.0
                if !self.reduceMotion {
                    withAnimation(.linear(duration: stepSeconds)) {
                        self.sweepSteps = CGFloat(totalSteps + 1)
                    }
                    if !voices.isEmpty {
                        let nextBeat = floor(self.beatPulseProgress) + 1.0
                        withAnimation(.easeOut(duration: min(stepSeconds * 1.65, 0.26))) {
                            self.beatPulseProgress = nextBeat
                        }
                    }
                } else {
                    self.sweepSteps = CGFloat(totalSteps)
                }

                let sleepNanos = UInt64(stepSeconds * 1_000_000_000)
                try? await Task.sleep(nanoseconds: sleepNanos)
                guard !Task.isCancelled else { break }

                totalSteps += 1
            }
        }
    }

    func stop() {
        stepTask?.cancel()
        stepTask = nil
        isPlaying = false

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            sweepSteps = CGFloat(currentStep)
            beatPulseProgress = floor(beatPulseProgress)
        }
        audioEngine.stopAndRelease()
    }
}

public struct StrudelRhythmLabView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.studioPlaygroundWidth) private var playgroundWidth
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var baseSteps: [Set<RhythmVoice>] = StrudelSignaturePattern.baseSteps
    @State private var selectedBrushVoice: RhythmVoice = .kick
    @State private var activeTransforms: [StrudelTransform] = [.every2Rev, .euclid5]
    @State private var bpm: Int = 116

    /// Strictly isolated from parent `body` reads: only leaf wheel/cycle/play controls observe `playback`.
    @State private var playback = StrudelPlaybackState()

    public init() {}

    private var isWideLandscape: Bool {
        playgroundWidth >= 900 && horizontalSizeClass != .compact
    }

    private var compactWheelDiameter: CGFloat {
        if playgroundWidth > 0 && playgroundWidth < 430 {
            return min(268, max(210, playgroundWidth - 64))
        }
        return 276
    }

    private var isPatternCustomized: Bool {
        baseSteps != StrudelSignaturePattern.baseSteps
    }

    private var cycle1Steps: [Set<RhythmVoice>] {
        evaluateCycle(index: 0)
    }

    private var cycle2Steps: [Set<RhythmVoice>] {
        evaluateCycle(index: 1)
    }

    private var formattedBasePattern: String {
        guard isPatternCustomized else {
            return StrudelSignaturePattern.tidalPattern
        }
        let allOddsEmpty = stride(from: 1, to: 16, by: 2).allSatisfy { baseSteps[$0].isEmpty }
        let indices = allOddsEmpty ? Array(stride(from: 0, to: 16, by: 2)) : Array(0..<16)
        return indices.map { idx in
            let cell = baseSteps[idx]
            if cell.isEmpty { return "~" }
            let sorted = cell.sorted { $0.rawValue < $1.rawValue }.map(\.codeLabel)
            if sorted.count == 1 { return sorted[0] }
            return "[\(sorted.joined(separator: ","))]"
        }.joined(separator: " ")
    }

    private var tidalExpression: String {
        let base = "sound \"\(formattedBasePattern)\""
        guard !activeTransforms.isEmpty else { return base }
        let chain = activeTransforms.reversed().map(\.haskellCode).joined(separator: " . ")
        return "\(chain) $ \(base)"
    }

    public var body: some View {
        let c1 = cycle1Steps
        let c2 = cycle2Steps
        let hasEvery2Rev = activeTransforms.contains(.every2Rev)

        Group {
            if isWideLandscape {
                HStack(alignment: .top, spacing: 26) {
                    wheelInstrumentColumn(
                        wheelDiameter: 304,
                        cycle1: c1,
                        cycle2: c2,
                        hasEvery2Rev: hasEvery2Rev
                    )
                    .frame(width: 368, alignment: .top)

                    Rectangle()
                        .fill(palette.hairline)
                        .frame(width: 0.5)

                    VStack(alignment: .leading, spacing: 18) {
                        transformCombinatorSection
                        HairlineDivider()
                        tidalExpressionSection(hasEvery2Rev: hasEvery2Rev)
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
            } else {
                VStack(alignment: .leading, spacing: 18) {
                    wheelInstrumentColumn(
                        wheelDiameter: compactWheelDiameter,
                        cycle1: c1,
                        cycle2: c2,
                        hasEvery2Rev: hasEvery2Rev
                    )
                    HairlineDivider()
                    transformCombinatorSection
                    HairlineDivider()
                    tidalExpressionSection(hasEvery2Rev: hasEvery2Rev)
                }
            }
        }
        .onAppear {
            syncPlaybackConfig()
        }
        .onChange(of: baseSteps) { _, _ in
            syncPlaybackConfig()
        }
        .onChange(of: activeTransforms) { _, _ in
            syncPlaybackConfig()
        }
        .onChange(of: bpm) { _, _ in
            syncPlaybackConfig()
        }
        .onChange(of: reduceMotion) { _, _ in
            syncPlaybackConfig()
        }
        .onDisappear {
            playback.stop()
        }
        .background(ReductionActiveModeAudioGuard { playback.stop() })
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { playback.stop() }
        }
        .onChange(of: store.reductionSubmode) { _, mode in
            if mode != .playgrounds { playback.stop() }
        }
        .onChange(of: store.selectedPlayground) { _, kind in
            if kind != .strudelRhythm { playback.stop() }
        }
    }

    // MARK: Left Column — Single Signature 16-Step Radial Rhythm Wheel + Hardware Transport

    private func wheelInstrumentColumn(
        wheelDiameter: CGFloat,
        cycle1: [Set<RhythmVoice>],
        cycle2: [Set<RhythmVoice>],
        hasEvery2Rev: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            // Crisp single-line header with inline C1 / C2 cycle indicator pill + subtle reset when customized
            HStack(spacing: 8) {
                Text("16 步周期环")
                    .font(EditorialFonts.scaledCardTitle(fontScale))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)

                StrudelCycleIndicatorPill(
                    playback: playback,
                    hasCycleVariation: hasEvery2Rev
                )

                Spacer(minLength: 4)

                if isPatternCustomized {
                    StudioResetButton(
                        title: "重置",
                        reduceMotion: reduceMotion,
                        accessibilityLabel: "重置为默认基础节拍"
                    ) {
                        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                            baseSteps = StrudelSignaturePattern.baseSteps
                        }
                    }
                    .transition(.scale(scale: 0.9).combined(with: .opacity))
                }
            }
            .animation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion), value: isPatternCustomized)

            // Isolated 120fps leaf wheel stage
            StrudelCycleWheelStage(
                playback: playback,
                cycle1Steps: cycle1,
                cycle2Steps: cycle2,
                selectedBrushVoice: selectedBrushVoice,
                wheelDiameter: wheelDiameter,
                onTapStep: { stepIndex in
                    toggleStepOnWheel(stepIndex)
                }
            )
            .frame(maxWidth: .infinity, alignment: .center)

            // Tactile voice accent brush selector (kick / snare / rim)
            HStack(spacing: 6) {
                ForEach(RhythmVoice.wheelBrushes) { voice in
                    let isSelected = selectedBrushVoice == voice
                    Button {
                        StudioHaptics.selection()
                        selectedBrushVoice = voice
                    } label: {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(brushSwatchColor(for: voice))
                                .frame(width: 6, height: 6)
                            Text(voice.codeLabel)
                                .font(EditorialFonts.scaledCode(11.5, weight: .bold, scale: fontScale))
                                .lineLimit(1)
                            Text(voice.chineseName)
                                .font(EditorialFonts.scaled(11.5, weight: isSelected ? .bold : .medium, scale: fontScale))
                                .lineLimit(1)
                        }
                        .minimumScaleFactor(0.76)
                        .padding(.horizontal, 4)
                        .foregroundStyle(isSelected ? palette.tintedSelectionInk : palette.ink)
                        .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
                        .background(
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .fill(isSelected ? palette.tintedSelectionFill : palette.elevatedSurface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .strokeBorder(
                                    isSelected ? palette.tintedSelectionBorder : palette.hairline,
                                    lineWidth: isSelected ? 1.0 : 0.75
                                )
                        )
                    }
                    .buttonStyle(StudioTactileButtonStyle())
                    .accessibilityLabel("画笔音色 \(voice.chineseName) \(voice.codeLabel)")
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }

            // Hardware Transport & BPM Strip
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    tempoStepper
                    Spacer(minLength: 4)
                    StrudelPlayToggleButton(playback: playback)
                }

                VStack(alignment: .leading, spacing: 10) {
                    tempoStepper
                    StrudelPlayToggleButton(playback: playback)
                }
            }
        }
    }

    private func brushSwatchColor(for voice: RhythmVoice) -> Color {
        switch voice {
        case .kick: return palette.ink
        case .snare: return palette.accent
        case .rim: return palette.verified
        case .hat: return palette.secondaryInk
        }
    }

    private var tempoStepper: some View {
        HStack(spacing: 1) {
            ForEach([96, 116, 132], id: \.self) { value in
                let selected = bpm == value
                Button {
                    StudioHaptics.selection()
                    bpm = value
                } label: {
                    Text("\(value)")
                        .font(EditorialFonts.scaledCode(11.5, weight: selected ? .bold : .medium, scale: fontScale).monospacedDigit())
                        .foregroundStyle(selected ? palette.tintedSelectionInk : palette.secondaryInk)
                        .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                        .background(
                            Capsule(style: .continuous)
                                .fill(selected ? palette.tintedSelectionFill : Color.clear)
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(selected ? palette.tintedSelectionBorder : Color.clear, lineWidth: 1.0)
                        )
                }
                .buttonStyle(StudioTactileButtonStyle())
                .accessibilityLabel("\(value) BPM")
            }

            Text("BPM")
                .font(EditorialFonts.scaledCode(10, weight: .medium, scale: fontScale))
                .foregroundStyle(palette.mutedInk)
                .padding(.trailing, 8)
        }
        .background(Capsule(style: .continuous).fill(palette.folio))
        .overlay(Capsule(style: .continuous).strokeBorder(palette.hairline, lineWidth: 0.65))
    }

    // MARK: Right Column — Open Composable Pure Transforms Dock

    private var transformCombinatorSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("纯函数节奏变换器")
                    .font(EditorialFonts.scaledCardTitle(fontScale))
                    .foregroundStyle(palette.ink)

                Spacer()

                Button {
                    StudioHaptics.tap()
                    EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                        activeTransforms.removeAll()
                    }
                } label: {
                    Text("清空变换")
                        .font(EditorialFonts.scaled(12, weight: .medium, scale: fontScale))
                }
                .buttonStyle(EditorialGhostButtonStyle())
                .disabled(activeTransforms.isEmpty)
            }

            EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(StrudelTransform.allCases) { transform in
                    let isActive = activeTransforms.contains(transform)

                    Button {
                        toggleTransform(transform)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: isActive ? "checkmark.circle.fill" : "plus.circle")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(isActive ? palette.tintedSelectionInk : palette.accent)

                            Text(transform.haskellCode)
                                .font(EditorialFonts.scaledCode(12.5, weight: isActive ? .bold : .semibold, scale: fontScale))
                                .foregroundStyle(isActive ? palette.tintedSelectionInk : palette.ink)

                            Text(transform.shortCaption)
                                .font(EditorialFonts.scaled(11, weight: .medium, scale: fontScale))
                                .foregroundStyle(isActive ? palette.tintedSelectionInk.opacity(0.82) : palette.mutedInk)
                        }
                        .padding(.horizontal, 12)
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .background(
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .fill(isActive ? palette.tintedSelectionFill : palette.elevatedSurface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .strokeBorder(
                                    isActive ? palette.tintedSelectionBorder : palette.hairline,
                                    lineWidth: isActive ? 1.0 : 0.75
                                )
                        )
                    }
                    .buttonStyle(StudioTactileButtonStyle())
                    .accessibilityLabel("切换纯函数变换 \(transform.haskellCode)")
                    .accessibilityAddTraits(isActive ? .isSelected : [])
                }
            }
        }
    }

    // MARK: Right Column — Live Tidal / Haskell Expression Well

    private func tidalExpressionSection(hasEvery2Rev: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Pattern ControlMap")
                .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale))
                .foregroundStyle(palette.mutedInk)

            Text(HaskellSyntaxHighlighter.highlight(tidalExpression, onDarkWell: true, bypassCache: true))
                .font(EditorialFonts.scaledCode(13.5, weight: .medium, scale: fontScale))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 15)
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

    // MARK: Pure Evaluation & Actions

    private func evaluateCycle(index: Int) -> [Set<RhythmVoice>] {
        var steps = baseSteps
        for transform in activeTransforms {
            steps = transform.apply(to: steps, cycleIndex: index)
        }
        return steps
    }

    private func syncPlaybackConfig() {
        playback.syncPattern(
            cycle1: cycle1Steps,
            cycle2: cycle2Steps,
            bpm: bpm,
            reduceMotion: reduceMotion
        )
    }

    private func toggleStepOnWheel(_ stepIndex: Int) {
        guard baseSteps.indices.contains(stepIndex) else { return }
        StudioHaptics.tap()

        if baseSteps[stepIndex].contains(selectedBrushVoice) {
            baseSteps[stepIndex].remove(selectedBrushVoice)
        } else {
            baseSteps[stepIndex].insert(selectedBrushVoice)
        }

        playback.triggerTapPulse(stepIndex: stepIndex)
    }

    private func toggleTransform(_ transform: StrudelTransform) {
        StudioHaptics.selection()
        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
            if let existing = activeTransforms.firstIndex(of: transform) {
                activeTransforms.remove(at: existing)
            } else {
                activeTransforms.append(transform)
            }
        }
    }
}

/// Tiny inline `C1 / C2` cycle indicator pill isolated to observe ONLY `StrudelPlaybackState`.
/// Auto-switches to C2 during playback (highlighting `every 2 rev`) and is tappable when paused to preview C2 on the same wheel.
private struct StrudelCycleIndicatorPill: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let playback: StrudelPlaybackState
    let hasCycleVariation: Bool

    var body: some View {
        let activeCycle = playback.activeCycleIndex
        let isPlaying = playback.isPlaying

        HStack(spacing: 2) {
            cycleChip(label: "C1", index: 0, isSelected: activeCycle == 0, isPlaying: isPlaying)
            cycleChip(label: "C2", index: 1, isSelected: activeCycle == 1, isPlaying: isPlaying)
        }
        .padding(2)
        .background(
            Capsule(style: .continuous)
                .fill(palette.linen)
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(
                    (activeCycle == 1 && hasCycleVariation) ? palette.accent.opacity(0.45) : palette.hairline,
                    lineWidth: 0.7
                )
        )
        .animation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion), value: activeCycle)
    }

    private func cycleChip(label: String, index: Int, isSelected: Bool, isPlaying: Bool) -> some View {
        Button {
            guard !isPlaying else { return }
            StudioHaptics.selection()
            playback.selectPreviewCycle(index)
        } label: {
            HStack(spacing: 3) {
                if index == 1 && hasCycleVariation && isSelected {
                    Circle()
                        .fill(palette.tintedSelectionInk)
                        .frame(width: 4, height: 4)
                }
                Text(label)
                    .font(EditorialFonts.scaledCode(10.5, weight: isSelected ? .bold : .medium, scale: fontScale))
            }
            .foregroundStyle(isSelected ? palette.tintedSelectionInk : palette.secondaryInk)
            .padding(.horizontal, 8)
            .frame(minHeight: 24)
            .background(
                Capsule(style: .continuous)
                    .fill(isSelected ? palette.tintedSelectionFill : Color.clear)
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(isSelected ? palette.tintedSelectionBorder : Color.clear, lineWidth: 1.0)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isPlaying)
        .accessibilityLabel(index == 0 ? "预览周期 1" : "预览周期 2")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Isolated play/stop button leaf view observing ONLY `playback.isPlaying`.
private struct StrudelPlayToggleButton: View {
    @Environment(\.studioFontScale) private var fontScale

    let playback: StrudelPlaybackState

    var body: some View {
        let isPlaying = playback.isPlaying
        Button {
            if isPlaying {
                StudioHaptics.tap()
                playback.stop()
            } else {
                StudioHaptics.impact()
                playback.start()
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: isPlaying ? "stop.fill" : "play.fill")
                    .font(.caption.weight(.bold))
                Text(isPlaying ? "停止" : "试听")
                    .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
            }
        }
        .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
        .accessibilityLabel(isPlaying ? "停止节拍试听" : "开始试听节拍")
    }
}

/// Shared geometric metrics for `StrudelCycleWheelCanvas` and `SpatialTapGesture` hit-testing.
/// Guarantees >=16pt outer margin so `01`, `05`, `09`, `13` cardinal numerals are never clipped.
private struct StrudelWheelMetrics {
    let center: CGPoint
    let half: CGFloat
    let labelRadius: CGFloat
    let compassRadius: CGFloat
    let outerSpokeRadius: CGFloat
    let innerSpokeRadius: CGFloat
    let hatDotRadius: CGFloat

    init(size: CGSize) {
        let half = min(size.width, size.height) * 0.5
        self.center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
        self.half = half
        self.labelRadius = max(24, half - 16.0)
        self.compassRadius = max(20, self.labelRadius - 15.0)
        self.hatDotRadius = self.compassRadius - 4.0
        self.outerSpokeRadius = self.compassRadius - 9.0
        self.innerSpokeRadius = self.compassRadius * 0.52
    }

    func spokeRadius(t: CGFloat) -> CGFloat {
        innerSpokeRadius + (outerSpokeRadius - innerSpokeRadius) * t
    }
}

/// Isolated 120fps radial rhythm wheel leaf view observing `StrudelPlaybackState`.
private struct StrudelCycleWheelStage: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let playback: StrudelPlaybackState
    let cycle1Steps: [Set<RhythmVoice>]
    let cycle2Steps: [Set<RhythmVoice>]
    let selectedBrushVoice: RhythmVoice
    let wheelDiameter: CGFloat
    let onTapStep: (Int) -> Void

    var body: some View {
        let activeCycleIndex = playback.activeCycleIndex
        let displayedSteps = activeCycleIndex == 0 ? cycle1Steps : cycle2Steps
        let currentStep = playback.currentStep
        let isPlaying = playback.isPlaying

        ZStack {
            StrudelCycleWheelCanvas(
                steps: displayedSteps,
                activeStep: currentStep,
                sweepSteps: playback.sweepSteps,
                isPlaying: isPlaying,
                tappedStep: playback.tappedStepIndex,
                tapPulseProgress: playback.tapPulseProgress,
                beatPulseProgress: playback.beatPulseProgress,
                brushVoice: selectedBrushVoice,
                palette: palette
            )
            .frame(width: wheelDiameter, height: wheelDiameter)
            .contentShape(Circle())
            .gesture(
                SpatialTapGesture()
                    .onEnded { value in
                        handleWheelTap(at: value.location)
                    }
            )
            .accessibilityLabel("16 步周期环，轻点任意辐条切换节奏重音")

            // Clean open architectural center readout (ZERO concentric bullseyes)
            VStack(spacing: 2) {
                Text(String(format: "%02d", currentStep + 1))
                    .font(EditorialFonts.scaledCode(28, weight: .semibold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(isPlaying ? palette.accent : palette.ink)
                    .contentTransition(.numericText(value: Double(currentStep + 1)))
                    .animation(
                        EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                        value: currentStep
                    )

                Text("CYCLE \(activeCycleIndex + 1)")
                    .font(EditorialFonts.scaledCode(10, weight: .semibold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(activeCycleIndex == 1 ? palette.accent : palette.mutedInk)
                    .contentTransition(.numericText(value: Double(activeCycleIndex + 1)))
            }
            .allowsHitTesting(false)
        }
    }

    private func handleWheelTap(at location: CGPoint) {
        let metrics = StrudelWheelMetrics(size: CGSize(width: wheelDiameter, height: wheelDiameter))
        let dx = location.x - metrics.center.x
        let dy = location.y - metrics.center.y
        let distance = hypot(dx, dy)

        // Ignore accidental taps inside the open center readout or outside the dial
        guard distance >= metrics.innerSpokeRadius * 0.72 && distance <= metrics.half else {
            return
        }

        var theta = atan2(Double(dy), Double(dx)) + (.pi * 0.5)
        if theta < 0 {
            theta += 2.0 * .pi
        }
        let stepIndex = Int((theta / (2.0 * .pi) * 16.0).rounded()) % 16
        onTapStep(stepIndex)
    }
}

/// Museum-grade Braun / Teenage Engineering 16-step radial percussion canvas.
/// Features ONE precision outer hairline compass ring with unclipped `01`/`05`/`09`/`13` cardinal numerals,
/// multi-layer voice-coded radial capsules (`bd`, `sn`, `rm`, `hh` dots), smooth glowing sweep arm with
/// trailing angular comet arc while playing, and crisp spring ripple halos on tap & beat strike.
/// Strictly ZERO concentric bullseye rings and ZERO idle CPU when stopped.
private struct StrudelCycleWheelCanvas: View, Animatable {
    let steps: [Set<RhythmVoice>]
    let activeStep: Int
    var sweepSteps: CGFloat
    let isPlaying: Bool
    let tappedStep: Int?
    var tapPulseProgress: CGFloat
    var beatPulseProgress: CGFloat
    let brushVoice: RhythmVoice
    let palette: EditorialPalette

    var animatableData: AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(sweepSteps, AnimatablePair(tapPulseProgress, beatPulseProgress)) }
        set {
            sweepSteps = newValue.first
            tapPulseProgress = newValue.second.first
            beatPulseProgress = newValue.second.second
        }
    }

    var body: some View {
        Canvas { context, size in
            guard size.width.isFinite, size.height.isFinite, size.width > 40, size.height > 40 else { return }

            let m = StrudelWheelMetrics(size: size)
            let center = m.center

            // Single delicate outer precision compass ring (ZERO concentric bullseye rings)
            let compassRect = CGRect(
                x: center.x - m.compassRadius,
                y: center.y - m.compassRadius,
                width: m.compassRadius * 2,
                height: m.compassRadius * 2
            )
            context.stroke(
                Path(ellipseIn: compassRect),
                with: .color(palette.hairline),
                style: StrokeStyle(lineWidth: 0.9)
            )

            // Smooth rotating glowing sweep comet arc + sweep arm (ONLY while playing; zero idle motion)
            let handAngle = (Double(isPlaying ? sweepSteps : CGFloat(activeStep)) / 16.0) * 2.0 * .pi - (.pi * 0.5)
            if isPlaying {
                let trailArcRadians = (2.0 * .pi) / 16.0 * 1.85
                let wedgeSegments = 18
                for s in 0..<wedgeSegments {
                    let f0 = Double(s) / Double(wedgeSegments)
                    let f1 = Double(s + 1) / Double(wedgeSegments)
                    let a0 = handAngle - trailArcRadians * (1.0 - f0)
                    let a1 = handAngle - trailArcRadians * (1.0 - f1)

                    var slice = Path()
                    let innerStart = m.innerSpokeRadius - 2
                    let outerEnd = m.compassRadius - 0.5
                    slice.move(to: CGPoint(x: center.x + CGFloat(cos(a0)) * innerStart, y: center.y + CGFloat(sin(a0)) * innerStart))
                    slice.addLine(to: CGPoint(x: center.x + CGFloat(cos(a0)) * outerEnd, y: center.y + CGFloat(sin(a0)) * outerEnd))
                    slice.addLine(to: CGPoint(x: center.x + CGFloat(cos(a1)) * outerEnd, y: center.y + CGFloat(sin(a1)) * outerEnd))
                    slice.addLine(to: CGPoint(x: center.x + CGFloat(cos(a1)) * innerStart, y: center.y + CGFloat(sin(a1)) * innerStart))
                    slice.closeSubpath()

                    let alpha = 0.16 * (f1 * f1)
                    context.fill(slice, with: .color(palette.accent.opacity(alpha)))
                }

                // Luminous trailing comet rim along the outer compass perimeter
                let rimSteps = 12
                for s in 0..<rimSteps {
                    let f0 = Double(s) / Double(rimSteps)
                    let f1 = Double(s + 1) / Double(rimSteps)
                    let a0 = handAngle - trailArcRadians * (1.0 - f0)
                    let a1 = handAngle - trailArcRadians * (1.0 - f1)
                    var arcSeg = Path()
                    arcSeg.move(to: CGPoint(x: center.x + CGFloat(cos(a0)) * m.compassRadius, y: center.y + CGFloat(sin(a0)) * m.compassRadius))
                    arcSeg.addLine(to: CGPoint(x: center.x + CGFloat(cos(a1)) * m.compassRadius, y: center.y + CGFloat(sin(a1)) * m.compassRadius))
                    context.stroke(
                        arcSeg,
                        with: .color(palette.accent.opacity(0.68 * f1 * f1)),
                        style: StrokeStyle(lineWidth: 1.8, lineCap: .round)
                    )
                }
            }

            let tapFrac = tapPulseProgress - floor(tapPulseProgress)
            let hasTapPulse = tapFrac > 0.002 && tapFrac < 0.998

            let beatFrac = beatPulseProgress - floor(beatPulseProgress)
            let hasBeatPulse = isPlaying && beatFrac > 0.002 && beatFrac < 0.998

            // 16 discrete interactive radial spokes + multi-layer voice capsules
            for i in 0..<16 {
                let angle = (Double(i) / 16.0) * 2.0 * .pi - (.pi * 0.5)
                let cosA = CGFloat(cos(angle))
                let sinA = CGFloat(sin(angle))
                let isQuarter = (i % 4 == 0)
                let isCurrent = isPlaying && (i == activeStep)
                let voices: Set<RhythmVoice> = steps.indices.contains(i) ? steps[i] : []

                // 1. Soft architectural guide hairline spoke
                let guideInner = m.innerSpokeRadius + (isQuarter ? -2.0 : 2.0)
                let guideOuter = m.outerSpokeRadius
                var guidePath = Path()
                guidePath.move(to: CGPoint(x: center.x + cosA * guideInner, y: center.y + sinA * guideInner))
                guidePath.addLine(to: CGPoint(x: center.x + cosA * guideOuter, y: center.y + sinA * guideOuter))
                context.stroke(
                    guidePath,
                    with: .color(
                        isCurrent
                            ? palette.accent.opacity(0.45)
                            : (isQuarter ? palette.structuralRule.opacity(0.42) : palette.hairline.opacity(0.85))
                    ),
                    style: StrokeStyle(lineWidth: isCurrent ? 1.4 : (isQuarter ? 1.05 : 0.7), lineCap: .round)
                )

                // 2. Precision outer compass tick notch
                let tickIn = m.compassRadius - (isQuarter ? 3.2 : 2.0)
                let tickOut = m.compassRadius + (isQuarter ? 4.2 : 2.2)
                var notch = Path()
                notch.move(to: CGPoint(x: center.x + cosA * tickIn, y: center.y + sinA * tickIn))
                notch.addLine(to: CGPoint(x: center.x + cosA * tickOut, y: center.y + sinA * tickOut))
                context.stroke(
                    notch,
                    with: .color(
                        isCurrent
                            ? palette.accent
                            : (!voices.isEmpty ? palette.structuralRule.opacity(0.75) : palette.hairline)
                    ),
                    style: StrokeStyle(lineWidth: isCurrent ? 2.0 : (isQuarter ? 1.35 : 0.85), lineCap: .round)
                )

                // 3. Sculpted voice-coded radial capsules (bd / sn / rm) + subtle hh perimeter accent dot
                let strikeExpand: CGFloat = (isCurrent && hasBeatPulse) ? (1.0 - beatFrac) * 1.4 : 0
                let hasKick = voices.contains(.kick)
                let hasSnare = voices.contains(.snare)
                let hasRim = voices.contains(.rim)
                let hasHat = voices.contains(.hat)

                if hasKick {
                    let r0 = m.spokeRadius(t: 0.04)
                    let r1 = m.spokeRadius(t: hasSnare ? 0.43 : 0.56)
                    drawRadialCapsule(
                        in: &context,
                        center: center,
                        cosA: cosA,
                        sinA: sinA,
                        r0: r0,
                        r1: r1,
                        width: (isCurrent ? 6.0 : 5.0) + strikeExpand,
                        color: isCurrent ? palette.accent : palette.ink
                    )
                }

                if hasSnare {
                    let r0 = m.spokeRadius(t: hasKick ? 0.53 : 0.28)
                    let r1 = m.spokeRadius(t: hasRim ? 0.77 : 0.86)
                    drawRadialCapsule(
                        in: &context,
                        center: center,
                        cosA: cosA,
                        sinA: sinA,
                        r0: r0,
                        r1: r1,
                        width: (isCurrent ? 5.2 : 4.2) + strikeExpand,
                        color: palette.accent
                    )
                }

                if hasRim {
                    let r0 = m.spokeRadius(t: hasSnare ? 0.84 : 0.68)
                    let r1 = m.spokeRadius(t: 0.99)
                    drawRadialCapsule(
                        in: &context,
                        center: center,
                        cosA: cosA,
                        sinA: sinA,
                        r0: r0,
                        r1: r1,
                        width: (isCurrent ? 4.6 : 3.7) + strikeExpand * 0.8,
                        color: palette.verified
                    )
                }

                if hasHat {
                    let dotPos = CGPoint(x: center.x + cosA * m.hatDotRadius, y: center.y + sinA * m.hatDotRadius)
                    let dotR: CGFloat = (isCurrent ? 3.0 : 2.15) + strikeExpand * 0.45
                    context.fill(
                        Path(ellipseIn: CGRect(x: dotPos.x - dotR, y: dotPos.y - dotR, width: dotR * 2, height: dotR * 2)),
                        with: .color(isCurrent ? palette.accent : palette.secondaryInk.opacity(0.82))
                    )
                }

                // 4. Beat-fire ripple halo on struck active spoke during playback
                if isCurrent && hasBeatPulse && !voices.isEmpty {
                    let anchorR = m.compassRadius
                    let anchor = CGPoint(x: center.x + cosA * anchorR, y: center.y + sinA * anchorR)
                    let rippleR = 4.0 + 10.5 * beatFrac
                    let fade = Double(1.0 - beatFrac)
                    let beatColor: Color = hasRim && !hasKick && !hasSnare ? palette.verified : palette.accent
                    context.stroke(
                        Path(ellipseIn: CGRect(x: anchor.x - rippleR, y: anchor.y - rippleR, width: rippleR * 2, height: rippleR * 2)),
                        with: .color(beatColor.opacity(0.55 * fade)),
                        style: StrokeStyle(lineWidth: 1.5 * CGFloat(fade) + 0.4)
                    )
                }

                // 5. Crisp one-shot spring ripple halo on tapped spoke
                if hasTapPulse, let tapped = tappedStep, tapped == i {
                    let pulseColor: Color = {
                        switch brushVoice {
                        case .kick: return palette.ink
                        case .snare: return palette.accent
                        case .rim: return palette.verified
                        case .hat: return palette.secondaryInk
                        }
                    }()
                    let midR = m.spokeRadius(t: 0.55)
                    let tapAnchor = CGPoint(x: center.x + cosA * midR, y: center.y + sinA * midR)
                    let eased = 1.0 - pow(1.0 - Double(tapFrac), 2.2)
                    let pulseR = 6.0 + 15.0 * CGFloat(eased)
                    let fade = Double(1.0 - tapFrac)
                    context.stroke(
                        Path(ellipseIn: CGRect(x: tapAnchor.x - pulseR, y: tapAnchor.y - pulseR, width: pulseR * 2, height: pulseR * 2)),
                        with: .color(pulseColor.opacity(0.58 * fade)),
                        style: StrokeStyle(lineWidth: 1.8 * CGFloat(fade) + 0.45)
                    )
                }

                // 6. Unclipped cardinal numerals (01, 05, 09, 13) with >=16pt outer margin
                if isQuarter {
                    let labelPos = CGPoint(x: center.x + cosA * m.labelRadius, y: center.y + sinA * m.labelRadius)
                    let labelText = Text(String(format: "%02d", i + 1))
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced).monospacedDigit())
                        .foregroundStyle(isCurrent ? palette.accent : palette.mutedInk)
                    context.draw(labelText, at: labelPos, anchor: .center)
                }
            }

            // Crisp single Indigo sweep arm needle
            let handCos = CGFloat(cos(handAngle))
            let handSin = CGFloat(sin(handAngle))
            let needleStart = CGPoint(
                x: center.x + handCos * (m.innerSpokeRadius - 5.0),
                y: center.y + handSin * (m.innerSpokeRadius - 5.0)
            )
            let needleEnd = CGPoint(
                x: center.x + handCos * (isPlaying ? (m.compassRadius + 2.5) : (m.innerSpokeRadius + 10.0)),
                y: center.y + handSin * (isPlaying ? (m.compassRadius + 2.5) : (m.innerSpokeRadius + 10.0))
            )
            var needle = Path()
            needle.move(to: needleStart)
            needle.addLine(to: needleEnd)
            context.stroke(
                needle,
                with: .color(isPlaying ? palette.accent : palette.mutedInk.opacity(0.55)),
                style: StrokeStyle(lineWidth: isPlaying ? 2.25 : 1.75, lineCap: .round)
            )

            if isPlaying {
                let haloR: CGFloat = 6.4
                context.fill(
                    Path(ellipseIn: CGRect(x: needleEnd.x - haloR, y: needleEnd.y - haloR, width: haloR * 2, height: haloR * 2)),
                    with: .color(palette.accent.opacity(0.22))
                )

                let tipR: CGFloat = 3.2
                context.fill(
                    Path(ellipseIn: CGRect(x: needleEnd.x - tipR, y: needleEnd.y - tipR, width: tipR * 2, height: tipR * 2)),
                    with: .color(palette.accent)
                )

                let coreR: CGFloat = 1.25
                context.fill(
                    Path(ellipseIn: CGRect(x: needleEnd.x - coreR, y: needleEnd.y - coreR, width: coreR * 2, height: coreR * 2)),
                    with: .color(palette.accentForeground.opacity(0.92))
                )
            }
        }
    }

    private func drawRadialCapsule(
        in context: inout GraphicsContext,
        center: CGPoint,
        cosA: CGFloat,
        sinA: CGFloat,
        r0: CGFloat,
        r1: CGFloat,
        width: CGFloat,
        color: Color
    ) {
        var capsulePath = Path()
        capsulePath.move(to: CGPoint(x: center.x + cosA * r0, y: center.y + sinA * r0))
        capsulePath.addLine(to: CGPoint(x: center.x + cosA * r1, y: center.y + sinA * r1))
        context.stroke(
            capsulePath,
            with: .color(color),
            style: StrokeStyle(lineWidth: width, lineCap: .round)
        )
    }
}

// MARK: - ====================================================================
// MARK: - INSTRUMENT 4: STRUDEL STUDIO (Multi-Instrument 4-Bar Pure-Functional Song Composer)
// MARK: - ====================================================================

private enum StudioInstrument: Int, CaseIterable, Identifiable, Hashable, Sendable {
    case lead = 0
    case piano = 1
    case bass = 2
    case pad = 3
    case drums = 4

    var id: Int { rawValue }

    var shortName: String {
        switch self {
        case .lead: return "主奏"
        case .piano: return "电钢"
        case .bass: return "贝斯"
        case .pad: return "弦乐"
        case .drums: return "鼓组"
        }
    }

    var fullName: String {
        switch self {
        case .lead: return "主奏合成器"
        case .piano: return "电钢和弦"
        case .bass: return "深沉贝斯"
        case .pad: return "氛围弦乐"
        case .drums: return "打击鼓组"
        }
    }

    var codeName: String {
        switch self {
        case .lead: return "lead"
        case .piano: return "epiano"
        case .bass: return "bass"
        case .pad: return "pad"
        case .drums: return "drums"
        }
    }

    var iconName: String {
        switch self {
        case .lead: return "waveform.path"
        case .piano: return "pianokeys"
        case .bass: return "tuningfork"
        case .pad: return "wind"
        case .drums: return "circle.hexagongrid"
        }
    }

    var isMelodic: Bool {
        self != .drums
    }

    var rowCount: Int {
        isMelodic ? 8 : StudioDrumVoice.allCases.count
    }

    /// Semitone shift relative to Lead's base register (octave 4).
    var registerSemitoneOffset: Int {
        switch self {
        case .lead: return 0
        case .piano: return -12
        case .bass: return -24
        case .pad: return -12
        case .drums: return 0
        }
    }

    /// Distinct, harmonious per-voice studio instrument colors (WCAG-calibrated for 柔白 & 墨夜)
    /// so musical note data NEVER visually collides with the sole `#2B4ACB` primary transport CTA.
    func accentColor(in palette: EditorialPalette) -> Color {
        switch self {
        case .lead:
            // Slate-indigo (#3E5C9A Light / #7E9EE0 Dark)
            return palette.isDark
                ? Color(red: 0x7E / 255.0, green: 0x9E / 255.0, blue: 0xE0 / 255.0)
                : Color(red: 0x3E / 255.0, green: 0x5C / 255.0, blue: 0x9A / 255.0)
        case .piano:
            // Deep teal (#1F6A73 Light / #66B8C2 Dark)
            return palette.isDark
                ? Color(red: 0x66 / 255.0, green: 0xB8 / 255.0, blue: 0xC2 / 255.0)
                : Color(red: 0x1F / 255.0, green: 0x6A / 255.0, blue: 0x73 / 255.0)
        case .bass:
            // Warm ochre (#8E6334 Light / #D4A46A Dark)
            return palette.isDark
                ? Color(red: 0xD4 / 255.0, green: 0xA4 / 255.0, blue: 0x6A / 255.0)
                : Color(red: 0x8E / 255.0, green: 0x63 / 255.0, blue: 0x34 / 255.0)
        case .pad:
            // Muted plum (#6A4B8A Light / #B292D6 Dark)
            return palette.isDark
                ? Color(red: 0xB2 / 255.0, green: 0x92 / 255.0, blue: 0xD6 / 255.0)
                : Color(red: 0x6A / 255.0, green: 0x4B / 255.0, blue: 0x8A / 255.0)
        case .drums:
            // Terracotta (#B04A3A Light / #E07A68 Dark)
            return palette.isDark
                ? Color(red: 0xE0 / 255.0, green: 0x7A / 255.0, blue: 0x68 / 255.0)
                : Color(red: 0xB0 / 255.0, green: 0x4A / 255.0, blue: 0x3A / 255.0)
        }
    }
}

private enum StudioDrumVoice: Int, CaseIterable, Identifiable, Hashable, Sendable {
    case kick = 0
    case snare = 1
    case hat = 2
    case rim = 3
    case clap = 4

    var id: Int { rawValue }

    var codeLabel: String {
        switch self {
        case .kick: return "bd"
        case .snare: return "sn"
        case .hat: return "hh"
        case .rim: return "rm"
        case .clap: return "cp"
        }
    }

    var chineseName: String {
        switch self {
        case .kick: return "底鼓"
        case .snare: return "军鼓"
        case .hat: return "踩镲"
        case .rim: return "木鱼"
        case .clap: return "拍手"
        }
    }

    var rowLabel: String {
        "\(codeLabel) \(chineseName)"
    }
}

private enum StudioMusicalScale: String, CaseIterable, Identifiable, Hashable, Sendable {
    case dMinorPentatonic = "dMinPent"
    case cMajor = "cMaj"
    case aNaturalMinor = "aMin"
    case dDorian = "dDor"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .dMinorPentatonic: return "D 小调五声"
        case .cMajor: return "C 大调"
        case .aNaturalMinor: return "A 自然小调"
        case .dDorian: return "D 多利亚"
        }
    }

    var shortCode: String {
        switch self {
        case .dMinorPentatonic: return "D:minorPent"
        case .cMajor: return "C:major"
        case .aNaturalMinor: return "A:minor"
        case .dDorian: return "D:dorian"
        }
    }

    /// Lead register root MIDI note (D4=62, C4=60, A4=69).
    var leadRootMidi: Int {
        switch self {
        case .dMinorPentatonic: return 62
        case .cMajor: return 60
        case .aNaturalMinor: return 69
        case .dDorian: return 62
        }
    }

    /// 8 ascending scale-degree semitone offsets (degree 0 = lowest, degree 7 = highest).
    var semitoneIntervals: [Int] {
        switch self {
        case .dMinorPentatonic:
            return [0, 3, 5, 7, 10, 12, 15, 19] // D4, F4, G4, A4, C5, D5, F5, A5
        case .cMajor:
            return [0, 2, 4, 5, 7, 9, 11, 12]   // C4, D4, E4, F4, G4, A4, B4, C5
        case .aNaturalMinor:
            return [0, 2, 3, 5, 7, 8, 10, 12]   // A4, B4, C5, D5, E5, F5, G5, A5
        case .dDorian:
            return [0, 2, 3, 5, 7, 9, 10, 12]   // D4, E4, F4, G4, A4, B4, C5, D5
        }
    }

    func midiNote(forDegree degree: Int, instrument: StudioInstrument, transposeSemitones: Int = 0) -> Int {
        let clamped = min(max(degree, 0), semitoneIntervals.count - 1)
        return leadRootMidi + semitoneIntervals[clamped] + instrument.registerSemitoneOffset + transposeSemitones
    }

    static func frequency(forMidi midi: Int) -> Double {
        440.0 * pow(2.0, Double(midi - 69) / 12.0)
    }

    static func noteName(forMidi midi: Int, lowercase: Bool = false) -> String {
        let names = ["C", "C#", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"]
        let pc = ((midi % 12) + 12) % 12
        let octave = (midi / 12) - 1
        let raw = "\(names[pc])\(octave)"
        return lowercase ? raw.lowercased() : raw
    }

    func displayLabel(forDegree degree: Int, instrument: StudioInstrument, transposeSemitones: Int = 0) -> String {
        let midi = midiNote(forDegree: degree, instrument: instrument, transposeSemitones: transposeSemitones)
        return Self.noteName(forMidi: midi, lowercase: false)
    }

    func strudelNote(forDegree degree: Int, instrument: StudioInstrument, transposeSemitones: Int = 0) -> String {
        let midi = midiNote(forDegree: degree, instrument: instrument, transposeSemitones: transposeSemitones)
        return Self.noteName(forMidi: midi, lowercase: true)
    }
}

private enum StudioSongTransform: String, CaseIterable, Identifiable, Hashable, Sendable {
    case swing
    case every2Rev
    case transposePlus2
    case arp
    case halfTime

    var id: String { rawValue }

    var haskellCode: String {
        switch self {
        case .swing: return "swing"
        case .every2Rev: return "every 2 rev"
        case .transposePlus2: return "transpose (+2)"
        case .arp: return "arp"
        case .halfTime: return "halfTime"
        }
    }

    var chineseCaption: String {
        switch self {
        case .swing: return "摇摆律动"
        case .every2Rev: return "偶节镜像"
        case .transposePlus2: return "全曲升调"
        case .arp: return "和弦琶音化"
        case .halfTime: return "半速氛围"
        }
    }
}

private enum StudioSongStarter: String, CaseIterable, Identifiable, Hashable, Sendable {
    case euclideanMinimal
    case ambientPolyphony
    case acidBass
    case chiptuneArp
    case preludeDMinor
    case blankCanvas

    var id: String { rawValue }

    /// The 4 Wave-27 curated musical templates presented prominently in the template menu.
    static let curatedTemplates: [StudioSongStarter] = [
        .euclideanMinimal,
        .ambientPolyphony,
        .acidBass,
        .chiptuneArp,
    ]

    /// Graceful migration from legacy `"minimalGroove"` drafts.
    static func fromStored(_ raw: String) -> StudioSongStarter {
        if raw == "minimalGroove" { return .euclideanMinimal }
        return StudioSongStarter(rawValue: raw) ?? .preludeDMinor
    }

    var pickerLabel: String {
        switch self {
        case .euclideanMinimal: return "欧几里得极简"
        case .ambientPolyphony: return "环境复调"
        case .acidBass: return "酸性贝斯"
        case .chiptuneArp: return "芯片琶音"
        case .preludeDMinor: return "默认示范曲"
        case .blankCanvas: return "空白画布"
        }
    }

    var songTitle: String {
        switch self {
        case .euclideanMinimal: return "《欧几里得极简》"
        case .ambientPolyphony: return "《环境复调》"
        case .acidBass: return "《酸性贝斯》"
        case .chiptuneArp: return "《芯片琶音》"
        case .preludeDMinor: return "《λ 晨光回响》"
        case .blankCanvas: return "《自由空白画布》"
        }
    }

    var songSubtitle: String {
        switch self {
        case .euclideanMinimal: return "Euclidean Minimal · D Dorian"
        case .ambientPolyphony: return "Ambient Polyphony · C Major"
        case .acidBass: return "Acid Bassline · A Minor"
        case .chiptuneArp: return "Chiptune Arpeggio · D Minor"
        case .preludeDMinor: return "Prelude in D Minor"
        case .blankCanvas: return "From-Scratch 4-Bar Studio"
        }
    }

    var defaultScale: StudioMusicalScale {
        switch self {
        case .euclideanMinimal: return .dDorian
        case .ambientPolyphony: return .cMajor
        case .acidBass: return .aNaturalMinor
        case .chiptuneArp: return .dMinorPentatonic
        case .preludeDMinor: return .dMinorPentatonic
        case .blankCanvas: return .dMinorPentatonic
        }
    }

    var defaultBpm: Int {
        switch self {
        case .euclideanMinimal: return 118
        case .ambientPolyphony: return 88
        case .acidBass: return 132
        case .chiptuneArp: return 132
        case .preludeDMinor: return 104
        case .blankCanvas: return 104
        }
    }

    var defaultTransforms: [StudioSongTransform] {
        switch self {
        case .chiptuneArp: return [.arp]
        case .ambientPolyphony: return [.halfTime]
        default: return []
        }
    }
}

private enum StudioDraftSlot: String, CaseIterable, Identifiable, Hashable, Sendable {
    case slot1 = "slot_1"
    case slot2 = "slot_2"
    case slot3 = "slot_3"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .slot1: return "曲目 1"
        case .slot2: return "曲目 2"
        case .slot3: return "曲目 3"
        }
    }
}

private struct StudioExportedWAVItem: Identifiable, Equatable {
    let id = UUID()
    let url: URL
}

/// Pure 16-step polyphonic track pattern.
/// Melodic tracks store active pitch degrees (`0..<8`); drums store `StudioDrumVoice.rawValue` (`0..<5`).
private struct StudioTrackPattern: Equatable, Sendable, Codable {
    var steps: [Set<Int>]

    init(steps: [Set<Int>] = Array(repeating: [], count: 16)) {
        if steps.count == 16 {
            self.steps = steps
        } else {
            var normalized = Array(repeating: Set<Int>(), count: 16)
            for idx in 0..<min(16, steps.count) {
                normalized[idx] = steps[idx]
            }
            self.steps = normalized
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let decoded = try container.decode([[Int]].self)
        var normalized = Array(repeating: Set<Int>(), count: 16)
        for idx in 0..<min(16, decoded.count) {
            normalized[idx] = Set(decoded[idx])
        }
        self.steps = normalized
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(steps.map { $0.sorted() })
    }

    static let empty = StudioTrackPattern()

    var noteCount: Int {
        steps.reduce(0) { $0 + $1.count }
    }

    var isEmpty: Bool {
        steps.allSatisfy(\.isEmpty)
    }

    mutating func toggle(step: Int, value: Int) -> Bool {
        guard steps.indices.contains(step) else { return false }
        if steps[step].contains(value) {
            steps[step].remove(value)
            return false
        } else {
            steps[step].insert(value)
            return true
        }
    }

    mutating func set(step: Int, value: Int, active: Bool) -> Bool {
        guard steps.indices.contains(step) else { return false }
        if active {
            return steps[step].insert(value).inserted
        } else {
            return steps[step].remove(value) != nil
        }
    }

    static func fromMap(_ map: [Int: [Int]]) -> StudioTrackPattern {
        var result = Array(repeating: Set<Int>(), count: 16)
        for (step, values) in map where (0..<16).contains(step) {
            result[step].formUnion(values)
        }
        return StudioTrackPattern(steps: result)
    }

    static func drums(
        kick: [Int] = [],
        snare: [Int] = [],
        hat: [Int] = [],
        rim: [Int] = [],
        clap: [Int] = []
    ) -> StudioTrackPattern {
        var result = Array(repeating: Set<Int>(), count: 16)
        for s in kick where (0..<16).contains(s) { result[s].insert(StudioDrumVoice.kick.rawValue) }
        for s in snare where (0..<16).contains(s) { result[s].insert(StudioDrumVoice.snare.rawValue) }
        for s in hat where (0..<16).contains(s) { result[s].insert(StudioDrumVoice.hat.rawValue) }
        for s in rim where (0..<16).contains(s) { result[s].insert(StudioDrumVoice.rim.rawValue) }
        for s in clap where (0..<16).contains(s) { result[s].insert(StudioDrumVoice.clap.rawValue) }
        return StudioTrackPattern(steps: result)
    }
}

/// Complete 5-instrument bar (16 steps per instrument).
private struct StudioSongBar: Equatable, Sendable, Codable {
    var lead: StudioTrackPattern = .empty
    var piano: StudioTrackPattern = .empty
    var bass: StudioTrackPattern = .empty
    var pad: StudioTrackPattern = .empty
    var drums: StudioTrackPattern = .empty

    static let empty = StudioSongBar()

    subscript(_ instrument: StudioInstrument) -> StudioTrackPattern {
        get {
            switch instrument {
            case .lead: return lead
            case .piano: return piano
            case .bass: return bass
            case .pad: return pad
            case .drums: return drums
            }
        }
        set {
            switch instrument {
            case .lead: lead = newValue
            case .piano: piano = newValue
            case .bass: bass = newValue
            case .pad: pad = newValue
            case .drums: drums = newValue
            }
        }
    }

    var totalNoteCount: Int {
        lead.noteCount + piano.noteCount + bass.noteCount + pad.noteCount + drums.noteCount
    }
}

/// Curated 4-bar song templates for instant inspiration & blank-canvas composition.
private enum StudioSongTemplates {
    static let barSectionTags: [String] = ["引子", "律动", "主奏", "高潮"]

    /// Default Template: 《λ 晨光回响 · Prelude in D Minor》
    /// 4-bar structured arrangement across all 5 instruments in D Minor Pentatonic at 104 BPM:
    /// - Bar 1 (Intro): Lush Electric Piano Dm7/Fadd9 chords + warm Pad + light Hi-Hat pulse
    /// - Bar 2 (Groove): Deep Bassline + Kick/Snare/Rim groove enters beneath chords + pickup lead
    /// - Bar 3 (Lead): Memorable D-minor pentatonic Lead Synth melody over full arrangement
    /// - Bar 4 (Climax & Turnaround): Expressive melodic peak + Clap accent cycling into Bar 1
    static let preludeDMinor: [StudioSongBar] = [
        // Bar 1: Intro (Lush chords + warm pad + airy hat pulse)
        StudioSongBar(
            lead: .empty,
            piano: .fromMap([
                0: [0, 1, 3, 4],   // Dm7 (D3 F3 A3 C4)
                6: [1, 3, 4],      // Syncopated gentle comp
                8: [1, 3, 4, 6],   // Fadd/Dm upper bloom (F3 A3 C4 F4)
                14: [2, 3, 5]      // Gsus/D passing shimmer
            ]),
            bass: .empty,
            pad: .fromMap([
                0: [0, 3],         // Warm D3 + A3 open fifth swell
                8: [1, 4]          // Warm F3 + C4 fifth swell
            ]),
            drums: .drums(
                hat: [0, 2, 4, 6, 8, 10, 12, 14],
                rim: [14]
            )
        ),
        // Bar 2: Groove (Deep bassline + Kick/Snare/Rim enters under chords)
        StudioSongBar(
            lead: .fromMap([
                14: [3],           // Subtle melodic pickup A4 -> C5 into Bar 3
                15: [4]
            ]),
            piano: .fromMap([
                0: [0, 1, 3, 4],   // Dm7
                6: [0, 1, 3],      // Warm comp
                8: [2, 4, 5],      // Gm7sus4 / C9sus4
                12: [3, 4, 5]      // Am7/D resolve
            ]),
            bass: .fromMap([
                0: [0],            // D2
                3: [0],            // D2
                6: [1],            // F2
                8: [2],            // G2
                10: [3],           // A2
                12: [4],           // C3
                14: [3]            // A2
            ]),
            pad: .fromMap([
                0: [0, 3],         // D3 + A3
                8: [2, 5]          // G3 + D4
            ]),
            drums: .drums(
                kick: [0, 6, 8, 10],
                snare: [4, 12],
                hat: [0, 2, 4, 6, 8, 10, 12, 14],
                rim: [3, 11, 15]
            )
        ),
        // Bar 3: Lead (Memorable D-minor pentatonic melody over full groove)
        StudioSongBar(
            lead: .fromMap([
                0: [5],            // D5
                2: [6],            // F5
                3: [5],            // D5
                4: [4],            // C5
                6: [3],            // A4
                8: [5],            // D5
                10: [4],           // C5
                12: [2],           // G4
                14: [3]            // A4
            ]),
            piano: .fromMap([
                0: [0, 1, 3, 4],   // Dm7
                4: [1, 3, 4],
                8: [1, 2, 4, 5],   // F6/9
                12: [2, 3, 5]      // Gsus
            ]),
            bass: .fromMap([
                0: [0],            // D2
                3: [0],            // D2
                6: [3],            // A2
                8: [1],            // F2
                10: [2],           // G2
                12: [2],           // G2
                14: [3]            // A2
            ]),
            pad: .fromMap([
                0: [0, 3, 5],      // D3-A3-D4 lush shimmer
                8: [1, 4]          // F3-C4
            ]),
            drums: .drums(
                kick: [0, 6, 8, 10],
                snare: [4, 12],
                hat: [0, 2, 4, 6, 8, 10, 12, 14],
                rim: [2, 7, 11]
            )
        ),
        // Bar 4: Climax & Turnaround (Expressive peak + Clap accent cycling into Bar 1)
        StudioSongBar(
            lead: .fromMap([
                0: [7],            // A5 climax peak
                2: [6],            // F5
                4: [5],            // D5
                6: [4],            // C5
                8: [6],            // F5
                10: [5],           // D5
                11: [4],           // C5
                12: [3],           // A4
                14: [2],           // G4
                15: [3]            // A4 turnaround
            ]),
            piano: .fromMap([
                0: [0, 1, 3, 5],   // Wide Dm
                6: [1, 3, 4],
                8: [2, 4, 5, 6],   // Gm9 color
                12: [3, 4, 6],     // Am7 turnaround
                14: [3, 5]         // A-D cadence
            ]),
            bass: .fromMap([
                0: [0],            // D2
                4: [1],            // F2
                6: [2],            // G2
                8: [2],            // G2
                10: [3],           // A2
                12: [3],           // A2
                14: [4],           // C3
                15: [3]            // A2
            ]),
            pad: .fromMap([
                0: [0, 3, 5],
                8: [3, 4, 5]
            ]),
            drums: .drums(
                kick: [0, 6, 8, 10, 14],
                snare: [4, 12],
                hat: [0, 2, 4, 6, 8, 10, 12, 14, 15],
                rim: [3, 9, 13],
                clap: [4, 12, 15]
            )
        )
    ]

    /// Curated Template 1: 《欧几里得极简 · Euclidean Minimal》
    /// Crisp E(5,16) kick & E(7,16) rim polyrhythms with sparse D-Dorian Rhodes stabs & sub-bass pulse.
    static let euclideanMinimal: [StudioSongBar] = {
        let drumA = StudioTrackPattern.drums(
            kick: [0, 3, 6, 10, 12],
            snare: [4, 12],
            hat: [0, 2, 4, 6, 8, 10, 12, 14],
            rim: [0, 2, 5, 7, 9, 12, 14]
        )
        let drumB = StudioTrackPattern.drums(
            kick: [0, 3, 6, 10, 13],
            snare: [4, 12],
            hat: [0, 2, 4, 6, 8, 10, 12, 14, 15],
            rim: [0, 2, 5, 7, 9, 12, 14],
            clap: [12, 15]
        )
        let bassA = StudioTrackPattern.fromMap([0: [0], 6: [0], 10: [3], 12: [4]])
        let bassB = StudioTrackPattern.fromMap([0: [0], 3: [2], 10: [4], 12: [3], 14: [2]])
        let pianoA = StudioTrackPattern.fromMap([0: [0, 2, 4], 6: [0, 2, 5], 12: [2, 4, 6]])
        let pianoB = StudioTrackPattern.fromMap([0: [0, 2, 4], 8: [1, 3, 5], 14: [2, 4, 6]])
        let leadB = StudioTrackPattern.fromMap([0: [4], 3: [5], 6: [7], 10: [5], 12: [4], 14: [2]])
        return [
            StudioSongBar(lead: .empty, piano: pianoA, bass: bassA, pad: .empty, drums: drumA),
            StudioSongBar(lead: .fromMap([10: [4], 12: [5], 14: [4]]), piano: pianoB, bass: bassA, pad: .fromMap([0: [0, 4]]), drums: drumA),
            StudioSongBar(lead: leadB, piano: pianoA, bass: bassB, pad: .fromMap([0: [0, 4], 8: [2, 5]]), drums: drumA),
            StudioSongBar(lead: leadB, piano: pianoB, bass: bassB, pad: .fromMap([0: [0, 4], 8: [3, 6]]), drums: drumB)
        ]
    }()

    /// Curated Template 2: 《环境复调 · Ambient Polyphony》
    /// Lush C-Major shimmering pad fifths, gentle Rhodes counter-melody, floating bell lead, subtle rim pulse.
    static let ambientPolyphony: [StudioSongBar] = [
        StudioSongBar(
            lead: .fromMap([0: [4], 6: [6], 12: [7]]),
            piano: .fromMap([0: [0, 2, 4], 4: [4], 8: [2, 4, 6], 12: [5]]),
            bass: .fromMap([0: [0], 8: [3]]),
            pad: .fromMap([0: [0, 4], 8: [2, 6]]),
            drums: .drums(hat: [4, 12], rim: [0, 10])
        ),
        StudioSongBar(
            lead: .fromMap([2: [5], 8: [4], 14: [2]]),
            piano: .fromMap([0: [1, 3, 5], 6: [4], 10: [2, 4, 7]]),
            bass: .fromMap([0: [1], 8: [4]]),
            pad: .fromMap([0: [1, 5], 8: [0, 4]]),
            drums: .drums(hat: [4, 12], rim: [6, 14])
        ),
        StudioSongBar(
            lead: .fromMap([0: [7], 4: [6], 8: [4], 12: [5], 14: [7]]),
            piano: .fromMap([0: [0, 2, 4, 6], 8: [3, 5, 7]]),
            bass: .fromMap([0: [0], 8: [5]]),
            pad: .fromMap([0: [0, 4, 7], 8: [3, 5]]),
            drums: .drums(kick: [0, 8], hat: [4, 12], rim: [2, 10])
        ),
        StudioSongBar(
            lead: .fromMap([0: [6], 6: [4], 10: [2], 14: [4]]),
            piano: .fromMap([0: [2, 4, 6], 8: [0, 2, 4]]),
            bass: .fromMap([0: [4], 8: [0]]),
            pad: .fromMap([0: [2, 5], 8: [0, 4]]),
            drums: .drums(kick: [0], hat: [4, 12], rim: [8, 14])
        )
    ]

    /// Curated Template 3: 《酸性贝斯 · Acid Bassline》
    /// Driving 16th-step syncopated A-Minor bass groove with four-on-the-floor kick, crisp claps & staccato accents.
    static let acidBass: [StudioSongBar] = {
        let drumMain = StudioTrackPattern.drums(
            kick: [0, 4, 8, 12],
            snare: [4, 12],
            hat: [2, 6, 10, 14, 15],
            clap: [4, 12]
        )
        let drumFill = StudioTrackPattern.drums(
            kick: [0, 4, 8, 12, 14],
            snare: [4, 12, 15],
            hat: [2, 6, 10, 14],
            rim: [11, 13],
            clap: [4, 12, 14, 15]
        )
        let acidA = StudioTrackPattern.fromMap([
            0: [0], 2: [0], 3: [2], 4: [0], 6: [4], 7: [3],
            8: [0], 10: [0], 11: [5], 12: [4], 14: [2], 15: [0]
        ])
        let acidB = StudioTrackPattern.fromMap([
            0: [0], 2: [2], 3: [4], 4: [5], 6: [4], 7: [2],
            8: [3], 10: [2], 11: [0], 12: [4], 14: [6], 15: [4]
        ])
        let stab = StudioTrackPattern.fromMap([2: [0, 2, 4], 10: [0, 2, 4]])
        let leadAccent = StudioTrackPattern.fromMap([0: [7], 6: [5], 10: [4], 14: [5]])
        return [
            StudioSongBar(lead: .empty, piano: .empty, bass: acidA, pad: .empty, drums: drumMain),
            StudioSongBar(lead: .empty, piano: stab, bass: acidA, pad: .empty, drums: drumMain),
            StudioSongBar(lead: leadAccent, piano: stab, bass: acidB, pad: .fromMap([0: [0, 4]]), drums: drumMain),
            StudioSongBar(lead: .fromMap([0: [7], 3: [6], 6: [5], 8: [7], 12: [4], 14: [6]]), piano: stab, bass: acidB, pad: .fromMap([0: [0, 4]]), drums: drumFill)
        ]
    }()

    /// Curated Template 4: 《芯片琶音 · Chiptune Arpeggio》
    /// Bright 8-bit inspired D-Minor Pentatonic arpeggios paired with `.arp` combinator and punchy crisp drums.
    static let chiptuneArp: [StudioSongBar] = {
        let chipDrum = StudioTrackPattern.drums(
            kick: [0, 6, 8, 14],
            snare: [4, 12],
            hat: [0, 2, 4, 6, 8, 10, 12, 14],
            rim: [3, 11]
        )
        let chipFill = StudioTrackPattern.drums(
            kick: [0, 6, 8, 10, 14],
            snare: [4, 12, 15],
            hat: [0, 2, 4, 6, 8, 10, 12, 14, 15],
            clap: [12, 14]
        )
        return [
            StudioSongBar(
                lead: .fromMap([0: [0, 3, 5], 4: [1, 4, 6], 8: [2, 5, 7], 12: [1, 4, 6]]),
                piano: .fromMap([0: [0, 3, 5], 8: [1, 4, 6]]),
                bass: .fromMap([0: [0], 4: [0], 8: [1], 12: [2]]),
                pad: .empty,
                drums: chipDrum
            ),
            StudioSongBar(
                lead: .fromMap([0: [3, 5, 7], 4: [2, 4, 6], 8: [1, 3, 5], 12: [0, 3, 5]]),
                piano: .fromMap([0: [2, 4, 6], 8: [0, 3, 5]]),
                bass: .fromMap([0: [2], 4: [2], 8: [3], 12: [0]]),
                pad: .empty,
                drums: chipDrum
            ),
            StudioSongBar(
                lead: .fromMap([0: [5], 2: [6], 4: [7], 6: [5], 8: [6], 10: [5], 12: [4], 14: [3]]),
                piano: .fromMap([0: [0, 3, 5], 4: [1, 4, 6], 8: [2, 5, 7], 12: [3, 5, 7]]),
                bass: .fromMap([0: [0], 2: [0], 4: [1], 6: [1], 8: [2], 10: [2], 12: [3], 14: [3]]),
                pad: .fromMap([0: [0, 3], 8: [2, 5]]),
                drums: chipDrum
            ),
            StudioSongBar(
                lead: .fromMap([0: [7], 2: [5], 4: [6], 6: [4], 8: [5, 7], 12: [3, 5, 7]]),
                piano: .fromMap([0: [1, 4, 6], 8: [2, 4, 7]]),
                bass: .fromMap([0: [1], 4: [2], 8: [3], 12: [4], 14: [3]]),
                pad: .fromMap([0: [1, 4], 8: [3, 5]]),
                drums: chipFill
            )
        ]
    }()

    /// Completely blank 4-bar canvas for 100% from-scratch creation.
    static let blankCanvas: [StudioSongBar] = Array(repeating: .empty, count: 4)

    static func bars(for starter: StudioSongStarter) -> [StudioSongBar] {
        switch starter {
        case .euclideanMinimal: return euclideanMinimal
        case .ambientPolyphony: return ambientPolyphony
        case .acidBass: return acidBass
        case .chiptuneArp: return chiptuneArp
        case .preludeDMinor: return preludeDMinor
        case .blankCanvas: return blankCanvas
        }
    }
}

/// Pure functional evaluation of `arp` unfolding (non-destructive: original chords remain intact).
private enum StudioPureEvaluator {
    /// Returns `(directSteps, arpEchoSteps)` for a given bar & instrument.
    /// When `arp` is active on melodic tracks (`piano`, `pad`, `lead`), chords with >= 2 notes
    /// unfold gracefully across subsequent empty steps so users both see and hear the arpeggio.
    static func evaluateArp(
        pattern: StudioTrackPattern,
        instrument: StudioInstrument,
        arpEnabled: Bool
    ) -> (primary: [Set<Int>], arpEchoes: [Set<Int>]) {
        guard arpEnabled && instrument.isMelodic else {
            return (pattern.steps, Array(repeating: [], count: 16))
        }

        var primary = pattern.steps
        var echoes = Array(repeating: Set<Int>(), count: 16)

        for step in 0..<16 {
            let chord = pattern.steps[step].sorted()
            guard chord.count >= 2 else { continue }
            // Keep lowest chord tone on the origin step, unfold upper tones onto consecutive open steps
            primary[step] = [chord[0]]
            for offset in 1..<chord.count {
                let targetStep = step + offset
                guard targetStep < 16 else { break }
                if pattern.steps[targetStep].isEmpty {
                    echoes[targetStep].insert(chord[offset])
                } else {
                    // Preserve harmony if the next step already carries user notes
                    primary[step].insert(chord[offset])
                }
            }
        }
        return (primary, echoes)
    }

    /// Maps playback step `0...15` to source pattern step accounting for `every 2 rev`.
    static func sourceStepIndex(playbackStep: Int, barIndex: Int, every2Rev: Bool) -> Int {
        if every2Rev && (barIndex % 2 == 1) {
            return 15 - playbackStep
        }
        return playbackStep
    }
}

// MARK: - Pure-Swift Real-Time Polyphonic Multi-Instrument DSP Engine

private struct StudioSynthTriggerEvent: Sendable {
    let instrument: StudioInstrument
    let frequency: Double          // Hz for melodic voices
    let drumVoice: StudioDrumVoice // Used when instrument == .drums
    let velocity: Float            // 0.0 ... 1.0
    let pan: Float                 // -1.0 (L) ... +1.0 (R)
    let durationScale: Double      // 1.0 normal, ~1.45 in halfTime
    let delaySamples: Int          // Sample-accurate micro-roll for arp chords
}

/// Lightweight JSON-serializable user composition draft for `StrudelSongStudioView`.
private struct StrudelSongStudioDraft: Codable, Equatable {
    var version: Int = 1
    var bpm: Int
    var bars: [StudioSongBar]
    var mutedInstruments: [Int]
    var soloedInstruments: [Int]
    var selectedInstrument: Int
    var selectedScale: String
    var activeStarter: String
    var activeTransforms: [String]
    var editingBarIndex: Int
    var loopSingleBar: Bool
    var isUserEdited: Bool
}

/// Thread-safe, zero-allocation steady-state DSP voice mixer invoked on the CoreAudio render thread.
private final class StudioSongDSPState: @unchecked Sendable {
    private static let maxPendingEvents = 128

    private struct PendingQueue {
        var events: [StudioSynthTriggerEvent] = []
        var clearRequested: Bool = false

        init() {
            events.reserveCapacity(StudioSongDSPState.maxPendingEvents)
        }
    }

    /// Precomputed per-sample multiplicative exponential decay factors (computed ONCE at init).
    private struct DecayFactors {
        let leadHarm: Float
        let leadMain: Float
        let pianoSecond: Float
        let pianoTine: Float
        let pianoMain: Float
        let bassBody: Float
        let bassPluck: Float
        let bassMain: Float
        let padSustain: Float
        let kickSweep: Float
        let kickBody: Float
        let kickClick: Float
        let snareShell: Float
        let snareWire: Float
        let hatMain: Float
        let rimSecond: Float
        let rimMain: Float
        let clapBurst1: Float
        let clapBurst2: Float
        let clapBurst3: Float
        let clapTail: Float

        init(dt: Double) {
            self.leadHarm = Float(exp(-6.8 * dt))
            self.leadMain = Float(exp(-5.0 * dt))
            self.pianoSecond = Float(exp(-3.8 * dt))
            self.pianoTine = Float(exp(-24.0 * dt))
            self.pianoMain = Float(exp(-2.45 * dt))
            self.bassBody = Float(exp(-6.2 * dt))
            self.bassPluck = Float(exp(-18.0 * dt))
            self.bassMain = Float(exp(-3.6 * dt))
            self.padSustain = Float(exp(-1.35 * dt))
            self.kickSweep = Float(exp(-39.0 * dt))
            self.kickBody = Float(exp(-17.5 * dt))
            self.kickClick = Float(exp(-260.0 * dt))
            self.snareShell = Float(exp(-34.0 * dt))
            self.snareWire = Float(exp(-23.0 * dt))
            self.hatMain = Float(exp(-72.0 * dt))
            self.rimSecond = Float(exp(-48.0 * dt))
            self.rimMain = Float(exp(-38.0 * dt))
            self.clapBurst1 = Float(exp(-220.0 * dt))
            self.clapBurst2 = Float(exp(-210.0 * dt))
            self.clapBurst3 = Float(exp(-190.0 * dt))
            self.clapTail = Float(exp(-17.5 * dt))
        }
    }

    private struct VoiceSlot {
        var active: Bool = false
        var instrument: StudioInstrument = .lead
        var drumVoice: StudioDrumVoice = .kick
        var frequency: Double = 440.0
        var velocity: Float = 0.7
        var gainL: Float = 0.7
        var gainR: Float = 0.7
        var phase1: Double = 0.0
        var phase2: Double = 0.0
        var phaseInc1: Double = 0.0
        var phaseInc2: Double = 0.0
        var elapsedSeconds: Double = 0.0
        var durationSeconds: Double = 0.35
        var delayRemaining: Int = 0
        var prevNoise: Float = 0.0
        var fastFadeOut: Bool = false
        var fastFadeGain: Float = 1.0
        // Precomputed multiplicative envelope states & per-sample decay multipliers (zero exp() in render loop)
        var env1: Float = 1.0
        var env2: Float = 1.0
        var env3: Float = 1.0
        var env4: Float = 1.0
        var decayMul1: Float = 1.0
        var decayMul2: Float = 1.0
        var decayMul3: Float = 1.0
        var decayMul4: Float = 1.0
    }

    private let sampleRate: Double
    private let invSampleRate: Double
    private let decayFactors: DecayFactors
    private let queueLock = OSAllocatedUnfairLock(initialState: PendingQueue())

    // Audio-thread exclusive fixed buffers (zero allocation during render)
    private var voices: [VoiceSlot]
    private var scratchEvents: [StudioSynthTriggerEvent]
    private var rngState: UInt32 = 0x5EED_CAFE

    init(sampleRate: Double) {
        let safeRate = sampleRate > 8_000 ? sampleRate : 44_100
        self.sampleRate = safeRate
        self.invSampleRate = 1.0 / safeRate
        self.decayFactors = DecayFactors(dt: 1.0 / safeRate)
        self.voices = Array(repeating: VoiceSlot(), count: 40)
        self.scratchEvents = []
        self.scratchEvents.reserveCapacity(Self.maxPendingEvents)
    }

    func enqueue(_ events: [StudioSynthTriggerEvent]) {
        guard !events.isEmpty else { return }
        queueLock.withLock { queue in
            let remaining = max(0, Self.maxPendingEvents - queue.events.count)
            if remaining > 0 {
                queue.events.append(contentsOf: events.prefix(remaining))
            }
        }
    }

    func requestClearAll() {
        queueLock.withLock { queue in
            queue.events.removeAll(keepingCapacity: true)
            queue.clearRequested = true
        }
    }

    @inline(__always)
    private func nextNoise() -> Float {
        rngState = rngState &* 1_664_525 &+ 1_013_904_223
        let normalized = Float(rngState >> 9) / Float(1 << 23)
        return (normalized * 2.0) - 1.0
    }

    private func spawnVoice(from event: StudioSynthTriggerEvent) {
        // Keep bass clean & punchy by smoothly damping any prior active bass voice over 12ms
        if event.instrument == .bass && event.delaySamples == 0 {
            for idx in 0..<voices.count where voices[idx].active && voices[idx].instrument == .bass {
                voices[idx].fastFadeOut = true
            }
        }

        // Find first free voice slot or steal the oldest sounding voice
        var targetIndex = -1
        var oldestRatio: Double = -1.0
        var oldestIndex = 0

        for idx in 0..<voices.count {
            if !voices[idx].active {
                targetIndex = idx
                break
            }
            let ratio = voices[idx].elapsedSeconds / max(voices[idx].durationSeconds, 0.05)
            if ratio > oldestRatio {
                oldestRatio = ratio
                oldestIndex = idx
            }
        }

        let slotIndex = targetIndex >= 0 ? targetIndex : oldestIndex

        let baseDuration: Double = {
            switch event.instrument {
            case .lead:
                return 0.38 * event.durationScale
            case .piano:
                return 0.96 * event.durationScale
            case .bass:
                return 0.44 * event.durationScale
            case .pad:
                return 1.55 * event.durationScale
            case .drums:
                switch event.drumVoice {
                case .kick: return 0.21
                case .snare: return 0.16
                case .hat: return 0.055
                case .rim: return 0.095
                case .clap: return 0.21
                }
            }
        }()

        // Equal-power stereo panning
        let clampedPan = min(max(event.pan, -1.0), 1.0)
        let angle = (Double(clampedPan) + 1.0) * (Double.pi * 0.25)

        let clampedFreq = max(28.0, min(event.frequency, 8_000.0))
        let twoPiDt = 2.0 * Double.pi * invSampleRate
        let df = decayFactors

        var phaseInc1 = 0.0
        var phaseInc2 = 0.0
        var decayMul1: Float = 1.0
        var decayMul2: Float = 1.0
        var decayMul3: Float = 1.0
        var decayMul4: Float = 1.0

        switch event.instrument {
        case .lead:
            phaseInc1 = twoPiDt * clampedFreq
            phaseInc2 = twoPiDt * (clampedFreq * 1.0022)
            decayMul1 = df.leadHarm
            decayMul2 = df.leadMain
        case .piano:
            phaseInc1 = twoPiDt * clampedFreq
            phaseInc2 = twoPiDt * 4.4
            decayMul1 = df.pianoSecond
            decayMul2 = df.pianoTine
            decayMul3 = df.pianoMain
        case .bass:
            phaseInc1 = twoPiDt * clampedFreq
            decayMul1 = df.bassBody
            decayMul2 = df.bassPluck
            decayMul3 = df.bassMain
        case .pad:
            phaseInc1 = twoPiDt * (clampedFreq * 0.9968)
            phaseInc2 = twoPiDt * (clampedFreq * 1.0032)
            decayMul1 = df.padSustain
        case .drums:
            switch event.drumVoice {
            case .kick:
                decayMul1 = df.kickSweep
                decayMul2 = df.kickBody
                decayMul3 = df.kickClick
            case .snare:
                phaseInc1 = twoPiDt * 190.0
                decayMul1 = df.snareShell
                decayMul2 = df.snareWire
            case .hat:
                phaseInc1 = twoPiDt * 6480.0
                phaseInc2 = twoPiDt * 9120.0
                decayMul1 = df.hatMain
            case .rim:
                phaseInc1 = twoPiDt * 680.0
                decayMul1 = df.rimSecond
                decayMul2 = df.rimMain
            case .clap:
                decayMul1 = df.clapBurst1
                decayMul2 = df.clapBurst2
                decayMul3 = df.clapBurst3
                decayMul4 = df.clapTail
            }
        }

        voices[slotIndex] = VoiceSlot(
            active: true,
            instrument: event.instrument,
            drumVoice: event.drumVoice,
            frequency: clampedFreq,
            velocity: min(max(event.velocity, 0.05), 1.0),
            gainL: Float(cos(angle)),
            gainR: Float(sin(angle)),
            phase1: 0.0,
            phase2: 0.0,
            phaseInc1: phaseInc1,
            phaseInc2: phaseInc2,
            elapsedSeconds: 0.0,
            durationSeconds: baseDuration,
            delayRemaining: max(0, event.delaySamples),
            prevNoise: 0.0,
            fastFadeOut: false,
            fastFadeGain: 1.0,
            env1: 1.0,
            env2: 1.0,
            env3: 1.0,
            env4: 1.0,
            decayMul1: decayMul1,
            decayMul2: decayMul2,
            decayMul3: decayMul3,
            decayMul4: decayMul4
        )
    }

    func render(frameCount: Int, audioBufferList: UnsafeMutablePointer<AudioBufferList>) {
        let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
        guard !abl.isEmpty else { return }

        let leftPtr = abl[0].mData?.assumingMemoryBound(to: Float.self)
        let rightPtr = abl.count > 1 ? abl[1].mData?.assumingMemoryBound(to: Float.self) : nil
        guard let outLBuf = leftPtr else { return }
        renderCore(frameCount: frameCount, outLBuf: outLBuf, rightPtr: rightPtr)
    }

    /// Pure-Swift offline stereo Float32 render path sharing the exact synthesis core as real-time CoreAudio.
    func renderOffline(frameCount: Int, left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>) {
        renderCore(frameCount: frameCount, outLBuf: left, rightPtr: right)
    }

    private func renderCore(
        frameCount: Int,
        outLBuf: UnsafeMutablePointer<Float>,
        rightPtr: UnsafeMutablePointer<Float>?
    ) {
        // 1. Non-blocking drain of pending trigger queue (zero priority inversion & zero heap allocation on CoreAudio RT thread)
        scratchEvents.removeAll(keepingCapacity: true)
        let drainedClear: Bool? = queueLock.withLockIfAvailable { queue -> Bool in
            let cleared = queue.clearRequested
            queue.clearRequested = false
            if !queue.events.isEmpty {
                let copyCount = min(queue.events.count, Self.maxPendingEvents)
                for idx in 0..<copyCount {
                    self.scratchEvents.append(queue.events[idx])
                }
                queue.events.removeAll(keepingCapacity: true)
            }
            return cleared
        }

        if drainedClear == true {
            for idx in 0..<voices.count {
                voices[idx].active = false
            }
        }
        for idx in 0..<scratchEvents.count {
            spawnVoice(from: scratchEvents[idx])
        }

        let twoPiDt = 2.0 * Double.pi * invSampleRate
        let dt = invSampleRate
        let fastFadeStep = Float(dt / 0.012) // 12ms click-free bass damping

        voices.withUnsafeMutableBufferPointer { voiceBuf in
            let voiceCount = voiceBuf.count

            for frame in 0..<frameCount {
                var mixL: Float = 0.0
                var mixR: Float = 0.0

                for idx in 0..<voiceCount {
                    guard voiceBuf[idx].active else { continue }

                    if voiceBuf[idx].delayRemaining > 0 {
                        voiceBuf[idx].delayRemaining -= 1
                        continue
                    }

                    let t = voiceBuf[idx].elapsedSeconds
                    let dur = voiceBuf[idx].durationSeconds
                    if t >= dur {
                        voiceBuf[idx].active = false
                        continue
                    }

                    let inst = voiceBuf[idx].instrument
                    var sampleL: Float = 0.0
                    var sampleR: Float = 0.0

                    switch inst {
                    case .lead:
                        // Warm harmonic pluck/lead with slight detuned unison (+3.8 cents)
                        voiceBuf[idx].phase1 += voiceBuf[idx].phaseInc1
                        voiceBuf[idx].phase2 += voiceBuf[idx].phaseInc2
                        let p1 = voiceBuf[idx].phase1
                        let p2 = voiceBuf[idx].phase2
                        let harmEnv = voiceBuf[idx].env1
                        let decay = voiceBuf[idx].env2
                        voiceBuf[idx].env1 = harmEnv * voiceBuf[idx].decayMul1
                        voiceBuf[idx].env2 = decay * voiceBuf[idx].decayMul2
                        let w1 = Float(sin(p1))
                            + 0.34 * Float(sin(2.0 * p1)) * harmEnv
                            + 0.16 * Float(sin(3.0 * p1)) * harmEnv
                            + 0.06 * Float(sin(4.0 * p1)) * harmEnv
                        let w2 = Float(sin(p2)) + 0.22 * Float(sin(2.0 * p2)) * harmEnv
                        let attack = Float(min(1.0, t / 0.006))
                        let tail = Float(min(1.0, (dur - t) / 0.035))
                        let mono = (w1 * 0.65 + w2 * 0.35) * attack * decay * tail * voiceBuf[idx].velocity * 0.27
                        sampleL = mono * voiceBuf[idx].gainL
                        sampleR = mono * voiceBuf[idx].gainR

                    case .piano:
                        // Lush Rhodes-style electric piano: warm fundamental + bell tine strike + gentle tremolo
                        voiceBuf[idx].phase1 += voiceBuf[idx].phaseInc1
                        let p = voiceBuf[idx].phase1
                        let tremPhase = voiceBuf[idx].phase2
                        voiceBuf[idx].phase2 = tremPhase + voiceBuf[idx].phaseInc2
                        let secondEnv = voiceBuf[idx].env1
                        let tineEnv = voiceBuf[idx].env2
                        let decay = voiceBuf[idx].env3
                        voiceBuf[idx].env1 = secondEnv * voiceBuf[idx].decayMul1
                        voiceBuf[idx].env2 = tineEnv * voiceBuf[idx].decayMul2
                        voiceBuf[idx].env3 = decay * voiceBuf[idx].decayMul3
                        let fundamental = Float(sin(p)) * 0.80
                        let second = Float(sin(2.0 * p)) * secondEnv * 0.22
                        let tine = (Float(sin(4.0 * p)) * 0.14 + Float(sin(7.0 * p)) * 0.06) * tineEnv
                        let tremolo = 1.0 + 0.045 * Float(sin(tremPhase))
                        let attack = Float(min(1.0, t / 0.004))
                        let tail = Float(min(1.0, (dur - t) / 0.065))
                        let mono = (fundamental + second + tine) * tremolo * attack * decay * tail * voiceBuf[idx].velocity * 0.23
                        sampleL = mono * voiceBuf[idx].gainL
                        sampleR = mono * voiceBuf[idx].gainR

                    case .bass:
                        // Tight sub-bass fundamental + warm analog low-pass triangle body
                        voiceBuf[idx].phase1 += voiceBuf[idx].phaseInc1
                        let p = voiceBuf[idx].phase1
                        let bodyEnv = voiceBuf[idx].env1
                        let pluckEnv = voiceBuf[idx].env2
                        let decay = voiceBuf[idx].env3
                        voiceBuf[idx].env1 = bodyEnv * voiceBuf[idx].decayMul1
                        voiceBuf[idx].env2 = pluckEnv * voiceBuf[idx].decayMul2
                        voiceBuf[idx].env3 = decay * voiceBuf[idx].decayMul3
                        let sub = Float(sin(p)) * 0.72
                        let body = Float(sin(2.0 * p)) * bodyEnv * 0.28
                        let pluck = Float(sin(3.0 * p)) * pluckEnv * 0.11
                        let attack = Float(min(1.0, t / 0.005))
                        let tail = Float(min(1.0, (dur - t) / 0.030))
                        let mono = (sub + body + pluck) * attack * decay * tail * voiceBuf[idx].velocity * 0.40
                        sampleL = mono * voiceBuf[idx].gainL
                        sampleR = mono * voiceBuf[idx].gainR

                    case .pad:
                        // Silky slow-attack shimmering 5th/octave string swell with natural stereo width
                        voiceBuf[idx].phase1 += voiceBuf[idx].phaseInc1
                        voiceBuf[idx].phase2 += voiceBuf[idx].phaseInc2
                        let p1 = voiceBuf[idx].phase1
                        let p2 = voiceBuf[idx].phase2
                        let rawAtk = Float(min(1.0, t / 0.22))
                        let attack = rawAtk * rawAtk
                        let sustainDecay = voiceBuf[idx].env1
                        if t >= 0.24 {
                            voiceBuf[idx].env1 = sustainDecay * voiceBuf[idx].decayMul1
                        }
                        let tail = Float(min(1.0, (dur - t) / 0.22))
                        let env = attack * sustainDecay * tail * voiceBuf[idx].velocity * 0.165
                        let shimmer1 = Float(sin(p1)) + 0.12 * Float(sin(1.5 * p1)) + 0.14 * Float(sin(2.0 * p1))
                        let shimmer2 = Float(sin(p2)) + 0.12 * Float(sin(1.5 * p2)) + 0.14 * Float(sin(2.0 * p2))
                        sampleL = (shimmer1 * 0.74 + shimmer2 * 0.26) * env
                        sampleR = (shimmer1 * 0.26 + shimmer2 * 0.74) * env

                    case .drums:
                        let n = nextNoise()
                        let prevN = voiceBuf[idx].prevNoise
                        voiceBuf[idx].prevNoise = n
                        let attack = Float(min(1.0, t / 0.0018))
                        let tail = Float(min(1.0, (dur - t) / 0.015))
                        var mono: Float = 0.0

                        switch voiceBuf[idx].drumVoice {
                        case .kick:
                            let sweepEnv = voiceBuf[idx].env1
                            let bodyEnv = voiceBuf[idx].env2
                            let clickEnv = voiceBuf[idx].env3
                            voiceBuf[idx].env1 = sweepEnv * voiceBuf[idx].decayMul1
                            voiceBuf[idx].env2 = bodyEnv * voiceBuf[idx].decayMul2
                            voiceBuf[idx].env3 = clickEnv * voiceBuf[idx].decayMul3
                            let sweepFreq = 48.0 + 112.0 * Double(sweepEnv)
                            voiceBuf[idx].phase1 += twoPiDt * sweepFreq
                            let body = Float(sin(voiceBuf[idx].phase1)) * bodyEnv
                            let click = clickEnv * 0.14
                            mono = (body + click) * attack * tail * voiceBuf[idx].velocity * 0.62

                        case .snare:
                            let p1 = voiceBuf[idx].phase1
                            voiceBuf[idx].phase1 = p1 + voiceBuf[idx].phaseInc1
                            let shellEnv = voiceBuf[idx].env1
                            let wireEnv = voiceBuf[idx].env2
                            voiceBuf[idx].env1 = shellEnv * voiceBuf[idx].decayMul1
                            voiceBuf[idx].env2 = wireEnv * voiceBuf[idx].decayMul2
                            let shell = Float(sin(p1)) * shellEnv * 0.34
                            let wireNoise = (n - prevN * 0.32) * wireEnv * 0.44
                            mono = (shell + wireNoise) * attack * tail * voiceBuf[idx].velocity * 0.50

                        case .hat:
                            let p1 = voiceBuf[idx].phase1
                            let p2 = voiceBuf[idx].phase2
                            voiceBuf[idx].phase1 = p1 + voiceBuf[idx].phaseInc1
                            voiceBuf[idx].phase2 = p2 + voiceBuf[idx].phaseInc2
                            let hatEnv = voiceBuf[idx].env1
                            voiceBuf[idx].env1 = hatEnv * voiceBuf[idx].decayMul1
                            let hpNoise = (n - prevN * 0.84) * 0.28
                            let metallic = Float(sin(p1)) * 0.10 + Float(sin(p2)) * 0.06
                            mono = (hpNoise + metallic) * hatEnv * attack * tail * voiceBuf[idx].velocity * 0.38

                        case .rim:
                            let p1 = voiceBuf[idx].phase1
                            voiceBuf[idx].phase1 = p1 + voiceBuf[idx].phaseInc1
                            let f2Env = voiceBuf[idx].env1
                            let mainEnv = voiceBuf[idx].env2
                            voiceBuf[idx].env1 = f2Env * voiceBuf[idx].decayMul1
                            voiceBuf[idx].env2 = mainEnv * voiceBuf[idx].decayMul2
                            let f1 = Float(sin(p1))
                            let f2 = Float(sin(2.0 * p1)) * f2Env * 0.30
                            mono = (f1 + f2) * mainEnv * attack * tail * voiceBuf[idx].velocity * 0.40

                        case .clap:
                            // Layered triple micro-burst studio handclap + airy tail
                            let burst1: Float
                            if t < 0.009 {
                                burst1 = voiceBuf[idx].env1
                                voiceBuf[idx].env1 = burst1 * voiceBuf[idx].decayMul1
                            } else {
                                burst1 = 0.0
                            }
                            let burst2: Float
                            if t >= 0.011 && t < 0.020 {
                                let e2 = voiceBuf[idx].env2
                                voiceBuf[idx].env2 = e2 * voiceBuf[idx].decayMul2
                                burst2 = e2 * 0.90
                            } else {
                                burst2 = 0.0
                            }
                            let burst3: Float
                            if t >= 0.022 && t < 0.032 {
                                let e3 = voiceBuf[idx].env3
                                voiceBuf[idx].env3 = e3 * voiceBuf[idx].decayMul3
                                burst3 = e3 * 0.95
                            } else {
                                burst3 = 0.0
                            }
                            let reverbTail: Float
                            if t >= 0.022 {
                                let e4 = voiceBuf[idx].env4
                                voiceBuf[idx].env4 = e4 * voiceBuf[idx].decayMul4
                                reverbTail = e4 * 0.62
                            } else {
                                reverbTail = 0.0
                            }
                            let bpNoise = (n - prevN * 0.45)
                            let env = max(max(burst1, burst2), max(burst3, reverbTail))
                            mono = bpNoise * env * tail * voiceBuf[idx].velocity * 0.48
                        }
                        sampleL = mono * voiceBuf[idx].gainL
                        sampleR = mono * voiceBuf[idx].gainR
                    }

                    if voiceBuf[idx].fastFadeOut {
                        voiceBuf[idx].fastFadeGain -= fastFadeStep
                        if voiceBuf[idx].fastFadeGain <= 0.0 {
                            voiceBuf[idx].active = false
                            continue
                        }
                        sampleL *= voiceBuf[idx].fastFadeGain
                        sampleR *= voiceBuf[idx].fastFadeGain
                    }

                    mixL += sampleL
                    mixR += sampleR
                    voiceBuf[idx].elapsedSeconds = t + dt
                }

                // Warm soft-clipping master bus limiter (mathematically guarantees zero digital clipping)
                let outL = tanhf(mixL * 0.92) * 0.82
                let outR = tanhf(mixR * 0.92) * 0.82

                if let outRBuf = rightPtr {
                    outLBuf[frame] = outL
                    outRBuf[frame] = outR
                } else {
                    outLBuf[frame] = (outL + outR) * 0.5
                }
            }
        }
    }
}

/// Safe, zero-external-file polyphonic 5-instrument synthesizer (`AVAudioEngine` + `AVAudioSourceNode`).
/// Strictly STOPPED by default (0% idle CPU), starts lazily off-main-actor on a dedicated serial audio queue
/// only on user Play or note audition, auto-releases after audition silence, and tears down cleanly on
/// disappear / background / workspace switch.
@MainActor
private final class StudioSongSynthEngine {
    /// Accessed exclusively on `audioQueue`.
    private final class SynthCore: @unchecked Sendable {
        var engine: AVAudioEngine?
        var sourceNode: AVAudioSourceNode?
        var dspState: StudioSongDSPState?
        var isRunning: Bool = false
    }

    private let audioQueue = DispatchQueue(label: "com.haskelllearning.audio.songsynth", qos: .userInitiated)
    private let core = SynthCore()
    private let generationLock = OSAllocatedUnfairLock(initialState: UInt64(0))
    private let activeDSPLock = OSAllocatedUnfairLock<StudioSongDSPState?>(initialState: nil)
    private let sampleRateLock = OSAllocatedUnfairLock<Double>(initialState: 44_100)
    private var isDesiredActive: Bool = false
    private var auditionAutoStopTask: Task<Void, Never>?

    deinit {
        generationLock.withLock { $0 &+= 1 }
        let oldDSP = activeDSPLock.withLock { dsp -> StudioSongDSPState? in
            let prev = dsp
            dsp = nil
            return prev
        }
        oldDSP?.requestClearAll()
        let coreRef = core
        audioQueue.async {
            coreRef.dspState?.requestClearAll()
            coreRef.engine?.stop()
            coreRef.engine?.reset()
            coreRef.engine = nil
            coreRef.sourceNode = nil
            coreRef.dspState = nil
            coreRef.isRunning = false
        }
    }

    var sampleRate: Double {
        sampleRateLock.withLock { $0 }
    }

    func prepareAndStartIfPossible() {
        auditionAutoStopTask?.cancel()
        auditionAutoStopTask = nil
        guard !isDesiredActive else { return }
        isDesiredActive = true
        let startGen = generationLock.withLock { gen -> UInt64 in
            gen &+= 1
            return gen
        }

        let coreRef = core
        let genLock = generationLock
        let dspLock = activeDSPLock
        let rateLock = sampleRateLock

        audioQueue.async {
            guard genLock.withLock({ $0 }) == startGen else { return }
            guard !coreRef.isRunning else { return }

            do {
                let session = AVAudioSession.sharedInstance()
                try session.setCategory(.ambient, options: [.mixWithOthers])
                try session.setActive(true, options: [])
            } catch {
                // Gracefully degrade on Simulator or restricted routes without stalling UI
            }

            guard genLock.withLock({ $0 }) == startGen else { return }

            let newEngine = AVAudioEngine()
            let hwRate = newEngine.outputNode.outputFormat(forBus: 0).sampleRate
            let resolvedRate = hwRate > 8_000 ? hwRate : 44_100
            guard let stereoFormat = AVAudioFormat(standardFormatWithSampleRate: resolvedRate, channels: 2) else {
                return
            }

            let newDSP = StudioSongDSPState(sampleRate: resolvedRate)
            let newSource = AVAudioSourceNode(format: stereoFormat) { _, _, frameCount, audioBufferList -> OSStatus in
                newDSP.render(frameCount: Int(frameCount), audioBufferList: audioBufferList)
                return noErr
            }

            newEngine.attach(newSource)
            newEngine.connect(newSource, to: newEngine.mainMixerNode, format: stereoFormat)
            newEngine.mainMixerNode.outputVolume = 0.78

            do {
                guard genLock.withLock({ $0 }) == startGen else {
                    newEngine.stop()
                    newEngine.reset()
                    return
                }
                newEngine.prepare()
                try newEngine.start()
                // Guard against a stop/background race that arrived while AVAudioEngine.start() ran
                guard genLock.withLock({ $0 }) == startGen else {
                    newDSP.requestClearAll()
                    newEngine.stop()
                    newEngine.reset()
                    return
                }
                coreRef.engine = newEngine
                coreRef.sourceNode = newSource
                coreRef.dspState = newDSP
                coreRef.isRunning = true
                rateLock.withLock { $0 = resolvedRate }
                dspLock.withLock { $0 = newDSP }
            } catch {
                newEngine.stop()
                newEngine.reset()
                coreRef.engine = nil
                coreRef.sourceNode = nil
                coreRef.dspState = nil
                coreRef.isRunning = false
                dspLock.withLock { $0 = nil }
            }
        }
    }

    func trigger(_ events: [StudioSynthTriggerEvent]) {
        guard isDesiredActive, !events.isEmpty else { return }
        if let dsp = activeDSPLock.withLock({ $0 }) {
            dsp.enqueue(events)
            return
        }
        // Cold-start path: serialize immediately behind in-flight audioQueue engine start so beat 0 plays cleanly
        let expectedGen = generationLock.withLock { $0 }
        let coreRef = core
        let genLock = generationLock
        audioQueue.async {
            guard genLock.withLock({ $0 }) == expectedGen, coreRef.isRunning else { return }
            coreRef.dspState?.enqueue(events)
        }
    }

    /// Plays a gentle instant preview note when the user paints on the sequencer while paused,
    /// then automatically tears down `AVAudioEngine` after 1.8s of silence to preserve 0% idle CPU.
    func audition(_ event: StudioSynthTriggerEvent, keepAliveForPlayback: Bool) {
        if !isDesiredActive {
            prepareAndStartIfPossible()
        }
        trigger([event])

        if !keepAliveForPlayback {
            auditionAutoStopTask?.cancel()
            auditionAutoStopTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 1_800_000_000)
                guard !Task.isCancelled else { return }
                self?.stopAndRelease()
            }
        }
    }

    func stopAndRelease() {
        auditionAutoStopTask?.cancel()
        auditionAutoStopTask = nil
        isDesiredActive = false
        generationLock.withLock { $0 &+= 1 }
        let oldDSP = activeDSPLock.withLock { dsp -> StudioSongDSPState? in
            let prev = dsp
            dsp = nil
            return prev
        }
        oldDSP?.requestClearAll()

        let coreRef = core
        audioQueue.async {
            coreRef.dspState?.requestClearAll()
            coreRef.engine?.stop()
            coreRef.engine?.reset()
            coreRef.engine = nil
            coreRef.sourceNode = nil
            coreRef.dspState = nil
            coreRef.isRunning = false
        }
    }
}

/// Snapshot of current song composition synced into `SongPlaybackClock` without triggering view invalidations.
private struct StudioPlaybackSnapshot: Sendable {
    var bars: [StudioSongBar] = StudioSongTemplates.preludeDMinor
    var scale: StudioMusicalScale = .dMinorPentatonic
    var bpm: Int = 104
    var mutedInstruments: Set<StudioInstrument> = []
    var soloedInstruments: Set<StudioInstrument> = []
    var activeTransforms: [StudioSongTransform] = []
    var loopSingleBar: Bool = false
    var focusedBarIndex: Int = 0

    func isAudible(_ instrument: StudioInstrument) -> Bool {
        if !soloedInstruments.isEmpty {
            return soloedInstruments.contains(instrument)
        }
        return !mutedInstruments.contains(instrument)
    }

    var hasSwing: Bool { activeTransforms.contains(.swing) }
    var hasEvery2Rev: Bool { activeTransforms.contains(.every2Rev) }
    var hasArp: Bool { activeTransforms.contains(.arp) }
    var hasHalfTime: Bool { activeTransforms.contains(.halfTime) }
    var transposeSemitones: Int { activeTransforms.contains(.transposePlus2) ? 2 : 0 }
}

/// Isolated 120fps playback clock observed ONLY by `SongPlayheadCanvas`, `SongPlayTransportButton`,
/// `SongPlaybackReadoutBadge`, and `SongBarPlayingBeacon` — guarantees ZERO scrolling or parent view invalidation!
@MainActor
@Observable
private final class SongPlaybackClock {
    var isPlaying: Bool = false
    var currentBar: Int = 0
    var currentStep: Int = 0
    var activeDisplayStep: Int = 0
    var stepPulseCount: Int = 0

    @ObservationIgnored private var playbackTask: Task<Void, Never>?
    @ObservationIgnored private let synthEngine = StudioSongSynthEngine()
    @ObservationIgnored private var snapshot = StudioPlaybackSnapshot()

    func sync(_ newSnapshot: StudioPlaybackSnapshot) {
        self.snapshot = newSnapshot
    }

    func auditionCell(instrument: StudioInstrument, rowValue: Int) {
        let transpose = snapshot.transposeSemitones
        let event: StudioSynthTriggerEvent
        if instrument == .drums {
            let voice = StudioDrumVoice(rawValue: rowValue) ?? .kick
            event = StudioSynthTriggerEvent(
                instrument: .drums,
                frequency: 0,
                drumVoice: voice,
                velocity: 0.72,
                pan: Self.drumPan(for: voice),
                durationScale: 1.0,
                delaySamples: 0
            )
        } else {
            let midi = snapshot.scale.midiNote(forDegree: rowValue, instrument: instrument, transposeSemitones: transpose)
            let freq = StudioMusicalScale.frequency(forMidi: midi)
            event = StudioSynthTriggerEvent(
                instrument: instrument,
                frequency: freq,
                drumVoice: .kick,
                velocity: 0.78,
                pan: Self.melodicPan(for: instrument, degree: rowValue),
                durationScale: snapshot.hasHalfTime ? 1.35 : 1.0,
                delaySamples: 0
            )
        }
        synthEngine.audition(event, keepAliveForPlayback: isPlaying)
    }

    func start(fromBar startBar: Int) {
        stop()
        synthEngine.prepareAndStartIfPossible()
        let clampedBar = min(max(startBar, 0), 3)
        currentBar = clampedBar
        currentStep = 0
        activeDisplayStep = StudioPureEvaluator.sourceStepIndex(
            playbackStep: 0,
            barIndex: clampedBar,
            every2Rev: snapshot.hasEvery2Rev
        )
        isPlaying = true

        playbackTask = Task { @MainActor [weak self] in
            let clock = ContinuousClock()
            var nextTick = clock.now
            var barCursor = clampedBar
            var stepCursor = 0

            while !Task.isCancelled {
                guard let self, self.isPlaying else { break }
                let cfg = self.snapshot

                if cfg.loopSingleBar {
                    barCursor = min(max(cfg.focusedBarIndex, 0), 3)
                }

                let sourceStep = StudioPureEvaluator.sourceStepIndex(
                    playbackStep: stepCursor,
                    barIndex: barCursor,
                    every2Rev: cfg.hasEvery2Rev
                )

                self.currentBar = barCursor
                self.currentStep = stepCursor
                self.activeDisplayStep = sourceStep
                self.stepPulseCount &+= 1

                let events = Self.collectEvents(
                    forBar: barCursor,
                    sourceStep: sourceStep,
                    config: cfg,
                    sampleRate: self.synthEngine.sampleRate
                )
                self.synthEngine.trigger(events)

                let baseStepSeconds = 60.0 / Double(max(cfg.bpm, 60)) / 4.0
                let tempoMultiplier = cfg.hasHalfTime ? 2.0 : 1.0
                let swingFactor: Double = cfg.hasSwing
                    ? ((stepCursor % 2 == 0) ? 1.22 : 0.78)
                    : 1.0
                let stepDuration = baseStepSeconds * tempoMultiplier * swingFactor

                nextTick += .seconds(stepDuration)
                try? await Task.sleep(until: nextTick, clock: clock)
                guard !Task.isCancelled else { break }

                stepCursor += 1
                if stepCursor >= 16 {
                    stepCursor = 0
                    if !self.snapshot.loopSingleBar {
                        barCursor = (barCursor + 1) % 4
                    }
                }
            }
        }
    }

    func stop() {
        playbackTask?.cancel()
        playbackTask = nil
        isPlaying = false
        synthEngine.stopAndRelease()
    }

    nonisolated private static func melodicPan(for instrument: StudioInstrument, degree: Int) -> Float {
        switch instrument {
        case .lead:
            return 0.12
        case .piano:
            // Subtle natural stereo piano keybed spread
            return Float(-0.22 + (Double(degree) / 7.0) * 0.34)
        case .bass:
            return 0.0
        case .pad:
            return 0.0
        case .drums:
            return 0.0
        }
    }

    nonisolated private static func drumPan(for voice: StudioDrumVoice) -> Float {
        switch voice {
        case .kick: return 0.0
        case .snare: return -0.04
        case .hat: return 0.18
        case .rim: return -0.16
        case .clap: return 0.12
        }
    }

    nonisolated fileprivate static func collectEvents(
        forBar barIndex: Int,
        sourceStep: Int,
        config: StudioPlaybackSnapshot,
        sampleRate: Double
    ) -> [StudioSynthTriggerEvent] {
        guard config.bars.indices.contains(barIndex) else { return [] }
        let bar = config.bars[barIndex]
        let durationScale = config.hasHalfTime ? 1.45 : 1.0
        let transpose = config.transposeSemitones
        var events: [StudioSynthTriggerEvent] = []
        events.reserveCapacity(12)

        for instrument in StudioInstrument.allCases {
            guard config.isAudible(instrument) else { continue }
            let rawPattern = bar[instrument]

            if instrument == .drums {
                let voices = rawPattern.steps[sourceStep]
                for rawVoice in voices {
                    guard let drum = StudioDrumVoice(rawValue: rawVoice) else { continue }
                    let accentVel: Float = (sourceStep % 4 == 0) ? 0.88 : 0.72
                    events.append(
                        StudioSynthTriggerEvent(
                            instrument: .drums,
                            frequency: 0,
                            drumVoice: drum,
                            velocity: accentVel,
                            pan: drumPan(for: drum),
                            durationScale: 1.0,
                            delaySamples: 0
                        )
                    )
                }
            } else {
                let eval = StudioPureEvaluator.evaluateArp(
                    pattern: rawPattern,
                    instrument: instrument,
                    arpEnabled: config.hasArp
                )
                let combined = eval.primary[sourceStep].union(eval.arpEchoes[sourceStep]).sorted()
                guard !combined.isEmpty else { continue }

                // Gentle polyphonic gain compensation so 4-note chords never overpower solo notes
                let polyScale: Float = combined.count > 1
                    ? (1.0 / sqrt(Float(combined.count) * 0.72))
                    : 1.0
                let baseVelocity: Float = (instrument == .pad) ? 0.74 : 0.84

                for (chordIdx, degree) in combined.enumerated() {
                    let midi = config.scale.midiNote(
                        forDegree: degree,
                        instrument: instrument,
                        transposeSemitones: transpose
                    )
                    let freq = StudioMusicalScale.frequency(forMidi: midi)
                    // Micro-harp roll on simultaneous chord tones when arp is active
                    let microDelay = (config.hasArp && combined.count > 1)
                        ? Int(sampleRate * 0.028 * Double(chordIdx))
                        : 0
                    events.append(
                        StudioSynthTriggerEvent(
                            instrument: instrument,
                            frequency: freq,
                            drumVoice: .kick,
                            velocity: min(1.0, baseVelocity * polyScale),
                            pan: melodicPan(for: instrument, degree: degree),
                            durationScale: durationScale,
                            delaySamples: microDelay
                        )
                    )
                }
            }
        }
        return events
    }
}

// MARK: - Instrument 04 Main Workspace View

private enum StrudelStudioLoopMode: String, CaseIterable, Identifiable, Hashable {
    case fullSong
    case singleBar

    var id: String { rawValue }

    var title: String {
        switch self {
        case .fullSong: return "整曲循环"
        case .singleBar: return "单节精修"
        }
    }
}

private struct StrudelDestructiveDialogsModifier: ViewModifier {
    @Binding var showClearWholeSong: Bool
    @Binding var pendingClearSlot: StudioDraftSlot?
    let onConfirmClearWholeSong: () -> Void
    let onConfirmClearSlot: (StudioDraftSlot) -> Void

    private var slotDialogPresented: Binding<Bool> {
        Binding(
            get: { pendingClearSlot != nil },
            set: { presented in
                if !presented {
                    pendingClearSlot = nil
                }
            }
        )
    }

    private var slotDialogTitle: String {
        if let slot = pendingClearSlot {
            return "清空\(slot.title)已保存的草稿？"
        }
        return "清空槽位草稿？"
    }

    func body(content: Content) -> some View {
        content
            .confirmationDialog(
                "清空整首 4 小节曲目？",
                isPresented: $showClearWholeSong,
                titleVisibility: .visible
            ) {
                Button("清空整曲", role: .destructive) {
                    onConfirmClearWholeSong()
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("将清空当前全部 4 小节的音符与鼓点编排，此操作无法撤销。")
            }
            .confirmationDialog(
                slotDialogTitle,
                isPresented: slotDialogPresented,
                titleVisibility: .visible,
                presenting: pendingClearSlot
            ) { slot in
                Button("清空\(slot.title)", role: .destructive) {
                    onConfirmClearSlot(slot)
                    pendingClearSlot = nil
                }
                Button("取消", role: .cancel) {
                    pendingClearSlot = nil
                }
            } message: { slot in
                Text("将永久删除\(slot.title)中保存的编曲草稿。")
            }
    }
}

public struct StrudelSongStudioView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.studioPlaygroundWidth) private var playgroundWidth
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var bars: [StudioSongBar] = StudioSongTemplates.preludeDMinor
    @State private var activeStarter: StudioSongStarter = .preludeDMinor
    @State private var isUserEdited: Bool = false
    @State private var editingBarIndex: Int = 2 // Open directly on Bar 3 so users immediately see the rich Lead + Chord + Bass groove!
    @State private var selectedInstrument: StudioInstrument = .lead
    @State private var selectedScale: StudioMusicalScale = .dMinorPentatonic
    @State private var bpm: Int = 104
    @State private var loopSingleBar: Bool = false
    @State private var mutedInstruments: Set<StudioInstrument> = []
    @State private var soloedInstruments: Set<StudioInstrument> = []
    @State private var activeTransforms: [StudioSongTransform] = []

    /// Strictly isolated 120fps clock: NEVER read in parent `body`!
    @State private var playbackClock = SongPlaybackClock()

    // Draft persistence, 3 persistent slots, WAV offline render & debounced syntax highlighting state
    @State private var activeSlot: StudioDraftSlot = .slot1
    @State private var isRenderingWAV: Bool = false
    @State private var exportedWAVItem: StudioExportedWAVItem? = nil
    @State private var wavExportTask: Task<Void, Never>? = nil
    @State private var didRestoreDraft: Bool = false
    @State private var lastPersistedDraftJSON: String? = nil
    @State private var draftSaveTask: Task<Void, Never>? = nil
    @State private var highlightedStrudelCode: AttributedString = AttributedString("")
    @State private var highlightDebounceTask: Task<Void, Never>? = nil
    @State private var showClearWholeSongConfirmation: Bool = false
    @State private var pendingClearSlot: StudioDraftSlot? = nil

    private static let bpmPresets: [Int] = [88, 104, 118, 132]

    public init() {}

    private var isWideLandscape: Bool {
        playgroundWidth >= 900 && horizontalSizeClass != .compact
    }

    private var isCompactNarrow: Bool {
        horizontalSizeClass == .compact || (playgroundWidth > 0 && playgroundWidth < 520)
    }

    private var currentBar: StudioSongBar {
        bars[min(max(editingBarIndex, 0), 3)]
    }

    private var transposeSemitones: Int {
        activeTransforms.contains(.transposePlus2) ? 2 : 0
    }

    private var hasArp: Bool {
        activeTransforms.contains(.arp)
    }

    private var hasEvery2Rev: Bool {
        activeTransforms.contains(.every2Rev)
    }

    public var body: some View {
        let activeBar = currentBar
        let activePattern = activeBar[selectedInstrument]
        let arpEval = StudioPureEvaluator.evaluateArp(
            pattern: activePattern,
            instrument: selectedInstrument,
            arpEnabled: hasArp
        )
        let ghostSteps = computeHarmonicGhostSteps(in: activeBar, excluding: selectedInstrument)

        VStack(alignment: .leading, spacing: 16) {
            // 1. Song Masthead, Starter Switchers & Transport Strip
            songHeaderAndTransportPlate

            // 2. 4-Bar Arrangement Strip + Scale Picker & Bar Actions
            arrangementAndScaleSection

            // 3. 5-Instrument Track Mixer Bar (主奏 | 电钢 | 贝斯 | 弦乐 | 鼓组)
            trackMixerSection(activeBar: activeBar)

            // 4. 120fps Single-Canvas Interactive Piano Roll / Drum Sequencer
            sequencerStageSection(
                activePattern: activePattern,
                arpPrimarySteps: arpEval.primary,
                arpEchoSteps: arpEval.arpEchoes,
                ghostSteps: ghostSteps
            )

            HairlineDivider()

            // 5. Pure-Function Song Combinators + Live Haskell / Strudel `stack [ ... ]` Code Well
            if isWideLandscape {
                HStack(alignment: .top, spacing: 24) {
                    combinatorsSection
                        .frame(width: min(max(playgroundWidth * 0.36, 310), 388), alignment: .topLeading)

                    strudelCodeWellSection
                        .padding(.leading, 24)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        .overlay(alignment: .leading) {
                            Rectangle()
                                .fill(palette.hairline)
                                .frame(width: 0.5)
                        }
                }
            } else {
                VStack(alignment: .leading, spacing: 18) {
                    combinatorsSection
                    HairlineDivider()
                    strudelCodeWellSection
                }
            }
        }
        .onAppear {
            restoreDraftIfNeeded()
            syncClockSnapshot()
            if highlightedStrudelCode.characters.isEmpty {
                refreshHighlightedCodeImmediately()
            }
        }
        .onChange(of: bars) { _, _ in
            syncClockSnapshot()
            scheduleCodeHighlightUpdate()
            scheduleDraftSave()
        }
        .onChange(of: selectedScale) { _, _ in
            syncClockSnapshot()
            scheduleCodeHighlightUpdate()
            scheduleDraftSave()
        }
        .onChange(of: bpm) { _, _ in
            syncClockSnapshot()
            scheduleCodeHighlightUpdate()
            scheduleDraftSave()
        }
        .onChange(of: loopSingleBar) { _, _ in
            syncClockSnapshot()
            scheduleDraftSave()
        }
        .onChange(of: editingBarIndex) { _, _ in
            syncClockSnapshot()
            scheduleDraftSave()
        }
        .onChange(of: selectedInstrument) { _, _ in
            scheduleDraftSave()
        }
        .onChange(of: mutedInstruments) { _, _ in
            syncClockSnapshot()
            scheduleCodeHighlightUpdate()
            scheduleDraftSave()
        }
        .onChange(of: soloedInstruments) { _, _ in
            syncClockSnapshot()
            scheduleCodeHighlightUpdate()
            scheduleDraftSave()
        }
        .onChange(of: activeTransforms) { _, _ in
            syncClockSnapshot()
            scheduleCodeHighlightUpdate()
            scheduleDraftSave()
        }
        .onChange(of: activeStarter) { _, _ in
            scheduleCodeHighlightUpdate()
            scheduleDraftSave()
        }
        .onDisappear {
            playbackClock.stop()
            wavExportTask?.cancel()
            wavExportTask = nil
            isRenderingWAV = false
            highlightDebounceTask?.cancel()
            highlightDebounceTask = nil
            flushPendingDraftSave()
        }
        .sheet(item: $exportedWAVItem) { item in
            StudioActivityShareSheet(url: item.url)
                .ignoresSafeArea()
        }
        .modifier(
            StrudelDestructiveDialogsModifier(
                showClearWholeSong: $showClearWholeSongConfirmation,
                pendingClearSlot: $pendingClearSlot,
                onConfirmClearWholeSong: clearWholeSong,
                onConfirmClearSlot: clearSlot
            )
        )
        .background(ReductionActiveModeAudioGuard {
            playbackClock.stop()
            flushPendingDraftSave()
        })
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                playbackClock.stop()
                flushPendingDraftSave()
            }
        }
        .onChange(of: store.reductionSubmode) { _, mode in
            if mode != .playgrounds {
                playbackClock.stop()
                flushPendingDraftSave()
            }
        }
        .onChange(of: store.selectedPlayground) { _, kind in
            if kind != .songStudio {
                playbackClock.stop()
                flushPendingDraftSave()
            }
        }
    }

    // MARK: Section 1 — Song Header, Starters & Hardware Transport

    private var songHeaderAndTransportPlate: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Top row: Active Song Title + Starter Template Switchers
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 12) {
                    songTitleGroup
                    Spacer(minLength: 8)
                    starterSwitcherStrip
                }

                VStack(alignment: .leading, spacing: 10) {
                    songTitleGroup
                    starterSwitcherStrip
                }
            }

            // Bottom row: Primary Play/Stop + Live Position Badge + Loop Mode + BPM + Offline WAV Export
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 10) {
                    SongPlayTransportButton(
                        clock: playbackClock,
                        onStart: {
                            playbackClock.start(fromBar: loopSingleBar ? editingBarIndex : 0)
                        }
                    )
                    SongPlaybackReadoutBadge(
                        clock: playbackClock,
                        loopSingleBar: loopSingleBar
                    )
                    Spacer(minLength: 6)
                    loopModeToggle
                    studioBpmStepper
                    wavExportButton
                }

                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        SongPlayTransportButton(
                            clock: playbackClock,
                            onStart: {
                                playbackClock.start(fromBar: loopSingleBar ? editingBarIndex : 0)
                            }
                        )
                        SongPlaybackReadoutBadge(
                            clock: playbackClock,
                            loopSingleBar: loopSingleBar
                        )
                        Spacer(minLength: 0)
                        wavExportButton
                    }
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) {
                            loopModeToggle
                            Spacer(minLength: 4)
                            studioBpmStepper
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            loopModeToggle
                            ScrollView(.horizontal, showsIndicators: false) {
                                studioBpmStepper
                            }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .fill(palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.75)
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
    }

    private var songTitleGroup: some View {
        HStack(alignment: .center, spacing: 8) {
            Text(activeStarter.songTitle)
                .font(EditorialFonts.scaledCardTitle(fontScale))
                .foregroundStyle(palette.ink)
                .lineLimit(1)

            Text(isUserEdited ? "已编修 · \(selectedScale.displayName)" : activeStarter.songSubtitle)
                .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale))
                .foregroundStyle(palette.mutedInk)
                .lineLimit(1)
        }
    }

    private var starterSwitcherStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                // 3 Persistent Draft Slots (曲目 1 / 曲目 2 / 曲目 3) backed by `store.strudelStudioSlotsJSON`
                HStack(spacing: 2) {
                    ForEach(StudioDraftSlot.allCases) { slot in
                        let isSelected = activeSlot == slot
                        let hasSaved = store.strudelStudioSlotsJSON[slot.rawValue] != nil
                        Button {
                            selectOrLoadSlot(slot)
                        } label: {
                            HStack(spacing: 4) {
                                Circle()
                                    .fill(hasSaved ? palette.verified : palette.mutedInk.opacity(0.32))
                                    .frame(width: 5.5, height: 5.5)
                                Text(slot.title)
                                    .font(EditorialFonts.scaled(11.5, weight: isSelected ? .bold : .medium, scale: fontScale))
                                    .foregroundStyle(isSelected ? palette.tintedSelectionInk : palette.secondaryInk)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 10)
                            .frame(minHeight: EditorialMetrics.minTapTarget - 4)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(isSelected ? palette.tintedSelectionFill : Color.clear)
                            )
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(isSelected ? palette.tintedSelectionBorder : Color.clear, lineWidth: 1.0)
                            )
                        }
                        .buttonStyle(StudioTactileButtonStyle())
                        .contextMenu {
                            Button {
                                saveCurrentToSlot(slot)
                            } label: {
                                Label("保存当前编曲至\(slot.title)", systemImage: "square.and.arrow.down")
                            }
                            if hasSaved {
                                Button(role: .destructive) {
                                    StudioHaptics.tap()
                                    pendingClearSlot = slot
                                } label: {
                                    Label("清空\(slot.title)", systemImage: "trash")
                                }
                            }
                        }
                        .accessibilityLabel("\(slot.title)\(hasSaved ? "，已保存草稿" : "，空槽位")")
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }

                    Button {
                        saveCurrentToSlot(activeSlot)
                    } label: {
                        Image(systemName: "square.and.arrow.down")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(palette.accent)
                            .frame(minWidth: EditorialMetrics.minTapTarget - 4, minHeight: EditorialMetrics.minTapTarget - 4)
                    }
                    .buttonStyle(StudioTactileButtonStyle())
                    .accessibilityLabel("保存当前曲目到\(activeSlot.title)")
                }
                .padding(3)
                .background(Capsule(style: .continuous).fill(palette.linen))
                .overlay(Capsule(style: .continuous).strokeBorder(palette.hairline, lineWidth: 0.65))

                // Compact Musical Template Menu (4 Curated Presets + Default & Blank)
                Menu {
                    Section("精选音乐模板") {
                        ForEach(StudioSongStarter.curatedTemplates) { starter in
                            Button {
                                loadStarter(starter)
                            } label: {
                                Label(
                                    starter.pickerLabel,
                                    systemImage: (activeStarter == starter && !isUserEdited) ? "checkmark" : "music.note"
                                )
                            }
                        }
                    }
                    Divider()
                    Button {
                        loadStarter(.preludeDMinor)
                    } label: {
                        Label(StudioSongStarter.preludeDMinor.pickerLabel, systemImage: "sparkles")
                    }
                    Button {
                        loadStarter(.blankCanvas)
                    } label: {
                        Label(StudioSongStarter.blankCanvas.pickerLabel, systemImage: "square.dashed")
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "music.note.list")
                            .font(.caption.weight(.semibold))
                        Text("模板")
                            .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
                        Image(systemName: "chevron.down")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(palette.mutedInk)
                    }
                    .foregroundStyle(palette.ink)
                    .padding(.horizontal, 12)
                    .frame(minHeight: EditorialMetrics.minTapTarget)
                    .background(Capsule(style: .continuous).fill(palette.elevatedSurface))
                    .overlay(Capsule(style: .continuous).strokeBorder(palette.hairline, lineWidth: 0.75))
                }
                .accessibilityIdentifier("strudel_template_menu")
                .accessibilityLabel("切换音乐模板")
            }
        }
    }

    private var wavExportButton: some View {
        Button {
            exportWAVOffline()
        } label: {
            HStack(spacing: 5) {
                if isRenderingWAV {
                    ProgressView()
                        .controlSize(.mini)
                } else {
                    Image(systemName: "square.and.arrow.up")
                        .font(.caption.weight(.semibold))
                }
                Text(isRenderingWAV ? "渲染中" : "导出 WAV")
                    .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
            }
        }
        .buttonStyle(EditorialOutlineButtonStyle(compact: true))
        .disabled(isRenderingWAV)
        .accessibilityIdentifier("strudel_export_wav_button")
        .accessibilityLabel("离线渲染并导出 4 小节 WAV 音频")
    }

    private var loopModeToggle: some View {
        StudioLiquidSegmentedControl(
            options: StrudelStudioLoopMode.allCases,
            selection: loopSingleBar ? .singleBar : .fullSong,
            style: .compact,
            accessibilityTitle: "播放循环模式",
            title: \.title,
            accessibilityId: { mode in
                mode == .fullSong ? "strudel_loop_full" : "strudel_loop_single"
            },
            onSelect: { newMode in
                let targetSingleBar = (newMode == .singleBar)
                guard loopSingleBar != targetSingleBar else { return }
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    loopSingleBar = targetSingleBar
                }
            }
        )
    }

    private var studioBpmStepper: some View {
        HStack(spacing: 1) {
            ForEach(Self.bpmPresets, id: \.self) { value in
                let selected = bpm == value
                Button {
                    StudioHaptics.selection()
                    bpm = value
                } label: {
                    Text("\(value)")
                        .font(EditorialFonts.scaledCode(11.5, weight: selected ? .bold : .medium, scale: fontScale).monospacedDigit())
                        .foregroundStyle(selected ? palette.tintedSelectionInk : palette.secondaryInk)
                        .frame(minWidth: EditorialMetrics.minTapTarget - 4, minHeight: EditorialMetrics.minTapTarget - 4)
                        .background(
                            Capsule(style: .continuous)
                                .fill(selected ? palette.tintedSelectionFill : Color.clear)
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(selected ? palette.tintedSelectionBorder : Color.clear, lineWidth: 1.0)
                        )
                }
                .buttonStyle(StudioTactileButtonStyle())
                .accessibilityLabel("\(value) BPM")
            }

            Text("BPM")
                .font(EditorialFonts.scaledCode(10, weight: .medium, scale: fontScale))
                .foregroundStyle(palette.mutedInk)
                .padding(.trailing, 8)
        }
        .padding(.vertical, 2)
        .padding(.leading, 2)
        .background(Capsule(style: .continuous).fill(palette.linen))
        .overlay(Capsule(style: .continuous).strokeBorder(palette.hairline, lineWidth: 0.65))
    }

    // MARK: Section 2 — 4-Bar Arrangement Timeline & Scale / Creative Bar Actions

    private var arrangementAndScaleSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            // 4 Arrangement Bar Cards (2×2 grid on compact iPhone so each card breathes cleanly; 4-across on wide)
            if isCompactNarrow {
                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        barArrangementCard(barIndex: 0)
                        barArrangementCard(barIndex: 1)
                    }
                    HStack(spacing: 8) {
                        barArrangementCard(barIndex: 2)
                        barArrangementCard(barIndex: 3)
                    }
                }
            } else {
                HStack(spacing: 8) {
                    ForEach(0..<4, id: \.self) { barIdx in
                        barArrangementCard(barIndex: barIdx)
                    }
                }
            }

            // Scale Picker + Per-Bar Creative Actions
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 10) {
                    scalePickerContent
                    Spacer(minLength: 6)
                    barCreativeActionsContent
                }

                VStack(alignment: .leading, spacing: 8) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        scalePickerContent
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        barCreativeActionsContent
                    }
                }
            }
        }
    }

    private func barArrangementCard(barIndex: Int) -> some View {
        let isEditing = editingBarIndex == barIndex
        let bar = bars[barIndex]
        let sectionTag = StudioSongTemplates.barSectionTags[barIndex]
        let isReversedBar = hasEvery2Rev && (barIndex % 2 == 1)

        return Button {
            guard editingBarIndex != barIndex else { return }
            StudioHaptics.selection()
            EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                editingBarIndex = barIndex
            }
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 5) {
                    Text("Bar \(barIndex + 1)")
                        .font(EditorialFonts.scaledCode(12, weight: .bold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(isEditing ? palette.tintedSelectionInk : palette.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)

                    Text(isReversedBar ? "rev" : sectionTag)
                        .font(EditorialFonts.scaled(10.5, weight: .medium, scale: fontScale))
                        .foregroundStyle(isReversedBar ? palette.tintedSelectionInk : palette.mutedInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)

                    Spacer(minLength: 2)

                    SongBarPlayingBeacon(clock: playbackClock, barIndex: barIndex)
                }

                // Mini 5-instrument activity strip (instant visual song structure map)
                HStack(spacing: 3) {
                    ForEach(StudioInstrument.allCases) { inst in
                        let hasNotes = !bar[inst].isEmpty
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(hasNotes ? inst.accentColor(in: palette) : palette.linen)
                            .frame(height: 4)
                            .opacity(hasNotes ? (isAudibleInMixer(inst) ? 0.92 : 0.25) : 0.7)
                    }
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(isEditing ? palette.tintedSelectionFill : palette.folio)
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .strokeBorder(
                        isEditing ? palette.tintedSelectionBorder : palette.hairline,
                        lineWidth: isEditing ? 1.0 : 0.7
                    )
            )
            .studioTopHighlight(cornerRadius: StudioRadius.sm, palette: palette)
        }
        .buttonStyle(StudioTactileButtonStyle())
        .accessibilityLabel("小节 Bar \(barIndex + 1) \(sectionTag)，共 \(bar.totalNoteCount) 个音符")
        .accessibilityAddTraits(isEditing ? .isSelected : [])
    }

    private var scalePickerContent: some View {
        HStack(spacing: 6) {
            Image(systemName: "music.quarternote.3")
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.mutedInk)
                .padding(.trailing, 2)
                .accessibilityHidden(true)

            ForEach(StudioMusicalScale.allCases) { scale in
                let isSelected = selectedScale == scale
                Button {
                    guard selectedScale != scale else { return }
                    StudioHaptics.selection()
                    selectedScale = scale
                } label: {
                    Text(scale.displayName)
                        .font(EditorialFonts.scaled(11.5, weight: isSelected ? .bold : .medium, scale: fontScale))
                        .foregroundStyle(isSelected ? palette.tintedSelectionInk : palette.ink)
                        .lineLimit(1)
                        .padding(.horizontal, 11)
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .background(
                            Capsule(style: .continuous)
                                .fill(isSelected ? palette.tintedSelectionFill : palette.elevatedSurface)
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(
                                    isSelected ? palette.tintedSelectionBorder : palette.hairline,
                                    lineWidth: isSelected ? 1.0 : 0.7
                                )
                        )
                }
                .buttonStyle(StudioTactileButtonStyle())
                .accessibilityLabel("切换音阶 \(scale.displayName)")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }

    private var barCreativeActionsContent: some View {
        HStack(spacing: 6) {
            Button {
                copyCurrentBarToNext()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.right.doc.on.clipboard")
                        .font(.caption2.weight(.semibold))
                    Text("复制到下节")
                        .font(EditorialFonts.scaled(11.5, weight: .medium, scale: fontScale))
                }
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: true))
            .accessibilityLabel("复制当前小节到下一节")

            Button {
                clearCurrentBar()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "eraser")
                        .font(.caption2.weight(.semibold))
                    Text("清空本节")
                        .font(EditorialFonts.scaled(11.5, weight: .medium, scale: fontScale))
                }
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: true))
            .accessibilityLabel("清空当前小节全部乐器")

            StudioResetButton(
                title: "重置默认模板",
                reduceMotion: reduceMotion,
                accessibilityLabel: "重置默认示范曲模板"
            ) {
                loadStarter(.preludeDMinor, fireHaptics: false)
            }

            Button {
                StudioHaptics.tap()
                showClearWholeSongConfirmation = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "trash")
                        .font(.caption2.weight(.semibold))
                    Text("清空整曲")
                        .font(EditorialFonts.scaled(11.5, weight: .medium, scale: fontScale))
                }
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: palette.vermilion))
            .accessibilityLabel("清空整首 4 小节曲目")
        }
    }

    // MARK: Section 3 — 5-Instrument Track Mixer Bar

    private func trackMixerSection(activeBar: StudioSongBar) -> some View {
        let isCompactWidth = playgroundWidth > 0 && playgroundWidth < 720

        return Group {
            if isCompactWidth {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(StudioInstrument.allCases) { inst in
                            mixerChannelCard(instrument: inst, bar: activeBar)
                                .frame(width: 146)
                        }
                    }
                }
            } else {
                HStack(spacing: 8) {
                    ForEach(StudioInstrument.allCases) { inst in
                        mixerChannelCard(instrument: inst, bar: activeBar)
                    }
                }
            }
        }
    }

    private func mixerChannelCard(instrument: StudioInstrument, bar: StudioSongBar) -> some View {
        let isSelected = selectedInstrument == instrument
        let isMuted = mutedInstruments.contains(instrument)
        let isSoloed = soloedInstruments.contains(instrument)
        let isAudible = isAudibleInMixer(instrument)
        let barCount = bar[instrument].noteCount
        let songHasNotes = bars.contains { !$0[instrument].isEmpty }
        let toneColor = instrument.accentColor(in: palette)

        return VStack(alignment: .leading, spacing: 8) {
            // Primary select area
            Button {
                StudioHaptics.selection()
                EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                    selectedInstrument = instrument
                }
            } label: {
                HStack(spacing: 6) {
                    Circle()
                        .fill(songHasNotes ? toneColor : palette.hairline)
                        .frame(width: 7, height: 7)
                        .opacity(isAudible ? 1.0 : 0.30)

                    Text(instrument.shortName)
                        .font(EditorialFonts.scaled(13.5, weight: isSelected ? .bold : .semibold, scale: fontScale))
                        .foregroundStyle(isSelected ? toneColor : palette.ink)
                        .lineLimit(1)

                    Spacer(minLength: 2)

                    Text(barCount > 0 ? "\(barCount)" : "·")
                        .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(barCount > 0 ? (isSelected ? toneColor : palette.secondaryInk) : palette.mutedInk)
                        .lineLimit(1)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(instrument.fullName)，当前小节 \(barCount) 个音符")
            .accessibilityAddTraits(isSelected ? .isSelected : [])

            // Mute (M) & Solo (S) micro-mixer controls
            HStack(spacing: 5) {
                Text(instrument.codeName)
                    .font(EditorialFonts.scaledCode(10, weight: .medium, scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
                    .lineLimit(1)

                Spacer(minLength: 2)

                Button {
                    toggleMute(instrument)
                } label: {
                    Text("M")
                        .font(EditorialFonts.scaledCode(10.5, weight: .bold, scale: fontScale))
                        .foregroundStyle(isMuted ? palette.accentForeground : palette.secondaryInk)
                        .frame(width: 28, height: 26)
                        .background(
                            RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                .fill(isMuted ? palette.vermilion : palette.linen)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(StudioTactileButtonStyle())
                .accessibilityLabel(isMuted ? "取消静音 \(instrument.shortName)" : "静音 \(instrument.shortName)")

                Button {
                    toggleSolo(instrument)
                } label: {
                    Text("S")
                        .font(EditorialFonts.scaledCode(10.5, weight: .bold, scale: fontScale))
                        .foregroundStyle(isSoloed ? palette.tintedSelectionInk : palette.secondaryInk)
                        .frame(width: 28, height: 26)
                        .background(
                            RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                .fill(isSoloed ? palette.tintedSelectionFill : palette.linen)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                .strokeBorder(isSoloed ? palette.tintedSelectionBorder : Color.clear, lineWidth: 1.0)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(StudioTactileButtonStyle())
                .accessibilityLabel(isSoloed ? "取消独奏 \(instrument.shortName)" : "独奏 \(instrument.shortName)")
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(isSelected ? toneColor.opacity(palette.isDark ? 0.16 : 0.09) : palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(isSelected ? toneColor : palette.hairline, lineWidth: isSelected ? 1.25 : 0.7)
        )
        .studioTopHighlight(cornerRadius: StudioRadius.sm, palette: palette)
        .opacity(isAudible ? 1.0 : 0.56)
    }

    // MARK: Section 4 — 120fps Single-Canvas Piano Roll / Drum Sequencer

    private func sequencerStageSection(
        activePattern: StudioTrackPattern,
        arpPrimarySteps: [Set<Int>],
        arpEchoSteps: [Set<Int>],
        ghostSteps: [Set<Int>]
    ) -> some View {
        let isReversedActiveBar = hasEvery2Rev && (editingBarIndex % 2 == 1)

        return VStack(alignment: .leading, spacing: 8) {
            // Crisp sequencer header bar
            HStack(alignment: .center, spacing: 8) {
                Circle()
                    .fill(selectedInstrument.accentColor(in: palette))
                    .frame(width: 8, height: 8)

                Text("Bar \(editingBarIndex + 1) · \(selectedInstrument.fullName)")
                    .font(EditorialFonts.scaled(13.5, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)

                if isReversedActiveBar {
                    EditorialBadge("every 2 rev 倒序播放", tone: .accent)
                } else if hasArp && selectedInstrument.isMelodic {
                    EditorialBadge("arp 琶音展开中", tone: .verified)
                }

                Spacer(minLength: 6)

                if !activePattern.isEmpty {
                    Button {
                        clearCurrentTrackInBar()
                    } label: {
                        Text("清本轨")
                            .font(EditorialFonts.scaled(11.5, weight: .medium, scale: fontScale))
                    }
                    .buttonStyle(EditorialGhostButtonStyle())
                    .accessibilityLabel("清空当前小节的\(selectedInstrument.shortName)音轨")
                }
            }

            // Unified GPU Piano Roll / Drum Grid Canvas + Isolated 120fps Playhead Overlay
            SongSequencerStage(
                instrument: selectedInstrument,
                scale: selectedScale,
                transposeSemitones: transposeSemitones,
                baseSteps: activePattern.steps,
                arpPrimarySteps: arpPrimarySteps,
                arpEchoSteps: arpEchoSteps,
                ghostSteps: ghostSteps,
                hasArp: hasArp,
                editingBarIndex: editingBarIndex,
                playbackClock: playbackClock,
                onSetCell: { step, rowValue, active in
                    setNote(step: step, rowValue: rowValue, active: active)
                },
                onToggleCell: { step, rowValue in
                    toggleNote(step: step, rowValue: rowValue)
                }
            )
        }
    }

    // MARK: Section 5 — Pure-Function Song Combinators & Live Haskell/Strudel Code

    private var combinatorsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("纯函数编曲变换器")
                    .font(EditorialFonts.scaledCardTitle(fontScale))
                    .foregroundStyle(palette.ink)

                Spacer()

                if !activeTransforms.isEmpty {
                    Button {
                        StudioHaptics.tap()
                        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                            activeTransforms.removeAll()
                        }
                    } label: {
                        Text("清空变换")
                            .font(EditorialFonts.scaled(12, weight: .medium, scale: fontScale))
                    }
                    .buttonStyle(EditorialGhostButtonStyle())
                }
            }

            EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(StudioSongTransform.allCases) { transform in
                    let isActive = activeTransforms.contains(transform)
                    Button {
                        toggleTransform(transform)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: isActive ? "checkmark.circle.fill" : "plus.circle")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(isActive ? palette.tintedSelectionInk : palette.accent)

                            Text(transform.haskellCode)
                                .font(EditorialFonts.scaledCode(12, weight: isActive ? .bold : .semibold, scale: fontScale))
                                .foregroundStyle(isActive ? palette.tintedSelectionInk : palette.ink)

                            Text(transform.chineseCaption)
                                .font(EditorialFonts.scaled(11, weight: .medium, scale: fontScale))
                                .foregroundStyle(isActive ? palette.tintedSelectionInk.opacity(0.82) : palette.mutedInk)
                        }
                        .padding(.horizontal, 12)
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .background(
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .fill(isActive ? palette.tintedSelectionFill : palette.elevatedSurface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .strokeBorder(
                                    isActive ? palette.tintedSelectionBorder : palette.hairline,
                                    lineWidth: isActive ? 1.0 : 0.75
                                )
                        )
                    }
                    .buttonStyle(StudioTactileButtonStyle())
                    .accessibilityLabel("切换纯函数编曲变换 \(transform.haskellCode) \(transform.chineseCaption)")
                    .accessibilityAddTraits(isActive ? .isSelected : [])
                }
            }
        }
    }

    private var strudelCodeWellSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("stack :: [Pattern a] -> Pattern a")
                .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale))
                .foregroundStyle(palette.mutedInk)
                .lineLimit(1)

            VStack(alignment: .leading, spacing: 6) {
                Text(highlightedStrudelCode)
                    .font(EditorialFonts.scaledCode(12.5, weight: .medium, scale: fontScale))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 15)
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

    // MARK: Pure Code Generation & Song Editing Logic

    private var generatedStrudelHaskellCode: String {
        let effectiveBpm = activeTransforms.contains(.halfTime) ? bpm / 2 : bpm
        var lines: [String] = []
        lines.append("-- \(activeStarter.songTitle) · \(selectedScale.displayName) · \(effectiveBpm) BPM")
        lines.append("song :: Pattern ControlMap")

        let headerPrefix: String
        if activeTransforms.isEmpty {
            headerPrefix = "song = stack"
        } else {
            let chain = activeTransforms.reversed().map(\.haskellCode).joined(separator: " . ")
            headerPrefix = "song = \(chain) $ stack"
        }
        lines.append(headerPrefix)

        for (idx, instrument) in StudioInstrument.allCases.enumerated() {
            let prefix = idx == 0 ? "  [ " : "  , "
            let barPatterns = bars.map { bar in
                formatBarPattern(bar[instrument], instrument: instrument)
            }
            let combinedBars = "<\(barPatterns.joined(separator: " "))>"
            let fnName = instrument.isMelodic ? "note" : "s"
            let muteTag: String = {
                if !soloedInstruments.isEmpty {
                    return soloedInstruments.contains(instrument) ? " -- solo" : " -- dimmed"
                }
                return mutedInstruments.contains(instrument) ? " -- muted" : ""
            }()
            lines.append("\(prefix)\(fnName) \"\(combinedBars)\" # s \"\(instrument.codeName)\"\(muteTag)")
        }
        lines.append("  ]")
        return lines.joined(separator: "\n")
    }

    private func formatBarPattern(_ pattern: StudioTrackPattern, instrument: StudioInstrument) -> String {
        guard !pattern.isEmpty else { return "~" }

        var tokens: [String] = []
        for step in 0..<16 {
            let cell = pattern.steps[step]
            guard !cell.isEmpty else { continue }
            if instrument.isMelodic {
                let sorted = cell.sorted().map { degree in
                    selectedScale.strudelNote(forDegree: degree, instrument: instrument, transposeSemitones: transposeSemitones)
                }
                if sorted.count == 1 {
                    tokens.append(sorted[0])
                } else {
                    tokens.append("[\(sorted.joined(separator: ","))]")
                }
            } else {
                let sorted = cell.sorted().compactMap { StudioDrumVoice(rawValue: $0)?.codeLabel }
                if sorted.count == 1 {
                    tokens.append(sorted[0])
                } else if !sorted.isEmpty {
                    tokens.append("[\(sorted.joined(separator: ","))]")
                }
            }
        }
        guard !tokens.isEmpty else { return "~" }
        let condensed = tokens.prefix(6).joined(separator: " ")
        let suffix = tokens.count > 6 ? " .." : ""
        return "[\(condensed)\(suffix)]"
    }

    private func computeHarmonicGhostSteps(in bar: StudioSongBar, excluding instrument: StudioInstrument) -> [Set<Int>] {
        guard instrument.isMelodic else { return Array(repeating: [], count: 16) }
        var ghosts = Array(repeating: Set<Int>(), count: 16)
        for other in StudioInstrument.allCases where other.isMelodic && other != instrument {
            guard isAudibleInMixer(other) else { continue }
            let otherPattern = bar[other]
            for step in 0..<16 {
                ghosts[step].formUnion(otherPattern.steps[step])
            }
        }
        return ghosts
    }

    private func isAudibleInMixer(_ instrument: StudioInstrument) -> Bool {
        if !soloedInstruments.isEmpty {
            return soloedInstruments.contains(instrument)
        }
        return !mutedInstruments.contains(instrument)
    }

    private func syncClockSnapshot() {
        playbackClock.sync(
            StudioPlaybackSnapshot(
                bars: bars,
                scale: selectedScale,
                bpm: bpm,
                mutedInstruments: mutedInstruments,
                soloedInstruments: soloedInstruments,
                activeTransforms: activeTransforms,
                loopSingleBar: loopSingleBar,
                focusedBarIndex: editingBarIndex
            )
        )
    }

    private func toggleNote(step: Int, rowValue: Int) {
        guard bars.indices.contains(editingBarIndex) else { return }
        let inserted = bars[editingBarIndex][selectedInstrument].toggle(step: step, value: rowValue)
        isUserEdited = true
        StudioHaptics.tap()
        if inserted {
            playbackClock.auditionCell(instrument: selectedInstrument, rowValue: rowValue)
        }
    }

    private func setNote(step: Int, rowValue: Int, active: Bool) {
        guard bars.indices.contains(editingBarIndex) else { return }
        let changed = bars[editingBarIndex][selectedInstrument].set(step: step, value: rowValue, active: active)
        guard changed else { return }
        isUserEdited = true
        StudioHaptics.selection()
        if active {
            playbackClock.auditionCell(instrument: selectedInstrument, rowValue: rowValue)
        }
    }

    private func toggleMute(_ instrument: StudioInstrument) {
        StudioHaptics.selection()
        if mutedInstruments.contains(instrument) {
            mutedInstruments.remove(instrument)
        } else {
            mutedInstruments.insert(instrument)
            soloedInstruments.remove(instrument)
        }
    }

    private func toggleSolo(_ instrument: StudioInstrument) {
        StudioHaptics.selection()
        if soloedInstruments.contains(instrument) {
            soloedInstruments.remove(instrument)
        } else {
            soloedInstruments.insert(instrument)
            mutedInstruments.remove(instrument)
        }
    }

    private func toggleTransform(_ transform: StudioSongTransform) {
        StudioHaptics.selection()
        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
            if let idx = activeTransforms.firstIndex(of: transform) {
                activeTransforms.remove(at: idx)
            } else {
                activeTransforms.append(transform)
            }
        }
    }

    private func copyCurrentBarToNext() {
        let nextBar = (editingBarIndex + 1) % 4
        StudioHaptics.impact()
        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
            bars[nextBar] = bars[editingBarIndex]
            editingBarIndex = nextBar
            isUserEdited = true
        }
        store.showHud(
            icon: "arrow.right.doc.on.clipboard",
            message: "已将 Bar \(nextBar == 0 ? 4 : nextBar) 复制到 Bar \(nextBar + 1)",
            tone: .accent
        )
    }

    private func clearCurrentBar() {
        StudioHaptics.tap()
        bars[editingBarIndex] = .empty
        isUserEdited = true
        store.showHud(icon: "eraser", message: "已清空 Bar \(editingBarIndex + 1)", tone: .neutral)
    }

    private func clearCurrentTrackInBar() {
        StudioHaptics.tap()
        bars[editingBarIndex][selectedInstrument] = .empty
        isUserEdited = true
    }

    private func clearWholeSong() {
        StudioHaptics.tap()
        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
            bars = StudioSongTemplates.blankCanvas
            activeStarter = .blankCanvas
            isUserEdited = false
            mutedInstruments.removeAll()
            soloedInstruments.removeAll()
            activeTransforms.removeAll()
            editingBarIndex = 0
        }
        store.showHud(icon: "sparkles", message: "已清空整曲，自由从零编曲", tone: .neutral)
    }

    private func loadStarter(_ starter: StudioSongStarter, fireHaptics: Bool = true) {
        if fireHaptics {
            StudioHaptics.impact()
        }
        if starter == .preludeDMinor {
            // Resetting to the default 《λ 晨光回响》 template immediately clears any saved custom draft
            draftSaveTask?.cancel()
            draftSaveTask = nil
            lastPersistedDraftJSON = nil
            store.saveStrudelStudioDraft(nil)
        }
        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
            activeStarter = starter
            isUserEdited = false
            mutedInstruments.removeAll()
            soloedInstruments.removeAll()
            bars = StudioSongTemplates.bars(for: starter)
            selectedScale = starter.defaultScale
            bpm = starter.defaultBpm
            activeTransforms = starter.defaultTransforms
            switch starter {
            case .preludeDMinor:
                editingBarIndex = 2
                selectedInstrument = .lead
                loopSingleBar = false
            case .euclideanMinimal:
                editingBarIndex = 0
                selectedInstrument = .drums
            case .ambientPolyphony:
                editingBarIndex = 0
                selectedInstrument = .pad
            case .acidBass:
                editingBarIndex = 0
                selectedInstrument = .bass
            case .chiptuneArp:
                editingBarIndex = 0
                selectedInstrument = .lead
            case .blankCanvas:
                editingBarIndex = 0
                selectedInstrument = .piano
            }
        }
        store.showHud(icon: "music.note.list", message: "已加载 \(starter.songTitle)", tone: .accent)
    }

    private func selectOrLoadSlot(_ slot: StudioDraftSlot) {
        StudioHaptics.selection()
        activeSlot = slot
        guard let savedJSON = store.strudelStudioSlotsJSON[slot.rawValue],
              !savedJSON.isEmpty else {
            store.showHud(icon: "tray", message: "\(slot.title) 为空 · 点右侧图标保存", tone: .neutral)
            return
        }
        if applyDraftJSON(savedJSON) {
            store.showHud(icon: "music.note", message: "已载入 \(slot.title)", tone: .accent)
        }
    }

    private func saveCurrentToSlot(_ slot: StudioDraftSlot) {
        guard let json = encodeCurrentDraftJSON() else { return }
        StudioHaptics.success()
        activeSlot = slot
        store.saveStrudelStudioSlot(json, forSlot: slot.rawValue)
        store.showHud(icon: "checkmark.circle.fill", message: "已保存至 \(slot.title)", tone: .accent)
    }

    private func clearSlot(_ slot: StudioDraftSlot) {
        StudioHaptics.tap()
        store.saveStrudelStudioSlot(nil, forSlot: slot.rawValue)
        store.showHud(icon: "trash", message: "已清空 \(slot.title)", tone: .neutral)
    }

    private func exportWAVOffline() {
        guard !isRenderingWAV else { return }
        StudioHaptics.impact()
        isRenderingWAV = true

        let snapshot = StudioPlaybackSnapshot(
            bars: bars,
            scale: selectedScale,
            bpm: bpm,
            mutedInstruments: mutedInstruments,
            soloedInstruments: soloedInstruments,
            activeTransforms: activeTransforms,
            loopSingleBar: false,
            focusedBarIndex: 0
        )
        let slug = activeStarter.rawValue

        wavExportTask?.cancel()
        wavExportTask = Task {
            do {
                let fileURL = try await Task.detached(priority: .userInitiated) {
                    try StrudelOfflineWAVRenderer.render4BarWAV(snapshot: snapshot, titleSlug: slug)
                }.value
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    isRenderingWAV = false
                    exportedWAVItem = StudioExportedWAVItem(url: fileURL)
                }
            } catch {
                await MainActor.run {
                    isRenderingWAV = false
                    store.showHud(icon: "exclamationmark.triangle", message: "WAV 导出失败", tone: .neutral)
                }
            }
        }
    }

    // MARK: Debounced Cache-Safe Syntax Highlighting & Local Draft Persistence

    private var isPristineDefaultTemplate: Bool {
        !isUserEdited
            && activeStarter == .preludeDMinor
            && bars == StudioSongTemplates.preludeDMinor
            && selectedScale == .dMinorPentatonic
            && bpm == 104
            && mutedInstruments.isEmpty
            && soloedInstruments.isEmpty
            && activeTransforms.isEmpty
            && selectedInstrument == .lead
            && !loopSingleBar
    }

    private func refreshHighlightedCodeImmediately() {
        highlightDebounceTask?.cancel()
        highlightDebounceTask = nil
        let code = generatedStrudelHaskellCode
        highlightedStrudelCode = HaskellSyntaxHighlighter.highlight(
            code,
            onDarkWell: true,
            bypassCache: true
        )
    }

    private func scheduleCodeHighlightUpdate() {
        highlightDebounceTask?.cancel()
        let code = generatedStrudelHaskellCode
        highlightDebounceTask = Task {
            try? await Task.sleep(nanoseconds: 150_000_000)
            guard !Task.isCancelled else { return }
            let rendered = await Task.detached(priority: .userInitiated) {
                HaskellSyntaxHighlighter.highlight(
                    code,
                    onDarkWell: true,
                    bypassCache: true
                )
            }.value
            guard !Task.isCancelled else { return }
            highlightedStrudelCode = rendered
        }
    }

    private func encodeCurrentDraftJSON() -> String? {
        let draft = StrudelSongStudioDraft(
            bpm: bpm,
            bars: bars,
            mutedInstruments: mutedInstruments.map(\.rawValue).sorted(),
            soloedInstruments: soloedInstruments.map(\.rawValue).sorted(),
            selectedInstrument: selectedInstrument.rawValue,
            selectedScale: selectedScale.rawValue,
            activeStarter: activeStarter.rawValue,
            activeTransforms: activeTransforms.map(\.rawValue),
            editingBarIndex: editingBarIndex,
            loopSingleBar: loopSingleBar,
            isUserEdited: isUserEdited
        )
        guard let data = try? JSONEncoder().encode(draft) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private func restoreDraftIfNeeded() {
        guard !didRestoreDraft else { return }
        didRestoreDraft = true
        guard let json = store.strudelStudioDraftJSON, !json.isEmpty else { return }
        _ = applyDraftJSON(json)
    }

    @discardableResult
    private func applyDraftJSON(_ json: String) -> Bool {
        guard let data = json.data(using: .utf8),
              let draft = try? JSONDecoder().decode(StrudelSongStudioDraft.self, from: data),
              !draft.bars.isEmpty else {
            return false
        }

        // Defensively normalize bars to 4 sanitized bars so corrupt or partial JSON can never crash
        let normalizedBars: [StudioSongBar] = (0..<4).map { idx in
            guard draft.bars.indices.contains(idx) else { return .empty }
            return Self.sanitizedBar(draft.bars[idx])
        }
        let clampedBpm = min(max(draft.bpm, 60), 200)
        let restoredMuted = Set(draft.mutedInstruments.compactMap(StudioInstrument.init(rawValue:)))
        let restoredSoloed = Set(draft.soloedInstruments.compactMap(StudioInstrument.init(rawValue:)))
        let restoredInstrument = StudioInstrument(rawValue: draft.selectedInstrument) ?? .lead
        let restoredScale = StudioMusicalScale(rawValue: draft.selectedScale) ?? .dMinorPentatonic
        let restoredStarter = StudioSongStarter.fromStored(draft.activeStarter)
        let restoredTransforms = draft.activeTransforms.compactMap(StudioSongTransform.init(rawValue:))
        let clampedBarIndex = min(max(draft.editingBarIndex, 0), 3)

        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            bars = normalizedBars
            bpm = clampedBpm
            mutedInstruments = restoredMuted
            soloedInstruments = restoredSoloed
            selectedInstrument = restoredInstrument
            selectedScale = restoredScale
            activeStarter = restoredStarter
            activeTransforms = restoredTransforms
            editingBarIndex = clampedBarIndex
            loopSingleBar = draft.loopSingleBar
            isUserEdited = draft.isUserEdited
        }
        lastPersistedDraftJSON = encodeCurrentDraftJSON()
        refreshHighlightedCodeImmediately()
        return true
    }

    private static func sanitizedBar(_ bar: StudioSongBar) -> StudioSongBar {
        func clampPattern(_ pattern: StudioTrackPattern, maxExclusive: Int) -> StudioTrackPattern {
            let clamped = pattern.steps.map { stepSet in
                stepSet.filter { $0 >= 0 && $0 < maxExclusive }
            }
            return StudioTrackPattern(steps: clamped)
        }
        return StudioSongBar(
            lead: clampPattern(bar.lead, maxExclusive: 8),
            piano: clampPattern(bar.piano, maxExclusive: 8),
            bass: clampPattern(bar.bass, maxExclusive: 8),
            pad: clampPattern(bar.pad, maxExclusive: 8),
            drums: clampPattern(bar.drums, maxExclusive: StudioDrumVoice.allCases.count)
        )
    }

    private func scheduleDraftSave() {
        guard didRestoreDraft else { return }
        if isPristineDefaultTemplate && store.strudelStudioDraftJSON == nil {
            draftSaveTask?.cancel()
            draftSaveTask = nil
            return
        }
        draftSaveTask?.cancel()
        draftSaveTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 400_000_000)
            guard !Task.isCancelled else { return }
            draftSaveTask = nil
            persistDraftNow()
        }
    }

    private func flushPendingDraftSave() {
        guard draftSaveTask != nil else { return }
        draftSaveTask?.cancel()
        draftSaveTask = nil
        persistDraftNow()
    }

    private func persistDraftNow() {
        if isPristineDefaultTemplate {
            if store.strudelStudioDraftJSON != nil {
                lastPersistedDraftJSON = nil
                store.saveStrudelStudioDraft(nil)
            }
            return
        }
        guard let json = encodeCurrentDraftJSON(), json != lastPersistedDraftJSON else { return }
        lastPersistedDraftJSON = json
        store.saveStrudelStudioDraft(json)
    }
}

// MARK: - Isolated 120fps Leaf Views (Observe ONLY SongPlaybackClock)

private struct SongPlayTransportButton: View {
    @Environment(\.studioFontScale) private var fontScale

    let clock: SongPlaybackClock
    let onStart: () -> Void

    var body: some View {
        let isPlaying = clock.isPlaying
        Button {
            if isPlaying {
                StudioHaptics.tap()
                clock.stop()
            } else {
                StudioHaptics.impact()
                onStart()
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: isPlaying ? "stop.fill" : "play.fill")
                    .font(.caption.weight(.bold))
                Text(isPlaying ? "停止" : "试听整曲")
                    .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
            }
        }
        .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
        .accessibilityLabel(isPlaying ? "停止试听" : "开始试听整曲")
    }
}

private struct SongPlaybackReadoutBadge: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    let clock: SongPlaybackClock
    let loopSingleBar: Bool

    var body: some View {
        let isPlaying = clock.isPlaying
        let barNum = clock.currentBar + 1
        let stepNum = clock.currentStep + 1

        HStack(spacing: 6) {
            Circle()
                .fill(isPlaying ? palette.verified : palette.mutedInk.opacity(0.45))
                .frame(width: 6.5, height: 6.5)

            Text(
                isPlaying
                    ? String(format: "BAR %d · %02d/16", barNum, stepNum)
                    : (loopSingleBar ? "READY · 单节" : "READY · 4 小节")
            )
            .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale).monospacedDigit())
            .foregroundStyle(isPlaying ? palette.ink : palette.secondaryInk)
            .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .frame(minHeight: 34)
        .background(
            Capsule(style: .continuous)
                .fill(palette.linen)
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(isPlaying ? palette.verified.opacity(0.42) : palette.hairline, lineWidth: 0.7)
        )
    }
}

private struct SongBarPlayingBeacon: View {
    @Environment(\.editorialPalette) private var palette

    let clock: SongPlaybackClock
    let barIndex: Int

    var body: some View {
        let isActiveBar = clock.isPlaying && clock.currentBar == barIndex
        Circle()
            .fill(isActiveBar ? palette.verified : Color.clear)
            .frame(width: 6, height: 6)
            .overlay(
                Circle()
                    .strokeBorder(isActiveBar ? palette.verified.opacity(0.35) : Color.clear, lineWidth: 3)
                    .frame(width: 11, height: 11)
            )
    }
}

// MARK: - 120fps Single-Canvas Interactive Note Sequencer (`SongSequencerStage`)

private struct SongSequencerGeometry {
    let rulerWidth: CGFloat
    let headerHeight: CGFloat
    let gridRect: CGRect
    let rowCount: Int
    let stepWidth: CGFloat
    let rowHeight: CGFloat

    init(size: CGSize, isMelodic: Bool) {
        self.rulerWidth = isMelodic ? 58 : 74
        self.headerHeight = 22
        self.rowCount = isMelodic ? 8 : StudioDrumVoice.allCases.count
        let rightPad: CGFloat = 8
        let bottomPad: CGFloat = 6
        let gridW = max(16, size.width - rulerWidth - rightPad)
        let gridH = max(16, size.height - headerHeight - bottomPad)
        self.gridRect = CGRect(x: rulerWidth, y: headerHeight, width: gridW, height: gridH)
        self.stepWidth = gridW / 16.0
        self.rowHeight = gridH / CGFloat(rowCount)
    }

    func cell(at point: CGPoint, isMelodic: Bool) -> (step: Int, rowValue: Int)? {
        guard gridRect.contains(point) else { return nil }
        let step = min(max(Int((point.x - gridRect.minX) / stepWidth), 0), 15)
        let visualRow = min(max(Int((point.y - gridRect.minY) / rowHeight), 0), rowCount - 1)
        // Melodic piano roll places highest pitch (degree 7) at visualRow 0, lowest (degree 0) at bottom
        let rowValue = isMelodic ? (rowCount - 1 - visualRow) : visualRow
        return (step, rowValue)
    }

    func visualRow(forRowValue rowValue: Int, isMelodic: Bool) -> Int {
        isMelodic ? (rowCount - 1 - rowValue) : rowValue
    }

    func cellRect(step: Int, visualRow: Int) -> CGRect {
        CGRect(
            x: gridRect.minX + CGFloat(step) * stepWidth,
            y: gridRect.minY + CGFloat(visualRow) * rowHeight,
            width: stepWidth,
            height: rowHeight
        )
    }
}

private struct SongSequencerStage: View {
    private enum BrushDragIntent {
        case undecided
        case painting
        case verticalScroll
    }

    @Environment(\.editorialPalette) private var palette

    let instrument: StudioInstrument
    let scale: StudioMusicalScale
    let transposeSemitones: Int
    let baseSteps: [Set<Int>]
    let arpPrimarySteps: [Set<Int>]
    let arpEchoSteps: [Set<Int>]
    let ghostSteps: [Set<Int>]
    let hasArp: Bool
    let editingBarIndex: Int
    let playbackClock: SongPlaybackClock
    let onSetCell: (Int, Int, Bool) -> Void
    let onToggleCell: (Int, Int) -> Void

    @State private var canvasSize: CGSize = CGSize(width: 720, height: 304)
    @State private var dragIntent: BrushDragIntent = .undecided
    @State private var dragPaintTargetState: Bool = true
    @State private var lastDraggedKey: Int = -1
    @State private var lastDragPaintEndUptime: TimeInterval = 0

    private var stageHeight: CGFloat {
        instrument.isMelodic ? 304 : 226
    }

    var body: some View {
        ZStack {
            // Layer 1: Static / Edit-Driven Note Matrix Canvas (ZERO dependency on playbackClock!)
            SongSequencerNotesCanvas(
                instrument: instrument,
                scale: scale,
                transposeSemitones: transposeSemitones,
                baseSteps: baseSteps,
                arpPrimarySteps: arpPrimarySteps,
                arpEchoSteps: arpEchoSteps,
                ghostSteps: ghostSteps,
                hasArp: hasArp,
                palette: palette
            )
            .allowsHitTesting(false)

            // Layer 2: Isolated 120fps Playhead Overlay (observes ONLY playbackClock!)
            SongPlayheadCanvas(
                clock: playbackClock,
                editingBarIndex: editingBarIndex,
                instrument: instrument,
                activeSteps: hasArp && instrument.isMelodic
                    ? zip(arpPrimarySteps, arpEchoSteps).map { $0.union($1) }
                    : baseSteps,
                palette: palette
            )
            .allowsHitTesting(false)
        }
        .frame(maxWidth: .infinity)
        .frame(height: stageHeight)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .fill(palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.75)
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
        .contentShape(Rectangle())
        .onGeometryChange(for: CGSize.self) { proxy in
            let w = proxy.size.width.isFinite ? proxy.size.width.rounded() : 720
            let h = proxy.size.height.isFinite ? proxy.size.height.rounded() : 304
            return CGSize(width: max(w, 64), height: max(h, 64))
        } action: { newSize in
            if canvasSize != newSize {
                canvasSize = newSize
            }
        }
        .simultaneousGesture(
            SpatialTapGesture()
                .onEnded { tap in
                    guard dragIntent != .painting else { return }
                    guard ProcessInfo.processInfo.systemUptime - lastDragPaintEndUptime > 0.14 else { return }
                    let geo = SongSequencerGeometry(size: canvasSize, isMelodic: instrument.isMelodic)
                    guard let hit = geo.cell(at: tap.location, isMelodic: instrument.isMelodic) else { return }
                    onToggleCell(hit.step, hit.rowValue)
                }
        )
        .simultaneousGesture(
            DragGesture(minimumDistance: 8)
                .onChanged { gesture in
                    let geo = SongSequencerGeometry(size: canvasSize, isMelodic: instrument.isMelodic)
                    if dragIntent == .undecided {
                        let dx = abs(gesture.translation.width)
                        let dy = abs(gesture.translation.height)
                        if dy > dx * 1.45 && dy > 10 {
                            dragIntent = .verticalScroll
                            return
                        }
                        if dx >= 8 || (dx >= 4 && dy >= 4) {
                            dragIntent = .painting
                            if let startHit = geo.cell(at: gesture.startLocation, isMelodic: instrument.isMelodic) {
                                let alreadyActive = baseSteps[startHit.step].contains(startHit.rowValue)
                                dragPaintTargetState = !alreadyActive
                                let key = startHit.step * 16 + startHit.rowValue
                                lastDraggedKey = key
                                onSetCell(startHit.step, startHit.rowValue, dragPaintTargetState)
                            } else {
                                dragPaintTargetState = true
                            }
                        } else {
                            return
                        }
                    }

                    guard dragIntent == .painting else { return }
                    guard let hit = geo.cell(at: gesture.location, isMelodic: instrument.isMelodic) else { return }
                    let key = hit.step * 16 + hit.rowValue
                    guard key != lastDraggedKey else { return }
                    lastDraggedKey = key
                    onSetCell(hit.step, hit.rowValue, dragPaintTargetState)
                }
                .onEnded { _ in
                    if dragIntent == .painting {
                        lastDragPaintEndUptime = ProcessInfo.processInfo.systemUptime
                    }
                    dragIntent = .undecided
                    lastDraggedKey = -1
                }
        )
        .accessibilityIdentifier("song_sequencer_canvas")
        .accessibilityLabel("\(instrument.fullName) 16 步交互式音序画布，轻点或滑动绘制音符")
    }
}

/// GPU-backed architectural note grid canvas (ZERO observation of playback clock).
private struct SongSequencerNotesCanvas: View {
    let instrument: StudioInstrument
    let scale: StudioMusicalScale
    let transposeSemitones: Int
    let baseSteps: [Set<Int>]
    let arpPrimarySteps: [Set<Int>]
    let arpEchoSteps: [Set<Int>]
    let ghostSteps: [Set<Int>]
    let hasArp: Bool
    let palette: EditorialPalette

    var body: some View {
        Canvas { context, size in
            guard size.width.isFinite, size.height.isFinite, size.width > 80, size.height > 80 else { return }
            let geo = SongSequencerGeometry(size: size, isMelodic: instrument.isMelodic)
            let accent = instrument.accentColor(in: palette)

            // 1. Subtle ruler column backdrop
            let rulerBg = CGRect(x: 0, y: 0, width: geo.rulerWidth, height: size.height)
            context.fill(Path(rulerBg), with: .color(palette.linen.opacity(palette.isDark ? 0.48 : 0.55)))

            // 2. Top step ruler header strip
            let headerRect = CGRect(x: geo.rulerWidth, y: 0, width: size.width - geo.rulerWidth, height: geo.headerHeight)
            context.fill(Path(headerRect), with: .color(palette.linen.opacity(palette.isDark ? 0.30 : 0.36)))

            // 3. Alternating 4-step beat column tinting (Beats 1 & 3 vs Beats 2 & 4)
            for beat in 0..<4 {
                if beat % 2 == 1 {
                    let beatRect = CGRect(
                        x: geo.gridRect.minX + CGFloat(beat * 4) * geo.stepWidth,
                        y: geo.gridRect.minY,
                        width: geo.stepWidth * 4.0,
                        height: geo.gridRect.height
                    )
                    context.fill(Path(beatRect), with: .color(palette.linen.opacity(palette.isDark ? 0.24 : 0.30)))
                }
            }

            // 4. Horizontal row bands & pitch / drum labels
            for visualRow in 0..<geo.rowCount {
                let y = geo.gridRect.minY + CGFloat(visualRow) * geo.rowHeight
                let rowValue = instrument.isMelodic ? (geo.rowCount - 1 - visualRow) : visualRow

                // Highlight tonic / octave rows subtly across all scales
                let isRootRow = instrument.isMelodic && scale.semitoneIntervals.indices.contains(rowValue)
                    && (scale.semitoneIntervals[rowValue] % 12 == 0)
                if isRootRow {
                    let rootBand = CGRect(x: geo.gridRect.minX, y: y, width: geo.gridRect.width, height: geo.rowHeight)
                    context.fill(Path(rootBand), with: .color(accent.opacity(palette.isDark ? 0.05 : 0.035)))
                }

                // Horizontal hairline divider
                var hLine = Path()
                hLine.move(to: CGPoint(x: 0, y: y))
                hLine.addLine(to: CGPoint(x: size.width, y: y))
                context.stroke(hLine, with: .color(palette.hairline.opacity(0.85)), style: StrokeStyle(lineWidth: 0.6))

                // Left pitch or drum label
                let labelText: String
                if instrument.isMelodic {
                    labelText = scale.displayLabel(
                        forDegree: rowValue,
                        instrument: instrument,
                        transposeSemitones: transposeSemitones
                    )
                } else {
                    labelText = (StudioDrumVoice(rawValue: rowValue) ?? .kick).rowLabel
                }

                let resolvedText = Text(labelText)
                    .font(.system(size: instrument.isMelodic ? 11 : 10.5, weight: isRootRow ? .bold : .medium, design: .monospaced))
                    .foregroundStyle(isRootRow ? palette.ink : palette.secondaryInk)

                context.draw(
                    resolvedText,
                    at: CGPoint(x: geo.rulerWidth * 0.5, y: y + geo.rowHeight * 0.5),
                    anchor: .center
                )
            }

            // 5. Vertical 16-step grid hairlines + stronger 4-beat measure bars + top beat numerals
            for step in 0...16 {
                let x = geo.gridRect.minX + CGFloat(step) * geo.stepWidth
                let isBeatBoundary = (step % 4 == 0)
                var vLine = Path()
                vLine.move(to: CGPoint(x: x, y: isBeatBoundary ? 0 : geo.headerHeight))
                vLine.addLine(to: CGPoint(x: x, y: geo.gridRect.maxY))
                context.stroke(
                    vLine,
                    with: .color(isBeatBoundary ? palette.structuralRule.opacity(0.55) : palette.hairline.opacity(0.75)),
                    style: StrokeStyle(lineWidth: isBeatBoundary ? 1.0 : 0.55)
                )

                if step < 16 {
                    let centerX = x + geo.stepWidth * 0.5
                    let stepLabel = isBeatBoundary ? "\(step / 4 + 1)" : "·"
                    let numeral = Text(stepLabel)
                        .font(.system(size: isBeatBoundary ? 10.5 : 9, weight: isBeatBoundary ? .bold : .regular, design: .monospaced).monospacedDigit())
                        .foregroundStyle(isBeatBoundary ? palette.secondaryInk : palette.mutedInk.opacity(0.65))
                    context.draw(numeral, at: CGPoint(x: centerX, y: geo.headerHeight * 0.5), anchor: .center)
                }
            }

            // 6. Harmonic ghost silhouettes of OTHER melodic tracks (subtle structural guidance)
            if instrument.isMelodic {
                for step in 0..<16 {
                    let ghosts = ghostSteps[step]
                    guard !ghosts.isEmpty else { continue }
                    for degree in ghosts {
                        let vRow = geo.visualRow(forRowValue: degree, isMelodic: true)
                        let rect = geo.cellRect(step: step, visualRow: vRow).insetBy(dx: 4.0, dy: 5.0)
                        let capsule = Path(roundedRect: rect, cornerRadius: 4.5, style: .continuous)
                        context.fill(capsule, with: .color(palette.secondaryInk.opacity(palette.isDark ? 0.14 : 0.10)))
                    }
                }
            }

            // 7. Unfolded `arp` echo capsules (when arp combinator is active on melodic tracks)
            if hasArp && instrument.isMelodic {
                for step in 0..<16 {
                    let echoes = arpEchoSteps[step]
                    guard !echoes.isEmpty else { continue }
                    for degree in echoes {
                        let vRow = geo.visualRow(forRowValue: degree, isMelodic: true)
                        let rect = geo.cellRect(step: step, visualRow: vRow).insetBy(dx: 3.5, dy: 4.0)
                        let capsule = Path(roundedRect: rect, cornerRadius: 6, style: .continuous)
                        context.fill(capsule, with: .color(accent.opacity(palette.isDark ? 0.24 : 0.16)))
                        context.stroke(
                            capsule,
                            with: .color(accent.opacity(0.72)),
                            style: StrokeStyle(lineWidth: 1.1, dash: [3, 2])
                        )
                    }
                }
            }

            // 8. Active editable note capsules (sculpted matte tactile pills)
            for step in 0..<16 {
                let activeValues = baseSteps[step]
                guard !activeValues.isEmpty else { continue }
                for value in activeValues {
                    let vRow = geo.visualRow(forRowValue: value, isMelodic: instrument.isMelodic)
                    let rect = geo.cellRect(step: step, visualRow: vRow).insetBy(dx: 2.8, dy: 3.2)
                    let capsule = Path(roundedRect: rect, cornerRadius: 6.5, style: .continuous)

                    // Subtle visual cue if arp unfolded this chord note onto a later step
                    let isArpOriginUnfolded = hasArp && instrument.isMelodic && !arpPrimarySteps[step].contains(value)
                    context.fill(capsule, with: .color(accent.opacity(isArpOriginUnfolded ? 0.42 : 0.94)))

                    // Delicate top architectural rim highlight for hardware-pad tactility
                    if rect.width > 8 && rect.height > 8 && !isArpOriginUnfolded {
                        var rim = Path()
                        rim.move(to: CGPoint(x: rect.minX + 4.5, y: rect.minY + 1.5))
                        rim.addLine(to: CGPoint(x: rect.maxX - 4.5, y: rect.minY + 1.5))
                        context.stroke(
                            rim,
                            with: .color(palette.accentForeground.opacity(palette.isDark ? 0.28 : 0.34)),
                            style: StrokeStyle(lineWidth: 1.0, lineCap: .round)
                        )
                    }
                }
            }
        }
    }
}

/// Isolated 120fps playhead overlay observing ONLY `SongPlaybackClock`.
private struct SongPlayheadCanvas: View {
    let clock: SongPlaybackClock
    let editingBarIndex: Int
    let instrument: StudioInstrument
    let activeSteps: [Set<Int>]
    let palette: EditorialPalette

    var body: some View {
        // Explicitly read @Observable properties at top of `body` so Observation tracks 120fps updates reliably
        let isPlaying = clock.isPlaying
        let playingBar = clock.currentBar
        let displayStep = clock.activeDisplayStep
        let _ = clock.stepPulseCount

        Canvas { context, size in
            guard isPlaying, size.width.isFinite, size.height.isFinite, size.width > 80, size.height > 80 else {
                return
            }

            let geo = SongSequencerGeometry(size: size, isMelodic: instrument.isMelodic)

            if playingBar == editingBarIndex {
                let colRect = CGRect(
                    x: geo.gridRect.minX + CGFloat(displayStep) * geo.stepWidth,
                    y: geo.headerHeight,
                    width: geo.stepWidth,
                    height: geo.gridRect.height
                )

                // Soft Studio Indigo playhead beam
                context.fill(
                    Path(colRect),
                    with: .color(palette.accent.opacity(palette.isDark ? 0.17 : 0.11))
                )

                // Crisp left leading edge hairline
                var leadEdge = Path()
                leadEdge.move(to: CGPoint(x: colRect.minX + 0.75, y: 0))
                leadEdge.addLine(to: CGPoint(x: colRect.minX + 0.75, y: geo.gridRect.maxY))
                context.stroke(
                    leadEdge,
                    with: .color(palette.accent.opacity(0.85)),
                    style: StrokeStyle(lineWidth: 1.5)
                )

                // Top playhead jewel dot in step ruler
                let dotCenter = CGPoint(x: colRect.midX, y: geo.headerHeight * 0.5)
                let dotRect = CGRect(x: dotCenter.x - 4.0, y: dotCenter.y - 4.0, width: 8.0, height: 8.0)
                context.fill(Path(ellipseIn: dotRect), with: .color(palette.accent))

                // Crisp luminous strike ring on active note cells hit by the playhead
                if activeSteps.indices.contains(displayStep) {
                    for value in activeSteps[displayStep] {
                        let vRow = geo.visualRow(forRowValue: value, isMelodic: instrument.isMelodic)
                        let rect = geo.cellRect(step: displayStep, visualRow: vRow).insetBy(dx: 1.8, dy: 2.2)
                        let halo = Path(roundedRect: rect, cornerRadius: 7.5, style: .continuous)
                        context.stroke(
                            halo,
                            with: .color(palette.accentForeground.opacity(palette.isDark ? 0.85 : 0.90)),
                            style: StrokeStyle(lineWidth: 1.5)
                        )
                    }
                }
            } else {
                // While editing another bar, show a subtle non-intrusive top progress bar across the ruler
                let fraction = CGFloat(displayStep + 1) / 16.0
                let progressRect = CGRect(
                    x: geo.gridRect.minX,
                    y: geo.headerHeight - 2.0,
                    width: geo.gridRect.width * fraction,
                    height: 2.0
                )
                context.fill(Path(progressRect), with: .color(palette.verified.opacity(0.65)))
            }
        }
    }
}


// MARK: - Pure-Swift Offline 44.1kHz 16-Bit Stereo PCM WAV Renderer & Share Sheet

private enum StrudelOfflineWAVRenderer {
    static let sampleRate: Int = 44_100
    static let channels: Int = 2
    static let bitsPerSample: Int = 16

    /// Renders a complete 4-bar composition off-main-thread into a standard 44.1kHz 16-bit stereo PCM `.wav`
    /// inside `NSTemporaryDirectory()`, honoring BPM, scale, mute/solo, swing, halfTime, arp, every2Rev, and transpose.
    static func render4BarWAV(snapshot: StudioPlaybackSnapshot, titleSlug: String) throws -> URL {
        let rate = Double(sampleRate)
        let dsp = StudioSongDSPState(sampleRate: rate)

        let baseStepSeconds = 60.0 / Double(max(snapshot.bpm, 60)) / 4.0
        let tempoMultiplier = snapshot.hasHalfTime ? 2.0 : 1.0

        // Precompute exact per-step frame counts across all 4 bars (64 steps) + 1.5s decay tail
        var stepFrameCounts: [Int] = []
        stepFrameCounts.reserveCapacity(64)
        var totalFrames = 0
        for barIdx in 0..<4 {
            _ = barIdx
            for stepCursor in 0..<16 {
                let swingFactor: Double = snapshot.hasSwing
                    ? ((stepCursor % 2 == 0) ? 1.22 : 0.78)
                    : 1.0
                let frames = max(1, Int((baseStepSeconds * tempoMultiplier * swingFactor * rate).rounded()))
                stepFrameCounts.append(frames)
                totalFrames += frames
            }
        }
        let tailFrames = Int(1.5 * rate)
        totalFrames += tailFrames

        // Allocate stereo Float32 scratch chunk and interleaved Int16 PCM payload
        let maxChunk = max(stepFrameCounts.max() ?? 4096, 4096)
        var leftChunk = [Float](repeating: 0, count: maxChunk)
        var rightChunk = [Float](repeating: 0, count: maxChunk)

        let dataByteCount = totalFrames * channels * (bitsPerSample / 8)
        var wavData = Data(capacity: 44 + dataByteCount)

        // Write standard 44-byte RIFF / WAVE PCM header (little-endian)
        func appendASCII(_ s: String) {
            wavData.append(contentsOf: s.utf8)
        }
        func appendUInt32LE(_ value: UInt32) {
            var le = value.littleEndian
            withUnsafeBytes(of: &le) { wavData.append(contentsOf: $0) }
        }
        func appendUInt16LE(_ value: UInt16) {
            var le = value.littleEndian
            withUnsafeBytes(of: &le) { wavData.append(contentsOf: $0) }
        }

        appendASCII("RIFF")
        appendUInt32LE(UInt32(36 + dataByteCount))
        appendASCII("WAVE")
        appendASCII("fmt ")
        appendUInt32LE(16) // PCM fmt chunk size
        appendUInt16LE(1)  // AudioFormat = 1 (Linear PCM)
        appendUInt16LE(UInt16(channels))
        appendUInt32LE(UInt32(sampleRate))
        appendUInt32LE(UInt32(sampleRate * channels * (bitsPerSample / 8)))
        appendUInt16LE(UInt16(channels * (bitsPerSample / 8)))
        appendUInt16LE(UInt16(bitsPerSample))
        appendASCII("data")
        appendUInt32LE(UInt32(dataByteCount))

        var pcmScratch = [Int16](repeating: 0, count: maxChunk * 2)

        func renderAndAppend(frames: Int) {
            var remaining = frames
            while remaining > 0 {
                let count = min(remaining, maxChunk)
                leftChunk.withUnsafeMutableBufferPointer { lBuf in
                    rightChunk.withUnsafeMutableBufferPointer { rBuf in
                        guard let lPtr = lBuf.baseAddress, let rPtr = rBuf.baseAddress else { return }
                        dsp.renderOffline(frameCount: count, left: lPtr, right: rPtr)
                    }
                }
                for i in 0..<count {
                    let clL = max(-1.0, min(1.0, leftChunk[i]))
                    let clR = max(-1.0, min(1.0, rightChunk[i]))
                    pcmScratch[i * 2] = Int16((clL * 32767.0).rounded()).littleEndian
                    pcmScratch[i * 2 + 1] = Int16((clR * 32767.0).rounded()).littleEndian
                }
                pcmScratch.withUnsafeBytes { raw in
                    if let base = raw.baseAddress {
                        wavData.append(base.assumingMemoryBound(to: UInt8.self), count: count * 4)
                    }
                }
                remaining -= count
            }
        }

        // Render all 4 bars (64 steps)
        var stepCounter = 0
        for barIdx in 0..<4 {
            for stepCursor in 0..<16 {
                let sourceStep = StudioPureEvaluator.sourceStepIndex(
                    playbackStep: stepCursor,
                    barIndex: barIdx,
                    every2Rev: snapshot.hasEvery2Rev
                )
                let events = SongPlaybackClock.collectEvents(
                    forBar: barIdx,
                    sourceStep: sourceStep,
                    config: snapshot,
                    sampleRate: rate
                )
                if !events.isEmpty {
                    dsp.enqueue(events)
                }
                renderAndAppend(frames: stepFrameCounts[stepCounter])
                stepCounter += 1
            }
        }
        // Natural decay tail
        renderAndAppend(frames: tailFrames)

        let safeSlug = titleSlug.filter { $0.isLetter || $0.isNumber || $0 == "_" }
        let fileName = "strudel_\(safeSlug.isEmpty ? "track" : safeSlug)_\(snapshot.bpm)bpm.wav"
        let outURL = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent(fileName)
        try wavData.write(to: outURL, options: .atomic)
        return outURL
    }
}

// MARK: - ====================================================================
// MARK: - INSTRUMENT 5: OPTICS / LENS 焦点镜 (Immutable Lens / Prism / Traversal)
// MARK: - ====================================================================

private struct OpticsAddress: Equatable {
    var city: String = "Kyoto"
    var zip: String = "604-8006"
}

private enum OpticsBadge: Equatable {
    case just(String)
    case nothing

    var haskellLiteral: String {
        switch self {
        case .just(let s): return "Just \"\(s)\""
        case .nothing: return "Nothing"
        }
    }
}

private enum OpticsStatus: Equatable {
    case right(Int)
    case left(String)

    var haskellLiteral: String {
        switch self {
        case .right(let code): return "Right \(code)"
        case .left(let msg): return "Left \"\(msg)\""
        }
    }
}

private struct OpticsUserRecord: Equatable {
    var name: String = "Ada"
    var role: String = "Architect"
    var address: OpticsAddress = OpticsAddress()
    var scores: [Int] = [12, 7, 18, 5]
    var badge: OpticsBadge = .just("λ")
    var status: OpticsStatus = .right(200)
}

private enum OpticsLabMode: String, CaseIterable, Identifiable, Hashable, Sendable {
    case lens
    case prism
    case traversal

    var id: String { rawValue }

    var title: String {
        switch self {
        case .lens: return "Lens"
        case .prism: return "Prism"
        case .traversal: return "Traversal"
        }
    }
}

private enum OpticsLensPath: String, CaseIterable, Identifiable, Hashable, Sendable {
    case addressCity
    case addressZip
    case name

    var id: String { rawValue }

    var haskellPath: String {
        switch self {
        case .addressCity: return "address . city"
        case .addressZip: return "address . zip"
        case .name: return "name"
        }
    }

    var presetSetValues: [String] {
        switch self {
        case .addressCity: return ["Zurich", "Tokyo", "Cambridge"]
        case .addressZip: return ["8001", "100-0001", "CB2 1TN"]
        case .name: return ["Grace", "Haskell", "Curry"]
        }
    }
}

private enum OpticsLensOp: String, CaseIterable, Identifiable, Hashable, Sendable {
    case view
    case set
    case over

    var id: String { rawValue }

    var title: String {
        switch self {
        case .view: return "view (^.)"
        case .set: return "set (.~)"
        case .over: return "over (%~)"
        }
    }
}

private enum OpticsStringTransform: String, CaseIterable, Identifiable, Hashable, Sendable {
    case toUpper
    case reverse
    case bang

    var id: String { rawValue }

    var haskellCode: String {
        switch self {
        case .toUpper: return "map toUpper"
        case .reverse: return "reverse"
        case .bang: return "(<> \"!\")"
        }
    }

    func apply(_ value: String) -> String {
        switch self {
        case .toUpper: return value.uppercased()
        case .reverse: return String(value.reversed())
        case .bang: return value + "!"
        }
    }
}

private enum OpticsPrismTarget: String, CaseIterable, Identifiable, Hashable, Sendable {
    case badgeJust
    case badgeNothing
    case statusRight
    case statusLeft

    var id: String { rawValue }

    var opticCode: String {
        switch self {
        case .badgeJust: return "badge . _Just"
        case .badgeNothing: return "badge . _Nothing"
        case .statusRight: return "status . _Right"
        case .statusLeft: return "status . _Left"
        }
    }

    var isBadge: Bool {
        self == .badgeJust || self == .badgeNothing
    }
}

private enum OpticsPrismOp: String, CaseIterable, Identifiable, Hashable, Sendable {
    case preview
    case over

    var id: String { rawValue }

    var title: String {
        switch self {
        case .preview: return "preview (^?)"
        case .over: return "over (%~)"
        }
    }
}

private enum OpticsTraversalTarget: String, CaseIterable, Identifiable, Hashable, Sendable {
    case scoresEach
    case scoresEven
    case scoresGt10

    var id: String { rawValue }

    var opticCode: String {
        switch self {
        case .scoresEach: return "scores . each"
        case .scoresEven: return "scores . each . filtered even"
        case .scoresGt10: return "scores . each . filtered (> 10)"
        }
    }

    func matches(_ value: Int) -> Bool {
        switch self {
        case .scoresEach: return true
        case .scoresEven: return value % 2 == 0
        case .scoresGt10: return value > 10
        }
    }
}

private enum OpticsTraversalOp: String, CaseIterable, Identifiable, Hashable, Sendable {
    case toListOf
    case over

    var id: String { rawValue }

    var title: String {
        switch self {
        case .toListOf: return "toListOf (^..)"
        case .over: return "over (%~)"
        }
    }
}

private enum OpticsIntTransform: String, CaseIterable, Identifiable, Hashable, Sendable {
    case mul2
    case add10
    case sub1

    var id: String { rawValue }

    var haskellCode: String {
        switch self {
        case .mul2: return "(* 2)"
        case .add10: return "(+ 10)"
        case .sub1: return "subtract 1"
        }
    }

    func apply(_ x: Int) -> Int {
        switch self {
        case .mul2: return x * 2
        case .add10: return x + 10
        case .sub1: return x - 1
        }
    }
}

private struct OpticsEvaluationResult: Equatable {
    let haskellExpression: String
    let beforeDisplay: String
    let afterDisplay: String
    let nextRecord: OpticsUserRecord
    let didMutate: Bool
    let isSafeNoOp: Bool
    let sharedSiblingCount: Int
    let totalSiblingCount: Int
}

public struct OpticsLensLabView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.studioPlaygroundWidth) private var playgroundWidth
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var mode: OpticsLabMode = .lens
    @State private var user: OpticsUserRecord = OpticsUserRecord()
    @State private var revision: Int = 1

    // Lens controls
    @State private var lensPath: OpticsLensPath = .addressCity
    @State private var lensOp: OpticsLensOp = .over
    @State private var lensSetChoiceIndex: Int = 0
    @State private var lensTransform: OpticsStringTransform = .toUpper

    // Prism controls
    @State private var prismTarget: OpticsPrismTarget = .badgeJust
    @State private var prismOp: OpticsPrismOp = .over

    // Traversal controls
    @State private var traversalTarget: OpticsTraversalTarget = .scoresEven
    @State private var traversalOp: OpticsTraversalOp = .over
    @State private var traversalTransform: OpticsIntTransform = .mul2

    // One-shot GPU focal beam sweep progress (zero idle timer)
    @State private var beamProgress: CGFloat = 1.0

    public init() {}

    private var isWideLandscape: Bool {
        playgroundWidth >= 900 && horizontalSizeClass != .compact
    }

    private var isCompactNarrow: Bool {
        horizontalSizeClass == .compact || (playgroundWidth > 0 && playgroundWidth < 520)
    }

    private var evaluation: OpticsEvaluationResult {
        switch mode {
        case .lens:
            let setChoices = lensPath.presetSetValues
            let setVal = setChoices[min(max(lensSetChoiceIndex, 0), setChoices.count - 1)]
            let currentVal: String
            switch lensPath {
            case .addressCity: currentVal = user.address.city
            case .addressZip: currentVal = user.address.zip
            case .name: currentVal = user.name
            }

            switch lensOp {
            case .view:
                return OpticsEvaluationResult(
                    haskellExpression: "user ^. \(lensPath.haskellPath)",
                    beforeDisplay: "\"\(currentVal)\"",
                    afterDisplay: "\"\(currentVal)\"",
                    nextRecord: user,
                    didMutate: false,
                    isSafeNoOp: false,
                    sharedSiblingCount: 5,
                    totalSiblingCount: 5
                )
            case .set:
                var updated = user
                switch lensPath {
                case .addressCity: updated.address.city = setVal
                case .addressZip: updated.address.zip = setVal
                case .name: updated.name = setVal
                }
                return OpticsEvaluationResult(
                    haskellExpression: "user & \(lensPath.haskellPath) .~ \"\(setVal)\"",
                    beforeDisplay: "\"\(currentVal)\"",
                    afterDisplay: "\"\(setVal)\"",
                    nextRecord: updated,
                    didMutate: updated != user,
                    isSafeNoOp: false,
                    sharedSiblingCount: 4,
                    totalSiblingCount: 5
                )
            case .over:
                let transformed = lensTransform.apply(currentVal)
                var updated = user
                switch lensPath {
                case .addressCity: updated.address.city = transformed
                case .addressZip: updated.address.zip = transformed
                case .name: updated.name = transformed
                }
                return OpticsEvaluationResult(
                    haskellExpression: "user & \(lensPath.haskellPath) %~ \(lensTransform.haskellCode)",
                    beforeDisplay: "\"\(currentVal)\"",
                    afterDisplay: "\"\(transformed)\"",
                    nextRecord: updated,
                    didMutate: updated != user,
                    isSafeNoOp: false,
                    sharedSiblingCount: 4,
                    totalSiblingCount: 5
                )
            }

        case .prism:
            switch prismTarget {
            case .badgeJust:
                if case .just(let s) = user.badge {
                    if prismOp == .preview {
                        return OpticsEvaluationResult(
                            haskellExpression: "user ^? badge . _Just",
                            beforeDisplay: user.badge.haskellLiteral,
                            afterDisplay: "Just \"\(s)\"",
                            nextRecord: user,
                            didMutate: false,
                            isSafeNoOp: false,
                            sharedSiblingCount: 5,
                            totalSiblingCount: 5
                        )
                    } else {
                        let nextStr = s == "λ" ? "Λ" : s.uppercased() + "★"
                        var updated = user
                        updated.badge = .just(nextStr)
                        return OpticsEvaluationResult(
                            haskellExpression: "user & badge . _Just %~ map toUpper",
                            beforeDisplay: user.badge.haskellLiteral,
                            afterDisplay: updated.badge.haskellLiteral,
                            nextRecord: updated,
                            didMutate: true,
                            isSafeNoOp: false,
                            sharedSiblingCount: 4,
                            totalSiblingCount: 5
                        )
                    }
                } else {
                    let expr = prismOp == .preview
                        ? "user ^? badge . _Just"
                        : "user & badge . _Just %~ map toUpper"
                    return OpticsEvaluationResult(
                        haskellExpression: expr,
                        beforeDisplay: "Nothing",
                        afterDisplay: prismOp == .preview ? "Nothing" : "Nothing  (No-Op)",
                        nextRecord: user,
                        didMutate: false,
                        isSafeNoOp: true,
                        sharedSiblingCount: 5,
                        totalSiblingCount: 5
                    )
                }

            case .badgeNothing:
                let matched = (user.badge == .nothing)
                let expr = prismOp == .preview
                    ? "user ^? badge . _Nothing"
                    : "user & badge . _Nothing .~ ()"
                return OpticsEvaluationResult(
                    haskellExpression: expr,
                    beforeDisplay: user.badge.haskellLiteral,
                    afterDisplay: matched ? "Just ()" : "Nothing  (No-Op)",
                    nextRecord: user,
                    didMutate: false,
                    isSafeNoOp: !matched,
                    sharedSiblingCount: 5,
                    totalSiblingCount: 5
                )

            case .statusRight:
                if case .right(let code) = user.status {
                    if prismOp == .preview {
                        return OpticsEvaluationResult(
                            haskellExpression: "user ^? status . _Right",
                            beforeDisplay: user.status.haskellLiteral,
                            afterDisplay: "Just \(code)",
                            nextRecord: user,
                            didMutate: false,
                            isSafeNoOp: false,
                            sharedSiblingCount: 5,
                            totalSiblingCount: 5
                        )
                    } else {
                        var updated = user
                        updated.status = .right(code + 1)
                        return OpticsEvaluationResult(
                            haskellExpression: "user & status . _Right %~ (+ 1)",
                            beforeDisplay: user.status.haskellLiteral,
                            afterDisplay: updated.status.haskellLiteral,
                            nextRecord: updated,
                            didMutate: true,
                            isSafeNoOp: false,
                            sharedSiblingCount: 4,
                            totalSiblingCount: 5
                        )
                    }
                } else {
                    let expr = prismOp == .preview
                        ? "user ^? status . _Right"
                        : "user & status . _Right %~ (+ 1)"
                    return OpticsEvaluationResult(
                        haskellExpression: expr,
                        beforeDisplay: user.status.haskellLiteral,
                        afterDisplay: prismOp == .preview ? "Nothing" : "\(user.status.haskellLiteral)  (No-Op)",
                        nextRecord: user,
                        didMutate: false,
                        isSafeNoOp: true,
                        sharedSiblingCount: 5,
                        totalSiblingCount: 5
                    )
                }

            case .statusLeft:
                if case .left(let msg) = user.status {
                    if prismOp == .preview {
                        return OpticsEvaluationResult(
                            haskellExpression: "user ^? status . _Left",
                            beforeDisplay: user.status.haskellLiteral,
                            afterDisplay: "Just \"\(msg)\"",
                            nextRecord: user,
                            didMutate: false,
                            isSafeNoOp: false,
                            sharedSiblingCount: 5,
                            totalSiblingCount: 5
                        )
                    } else {
                        var updated = user
                        updated.status = .left(msg.uppercased())
                        return OpticsEvaluationResult(
                            haskellExpression: "user & status . _Left %~ map toUpper",
                            beforeDisplay: user.status.haskellLiteral,
                            afterDisplay: updated.status.haskellLiteral,
                            nextRecord: updated,
                            didMutate: true,
                            isSafeNoOp: false,
                            sharedSiblingCount: 4,
                            totalSiblingCount: 5
                        )
                    }
                } else {
                    let expr = prismOp == .preview
                        ? "user ^? status . _Left"
                        : "user & status . _Left %~ map toUpper"
                    return OpticsEvaluationResult(
                        haskellExpression: expr,
                        beforeDisplay: user.status.haskellLiteral,
                        afterDisplay: prismOp == .preview ? "Nothing" : "\(user.status.haskellLiteral)  (No-Op)",
                        nextRecord: user,
                        didMutate: false,
                        isSafeNoOp: true,
                        sharedSiblingCount: 5,
                        totalSiblingCount: 5
                    )
                }
            }

        case .traversal:
            let matchedValues = user.scores.filter { traversalTarget.matches($0) }
            let beforeList = "[\(user.scores.map(String.init).joined(separator: ", "))]"
            if traversalOp == .toListOf {
                let focusList = "[\(matchedValues.map(String.init).joined(separator: ", "))]"
                return OpticsEvaluationResult(
                    haskellExpression: "user ^.. \(traversalTarget.opticCode)",
                    beforeDisplay: beforeList,
                    afterDisplay: focusList,
                    nextRecord: user,
                    didMutate: false,
                    isSafeNoOp: matchedValues.isEmpty,
                    sharedSiblingCount: 5,
                    totalSiblingCount: 5
                )
            } else {
                let nextScores = user.scores.map { val in
                    traversalTarget.matches(val) ? traversalTransform.apply(val) : val
                }
                var updated = user
                updated.scores = nextScores
                let afterList = "[\(nextScores.map(String.init).joined(separator: ", "))]"
                return OpticsEvaluationResult(
                    haskellExpression: "user & \(traversalTarget.opticCode) %~ \(traversalTransform.haskellCode)",
                    beforeDisplay: beforeList,
                    afterDisplay: afterList,
                    nextRecord: updated,
                    didMutate: updated != user,
                    isSafeNoOp: matchedValues.isEmpty,
                    sharedSiblingCount: 4,
                    totalSiblingCount: 5
                )
            }
        }
    }

    public var body: some View {
        let eval = evaluation

        VStack(alignment: .leading, spacing: 18) {
            modeTopBar(eval: eval)
            HairlineDivider()

            if isWideLandscape {
                HStack(alignment: .top, spacing: 24) {
                    immutableRecordTreeColumn(eval: eval)
                        .frame(maxWidth: .infinity, alignment: .topLeading)

                    Rectangle()
                        .fill(palette.hairline)
                        .frame(width: 0.5)

                    VStack(alignment: .leading, spacing: 18) {
                        opticControlsSection
                        HairlineDivider()
                        haskellReadoutAndDiffSection(eval: eval)
                    }
                    .frame(width: min(max(playgroundWidth * 0.40, 350), 430), alignment: .topLeading)
                }
            } else {
                VStack(alignment: .leading, spacing: 18) {
                    immutableRecordTreeColumn(eval: eval)
                    HairlineDivider()
                    opticControlsSection
                    HairlineDivider()
                    haskellReadoutAndDiffSection(eval: eval)
                }
            }
        }
    }

    // MARK: Mode Bar (Pure-GPU StudioLiquidSegmentedControl, ZERO matchedGeometryEffect)

    private func modeTopBar(eval: OpticsEvaluationResult) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 12) {
                StudioLiquidSegmentedControl(
                    options: OpticsLabMode.allCases,
                    selection: mode,
                    title: \.title,
                    accessibilityId: { "optics_mode_\($0.id)" },
                    onSelect: { nextMode in
                        guard mode != nextMode else { return }
                        StudioHaptics.selection()
                        mode = nextMode
                        triggerBeamSweep()
                    }
                )
                .frame(width: 310)

                Spacer(minLength: 8)

                actionButtons(eval: eval)
            }

            VStack(alignment: .leading, spacing: 10) {
                StudioLiquidSegmentedControl(
                    options: OpticsLabMode.allCases,
                    selection: mode,
                    title: \.title,
                    accessibilityId: { "optics_mode_\($0.id)" },
                    onSelect: { nextMode in
                        guard mode != nextMode else { return }
                        StudioHaptics.selection()
                        mode = nextMode
                        triggerBeamSweep()
                    }
                )

                actionButtons(eval: eval)
            }
        }
    }

    private func actionButtons(eval: OpticsEvaluationResult) -> some View {
        HStack(spacing: 8) {
            EditorialBadge("v\(revision)", tone: .neutral)

            if eval.didMutate {
                Button {
                    StudioHaptics.success()
                    EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                        user = eval.nextRecord
                        revision += 1
                    }
                    triggerBeamSweep()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.triangle.branch")
                            .font(.caption.weight(.bold))
                        Text("提交新版本")
                            .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                    }
                }
                .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
                .accessibilityLabel("提交不可变更新生成新版本")
            }

            StudioResetButton(
                isDisabled: user == OpticsUserRecord() && revision == 1,
                reduceMotion: reduceMotion,
                accessibilityLabel: "重置不可变数据结构"
            ) {
                EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                    user = OpticsUserRecord()
                    revision = 1
                }
                triggerBeamSweep()
            }
        }
    }

    // MARK: Left Column — Architectural Immutable Record Card-Tree + GPU Focal Beams

    private func immutableRecordTreeColumn(eval: OpticsEvaluationResult) -> some View {
        let isRootRebuilt = eval.didMutate
        let isAddressFocused = (mode == .lens && (lensPath == .addressCity || lensPath == .addressZip))
        let isNameFocused = (mode == .lens && lensPath == .name)
        let isBadgeFocused = (mode == .prism && prismTarget.isBadge)
        let isStatusFocused = (mode == .prism && !prismTarget.isBadge)
        let isScoresFocused = (mode == .traversal)

        let activeBranchIndex: Int = {
            if isNameFocused { return 0 }
            if isAddressFocused { return 1 }
            if isScoresFocused { return 2 }
            if isBadgeFocused { return 3 }
            return 4
        }()

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("不可变数据树 · User")
                    .font(EditorialFonts.scaledCardTitle(fontScale))
                    .foregroundStyle(palette.ink)

                Spacer(minLength: 4)

                if eval.isSafeNoOp {
                    EditorialBadge("安全空操作 · No-Op", tone: .neutral, systemImage: "shield.checkmark")
                } else if eval.didMutate {
                    EditorialBadge(
                        "共享 \(eval.sharedSiblingCount)/\(eval.totalSiblingCount) 节点",
                        tone: .verified,
                        systemImage: "link"
                    )
                }
            }

            // Root Record Card (`User`)
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Text(isRootRebuilt ? "User'" : "User")
                        .font(EditorialFonts.scaledCode(14, weight: .bold, scale: fontScale))
                        .foregroundStyle(isRootRebuilt ? palette.accent : palette.ink)

                    Text(":: User")
                        .font(EditorialFonts.scaledCode(12, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.mutedInk)

                    Spacer(minLength: 4)

                    if isRootRebuilt {
                        opticsNodeTag("重建脊柱", color: palette.accent, tint: palette.accentTint)
                    } else {
                        opticsNodeTag("原引用 #\(revision)", color: palette.verified, tint: palette.verifiedTint)
                    }
                }

                // Animated GPU Focus Beam spine routing into active field
                OpticsFocusBeamCanvas(
                    progress: beamProgress,
                    branchIndex: activeBranchIndex,
                    isNoOp: eval.isSafeNoOp,
                    accentColor: palette.accent,
                    hairlineColor: palette.structuralRule.opacity(0.45)
                )
                .frame(height: 22)
                .allowsHitTesting(false)

                // Top Row: _name & _role
                HStack(spacing: 10) {
                    opticsLeafCard(
                        field: "_name",
                        beforeValue: "\"\(user.name)\"",
                        afterValue: isNameFocused && eval.didMutate ? "\"\(eval.nextRecord.name)\"" : nil,
                        isFocused: isNameFocused,
                        isShared: eval.didMutate && !isNameFocused,
                        isNoOp: false
                    )

                    opticsLeafCard(
                        field: "_role",
                        beforeValue: "\"\(user.role)\"",
                        afterValue: nil,
                        isFocused: false,
                        isShared: eval.didMutate,
                        isNoOp: false
                    )
                }

                // Nested Record Card: _address = Address { _city, _zip }
                let isAddressRebuilt = isAddressFocused && eval.didMutate
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Text("_address")
                            .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale))
                            .foregroundStyle(isAddressFocused ? palette.accent : palette.secondaryInk)

                        Text(isAddressRebuilt ? "= Address'" : "= Address")
                            .font(EditorialFonts.scaledCode(12, weight: .medium, scale: fontScale))
                            .foregroundStyle(palette.mutedInk)

                        Spacer(minLength: 4)

                        if isAddressRebuilt {
                            opticsNodeTag("重建脊柱", color: palette.accent, tint: palette.accentTint)
                        } else if eval.didMutate && !isAddressFocused {
                            opticsNodeTag("共享引用", color: palette.verified, tint: palette.verifiedTint)
                        }
                    }

                    HStack(spacing: 10) {
                        let cityFocused = (mode == .lens && lensPath == .addressCity)
                        let zipFocused = (mode == .lens && lensPath == .addressZip)

                        opticsLeafCard(
                            field: "_city",
                            beforeValue: "\"\(user.address.city)\"",
                            afterValue: cityFocused && eval.didMutate ? "\"\(eval.nextRecord.address.city)\"" : nil,
                            isFocused: cityFocused,
                            isShared: eval.didMutate && !cityFocused,
                            isNoOp: false
                        )

                        opticsLeafCard(
                            field: "_zip",
                            beforeValue: "\"\(user.address.zip)\"",
                            afterValue: zipFocused && eval.didMutate ? "\"\(eval.nextRecord.address.zip)\"" : nil,
                            isFocused: zipFocused,
                            isShared: eval.didMutate && !zipFocused,
                            isNoOp: false
                        )
                    }
                }
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                        .fill(isAddressFocused ? palette.accentTint.opacity(0.65) : palette.linen.opacity(0.55))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                        .strokeBorder(
                            isAddressFocused ? palette.accent.opacity(0.75) : palette.hairline,
                            lineWidth: isAddressFocused ? 1.25 : 0.7
                        )
                )

                // Traversal List Card: _scores :: [Int]
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Text("_scores")
                            .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale))
                            .foregroundStyle(isScoresFocused ? palette.accent : palette.secondaryInk)
                        Text(":: [Int]")
                            .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale))
                            .foregroundStyle(palette.mutedInk)
                        Spacer(minLength: 4)
                        if isScoresFocused {
                            let hitCount = user.scores.filter { traversalTarget.matches($0) }.count
                            opticsNodeTag("聚焦 \(hitCount) 项", color: palette.accent, tint: palette.accentTint)
                        } else if eval.didMutate {
                            opticsNodeTag("共享引用", color: palette.verified, tint: palette.verifiedTint)
                        }
                    }

                    HStack(spacing: 8) {
                        ForEach(Array(user.scores.enumerated()), id: \.offset) { idx, val in
                            let hit = isScoresFocused && traversalTarget.matches(val)
                            let nextVal = eval.nextRecord.scores[idx]
                            let changed = hit && eval.didMutate && nextVal != val

                            VStack(spacing: 3) {
                                Text(changed ? "\(val)→\(nextVal)" : "\(val)")
                                    .font(EditorialFonts.scaledCode(13, weight: .bold, scale: fontScale).monospacedDigit())
                                    .foregroundStyle(hit ? palette.accent : palette.ink)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)

                                Text("[\(idx)]")
                                    .font(EditorialFonts.scaledCode(10, weight: .medium, scale: fontScale).monospacedDigit())
                                    .foregroundStyle(hit ? palette.accent.opacity(0.8) : palette.mutedInk)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                    .fill(hit ? palette.accentTint : palette.elevatedSurface)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                    .strokeBorder(
                                        hit ? palette.accent : palette.hairline,
                                        lineWidth: hit ? 1.35 : 0.7
                                    )
                            )
                        }
                    }
                }
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                        .fill(isScoresFocused ? palette.accentTint.opacity(0.45) : palette.linen.opacity(0.55))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                        .strokeBorder(
                            isScoresFocused ? palette.accent.opacity(0.75) : palette.hairline,
                            lineWidth: isScoresFocused ? 1.25 : 0.7
                        )
                )

                // Sum Types Row: _badge :: Maybe String  &  _status :: Either String Int (tappable constructor flip!)
                let badgeCard = prismSumTypeCard(
                    field: "_badge",
                    typeTag: "Maybe String",
                    beforeValue: user.badge.haskellLiteral,
                    afterValue: isBadgeFocused && eval.didMutate ? eval.nextRecord.badge.haskellLiteral : nil,
                    isFocused: isBadgeFocused,
                    isShared: eval.didMutate && !isBadgeFocused,
                    isNoOp: isBadgeFocused && eval.isSafeNoOp,
                    toggleLabel: user.badge == .nothing ? "切为 Just" : "切为 Nothing"
                ) {
                    StudioHaptics.selection()
                    EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                        user.badge = (user.badge == .nothing) ? .just("λ") : .nothing
                    }
                    triggerBeamSweep()
                }

                let statusCard = prismSumTypeCard(
                    field: "_status",
                    typeTag: "Either String Int",
                    beforeValue: user.status.haskellLiteral,
                    afterValue: isStatusFocused && eval.didMutate ? eval.nextRecord.status.haskellLiteral : nil,
                    isFocused: isStatusFocused,
                    isShared: eval.didMutate && !isStatusFocused,
                    isNoOp: isStatusFocused && eval.isSafeNoOp,
                    toggleLabel: {
                        if case .right = user.status { return "切为 Left" }
                        return "切为 Right"
                    }()
                ) {
                    StudioHaptics.selection()
                    EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                        if case .right = user.status {
                            user.status = .left("timeout")
                        } else {
                            user.status = .right(200)
                        }
                    }
                    triggerBeamSweep()
                }

                if isCompactNarrow {
                    VStack(spacing: 10) {
                        badgeCard
                        statusCard
                    }
                } else {
                    HStack(spacing: 10) {
                        badgeCard
                        statusCard
                    }
                }
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .fill(palette.folio)
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .strokeBorder(
                        isRootRebuilt ? palette.accent.opacity(0.55) : palette.hairline,
                        lineWidth: isRootRebuilt ? 1.2 : 0.75
                    )
            )
            .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        }
    }

    private func opticsNodeTag(_ text: String, color: Color, tint: Color) -> some View {
        Text(text)
            .font(EditorialFonts.scaledCode(10.5, weight: .semibold, scale: fontScale))
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Capsule(style: .continuous).fill(tint))
            .lineLimit(1)
    }

    private func opticsLeafCard(
        field: String,
        beforeValue: String,
        afterValue: String?,
        isFocused: Bool,
        isShared: Bool,
        isNoOp: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Text(field)
                    .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale))
                    .foregroundStyle(isFocused ? palette.accent : palette.mutedInk)
                Spacer(minLength: 2)
                if isFocused {
                    Image(systemName: "scope")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(palette.accent)
                } else if isShared {
                    opticsNodeTag("共享", color: palette.verified, tint: palette.verifiedTint)
                }
            }

            if let afterValue, afterValue != beforeValue {
                HStack(spacing: 5) {
                    Text(beforeValue)
                        .font(EditorialFonts.scaledCode(12, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                        .strikethrough(true, color: palette.mutedInk.opacity(0.7))
                        .lineLimit(1)
                    Text("→")
                        .font(EditorialFonts.scaledCode(11.5, weight: .bold, scale: fontScale))
                        .foregroundStyle(palette.accent)
                    Text(afterValue)
                        .font(EditorialFonts.scaledCode(12.5, weight: .bold, scale: fontScale))
                        .foregroundStyle(palette.accent)
                        .lineLimit(1)
                }
                .minimumScaleFactor(0.78)
            } else {
                Text(beforeValue)
                    .font(EditorialFonts.scaledCode(13, weight: .semibold, scale: fontScale))
                    .foregroundStyle(isFocused ? palette.accent : palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(isFocused ? palette.accentTint : palette.elevatedSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(
                    isFocused ? palette.accent : (isShared ? palette.verified.opacity(0.45) : palette.hairline),
                    style: StrokeStyle(lineWidth: isFocused ? 1.35 : 0.75, dash: isNoOp ? [4, 3] : [])
                )
        )
    }

    private func prismSumTypeCard(
        field: String,
        typeTag: String,
        beforeValue: String,
        afterValue: String?,
        isFocused: Bool,
        isShared: Bool,
        isNoOp: Bool,
        toggleLabel: String,
        onToggle: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 4) {
                Text(field)
                    .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale))
                    .foregroundStyle(isFocused ? (isNoOp ? palette.mutedInk : palette.accent) : palette.mutedInk)
                Spacer(minLength: 2)
                if isFocused && isNoOp {
                    opticsNodeTag("No-Op", color: palette.mutedInk, tint: palette.linen)
                } else if isShared {
                    opticsNodeTag("共享", color: palette.verified, tint: palette.verifiedTint)
                }
            }

            if let afterValue, afterValue != beforeValue {
                Text("\(beforeValue) → \(afterValue)")
                    .font(EditorialFonts.scaledCode(12, weight: .bold, scale: fontScale))
                    .foregroundStyle(palette.accent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            } else {
                Text(beforeValue)
                    .font(EditorialFonts.scaledCode(12.5, weight: .semibold, scale: fontScale))
                    .foregroundStyle(isFocused && !isNoOp ? palette.accent : palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            Button(action: onToggle) {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.caption2.weight(.semibold))
                    Text(toggleLabel)
                        .font(EditorialFonts.scaled(11.5, weight: .semibold, scale: fontScale))
                }
                .foregroundStyle(palette.accent)
                .padding(.horizontal, 11)
                .frame(minHeight: EditorialMetrics.minTapTarget)
                .background(Capsule(style: .continuous).fill(palette.accentTint))
            }
            .buttonStyle(StudioTactileButtonStyle())
            .accessibilityLabel("\(field) \(typeTag) \(toggleLabel)")
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(isFocused && !isNoOp ? palette.accentTint : palette.elevatedSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(
                    isFocused ? (isNoOp ? palette.mutedInk.opacity(0.65) : palette.accent) : (isShared ? palette.verified.opacity(0.45) : palette.hairline),
                    style: StrokeStyle(lineWidth: isFocused ? 1.35 : 0.75, dash: isNoOp ? [5, 3] : [])
                )
        )
    }

    // MARK: Right Column Top — Optic Path & Operation Controls

    private var opticControlsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            switch mode {
            case .lens:
                controlGroup(title: "Lens 路径组合") {
                    EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                        ForEach(OpticsLensPath.allCases) { path in
                            opticChip(path.haskellPath, isSelected: lensPath == path) {
                                lensPath = path
                                lensSetChoiceIndex = 0
                                triggerBeamSweep()
                            }
                        }
                    }
                }

                controlGroup(title: "算子") {
                    EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                        ForEach(OpticsLensOp.allCases) { op in
                            opticChip(op.title, isSelected: lensOp == op) {
                                lensOp = op
                                triggerBeamSweep()
                            }
                        }
                    }
                }

                if lensOp == .set {
                    controlGroup(title: "目标新值") {
                        EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                            ForEach(Array(lensPath.presetSetValues.enumerated()), id: \.offset) { idx, val in
                                opticChip("\"\(val)\"", isSelected: lensSetChoiceIndex == idx) {
                                    lensSetChoiceIndex = idx
                                    triggerBeamSweep()
                                }
                            }
                        }
                    }
                } else if lensOp == .over {
                    controlGroup(title: "映射函数") {
                        EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                            ForEach(OpticsStringTransform.allCases) { fn in
                                opticChip(fn.haskellCode, isSelected: lensTransform == fn) {
                                    lensTransform = fn
                                    triggerBeamSweep()
                                }
                            }
                        }
                    }
                }

            case .prism:
                controlGroup(title: "Prism 分支路径") {
                    EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                        ForEach(OpticsPrismTarget.allCases) { target in
                            opticChip(target.opticCode, isSelected: prismTarget == target) {
                                prismTarget = target
                                triggerBeamSweep()
                            }
                        }
                    }
                }

                controlGroup(title: "算子") {
                    EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                        ForEach(OpticsPrismOp.allCases) { op in
                            opticChip(op.title, isSelected: prismOp == op) {
                                prismOp = op
                                triggerBeamSweep()
                            }
                        }
                    }
                }

            case .traversal:
                controlGroup(title: "Traversal 多焦点路径") {
                    EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                        ForEach(OpticsTraversalTarget.allCases) { target in
                            opticChip(target.opticCode, isSelected: traversalTarget == target) {
                                traversalTarget = target
                                triggerBeamSweep()
                            }
                        }
                    }
                }

                controlGroup(title: "算子") {
                    EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                        ForEach(OpticsTraversalOp.allCases) { op in
                            opticChip(op.title, isSelected: traversalOp == op) {
                                traversalOp = op
                                triggerBeamSweep()
                            }
                        }
                    }
                }

                if traversalOp == .over {
                    controlGroup(title: "批量变换") {
                        EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                            ForEach(OpticsIntTransform.allCases) { fn in
                                opticChip(fn.haskellCode, isSelected: traversalTransform == fn) {
                                    traversalTransform = fn
                                    triggerBeamSweep()
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func controlGroup<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
                .foregroundStyle(palette.secondaryInk)
            content()
        }
    }

    private func opticChip(_ label: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            StudioHaptics.selection()
            EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                action()
            }
        } label: {
            Text(label)
                .font(EditorialFonts.scaledCode(12, weight: isSelected ? .bold : .medium, scale: fontScale))
                .foregroundStyle(isSelected ? palette.tintedSelectionInk : palette.ink)
                .padding(.horizontal, 11)
                .frame(minHeight: EditorialMetrics.minTapTarget)
                .background(
                    RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                        .fill(isSelected ? palette.tintedSelectionFill : palette.elevatedSurface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                        .strokeBorder(
                            isSelected ? palette.tintedSelectionBorder : palette.hairline,
                            lineWidth: isSelected ? 1.0 : 0.75
                        )
                )
        }
        .buttonStyle(StudioTactileButtonStyle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: Right Column Bottom — Live Control.Lens Formula + Immutable Diff

    private func haskellReadoutAndDiffSection(eval: OpticsEvaluationResult) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Control.Lens 表达式")
                .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
                .foregroundStyle(palette.secondaryInk)

            VStack(alignment: .leading, spacing: 8) {
                Text(HaskellSyntaxHighlighter.highlight(eval.haskellExpression))
                    .font(EditorialFonts.scaledCode(13, weight: .medium, scale: fontScale))
                    .fixedSize(horizontal: false, vertical: true)

                HairlineDivider()

                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(eval.beforeDisplay)
                        .font(EditorialFonts.scaledCode(12.5, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                        .lineLimit(1)

                    Image(systemName: "arrow.right")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(eval.isSafeNoOp ? palette.mutedInk : palette.accent)

                    Text(eval.afterDisplay)
                        .font(EditorialFonts.scaledCode(12.5, weight: .bold, scale: fontScale))
                        .foregroundStyle(eval.isSafeNoOp ? palette.mutedInk : (eval.didMutate ? palette.verified : palette.accent))
                        .lineLimit(1)
                }
                .minimumScaleFactor(0.82)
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

    private func triggerBeamSweep() {
        guard !reduceMotion else {
            beamProgress = 1.0
            return
        }
        let next = floor(beamProgress) + 1.0
        withAnimation(.easeOut(duration: 0.42)) {
            beamProgress = next
        }
    }
}

/// One-shot Animatable GPU focus beam canvas linking `User` spine down into the focused field (zero idle timers).
private struct OpticsFocusBeamCanvas: View, Animatable {
    var progress: CGFloat
    let branchIndex: Int
    let isNoOp: Bool
    let accentColor: Color
    let hairlineColor: Color

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        Canvas { context, size in
            guard size.width > 40, size.height > 8 else { return }
            let startX = size.width * 0.16
            let anchors: [CGFloat] = [0.22, 0.36, 0.50, 0.68, 0.84]
            let clampedIdx = min(max(branchIndex, 0), anchors.count - 1)
            let endX = size.width * anchors[clampedIdx]

            // Quiet architectural rail across all 5 field ports
            var rail = Path()
            rail.move(to: CGPoint(x: startX, y: 2))
            rail.addLine(to: CGPoint(x: startX, y: size.height * 0.5))
            rail.addLine(to: CGPoint(x: size.width * 0.84, y: size.height * 0.5))
            context.stroke(rail, with: .color(hairlineColor), style: StrokeStyle(lineWidth: 1.0, lineCap: .round))

            // Illuminated GPU focal beam to active branch
            var beam = Path()
            beam.move(to: CGPoint(x: startX, y: 2))
            beam.addLine(to: CGPoint(x: startX, y: size.height * 0.5))
            beam.addLine(to: CGPoint(x: endX, y: size.height * 0.5))
            beam.addLine(to: CGPoint(x: endX, y: size.height - 2))

            let rawFrac = progress - floor(progress)
            let trimEnd: CGFloat = (rawFrac > 0.005 && rawFrac < 0.995) ? rawFrac : 1.0
            let trimmed = beam.trimmedPath(from: 0, to: trimEnd)

            context.stroke(
                trimmed,
                with: .color(isNoOp ? hairlineColor : accentColor),
                style: StrokeStyle(
                    lineWidth: isNoOp ? 1.5 : 2.1,
                    lineCap: .round,
                    lineJoin: .round,
                    dash: isNoOp ? [4, 4] : []
                )
            )

            // Crisp focal endpoint jewel
            if trimEnd >= 0.92 {
                let dotR: CGFloat = 3.2
                let rect = CGRect(x: endX - dotR, y: size.height - 2 - dotR, width: dotR * 2, height: dotR * 2)
                context.fill(Path(ellipseIn: rect), with: .color(isNoOp ? hairlineColor : accentColor))
            }
        }
    }
}

// MARK: - Isolated Active-Mode Audio Guard (Zero Playground Body Re-Evaluation on Tab Switch)

/// Stops `AVAudioEngine` playback immediately when switching away from `.reduction`
/// without forcing `StrudelRhythmLabView.body` or `StrudelSongStudioView.body` to observe `store.activeMode`.
private struct ReductionActiveModeAudioGuard: View {
    @Environment(AppStateStore.self) private var store
    let onDeactivate: () -> Void

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onChange(of: store.activeMode) { _, newMode in
                if newMode != .reduction {
                    onDeactivate()
                }
            }
    }
}
