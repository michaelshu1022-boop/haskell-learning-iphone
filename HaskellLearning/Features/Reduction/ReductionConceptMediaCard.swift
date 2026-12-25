import AVFoundation
import SwiftUI
import UIKit

// MARK: - Decomposed Concept Media Card (`ReductionConceptMediaCard`)

/// Shallow, decomposed, iPadOS-17-deadlock-free concept media card for Reduction Lab.
/// Every visual section is a separate opaque `View` boundary so `Body` static generic depth
/// stays <= 6 (eliminating iPadOS 17.7.8's 186-frame `AG::Subgraph::update` monolithic-`Body`
/// mount/unmount hang), with deterministic stage frames and zero `ViewThatFits`.
struct ReductionConceptMediaCard: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.legibilityWeight) private var legibilityWeight

    let item: AnimationManifestItem
    let mediaURL: URL?
    let containerWidth: CGFloat

    @State private var isLottiePlaying: Bool = false
    @State private var lottieProgress: Double = 0.56
    @State private var lottieSpeedIndex: Int = 1
    @State private var wasLottiePlayingBeforeScrub: Bool = false
    @State private var lottieMeta: LottieAnimationData?
    @State private var lottieJumpTask: Task<Void, Never>?

    @State private var videoPoster: UIImage?
    @State private var activePlayer: AVPlayer?
    @State private var videoEndTask: Task<Void, Never>?
    @State private var videoTimeObserver: Any?
    @State private var activeStoryBeatId: String?
    @State private var videoSessionToken: Int = 0

    private static let speedOptions: [Double] = [0.5, 0.65, 1.0]

    init(item: AnimationManifestItem, mediaURL: URL?, containerWidth: CGFloat) {
        self.item = item
        self.mediaURL = mediaURL
        self.containerWidth = containerWidth
        if item.isLottie {
            let loop: LottieLoopMode = item.resourceName.contains("seal") ? .playOnce : .loop
            _lottieProgress = State(initialValue: LottieAnimationView.representativeStaticProgress(
                for: item.resourceName,
                loopMode: loop
            ))
            if let cached = LottieCache.shared.cachedAnimation(named: item.resourceName) {
                _lottieMeta = State(initialValue: cached)
            }
        }
    }

    private var resolvedVideoURL: URL? {
        if let mediaURL { return mediaURL }
        guard item.isVideo else { return nil }
        return CurriculumRepository.resolveMediaURL(forResource: item.resourceName)
    }

    private var lottieLoopMode: LottieLoopMode {
        item.resourceName.contains("seal") ? .playOnce : .loop
    }

    private var lottieSpeed: Double {
        Self.speedOptions[lottieSpeedIndex % Self.speedOptions.count]
    }

    private var resolvedDarkTheme: Bool {
        palette.isAdaptive ? (colorScheme == .dark) : palette.isDark
    }

    private var stageWidth: CGFloat {
        let safeContainer = (containerWidth.isFinite && containerWidth > 0) ? containerWidth : 680
        return floor(min(max(safeContainer - 40, 220), 676))
    }

    private var lottieStageHeight: CGFloat {
        let ratio: CGFloat = {
            guard let meta = lottieMeta, meta.width > 0, meta.height > 0 else { return 16.0 / 9.0 }
            let r = CGFloat(meta.width / meta.height)
            return (r.isFinite && r > 0.25 && r < 4.0) ? r : (16.0 / 9.0)
        }()
        return max(124, floor(stageWidth / ratio))
    }

    private var videoStageHeight: CGFloat {
        max(124, floor(stageWidth * 9.0 / 16.0))
    }

    private var isActivelyPlaying: Bool {
        item.isVideo ? (activePlayer != nil) : isLottiePlaying
    }

    private var railAccent: Color {
        isActivelyPlaying ? palette.accent : palette.subtleCodeRail
    }

    private func activeLottieBeatIndex(in beats: [ConceptStoryBeat]) -> Int {
        guard !beats.isEmpty else { return 0 }
        let clamped = min(max(lottieProgress, 0.0), 1.0)
        var matched = 0
        for (idx, beat) in beats.enumerated() where clamped + 0.005 >= beat.startSeconds {
            matched = idx
        }
        return matched
    }

    var body: some View {
        if item.isMastheadOrChromeAsset {
            EmptyView()
        } else {
            VStack(alignment: .leading, spacing: 14) {
                ReductionConceptHeaderView(
                    item: item,
                    showStopVideoButton: item.isVideo && activePlayer != nil,
                    palette: palette,
                    fontScale: fontScale,
                    legibilityWeight: legibilityWeight,
                    onStopVideo: { teardownVideoPlayer() }
                )

                if item.isVideo {
                    ReductionManimVideoStageView(
                        item: item,
                        stageWidth: stageWidth,
                        stageHeight: videoStageHeight,
                        activePlayer: activePlayer,
                        videoPoster: videoPoster,
                        canPlay: resolvedVideoURL != nil,
                        palette: palette,
                        fontScale: fontScale,
                        onStartPlayback: { startVideoPlayback() }
                    )
                } else {
                    ReductionLottieCanvasStageView(
                        item: item,
                        loopMode: lottieLoopMode,
                        speed: lottieSpeed,
                        isPlaying: isLottiePlaying,
                        isDarkTheme: resolvedDarkTheme,
                        reduceMotion: reduceMotion,
                        stageWidth: stageWidth,
                        stageHeight: lottieStageHeight,
                        palette: palette,
                        fontScale: fontScale,
                        progress: $lottieProgress,
                        onTogglePlayback: { toggleLottiePlayback() }
                    )

                    if let beats = item.storyBeats, !beats.isEmpty {
                        ReductionLottieCaptionStripView(
                            beats: beats,
                            activeIndex: activeLottieBeatIndex(in: beats),
                            progress: lottieProgress,
                            isPlaying: isLottiePlaying,
                            stageWidth: stageWidth,
                            palette: palette,
                            fontScale: fontScale,
                            legibilityWeight: legibilityWeight
                        )
                    }

                    ReductionLottieControlsBarView(
                        isPlaying: isLottiePlaying,
                        reduceMotion: reduceMotion,
                        speedIndex: lottieSpeedIndex,
                        speedOptions: Self.speedOptions,
                        stageWidth: stageWidth,
                        palette: palette,
                        fontScale: fontScale,
                        progress: $lottieProgress,
                        onTogglePlayback: { toggleLottiePlayback() },
                        onStepFrame: { stepLottieFrame(delta: $0) },
                        onScrubEditingChanged: { handleScrubEditing($0) },
                        onSelectSpeedIndex: { selectLottieSpeed($0) }
                    )
                }

                if let takeaway = item.keyTakeaway, !takeaway.isEmpty {
                    ReductionConceptTakeawayView(
                        takeaway: takeaway,
                        isVideo: item.isVideo,
                        palette: palette,
                        fontScale: fontScale,
                        legibilityWeight: legibilityWeight
                    )
                }

                if let beats = item.storyBeats, !beats.isEmpty {
                    ReductionConceptStoryBeatsView(
                        beats: beats,
                        isVideo: item.isVideo,
                        isLottiePlaying: isLottiePlaying,
                        hasActiveVideoPlayer: activePlayer != nil,
                        activeVideoBeatId: activeStoryBeatId,
                        activeLottieIndex: activeLottieBeatIndex(in: beats),
                        canPlayVideo: resolvedVideoURL != nil,
                        palette: palette,
                        fontScale: fontScale,
                        legibilityWeight: legibilityWeight,
                        onSelectBeat: { beat in
                            if item.isVideo {
                                seekAndPlayVideo(to: beat.startSeconds)
                            } else {
                                jumpLottie(to: beat)
                            }
                        }
                    )
                } else if !item.description.isEmpty {
                    EditorialInlineText(
                        item.description,
                        font: EditorialFonts.scaledFootnote(fontScale),
                        color: palette.secondaryInk,
                        codePointSize: 12.5,
                        lineSpacing: 4,
                        showCodeBackground: false
                    )
                    .fixedSize(horizontal: false, vertical: true)
                }

                if !item.concepts.isEmpty {
                    ReductionConceptTagsStripView(
                        concepts: item.concepts,
                        palette: palette,
                        fontScale: fontScale
                    )
                }
            }
            .padding(18)
            .padding(.leading, 2.5)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .overlay(alignment: .leading) {
                Rectangle()
                    .fill(railAccent)
                    .frame(width: 2.5)
                    .accessibilityHidden(true)
            }
            .background(palette.folio)
            .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.25 : 0.5)
            )
            .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
            .task(id: item.id) {
                lottieJumpTask?.cancel()
                lottieJumpTask = nil
                if isLottiePlaying {
                    isLottiePlaying = false
                }
                if activePlayer != nil {
                    teardownVideoPlayer()
                }

                if item.isLottie {
                    if lottieMeta == nil {
                        if let cached = LottieCache.shared.cachedAnimation(named: item.resourceName) {
                            lottieMeta = cached
                        } else {
                            lottieMeta = await LottieCache.shared.animationAsync(named: item.resourceName)
                        }
                    }
                    let targetProgress = LottieAnimationView.representativeStaticProgress(
                        for: item.resourceName,
                        loopMode: lottieLoopMode
                    )
                    if abs(lottieProgress - targetProgress) > 1e-4 {
                        lottieProgress = targetProgress
                    }
                } else if item.isVideo, videoPoster == nil, let url = resolvedVideoURL {
                    if let cached = ReductionVideoPosterCache.cachedPoster(for: url) {
                        videoPoster = cached
                    } else {
                        videoPoster = await ReductionVideoPosterCache.generatePoster(for: url)
                    }
                }
            }
            .background {
                if activePlayer != nil || isLottiePlaying {
                    WorkspaceActiveModeGuard(owningMode: .reduction) {
                        pauseAndReleaseActivePlayback()
                    }
                }
            }
            .onDisappear {
                pauseAndReleaseActivePlayback()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active {
                    pauseAndReleaseActivePlayback()
                }
            }
            .accessibilityElement(children: .contain)
        }
    }

    private func handleScrubEditing(_ editing: Bool) {
        if editing {
            lottieJumpTask?.cancel()
            lottieJumpTask = nil
            wasLottiePlayingBeforeScrub = isLottiePlaying
            isLottiePlaying = false
        } else if wasLottiePlayingBeforeScrub && !reduceMotion {
            isLottiePlaying = true
        }
    }

    private func selectLottieSpeed(_ index: Int) {
        let clamped = index % Self.speedOptions.count
        guard lottieSpeedIndex != clamped else { return }
        StudioHaptics.selection()
        lottieSpeedIndex = clamped
    }

    private func pauseAndReleaseActivePlayback() {
        lottieJumpTask?.cancel()
        lottieJumpTask = nil
        isLottiePlaying = false
        teardownVideoPlayer()
    }

    private func toggleLottiePlayback() {
        guard !reduceMotion else { return }
        lottieJumpTask?.cancel()
        lottieJumpTask = nil
        StudioHaptics.tap()
        if !isLottiePlaying && lottieLoopMode == .playOnce && lottieProgress >= 0.995 {
            lottieProgress = 0.0
        }
        isLottiePlaying.toggle()
    }

    private func stepLottieFrame(delta: Double) {
        lottieJumpTask?.cancel()
        lottieJumpTask = nil
        isLottiePlaying = false
        let total = max(1.0, lottieMeta?.totalFrames ?? 240.0)
        let next = lottieProgress + (delta / total)
        if lottieLoopMode == .playOnce {
            lottieProgress = min(1.0, max(0.0, next))
        } else {
            var wrapped = next.truncatingRemainder(dividingBy: 1.0)
            if wrapped < 0.0 { wrapped += 1.0 }
            lottieProgress = wrapped
        }
    }

    private func jumpLottie(to beat: ConceptStoryBeat) {
        guard item.isLottie else { return }
        StudioHaptics.selection()
        lottieJumpTask?.cancel()
        lottieJumpTask = nil

        let wasPlaying = isLottiePlaying && !reduceMotion
        if wasPlaying {
            let playStart = min(max(beat.startSeconds, 0.0), 0.96)
            isLottiePlaying = false
            lottieJumpTask = Task { @MainActor in
                await Task.yield()
                guard !Task.isCancelled else { return }
                lottieProgress = playStart
                await Task.yield()
                guard !Task.isCancelled else { return }
                isLottiePlaying = true
                lottieJumpTask = nil
            }
        } else {
            let showcaseOffset = 0.14
            lottieProgress = min(max(beat.startSeconds + showcaseOffset, 0.0), 0.96)
        }
    }

    private func resolvedStoryBeatId(for seconds: Double) -> String? {
        guard let beats = item.storyBeats, !beats.isEmpty else { return nil }
        guard seconds.isFinite else { return beats.first?.id }
        var matched = beats[0]
        for beat in beats where seconds + 0.15 >= beat.startSeconds {
            matched = beat
        }
        return matched.id
    }

    private func seekAndPlayVideo(to startSeconds: Double) {
        guard item.isVideo, resolvedVideoURL != nil else { return }
        StudioHaptics.selection()
        let clamped = max(0.0, startSeconds)
        if let player = activePlayer {
            activeStoryBeatId = resolvedStoryBeatId(for: clamped)
            let target = CMTime(seconds: clamped, preferredTimescale: 600)
            player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero)
            player.play()
        } else {
            startVideoPlayback(initialSeekSeconds: clamped)
        }
    }

    private func startVideoPlayback(initialSeekSeconds: Double? = nil) {
        guard let url = resolvedVideoURL else { return }
        teardownVideoPlayer()

        videoSessionToken &+= 1
        let sessionToken = videoSessionToken

        let playerItem = AVPlayerItem(url: url)
        let player = AVPlayer(playerItem: playerItem)
        player.actionAtItemEnd = .pause
        activePlayer = player

        let initialSeconds = max(0.0, initialSeekSeconds ?? 0.0)
        activeStoryBeatId = resolvedStoryBeatId(for: initialSeconds)

        if let beats = item.storyBeats, !beats.isEmpty {
            let beatsSnapshot = beats
            videoTimeObserver = player.addPeriodicTimeObserver(
                forInterval: CMTime(seconds: 0.25, preferredTimescale: 600),
                queue: .main
            ) { time in
                let sec = time.seconds
                guard sec.isFinite else { return }
                var matched = beatsSnapshot[0]
                for beat in beatsSnapshot where sec + 0.15 >= beat.startSeconds {
                    matched = beat
                }
                let matchedId = matched.id
                Task { @MainActor in
                    guard videoSessionToken == sessionToken, activePlayer != nil else { return }
                    if activeStoryBeatId != matchedId {
                        activeStoryBeatId = matchedId
                    }
                }
            }
        }

        if initialSeconds > 0.05 {
            let target = CMTime(seconds: initialSeconds, preferredTimescale: 600)
            player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero)
        }
        player.play()

        videoEndTask = Task { @MainActor in
            for await _ in NotificationCenter.default.notifications(
                named: .AVPlayerItemDidPlayToEndTime,
                object: playerItem
            ) {
                guard !Task.isCancelled, videoSessionToken == sessionToken else { return }
                teardownVideoPlayer()
                break
            }
        }
    }

    private func teardownVideoPlayer() {
        videoSessionToken &+= 1
        videoEndTask?.cancel()
        videoEndTask = nil
        if let player = activePlayer {
            if let observer = videoTimeObserver {
                player.removeTimeObserver(observer)
            }
            videoTimeObserver = nil
            player.pause()
            player.replaceCurrentItem(with: nil)
            activePlayer = nil
        } else {
            videoTimeObserver = nil
        }
        activeStoryBeatId = nil
    }
}
