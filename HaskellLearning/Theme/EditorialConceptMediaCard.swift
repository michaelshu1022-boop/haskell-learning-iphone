import AVFoundation
import AVKit
import SwiftUI
import UIKit

// MARK: - Paused-By-Default Museum-Grade Concept Media Card (Lottie + Manim HD Video)

/// Thread-safe async thumbnail cache for Manim HD videos.
/// Generates crisp static preview frames off-main-thread so `AVPlayer` is NEVER mounted during scrolling.
private enum ManimVideoPosterCache {
    private final class CacheBox: @unchecked Sendable {
        let isPhone: Bool
        let cache: NSCache<NSString, UIImage>

        init() {
            let phone = StudioDeviceProfile.isPhone
            self.isPhone = phone
            let c = NSCache<NSString, UIImage>()
            c.countLimit = phone ? 6 : 12
            c.totalCostLimit = (phone ? 12 : 32) * 1024 * 1024
            self.cache = c
            NotificationCenter.default.addObserver(
                forName: UIApplication.didReceiveMemoryWarningNotification,
                object: nil,
                queue: nil
            ) { [weak c] _ in
                c?.removeAllObjects()
            }
        }
    }

    private static let box = CacheBox()

    static func cachedPoster(for url: URL) -> UIImage? {
        box.cache.object(forKey: url.path as NSString)
    }

    static func generatePoster(for url: URL) async -> UIImage? {
        let key = url.path as NSString
        if let existing = box.cache.object(forKey: key) {
            return existing
        }

        let maxPosterSize = box.isPhone
            ? CGSize(width: 960, height: 540)
            : CGSize(width: 1920, height: 1080)

        let generated: UIImage? = await Task.detached(priority: .utility) {
            let asset = AVURLAsset(url: url)
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = maxPosterSize
            generator.requestedTimeToleranceBefore = CMTime(seconds: 0.25, preferredTimescale: 600)
            generator.requestedTimeToleranceAfter = CMTime(seconds: 0.25, preferredTimescale: 600)

            let durationSeconds: Double
            if let duration = try? await asset.load(.duration), duration.isNumeric, duration.seconds.isFinite {
                durationSeconds = max(duration.seconds, 1.0)
            } else {
                durationSeconds = 36.0
            }

            // Sample ~21% into the 3-act 36s explainer video (~7.6s, right when Act 1's diagram and
            // numbered ① ② ③ callout badges are fully visible) so the static poster explains at a glance.
            let sampleSeconds = min(max(durationSeconds * 0.21, 3.0), max(durationSeconds - 1.0, 0.5))
            let targetTime = CMTime(seconds: sampleSeconds, preferredTimescale: 600)

            if let cg = try? await generator.image(at: targetTime).image {
                return UIImage(cgImage: cg)
            }
            if let fallback = try? await generator.image(at: .zero).image {
                return UIImage(cgImage: fallback)
            }
            return nil
        }.value

        if let generated {
            let byteCost: Int
            if let cg = generated.cgImage {
                byteCost = max(cg.bytesPerRow * cg.height, 1)
            } else {
                byteCost = Int(generated.size.width * generated.size.height * generated.scale * generated.scale * 4)
            }
            box.cache.setObject(generated, forKey: key, cost: max(byteCost, 1))
        }
        return generated
    }
}

/// Calm, paused-by-default Swiss-Japanese monograph figure card rendering BOTH:
/// - Interactive Lottie concept diagrams (zero `TimelineView` when paused, play/pause + scrubber on demand)
/// - Manim HD concept videos (off-main-thread static poster thumbnail when idle; mounts `AVPlayer`/`VideoPlayer`
///   ONLY when tapped and releases it immediately on pause, `.onDisappear`, tab switch via `WorkspaceActiveModeGuard`, or backgrounding).
public struct EditorialConceptMediaCard: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.owningWorkspaceMode) private var owningWorkspaceMode
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let item: AnimationManifestItem
    public var mediaURL: URL?
    public var showDescription: Bool
    public var compact: Bool

    // Lottie interactive playback state (paused by default -> 0 idle CPU/GPU)
    @State private var isLottiePlaying: Bool = false
    @State private var lottieProgress: Double = 0.56
    @State private var lottieSpeedIndex: Int = 1
    @State private var wasLottiePlayingBeforeScrub: Bool = false
    @State private var lottieMeta: LottieAnimationData?
    @State private var lottieJumpTask: Task<Void, Never>?

    // Video lazy-mount state (AVPlayer is strictly nil unless actively playing!)
    @State private var videoPoster: UIImage?
    @State private var activePlayer: AVPlayer?
    @State private var videoEndTask: Task<Void, Never>?
    @State private var videoTimeObserver: Any?
    @State private var activeStoryBeatId: String?
    @State private var videoSessionToken: Int = 0

    // Calm educational playback speeds defaulting to 0.65× so learners can read each moving step unhurriedly
    private static let speedOptions: [Double] = [0.5, 0.65, 1.0]

    public init(
        item: AnimationManifestItem,
        mediaURL: URL? = nil,
        showDescription: Bool = true,
        compact: Bool = false
    ) {
        self.item = item
        self.mediaURL = mediaURL
        self.showDescription = showDescription
        self.compact = compact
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

    private var lottieSpeedLabel: String {
        Self.speedLabel(for: lottieSpeed)
    }

    private static func speedLabel(for speed: Double) -> String {
        if abs(speed - 0.5) < 0.01 { return "0.5×" }
        if abs(speed - 0.65) < 0.01 { return "0.65×" }
        return "1.0×"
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

    private var lottieAspectRatio: CGFloat {
        guard let meta = lottieMeta, meta.height > 0 else { return 16.0 / 9.0 }
        return CGFloat(meta.width / meta.height)
    }

    private var isActivelyPlaying: Bool {
        item.isVideo ? (activePlayer != nil) : isLottiePlaying
    }

    private var railAccent: Color {
        isActivelyPlaying ? palette.accent : palette.subtleCodeRail
    }

    public var body: some View {
        if item.isMastheadOrChromeAsset {
            EmptyView()
        } else {
            VStack(alignment: .leading, spacing: compact ? 12 : 14) {
                headerSection

                if item.isVideo {
                    manimVideoStage
                } else {
                    lottieFigureStage
                    if let beats = item.storyBeats, !beats.isEmpty {
                        lottieSynchronizedCaptionStrip(beats)
                    }
                    lottieControlsBar
                }

                if let takeaway = item.keyTakeaway, !takeaway.isEmpty {
                    keyTakeawaySection(takeaway)
                }

                if let beats = item.storyBeats, !beats.isEmpty {
                    storyBeatsSection(beats)
                } else if showDescription && !item.description.isEmpty {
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
                    conceptTagsStrip
                }
            }
            .padding(compact ? 14 : 18)
            .padding(.leading, 2.5)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .overlay(alignment: .leading) {
                Rectangle()
                    .fill(railAccent)
                    .frame(width: 2.5)
                    .animation(
                        EditorialMotion.resolve(EditorialMotion.heroMorph, reduceMotion: reduceMotion),
                        value: isActivelyPlaying
                    )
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
                await prepareMediaForCurrentItem()
            }
            .background {
                if activePlayer != nil || isLottiePlaying {
                    WorkspaceActiveModeGuard(owningMode: owningWorkspaceMode) {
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

    // MARK: Header

    private var cleanedSubtitle: String {
        item.subtitle
            .replacingOccurrences(of: " · 三幕慢速高清精讲（含画内标注）", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var headerSection: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                EditorialInlineText(
                    item.title,
                    font: EditorialFonts.scaled(
                        compact ? 15.5 : 17,
                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                        design: .serif,
                        scale: fontScale
                    ),
                    color: palette.ink,
                    codePointSize: compact ? 14 : 15,
                    lineSpacing: 2,
                    showCodeBackground: false
                )

                if !cleanedSubtitle.isEmpty {
                    EditorialInlineText(
                        cleanedSubtitle,
                        font: EditorialFonts.scaledFootnote(fontScale),
                        color: palette.secondaryInk,
                        codePointSize: 12,
                        lineSpacing: 2,
                        showCodeBackground: false
                    )
                }
            }

            Spacer(minLength: 8)

            if item.isVideo && activePlayer != nil {
                Button {
                    teardownVideoPlayer()
                } label: {
                    Label("收起", systemImage: "stop.circle")
                        .font(EditorialFonts.scaled(12.5, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(palette.linen, in: Capsule())
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.96, pressedOpacity: 0.88))
                .hoverEffect(.highlight)
                .accessibilityLabel("停止并释放视频播放器")
            } else if !item.durationLabel.isEmpty {
                Text(item.durationLabel)
                    .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.mutedInk)
                    .padding(.top, 3)
            }
        }
    }

    // MARK: Manim HD Video Stage (Zero AVPlayer Until Tapped, Strictly Locked 16:9)

    private var manimVideoStage: some View {
        Color.clear
            .aspectRatio(16.0 / 9.0, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .overlay {
                if let player = activePlayer {
                    VideoPlayer(player: player)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    manimPosterButton
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: 0.5)
            )
            .frame(maxWidth: compact ? .infinity : 676)
            .frame(maxWidth: .infinity, alignment: .center)
    }

    private var manimPosterButton: some View {
        Button {
            startVideoPlayback()
        } label: {
            ZStack {
                Color(uiColor: EditorialRasterColors.resolve(isDark: true, isHighContrast: false).canvas)

                if let poster = videoPoster {
                    Image(uiImage: poster)
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .clipped()
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: "film")
                            .font(.title2)
                            .foregroundStyle(Color.white.opacity(0.45))
                        Text(item.subtitle)
                            .font(EditorialFonts.scaledCode(12, scale: fontScale))
                            .foregroundStyle(Color.white.opacity(0.65))
                            .lineLimit(1)
                    }
                    .padding(20)
                }

                // Subtle dark vignette at bottom edge for crisp contrast on duration pill
                LinearGradient(
                    colors: [.clear, Color.black.opacity(0.42)],
                    startPoint: .center,
                    endPoint: .bottom
                )
                .allowsHitTesting(false)

                // Sculpted center Play medallion
                manimPlayMedallion

                // Bottom-right quiet duration badge (center Play medallion already signals tap-to-play)
                if !item.durationLabel.isEmpty {
                    manimDurationBadge
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.985, pressedOpacity: 0.90))
        .hoverEffect(.highlight)
        .disabled(resolvedVideoURL == nil)
        .accessibilityLabel("播放 \(item.title)，时长 \(item.durationLabel)")
        .accessibilityHint("轻点开始播放 Manim 高清概念短片")
    }

    private var manimPlayMedallion: some View {
        ZStack {
            Circle()
                .fill(Color.black.opacity(0.56))
                .frame(width: compact ? 50 : 58, height: compact ? 50 : 58)
                .overlay(
                    Circle()
                        .strokeBorder(Color.white.opacity(0.32), lineWidth: 1)
                )
            Image(systemName: "play.fill")
                .font(.system(size: compact ? 19 : 22, weight: .semibold))
                .foregroundStyle(Color.white)
                .offset(x: 2)
        }
        .accessibilityHidden(true)
    }

    private var manimDurationBadge: some View {
        VStack {
            Spacer()
            HStack {
                Spacer()
                Text(item.durationLabel)
                    .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale).monospacedDigit())
                    .foregroundStyle(Color.white.opacity(0.92))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Color.black.opacity(0.58), in: Capsule())
                    .overlay(
                        Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
                    )
            }
            .padding(10)
        }
    }

    // MARK: Lottie Concept Stage (Zero TimelineView When Paused)

    private var lottieFigureStage: some View {
        Color.clear
            .aspectRatio(lottieAspectRatio, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .overlay {
                ZStack(alignment: .bottomTrailing) {
                    AdaptiveConceptLottieLeaf(
                        resourceName: item.resourceName,
                        loopMode: lottieLoopMode,
                        speed: lottieSpeed,
                        isPlaying: isLottiePlaying,
                        fallbackIsDark: palette.isDark,
                        isAdaptivePalette: palette.isAdaptive,
                        progress: $lottieProgress
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        toggleLottiePlayback()
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(item.title) 交互动效图解")
                    .accessibilityValue(item.subtitle)
                    .accessibilityHint(isLottiePlaying ? "轻点暂停动效" : "轻点播放动效")

                    if reduceMotion {
                        Label("减弱动态", systemImage: "hand.draw")
                            .font(EditorialFonts.scaled(11, weight: .medium, scale: fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(palette.folio.opacity(0.92), in: Capsule())
                            .overlay(Capsule().strokeBorder(palette.hairline, lineWidth: 0.5))
                            .padding(10)
                            .allowsHitTesting(false)
                    }
                }
            }
            .background(palette.codeWell)
            .clipShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: 0.5)
            )
            .frame(maxWidth: compact ? .infinity : 676)
            .frame(maxWidth: .infinity, alignment: .center)
    }

    private func lottieSynchronizedCaptionStrip(_ beats: [ConceptStoryBeat]) -> some View {
        let activeIdx = activeLottieBeatIndex(in: beats)
        let activeBeat = beats[activeIdx]

        return VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .center, spacing: 8) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(palette.accent)
                        .frame(width: 6, height: 6)
                        .accessibilityHidden(true)

                    Text("\(activeBeat.timeRange) / \(beats.count)")
                        .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(palette.accent)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(palette.folio.opacity(0.84), in: Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(palette.accent.opacity(0.28), lineWidth: 0.5)
                )

                Spacer(minLength: 6)

                Text("\(Int((lottieProgress * 100).rounded()))%")
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.mutedInk)
            }

            EditorialInlineText(
                activeBeat.title,
                font: EditorialFonts.scaled(
                    compact ? 13 : 13.5,
                    weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                    scale: fontScale
                ),
                color: palette.accent,
                codePointSize: compact ? 12.5 : 13,
                lineSpacing: 2,
                alignment: .leading,
                showCodeBackground: false
            )
            .fixedSize(horizontal: false, vertical: true)

            EditorialInlineText(
                activeBeat.explanation,
                font: EditorialFonts.scaled(compact ? 12 : 12.5, scale: fontScale),
                color: palette.ink,
                codePointSize: compact ? 11.5 : 12,
                lineSpacing: 3,
                alignment: .leading,
                showCodeBackground: false
            )
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, 14)
        .padding(.trailing, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .leading) {
            Capsule()
                .fill(palette.accent)
                .frame(width: 3)
                .padding(.vertical, 8)
                .padding(.leading, 4)
                .accessibilityHidden(true)
        }
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(palette.accentTint)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(palette.accent.opacity(0.24), lineWidth: 0.75)
        )
        .frame(maxWidth: compact ? .infinity : 676)
        .frame(maxWidth: .infinity, alignment: .center)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("当前动态解说，\(activeBeat.timeRange)，\(activeBeat.title)，\(activeBeat.explanation)")
    }

    private var lottieControlsBar: some View {
        HStack(spacing: 8) {
            lottiePlayPauseButton

            lottieFrameStepButton(
                systemImage: "backward.frame.fill",
                delta: -12,
                accessibilityLabelText: "后退步进"
            )

            lottieFrameStepButton(
                systemImage: "forward.frame.fill",
                delta: 12,
                accessibilityLabelText: "前进步进"
            )

            lottieTimelineSlider

            ViewThatFits(in: .horizontal) {
                lottieSpeedSelector
                lottieCompactSpeedPill
            }
        }
        .frame(maxWidth: compact ? .infinity : 676)
        .frame(maxWidth: .infinity, alignment: .center)
    }

    private var lottiePlayPauseButton: some View {
        Button(action: toggleLottiePlayback) {
            Image(systemName: isLottiePlaying && !reduceMotion ? "pause.fill" : "play.fill")
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(palette.accentForeground)
                .contentTransition(.symbolEffect(.replace))
                .symbolEffectsRemoved(reduceMotion)
                .frame(width: 34, height: 34)
                .background(palette.accent, in: Circle())
                .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.93, pressedOpacity: 0.90))
        .hoverEffect(.highlight)
        .disabled(reduceMotion)
        .accessibilityLabel(isLottiePlaying ? "暂停动态图解" : "播放动态图解")
    }

    private func lottieFrameStepButton(
        systemImage: String,
        delta: Double,
        accessibilityLabelText: String
    ) -> some View {
        Button {
            StudioHaptics.selection()
            stepLottieFrame(delta: delta)
        } label: {
            Image(systemName: systemImage)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(palette.ink)
                .frame(width: 32, height: 32)
                .background(palette.linen, in: Circle())
                .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.93, pressedOpacity: 0.85))
        .hoverEffect(.highlight)
        .accessibilityLabel(accessibilityLabelText)
    }

    private var lottieTimelineSlider: some View {
        Slider(
            value: $lottieProgress,
            in: 0.0...1.0,
            onEditingChanged: { editing in
                if editing {
                    lottieJumpTask?.cancel()
                    lottieJumpTask = nil
                    wasLottiePlayingBeforeScrub = isLottiePlaying
                    isLottiePlaying = false
                } else if wasLottiePlayingBeforeScrub && !reduceMotion {
                    isLottiePlaying = true
                }
            }
        )
        .tint(palette.accent)
        .accessibilityLabel("动态图解时间轴")
        .accessibilityValue("\(Int((lottieProgress * 100).rounded()))%")
    }

    private var lottieCompactSpeedPill: some View {
        Button {
            StudioHaptics.selection()
            EditorialMotion.perform(EditorialMotion.tactilePress, reduceMotion: reduceMotion) {
                lottieSpeedIndex = (lottieSpeedIndex + 1) % Self.speedOptions.count
            }
        } label: {
            Text(lottieSpeedLabel)
                .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
                .foregroundStyle(palette.accent)
                .lineLimit(1)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(palette.linen, in: Capsule(style: .continuous))
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(palette.hairline, lineWidth: 0.5)
                )
                .frame(minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.95, pressedOpacity: 0.88))
        .hoverEffect(.highlight)
        .accessibilityLabel("切换倍速，当前 \(lottieSpeedLabel)")
    }

    private var lottieSpeedSelector: some View {
        HStack(spacing: 2) {
            ForEach(Array(Self.speedOptions.enumerated()), id: \.offset) { idx, option in
                let isSelected = (lottieSpeedIndex % Self.speedOptions.count) == idx
                let label = Self.speedLabel(for: option)

                Button {
                    guard lottieSpeedIndex != idx else { return }
                    StudioHaptics.selection()
                    EditorialMotion.perform(EditorialMotion.tactilePress, reduceMotion: reduceMotion) {
                        lottieSpeedIndex = idx
                    }
                } label: {
                    Text(label)
                        .font(
                            EditorialFonts.scaledCode(
                                compact ? 10.5 : 11,
                                weight: isSelected ? .semibold : .medium,
                                scale: fontScale
                            ).monospacedDigit()
                        )
                        .foregroundStyle(isSelected ? palette.accent : palette.secondaryInk)
                        .lineLimit(1)
                        .padding(.horizontal, compact ? 6 : 8)
                        .padding(.vertical, 5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(isSelected ? palette.folio : Color.clear)
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(isSelected ? palette.accent.opacity(0.32) : Color.clear, lineWidth: 0.5)
                        )
                        .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.95, pressedOpacity: 0.88))
                .hoverEffect(.highlight)
                .accessibilityLabel("播放速度 \(label)")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(palette.linen, in: Capsule(style: .continuous))
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.5)
        )
        .frame(minHeight: EditorialMetrics.minTapTarget)
        .fixedSize(horizontal: true, vertical: false)
    }

    // MARK: Synchronized Chinese Key Takeaway & Interactive 3-Act Breakdown

    private func keyTakeawaySection(_ takeaway: String) -> some View {
        EditorialInlineText(
            takeaway,
            font: EditorialFonts.scaled(compact ? 13 : 13.5, weight: .medium, scale: fontScale),
            color: palette.ink,
            codePointSize: compact ? 12.5 : 13,
            lineSpacing: 3.5,
            alignment: .leading,
            showCodeBackground: false
        )
        .fixedSize(horizontal: false, vertical: true)
        .padding(.leading, 11)
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .leading) {
            Capsule()
                .fill(item.isVideo ? palette.accent : palette.jade)
                .frame(width: 2.5)
                .padding(.vertical, 3)
                .accessibilityHidden(true)
        }
    }

    private func storyBeatsSection(_ beats: [ConceptStoryBeat]) -> some View {
        let activeVideoIndex = beats.firstIndex { $0.id == activeStoryBeatId }
        let activeLottieIndex = activeLottieBeatIndex(in: beats)

        return VStack(alignment: .leading, spacing: 0) {
            HairlineDivider()
                .padding(.bottom, 10)

            storyBeatsHeader(
                beatsCount: beats.count,
                activeVideoIndex: activeVideoIndex,
                activeLottieIndex: activeLottieIndex
            )
            .padding(.bottom, 8)

            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(beats.enumerated()), id: \.element.id) { idx, beat in
                    let isActive = item.isVideo
                        ? ((activePlayer != nil) && (activeStoryBeatId == beat.id))
                        : (idx == activeLottieIndex)

                    if idx > 0 {
                        HairlineDivider()
                    }

                    storyBeatRow(beat, isActive: isActive)
                }
            }
        }
    }

    private func storyBeatsHeader(
        beatsCount: Int,
        activeVideoIndex: Int?,
        activeLottieIndex: Int
    ) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            HStack(spacing: 5) {
                Image(systemName: item.isVideo ? "text.alignleft" : "list.number")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.secondaryInk)
                    .accessibilityHidden(true)

                Text(item.isVideo ? "分幕讲解" : "分步讲解")
                    .font(
                        EditorialFonts.scaled(
                            12,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        )
                    )
                    .foregroundStyle(palette.secondaryInk)
            }

            Spacer(minLength: 8)

            if item.isVideo, let activeVideoIndex, activePlayer != nil {
                Text("\(activeVideoIndex + 1) / \(beatsCount)")
                    .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.accent)
                    .lineLimit(1)
            } else if !item.isVideo && isLottiePlaying {
                Text("\(activeLottieIndex + 1) / \(beatsCount)")
                    .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.accent)
                    .lineLimit(1)
            }
        }
    }

    private func storyBeatRow(_ beat: ConceptStoryBeat, isActive: Bool) -> some View {
        Button {
            if item.isVideo {
                seekAndPlayVideo(to: beat.startSeconds)
            } else {
                jumpLottie(to: beat)
            }
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .center, spacing: 6) {
                    Text(beat.timeRange)
                        .font(
                            EditorialFonts.scaledCode(
                                11,
                                weight: isActive ? .semibold : .medium,
                                scale: fontScale
                            ).monospacedDigit()
                        )
                        .foregroundStyle(isActive ? palette.accent : palette.mutedInk)

                    Spacer(minLength: 6)

                    Image(systemName: isActive ? (item.isVideo || isLottiePlaying ? "waveform" : "scope") : (item.isVideo ? "play.circle" : "arrow.right.circle"))
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(isActive ? palette.accent : palette.mutedInk.opacity(0.8))
                        .accessibilityHidden(true)
                }

                EditorialInlineText(
                    beat.title,
                    font: EditorialFonts.scaled(
                        compact ? 13 : 13.5,
                        weight: EditorialFonts.weight(
                            for: legibilityWeight,
                            regular: .semibold,
                            bold: .bold
                        ),
                        scale: fontScale
                    ),
                    color: isActive ? palette.accent : palette.ink,
                    codePointSize: compact ? 12.5 : 13,
                    lineSpacing: 2.5,
                    alignment: .leading,
                    showCodeBackground: false
                )
                .fixedSize(horizontal: false, vertical: true)

                if let formula = beat.formula, !formula.isEmpty {
                    Text(formula)
                        .font(
                            EditorialFonts.scaledCode(
                                compact ? 11.5 : 12,
                                weight: .medium,
                                scale: fontScale
                            )
                        )
                        .foregroundStyle(isActive ? palette.accent : palette.codeAccent)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }

                EditorialInlineText(
                    beat.explanation,
                    font: EditorialFonts.scaled(compact ? 12.5 : 13, scale: fontScale),
                    color: isActive ? palette.ink : palette.secondaryInk,
                    codePointSize: compact ? 12 : 12.5,
                    lineSpacing: 3.5,
                    alignment: .leading,
                    showCodeBackground: false
                )
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, 13)
            .padding(.trailing, 8)
            .padding(.vertical, compact ? 10 : 11)
            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
            .overlay(alignment: .leading) {
                Capsule()
                    .fill(isActive ? palette.accent : Color.clear)
                    .frame(width: 2.5)
                    .padding(.vertical, 9)
                    .padding(.leading, 3)
                    .accessibilityHidden(true)
            }
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                    .fill(isActive ? palette.accentTint : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.99, pressedOpacity: 0.90))
        .hoverEffect(.highlight)
        .disabled(item.isVideo && resolvedVideoURL == nil)
        .accessibilityLabel("\(beat.timeRange)，\(beat.title)")
        .accessibilityValue(isActive ? (item.isVideo ? "正在播放" : "当前阶段") : beat.explanation)
        .accessibilityHint(item.isVideo ? "轻点从 \(beat.timeRange) 开始播放本幕" : "轻点跳转到\(beat.timeRange)对应画面")
    }

    private var conceptTagsStrip: some View {
        EditorialFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
            ForEach(item.concepts, id: \.self) { concept in
                Text(concept)
                    .font(EditorialFonts.scaledCode(11.5, scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(palette.canvas, in: Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
                    )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Playback Actions

    @MainActor
    private func prepareMediaForCurrentItem() async {
        lottieJumpTask?.cancel()
        lottieJumpTask = nil
        isLottiePlaying = false
        teardownVideoPlayer()

        if item.isLottie {
            if let cached = LottieCache.shared.cachedAnimation(named: item.resourceName) {
                lottieMeta = cached
            } else {
                lottieMeta = await LottieCache.shared.animationAsync(named: item.resourceName)
            }
            lottieProgress = LottieAnimationView.representativeStaticProgress(
                for: item.resourceName,
                loopMode: lottieLoopMode
            )
        } else if item.isVideo, let url = resolvedVideoURL {
            if let cached = ManimVideoPosterCache.cachedPoster(for: url) {
                videoPoster = cached
            } else {
                videoPoster = await ManimVideoPosterCache.generatePoster(for: url)
            }
        }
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
        EditorialMotion.perform(EditorialMotion.tactilePress, reduceMotion: reduceMotion) {
            isLottiePlaying.toggle()
        }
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
            // Land cleanly inside the peak visual showcase moment of the selected stage while staying paused.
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
            attachVideoStoryBeatObserver(to: player, beats: beats, sessionToken: sessionToken)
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

    private func attachVideoStoryBeatObserver(
        to player: AVPlayer,
        beats: [ConceptStoryBeat],
        sessionToken: Int
    ) {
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

/// Isolated Lottie leaf resolving live dark mode when hosted inside an adaptive `EditorialPalette`
/// without forcing parent `ConceptMediaPlayerView` / `ChapterReaderView` rows to re-evaluate on theme switch.
private struct AdaptiveConceptLottieLeaf: View {
    @Environment(\.colorScheme) private var colorScheme

    let resourceName: String
    let loopMode: LottieLoopMode
    let speed: Double
    let isPlaying: Bool
    let fallbackIsDark: Bool
    let isAdaptivePalette: Bool
    @Binding var progress: Double

    var body: some View {
        LottieAnimationView(
            name: resourceName,
            loopMode: loopMode,
            speed: speed,
            isPlaying: isPlaying,
            isDarkTheme: isAdaptivePalette ? (colorScheme == .dark) : fallbackIsDark,
            progress: $progress
        )
    }
}
