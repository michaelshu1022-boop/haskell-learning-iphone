import SwiftUI

// MARK: - Compact Submode Switcher Bar

/// Craft × Duolingo 1-tap submode switcher pill bar for compact iPhone (with Option B 2.5D `.reduction` / `.workshop` icons).
/// Isolated as its own leaf so only this compact bar observes `store.reductionSubmode`.
struct ReductionCompactSubmodeSwitcherBar: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let isCompactLandscape: Bool

    init(isCompactLandscape: Bool) {
        self.isCompactLandscape = isCompactLandscape
    }

    private func selectSubmode(_ target: ReductionSubmode) {
        guard store.reductionSubmode != target else { return }
        StudioHaptics.selection()
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            store.reductionSubmode = target
        }
    }

    var body: some View {
        let isEquational = store.reductionSubmode == .equational

        VStack(spacing: 0) {
            HStack(spacing: isCompactLandscape ? 4 : 6) {
                switcherPill(
                    title: "等式归约",
                    kind: .reduction,
                    isActive: isEquational,
                    accessibilityId: "reduction_compact_switcher_equational"
                ) {
                    selectSubmode(.equational)
                }

                switcherPill(
                    title: "交互工坊",
                    kind: .workshop,
                    isActive: !isEquational,
                    accessibilityId: "reduction_compact_switcher_playgrounds"
                ) {
                    selectSubmode(.playgrounds)
                }
            }
            .padding(isCompactLandscape ? 2 : 4)
            .background(
                RoundedRectangle(cornerRadius: isCompactLandscape ? 10 : 14, style: .continuous)
                    .fill(palette.linen)
            )
            .overlay(
                RoundedRectangle(cornerRadius: isCompactLandscape ? 10 : 14, style: .continuous)
                    .strokeBorder(
                        palette.isHighContrast ? palette.structuralRule : palette.hairline,
                        lineWidth: palette.isHighContrast ? 1.1 : 0.75
                    )
            )
            .padding(.horizontal, 16)
            .padding(.top, isCompactLandscape ? 2 : 8)
            .padding(.bottom, isCompactLandscape ? 2 : 8)

            HairlineDivider()
        }
        .frame(height: isCompactLandscape ? 34 : nil)
        .background(palette.canvas)
    }

    private func switcherPill(
        title: String,
        kind: DuolingoTactileIconKind,
        isActive: Bool,
        accessibilityId: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: isCompactLandscape ? 5 : 7) {
                DuolingoTactileIconView(
                    kind: kind,
                    isActive: isActive,
                    isDark: palette.isDark,
                    size: isCompactLandscape ? 16 : 22
                )

                Text(title)
                    .font(EditorialFonts.scaled(isCompactLandscape ? 12 : 13.5, weight: isActive ? .bold : .medium, scale: fontScale))
                    .foregroundStyle(isActive ? kind.foregroundAccent(isDark: palette.isDark) : palette.secondaryInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity, minHeight: isCompactLandscape ? 26 : EditorialMetrics.minTapTarget)
            .background(
                RoundedRectangle(cornerRadius: isCompactLandscape ? 8 : 10, style: .continuous)
                    .fill(isActive ? kind.tintFill(isDark: palette.isDark) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: isCompactLandscape ? 8 : 10, style: .continuous)
                    .strokeBorder(
                        isActive ? kind.faceColor.opacity(palette.isDark ? 0.58 : 0.42) : Color.clear,
                        lineWidth: 1.0
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.97, pressedOpacity: 0.90))
        .animation(
            EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
            value: isActive
        )
        .accessibilityIdentifier(accessibilityId)
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }
}

// MARK: - Keep-Alive Playgrounds Host & Prewarm

/// Lazily mounts & keeps `InteractivePlaygroundsDetailView` alive inside a persistent `ZStack` slot.
/// Pre-warms quietly 450ms after `归约` becomes the active workspace so even the VERY FIRST tap to
/// `交互工坊` cross-fades instantaneously on the GPU with zero mount hitch, while preserving immediate
/// Strudel CoreAudio shutdown (`ReductionActiveModeAudioGuard` + `.onChange(of: store.reductionSubmode)`).
struct ReductionPlaygroundsDetailHost: View {
    @Environment(AppStateStore.self) private var store

    @State private var isMounted: Bool = false
    @State private var didCompleteInitialAppear: Bool = false

    init() {}

    var body: some View {
        let isPlaygroundsActive = store.reductionSubmode == .playgrounds
        let shouldMount = isMounted || isPlaygroundsActive
        let shouldFadeInColdTap = !isMounted && isPlaygroundsActive && didCompleteInitialAppear

        ZStack {
            if shouldMount {
                ReductionConstantKeepAliveSlot {
                    InteractivePlaygroundsDetailView()
                }
                .modifier(
                    ReductionSubmodeVisibilityModifier(
                        owningSubmode: .playgrounds,
                        duration: 0.16,
                        inactiveScale: 0.992,
                        scaleAnchor: .center,
                        fadeInOnAppear: shouldFadeInColdTap
                    )
                )
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
        .onAppear {
            if isPlaygroundsActive && !isMounted {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    isMounted = true
                }
            }
            didCompleteInitialAppear = true
        }
        .onChange(of: isPlaygroundsActive) { _, active in
            if active && !isMounted {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    isMounted = true
                }
            }
        }
        .background {
            if !isMounted {
                ReductionPlaygroundsPrewarmTrigger(isMounted: $isMounted)
            }
        }
    }
}

/// Structurally constant container isolating keep-alive child views from parent state re-evaluations.
private struct ReductionConstantKeepAliveSlot<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
    }
}

/// Isolated zero-layout pre-warm timer mounted strictly until `InteractivePlaygroundsDetailView` is warm.
/// Observes `store.activeMode` without forcing `ReductionDetailView` or `ReductionEquationalDetailPane`
/// to re-evaluate on top-level tab switches.
private struct ReductionPlaygroundsPrewarmTrigger: View {
    @Environment(AppStateStore.self) private var store
    @Binding var isMounted: Bool

    @State private var prewarmTask: Task<Void, Never>? = nil

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                scheduleIfNeeded(activeMode: store.activeMode)
            }
            .onChange(of: store.activeMode) { _, newMode in
                scheduleIfNeeded(activeMode: newMode)
            }
            .onDisappear {
                prewarmTask?.cancel()
                prewarmTask = nil
            }
    }

    private func scheduleIfNeeded(activeMode: AppMode) {
        guard !isMounted else {
            prewarmTask?.cancel()
            prewarmTask = nil
            return
        }
        if activeMode == .reduction {
            guard prewarmTask == nil else { return }
            prewarmTask = Task {
                // Defer silent playgrounds prewarm well past initial tab entry & interaction settle
                // so entering Reduction Lab never triggers a mid-interaction main-thread hitch on A10X.
                try? await Task.sleep(nanoseconds: 10_000_000_000)
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    guard store.activeMode == .reduction, !isMounted else { return }
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        isMounted = true
                    }
                }
            }
        } else {
            prewarmTask?.cancel()
            prewarmTask = nil
        }
    }
}

// MARK: - Submode Visibility Motion & Leave-Equational Guard

/// Pure-GPU keep-alive visibility modifier driving `.opacity` + subtle `.scaleEffect` + optional directional
/// `.offset(x:)` strictly on the compositor wrapper, NEVER animating child layouts and NEVER suppressed when
/// `store.reductionSubmode` mutates inside a non-animated `Transaction`.
struct ReductionSubmodeVisibilityModifier: ViewModifier {
    @Environment(AppStateStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let owningSubmode: ReductionSubmode
    let overrideActiveSubmode: ReductionSubmode?
    let duration: Double
    let inactiveScale: CGFloat
    let slideOffsetX: CGFloat
    let useSpring: Bool
    let scaleAnchor: UnitPoint
    let fadeInOnAppear: Bool

    @State private var visualActive: Bool?

    init(
        owningSubmode: ReductionSubmode,
        overrideActiveSubmode: ReductionSubmode? = nil,
        duration: Double,
        inactiveScale: CGFloat,
        slideOffsetX: CGFloat = 0,
        useSpring: Bool = false,
        scaleAnchor: UnitPoint = .center,
        fadeInOnAppear: Bool = false
    ) {
        self.owningSubmode = owningSubmode
        self.overrideActiveSubmode = overrideActiveSubmode
        self.duration = duration
        self.inactiveScale = inactiveScale
        self.slideOffsetX = slideOffsetX
        self.useSpring = useSpring
        self.scaleAnchor = scaleAnchor
        self.fadeInOnAppear = fadeInOnAppear
        self._visualActive = State(initialValue: fadeInOnAppear ? false : nil)
    }

    private var transitionAnimation: Animation {
        useSpring
            ? .spring(response: 0.28, dampingFraction: 0.86)
            : .easeOut(duration: duration)
    }

    func body(content: Content) -> some View {
        let activeSubmode = overrideActiveSubmode ?? store.reductionSubmode
        let isActive = activeSubmode == owningSubmode
        let shown = visualActive ?? isActive

        content
            .scaleEffect(
                (!reduceMotion && inactiveScale != 1.0 && !shown) ? inactiveScale : 1.0,
                anchor: scaleAnchor
            )
            .offset(x: (!reduceMotion && slideOffsetX != 0 && !shown) ? slideOffsetX : 0)
            .opacity(shown ? 1.0 : 0.0)
            .allowsHitTesting(isActive)
            .accessibilityHidden(!isActive)
            .zIndex(isActive ? 1 : 0)
            .onAppear {
                if fadeInOnAppear && isActive && !reduceMotion {
                    withAnimation(transitionAnimation) {
                        visualActive = true
                    }
                } else if visualActive != isActive {
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        visualActive = isActive
                    }
                }
            }
            .onChange(of: isActive) { _, active in
                guard visualActive != active else { return }
                if reduceMotion {
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        visualActive = active
                    }
                } else {
                    withAnimation(transitionAnimation) {
                        visualActive = active
                    }
                }
            }
    }
}

/// Isolated zero-layout guard firing strictly when leaving `.equational` for `.playgrounds`.
struct ReductionSubmodeLeaveEquationalGuard: View {
    @Environment(AppStateStore.self) private var store
    let onLeaveEquational: () -> Void

    init(onLeaveEquational: @escaping () -> Void) {
        self.onLeaveEquational = onLeaveEquational
    }

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onChange(of: store.reductionSubmode) { _, newSubmode in
                if newSubmode != .equational {
                    onLeaveEquational()
                }
            }
    }
}
