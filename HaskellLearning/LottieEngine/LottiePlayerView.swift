import SwiftUI

// MARK: - Playback Mode

public enum LottieLoopMode: String, CaseIterable, Sendable {
    case loop
    case playOnce
    case pingPong
}

// MARK: - Lightweight Native SwiftUI Lottie Player View

/// Zero-dependency native SwiftUI Lottie player backed by `Canvas`.
/// Performance guarantees for iPadOS:
/// - Mounts ZERO `TimelineView` when static/paused (0 idle CPU/GPU wakeups).
/// - Automatically pauses & tears down `TimelineView` immediately when invisible (`.onDisappear`),
///   off-tab (`WorkspaceActiveModeGuard` via `owningWorkspaceMode`), or app backgrounded (`scenePhase != .active`).
/// - Defaults to 30fps for complex diagram plates and supports 60fps (`targetFPS: 60`) for crisp lightweight loaders.
/// - Skips per-frame `.onChange` state syncing completely when looping with no external progress binding.
/// - Never auto-spins `lambda_masthead_pulse` unless explicitly scrubbed.
public struct LottieAnimationView: View {
    public let name: String
    public let loopMode: LottieLoopMode
    public let speed: Double
    public let isPlaying: Bool
    public let isDarkThemeOverride: Bool?
    public let isHighContrastOverride: Bool?
    public let targetFPS: Double
    public let tokenOverrides: [StudioLottieTokenRole: Color]?
    private let externalProgress: Binding<Double>?

    @Environment(\.editorialPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.owningWorkspaceMode) private var owningWorkspaceMode

    @State private var animationData: LottieAnimationData?
    @State private var loadedName: String = ""
    @State private var anchorDate: Date = Date()
    @State private var anchorProgress: Double = 0.0
    @State private var isVisible: Bool = false
    @State private var isOwningModeActive: Bool = true
    @State private var isUserControlledProgress: Bool = false
    @State private var lastSyncedProgress: Double = -1.0

    public init(
        name: String,
        loopMode: LottieLoopMode = .loop,
        speed: Double = 1.0,
        isPlaying: Bool = false,
        isDarkTheme: Bool? = nil,
        targetFPS: Double = 30.0,
        progress: Binding<Double>? = nil,
        isHighContrast: Bool? = nil,
        tokenOverrides: [StudioLottieTokenRole: Color]? = nil
    ) {
        self.name = name
        self.loopMode = loopMode
        self.speed = speed
        self.isPlaying = isPlaying
        self.isDarkThemeOverride = isDarkTheme
        self.isHighContrastOverride = isHighContrast
        self.targetFPS = max(15.0, min(60.0, targetFPS))
        self.tokenOverrides = tokenOverrides
        self.externalProgress = progress
        if let cached = LottieCache.shared.cachedAnimation(named: name) {
            _animationData = State(initialValue: cached)
            _loadedName = State(initialValue: name)
        }
    }

    private var resolvedDarkTheme: Bool {
        isDarkThemeOverride ?? (palette.isAdaptive ? (colorScheme == .dark) : palette.isDark)
    }

    private var resolvedHighContrast: Bool {
        isHighContrastOverride ?? palette.isHighContrast
    }

    private var isStaticBrandAsset: Bool {
        name == "lambda_masthead_pulse"
    }

    private var needsTimelineSync: Bool {
        externalProgress != nil || loopMode == .playOnce
    }

    private var effectivePlaying: Bool {
        if reduceMotion || isStaticBrandAsset || !isVisible || !isOwningModeActive || scenePhase != .active {
            return false
        }
        guard isPlaying, let data = animationData, data.duration > 0 else {
            return false
        }
        if loopMode == .playOnce && anchorProgress >= 1.0 {
            return false
        }
        return true
    }

    public var body: some View {
        Group {
            if let data = animationData {
                if effectivePlaying {
                    let frameInterval = 1.0 / targetFPS
                    if needsTimelineSync {
                        TimelineView(.animation(minimumInterval: frameInterval, paused: false)) { timeline in
                            let currentProgress = resolvedProgress(at: timeline.date, data: data)
                            let currentFrame = data.inPoint + currentProgress * data.totalFrames

                            Canvas(opaque: false, colorMode: .nonLinear, rendersAsynchronously: true) { context, size in
                                LottieEvaluator.render(
                                    animation: data,
                                    at: currentFrame,
                                    in: &context,
                                    size: size,
                                    isDarkTheme: resolvedDarkTheme,
                                    isHighContrast: resolvedHighContrast,
                                    tokenOverrides: tokenOverrides
                                )
                            }
                            .onChange(of: timeline.date) { _, newDate in
                                guard effectivePlaying else { return }
                                let updated = resolvedProgress(at: newDate, data: data)
                                if let binding = externalProgress,
                                   abs(updated - lastSyncedProgress) >= 0.025 || (loopMode == .playOnce && updated >= 1.0) {
                                    lastSyncedProgress = updated
                                    binding.wrappedValue = updated
                                }
                                if loopMode == .playOnce && updated >= 1.0 {
                                    anchorProgress = 1.0
                                    anchorDate = newDate
                                }
                            }
                        }
                    } else {
                        // Zero-overhead looping fast path: pure Canvas rendering with ZERO per-frame state sync
                        TimelineView(.animation(minimumInterval: frameInterval, paused: false)) { timeline in
                            let currentProgress = resolvedProgress(at: timeline.date, data: data)
                            let currentFrame = data.inPoint + currentProgress * data.totalFrames

                            Canvas(opaque: false, colorMode: .nonLinear, rendersAsynchronously: true) { context, size in
                                LottieEvaluator.render(
                                    animation: data,
                                    at: currentFrame,
                                    in: &context,
                                    size: size,
                                    isDarkTheme: resolvedDarkTheme,
                                    isHighContrast: resolvedHighContrast,
                                    tokenOverrides: tokenOverrides
                                )
                            }
                        }
                    }
                } else {
                    let staticProgress = resolvedStaticProgress()
                    let staticFrame = data.inPoint + staticProgress * data.totalFrames

                    Canvas(opaque: false, colorMode: .nonLinear, rendersAsynchronously: false) { context, size in
                        LottieEvaluator.render(
                            animation: data,
                            at: staticFrame,
                            in: &context,
                            size: size,
                            isDarkTheme: resolvedDarkTheme,
                            isHighContrast: resolvedHighContrast,
                            tokenOverrides: tokenOverrides
                        )
                    }
                }
            } else {
                Color.clear
            }
        }
        .background {
            if isPlaying && owningWorkspaceMode != nil {
                if isOwningModeActive {
                    WorkspaceActiveModeGuard(owningMode: owningWorkspaceMode) {
                        if let data = animationData, effectivePlaying {
                            anchorProgress = resolvedProgress(at: Date(), data: data)
                            anchorDate = Date()
                        }
                        isOwningModeActive = false
                    }
                } else {
                    LottieWorkspaceResumeGuard(owningMode: owningWorkspaceMode) {
                        anchorDate = Date()
                        isOwningModeActive = true
                    }
                }
            }
        }
        .onAppear {
            isVisible = true
            anchorDate = Date()
            if let ext = externalProgress?.wrappedValue {
                anchorProgress = min(max(ext, 0.0), 1.0)
            } else if !isPlaying || isStaticBrandAsset || reduceMotion {
                anchorProgress = Self.representativeStaticProgress(for: name, loopMode: loopMode)
            }
        }
        .onDisappear {
            if let data = animationData, effectivePlaying {
                anchorProgress = resolvedProgress(at: Date(), data: data)
            }
            isVisible = false
        }
        .onChange(of: scenePhase) { oldPhase, newPhase in
            guard let data = animationData else { return }
            let now = Date()
            if oldPhase == .active && newPhase != .active {
                if isPlaying && isVisible && isOwningModeActive && !reduceMotion && !isStaticBrandAsset {
                    anchorProgress = resolvedProgress(at: now, data: data)
                }
                anchorDate = now
            } else if oldPhase != .active && newPhase == .active {
                anchorDate = now
            }
        }
        .task(id: name) {
            if loadedName == name, animationData != nil {
                return
            }
            if let cached = LottieCache.shared.cachedAnimation(named: name) {
                animationData = cached
            } else {
                animationData = await LottieCache.shared.animationAsync(named: name)
            }
            loadedName = name
            anchorDate = Date()
            lastSyncedProgress = -1.0
            if let ext = externalProgress?.wrappedValue {
                anchorProgress = min(max(ext, 0.0), 1.0)
            } else {
                anchorProgress = (!isPlaying || isStaticBrandAsset || reduceMotion)
                    ? Self.representativeStaticProgress(for: name, loopMode: loopMode)
                    : 0.0
            }
        }
        .onChange(of: isPlaying) { oldVal, newVal in
            if !newVal {
                isOwningModeActive = true
            }
            guard let data = animationData else { return }
            let now = Date()
            if oldVal && !newVal {
                anchorProgress = resolvedProgress(at: now, data: data)
                anchorDate = now
                lastSyncedProgress = anchorProgress
                externalProgress?.wrappedValue = anchorProgress
            } else if !oldVal && newVal {
                if let ext = externalProgress?.wrappedValue {
                    anchorProgress = ext
                }
                if loopMode == .playOnce && anchorProgress >= 0.995 {
                    anchorProgress = 0.0
                    externalProgress?.wrappedValue = 0.0
                }
                anchorDate = now
                lastSyncedProgress = anchorProgress
            }
        }
        .onChange(of: speed) { _, _ in
            guard let data = animationData else { return }
            let now = Date()
            if effectivePlaying {
                anchorProgress = resolvedProgress(at: now, data: data)
                anchorDate = now
            }
        }
        .onChange(of: externalProgress?.wrappedValue ?? -1.0) { _, newVal in
            guard newVal >= 0.0, !effectivePlaying else { return }
            anchorProgress = min(max(newVal, 0.0), 1.0)
            anchorDate = Date()
            isUserControlledProgress = true
        }
    }

    private func resolvedStaticProgress() -> Double {
        if reduceMotion || isStaticBrandAsset {
            if let ext = externalProgress?.wrappedValue, isUserControlledProgress {
                return min(max(ext, 0.0), 1.0)
            }
            return Self.representativeStaticProgress(for: name, loopMode: loopMode)
        }
        if let ext = externalProgress?.wrappedValue {
            return min(max(ext, 0.0), 1.0)
        }
        return min(max(anchorProgress, 0.0), 1.0)
    }

    private func resolvedProgress(at date: Date, data: LottieAnimationData) -> Double {
        let elapsed = max(0.0, date.timeIntervalSince(anchorDate))
        let deltaCycles = (elapsed * max(0.05, speed)) / max(0.05, data.duration)
        let raw = anchorProgress + deltaCycles

        switch loopMode {
        case .loop:
            let wrapped = raw.truncatingRemainder(dividingBy: 1.0)
            return wrapped < 0.0 ? wrapped + 1.0 : wrapped

        case .playOnce:
            return min(1.0, max(0.0, raw))

        case .pingPong:
            let cycle = raw.truncatingRemainder(dividingBy: 2.0)
            let norm = cycle < 0.0 ? cycle + 2.0 : cycle
            return norm <= 1.0 ? norm : (2.0 - norm)
        }
    }

    /// Selects a crisp, pedagogically meaningful keyframe for static display.
    public static func representativeStaticProgress(for name: String, loopMode: LottieLoopMode = .loop) -> Double {
        if loopMode == .playOnce || name.contains("seal") {
            return 1.0
        }
        switch name {
        case "verification_check_flourish",
             "normal_form_seal_flourish",
             "empty_state_editorial_glyph",
             "chapter_complete_seal":
            return 1.0
        case "lambda_masthead_pulse":
            return 0.36
        case "chapter_loading_lambda":
            return 0.52
        case "fold_reduction_flow":
            return 0.68
        case "functor_applicative_monad":
            return 0.56
        case "lazy_thunk_sharing":
            return 0.64
        case "zipper_tree_focus":
            return 0.52
        case "typeclass_constellation":
            return 0.60
        default:
            return 0.50
        }
    }
}

// MARK: - Isolated Active-Tab Resume Leaf (Mounted Only While Paused Off-Tab)

private struct LottieWorkspaceResumeGuard: View {
    @Environment(AppStateStore.self) private var store: AppStateStore?
    let owningMode: AppMode?
    let onBecameActive: () -> Void

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                fireIfActive(currentMode: store?.activeMode)
            }
            .onChange(of: store?.activeMode) { _, newMode in
                fireIfActive(currentMode: newMode)
            }
    }

    private func fireIfActive(currentMode: AppMode?) {
        guard let owningMode, let currentMode, currentMode == owningMode else { return }
        onBecameActive()
    }
}

// MARK: - Bespoke Editorial Lottie Loading Component (Zero Spinning Rings)

/// Minimal Swiss-Japanese calligraphic `λ` stroke-draw loading view powered by `chapter_loading_lambda.json`.
/// - Runs at butter-smooth 60fps via `LottieAnimationView` with zero per-frame state sync.
/// - Immediately stops its `TimelineView` on `.onDisappear`, inactive tab (`owningWorkspaceMode`), or `scenePhase != .active` (0 background wakeups).
/// - Automatically renders a calm static calligraphic keyframe when `accessibilityReduceMotion` is enabled.
/// - Adapts cleanly between `柔白` (Light) and `墨夜` (Dark) palettes with zero spinning rings.
public struct EditorialLottieLoadingView: View {
    public let chapterNumber: String?
    public let title: String
    public let subtitle: String?
    public let glyphSize: CGFloat

    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        chapterNumber: String? = nil,
        title: String? = nil,
        subtitle: String? = nil,
        glyphSize: CGFloat = 92
    ) {
        self.chapterNumber = chapterNumber
        if let title {
            self.title = title
        } else if let chapterNumber {
            self.title = "正在排版第 \(chapterNumber) 章…"
        } else {
            self.title = "正在排版精读专著…"
        }
        self.subtitle = subtitle
        self.glyphSize = glyphSize
    }

    public var body: some View {
        VStack(spacing: 14) {
            LottieAnimationView(
                name: "chapter_loading_lambda",
                loopMode: .loop,
                speed: 1.0,
                isPlaying: !reduceMotion,
                targetFPS: 60.0
            )
            .frame(width: glyphSize, height: glyphSize)
            .accessibilityHidden(true)

            VStack(spacing: 5) {
                Text(title)
                    .font(EditorialFonts.scaled(14, weight: .medium, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)

                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(EditorialFonts.scaledCaption(fontScale))
                        .foregroundStyle(palette.mutedInk)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 320)
                }
            }
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(subtitle.map { "\(title)，\($0)" } ?? title)
    }
}

// MARK: - v2 Studio Micro-Feedback, Seal & Empty-State Lottie Wrappers (0% Idle CPU)

/// One-shot 60fps verification checkmark flourish (`verification_check_flourish.json`).
/// Plays once to completion (`0.43s`) and tears down its `TimelineView` immediately (0% idle CPU),
/// holding the crisp completed frame (`1.0`) when `accessibilityReduceMotion` is enabled.
public struct StudioVerificationLottieBadge: View {
    public let size: CGFloat
    public let isPlaying: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(size: CGFloat = 28, isPlaying: Bool = true) {
        self.size = size
        self.isPlaying = isPlaying
    }

    public var body: some View {
        LottieAnimationView(
            name: "verification_check_flourish",
            loopMode: .playOnce,
            speed: 1.0,
            isPlaying: isPlaying && !reduceMotion,
            targetFPS: 60.0
        )
        .frame(width: size, height: size)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// One-shot 60fps normal-form (`NF`) stamp seal (`normal_form_seal_flourish.json`).
/// Plays once (`0.45s`) and freezes on the crisp Jade/Ink `λ` seal with 0% idle CPU.
public struct StudioNormalFormSealLottie: View {
    public let size: CGFloat
    public let isPlaying: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(size: CGFloat = 28, isPlaying: Bool = true) {
        self.size = size
        self.isPlaying = isPlaying
    }

    public var body: some View {
        LottieAnimationView(
            name: "normal_form_seal_flourish",
            loopMode: .playOnce,
            speed: 1.0,
            isPlaying: isPlaying && !reduceMotion,
            targetFPS: 60.0
        )
        .frame(width: size, height: size)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// One-shot 60fps chapter completion seal wrapping the frozen baseline `chapter_complete_seal.json`.
/// Plays once (`1.50s`) and freezes cleanly at frame `1.0` with 0% idle CPU.
public struct StudioChapterCompleteSealLottie: View {
    public let size: CGFloat
    public let isPlaying: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(size: CGFloat = 44, isPlaying: Bool = true) {
        self.size = size
        self.isPlaying = isPlaying
    }

    public var body: some View {
        LottieAnimationView(
            name: "chapter_complete_seal",
            loopMode: .playOnce,
            speed: 1.0,
            isPlaying: isPlaying && !reduceMotion,
            targetFPS: 60.0
        )
        .frame(width: size, height: size)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// One-shot 60fps Swiss monograph empty-state emblem (`empty_state_editorial_glyph.json`).
/// Draws an open folio outline with calligraphic `λ` once (`0.90s`) and settles statically with 0% idle CPU.
public struct StudioEmptyStateLottieView: View {
    public let size: CGFloat
    public let isPlaying: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(size: CGFloat = 68, isPlaying: Bool = true) {
        self.size = size
        self.isPlaying = isPlaying
    }

    public var body: some View {
        LottieAnimationView(
            name: "empty_state_editorial_glyph",
            loopMode: .playOnce,
            speed: 1.0,
            isPlaying: isPlaying && !reduceMotion,
            targetFPS: 60.0
        )
        .frame(width: size, height: size)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Unified Celebration Banner Overlay (0% Idle CPU)

/// Semantic celebration banner kind pairing a one-shot Lottie seal with Craft × Duolingo copy.
public enum StudioCelebrationKind: Equatable, Sendable {
    case verification
    case normalForm
    case chapterComplete

    public var autoDismissDuration: TimeInterval {
        switch self {
        case .verification, .normalForm:
            return 1.25
        case .chapterComplete:
            return 1.75
        }
    }
}

/// Non-blocking celebratory banner overlay that briefly mounts a one-shot `.playOnce` Lottie seal
/// (`StudioVerificationLottieBadge` / `StudioNormalFormSealLottie` / `StudioChapterCompleteSealLottie`),
/// respects `accessibilityReduceMotion`, and auto-dismisses & unmounts completely so idle CPU returns to `0.0%`.
public struct StudioCelebrationOverlayModifier: ViewModifier {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @Binding public var isPresented: Bool
    public let kind: StudioCelebrationKind
    public let title: String
    public let subtitle: String?

    @State private var isBannerMounted: Bool = false
    @State private var isBannerVisible: Bool = false
    @State private var celebrationNonce: Int = 0
    @State private var dismissTask: Task<Void, Never>? = nil

    public init(
        isPresented: Binding<Bool>,
        kind: StudioCelebrationKind,
        title: String,
        subtitle: String? = nil
    ) {
        self._isPresented = isPresented
        self.kind = kind
        self.title = title
        self.subtitle = subtitle
    }

    private var accentColor: Color {
        switch kind {
        case .verification:
            return palette.verified
        case .normalForm:
            return palette.jade
        case .chapterComplete:
            return DuolingoTactileIconKind.daily.foregroundAccent(isDark: palette.isDark)
        }
    }

    private var accentTintColor: Color {
        switch kind {
        case .verification:
            return palette.verifiedTint
        case .normalForm:
            return palette.jadeTint
        case .chapterComplete:
            return DuolingoTactileIconKind.daily.tintFill(isDark: palette.isDark)
        }
    }

    private var bevelColor: Color {
        switch kind {
        case .verification:
            return palette.verified.opacity(palette.isDark ? 0.42 : 0.28)
        case .normalForm:
            return palette.jade.opacity(palette.isDark ? 0.42 : 0.28)
        case .chapterComplete:
            return DuolingoTactileIconKind.daily.lipColor.opacity(palette.isDark ? 0.46 : 0.30)
        }
    }

    public func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if isBannerMounted {
                    celebrationPill
                        .padding(.top, horizontalSizeClass == .compact ? 12 : 16)
                        .padding(.horizontal, 16)
                        .opacity(isBannerVisible ? 1.0 : 0.0)
                        .offset(y: (isBannerVisible || reduceMotion) ? 0 : -14)
                        .scaleEffect((isBannerVisible || reduceMotion) ? 1.0 : 0.92)
                        .allowsHitTesting(false)
                }
            }
            .onAppear {
                if isPresented {
                    presentBanner()
                }
            }
            .onChange(of: isPresented) { _, newValue in
                if newValue {
                    presentBanner()
                } else {
                    dismissBanner(updateBinding: false)
                }
            }
            .onChange(of: kind) { _, _ in
                if isPresented {
                    presentBanner()
                }
            }
            .onChange(of: title) { _, _ in
                if isPresented {
                    presentBanner()
                }
            }
            .onDisappear {
                teardownImmediately()
            }
    }

    private var celebrationPill: some View {
        let badgeWellSize: CGFloat = kind == .chapterComplete ? 40 : 34
        let pillShape = Capsule(style: .continuous)

        return HStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(accentTintColor)
                    .overlay(
                        Circle()
                            .strokeBorder(
                                accentColor.opacity(palette.isDark ? 0.42 : 0.28),
                                lineWidth: 0.75
                            )
                    )

                celebrationSeal
                    .id(celebrationNonce)
            }
            .frame(width: badgeWellSize, height: badgeWellSize)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(EditorialFonts.scaled(14, weight: .bold, scale: fontScale))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)

                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(EditorialFonts.scaledCaption(fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.leading, 10)
        .padding(.trailing, 18)
        .padding(.vertical, 8)
        .background {
            ZStack {
                pillShape
                    .fill(bevelColor)
                    .offset(y: 2.5)

                pillShape
                    .fill(palette.elevatedSurface)
                    .overlay(alignment: .top) {
                        pillShape
                            .stroke(Color.white.opacity(palette.isDark ? 0.12 : 0.34), lineWidth: 1.25)
                            .mask(
                                VStack(spacing: 0) {
                                    Rectangle().frame(height: 10)
                                    Spacer(minLength: 0)
                                }
                            )
                            .allowsHitTesting(false)
                    }
                    .overlay(
                        pillShape
                            .strokeBorder(
                                accentColor.opacity(palette.isHighContrast ? 0.68 : 0.34),
                                lineWidth: palette.isHighContrast ? 1.15 : 0.8
                            )
                    )
                    .clipShape(pillShape)
            }
        }
        .padding(.bottom, 2.5)
        .shadow(
            color: Color.black.opacity(palette.isDark ? 0.36 : 0.10),
            radius: 10,
            x: 0,
            y: 4
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel(subtitle.map { "\(title)，\($0)" } ?? title)
        .accessibilityAddTraits(.isStaticText)
    }

    @ViewBuilder
    private var celebrationSeal: some View {
        switch kind {
        case .verification:
            StudioVerificationLottieBadge(size: 28, isPlaying: !reduceMotion)
        case .normalForm:
            StudioNormalFormSealLottie(size: 28, isPlaying: !reduceMotion)
        case .chapterComplete:
            StudioChapterCompleteSealLottie(size: 34, isPlaying: !reduceMotion)
        }
    }

    private func presentBanner() {
        dismissTask?.cancel()
        dismissTask = nil

        celebrationNonce &+= 1
        let holdDurationNs = UInt64((kind.autoDismissDuration * 1_000_000_000.0).rounded())

        if reduceMotion {
            // Instant static final-frame presentation with zero motion and zero TimelineView wakeups
            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) {
                isBannerMounted = true
                isBannerVisible = true
            }
            dismissTask = Task { @MainActor in
                do {
                    try await Task.sleep(nanoseconds: holdDurationNs)
                } catch {
                    return
                }
                guard !Task.isCancelled else { return }
                await finishDismissal(updateBinding: true)
            }
            return
        }

        // Mount in initial hidden state first so `EditorialMotion.hudPop` springs in cleanly on the next tick
        var mountTx = Transaction()
        mountTx.disablesAnimations = true
        withTransaction(mountTx) {
            isBannerMounted = true
            isBannerVisible = false
        }

        dismissTask = Task { @MainActor in
            await Task.yield()
            guard !Task.isCancelled, isBannerMounted else { return }

            EditorialMotion.perform(EditorialMotion.hudPop, reduceMotion: false) {
                isBannerVisible = true
            }

            do {
                try await Task.sleep(nanoseconds: holdDurationNs)
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            await finishDismissal(updateBinding: true)
        }
    }

    private func dismissBanner(updateBinding: Bool) {
        guard isBannerMounted || isBannerVisible else { return }
        dismissTask?.cancel()
        dismissTask = Task { @MainActor in
            await finishDismissal(updateBinding: updateBinding)
        }
    }

    @MainActor
    private func finishDismissal(updateBinding: Bool) async {
        EditorialMotion.perform(EditorialMotion.quick, reduceMotion: reduceMotion) {
            isBannerVisible = false
        }

        if !reduceMotion {
            do {
                try await Task.sleep(nanoseconds: 200_000_000)
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
        }

        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            isBannerMounted = false
            if updateBinding && isPresented {
                isPresented = false
            }
        }
        dismissTask = nil
    }

    private func teardownImmediately() {
        dismissTask?.cancel()
        dismissTask = nil
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            isBannerVisible = false
            isBannerMounted = false
        }
    }
}

public extension View {
    /// Briefly presents a non-blocking Craft × Duolingo celebratory banner pill backed by a
    /// one-shot `.playOnce` Lottie seal, automatically unmounting after `1.25s` / `1.75s` (0.0% idle CPU).
    func studioCelebrationOverlay(
        isPresented: Binding<Bool>,
        kind: StudioCelebrationKind,
        title: String,
        subtitle: String? = nil
    ) -> some View {
        modifier(
            StudioCelebrationOverlayModifier(
                isPresented: isPresented,
                kind: kind,
                title: title,
                subtitle: subtitle
            )
        )
    }
}

// MARK: - Native Lottie Engine Status

public enum LottieEngineBackend: Sendable {
    public static var isThirdPartyLottieLinked: Bool { false }
}
