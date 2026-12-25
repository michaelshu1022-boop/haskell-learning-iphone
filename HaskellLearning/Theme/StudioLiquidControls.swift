import SwiftUI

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

struct OptionalAccessibilityIdentifierModifier: ViewModifier {
    let identifier: String?

    init(identifier: String?) {
        self.identifier = identifier
    }

    func body(content: Content) -> some View {
        if let identifier, !identifier.isEmpty {
            content.accessibilityIdentifier(identifier)
        } else {
            content
        }
    }
}

// MARK: - 120fps Pure-GPU Liquid Sub-Tab Controls (Zero matchedGeometryEffect)

struct StudioLiquidSegmentRectSnapshot: Equatable {
    let minX: CGFloat
    let width: CGFloat

    init(minX: CGFloat, width: CGFloat) {
        self.minX = minX
        self.width = width
    }
}

/// 120fps pure-GPU liquid-stretch segmented sub-tab control matching `StudioModeSwitcherCapsule`.
/// Supports instant tap-flight glide AND 1:1 interactive finger drag-scrubbing with rubber-band
/// edge resistance, boundary haptic ticks (`UISelectionFeedbackGenerator`), and decoupled
/// non-animated downstream `onSelect` dispatch so heavy `List`/detail mutations never hitch the pill.
public struct StudioLiquidSegmentedControl<Option: Hashable & Identifiable>: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let options: [Option]
    public let selection: Option
    public let style: StudioSegmentedControlStyle
    public let accessibilityTitle: String?
    private let titleProvider: (Option) -> String
    private let systemImageProvider: ((Option) -> String?)?
    private let badgeProvider: ((Option) -> String?)?
    private let accessibilityIdProvider: ((Option) -> String)?
    let onSelect: (Option) -> Void

    static var trackPadding: CGFloat { 3 }
    static var segmentSpacing: CGFloat { 2 }
    var pillHeight: CGFloat { style == .fullWidth ? 34 : 30 }
    private var segmentHorizontalPadding: CGFloat { style == .fullWidth ? 10 : 12 }
    private var segmentFontBaseSize: CGFloat { style == .fullWidth ? 13 : 12.5 }
    static var liquidSpring: Animation { .interactiveSpring(response: 0.30, dampingFraction: 0.80) }
    static var scrubSpring: Animation { .interactiveSpring(response: 0.12, dampingFraction: 0.85) }

    private struct ThumbAnimKey: Equatable {
        let selectionId: Option.ID
        let isScrubbing: Bool
        let dragCenterX: CGFloat
        let dragWidth: CGFloat
        let dragStretch: CGFloat
    }

    @State var visualSelection: Option
    @State var trackSpaceId: UUID = UUID()
    @State var segmentRects: [Option.ID: CGRect] = [:]
    @State var measuredTrackWidth: CGFloat = 0

    // Interactive drag-scrub & tap-flight physics state
    @State var isScrubbing: Bool = false
    @State var scrubbingOption: Option? = nil
    @State var pressedOption: Option? = nil
    @State var dragStartLocation: CGPoint? = nil
    @State var dragCancelledByVerticalScroll: Bool = false
    @State var dragCenterX: CGFloat = 0
    @State var dragWidth: CGFloat = 64
    @State var dragStretch: CGFloat = 0
    @State var lastDragSampleX: CGFloat = 0
    @State var lastDragSampleTime: TimeInterval = 0
    @State var travelFromX: CGFloat = 0
    @State var travelToX: CGFloat = 0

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
        _ = thumbAnimKey
        return GeometryReader { proxy in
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
            }
        }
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
}
