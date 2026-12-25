#if canImport(ActivityKit) && os(iOS)
import ActivityKit
import SwiftUI
import WidgetKit

// MARK: - Editorial Live Activity Palette (Pure Black Island + EditorialTheme Accents)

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
    let isDark: Bool

    // Dynamic Island pure-black instrument tokens
    static let islandIndigo = Color(liveActivityHex: 0x7C9BFF)
    static let islandGold = Color(liveActivityHex: 0xE6B85C)
    static let islandSage = Color(liveActivityHex: 0x3DC295)
    static let islandPureInk = Color(liveActivityHex: 0xFFFFFF)
    static let islandInk = Color(liveActivityHex: 0xECEDF0)
    static let islandSecondaryInk = Color(liveActivityHex: 0xA2AAB9)
    static let islandOnAccentInk = Color(liveActivityHex: 0x0A0C10)
    static let islandTrack = Color(liveActivityHex: 0xFFFFFF, alpha: 0.16)

    static func resolved(
        colorScheme: ColorScheme,
        contrast: ColorSchemeContrast
    ) -> LiveActivityPalette {
        let isHighContrast = (contrast == .increased)
        if colorScheme == .dark {
            // 墨夜 (#0D0F13) + Studio Indigo (#7C9BFF)
            return LiveActivityPalette(
                backgroundTint: Color(liveActivityHex: 0x0D0F13, alpha: 0.94),
                surfaceFill: Color(liveActivityHex: 0x1A1F2B),
                ink: Color(liveActivityHex: 0xFFFFFF),
                secondaryInk: isHighContrast ? Color(liveActivityHex: 0xDCE1EB) : Color(liveActivityHex: 0xB0B8C7),
                mutedInk: isHighContrast ? Color(liveActivityHex: 0xBDC5D4) : Color(liveActivityHex: 0x8A93A5),
                accent: isHighContrast ? Color(liveActivityHex: 0x9BB0FF) : Color(liveActivityHex: 0x7C9BFF),
                accentTint: Color(liveActivityHex: 0x7C9BFF, alpha: isHighContrast ? 0.30 : 0.20),
                accentHairline: Color(liveActivityHex: 0x7C9BFF, alpha: isHighContrast ? 0.58 : 0.36),
                sage: Color(liveActivityHex: 0x3DC295),
                sageTint: Color(liveActivityHex: 0x3DC295, alpha: isHighContrast ? 0.30 : 0.20),
                warmGold: Color(liveActivityHex: 0xE6B85C),
                warmGoldTint: Color(liveActivityHex: 0xE6B85C, alpha: isHighContrast ? 0.30 : 0.20),
                hairline: Color(liveActivityHex: 0xFFFFFF, alpha: isHighContrast ? 0.26 : 0.14),
                isDark: true
            )
        } else {
            // 柔白 (#FAF9F6) + Studio Indigo (#2B4ACB)
            return LiveActivityPalette(
                backgroundTint: Color(liveActivityHex: 0xFAF9F6, alpha: 0.96),
                surfaceFill: Color(liveActivityHex: 0xECEBE5),
                ink: Color(liveActivityHex: 0x16171B),
                secondaryInk: isHighContrast ? Color(liveActivityHex: 0x262933) : Color(liveActivityHex: 0x4E525E),
                mutedInk: isHighContrast ? Color(liveActivityHex: 0x3C404C) : Color(liveActivityHex: 0x626773),
                accent: isHighContrast ? Color(liveActivityHex: 0x1A328A) : Color(liveActivityHex: 0x2B4ACB),
                accentTint: Color(liveActivityHex: 0x2B4ACB, alpha: isHighContrast ? 0.20 : 0.12),
                accentHairline: Color(liveActivityHex: 0x2B4ACB, alpha: isHighContrast ? 0.46 : 0.28),
                sage: Color(liveActivityHex: 0x1B7A5E),
                sageTint: Color(liveActivityHex: 0x1B7A5E, alpha: isHighContrast ? 0.20 : 0.13),
                warmGold: Color(liveActivityHex: 0x9C6B14),
                warmGoldTint: Color(liveActivityHex: 0xB88220, alpha: isHighContrast ? 0.22 : 0.15),
                hairline: Color(liveActivityHex: 0x16171B, alpha: isHighContrast ? 0.22 : 0.11),
                isDark: false
            )
        }
    }

    static func islandAccent(for state: StudySessionAttributes.ContentState) -> Color {
        if state.isSessionCompleted {
            return islandSage
        }
        return state.sessionKind == .review ? islandGold : islandIndigo
    }

    static func keylineTint(for state: StudySessionAttributes.ContentState) -> Color {
        islandAccent(for: state)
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
        if isSessionCompleted {
            return 3
        }
        let safeTotal = max(1, totalCount)
        let ratio = Double(min(max(0, completedCount), safeTotal)) / Double(safeTotal)
        if completedCount <= 0 {
            return 0
        }
        return min(3, max(1, Int((ratio * 3.0).rounded(.up))))
    }

    /// Ultra-short 2-char Chinese label for narrow/landscape Compact Leading without ever clipping.
    var compactLeadingTitle: String {
        if isSessionCompleted {
            return "稳了"
        }
        switch sessionKind {
        case .review:
            return "复习"
        case .daily:
            let trimmed = stepShortTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return "精读" }
            return String(trimmed.prefix(2))
        }
    }

    var expandedStepPillTitle: String {
        if isSessionCompleted {
            return "全拿下"
        }
        switch sessionKind {
        case .daily:
            return stepShortTitle
        case .review:
            return "剩 \(remainingReviewCount) 项"
        }
    }

    var primaryActionTitle: String {
        if isSessionCompleted {
            return "看战绩"
        }
        return sessionKind == .review ? "继续刷卡" : "接着学"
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
                DynamicIslandExpandedRegion(.center) {
                    StudySessionExpandedCenterView(context: context)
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

// MARK: - Shared Static Progress Instruments (Zero Continuous Animation)

private struct CircularProgressRing: View {
    let progress: Double
    let activeColor: Color
    let trackColor: Color
    let lineWidth: CGFloat

    private var clampedProgress: CGFloat {
        CGFloat(min(max(progress, 0.0), 1.0))
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(trackColor, lineWidth: lineWidth)

            if clampedProgress > 0 {
                Circle()
                    .trim(from: 0, to: clampedProgress)
                    .stroke(
                        activeColor,
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
            }
        }
    }
}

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

private struct ContinuousProgressBar: View {
    let progress: Double
    let activeColor: Color
    let trackColor: Color
    let height: CGFloat

    private var clampedProgress: CGFloat {
        CGFloat(min(max(progress, 0.0), 1.0))
    }

    var body: some View {
        Capsule(style: .continuous)
            .fill(trackColor)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    let targetWidth = proxy.size.width * clampedProgress
                    if clampedProgress > 0 {
                        Capsule(style: .continuous)
                            .fill(activeColor)
                            .frame(width: min(proxy.size.width, max(targetWidth, height)))
                    }
                }
            }
            .clipShape(Capsule(style: .continuous))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("复习进度 \(Int((clampedProgress * 100).rounded()))%")
    }
}

// MARK: - Lock Screen & Banner Card (Editorial Craft × Duolingo Card)

private struct StudySessionLockScreenView: View {
    let context: ActivityViewContext<StudySessionAttributes>

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var palette: LiveActivityPalette {
        LiveActivityPalette.resolved(colorScheme: colorScheme, contrast: colorSchemeContrast)
    }

    private var systemActionTint: Color {
        if context.state.isSessionCompleted {
            return palette.sage
        }
        return context.state.sessionKind == .review ? palette.warmGold : palette.accent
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
        .fixedSize(horizontal: false, vertical: true)
        .transaction { transaction in
            if reduceMotion {
                transaction.animation = nil
            }
        }
        .activityBackgroundTint(palette.backgroundTint)
        .activitySystemActionForegroundColor(systemActionTint)
    }
}

private struct DailyLockScreenCard: View {
    let context: ActivityViewContext<StudySessionAttributes>
    let palette: LiveActivityPalette

    private var isDone: Bool {
        context.state.isSessionCompleted
    }

    private var activeTone: Color {
        isDone ? palette.sage : palette.accent
    }

    private var pillFill: Color {
        isDone ? palette.sageTint : palette.accentTint
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            // Header: tactile λ badge + chapter title + step pill
            HStack(alignment: .center, spacing: 9) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(pillFill)
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(activeTone.opacity(0.32), lineWidth: 0.75)

                    if isDone {
                        Image(systemName: "checkmark")
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundStyle(activeTone)
                    } else {
                        Text("λ")
                            .font(.system(size: 14.5, weight: .bold, design: .serif))
                            .foregroundStyle(activeTone)
                    }
                }
                .frame(width: 28, height: 28)

                Text("第 \(context.attributes.formattedChapterNumber) 章 · \(context.attributes.chapterTitle)")
                    .font(.system(size: 14.5, weight: .semibold, design: .serif))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 6)

                Text(context.state.expandedStepPillTitle)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(activeTone)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3.5)
                    .background(
                        Capsule(style: .continuous)
                            .fill(pillFill)
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(activeTone.opacity(0.30), lineWidth: 0.6)
                    )
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }

            // Progress: crisp 3-segment bar + monospaced step counter
            HStack(alignment: .center, spacing: 10) {
                ThreeSegmentProgressBar(
                    filledCount: context.state.filledDailySegments,
                    activeColor: activeTone,
                    trackColor: palette.hairline,
                    segmentHeight: 6
                )

                Text("\(context.state.completedCount)/\(context.state.totalCount)")
                    .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(isDone ? palette.sage : palette.ink)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }

            // Footer: 1-line headline + streak + quiet deep-link cue
            HStack(alignment: .center, spacing: 8) {
                Text(context.state.headline)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 6)

                if context.state.streakDays > 0 {
                    HStack(spacing: 3) {
                        Image(systemName: "flame.fill")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(palette.warmGold)
                        Text("连学 \(context.state.streakDays) 天")
                            .font(.system(size: 11.5, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(palette.mutedInk)
                    }
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                }

                HStack(spacing: 2) {
                    Text(context.state.primaryActionTitle)
                        .font(.system(size: 11.5, weight: .semibold))
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9.5, weight: .bold))
                }
                .foregroundStyle(activeTone)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            }
        }
    }
}

private struct ReviewLockScreenCard: View {
    let context: ActivityViewContext<StudySessionAttributes>
    let palette: LiveActivityPalette

    private var isDone: Bool {
        context.state.isSessionCompleted
    }

    private var badgeTone: Color {
        isDone ? palette.sage : palette.warmGold
    }

    private var badgeFill: Color {
        isDone ? palette.sageTint : palette.warmGoldTint
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            // Header: tactile review badge + title + remaining/completed capsule
            HStack(alignment: .center, spacing: 9) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(badgeFill)
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(badgeTone.opacity(0.32), lineWidth: 0.75)

                    Image(systemName: isDone ? "checkmark" : "rectangle.stack.fill")
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(badgeTone)
                }
                .frame(width: 28, height: 28)

                HStack(spacing: 5) {
                    Text("概念复习")
                        .font(.system(size: 14.5, weight: .semibold, design: .serif))
                        .foregroundStyle(palette.ink)
                    Text("· 趁热刷卡")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(palette.mutedInk)
                }
                .lineLimit(1)
                .truncationMode(.tail)

                Spacer(minLength: 6)

                Text(context.state.expandedStepPillTitle)
                    .font(.system(size: 11.5, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(badgeTone)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3.5)
                    .background(
                        Capsule(style: .continuous)
                            .fill(badgeFill)
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(badgeTone.opacity(0.30), lineWidth: 0.6)
                    )
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }

            // Progress: continuous ratio bar + monospaced reviewed/total tally
            HStack(alignment: .center, spacing: 10) {
                ContinuousProgressBar(
                    progress: context.state.progressFraction,
                    activeColor: badgeTone,
                    trackColor: palette.hairline,
                    height: 6
                )

                Text("\(context.state.completedCount)/\(max(1, context.state.totalCount))")
                    .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(isDone ? palette.sage : palette.ink)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }

            // Footer: current card headline + streak + quiet deep-link cue
            HStack(alignment: .center, spacing: 8) {
                Text(context.state.headline)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 6)

                if context.state.streakDays > 0 {
                    HStack(spacing: 3) {
                        Image(systemName: "flame.fill")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(palette.warmGold)
                        Text("\(context.state.streakDays)天")
                            .font(.system(size: 11.5, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(palette.mutedInk)
                    }
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                }

                HStack(spacing: 2) {
                    Text(context.state.primaryActionTitle)
                        .font(.system(size: 11.5, weight: .semibold))
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9.5, weight: .bold))
                }
                .foregroundStyle(badgeTone)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            }
        }
    }
}

// MARK: - Dynamic Island Minimal & Compact Presentations (Pure Black Instrument)

private struct StudySessionMinimalView: View {
    let context: ActivityViewContext<StudySessionAttributes>

    private var accent: Color {
        LiveActivityPalette.islandAccent(for: context.state)
    }

    var body: some View {
        ZStack {
            CircularProgressRing(
                progress: context.state.progressFraction,
                activeColor: accent,
                trackColor: LiveActivityPalette.islandTrack,
                lineWidth: 2.2
            )

            if context.state.isSessionCompleted {
                Image(systemName: "checkmark")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(LiveActivityPalette.islandSage)
            } else if context.state.sessionKind == .review {
                Image(systemName: "rectangle.stack.fill")
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(LiveActivityPalette.islandGold)
            } else {
                Text("λ")
                    .font(.system(size: 11.5, weight: .bold, design: .serif))
                    .foregroundStyle(LiveActivityPalette.islandIndigo)
            }
        }
        .frame(width: 22, height: 22)
        .accessibilityLabel(
            context.state.sessionKind == .review ? "概念复习进度" : "今日日课进度"
        )
    }
}

private struct StudySessionCompactLeadingView: View {
    let context: ActivityViewContext<StudySessionAttributes>

    private var accent: Color {
        LiveActivityPalette.islandAccent(for: context.state)
    }

    var body: some View {
        HStack(spacing: 4) {
            ZStack {
                Circle()
                    .fill(accent.opacity(0.24))

                if context.state.isSessionCompleted {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(LiveActivityPalette.islandSage)
                } else if context.state.sessionKind == .review {
                    Image(systemName: "rectangle.stack.fill")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(LiveActivityPalette.islandGold)
                } else {
                    Text("λ")
                        .font(.system(size: 11.5, weight: .bold, design: .serif))
                        .foregroundStyle(LiveActivityPalette.islandIndigo)
                }
            }
            .frame(width: 18, height: 18)

            Text(context.state.compactLeadingTitle)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(LiveActivityPalette.islandPureInk)
                .lineLimit(1)
                .minimumScaleFactor(0.80)
                .layoutPriority(1)
        }
        .padding(.leading, 2)
    }
}

private struct StudySessionCompactTrailingView: View {
    let context: ActivityViewContext<StudySessionAttributes>

    private var accent: Color {
        LiveActivityPalette.islandAccent(for: context.state)
    }

    var body: some View {
        HStack(spacing: 4) {
            if context.state.sessionKind == .review {
                if context.state.isSessionCompleted {
                    Text("\(context.state.completedCount)/\(max(1, context.state.totalCount))")
                        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(LiveActivityPalette.islandSage)
                        .lineLimit(1)
                        .minimumScaleFactor(0.80)
                        .layoutPriority(1)
                } else {
                    Text("\(context.state.remainingReviewCount)")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(LiveActivityPalette.islandGold)
                        .lineLimit(1)
                        .minimumScaleFactor(0.80)
                        .layoutPriority(1)
                }
            } else {
                Text("\(context.state.completedCount)/\(max(1, context.state.totalCount))")
                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(
                        context.state.isSessionCompleted
                            ? LiveActivityPalette.islandSage
                            : LiveActivityPalette.islandPureInk
                    )
                    .lineLimit(1)
                    .minimumScaleFactor(0.80)
                    .layoutPriority(1)
            }

            CircularProgressRing(
                progress: context.state.progressFraction,
                activeColor: accent,
                trackColor: LiveActivityPalette.islandTrack,
                lineWidth: 2.0
            )
            .frame(width: 14, height: 14)
        }
        .padding(.trailing, 2)
    }
}

// MARK: - Dynamic Island Expanded Regions (44pt Corner-Safe 4-Region Architecture)

/// Top-left region flanking TrueDepth camera: concentric 32×32 circular brand badge inset safely inside 44pt corner.
private struct StudySessionExpandedLeadingView: View {
    let context: ActivityViewContext<StudySessionAttributes>

    private var accent: Color {
        LiveActivityPalette.islandAccent(for: context.state)
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(accent.opacity(0.20))
            Circle()
                .strokeBorder(accent.opacity(0.45), lineWidth: 0.75)

            if context.state.isSessionCompleted {
                Image(systemName: "checkmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(LiveActivityPalette.islandSage)
            } else if context.state.sessionKind == .review {
                Image(systemName: "rectangle.stack.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(LiveActivityPalette.islandGold)
            } else {
                Text("λ")
                    .font(.system(size: 17, weight: .bold, design: .serif))
                    .foregroundStyle(LiveActivityPalette.islandIndigo)
            }
        }
        .frame(width: 32, height: 32)
        .padding(.leading, 8)
        .padding(.top, 6)
    }
}

/// Top-right region flanking TrueDepth camera: concentric 32×32 circular gauge inset safely inside 44pt corner.
private struct StudySessionExpandedTrailingView: View {
    let context: ActivityViewContext<StudySessionAttributes>

    private var accent: Color {
        LiveActivityPalette.islandAccent(for: context.state)
    }

    var body: some View {
        ZStack {
            CircularProgressRing(
                progress: context.state.progressFraction,
                activeColor: accent,
                trackColor: LiveActivityPalette.islandTrack,
                lineWidth: 2.8
            )

            if context.state.sessionKind == .review {
                if context.state.isSessionCompleted {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(LiveActivityPalette.islandSage)
                } else {
                    Text("\(context.state.remainingReviewCount)")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(LiveActivityPalette.islandGold)
                        .lineLimit(1)
                        .minimumScaleFactor(0.70)
                        .padding(.horizontal, 3)
                }
            } else {
                Text("\(context.state.completedCount)/\(max(1, context.state.totalCount))")
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(
                        context.state.isSessionCompleted
                            ? LiveActivityPalette.islandSage
                            : LiveActivityPalette.islandPureInk
                    )
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .padding(.horizontal, 2)
            }
        }
        .frame(width: 32, height: 32)
        .padding(.trailing, 8)
        .padding(.top, 6)
    }
}

/// Center region directly below TrueDepth camera: full safe width for chapter/review title + status pill.
private struct StudySessionExpandedCenterView: View {
    let context: ActivityViewContext<StudySessionAttributes>

    private var accent: Color {
        LiveActivityPalette.islandAccent(for: context.state)
    }

    private var titleText: String {
        if context.state.sessionKind == .review {
            return "概念复习 · 趁热刷卡"
        }
        return "第 \(context.attributes.formattedChapterNumber) 章 · \(context.attributes.chapterTitle)"
    }

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            Text(titleText)
                .font(.system(size: 14, weight: .semibold, design: .serif))
                .foregroundStyle(LiveActivityPalette.islandPureInk)
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: 4)

            Text(context.state.expandedStepPillTitle)
                .font(.system(size: 11, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(accent)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    Capsule(style: .continuous)
                        .fill(accent.opacity(0.20))
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(accent.opacity(0.42), lineWidth: 0.6)
                )
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 10)
        .padding(.top, 2)
    }
}

/// Bottom region: full-width visual progress bar + 1-line headline + high-contrast deep-link CTA pill.
private struct StudySessionExpandedBottomView: View {
    let context: ActivityViewContext<StudySessionAttributes>

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var accent: Color {
        LiveActivityPalette.islandAccent(for: context.state)
    }

    private var metadataLine: String {
        if context.state.sessionKind == .review {
            let tally = "已刷 \(context.state.completedCount)/\(max(1, context.state.totalCount))"
            if context.state.streakDays > 0 {
                return "\(tally) · 连学 \(context.state.streakDays) 天"
            }
            return tally
        } else {
            if context.state.streakDays > 0 {
                return "连学 \(context.state.streakDays) 天 · 手感在线"
            }
            return "今日三步微课 · \(context.state.completedCount)/\(max(1, context.state.totalCount))"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            if context.state.sessionKind == .review {
                ContinuousProgressBar(
                    progress: context.state.progressFraction,
                    activeColor: accent,
                    trackColor: LiveActivityPalette.islandTrack,
                    height: 5
                )
            } else {
                ThreeSegmentProgressBar(
                    filledCount: context.state.filledDailySegments,
                    activeColor: accent,
                    trackColor: LiveActivityPalette.islandTrack,
                    segmentHeight: 5
                )
            }

            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(context.state.headline)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(LiveActivityPalette.islandInk)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    Text(metadataLine)
                        .font(.system(size: 10.5, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(LiveActivityPalette.islandSecondaryInk)
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                if let destination = context.state.resolvedDeepLinkURL {
                    Link(destination: destination) {
                        Text(context.state.primaryActionTitle)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(LiveActivityPalette.islandOnAccentInk)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(accent)
                            )
                    }
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 4)
        .padding(.bottom, 6)
        .transaction { transaction in
            if reduceMotion {
                transaction.animation = nil
            }
        }
    }
}
#endif
