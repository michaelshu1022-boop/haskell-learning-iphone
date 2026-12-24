import Foundation
import SwiftUI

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
                ensoNodeHeaderRow(
                    index: index,
                    title: title,
                    isSkipped: isSkipped,
                    isFault: isFault,
                    isSuccess: isSuccess,
                    statusPillText: statusPillText
                )

                content()
                    .opacity(isSkipped ? 0.42 : 1.0)

                if !isCompactSingleColumn {
                    Spacer(minLength: 0)
                }
            }
            .padding(isCompactSingleColumn ? 14 : 13)
            .frame(maxWidth: .infinity, maxHeight: isCompactSingleColumn ? nil : .infinity, alignment: .topLeading)
            .background {
                ensoNodeCardBackground(cardFill: cardFill, isFault: isFault, isSuccess: isSuccess)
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

            ensoLivePreviewPill(preview: preview, previewTone: previewTone)
        }
    }

    private func ensoNodeHeaderRow(
        index: String,
        title: String,
        isSkipped: Bool,
        isFault: Bool,
        isSuccess: Bool,
        statusPillText: String?
    ) -> some View {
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
    }

    @ViewBuilder
    private func ensoNodeCardBackground(
        cardFill: Color,
        isFault: Bool,
        isSuccess: Bool
    ) -> some View {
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

    /// Signature Enso Live Data Preview Pill directly beneath every node.
    private func ensoLivePreviewPill(
        preview: String,
        previewTone: EditorialBadgeTone
    ) -> some View {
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
                drawFourColumnWires(
                    in: &context,
                    width: size.width,
                    portYOffset: portYOffset,
                    wire1Pulse: wire1Pulse,
                    wire2Pulse: wire2Pulse,
                    wire3Pulse: wire3Pulse
                )
            } else {
                drawTwoByTwoWires(
                    in: &context,
                    width: size.width,
                    portYOffset: portYOffset,
                    wire1Pulse: wire1Pulse,
                    wire2Pulse: wire2Pulse,
                    wire3Pulse: wire3Pulse
                )
            }
        }
    }

    private func drawFourColumnWires(
        in context: inout GraphicsContext,
        width: CGFloat,
        portYOffset: CGFloat,
        wire1Pulse: CGFloat?,
        wire2Pulse: CGFloat?,
        wire3Pulse: CGFloat?
    ) {
        let nodeWidth = max(100, (width - nodeGap * 3) / 4.0)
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
    }

    private func drawTwoByTwoWires(
        in context: inout GraphicsContext,
        width: CGFloat,
        portYOffset: CGFloat,
        wire1Pulse: CGFloat?,
        wire2Pulse: CGFloat?,
        wire3Pulse: CGFloat?
    ) {
        let nodeWidth = max(120, (width - nodeGap) / 2.0)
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
            drawSignalPulse(
                in: &context,
                t: t,
                p0: p0,
                c1: c1,
                c2: c2,
                p3: p3,
                beadColor: beadColor
            )
        }
    }

    private func drawSignalPulse(
        in context: inout GraphicsContext,
        t: CGFloat,
        p0: CGPoint,
        c1: CGPoint,
        c2: CGPoint,
        p3: CGPoint,
        beadColor: Color
    ) {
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

