import SwiftUI
import UIKit

// MARK: - Wave 29 Unified Reset, Disclosure Chip, Cross-Link Pill & Share Sheet Primitives
//
// Sibling Studio control modules extracted from this file:
//   - `StudioLiquidControls.swift` — `StudioSegmentedControlStyle`, `StudioSlidingSegmentedControl`, `StudioLiquidSegmentedControl`
//   - `StudioLiquidSegmentedScrubPhysics.swift` — `StudioLiquidSegmentedThumb`, tap/drag-scrub & geometry helpers
//   - `StudioLiquidFilterChips.swift` — `StudioLiquidFilterChipBar`
//   - `StudioAppearanceControls.swift` — `StudioAppearanceButton`, `EditorialStaticBrandMark`, popover thumb & style helpers
//   - `StudioAppearancePopover.swift` — `StudioAppearancePopover`
//   - `StudioSidebarSearchField.swift` — `StudioSearchTransitionGuard`, `StudioSidebarSearchField`
//   - `StudioSidebarHeaderAndFilters.swift` — `StudioSidebarStyleModifier`, `StudioSidebarHeader`, `StudioSidebarFilterOption`, `StudioSidebarFilterChip`, `StudioSidebarFilterStrip`, `StudioSidebarSectionHeader`
//   - `StudioSidebarRowsAndEmptyState.swift` — `StudioSidebarRow`, `StudioSidebarIndexBadge`, `StudioSidebarEmptyState`
//   - `StudioSidebarMotionAndBookmarks.swift` — `StudioSidebarSelectionRail`, `StudioSidebarSelectPulse`, `StudioSidebarFilterSettleModifier`, `StudioBookmarkMotion`, `StudioBookmarkFeedback`, `StudioBookmarkGlyph`, `StudioBookmarkButton`

/// Unified reset button across all 5 workspaces (`EditorialOutlineButtonStyle(compact: true)`,
/// `.symbolEffect(.bounce)`, unified `0.42` disabled opacity, and `StudioHaptics.tap()`).
public struct StudioResetButton: View {
    @Environment(\.accessibilityReduceMotion) private var envReduceMotion

    public let title: String?
    public let isDisabled: Bool
    public let reduceMotion: Bool
    public var tint: Color?
    public var accessibilityLabelText: String?
    public let action: () -> Void

    @State private var bounceNonce: Int = 0

    public init(
        title: String? = nil,
        isDisabled: Bool = false,
        reduceMotion: Bool = false,
        tint: Color? = nil,
        accessibilityLabel: String? = nil,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.isDisabled = isDisabled
        self.reduceMotion = reduceMotion
        self.tint = tint
        self.accessibilityLabelText = accessibilityLabel
        self.action = action
    }

    public var body: some View {
        let effectiveReduceMotion = reduceMotion || envReduceMotion

        Button {
            StudioHaptics.tap()
            bounceNonce &+= 1
            action()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 12.5, weight: .semibold))
                    .symbolEffect(.bounce, value: bounceNonce)
                    .symbolEffectsRemoved(effectiveReduceMotion)

                if let title, !title.isEmpty {
                    Text(title)
                        .lineLimit(1)
                }
            }
        }
        .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: tint))
        .editorialMinTapTarget()
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.42 : 1.0)
        .accessibilityLabel(accessibilityLabelText ?? ((title?.isEmpty == false) ? title! : "重置"))
    }
}

/// Unified Capsule disclosure chip (`minHeight: 44`, `StudioLiteTactileButtonStyle`,
/// rotating `EditorialDisclosureChevron`, and `StudioHaptics.selection()`).
public struct StudioDisclosureChip: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var envReduceMotion

    public let title: String
    public var expandedTitle: String?
    public var systemImage: String?
    @Binding public var isExpanded: Bool
    public var tint: Color?
    public var reduceMotion: Bool?
    public var onToggle: ((Bool) -> Void)?

    public init(
        title: String,
        expandedTitle: String? = nil,
        systemImage: String? = nil,
        isExpanded: Binding<Bool>,
        tint: Color? = nil,
        reduceMotion: Bool? = nil,
        onToggle: ((Bool) -> Void)? = nil
    ) {
        self.title = title
        self.expandedTitle = expandedTitle
        self.systemImage = systemImage
        self._isExpanded = isExpanded
        self.tint = tint
        self.reduceMotion = reduceMotion
        self.onToggle = onToggle
    }

    public var body: some View {
        let effectiveReduceMotion = reduceMotion ?? envReduceMotion
        let activeTint = tint ?? palette.accent
        let fg = isExpanded ? activeTint : (tint ?? palette.secondaryInk)
        let fillColor = isExpanded
            ? activeTint.opacity(palette.isDark ? 0.16 : 0.10)
            : palette.folio
        let borderColor = isExpanded
            ? activeTint.opacity(palette.isHighContrast ? 0.68 : 0.30)
            : (palette.isHighContrast ? palette.structuralRule : palette.hairline)
        let displayTitle = (isExpanded ? expandedTitle : nil) ?? title

        Button {
            StudioHaptics.selection()
            if effectiveReduceMotion {
                isExpanded.toggle()
            } else {
                withAnimation(EditorialMotion.disclosure) {
                    isExpanded.toggle()
                }
            }
            onToggle?(isExpanded)
        } label: {
            HStack(spacing: 6) {
                if let systemImage, !systemImage.isEmpty {
                    Image(systemName: systemImage)
                        .font(.system(size: 12, weight: .semibold))
                }

                Text(displayTitle)
                    .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                    .lineLimit(1)

                EditorialDisclosureChevron(isExpanded: isExpanded, tint: fg)
            }
            .foregroundStyle(fg)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .frame(minHeight: 36)
            .background(
                Capsule(style: .continuous)
                    .fill(fillColor)
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(borderColor, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
            )
            .frame(minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Capsule())
        }
        .buttonStyle(
            StudioLiteTactileButtonStyle(
                reduceMotion: effectiveReduceMotion,
                pressedScale: 0.96,
                pressedOpacity: 0.88
            )
        )
        .hoverEffect(.highlight)
        .accessibilityAddTraits(isExpanded ? .isSelected : [])
    }
}

/// Destination workspace category for `StudioCrossLinkPill`.
public enum StudioCrossLinkDestination: String, CaseIterable, Equatable, Hashable, Sendable {
    case chapter
    case hackage
    case typeclass
    case reduction
    case playground
    case pattern

    public var systemImage: String {
        switch self {
        case .chapter: return "book.closed"
        case .hackage: return "books.vertical"
        case .typeclass: return "point.3.connected.trianglepath.dotted"
        case .reduction: return "arrow.triangle.branch"
        case .playground: return "slider.horizontal.3"
        case .pattern: return "square.stack.3d.up"
        }
    }
}

/// Visual hierarchy level for `StudioCrossLinkPill`.
public enum StudioCrossLinkProminence: String, Equatable, Hashable, Sendable {
    case primary
    case secondary
    case subtle
}

/// Unified cross-module navigation pill (leading destination glyph, consistent trailing `arrow.up.right`,
/// guaranteed `44pt` HIG hit target, and built-in `StudioHaptics.tap()`).
public struct StudioCrossLinkPill: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var envReduceMotion

    public let destination: StudioCrossLinkDestination
    public let title: String
    public let prominence: StudioCrossLinkProminence
    public let reduceMotion: Bool
    public var tint: Color?
    public let action: () -> Void

    public init(
        destination: StudioCrossLinkDestination,
        title: String,
        prominence: StudioCrossLinkProminence = .secondary,
        reduceMotion: Bool = false,
        tint: Color? = nil,
        action: @escaping () -> Void
    ) {
        self.destination = destination
        self.title = title
        self.prominence = prominence
        self.reduceMotion = reduceMotion
        self.tint = tint
        self.action = action
    }

    public var body: some View {
        let effectiveReduceMotion = reduceMotion || envReduceMotion

        switch prominence {
        case .primary:
            Button {
                StudioHaptics.tap()
                action()
            } label: {
                pillLabel(arrowOpacity: 0.90)
            }
            .buttonStyle(EditorialPrimaryButtonStyle(compact: true))

        case .secondary:
            Button {
                StudioHaptics.tap()
                action()
            } label: {
                pillLabel(arrowOpacity: 0.72)
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: tint))

        case .subtle:
            let fg = tint ?? palette.secondaryInk
            Button {
                StudioHaptics.tap()
                action()
            } label: {
                pillLabel(arrowOpacity: 0.68)
                    .font(EditorialFonts.scaled(12.5, weight: .medium, scale: fontScale))
                    .foregroundStyle(fg)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .frame(minHeight: 36)
                    .background(
                        Capsule(style: .continuous)
                            .fill(tint?.opacity(0.11) ?? palette.folio)
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(
                                palette.isHighContrast ? (tint ?? palette.structuralRule) : palette.hairline,
                                lineWidth: palette.isHighContrast ? 1.0 : 0.5
                            )
                    )
                    .frame(minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Capsule())
            }
            .buttonStyle(
                StudioLiteTactileButtonStyle(
                    reduceMotion: effectiveReduceMotion,
                    pressedScale: 0.96,
                    pressedOpacity: 0.88
                )
            )
            .hoverEffect(.highlight)
        }
    }

    private func pillLabel(arrowOpacity: Double) -> some View {
        HStack(spacing: 6) {
            Image(systemName: destination.systemImage)
                .font(.system(size: 12, weight: .semibold))
                .accessibilityHidden(true)

            Text(title)
                .font(EditorialFonts.scaled(12.5, weight: prominence == .primary ? .semibold : .medium, scale: fontScale))
                .lineLimit(1)

            Image(systemName: "arrow.up.right")
                .font(.system(size: 10, weight: .semibold))
                .opacity(arrowOpacity)
                .accessibilityHidden(true)
        }
    }
}

/// Unified UIKit `UIActivityViewController` wrapper replacing feature-local `ActivityShareSheet` and `StudioWAVShareSheet`.
public struct StudioActivityShareSheet: UIViewControllerRepresentable {
    public let items: [Any]
    public var excludedActivityTypes: [UIActivity.ActivityType]?

    public init(
        items: [Any],
        excludedActivityTypes: [UIActivity.ActivityType]? = nil
    ) {
        self.items = items
        self.excludedActivityTypes = excludedActivityTypes
    }

    public init(
        url: URL,
        excludedActivityTypes: [UIActivity.ActivityType]? = nil
    ) {
        self.items = [url]
        self.excludedActivityTypes = excludedActivityTypes
    }

    public func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        controller.excludedActivityTypes = excludedActivityTypes
        return controller
    }

    public func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
