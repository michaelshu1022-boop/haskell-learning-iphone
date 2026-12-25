import AVFoundation
import AVKit
import SwiftUI
import UIKit

// MARK: - Memory-Safe Video Poster Cache (`ReductionVideoPosterCache`)

enum ReductionVideoPosterCache {
    private final class CacheBox: @unchecked Sendable {
        let cache: NSCache<NSString, UIImage>
        private var memoryWarningToken: NSObjectProtocol?

        init() {
            let c = NSCache<NSString, UIImage>()
            let phone = StudioDeviceProfile.isPhone
            c.countLimit = phone ? 6 : 12
            c.totalCostLimit = phone ? (12 * 1024 * 1024) : (32 * 1024 * 1024)
            self.cache = c
            self.memoryWarningToken = NotificationCenter.default.addObserver(
                forName: UIApplication.didReceiveMemoryWarningNotification,
                object: nil,
                queue: nil
            ) { [weak c] _ in
                c?.removeAllObjects()
            }
        }

        deinit {
            if let memoryWarningToken {
                NotificationCenter.default.removeObserver(memoryWarningToken)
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
        let maxPosterSize = StudioDeviceProfile.isPhone
            ? CGSize(width: 960, height: 540)
            : CGSize(width: 1280, height: 720)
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
            let cost = generated.cgImage.map { $0.bytesPerRow * $0.height }
                ?? Int(generated.size.width * generated.size.height * generated.scale * generated.scale * 4)
            box.cache.setObject(generated, forKey: key, cost: max(cost, 1))
        }
        return generated
    }
}

// MARK: - Video & Lottie Stage Subviews

struct ReductionManimVideoStageView: View {
    let item: AnimationManifestItem
    let stageWidth: CGFloat
    let stageHeight: CGFloat
    let activePlayer: AVPlayer?
    let videoPoster: UIImage?
    let canPlay: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let onStartPlayback: () -> Void

    var body: some View {
        ZStack {
            if let player = activePlayer {
                VideoPlayer(player: player)
                    .frame(width: stageWidth, height: stageHeight)
            } else {
                Button(action: onStartPlayback) {
                    ZStack {
                        EditorialPalette.dark.canvas

                        if let poster = videoPoster {
                            Image(uiImage: poster)
                                .resizable()
                                .scaledToFill()
                                .frame(width: stageWidth, height: stageHeight)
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

                        LinearGradient(
                            colors: [.clear, Color.black.opacity(0.42)],
                            startPoint: .center,
                            endPoint: .bottom
                        )
                        .allowsHitTesting(false)

                        Image(systemName: "play.circle.fill")
                            .font(.system(size: 48, weight: .regular))
                            .foregroundStyle(Color.white.opacity(0.92))
                            .accessibilityHidden(true)

                        if !item.durationLabel.isEmpty {
                            VStack {
                                Spacer()
                                HStack {
                                    Spacer()
                                    Text(item.durationLabel)
                                        .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale).monospacedDigit())
                                        .foregroundStyle(Color.white.opacity(0.92))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 4)
                                        .background(Color.black.opacity(0.58), in: Capsule())
                                }
                                .padding(10)
                            }
                        }
                    }
                    .frame(width: stageWidth, height: stageHeight)
                    .contentShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
                }
                .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.985, pressedOpacity: 0.90))
                .hoverEffect(.highlight)
                .disabled(!canPlay)
                .accessibilityLabel("播放 \(item.title)，时长 \(item.durationLabel)")
            }
        }
        .frame(width: stageWidth, height: stageHeight)
        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.5)
        )
        .frame(maxWidth: .infinity, alignment: .center)
    }
}

struct ReductionLottieCanvasStageView: View {
    let item: AnimationManifestItem
    let loopMode: LottieLoopMode
    let speed: Double
    let isPlaying: Bool
    let isDarkTheme: Bool
    let reduceMotion: Bool
    let stageWidth: CGFloat
    let stageHeight: CGFloat
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    @Binding var progress: Double
    let onTogglePlayback: () -> Void

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            LottieAnimationView(
                name: item.resourceName,
                loopMode: loopMode,
                speed: speed,
                isPlaying: isPlaying,
                isDarkTheme: isDarkTheme,
                progress: $progress
            )
            .frame(width: stageWidth, height: stageHeight)
            .contentShape(Rectangle())
            .onTapGesture(perform: onTogglePlayback)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(item.title) 交互动效图解")
            .accessibilityValue(item.subtitle)
            .accessibilityHint(isPlaying ? "轻点暂停动效" : "轻点播放动效")
        }
        .frame(width: stageWidth, height: stageHeight)
        .background(palette.codeWell)
        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.5)
        )
        .frame(maxWidth: .infinity, alignment: .center)
    }
}

struct ReductionLottieCaptionStripView: View {
    let beats: [ConceptStoryBeat]
    let activeIndex: Int
    let progress: Double
    let isPlaying: Bool
    let stageWidth: CGFloat
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?

    var body: some View {
        let activeBeat = beats[min(max(activeIndex, 0), beats.count - 1)]

        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .center, spacing: 8) {
                Text("\(activeBeat.timeRange) / \(beats.count)")
                    .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.accent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(palette.folio.opacity(0.84), in: Capsule())

                Spacer(minLength: 6)

                Text("\(Int((progress * 100).rounded()))%")
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.mutedInk)
            }

            EditorialInlineText(
                activeBeat.title,
                font: EditorialFonts.scaled(
                    13.5,
                    weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                    scale: fontScale
                ),
                color: palette.accent,
                codePointSize: 13,
                lineSpacing: 2,
                alignment: .leading,
                showCodeBackground: false
            )
            .fixedSize(horizontal: false, vertical: true)

            EditorialInlineText(
                activeBeat.explanation,
                font: EditorialFonts.scaled(12.5, scale: fontScale),
                color: palette.ink,
                codePointSize: 12,
                lineSpacing: 3,
                alignment: .leading,
                showCodeBackground: false
            )
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, 14)
        .padding(.trailing, 12)
        .padding(.vertical, 10)
        .frame(width: stageWidth, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(palette.accentTint)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(palette.accent.opacity(0.24), lineWidth: 0.75)
        )
        .frame(maxWidth: .infinity, alignment: .center)
    }
}

struct ReductionLottieControlsBarView: View {
    let isPlaying: Bool
    let reduceMotion: Bool
    let speedIndex: Int
    let speedOptions: [Double]
    let stageWidth: CGFloat
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    @Binding var progress: Double
    let onTogglePlayback: () -> Void
    let onStepFrame: (Double) -> Void
    let onScrubEditingChanged: (Bool) -> Void
    let onSelectSpeedIndex: (Int) -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onTogglePlayback) {
                Image(systemName: isPlaying && !reduceMotion ? "pause.fill" : "play.fill")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentForeground)
                    .frame(width: 34, height: 34)
                    .background(palette.accent, in: Circle())
                    .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.93, pressedOpacity: 0.90))
            .disabled(reduceMotion)
            .accessibilityLabel(isPlaying ? "暂停动态图解" : "播放动态图解")

            Button {
                StudioHaptics.selection()
                onStepFrame(-12)
            } label: {
                Image(systemName: "backward.frame.fill")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(palette.ink)
                    .frame(width: 32, height: 32)
                    .background(palette.linen, in: Circle())
                    .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.93, pressedOpacity: 0.85))
            .accessibilityLabel("后退步进")

            Button {
                StudioHaptics.selection()
                onStepFrame(12)
            } label: {
                Image(systemName: "forward.frame.fill")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(palette.ink)
                    .frame(width: 32, height: 32)
                    .background(palette.linen, in: Circle())
                    .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.93, pressedOpacity: 0.85))
            .accessibilityLabel("前进步进")

            Slider(
                value: $progress,
                in: 0.0...1.0,
                onEditingChanged: onScrubEditingChanged
            )
            .tint(palette.accent)
            .frame(minWidth: 96, maxWidth: .infinity)
            .layoutPriority(1)
            .accessibilityLabel("动态图解时间轴")

            ReductionLottieSpeedControlView(
                speedIndex: speedIndex,
                speedOptions: speedOptions,
                showExpandedPills: stageWidth >= 480,
                palette: palette,
                fontScale: fontScale,
                onSelectSpeedIndex: onSelectSpeedIndex
            )
        }
        .frame(width: stageWidth, alignment: .center)
        .frame(maxWidth: .infinity, alignment: .center)
    }
}

private struct ReductionLottieSpeedControlView: View {
    let speedIndex: Int
    let speedOptions: [Double]
    let showExpandedPills: Bool
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let onSelectSpeedIndex: (Int) -> Void

    private func label(for speed: Double) -> String {
        if abs(speed - 0.5) < 0.01 { return "0.5×" }
        if abs(speed - 0.65) < 0.01 { return "0.65×" }
        return "1.0×"
    }

    var body: some View {
        let safeIdx = speedOptions.isEmpty ? 0 : (speedIndex % speedOptions.count)
        if showExpandedPills {
            HStack(spacing: 2) {
                ForEach(Array(speedOptions.enumerated()), id: \.offset) { idx, option in
                    let isSelected = safeIdx == idx
                    Button {
                        onSelectSpeedIndex(idx)
                    } label: {
                        Text(label(for: option))
                            .font(EditorialFonts.scaledCode(11, weight: isSelected ? .semibold : .medium, scale: fontScale).monospacedDigit())
                            .foregroundStyle(isSelected ? palette.accent : palette.secondaryInk)
                            .lineLimit(1)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(Capsule(style: .continuous).fill(isSelected ? palette.folio : Color.clear))
                            .contentShape(Capsule(style: .continuous))
                    }
                    .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.95, pressedOpacity: 0.88))
                }
            }
            .padding(3)
            .background(palette.linen, in: Capsule(style: .continuous))
            .frame(minHeight: EditorialMetrics.minTapTarget)
            .fixedSize(horizontal: true, vertical: false)
        } else {
            let currentLabel = speedOptions.isEmpty ? "1.0×" : label(for: speedOptions[safeIdx])
            Button {
                onSelectSpeedIndex(safeIdx + 1)
            } label: {
                Text(currentLabel)
                    .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.accent)
                    .lineLimit(1)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(palette.linen, in: Capsule(style: .continuous))
                    .frame(minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.95, pressedOpacity: 0.88))
            .fixedSize(horizontal: true, vertical: false)
        }
    }
}
