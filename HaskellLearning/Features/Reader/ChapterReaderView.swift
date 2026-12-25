import Observation
import QuartzCore
import SwiftUI
import UIKit

// MARK: - Zero-Overhead Interactive Tap Gate (Prevents Chrome Toggle on Inner SwiftUI Button Taps)

@MainActor
enum ReaderInteractiveTapGate {
    private static var lastHandledUptime: CFTimeInterval = 0

    static func markHandled() {
        lastHandledUptime = CACurrentMediaTime()
    }

    static var wasRecentlyHandled: Bool {
        (CACurrentMediaTime() - lastHandledUptime) < 0.14
    }
}

// MARK: - Immutable Row Action Router & Isolated Scratchpad Refresh Signal

@MainActor
final class ReaderBlockActionRouter {
    var onOpenScratchpad: (Int) -> Void = { _ in }
    var onNavigateChapter: (Int) -> Void = { _ in }
    var onScrollToAnchor: (Int, String) -> Void = { _, _ in }
    var onLookupTypeQuery: (String) -> Void = { _ in }
    var onInspectCodeSymbol: (String, CGRect) -> Bool = { _, _ in false }
    var onScrollStarted: () -> Void = {}
    var onCelebrate: (StudioCelebrationKind, String, String?) -> Void = { _, _, _ in }
    var onToggleSectionCompleted: (Int, String) -> Void = { _, _ in }

    func openScratchpad(chapterId: Int) {
        ReaderInteractiveTapGate.markHandled()
        onOpenScratchpad(chapterId)
    }

    func navigateChapter(_ targetId: Int) {
        ReaderInteractiveTapGate.markHandled()
        onNavigateChapter(targetId)
    }

    func scrollToAnchor(chapterId: Int, anchorId: String) {
        ReaderInteractiveTapGate.markHandled()
        onScrollToAnchor(chapterId, anchorId)
    }

    func lookupTypeQuery(_ query: String) {
        ReaderInteractiveTapGate.markHandled()
        onLookupTypeQuery(query)
    }

    func inspectCodeSymbol(_ rawToken: String, anchorWindowRect: CGRect) -> Bool {
        onInspectCodeSymbol(rawToken, anchorWindowRect)
    }

    func notifyScrollStarted() {
        onScrollStarted()
    }

    func celebrate(kind: StudioCelebrationKind, title: String, subtitle: String? = nil) {
        onCelebrate(kind, title, subtitle)
    }

    func toggleSectionCompleted(chapterId: Int, sectionId: String) {
        ReaderInteractiveTapGate.markHandled()
        onToggleSectionCompleted(chapterId, sectionId)
    }
}

/// Per-window weak router registry so `MonographCodeSurfaceUIView` taps route to the exact
/// `ChapterReaderView` owning that `UIWindow` (100% isolated across iPadOS Split-View Dual-Window!).
@MainActor
final class ReaderCodeSymbolTapRegistry {
    static let shared = ReaderCodeSymbolTapRegistry()

    private struct WeakEntry {
        weak var router: ReaderBlockActionRouter?
    }

    private var entriesByWindow: [ObjectIdentifier: WeakEntry] = [:]

    func register(router: ReaderBlockActionRouter, for window: UIWindow) {
        entriesByWindow[ObjectIdentifier(window)] = WeakEntry(router: router)
    }

    func unregister(router: ReaderBlockActionRouter, for windowId: ObjectIdentifier) {
        if entriesByWindow[windowId]?.router === router || entriesByWindow[windowId]?.router == nil {
            entriesByWindow.removeValue(forKey: windowId)
        }
    }

    func dispatch(token: String, anchorWindowRect: CGRect, in window: UIWindow?) -> Bool {
        if let window, let router = entriesByWindow[ObjectIdentifier(window)]?.router {
            return router.inspectCodeSymbol(token, anchorWindowRect: anchorWindowRect)
        }
        return false
    }
}

@MainActor
@Observable
final class ReaderScratchpadRefreshSignal {
    var refreshNonce: Int = 0
}

// MARK: - Isolated Scroll State (Zero 60Hz Mutations During Active Scroll)

@MainActor
@Observable
final class ReaderScrollState {
    var progress: Double = 0
    var activeSectionIndex: Int = 0
    /// Updated ONLY on 240ms scroll idle or programmatic jump so `ReaderSectionPersistenceObserver` never wakes mid-scroll!
    var settledSectionIndex: Int = 0
    var isReadingChromeVisible: Bool = true

    func reset() {
        if progress != 0 { progress = 0 }
        if activeSectionIndex != 0 { activeSectionIndex = 0 }
        if settledSectionIndex != 0 { settledSectionIndex = 0 }
        if !isReadingChromeVisible { isReadingChromeVisible = true }
    }

    func prepareForProgrammaticScroll() {
        if !isReadingChromeVisible {
            isReadingChromeVisible = true
        }
    }

    func toggleReadingChrome() {
        isReadingChromeVisible.toggle()
    }

    func hideReadingChrome() {
        if isReadingChromeVisible {
            isReadingChromeVisible = false
        }
    }

    /// Pure GPU chrome reveal during upward scroll: flips ONLY `isReadingChromeVisible`
    /// without re-evaluating `AppleBooksReadingFolioLivePill` text or waking persistence observers!
    func showReadingChromeOnly() {
        if !isReadingChromeVisible {
            isReadingChromeVisible = true
        }
    }

    func syncSnapshot(progress next: Double, sectionIndex: Int, showChrome: Bool) {
        let clamped = min(max(next, 0.0), 1.0)
        if abs(clamped - progress) >= 0.005 || (clamped == 0 && progress != 0) || (clamped == 1 && progress != 1) {
            progress = clamped
        }
        if activeSectionIndex != sectionIndex {
            activeSectionIndex = sectionIndex
        }
        if showChrome && !isReadingChromeVisible {
            isReadingChromeVisible = true
        }
    }

    func syncOnScrollIdle(progress next: Double, sectionIndex: Int, ensureChromeVisible: Bool) {
        let clamped = min(max(next, 0.0), 1.0)
        if abs(clamped - progress) >= 0.005 || (clamped == 0 && progress != 0) || (clamped == 1 && progress != 1) {
            progress = clamped
        }
        if activeSectionIndex != sectionIndex {
            activeSectionIndex = sectionIndex
        }
        if settledSectionIndex != sectionIndex {
            settledSectionIndex = sectionIndex
        }
        if ensureChromeVisible && !isReadingChromeVisible {
            isReadingChromeVisible = true
        }
    }

    func syncIdleMetrics(progress next: Double, sectionIndex: Int) {
        let clamped = min(max(next, 0.0), 1.0)
        if abs(clamped - progress) >= 0.005 || (clamped == 0 && progress != 0) || (clamped == 1 && progress != 1) {
            progress = clamped
        }
        if activeSectionIndex != sectionIndex {
            activeSectionIndex = sectionIndex
        }
        if settledSectionIndex != sectionIndex {
            settledSectionIndex = sectionIndex
        }
    }

    func jumpToSection(index: Int, totalSections: Int, progress nextProgress: Double? = nil) {
        guard totalSections > 0 else { return }
        let clampedIdx = min(max(index, 0), totalSections - 1)
        if activeSectionIndex != clampedIdx {
            activeSectionIndex = clampedIdx
        }
        if settledSectionIndex != clampedIdx {
            settledSectionIndex = clampedIdx
        }
        if let nextProgress {
            let clamped = min(max(nextProgress, 0.0), 1.0)
            if abs(clamped - progress) >= 0.005 {
                progress = clamped
            }
        }
        prepareForProgrammaticScroll()
    }

    static func resolveSectionIndex(
        for progress: Double,
        totalSections: Int,
        sectionFractions: [Double]
    ) -> Int {
        guard totalSections > 0 else { return 0 }
        let maxIdx = totalSections - 1
        if progress <= 0.015 { return 0 }
        if progress >= 0.965 { return maxIdx }
        guard !sectionFractions.isEmpty else { return 0 }
        let target = progress + 0.025
        var lo = 0
        var hi = sectionFractions.count - 1
        var candidate = 0
        while lo <= hi {
            let mid = (lo + hi) >> 1
            if sectionFractions[mid] <= target {
                candidate = mid
                lo = mid + 1
            } else {
                hi = mid - 1
            }
        }
        return min(max(candidate, 0), maxIdx)
    }
}

// MARK: - Isolated Section Landing Highlight State (Zero Parent Body Invalidation)

@MainActor
@Observable
final class ReaderSectionHighlightState {
    var highlightedSectionId: String? = nil
    @ObservationIgnored private var pulseTask: Task<Void, Never>?

    /// Defers the landing highlight pulse off the jump commit frame (`+80ms`) so jumps have 0ms highlight overhead!
    func schedulePulse(_ sectionId: String, delayNanoseconds: UInt64 = 80_000_000) {
        pulseTask?.cancel()
        pulseTask = Task { [weak self] in
            if delayNanoseconds > 0 {
                try? await Task.sleep(nanoseconds: delayNanoseconds)
            }
            guard !Task.isCancelled, let self else { return }
            self.highlightedSectionId = sectionId
            try? await Task.sleep(nanoseconds: 1_150_000_000)
            guard !Task.isCancelled else { return }
            if self.highlightedSectionId == sectionId {
                self.highlightedSectionId = nil
            }
        }
    }

    func reset() {
        pulseTask?.cancel()
        pulseTask = nil
        if highlightedSectionId != nil {
            highlightedSectionId = nil
        }
    }
}


/// Plain non-`@Observable` box tracking the most recently rendered chapter content so synchronous warm
/// font-scale cache hits inside `body` never trigger a second `@State preparedContent` relayout pass!
@MainActor
private final class ReaderDisplayContentBox {
    var lastDisplayed: PreparedChapterContent? = nil
}

private struct ReaderChapterCompletionPrompt: Equatable {
    let chapterId: Int
    let formattedNumber: String
    let chapterTitle: String
    let sectionCount: Int
}


// MARK: - Chapter Reader View (120fps Swiss-Japanese Mathematical Monograph)

public struct ChapterReaderView: View {
    private let chapterIdOverride: Int?
    @Binding private var scrollTargetSectionId: String?

    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var studioFontScale
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var standaloneChapterId: Int?
    @State private var showLocalScratchpad: Bool = false
    @State private var inspectedSymbol: ReaderSymbolInspectionResult? = nil
    @State private var inspectedSymbolAnchorWindowRect: CGRect = .zero

    // WeChat Read-style inline doodle mode & isolated 120fps imperative bridges
    @State private var isDoodleMode: Bool = false
    @State private var doodleStore = ReaderDoodleStore()
    @State private var inkScrollBridge = ReaderInkScrollBridge()

    // Isolated scroll, landing-highlight, UIKit scroll bridge, GPU transition, action router & scratchpad refresh signal:
    // NEVER observed inside `ChapterReaderView.body` during 120Hz scroll!
    @State private var scrollState = ReaderScrollState()
    @State private var sectionHighlightState = ReaderSectionHighlightState()
    @State private var progressBarController = ReaderProgressBarController()
    @State private var scrollBridgeController = ReaderScrollBridgeController()
    @State private var transitionController = ReaderChapterTransitionController()
    @State private var blockActionRouter = ReaderBlockActionRouter()
    @State private var scratchpadRefreshSignal = ReaderScratchpadRefreshSignal()
    @State private var displayContentBox = ReaderDisplayContentBox()

    // Quantized viewport metrics (rounded to 20pt buckets so zero layout churn)
    @State private var quantizedViewportWidth: CGFloat = 960

    // Pre-rendered off-main-thread chapter blocks, progressive Frame-0 window bounds, calm prewarm & delayed cold-loader guard
    @State private var preparedContent: PreparedChapterContent? = nil
    @State private var deferredBeforeBlockIndex: Int = 0
    @State private var renderedBlockLimit: Int = Int.max
    @State private var prewarmTask: Task<Void, Never>? = nil
    @State private var coldLoaderDelayTask: Task<Void, Never>? = nil
    @State private var showDelayedColdLoader: Bool = false

    // Unified Craft × Duolingo one-shot celebration overlay (0% idle CPU)
    @State private var isCelebrationPresented: Bool = false
    @State private var celebrationKind: StudioCelebrationKind = .verification
    @State private var celebrationTitle: String = ""
    @State private var celebrationSubtitle: String? = nil

    // Auto chapter-completion prompt when every section in a chapter is checked off
    @State private var pendingChapterCompletionPrompt: ReaderChapterCompletionPrompt? = nil
    @State private var deferredCompletionPromptTask: Task<Void, Never>? = nil

    public init(
        chapterIdOverride: Int? = nil,
        scrollTargetSectionId: Binding<String?> = .constant(nil)
    ) {
        self.chapterIdOverride = chapterIdOverride
        self._scrollTargetSectionId = scrollTargetSectionId
        self._standaloneChapterId = State(initialValue: chapterIdOverride)
    }

    public init(selectedSectionId: Binding<String?>) {
        self.init(chapterIdOverride: nil, scrollTargetSectionId: selectedSectionId)
    }

    private var effectiveChapterId: Int {
        standaloneChapterId ?? chapterIdOverride ?? store.activeChapterId
    }

    private var activeChapter: Chapter? {
        repository.chapter(id: effectiveChapterId)
    }

    private var preparationKey: PreparedChapterCacheKey {
        PreparedChapterCacheKey(
            chapterId: effectiveChapterId,
            isHighContrast: palette.isHighContrast,
            fontScale: studioFontScale,
            dynamicTypeBucket: ReaderFontScale.dynamicTypeBucket(for: dynamicTypeSize)
        )
    }

    /// Maps a chapter's `relatedLab` cleanly across all 5 `InteractivePlaygroundKind` cases.
    public static func relatedPlayground(for chapter: Chapter) -> InteractivePlaygroundKind? {
        InteractivePlaygroundKind.fromRelatedLab(chapter.relatedLab)
    }

    private var isRegularWidth: Bool {
        horizontalSizeClass == .regular
    }

    private var isWideDetail: Bool {
        quantizedViewportWidth >= 740
    }

    private var canShowMediaDiptych: Bool {
        quantizedViewportWidth >= 780
    }

    private var proseMaxWidth: CGFloat {
        if store.isFocusReadingMode && isRegularWidth {
            return min(
                EditorialMetrics.proseSpaciousWidth,
                max(EditorialMetrics.proseFocusedWidth, quantizedViewportWidth - 180)
            )
        }
        return EditorialMetrics.adaptiveReadingWidth(for: quantizedViewportWidth)
    }

    private var breakoutMaxWidth: CGFloat {
        min(proseMaxWidth + 116, EditorialMetrics.breakoutMaxWidth)
    }

    public var body: some View {
        let activePrepared = resolvedPreparedContent

        ZStack(alignment: .top) {
            // Opaque paper canvas backing ensures 0.24s GPU chapter transitions never alpha-blend over the shell backdrop on A10X
            palette.canvas.ignoresSafeArea()

            primaryReaderCanvas(activePrepared: activePrepared)

            // Pure-UIKit GPU snapshot overlay for locked-120fps chapter cross-dissolve & subtle directional drift
            ReaderChapterTransitionOverlay(controller: transitionController)
                .allowsHitTesting(false)
                .accessibilityHidden(true)

            // Delayed cold-build loader: ONLY appears if a rare uncached chapter build genuinely exceeds 140ms
            if showDelayedColdLoader {
                EditorialLottieLoadingView(
                    chapterNumber: activeChapter?.formattedNumber ?? String(format: "%02d", effectiveChapterId),
                    subtitle: activeChapter?.title
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(palette.canvas.opacity(0.94).ignoresSafeArea())
                .transition(.opacity)
            }

            // Opaque-to-canvas top bar veil & 2pt progress hairline for regular iPad.
            // Compact iPhone uses a non-overlapping `.safeAreaInset(edge: .top)` docked progress bar below!
            if isRegularWidth {
                regularTopProgressVeil
            }

            // Bottom Floating Control: WeChat Read Doodle Dock when active; regular iPad shows trailing Folio Pill
            bottomFloatingControl(activePrepared: activePrepared)

            // Anchored Tap-to-Inspect Symbol Inspector Card (positioned below/above tapped code line with caret)
            if let inspected = inspectedSymbol, !isDoodleMode {
                symbolInspectorLayer(inspected: inspected)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if !isRegularWidth {
                compactTopProgressBar(activePrepared: activePrepared)
            }
        }
        .studioCelebrationOverlay(
            isPresented: $isCelebrationPresented,
            kind: celebrationKind,
            title: celebrationTitle,
            subtitle: celebrationSubtitle
        )
        .alert(
            pendingChapterCompletionPrompt.map { "第 \($0.formattedNumber) 章全部小节都勾完啦！" } ?? "",
            isPresented: Binding(
                get: { pendingChapterCompletionPrompt != nil },
                set: { isPresented in
                    if !isPresented {
                        pendingChapterCompletionPrompt = nil
                    }
                }
            ),
            presenting: pendingChapterCompletionPrompt
        ) { prompt in
            Button("盖章：本章已精读") {
                confirmChapterCompletion(prompt)
            }
            Button("先不盖章", role: .cancel) {
                pendingChapterCompletionPrompt = nil
            }
        } message: { prompt in
            Text("你已经一路啃完本章全部 \(prompt.sectionCount) 个小节，要不要给本章盖个「已精读」通关章？")
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            (proxy.size.width / 20.0).rounded() * 20.0
        } action: { width in
            if width > 0 && abs(quantizedViewportWidth - width) >= 20 {
                quantizedViewportWidth = width
            }
        }
        .toolbar {
            ReaderDoodleToolbarContent(
                isStandalone: chapterIdOverride != nil,
                hasActiveChapter: activeChapter != nil,
                isDoodleMode: isDoodleMode,
                doodleStore: doodleStore,
                onToggleDoodle: { toggleDoodleMode() }
            )
        }
        .sheet(isPresented: $showLocalScratchpad) {
            PencilScratchpadView(chapterId: effectiveChapterId)
                .presentationDetents([.large])
        }
        .task(id: preparationKey) {
            await prepareChapterContent(for: preparationKey)
        }
        .onAppear {
            handleReaderAppear()
        }
        .onDisappear {
            handleReaderDisappear()
        }
        .background {
            if isDoodleMode && chapterIdOverride == nil {
                ReaderModeDoodleGuard {
                    exitDoodleMode()
                }
            }
            if inspectedSymbol != nil {
                if chapterIdOverride == nil {
                    WorkspaceActiveModeGuard(owningMode: .reader) {
                        dismissSymbolInspector()
                    }
                }
                ReaderSymbolInspectorScrollGuard {
                    dismissSymbolInspector()
                }
            }
        }
        .onChange(of: quantizedViewportWidth) { _, _ in
            dismissSymbolInspector()
        }
        .onChange(of: studioFontScale) { _, _ in
            dismissSymbolInspector()
        }
        .onChange(of: isDoodleMode) { _, newValue in
            syncCompactDoodleModeState(newValue)
        }
        .onChange(of: effectiveChapterId) { _, _ in
            handleEffectiveChapterChanged()
        }
        .onChange(of: showLocalScratchpad) { _, isPresented in
            if !isPresented {
                scratchpadRefreshSignal.refreshNonce &+= 1
            }
        }
    }

    @ViewBuilder
    private func primaryReaderCanvas(activePrepared: PreparedChapterContent?) -> some View {
        if let prepared = activePrepared {
            // Persistent SINGLE ReaderScrollCanvasView (zero `.id(prepared.chapterId)` UIScrollView teardown!)
            ReaderScrollCanvasView(
                prepared: prepared,
                palette: palette,
                fontScale: studioFontScale,
                proseMaxWidth: proseMaxWidth,
                breakoutMaxWidth: breakoutMaxWidth,
                isRegularWidth: isRegularWidth,
                isWideDetail: isWideDetail,
                isFocusReadingMode: store.isFocusReadingMode,
                canShowMediaDiptych: canShowMediaDiptych,
                isStandalone: chapterIdOverride != nil,
                isDoodleMode: isDoodleMode,
                doodleStore: doodleStore,
                inkScrollBridge: inkScrollBridge,
                scrollState: scrollState,
                sectionHighlightState: sectionHighlightState,
                progressBarController: progressBarController,
                scrollBridgeController: scrollBridgeController,
                transitionController: transitionController,
                actionRouter: blockActionRouter,
                scratchpadRefreshSignal: scratchpadRefreshSignal,
                deferredBeforeBlockIndex: $deferredBeforeBlockIndex,
                renderedBlockLimit: $renderedBlockLimit,
                scrollTargetSectionId: $scrollTargetSectionId
            )
        } else if !repository.isCoreLoaded || activeChapter != nil {
            EditorialLottieLoadingView(
                chapterNumber: activeChapter?.formattedNumber ?? String(format: "%02d", effectiveChapterId),
                subtitle: activeChapter?.title
            )
        } else {
            VStack(spacing: 14) {
                Image(systemName: "book.closed")
                    .font(.largeTitle)
                    .foregroundStyle(palette.mutedInk)
                Text("翻遍书架也没找到第 \(effectiveChapterId) 章")
                    .font(EditorialFonts.scaledHeading(studioFontScale))
                    .foregroundStyle(palette.ink)
                Button("回到第 01 章接着读") {
                    navigateToChapter(1)
                }
                .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var regularTopProgressVeil: some View {
        VStack(spacing: 0) {
            ReaderProgressHairlineView(
                controller: progressBarController,
                trackUIColor: UIColor(palette.hairline),
                fillUIColor: UIColor(palette.accent),
                barHeight: verticalSizeClass == .compact ? 2 : 2
            )
            .background(palette.canvas, ignoresSafeAreaEdges: .top)

            if verticalSizeClass != .compact {
                LinearGradient(
                    colors: [palette.canvas, palette.canvas.opacity(0)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 14)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func bottomFloatingControl(activePrepared: PreparedChapterContent?) -> some View {
        if isDoodleMode {
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                ReaderDoodleFloatingDock(
                    doodleStore: doodleStore,
                    chapterNumber: activePrepared?.formattedNumber
                        ?? activeChapter?.formattedNumber
                        ?? String(format: "%02d", effectiveChapterId),
                    onDone: { exitDoodleMode() }
                )
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if isRegularWidth, verticalSizeClass != .compact, let prepared = activePrepared, !prepared.sectionsMeta.isEmpty {
            AppleBooksReadingFolioPill(
                prepared: prepared,
                scrollState: scrollState,
                doodleStore: doodleStore,
                fontScale: studioFontScale,
                onJumpToAnchor: { anchorId, sectionIdx in
                    if let sectionIdx {
                        scrollState.jumpToSection(index: sectionIdx, totalSections: prepared.sectionsMeta.count)
                    }
                    triggerScrollToAnchor(anchorId, chapterId: prepared.chapterId)
                },
                onJumpToChapterAnchor: { targetChapterId, anchorId in
                    navigateToChapter(targetChapterId, anchorId: anchorId)
                },
                onToggleSectionCompleted: { chId, sectionId in
                    handleToggleSectionCompleted(
                        chapterId: chId,
                        sectionId: sectionId,
                        fromModalOverlay: true
                    )
                }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        }
    }

    private func symbolInspectorLayer(inspected: ReaderSymbolInspectionResult) -> some View {
        ReaderAnchoredSymbolInspectorOverlay(
            result: inspected,
            anchorWindowRect: inspectedSymbolAnchorWindowRect,
            fontScale: studioFontScale,
            onDismiss: { dismissSymbolInspector() },
            onOpenHackageCurated: { curatedId in
                dismissSymbolInspector()
                store.jumpToHackageCurated(id: curatedId)
            },
            onOpenHackageIndexSignature: { indexSig in
                dismissSymbolInspector()
                store.jumpToHackageIndexSignature(indexSig)
            },
            onOpenHackageQuery: { query in
                dismissSymbolInspector()
                store.jumpToHackage(query: query)
            },
            onOpenTypeclass: { typeclassId in
                dismissSymbolInspector()
                store.jumpToTypeclass(typeclassId)
            }
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .zIndex(25)
    }

    private func compactTopProgressBar(activePrepared: PreparedChapterContent?) -> some View {
        CompactReaderTopProgressBar(
            prepared: activePrepared,
            scrollState: scrollState,
            doodleStore: doodleStore,
            progressBarController: progressBarController,
            fontScale: studioFontScale,
            isDoodleMode: isDoodleMode,
            isCompactLandscape: verticalSizeClass == .compact,
            onJumpToAnchor: { anchorId, sectionIdx in
                if let prepared = activePrepared, let sectionIdx {
                    scrollState.jumpToSection(index: sectionIdx, totalSections: prepared.sectionsMeta.count)
                }
                if let chapterId = activePrepared?.chapterId {
                    triggerScrollToAnchor(anchorId, chapterId: chapterId)
                }
            },
            onJumpToChapterAnchor: { targetChapterId, anchorId in
                navigateToChapter(targetChapterId, anchorId: anchorId)
            },
            onToggleSectionCompleted: { chId, sectionId in
                handleToggleSectionCompleted(
                    chapterId: chId,
                    sectionId: sectionId,
                    fromModalOverlay: true
                )
            }
        )
    }

    private func handleReaderAppear() {
        syncActionRouter()
        syncCompactDoodleModeState(isDoodleMode)
        doodleStore.load(chapterId: effectiveChapterId, deferred: true)
        ReaderTypeMetadataPrewarmer.prewarmOnce()
        MonographCodeSurfacePool.shared.scheduleGentlePrewarm()
        MonographProseSurfacePool.shared.scheduleGentlePrewarm()
        // Pre-decode our custom Lottie loader asset off-main-thread so rare slow cold switches render cleanly
        if LottieCache.shared.cachedAnimation(named: "chapter_loading_lambda") == nil {
            Task.detached(priority: .utility) {
                _ = LottieCache.shared.animation(named: "chapter_loading_lambda")
            }
        }
    }

    private func handleReaderDisappear() {
        prewarmTask?.cancel()
        prewarmTask = nil
        coldLoaderDelayTask?.cancel()
        coldLoaderDelayTask = nil
        deferredCompletionPromptTask?.cancel()
        deferredCompletionPromptTask = nil
        showDelayedColdLoader = false
        transitionController.cancelImmediate()
        scrollBridgeController.isSuppressingScrollCallbacks = false
        if chapterIdOverride == nil && store.isReaderActivelyScrolling {
            store.isReaderActivelyScrolling = false
        }
        if inspectedSymbol != nil {
            inspectedSymbol = nil
            inspectedSymbolAnchorWindowRect = .zero
        }
        doodleStore.cancelPendingWork()
        syncCompactDoodleModeState(false)
        sectionHighlightState.reset()
    }

    private func handleEffectiveChapterChanged() {
        prewarmTask?.cancel()
        deferredCompletionPromptTask?.cancel()
        deferredCompletionPromptTask = nil
        pendingChapterCompletionPrompt = nil
        syncActionRouter()
        if inspectedSymbol != nil {
            inspectedSymbol = nil
            inspectedSymbolAnchorWindowRect = .zero
        }
        if isDoodleMode {
            exitDoodleMode()
        }
    }

    /// Resolves rendered chapter content in strictly ONE pass for warm font-scale / contrast updates:
    /// - Initial mount or same-chapter font-scale / contrast changes hit `ReaderChapterPreparationCache`
    ///   synchronously on Frame 1 and record `displayContentBox.lastDisplayed` so `.task(id: preparationKey)`
    ///   NEVER triggers a second `@State preparedContent` relayout pass!
    /// - Cross-chapter switches intentionally keep returning the outgoing chapter until `prepareChapterContent`
    ///   captures the outgoing GPU snapshot and performs the atomic swap + progressive Frame-0 window!
    private var resolvedPreparedContent: PreparedChapterContent? {
        if let preparedContent, preparedContent.key == preparationKey {
            displayContentBox.lastDisplayed = preparedContent
            return preparedContent
        }
        let currentDisplayed = displayContentBox.lastDisplayed ?? preparedContent
        if currentDisplayed == nil || currentDisplayed?.chapterId == effectiveChapterId {
            if let cached = ReaderChapterPreparationCache.shared.get(preparationKey) {
                displayContentBox.lastDisplayed = cached
                return cached
            }
            return currentDisplayed
        }
        return currentDisplayed
    }

    // MARK: - Off-Main-Thread Chapter Preparation (LRU-48 Theme-Invariant Cache + Multi-Scale & Full-Book Prewarm)

    private func makeSnapshot(
        for chapter: Chapter,
        isHighContrast: Bool,
        fontScale targetScale: ReaderFontScale,
        dynamicTypeSize targetDynamicTypeSize: DynamicTypeSize
    ) -> PreparedChapterBuilder.Snapshot {
        let knowledge = repository.knowledge(forChapter: chapter.id)
        let prevChapter = repository.chapter(id: chapter.id - 1).map { ($0.id, $0.formattedNumber, $0.title) }
        let nextChapter = repository.chapter(id: chapter.id + 1).map { ($0.id, $0.formattedNumber, $0.title) }

        var neededReductionIds = Set<String>()
        for section in chapter.sections {
            if let rid = section.embedReduction {
                neededReductionIds.insert(rid)
            }
        }
        if let knowledge {
            for rid in knowledge.relatedReductionIds {
                neededReductionIds.insert(rid)
            }
        }

        var reductionsById: [String: ReductionScenario] = [:]
        reductionsById.reserveCapacity(neededReductionIds.count)
        for rid in neededReductionIds {
            if let scenario = repository.reductionScenario(id: rid) {
                reductionsById[rid] = scenario
            }
        }

        let hackageItems = repository.hackageSignatures(for: chapter.hackageRefs)
        let conceptMediaItems: [PreparedConceptMediaItem] = repository
            .chapterConceptAnimations(forChapter: chapter.id)
            .filter { $0.isVideo && !$0.isMastheadOrChromeAsset && $0.resourceName != "lambda_masthead_pulse" }
            .map { item in
                PreparedConceptMediaItem(
                    id: item.id,
                    item: item,
                    mediaURL: repository.mediaURL(forResource: item.resourceName)
                )
            }

        return PreparedChapterBuilder.Snapshot(
            chapter: chapter,
            knowledge: knowledge,
            conceptMediaItems: conceptMediaItems,
            previousChapter: prevChapter,
            nextChapter: nextChapter,
            reductionsById: reductionsById,
            hackageItems: hackageItems,
            isHighContrast: isHighContrast,
            fontScale: targetScale,
            dynamicTypeSize: targetDynamicTypeSize
        )
    }

    private func prepareChapterContent(for key: PreparedChapterCacheKey) async {
        coldLoaderDelayTask?.cancel()
        coldLoaderDelayTask = nil
        if showDelayedColdLoader {
            showDelayedColdLoader = false
        }

        if let hit = ReaderChapterPreparationCache.shared.get(key) {
            // If `resolvedPreparedContent` ALREADY rendered this exact warm key synchronously on Frame 1
            // (e.g. same-chapter font scale or high-contrast switch), skip `@State preparedContent` mutation
            // to guarantee strictly 1 layout pass instead of a double relayout!
            if displayContentBox.lastDisplayed?.key != hit.key {
                commitPreparedContent(hit, skipOutgoingSnapshot: false)
            }
            scheduleBackgroundPrewarm(
                around: key.chapterId,
                isHighContrast: key.isHighContrast,
                fontScale: key.fontScale
            )
            return
        }

        guard let chapter = repository.chapter(id: key.chapterId) else {
            transitionController.cancelImmediate()
            scrollBridgeController.isSuppressingScrollCallbacks = false
            displayContentBox.lastDisplayed = nil
            preparedContent = nil
            return
        }

        let isCrossChapterColdBuild = (preparedContent != nil && preparedContent?.chapterId != key.chapterId)
        if isCrossChapterColdBuild {
            // Keep outgoing chapter visible; ONLY overlay Lottie spinner if cold build genuinely exceeds 140ms
            coldLoaderDelayTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 140_000_000)
                guard !Task.isCancelled else { return }
                if !showDelayedColdLoader {
                    withAnimation(.easeOut(duration: 0.14)) {
                        showDelayedColdLoader = true
                    }
                }
            }
        }

        let snapshot = makeSnapshot(
            for: chapter,
            isHighContrast: key.isHighContrast,
            fontScale: key.fontScale,
            dynamicTypeSize: dynamicTypeSize
        )
        let built = await Task.detached(priority: .userInitiated) {
            PreparedChapterBuilder.build(from: snapshot)
        }.value

        coldLoaderDelayTask?.cancel()
        coldLoaderDelayTask = nil

        guard !Task.isCancelled else {
            if showDelayedColdLoader {
                showDelayedColdLoader = false
            }
            return
        }

        ReaderChapterPreparationCache.shared.set(built, for: key)
        if preparationKey == key {
            let loaderWasVisible = showDelayedColdLoader
            if loaderWasVisible {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    showDelayedColdLoader = false
                }
            }
            commitPreparedContent(built, skipOutgoingSnapshot: loaderWasVisible)
            scheduleBackgroundPrewarm(
                around: key.chapterId,
                isHighContrast: key.isHighContrast,
                fontScale: key.fontScale
            )
        }
    }

    private func pendingLandingAnchor(for next: PreparedChapterContent) -> String? {
        if chapterIdOverride == nil,
           let req = store.readerScrollRequest,
           req.chapterId == next.chapterId,
           !req.anchorId.isEmpty {
            return req.anchorId
        }
        if let legacy = scrollTargetSectionId ?? (chapterIdOverride == nil ? store.pendingScrollSectionId : nil),
           !legacy.isEmpty {
            return legacy
        }
        if let savedSectionId = store.lastReadSectionId(for: next.chapterId),
           let savedMeta = next.sectionsMeta.first(where: { $0.id == savedSectionId }),
           savedMeta.index > 0 {
            return savedSectionId
        }
        return nil
    }

    /// Computes the exact Frame-0 progressive block window (`[start, end)`) that fills 100% of the iPad
    /// viewport above the fold while bounding initial `LazyVStack` materialization to strictly 5 blocks (`~20–30ms`!).
    private func frameZeroWindow(
        for next: PreparedChapterContent,
        landingAnchor: String?
    ) -> (start: Int, end: Int) {
        let total = next.blocks.count
        guard total > 0 else { return (0, 0) }

        guard let anchor = landingAnchor,
              let targetIdx = next.blockIndexById[anchor] else {
            // Top of chapter: blocks 0..<5 (topAnchor + opener + 3 blocks ~= 960–1150pt > full viewport)
            return (0, min(total, 5))
        }

        let totalEstH = next.cumulativeEstimatedOffsets.last ?? 0
        let targetY = targetIdx < next.cumulativeEstimatedOffsets.count
            ? next.cumulativeEstimatedOffsets[targetIdx]
            : 0
        var windowStart = targetIdx
        if (totalEstH - targetY) < 900 && windowStart > 0 {
            windowStart = max(0, windowStart - 2)
        }
        let start = (!doodleStore.hasStrokes && windowStart >= 4) ? windowStart : 0
        let end = min(total, max(targetIdx + 5, start + 5))
        return (start, end)
    }

    private func commitPreparedContent(_ next: PreparedChapterContent, skipOutgoingSnapshot: Bool) {
        let previousChapterId = (displayContentBox.lastDisplayed ?? preparedContent)?.chapterId

        // Initial cold mount or same-chapter typography/contrast refresh: zero scroll reset, zero chapter transition
        guard let oldId = previousChapterId, oldId != next.chapterId else {
            displayContentBox.lastDisplayed = next
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                preparedContent = next
            }
            return
        }

        // Cross-chapter switch: capture GPU snapshot BEFORE mutating content!
        // NOTE: NEVER call `scrollBridgeController.scrollToTop` synchronously here before SwiftUI commits
        // the new chapter's 5-block Frame-0 window — otherwise UIKit forces immediate full materialization
        // of the outgoing/prefetched `LazyVStack` (~82ms inside `_setContentOffset:`)!
        let direction: CGFloat = next.chapterId >= oldId ? 1.0 : -1.0
        let landingAnchor = pendingLandingAnchor(for: next)
        let window = frameZeroWindow(for: next, landingAnchor: landingAnchor)

        scrollBridgeController.isSuppressingScrollCallbacks = true
        scrollBridgeController.isInitialPositionRestoreComplete = false

        if !skipOutgoingSnapshot {
            transitionController.captureOutgoingSnapshot(
                from: scrollBridgeController.currentScrollView,
                direction: direction,
                reduceMotion: reduceMotion,
                onFailsafeComplete: { [weak scrollBridgeController] in
                    scrollBridgeController?.isSuppressingScrollCallbacks = false
                    scrollBridgeController?.isInitialPositionRestoreComplete = true
                }
            )
        }

        progressBarController.setProgress(0)
        scrollState.reset()
        inkScrollBridge.reset()
        sectionHighlightState.reset()
        scrollBridgeController.resetTrackingBuckets()
        // Zero-cost cached/deferred doodle load (0 synchronous disk I/O and 0 @Observable churn on undoodled chapters!)
        doodleStore.load(chapterId: next.chapterId, deferred: !isDoodleMode)

        displayContentBox.lastDisplayed = next
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            deferredBeforeBlockIndex = window.start
            renderedBlockLimit = window.end
            preparedContent = next
        }
    }

    /// Calmly prewarms:
    /// 1. Active chapter's other 2 `ReaderFontScale` entries (0ms `A-`/`A+` cache hit, zero Wave-2 double relayout)
    /// 2. All remaining 19 chapters in the book for the active `fontScale` (`[current+1, current-1, ...rest]`)
    /// Pauses automatically while `store.isReaderActivelyScrolling` or `store.isAppearancePopoverPresented` is true.
    private func scheduleBackgroundPrewarm(
        around chapterId: Int,
        isHighContrast: Bool,
        fontScale targetScale: ReaderFontScale
    ) {
        prewarmTask?.cancel()

        let allChapterIds = repository.chapters.isEmpty
            ? Array(1...20)
            : repository.chapters.map(\.id)

        // Phase 1: Other 2 font scales for active chapter
        var workQueue: [(chapterId: Int, fontScale: ReaderFontScale)] = []
        workQueue.reserveCapacity(allChapterIds.count + 2)
        for otherScale in ReaderFontScale.allCases where otherScale != targetScale {
            workQueue.append((chapterId: chapterId, fontScale: otherScale))
        }

        // Phase 2: Remaining chapters prioritized by proximity ([+1, -1, +2, -2, ...])
        let remainingIds = allChapterIds
            .filter { $0 != chapterId }
            .sorted { lhs, rhs in
                let dl = abs(lhs - chapterId)
                let dr = abs(rhs - chapterId)
                if dl != dr { return dl < dr }
                return lhs > rhs // prefer +1 before -1
            }
        for id in remainingIds {
            workQueue.append((chapterId: id, fontScale: targetScale))
        }

        prewarmTask = Task(priority: .utility) { @MainActor in
            // Let active chapter & transition settle completely before background prewarm begins
            try? await Task.sleep(nanoseconds: 550_000_000)
            guard !Task.isCancelled else { return }

            for item in workQueue {
                guard !Task.isCancelled else { return }

                // Pause calmly while user is actively scrolling or interacting with Settings
                while store.isReaderActivelyScrolling || store.isAppearancePopoverPresented {
                    try? await Task.sleep(nanoseconds: 160_000_000)
                    guard !Task.isCancelled else { return }
                }

                let itemKey = PreparedChapterCacheKey(
                    chapterId: item.chapterId,
                    isHighContrast: isHighContrast,
                    fontScale: item.fontScale,
                    dynamicTypeBucket: ReaderFontScale.dynamicTypeBucket(for: dynamicTypeSize)
                )
                if ReaderChapterPreparationCache.shared.contains(itemKey) {
                    continue
                }
                guard let targetChapter = repository.chapter(id: item.chapterId) else {
                    continue
                }

                let snapshot = makeSnapshot(
                    for: targetChapter,
                    isHighContrast: isHighContrast,
                    fontScale: item.fontScale,
                    dynamicTypeSize: dynamicTypeSize
                )
                let built = await Task.detached(priority: .utility) {
                    PreparedChapterBuilder.build(from: snapshot)
                }.value

                guard !Task.isCancelled else { return }
                ReaderChapterPreparationCache.shared.set(built, for: itemKey)

                // Yield cleanly between items so main thread & thermal budget stay quiet on A10X
                try? await Task.sleep(nanoseconds: 25_000_000)
            }
        }
    }

    // MARK: - Helpers

    private func syncActionRouter() {
        blockActionRouter.onOpenScratchpad = { chId in
            openScratchpad(for: chId)
        }
        blockActionRouter.onNavigateChapter = { targetId in
            navigateToChapter(targetId)
        }
        blockActionRouter.onScrollToAnchor = { chId, anchorId in
            triggerScrollToAnchor(anchorId, chapterId: chId)
        }
        blockActionRouter.onLookupTypeQuery = { query in
            store.jumpToHackage(query: query)
        }
        blockActionRouter.onInspectCodeSymbol = { rawToken, anchorWindowRect in
            guard !isDoodleMode else { return false }
            guard let result = repository.lookupSymbolForTap(rawToken) else { return false }
            ReaderInteractiveTapGate.markHandled()
            EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                inspectedSymbolAnchorWindowRect = anchorWindowRect
                inspectedSymbol = result
            }
            return true
        }
        blockActionRouter.onScrollStarted = {
            dismissSymbolInspector()
        }
        blockActionRouter.onCelebrate = { kind, title, subtitle in
            celebrationKind = kind
            celebrationTitle = title
            celebrationSubtitle = subtitle
            if isCelebrationPresented {
                isCelebrationPresented = false
                DispatchQueue.main.async {
                    isCelebrationPresented = true
                }
            } else {
                isCelebrationPresented = true
            }
        }
        blockActionRouter.onToggleSectionCompleted = { chId, sectionId in
            _ = handleToggleSectionCompleted(
                chapterId: chId,
                sectionId: sectionId,
                fromModalOverlay: false
            )
        }
    }

    @discardableResult
    private func handleToggleSectionCompleted(
        chapterId: Int,
        sectionId: String,
        fromModalOverlay: Bool
    ) -> Bool {
        guard chapterId >= 1, !sectionId.isEmpty else { return false }
        let targetChapter = repository.chapter(id: chapterId)
        let allSectionIds = targetChapter?.sections.map(\.id) ?? []
        let outcome = store.toggleSectionCompletedAndSyncDaily(
            chapterId: chapterId,
            sectionId: sectionId,
            allSectionIds: allSectionIds
        )

        if outcome.isNowCompleted {
            store.showHud(
                icon: "checkmark.circle.fill",
                message: CompanionVoice.sectionCheckedToast(key: "\(chapterId)::\(sectionId)"),
                badge: "已同步",
                tone: .jade
            )
        }

        let isRealChapterSection = allSectionIds.contains(sectionId)
        let shouldPrompt = isRealChapterSection
            && outcome.isNowCompleted
            && outcome.allSectionsCompleted
            && !outcome.chapterAlreadyCompleted

        if shouldPrompt {
            let formattedNumber = targetChapter?.formattedNumber ?? String(format: "%02d", chapterId)
            let chapterTitle = targetChapter?.title ?? "第 \(formattedNumber) 章"
            let prompt = ReaderChapterCompletionPrompt(
                chapterId: chapterId,
                formattedNumber: formattedNumber,
                chapterTitle: chapterTitle,
                sectionCount: allSectionIds.count
            )
            deferredCompletionPromptTask?.cancel()
            if fromModalOverlay {
                deferredCompletionPromptTask = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 320_000_000)
                    guard !Task.isCancelled, !store.isChapterCompleted(prompt.chapterId) else { return }
                    pendingChapterCompletionPrompt = prompt
                }
            } else {
                pendingChapterCompletionPrompt = prompt
            }
        }

        return shouldPrompt
    }

    private func confirmChapterCompletion(_ prompt: ReaderChapterCompletionPrompt) {
        pendingChapterCompletionPrompt = nil
        StudioHaptics.success()
        if !store.isChapterCompleted(prompt.chapterId) {
            EditorialMotion.perform(EditorialMotion.tactilePress, reduceMotion: reduceMotion) {
                store.toggleChapterCompleted(prompt.chapterId, chapterTitle: prompt.chapterTitle)
            }
        }
        let completeToast = CompanionVoice.chapterCompleteToast(chapterNumber: prompt.formattedNumber)
        blockActionRouter.celebrate(
            kind: .chapterComplete,
            title: "第 \(prompt.formattedNumber) 章通关！",
            subtitle: prompt.chapterTitle
        )
        store.showHud(
            icon: "checkmark.seal.fill",
            message: completeToast,
            badge: "通关",
            tone: .jade
        )
    }

    private func dismissSymbolInspector() {
        guard inspectedSymbol != nil else { return }
        EditorialMotion.perform(EditorialMotion.quick, reduceMotion: reduceMotion) {
            inspectedSymbol = nil
            inspectedSymbolAnchorWindowRect = .zero
        }
    }

    private func syncCompactDoodleModeState(_ active: Bool) {
        guard chapterIdOverride == nil else { return }
        if store.isCompactDoodleModeActive != active {
            store.isCompactDoodleModeActive = active
        }
    }

    private func toggleDoodleMode() {
        StudioHaptics.selection()
        if isDoodleMode {
            exitDoodleMode()
        } else {
            inspectedSymbol = nil
            inspectedSymbolAnchorWindowRect = .zero
            dismissStudioKeyboard()
            doodleStore.load(chapterId: effectiveChapterId)
            doodleStore.isInkHidden = false
            isDoodleMode = true
            syncCompactDoodleModeState(true)
        }
    }

    private func exitDoodleMode() {
        doodleStore.flushSaveNow()
        isDoodleMode = false
        syncCompactDoodleModeState(false)
    }

    private func triggerScrollToAnchor(_ anchorId: String, chapterId: Int? = nil) {
        let targetChapterId = chapterId ?? effectiveChapterId
        if chapterIdOverride == nil {
            store.requestReaderScroll(chapterId: targetChapterId, anchorId: anchorId)
        } else {
            if scrollTargetSectionId == anchorId {
                scrollTargetSectionId = nil
                Task { @MainActor in
                    scrollTargetSectionId = anchorId
                }
            } else {
                scrollTargetSectionId = anchorId
            }
        }
    }

    private func openScratchpad(for chapterId: Int) {
        dismissStudioKeyboard()
        if chapterIdOverride != nil {
            showLocalScratchpad = true
        } else {
            store.activeChapterId = chapterId
            store.showScratchpad = true
        }
    }

    private func navigateToChapter(_ targetId: Int, anchorId: String? = nil) {
        let maxChapterId = max(repository.chapters.last?.id ?? 20, 1)
        let clamped = min(max(targetId, 1), maxChapterId)
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            if chapterIdOverride != nil {
                standaloneChapterId = clamped
                scrollTargetSectionId = anchorId
            } else if let anchorId, !anchorId.isEmpty {
                store.jumpToSection(chapterId: clamped, sectionId: anchorId)
            } else {
                store.jumpToChapter(clamped)
            }
        }
    }
}

/// Off-main-thread one-shot Swift generic metadata pre-warmer: forces `libswiftCore`'s thread-safe
/// `TypeDecoder::decodeMangledType` cache to resolve all Reader leaf `View.Body` opaque types ONCE
/// right after Reader opens, eliminating 35–65ms first-scroll-in metadata decode spikes on A10X!
private enum ReaderTypeMetadataPrewarmer {
    private final class StateBox: @unchecked Sendable {
        let lock = NSLock()
        var started = false
    }

    private static let state = StateBox()

    static func prewarmOnce() {
        state.lock.lock()
        if state.started {
            state.lock.unlock()
            return
        }
        state.started = true
        state.lock.unlock()

        Task.detached(priority: .userInitiated) {
            let types: [Any.Type] = [
                ReaderFlatBlockRow.Body.self,
                MonographOpenerView.Body.self,
                MonographEpigraphBlockView.Body.self,
                MonographObjectivesIndexView.Body.self,
                MonographConceptMediaBlockView.Body.self,
                MonographSectionHeadingLeaf.Body.self,
                MonographLeadParagraphLeaf.Body.self,
                MonographBodyParagraphLeaf.Body.self,
                MonographProseSurfaceRepresentable.self,
                MonographCodeSurfaceRepresentable.self,
                MonographKeyPointsView.Body.self,
                MonographKeyPointsHighlightPill.Body.self,
                MonographKeyPointRow.Body.self,
                MonographCodePlateLeaf.Body.self,
                MonographContrastLeaf.Body.self,
                MonographContrastPaneLeaf.Body.self,
                MonographDerivationHeaderLeaf.Body.self,
                MonographDerivationStepLeaf.Body.self,
                MonographPitfallLeaf.Body.self,
                MonographPitfallCodeStripLeaf.Body.self,
                MonographReductionBridgeView.Body.self,
                MonographPlaygroundBridgeView.Body.self,
                MonographDivisionHeaderLeaf.Body.self,
                MonographMinorSubheadingLeaf.Body.self,
                MonographCrossLinksView.Body.self,
                StudioCrossLinkPill.Body.self,
                StudioDisclosureChip.Body.self,
                StudioResetButton.Body.self,
                StudioBookmarkButton.Body.self,
                MonographGhcExtensionLeaf.Body.self,
                MonographDeepInsightLeaf.Body.self,
                MonographPitfallSummaryLeaf.Body.self,
                MonographTakeawaysView.Body.self,
                MonographQuizzesHeaderView.Body.self,
                MonographQuizBlockView.Body.self,
                MonographQuizHeaderLeaf.Body.self,
                MonographQuizOptionRow.Body.self,
                MonographQuizHintLeaf.Body.self,
                MonographQuizDebriefLeaf.Body.self,
                MonographExerciseBlockView.Body.self,
                MonographExerciseDisclosuresLeaf.Body.self,
                MonographExercisePracticeLeaf.Body.self,
                ReaderSymbolInspectorCard.Body.self,
                MonographNotesSectionView.Body.self,
                MonographChapterFooterView.Body.self,
                MonographFooterPreviewLeaf.Body.self,
                MonographFooterSpreadCell.Body.self,
                ReaderSegmentedProgressStrip.Body.self,
                EditorialBadge.Body.self,
                HairlineDivider.Body.self
            ]
            // `String(reflecting:)` forces `libswiftCore::TypeDecoder::decodeMangledType` to walk
            // every nested generic `ModifiedContent`/`TupleView` argument off-main-thread!
            var acc = 0
            for t in types {
                acc &+= String(reflecting: t).utf8.count
            }
            if acc == Int.min {
                print(acc)
            }
        }
    }
}


// MARK: - Dedicated Persistent Scroll Canvas (Flat 1-to-1 LazyVStack, Locked 120fps ProMotion)

private struct ReaderScrollCanvasView: View {
    let prepared: PreparedChapterContent
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let proseMaxWidth: CGFloat
    let breakoutMaxWidth: CGFloat
    let isRegularWidth: Bool
    let isWideDetail: Bool
    let isFocusReadingMode: Bool
    let canShowMediaDiptych: Bool
    let isStandalone: Bool
    let isDoodleMode: Bool
    let doodleStore: ReaderDoodleStore
    let inkScrollBridge: ReaderInkScrollBridge
    let scrollState: ReaderScrollState
    let sectionHighlightState: ReaderSectionHighlightState
    let progressBarController: ReaderProgressBarController
    let scrollBridgeController: ReaderScrollBridgeController
    let transitionController: ReaderChapterTransitionController
    let actionRouter: ReaderBlockActionRouter
    let scratchpadRefreshSignal: ReaderScratchpadRefreshSignal
    @Binding var deferredBeforeBlockIndex: Int
    @Binding var renderedBlockLimit: Int
    @Binding var scrollTargetSectionId: String?

    @Environment(AppStateStore.self) private var store
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var tailExpandTask: Task<Void, Never>? = nil

    private var proseHorizontalPadding: CGFloat {
        if isFocusReadingMode && isRegularWidth {
            return 56
        }
        return isRegularWidth ? 44 : 20
    }

    private var breakoutHorizontalPadding: CGFloat {
        if isFocusReadingMode && isRegularWidth {
            return 44
        }
        return isRegularWidth ? 32 : 16
    }

    private var topContentPadding: CGFloat {
        if verticalSizeClass == .compact {
            return 6
        }
        return isFocusReadingMode ? (isRegularWidth ? 42 : 24) : (isRegularWidth ? 32 : 18)
    }

    private struct ProsePrewarmKey: Hashable {
        let chapterKey: PreparedChapterCacheKey
        let proseMaxW: Int
        let breakoutMaxW: Int
        let prosePad: Int
        let breakoutPad: Int
    }

    private var prosePrewarmKey: ProsePrewarmKey {
        ProsePrewarmKey(
            chapterKey: prepared.key,
            proseMaxW: Int(proseMaxWidth),
            breakoutMaxW: Int(breakoutMaxWidth),
            prosePad: Int(proseHorizontalPadding),
            breakoutPad: Int(breakoutHorizontalPadding)
        )
    }

    private var deferredBoundaryY: CGFloat {
        guard deferredBeforeBlockIndex > 0,
              deferredBeforeBlockIndex < prepared.cumulativeEstimatedOffsets.count else {
            return 0
        }
        return topContentPadding + prepared.cumulativeEstimatedOffsets[deferredBeforeBlockIndex]
    }

    private var hasDeferredTail: Bool {
        renderedBlockLimit < prepared.blocks.count
    }

    private var deferredTailBoundaryY: CGFloat {
        guard hasDeferredTail else { return .greatestFiniteMagnitude }
        let idx = min(renderedBlockLimit, max(0, prepared.cumulativeEstimatedOffsets.count - 1))
        return topContentPadding + prepared.cumulativeEstimatedOffsets[idx]
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .center, spacing: 0) {
                    ForEach(prepared.blocks) { block in
                        if block.blockIndex < deferredBeforeBlockIndex || block.blockIndex >= renderedBlockLimit {
                            // Zero-cost exact-height spacer for skipped off-screen prefix/tail blocks (<0.1ms total!)
                            Color.clear
                                .frame(height: block.estimatedHeight)
                                .padding(.top, block.topSpacing)
                        } else {
                            ReaderFlatBlockRow(
                                block: block,
                                chapterId: prepared.chapterId,
                                palette: palette,
                                fontScale: fontScale,
                                isWideDetail: isWideDetail,
                                canShowMediaDiptych: canShowMediaDiptych,
                                sectionHighlightState: sectionHighlightState,
                                actionRouter: actionRouter,
                                scratchpadRefreshSignal: scratchpadRefreshSignal
                            )
                            .equatable()
                            .frame(
                                maxWidth: block.isBreakout ? breakoutMaxWidth : proseMaxWidth,
                                alignment: .leading
                            )
                            .padding(.horizontal, block.isBreakout ? breakoutHorizontalPadding : proseHorizontalPadding)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.top, block.topSpacing)
                        }
                    }
                }
                .padding(.top, topContentPadding)
                .padding(.bottom, isRegularWidth ? 104 : (isDoodleMode ? 148 : 112))
                .frame(maxWidth: .infinity)
                .background {
                    // Native iPadOS 17.0+ UIScrollView KVO bridge: 120Hz imperative ink & CALayer progress bar,
                    // zero-KVO-@Observable chrome visibility, non-blocking tap-to-toggle chrome, and start/idle scroll signal!
                    ReaderScrollViewBridge(
                        controller: scrollBridgeController,
                        progressBarController: progressBarController,
                        scrollState: scrollState,
                        inkScrollBridge: inkScrollBridge,
                        actionRouter: actionRouter,
                        totalSections: prepared.sectionsMeta.count,
                        sectionFractions: prepared.sectionFractions,
                        deferredBoundaryY: deferredBoundaryY,
                        hasDeferredPrefix: deferredBeforeBlockIndex > 0,
                        deferredTailBoundaryY: deferredTailBoundaryY,
                        hasDeferredTail: hasDeferredTail,
                        isDoodleMode: isDoodleMode,
                        canvasUIColor: UIColor(palette.canvas),
                        onActiveScrollingChanged: { isScrolling in
                            if isScrolling {
                                actionRouter.notifyScrollStarted()
                            }
                            guard !isStandalone else { return }
                            if store.isReaderActivelyScrolling != isScrolling {
                                store.isReaderActivelyScrolling = isScrolling
                            }
                        },
                        onRequestExpandDeferredPrefix: { exactOffsetY in
                            guard deferredBeforeBlockIndex > 0 else { return }
                            let nextDeferred = exactOffsetY < 450 ? 0 : max(0, deferredBeforeBlockIndex - 10)
                            guard nextDeferred != deferredBeforeBlockIndex else { return }
                            scrollBridgeController.beginUpwardHeightCompensation()
                            var tx = Transaction()
                            tx.disablesAnimations = true
                            withTransaction(tx) {
                                deferredBeforeBlockIndex = nextDeferred
                            }
                        },
                        onRequestExpandDeferredTail: {
                            guard renderedBlockLimit < prepared.blocks.count else { return }
                            tailExpandTask?.cancel()
                            tailExpandTask = nil
                            var tx = Transaction()
                            tx.disablesAnimations = true
                            withTransaction(tx) {
                                renderedBlockLimit = prepared.blocks.count
                            }
                        }
                    )
                }
            }
            // Opaque ScrollView canvas eliminates full-screen alpha-blending over shell backdrop on A10X
            .background(palette.canvas.ignoresSafeArea())
            .modifier(ReaderBottomSafeInsetModifier())
            .modifier(ReaderSoftScrollEdgeModifier())
            .background {
                ReaderSectionPersistenceObserver(
                    chapterId: prepared.chapterId,
                    sectionsMeta: prepared.sectionsMeta,
                    scrollState: scrollState,
                    scrollBridgeController: scrollBridgeController
                )
            }
            .overlay {
                ReaderInkOverlayHost(
                    isDoodleMode: isDoodleMode,
                    doodleStore: doodleStore,
                    inkScrollBridge: inkScrollBridge
                )
            }
            .onDisappear {
                tailExpandTask?.cancel()
                tailExpandTask = nil
            }
            .onChange(of: store.readerScrollRequest) { _, request in
                guard !isStandalone,
                      let request,
                      request.chapterId == prepared.chapterId,
                      !request.anchorId.isEmpty else {
                    return
                }
                store.consumeReaderScrollRequest(nonce: request.nonce)
                scrollToTarget(request.anchorId, using: proxy, pulseHighlight: true)
            }
            .onChange(of: scrollTargetSectionId) { _, targetId in
                guard let targetId, !targetId.isEmpty else { return }
                scrollToTarget(targetId, using: proxy, pulseHighlight: true)
            }
            .task(id: prepared.key) {
                // Pre-rasterize all visible code surfaces of the active chapter off-main-thread right after Frame-0 reveal
                // so scrolling down long code-heavy chapters (e.g. Ch.14 Zippers) hits 0.01ms retained CALayer blits!
                try? await Task.sleep(nanoseconds: 30_000_000)
                guard !Task.isCancelled else { return }
                let keyWindow = UIApplication.shared.connectedScenes
                    .compactMap { $0 as? UIWindowScene }
                    .flatMap(\.windows)
                    .first(where: \.isKeyWindow)
                let traits = scrollBridgeController.currentScrollView?.traitCollection
                    ?? keyWindow?.traitCollection
                    ?? UITraitCollection.current
                let isDark = traits.userInterfaceStyle == .dark
                let scale = scrollBridgeController.currentScrollView?.window?.screen.scale
                    ?? keyWindow?.screen.scale
                    ?? 2.0
                ReaderCodeRasterCache.shared.prewarmActiveChapter(
                    surfaces: prepared.codeSurfaces,
                    isDark: isDark,
                    isHighContrast: prepared.key.isHighContrast,
                    scale: scale
                )
            }
            .task(id: prosePrewarmKey) {
                // Pre-measure & pre-rasterize all prose surfaces of the active chapter at exact column widths
                // off-main-thread right after Frame-0 reveal -> 0.005ms CALayer blits during downward scroll!
                try? await Task.sleep(nanoseconds: 24_000_000)
                guard !Task.isCancelled else { return }
                let keyWindow = UIApplication.shared.connectedScenes
                    .compactMap { $0 as? UIWindowScene }
                    .flatMap(\.windows)
                    .first(where: \.isKeyWindow)
                let traits = scrollBridgeController.currentScrollView?.traitCollection
                    ?? keyWindow?.traitCollection
                    ?? UITraitCollection.current
                let isDark = traits.userInterfaceStyle == .dark
                let scale = scrollBridgeController.currentScrollView?.window?.screen.scale
                    ?? keyWindow?.screen.scale
                    ?? 2.0
                let svWidth = scrollBridgeController.currentScrollView?.bounds.width ?? 0
                let proseColW = svWidth > 120
                    ? min(proseMaxWidth, max(200, svWidth - 2 * proseHorizontalPadding))
                    : proseMaxWidth
                let breakoutColW = svWidth > 120
                    ? min(breakoutMaxWidth, max(200, svWidth - 2 * breakoutHorizontalPadding))
                    : breakoutMaxWidth
                ReaderProseRasterCache.shared.prewarmActiveChapter(
                    surfaces: prepared.proseSurfaces,
                    proseColumnWidth: proseColW,
                    breakoutColumnWidth: breakoutColW,
                    isDark: isDark,
                    isHighContrast: prepared.key.isHighContrast,
                    scale: scale
                )
            }
            .task(id: prepared.chapterId) {
                // Resolve initial landing target underneath the opaque GPU snapshot BEFORE lifting it!
                // With the 5-block Frame-0 window active, scrolling to top or deep anchor materializes strictly 5 blocks.
                var resolvedAnchor: String? = nil
                var shouldPulse = false

                if !isStandalone,
                   let req = store.readerScrollRequest,
                   req.chapterId == prepared.chapterId,
                   !req.anchorId.isEmpty {
                    store.consumeReaderScrollRequest(nonce: req.nonce)
                    resolvedAnchor = req.anchorId
                    shouldPulse = true
                } else if let legacyTarget = scrollTargetSectionId ?? (!isStandalone ? store.pendingScrollSectionId : nil),
                          !legacyTarget.isEmpty {
                    if !isStandalone && store.pendingScrollSectionId == legacyTarget {
                        store.pendingScrollSectionId = nil
                    }
                    resolvedAnchor = legacyTarget
                    shouldPulse = true
                } else if let savedSectionId = store.lastReadSectionId(for: prepared.chapterId),
                          let savedMeta = prepared.sectionsMeta.first(where: { $0.id == savedSectionId }),
                          savedMeta.index > 0 {
                    resolvedAnchor = savedSectionId
                    shouldPulse = false
                }

                if let targetAnchor = resolvedAnchor {
                    scrollToTarget(targetAnchor, using: proxy, pulseHighlight: shouldPulse)
                } else {
                    // Reset offset to top NOW (on the 5-block Frame-0 window, NEVER on the outgoing full chapter!)
                    scrollBridgeController.scrollToTop(animated: false)
                    scheduleTailExpansion(for: prepared.chapterId, totalCount: prepared.blocks.count)
                }

                scrollBridgeController.isInitialPositionRestoreComplete = true
                scrollBridgeController.isSuppressingScrollCallbacks = false

                // Lift the opaque GPU snapshot immediately on the next display commit
                DispatchQueue.main.async {
                    transitionController.revealIncoming()
                }

                await consumeDebugScrollToCheckpointIfNeeded(using: proxy)
            }
            .onChange(of: store.debugScrollToCheckpoint) { _, shouldScroll in
                if shouldScroll {
                    Task { @MainActor in
                        await consumeDebugScrollToCheckpointIfNeeded(using: proxy)
                    }
                }
            }
        }
    }

    private func scheduleTailExpansion(for chapterId: Int, totalCount: Int) {
        tailExpandTask?.cancel()
        guard renderedBlockLimit < totalCount else {
            tailExpandTask = nil
            return
        }
        tailExpandTask = Task { @MainActor in
            // Step 1 (+55ms after Frame-0 snapshot reveal): unlock 5 below-fold blocks (~8ms, < 16.7ms budget)
            try? await Task.sleep(nanoseconds: 55_000_000)
            guard !Task.isCancelled, prepared.chapterId == chapterId else { return }
            if renderedBlockLimit < totalCount {
                let nextLimit = min(totalCount, renderedBlockLimit + 5)
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    renderedBlockLimit = nextLimit
                }
            }
            guard renderedBlockLimit < totalCount else { return }
            // Step 2 (+65ms later, ~120ms total): unlock full chapter lazily for seamless scrolling
            try? await Task.sleep(nanoseconds: 65_000_000)
            guard !Task.isCancelled, prepared.chapterId == chapterId else { return }
            if renderedBlockLimit < totalCount {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    renderedBlockLimit = totalCount
                }
            }
        }
    }

    private func consumeDebugScrollToCheckpointIfNeeded(using proxy: ScrollViewProxy) async {
        guard store.debugScrollToCheckpoint, let anchor = prepared.checkpointAnchorId else { return }
        store.debugScrollToCheckpoint = false
        try? await Task.sleep(nanoseconds: 220_000_000)
        guard !Task.isCancelled else { return }
        scrollToTarget(anchor, using: proxy)
    }

    /// Executes an instantaneous 1-frame non-animated jump across the `LazyVStack` using a 5-block
    /// Frame-0 progressive window (exact-height prefix + tail spacers -> ~18–26ms total on A10X!).
    private func scrollToTarget(_ targetId: String, using proxy: ScrollViewProxy, pulseHighlight: Bool = true) {
        let total = prepared.blocks.count
        let targetIdx = prepared.blockIndexById[targetId] ?? 0
        let totalEstH = prepared.cumulativeEstimatedOffsets.last ?? 0
        let targetY = targetIdx < prepared.cumulativeEstimatedOffsets.count
            ? prepared.cumulativeEstimatedOffsets[targetIdx]
            : 0
        var windowStart = targetIdx
        if (totalEstH - targetY) < 900 && windowStart > 0 {
            windowStart = max(0, windowStart - 2)
        }
        let targetDeferred = (!doodleStore.hasStrokes && windowStart >= 4) ? windowStart : 0
        let targetLimit = min(total, max(targetIdx + 5, targetDeferred + 5))

        // Update 2pt GPU CALayer hairline immediately (0.01ms), defer @Observable chrome & persistence 1 tick off jump frame!
        if let meta = prepared.sectionsMeta.first(where: { $0.id == targetId }) {
            progressBarController.setProgress(meta.blockFraction)
            let totalSections = prepared.sectionsMeta.count
            let targetChapterId = prepared.chapterId
            DispatchQueue.main.async { [scrollState, store] in
                scrollState.jumpToSection(
                    index: meta.index,
                    totalSections: totalSections,
                    progress: meta.blockFraction
                )
                store.recordLastReadSection(meta.id, for: targetChapterId)
            }
        } else {
            DispatchQueue.main.async { [scrollState] in
                scrollState.prepareForProgrammaticScroll()
            }
        }

        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            if deferredBeforeBlockIndex != targetDeferred {
                deferredBeforeBlockIndex = targetDeferred
            }
            if renderedBlockLimit != targetLimit {
                renderedBlockLimit = targetLimit
            }
            proxy.scrollTo(targetId, anchor: .top)
        }

        scheduleTailExpansion(for: prepared.chapterId, totalCount: total)

        if pulseHighlight {
            // Defer GPU-only heading accent pulse by +80ms so the jump commit frame has 0ms highlight overhead!
            sectionHighlightState.schedulePulse(targetId, delayNanoseconds: 80_000_000)
        }
    }
}

/// Zero-layout isolated leaf observer for debounced `lastReadSectionIdByChapter` persistence.
/// Observes ONLY `scrollState.settledSectionIndex` (updated on 240ms idle / jumps) so 0 wakeups happen during active scroll!
private struct ReaderSectionPersistenceObserver: View {
    let chapterId: Int
    let sectionsMeta: [PreparedSectionMeta]
    let scrollState: ReaderScrollState
    let scrollBridgeController: ReaderScrollBridgeController

    @Environment(AppStateStore.self) private var store
    @State private var debounceTask: Task<Void, Never>? = nil
    @State private var pendingSectionId: String? = nil

    var body: some View {
        let currentIndex = scrollState.settledSectionIndex
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onChange(of: chapterId) { oldChapterId, _ in
                debounceTask?.cancel()
                debounceTask = nil
                if scrollBridgeController.isInitialPositionRestoreComplete, let pendingSectionId {
                    store.recordLastReadSection(pendingSectionId, for: oldChapterId)
                }
                pendingSectionId = nil
            }
            .onChange(of: currentIndex) { _, newIndex in
                guard scrollBridgeController.isInitialPositionRestoreComplete,
                      sectionsMeta.indices.contains(newIndex) else { return }
                let sectionId = sectionsMeta[newIndex].id
                pendingSectionId = sectionId
                debounceTask?.cancel()
                let targetChapterId = chapterId
                debounceTask = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 550_000_000)
                    guard !Task.isCancelled else { return }
                    store.recordLastReadSection(sectionId, for: targetChapterId)
                    if pendingSectionId == sectionId {
                        pendingSectionId = nil
                    }
                }
            }
            .onDisappear {
                debounceTask?.cancel()
                debounceTask = nil
                if scrollBridgeController.isInitialPositionRestoreComplete, let pendingSectionId {
                    store.recordLastReadSection(pendingSectionId, for: chapterId)
                }
                pendingSectionId = nil
            }
    }
}

/// Isolated ink overlay host: returns EmptyView (0 ZStack / 0 `.clipped()` offscreen mask) when
/// doodle mode is OFF and chapter has no visible ink strokes. UIKit views resolve Light/Dark natively via traits!
private struct ReaderInkOverlayHost: View {
    let isDoodleMode: Bool
    let doodleStore: ReaderDoodleStore
    let inkScrollBridge: ReaderInkScrollBridge

    var body: some View {
        let showPersisted = doodleStore.hasStrokes && !doodleStore.isInkHidden
        if isDoodleMode || showPersisted {
            ZStack {
                if showPersisted {
                    ReaderPersistedInkLayer(
                        doodleStore: doodleStore,
                        scrollBridge: inkScrollBridge
                    )
                }

                if isDoodleMode {
                    ReaderLiveDoodleOverlay(
                        doodleStore: doodleStore,
                        scrollBridge: inkScrollBridge,
                        tool: doodleStore.selectedTool,
                        colorId: doodleStore.selectedColor,
                        customHex: doodleStore.customColorHex,
                        allowsFingerDrawing: doodleStore.allowsFingerDrawing
                    )
                    .accessibilityLabel("精读正文实时涂鸦层")
                }
            }
            .clipped()
        }
    }
}

// MARK: - Flat 1-to-1 Equatable Block Dispatcher (Zero Per-Row Closures, Constant Single Row Per ForEach Item)

struct ReaderFlatBlockRow: View, Equatable {
    let block: PreparedReaderBlock
    let chapterId: Int
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let isWideDetail: Bool
    let canShowMediaDiptych: Bool
    let sectionHighlightState: ReaderSectionHighlightState
    let actionRouter: ReaderBlockActionRouter
    let scratchpadRefreshSignal: ReaderScratchpadRefreshSignal

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.block == rhs.block
            && lhs.chapterId == rhs.chapterId
            && lhs.palette == rhs.palette
            && lhs.fontScale == rhs.fontScale
            && lhs.isWideDetail == rhs.isWideDetail
            && lhs.canShowMediaDiptych == rhs.canShowMediaDiptych
            && lhs.sectionHighlightState === rhs.sectionHighlightState
            && lhs.actionRouter === rhs.actionRouter
            && lhs.scratchpadRefreshSignal === rhs.scratchpadRefreshSignal
    }

    var body: some View {
        switch block.kind {
        case .topAnchor:
            Color.clear
                .frame(height: 1)

        case .opener(let opener):
            MonographOpenerView(
                opener: opener,
                fontScale: fontScale,
                isWideDetail: isWideDetail,
                actionRouter: actionRouter
            )

        case .conceptMedia(let media):
            MonographConceptMediaBlockView(
                media: media,
                fontScale: fontScale,
                canShowDiptych: canShowMediaDiptych
            )

        case .sectionHeading(let heading):
            MonographSectionHeadingLeaf(
                chapterId: chapterId,
                heading: heading,
                fontScale: fontScale,
                palette: palette,
                highlightState: sectionHighlightState,
                actionRouter: actionRouter
            )
            .equatable()

        case .leadParagraph(let surface):
            MonographLeadParagraphLeaf(surface: surface)
                .equatable()

        case .bodyParagraph(let surface):
            MonographBodyParagraphLeaf(surface: surface)
                .equatable()

        case .keyPoints(let points):
            MonographKeyPointsView(points: points, fontScale: fontScale)

        case .imperativeContrast(let contrast):
            MonographContrastLeaf(
                contrast: contrast,
                fontScale: fontScale,
                isWideDetail: isWideDetail,
                palette: palette
            )
            .equatable()

        case .derivationHeader(let header):
            MonographDerivationHeaderLeaf(header: header, fontScale: fontScale, palette: palette)
                .equatable()

        case .derivationStep(let step):
            MonographDerivationStepLeaf(
                step: step,
                fontScale: fontScale,
                isWideDetail: isWideDetail,
                palette: palette
            )
            .equatable()

        case .pitfall(let pitfall):
            MonographPitfallLeaf(
                pitfall: pitfall,
                fontScale: fontScale,
                isWideDetail: isWideDetail,
                palette: palette
            )
            .equatable()

        case .codePlate(let plate):
            MonographCodePlateLeaf(
                plate: plate,
                fontScale: fontScale,
                isWideDetail: isWideDetail,
                palette: palette,
                actionRouter: actionRouter
            )
            .equatable()

        case .reductionHandoff(let handoff):
            MonographReductionBridgeView(
                handoff: handoff,
                fontScale: fontScale,
                isWideDetail: isWideDetail
            )

        case .playgroundBridge(let bridge):
            MonographPlaygroundBridgeView(
                bridge: bridge,
                fontScale: fontScale,
                isWideDetail: isWideDetail
            )

        case .monographDivision(let anchorId, let indexLabel, let title, let subtitle):
            MonographDivisionHeaderLeaf(
                chapterId: chapterId,
                anchorId: anchorId,
                indexLabel: indexLabel,
                title: title,
                subtitle: subtitle,
                fontScale: fontScale,
                palette: palette,
                actionRouter: actionRouter
            )
            .equatable()

        case .crossLinks(let links):
            MonographCrossLinksView(links: links)

        case .minorSubheading(let title):
            MonographMinorSubheadingLeaf(title: title, fontScale: fontScale, palette: palette)
                .equatable()

        case .ghcExtension(let ext):
            MonographGhcExtensionLeaf(
                ext: ext,
                fontScale: fontScale,
                isWideDetail: isWideDetail,
                palette: palette
            )
            .equatable()

        case .deepInsight(let insight):
            MonographDeepInsightLeaf(
                insight: insight,
                fontScale: fontScale,
                isWideDetail: isWideDetail,
                palette: palette
            )
            .equatable()

        case .pitfallSummaryItem(let item):
            MonographPitfallSummaryLeaf(item: item, fontScale: fontScale, palette: palette)
                .equatable()

        case .takeaways(let takeaways):
            MonographTakeawaysView(takeaways: takeaways, fontScale: fontScale)

        case .quizzesHeader(let header):
            MonographQuizzesHeaderView(header: header)

        case .quiz(let quiz):
            MonographQuizBlockView(
                quiz: quiz,
                fontScale: fontScale,
                isWideDetail: isWideDetail,
                actionRouter: actionRouter
            )

        case .exercise(let exercise):
            MonographExerciseBlockView(
                chapterId: chapterId,
                exerciseIndex: Self.parseExerciseIndex(blockId: block.id, numberLabel: exercise.numberLabel),
                exercise: exercise,
                fontScale: fontScale,
                isWideDetail: isWideDetail,
                actionRouter: actionRouter
            )

        case .notes(let notesChapterId):
            MonographNotesSectionView(
                chapterId: notesChapterId,
                fontScale: fontScale,
                actionRouter: actionRouter,
                scratchpadRefreshSignal: scratchpadRefreshSignal
            )

        case .footer(let footer):
            MonographChapterFooterView(
                footer: footer,
                isWideDetail: isWideDetail,
                actionRouter: actionRouter
            )
        }
    }

    private static func parseExerciseIndex(blockId: String, numberLabel: String) -> Int {
        if let range = blockId.range(of: "-exercise-"),
           let parsed = Int(blockId[range.upperBound...]) {
            return max(0, parsed)
        }
        return max(0, (Int(numberLabel) ?? 1) - 1)
    }
}


// MARK: - Scroll Safe Area & Edge Modifiers

private struct ReaderBottomSafeInsetModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 17.0, *) {
            content
                .safeAreaPadding(.bottom, 16)
        } else {
            content
        }
    }
}

private struct ReaderSoftScrollEdgeModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.scrollEdgeEffectStyle(.soft, for: .top)
        } else {
            content
        }
    }
}


/// Mounted only while inline doodle mode is active in the main shell; auto-exits when leaving `.reader`
/// without causing `ChapterReaderView.body` to observe `store.activeMode`.
private struct ReaderModeDoodleGuard: View {
    @Environment(AppStateStore.self) private var store
    let onExitDoodle: () -> Void

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onChange(of: store.activeMode) { _, newMode in
                if newMode != .reader {
                    onExitDoodle()
                }
            }
    }
}

/// Mounted only while the Anchored Symbol Inspector is visible; dismisses it the instant Reader scrolling begins
/// without registering an `@Observable` scroll dependency on `ChapterReaderView.body` during normal 120fps reading.
private struct ReaderSymbolInspectorScrollGuard: View {
    @Environment(AppStateStore.self) private var store
    let onScrollStarted: () -> Void

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onChange(of: store.isReaderActivelyScrolling) { _, isScrolling in
                if isScrolling {
                    onScrollStarted()
                }
            }
    }
}
