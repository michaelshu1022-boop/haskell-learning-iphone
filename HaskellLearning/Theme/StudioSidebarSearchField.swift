import SwiftUI

// MARK: - Directory Search Transition Guard (P2 #9: Prevent Accidental Filter Chip Taps)

private struct DirectorySearchAnimatingKey: EnvironmentKey {
    static let defaultValue: Bool = false
}

public extension EnvironmentValues {
    /// `true` while a directory search field is mid-transition (focus/blur/clear animation, ~280ms),
    /// guarding nearby filter chips (`StudioLiquidFilterChipBar` & `StudioSidebarFilterStrip`)
    /// from accidental taps during keyboard or cancel layout shifts.
    var isDirectorySearchAnimating: Bool {
        get { self[DirectorySearchAnimatingKey.self] }
        set { self[DirectorySearchAnimatingKey.self] = newValue }
    }
}

public extension View {
    /// Marks this subtree as undergoing a directory search focus/cancel transition,
    /// temporarily disabling hit-testing on nested `StudioLiquidFilterChipBar` and `StudioSidebarFilterStrip`.
    func directorySearchAnimating(_ isAnimating: Bool) -> some View {
        environment(\.isDirectorySearchAnimating, isAnimating)
    }
}

/// Lightweight coordinator that owns transient search transition state (`~280ms`) and injects
/// `\.isDirectorySearchAnimating` into its subtree so directory filter chips cannot be tapped
/// accidentally during search keyboard/cancel transitions.
public struct StudioSearchTransitionGuard<Content: View>: View {
    @State private var isSearchAnimating: Bool = false
    private let content: (@escaping (Bool) -> Void) -> Content

    public init(
        @ViewBuilder content: @escaping (_ onFocusTransitionChange: @escaping (Bool) -> Void) -> Content
    ) {
        self.content = content
    }

    public var body: some View {
        content { animating in
            // Defer state mutation to the next main-actor turn so callbacks invoked
            // synchronously during a SwiftUI body/update pass never mutate @State in-flight.
            Task { @MainActor in
                if isSearchAnimating != animating {
                    isSearchAnimating = animating
                }
            }
        }
        .environment(\.isDirectorySearchAnimating, isSearchAnimating)
    }
}

/// Lightweight, pinned native Apple-style search field for all 5 workspace sidebars.
/// Replaces `.searchable` / `UISearchController` so keep-alive tab switches never tear down
/// navigation search bars and typing never triggers `List` header relayout.
/// When left idle and unfocused on the active workspace, gently reveals a crisp 32-bit
/// frosted-rink pixel-art easter egg (`StudioPixelSearchEasterEgg`) that freezes its 60fps
/// timeline on Frame 0 and dissolves via pure-GPU alpha (zero `UITextField` live blur!)
/// immediately on pointer hover, touch-down, focus, typing, or workspace switch.
public struct StudioSidebarSearchField: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.isStudioSidebarVisible) private var isStudioSidebarVisible
    @Environment(AppStateStore.self) private var store: AppStateStore?
    @FocusState private var isFocused: Bool

    @State private var isHovered: Bool = false
    @GestureState private var isPointerDown: Bool = false
    @State private var isEasterEggMounted: Bool = false
    @State private var isEasterEggRunning: Bool = false
    @State private var isDismissingEasterEgg: Bool = false
    @State private var easterEggOpacity: Double = 0.0
    @State private var unmountTask: Task<Void, Never>? = nil
    @State private var interactionNonce: Int = 0
    @State private var focusTransitionTask: Task<Void, Never>? = nil
    @State private var isFocusTransitionActive: Bool = false

    @Binding public var text: String
    public let prompt: String
    public let accessibilityIdentifier: String?
    public let isActiveWorkspace: Bool
    public let onFocusTransitionChange: ((Bool) -> Void)?

    public init(
        text: Binding<String>,
        prompt: String,
        accessibilityIdentifier: String? = nil,
        isActiveWorkspace: Bool = true,
        onFocusTransitionChange: ((Bool) -> Void)? = nil
    ) {
        self._text = text
        self.prompt = prompt
        self.accessibilityIdentifier = accessibilityIdentifier
        self.isActiveWorkspace = isActiveWorkspace
        self.onFocusTransitionChange = onFocusTransitionChange
    }

    private func triggerFocusTransitionGuard() {
        guard let onFocusTransitionChange else { return }
        focusTransitionTask?.cancel()
        if !isFocusTransitionActive {
            isFocusTransitionActive = true
            onFocusTransitionChange(true)
        }
        focusTransitionTask = Task { @MainActor in
            do {
                try await Task.sleep(nanoseconds: 280_000_000)
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            isFocusTransitionActive = false
            onFocusTransitionChange(false)
            focusTransitionTask = nil
        }
    }

    private func cancelFocusTransitionGuard() {
        focusTransitionTask?.cancel()
        focusTransitionTask = nil
        if isFocusTransitionActive {
            isFocusTransitionActive = false
            onFocusTransitionChange?(false)
        }
    }

    private struct IdleTriggerKey: Equatable {
        let canShow: Bool
        let isDebugFast: Bool
        let nonce: Int
    }

    private var isDebugFastEasterEgg: Bool {
        #if DEBUG
        return store?.debugShowPixelEasterEgg ?? false
        #else
        return false
        #endif
    }

    private var debugEasterEggScene: String? {
        #if DEBUG
        return store?.debugPixelEasterEggScene
        #else
        return nil
        #endif
    }

    private var debugEasterEggOffset: Double? {
        #if DEBUG
        return store?.debugPixelEasterEggOffset
        #else
        return nil
        #endif
    }

    private var canShowEasterEgg: Bool {
        isActiveWorkspace
            && isStudioSidebarVisible
            && text.isEmpty
            && !isFocused
            && !isHovered
            && !isPointerDown
            && !reduceMotion
            && scenePhase == .active
    }

    private var isOverlayVisiblyShown: Bool {
        isEasterEggMounted && !isDismissingEasterEgg && easterEggOpacity > 0.01
    }

    private var idleTriggerKey: IdleTriggerKey {
        IdleTriggerKey(
            canShow: canShowEasterEgg,
            isDebugFast: isDebugFastEasterEgg,
            nonce: canShowEasterEgg ? interactionNonce : 0
        )
    }

    private func unmountEasterEggImmediately(resetTimer: Bool = true) {
        if resetTimer {
            interactionNonce &+= 1
        }
        unmountTask?.cancel()
        unmountTask = nil
        guard isEasterEggMounted || isEasterEggRunning || isDismissingEasterEgg || easterEggOpacity > 0 else {
            return
        }
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            isEasterEggRunning = false
            easterEggOpacity = 0.0
            isEasterEggMounted = false
            isDismissingEasterEgg = false
        }
    }

    /// Zero-hitch interrupt dismissal:
    /// 1. Deduplicated via `guard isEasterEggMounted && !isDismissingEasterEgg` so touch-down,
    ///    hover, focus, and `canShowEasterEgg` never fire competing transactions on the same frame.
    /// 2. Immediately freezes `isEasterEggRunning = false` (0 more 60fps `TimelineView` ticks).
    /// 3. Fades ONLY `.opacity(0)` on a `.compositingGroup()` layer over `0.15s .easeOut`
    ///    (pure GPU alpha, zero CoreAnimation blur on `UITextField`) and unmounts cleanly 180ms later.
    private func dismissEasterEggImmediately(resetTimer: Bool = true) {
        if resetTimer {
            interactionNonce &+= 1
        }

        let requiresInstantTearDown = reduceMotion
            || !isActiveWorkspace
            || !isStudioSidebarVisible
            || scenePhase != .active

        if requiresInstantTearDown {
            unmountEasterEggImmediately(resetTimer: false)
            return
        }

        guard isEasterEggMounted && !isDismissingEasterEgg else { return }

        if easterEggOpacity <= 0.001 {
            unmountEasterEggImmediately(resetTimer: false)
            return
        }

        unmountTask?.cancel()
        unmountTask = nil

        // Frame 0: Freeze 60fps TimelineView immediately inside a non-animated transaction,
        // then start the pure-GPU 0.15s alpha dissolve on the composited overlay layer.
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            isDismissingEasterEgg = true
            isEasterEggRunning = false
        }
        easterEggOpacity = 0.0

        unmountTask = Task { @MainActor in
            do {
                try await Task.sleep(nanoseconds: 180_000_000)
            } catch {
                return
            }
            guard !Task.isCancelled, isDismissingEasterEgg else { return }
            var teardown = Transaction()
            teardown.disablesAnimations = true
            withTransaction(teardown) {
                isEasterEggMounted = false
                isDismissingEasterEgg = false
            }
            unmountTask = nil
        }
    }

    public var body: some View {
        let fieldShape = RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)

        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .font(.footnote.weight(.medium))
                .foregroundStyle(isFocused ? palette.accent : palette.mutedInk)
                .accessibilityHidden(true)
                .onTapGesture {
                    dismissEasterEggImmediately()
                    isFocused = true
                }

            TextField(prompt, text: $text)
                .font(EditorialFonts.scaled(13.5, scale: fontScale))
                .foregroundStyle(palette.ink)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
                .submitLabel(.search)
                .focused($isFocused)
                .accessibilityLabel(prompt)
                .modifier(OptionalAccessibilityIdentifierModifier(identifier: accessibilityIdentifier))

            if !text.isEmpty {
                Button {
                    StudioHaptics.selection()
                    dismissEasterEggImmediately()
                    triggerFocusTransitionGuard()
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.footnote)
                        .foregroundStyle(palette.mutedInk)
                        .frame(minWidth: 28, minHeight: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel("清除搜索")
            }
        }
        // Strictly 100% unblurred at all times (zero live CoreAnimation Gaussian blur on UITextField!).
        // Only pure-GPU opacity softens the resting prompt behind the translucent frosted glass.
        .opacity(isOverlayVisiblyShown ? 0.42 : 1.0)
        .animation(
            reduceMotion ? nil : .easeOut(duration: isOverlayVisiblyShown ? 0.45 : 0.15),
            value: isOverlayVisiblyShown
        )
        .padding(.horizontal, 10)
        .frame(minHeight: 40)
        .background(
            fieldShape
                .fill(palette.linen)
        )
        .overlay(
            fieldShape
                .strokeBorder(
                    isFocused
                        ? palette.accent.opacity(0.65)
                        : (palette.isHighContrast ? palette.structuralRule : palette.hairline),
                    lineWidth: isFocused ? 1.0 : (palette.isHighContrast ? 1.0 : 0.5)
                )
                .allowsHitTesting(false)
        )
        .overlay {
            if isEasterEggMounted {
                StudioPixelSearchEasterEgg(
                    isDark: palette.isDark,
                    isHighContrast: palette.isHighContrast,
                    isRunning: isEasterEggRunning,
                    debugScene: debugEasterEggScene,
                    debugOffset: debugEasterEggOffset
                )
                .clipShape(fieldShape)
                .compositingGroup()
                .opacity(easterEggOpacity)
                .animation(
                    reduceMotion ? nil : .easeOut(duration: easterEggOpacity == 0 ? 0.15 : 0.55),
                    value: easterEggOpacity
                )
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        .contentShape(fieldShape)
        .onHover { hovering in
            isHovered = hovering
            if hovering {
                dismissEasterEggImmediately()
            } else if canShowEasterEgg {
                interactionNonce &+= 1
            }
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .updating($isPointerDown) { _, state, _ in
                    if !state {
                        state = true
                    }
                }
                .onEnded { _ in
                    if canShowEasterEgg {
                        interactionNonce &+= 1
                    }
                }
        )
        .onChange(of: isPointerDown) { _, down in
            if down {
                dismissEasterEggImmediately()
            }
        }
        .onChange(of: isFocused) { _, focused in
            triggerFocusTransitionGuard()
            if focused {
                dismissEasterEggImmediately()
            }
        }
        .onChange(of: text) { _, newValue in
            if !newValue.isEmpty {
                dismissEasterEggImmediately()
            }
        }
        .onChange(of: canShowEasterEgg) { _, allowed in
            if !allowed {
                dismissEasterEggImmediately(resetTimer: false)
            }
        }
        .onDisappear {
            cancelFocusTransitionGuard()
            unmountEasterEggImmediately()
        }
        .task(id: idleTriggerKey) {
            guard idleTriggerKey.canShow else {
                dismissEasterEggImmediately(resetTimer: false)
                return
            }
            guard !isEasterEggMounted || isDismissingEasterEgg else { return }

            let delayNanoseconds: UInt64 = idleTriggerKey.isDebugFast
                ? 150_000_000
                : 45_000_000_000
            do {
                try await Task.sleep(nanoseconds: delayNanoseconds)
            } catch {
                return
            }
            // Wait quietly if the Reader is mid-scroll when the 45s idle timer expires so
            // mounting the pixel diorama never steals a frame from 120Hz scrolling.
            while !Task.isCancelled && (store?.isReaderActivelyScrolling ?? false) {
                try? await Task.sleep(nanoseconds: 250_000_000)
            }
            guard !Task.isCancelled, canShowEasterEgg else { return }

            unmountTask?.cancel()
            unmountTask = nil

            // Mount invisibly on Frame 0 so the static frosted texture rasterizes once before fade-in.
            var mountTx = Transaction()
            mountTx.disablesAnimations = true
            withTransaction(mountTx) {
                isDismissingEasterEgg = false
                isEasterEggRunning = true
                if !isEasterEggMounted {
                    easterEggOpacity = 0.0
                    isEasterEggMounted = true
                }
            }

            try? await Task.sleep(nanoseconds: 16_000_000)
            guard !Task.isCancelled, canShowEasterEgg, isEasterEggMounted, !isDismissingEasterEgg else {
                return
            }
            easterEggOpacity = 1.0
        }
    }
}
