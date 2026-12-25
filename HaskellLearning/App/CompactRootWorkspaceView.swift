import SwiftUI

// MARK: - Compact Width Layout (Duolingo × Craft iPhone Workspace)

struct CompactRootWorkspaceView: View {
    @Environment(AppStateStore.self) var store
    @Environment(CurriculumRepository.self) var repository
    @Environment(\.editorialPalette) var palette
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Binding var compactTab: CompactRootTab
    @Binding var compactMorePath: [AppMode]

    @State var compactSidebarMode: AppMode? = nil
    @State var lastVisitedReferenceMode: AppMode? = nil

    static let referenceModes: [AppMode] = [.hackage, .patterns]

    init(
        compactTab: Binding<CompactRootTab>,
        compactMorePath: Binding<[AppMode]>
    ) {
        self._compactTab = compactTab
        self._compactMorePath = compactMorePath
    }

    private var shouldHideTabBar: Bool {
        compactTab == .reader && store.isCompactDoodleModeActive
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

    // MARK: - Compact Navigation & Return-to-Graph Routing

    func returnToGraphOrigin() {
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

    func openChapterInReader(chapterId: Int, sectionId: String?) {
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

    func openStudioMode(_ mode: AppMode) {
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

    func openReferenceMode(_ mode: AppMode) {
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

    func openInteractiveWorkshop() {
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
}
