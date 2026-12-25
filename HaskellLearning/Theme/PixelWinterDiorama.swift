import Foundation
import SwiftUI

// MARK: - 32-Bit Translucent Frosted Glass Winter Diorama Pixel Easter Egg (60fps)

private final class EasterEggFrozenClock: @unchecked Sendable {
    var lastElapsed: Double = 0
}

/// Translucent frosted-glacier glass overlay + silky 60fps 32-bit winter story diorama displayed
/// inside an idle `StudioSidebarSearchField`. Mounts its `TimelineView` strictly while visible
/// (0.0% idle CPU/GPU when hidden), pauses instantaneously on interrupt so the exact last frame
/// stays frozen during pure-GPU opacity dissolve, and cycles across 4 continuous 22-second 4-act
/// short films (`88.0s` full cycle: Hockey Comeback, Alpine Ski Tumble & Recovery, Ice Fishing
/// Boot-then-Fish, and Living Crimson-Scarf Snowman) over translucent frosted ice glass.
struct StudioPixelSearchEasterEgg: View {
    @Environment(AppStateStore.self) private var store: AppStateStore?

    let isDark: Bool
    let isHighContrast: Bool
    let isRunning: Bool
    let debugScene: String?
    let debugOffset: Double?

    @State private var startDate: Date = .now
    @State private var clockBox = EasterEggFrozenClock()

    init(
        isDark: Bool,
        isHighContrast: Bool,
        isRunning: Bool,
        debugScene: String?,
        debugOffset: Double?
    ) {
        self.isDark = isDark
        self.isHighContrast = isHighContrast
        self.isRunning = isRunning
        self.debugScene = debugScene
        self.debugOffset = debugOffset
    }

    private var effectiveRunning: Bool {
        isRunning && !(store?.isReaderActivelyScrolling ?? false)
    }

    private func resolvedElapsed(for date: Date, running: Bool) -> Double {
        if running {
            let elapsed = max(0, date.timeIntervalSince(startDate))
            clockBox.lastElapsed = elapsed
            return elapsed
        }
        return clockBox.lastElapsed
    }

    private var resolvedIsDark: Bool {
        store.map { $0.readerAppearance == .dark } ?? isDark
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
        let running = effectiveRunning
        let activeIsDark = resolvedIsDark

        ZStack {
            // Static translucent frosted glacier glass + luminous inner-edge frost rim.
            // Cached statically behind the 60fps Canvas so the soft edge glow never re-blurs per frame.
            StudioFrostedIceBackdrop(
                isDark: activeIsDark,
                isHighContrast: isHighContrast,
                shape: shape
            )

            TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !running)) { timeline in
                let frameElapsed = resolvedElapsed(for: timeline.date, running: running)
                Canvas(opaque: false, rendersAsynchronously: false) { context, size in
                    PixelWinterDioramaRenderer.draw(
                        in: &context,
                        size: size,
                        elapsed: frameElapsed,
                        isDark: activeIsDark,
                        isHighContrast: isHighContrast,
                        debugScene: debugScene,
                        debugOffset: debugOffset
                    )
                }
            }
        }
        .overlay(
            shape
                .strokeBorder(
                    activeIsDark
                        ? Color(hex: 0xB6E1FF).opacity(isHighContrast ? 0.94 : 0.78)
                        : Color(hex: 0x7ABAE8).opacity(isHighContrast ? 0.94 : 0.82),
                    lineWidth: 1.0
                )
        )
        .onChange(of: running) { wasRunning, nowRunning in
            // Resume cleanly from the exact paused frame after Reader scrolling settles.
            if nowRunning && !wasRunning {
                startDate = Date().addingTimeInterval(-clockBox.lastElapsed)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Static translucent frosted glacier glass with soft luminous inner-edge rim glow & subtle static
/// milky frost diffusion so the unblurred dimmed search icon & prompt shine softly through the ice
/// with zero live CoreAnimation blur on the underlying `UITextField`.
private struct StudioFrostedIceBackdrop: View {
    let isDark: Bool
    let isHighContrast: Bool
    let shape: RoundedRectangle

    var body: some View {
        let centerAlpha: Double = isDark
            ? (isHighContrast ? 0.60 : 0.48)
            : (isHighContrast ? 0.58 : 0.48)
        let edgeAlpha: Double = isDark
            ? (isHighContrast ? 0.72 : 0.62)
            : (isHighContrast ? 0.70 : 0.62)

        let centerTint = isDark ? Color(hex: 0x0E2236) : Color(hex: 0xCBE4FA)
        let edgeTint = isDark ? Color(hex: 0x1C4264) : Color(hex: 0xA5CDEF)

        ZStack {
            // 1. Vertical translucent glacier wash (calibrated so unblurred dimmed prompt whispers softly through)
            shape.fill(
                LinearGradient(
                    stops: [
                        .init(color: edgeTint.opacity(edgeAlpha * 0.94), location: 0.0),
                        .init(color: centerTint.opacity(centerAlpha), location: 0.34),
                        .init(color: centerTint.opacity(centerAlpha + 0.03), location: 0.68),
                        .init(color: edgeTint.opacity(edgeAlpha), location: 1.0),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )

            // 1b. Subtle static milky-ice frost veil (baked into `.drawingGroup()` once — zero runtime blur cost)
            shape.fill(
                LinearGradient(
                    colors: isDark
                        ? [
                            Color(hex: 0xB8E2FF).opacity(0.08),
                            Color(hex: 0x8CCBFF).opacity(0.04),
                            Color(hex: 0xB8E2FF).opacity(0.07),
                        ]
                        : [
                            Color.white.opacity(0.28),
                            Color(hex: 0xF2F9FF).opacity(0.18),
                            Color.white.opacity(0.24),
                        ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )

            // 2. Subtle horizontal perimeter frost thickening near left & right rounded caps
            shape.fill(
                LinearGradient(
                    stops: [
                        .init(color: edgeTint.opacity(isDark ? 0.30 : 0.28), location: 0.0),
                        .init(color: .clear, location: 0.16),
                        .init(color: .clear, location: 0.84),
                        .init(color: edgeTint.opacity(isDark ? 0.30 : 0.28), location: 1.0),
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )

            // 3. Delicate frosted mist clinging to top-right & bottom-left corners
            RadialGradient(
                colors: [
                    (isDark ? Color(hex: 0xD8F0FF) : Color(hex: 0xFFFFFF)).opacity(isDark ? 0.22 : 0.46),
                    .clear,
                ],
                center: .topTrailing,
                startRadius: 2,
                endRadius: 42
            )
            RadialGradient(
                colors: [
                    (isDark ? Color(hex: 0x9ED5FF) : Color(hex: 0xFFFFFF)).opacity(isDark ? 0.16 : 0.36),
                    .clear,
                ],
                center: .bottomLeading,
                startRadius: 2,
                endRadius: 34
            )

            // 4. Luminous frosted inner-edge rim glow feathering softly inward along the rounded border
            shape
                .strokeBorder(
                    LinearGradient(
                        stops: isDark
                            ? [
                                .init(color: Color(hex: 0xE4F4FF).opacity(0.56), location: 0.0),
                                .init(color: Color(hex: 0x9ED5FF).opacity(0.30), location: 0.5),
                                .init(color: Color(hex: 0xC6E8FF).opacity(0.46), location: 1.0),
                            ]
                            : [
                                .init(color: Color(hex: 0xFFFFFF).opacity(0.88), location: 0.0),
                                .init(color: Color(hex: 0xE4F4FF).opacity(0.54), location: 0.5),
                                .init(color: Color(hex: 0xFFFFFF).opacity(0.76), location: 1.0),
                            ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 5.5
                )
                .blur(radius: 2.6)
                .clipShape(shape)

            // 5. Crisp 1px top/perimeter frost specular highlight
            shape
                .strokeBorder(
                    LinearGradient(
                        stops: isDark
                            ? [
                                .init(color: Color(hex: 0xE4F4FF).opacity(0.58), location: 0.0),
                                .init(color: Color(hex: 0x9ED5FF).opacity(0.24), location: 0.55),
                                .init(color: Color(hex: 0xB8E2FF).opacity(0.40), location: 1.0),
                            ]
                            : [
                                .init(color: Color(hex: 0xFFFFFF).opacity(0.86), location: 0.0),
                                .init(color: Color(hex: 0xDCF0FF).opacity(0.42), location: 0.55),
                                .init(color: Color(hex: 0xFFFFFF).opacity(0.68), location: 1.0),
                            ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1.0
                )

            // 6. Static 1px etched ice cracks & branching corner frost crystals (Figure 1 texture),
            //    rasterized ONCE with the frosted border & blur into a single GPU texture via `.drawingGroup()`.
            Canvas(opaque: false, rendersAsynchronously: false) { context, size in
                PixelWinterDioramaRenderer.drawGlassFrostAndCracks(
                    in: &context,
                    size: size,
                    isDark: isDark,
                    isHighContrast: isHighContrast
                )
            }
            .clipShape(shape)
        }
        .clipShape(shape)
        .drawingGroup()
        .allowsHitTesting(false)
    }
}
