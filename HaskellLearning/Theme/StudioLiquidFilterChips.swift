import SwiftUI

// MARK: - 120fps Pure-GPU Liquid Filter Chip Bar (Zero matchedGeometryEffect)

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
