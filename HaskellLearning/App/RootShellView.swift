import Observation
import SwiftUI
import UIKit

// MARK: - Isolated Lazy-On-First-Visit Keep-Alive Coordinator (Zero Launch Hang, Zero Hidden-Tab Bloat)

/// Owns separate sidebar & detail keep-alive mounted sets using strict **lazy-on-first-visit keep-alive**:
/// 1. Launch mounts ONLY the active mode (`.reader`) — zero eager background mounting of unvisited
///    `UICollectionView`/`List`/Graph workspaces, eliminating the 300–708ms launch & early-scroll hangs on A10X.
/// 2. First tap on another mode lets the 120fps liquid pill complete its silky glide uninterrupted, then
///    mounts Sidebar (Frame N) + Detail (Frame N+1) cleanly in `Transaction(disablesAnimations: true)`.
/// 3. Once visited, a mode stays alive so return switches flip pure-GPU opacity in `< 1ms` while its
///    appearance environment remains completely unsubscribed while hidden.
@MainActor
@Observable
private final class RootKeepAliveCoordinator {
    private(set) var mountedSidebarModes: Set<AppMode> = []
    private(set) var mountedDetailModes: Set<AppMode> = []

    @ObservationIgnored private var pendingColdTask: Task<Void, Never>?
    @ObservationIgnored private var pendingTargetMode: AppMode?

    private static let sidebarToDetailFrameGapNs: UInt64 = 20_000_000
    private static let coldPillGlideDurationNs: UInt64 = 220_000_000

    func isFullyMounted(_ mode: AppMode) -> Bool {
        mountedSidebarModes.contains(mode) && mountedDetailModes.contains(mode)
    }

    /// Immediately ensures a mode's sidebar & detail are mounted without animation (used on app launch
    /// and external deep-links such as URL schemes or cross-module jump buttons).
    func ensureMounted(_ mode: AppMode) {
        guard !isFullyMounted(mode) else { return }
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            _ = mountedSidebarModes.insert(mode)
            _ = mountedDetailModes.insert(mode)
        }
    }

    private func mountSidebarImmediately(_ mode: AppMode) {
        guard !mountedSidebarModes.contains(mode) else { return }
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            _ = mountedSidebarModes.insert(mode)
        }
    }

    /// Smart Warm vs. Lazy-Cold Switch Timing:
    /// - **Warm tab** (`isFullyMounted(targetMode)`): flips GPU `.opacity` IMMEDIATELY on Frame 1 (`< 1ms`).
    /// - **Unvisited cold tab**: lets the 120fps liquid pill complete its silky glide uninterrupted, then
    ///   mounts Sidebar (Frame N) + Detail (Frame N+1) cleanly without animation.
    func selectMode(
        _ targetMode: AppMode,
        store: AppStateStore,
        latchStore: KeepAliveSlotLatchStore,
        isHighContrast: Bool,
        reduceMotion: Bool
    ) {
        pendingColdTask?.cancel()
        pendingColdTask = nil
        pendingTargetMode = nil

        if targetMode == .typeclass {
            TypeclassGPUGraphPrewarmer.shared.cancel()
        }

        let currentPalette = EditorialPalette.forTheme(
            store.readerAppearance.theme,
            highContrast: isHighContrast
        )
        let currentFontScale = store.readerFontScale

        guard store.activeMode != targetMode else {
            latchStore.syncMode(targetMode, palette: currentPalette, fontScale: currentFontScale)
            ensureMounted(targetMode)
            return
        }

        if isFullyMounted(targetMode) || reduceMotion {
            latchStore.syncMode(targetMode, palette: currentPalette, fontScale: currentFontScale)
            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) {
                mountedSidebarModes.insert(store.activeMode)
                mountedDetailModes.insert(store.activeMode)
                mountedSidebarModes.insert(targetMode)
                mountedDetailModes.insert(targetMode)
                store.activeMode = targetMode
            }
            return
        }

        pendingTargetMode = targetMode
        pendingColdTask = Task { @MainActor [weak self, weak store, weak latchStore] in
            // Let the liquid pill complete its silky glide uninterrupted before mounting cold mode.
            try? await Task.sleep(nanoseconds: Self.coldPillGlideDurationNs)
            guard !Task.isCancelled, let self, let store, let latchStore else { return }

            let livePalette = EditorialPalette.forTheme(
                store.readerAppearance.theme,
                highContrast: isHighContrast
            )
            latchStore.syncMode(targetMode, palette: livePalette, fontScale: store.readerFontScale)

            // Frame N: Mount target Sidebar cleanly if not yet mounted.
            if !self.mountedSidebarModes.contains(targetMode) {
                self.mountSidebarImmediately(targetMode)
                try? await Task.sleep(nanoseconds: Self.sidebarToDetailFrameGapNs)
                guard !Task.isCancelled else { return }
            }

            // Frame N+1: Mount target Detail and flip GPU layer visibility instantaneously.
            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) {
                self.mountedSidebarModes.insert(store.activeMode)
                self.mountedDetailModes.insert(store.activeMode)
                self.mountedSidebarModes.insert(targetMode)
                self.mountedDetailModes.insert(targetMode)
                store.activeMode = targetMode
            }
            self.pendingTargetMode = nil
            self.pendingColdTask = nil
        }
    }

    func handleExternalModeChange(
        oldMode: AppMode,
        newMode: AppMode,
        store: AppStateStore,
        latchStore: KeepAliveSlotLatchStore,
        isHighContrast: Bool
    ) {
        if let pending = pendingTargetMode, pending != newMode {
            cancelPendingColdSwitch()
        }
        let livePalette = EditorialPalette.forTheme(
            store.readerAppearance.theme,
            highContrast: isHighContrast
        )
        latchStore.syncMode(newMode, palette: livePalette, fontScale: store.readerFontScale)
        if !isFullyMounted(oldMode) || !isFullyMounted(newMode) {
            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) {
                mountedSidebarModes.insert(oldMode)
                mountedDetailModes.insert(oldMode)
                mountedSidebarModes.insert(newMode)
                mountedDetailModes.insert(newMode)
            }
        }
    }

    private func cancelPendingColdSwitch() {
        pendingColdTask?.cancel()
        pendingColdTask = nil
        pendingTargetMode = nil
    }

    func cancelPending() {
        cancelPendingColdSwitch()
    }
}

// MARK: - Per-Slot Unsubscribed Appearance Latch (Literal 0.00ms Hidden-Tab Invalidation)

/// Plain non-`@Observable` per-slot cache storing the last `(EditorialPalette, ReaderFontScale)`
/// rendered by a keep-alive sidebar or detail slot.
/// When a slot is inactive (`store.activeMode != mode`), `KeepAliveSlotAppearanceProvider` takes the
/// `else` branch and NEVER touches `store.readerAppearance` or `store.readerFontScale` — so Swift
/// Observation unsubscribes hidden tabs completely (0.00ms work during Dark Mode or Font Size toggles!).
@MainActor
private final class KeepAliveSlotAppearanceLatch {
    var palette: EditorialPalette = .light
    var fontScale: ReaderFontScale = .standard
}

@MainActor
private final class KeepAliveSlotLatchStore {
    private let sidebarLatches: [AppMode: KeepAliveSlotAppearanceLatch] = [
        .reader: KeepAliveSlotAppearanceLatch(),
        .reduction: KeepAliveSlotAppearanceLatch(),
        .typeclass: KeepAliveSlotAppearanceLatch(),
        .hackage: KeepAliveSlotAppearanceLatch(),
        .patterns: KeepAliveSlotAppearanceLatch()
    ]
    private let detailLatches: [AppMode: KeepAliveSlotAppearanceLatch] = [
        .reader: KeepAliveSlotAppearanceLatch(),
        .reduction: KeepAliveSlotAppearanceLatch(),
        .typeclass: KeepAliveSlotAppearanceLatch(),
        .hackage: KeepAliveSlotAppearanceLatch(),
        .patterns: KeepAliveSlotAppearanceLatch()
    ]

    func latch(for mode: AppMode, isSidebar: Bool) -> KeepAliveSlotAppearanceLatch {
        (isSidebar ? sidebarLatches[mode] : detailLatches[mode])!
    }

    func syncMode(_ mode: AppMode, palette: EditorialPalette, fontScale: ReaderFontScale) {
        let resolvedPalette = (mode == .reader)
            ? EditorialPalette.adaptive(highContrast: palette.isHighContrast)
            : palette
        sidebarLatches[mode]?.palette = resolvedPalette
        sidebarLatches[mode]?.fontScale = fontScale
        detailLatches[mode]?.palette = resolvedPalette
        detailLatches[mode]?.fontScale = fontScale
    }
}

/// Staggers sidebar `studioFontScale` catch-up by `+210ms` (right after `StudioWindowTransition`'s
/// `180ms` GPU snapshot cross-dissolve finishes) so Frame 0 of `A-` / `标准` / `A+` updates ONLY
/// the active detail workspace (`ChapterReaderView`) without contending with 28 sidebar rows.
@MainActor
@Observable
private final class SidebarDeferredFontScaleHost {
    var appliedFontScale: ReaderFontScale = .standard

    @ObservationIgnored private var didInitialize: Bool = false
    @ObservationIgnored private var pendingTask: Task<Void, Never>?

    private static let sidebarStaggerDelayNs: UInt64 = 210_000_000

    func syncImmediatelyIfUnset(_ scale: ReaderFontScale) {
        guard !didInitialize else { return }
        didInitialize = true
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            appliedFontScale = scale
        }
    }

    func scheduleCatchUp(to targetScale: ReaderFontScale) {
        didInitialize = true
        pendingTask?.cancel()
        pendingTask = nil

        guard appliedFontScale != targetScale else { return }

        pendingTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: Self.sidebarStaggerDelayNs)
            guard !Task.isCancelled, let self, self.appliedFontScale != targetScale else { return }
            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) {
                self.appliedFontScale = targetScale
            }
            self.pendingTask = nil
        }
    }

    func cancel() {
        pendingTask?.cancel()
        pendingTask = nil
    }
}

// MARK: - Adaptive Root Shell View (Native iPadOS Single-Sidebar Studio)

struct RootShellView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @State private var didApplyInitialVisibility: Bool = false
    @State private var keepAliveCoordinator = RootKeepAliveCoordinator()
    @State private var slotLatchStore = KeepAliveSlotLatchStore()
    @State private var sidebarFontScaleHost = SidebarDeferredFontScaleHost()
    @State private var showRegularDailyWorkspace: Bool = false

    // Compact size class navigation state (iPhone 5-tab workspace & Slide Over)
    @State private var compactTab: CompactRootTab = .daily
    @State private var compactMorePath: [AppMode] = []

    var body: some View {
        Group {
            if !repository.isCoreLoaded {
                EditorialLoadingSplashView()
                    .modifier(LiveStudioPaletteProvider())
            } else if sizeClass == .regular {
                regularWorkspace
            } else {
                CompactRootWorkspaceView(
                    compactTab: $compactTab,
                    compactMorePath: $compactMorePath
                )
                .modifier(LiveStudioAppearanceProvider())
            }
        }
        .background {
            // Isolated zero-layout observer: keeps `store.activeMode` out of `RootShellView.body`
            // so switching modes NEVER invalidates `NavigationSplitView` or the toolbar.
            RootModeSyncObserver(
                coordinator: keepAliveCoordinator,
                latchStore: slotLatchStore,
                compactTab: $compactTab,
                compactMorePath: $compactMorePath,
                showRegularDailyWorkspace: $showRegularDailyWorkspace,
                isRegularSizeClass: sizeClass == .regular
            )
        }
        .modifier(RootScratchpadSheetModifier())
        .onDisappear {
            keepAliveCoordinator.cancelPending()
            sidebarFontScaleHost.cancel()
            TypeclassGPUGraphPrewarmer.shared.cancel()
        }
        .onChange(of: store.isFocusReadingMode) { _, isFocus in
            let targetVisibility: NavigationSplitViewVisibility = isFocus ? .detailOnly : .all
            if columnVisibility != targetVisibility {
                if reduceMotion {
                    columnVisibility = targetVisibility
                } else {
                    withAnimation(EditorialMotion.smooth) {
                        columnVisibility = targetVisibility
                    }
                }
            }
        }
        .onChange(of: columnVisibility) { _, newVisibility in
            // If learner manually reopens sidebar via native iPadOS chrome, exit focus reading state cleanly.
            if store.isFocusReadingMode && newVisibility != .detailOnly {
                store.isFocusReadingMode = false
            }
        }
        .onAppear {
            if !didApplyInitialVisibility {
                didApplyInitialVisibility = true
                if store.initialHideSidebar || store.isFocusReadingMode {
                    columnVisibility = .detailOnly
                }
            }
            let initialPalette = EditorialPalette.forTheme(
                store.readerAppearance.theme,
                highContrast: colorSchemeContrast == .increased
            )
            sidebarFontScaleHost.syncImmediatelyIfUnset(store.readerFontScale)
            slotLatchStore.syncMode(
                store.activeMode,
                palette: initialPalette,
                fontScale: store.readerFontScale
            )
            keepAliveCoordinator.ensureMounted(store.activeMode)
            #if DEBUG
            if store.debugShowHudDemo {
                store.debugShowHudDemo = false
                store.bookmarkedChapterIds.insert(store.activeChapterId)
                let num = String(format: "%02d", store.activeChapterId)
                store.showHud(
                    icon: "bookmark.fill",
                    message: "已收藏第 \(num) 章 · 精读进度已同步",
                    tone: .jade,
                    durationSeconds: 15.0
                )
            }
            #endif
        }
    }

    // MARK: - Regular Width Layout (ONE Root NavigationSplitView + Lazy-On-First-Visit Keep-Alive)

    private var regularWorkspace: some View {
        ZStack {
            NavigationSplitView(columnVisibility: $columnVisibility) {
                KeepAliveSidebarHost(
                    coordinator: keepAliveCoordinator,
                    latchStore: slotLatchStore,
                    sidebarFontScaleHost: sidebarFontScaleHost
                )
                .environment(\.isStudioSidebarVisible, columnVisibility != .detailOnly)
                .navigationSplitViewColumnWidth(
                    min: EditorialMetrics.sidebarMinWidth,
                    ideal: EditorialMetrics.sidebarIdealWidth,
                    max: EditorialMetrics.sidebarMaxWidth
                )
                .modifier(SidebarTitleSyncModifier())
                .navigationBarTitleDisplayMode(.inline)
            } detail: {
                ZStack {
                    // Single opaque 128x128 tiled paper-grain backdrop behind keep-alive detail views.
                    StudioCanvasBackdrop()
                        .modifier(LiveStudioPaletteProvider())

                    KeepAliveDetailHost(
                        coordinator: keepAliveCoordinator,
                        latchStore: slotLatchStore,
                        sidebarFontScaleHost: sidebarFontScaleHost
                    )
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .bottom) {
                    RootHudToastOverlayView(extraBottom: 0)
                        .modifier(LiveStudioPaletteProvider())
                }
                .navigationTitle("")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    regularDetailToolbar
                }
            }
            .navigationSplitViewStyle(.balanced)
            .overlay(alignment: .topTrailing) {
                RootAppearancePopoverOverlay()
                    .modifier(LiveStudioPaletteProvider())
            }
            .allowsHitTesting(!showRegularDailyWorkspace)
            .accessibilityHidden(showRegularDailyWorkspace)

            if showRegularDailyWorkspace {
                RegularDailyWorkspaceOverlay(
                    onClose: {
                        dismissRegularDailyWorkspace()
                    },
                    onOpenChapterInReader: { chapterId, sectionId in
                        openChapterInRegularReader(chapterId: chapterId, sectionId: sectionId)
                    },
                    onOpenStudioTab: { mode in
                        openRegularStudioMode(mode)
                    }
                )
                .modifier(LiveStudioAppearanceProvider())
                .transition(.opacity)
                .zIndex(20)
            }
        }
        .background {
            SidebarFontScaleDelayObserver(host: sidebarFontScaleHost)
            TypeclassIdlePrewarmObserver(coordinator: keepAliveCoordinator)
        }
        .onAppear {
            sidebarFontScaleHost.syncImmediatelyIfUnset(store.readerFontScale)
            keepAliveCoordinator.ensureMounted(store.activeMode)
        }
        .onDisappear {
            keepAliveCoordinator.cancelPending()
            sidebarFontScaleHost.cancel()
            TypeclassGPUGraphPrewarmer.shared.cancel()
        }
    }

    @ToolbarContentBuilder
    private var regularDetailToolbar: some ToolbarContent {
        if #available(iOS 26.0, *) {
            ToolbarItem(placement: .principal) {
                HStack(spacing: 10) {
                    RegularDailyToolbarButton(
                        isActive: showRegularDailyWorkspace,
                        onTap: {
                            openRegularDailyWorkspace()
                        }
                    )
                    StudioModeSwitcherToolbarItem(
                        coordinator: keepAliveCoordinator,
                        latchStore: slotLatchStore
                    )
                }
                .modifier(LiveStudioPaletteProvider())
            }
            .sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: .principal) {
                HStack(spacing: 10) {
                    RegularDailyToolbarButton(
                        isActive: showRegularDailyWorkspace,
                        onTap: {
                            openRegularDailyWorkspace()
                        }
                    )
                    StudioModeSwitcherToolbarItem(
                        coordinator: keepAliveCoordinator,
                        latchStore: slotLatchStore
                    )
                }
                .modifier(LiveStudioPaletteProvider())
            }
        }

        // Permanently mounted across ALL 5 modes (including `.reader`) to eliminate
        // UIKit UINavigationBar toolbar rebuilds on tab switches; uses instant pre-mounted root overlay.
        ToolbarItem(placement: .topBarTrailing) {
            StudioAppearanceButton(usesRootOverlay: true)
                .modifier(LiveStudioPaletteProvider())
        }
    }

    private func openRegularDailyWorkspace() {
        StudioHaptics.selection()
        if store.isAppearancePopoverPresented {
            store.isAppearancePopoverPresented = false
        }
        if !repository.isCoreSecondaryLoaded {
            Task {
                await repository.ensureCoreSecondaryLoaded()
            }
        }
        if !showRegularDailyWorkspace {
            EditorialMotion.perform(EditorialMotion.smooth, reduceMotion: reduceMotion) {
                showRegularDailyWorkspace = true
            }
        }
    }

    private func dismissRegularDailyWorkspace() {
        if showRegularDailyWorkspace {
            EditorialMotion.perform(EditorialMotion.smooth, reduceMotion: reduceMotion) {
                showRegularDailyWorkspace = false
            }
        }
    }

    private func openChapterInRegularReader(chapterId: Int, sectionId: String?) {
        StudioHaptics.selection()
        showRegularDailyWorkspace = false
        let livePalette = EditorialPalette.forTheme(
            store.readerAppearance.theme,
            highContrast: colorSchemeContrast == .increased
        )
        slotLatchStore.syncMode(.reader, palette: livePalette, fontScale: store.readerFontScale)
        keepAliveCoordinator.ensureMounted(.reader)
        if let sectionId, !sectionId.isEmpty {
            store.jumpToSection(chapterId: chapterId, sectionId: sectionId)
        } else {
            store.jumpToChapter(chapterId)
        }
    }

    private func openRegularStudioMode(_ mode: AppMode) {
        StudioHaptics.selection()
        showRegularDailyWorkspace = false
        let livePalette = EditorialPalette.forTheme(
            store.readerAppearance.theme,
            highContrast: colorSchemeContrast == .increased
        )
        slotLatchStore.syncMode(mode, palette: livePalette, fontScale: store.readerFontScale)
        keepAliveCoordinator.ensureMounted(mode)
        if store.activeMode != mode {
            store.activeMode = mode
        }
    }
}

// MARK: - Scoped Appearance & Palette Providers (Zero Root Environment Fan-Out)

/// Injects live `\.editorialPalette` strictly into tiny shell chrome leaves (zero `studioFontScale` tracking).
private struct LiveStudioPaletteProvider: ViewModifier {
    @Environment(AppStateStore.self) private var store
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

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
private struct LiveStudioAppearanceProvider: ViewModifier {
    @Environment(AppStateStore.self) private var store
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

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

private struct SidebarBackdropLeaf: View {
    @Environment(\.editorialPalette) private var palette

    var body: some View {
        palette.sidebarBackground.ignoresSafeArea()
    }
}

// MARK: - Zero-Diff Keep-Alive Hosts & Unsubscribed Per-Slot Appearance Isolation

/// Renders mounted sidebar views in a persistent `ZStack` without reading `store.activeMode`,
/// `editorialPalette`, or `studioFontScale`; inactive visited slots never observe appearance changes.
private struct KeepAliveSidebarHost: View {
    let coordinator: RootKeepAliveCoordinator
    let latchStore: KeepAliveSlotLatchStore
    let sidebarFontScaleHost: SidebarDeferredFontScaleHost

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
private struct KeepAliveDetailHost: View {
    let coordinator: RootKeepAliveCoordinator
    let latchStore: KeepAliveSlotLatchStore
    let sidebarFontScaleHost: SidebarDeferredFontScaleHost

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
private struct SidebarFontScaleDelayObserver: View {
    @Environment(AppStateStore.self) private var store
    let host: SidebarDeferredFontScaleHost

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
private struct TypeclassIdlePrewarmObserver: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale

    let coordinator: RootKeepAliveCoordinator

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

/// Pre-instantiated floating Settings card overlay anchored at `.topTrailing` in `regularWorkspace`.
/// Keeps `StudioAppearancePopover(usesCardChrome: true)` mounted permanently (zero `if isPresented`
/// view-tree construction/teardown and zero `.clipShape` offscreen mask on tap!), toggling strictly
/// pure-GPU `.opacity` + `.scaleEffect(anchor: .topTrailing)` for sub-4ms open/close commits on A10X.
private struct RootAppearancePopoverOverlay: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let overlaySpring: Animation = .spring(response: 0.20, dampingFraction: 0.86)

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
private struct SidebarTitleSyncModifier: ViewModifier {
    @Environment(AppStateStore.self) private var store

    func body(content: Content) -> some View {
        content.navigationTitle(store.activeMode.title)
    }
}

/// Isolated tactile「今日」toolbar pill for iPad Regular alongside `StudioModeSwitcherCapsule`.
/// Keeps `store.hasStudiedToday` and `store.currentStudyStreakDays` strictly out of `RootShellView.body`.
private struct RegularDailyToolbarButton: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    let isActive: Bool
    let onTap: () -> Void

    var body: some View {
        let hasStudiedToday = store.hasStudiedToday
        let streakDays = store.currentStudyStreakDays
        let dailyAccent = DuolingoTactileIconKind.daily.foregroundAccent(isDark: palette.isDark)

        Button(action: onTap) {
            pillSurface(
                hasStudiedToday: hasStudiedToday,
                streakDays: streakDays,
                dailyAccent: dailyAccent
            )
            .frame(minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Capsule())
        }
        .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion, pressedScale: 0.96, pressedOpacity: 0.90))
        .hoverEffect(.highlight)
        .accessibilityLabel(
            streakDays > 0
                ? "今日日课，已连续学习 \(streakDays) 天\(hasStudiedToday ? "，今日已完成学习" : "，今日待打卡")"
                : (hasStudiedToday ? "今日日课，今日已完成学习" : "今日日课，今日待打卡")
        )
        .accessibilityIdentifier("regularDailyToolbarButton")
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }

    @ViewBuilder
    private func pillSurface(
        hasStudiedToday: Bool,
        streakDays: Int,
        dailyAccent: Color
    ) -> some View {
        let content = HStack(spacing: 6) {
            ZStack(alignment: .topTrailing) {
                DuolingoTactileIconView(
                    kind: .daily,
                    isActive: isActive || !hasStudiedToday,
                    isDark: palette.isDark,
                    size: 20
                )

                if !hasStudiedToday {
                    Circle()
                        .fill(DuolingoTactileIconKind.daily.faceColor)
                        .frame(width: 6, height: 6)
                        .overlay(
                            Circle()
                                .strokeBorder(palette.elevatedSurface, lineWidth: 1)
                        )
                        .offset(x: 2, y: -2)
                        .accessibilityHidden(true)
                }
            }

            Text("今日")
                .font(.subheadline)
                .fontWeight(EditorialFonts.weight(
                    for: legibilityWeight,
                    regular: isActive ? .semibold : .medium,
                    bold: .bold
                ))
                .foregroundStyle(isActive ? dailyAccent : palette.ink)
                .lineLimit(1)

            if streakDays > 0 {
                HStack(spacing: 2) {
                    Image(systemName: "flame.fill")
                        .font(.system(size: 9.5, weight: .bold))
                        .accessibilityHidden(true)
                    Text("\(streakDays)")
                        .font(.system(size: 11, weight: .bold).monospacedDigit())
                        .lineLimit(1)
                }
                .foregroundStyle(dailyAccent)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(
                    Capsule(style: .continuous)
                        .fill(DuolingoTactileIconKind.daily.tintFill(isDark: palette.isDark))
                )
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 36)
        .fixedSize(horizontal: true, vertical: false)

        if #available(iOS 26.0, *) {
            content
                .background(
                    Capsule()
                        .fill(isActive ? DuolingoTactileIconKind.daily.tintFill(isDark: palette.isDark).opacity(0.65) : Color.clear)
                )
                .glassEffect(.regular.interactive(), in: Capsule())
        } else {
            let capsuleFill = isActive
                ? DuolingoTactileIconKind.daily.tintFill(isDark: palette.isDark)
                : (palette.isDark ? palette.codeHeader : palette.sidebarBackground)
            let borderColor = isActive
                ? DuolingoTactileIconKind.daily.faceColor.opacity(palette.isDark ? 0.45 : 0.35)
                : (palette.isHighContrast ? palette.structuralRule : palette.hairline)

            content
                .background(
                    Capsule()
                        .fill(capsuleFill)
                )
                .overlay(
                    Capsule()
                        .strokeBorder(
                            borderColor,
                            lineWidth: (isActive || palette.isHighContrast) ? 1.0 : 0.5
                        )
                )
                .studioTopHighlight(cornerRadius: StudioRadius.pill, palette: palette)
        }
    }
}

/// Full-workspace iPad Regular container hosting `DailyLessonHomeView` with native return chrome.
private struct RegularDailyWorkspaceOverlay: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let onClose: () -> Void
    let onOpenChapterInReader: (Int, String?) -> Void
    let onOpenStudioTab: (AppMode) -> Void

    var body: some View {
        NavigationStack {
            DailyLessonHomeView(
                launchRequest: store.dailySessionLaunchRequest,
                onConsumeLaunchRequest: { requestId in
                    store.consumeDailyLessonLaunchRequest(id: requestId)
                },
                onOpenChapterInReader: onOpenChapterInReader,
                onOpenStudioTab: onOpenStudioTab
            )
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(palette.canvas.ignoresSafeArea())
            .navigationTitle("今日日课")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        StudioHaptics.selection()
                        onClose()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "chevron.left")
                                .font(.caption.weight(.bold))
                                .accessibilityHidden(true)
                            Text("返回工作室")
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)
                        }
                        .foregroundStyle(palette.accent)
                        .padding(.horizontal, 10)
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .contentShape(Capsule())
                    }
                    .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                    .hoverEffect(.highlight)
                    .accessibilityLabel("返回工作室")
                    .accessibilityIdentifier("regularDailyBackToStudioButton")
                }

                ToolbarItem(placement: .topBarTrailing) {
                    StudioAppearanceButton()
                }
            }
        }
        .overlay(alignment: .bottom) {
            RootHudToastOverlayView(extraBottom: 0)
                .modifier(LiveStudioPaletteProvider())
        }
        .background(palette.canvas.ignoresSafeArea())
        .preferredColorScheme(store.readerAppearance.preferredColorScheme)
    }
}

/// Isolated principal toolbar host bridging `store.activeMode` to `StudioModeSwitcherCapsule`.
private struct StudioModeSwitcherToolbarItem: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    let coordinator: RootKeepAliveCoordinator
    let latchStore: KeepAliveSlotLatchStore

    var body: some View {
        StudioModeSwitcherCapsule(
            activeMode: store.activeMode,
            onSelect: { targetMode in
                coordinator.selectMode(
                    targetMode,
                    store: store,
                    latchStore: latchStore,
                    isHighContrast: colorSchemeContrast == .increased,
                    reduceMotion: reduceMotion
                )
            }
        )
    }
}

/// Zero-layout observer keeping `mountedModes`, compact navigation, and deferred datasets synced with external mode jumps.
private struct RootModeSyncObserver: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    let coordinator: RootKeepAliveCoordinator
    let latchStore: KeepAliveSlotLatchStore
    @Binding var compactTab: CompactRootTab
    @Binding var compactMorePath: [AppMode]
    @Binding var showRegularDailyWorkspace: Bool
    let isRegularSizeClass: Bool

    private var shouldSyncCompactTabOnLaunch: Bool {
        if store.activeMode != .reader { return true }
        if store.debugScrollToCheckpoint || store.debugOpenTypeclassSheet || store.debugReductionPredictMode {
            return true
        }
        return ProcessInfo.processInfo.arguments.contains("-launchMode")
    }

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                coordinator.ensureMounted(store.activeMode)
                if store.dailySessionLaunchRequest != nil {
                    routeToDailyWorkspace()
                } else if shouldSyncCompactTabOnLaunch {
                    syncCompactNavigation(for: store.activeMode)
                }
                triggerOnDemandDatasetsIfNeeded(for: store.activeMode)
            }
            .onChange(of: store.activeMode) { oldMode, newMode in
                coordinator.handleExternalModeChange(
                    oldMode: oldMode,
                    newMode: newMode,
                    store: store,
                    latchStore: latchStore,
                    isHighContrast: colorSchemeContrast == .increased
                )
                if store.dailySessionLaunchRequest != nil {
                    routeToDailyWorkspace()
                } else {
                    syncCompactNavigation(for: newMode)
                }
                triggerOnDemandDatasetsIfNeeded(for: newMode)
            }
            .onChange(of: store.dailySessionLaunchRequest?.id) { _, newId in
                if newId != nil {
                    routeToDailyWorkspace()
                }
            }
            .onChange(of: repository.isCoreLoaded) { _, loaded in
                if loaded, store.dailySessionLaunchRequest != nil {
                    routeToDailyWorkspace()
                }
            }
            .onChange(of: isRegularSizeClass) { _, isRegular in
                if store.dailySessionLaunchRequest != nil {
                    routeToDailyWorkspace(isRegular: isRegular)
                }
            }
            .onChange(of: store.readerScrollRequest?.nonce) { _, newNonce in
                if !isRegularSizeClass,
                   newNonce != nil,
                   store.activeMode == .reader,
                   store.dailySessionLaunchRequest == nil,
                   compactTab != .reader {
                    var instant = Transaction()
                    instant.disablesAnimations = true
                    withTransaction(instant) {
                        compactTab = .reader
                    }
                }
            }
    }

    private func routeToDailyWorkspace(isRegular: Bool? = nil) {
        if store.isAppearancePopoverPresented {
            store.isAppearancePopoverPresented = false
        }
        let regular = isRegular ?? isRegularSizeClass
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            if regular {
                if !showRegularDailyWorkspace {
                    showRegularDailyWorkspace = true
                }
            } else if compactTab != .daily {
                compactTab = .daily
            }
        }
    }

    private func triggerOnDemandDatasetsIfNeeded(for mode: AppMode) {
        switch mode {
        case .hackage:
            if !repository.isHackageIndexLoaded && !repository.isLoadingHackageIndex {
                Task {
                    await repository.loadHackageIndexIfNeeded()
                }
            }
        case .typeclass, .patterns:
            if !repository.isCoreSecondaryLoaded {
                Task {
                    await repository.ensureCoreSecondaryLoaded()
                }
            }
        case .reader, .reduction:
            break
        }
    }

    private func syncCompactNavigation(for mode: AppMode) {
        guard !isRegularSizeClass else { return }
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            switch mode {
            case .reader:
                if compactTab != .reader { compactTab = .reader }
            case .reduction:
                if compactTab != .reduction { compactTab = .reduction }
            case .typeclass:
                if compactTab != .typeclass { compactTab = .typeclass }
            case .hackage, .patterns:
                if compactMorePath != [mode] {
                    compactMorePath = [mode]
                }
                if compactTab != .reference {
                    compactTab = .reference
                }
            }
        }
    }
}

// MARK: - Compact Width Layout (Duolingo × Craft iPhone Workspace)

private struct CompactRootWorkspaceView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Binding var compactTab: CompactRootTab
    @Binding var compactMorePath: [AppMode]

    @State private var compactSidebarMode: AppMode? = nil
    @State private var lastVisitedReferenceMode: AppMode? = nil

    private static let referenceModes: [AppMode] = [.hackage, .patterns]

    private var compactReaderTitle: String {
        if let chapter = repository.chapter(id: store.activeChapterId) {
            return "第 \(chapter.formattedNumber) 章"
        }
        return "精读"
    }

    private var compactReductionTitle: String {
        store.reductionSubmode == .playgrounds ? "交互工坊" : AppMode.reduction.title
    }

    private var shouldHideTabBar: Bool {
        compactTab == .reader && store.isCompactDoodleModeActive
    }

    private var canReturnToGraphFromReader: Bool {
        (store.compactReturnOrigin?.sourceMode == .typeclass
            && store.compactReturnOrigin?.destinationMode == .reader)
            || TypeclassCompactNavigationMemory.shared.pendingReturnFromExternalModule
    }

    private func canReturnToGraphFromReference(_ mode: AppMode) -> Bool {
        (store.compactReturnOrigin?.sourceMode == .typeclass
            && store.compactReturnOrigin?.destinationMode == mode)
            || TypeclassCompactNavigationMemory.shared.pendingReturnFromExternalModule
    }

    var body: some View {
        VStack(spacing: 0) {
            activeCompactTabContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
                .overlay(alignment: .bottom) {
                    RootHudToastOverlayView(extraBottom: 0, isCompactWorkspace: true)
                        .modifier(LiveStudioPaletteProvider())
                }

            if !shouldHideTabBar {
                CompactDuolingoTabBar(
                    selectedTab: compactTab,
                    activeReferenceMode: compactMorePath.last,
                    isLandscape: verticalSizeClass == .compact,
                    onSelect: { target in
                        handleTabSelection(target)
                    }
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.canvas.ignoresSafeArea())
        .onAppear {
            if let top = compactMorePath.last {
                lastVisitedReferenceMode = top
            }
            if compactTab == .daily && !repository.isCoreSecondaryLoaded {
                Task {
                    await repository.ensureCoreSecondaryLoaded()
                }
            }
        }
        .onChange(of: compactTab) { _, newTab in
            syncStoreMode(for: newTab)
        }
        .onChange(of: compactMorePath) { oldPath, newPath in
            if let top = newPath.last {
                if lastVisitedReferenceMode != top {
                    lastVisitedReferenceMode = top
                }
                if compactTab == .reference && store.activeMode != top {
                    store.activeMode = top
                }
            } else if !oldPath.isEmpty,
                      compactTab == .reference,
                      (store.compactReturnOrigin?.sourceMode == .typeclass
                          || TypeclassCompactNavigationMemory.shared.pendingReturnFromExternalModule) {
                // Interactive pop / back while jumped from Graph -> defer cleanly to next turn
                // so NavigationRequestObserver never updates twice in a single frame.
                Task { @MainActor in
                    returnToGraphOrigin()
                }
            }
        }
        .onChange(of: store.dailySessionLaunchRequest?.id) { _, newId in
            if newId != nil, compactSidebarMode != nil {
                compactSidebarMode = nil
            }
        }
        .sheet(item: $compactSidebarMode) { mode in
            NavigationStack {
                compactSidebarView(for: mode)
                    .navigationTitle(mode.title)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("完成") {
                                compactSidebarMode = nil
                            }
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.accent)
                        }
                    }
            }
            .modifier(LiveStudioAppearanceProvider())
            .environment(\.isCompactSidebarSheet, true)
            .environment(\.dismissCompactDirectorySheet, {
                compactSidebarMode = nil
            })
            .presentationDetents(verticalSizeClass == .compact ? [.large] : [.medium, .large])
            .presentationBackground(palette.sidebarBackground)
            .preferredColorScheme(store.readerAppearance.preferredColorScheme)
            .tint(palette.accent)
            .onChange(of: store.activeChapterId) { _, _ in
                if mode == .reader, compactSidebarMode != nil { compactSidebarMode = nil }
            }
            .onChange(of: store.readerScrollRequest) { _, newValue in
                if mode == .reader, newValue != nil, compactSidebarMode != nil { compactSidebarMode = nil }
            }
        }
    }

    @ViewBuilder
    private var activeCompactTabContent: some View {
        switch compactTab {
        case .daily:
            NavigationStack {
                DailyLessonHomeView(
                    launchRequest: store.dailySessionLaunchRequest,
                    onConsumeLaunchRequest: { requestId in
                        store.consumeDailyLessonLaunchRequest(id: requestId)
                    },
                    onOpenChapterInReader: { chapterId, sectionId in
                        openChapterInReader(chapterId: chapterId, sectionId: sectionId)
                    },
                    onOpenStudioTab: { mode in
                        openStudioMode(mode)
                    }
                )
                .background(palette.canvas.ignoresSafeArea())
                .navigationTitle("今日日课")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        StudioAppearanceButton()
                    }
                }
            }

        case .reader:
            NavigationStack {
                ChapterReaderView()
                    .environment(\.owningWorkspaceMode, .reader)
                    .background(palette.canvas.ignoresSafeArea())
                    .navigationTitle(compactReaderTitle)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            HStack(spacing: 2) {
                                if canReturnToGraphFromReader {
                                    compactReturnToGraphButton
                                }
                                compactDirectoryButton(for: .reader, label: "章节目录")
                            }
                        }
                        ToolbarItem(placement: .topBarTrailing) {
                            StudioAppearanceButton()
                        }
                    }
            }

        case .reduction:
            NavigationStack {
                ReductionDetailView()
                    .environment(\.owningWorkspaceMode, .reduction)
                    .background(palette.canvas.ignoresSafeArea())
                    .navigationTitle(compactReductionTitle)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            compactDirectoryButton(for: .reduction, label: "归约场景目录")
                        }
                        ToolbarItem(placement: .topBarTrailing) {
                            StudioAppearanceButton()
                        }
                    }
            }

        case .typeclass:
            NavigationStack {
                TypeclassDetailView()
                    .environment(\.owningWorkspaceMode, .typeclass)
                    .background(palette.canvas.ignoresSafeArea())
                    .navigationTitle(AppMode.typeclass.title)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            compactDirectoryButton(for: .typeclass, label: "类型类与 Typed Holes 目录")
                        }
                        ToolbarItem(placement: .topBarTrailing) {
                            StudioAppearanceButton()
                        }
                    }
            }

        case .reference:
            NavigationStack(path: $compactMorePath) {
                CompactReferenceHubView(
                    modes: Self.referenceModes,
                    lastVisitedMode: lastVisitedReferenceMode,
                    onOpenMode: { mode in
                        openReferenceMode(mode)
                    },
                    onOpenWorkshop: {
                        openInteractiveWorkshop()
                    }
                )
                .navigationTitle("速查与精进")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        StudioAppearanceButton()
                    }
                }
                .navigationDestination(for: AppMode.self) { mode in
                    let showGraphBack = canReturnToGraphFromReference(mode)
                    compactDetailView(for: mode)
                        .environment(\.owningWorkspaceMode, mode)
                        .background(palette.canvas.ignoresSafeArea())
                        .navigationTitle(mode.title)
                        .navigationBarTitleDisplayMode(.inline)
                        .navigationBarBackButtonHidden(showGraphBack)
                        .toolbar {
                            if showGraphBack {
                                ToolbarItem(placement: .topBarLeading) {
                                    compactReturnToGraphButton
                                }
                            }
                            ToolbarItem(placement: .topBarTrailing) {
                                compactDirectoryButton(for: mode, label: "\(mode.title)目录")
                            }
                        }
                }
            }
        }
    }

    private var compactReturnToGraphButton: some View {
        let contextLabel = TypeclassCompactNavigationMemory.shared.returnContextTitle
            ?? store.compactReturnOrigin?.label
            ?? "图谱"
        return Button {
            returnToGraphOrigin()
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "chevron.left")
                    .font(.subheadline.weight(.semibold))
                    .accessibilityHidden(true)
                Text("图谱")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(palette.accent)
            .padding(.horizontal, 4)
            .frame(minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .accessibilityLabel(contextLabel)
        .accessibilityIdentifier("compactReturnToGraphButton")
    }

    private func returnToGraphOrigin() {
        StudioHaptics.selection()
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            TypeclassCompactNavigationMemory.shared.consumePendingReturn()
            _ = store.returnToCompactOrigin()
            if store.typeclassSubmode != .graph {
                store.typeclassSubmode = .graph
            }
            if store.activeMode != .typeclass {
                store.activeMode = .typeclass
            }
            if !compactMorePath.isEmpty {
                compactMorePath.removeAll()
            }
            if compactTab != .typeclass {
                compactTab = .typeclass
            }
        }
    }

    private func handleTabSelection(_ target: CompactRootTab) {
        StudioHaptics.selection()
        store.clearCompactReturnOrigin()
        if target != .typeclass {
            TypeclassCompactNavigationMemory.shared.consumePendingReturn()
        }
        if target == .reference && compactTab == .reference {
            if let currentTop = compactMorePath.last {
                lastVisitedReferenceMode = currentTop
                compactMorePath.removeAll()
            }
            return
        }
        guard compactTab != target else { return }
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            compactTab = target
        }
    }

    private func syncStoreMode(for tab: CompactRootTab) {
        switch tab {
        case .daily:
            if !repository.isCoreSecondaryLoaded {
                Task {
                    await repository.ensureCoreSecondaryLoaded()
                }
            }
        case .reader:
            if store.activeMode != .reader { store.activeMode = .reader }
        case .reduction:
            if store.activeMode != .reduction { store.activeMode = .reduction }
        case .typeclass:
            if store.activeMode != .typeclass { store.activeMode = .typeclass }
        case .reference:
            if let top = compactMorePath.last, store.activeMode != top {
                store.activeMode = top
            }
        }
    }

    private func openChapterInReader(chapterId: Int, sectionId: String?) {
        StudioHaptics.selection()
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            if let sectionId, !sectionId.isEmpty {
                store.jumpToSection(chapterId: chapterId, sectionId: sectionId)
            } else {
                store.jumpToChapter(chapterId)
            }
            if compactTab != .reader {
                compactTab = .reader
            }
        }
    }

    private func openStudioMode(_ mode: AppMode) {
        StudioHaptics.selection()
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            switch mode {
            case .reader:
                if store.activeMode != .reader { store.activeMode = .reader }
                if compactTab != .reader { compactTab = .reader }
            case .reduction:
                if store.activeMode != .reduction { store.activeMode = .reduction }
                if compactTab != .reduction { compactTab = .reduction }
            case .typeclass:
                if store.activeMode != .typeclass { store.activeMode = .typeclass }
                if compactTab != .typeclass { compactTab = .typeclass }
            case .hackage, .patterns:
                lastVisitedReferenceMode = mode
                if compactMorePath != [mode] {
                    compactMorePath = [mode]
                }
                if store.activeMode != mode { store.activeMode = mode }
                if compactTab != .reference { compactTab = .reference }
            }
        }
    }

    private func openReferenceMode(_ mode: AppMode) {
        StudioHaptics.selection()
        store.clearCompactReturnOrigin()
        lastVisitedReferenceMode = mode
        if compactMorePath != [mode] {
            compactMorePath = [mode]
        }
        if store.activeMode != mode {
            store.activeMode = mode
        }
    }

    private func openInteractiveWorkshop() {
        StudioHaptics.selection()
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            store.jumpToPlayground(store.selectedPlayground)
            if compactTab != .reduction {
                compactTab = .reduction
            }
        }
    }

    private func compactDirectoryButton(for mode: AppMode, label: String) -> some View {
        Button {
            StudioHaptics.selection()
            compactSidebarMode = mode
        } label: {
            Image(systemName: "sidebar.left")
                .font(.body.weight(.medium))
                .foregroundStyle(palette.ink)
                .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .tint(palette.ink)
        .hoverEffect(.highlight)
        .accessibilityLabel("打开\(label)")
    }

    @ViewBuilder
    private func compactSidebarView(for mode: AppMode) -> some View {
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

    @ViewBuilder
    private func compactDetailView(for mode: AppMode) -> some View {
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

// MARK: - Opaque Craft × Duolingo Tactile Bottom Tab Bar (Original Option B 2.5D Icons)

private struct CompactDuolingoTabBar: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let selectedTab: CompactRootTab
    let activeReferenceMode: AppMode?
    let isLandscape: Bool
    let onSelect: (CompactRootTab) -> Void

    private static let popSpring: Animation = .spring(response: 0.26, dampingFraction: 0.72)

    private var activeReferenceIndicatorText: String? {
        guard let activeReferenceMode else { return nil }
        switch activeReferenceMode {
        case .hackage:
            return "Hackage"
        case .patterns:
            return "模式"
        default:
            return nil
        }
    }

    var body: some View {
        HStack(spacing: isLandscape ? 6 : 4) {
            ForEach(CompactRootTab.allCases) { tab in
                tabItemButton(for: tab)
            }
        }
        .padding(.horizontal, isLandscape ? 10 : 6)
        .padding(.top, isLandscape ? 3 : 6)
        .padding(.bottom, isLandscape ? 3 : 4)
        .frame(maxWidth: .infinity)
        .frame(height: isLandscape ? 40 : nil)
        .background {
            palette.elevatedSurface
                .ignoresSafeArea(edges: .bottom)
        }
        .overlay(alignment: .top) {
            HairlineDivider(structural: true)
        }
        .shadow(
            color: Color.black.opacity(palette.isDark ? 0.34 : 0.06),
            radius: 8,
            x: 0,
            y: -2
        )
    }

    private func tabItemButton(for tab: CompactRootTab) -> some View {
        let isSelected = (selectedTab == tab)
        let kind = tab.iconKind
        let referenceCue = (tab == .reference) ? activeReferenceIndicatorText : nil
        let activeLabelColor = kind.foregroundAccent(isDark: palette.isDark)
        let pillCornerRadius: CGFloat = isLandscape ? 10 : 13

        return Button {
            onSelect(tab)
        } label: {
            Group {
                if isLandscape {
                    HStack(spacing: 4.5) {
                        DuolingoTactileIconView(
                            kind: kind,
                            isActive: isSelected,
                            isDark: palette.isDark,
                            size: 18
                        )
                        .offset(y: (!reduceMotion && isSelected) ? -1 : 0)

                        HStack(spacing: 2.5) {
                            Text(tab.title)
                                .font(.system(size: 11.5, weight: isSelected ? .bold : .medium))
                                .foregroundStyle(isSelected ? activeLabelColor : palette.secondaryInk)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)

                            if let referenceCue {
                                Text("·\(referenceCue)")
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(isSelected ? activeLabelColor.opacity(0.90) : kind.foregroundAccent(isDark: palette.isDark).opacity(0.85))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                            }
                        }
                    }
                    .padding(.horizontal, 6)
                    .frame(maxWidth: .infinity, minHeight: 34, maxHeight: 34)
                } else {
                    VStack(spacing: 2.5) {
                        DuolingoTactileIconView(
                            kind: kind,
                            isActive: isSelected,
                            isDark: palette.isDark,
                            size: 23
                        )
                        .offset(y: (!reduceMotion && isSelected) ? -1.5 : 0)

                        HStack(spacing: 2.5) {
                            Text(tab.title)
                                .font(.system(size: 10.5, weight: isSelected ? .bold : .medium))
                                .foregroundStyle(isSelected ? activeLabelColor : palette.secondaryInk)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)

                            if referenceCue != nil {
                                Circle()
                                    .fill(kind.foregroundAccent(isDark: palette.isDark))
                                    .frame(width: 4.5, height: 4.5)
                                    .accessibilityHidden(true)
                            }
                        }
                        .padding(.horizontal, 2)
                    }
                    .padding(.vertical, 4)
                    .frame(maxWidth: .infinity, minHeight: 46)
                }
            }
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: pillCornerRadius, style: .continuous)
                        .fill(kind.lipColor.opacity(palette.isDark ? 0.45 : 0.28))
                        .offset(y: 2)

                    RoundedRectangle(cornerRadius: pillCornerRadius, style: .continuous)
                        .fill(kind.tintFill(isDark: palette.isDark))
                        .overlay(
                            RoundedRectangle(cornerRadius: pillCornerRadius, style: .continuous)
                                .strokeBorder(
                                    kind.faceColor.opacity(palette.isDark ? 0.36 : 0.24),
                                    lineWidth: palette.isHighContrast ? 1.2 : 0.85
                                )
                        )
                }
                .padding(.bottom, 2)
                .opacity(isSelected ? 1.0 : 0.0)
                .animation(
                    reduceMotion ? nil : .easeOut(duration: 0.16),
                    value: isSelected
                )
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(referenceCue.map { "\(tab.title) · \($0)" } ?? tab.title)
        .accessibilityIdentifier("compactDuolingoTab_\(tab.rawValue)")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : [.isButton])
        .accessibilityHint(
            (tab == .reference && isSelected && activeReferenceMode != nil)
                ? "再次轻点返回速查入口"
                : ""
        )
    }
}

// MARK: - Isolated Root Overlays & Compact Reference Hub (Zero RootShellView Fan-Out)

private struct RootHudToastOverlayView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    let extraBottom: CGFloat
    var isCompactWorkspace: Bool = false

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

private struct RootScratchpadSheetModifier: ViewModifier {
    @Environment(AppStateStore.self) private var store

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

private struct CompactReferenceHubView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    let modes: [AppMode]
    let lastVisitedMode: AppMode?
    let onOpenMode: (AppMode) -> Void
    let onOpenWorkshop: () -> Void

    private func iconKind(for mode: AppMode) -> DuolingoTactileIconKind {
        switch mode {
        case .hackage:
            return .reference
        case .patterns:
            return .graph
        case .reduction:
            return .reduction
        case .typeclass:
            return .graph
        case .reader:
            return .reader
        }
    }

    private func badgeText(for mode: AppMode) -> String {
        switch mode {
        case .hackage:
            let curatedCount = repository.hackageSignatures.count
            return curatedCount > 0 ? "\(curatedCount) 精选 · 全量 Hoogle" : "Hoogle 签名检索"
        case .patterns:
            let count = repository.fpPatterns.count
            return count > 0 ? "\(count) 篇工程对比" : "反模式 vs 地道写法"
        default:
            return mode.shortTitle
        }
    }

    private func resumePreviewSubtitle(for mode: AppMode) -> String {
        switch mode {
        case .hackage:
            switch store.hackageScope {
            case .curated:
                if let id = store.selectedCuratedSignatureId,
                   let sig = repository.hackageSignature(id: id) {
                    return "当前停留：\(sig.name) · \(sig.module)"
                }
            case .indexSignatures:
                if let sig = store.selectedIndexSignature {
                    return "当前停留：\(sig.symbolName) · \(sig.packageName)"
                }
            case .packages:
                if let pkg = store.selectedIndexPackage {
                    return "当前停留：\(pkg.name) v\(pkg.version)"
                }
            }
            return "接着翻上次查的 Hackage 签名和生态包"
        case .patterns:
            if let id = store.selectedPatternId,
               let item = repository.fpPattern(id: id) {
                return "当前停留：\(item.num) · \(item.title)"
            }
            return "接着对比上次看的函数式惯用写法"
        default:
            return mode.subtitle
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Craft × Duolingo Hub Opener
                HStack(alignment: .center, spacing: 14) {
                    DuolingoTactileIconView(
                        kind: .reference,
                        isActive: true,
                        isDark: palette.isDark,
                        size: 42
                    )

                    VStack(alignment: .leading, spacing: 3) {
                        Text("速查与精进")
                            .font(EditorialFonts.scaled(22, weight: .bold, scale: fontScale))
                            .foregroundStyle(palette.ink)
                            .fixedSize(horizontal: false, vertical: true)

                        Text("查函数签名、避常见坑、顺手去工坊玩两把，都在这儿！")
                            .font(EditorialFonts.scaledFootnote(fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.top, 4)

                // Quick-Resume Card when returning from Hackage or Patterns (#13)
                if let lastMode = lastVisitedMode {
                    let resumeKind = iconKind(for: lastMode)
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 8) {
                            Text("接着上次看")
                                .font(EditorialFonts.scaled(11.5, weight: .bold, scale: fontScale))
                                .foregroundStyle(resumeKind.foregroundAccent(isDark: palette.isDark))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(resumeKind.tintFill(isDark: palette.isDark))
                                )

                            Spacer(minLength: 8)

                            Text("已返回入口")
                                .font(EditorialFonts.scaled(11, weight: .medium, scale: fontScale))
                                .foregroundStyle(palette.mutedInk)
                        }

                        HStack(alignment: .center, spacing: 12) {
                            DuolingoTactileIconView(
                                kind: resumeKind,
                                isActive: true,
                                isDark: palette.isDark,
                                size: 36
                            )

                            VStack(alignment: .leading, spacing: 3) {
                                Text(lastMode.title)
                                    .font(EditorialFonts.scaledCardTitle(fontScale))
                                    .foregroundStyle(palette.ink)
                                    .fixedSize(horizontal: false, vertical: true)

                                Text(resumePreviewSubtitle(for: lastMode))
                                    .font(EditorialFonts.scaledFootnote(fontScale))
                                    .foregroundStyle(palette.secondaryInk)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            Button {
                                onOpenMode(lastMode)
                            } label: {
                                Text("接着看")
                                    .font(EditorialFonts.scaled(13, weight: .bold, scale: fontScale))
                            }
                            .buttonStyle(DuolingoTactileButtonStyle(kind: resumeKind, compact: true))
                            .fixedSize()
                        }
                    }
                    .padding(16)
                    .craftTactileCard(
                        palette: palette,
                        cornerRadius: StudioRadius.lg,
                        bevelColor: resumeKind.lipColor.opacity(palette.isDark ? 0.45 : 0.28)
                    )
                }

                // Core Reference Library Cards
                VStack(alignment: .leading, spacing: 12) {
                    EditorialSectionHeader(title: "随手速查书架")

                    ForEach(modes) { mode in
                        let kind = iconKind(for: mode)
                        Button {
                            onOpenMode(mode)
                        } label: {
                            HStack(alignment: .center, spacing: 14) {
                                DuolingoTactileIconView(
                                    kind: kind,
                                    isActive: true,
                                    isDark: palette.isDark,
                                    size: 40
                                )

                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 8) {
                                        Text(mode.title)
                                            .font(EditorialFonts.scaledCardTitle(fontScale))
                                            .foregroundStyle(palette.ink)
                                            .fixedSize(horizontal: false, vertical: true)

                                        Text(badgeText(for: mode))
                                            .font(EditorialFonts.scaled(10.5, weight: .semibold, scale: fontScale))
                                            .foregroundStyle(kind.foregroundAccent(isDark: palette.isDark))
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 2.5)
                                            .background(
                                                Capsule(style: .continuous)
                                                    .fill(kind.tintFill(isDark: palette.isDark))
                                            )
                                            .lineLimit(1)
                                    }

                                    Text(mode.subtitle)
                                        .font(EditorialFonts.scaledFootnote(fontScale))
                                        .foregroundStyle(palette.secondaryInk)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)

                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(palette.mutedInk)
                                    .accessibilityHidden(true)
                            }
                            .padding(16)
                            .contentShape(Rectangle())
                            .craftTactileCard(palette: palette, cornerRadius: StudioRadius.lg)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(mode.title)，\(mode.subtitle)")
                    }
                }

                // Interactive Workshop Quick-Jump Card (Showcases Option B `.workshop` Brick Icon)
                VStack(alignment: .leading, spacing: 12) {
                    EditorialSectionHeader(title: "动手小实验室")

                    Button {
                        onOpenWorkshop()
                    } label: {
                        HStack(alignment: .center, spacing: 14) {
                            DuolingoTactileIconView(
                                kind: .workshop,
                                isActive: true,
                                isDark: palette.isDark,
                                size: 40
                            )

                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 8) {
                                    Text("交互工坊")
                                        .font(EditorialFonts.scaledCardTitle(fontScale))
                                        .foregroundStyle(palette.ink)

                                    Text("进来玩玩")
                                        .font(EditorialFonts.scaled(10.5, weight: .semibold, scale: fontScale))
                                        .foregroundStyle(DuolingoTactileIconKind.workshop.foregroundAccent(isDark: palette.isDark))
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2.5)
                                        .background(
                                            Capsule(style: .continuous)
                                                .fill(DuolingoTactileIconKind.workshop.tintFill(isDark: palette.isDark))
                                        )
                                }

                                Text("魔方群作用、音乐循环、递归画布——边拨滑块边看纯函数怎么运转！")
                                    .font(EditorialFonts.scaledFootnote(fontScale))
                                    .foregroundStyle(palette.secondaryInk)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            Image(systemName: "arrow.up.right")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(DuolingoTactileIconKind.workshop.foregroundAccent(isDark: palette.isDark))
                                .accessibilityHidden(true)
                        }
                        .padding(16)
                        .contentShape(Rectangle())
                        .craftTactileCard(
                            palette: palette,
                            cornerRadius: StudioRadius.lg,
                            bevelColor: DuolingoTactileIconKind.workshop.lipColor.opacity(palette.isDark ? 0.42 : 0.24)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("打开交互工坊")
                }

                // Desktop Widget Card
                VStack(alignment: .leading, spacing: 12) {
                    EditorialSectionHeader(title: "主屏小搭子")

                    HStack(alignment: .center, spacing: 14) {
                        DuolingoTactileIconView(
                            kind: .reader,
                            isActive: true,
                            isDark: palette.isDark,
                            size: 36
                        )

                        VStack(alignment: .leading, spacing: 3) {
                            Text("每日一张 Haskell 概念卡")
                                .font(EditorialFonts.scaledCardTitle(fontScale))
                                .foregroundStyle(palette.ink)
                                .fixedSize(horizontal: false, vertical: true)

                            Text("把 λ 小组件放到 iPhone 主屏幕，每天亮屏瞄一眼就能顺手多记一个概念。")
                                .font(EditorialFonts.scaledFootnote(fontScale))
                                .foregroundStyle(palette.secondaryInk)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(16)
                    .craftTactileCard(palette: palette, cornerRadius: StudioRadius.lg)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 16)
            .padding(.bottom, 56)
        }
        .background(palette.canvas.ignoresSafeArea())
    }
}

// MARK: - 120fps Liquid-Stretch Interactive Mode Switcher Capsule (Pure GPU, Zero matchedGeometryEffect)

private struct StudioSegmentGeometrySnapshot: Equatable {
    let minX: Int
    let width: Int
}

/// Pure-GPU sliding liquid pill thumb driven by SwiftUI's `Animatable` pipeline at 120fps.
/// Stretches horizontally (`scaleX` up to `1.15`) and gently squashes vertically (`scaleY` down to `0.93`)
/// during both tap-flight transitions and interactive finger drag-scrubbing, settling smoothly back to `1.0`.
private struct LiquidPillThumb: View, Animatable {
    var centerX: CGFloat
    var width: CGFloat
    var stretchFactor: CGFloat

    let height: CGFloat
    let travelFromX: CGFloat
    let travelToX: CGFloat
    let accentColor: Color
    let isDark: Bool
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
            let distanceWeight = min(max(travelSpan / 170.0, 0.56), 1.0)
            glideStretch = bell * distanceWeight
        } else {
            glideStretch = 0
        }
        return min(max(glideStretch, stretchFactor), 1.0)
    }

    var body: some View {
        let stretch = effectiveStretch
        let scaleX = 1.0 + 0.15 * stretch
        let scaleY = 1.0 - 0.07 * stretch
        let pillWidth = max(width, EditorialMetrics.minTapTarget)

        Capsule()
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
                Capsule()
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(isDark ? 0.34 : 0.44),
                                Color.white.opacity(0.06),
                                Color.clear
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.75
                    )
            )
            .shadow(
                color: Color.black.opacity(isDark ? 0.30 : 0.12),
                radius: 4.5,
                x: 0,
                y: 1.5
            )
            .frame(width: pillWidth, height: height)
            .scaleEffect(x: scaleX, y: scaleY, anchor: .center)
            .offset(x: centerX - pillWidth * 0.5)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct StudioModeSwitcherCapsule: View {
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

// MARK: - Compact Tab Identifier

private enum CompactRootTab: String, CaseIterable, Identifiable, Hashable {
    case daily
    case reader
    case reduction
    case typeclass
    case reference

    var id: String { rawValue }

    var title: String {
        switch self {
        case .daily: return "今日"
        case .reader: return "精读"
        case .reduction: return "归约"
        case .typeclass: return "图谱"
        case .reference: return "速查"
        }
    }

    var iconKind: DuolingoTactileIconKind {
        switch self {
        case .daily: return .daily
        case .reader: return .reader
        case .reduction: return .reduction
        case .typeclass: return .graph
        case .reference: return .reference
        }
    }
}

// MARK: - Calm Static Editorial Loading Splash

struct EditorialLoadingSplashView: View {
    @Environment(\.editorialPalette) private var palette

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
