import SwiftUI

// MARK: - Regular Workspace Toolbar Chrome & Daily Overlay

/// Pure-GPU sliding liquid pill thumb driven by SwiftUI's `Animatable` pipeline at 120fps.
/// Stretches horizontally (`scaleX` up to `1.15`) and gently squashes vertically (`scaleY` down to `0.93`)
/// during both tap-flight transitions and interactive finger drag-scrubbing, settling smoothly back to `1.0`.
struct LiquidPillThumb: View, Animatable {
    var centerX: CGFloat
    var width: CGFloat
    var stretchFactor: CGFloat

    let height: CGFloat
    let travelFromX: CGFloat
    let travelToX: CGFloat
    let accentColor: Color
    let isDark: Bool
    let reduceMotion: Bool

    init(
        centerX: CGFloat,
        width: CGFloat,
        stretchFactor: CGFloat,
        height: CGFloat,
        travelFromX: CGFloat,
        travelToX: CGFloat,
        accentColor: Color,
        isDark: Bool,
        reduceMotion: Bool
    ) {
        self.centerX = centerX
        self.width = width
        self.stretchFactor = stretchFactor
        self.height = height
        self.travelFromX = travelFromX
        self.travelToX = travelToX
        self.accentColor = accentColor
        self.isDark = isDark
        self.reduceMotion = reduceMotion
    }

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, CGFloat> {
        get {
            AnimatablePair(AnimatablePair(centerX, width), stretchFactor)
        }
        set {
            centerX = newValue.first.first
            width = newValue.first.second
            stretchFactor = newValue.second
        }
    }

    private var effectiveStretch: CGFloat {
        guard !reduceMotion else { return 0 }
        let travelSpan = abs(travelToX - travelFromX)
        let glideStretch: CGFloat
        if travelSpan > 2.0 {
            let rawProgress = (centerX - travelFromX) / (travelToX - travelFromX)
            let clamped = min(max(rawProgress, 0.0), 1.0)
            let bell = CGFloat(sin(Double.pi * Double(clamped)))
            let distanceWeight = min(max(travelSpan / 170.0, 0.56), 1.0)
            glideStretch = bell * distanceWeight
        } else {
            glideStretch = 0
        }
        return min(max(glideStretch, stretchFactor), 1.0)
    }

    var body: some View {
        let stretch = effectiveStretch
        let scaleX = 1.0 + 0.15 * stretch
        let scaleY = 1.0 - 0.07 * stretch
        let pillWidth = max(width, EditorialMetrics.minTapTarget)

        Capsule()
            .fill(
                LinearGradient(
                    colors: [
                        accentColor.opacity(isDark ? 1.0 : 0.96),
                        accentColor
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay(
                Capsule()
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(isDark ? 0.34 : 0.44),
                                Color.white.opacity(0.06),
                                Color.clear
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.75
                    )
            )
            .shadow(
                color: Color.black.opacity(isDark ? 0.30 : 0.12),
                radius: 4.5,
                x: 0,
                y: 1.5
            )
            .frame(width: pillWidth, height: height)
            .scaleEffect(x: scaleX, y: scaleY, anchor: .center)
            .offset(x: centerX - pillWidth * 0.5)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Isolated principal toolbar host bridging `store.activeMode` to `StudioModeSwitcherCapsule`.
struct StudioModeSwitcherToolbarItem: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    let coordinator: RootKeepAliveCoordinator
    let latchStore: KeepAliveSlotLatchStore

    init(
        coordinator: RootKeepAliveCoordinator,
        latchStore: KeepAliveSlotLatchStore
    ) {
        self.coordinator = coordinator
        self.latchStore = latchStore
    }

    var body: some View {
        StudioModeSwitcherCapsule(
            activeMode: store.activeMode,
            onSelect: { targetMode in
                coordinator.selectMode(
                    targetMode,
                    store: store,
                    latchStore: latchStore,
                    isHighContrast: colorSchemeContrast == .increased,
                    reduceMotion: reduceMotion
                )
            }
        )
    }
}

/// Isolated tactile「今日」toolbar pill for iPad Regular alongside `StudioModeSwitcherCapsule`.
/// Keeps `store.hasStudiedToday` and `store.currentStudyStreakDays` strictly out of `RootShellView.body`.
struct RegularDailyToolbarButton: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    let isActive: Bool
    let onTap: () -> Void

    init(isActive: Bool, onTap: @escaping () -> Void) {
        self.isActive = isActive
        self.onTap = onTap
    }

    var body: some View {
        let hasStudiedToday = store.hasStudiedToday
        let streakDays = store.currentStudyStreakDays
        let dailyAccent = DuolingoTactileIconKind.daily.foregroundAccent(isDark: palette.isDark)

        Button(action: onTap) {
            pillSurface(
                hasStudiedToday: hasStudiedToday,
                streakDays: streakDays,
                dailyAccent: dailyAccent
            )
            .frame(minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Capsule())
        }
        .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion, pressedScale: 0.96, pressedOpacity: 0.90))
        .hoverEffect(.highlight)
        .accessibilityLabel(
            streakDays > 0
                ? "今日日课，已连续学习 \(streakDays) 天\(hasStudiedToday ? "，今日已完成学习" : "，今日待打卡")"
                : (hasStudiedToday ? "今日日课，今日已完成学习" : "今日日课，今日待打卡")
        )
        .accessibilityIdentifier("regularDailyToolbarButton")
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }

    @ViewBuilder
    private func pillSurface(
        hasStudiedToday: Bool,
        streakDays: Int,
        dailyAccent: Color
    ) -> some View {
        let content = HStack(spacing: 6) {
            ZStack(alignment: .topTrailing) {
                DuolingoTactileIconView(
                    kind: .daily,
                    isActive: isActive || !hasStudiedToday,
                    isDark: palette.isDark,
                    size: 20
                )

                if !hasStudiedToday {
                    Circle()
                        .fill(DuolingoTactileIconKind.daily.faceColor)
                        .frame(width: 6, height: 6)
                        .overlay(
                            Circle()
                                .strokeBorder(palette.elevatedSurface, lineWidth: 1)
                        )
                        .offset(x: 2, y: -2)
                        .accessibilityHidden(true)
                }
            }

            Text("今日")
                .font(.subheadline)
                .fontWeight(EditorialFonts.weight(
                    for: legibilityWeight,
                    regular: isActive ? .semibold : .medium,
                    bold: .bold
                ))
                .foregroundStyle(isActive ? dailyAccent : palette.ink)
                .lineLimit(1)

            if streakDays > 0 {
                HStack(spacing: 2) {
                    Image(systemName: "flame.fill")
                        .font(.system(size: 9.5, weight: .bold))
                        .accessibilityHidden(true)
                    Text("\(streakDays)")
                        .font(.system(size: 11, weight: .bold).monospacedDigit())
                        .lineLimit(1)
                }
                .foregroundStyle(dailyAccent)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(
                    Capsule(style: .continuous)
                        .fill(DuolingoTactileIconKind.daily.tintFill(isDark: palette.isDark))
                )
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 36)
        .fixedSize(horizontal: true, vertical: false)

        if #available(iOS 26.0, *) {
            content
                .background(
                    Capsule()
                        .fill(isActive ? DuolingoTactileIconKind.daily.tintFill(isDark: palette.isDark).opacity(0.65) : Color.clear)
                )
                .glassEffect(.regular.interactive(), in: Capsule())
        } else {
            let capsuleFill = isActive
                ? DuolingoTactileIconKind.daily.tintFill(isDark: palette.isDark)
                : (palette.isDark ? palette.codeHeader : palette.sidebarBackground)
            let borderColor = isActive
                ? DuolingoTactileIconKind.daily.faceColor.opacity(palette.isDark ? 0.45 : 0.35)
                : (palette.isHighContrast ? palette.structuralRule : palette.hairline)

            content
                .background(
                    Capsule()
                        .fill(capsuleFill)
                )
                .overlay(
                    Capsule()
                        .strokeBorder(
                            borderColor,
                            lineWidth: (isActive || palette.isHighContrast) ? 1.0 : 0.5
                        )
                )
                .studioTopHighlight(cornerRadius: StudioRadius.pill, palette: palette)
        }
    }
}

/// Full-workspace iPad Regular container hosting `DailyLessonHomeView` with native return chrome.
struct RegularDailyWorkspaceOverlay: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let onClose: () -> Void
    let onOpenChapterInReader: (Int, String?) -> Void
    let onOpenStudioTab: (AppMode) -> Void

    init(
        onClose: @escaping () -> Void,
        onOpenChapterInReader: @escaping (Int, String?) -> Void,
        onOpenStudioTab: @escaping (AppMode) -> Void
    ) {
        self.onClose = onClose
        self.onOpenChapterInReader = onOpenChapterInReader
        self.onOpenStudioTab = onOpenStudioTab
    }

    var body: some View {
        NavigationStack {
            DailyLessonHomeView(
                launchRequest: store.dailySessionLaunchRequest,
                onConsumeLaunchRequest: { requestId in
                    store.consumeDailyLessonLaunchRequest(id: requestId)
                },
                onOpenChapterInReader: onOpenChapterInReader,
                onOpenStudioTab: onOpenStudioTab
            )
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(palette.canvas.ignoresSafeArea())
            .navigationTitle("今日日课")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        StudioHaptics.selection()
                        onClose()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "chevron.left")
                                .font(.caption.weight(.bold))
                                .accessibilityHidden(true)
                            Text("返回工作室")
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)
                        }
                        .foregroundStyle(palette.accent)
                        .padding(.horizontal, 10)
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .contentShape(Capsule())
                    }
                    .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                    .hoverEffect(.highlight)
                    .accessibilityLabel("返回工作室")
                    .accessibilityIdentifier("regularDailyBackToStudioButton")
                }

                ToolbarItem(placement: .topBarTrailing) {
                    StudioAppearanceButton()
                }
            }
        }
        .overlay(alignment: .bottom) {
            RootHudToastOverlayView(extraBottom: 0)
                .modifier(LiveStudioPaletteProvider())
        }
        .background(palette.canvas.ignoresSafeArea())
        .preferredColorScheme(store.resolvedColorScheme)
        .cappingNativeTextStyles()
    }
}
