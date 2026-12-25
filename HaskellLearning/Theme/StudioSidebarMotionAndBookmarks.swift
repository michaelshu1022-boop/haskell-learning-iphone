import SwiftUI

// MARK: - Wave 29 Unified Sidebar Motion Primitives (Rail, Pure-GPU Pulse, Filter Settle)

/// Constant-topology `2.5×18pt` sidebar selection rail that blooms vertically (`scaleY: 0.2→1.0`)
/// with a crisp `spring(0.28, 0.84)` — zero structural insert/remove churn across all 5 sidebars.
public struct StudioSidebarSelectionRail: View {
    @Environment(\.editorialPalette) private var palette

    public let isSelected: Bool
    public let reduceMotion: Bool
    public var accentColor: Color?

    public init(
        isSelected: Bool,
        reduceMotion: Bool = false,
        accentColor: Color? = nil
    ) {
        self.isSelected = isSelected
        self.reduceMotion = reduceMotion
        self.accentColor = accentColor
    }

    public var body: some View {
        Capsule(style: .continuous)
            .fill(accentColor ?? palette.accent)
            .frame(width: 2.5, height: 18)
            .scaleEffect(x: 1.0, y: isSelected ? 1.0 : 0.2, anchor: .center)
            .opacity(isSelected ? 1.0 : 0.0)
            .animation(
                reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.84),
                value: isSelected
            )
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct StudioSidebarPulseKeyframe {
    var innerScale: CGFloat = 0.65
    var innerOpacity: Double = 0.0
    var outerScale: CGFloat = 0.82
    var outerOpacity: Double = 0.0
}

/// Unified one-shot ~280ms pure-GPU dual-ring selection pulse (0% idle CPU, zero Lottie overhead).
public struct StudioSidebarSelectPulse: View {
    @Environment(\.editorialPalette) private var palette

    public let trigger: Int
    public let reduceMotion: Bool
    public var accentColor: Color?
    public var baseSize: CGFloat

    public init(
        trigger: Int,
        reduceMotion: Bool = false,
        accentColor: Color? = nil,
        baseSize: CGFloat = 9
    ) {
        self.trigger = trigger
        self.reduceMotion = reduceMotion
        self.accentColor = accentColor
        self.baseSize = baseSize
    }

    public var body: some View {
        let color = accentColor ?? palette.accent
        let effectiveTrigger = reduceMotion ? 0 : trigger

        ZStack {
            Circle()
                .strokeBorder(color, lineWidth: 1.1)
                .frame(width: baseSize, height: baseSize)
                .keyframeAnimator(
                    initialValue: StudioSidebarPulseKeyframe(),
                    trigger: effectiveTrigger
                ) { view, frame in
                    view
                        .scaleEffect(frame.innerScale)
                        .opacity(frame.innerOpacity)
                } keyframes: { _ in
                    KeyframeTrack(\.innerScale) {
                        CubicKeyframe(1.92, duration: 0.26)
                    }
                    KeyframeTrack(\.innerOpacity) {
                        LinearKeyframe(0.56, duration: 0.045)
                        CubicKeyframe(0.0, duration: 0.215)
                    }
                }

            Circle()
                .strokeBorder(color, lineWidth: 0.75)
                .frame(width: baseSize, height: baseSize)
                .keyframeAnimator(
                    initialValue: StudioSidebarPulseKeyframe(),
                    trigger: effectiveTrigger
                ) { view, frame in
                    view
                        .scaleEffect(frame.outerScale)
                        .opacity(frame.outerOpacity)
                } keyframes: { _ in
                    KeyframeTrack(\.outerScale) {
                        LinearKeyframe(0.82, duration: 0.035)
                        CubicKeyframe(2.15, duration: 0.245)
                    }
                    KeyframeTrack(\.outerOpacity) {
                        LinearKeyframe(0.0, duration: 0.035)
                        LinearKeyframe(0.30, duration: 0.045)
                        CubicKeyframe(0.0, duration: 0.20)
                    }
                }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct StudioSidebarFilterSettleKeyframe {
    var opacity: Double = 1.0
    var offsetY: CGFloat = 0.0
}

/// Reusable pure-GPU 240ms editorial cross-fade (`0.78→1.0`) + `4pt` vertical spring settle
/// when switching sidebar filter chips, categories, or scopes (0% idle CPU after completion).
public struct StudioSidebarFilterSettleModifier<Trigger: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var envReduceMotion

    public let trigger: Trigger
    public let reduceMotion: Bool

    @State private var settleNonce: Int = 0

    public init(trigger: Trigger, reduceMotion: Bool = false) {
        self.trigger = trigger
        self.reduceMotion = reduceMotion
    }

    public func body(content: Content) -> some View {
        let disabled = reduceMotion || envReduceMotion

        content
            .keyframeAnimator(
                initialValue: StudioSidebarFilterSettleKeyframe(),
                trigger: disabled ? 0 : settleNonce
            ) { view, frame in
                view
                    .opacity(frame.opacity)
                    .offset(y: frame.offsetY)
            } keyframes: { _ in
                KeyframeTrack(\.opacity) {
                    LinearKeyframe(0.78, duration: 0.016)
                    CubicKeyframe(1.0, duration: 0.20)
                }
                KeyframeTrack(\.offsetY) {
                    LinearKeyframe(4.0, duration: 0.016)
                    SpringKeyframe(0.0, duration: 0.24, spring: Spring(response: 0.24, dampingRatio: 0.88))
                }
            }
            .onChange(of: trigger) { _, _ in
                guard !disabled else { return }
                settleNonce &+= 1
            }
    }
}

public extension View {
    /// Applies the unified pure-GPU 240ms sidebar filter settle whenever `trigger` changes.
    func studioSidebarFilterSettle<Trigger: Equatable>(
        trigger: Trigger,
        reduceMotion: Bool = false
    ) -> some View {
        modifier(StudioSidebarFilterSettleModifier(trigger: trigger, reduceMotion: reduceMotion))
    }
}

// MARK: - Wave 29 Unified Signature Bookmark System (`精读` & `Hackage`)

/// Shared bookmark choreography tokens (`scale 1.28→0.90→1.05→1.0`, `rotation -8°→+4°→0°`, 0.30s).
public enum StudioBookmarkMotion {
    public static let duration: Double = 0.30
    public static let peakScale: CGFloat = 1.28
    public static let squashScale: CGFloat = 0.90
    public static let settleScale: CGFloat = 1.05
    public static let leftTiltDegrees: Double = -8.0
    public static let rightTiltDegrees: Double = 4.0
    public static let stateSpring: Animation = .spring(response: 0.28, dampingFraction: 0.80)
}

private struct StudioBookmarkPopKeyframe {
    var scale: CGFloat = 1.0
    var rotationDegrees: Double = 0.0
}

private struct StudioBookmarkPopModifier: ViewModifier {
    let trigger: Int
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        content.keyframeAnimator(
            initialValue: StudioBookmarkPopKeyframe(),
            trigger: reduceMotion ? 0 : trigger
        ) { view, frame in
            view
                .scaleEffect(frame.scale)
                .rotationEffect(.degrees(frame.rotationDegrees))
        } keyframes: { _ in
            KeyframeTrack(\.scale) {
                CubicKeyframe(StudioBookmarkMotion.peakScale, duration: 0.09)
                CubicKeyframe(StudioBookmarkMotion.squashScale, duration: 0.08)
                CubicKeyframe(StudioBookmarkMotion.settleScale, duration: 0.07)
                CubicKeyframe(1.0, duration: 0.06)
            }
            KeyframeTrack(\.rotationDegrees) {
                CubicKeyframe(StudioBookmarkMotion.leftTiltDegrees, duration: 0.09)
                CubicKeyframe(StudioBookmarkMotion.rightTiltDegrees, duration: 0.08)
                CubicKeyframe(0.0, duration: 0.13)
            }
        }
    }
}

public extension View {
    /// Applies the unified 4-keyframe pure-GPU bookmark pop + tilt (`0.30s`) whenever `trigger` increments.
    func studioBookmarkPop(trigger: Int, reduceMotion: Bool = false) -> some View {
        modifier(StudioBookmarkPopModifier(trigger: trigger, reduceMotion: reduceMotion))
    }
}

/// Unified bookmark HUD helper guaranteeing `.vermilion` tone, `bookmark.fill` on add, and `bookmark.slash` on remove.
@MainActor
public enum StudioBookmarkFeedback {
    public static func showHud(
        store: AppStateStore,
        isBookmarked: Bool,
        addedMessage: String = "已加入收藏",
        removedMessage: String = "已取消收藏",
        badge: String? = nil
    ) {
        store.showHud(
            icon: isBookmarked ? "bookmark.fill" : "bookmark.slash",
            message: isBookmarked ? addedMessage : removedMessage,
            badge: badge,
            tone: .vermilion
        )
    }
}

/// Shared vermilion bookmark glyph with pure-GPU 4-keyframe pop+tilt on `false → true` (for Reader & Hackage sidebar rows).
public struct StudioBookmarkGlyph: View {
    @Environment(\.editorialPalette) private var palette

    public let isBookmarked: Bool
    public var size: CGFloat
    public var reduceMotion: Bool
    public var showWhenUnbookmarked: Bool
    public var bounceTrigger: Int

    @State private var popNonce: Int = 0

    public init(
        isBookmarked: Bool = true,
        size: CGFloat = 11,
        reduceMotion: Bool = false,
        showWhenUnbookmarked: Bool = false,
        bounceTrigger: Int = 0
    ) {
        self.isBookmarked = isBookmarked
        self.size = size
        self.reduceMotion = reduceMotion
        self.showWhenUnbookmarked = showWhenUnbookmarked
        self.bounceTrigger = bounceTrigger
    }

    public var body: some View {
        if isBookmarked || showWhenUnbookmarked {
            Image(systemName: isBookmarked ? "bookmark.fill" : "bookmark")
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(isBookmarked ? palette.vermilion : palette.secondaryInk)
                .contentTransition(.symbolEffect(.replace))
                .symbolEffectsRemoved(reduceMotion)
                .studioBookmarkPop(trigger: popNonce &+ bounceTrigger, reduceMotion: reduceMotion)
                .onChange(of: isBookmarked) { oldValue, newValue in
                    if !oldValue && newValue {
                        popNonce &+= 1
                    }
                }
                .accessibilityHidden(true)
        }
    }
}

/// Presentation style for `StudioBookmarkButton`.
public enum StudioBookmarkButtonStyle: Equatable, Sendable {
    /// `36×36pt` circle inside a `44×44pt` HIG hit target (Hackage detail headers).
    case circle
    /// Compact capsule pill with label (Reader folio popover).
    case pill(title: String)
}

/// Unified vermilion bookmark button with 4-keyframe pop+tilt on `false → true`, `.symbolEffect(.replace)`,
/// and built-in `StudioHaptics.tap()`.
public struct StudioBookmarkButton: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var envReduceMotion

    public let isBookmarked: Bool
    public let style: StudioBookmarkButtonStyle
    public var accessibilityItemName: String?
    public var reduceMotion: Bool?
    public let action: () -> Void

    @State private var popNonce: Int = 0

    public init(
        isBookmarked: Bool,
        style: StudioBookmarkButtonStyle = .circle,
        accessibilityItemName: String? = nil,
        reduceMotion: Bool? = nil,
        action: @escaping () -> Void
    ) {
        self.isBookmarked = isBookmarked
        self.style = style
        self.accessibilityItemName = accessibilityItemName
        self.reduceMotion = reduceMotion
        self.action = action
    }

    private var resolvedAccessibilityLabel: String {
        if let name = accessibilityItemName, !name.isEmpty {
            return isBookmarked ? "取消收藏 \(name)" : "收藏 \(name)"
        }
        switch style {
        case .circle:
            return isBookmarked ? "取消收藏" : "收藏"
        case .pill(let title):
            return title
        }
    }

    public var body: some View {
        let effectiveReduceMotion = reduceMotion ?? envReduceMotion
        let toggleSpring: Animation? = effectiveReduceMotion ? nil : StudioBookmarkMotion.stateSpring
        let activeBorder = palette.vermilion.opacity(palette.isHighContrast ? 0.72 : 0.34)

        Button {
            StudioHaptics.tap()
            action()
        } label: {
            switch style {
            case .circle:
                Image(systemName: isBookmarked ? "bookmark.fill" : "bookmark")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(isBookmarked ? palette.vermilion : palette.secondaryInk)
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffectsRemoved(effectiveReduceMotion)
                    .studioBookmarkPop(trigger: popNonce, reduceMotion: effectiveReduceMotion)
                    .frame(width: 36, height: 36)
                    .background(
                        Circle()
                            .fill(isBookmarked ? palette.vermilionTint : palette.folio)
                            .animation(toggleSpring, value: isBookmarked)
                    )
                    .overlay(
                        Circle()
                            .strokeBorder(
                                isBookmarked ? activeBorder : (palette.isHighContrast ? palette.structuralRule : palette.hairline),
                                lineWidth: palette.isHighContrast ? 1.0 : 0.5
                            )
                            .animation(toggleSpring, value: isBookmarked)
                    )
                    .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Circle())

            case .pill(let title):
                HStack(spacing: 6) {
                    Image(systemName: isBookmarked ? "bookmark.fill" : "bookmark")
                        .font(.system(size: 12.5, weight: .semibold))
                        .contentTransition(.symbolEffect(.replace))
                        .symbolEffectsRemoved(effectiveReduceMotion)
                        .studioBookmarkPop(trigger: popNonce, reduceMotion: effectiveReduceMotion)

                    Text(title)
                        .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                        .lineLimit(1)
                }
                .foregroundStyle(isBookmarked ? palette.vermilion : palette.secondaryInk)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .frame(minHeight: 36)
                .background(
                    Capsule(style: .continuous)
                        .fill(isBookmarked ? palette.vermilionTint : palette.folio)
                        .animation(toggleSpring, value: isBookmarked)
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(
                            isBookmarked ? activeBorder : (palette.isHighContrast ? palette.structuralRule : palette.hairline),
                            lineWidth: palette.isHighContrast ? 1.0 : 0.5
                        )
                        .animation(toggleSpring, value: isBookmarked)
                )
                .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Capsule())
            }
        }
        .buttonStyle(
            StudioLiteTactileButtonStyle(
                reduceMotion: effectiveReduceMotion,
                pressedScale: style == .circle ? 0.92 : 0.96,
                pressedOpacity: style == .circle ? 0.86 : 0.88
            )
        )
        .hoverEffect(.highlight)
        .onChange(of: isBookmarked) { oldValue, newValue in
            if !oldValue && newValue {
                popNonce &+= 1
            }
        }
        .accessibilityLabel(resolvedAccessibilityLabel)
        .accessibilityAddTraits(isBookmarked ? .isSelected : [])
    }
}
