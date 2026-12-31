import Foundation
import SwiftUI

// MARK: - Playground Viewport Width Environment

struct StudioPlaygroundWidthKey: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}

extension EnvironmentValues {
    var studioPlaygroundWidth: CGFloat {
        get { self[StudioPlaygroundWidthKey.self] }
        set { self[StudioPlaygroundWidthKey.self] = newValue }
    }
}

// MARK: - Interactive Playgrounds Entry & Sidebar Components

/// Workspace hosting the 5 tactile FP Instruments (Cube Composer, Enso Dataflow, Optics/Lens, Strudel Rhythm, Song Studio).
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

    private func companionLabIntro(for kind: InteractivePlaygroundKind) -> String {
        switch kind {
        case .cubeComposer: return "像搭积木一样把 map / filter / fold 拼成流水线，亲眼看数据一步步变身！"
        case .ensoDataflow: return "把值丢进 Maybe / Either 管道里跑一圈，看它出错时怎么优雅短路、不炸程序。"
        case .opticsLens: return "不用把深层嵌套对象全拆散重组，用 Lens 精准对焦改你想改的那一小格！"
        case .strudelRhythm: return "用纯函数变换敲出 16 拍循环鼓点圆环——原来写 Haskell 也能搓碟打节奏！"
        case .songStudio: return "多轨纯函数编曲台：叠上鼓点、贝斯与和弦，自由拼出属于你的 4 小节曲子！"
        }
    }

    private var playgroundMasthead: some View {
        let kind = store.selectedPlayground
        let isCompactHorizontal = horizontalSizeClass == .compact
        let intro = companionLabIntro(for: kind)

        return HStack(alignment: .center, spacing: 12) {
            HStack(alignment: isCompactHorizontal ? .center : .top, spacing: 10) {
                DuolingoTactileIconView(
                    kind: .workshop,
                    isActive: true,
                    isDark: palette.isDark,
                    size: isCompactHorizontal ? 28 : 32
                )

                VStack(alignment: .leading, spacing: 3) {
                    Text(kind.title)
                        .font(EditorialFonts.scaledHeading(fontScale, design: .serif))
                        .foregroundStyle(palette.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.86)

                    if !isCompactHorizontal {
                        Text(intro)
                            .font(EditorialFonts.scaledCaption(fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .combine)
            .accessibilityHint(intro)

            Button {
                StudioHaptics.tap()
                store.jumpToChapter(kind.relatedChapterId)
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "book.closed")
                        .font(.caption.weight(.semibold))
                    Text("Ch.\(String(format: "%02d", kind.relatedChapterId))")
                        .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale).monospacedDigit())
                        .lineLimit(1)
                }
                .frame(minHeight: EditorialMetrics.minTapTarget - 14)
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: true))
            .fixedSize()
            .accessibilityLabel("前往关联章节第 \(kind.relatedChapterId) 章精读")
        }
    }
}

/// Reusable sidebar rows for the Interactive FP Instruments, ready to embed inside `ReductionSidebarView`.
public struct InteractivePlaygroundSidebarRows: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    public init() {}

    public var body: some View {
        ForEach(InteractivePlaygroundKind.allCases) { kind in
            let isSelected = store.selectedPlayground == kind
            StudioSidebarRow(
                title: kind.title,
                subtitle: horizontalSizeClass == .compact ? nil : shortSubtitle(for: kind),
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
                leading: { StudioSidebarIndexBadge(kind.indexNumber, isSelected: isSelected) },
                trailing: { EmptyView() }
            )
        }
    }

    private func shortSubtitle(for kind: InteractivePlaygroundKind) -> String {
        switch kind {
        case .cubeComposer: return "map · filter · fold"
        case .ensoDataflow: return "Maybe · Either"
        case .opticsLens: return "Lens · Prism"
        case .strudelRhythm: return "16 拍循环节拍"
        case .songStudio: return "4 小节多轨编曲"
        }
    }
}

// MARK: - Shared Hardware-Grade Tactile Ruler Scrubber

struct StudioPrecisionScrubber: View {
    private enum ScrubDragIntent { case undecided, horizontal, vertical }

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

    init(
        label: String,
        valueText: String,
        value: Binding<Int>,
        range: ClosedRange<Int>,
        accentColor: Color,
        isDisabled: Bool = false,
        accessibilityLabel: String,
        onValueStep: ((Int) -> Void)? = nil
    ) {
        self.label = label
        self.valueText = valueText
        self._value = value
        self.range = range
        self.accentColor = accentColor
        self.isDisabled = isDisabled
        self.accessibilityLabel = accessibilityLabel
        self.onValueStep = onValueStep
    }

    private var span: Int { max(1, range.upperBound - range.lowerBound) }

    private var normalizedFraction: CGFloat {
        CGFloat(min(max(value, range.lowerBound), range.upperBound) - range.lowerBound) / CGFloat(span)
    }

    private func stepForLocationX(_ x: CGFloat, containerWidth: CGFloat) -> Int {
        let trackWidth = max(1, containerWidth - 22)
        let ratio = min(max(x - 11, 0), trackWidth) / trackWidth
        let rawStep = range.lowerBound + Int((Double(ratio) * Double(span)).rounded())
        return min(max(rawStep, range.lowerBound), range.upperBound)
    }

    private func commitStep(_ next: Int) {
        guard next != value else { return }
        value = next
        if !reduceMotion { detentBounceCount &+= 1 }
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
            scrubberHeaderRow(isReduceMotionEnabled: isReduceMotionEnabled)

            ZStack(alignment: .leading) {
                rulerTrackCanvas(thumbHalfWidth: thumbHalfWidth)
                thumbPillView(thumbX: thumbX, centerY: centerY)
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

    private func scrubberHeaderRow(isReduceMotionEnabled: Bool) -> some View {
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
    }

    /// Precision hairline ruler ticks + sculpted rail + active fill bar.
    private func rulerTrackCanvas(thumbHalfWidth: CGFloat) -> some View {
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
                let tickColor: Color = isSelectedTick ? accentColor.opacity(0.85)
                    : isZeroDatum ? palette.ink.opacity(isDisabled ? 0.25 : 0.65)
                    : isCovered ? accentColor.opacity(isMajor ? 0.55 : 0.30)
                    : (isMajor ? palette.structuralRule.opacity(0.65) : palette.hairline.opacity(0.85))

                context.stroke(
                    tick,
                    with: .color(tickColor),
                    style: StrokeStyle(lineWidth: isSelectedTick ? 1.4 : (isZeroDatum ? 1.25 : (isMajor ? 1.0 : 0.65)), lineCap: .round)
                )

                if isZeroDatum {
                    let dotRect = CGRect(x: x - 1.6, y: midY + tickHalfH + 2.5, width: 3.2, height: 3.2)
                    context.fill(Path(ellipseIn: dotRect), with: .color(palette.mutedInk.opacity(0.75)))
                }
            }

            let railH: CGFloat = 4.0
            let railRect = CGRect(x: localTrackLeft, y: midY - railH * 0.5, width: localTrackWidth, height: railH)
            context.fill(Path(roundedRect: railRect, cornerRadius: railH * 0.5), with: .color(palette.linen))

            let activeW = max(railH, normalizedFraction * localTrackWidth)
            let activeRect = CGRect(x: localTrackLeft, y: midY - railH * 0.5, width: activeW, height: railH)
            context.fill(Path(roundedRect: activeRect, cornerRadius: railH * 0.5), with: .color(isDisabled ? palette.mutedInk.opacity(0.35) : accentColor))
        }
        .allowsHitTesting(false)
    }

    /// Sculpted hardware pill thumb (expands with spring on drag; flat machined bevel, zero heavy shadow).
    private func thumbPillView(thumbX: CGFloat, centerY: CGFloat) -> some View {
        let thumbW: CGFloat = isDragging ? 22 : 18
        let thumbH: CGFloat = isDragging ? 28 : 24
        return ZStack {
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
}


// MARK: - Isolated Active-Mode Audio Guard (Zero Playground Body Re-Evaluation on Tab Switch)

/// Stops `AVAudioEngine` playback immediately when switching away from `.reduction`
/// without forcing `StrudelRhythmLabView.body` or `StrudelSongStudioView.body` to observe `store.activeMode`.
struct ReductionActiveModeAudioGuard: View {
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
