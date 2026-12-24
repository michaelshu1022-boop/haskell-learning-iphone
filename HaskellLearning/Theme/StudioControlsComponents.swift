import SwiftUI
import UIKit

// MARK: - Native-Grade Pure-GPU Gliding Segmented Control (Converged to StudioLiquidSegmentedControl)

/// Layout style for `StudioSlidingSegmentedControl` and `StudioLiquidSegmentedControl`.
public enum StudioSegmentedControlStyle: Sendable, Equatable {
    /// Stretches segments evenly across available width (ideal for sidebars & stacked mode bars).
    case fullWidth
    /// Intrinsic-width compact pill capsule (ideal for inline headers & toolbars).
    case compact
}

/// Crisp Apple-studio sliding segmented control converged onto `StudioLiquidSegmentedControl`'s
/// pure-GPU liquid-stretch thumb, track, specular rim, typography, and interactive scrub physics
/// (zero `matchedGeometryEffect`, 100% backwards-compatible public API).
public struct StudioSlidingSegmentedControl<Option: Hashable & Identifiable>: View {
    public let options: [Option]
    @Binding public var selection: Option
    public var style: StudioSegmentedControlStyle
    public var accessibilityTitle: String?
    private let titleProvider: (Option) -> String
    private let systemImageProvider: ((Option) -> String?)?
    private let badgeProvider: ((Option) -> String?)?

    public init(
        options: [Option],
        selection: Binding<Option>,
        style: StudioSegmentedControlStyle = .fullWidth,
        accessibilityTitle: String? = nil,
        title: @escaping (Option) -> String,
        systemImage: ((Option) -> String?)? = nil,
        badge: ((Option) -> String?)? = nil
    ) {
        self.options = options
        self._selection = selection
        self.style = style
        self.accessibilityTitle = accessibilityTitle
        self.titleProvider = title
        self.systemImageProvider = systemImage
        self.badgeProvider = badge
    }

    public var body: some View {
        StudioLiquidSegmentedControl(
            options: options,
            selection: selection,
            style: style,
            accessibilityTitle: accessibilityTitle,
            title: titleProvider,
            systemImage: systemImageProvider,
            badge: badgeProvider
        ) { next in
            selection = next
        }
    }
}

private struct OptionalAccessibilityLabelModifier: ViewModifier {
    let label: String?

    func body(content: Content) -> some View {
        if let label, !label.isEmpty {
            content.accessibilityLabel(label)
        } else {
            content
        }
    }
}

// MARK: - 120fps Pure-GPU Liquid Sub-Tab Controls (Zero matchedGeometryEffect)

private struct StudioLiquidSegmentRectSnapshot: Equatable {
    let minX: CGFloat
    let width: CGFloat
}

/// Pure-GPU `Animatable` liquid-stretch sliding capsule thumb for `StudioLiquidSegmentedControl`.
/// Physically elongates along velocity (`scaleX` up to `1.14`, `scaleY` down to `0.94`) during
/// both tap-flight glides and interactive finger drag-scrubbing, settling crisply back to `1.0`.
private struct StudioLiquidSegmentedThumb: View, Animatable {
    var centerX: CGFloat
    var width: CGFloat
    var stretchFactor: CGFloat

    let height: CGFloat
    let travelFromX: CGFloat
    let travelToX: CGFloat
    let fillColor: Color
    let borderColor: Color
    let isDark: Bool
    let isHighContrast: Bool
    let reduceMotion: Bool

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, CGFloat> {
        get {
            AnimatablePair(AnimatablePair(centerX, width), stretchFactor)
        }
        set {
            centerX = newValue.first.first
            width = newValue.first.second
            stretchFactor = newValue.second
        }
    }

    private var effectiveStretch: CGFloat {
        guard !reduceMotion else { return 0 }
        let travelSpan = abs(travelToX - travelFromX)
        let glideStretch: CGFloat
        if travelSpan > 2.0 {
            let rawProgress = (centerX - travelFromX) / (travelToX - travelFromX)
            let clamped = min(max(rawProgress, 0.0), 1.0)
            let bell = CGFloat(sin(Double.pi * Double(clamped)))
            let distanceWeight = min(max(travelSpan / 130.0, 0.54), 1.0)
            glideStretch = bell * distanceWeight
        } else {
            glideStretch = 0
        }
        return min(max(glideStretch, stretchFactor), 1.0)
    }

    var body: some View {
        let stretch = effectiveStretch
        let scaleX = 1.0 + 0.14 * stretch
        let scaleY = 1.0 - 0.06 * stretch
        let safeWidth = max(width, 28)

        Capsule(style: .continuous)
            .fill(fillColor)
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: isHighContrast
                                ? [borderColor, borderColor]
                                : [
                                    isDark ? Color.white.opacity(0.16) : Color.white.opacity(0.85),
                                    borderColor,
                                    borderColor.opacity(0.75)
                                ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: isHighContrast ? 1.0 : 0.6
                    )
            )
            .shadow(
                color: Color.black.opacity(isDark ? 0.30 : 0.08),
                radius: 3.5,
                x: 0,
                y: 1.0
            )
            .frame(width: safeWidth, height: height)
            .scaleEffect(x: scaleX, y: scaleY, anchor: .center)
            .offset(x: centerX - safeWidth * 0.5)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// 120fps pure-GPU liquid-stretch segmented sub-tab control matching `StudioModeSwitcherCapsule`.
/// Supports instant tap-flight glide AND 1:1 interactive finger drag-scrubbing with rubber-band
/// edge resistance, boundary haptic ticks (`UISelectionFeedbackGenerator`), and decoupled
/// non-animated downstream `onSelect` dispatch so heavy `List`/detail mutations never hitch the pill.
public struct StudioLiquidSegmentedControl<Option: Hashable & Identifiable>: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let options: [Option]
    public let selection: Option
    public let style: StudioSegmentedControlStyle
    public let accessibilityTitle: String?
    private let titleProvider: (Option) -> String
    private let systemImageProvider: ((Option) -> String?)?
    private let badgeProvider: ((Option) -> String?)?
    private let accessibilityIdProvider: ((Option) -> String)?
    private let onSelect: (Option) -> Void

    private static var trackPadding: CGFloat { 3 }
    private static var segmentSpacing: CGFloat { 2 }
    private var pillHeight: CGFloat { style == .fullWidth ? 34 : 30 }
    private var segmentHorizontalPadding: CGFloat { style == .fullWidth ? 10 : 12 }
    private var segmentFontBaseSize: CGFloat { style == .fullWidth ? 13 : 12.5 }
    private static var liquidSpring: Animation { .interactiveSpring(response: 0.30, dampingFraction: 0.80) }
    private static var scrubSpring: Animation { .interactiveSpring(response: 0.12, dampingFraction: 0.85) }

    private struct ThumbAnimKey: Equatable {
        let selectionId: Option.ID
        let isScrubbing: Bool
        let dragCenterX: CGFloat
        let dragWidth: CGFloat
        let dragStretch: CGFloat
    }

    @State private var visualSelection: Option
    @State private var trackSpaceId: UUID = UUID()
    @State private var segmentRects: [Option.ID: CGRect] = [:]
    @State private var measuredTrackWidth: CGFloat = 0

    // Interactive drag-scrub & tap-flight physics state
    @State private var isScrubbing: Bool = false
    @State private var scrubbingOption: Option? = nil
    @State private var pressedOption: Option? = nil
    @State private var dragStartLocation: CGPoint? = nil
    @State private var dragCancelledByVerticalScroll: Bool = false
    @State private var dragCenterX: CGFloat = 0
    @State private var dragWidth: CGFloat = 64
    @State private var dragStretch: CGFloat = 0
    @State private var lastDragSampleX: CGFloat = 0
    @State private var lastDragSampleTime: TimeInterval = 0
    @State private var travelFromX: CGFloat = 0
    @State private var travelToX: CGFloat = 0

    public init(
        options: [Option],
        selection: Option,
        title: @escaping (Option) -> String,
        accessibilityId: ((Option) -> String)? = nil,
        onSelect: @escaping (Option) -> Void
    ) {
        self.options = options
        self.selection = selection
        self.style = .fullWidth
        self.accessibilityTitle = nil
        self.titleProvider = title
        self.systemImageProvider = nil
        self.badgeProvider = nil
        self.accessibilityIdProvider = accessibilityId
        self.onSelect = onSelect
        self._visualSelection = State(initialValue: selection)
    }

    public init(
        options: [Option],
        selection: Option,
        style: StudioSegmentedControlStyle = .fullWidth,
        accessibilityTitle: String? = nil,
        title: @escaping (Option) -> String,
        systemImage: ((Option) -> String?)? = nil,
        badge: ((Option) -> String?)? = nil,
        accessibilityId: ((Option) -> String)? = nil,
        onSelect: @escaping (Option) -> Void
    ) {
        self.options = options
        self.selection = selection
        self.style = style
        self.accessibilityTitle = accessibilityTitle
        self.titleProvider = title
        self.systemImageProvider = systemImage
        self.badgeProvider = badge
        self.accessibilityIdProvider = accessibilityId
        self.onSelect = onSelect
        self._visualSelection = State(initialValue: selection)
    }

    private var highlightedOption: Option {
        isScrubbing ? (scrubbingOption ?? visualSelection) : visualSelection
    }

    private var trackFill: Color {
        palette.segmentedTrack
    }

    private var thumbFill: Color {
        palette.segmentedThumb
    }

    private var thumbBorder: Color {
        palette.segmentedThumbBorder
    }

    public var body: some View {
        let thumbAnimKey = ThumbAnimKey(
            selectionId: visualSelection.id,
            isScrubbing: isScrubbing,
            dragCenterX: dragCenterX,
            dragWidth: dragWidth,
            dragStretch: dragStretch
        )

        HStack(spacing: Self.segmentSpacing) {
            ForEach(options) { option in
                segmentLabel(for: option)
            }
        }
        .padding(Self.trackPadding)
        .coordinateSpace(name: trackSpaceId)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { newWidth in
            updateTrackWidthIfNeeded(newWidth)
        }
        .background(alignment: .leading) {
            liquidThumbBackground(thumbAnimKey: thumbAnimKey)
        }
        .background(
            Capsule(style: .continuous)
                .fill(trackFill)
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(
                    palette.isHighContrast ? palette.structuralRule : palette.hairline,
                    lineWidth: palette.isHighContrast ? 1.0 : 0.5
                )
                .allowsHitTesting(false)
        )
        .frame(maxWidth: style == .fullWidth ? .infinity : nil, minHeight: EditorialMetrics.minTapTarget)
        .fixedSize(horizontal: style == .compact, vertical: false)
        .contentShape(Capsule(style: .continuous))
        .gesture(liquidScrubGesture)
        .accessibilityElement(children: .contain)
        .modifier(OptionalAccessibilityLabelModifier(label: accessibilityTitle))
        .onAppear {
            if visualSelection != selection {
                var instant = Transaction()
                instant.disablesAnimations = true
                withTransaction(instant) {
                    visualSelection = selection
                }
            }
        }
        .onChange(of: selection) { _, newSelection in
            syncSelectionChange(to: newSelection)
        }
        .onDisappear {
            resetScrubInteractionState()
        }
    }

    private func liquidThumbBackground(thumbAnimKey: ThumbAnimKey) -> some View {
        GeometryReader { proxy in
            let trackWidth = proxy.size.width
            let restingRect = resolvedRect(for: visualSelection, trackWidth: trackWidth)
            let thumbCenterX = isScrubbing ? dragCenterX : restingRect.midX
            let thumbWidth = isScrubbing ? dragWidth : restingRect.width
            let thumbStretch = isScrubbing ? dragStretch : 0

            if !options.isEmpty && thumbWidth > 1 {
                StudioLiquidSegmentedThumb(
                    centerX: thumbCenterX,
                    width: thumbWidth,
                    stretchFactor: thumbStretch,
                    height: pillHeight,
                    travelFromX: isScrubbing ? 0 : travelFromX,
                    travelToX: isScrubbing ? 0 : travelToX,
                    fillColor: thumbFill,
                    borderColor: thumbBorder,
                    isDark: palette.isDark,
                    isHighContrast: palette.isHighContrast,
                    reduceMotion: reduceMotion
                )
                .frame(maxHeight: .infinity, alignment: .center)
                .transaction(value: thumbAnimKey) { tx in
                    if reduceMotion {
                        tx.animation = nil
                    } else {
                        tx.disablesAnimations = false
                        tx.animation = isScrubbing ? Self.scrubSpring : Self.liquidSpring
                    }
                }
            }
        }
    }

    private func syncSelectionChange(to newSelection: Option) {
        guard !isScrubbing, visualSelection != newSelection else { return }
        let fromRect = resolvedRect(for: visualSelection, trackWidth: measuredTrackWidth)
        let toRect = resolvedRect(for: newSelection, trackWidth: measuredTrackWidth)
        travelFromX = fromRect.midX
        travelToX = toRect.midX
        if reduceMotion {
            visualSelection = newSelection
        } else {
            withAnimation(Self.liquidSpring) {
                visualSelection = newSelection
            }
        }
    }

    private func resetScrubInteractionState() {
        isScrubbing = false
        scrubbingOption = nil
        pressedOption = nil
        dragStartLocation = nil
        dragCancelledByVerticalScroll = false
    }

    private func segmentTitleStack(labelText: String, isHighlighted: Bool) -> some View {
        ZStack {
            // Invisible semibold reference locks horizontal width so selection swaps cause 0.0pt jitter.
            Text(labelText)
                .font(
                    EditorialFonts.scaled(
                        segmentFontBaseSize,
                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                        scale: fontScale
                    )
                )
                .lineLimit(1)
                .minimumScaleFactor(0.84)
                .opacity(0)
                .accessibilityHidden(true)

            Text(labelText)
                .font(
                    EditorialFonts.scaled(
                        segmentFontBaseSize,
                        weight: EditorialFonts.weight(
                            for: legibilityWeight,
                            regular: isHighlighted ? .semibold : .medium,
                            bold: .bold
                        ),
                        scale: fontScale
                    )
                )
                .foregroundStyle(isHighlighted ? palette.ink : palette.secondaryInk)
                .lineLimit(1)
                .minimumScaleFactor(0.84)
        }
    }

    private func segmentLabel(for option: Option) -> some View {
        let isHighlighted = highlightedOption == option
        let isPressed = !isScrubbing && pressedOption == option && !isHighlighted
        let labelText = titleProvider(option)
        let iconName = systemImageProvider?(option)
        let badgeText = badgeProvider?(option)
        let resolvedId = accessibilityIdProvider?(option)

        return HStack(spacing: 5) {
            if let iconName, !iconName.isEmpty {
                Image(systemName: iconName)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(isHighlighted ? palette.accent : palette.mutedInk)
                    .symbolEffect(.bounce.up.byLayer, value: isHighlighted)
                    .symbolEffectsRemoved(reduceMotion)
                    .accessibilityHidden(true)
            }

            segmentTitleStack(labelText: labelText, isHighlighted: isHighlighted)

            if let badgeText, !badgeText.isEmpty {
                Text(badgeText)
                    .font(EditorialFonts.monoBadge.monospacedDigit())
                    .foregroundStyle(isHighlighted ? palette.accent : palette.mutedInk)
                    .contentTransition(.numericText())
                    .animation(
                        EditorialMotion.resolve(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion),
                        value: badgeText
                    )
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: isHighlighted)
        .padding(.horizontal, segmentHorizontalPadding)
        .frame(
            maxWidth: style == .fullWidth ? .infinity : nil,
            minHeight: pillHeight
        )
        .scaleEffect(reduceMotion ? 1.0 : (isPressed ? 0.97 : 1.0))
        .animation(
            EditorialMotion.resolve(EditorialMotion.tactilePress, reduceMotion: reduceMotion),
            value: isPressed
        )
        .onGeometryChange(for: StudioLiquidSegmentRectSnapshot.self) { proxy in
            let frame = proxy.frame(in: .named(trackSpaceId))
            return StudioLiquidSegmentRectSnapshot(minX: frame.minX, width: frame.width)
        } action: { snapshot in
            updateMeasuredRectIfNeeded(id: option.id, snapshot: snapshot)
        }
        .contentShape(Capsule(style: .continuous))
        .hoverEffect(.highlight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(badgeText.map { "\(labelText)，\($0)" } ?? labelText)
        .modifier(OptionalAccessibilityIdentifierModifier(identifier: resolvedId))
        .accessibilityAddTraits(visualSelection == option ? [.isButton, .isSelected] : [.isButton])
        .accessibilityAction {
            commitSelection(option, fromScrub: false)
        }
    }

    // MARK: - Unified Tap + 1:1 Interactive Finger Drag-Scrub Gesture

    private var liquidScrubGesture: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(trackSpaceId))
            .onChanged(handleScrubChanged)
            .onEnded(handleScrubEnded)
    }

    private func handleScrubChanged(_ value: DragGesture.Value) {
        guard !options.isEmpty else { return }
        let x = value.location.x
        let now = value.time.timeIntervalSinceReferenceDate

        if dragStartLocation == nil {
            dragStartLocation = value.startLocation
            dragCancelledByVerticalScroll = false
            lastDragSampleX = x
            lastDragSampleTime = now
            pressedOption = option(atX: value.startLocation.x)
        }

        guard !dragCancelledByVerticalScroll else { return }

        let startLocation = dragStartLocation ?? value.startLocation
        let dx = abs(x - startLocation.x)
        let dy = abs(value.location.y - startLocation.y)

        if !isScrubbing && dy > 16.0 && dy > dx * 1.35 {
            dragCancelledByVerticalScroll = true
            pressedOption = nil
            return
        }

        let startOption = option(atX: startLocation.x)
        let currentOption = option(atX: x)

        if !isScrubbing && (dx > 6.5 || currentOption != startOption) {
            let initialRect = resolvedRect(for: visualSelection, trackWidth: measuredTrackWidth)
            dragCenterX = initialRect.midX
            dragWidth = initialRect.width
            scrubbingOption = visualSelection
            pressedOption = nil
            isScrubbing = true
        }

        guard isScrubbing else { return }

        let dt = max(now - lastDragSampleTime, 1.0 / 240.0)
        let instantSpeed = abs(x - lastDragSampleX) / CGFloat(dt)
        lastDragSampleX = x
        lastDragSampleTime = now

        let clamped = clampedThumbPosition(forFingerX: x)
        let velocityStretch = min(instantSpeed / 780.0, 1.0)
        let edgeStretch = clamped.overshootRatio * 0.65
        let nextStretch = reduceMotion ? 0 : min(max(0.24, max(velocityStretch, edgeStretch)), 1.0)

        if currentOption != scrubbingOption {
            scrubbingOption = currentOption
            StudioHaptics.selection()
        }

        if reduceMotion {
            dragCenterX = clamped.centerX
            dragWidth = interpolatedWidth(atX: clamped.centerX)
            dragStretch = 0
        } else {
            withAnimation(Self.scrubSpring) {
                dragCenterX = clamped.centerX
                dragWidth = interpolatedWidth(atX: clamped.centerX)
                dragStretch = nextStretch
            }
        }
    }

    private func handleScrubEnded(_ value: DragGesture.Value) {
        let wasScrubbing = isScrubbing
        let wasCancelled = dragCancelledByVerticalScroll
        let finalOption = wasScrubbing
            ? (scrubbingOption ?? option(atX: value.location.x))
            : option(atX: value.location.x)

        dragStartLocation = nil
        dragCancelledByVerticalScroll = false
        pressedOption = nil
        scrubbingOption = nil

        guard !wasCancelled, !options.isEmpty else { return }
        commitSelection(finalOption, fromScrub: wasScrubbing)
    }

    private func commitSelection(_ targetOption: Option, fromScrub: Bool) {
        let targetRect = resolvedRect(for: targetOption, trackWidth: measuredTrackWidth)

        if fromScrub {
            travelFromX = dragCenterX
            travelToX = targetRect.midX

            if reduceMotion {
                isScrubbing = false
                dragStretch = 0
                visualSelection = targetOption
            } else {
                withAnimation(Self.liquidSpring) {
                    isScrubbing = false
                    dragStretch = 0
                    visualSelection = targetOption
                }
            }
            dispatchSelectIfNeeded(targetOption)
            return
        }

        if visualSelection != targetOption {
            StudioHaptics.selection()
            let fromRect = resolvedRect(for: visualSelection, trackWidth: measuredTrackWidth)
            travelFromX = fromRect.midX
            travelToX = targetRect.midX

            if reduceMotion {
                visualSelection = targetOption
            } else {
                withAnimation(Self.liquidSpring) {
                    visualSelection = targetOption
                }
            }
        }
        dispatchSelectIfNeeded(targetOption)
    }

    private func dispatchSelectIfNeeded(_ targetOption: Option) {
        guard selection != targetOption else { return }
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            onSelect(targetOption)
        }
    }

    // MARK: - Geometry & Rubber-Band Helpers

    private func fallbackRect(for option: Option, trackWidth: CGFloat) -> CGRect {
        let count = max(options.count, 1)
        let effectiveTrack = max(trackWidth, CGFloat(count) * 56.0)
        let usableWidth = max(
            effectiveTrack - Self.trackPadding * 2 - Self.segmentSpacing * CGFloat(count - 1),
            1
        )
        let segmentWidth = usableWidth / CGFloat(count)
        let idx = options.firstIndex(of: option) ?? 0
        let minX = Self.trackPadding + CGFloat(idx) * (segmentWidth + Self.segmentSpacing)
        return CGRect(x: minX, y: 0, width: segmentWidth, height: pillHeight)
    }

    private func resolvedRect(for option: Option, trackWidth: CGFloat) -> CGRect {
        if let measured = segmentRects[option.id], measured.width > 1 {
            return measured
        }
        return fallbackRect(for: option, trackWidth: trackWidth)
    }

    private func updateTrackWidthIfNeeded(_ width: CGFloat) {
        guard width >= 1, !isScrubbing else { return }
        guard abs(measuredTrackWidth - width) >= 0.5 else { return }
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            measuredTrackWidth = width
        }
    }

    private func updateMeasuredRectIfNeeded(id: Option.ID, snapshot: StudioLiquidSegmentRectSnapshot) {
        guard !isScrubbing, snapshot.width >= 1 else { return }
        let measured = CGRect(x: snapshot.minX, y: 0, width: snapshot.width, height: pillHeight)
        if let existing = segmentRects[id],
           abs(existing.minX - measured.minX) < 0.5 && abs(existing.width - measured.width) < 0.5 {
            return
        }
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            segmentRects[id] = measured
        }
    }

    private func option(atX x: CGFloat) -> Option {
        guard let first = options.first, let last = options.last else { return visualSelection }
        if x <= resolvedRect(for: first, trackWidth: measuredTrackWidth).maxX { return first }
        if x >= resolvedRect(for: last, trackWidth: measuredTrackWidth).minX { return last }

        var nearest = visualSelection
        var bestDistance = CGFloat.greatestFiniteMagnitude
        for candidate in options {
            let rect = resolvedRect(for: candidate, trackWidth: measuredTrackWidth)
            if x >= rect.minX && x <= rect.maxX {
                return candidate
            }
            let distance = abs(x - rect.midX)
            if distance < bestDistance {
                bestDistance = distance
                nearest = candidate
            }
        }
        return nearest
    }

    private func clampedThumbPosition(forFingerX x: CGFloat) -> (centerX: CGFloat, overshootRatio: CGFloat) {
        guard let first = options.first, let last = options.last else {
            return (x, 0)
        }
        let minCenter = resolvedRect(for: first, trackWidth: measuredTrackWidth).midX
        let maxCenter = resolvedRect(for: last, trackWidth: measuredTrackWidth).midX
        let maxRubber: CGFloat = 8.0

        if x < minCenter {
            let excess = minCenter - x
            let damped = maxRubber * (1.0 - exp(-excess / 26.0))
            return (minCenter - damped, min(damped / maxRubber, 1.0))
        } else if x > maxCenter {
            let excess = x - maxCenter
            let damped = maxRubber * (1.0 - exp(-excess / 26.0))
            return (maxCenter + damped, min(damped / maxRubber, 1.0))
        }
        return (x, 0)
    }

    private func interpolatedWidth(atX x: CGFloat) -> CGFloat {
        guard let first = options.first else { return 64 }
        var prevRect = resolvedRect(for: first, trackWidth: measuredTrackWidth)
        if x <= prevRect.midX { return prevRect.width }

        for idx in 1..<options.count {
            let nextRect = resolvedRect(for: options[idx], trackWidth: measuredTrackWidth)
            if x <= nextRect.midX {
                let span = max(nextRect.midX - prevRect.midX, 1.0)
                let t = (x - prevRect.midX) / span
                return prevRect.width + (nextRect.width - prevRect.width) * t
            }
            prevRect = nextRect
        }
        return prevRect.width
    }
}

/// Pure-GPU `Animatable` sliding capsule pill behind horizontal filter chips (`AnimatablePair<CGFloat, CGFloat>`
/// for `minX` & `width`) with subtle organic velocity stretch along its spring glide arc.
private struct StudioLiquidChipThumb: View, Animatable {
    var minX: CGFloat
    var width: CGFloat

    let height: CGFloat
    let travelFromMinX: CGFloat
    let travelToMinX: CGFloat
    let accentColor: Color
    let isDark: Bool
    let reduceMotion: Bool

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(minX, width) }
        set {
            minX = newValue.first
            width = newValue.second
        }
    }

    private var effectiveStretch: CGFloat {
        guard !reduceMotion else { return 0 }
        let travelSpan = abs(travelToMinX - travelFromMinX)
        guard travelSpan > 2.0 else { return 0 }
        let rawProgress = (minX - travelFromMinX) / (travelToMinX - travelFromMinX)
        let clamped = min(max(rawProgress, 0.0), 1.0)
        let bell = CGFloat(sin(Double.pi * Double(clamped)))
        let distanceWeight = min(max(travelSpan / 130.0, 0.48), 1.0)
        return bell * distanceWeight
    }

    var body: some View {
        let stretch = effectiveStretch
        let scaleX = 1.0 + 0.13 * stretch
        let scaleY = 1.0 - 0.06 * stretch
        let safeWidth = max(width, 24)

        Capsule(style: .continuous)
            .fill(
                LinearGradient(
                    colors: [
                        accentColor.opacity(isDark ? 1.0 : 0.96),
                        accentColor
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(isDark ? 0.30 : 0.40),
                                Color.white.opacity(0.05),
                                Color.clear
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.7
                    )
            )
            .shadow(
                color: Color.black.opacity(isDark ? 0.26 : 0.10),
                radius: 3.5,
                x: 0,
                y: 1.0
            )
            .frame(width: safeWidth, height: height)
            .scaleEffect(x: scaleX, y: scaleY, anchor: .center)
            .offset(x: minX)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// 120fps pure-GPU liquid-glide horizontal filter chip bar (`0` `matchedGeometryEffect`, `0` `.numericText()` churn).
/// Features a 22pt trailing alpha fade mask, `28pt` compact editorial chips, optional icon & count badge,
/// lightweight `.onGeometryChange` frame tracking, `ScrollViewReader` active-chip centering, and decoupled
/// non-animated `onSelect` dispatch so filtering never stutters the gliding pill.
public struct StudioLiquidFilterChipBar<Item: Hashable & Identifiable>: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.isDirectorySearchAnimating) private var isDirectorySearchAnimating

    public let items: [Item]
    public let selection: Item.ID
    private let titleProvider: (Item) -> String
    private let badgeCountProvider: ((Item) -> Int?)?
    private let iconProvider: ((Item) -> String?)?
    private let accessibilityIdProvider: ((Item) -> String)?
    private let onSelect: (Item) -> Void

    private static var chipHeight: CGFloat { 28 }
    private static var chipSpacing: CGFloat { 6 }
    private static var chipSpring: Animation { .interactiveSpring(response: 0.28, dampingFraction: 0.82) }

    @State private var visualSelection: Item.ID
    @State private var chipSpaceId: UUID = UUID()
    @State private var chipFrames: [Item.ID: CGRect] = [:]
    @State private var travelFromMinX: CGFloat = 0
    @State private var travelToMinX: CGFloat = 0

    public init(
        items: [Item],
        selection: Item.ID,
        title: @escaping (Item) -> String,
        badgeCount: ((Item) -> Int?)? = nil,
        icon: ((Item) -> String?)? = nil,
        accessibilityId: ((Item) -> String)? = nil,
        onSelect: @escaping (Item) -> Void
    ) {
        self.items = items
        self.selection = selection
        self.titleProvider = title
        self.badgeCountProvider = badgeCount
        self.iconProvider = icon
        self.accessibilityIdProvider = accessibilityId
        self.onSelect = onSelect
        self._visualSelection = State(initialValue: selection)
    }

    private var itemIds: [Item.ID] {
        items.map(\.id)
    }

    public var body: some View {
        ScrollViewReader { scrollProxy in
            ScrollView(.horizontal, showsIndicators: false) {
                ZStack(alignment: .leading) {
                    // Layer 1: Resting chip capsules behind the gliding liquid pill so the active pill
                    // always slides cleanly OVER inactive tracks and UNDER foreground labels.
                    ForEach(items) { item in
                        if let frame = chipFrames[item.id], frame.width > 1 {
                            Capsule(style: .continuous)
                                .fill(palette.linen)
                                .overlay(
                                    Capsule(style: .continuous)
                                        .strokeBorder(
                                            palette.isHighContrast ? palette.structuralRule : palette.hairline,
                                            lineWidth: palette.isHighContrast ? 1.0 : 0.5
                                        )
                                )
                                .frame(width: frame.width, height: Self.chipHeight)
                                .offset(x: frame.minX)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }

                    // Layer 2: Single pure-GPU Animatable liquid-stretch sliding accent capsule.
                    if let activeFrame = chipFrames[visualSelection], activeFrame.width > 1 {
                        StudioLiquidChipThumb(
                            minX: activeFrame.minX,
                            width: activeFrame.width,
                            height: Self.chipHeight,
                            travelFromMinX: travelFromMinX,
                            travelToMinX: travelToMinX,
                            accentColor: palette.accent,
                            isDark: palette.isDark,
                            reduceMotion: reduceMotion
                        )
                        .transaction(value: visualSelection) { tx in
                            if reduceMotion {
                                tx.animation = nil
                            } else {
                                tx.disablesAnimations = false
                                tx.animation = Self.chipSpring
                            }
                        }
                    }

                    // Layer 3: Foreground interactive chips.
                    HStack(spacing: Self.chipSpacing) {
                        ForEach(items) { item in
                            chipButton(for: item, scrollProxy: scrollProxy)
                                .id(item.id)
                        }
                    }
                    .padding(.trailing, 24)
                }
                .padding(.vertical, 2)
                .coordinateSpace(name: chipSpaceId)
            }
            .mask(
                HStack(spacing: 0) {
                    Color.black
                    LinearGradient(
                        stops: [
                            .init(color: .black, location: 0.0),
                            .init(color: .black.opacity(0.60), location: 0.52),
                            .init(color: .clear, location: 1.0)
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(width: 24)
                }
            )
            .onAppear {
                if visualSelection != selection {
                    var instant = Transaction()
                    instant.disablesAnimations = true
                    withTransaction(instant) {
                        visualSelection = selection
                    }
                }
            }
            .onChange(of: selection) { _, newSelection in
                guard visualSelection != newSelection else { return }
                let fromX = chipFrames[visualSelection]?.minX ?? chipFrames[newSelection]?.minX ?? 0
                let toX = chipFrames[newSelection]?.minX ?? fromX
                travelFromMinX = fromX
                travelToMinX = toX
                if reduceMotion {
                    visualSelection = newSelection
                } else {
                    withAnimation(Self.chipSpring) {
                        visualSelection = newSelection
                    }
                }
                scrollToActiveChip(newSelection, proxy: scrollProxy)
            }
            .onChange(of: itemIds) { _, newIds in
                let valid = Set(newIds)
                let pruned = chipFrames.filter { valid.contains($0.key) }
                if pruned.count != chipFrames.count {
                    var instant = Transaction()
                    instant.disablesAnimations = true
                    withTransaction(instant) {
                        chipFrames = pruned
                    }
                }
            }
        }
        .allowsHitTesting(!isDirectorySearchAnimating)
    }

    private func chipButton(for item: Item, scrollProxy: ScrollViewProxy) -> some View {
        let isSelected = visualSelection == item.id
        let labelText = titleProvider(item)
        let iconName = iconProvider?(item)
        let count = badgeCountProvider?(item)
        let resolvedId = accessibilityIdProvider?(item)
        let hasMeasuredFrame = (chipFrames[item.id]?.width ?? 0) > 1

        return Button {
            guard !isDirectorySearchAnimating else { return }
            selectChip(item, scrollProxy: scrollProxy)
        } label: {
            HStack(spacing: 4) {
                if let iconName, !iconName.isEmpty {
                    Image(systemName: iconName)
                        .font(.system(size: 10.5, weight: .semibold))
                        .accessibilityHidden(true)
                }

                ZStack {
                    // Invisible semibold reference prevents horizontal width jitter when toggled.
                    Text(labelText)
                        .font(
                            EditorialFonts.scaled(
                                12,
                                weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                                scale: fontScale
                            )
                        )
                        .lineLimit(1)
                        .opacity(0)
                        .accessibilityHidden(true)

                    Text(labelText)
                        .font(
                            EditorialFonts.scaled(
                                12,
                                weight: EditorialFonts.weight(
                                    for: legibilityWeight,
                                    regular: isSelected ? .semibold : .medium,
                                    bold: .bold
                                ),
                                scale: fontScale
                            )
                        )
                        .lineLimit(1)
                }

                if let count {
                    Text("\(count)")
                        .font(EditorialFonts.scaledCode(10.5, weight: .medium, scale: fontScale).monospacedDigit())
                        .opacity(isSelected ? 0.90 : 0.72)
                }
            }
            .foregroundStyle(isSelected ? palette.accentForeground : palette.secondaryInk)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: isSelected)
            .padding(.horizontal, 10.5)
            .frame(height: Self.chipHeight)
            .background {
                // Frame-0 fallback strictly before initial `.onGeometryChange` resolves.
                if !hasMeasuredFrame {
                    Capsule(style: .continuous)
                        .fill(isSelected ? palette.accent : palette.linen)
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(
                                    isSelected
                                        ? Color.clear
                                        : (palette.isHighContrast ? palette.structuralRule : palette.hairline),
                                    lineWidth: palette.isHighContrast ? 1.0 : 0.5
                                )
                        )
                }
            }
            .onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: .named(chipSpaceId))
            } action: { newFrame in
                updateChipFrameIfNeeded(id: item.id, newFrame: newFrame)
            }
            .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.96, pressedOpacity: 0.92))
        .hoverEffect(.highlight)
        .accessibilityLabel(count.map { "\(labelText)，\($0) 项" } ?? labelText)
        .modifier(OptionalAccessibilityIdentifierModifier(identifier: resolvedId))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func selectChip(_ item: Item, scrollProxy: ScrollViewProxy) {
        if visualSelection != item.id {
            StudioHaptics.selection()
            let fromX = chipFrames[visualSelection]?.minX ?? chipFrames[item.id]?.minX ?? 0
            let toX = chipFrames[item.id]?.minX ?? fromX
            travelFromMinX = fromX
            travelToMinX = toX

            if reduceMotion {
                visualSelection = item.id
            } else {
                withAnimation(Self.chipSpring) {
                    visualSelection = item.id
                }
            }
            scrollToActiveChip(item.id, proxy: scrollProxy)
        }

        guard selection != item.id else { return }
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            onSelect(item)
        }
    }

    private func scrollToActiveChip(_ id: Item.ID, proxy: ScrollViewProxy) {
        if reduceMotion {
            proxy.scrollTo(id, anchor: .center)
        } else {
            withAnimation(.easeOut(duration: 0.22)) {
                proxy.scrollTo(id, anchor: .center)
            }
        }
    }

    private func updateChipFrameIfNeeded(id: Item.ID, newFrame: CGRect) {
        guard newFrame.width > 1 else { return }
        if let existing = chipFrames[id],
           abs(existing.minX - newFrame.minX) < 0.5 && abs(existing.width - newFrame.width) < 0.5 {
            return
        }
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            chipFrames[id] = newFrame
            if id == visualSelection && abs(travelToMinX - travelFromMinX) < 0.5 {
                travelFromMinX = newFrame.minX
                travelToMinX = newFrame.minX
            }
        }
    }
}

// MARK: - Unified Studio Settings Control (Identical Across All 5 Modules)

/// Single unified Settings button (`设置`) shared across Reader, Reduction, Typeclass, Hackage & Patterns.
/// Styled as a crisp icon-only native toolbar action matching the top-left sidebar toggle
/// and Reader's sibling `涂鸦` (`pencil.tip`) button.
/// - When `usesRootOverlay == true` (Regular `RootShellView`), toggles `store.isAppearancePopoverPresented`
///   with zero `UIPopoverPresentationController` / `UIHostingController` instantiation overhead.
/// - When `usesRootOverlay == false` (Compact / standalone chapter window), presents a deterministically
///   sized `.popover` with explicit height and opaque `.presentationBackground(palette.elevatedSurface)`.
public struct StudioAppearanceButton: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public var usesRootOverlay: Bool
    @State private var isLocalPopoverPresented: Bool = false

    public init(usesRootOverlay: Bool = false) {
        self.usesRootOverlay = usesRootOverlay
    }

    private var isActive: Bool {
        usesRootOverlay ? store.isAppearancePopoverPresented : isLocalPopoverPresented
    }

    private var localPopoverHeight: CGFloat {
        StudioAppearancePopover.fixedHeight(
            showsFocusToggle: store.activeMode == .reader && horizontalSizeClass == .regular
        )
    }

    public var body: some View {
        let isCompactWidth = horizontalSizeClass == .compact
        let triggerButton = Button {
            StudioHaptics.selection()
            if usesRootOverlay {
                let willPresent = !store.isAppearancePopoverPresented
                if willPresent {
                    dismissStudioKeyboard()
                }
                EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                    store.isAppearancePopoverPresented = willPresent
                }
            } else {
                if !isLocalPopoverPresented {
                    dismissStudioKeyboard()
                }
                isLocalPopoverPresented.toggle()
            }
        } label: {
            Group {
                if isCompactWidth {
                    DuolingoTactileIconView(
                        kind: .settings,
                        isActive: isActive,
                        isDark: palette.isDark,
                        size: 22
                    )
                } else {
                    Image(systemName: "gearshape")
                        .font(.body.weight(.medium))
                        .foregroundStyle(isActive ? palette.accent : palette.ink)
                }
            }
            .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
            .accessibilityHidden(true)
        }
        .buttonStyle(.plain)
        .tint(palette.ink)
        .hoverEffect(.highlight)
        .accessibilityLabel("设置")
        .accessibilityValue("\(palette.theme.displayName)，字号\(store.readerFontScale.displayName)")
        .accessibilityHint("切换柔白或墨夜外观、调节全局字号、开启专注阅读或管理灵动岛进度显示")

        if usesRootOverlay {
            triggerButton
        } else if isCompactWidth {
            triggerButton
                .sheet(isPresented: $isLocalPopoverPresented) {
                    StudioAppearancePopover(onDismiss: {
                        isLocalPopoverPresented = false
                    })
                    .environment(store)
                    .environment(\.editorialPalette, palette)
                    .environment(\.studioFontScale, store.readerFontScale)
                    .environment(\.horizontalSizeClass, horizontalSizeClass)
                    .preferredColorScheme(store.readerAppearance.preferredColorScheme)
                    .presentationDetents([.height(410)])
                    .presentationDragIndicator(.visible)
                    .presentationBackground(palette.folio)
                }
                .onAppear {
                    if store.debugShowAppearancePopover {
                        store.debugShowAppearancePopover = false
                        Task { @MainActor in
                            try? await Task.sleep(nanoseconds: 250_000_000)
                            isLocalPopoverPresented = true
                        }
                    }
                }
                .onChange(of: store.debugShowAppearancePopover) { _, shouldShow in
                    if shouldShow {
                        store.debugShowAppearancePopover = false
                        isLocalPopoverPresented = true
                    }
                }
        } else {
            triggerButton
                .popover(isPresented: $isLocalPopoverPresented, arrowEdge: .top) {
                    StudioAppearancePopover(onDismiss: {
                        isLocalPopoverPresented = false
                    })
                    .frame(width: StudioAppearancePopover.fixedWidth, height: localPopoverHeight)
                    .environment(store)
                    .environment(\.editorialPalette, palette)
                    .environment(\.studioFontScale, store.readerFontScale)
                    .environment(\.horizontalSizeClass, horizontalSizeClass)
                    .preferredColorScheme(store.readerAppearance.preferredColorScheme)
                    .presentationBackground(palette.elevatedSurface)
                    .presentationCompactAdaptation(.popover)
                }
                .onAppear {
                    if store.debugShowAppearancePopover {
                        store.debugShowAppearancePopover = false
                        Task { @MainActor in
                            try? await Task.sleep(nanoseconds: 250_000_000)
                            isLocalPopoverPresented = true
                        }
                    }
                }
                .onChange(of: store.debugShowAppearancePopover) { _, shouldShow in
                    if shouldShow {
                        store.debugShowAppearancePopover = false
                        isLocalPopoverPresented = true
                    }
                }
        }
    }
}

/// Pure-GPU `Animatable` equal-width sliding thumb for `StudioAppearancePopover`'s 5-step font bar
/// (`小` | `标准` | `偏大` | `大` | `特大`). Uses a single GPU offset tween with zero `matchedGeometryEffect`.
private struct StudioFontScaleSlidingThumb: View, Animatable {
    var normalizedIndex: CGFloat
    let slotCount: Int
    let fillColor: Color
    let borderColor: Color
    let isDark: Bool
    let isHighContrast: Bool

    var animatableData: CGFloat {
        get { normalizedIndex }
        set { normalizedIndex = newValue }
    }

    var body: some View {
        GeometryReader { proxy in
            let spacing: CGFloat = 3
            let totalSpacing = spacing * CGFloat(max(slotCount - 1, 0))
            let slotWidth = max((proxy.size.width - totalSpacing) / CGFloat(max(slotCount, 1)), 20)
            let xOffset = normalizedIndex * (slotWidth + spacing)

            Capsule(style: .continuous)
                .fill(fillColor)
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(borderColor, lineWidth: isHighContrast ? 1.0 : 0.5)
                )
                .shadow(
                    color: Color.black.opacity(isDark ? 0.24 : 0.06),
                    radius: 2.5,
                    x: 0,
                    y: 1
                )
                .frame(width: slotWidth, height: proxy.size.height)
                .offset(x: xOffset)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Lightweight opacity-only tactile press style for appearance popover controls so
/// button presses never fight window-snapshot cross-dissolves.
private struct StudioPopoverControlButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.78 : 1.0)
    }
}

/// Minimal, cohesive Apple Books × Craft/Duolingo Settings sheet & popover (`阅读外观`):
///   1. Top header bar with `"阅读外观"` title & explicit `44×44` close button (`完成` / `xmark`).
///   2. Two sculpted studio surface swatches (`柔白` | `墨夜`) paired with a non-blocking 220ms
///      GPU IOSurface snapshot cross-dissolve around a single atomic root commit.
///   3. 5-step global font-scale selector (`小 / 标准 / 偏大 / 大 / 特大`) + tactile `A-` / `A+`
///      steppers with live `pt` readout and pure-GPU `Animatable` sliding thumb.
///   4. Native `专注阅读` toggle shown exclusively in Reader mode on Regular width.
public struct StudioAppearancePopover: View {
    public static let fixedWidth: CGFloat = 312

    public static func fixedHeight(showsFocusToggle: Bool) -> CGFloat {
        showsFocusToggle ? 444 : 382
    }

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dismiss) private var dismiss

    public var usesCardChrome: Bool
    public var onDismiss: (() -> Void)?

    public init(usesCardChrome: Bool = false, onDismiss: (() -> Void)? = nil) {
        self.usesCardChrome = usesCardChrome
        self.onDismiss = onDismiss
    }

    private var isCompactSheetPresentation: Bool {
        horizontalSizeClass == .compact && !usesCardChrome
    }

    private var focusReadingBinding: Binding<Bool> {
        Binding(
            get: { store.isFocusReadingMode },
            set: { newValue in
                guard store.isFocusReadingMode != newValue else { return }
                StudioHaptics.selection()
                store.isFocusReadingMode = newValue
            }
        )
    }

    private var liveActivitiesBinding: Binding<Bool> {
        Binding(
            get: { store.liveActivitiesEnabled },
            set: { newValue in
                guard store.liveActivitiesEnabled != newValue else { return }
                StudioHaptics.selection()
                store.liveActivitiesEnabled = newValue
            }
        )
    }

    private static func scaleIndex(for scale: ReaderFontScale) -> CGFloat {
        CGFloat(scale.stepIndex)
    }

    private func closeAppearancePanel() {
        StudioHaptics.selection()
        if let onDismiss {
            onDismiss()
        } else if usesCardChrome {
            EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                store.isAppearancePopoverPresented = false
            }
        } else {
            dismiss()
        }
    }

    private func commitFontScale(_ targetScale: ReaderFontScale) {
        guard store.readerFontScale != targetScale else { return }
        StudioHaptics.selection()
        StudioWindowTransition.crossDissolve(duration: 0.18, reduceMotion: reduceMotion) {
            store.readerFontScale = targetScale
        }
    }

    public var body: some View {
        let currentAppearance = store.readerAppearance
        let currentFontScale = store.readerFontScale
        let thumbFill = palette.segmentedThumb
        let thumbBorder = palette.segmentedThumbBorder

        VStack(alignment: .leading, spacing: 14) {
            // 0. Top header bar with title & explicit 44×44 close button
            appearanceHeaderBar

            // 1. Two calm sculpted studio swatches (柔白 | 墨夜) — Craft/Duolingo 2-surface selector
            HStack(spacing: 12) {
                ForEach(ReaderAppearance.studioSwatches) { swatch in
                    surfaceSwatchButton(swatch, isSelected: currentAppearance == swatch)
                }
            }

            HairlineDivider()

            // 2. 5-step global font-scale selector (小 / 标准 / 偏大 / 大 / 特大) + tactile A- / A+ steppers & live pt readout
            fontScaleSection(
                currentFontScale: currentFontScale,
                thumbFill: thumbFill,
                thumbBorder: thumbBorder
            )

            // 3. 专注阅读 (visible exclusively in 精读 Reader mode on Regular width where a persistent sidebar exists)
            if store.activeMode == .reader && horizontalSizeClass == .regular {
                focusReadingToggleSection
            }

            // 4. 灵动岛 / 锁屏显示进度 (Live Activities toggle, default ON)
            liveActivitiesToggleSection
        }
        .padding(.horizontal, isCompactSheetPresentation ? 20 : 16)
        .padding(.vertical, isCompactSheetPresentation ? 14 : 14)
        .frame(
            maxWidth: isCompactSheetPresentation ? .infinity : Self.fixedWidth,
            alignment: .topLeading
        )
        .background {
            popoverBackgroundSurface
        }
        .overlay {
            if usesCardChrome {
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .strokeBorder(
                        palette.isHighContrast ? palette.structuralRule : palette.hairline,
                        lineWidth: palette.isHighContrast ? 1.0 : 0.6
                    )
                    .allowsHitTesting(false)
            }
        }
        .studioTopHighlight(
            cornerRadius: StudioRadius.md,
            palette: usesCardChrome ? palette : .light
        )
    }

    private var appearanceHeaderBar: some View {
        HStack(spacing: 10) {
            DuolingoTactileIconView(
                kind: .settings,
                isActive: true,
                isDark: palette.isDark,
                size: 20
            )

            Text("阅读外观")
                .font(.system(size: 16, weight: .semibold, design: .default))
                .foregroundStyle(palette.ink)
                .lineLimit(1)

            Spacer(minLength: 8)

            Button {
                closeAppearancePanel()
            } label: {
                Group {
                    if isCompactSheetPresentation {
                        Text("完成")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(DuolingoTactileIconKind.reader.foregroundAccent(isDark: palette.isDark))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(DuolingoTactileIconKind.reader.tintFill(isDark: palette.isDark))
                            )
                    } else {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(palette.secondaryInk)
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(palette.linen))
                    }
                }
                .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget, alignment: .trailing)
                .contentShape(Rectangle())
            }
            .buttonStyle(StudioPopoverControlButtonStyle())
            .hoverEffect(.highlight)
            .accessibilityLabel("完成并关闭阅读外观")
        }
    }

    private func fontScaleSection(
        currentFontScale: ReaderFontScale,
        thumbFill: Color,
        thumbBorder: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            fontScaleHeaderRow(for: currentFontScale)
            fontScaleTrack(
                currentFontScale: currentFontScale,
                thumbFill: thumbFill,
                thumbBorder: thumbBorder
            )
        }
    }

    private func fontScaleHeaderRow(for currentFontScale: ReaderFontScale) -> some View {
        HStack(spacing: 8) {
            Text("字号")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(palette.secondaryInk)

            Text("\(Int(currentFontScale.bodyPointSize))pt · \(currentFontScale.displayName)")
                .font(.system(size: 12, weight: .semibold, design: .monospaced).monospacedDigit())
                .foregroundStyle(DuolingoTactileIconKind.reader.foregroundAccent(isDark: palette.isDark))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    Capsule(style: .continuous)
                        .fill(DuolingoTactileIconKind.reader.tintFill(isDark: palette.isDark))
                )

            Spacer(minLength: 4)

            HStack(spacing: 6) {
                fontStepperButton(
                    title: "A-",
                    fontSize: 13.5,
                    enabled: currentFontScale.canStepDown,
                    accessibilityLabelText: "缩小字号"
                ) {
                    commitFontScale(currentFontScale.steppedDown())
                }

                fontStepperButton(
                    title: "A+",
                    fontSize: 15.5,
                    enabled: currentFontScale.canStepUp,
                    accessibilityLabelText: "放大字号"
                ) {
                    commitFontScale(currentFontScale.steppedUp())
                }
            }
        }
    }

    private func fontScaleTrack(
        currentFontScale: ReaderFontScale,
        thumbFill: Color,
        thumbBorder: Color
    ) -> some View {
        ZStack {
            StudioFontScaleSlidingThumb(
                normalizedIndex: Self.scaleIndex(for: currentFontScale),
                slotCount: ReaderFontScale.allCases.count,
                fillColor: thumbFill,
                borderColor: thumbBorder,
                isDark: palette.isDark,
                isHighContrast: palette.isHighContrast
            )
            .transaction(value: currentFontScale) { tx in
                if reduceMotion {
                    tx.animation = nil
                } else {
                    tx.disablesAnimations = false
                    tx.animation = .spring(response: 0.26, dampingFraction: 0.84)
                }
            }

            HStack(spacing: 3) {
                ForEach(ReaderFontScale.allCases) { scaleOption in
                    fontScaleSegmentButton(
                        title: scaleOption.displayName,
                        targetScale: scaleOption,
                        isSelected: currentFontScale == scaleOption,
                        fontSize: 12.5,
                        fontDesign: .default,
                        accessibilityHintText: "切换为\(scaleOption.displayName)字号（\(Int(scaleOption.bodyPointSize))pt）"
                    )
                }
            }
        }
        .frame(height: EditorialMetrics.minTapTarget)
        .padding(3)
        .background(
            Capsule(style: .continuous)
                .fill(palette.linen)
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
                .allowsHitTesting(false)
        )
    }

    @ViewBuilder
    private var focusReadingToggleSection: some View {
        HairlineDivider()

        Toggle(isOn: focusReadingBinding) {
            Text("专注阅读")
                .font(.subheadline)
                .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .semibold))
                .foregroundStyle(palette.ink)
                .lineLimit(1)
        }
        .tint(palette.accent)
        .accessibilityLabel("专注阅读，隐藏侧栏")
    }

    @ViewBuilder
    private var liveActivitiesToggleSection: some View {
        HairlineDivider()

        Toggle(isOn: liveActivitiesBinding) {
            VStack(alignment: .leading, spacing: 2) {
                Text("灵动岛 / 锁屏显示进度")
                    .font(.subheadline)
                    .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .semibold))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.9)

                Text("学习日课或复习时实时显示进度")
                    .font(.caption)
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.88)
            }
        }
        .tint(palette.accent)
        .frame(minHeight: EditorialMetrics.minTapTarget)
        .accessibilityLabel("灵动岛或锁屏显示进度")
        .accessibilityHint("学习日课或复习时实时显示进度")
    }

    @ViewBuilder
    private var popoverBackgroundSurface: some View {
        if usesCardChrome {
            // Opaque rounded-rect fill + shape-attached shadow: zero `.clipShape` offscreen mask
            // and zero composite-tree shadow rasterization on A10X PowerVR GPU.
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .fill(palette.elevatedSurface)
                .shadow(
                    color: Color.black.opacity(palette.isDark ? 0.34 : 0.11),
                    radius: 8,
                    x: 0,
                    y: 4
                )
        } else if isCompactSheetPresentation {
            palette.folio
        } else {
            palette.elevatedSurface
        }
    }

    private func fontStepperButton(
        title: String,
        fontSize: CGFloat,
        enabled: Bool,
        accessibilityLabelText: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: fontSize, weight: .semibold, design: .serif))
                .foregroundStyle(enabled ? palette.ink : palette.mutedInk.opacity(0.5))
                .frame(width: 44, height: 34)
                .background {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(palette.isDark ? Color.black.opacity(0.45) : Color.black.opacity(0.10))
                            .offset(y: 2)
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(enabled ? palette.elevatedSurface : palette.linen)
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(palette.hairline, lineWidth: 0.75)
                            )
                    }
                }
                .padding(.bottom, 2)
                .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(StudioPopoverControlButtonStyle())
        .disabled(!enabled)
        .hoverEffect(.highlight)
        .accessibilityLabel(accessibilityLabelText)
    }

    private func fontScaleSegmentButton(
        title: String,
        targetScale: ReaderFontScale,
        isSelected: Bool,
        fontSize: CGFloat,
        fontDesign: Font.Design,
        accessibilityHintText: String
    ) -> some View {
        Button {
            commitFontScale(targetScale)
        } label: {
            Text(title)
                .font(.system(size: fontSize, weight: isSelected ? .semibold : .medium, design: fontDesign))
                .foregroundStyle(isSelected ? palette.accent : palette.secondaryInk)
                .lineLimit(1)
                .minimumScaleFactor(0.84)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(StudioPopoverControlButtonStyle())
        .hoverEffect(.highlight)
        .accessibilityLabel(title)
        .accessibilityHint(accessibilityHintText)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func surfaceSwatchButton(_ appearance: ReaderAppearance, isSelected: Bool) -> some View {
        let spec = swatchVisuals(for: appearance)

        return Button {
            guard store.readerAppearance != appearance else { return }
            StudioHaptics.selection()
            // Single-pass commit: let SwiftUI's `.preferredColorScheme` flip UIKit traits in the same
            // CA::Transaction::commit() (avoiding synchronous `keyWindow.overrideUserInterfaceStyle`
            // double-layout passes that stall A10X by 500ms+).
            StudioWindowTransition.crossDissolve(duration: 0.22, reduceMotion: reduceMotion) {
                store.readerAppearance = appearance
            }
        } label: {
            VStack(spacing: 8) {
                ZStack(alignment: .topTrailing) {
                    ZStack {
                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                            .fill(isSelected ? DuolingoTactileIconKind.reader.lipColor.opacity(0.65) : spec.border.opacity(0.55))
                            .frame(height: 54)
                            .offset(y: 2)

                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                            .fill(spec.bg)
                            .frame(height: 54)
                            .overlay(
                                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                    .strokeBorder(
                                        isSelected ? palette.accent : spec.border,
                                        lineWidth: isSelected ? 2 : 0.75
                                    )
                            )

                        VStack(spacing: 4) {
                            Text("λ")
                                .font(.system(size: 18, weight: .semibold, design: .serif))
                                .foregroundStyle(spec.fg)
                            HStack(spacing: 3) {
                                Capsule()
                                    .fill(spec.accent)
                                    .frame(width: 14, height: 2.5)
                                Capsule()
                                    .fill(spec.fg.opacity(0.28))
                                    .frame(width: 10, height: 2.5)
                            }
                        }
                    }

                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(palette.accent)
                            .background(Circle().fill(spec.bg).padding(1))
                            .padding(6)
                            .accessibilityHidden(true)
                    }
                }

                HStack(spacing: 4) {
                    Image(systemName: appearance.iconName)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(isSelected ? palette.accent : palette.mutedInk)
                        .accessibilityHidden(true)

                    Text(appearance.displayName)
                        .font(EditorialFonts.footnote)
                        .fontWeight(isSelected ? .semibold : .medium)
                        .foregroundStyle(isSelected ? palette.accent : palette.secondaryInk)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(StudioPopoverControlButtonStyle())
        .hoverEffect(.highlight)
        .accessibilityLabel(appearance.displayName)
        .accessibilityHint("切换\(appearance.displayName)外观主题")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func swatchVisuals(for appearance: ReaderAppearance) -> (bg: Color, fg: Color, accent: Color, border: Color) {
        let swatchPalette = EditorialPalette.forTheme(appearance.theme)
        return (swatchPalette.canvas, swatchPalette.ink, swatchPalette.accent, swatchPalette.structuralRule)
    }
}

// MARK: - Static Editorial Brand Mark (Zero Idle Animation)

public struct EditorialStaticBrandMark: View {
    @Environment(\.editorialPalette) private var palette

    public var size: CGFloat

    public init(size: CGFloat = 36) {
        self.size = size
    }

    public var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                .fill(palette.accentTint)
            Text("λ")
                .font(.system(size: size * 0.56, weight: .semibold, design: .serif))
                .foregroundStyle(palette.accent)
                .offset(y: -size * 0.02)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Unified Native iPadOS Sidebar Primitives (`.listStyle(.sidebar)`)

public struct StudioSidebarStyleModifier: ViewModifier {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.isCompactSidebarSheet) private var isCompactSidebarSheet
    public let title: String?

    public init(title: String? = nil) {
        self.title = title
    }

    public func body(content: Content) -> some View {
        // Deliberately omits `.navigationTitle` so keep-alive sidebars hosted inside
        // RootShellView's persistent ZStack never emit competing UINavigationItem title preferences.
        if isCompactSidebarSheet {
            content
                .listStyle(.insetGrouped)
                .contentMargins(.bottom, 24, for: .scrollContent)
                .scrollContentBackground(.hidden)
                .background(palette.sidebarBackground.ignoresSafeArea())
        } else {
            content
                .listStyle(.sidebar)
                .scrollContentBackground(.hidden)
                .background(palette.sidebarBackground.ignoresSafeArea())
        }
    }
}

public extension View {
    /// Applies the unified native iPadOS sidebar styling used identically across all 5 workspace sidebars.
    func studioSidebarStyle(title: String? = nil) -> some View {
        modifier(StudioSidebarStyleModifier(title: title))
    }
}

// MARK: - Directory Search Transition Guard (P2 #9: Prevent Accidental Filter Chip Taps)

private struct DirectorySearchAnimatingKey: EnvironmentKey {
    static let defaultValue: Bool = false
}

public extension EnvironmentValues {
    /// `true` while a directory search field is mid-transition (focus/blur/clear animation, ~280ms),
    /// guarding nearby filter chips (`StudioLiquidFilterChipBar` & `StudioSidebarFilterStrip`)
    /// from accidental taps during keyboard or cancel layout shifts.
    var isDirectorySearchAnimating: Bool {
        get { self[DirectorySearchAnimatingKey.self] }
        set { self[DirectorySearchAnimatingKey.self] = newValue }
    }
}

public extension View {
    /// Marks this subtree as undergoing a directory search focus/cancel transition,
    /// temporarily disabling hit-testing on nested `StudioLiquidFilterChipBar` and `StudioSidebarFilterStrip`.
    func directorySearchAnimating(_ isAnimating: Bool) -> some View {
        environment(\.isDirectorySearchAnimating, isAnimating)
    }
}

/// Lightweight coordinator that owns transient search transition state (`~280ms`) and injects
/// `\.isDirectorySearchAnimating` into its subtree so directory filter chips cannot be tapped
/// accidentally during search keyboard/cancel transitions.
public struct StudioSearchTransitionGuard<Content: View>: View {
    @State private var isSearchAnimating: Bool = false
    private let content: (@escaping (Bool) -> Void) -> Content

    public init(
        @ViewBuilder content: @escaping (_ onFocusTransitionChange: @escaping (Bool) -> Void) -> Content
    ) {
        self.content = content
    }

    public var body: some View {
        content { animating in
            // Defer state mutation to the next main-actor turn so callbacks invoked
            // synchronously during a SwiftUI body/update pass never mutate @State in-flight.
            Task { @MainActor in
                if isSearchAnimating != animating {
                    isSearchAnimating = animating
                }
            }
        }
        .environment(\.isDirectorySearchAnimating, isSearchAnimating)
    }
}

/// Lightweight, pinned native Apple-style search field for all 5 workspace sidebars.
/// Replaces `.searchable` / `UISearchController` so keep-alive tab switches never tear down
/// navigation search bars and typing never triggers `List` header relayout.
/// When left idle and unfocused on the active workspace, gently reveals a crisp 32-bit
/// frosted-rink pixel-art easter egg (`StudioPixelSearchEasterEgg`) that freezes its 60fps
/// timeline on Frame 0 and dissolves via pure-GPU alpha (zero `UITextField` live blur!)
/// immediately on pointer hover, touch-down, focus, typing, or workspace switch.
public struct StudioSidebarSearchField: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.isStudioSidebarVisible) private var isStudioSidebarVisible
    @Environment(AppStateStore.self) private var store: AppStateStore?
    @FocusState private var isFocused: Bool

    @State private var isHovered: Bool = false
    @GestureState private var isPointerDown: Bool = false
    @State private var isEasterEggMounted: Bool = false
    @State private var isEasterEggRunning: Bool = false
    @State private var isDismissingEasterEgg: Bool = false
    @State private var easterEggOpacity: Double = 0.0
    @State private var unmountTask: Task<Void, Never>? = nil
    @State private var interactionNonce: Int = 0
    @State private var focusTransitionTask: Task<Void, Never>? = nil
    @State private var isFocusTransitionActive: Bool = false

    @Binding public var text: String
    public let prompt: String
    public let accessibilityIdentifier: String?
    public let isActiveWorkspace: Bool
    public let onFocusTransitionChange: ((Bool) -> Void)?

    public init(
        text: Binding<String>,
        prompt: String,
        accessibilityIdentifier: String? = nil,
        isActiveWorkspace: Bool = true,
        onFocusTransitionChange: ((Bool) -> Void)? = nil
    ) {
        self._text = text
        self.prompt = prompt
        self.accessibilityIdentifier = accessibilityIdentifier
        self.isActiveWorkspace = isActiveWorkspace
        self.onFocusTransitionChange = onFocusTransitionChange
    }

    private func triggerFocusTransitionGuard() {
        guard let onFocusTransitionChange else { return }
        focusTransitionTask?.cancel()
        if !isFocusTransitionActive {
            isFocusTransitionActive = true
            onFocusTransitionChange(true)
        }
        focusTransitionTask = Task { @MainActor in
            do {
                try await Task.sleep(nanoseconds: 280_000_000)
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            isFocusTransitionActive = false
            onFocusTransitionChange(false)
            focusTransitionTask = nil
        }
    }

    private func cancelFocusTransitionGuard() {
        focusTransitionTask?.cancel()
        focusTransitionTask = nil
        if isFocusTransitionActive {
            isFocusTransitionActive = false
            onFocusTransitionChange?(false)
        }
    }

    private struct IdleTriggerKey: Equatable {
        let canShow: Bool
        let isDebugFast: Bool
        let nonce: Int
    }

    private var isDebugFastEasterEgg: Bool {
        #if DEBUG
        return store?.debugShowPixelEasterEgg ?? false
        #else
        return false
        #endif
    }

    private var debugEasterEggScene: String? {
        #if DEBUG
        return store?.debugPixelEasterEggScene
        #else
        return nil
        #endif
    }

    private var debugEasterEggOffset: Double? {
        #if DEBUG
        return store?.debugPixelEasterEggOffset
        #else
        return nil
        #endif
    }

    private var canShowEasterEgg: Bool {
        isActiveWorkspace
            && isStudioSidebarVisible
            && text.isEmpty
            && !isFocused
            && !isHovered
            && !isPointerDown
            && !reduceMotion
            && scenePhase == .active
    }

    private var isOverlayVisiblyShown: Bool {
        isEasterEggMounted && !isDismissingEasterEgg && easterEggOpacity > 0.01
    }

    private var idleTriggerKey: IdleTriggerKey {
        IdleTriggerKey(
            canShow: canShowEasterEgg,
            isDebugFast: isDebugFastEasterEgg,
            nonce: canShowEasterEgg ? interactionNonce : 0
        )
    }

    private func unmountEasterEggImmediately(resetTimer: Bool = true) {
        if resetTimer {
            interactionNonce &+= 1
        }
        unmountTask?.cancel()
        unmountTask = nil
        guard isEasterEggMounted || isEasterEggRunning || isDismissingEasterEgg || easterEggOpacity > 0 else {
            return
        }
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            isEasterEggRunning = false
            easterEggOpacity = 0.0
            isEasterEggMounted = false
            isDismissingEasterEgg = false
        }
    }

    /// Zero-hitch interrupt dismissal:
    /// 1. Deduplicated via `guard isEasterEggMounted && !isDismissingEasterEgg` so touch-down,
    ///    hover, focus, and `canShowEasterEgg` never fire competing transactions on the same frame.
    /// 2. Immediately freezes `isEasterEggRunning = false` (0 more 60fps `TimelineView` ticks).
    /// 3. Fades ONLY `.opacity(0)` on a `.compositingGroup()` layer over `0.15s .easeOut`
    ///    (pure GPU alpha, zero CoreAnimation blur on `UITextField`) and unmounts cleanly 180ms later.
    private func dismissEasterEggImmediately(resetTimer: Bool = true) {
        if resetTimer {
            interactionNonce &+= 1
        }

        let requiresInstantTearDown = reduceMotion
            || !isActiveWorkspace
            || !isStudioSidebarVisible
            || scenePhase != .active

        if requiresInstantTearDown {
            unmountEasterEggImmediately(resetTimer: false)
            return
        }

        guard isEasterEggMounted && !isDismissingEasterEgg else { return }

        if easterEggOpacity <= 0.001 {
            unmountEasterEggImmediately(resetTimer: false)
            return
        }

        unmountTask?.cancel()
        unmountTask = nil

        // Frame 0: Freeze 60fps TimelineView immediately inside a non-animated transaction,
        // then start the pure-GPU 0.15s alpha dissolve on the composited overlay layer.
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            isDismissingEasterEgg = true
            isEasterEggRunning = false
        }
        easterEggOpacity = 0.0

        unmountTask = Task { @MainActor in
            do {
                try await Task.sleep(nanoseconds: 180_000_000)
            } catch {
                return
            }
            guard !Task.isCancelled, isDismissingEasterEgg else { return }
            var teardown = Transaction()
            teardown.disablesAnimations = true
            withTransaction(teardown) {
                isEasterEggMounted = false
                isDismissingEasterEgg = false
            }
            unmountTask = nil
        }
    }

    public var body: some View {
        let fieldShape = RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)

        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .font(.footnote.weight(.medium))
                .foregroundStyle(isFocused ? palette.accent : palette.mutedInk)
                .accessibilityHidden(true)
                .onTapGesture {
                    dismissEasterEggImmediately()
                    isFocused = true
                }

            TextField(prompt, text: $text)
                .font(EditorialFonts.scaled(13.5, scale: fontScale))
                .foregroundStyle(palette.ink)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
                .submitLabel(.search)
                .focused($isFocused)
                .accessibilityLabel(prompt)
                .modifier(OptionalAccessibilityIdentifierModifier(identifier: accessibilityIdentifier))

            if !text.isEmpty {
                Button {
                    StudioHaptics.selection()
                    dismissEasterEggImmediately()
                    triggerFocusTransitionGuard()
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.footnote)
                        .foregroundStyle(palette.mutedInk)
                        .frame(minWidth: 28, minHeight: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel("清除搜索")
            }
        }
        // Strictly 100% unblurred at all times (zero live CoreAnimation Gaussian blur on UITextField!).
        // Only pure-GPU opacity softens the resting prompt behind the translucent frosted glass.
        .opacity(isOverlayVisiblyShown ? 0.42 : 1.0)
        .transaction(value: isOverlayVisiblyShown) { tx in
            if reduceMotion {
                tx.animation = nil
            } else {
                tx.disablesAnimations = false
                tx.animation = isOverlayVisiblyShown
                    ? .easeOut(duration: 0.45)
                    : .easeOut(duration: 0.15)
            }
        }
        .padding(.horizontal, 10)
        .frame(minHeight: 40)
        .background(
            fieldShape
                .fill(palette.linen)
        )
        .overlay(
            fieldShape
                .strokeBorder(
                    isFocused
                        ? palette.accent.opacity(0.65)
                        : (palette.isHighContrast ? palette.structuralRule : palette.hairline),
                    lineWidth: isFocused ? 1.0 : (palette.isHighContrast ? 1.0 : 0.5)
                )
                .allowsHitTesting(false)
        )
        .overlay {
            if isEasterEggMounted {
                StudioPixelSearchEasterEgg(
                    isDark: palette.isDark,
                    isHighContrast: palette.isHighContrast,
                    isRunning: isEasterEggRunning,
                    debugScene: debugEasterEggScene,
                    debugOffset: debugEasterEggOffset
                )
                .clipShape(fieldShape)
                .compositingGroup()
                .opacity(easterEggOpacity)
                .transaction(value: easterEggOpacity) { tx in
                    if reduceMotion {
                        tx.animation = nil
                    } else if easterEggOpacity == 0 {
                        tx.disablesAnimations = false
                        tx.animation = .easeOut(duration: 0.15)
                    } else {
                        tx.disablesAnimations = false
                        tx.animation = .easeOut(duration: 0.55)
                    }
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        .contentShape(fieldShape)
        .onHover { hovering in
            isHovered = hovering
            if hovering {
                dismissEasterEggImmediately()
            } else if canShowEasterEgg {
                interactionNonce &+= 1
            }
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .updating($isPointerDown) { _, state, _ in
                    if !state {
                        state = true
                    }
                }
                .onEnded { _ in
                    if canShowEasterEgg {
                        interactionNonce &+= 1
                    }
                }
        )
        .onChange(of: isPointerDown) { _, down in
            if down {
                dismissEasterEggImmediately()
            }
        }
        .onChange(of: isFocused) { _, focused in
            triggerFocusTransitionGuard()
            if focused {
                dismissEasterEggImmediately()
            }
        }
        .onChange(of: text) { _, newValue in
            if !newValue.isEmpty {
                dismissEasterEggImmediately()
            }
        }
        .onChange(of: canShowEasterEgg) { _, allowed in
            if !allowed {
                dismissEasterEggImmediately(resetTimer: false)
            }
        }
        .onDisappear {
            cancelFocusTransitionGuard()
            unmountEasterEggImmediately()
        }
        .task(id: idleTriggerKey) {
            guard idleTriggerKey.canShow else {
                dismissEasterEggImmediately(resetTimer: false)
                return
            }
            guard !isEasterEggMounted || isDismissingEasterEgg else { return }

            let delayNanoseconds: UInt64 = idleTriggerKey.isDebugFast
                ? 150_000_000
                : 45_000_000_000
            do {
                try await Task.sleep(nanoseconds: delayNanoseconds)
            } catch {
                return
            }
            // Wait quietly if the Reader is mid-scroll when the 45s idle timer expires so
            // mounting the pixel diorama never steals a frame from 120Hz scrolling.
            while !Task.isCancelled && (store?.isReaderActivelyScrolling ?? false) {
                try? await Task.sleep(nanoseconds: 250_000_000)
            }
            guard !Task.isCancelled, canShowEasterEgg else { return }

            unmountTask?.cancel()
            unmountTask = nil

            // Mount invisibly on Frame 0 so the static frosted texture rasterizes once before fade-in.
            var mountTx = Transaction()
            mountTx.disablesAnimations = true
            withTransaction(mountTx) {
                isDismissingEasterEgg = false
                isEasterEggRunning = true
                if !isEasterEggMounted {
                    easterEggOpacity = 0.0
                    isEasterEggMounted = true
                }
            }

            try? await Task.sleep(nanoseconds: 16_000_000)
            guard !Task.isCancelled, canShowEasterEgg, isEasterEggMounted, !isDismissingEasterEgg else {
                return
            }
            easterEggOpacity = 1.0
        }
    }
}

private struct OptionalAccessibilityIdentifierModifier: ViewModifier {
    let identifier: String?

    func body(content: Content) -> some View {
        if let identifier, !identifier.isEmpty {
            content.accessibilityIdentifier(identifier)
        } else {
            content
        }
    }
}

/// Compact summary/controls header block placed in the first ungrouped section of a unified native sidebar.
public struct StudioSidebarHeader<Accessory: View, Controls: View>: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let subtitle: String?
    public let progress: Double?
    private let accessory: Accessory
    private let controls: Controls

    public init(
        subtitle: String? = nil,
        progress: Double? = nil,
        @ViewBuilder accessory: () -> Accessory,
        @ViewBuilder controls: () -> Controls
    ) {
        self.subtitle = subtitle
        self.progress = progress
        self.accessory = accessory()
        self.controls = controls()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if subtitle != nil || Accessory.self != EmptyView.self {
                HStack(alignment: .center, spacing: 8) {
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(EditorialFonts.scaledFootnote(fontScale))
                            .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .semibold))
                            .foregroundStyle(palette.mutedInk)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    accessory
                }
            }

            if let progress {
                let clamped = min(max(progress, 0.0), 1.0)
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(palette.linen)
                        Capsule()
                            .fill(palette.accent)
                            .frame(width: max(0, proxy.size.width * clamped))
                    }
                    .animation(
                        EditorialMotion.resolve(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion),
                        value: clamped
                    )
                }
                .frame(height: 3)
                .accessibilityHidden(true)
            }

            controls
        }
        .padding(.vertical, 2)
    }
}

public extension StudioSidebarHeader where Accessory == EmptyView, Controls == EmptyView {
    init(subtitle: String? = nil, progress: Double? = nil) {
        self.init(subtitle: subtitle, progress: progress, accessory: { EmptyView() }, controls: { EmptyView() })
    }
}

public extension StudioSidebarHeader where Controls == EmptyView {
    init(
        subtitle: String? = nil,
        progress: Double? = nil,
        @ViewBuilder accessory: () -> Accessory
    ) {
        self.init(subtitle: subtitle, progress: progress, accessory: accessory, controls: { EmptyView() })
    }
}

public extension StudioSidebarHeader where Accessory == EmptyView {
    init(
        subtitle: String? = nil,
        progress: Double? = nil,
        @ViewBuilder controls: () -> Controls
    ) {
        self.init(subtitle: subtitle, progress: progress, accessory: { EmptyView() }, controls: controls)
    }
}

/// Filter option descriptor for `StudioSidebarFilterStrip`.
public struct StudioSidebarFilterOption: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let count: Int?
    public let systemImage: String?

    public init(id: String, title: String, count: Int? = nil, systemImage: String? = nil) {
        self.id = id
        self.title = title
        self.count = count
        self.systemImage = systemImage
    }
}

/// Borderless Apple-native tonal filter chip with pure-GPU spring pill fill (zero `matchedGeometryEffect`).
public struct StudioSidebarFilterChip: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let title: String
    public let count: Int?
    public let systemImage: String?
    public let isSelected: Bool
    public let action: () -> Void

    public init(
        title: String,
        count: Int? = nil,
        systemImage: String? = nil,
        isSelected: Bool,
        glideNamespace: Namespace.ID? = nil,
        glideID: String = "studioSidebarFilterActivePill",
        action: @escaping () -> Void
    ) {
        _ = glideNamespace
        _ = glideID
        self.title = title
        self.count = count
        self.systemImage = systemImage
        self.isSelected = isSelected
        self.action = action
    }

    public var body: some View {
        Button {
            if !isSelected {
                StudioHaptics.selection()
            }
            EditorialMotion.perform(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion) {
                action()
            }
        } label: {
            HStack(spacing: 4) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.caption2.weight(.semibold))
                        .symbolEffect(.bounce.up.byLayer, value: isSelected)
                        .symbolEffectsRemoved(reduceMotion)
                        .accessibilityHidden(true)
                }
                Text(title)
                    .font(EditorialFonts.footnote)
                    .fontWeight(EditorialFonts.weight(
                        for: legibilityWeight,
                        regular: isSelected ? .semibold : .medium,
                        bold: .bold
                    ))
                    .lineLimit(1)
                if let count {
                    Text("\(count)")
                        .font(EditorialFonts.monoBadge.monospacedDigit())
                        .opacity(isSelected ? 0.92 : 0.78)
                        .contentTransition(.numericText())
                        .animation(
                            EditorialMotion.resolve(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion),
                            value: count
                        )
                }
            }
            .foregroundStyle(isSelected ? palette.accentForeground : palette.secondaryInk)
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background {
                ZStack {
                    Capsule(style: .continuous)
                        .fill(palette.linen)
                    Capsule(style: .continuous)
                        .fill(palette.accent)
                        .opacity(isSelected ? 1 : 0)
                }
            }
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(
                        isSelected ? Color.clear : (palette.isHighContrast ? palette.structuralRule : palette.hairline),
                        lineWidth: palette.isHighContrast ? 1.0 : 0.5
                    )
            )
            .animation(
                EditorialMotion.resolve(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion),
                value: isSelected
            )
            .frame(minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.96, pressedOpacity: 0.90))
        .hoverEffect(.highlight)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Horizontal scrollable strip of unified sidebar filter chips with pure-GPU spring pill transitions.
public struct StudioSidebarFilterStrip: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isDirectorySearchAnimating) private var isDirectorySearchAnimating

    public let options: [StudioSidebarFilterOption]
    @Binding public var selection: String

    public init(options: [StudioSidebarFilterOption], selection: Binding<String>) {
        self.options = options
        self._selection = selection
    }

    public var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(options) { option in
                    StudioSidebarFilterChip(
                        title: option.title,
                        count: option.count,
                        systemImage: option.systemImage,
                        isSelected: selection == option.id
                    ) {
                        guard !isDirectorySearchAnimating else { return }
                        selection = option.id
                    }
                }
            }
            .animation(
                EditorialMotion.resolve(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion),
                value: selection
            )
            .padding(.trailing, 24)
            .padding(.vertical, 1)
        }
        .mask(
            HStack(spacing: 0) {
                Color.black
                LinearGradient(
                    stops: [
                        .init(color: .black, location: 0.0),
                        .init(color: .black.opacity(0.60), location: 0.52),
                        .init(color: .clear, location: 1.0)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(width: 24)
            }
        )
        .allowsHitTesting(!isDirectorySearchAnimating)
    }
}

/// Unified native section header inside every sidebar `List`.
public struct StudioSidebarSectionHeader: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    public let title: String
    public let countText: String?

    public init(_ title: String, countText: String? = nil) {
        self.title = title
        self.countText = countText
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(title)
                .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
                .foregroundStyle(palette.mutedInk)
                .lineLimit(1)
                .minimumScaleFactor(0.86)

            Spacer(minLength: 4)

            if let countText, !countText.isEmpty {
                Text(countText)
                    .font(EditorialFonts.scaledCode(11.5, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.mutedInk)
            }
        }
        .textCase(nil)
    }
}

/// Unified native iPadOS sidebar row shared identically across all 5 workspace sidebars.
/// Soft tonal selection highlight, inline-markdown title (zero raw backticks), concise 1-line subtitle,
/// automatic `@Environment(\.studioFontScale)` typography scaling, zero CSS borders, zero shadows, zero blur layers.
public struct StudioSidebarRow<Leading: View, Trailing: View>: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let title: String
    public let subtitle: String?
    public let isSelected: Bool
    public let isMonospacedTitle: Bool
    public let titleLineLimit: Int?
    public let action: () -> Void
    private let leading: Leading
    private let trailing: Trailing

    public init(
        title: String,
        subtitle: String? = nil,
        isSelected: Bool,
        isMonospacedTitle: Bool = false,
        titleLineLimit: Int? = 2,
        action: @escaping () -> Void,
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.title = title
        self.subtitle = subtitle
        self.isSelected = isSelected
        self.isMonospacedTitle = isMonospacedTitle
        self.titleLineLimit = titleLineLimit
        self.action = action
        self.leading = leading()
        self.trailing = trailing()
    }

    public var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 8) {
                leading

                VStack(alignment: .leading, spacing: 2.5) {
                    if isMonospacedTitle {
                        Text(title)
                            .font(EditorialFonts.scaledCode(
                                14,
                                weight: EditorialFonts.weight(
                                    for: legibilityWeight,
                                    regular: isSelected ? .semibold : .medium,
                                    bold: .bold
                                ),
                                scale: fontScale
                            ))
                            .foregroundStyle(isSelected ? palette.accent : palette.ink)
                            .lineLimit(1)
                    } else {
                        EditorialInlineText(
                            title,
                            font: EditorialFonts.scaled(
                                14,
                                weight: EditorialFonts.weight(
                                    for: legibilityWeight,
                                    regular: isSelected ? .semibold : .medium,
                                    bold: .bold
                                ),
                                scale: fontScale
                            ),
                            color: isSelected ? palette.accent : palette.ink,
                            codePointSize: 12.5,
                            lineSpacing: 1.5,
                            lineLimit: titleLineLimit,
                            showCodeBackground: false
                        )
                        .fixedSize(horizontal: false, vertical: true)
                    }

                    if let subtitle, !subtitle.isEmpty {
                        EditorialInlineText(
                            subtitle,
                            font: EditorialFonts.scaled(12, scale: fontScale),
                            color: isSelected ? palette.secondaryInk : palette.mutedInk,
                            codePointSize: 11.5,
                            lineSpacing: 1,
                            lineLimit: 1,
                            showCodeBackground: false
                        )
                        .minimumScaleFactor(0.90)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                trailing
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: EditorialMetrics.sidebarRowCornerRadius, style: .continuous)
                    .fill(isSelected ? palette.accentTint : Color.clear)
            )
            .overlay(alignment: .leading) {
                StudioSidebarSelectionRail(isSelected: isSelected, reduceMotion: reduceMotion)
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
    }
}

public extension StudioSidebarRow where Leading == EmptyView, Trailing == EmptyView {
    init(
        title: String,
        subtitle: String? = nil,
        isSelected: Bool,
        isMonospacedTitle: Bool = false,
        titleLineLimit: Int? = 2,
        action: @escaping () -> Void
    ) {
        self.init(
            title: title,
            subtitle: subtitle,
            isSelected: isSelected,
            isMonospacedTitle: isMonospacedTitle,
            titleLineLimit: titleLineLimit,
            action: action,
            leading: { EmptyView() },
            trailing: { EmptyView() }
        )
    }
}

public extension StudioSidebarRow where Trailing == EmptyView {
    init(
        title: String,
        subtitle: String? = nil,
        isSelected: Bool,
        isMonospacedTitle: Bool = false,
        titleLineLimit: Int? = 2,
        action: @escaping () -> Void,
        @ViewBuilder leading: () -> Leading
    ) {
        self.init(
            title: title,
            subtitle: subtitle,
            isSelected: isSelected,
            isMonospacedTitle: isMonospacedTitle,
            titleLineLimit: titleLineLimit,
            action: action,
            leading: leading,
            trailing: { EmptyView() }
        )
    }
}

public extension StudioSidebarRow where Leading == EmptyView {
    init(
        title: String,
        subtitle: String? = nil,
        isSelected: Bool,
        isMonospacedTitle: Bool = false,
        titleLineLimit: Int? = 2,
        action: @escaping () -> Void,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.init(
            title: title,
            subtitle: subtitle,
            isSelected: isSelected,
            isMonospacedTitle: isMonospacedTitle,
            titleLineLimit: titleLineLimit,
            action: action,
            leading: { EmptyView() },
            trailing: trailing
        )
    }
}

/// Compact tabular monospace index badge for `StudioSidebarRow` (e.g., "01", "P1", "λ").
public struct StudioSidebarIndexBadge: View {
    @Environment(\.editorialPalette) private var palette

    public let text: String
    public let isSelected: Bool
    public let isCompleted: Bool

    public init(_ text: String, isSelected: Bool = false, isCompleted: Bool = false) {
        self.text = text
        self.isSelected = isSelected
        self.isCompleted = isCompleted
    }

    public var body: some View {
        Text(text)
            .font(EditorialFonts.monoNumeral)
            .fontWeight(.semibold)
            .foregroundStyle(
                isSelected
                    ? palette.accentForeground
                    : (isCompleted ? palette.verified : palette.mutedInk)
            )
            .frame(minWidth: 26, minHeight: 24)
            .padding(.horizontal, 4)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                    .fill(
                        isSelected
                            ? palette.accent
                            : (isCompleted ? palette.verifiedTint : palette.linen)
                    )
            )
    }
}

/// Unified empty state for sidebar search/filter misses.
public struct StudioSidebarEmptyState: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    public let systemImage: String
    public let title: String
    public let message: String
    public let resetLabel: String?
    public let onReset: (() -> Void)?

    public init(
        systemImage: String = "magnifyingglass",
        title: String,
        message: String = "",
        resetLabel: String? = "重置筛选",
        onReset: (() -> Void)? = nil
    ) {
        self.systemImage = systemImage
        self.title = title
        self.message = message
        self.resetLabel = resetLabel
        self.onReset = onReset
    }

    public var body: some View {
        VStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.system(size: fontScale.scaledPoints(20), weight: .regular))
                .foregroundStyle(palette.mutedInk)
                .accessibilityHidden(true)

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

            if let resetLabel, let onReset {
                Button(resetLabel, action: onReset)
                    .buttonStyle(EditorialOutlineButtonStyle(compact: true))
                    .padding(.top, 4)
            }
        }
        .padding(.vertical, 28)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }
}

// MARK: - Wave 29 Unified Sidebar Motion Primitives (Rail, Pure-GPU Pulse, Filter Settle)

/// Constant-topology `2.5×18pt` sidebar selection rail that blooms vertically (`scaleY: 0.2→1.0`)
/// with a crisp `spring(0.28, 0.84)` — zero structural insert/remove churn across all 5 sidebars.
public struct StudioSidebarSelectionRail: View {
    @Environment(\.editorialPalette) private var palette

    public let isSelected: Bool
    public let reduceMotion: Bool
    public var accentColor: Color?

    public init(
        isSelected: Bool,
        reduceMotion: Bool = false,
        accentColor: Color? = nil
    ) {
        self.isSelected = isSelected
        self.reduceMotion = reduceMotion
        self.accentColor = accentColor
    }

    public var body: some View {
        Capsule(style: .continuous)
            .fill(accentColor ?? palette.accent)
            .frame(width: 2.5, height: 18)
            .scaleEffect(x: 1.0, y: isSelected ? 1.0 : 0.2, anchor: .center)
            .opacity(isSelected ? 1.0 : 0.0)
            .animation(
                reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.84),
                value: isSelected
            )
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct StudioSidebarPulseKeyframe {
    var innerScale: CGFloat = 0.65
    var innerOpacity: Double = 0.0
    var outerScale: CGFloat = 0.82
    var outerOpacity: Double = 0.0
}

/// Unified one-shot ~280ms pure-GPU dual-ring selection pulse (0% idle CPU, zero Lottie overhead).
public struct StudioSidebarSelectPulse: View {
    @Environment(\.editorialPalette) private var palette

    public let trigger: Int
    public let reduceMotion: Bool
    public var accentColor: Color?
    public var baseSize: CGFloat

    public init(
        trigger: Int,
        reduceMotion: Bool = false,
        accentColor: Color? = nil,
        baseSize: CGFloat = 9
    ) {
        self.trigger = trigger
        self.reduceMotion = reduceMotion
        self.accentColor = accentColor
        self.baseSize = baseSize
    }

    public var body: some View {
        let color = accentColor ?? palette.accent
        let effectiveTrigger = reduceMotion ? 0 : trigger

        ZStack {
            Circle()
                .strokeBorder(color, lineWidth: 1.1)
                .frame(width: baseSize, height: baseSize)
                .keyframeAnimator(
                    initialValue: StudioSidebarPulseKeyframe(),
                    trigger: effectiveTrigger
                ) { view, frame in
                    view
                        .scaleEffect(frame.innerScale)
                        .opacity(frame.innerOpacity)
                } keyframes: { _ in
                    KeyframeTrack(\.innerScale) {
                        CubicKeyframe(1.92, duration: 0.26)
                    }
                    KeyframeTrack(\.innerOpacity) {
                        LinearKeyframe(0.56, duration: 0.045)
                        CubicKeyframe(0.0, duration: 0.215)
                    }
                }

            Circle()
                .strokeBorder(color, lineWidth: 0.75)
                .frame(width: baseSize, height: baseSize)
                .keyframeAnimator(
                    initialValue: StudioSidebarPulseKeyframe(),
                    trigger: effectiveTrigger
                ) { view, frame in
                    view
                        .scaleEffect(frame.outerScale)
                        .opacity(frame.outerOpacity)
                } keyframes: { _ in
                    KeyframeTrack(\.outerScale) {
                        LinearKeyframe(0.82, duration: 0.035)
                        CubicKeyframe(2.15, duration: 0.245)
                    }
                    KeyframeTrack(\.outerOpacity) {
                        LinearKeyframe(0.0, duration: 0.035)
                        LinearKeyframe(0.30, duration: 0.045)
                        CubicKeyframe(0.0, duration: 0.20)
                    }
                }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct StudioSidebarFilterSettleKeyframe {
    var opacity: Double = 1.0
    var offsetY: CGFloat = 0.0
}

/// Reusable pure-GPU 240ms editorial cross-fade (`0.78→1.0`) + `4pt` vertical spring settle
/// when switching sidebar filter chips, categories, or scopes (0% idle CPU after completion).
public struct StudioSidebarFilterSettleModifier<Trigger: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var envReduceMotion

    public let trigger: Trigger
    public let reduceMotion: Bool

    @State private var settleNonce: Int = 0

    public init(trigger: Trigger, reduceMotion: Bool = false) {
        self.trigger = trigger
        self.reduceMotion = reduceMotion
    }

    public func body(content: Content) -> some View {
        let disabled = reduceMotion || envReduceMotion

        content
            .keyframeAnimator(
                initialValue: StudioSidebarFilterSettleKeyframe(),
                trigger: disabled ? 0 : settleNonce
            ) { view, frame in
                view
                    .opacity(frame.opacity)
                    .offset(y: frame.offsetY)
            } keyframes: { _ in
                KeyframeTrack(\.opacity) {
                    LinearKeyframe(0.78, duration: 0.001)
                    CubicKeyframe(1.0, duration: 0.20)
                }
                KeyframeTrack(\.offsetY) {
                    LinearKeyframe(4.0, duration: 0.001)
                    SpringKeyframe(0.0, duration: 0.24, spring: Spring(response: 0.24, dampingRatio: 0.88))
                }
            }
            .onChange(of: trigger) { _, _ in
                guard !disabled else { return }
                settleNonce &+= 1
            }
    }
}

public extension View {
    /// Applies the unified pure-GPU 240ms sidebar filter settle whenever `trigger` changes.
    func studioSidebarFilterSettle<Trigger: Equatable>(
        trigger: Trigger,
        reduceMotion: Bool = false
    ) -> some View {
        modifier(StudioSidebarFilterSettleModifier(trigger: trigger, reduceMotion: reduceMotion))
    }
}

// MARK: - Wave 29 Unified Signature Bookmark System (`精读` & `Hackage`)

/// Shared bookmark choreography tokens (`scale 1.28→0.90→1.05→1.0`, `rotation -8°→+4°→0°`, 0.30s).
public enum StudioBookmarkMotion {
    public static let duration: Double = 0.30
    public static let peakScale: CGFloat = 1.28
    public static let squashScale: CGFloat = 0.90
    public static let settleScale: CGFloat = 1.05
    public static let leftTiltDegrees: Double = -8.0
    public static let rightTiltDegrees: Double = 4.0
    public static let stateSpring: Animation = .spring(response: 0.28, dampingFraction: 0.80)
}

private struct StudioBookmarkPopKeyframe {
    var scale: CGFloat = 1.0
    var rotationDegrees: Double = 0.0
}

private struct StudioBookmarkPopModifier: ViewModifier {
    let trigger: Int
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        content.keyframeAnimator(
            initialValue: StudioBookmarkPopKeyframe(),
            trigger: reduceMotion ? 0 : trigger
        ) { view, frame in
            view
                .scaleEffect(frame.scale)
                .rotationEffect(.degrees(frame.rotationDegrees))
        } keyframes: { _ in
            KeyframeTrack(\.scale) {
                CubicKeyframe(StudioBookmarkMotion.peakScale, duration: 0.09)
                CubicKeyframe(StudioBookmarkMotion.squashScale, duration: 0.08)
                CubicKeyframe(StudioBookmarkMotion.settleScale, duration: 0.07)
                CubicKeyframe(1.0, duration: 0.06)
            }
            KeyframeTrack(\.rotationDegrees) {
                CubicKeyframe(StudioBookmarkMotion.leftTiltDegrees, duration: 0.09)
                CubicKeyframe(StudioBookmarkMotion.rightTiltDegrees, duration: 0.08)
                CubicKeyframe(0.0, duration: 0.13)
            }
        }
    }
}

public extension View {
    /// Applies the unified 4-keyframe pure-GPU bookmark pop + tilt (`0.30s`) whenever `trigger` increments.
    func studioBookmarkPop(trigger: Int, reduceMotion: Bool = false) -> some View {
        modifier(StudioBookmarkPopModifier(trigger: trigger, reduceMotion: reduceMotion))
    }
}

/// Unified bookmark HUD helper guaranteeing `.vermilion` tone, `bookmark.fill` on add, and `bookmark.slash` on remove.
@MainActor
public enum StudioBookmarkFeedback {
    public static func showHud(
        store: AppStateStore,
        isBookmarked: Bool,
        addedMessage: String = "已加入收藏",
        removedMessage: String = "已取消收藏",
        badge: String? = nil
    ) {
        store.showHud(
            icon: isBookmarked ? "bookmark.fill" : "bookmark.slash",
            message: isBookmarked ? addedMessage : removedMessage,
            badge: badge,
            tone: .vermilion
        )
    }
}

/// Shared vermilion bookmark glyph with pure-GPU 4-keyframe pop+tilt on `false → true` (for Reader & Hackage sidebar rows).
public struct StudioBookmarkGlyph: View {
    @Environment(\.editorialPalette) private var palette

    public let isBookmarked: Bool
    public var size: CGFloat
    public var reduceMotion: Bool
    public var showWhenUnbookmarked: Bool
    public var bounceTrigger: Int

    @State private var popNonce: Int = 0

    public init(
        isBookmarked: Bool = true,
        size: CGFloat = 11,
        reduceMotion: Bool = false,
        showWhenUnbookmarked: Bool = false,
        bounceTrigger: Int = 0
    ) {
        self.isBookmarked = isBookmarked
        self.size = size
        self.reduceMotion = reduceMotion
        self.showWhenUnbookmarked = showWhenUnbookmarked
        self.bounceTrigger = bounceTrigger
    }

    public var body: some View {
        if isBookmarked || showWhenUnbookmarked {
            Image(systemName: isBookmarked ? "bookmark.fill" : "bookmark")
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(isBookmarked ? palette.vermilion : palette.secondaryInk)
                .contentTransition(.symbolEffect(.replace))
                .symbolEffectsRemoved(reduceMotion)
                .studioBookmarkPop(trigger: popNonce &+ bounceTrigger, reduceMotion: reduceMotion)
                .onChange(of: isBookmarked) { oldValue, newValue in
                    if !oldValue && newValue {
                        popNonce &+= 1
                    }
                }
                .accessibilityHidden(true)
        }
    }
}

/// Presentation style for `StudioBookmarkButton`.
public enum StudioBookmarkButtonStyle: Equatable, Sendable {
    /// `36×36pt` circle inside a `44×44pt` HIG hit target (Hackage detail headers).
    case circle
    /// Compact capsule pill with label (Reader folio popover).
    case pill(title: String)
}

/// Unified vermilion bookmark button with 4-keyframe pop+tilt on `false → true`, `.symbolEffect(.replace)`,
/// and built-in `StudioHaptics.tap()`.
public struct StudioBookmarkButton: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var envReduceMotion

    public let isBookmarked: Bool
    public let style: StudioBookmarkButtonStyle
    public var accessibilityItemName: String?
    public var reduceMotion: Bool?
    public let action: () -> Void

    @State private var popNonce: Int = 0

    public init(
        isBookmarked: Bool,
        style: StudioBookmarkButtonStyle = .circle,
        accessibilityItemName: String? = nil,
        reduceMotion: Bool? = nil,
        action: @escaping () -> Void
    ) {
        self.isBookmarked = isBookmarked
        self.style = style
        self.accessibilityItemName = accessibilityItemName
        self.reduceMotion = reduceMotion
        self.action = action
    }

    private var resolvedAccessibilityLabel: String {
        if let name = accessibilityItemName, !name.isEmpty {
            return isBookmarked ? "取消收藏 \(name)" : "收藏 \(name)"
        }
        switch style {
        case .circle:
            return isBookmarked ? "取消收藏" : "收藏"
        case .pill(let title):
            return title
        }
    }

    public var body: some View {
        let effectiveReduceMotion = reduceMotion ?? envReduceMotion
        let toggleSpring: Animation? = effectiveReduceMotion ? nil : StudioBookmarkMotion.stateSpring
        let activeBorder = palette.vermilion.opacity(palette.isHighContrast ? 0.72 : 0.34)

        Button {
            StudioHaptics.tap()
            action()
        } label: {
            switch style {
            case .circle:
                Image(systemName: isBookmarked ? "bookmark.fill" : "bookmark")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(isBookmarked ? palette.vermilion : palette.secondaryInk)
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffectsRemoved(effectiveReduceMotion)
                    .studioBookmarkPop(trigger: popNonce, reduceMotion: effectiveReduceMotion)
                    .frame(width: 36, height: 36)
                    .background(
                        Circle()
                            .fill(isBookmarked ? palette.vermilionTint : palette.folio)
                            .animation(toggleSpring, value: isBookmarked)
                    )
                    .overlay(
                        Circle()
                            .strokeBorder(
                                isBookmarked ? activeBorder : (palette.isHighContrast ? palette.structuralRule : palette.hairline),
                                lineWidth: palette.isHighContrast ? 1.0 : 0.5
                            )
                            .animation(toggleSpring, value: isBookmarked)
                    )
                    .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Circle())

            case .pill(let title):
                HStack(spacing: 6) {
                    Image(systemName: isBookmarked ? "bookmark.fill" : "bookmark")
                        .font(.system(size: 12.5, weight: .semibold))
                        .contentTransition(.symbolEffect(.replace))
                        .symbolEffectsRemoved(effectiveReduceMotion)
                        .studioBookmarkPop(trigger: popNonce, reduceMotion: effectiveReduceMotion)

                    Text(title)
                        .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                        .lineLimit(1)
                }
                .foregroundStyle(isBookmarked ? palette.vermilion : palette.secondaryInk)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .frame(minHeight: 36)
                .background(
                    Capsule(style: .continuous)
                        .fill(isBookmarked ? palette.vermilionTint : palette.folio)
                        .animation(toggleSpring, value: isBookmarked)
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(
                            isBookmarked ? activeBorder : (palette.isHighContrast ? palette.structuralRule : palette.hairline),
                            lineWidth: palette.isHighContrast ? 1.0 : 0.5
                        )
                        .animation(toggleSpring, value: isBookmarked)
                )
                .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Capsule())
            }
        }
        .buttonStyle(
            StudioLiteTactileButtonStyle(
                reduceMotion: effectiveReduceMotion,
                pressedScale: style == .circle ? 0.92 : 0.96,
                pressedOpacity: style == .circle ? 0.86 : 0.88
            )
        )
        .hoverEffect(.highlight)
        .onChange(of: isBookmarked) { oldValue, newValue in
            if !oldValue && newValue {
                popNonce &+= 1
            }
        }
        .accessibilityLabel(resolvedAccessibilityLabel)
        .accessibilityAddTraits(isBookmarked ? .isSelected : [])
    }
}

// MARK: - Wave 29 Unified Reset, Disclosure Chip, Cross-Link Pill & Share Sheet Primitives

/// Unified reset button across all 5 workspaces (`EditorialOutlineButtonStyle(compact: true)`,
/// `.symbolEffect(.bounce)`, unified `0.42` disabled opacity, and `StudioHaptics.tap()`).
public struct StudioResetButton: View {
    @Environment(\.accessibilityReduceMotion) private var envReduceMotion

    public let title: String?
    public let isDisabled: Bool
    public let reduceMotion: Bool
    public var tint: Color?
    public var accessibilityLabelText: String?
    public let action: () -> Void

    @State private var bounceNonce: Int = 0

    public init(
        title: String? = nil,
        isDisabled: Bool = false,
        reduceMotion: Bool = false,
        tint: Color? = nil,
        accessibilityLabel: String? = nil,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.isDisabled = isDisabled
        self.reduceMotion = reduceMotion
        self.tint = tint
        self.accessibilityLabelText = accessibilityLabel
        self.action = action
    }

    public var body: some View {
        let effectiveReduceMotion = reduceMotion || envReduceMotion

        Button {
            StudioHaptics.tap()
            bounceNonce &+= 1
            action()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 12.5, weight: .semibold))
                    .symbolEffect(.bounce, value: bounceNonce)
                    .symbolEffectsRemoved(effectiveReduceMotion)

                if let title, !title.isEmpty {
                    Text(title)
                        .lineLimit(1)
                }
            }
        }
        .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: tint))
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.42 : 1.0)
        .accessibilityLabel(accessibilityLabelText ?? ((title?.isEmpty == false) ? title! : "重置"))
    }
}

/// Unified Capsule disclosure chip (`minHeight: 44`, `StudioLiteTactileButtonStyle`,
/// rotating `EditorialDisclosureChevron`, and `StudioHaptics.selection()`).
public struct StudioDisclosureChip: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var envReduceMotion

    public let title: String
    public var expandedTitle: String?
    public var systemImage: String?
    @Binding public var isExpanded: Bool
    public var tint: Color?
    public var reduceMotion: Bool?
    public var onToggle: ((Bool) -> Void)?

    public init(
        title: String,
        expandedTitle: String? = nil,
        systemImage: String? = nil,
        isExpanded: Binding<Bool>,
        tint: Color? = nil,
        reduceMotion: Bool? = nil,
        onToggle: ((Bool) -> Void)? = nil
    ) {
        self.title = title
        self.expandedTitle = expandedTitle
        self.systemImage = systemImage
        self._isExpanded = isExpanded
        self.tint = tint
        self.reduceMotion = reduceMotion
        self.onToggle = onToggle
    }

    public var body: some View {
        let effectiveReduceMotion = reduceMotion ?? envReduceMotion
        let activeTint = tint ?? palette.accent
        let fg = isExpanded ? activeTint : (tint ?? palette.secondaryInk)
        let fillColor = isExpanded
            ? activeTint.opacity(palette.isDark ? 0.16 : 0.10)
            : palette.folio
        let borderColor = isExpanded
            ? activeTint.opacity(palette.isHighContrast ? 0.68 : 0.30)
            : (palette.isHighContrast ? palette.structuralRule : palette.hairline)
        let displayTitle = (isExpanded ? expandedTitle : nil) ?? title

        Button {
            StudioHaptics.selection()
            if effectiveReduceMotion {
                isExpanded.toggle()
            } else {
                withAnimation(EditorialMotion.disclosure) {
                    isExpanded.toggle()
                }
            }
            onToggle?(isExpanded)
        } label: {
            HStack(spacing: 6) {
                if let systemImage, !systemImage.isEmpty {
                    Image(systemName: systemImage)
                        .font(.system(size: 12, weight: .semibold))
                }

                Text(displayTitle)
                    .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                    .lineLimit(1)

                EditorialDisclosureChevron(isExpanded: isExpanded, tint: fg)
            }
            .foregroundStyle(fg)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .frame(minHeight: 36)
            .background(
                Capsule(style: .continuous)
                    .fill(fillColor)
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(borderColor, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
            )
            .frame(minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Capsule())
        }
        .buttonStyle(
            StudioLiteTactileButtonStyle(
                reduceMotion: effectiveReduceMotion,
                pressedScale: 0.96,
                pressedOpacity: 0.88
            )
        )
        .hoverEffect(.highlight)
        .accessibilityAddTraits(isExpanded ? .isSelected : [])
    }
}

/// Destination workspace category for `StudioCrossLinkPill`.
public enum StudioCrossLinkDestination: String, CaseIterable, Equatable, Hashable, Sendable {
    case chapter
    case hackage
    case typeclass
    case reduction
    case playground
    case pattern

    public var systemImage: String {
        switch self {
        case .chapter: return "book.closed"
        case .hackage: return "books.vertical"
        case .typeclass: return "point.3.connected.trianglepath.dotted"
        case .reduction: return "arrow.triangle.branch"
        case .playground: return "slider.horizontal.3"
        case .pattern: return "square.stack.3d.up"
        }
    }
}

/// Visual hierarchy level for `StudioCrossLinkPill`.
public enum StudioCrossLinkProminence: String, Equatable, Hashable, Sendable {
    case primary
    case secondary
    case subtle
}

/// Unified cross-module navigation pill (leading destination glyph, consistent trailing `arrow.up.right`,
/// guaranteed `44pt` HIG hit target, and built-in `StudioHaptics.tap()`).
public struct StudioCrossLinkPill: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var envReduceMotion

    public let destination: StudioCrossLinkDestination
    public let title: String
    public let prominence: StudioCrossLinkProminence
    public let reduceMotion: Bool
    public var tint: Color?
    public let action: () -> Void

    public init(
        destination: StudioCrossLinkDestination,
        title: String,
        prominence: StudioCrossLinkProminence = .secondary,
        reduceMotion: Bool = false,
        tint: Color? = nil,
        action: @escaping () -> Void
    ) {
        self.destination = destination
        self.title = title
        self.prominence = prominence
        self.reduceMotion = reduceMotion
        self.tint = tint
        self.action = action
    }

    public var body: some View {
        let effectiveReduceMotion = reduceMotion || envReduceMotion

        switch prominence {
        case .primary:
            Button {
                StudioHaptics.tap()
                action()
            } label: {
                pillLabel(arrowOpacity: 0.90)
            }
            .buttonStyle(EditorialPrimaryButtonStyle(compact: true))

        case .secondary:
            Button {
                StudioHaptics.tap()
                action()
            } label: {
                pillLabel(arrowOpacity: 0.72)
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: tint))

        case .subtle:
            let fg = tint ?? palette.secondaryInk
            Button {
                StudioHaptics.tap()
                action()
            } label: {
                pillLabel(arrowOpacity: 0.68)
                    .font(EditorialFonts.scaled(12.5, weight: .medium, scale: fontScale))
                    .foregroundStyle(fg)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .frame(minHeight: 36)
                    .background(
                        Capsule(style: .continuous)
                            .fill(tint?.opacity(0.11) ?? palette.folio)
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(
                                palette.isHighContrast ? (tint ?? palette.structuralRule) : palette.hairline,
                                lineWidth: palette.isHighContrast ? 1.0 : 0.5
                            )
                    )
                    .frame(minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Capsule())
            }
            .buttonStyle(
                StudioLiteTactileButtonStyle(
                    reduceMotion: effectiveReduceMotion,
                    pressedScale: 0.96,
                    pressedOpacity: 0.88
                )
            )
            .hoverEffect(.highlight)
        }
    }

    private func pillLabel(arrowOpacity: Double) -> some View {
        HStack(spacing: 6) {
            Image(systemName: destination.systemImage)
                .font(.system(size: 12, weight: .semibold))
                .accessibilityHidden(true)

            Text(title)
                .font(EditorialFonts.scaled(12.5, weight: prominence == .primary ? .semibold : .medium, scale: fontScale))
                .lineLimit(1)

            Image(systemName: "arrow.up.right")
                .font(.system(size: 10, weight: .semibold))
                .opacity(arrowOpacity)
                .accessibilityHidden(true)
        }
    }
}

/// Unified UIKit `UIActivityViewController` wrapper replacing feature-local `ActivityShareSheet` and `StudioWAVShareSheet`.
public struct StudioActivityShareSheet: UIViewControllerRepresentable {
    public let items: [Any]
    public var excludedActivityTypes: [UIActivity.ActivityType]?

    public init(
        items: [Any],
        excludedActivityTypes: [UIActivity.ActivityType]? = nil
    ) {
        self.items = items
        self.excludedActivityTypes = excludedActivityTypes
    }

    public init(
        url: URL,
        excludedActivityTypes: [UIActivity.ActivityType]? = nil
    ) {
        self.items = [url]
        self.excludedActivityTypes = excludedActivityTypes
    }

    public func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        controller.excludedActivityTypes = excludedActivityTypes
        return controller
    }

    public func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
