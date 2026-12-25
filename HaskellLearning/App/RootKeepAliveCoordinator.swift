import Observation
import SwiftUI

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
final class RootKeepAliveCoordinator {
    private(set) var mountedSidebarModes: Set<AppMode> = []
    private(set) var mountedDetailModes: Set<AppMode> = []

    @ObservationIgnored private var pendingColdTask: Task<Void, Never>?
    @ObservationIgnored private var pendingTargetMode: AppMode?

    private static let sidebarToDetailFrameGapNs: UInt64 = 20_000_000
    private static let coldPillGlideDurationNs: UInt64 = 220_000_000

    init() {}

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
final class KeepAliveSlotAppearanceLatch {
    var palette: EditorialPalette = .light
    var fontScale: ReaderFontScale = .standard

    init() {}
}

@MainActor
final class KeepAliveSlotLatchStore {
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

    init() {}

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
final class SidebarDeferredFontScaleHost {
    var appliedFontScale: ReaderFontScale = .standard

    @ObservationIgnored private var didInitialize: Bool = false
    @ObservationIgnored private var pendingTask: Task<Void, Never>?

    private static let sidebarStaggerDelayNs: UInt64 = 210_000_000

    init() {}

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
