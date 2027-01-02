import SwiftUI

// MARK: - Unified Native Sidebar (`ReductionSidebarView`)

/// Native iPadOS sidebar directory for Equational Reduction Lab.
/// Renders inside the ONE root `NavigationSplitView` sidebar using shared `StudioSidebar*`
/// primitives — 100% consistent with Reader, Typeclass, Hackage, and Patterns.
public struct ReductionSidebarView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.isCompactSidebarSheet) private var isCompactSidebarSheet
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    @State private var searchQuery: String = ""
    @State private var playgroundSearchQuery: String = ""
    @State private var browsingSubmode: ReductionSubmode = .equational

    public init() {}

    private var displayedSubmode: ReductionSubmode {
        isCompactSidebarSheet ? browsingSubmode : store.reductionSubmode
    }

    public var body: some View {
        let isCompactLandscape = verticalSizeClass == .compact

        StudioSearchTransitionGuard { onFocusTransitionChange in
            VStack(spacing: 0) {
                // Stationary top chrome pinned ABOVE keep-alive submode panes (zero `.searchable` UISearchController
                // churn and zero vertical shift on the search bar or liquid segmented switcher).
                ReductionSidebarTopHeader(
                    equationalQuery: $searchQuery,
                    playgroundQuery: $playgroundSearchQuery,
                    displayedSubmode: displayedSubmode,
                    isCompactLandscape: isCompactLandscape,
                    onFocusTransitionChange: onFocusTransitionChange,
                    onSelectSubmode: { newMode in
                        if isCompactSidebarSheet {
                            guard browsingSubmode != newMode else { return }
                            browsingSubmode = newMode
                        } else {
                            guard store.reductionSubmode != newMode else { return }
                            var transaction = Transaction()
                            transaction.disablesAnimations = true
                            withTransaction(transaction) {
                                store.reductionSubmode = newMode
                            }
                        }
                    }
                )
                .padding(.horizontal, 12)
                .padding(.top, isCompactLandscape ? 4 : 8)
                .padding(.bottom, isCompactLandscape ? 6 : 10)

                // Keep-alive submode panes: BOTH equational (liquid category chip bar + List) and
                // playgrounds (badge header + List) stay permanently mounted in isolated subviews so
                // switching `等式归约 ↔ 交互工坊` triggers ZERO `List` teardown/rebuild, ZERO row diffing,
                // and ZERO vertical list jumps — strictly a pure-GPU spring directional glide & crossfade!
                ZStack {
                    ReductionEquationalSidebarPane(searchQuery: $searchQuery)
                        .modifier(
                            ReductionSubmodeVisibilityModifier(
                                owningSubmode: .equational,
                                overrideActiveSubmode: isCompactSidebarSheet ? browsingSubmode : nil,
                                duration: 0.24,
                                inactiveScale: 0.988,
                                slideOffsetX: -10,
                                useSpring: true,
                                scaleAnchor: .top,
                                fadeInOnAppear: false
                            )
                        )

                    ReductionPlaygroundsSidebarPane(playgroundSearchQuery: $playgroundSearchQuery)
                        .modifier(
                            ReductionSubmodeVisibilityModifier(
                                owningSubmode: .playgrounds,
                                overrideActiveSubmode: isCompactSidebarSheet ? browsingSubmode : nil,
                                duration: 0.24,
                                inactiveScale: 0.988,
                                slideOffsetX: 10,
                                useSpring: true,
                                scaleAnchor: .top,
                                fadeInOnAppear: false
                            )
                        )
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(palette.sidebarBackground.ignoresSafeArea())
        .onAppear {
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                browsingSubmode = store.reductionSubmode
            }
        }
        .onChange(of: store.reductionSubmode) { _, newValue in
            guard !isCompactSidebarSheet else { return }
            if browsingSubmode != newValue {
                browsingSubmode = newValue
            }
        }
    }
}

// MARK: - Spacious Native Detail Workspace (`ReductionDetailView`)

/// Full-width iPadOS Equational Reduction Studio workspace.
/// Keeps BOTH `等式归约` and `交互工坊` alive inside a structurally constant `ZStack` with
/// isolated pure-GPU compositor cross-fades (`opacity` + `scaleEffect` over `0.16s .easeOut`),
/// quiet 450ms background pre-warming of `交互工坊`, zero teardown/rebuild hitch on sub-tab switch,
/// and 100% preserved Wave 20 Focus-toggle zero-clipping & CoreAudio shutdown guarantees.
public struct ReductionDetailView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    @State private var resetNonce: Int = 0
    @State private var canReset: Bool = false
    @State private var hasActiveScenario: Bool = true

    public init() {}

    private var showCompactSubmodeSwitcher: Bool {
        horizontalSizeClass == .compact || verticalSizeClass == .compact
    }

    public var body: some View {
        VStack(spacing: 0) {
            if showCompactSubmodeSwitcher {
                ReductionCompactSubmodeSwitcherBar(
                    isCompactLandscape: verticalSizeClass == .compact
                )
            }

            ZStack {
                ReductionEquationalDetailPane(
                    resetNonce: resetNonce,
                    onCanResetChange: { resettable in
                        if canReset != resettable {
                            canReset = resettable
                        }
                    },
                    onHasActiveScenarioChange: { hasScenario in
                        if hasActiveScenario != hasScenario {
                            hasActiveScenario = hasScenario
                        }
                    }
                )
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                .modifier(
                    ReductionSubmodeVisibilityModifier(
                        owningSubmode: .equational,
                        duration: 0.16,
                        inactiveScale: 0.992,
                        scaleAnchor: .center,
                        fadeInOnAppear: false
                    )
                )

                ReductionPlaygroundsDetailHost()
                    .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
            }
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
        }
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
        .toolbar {
            ReductionResetToolbarContent(
                isDisabled: !hasActiveScenario || !canReset,
                resetNonce: $resetNonce
            )
        }
    }
}

// MARK: - Isolated Active-Mode Toolbar Leaf (Zero Body Re-Evaluation on Tab Switch)

private struct ReductionResetToolbarContent: ToolbarContent {
    @Environment(AppStateStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let isDisabled: Bool
    @Binding var resetNonce: Int

    var body: some ToolbarContent {
        if store.activeMode == .reduction && store.reductionSubmode == .equational {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    StudioHaptics.tap()
                    resetNonce &+= 1
                } label: {
                    Label {
                        Text("重置")
                    } icon: {
                        Image(systemName: "arrow.counterclockwise")
                            .symbolEffect(.bounce, value: resetNonce)
                            .symbolEffectsRemoved(reduceMotion)
                    }
                    .labelStyle(.iconOnly)
                    .frame(width: 28, height: 28)
                    .editorialMinTapTarget()
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(isDisabled)
                .accessibilityLabel("重置当前归约步骤")
            }
        }
    }
}
