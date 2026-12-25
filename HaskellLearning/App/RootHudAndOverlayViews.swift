import SwiftUI

// MARK: - Scoped Appearance & Palette Providers (Zero Root Environment Fan-Out)

/// Injects live `\.editorialPalette` strictly into tiny shell chrome leaves (zero `studioFontScale` tracking).
struct LiveStudioPaletteProvider: ViewModifier {
    @Environment(AppStateStore.self) private var store
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    init() {}

    func body(content: Content) -> some View {
        let palette = EditorialPalette.forTheme(
            store.readerAppearance.theme,
            highContrast: colorSchemeContrast == .increased
        )
        content
            .environment(\.editorialPalette, palette)
    }
}

/// Injects both live `\.editorialPalette` and `\.studioFontScale` for Compact workspace & modal sheets.
struct LiveStudioAppearanceProvider: ViewModifier {
    @Environment(AppStateStore.self) private var store
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    init() {}

    func body(content: Content) -> some View {
        let palette = EditorialPalette.forTheme(
            store.readerAppearance.theme,
            highContrast: colorSchemeContrast == .increased
        )
        content
            .environment(\.editorialPalette, palette)
            .environment(\.studioFontScale, store.readerFontScale)
            .tint(palette.accent)
    }
}

// MARK: - Isolated Root Overlays & Loading Splash (Zero RootShellView Fan-Out)

/// Pre-instantiated floating Settings card overlay anchored at `.topTrailing` in `regularWorkspace`.
/// Keeps `StudioAppearancePopover(usesCardChrome: true)` mounted permanently (zero `if isPresented`
/// view-tree construction/teardown and zero `.clipShape` offscreen mask on tap!), toggling strictly
/// pure-GPU `.opacity` + `.scaleEffect(anchor: .topTrailing)` for sub-4ms open/close commits on A10X.
struct RootAppearancePopoverOverlay: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let overlaySpring: Animation = .spring(response: 0.20, dampingFraction: 0.86)

    init() {}

    private func dismiss() {
        guard store.isAppearancePopoverPresented else { return }
        store.isAppearancePopoverPresented = false
    }

    var body: some View {
        let isPresented = store.isAppearancePopoverPresented

        ZStack(alignment: .topTrailing) {
            Color.black.opacity(isPresented ? 0.001 : 0.0)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture {
                    dismiss()
                }
                .allowsHitTesting(isPresented)
                .accessibilityLabel("关闭设置")
                .accessibilityAddTraits(.isButton)
                .accessibilityHidden(!isPresented)

            StudioAppearancePopover(usesCardChrome: true)
                .padding(.top, 54)
                .padding(.trailing, 14)
                .scaleEffect(
                    reduceMotion ? 1.0 : (isPresented ? 1.0 : 0.94),
                    anchor: .topTrailing
                )
                .opacity(isPresented ? 1.0 : 0.0)
                .allowsHitTesting(isPresented)
                .accessibilityHidden(!isPresented)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        .allowsHitTesting(isPresented)
        .animation(
            EditorialMotion.resolve(Self.overlaySpring, reduceMotion: reduceMotion),
            value: isPresented
        )
        .onAppear {
            if store.debugShowAppearancePopover {
                store.debugShowAppearancePopover = false
                if !store.isAppearancePopoverPresented {
                    store.isAppearancePopoverPresented = true
                }
            }
        }
        .onChange(of: store.debugShowAppearancePopover) { _, shouldShow in
            if shouldShow {
                store.debugShowAppearancePopover = false
                store.isAppearancePopoverPresented = true
            }
        }
        .onChange(of: store.activeMode) { _, _ in
            if store.isAppearancePopoverPresented {
                dismiss()
            }
        }
    }
}

struct RootHudToastOverlayView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    let extraBottom: CGFloat
    var isCompactWorkspace: Bool = false

    init(extraBottom: CGFloat, isCompactWorkspace: Bool = false) {
        self.extraBottom = extraBottom
        self.isCompactWorkspace = isCompactWorkspace
    }

    private var hudBottomInset: CGFloat {
        if isCompactWorkspace {
            if store.activeMode == .reader && store.isCompactDoodleModeActive {
                return 108
            }
            return verticalSizeClass == .compact ? 10 : 14
        }
        return store.activeMode == .reader ? 74 : 26
    }

    var body: some View {
        ZStack {
            if let toast = store.activeHudToast {
                StudioHudToastView(toast: toast)
                    .id(toast.id)
                    .padding(.horizontal, 20)
                    .padding(.bottom, hudBottomInset + extraBottom)
            }
        }
        .allowsHitTesting(false)
        .animation(
            EditorialMotion.resolve(EditorialMotion.hudPop, reduceMotion: reduceMotion),
            value: store.activeHudToast
        )
    }
}

struct RootScratchpadSheetModifier: ViewModifier {
    @Environment(AppStateStore.self) private var store

    init() {}

    private var isPresentedBinding: Binding<Bool> {
        Binding(
            get: { store.showScratchpad },
            set: { store.showScratchpad = $0 }
        )
    }

    func body(content: Content) -> some View {
        content.sheet(isPresented: isPresentedBinding) {
            PencilScratchpadView(chapterId: store.activeChapterId)
                .modifier(LiveStudioAppearanceProvider())
                .presentationDetents([.large])
        }
    }
}

// MARK: - Calm Static Editorial Loading Splash

struct EditorialLoadingSplashView: View {
    @Environment(\.editorialPalette) private var palette

    init() {}

    var body: some View {
        VStack(spacing: 14) {
            EditorialStaticBrandMark(size: 68)

            Text("Haskell")
                .font(EditorialFonts.chapterTitle)
                .foregroundStyle(palette.ink)

            Text("围巾袋熊正在铺好书桌…")
                .font(EditorialFonts.scaledFootnote(.standard))
                .foregroundStyle(palette.secondaryInk)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(StudioCanvasBackdrop())
    }
}
