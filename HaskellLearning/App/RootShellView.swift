import SwiftUI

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

    init() {}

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
        .firstPocketExperiencePresenter()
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
                store.resolvedTheme,
                highContrast: colorSchemeContrast == .increased
            )
            sidebarFontScaleHost.syncImmediatelyIfUnset(store.effectiveFontScale)
            slotLatchStore.syncMode(
                store.activeMode,
                palette: initialPalette,
                fontScale: store.effectiveFontScale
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
            sidebarFontScaleHost.syncImmediatelyIfUnset(store.effectiveFontScale)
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
            store.resolvedTheme,
            highContrast: colorSchemeContrast == .increased
        )
        slotLatchStore.syncMode(.reader, palette: livePalette, fontScale: store.effectiveFontScale)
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
            store.resolvedTheme,
            highContrast: colorSchemeContrast == .increased
        )
        slotLatchStore.syncMode(mode, palette: livePalette, fontScale: store.effectiveFontScale)
        keepAliveCoordinator.ensureMounted(mode)
        if store.activeMode != mode {
            store.activeMode = mode
        }
    }
}

// MARK: - Root Mode Sync Observer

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
