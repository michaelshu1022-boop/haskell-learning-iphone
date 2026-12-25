import SwiftUI

// MARK: - 120fps Pure-GPU Liquid Segmented Thumb & Interactive Scrub Physics

/// Pure-GPU `Animatable` liquid-stretch sliding capsule thumb for `StudioLiquidSegmentedControl`.
/// Physically elongates along velocity (`scaleX` up to `1.14`, `scaleY` down to `0.94`) during
/// both tap-flight glides and interactive finger drag-scrubbing, settling crisply back to `1.0`.
struct StudioLiquidSegmentedThumb: View, Animatable {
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

    init(
        centerX: CGFloat,
        width: CGFloat,
        stretchFactor: CGFloat,
        height: CGFloat,
        travelFromX: CGFloat,
        travelToX: CGFloat,
        fillColor: Color,
        borderColor: Color,
        isDark: Bool,
        isHighContrast: Bool,
        reduceMotion: Bool
    ) {
        self.centerX = centerX
        self.width = width
        self.stretchFactor = stretchFactor
        self.height = height
        self.travelFromX = travelFromX
        self.travelToX = travelToX
        self.fillColor = fillColor
        self.borderColor = borderColor
        self.isDark = isDark
        self.isHighContrast = isHighContrast
        self.reduceMotion = reduceMotion
    }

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

extension StudioLiquidSegmentedControl {
    // MARK: - Unified Tap + 1:1 Interactive Finger Drag-Scrub Gesture

    var liquidScrubGesture: some Gesture {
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

    func commitSelection(_ targetOption: Option, fromScrub: Bool) {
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

    func resolvedRect(for option: Option, trackWidth: CGFloat) -> CGRect {
        if let measured = segmentRects[option.id], measured.width > 1 {
            return measured
        }
        return fallbackRect(for: option, trackWidth: trackWidth)
    }

    func updateTrackWidthIfNeeded(_ width: CGFloat) {
        guard width >= 1, !isScrubbing else { return }
        guard abs(measuredTrackWidth - width) >= 0.5 else { return }
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            measuredTrackWidth = width
        }
    }

    func updateMeasuredRectIfNeeded(id: Option.ID, snapshot: StudioLiquidSegmentRectSnapshot) {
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
