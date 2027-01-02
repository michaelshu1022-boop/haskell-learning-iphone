import CoreSpotlight
import SwiftUI
#if DEBUG
import Foundation
import os
import QuartzCore
import UIKit
#endif

// MARK: - Application Entry Point

@main
struct HaskellLearningApp: App {
    @State private var store: AppStateStore
    @State private var repository = CurriculumRepository()

    init() {
        #if DEBUG
        Self.resetProgressIfRequestedForUITesting()
        #endif
        let initialStore = AppStateStore()
        #if DEBUG
        Self.applyDebugLaunchArguments(to: initialStore)
        #endif
        // Best-effort iCloud progress merge; no-ops when signed out / entitlement missing.
        _ = initialStore.syncProgressWithiCloud()
        ProgressCloudSyncCoordinator.shared.startObservingExternalChanges(
            defaults: initialStore.persistenceDefaults
        ) {
            initialStore.reloadSyncedProgressFromDefaults()
        }
        _store = State(initialValue: initialStore)
    }

    var body: some Scene {
        // Primary iPadOS Workspace Scene
        WindowGroup("λ Haskell") {
            EditorialSceneContainer(store: store, repository: repository) {
                RootShellView()
            }
            .onOpenURL { url in
                handleIncomingURL(url)
            }
            .onContinueUserActivity(CSSearchableItemActionType) { activity in
                _ = SystemEntrySpotlightIndexer.handleUserActivity(activity, store: store)
            }
            .onReceive(NotificationCenter.default.publisher(for: .systemEntryPendingLaunchChanged)) { _ in
                SystemEntryPendingLaunch.consumeIfNeeded(into: store)
            }
            .task {
                SystemEntrySpotlightIndexer.reindex()
                SystemEntryPendingLaunch.consumeIfNeeded(into: store)
            }
        }

        // Secondary Multi-Window Scene: Independent Chapter Reader (Side-by-Side Comparison)
        WindowGroup("章节精读窗口", id: "chapter-window", for: Int.self) { $chapterId in
            EditorialSceneContainer(store: store, repository: repository) {
                StandaloneChapterWindowView(chapterId: chapterId ?? 1)
            }
        }
    }

    @MainActor
    private func handleIncomingURL(_ url: URL) {
        guard url.scheme?.lowercased() == "haskelllearning" else { return }

        let host = url.host?.lowercased() ?? ""
        let pathComponents = url.pathComponents.filter { $0 != "/" && !$0.isEmpty }
        let queryItems = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []

        func queryValue(_ names: String...) -> String? {
            for name in names {
                if let val = queryItems.first(where: { $0.name.lowercased() == name })?.value {
                    let trimmed = val.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty { return trimmed }
                }
            }
            return nil
        }

        let route: String
        let args: [String]
        if !host.isEmpty {
            route = host
            args = pathComponents
        } else if let first = pathComponents.first {
            route = first.lowercased()
            args = Array(pathComponents.dropFirst())
        } else {
            return
        }

        func performInstant(_ action: () -> Void) {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction, action)
        }

        switch route {
        case "daily":
            let rawChapterId = queryValue("chapter", "id") ?? args.first
            let clampedChapter: Int?
            if let rawChapterId, let parsedChapterId = Int(rawChapterId) {
                let maxId = max(repository.chapters.last?.id ?? 20, 20)
                clampedChapter = min(max(parsedChapterId, 1), maxId)
            } else {
                clampedChapter = nil
            }
            let cardId = queryValue("card", "flashcard")
            let step = queryValue("step")
            let source = queryValue("source") ?? "widget"
            if !repository.isCoreLoaded {
                Task { @MainActor in
                    await repository.loadCoreDatasetsIfNeeded()
                }
            }
            performInstant {
                store.triggerDailyLesson(
                    preferredChapterId: clampedChapter,
                    preferredCardId: cardId,
                    preferredStep: step,
                    source: source
                )
            }

        case "review":
            let rawChapterId = queryValue("chapter", "id") ?? args.first
            let clampedChapter: Int?
            if let rawChapterId, let parsedChapterId = Int(rawChapterId) {
                let maxId = max(repository.chapters.last?.id ?? 20, 20)
                clampedChapter = min(max(parsedChapterId, 1), maxId)
            } else {
                clampedChapter = nil
            }
            let cardId = queryValue("card", "flashcard")
            let source = queryValue("source") ?? "liveactivity"
            if !repository.isCoreLoaded {
                Task { @MainActor in
                    await repository.loadCoreDatasetsIfNeeded()
                }
            }
            performInstant {
                store.triggerReviewSession(
                    preferredChapterId: clampedChapter,
                    preferredCardId: cardId,
                    source: source
                )
            }

        case "chapter":
            let rawChapterId = args.first ?? queryValue("id")
            guard let rawChapterId, let chapterId = Int(rawChapterId) else { return }
            let maxId = max(repository.chapters.last?.id ?? 20, 20)
            let clamped = min(max(chapterId, 1), maxId)
            let sectionId = (args.count >= 2 ? args[1] : queryValue("section", "sec"))?
                .trimmingCharacters(in: .whitespacesAndNewlines)

            performInstant {
                if let sectionId, !sectionId.isEmpty {
                    store.jumpToSection(chapterId: clamped, sectionId: sectionId)
                } else {
                    store.jumpToChapter(clamped)
                }
            }

        case "reduction":
            guard let scenarioId = (args.first ?? queryValue("id"))?
                .trimmingCharacters(in: .whitespacesAndNewlines),
                  !scenarioId.isEmpty else { return }
            Task { @MainActor in
                await repository.loadCoreDatasetsIfNeeded()
                let resolvedId = repository.reductionScenario(id: scenarioId)?.id
                    ?? repository.reductionScenarios.first(where: { $0.id.caseInsensitiveCompare(scenarioId) == .orderedSame })?.id
                    ?? scenarioId
                performInstant {
                    store.jumpToReduction(resolvedId)
                }
            }

        case "typeclass":
            guard let nodeId = (args.first ?? queryValue("id"))?
                .trimmingCharacters(in: .whitespacesAndNewlines),
                  !nodeId.isEmpty else { return }
            Task { @MainActor in
                await repository.ensureCoreSecondaryLoaded()
                let resolvedId = repository.typeclassNode(id: nodeId)?.id
                    ?? repository.typeclassGraph.nodes.first(where: { $0.id.caseInsensitiveCompare(nodeId) == .orderedSame })?.id
                    ?? nodeId
                performInstant {
                    store.jumpToTypeclass(resolvedId)
                }
            }

        case "typedhole", "typed-hole", "hole":
            guard let holeId = (args.first ?? queryValue("id"))?
                .trimmingCharacters(in: .whitespacesAndNewlines),
                  !holeId.isEmpty else { return }
            Task { @MainActor in
                await repository.ensureCoreSecondaryLoaded()
                let resolvedId = repository.typedHole(id: holeId)?.id
                    ?? repository.typeclassGraph.typedHoles.first(where: { $0.id.caseInsensitiveCompare(holeId) == .orderedSame })?.id
                    ?? holeId
                performInstant {
                    store.jumpToTypedHole(resolvedId)
                }
            }

        case "hackage":
            let rawTarget = args.isEmpty ? queryValue("id", "q", "query") : args.joined(separator: "/")
            let target = rawTarget?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            Task { @MainActor in
                await repository.loadCoreDatasetsIfNeeded()
                performInstant {
                    if target.isEmpty {
                        store.openHackageFunctionSearch(query: "", source: SystemEntryLaunchSource.hackageSearch)
                        return
                    }
                    let curatedMatch = repository.hackageSignature(id: target)
                        ?? repository.hackageSignatures.first(where: { $0.id.caseInsensitiveCompare(target) == .orderedSame })
                    if let curatedMatch {
                        store.jumpToHackageCurated(id: curatedMatch.id)
                    } else {
                        store.jumpToHackage(query: target)
                    }
                }
            }

        case "pocket", "today-pocket", "unpack":
            // System entry「今天拆一个」: no chapter query → learning chapter stays put.
            performInstant {
                store.openTodayPocketUnpack(source: SystemEntryLaunchSource.todayPocket)
            }

        case "pattern", "patterns":
            guard let patternId = (args.first ?? queryValue("id"))?
                .trimmingCharacters(in: .whitespacesAndNewlines),
                  !patternId.isEmpty else { return }
            Task { @MainActor in
                await repository.ensureCoreSecondaryLoaded()
                let resolvedId = repository.fpPattern(id: patternId)?.id
                    ?? repository.fpPatterns.first(where: { $0.id.caseInsensitiveCompare(patternId) == .orderedSame })?.id
                    ?? patternId
                performInstant {
                    store.jumpToPattern(resolvedId)
                }
            }

        default:
            break
        }
    }

    #if DEBUG
    /// Supports deterministic QA & screenshot capture on iPad Simulator:
    ///   -launchMode <reader|reduction|typeclass|hackage|patterns>
    ///   -appearance <light|dark> (legacy "paper" / "system" cleanly map to .light)
    ///   -fontScale <compact|standard|large>
    ///   -typeclassSubmode <graph|typedHoles>
    ///   -reductionSubmode <equational|playgrounds>
    ///   -playground <cube|enso|strudel>
    ///   -reductFading <visual|hybrid|code>
    ///   -hideSidebar
    ///   -landscape
    ///   -chapter <1..20>
    ///   -showAppearancePopover
    ///   -openTypeclassSheet
    ///   -focusReading
    ///   -reductionPredictMode
    ///   -scrollToCheckpoint
    ///   -showHudDemo
    ///   -forceDailyPracticeVariant <variantId>  (e.g. let-sharing)
    ///   -openDailyPractice
    ///   -forceFirstPocketExperience
    ///   -skipFirstPocketExperience
    ///   -uiTestResetProgress  (UITest-only: wipe UserDefaults before AppStateStore loads)
    @MainActor
    private static func resetProgressIfRequestedForUITesting() {
        let args = ProcessInfo.processInfo.arguments
        guard args.contains("-uiTestResetProgress") else { return }
        guard let bundleId = Bundle.main.bundleIdentifier else { return }
        UserDefaults.standard.removePersistentDomain(forName: bundleId)
        UserDefaults.standard.synchronize()
        // Prevent startup/external iCloud merge from restoring wiped UITest state.
        ProgressCloudSyncEngine.suppressCloudApply = true
    }

    @MainActor
    private static func applyDebugLaunchArguments(to store: AppStateStore) {
        let args = ProcessInfo.processInfo.arguments

        if let modeIndex = args.firstIndex(of: "-launchMode"), modeIndex + 1 < args.count {
            let rawMode = args[modeIndex + 1].lowercased()
            if let mode = AppMode(rawValue: rawMode) {
                store.activeMode = mode
            }
        }

        if let appearanceIndex = args.firstIndex(of: "-appearance"), appearanceIndex + 1 < args.count {
            let rawAppearance = args[appearanceIndex + 1]
            store.readerAppearance = ReaderAppearance.fromStored(rawAppearance)
        }

        if let fontScaleIndex = args.firstIndex(of: "-fontScale"), fontScaleIndex + 1 < args.count {
            let rawScale = args[fontScaleIndex + 1]
            store.readerFontScale = ReaderFontScale.fromStored(rawScale)
        }

        if let submodeIndex = args.firstIndex(of: "-typeclassSubmode"), submodeIndex + 1 < args.count {
            let rawSubmode = args[submodeIndex + 1].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            switch rawSubmode {
            case "typedholes", "typed_holes", "holes":
                store.typeclassSubmode = .typedHoles
            case "graph":
                store.typeclassSubmode = .graph
            default:
                break
            }
        }

        if let reductionSubIndex = args.firstIndex(of: "-reductionSubmode"), reductionSubIndex + 1 < args.count,
           let parsed = ReductionSubmode.fromLaunchArgument(args[reductionSubIndex + 1]) {
            store.reductionSubmode = parsed
        }

        if let playgroundIndex = args.firstIndex(of: "-playground"), playgroundIndex + 1 < args.count,
           let parsed = InteractivePlaygroundKind.fromLaunchArgument(args[playgroundIndex + 1]) {
            store.selectedPlayground = parsed
        }

        if let fadingIndex = args.firstIndex(of: "-reductFading"), fadingIndex + 1 < args.count,
           let parsed = ReductFadingLevel.fromLaunchArgument(args[fadingIndex + 1]) {
            store.reductFadingLevel = parsed
        }

        if args.contains("-hideSidebar") {
            store.initialHideSidebar = true
        }

        if let chapterIndex = args.firstIndex(of: "-chapter"), chapterIndex + 1 < args.count,
           let chapterId = Int(args[chapterIndex + 1]), chapterId >= 1 {
            store.activeChapterId = chapterId
        }

        if args.contains("-showAppearancePopover") {
            store.debugShowAppearancePopover = true
            store.isAppearancePopoverPresented = true
        }

        if args.contains("-openTypeclassSheet") {
            store.debugOpenTypeclassSheet = true
        }

        if args.contains("-focusReading") {
            store.isFocusReadingMode = true
            store.initialHideSidebar = true
        }

        if args.contains("-reductionPredictMode") {
            store.debugReductionPredictMode = true
            store.prefersReductionPredictMode = true
        }

        if args.contains("-scrollToCheckpoint") {
            store.debugScrollToCheckpoint = true
        }

        if args.contains("-showHudDemo") {
            store.debugShowHudDemo = true
        }

        if let forceIndex = args.firstIndex(of: "-forceDailyPracticeVariant"), forceIndex + 1 < args.count {
            let raw = args[forceIndex + 1].trimmingCharacters(in: .whitespacesAndNewlines)
            if !raw.isEmpty {
                store.debugForceDailyPracticeVariantId = raw
            }
        }

        if args.contains("-forceFirstPocketExperience") {
            store.debugForceFirstPocketExperience = true
            store.debugSkipFirstPocketExperience = false
        } else if args.contains("-skipFirstPocketExperience") {
            store.debugSkipFirstPocketExperience = true
            store.debugForceFirstPocketExperience = false
            if !store.firstPocketExperienceCompleted {
                store.markFirstPocketExperienceCompleted(choice: .skipped)
            }
        }

        // Avoid stacking the daily practice sheet under the first-pocket cover.
        if args.contains("-openDailyPractice"), !store.debugForceFirstPocketExperience {
            store.triggerDailyLesson(
                preferredChapterId: store.activeChapterId,
                preferredStep: "practice",
                source: "debug_launch"
            )
        }
    }
    #endif
}

// MARK: - Live Adaptive Studio Theme & Environment Wrapper

/// Root scene container: injects static `store`, `repository`, and dynamic-`UIColor` `.tint`
/// WITHOUT injecting changing `editorialPalette` or `studioFontScale` above `NavigationSplitView`.
/// `RootShellView` scopes `(editorialPalette, studioFontScale)` strictly per active keep-alive slot
/// so toggling Dark Mode or Font Size NEVER dirties root `EnvironmentValues` across hidden tabs.
private struct EditorialSceneContainer<Content: View>: View {
    let store: AppStateStore
    let repository: CurriculumRepository
    private let content: Content

    @Environment(\.scenePhase) private var scenePhase
    #if DEBUG
    @State private var didRequestDebugLandscape: Bool = false
    @State private var didStartW23Benchmark: Bool = false
    @State private var didStartW24Benchmark: Bool = false
    #endif

    init(
        store: AppStateStore,
        repository: CurriculumRepository,
        @ViewBuilder content: () -> Content
    ) {
        self.store = store
        self.repository = repository
        self.content = content()
    }

    var body: some View {
        content
            .environment(store)
            .environment(repository)
            .tint(EditorialAdaptiveColors.accent)
            .cappingNativeTextStyles()
            .modifier(ScenePreferredColorSchemeModifier(store: store))
            .task {
                StudySessionActivityController.shared.cleanupStaleOrExpiredActivities()
                if !store.liveActivitiesEnabled {
                    StudySessionActivityController.shared.endAllActivities(immediate: true)
                }
                await repository.loadCoreDatasetsIfNeeded()
                if store.activeMode != .reader {
                    await repository.ensureCoreSecondaryLoaded()
                }
                #if DEBUG
                requestDebugLandscapeIfNeeded()
                startW23PerfBenchmarkIfNeeded()
                startW24PerfBenchmarkIfNeeded()
                #endif
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    StudySessionActivityController.shared.cleanupStaleOrExpiredActivities()
                    if !store.liveActivitiesEnabled {
                        StudySessionActivityController.shared.endAllActivities(immediate: true)
                    }
                    _ = store.syncProgressWithiCloud()
                } else {
                    store.flushPendingSaves()
                }
            }
            #if DEBUG
            .onAppear {
                requestDebugLandscapeIfNeeded()
            }
            #endif
    }

    #if DEBUG
    @MainActor
    private func requestDebugLandscapeIfNeeded() {
        guard !didRequestDebugLandscape,
              ProcessInfo.processInfo.arguments.contains("-landscape") else { return }
        if let windowScene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first {
            didRequestDebugLandscape = true
            windowScene.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight)) { _ in }
        }
    }

    @MainActor
    private func startW23PerfBenchmarkIfNeeded() {
        guard !didStartW23Benchmark,
              ProcessInfo.processInfo.arguments.contains("--w23-perf-benchmark") else {
            return
        }
        didStartW23Benchmark = true
        Task { @MainActor in
            await W23PerfBenchmarkDriver.run(store: store, repository: repository)
        }
    }

    @MainActor
    private func startW24PerfBenchmarkIfNeeded() {
        guard !didStartW24Benchmark,
              ProcessInfo.processInfo.arguments.contains("--w24-perf-benchmark") else {
            return
        }
        didStartW24Benchmark = true
        Task { @MainActor in
            await W24PerfBenchmarkDriver.run(store: store, repository: repository)
        }
    }
    #endif
}

/// Isolated single-pass preferredColorScheme synchronizer: observes ONLY the resolved theme
/// (never the font scale) so font-size toggles never touch the root window's colorScheme.
private struct ScenePreferredColorSchemeModifier: ViewModifier {
    let store: AppStateStore

    func body(content: Content) -> some View {
        content.preferredColorScheme(store.readerAppearance == .system ? nil : store.resolvedColorScheme)
    }
}

// MARK: - Secondary Scene: Independent Chapter Window

struct StandaloneChapterWindowView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    @State private var currentChapterId: Int

    init(chapterId: Int) {
        _currentChapterId = State(initialValue: max(chapterId, 1))
    }

    private var palette: EditorialPalette {
        EditorialPalette.forTheme(
            store.resolvedTheme,
            highContrast: colorSchemeContrast == .increased
        )
    }

    private var maxChapterId: Int {
        repository.chapters.last?.id ?? 20
    }

    private var windowTitle: String {
        if let chapter = repository.chapter(id: currentChapterId) {
            return "第 \(chapter.formattedNumber) 章 · \(chapter.title)"
        }
        return "第 \(String(format: "%02d", currentChapterId)) 章精读"
    }

    var body: some View {
        let activePalette = palette
        NavigationStack {
            Group {
                if repository.isCoreLoaded {
                    ChapterReaderView(chapterIdOverride: currentChapterId)
                } else {
                    EditorialLoadingSplashView()
                }
            }
            .background(activePalette.canvas.ignoresSafeArea())
            .navigationTitle(windowTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
                    Button {
                        currentChapterId = max(1, currentChapterId - 1)
                    } label: {
                        Image(systemName: "chevron.left")
                    }
                    .disabled(currentChapterId <= 1)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("上一章")

                    Button {
                        currentChapterId = min(maxChapterId, currentChapterId + 1)
                    } label: {
                        Image(systemName: "chevron.right")
                    }
                    .disabled(currentChapterId >= maxChapterId)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("下一章")
                }

                ToolbarItem(placement: .topBarTrailing) {
                    StudioAppearanceButton()
                }
            }
        }
        .environment(\.editorialPalette, activePalette)
        .environment(\.studioFontScale, store.effectiveFontScale)
    }
}

#if DEBUG
// MARK: - Physical-iPad Wave 23 Automated Performance Benchmark (`--w23-perf-benchmark`)

private struct W23PhaseReport: Codable {
    let phase: String
    let frameCount: Int
    let durationMs: Double
    let meanFrameMs: Double
    let p95FrameMs: Double
    let p99FrameMs: Double
    let maxFrameMs: Double
    let hitchesOver10ms: Int
    let hitchesOver16_7ms: Int
    let actionCommitMs: [Double]
    let maxActionCommitMs: Double
    let notes: String?
}

private struct W23PerfBenchmarkReport: Codable {
    let timestampISO8601: String
    let deviceModel: String
    let systemVersion: String
    let maxRefreshHz: Int
    let totalDurationMs: Double
    let overallFrames: Int
    let overallP95FrameMs: Double
    let overallP99FrameMs: Double
    let overallMaxFrameMs: Double
    let overallHitchesOver10ms: Int
    let overallHitchesOver16_7ms: Int
    let phases: [W23PhaseReport]
}

@MainActor
private final class W23DisplayLinkSampler: NSObject {
    private var displayLink: CADisplayLink?
    private var lastTimestamp: CFTimeInterval = 0
    private var samplesMs: [Double] = []
    private var onFrameHook: ((CFTimeInterval, CFTimeInterval) -> Void)?
    private var nextTickContinuations: [CheckedContinuation<CFTimeInterval, Never>] = []

    func start(onFrame: ((CFTimeInterval, CFTimeInterval) -> Void)? = nil) {
        stop()
        samplesMs.removeAll(keepingCapacity: true)
        lastTimestamp = 0
        onFrameHook = onFrame

        let link = CADisplayLink(target: self, selector: #selector(handleDisplayLink(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    @discardableResult
    func stop() -> [Double] {
        displayLink?.invalidate()
        displayLink = nil
        onFrameHook = nil
        let pending = nextTickContinuations
        nextTickContinuations.removeAll()
        let now = CACurrentMediaTime()
        for cont in pending {
            cont.resume(returning: now)
        }
        return samplesMs
    }

    func waitForNextFrameTimestamp() async -> CFTimeInterval {
        await withCheckedContinuation { continuation in
            if displayLink == nil {
                continuation.resume(returning: CACurrentMediaTime())
            } else {
                nextTickContinuations.append(continuation)
            }
        }
    }

    @objc private func handleDisplayLink(_ link: CADisplayLink) {
        let now = link.timestamp
        var dt: CFTimeInterval = 0
        if lastTimestamp > 0 {
            dt = now - lastTimestamp
            let dtMs = dt * 1000.0
            if dtMs > 0.5 && dtMs < 2000.0 {
                samplesMs.append(dtMs)
            }
        }
        lastTimestamp = now

        if !nextTickContinuations.isEmpty {
            let pending = nextTickContinuations
            nextTickContinuations.removeAll(keepingCapacity: true)
            let wallNow = CACurrentMediaTime()
            for cont in pending {
                cont.resume(returning: wallNow)
            }
        }

        if dt > 0 {
            onFrameHook?(now, dt)
        }
    }
}

@MainActor
private enum W23PerfBenchmarkDriver {
    private static let perfLog = OSLog(
        subsystem: "com.michaelshu.haskelllearning.perf",
        category: "w23"
    )

    static func run(store: AppStateStore, repository: CurriculumRepository) async {
        let suiteStart = CACurrentMediaTime()
        log("START --w23-perf-benchmark on \(UIDevice.current.model) iPadOS \(UIDevice.current.systemVersion)")

        // Ensure deterministic starting state in Reader Ch.01 Light Standard.
        store.activeMode = .reader
        store.isAppearancePopoverPresented = false
        store.isFocusReadingMode = false
        store.readerAppearance = .light
        store.readerFontScale = .standard
        store.activeChapterId = 1

        // Wait for initial UI layout & background prewarm to settle.
        try? await Task.sleep(nanoseconds: 2_200_000_000)

        var phaseReports: [W23PhaseReport] = []
        var allSamples: [Double] = []

        // Phase 1A: Smooth 120Hz UIScrollView scroll sweep on Ch.01 (short)
        let p1a = await runScrollSweepPhase(
            phaseName: "1a_scroll_ch01_short",
            chapterId: 1,
            store: store,
            settleMs: 500,
            durationSec: 1.5,
            speedPtPerSec: 1500
        )
        phaseReports.append(p1a.report)
        allSamples.append(contentsOf: p1a.samples)

        // Phase 1B: Smooth 120Hz UIScrollView scroll sweep on Ch.08 (long)
        let p1b = await runScrollSweepPhase(
            phaseName: "1b_scroll_ch08_long",
            chapterId: 8,
            store: store,
            settleMs: 900,
            durationSec: 1.8,
            speedPtPerSec: 1850
        )
        phaseReports.append(p1b.report)
        allSamples.append(contentsOf: p1b.samples)

        // Phase 2: 8 rapid Reader chapter switches (adjacent + non-adjacent) + 3 section jumps
        let p2 = await runChapterSwitchAndJumpPhase(store: store, repository: repository)
        phaseReports.append(p2.report)
        allSamples.append(contentsOf: p2.samples)

        // Phase 3: Opening & closing 设置 overlay 4x
        let p3 = await runSettingsOverlayPhase(store: store)
        phaseReports.append(p3.report)
        allSamples.append(contentsOf: p3.samples)

        // Phase 4: Toggling 柔白 <-> 墨夜 4x
        let p4 = await runThemeTogglePhase(store: store)
        phaseReports.append(p4.report)
        allSamples.append(contentsOf: p4.samples)

        // Phase 5: Toggling font scale 紧凑 <-> 标准 <-> 大号 4x
        let p5 = await runFontScaleTogglePhase(store: store)
        phaseReports.append(p5.report)
        allSamples.append(contentsOf: p5.samples)

        // Restore clean resting state
        store.isAppearancePopoverPresented = false
        store.readerAppearance = .light
        store.readerFontScale = .standard
        store.activeChapterId = 1

        let totalMs = (CACurrentMediaTime() - suiteStart) * 1000.0
        let overall = summarizeSamples(allSamples)
        let maxHz = activeKeyWindow()?.screen.maximumFramesPerSecond ?? 120

        let report = W23PerfBenchmarkReport(
            timestampISO8601: ISO8601DateFormatter().string(from: Date()),
            deviceModel: hardwareModelIdentifier(),
            systemVersion: UIDevice.current.systemVersion,
            maxRefreshHz: maxHz,
            totalDurationMs: round2(totalMs),
            overallFrames: allSamples.count,
            overallP95FrameMs: round2(overall.p95),
            overallP99FrameMs: round2(overall.p99),
            overallMaxFrameMs: round2(overall.max),
            overallHitchesOver10ms: overall.over10,
            overallHitchesOver16_7ms: overall.over16_7,
            phases: phaseReports
        )

        writeReportJSON(report)
    }

    private static func runScrollSweepPhase(
        phaseName: String,
        chapterId: Int,
        store: AppStateStore,
        settleMs: UInt64,
        durationSec: TimeInterval,
        speedPtPerSec: CGFloat
    ) async -> (report: W23PhaseReport, samples: [Double]) {
        if store.activeChapterId != chapterId {
            store.activeChapterId = chapterId
        }
        try? await Task.sleep(nanoseconds: settleMs * 1_000_000)

        let scrollView = findPrimaryDetailScrollView()
        let minOffsetY: CGFloat = scrollView.map { -$0.adjustedContentInset.top } ?? 0
        let maxOffsetY: CGFloat = scrollView.map {
            max(minOffsetY, $0.contentSize.height - $0.bounds.height + $0.adjustedContentInset.bottom)
        } ?? 0

        if let scrollView {
            scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: minOffsetY), animated: false)
        }
        try? await Task.sleep(nanoseconds: 120_000_000)

        let sampler = W23DisplayLinkSampler()
        var currentY = minOffsetY
        var direction: CGFloat = 1.0
        let startTime = CACurrentMediaTime()

        store.isReaderActivelyScrolling = true
        sampler.start { _, dt in
            guard let sv = scrollView, maxOffsetY > minOffsetY + 20 else { return }
            let clampedDt = min(dt, 0.05)
            currentY += direction * speedPtPerSec * CGFloat(clampedDt)
            if currentY >= maxOffsetY {
                currentY = maxOffsetY
                direction = -1.0
            } else if currentY <= minOffsetY {
                currentY = minOffsetY
                direction = 1.0
            }
            sv.contentOffset = CGPoint(x: sv.contentOffset.x, y: currentY)
        }

        try? await Task.sleep(nanoseconds: UInt64(durationSec * 1_000_000_000))
        let samples = sampler.stop()
        store.isReaderActivelyScrolling = false
        let durationMs = (CACurrentMediaTime() - startTime) * 1000.0

        let notes = scrollView == nil
            ? "detail UIScrollView not found"
            : "contentHeight=\(Int(scrollView?.contentSize.height ?? 0))pt scrollable=\(Int(maxOffsetY - minOffsetY))pt"

        let report = makePhaseReport(
            phase: phaseName,
            durationMs: durationMs,
            samples: samples,
            actionCommitMs: [],
            notes: notes
        )
        logPhase(report)
        return (report, samples)
    }

    private static func runChapterSwitchAndJumpPhase(
        store: AppStateStore,
        repository: CurriculumRepository
    ) async -> (report: W23PhaseReport, samples: [Double]) {
        let sampler = W23DisplayLinkSampler()
        var commitLatencies: [Double] = []
        let startTime = CACurrentMediaTime()
        sampler.start()

        // 8 rapid switches (adjacent & non-adjacent)
        let chapterTargets = [2, 3, 12, 13, 5, 19, 1, 8]
        for chapterId in chapterTargets {
            let t0 = CACurrentMediaTime()
            store.activeChapterId = chapterId
            let t1 = await sampler.waitForNextFrameTimestamp()
            commitLatencies.append(round2((t1 - t0) * 1000.0))
            try? await Task.sleep(nanoseconds: 360_000_000)
        }

        // 3 section jumps (same-chapter + cross-chapter)
        let ch8Sections = repository.chapter(id: 8)?.sections ?? []
        let ch1Sections = repository.chapter(id: 1)?.sections ?? []
        var jumpTargets: [(Int, String)] = []
        if ch8Sections.count >= 2 {
            jumpTargets.append((8, ch8Sections[ch8Sections.count / 2].id))
            jumpTargets.append((8, ch8Sections[ch8Sections.count - 1].id))
        }
        if let lastCh1 = ch1Sections.last {
            jumpTargets.append((1, lastCh1.id))
        }

        for (chapterId, anchorId) in jumpTargets {
            let t0 = CACurrentMediaTime()
            store.requestReaderScroll(chapterId: chapterId, anchorId: anchorId)
            let t1 = await sampler.waitForNextFrameTimestamp()
            commitLatencies.append(round2((t1 - t0) * 1000.0))
            try? await Task.sleep(nanoseconds: 420_000_000)
        }

        let samples = sampler.stop()
        let durationMs = (CACurrentMediaTime() - startTime) * 1000.0
        let report = makePhaseReport(
            phase: "2_chapter_switches_and_jumps",
            durationMs: durationMs,
            samples: samples,
            actionCommitMs: commitLatencies,
            notes: "8 chapter switches + \(jumpTargets.count) section jumps"
        )
        logPhase(report)
        return (report, samples)
    }

    private static func runSettingsOverlayPhase(
        store: AppStateStore
    ) async -> (report: W23PhaseReport, samples: [Double]) {
        let sampler = W23DisplayLinkSampler()
        var commitLatencies: [Double] = []
        let startTime = CACurrentMediaTime()
        sampler.start()

        for _ in 0..<4 {
            let tOpen0 = CACurrentMediaTime()
            withAnimation(EditorialMotion.snappy) {
                store.isAppearancePopoverPresented = true
            }
            let tOpen1 = await sampler.waitForNextFrameTimestamp()
            commitLatencies.append(round2((tOpen1 - tOpen0) * 1000.0))
            try? await Task.sleep(nanoseconds: 320_000_000)

            let tClose0 = CACurrentMediaTime()
            withAnimation(EditorialMotion.snappy) {
                store.isAppearancePopoverPresented = false
            }
            let tClose1 = await sampler.waitForNextFrameTimestamp()
            commitLatencies.append(round2((tClose1 - tClose0) * 1000.0))
            try? await Task.sleep(nanoseconds: 320_000_000)
        }

        let samples = sampler.stop()
        let durationMs = (CACurrentMediaTime() - startTime) * 1000.0
        let report = makePhaseReport(
            phase: "3_settings_overlay_open_close_4x",
            durationMs: durationMs,
            samples: samples,
            actionCommitMs: commitLatencies,
            notes: "4 open + 4 close cycles"
        )
        logPhase(report)
        return (report, samples)
    }

    private static func runThemeTogglePhase(
        store: AppStateStore
    ) async -> (report: W23PhaseReport, samples: [Double]) {
        store.isAppearancePopoverPresented = true
        try? await Task.sleep(nanoseconds: 280_000_000)

        let sampler = W23DisplayLinkSampler()
        var commitLatencies: [Double] = []
        let startTime = CACurrentMediaTime()
        sampler.start()

        let sequence: [ReaderAppearance] = [.dark, .light, .dark, .light]
        for target in sequence {
            let t0 = CACurrentMediaTime()
            StudioWindowTransition.crossDissolve(duration: 0.22, reduceMotion: false) {
                store.readerAppearance = target
            }
            let t1 = await sampler.waitForNextFrameTimestamp()
            commitLatencies.append(round2((t1 - t0) * 1000.0))
            try? await Task.sleep(nanoseconds: 450_000_000)
        }

        let samples = sampler.stop()
        let durationMs = (CACurrentMediaTime() - startTime) * 1000.0
        let report = makePhaseReport(
            phase: "4_theme_toggle_4x",
            durationMs: durationMs,
            samples: samples,
            actionCommitMs: commitLatencies,
            notes: "柔白 <-> 墨夜 x4"
        )
        logPhase(report)
        return (report, samples)
    }

    private static func runFontScaleTogglePhase(
        store: AppStateStore
    ) async -> (report: W23PhaseReport, samples: [Double]) {
        store.isAppearancePopoverPresented = true
        try? await Task.sleep(nanoseconds: 220_000_000)

        let sampler = W23DisplayLinkSampler()
        var commitLatencies: [Double] = []
        let startTime = CACurrentMediaTime()
        sampler.start()

        let sequence: [ReaderFontScale] = [.compact, .large, .standard, .large]
        for target in sequence {
            let t0 = CACurrentMediaTime()
            StudioWindowTransition.crossDissolve(duration: 0.18, reduceMotion: false) {
                store.readerFontScale = target
            }
            let t1 = await sampler.waitForNextFrameTimestamp()
            commitLatencies.append(round2((t1 - t0) * 1000.0))
            try? await Task.sleep(nanoseconds: 460_000_000)
        }

        let samples = sampler.stop()
        let durationMs = (CACurrentMediaTime() - startTime) * 1000.0
        let report = makePhaseReport(
            phase: "5_font_scale_toggle_4x",
            durationMs: durationMs,
            samples: samples,
            actionCommitMs: commitLatencies,
            notes: "紧凑 / 标准 / 大号 x4"
        )
        logPhase(report)
        return (report, samples)
    }

    private static func activeKeyWindow() -> UIWindow? {
        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive || $0.activationState == .foregroundInactive }
            .flatMap(\.windows)
            .filter { !$0.isHidden && $0.alpha > 0 }
        return windows.first(where: \.isKeyWindow) ?? windows.first
    }

    private static func findPrimaryDetailScrollView() -> UIScrollView? {
        guard let root = activeKeyWindow() else { return nil }
        var candidates: [UIScrollView] = []
        var stack: [UIView] = [root]
        while let view = stack.popLast() {
            if view.isHidden || view.alpha < 0.05 { continue }
            if let sv = view as? UIScrollView,
               sv.bounds.width >= 420,
               sv.bounds.height >= 300,
               sv.contentSize.height > sv.bounds.height + 60 {
                candidates.append(sv)
            }
            if !view.subviews.isEmpty {
                stack.append(contentsOf: view.subviews)
            }
        }
        return candidates.max { lhs, rhs in
            (lhs.bounds.width * lhs.bounds.height) < (rhs.bounds.width * rhs.bounds.height)
        }
    }

    private static func summarizeSamples(
        _ samples: [Double]
    ) -> (mean: Double, p95: Double, p99: Double, max: Double, over10: Int, over16_7: Int) {
        guard !samples.isEmpty else {
            return (0, 0, 0, 0, 0, 0)
        }
        let sorted = samples.sorted()
        let count = sorted.count
        let sum = sorted.reduce(0.0, +)
        let mean = sum / Double(count)
        let p95 = sorted[min(count - 1, Int(Double(count - 1) * 0.95))]
        let p99 = sorted[min(count - 1, Int(Double(count - 1) * 0.99))]
        let maxVal = sorted[count - 1]
        let over10 = sorted.filter { $0 > 10.0 }.count
        let over16_7 = sorted.filter { $0 > 16.7 }.count
        return (mean, p95, p99, maxVal, over10, over16_7)
    }

    private static func makePhaseReport(
        phase: String,
        durationMs: Double,
        samples: [Double],
        actionCommitMs: [Double],
        notes: String?
    ) -> W23PhaseReport {
        let s = summarizeSamples(samples)
        return W23PhaseReport(
            phase: phase,
            frameCount: samples.count,
            durationMs: round2(durationMs),
            meanFrameMs: round2(s.mean),
            p95FrameMs: round2(s.p95),
            p99FrameMs: round2(s.p99),
            maxFrameMs: round2(s.max),
            hitchesOver10ms: s.over10,
            hitchesOver16_7ms: s.over16_7,
            actionCommitMs: actionCommitMs,
            maxActionCommitMs: round2(actionCommitMs.max() ?? 0),
            notes: notes
        )
    }

    private static func writeReportJSON(_ report: W23PerfBenchmarkReport) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(report) else {
            log("ERROR failed to encode W23PerfBenchmarkReport")
            return
        }

        let tmpURL = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("w23_perf_report.json")
        try? data.write(to: tmpURL, options: .atomic)

        if let docsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            let docsReportURL = docsURL.appendingPathComponent("w23_perf_report.json")
            try? data.write(to: docsReportURL, options: .atomic)
        }

        let compactEncoder = JSONEncoder()
        compactEncoder.outputFormatting = [.sortedKeys]
        let compactString = (try? compactEncoder.encode(report)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
        log("DONE report=\(tmpURL.path) json=\(compactString)")
    }

    private static func hardwareModelIdentifier() -> String {
        var systemInfo = utsname()
        uname(&systemInfo)
        let mirror = Mirror(reflecting: systemInfo.machine)
        return mirror.children.reduce(into: "") { acc, elem in
            guard let value = elem.value as? Int8, value != 0 else { return }
            acc.append(String(UnicodeScalar(UInt8(value))))
        }
    }

    private static func round2(_ value: Double) -> Double {
        (value * 100.0).rounded() / 100.0
    }

    private static func logPhase(_ report: W23PhaseReport) {
        log(
            "PHASE \(report.phase) frames=\(report.frameCount) mean=\(report.meanFrameMs)ms " +
            "p95=\(report.p95FrameMs)ms p99=\(report.p99FrameMs)ms max=\(report.maxFrameMs)ms " +
            ">10ms=\(report.hitchesOver10ms) >16.7ms=\(report.hitchesOver16_7ms) " +
            "maxCommit=\(report.maxActionCommitMs)ms (\(report.notes ?? ""))"
        )
    }

    private static func log(_ message: String) {
        os_log("[W23-PERF] %{public}@", log: perfLog, type: .info, message)
    }
}

// MARK: - Physical-iPad Wave 24 Automated Performance & Stability Benchmark (`--w24-perf-benchmark`)

private struct W24ReductionPayload: Codable {
    let status: String
    let scenariosTested: Int
    let principleToggles: Int
    let fadingSwitches: Int
    let timedOut: Bool
}

private struct W24TypedHolesPayload: Codable {
    let stepsAdvanced: Int
    let initialOffsetY: Double
    let finalOffsetY: Double
    let offsetDeltaY: Double
    let autoScrolled: Bool
    let timedOut: Bool
}

private struct W24PhaseReport: Codable {
    let phase: String
    let status: String
    let frameCount: Int
    let durationMs: Double
    let meanFrameMs: Double
    let p95FrameMs: Double
    let p99FrameMs: Double
    let maxFrameMs: Double
    let hitchesOver10ms: Int
    let hitchesOver16_7ms: Int
    let notes: String?
    let reduction: W24ReductionPayload?
    let typedHoles: W24TypedHolesPayload?
}

private struct W24PerfBenchmarkReport: Codable {
    let timestampISO8601: String
    let deviceModel: String
    let systemVersion: String
    let maxRefreshHz: Int
    let overallStatus: String
    let totalDurationMs: Double
    let overallFrames: Int
    let overallP95FrameMs: Double
    let overallP99FrameMs: Double
    let overallMaxFrameMs: Double
    let overallHitchesOver10ms: Int
    let overallHitchesOver16_7ms: Int
    let phases: [W24PhaseReport]
}

@MainActor
private enum W24PerfBenchmarkDriver {
    private static let perfLog = OSLog(
        subsystem: "com.michaelshu.haskelllearning.perf",
        category: "w24"
    )

    static func run(store: AppStateStore, repository: CurriculumRepository) async {
        let suiteStart = CACurrentMediaTime()
        log("START --w24-perf-benchmark on \(UIDevice.current.model) iPadOS \(UIDevice.current.systemVersion)")

        await repository.loadCoreDatasetsIfNeeded()
        await repository.ensureCoreSecondaryLoaded()

        store.isAppearancePopoverPresented = false
        store.isFocusReadingMode = false
        store.readerAppearance = .light
        store.readerFontScale = .standard
        store.activeMode = .reader
        store.activeChapterId = 14

        // Wait for initial UI layout, Ch.14 tail expansion & code-surface pre-rasterization to settle.
        try? await Task.sleep(nanoseconds: 2_000_000_000)

        var phaseReports: [W24PhaseReport] = []
        var allSamples: [Double] = []

        // Phase 1: Ch.14 Zippers full top-to-bottom 120Hz scroll sweep at 1500 pt/s
        let p1 = await runCh14ZippersScrollPhase(store: store)
        phaseReports.append(p1.report)
        allSamples.append(contentsOf: p1.samples)

        // Phase 2: Reduction Principle + 图形块 / 混合 / 纯代码 crash & hang stress
        let p2 = await runReductionStressPhase(store: store)
        phaseReports.append(p2.report)
        allSamples.append(contentsOf: p2.samples)

        // Phase 3: Typeclass Graph 120Hz Pan & Zoom sweep
        let p3 = await runTypeclassPanZoomPhase(store: store)
        phaseReports.append(p3.report)
        allSamples.append(contentsOf: p3.samples)

        // Phase 4: Typed Holes Auto-Follow Unification Derivation
        let p4 = await runTypedHolesAutoFollowPhase()
        phaseReports.append(p4.report)
        allSamples.append(contentsOf: p4.samples)

        // Restore clean resting state
        store.isAppearancePopoverPresented = false
        store.readerAppearance = .light
        store.readerFontScale = .standard
        store.activeMode = .reader
        store.activeChapterId = 14

        let totalMs = (CACurrentMediaTime() - suiteStart) * 1000.0
        let overall = summarizeSamples(allSamples)
        let maxHz = activeKeyWindow()?.screen.maximumFramesPerSecond ?? 120
        let overallStatus = phaseReports.allSatisfy({ $0.status == "PASS" }) ? "PASS" : "FAIL"

        let report = W24PerfBenchmarkReport(
            timestampISO8601: ISO8601DateFormatter().string(from: Date()),
            deviceModel: hardwareModelIdentifier(),
            systemVersion: UIDevice.current.systemVersion,
            maxRefreshHz: maxHz,
            overallStatus: overallStatus,
            totalDurationMs: round2(totalMs),
            overallFrames: allSamples.count,
            overallP95FrameMs: round2(overall.p95),
            overallP99FrameMs: round2(overall.p99),
            overallMaxFrameMs: round2(overall.max),
            overallHitchesOver10ms: overall.over10,
            overallHitchesOver16_7ms: overall.over16_7,
            phases: phaseReports
        )

        writeReportJSON(report)
    }

    // MARK: - Phase 1: Ch.14 Zippers 120Hz Scroll Sweep

    private static func runCh14ZippersScrollPhase(
        store: AppStateStore
    ) async -> (report: W24PhaseReport, samples: [Double]) {
        if store.activeMode != .reader {
            store.activeMode = .reader
        }
        if store.activeChapterId != 14 {
            store.activeChapterId = 14
        }
        try? await Task.sleep(nanoseconds: 600_000_000)

        let scrollView = findPrimaryDetailScrollView()
        let minOffsetY: CGFloat = scrollView.map { -$0.adjustedContentInset.top } ?? 0
        if let scrollView {
            scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: minOffsetY), animated: false)
        }
        try? await Task.sleep(nanoseconds: 150_000_000)

        let sampler = W23DisplayLinkSampler()
        var currentY = minOffsetY
        var reachedBottom = false
        let speedPtPerSec: CGFloat = 1500
        let startTime = CACurrentMediaTime()

        store.isReaderActivelyScrolling = true
        sampler.start { _, dt in
            guard let sv = scrollView else { return }
            let dynamicMaxY = max(minOffsetY, sv.contentSize.height - sv.bounds.height + sv.adjustedContentInset.bottom)
            guard dynamicMaxY > minOffsetY + 20 else { return }
            let clampedDt = min(dt, 0.05)
            currentY += speedPtPerSec * CGFloat(clampedDt)
            if currentY >= dynamicMaxY {
                currentY = dynamicMaxY
                reachedBottom = true
            }
            sv.contentOffset = CGPoint(x: sv.contentOffset.x, y: currentY)
        }

        // Sweep until reaching the bottom of Ch.14 Zippers (hard cap 12s)
        let deadline = startTime + 12.0
        while !reachedBottom && CACurrentMediaTime() < deadline {
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        // Hold 120ms at bottom to record final settle frames cleanly
        try? await Task.sleep(nanoseconds: 120_000_000)

        let samples = sampler.stop()
        store.isReaderActivelyScrolling = false
        let durationMs = (CACurrentMediaTime() - startTime) * 1000.0

        let finalMaxY: CGFloat = scrollView.map {
            max(minOffsetY, $0.contentSize.height - $0.bounds.height + $0.adjustedContentInset.bottom)
        } ?? 0
        let status = (scrollView != nil && !samples.isEmpty) ? "PASS" : "FAIL"
        let notes = scrollView == nil
            ? "detail UIScrollView not found"
            : "ch14 contentHeight=\(Int(scrollView?.contentSize.height ?? 0))pt scrollable=\(Int(finalMaxY - minOffsetY))pt reachedBottom=\(reachedBottom)"

        let report = makePhaseReport(
            phase: "1_reader_ch14_zippers_scroll",
            status: status,
            durationMs: durationMs,
            samples: samples,
            notes: notes
        )
        logPhase(report)
        return (report, samples)
    }

    // MARK: - Phase 2: Reduction Principle + 图形块 / 混合 / 纯代码 Stress

    private static func runReductionStressPhase(
        store: AppStateStore
    ) async -> (report: W24PhaseReport, samples: [Double]) {
        store.activeMode = .reduction
        store.reductionSubmode = .equational
        try? await Task.sleep(nanoseconds: 900_000_000)

        let sampler = W23DisplayLinkSampler()
        let startTime = CACurrentMediaTime()
        sampler.start()

        let result = await postAndWaitForNotification(
            post: Notification.Name("w24.reduction.runStress"),
            waitFor: Notification.Name("w24.reduction.stressDone"),
            timeoutSeconds: 15.0
        )

        let samples = sampler.stop()
        let durationMs = (CACurrentMediaTime() - startTime) * 1000.0

        let payload: W24ReductionPayload
        let phaseStatus: String
        let notes: String
        if let userInfo = result.userInfo, !result.timedOut {
            let statusStr = (userInfo["status"] as? String) ?? "PASS"
            let scenarios = intValue(userInfo["scenariosTested"])
            let principleToggles = intValue(userInfo["principleToggles"])
            let fadingSwitches = intValue(userInfo["fadingSwitches"])
            payload = W24ReductionPayload(
                status: statusStr,
                scenariosTested: scenarios,
                principleToggles: principleToggles,
                fadingSwitches: fadingSwitches,
                timedOut: false
            )
            phaseStatus = statusStr == "PASS" ? "PASS" : "FAIL"
            notes = "scenarios=\(scenarios) principleToggles=\(principleToggles) fadingSwitches=\(fadingSwitches)"
        } else {
            payload = W24ReductionPayload(
                status: "FAIL",
                scenariosTested: 0,
                principleToggles: 0,
                fadingSwitches: 0,
                timedOut: true
            )
            phaseStatus = "FAIL"
            notes = "TIMEOUT waiting 15s for w24.reduction.stressDone"
        }

        let report = makePhaseReport(
            phase: "2_reduction_principle_fading_stress",
            status: phaseStatus,
            durationMs: durationMs,
            samples: samples,
            notes: notes,
            reduction: payload
        )
        logPhase(report)
        return (report, samples)
    }

    // MARK: - Phase 3: Typeclass Graph 120Hz Pan & Zoom Sweep

    private static func runTypeclassPanZoomPhase(
        store: AppStateStore
    ) async -> (report: W24PhaseReport, samples: [Double]) {
        store.activeMode = .typeclass
        store.typeclassSubmode = .graph
        try? await Task.sleep(nanoseconds: 900_000_000)

        let sampler = W23DisplayLinkSampler()
        let startTime = CACurrentMediaTime()
        sampler.start()

        let result = await postAndWaitForNotification(
            post: Notification.Name("w24.typeclass.runPanZoomSweep"),
            waitFor: Notification.Name("w24.typeclass.panZoomDone"),
            timeoutSeconds: 12.0
        )

        let samples = sampler.stop()
        let durationMs = (CACurrentMediaTime() - startTime) * 1000.0

        let statusStr: String
        let notes: String
        if !result.timedOut {
            let reported = (result.userInfo?["status"] as? String) ?? "PASS"
            statusStr = reported == "PASS" ? "PASS" : "FAIL"
            notes = "typeclass GPU pan+zoom sweep completed"
        } else {
            statusStr = "FAIL"
            notes = "TIMEOUT waiting 12s for w24.typeclass.panZoomDone"
        }

        let report = makePhaseReport(
            phase: "3_typeclass_graph_pan_zoom",
            status: statusStr,
            durationMs: durationMs,
            samples: samples,
            notes: notes
        )
        logPhase(report)
        return (report, samples)
    }

    // MARK: - Phase 4: Typed Holes Auto-Follow Unification Derivation

    private static func runTypedHolesAutoFollowPhase() async -> (report: W24PhaseReport, samples: [Double]) {
        try? await Task.sleep(nanoseconds: 250_000_000)

        let sampler = W23DisplayLinkSampler()
        let startTime = CACurrentMediaTime()
        sampler.start()

        let result = await postAndWaitForNotification(
            post: Notification.Name("w24.typedholes.runAutoFollow"),
            waitFor: Notification.Name("w24.typedholes.autoFollowDone"),
            timeoutSeconds: 12.0
        )

        let samples = sampler.stop()
        let durationMs = (CACurrentMediaTime() - startTime) * 1000.0

        let payload: W24TypedHolesPayload
        let phaseStatus: String
        let notes: String
        if let userInfo = result.userInfo, !result.timedOut {
            let steps = intValue(userInfo["stepsAdvanced"])
            let y0 = round2(doubleValue(userInfo["initialOffsetY"]))
            let y1 = round2(doubleValue(userInfo["finalOffsetY"]))
            let delta = round2(doubleValue(userInfo["offsetDeltaY"]))
            let autoScrolled = boolValue(userInfo["autoScrolled"])
            payload = W24TypedHolesPayload(
                stepsAdvanced: steps,
                initialOffsetY: y0,
                finalOffsetY: y1,
                offsetDeltaY: delta,
                autoScrolled: autoScrolled,
                timedOut: false
            )
            phaseStatus = autoScrolled ? "PASS" : "FAIL"
            notes = "steps=\(steps) y0=\(y0) y1=\(y1) deltaY=\(delta) autoScrolled=\(autoScrolled)"
        } else {
            payload = W24TypedHolesPayload(
                stepsAdvanced: 0,
                initialOffsetY: 0,
                finalOffsetY: 0,
                offsetDeltaY: 0,
                autoScrolled: false,
                timedOut: true
            )
            phaseStatus = "FAIL"
            notes = "TIMEOUT waiting 12s for w24.typedholes.autoFollowDone"
        }

        let report = makePhaseReport(
            phase: "4_typedholes_auto_follow",
            status: phaseStatus,
            durationMs: durationMs,
            samples: samples,
            notes: notes,
            typedHoles: payload
        )
        logPhase(report)
        return (report, samples)
    }

    // MARK: - Helpers

    private static func postAndWaitForNotification(
        post postName: Notification.Name,
        waitFor doneName: Notification.Name,
        timeoutSeconds: TimeInterval
    ) async -> (userInfo: [AnyHashable: Any]?, timedOut: Bool) {
        await withCheckedContinuation { continuation in
            var didFinish = false
            var observerToken: NSObjectProtocol?
            var timeoutTask: Task<Void, Never>?

            func finish(userInfo: [AnyHashable: Any]?, timedOut: Bool) {
                guard !didFinish else { return }
                didFinish = true
                if let token = observerToken {
                    NotificationCenter.default.removeObserver(token)
                    observerToken = nil
                }
                timeoutTask?.cancel()
                timeoutTask = nil
                continuation.resume(returning: (userInfo, timedOut))
            }

            observerToken = NotificationCenter.default.addObserver(
                forName: doneName,
                object: nil,
                queue: .main
            ) { notification in
                MainActor.assumeIsolated {
                    finish(userInfo: notification.userInfo, timedOut: false)
                }
            }

            timeoutTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: UInt64(timeoutSeconds * 1_000_000_000))
                guard !Task.isCancelled else { return }
                finish(userInfo: nil, timedOut: true)
            }

            NotificationCenter.default.post(name: postName, object: nil)
        }
    }

    private static func intValue(_ raw: Any?) -> Int {
        if let v = raw as? Int { return v }
        if let n = raw as? NSNumber { return n.intValue }
        return 0
    }

    private static func doubleValue(_ raw: Any?) -> Double {
        if let v = raw as? Double { return v }
        if let v = raw as? CGFloat { return Double(v) }
        if let n = raw as? NSNumber { return n.doubleValue }
        return 0
    }

    private static func boolValue(_ raw: Any?) -> Bool {
        if let v = raw as? Bool { return v }
        if let n = raw as? NSNumber { return n.boolValue }
        return false
    }

    private static func activeKeyWindow() -> UIWindow? {
        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive || $0.activationState == .foregroundInactive }
            .flatMap(\.windows)
            .filter { !$0.isHidden && $0.alpha > 0 }
        return windows.first(where: \.isKeyWindow) ?? windows.first
    }

    private static func findPrimaryDetailScrollView() -> UIScrollView? {
        guard let root = activeKeyWindow() else { return nil }
        var candidates: [UIScrollView] = []
        var stack: [UIView] = [root]
        while let view = stack.popLast() {
            if view.isHidden || view.alpha < 0.05 { continue }
            if let sv = view as? UIScrollView,
               sv.bounds.width >= 420,
               sv.bounds.height >= 300,
               sv.contentSize.height > sv.bounds.height + 60 {
                candidates.append(sv)
            }
            if !view.subviews.isEmpty {
                stack.append(contentsOf: view.subviews)
            }
        }
        return candidates.max { lhs, rhs in
            (lhs.bounds.width * lhs.bounds.height) < (rhs.bounds.width * rhs.bounds.height)
        }
    }

    private static func summarizeSamples(
        _ samples: [Double]
    ) -> (mean: Double, p95: Double, p99: Double, max: Double, over10: Int, over16_7: Int) {
        guard !samples.isEmpty else {
            return (0, 0, 0, 0, 0, 0)
        }
        let sorted = samples.sorted()
        let count = sorted.count
        let sum = sorted.reduce(0.0, +)
        let mean = sum / Double(count)
        let p95 = sorted[min(count - 1, Int(Double(count - 1) * 0.95))]
        let p99 = sorted[min(count - 1, Int(Double(count - 1) * 0.99))]
        let maxVal = sorted[count - 1]
        let over10 = sorted.filter { $0 > 10.0 }.count
        let over16_7 = sorted.filter { $0 > 16.7 }.count
        return (mean, p95, p99, maxVal, over10, over16_7)
    }

    private static func makePhaseReport(
        phase: String,
        status: String,
        durationMs: Double,
        samples: [Double],
        notes: String?,
        reduction: W24ReductionPayload? = nil,
        typedHoles: W24TypedHolesPayload? = nil
    ) -> W24PhaseReport {
        let s = summarizeSamples(samples)
        return W24PhaseReport(
            phase: phase,
            status: status,
            frameCount: samples.count,
            durationMs: round2(durationMs),
            meanFrameMs: round2(s.mean),
            p95FrameMs: round2(s.p95),
            p99FrameMs: round2(s.p99),
            maxFrameMs: round2(s.max),
            hitchesOver10ms: s.over10,
            hitchesOver16_7ms: s.over16_7,
            notes: notes,
            reduction: reduction,
            typedHoles: typedHoles
        )
    }

    private static func writeReportJSON(_ report: W24PerfBenchmarkReport) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(report) else {
            log("ERROR failed to encode W24PerfBenchmarkReport")
            return
        }

        let tmpURL = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("w24_perf_report.json")
        try? data.write(to: tmpURL, options: .atomic)

        if let docsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            let docsReportURL = docsURL.appendingPathComponent("w24_perf_report.json")
            try? data.write(to: docsReportURL, options: .atomic)
        }

        let compactEncoder = JSONEncoder()
        compactEncoder.outputFormatting = [.sortedKeys]
        let compactString = (try? compactEncoder.encode(report)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
        log("DONE report=\(tmpURL.path) json=\(compactString)")
    }

    private static func hardwareModelIdentifier() -> String {
        var systemInfo = utsname()
        uname(&systemInfo)
        let mirror = Mirror(reflecting: systemInfo.machine)
        return mirror.children.reduce(into: "") { acc, elem in
            guard let value = elem.value as? Int8, value != 0 else { return }
            acc.append(String(UnicodeScalar(UInt8(value))))
        }
    }

    private static func round2(_ value: Double) -> Double {
        (value * 100.0).rounded() / 100.0
    }

    private static func logPhase(_ report: W24PhaseReport) {
        log(
            "PHASE \(report.phase) [\(report.status)] frames=\(report.frameCount) mean=\(report.meanFrameMs)ms " +
            "p95=\(report.p95FrameMs)ms p99=\(report.p99FrameMs)ms max=\(report.maxFrameMs)ms " +
            ">10ms=\(report.hitchesOver10ms) >16.7ms=\(report.hitchesOver16_7ms) (\(report.notes ?? ""))"
        )
    }

    private static func log(_ message: String) {
        os_log("[W24-PERF] %{public}@", log: perfLog, type: .info, message)
    }
}
#endif
