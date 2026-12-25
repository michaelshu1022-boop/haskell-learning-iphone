import SwiftUI

// MARK: - 120fps Liquid-Stretch Interactive Mode Switcher Capsule (Pure GPU, Zero matchedGeometryEffect)

private struct StudioSegmentGeometrySnapshot: Equatable {
    let minX: Int
    let width: Int
}

struct StudioModeSwitcherCapsule: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    let activeMode: AppMode
    let onScrubStateChange: (Bool) -> Void
    let onSelect: (AppMode) -> Void

    private static let trackSpaceName = "studioModeCapsuleTrack"
    private static let trackHorizontalPadding: CGFloat = 3
    private static let segmentSpacing: CGFloat = 2
    private static let pillHeight: CGFloat = 34
    private static let liquidSpring: Animation = .spring(response: 0.28, dampingFraction: 0.78)
    private static let scrubSpring: Animation = .interactiveSpring(response: 0.13, dampingFraction: 0.84)

    @State private var displayedMode: AppMode
    @State private var segmentRects: [AppMode: CGRect] = [:]
    @State private var measuredTrackWidth: CGFloat = 0

    // Interactive drag-scrub & tap-flight physics state
    @State private var isScrubbing: Bool = false
    @State private var scrubbingMode: AppMode? = nil
    @State private var pressedMode: AppMode? = nil
    @State private var dragStartX: CGFloat? = nil
    @State private var dragCenterX: CGFloat = 0
    @State private var dragWidth: CGFloat = 58
    @State private var dragStretch: CGFloat = 0
    @State private var lastDragSampleX: CGFloat = 0
    @State private var lastDragSampleTime: TimeInterval = 0
    @State private var travelFromX: CGFloat = 0
    @State private var travelToX: CGFloat = 0

    init(
        activeMode: AppMode,
        onScrubStateChange: @escaping (Bool) -> Void = { _ in },
        onSelect: @escaping (AppMode) -> Void
    ) {
        self.activeMode = activeMode
        self.onScrubStateChange = onScrubStateChange
        self.onSelect = onSelect
        self._displayedMode = State(initialValue: activeMode)
    }

    private var highlightedMode: AppMode {
        isScrubbing ? (scrubbingMode ?? displayedMode) : displayedMode
    }

    var body: some View {
        capsuleSurface
            .accessibilityElement(children: .contain)
            .onChange(of: activeMode) { _, newMode in
                guard !isScrubbing, displayedMode != newMode else { return }
                let fromRect = resolvedRect(for: displayedMode)
                let toRect = resolvedRect(for: newMode)
                travelFromX = fromRect.midX
                travelToX = toRect.midX
                if reduceMotion {
                    displayedMode = newMode
                } else {
                    withAnimation(Self.liquidSpring) {
                        displayedMode = newMode
                    }
                }
            }
            .onDisappear {
                if isScrubbing {
                    isScrubbing = false
                    onScrubStateChange(false)
                }
            }
    }

    @ViewBuilder
    private var capsuleSurface: some View {
        let restingRect = resolvedRect(for: displayedMode)
        let thumbCenterX = isScrubbing ? dragCenterX : restingRect.midX
        let thumbWidth = isScrubbing ? dragWidth : restingRect.width
        let thumbStretch = isScrubbing ? dragStretch : 0

        let strip = ZStack(alignment: .leading) {
            LiquidPillThumb(
                centerX: thumbCenterX,
                width: thumbWidth,
                stretchFactor: thumbStretch,
                height: Self.pillHeight,
                travelFromX: isScrubbing ? 0 : travelFromX,
                travelToX: isScrubbing ? 0 : travelToX,
                accentColor: palette.accent,
                isDark: palette.isDark,
                reduceMotion: reduceMotion
            )

            HStack(spacing: Self.segmentSpacing) {
                ForEach(AppMode.allCases) { mode in
                    segmentLabel(for: mode)
                }
            }
            .padding(.horizontal, Self.trackHorizontalPadding)
            .onGeometryChange(for: Int.self) { proxy in
                Int(proxy.size.width.rounded())
            } action: { roundedWidth in
                updateTrackWidthIfNeeded(CGFloat(roundedWidth))
            }
        }
        .fixedSize(horizontal: true, vertical: false)
        .contentShape(Capsule())
        .highPriorityGesture(liquidScrubGesture)
        .coordinateSpace(name: Self.trackSpaceName)

        if #available(iOS 26.0, *) {
            strip
                .glassEffect(.regular.interactive(), in: Capsule())
        } else {
            // Opaque sculpted studio capsule on iPadOS 17: preserves the crisp Apple Design Award
            // floating bar without forcing a live CABackdropLayer blur over scrolling content on A10X.
            let capsuleFill = palette.isDark ? palette.codeHeader : palette.sidebarBackground
            strip
                .background(
                    Capsule()
                        .fill(capsuleFill)
                )
                .overlay(
                    Capsule()
                        .strokeBorder(
                            palette.isHighContrast ? palette.structuralRule : palette.hairline,
                            lineWidth: palette.isHighContrast ? 1.0 : 0.5
                        )
                )
                .studioTopHighlight(cornerRadius: StudioRadius.pill, palette: palette)
        }
    }

    private func segmentLabel(for mode: AppMode) -> some View {
        let isHighlighted = highlightedMode == mode
        let isPressed = !isScrubbing && pressedMode == mode && !isHighlighted

        return ZStack {
            // Invisible semibold reference locks exact horizontal width so tapping any tab
            // causes 0.0pt shift and zero UINavigationBar toolbar relayout.
            Text(mode.shortTitle)
                .font(.subheadline)
                .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold))
                .lineLimit(1)
                .opacity(0)
                .accessibilityHidden(true)

            Text(mode.shortTitle)
                .font(.subheadline)
                .fontWeight(EditorialFonts.weight(
                    for: legibilityWeight,
                    regular: isHighlighted ? .semibold : .medium,
                    bold: .bold
                ))
                .lineLimit(1)
        }
        .foregroundStyle(isHighlighted ? palette.accentForeground : palette.secondaryInk)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: isHighlighted)
        .padding(.horizontal, 12)
        .frame(minWidth: Self.calibratedFallbackWidth(for: mode), minHeight: 36)
        .background {
            if isPressed {
                Capsule()
                    .fill(palette.linen.opacity(0.65))
                    .frame(height: Self.pillHeight)
            }
        }
        .onGeometryChange(for: StudioSegmentGeometrySnapshot.self) { proxy in
            let frame = proxy.frame(in: .named(Self.trackSpaceName))
            return StudioSegmentGeometrySnapshot(
                minX: Int(frame.minX.rounded()),
                width: Int(frame.width.rounded())
            )
        } action: { snapshot in
            updateMeasuredRectIfNeeded(mode: mode, snapshot: snapshot)
        }
        .scaleEffect(reduceMotion ? 1.0 : (isPressed ? 0.96 : 1.0))
        .animation(
            EditorialMotion.resolve(EditorialMotion.tactilePress, reduceMotion: reduceMotion),
            value: isPressed
        )
        .padding(.vertical, 4)
        .frame(minHeight: EditorialMetrics.minTapTarget)
        .contentShape(Capsule())
        .hoverEffect(.highlight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(mode.title)
        .accessibilityIdentifier("studioModeTab_\(mode.rawValue)")
        .accessibilityAddTraits(displayedMode == mode ? [.isButton, .isSelected] : [.isButton])
        .accessibilityAction {
            commitSelection(mode, fromScrub: false)
        }
    }

    // MARK: - Unified Tap + 1:1 Interactive Finger Drag-Scrub Gesture

    private var liquidScrubGesture: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.trackSpaceName))
            .onChanged { value in
                let x = value.location.x
                let now = value.time.timeIntervalSinceReferenceDate

                if dragStartX == nil {
                    dragStartX = value.startLocation.x
                    lastDragSampleX = x
                    lastDragSampleTime = now
                    pressedMode = mode(atX: value.startLocation.x)
                }

                let startX = dragStartX ?? value.startLocation.x
                let travel = abs(x - startX)
                let startMode = mode(atX: startX)
                let currentMode = mode(atX: x)

                if !isScrubbing && (travel > 7.0 || currentMode != startMode) {
                    let initialRect = resolvedRect(for: displayedMode)
                    dragCenterX = initialRect.midX
                    dragWidth = initialRect.width
                    scrubbingMode = displayedMode
                    pressedMode = nil
                    isScrubbing = true
                    onScrubStateChange(true)
                }

                guard isScrubbing else { return }

                let dt = max(now - lastDragSampleTime, 1.0 / 240.0)
                let instantSpeed = abs(x - lastDragSampleX) / CGFloat(dt)
                lastDragSampleX = x
                lastDragSampleTime = now

                let clamped = clampedThumbPosition(forFingerX: x)
                let velocityStretch = min(instantSpeed / 820.0, 1.0)
                let edgeStretch = clamped.overshootRatio * 0.65
                let nextStretch = reduceMotion ? 0 : min(max(0.28, max(velocityStretch, edgeStretch)), 1.0)

                if currentMode != scrubbingMode {
                    scrubbingMode = currentMode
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
            .onEnded { value in
                let wasScrubbing = isScrubbing
                let finalMode = wasScrubbing
                    ? (scrubbingMode ?? mode(atX: value.location.x))
                    : mode(atX: value.location.x)

                dragStartX = nil
                pressedMode = nil
                scrubbingMode = nil

                if wasScrubbing {
                    onScrubStateChange(false)
                }
                commitSelection(finalMode, fromScrub: wasScrubbing)
            }
    }

    private func commitSelection(_ targetMode: AppMode, fromScrub: Bool) {
        let targetRect = resolvedRect(for: targetMode)

        if fromScrub {
            let startX = dragCenterX
            travelFromX = startX
            travelToX = targetRect.midX

            if reduceMotion {
                isScrubbing = false
                dragStretch = 0
                displayedMode = targetMode
            } else {
                withAnimation(Self.liquidSpring) {
                    isScrubbing = false
                    dragStretch = 0
                    displayedMode = targetMode
                }
            }
            onSelect(targetMode)
            return
        }

        // Single tap: immediate haptic + 120fps liquid stretch glide on Frame 1.
        if displayedMode != targetMode {
            StudioHaptics.selection()
            let fromRect = resolvedRect(for: displayedMode)
            travelFromX = fromRect.midX
            travelToX = targetRect.midX

            if reduceMotion {
                displayedMode = targetMode
            } else {
                withAnimation(Self.liquidSpring) {
                    displayedMode = targetMode
                }
            }
        }
        onSelect(targetMode)
    }

    // MARK: - Calibrated Segment Geometry & Rubber-Band Helpers

    private static func calibratedFallbackWidth(for mode: AppMode) -> CGFloat {
        switch mode {
        case .hackage:
            return 84
        case .reader, .reduction, .typeclass, .patterns:
            return 58
        }
    }

    private func fallbackRect(for mode: AppMode) -> CGRect {
        var x: CGFloat = Self.trackHorizontalPadding
        for candidate in AppMode.allCases {
            let w = Self.calibratedFallbackWidth(for: candidate)
            if candidate == mode {
                return CGRect(x: x, y: 0, width: w, height: EditorialMetrics.minTapTarget)
            }
            x += w + Self.segmentSpacing
        }
        return CGRect(x: Self.trackHorizontalPadding, y: 0, width: 58, height: EditorialMetrics.minTapTarget)
    }

    private func resolvedRect(for mode: AppMode) -> CGRect {
        if let measured = segmentRects[mode], measured.width > 1 {
            return measured
        }
        return fallbackRect(for: mode)
    }

    private func updateTrackWidthIfNeeded(_ width: CGFloat) {
        guard width >= 1, !isScrubbing else { return }
        guard abs(measuredTrackWidth - width) >= 1.0 else { return }
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            measuredTrackWidth = width
        }
    }

    private func updateMeasuredRectIfNeeded(
        mode: AppMode,
        snapshot: StudioSegmentGeometrySnapshot
    ) {
        guard !isScrubbing, snapshot.width >= 1 else { return }
        let measured = CGRect(
            x: CGFloat(snapshot.minX),
            y: 0,
            width: CGFloat(snapshot.width),
            height: EditorialMetrics.minTapTarget
        )
        let baseline = segmentRects[mode] ?? fallbackRect(for: mode)
        guard abs(baseline.minX - measured.minX) >= 1.0 || abs(baseline.width - measured.width) >= 1.0 else {
            return
        }
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            segmentRects[mode] = measured
        }
    }

    private func mode(atX x: CGFloat) -> AppMode {
        let modes = AppMode.allCases
        guard let first = modes.first, let last = modes.last else { return displayedMode }
        if x <= resolvedRect(for: first).maxX { return first }
        if x >= resolvedRect(for: last).minX { return last }

        var nearest = displayedMode
        var bestDistance = CGFloat.greatestFiniteMagnitude
        for candidate in modes {
            let rect = resolvedRect(for: candidate)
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
        let modes = AppMode.allCases
        guard let first = modes.first, let last = modes.last else {
            return (x, 0)
        }
        let minCenter = resolvedRect(for: first).midX
        let maxCenter = resolvedRect(for: last).midX
        let maxRubber: CGFloat = 9.0

        if x < minCenter {
            let excess = minCenter - x
            let damped = maxRubber * (1.0 - exp(-excess / 28.0))
            return (minCenter - damped, min(damped / maxRubber, 1.0))
        } else if x > maxCenter {
            let excess = x - maxCenter
            let damped = maxRubber * (1.0 - exp(-excess / 28.0))
            return (maxCenter + damped, min(damped / maxRubber, 1.0))
        }
        return (x, 0)
    }

    private func interpolatedWidth(atX x: CGFloat) -> CGFloat {
        let modes = AppMode.allCases
        guard let firstMode = modes.first else { return 58 }
        var prevRect = resolvedRect(for: firstMode)
        if x <= prevRect.midX { return prevRect.width }

        for idx in 1..<modes.count {
            let nextRect = resolvedRect(for: modes[idx])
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
