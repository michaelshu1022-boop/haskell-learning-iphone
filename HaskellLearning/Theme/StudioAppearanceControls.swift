import SwiftUI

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
        let base = StudioAppearancePopover.fixedHeight(
            showsFocusToggle: store.activeMode == .reader && horizontalSizeClass == .regular
        )
        return (base * max(1, store.effectiveFontScale.scaleMultiplier)).rounded()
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
                store.isAppearancePopoverPresented = willPresent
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
        .accessibilityValue("\(store.readerAppearance.displayName)，字号\(store.readerFontScale.displayName)")
        .accessibilityHint("选择跟随系统、柔白或墨夜外观，调节全局字号、开启专注阅读或管理灵动岛进度显示")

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
                    .environment(\.studioFontScale, store.effectiveFontScale)
                    .environment(\.horizontalSizeClass, horizontalSizeClass)
                    .preferredColorScheme(store.resolvedColorScheme)
                    .cappingNativeTextStyles()
                    .presentationDetents([.height(StudioAppearancePopover.sheetHeight(for: store.effectiveFontScale))])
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
                    .environment(\.studioFontScale, store.effectiveFontScale)
                    .environment(\.horizontalSizeClass, horizontalSizeClass)
                    .preferredColorScheme(store.resolvedColorScheme)
                    .cappingNativeTextStyles()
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
struct StudioFontScaleSlidingThumb: View, Animatable {
    var normalizedIndex: CGFloat
    let slotCount: Int
    let fillColor: Color
    let borderColor: Color
    let isDark: Bool
    let isHighContrast: Bool

    init(
        normalizedIndex: CGFloat,
        slotCount: Int,
        fillColor: Color,
        borderColor: Color,
        isDark: Bool,
        isHighContrast: Bool
    ) {
        self.normalizedIndex = normalizedIndex
        self.slotCount = slotCount
        self.fillColor = fillColor
        self.borderColor = borderColor
        self.isDark = isDark
        self.isHighContrast = isHighContrast
    }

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
struct StudioPopoverControlButtonStyle: ButtonStyle {
    init() {}

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.78 : 1.0)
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
