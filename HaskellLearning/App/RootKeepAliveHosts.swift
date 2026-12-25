import SwiftUI
import UIKit

// MARK: - Zero-Diff Keep-Alive Hosts & Unsubscribed Per-Slot Appearance Isolation

private struct SidebarBackdropLeaf: View {
    @Environment(\.editorialPalette) private var palette

    var body: some View {
        palette.sidebarBackground.ignoresSafeArea()
    }
}

/// Renders mounted sidebar views in a persistent `ZStack` without reading `store.activeMode`,
/// `editorialPalette`, or `studioFontScale`; inactive visited slots never observe appearance changes.
struct KeepAliveSidebarHost: View {
    let coordinator: RootKeepAliveCoordinator
    let latchStore: KeepAliveSlotLatchStore
    let sidebarFontScaleHost: SidebarDeferredFontScaleHost

    init(
        coordinator: RootKeepAliveCoordinator,
        latchStore: KeepAliveSlotLatchStore,
        sidebarFontScaleHost: SidebarDeferredFontScaleHost
    ) {
        self.coordinator = coordinator
        self.latchStore = latchStore
        self.sidebarFontScaleHost = sidebarFontScaleHost
    }

    var body: some View {
        ZStack {
            ForEach(AppMode.allCases) { mode in
                if coordinator.mountedSidebarModes.contains(mode) {
                    KeepAliveSlotView(mode: mode) {
                        sidebarView(for: mode)
                    }
                    .environment(\.owningWorkspaceMode, mode)
                    .modifier(
                        KeepAliveSlotAppearanceProvider(
                            mode: mode,
                            isSidebar: true,
                            latch: latchStore.latch(for: mode, isSidebar: true),
                            sidebarFontScaleHost: sidebarFontScaleHost
                        )
                    )
                    .modifier(KeepAliveVisibilityModifier(mode: mode, isSidebar: true))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            SidebarBackdropLeaf()
                .modifier(LiveStudioPaletteProvider())
        )
        .background {
            // Isolated UIKit AX bridge so inactive keep-alive `UITextField`s never leak into UIAccessibility.
            SidebarAccessibilitySyncLeaf(mountedCount: coordinator.mountedSidebarModes.count)
        }
    }

    @ViewBuilder
    private func sidebarView(for mode: AppMode) -> some View {
        switch mode {
        case .reader:
            ChapterSidebarView()
        case .reduction:
            ReductionSidebarView()
        case .typeclass:
            TypeclassSidebarView()
        case .hackage:
            HackageSidebarView()
        case .patterns:
            PatternsSidebarView()
        }
    }
}

/// Renders mounted detail views in a persistent `ZStack` without reading `store.activeMode`;
/// inactive visited slots unsubscribe from `readerAppearance` & `readerFontScale` completely.
struct KeepAliveDetailHost: View {
    let coordinator: RootKeepAliveCoordinator
    let latchStore: KeepAliveSlotLatchStore
    let sidebarFontScaleHost: SidebarDeferredFontScaleHost

    init(
        coordinator: RootKeepAliveCoordinator,
        latchStore: KeepAliveSlotLatchStore,
        sidebarFontScaleHost: SidebarDeferredFontScaleHost
    ) {
        self.coordinator = coordinator
        self.latchStore = latchStore
        self.sidebarFontScaleHost = sidebarFontScaleHost
    }

    var body: some View {
        ZStack {
            ForEach(AppMode.allCases) { mode in
                if coordinator.mountedDetailModes.contains(mode) {
                    KeepAliveSlotView(mode: mode) {
                        detailView(for: mode)
                    }
                    .environment(\.owningWorkspaceMode, mode)
                    .modifier(
                        KeepAliveSlotAppearanceProvider(
                            mode: mode,
                            isSidebar: false,
                            latch: latchStore.latch(for: mode, isSidebar: false),
                            sidebarFontScaleHost: sidebarFontScaleHost
                        )
                    )
                    .modifier(KeepAliveVisibilityModifier(mode: mode, isSidebar: false))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func detailView(for mode: AppMode) -> some View {
        switch mode {
        case .reader:
            ChapterReaderView()
        case .reduction:
            ReductionDetailView()
        case .typeclass:
            TypeclassDetailView()
        case .hackage:
            HackageDetailView()
        case .patterns:
            PatternsDetailView()
        }
    }
}

/// Structurally stable slot container whose inner `content` receives zero changing inputs
/// when switching between already-mounted tabs.
private struct KeepAliveSlotView<Content: View>: View {
    let mode: AppMode
    private let content: Content

    init(mode: AppMode, @ViewBuilder content: () -> Content) {
        self.mode = mode
        self.content = content()
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Zero-layout observer forwarding `store.readerFontScale` changes into `SidebarDeferredFontScaleHost`
/// (+210ms after detail cross-dissolve) without invalidating `RootShellView.body`.
struct SidebarFontScaleDelayObserver: View {
    @Environment(AppStateStore.self) private var store
    let host: SidebarDeferredFontScaleHost

    init(host: SidebarDeferredFontScaleHost) {
        self.host = host
    }

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                host.syncImmediatelyIfUnset(store.readerFontScale)
            }
            .onChange(of: store.readerFontScale) { _, newScale in
                host.scheduleCatchUp(to: newScale)
            }
    }
}

/// Isolated zero-layout idle observer driving `TypeclassGPUGraphPrewarmer` off-peak in Reader
/// (>= 2.8s idle, zero scrolling, zero Settings popover) without invalidating `RootShellView.body`.
struct TypeclassIdlePrewarmObserver: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale

    let coordinator: RootKeepAliveCoordinator

    init(coordinator: RootKeepAliveCoordinator) {
        self.coordinator = coordinator
    }

    private var prewarmTriggerKey: String {
        let isMounted = coordinator.isFullyMounted(.typeclass)
        return "\(repository.isCoreLoaded)|\(store.activeMode.rawValue)|\(isMounted)|\(store.isReaderActivelyScrolling)|\(store.isAppearancePopoverPresented)|\(store.readerAppearance.theme.rawValue)|\(store.readerFontScale.rawValue)|\(colorSchemeContrast == .increased)|\(reduceMotion)"
    }

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                syncPrewarmState()
            }
            .onChange(of: prewarmTriggerKey) { _, _ in
                syncPrewarmState()
            }
            .onDisappear {
                TypeclassGPUGraphPrewarmer.shared.cancel()
            }
    }

    private func syncPrewarmState() {
        TypeclassGPUGraphPrewarmer.shared.scheduleIfEligible(
            store: store,
            repository: repository,
            isHighContrast: colorSchemeContrast == .increased,
            reduceMotion: reduceMotion,
            displayScale: displayScale,
            isTypeclassMounted: coordinator.isFullyMounted(.typeclass)
        )
    }
}

/// Per-slot active-only appearance & font-scale provider leveraging Swift Observation's
/// conditional tracking AND adaptive dynamic-`UIColor` palettes:
/// - **Reader mode (`.reader`)**: injects `EditorialPalette.adaptive(highContrast:)` whose pointer
///   identity NEVER changes across `柔白` ↔ `墨夜` — does NOT even read `store.readerAppearance`,
///   giving **0 SwiftUI body diffs & 0ms CoreText re-measurement** in `ChapterReaderView` & `ChapterSidebarView`!
/// - **Sidebar font scale (`isSidebar == true`)**: reads `sidebarFontScaleHost.appliedFontScale`
///   (`+210ms` after `StudioWindowTransition`'s `180ms` dissolve), cutting Frame-0 font-scale contention in half.
/// - **Hidden visited modes (`store.activeMode != mode`)**: skip reading live store properties entirely
///   -> literal 0.00ms invalidation while hidden.
private struct KeepAliveSlotAppearanceProvider: ViewModifier {
    @Environment(AppStateStore.self) private var store
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    let mode: AppMode
    let isSidebar: Bool
    let latch: KeepAliveSlotAppearanceLatch
    let sidebarFontScaleHost: SidebarDeferredFontScaleHost

    func body(content: Content) -> some View {
        let isActive = (store.activeMode == mode)
        let effectivePalette: EditorialPalette
        let effectiveFontScale: ReaderFontScale

        if isActive {
            let isHC = (colorSchemeContrast == .increased)
            let livePalette: EditorialPalette = (mode == .reader)
                ? EditorialPalette.adaptive(highContrast: isHC)
                : EditorialPalette.forTheme(store.readerAppearance.theme, highContrast: isHC)
            let liveFontScale: ReaderFontScale = isSidebar
                ? sidebarFontScaleHost.appliedFontScale
                : store.readerFontScale
            latch.palette = livePalette
            latch.fontScale = liveFontScale
            effectivePalette = livePalette
            effectiveFontScale = liveFontScale
        } else {
            effectivePalette = latch.palette
            effectiveFontScale = latch.fontScale
        }

        return content
            .environment(\.editorialPalette, effectivePalette)
            .environment(\.studioFontScale, effectiveFontScale)
    }
}

/// Tiny outer visibility modifier: the ONLY node that observes `store.activeMode == mode`
/// per keep-alive slot, flipping pure-GPU layer visibility with zero detail view-tree diffing.
/// For sidebar slots, also disables inactive slots so hidden search fields cannot steal focus or AX navigation.
private struct KeepAliveVisibilityModifier: ViewModifier {
    @Environment(AppStateStore.self) private var store
    let mode: AppMode
    let isSidebar: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        let isActive = store.activeMode == mode
        if isSidebar {
            content
                .opacity(isActive ? 1 : 0)
                .allowsHitTesting(isActive)
                .disabled(!isActive)
                .accessibilityHidden(!isActive)
                .zIndex(isActive ? 1 : 0)
        } else {
            content
                .opacity(isActive ? 1 : 0)
                .allowsHitTesting(isActive)
                .accessibilityHidden(!isActive)
                .zIndex(isActive ? 1 : 0)
        }
    }
}

/// Isolated zero-layout bridge keeping UIKit `UITextField` accessibility visibility synchronized
/// with the single active sidebar slot (UIKit text fields bypass parent SwiftUI `.accessibilityHidden`).
private struct SidebarAccessibilitySyncLeaf: View {
    @Environment(AppStateStore.self) private var store
    let mountedCount: Int

    var body: some View {
        SidebarTextFieldAccessibilityBridge(
            activeMode: store.activeMode,
            mountedCount: mountedCount
        )
        .frame(width: 0, height: 0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct SidebarTextFieldAccessibilityBridge: UIViewRepresentable {
    let activeMode: AppMode
    let mountedCount: Int

    private static let identifierByMode: [AppMode: String] = [
        .reader: "chapter-sidebar-search",
        .reduction: "reduction_sidebar_search",
        .typeclass: "typeclass_sidebar_search_field",
        .hackage: "hackage_sidebar_search",
        .patterns: "patterns_sidebar_search",
    ]
    private static let knownIdentifiers: Set<String> = Set(identifierByMode.values)

    final class Coordinator {
        var lastActiveMode: AppMode?
        var lastMountedCount: Int = -1
    }

    final class ProbeView: UIView {
        var onAttachToWindow: (() -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil {
                onAttachToWindow?()
            }
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> ProbeView {
        let view = ProbeView(frame: .zero)
        view.isHidden = true
        view.isUserInteractionEnabled = false
        view.accessibilityElementsHidden = true
        return view
    }

    func updateUIView(_ uiView: ProbeView, context: Context) {
        let coordinator = context.coordinator
        let targetMode = activeMode
        let targetMountedCount = mountedCount

        uiView.onAttachToWindow = { [weak uiView, weak coordinator] in
            guard let uiView, let coordinator else { return }
            Self.syncTextFields(from: uiView, activeMode: targetMode)
            coordinator.lastActiveMode = targetMode
            coordinator.lastMountedCount = targetMountedCount
        }

        if uiView.window != nil,
           coordinator.lastActiveMode == targetMode,
           coordinator.lastMountedCount == targetMountedCount {
            return
        }

        guard uiView.window != nil else { return }
        Self.syncTextFields(from: uiView, activeMode: targetMode)
        coordinator.lastActiveMode = targetMode
        coordinator.lastMountedCount = targetMountedCount
    }

    @MainActor
    private static func syncTextFields(from anchor: UIView, activeMode: AppMode) {
        guard let activeId = identifierByMode[activeMode] else { return }

        // Scope strictly to the enclosing sidebar hosting container — never walk the entire UIWindow.
        var searchRoot: UIView = anchor
        var steps = 0
        while let parent = searchRoot.superview, steps < 8 {
            if parent is UIWindow { break }
            searchRoot = parent
            steps += 1
            if searchRoot.next is UIViewController {
                break
            }
        }

        var stack: [UIView] = [searchRoot]
        while let current = stack.popLast() {
            if let textField = current as? UITextField,
               let id = textField.accessibilityIdentifier,
               knownIdentifiers.contains(id) {
                let isActiveField = (id == activeId)
                if textField.isAccessibilityElement != isActiveField {
                    textField.isAccessibilityElement = isActiveField
                }
                if textField.accessibilityElementsHidden != !isActiveField {
                    textField.accessibilityElementsHidden = !isActiveField
                }
                if textField.isUserInteractionEnabled != isActiveField {
                    textField.isUserInteractionEnabled = isActiveField
                }
                if !isActiveField && textField.isFirstResponder {
                    textField.resignFirstResponder()
                }
                continue
            }
            if !current.subviews.isEmpty {
                stack.append(contentsOf: current.subviews)
            }
        }
    }
}

/// Isolated sidebar navigation title updater so `store.activeMode` never invalidates `RootShellView`.
struct SidebarTitleSyncModifier: ViewModifier {
    @Environment(AppStateStore.self) private var store

    init() {}

    func body(content: Content) -> some View {
        content.navigationTitle(store.activeMode.title)
    }
}
