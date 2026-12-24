#if canImport(ActivityKit) && os(iOS)
import ActivityKit
import SwiftUI
import WidgetKit

// MARK: - Editorial Live Activity Palette (2+1 Studio Indigo + Warm Gold / Sage)

private struct LiveActivityPalette: Sendable {
    let backgroundTint: Color
    let surfaceFill: Color
    let ink: Color
    let secondaryInk: Color
    let mutedInk: Color
    let accent: Color
    let accentTint: Color
    let accentHairline: Color
    let sage: Color
    let sageTint: Color
    let warmGold: Color
    let warmGoldTint: Color
    let hairline: Color

    static let islandIndigo = Color(liveActivityHex: 0x7C9BFF)
    static let islandGold = Color(liveActivityHex: 0xE6B85C)
    static let islandSage = Color(liveActivityHex: 0x3DC295)
    static let islandInk = Color(liveActivityHex: 0xECEDF0)
    static let islandSecondaryInk = Color(liveActivityHex: 0xA2AAB9)
    static let islandTrack = Color(liveActivityHex: 0xECEDF0, alpha: 0.16)

    static func resolved(
        colorScheme: ColorScheme,
        contrast: ColorSchemeContrast
    ) -> LiveActivityPalette {
        let isHighContrast = (contrast == .increased)
        if colorScheme == .dark {
            // 墨夜 (#0D0F13) + Studio Indigo (#7C9BFF)
            return LiveActivityPalette(
                backgroundTint: Color(liveActivityHex: 0x0D0F13, alpha: 0.92),
                surfaceFill: Color(liveActivityHex: 0x1A1F2B),
                ink: Color(liveActivityHex: 0xECEDF0),
                secondaryInk: isHighContrast ? Color(liveActivityHex: 0xD2D8E3) : Color(liveActivityHex: 0xA2AAB9),
                mutedInk: isHighContrast ? Color(liveActivityHex: 0xB4BCCB) : Color(liveActivityHex: 0x848C9E),
                accent: isHighContrast ? Color(liveActivityHex: 0x99ADFF) : Color(liveActivityHex: 0x7C9BFF),
                accentTint: Color(liveActivityHex: 0x7C9BFF, alpha: isHighContrast ? 0.28 : 0.18),
                accentHairline: Color(liveActivityHex: 0x7C9BFF, alpha: isHighContrast ? 0.56 : 0.34),
                sage: Color(liveActivityHex: 0x3DC295),
                sageTint: Color(liveActivityHex: 0x3DC295, alpha: 0.18),
                warmGold: Color(liveActivityHex: 0xE6B85C),
                warmGoldTint: Color(liveActivityHex: 0xE6B85C, alpha: 0.18),
                hairline: Color(liveActivityHex: 0xECEDF0, alpha: isHighContrast ? 0.24 : 0.12)
            )
        } else {
            // 柔白 (#FAF9F6) + Studio Indigo (#2B4ACB)
            return LiveActivityPalette(
                backgroundTint: Color(liveActivityHex: 0xFAF9F6, alpha: 0.94),
                surfaceFill: Color(liveActivityHex: 0xECEBE5),
                ink: Color(liveActivityHex: 0x16171B),
                secondaryInk: isHighContrast ? Color(liveActivityHex: 0x2D303A) : Color(liveActivityHex: 0x545863),
                mutedInk: isHighContrast ? Color(liveActivityHex: 0x454954) : Color(liveActivityHex: 0x646975),
                accent: isHighContrast ? Color(liveActivityHex: 0x1A328A) : Color(liveActivityHex: 0x2B4ACB),
                accentTint: Color(liveActivityHex: 0x2B4ACB, alpha: isHighContrast ? 0.18 : 0.11),
                accentHairline: Color(liveActivityHex: 0x2B4ACB, alpha: isHighContrast ? 0.44 : 0.26),
                sage: Color(liveActivityHex: 0x1B7A5E),
                sageTint: Color(liveActivityHex: 0x1B7A5E, alpha: 0.12),
                warmGold: Color(liveActivityHex: 0x9C6B14),
                warmGoldTint: Color(liveActivityHex: 0xB88220, alpha: 0.14),
                hairline: Color(liveActivityHex: 0x16171B, alpha: isHighContrast ? 0.22 : 0.10)
            )
        }
    }

    static func keylineTint(for state: StudySessionAttributes.ContentState) -> Color {
        if state.isCompleted {
            return islandSage
        }
        return state.sessionKind == .review ? islandGold : islandIndigo
    }
}

private extension Color {
    init(liveActivityHex hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}

private extension StudySessionAttributes.ContentState {
    var resolvedDeepLinkURL: URL? {
        if let url = URL(string: deepLinkURLString) {
            return url
        }
        switch sessionKind {
        case .daily:
            return URL(string: "haskelllearning://daily?source=liveactivity")
        case .review:
            return URL(string: "haskelllearning://review?source=liveactivity")
        }
    }

    var filledDailySegments: Int {
        if isCompleted {
            return 3
        }
        let safeTotal = max(1, totalCount)
        let ratio = Double(min(max(0, completedCount), safeTotal)) / Double(safeTotal)
        if completedCount <= 0 {
            return 0
        }
        return min(3, max(1, Int((ratio * 3.0).rounded(.up))))
    }

    var isReviewFinished: Bool {
        isCompleted || remainingReviewCount <= 0
    }
}

// MARK: - Live Activity Widget Definition

public struct StudySessionLiveActivity: Widget {
    public init() {}

    public var body: some WidgetConfiguration {
        ActivityConfiguration(for: StudySessionAttributes.self) { context in
            StudySessionLockScreenView(context: context)
                .widgetURL(context.state.resolvedDeepLinkURL)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    StudySessionExpandedLeadingView(context: context)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    StudySessionExpandedTrailingView(context: context)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    StudySessionExpandedBottomView(context: context)
                }
            } compactLeading: {
                StudySessionCompactLeadingView(context: context)
            } compactTrailing: {
                StudySessionCompactTrailingView(context: context)
            } minimal: {
                StudySessionMinimalView(context: context)
            }
            .widgetURL(context.state.resolvedDeepLinkURL)
            .keylineTint(LiveActivityPalette.keylineTint(for: context.state))
        }
    }
}

// MARK: - Shared 3-Segment Static Progress Bar (Zero Continuous Animation)

private struct ThreeSegmentProgressBar: View {
    let filledCount: Int
    let activeColor: Color
    let trackColor: Color
    let segmentHeight: CGFloat

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<3, id: \.self) { index in
                Capsule(style: .continuous)
                    .fill(index < filledCount ? activeColor : trackColor)
                    .frame(height: segmentHeight)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("日课进度 \(filledCount) / 3")
    }
}

// MARK: - Lock Screen & Banner Card (iPhone without Dynamic Island & iPad)

private struct StudySessionLockScreenView: View {
    let context: ActivityViewContext<StudySessionAttributes>

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var palette: LiveActivityPalette {
        LiveActivityPalette.resolved(colorScheme: colorScheme, contrast: colorSchemeContrast)
    }

    var body: some View {
        Group {
            if context.state.sessionKind == .review {
                ReviewLockScreenCard(context: context, palette: palette)
            } else {
                DailyLockScreenCard(context: context, palette: palette)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .transaction { transaction in
            if reduceMotion {
                transaction.animation = nil
            }
        }
        .activityBackgroundTint(palette.backgroundTint)
        .activitySystemActionForegroundColor(
            context.state.sessionKind == .review ? palette.warmGold : palette.accent
        )
    }
}

private struct DailyLockScreenCard: View {
    let context: ActivityViewContext<StudySessionAttributes>
    let palette: LiveActivityPalette

    private var activeTone: Color {
        context.state.isCompleted ? palette.sage : palette.accent
    }

    private var pillFill: Color {
        context.state.isCompleted ? palette.sageTint : palette.accentTint
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Header: λ badge + chapter + step pill
            HStack(alignment: .center, spacing: 8) {
                Text("λ")
                    .font(.system(size: 13, weight: .bold, design: .serif))
                    .foregroundStyle(activeTone)
                    .frame(width: 24, height: 24)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(pillFill)
                    )

                Text("第 \(context.attributes.formattedChapterNumber) 章 · \(context.attributes.chapterTitle)")
                    .font(.system(size: 14, weight: .semibold, design: .serif))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 6)

                Text(context.state.stepShortTitle)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(activeTone)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        Capsule(style: .continuous)
                            .fill(pillFill)
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(activeTone.opacity(0.28), lineWidth: 0.5)
                    )
                    .lineLimit(1)
            }

            // Progress: 3-segment static bar + count
            HStack(alignment: .center, spacing: 10) {
                ThreeSegmentProgressBar(
                    filledCount: context.state.filledDailySegments,
                    activeColor: activeTone,
                    trackColor: palette.hairline,
                    segmentHeight: 5
                )

                Text("\(context.state.completedCount)/\(context.state.totalCount)")
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
            }

            // Footer: 1-line headline + calm streak indicator
            HStack(alignment: .center, spacing: 8) {
                Text(context.state.headline)
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 6)

                if context.state.streakDays > 0 {
                    Text("连续 \(context.state.streakDays) 天")
                        .font(.system(size: 11.5, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(palette.mutedInk)
                        .lineLimit(1)
                }
            }
        }
    }
}

private struct ReviewLockScreenCard: View {
    let context: ActivityViewContext<StudySessionAttributes>
    let palette: LiveActivityPalette

    private var badgeTone: Color {
        context.state.isReviewFinished ? palette.sage : palette.warmGold
    }

    private var badgeFill: Color {
        context.state.isReviewFinished ? palette.sageTint : palette.warmGoldTint
    }

    private var badgeText: String {
        context.state.isReviewFinished ? "已完成" : "剩 \(context.state.remainingReviewCount) 项"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Header: review icon + "概念复习" + remaining badge
            HStack(alignment: .center, spacing: 8) {
                Image(systemName: context.state.isReviewFinished ? "checkmark.circle.fill" : "rectangle.stack.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(badgeTone)
                    .frame(width: 24, height: 24)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(badgeFill)
                    )

                Text("概念复习")
                    .font(.system(size: 14, weight: .semibold, design: .serif))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)

                Spacer(minLength: 6)

                Text(badgeText)
                    .font(.system(size: 11.5, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(badgeTone)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        Capsule(style: .continuous)
                            .fill(badgeFill)
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(badgeTone.opacity(0.28), lineWidth: 0.5)
                    )
                    .lineLimit(1)
            }

            // Current card front title (1-line, truncated cleanly) + session tally
            HStack(alignment: .center, spacing: 8) {
                Text(context.state.headline)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 6)

                if context.state.totalCount > 0 {
                    Text("\(context.state.completedCount)/\(context.state.totalCount)")
                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(palette.mutedInk)
                        .lineLimit(1)
                }
            }
        }
    }
}

// MARK: - Dynamic Island Compact & Minimal Views

private struct StudySessionCompactLeadingView: View {
    let context: ActivityViewContext<StudySessionAttributes>

    var body: some View {
        if context.state.sessionKind == .review {
            HStack(spacing: 4) {
                Image(systemName: "rectangle.stack.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(
                        context.state.isReviewFinished
                            ? LiveActivityPalette.islandSage
                            : LiveActivityPalette.islandGold
                    )
                Text("复习")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(LiveActivityPalette.islandInk)
                    .lineLimit(1)
            }
            .padding(.leading, 2)
        } else {
            HStack(spacing: 3) {
                Text("λ")
                    .font(.system(size: 13, weight: .bold, design: .serif))
                    .foregroundStyle(
                        context.state.isCompleted
                            ? LiveActivityPalette.islandGold
                            : LiveActivityPalette.islandIndigo
                    )
                Text(context.state.stepShortTitle)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(LiveActivityPalette.islandInk)
                    .lineLimit(1)
            }
            .padding(.leading, 2)
        }
    }
}

private struct StudySessionCompactTrailingView: View {
    let context: ActivityViewContext<StudySessionAttributes>

    var body: some View {
        if context.state.sessionKind == .review {
            if context.state.isReviewFinished {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(LiveActivityPalette.islandSage)
                    .padding(.trailing, 2)
            } else {
                Text("\(context.state.remainingReviewCount)")
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(LiveActivityPalette.islandGold)
                    .lineLimit(1)
                    .padding(.trailing, 2)
            }
        } else {
            Text("\(context.state.completedCount)/\(context.state.totalCount)")
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(
                    context.state.isCompleted
                        ? LiveActivityPalette.islandSage
                        : LiveActivityPalette.islandInk
                )
                .lineLimit(1)
                .padding(.trailing, 2)
        }
    }
}

private struct StudySessionMinimalView: View {
    let context: ActivityViewContext<StudySessionAttributes>

    var body: some View {
        if context.state.sessionKind == .review {
            if context.state.isReviewFinished {
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(LiveActivityPalette.islandSage)
            } else {
                Text("\(context.state.remainingReviewCount)")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(LiveActivityPalette.islandGold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        } else {
            if context.state.isCompleted {
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(LiveActivityPalette.islandSage)
            } else {
                Text("λ")
                    .font(.system(size: 14, weight: .bold, design: .serif))
                    .foregroundStyle(LiveActivityPalette.islandIndigo)
            }
        }
    }
}

// MARK: - Dynamic Island Expanded Regions

private struct StudySessionExpandedLeadingView: View {
    let context: ActivityViewContext<StudySessionAttributes>

    var body: some View {
        if context.state.sessionKind == .review {
            HStack(spacing: 6) {
                Image(systemName: "rectangle.stack.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(
                        context.state.isReviewFinished
                            ? LiveActivityPalette.islandSage
                            : LiveActivityPalette.islandGold
                    )
                Text("概念复习")
                    .font(.system(size: 14, weight: .semibold, design: .serif))
                    .foregroundStyle(LiveActivityPalette.islandInk)
                    .lineLimit(1)
            }
            .padding(.top, 2)
        } else {
            VStack(alignment: .leading, spacing: 2) {
                Text("第 \(context.attributes.formattedChapterNumber) 章")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(
                        context.state.isCompleted
                            ? LiveActivityPalette.islandSage
                            : LiveActivityPalette.islandIndigo
                    )
                    .lineLimit(1)

                Text(context.attributes.chapterTitle)
                    .font(.system(size: 13.5, weight: .semibold, design: .serif))
                    .foregroundStyle(LiveActivityPalette.islandInk)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
    }
}

private struct StudySessionExpandedTrailingView: View {
    let context: ActivityViewContext<StudySessionAttributes>

    var body: some View {
        if context.state.sessionKind == .review {
            Text(context.state.isReviewFinished ? "已完成" : "剩 \(context.state.remainingReviewCount) 项")
                .font(.system(size: 12, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(
                    context.state.isReviewFinished
                        ? LiveActivityPalette.islandSage
                        : LiveActivityPalette.islandGold
                )
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    Capsule(style: .continuous)
                        .fill(
                            (context.state.isReviewFinished
                                ? LiveActivityPalette.islandSage
                                : LiveActivityPalette.islandGold).opacity(0.18)
                        )
                )
                .lineLimit(1)
                .padding(.top, 2)
        } else {
            VStack(alignment: .trailing, spacing: 4) {
                Text("\(context.state.completedCount)/\(context.state.totalCount)")
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(LiveActivityPalette.islandInk)
                    .lineLimit(1)

                ThreeSegmentProgressBar(
                    filledCount: context.state.filledDailySegments,
                    activeColor: context.state.isCompleted
                        ? LiveActivityPalette.islandSage
                        : LiveActivityPalette.islandIndigo,
                    trackColor: LiveActivityPalette.islandTrack,
                    segmentHeight: 4
                )
                .frame(width: 56)
            }
        }
    }
}

private struct StudySessionExpandedBottomView: View {
    let context: ActivityViewContext<StudySessionAttributes>

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var ctaTitle: String {
        context.state.sessionKind == .review ? "继续复习" : "继续"
    }

    private var ctaTint: Color {
        if context.state.isCompleted {
            return LiveActivityPalette.islandSage
        }
        return context.state.sessionKind == .review
            ? LiveActivityPalette.islandGold
            : LiveActivityPalette.islandIndigo
    }

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(context.state.headline)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(LiveActivityPalette.islandInk)
                    .lineLimit(1)
                    .truncationMode(.tail)

                if context.state.sessionKind == .daily && context.state.streakDays > 0 {
                    Text("连续 \(context.state.streakDays) 天")
                        .font(.system(size: 10.5, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(LiveActivityPalette.islandSecondaryInk)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 6)

            if let destination = context.state.resolvedDeepLinkURL {
                Link(destination: destination) {
                    Text(ctaTitle)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(ctaTint)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(ctaTint.opacity(0.20))
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(ctaTint.opacity(0.40), lineWidth: 0.5)
                        )
                }
                .lineLimit(1)
            }
        }
        .padding(.top, 4)
        .transaction { transaction in
            if reduceMotion {
                transaction.animation = nil
            }
        }
    }
}
#endif
