import SwiftUI

// MARK: - Unified Native iPadOS Sidebar Primitives (`.listStyle(.sidebar)`)

public struct StudioSidebarStyleModifier: ViewModifier {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.isCompactSidebarSheet) private var isCompactSidebarSheet
    public let title: String?

    public init(title: String? = nil) {
        self.title = title
    }

    public func body(content: Content) -> some View {
        // Deliberately omits `.navigationTitle` so keep-alive sidebars hosted inside
        // RootShellView's persistent ZStack never emit competing UINavigationItem title preferences.
        if isCompactSidebarSheet {
            content
                .listStyle(.insetGrouped)
                .contentMargins(.bottom, 24, for: .scrollContent)
                .scrollContentBackground(.hidden)
                .background(palette.sidebarBackground.ignoresSafeArea())
        } else {
            content
                .listStyle(.sidebar)
                .scrollContentBackground(.hidden)
                .background(palette.sidebarBackground.ignoresSafeArea())
        }
    }
}

public extension View {
    /// Applies the unified native iPadOS sidebar styling used identically across all 5 workspace sidebars.
    func studioSidebarStyle(title: String? = nil) -> some View {
        modifier(StudioSidebarStyleModifier(title: title))
    }
}

/// Compact summary/controls header block placed in the first ungrouped section of a unified native sidebar.
public struct StudioSidebarHeader<Accessory: View, Controls: View>: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let subtitle: String?
    public let progress: Double?
    private let accessory: Accessory
    private let controls: Controls

    public init(
        subtitle: String? = nil,
        progress: Double? = nil,
        @ViewBuilder accessory: () -> Accessory,
        @ViewBuilder controls: () -> Controls
    ) {
        self.subtitle = subtitle
        self.progress = progress
        self.accessory = accessory()
        self.controls = controls()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if subtitle != nil || Accessory.self != EmptyView.self {
                HStack(alignment: .center, spacing: 8) {
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(EditorialFonts.scaledFootnote(fontScale))
                            .fontWeight(EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .semibold))
                            .foregroundStyle(palette.mutedInk)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    accessory
                }
            }

            if let progress {
                let clamped = min(max(progress, 0.0), 1.0)
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(palette.linen)
                    Capsule()
                        .fill(palette.accent)
                        .scaleEffect(x: clamped, y: 1.0, anchor: .leading)
                        .opacity(clamped > 0 ? 1.0 : 0.0)
                        .animation(
                            EditorialMotion.resolve(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion),
                            value: clamped
                        )
                }
                .frame(height: 3)
                .accessibilityHidden(true)
            }

            controls
        }
        .padding(.vertical, 2)
    }
}

public extension StudioSidebarHeader where Accessory == EmptyView, Controls == EmptyView {
    init(subtitle: String? = nil, progress: Double? = nil) {
        self.init(subtitle: subtitle, progress: progress, accessory: { EmptyView() }, controls: { EmptyView() })
    }
}

public extension StudioSidebarHeader where Controls == EmptyView {
    init(
        subtitle: String? = nil,
        progress: Double? = nil,
        @ViewBuilder accessory: () -> Accessory
    ) {
        self.init(subtitle: subtitle, progress: progress, accessory: accessory, controls: { EmptyView() })
    }
}

public extension StudioSidebarHeader where Accessory == EmptyView {
    init(
        subtitle: String? = nil,
        progress: Double? = nil,
        @ViewBuilder controls: () -> Controls
    ) {
        self.init(subtitle: subtitle, progress: progress, accessory: { EmptyView() }, controls: controls)
    }
}

/// Filter option descriptor for `StudioSidebarFilterStrip`.
public struct StudioSidebarFilterOption: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let count: Int?
    public let systemImage: String?

    public init(id: String, title: String, count: Int? = nil, systemImage: String? = nil) {
        self.id = id
        self.title = title
        self.count = count
        self.systemImage = systemImage
    }
}

/// Borderless Apple-native tonal filter chip with pure-GPU spring pill fill (zero `matchedGeometryEffect`).
public struct StudioSidebarFilterChip: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let title: String
    public let count: Int?
    public let systemImage: String?
    public let isSelected: Bool
    public let action: () -> Void

    public init(
        title: String,
        count: Int? = nil,
        systemImage: String? = nil,
        isSelected: Bool,
        glideNamespace: Namespace.ID? = nil,
        glideID: String = "studioSidebarFilterActivePill",
        action: @escaping () -> Void
    ) {
        _ = glideNamespace
        _ = glideID
        self.title = title
        self.count = count
        self.systemImage = systemImage
        self.isSelected = isSelected
        self.action = action
    }

    public var body: some View {
        Button {
            if !isSelected {
                StudioHaptics.selection()
            }
            action()
        } label: {
            HStack(spacing: 4) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.caption2.weight(.semibold))
                        .symbolEffect(.bounce.up.byLayer, value: isSelected)
                        .symbolEffectsRemoved(reduceMotion)
                        .accessibilityHidden(true)
                }
                Text(title)
                    .font(EditorialFonts.footnote)
                    .fontWeight(EditorialFonts.weight(
                        for: legibilityWeight,
                        regular: isSelected ? .semibold : .medium,
                        bold: .bold
                    ))
                    .lineLimit(1)
                if let count {
                    Text("\(count)")
                        .font(EditorialFonts.monoBadge.monospacedDigit())
                        .opacity(isSelected ? 0.92 : 0.78)
                        .contentTransition(.numericText())
                }
            }
            .foregroundStyle(isSelected ? palette.accentForeground : palette.secondaryInk)
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background {
                ZStack {
                    Capsule(style: .continuous)
                        .fill(palette.linen)
                    Capsule(style: .continuous)
                        .fill(palette.accent)
                        .opacity(isSelected ? 1 : 0)
                        .animation(
                            EditorialMotion.resolve(EditorialMotion.segmentedGlide, reduceMotion: reduceMotion),
                            value: isSelected
                        )
                }
            }
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(
                        isSelected ? Color.clear : (palette.isHighContrast ? palette.structuralRule : palette.hairline),
                        lineWidth: palette.isHighContrast ? 1.0 : 0.5
                    )
            )
            .frame(minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.96, pressedOpacity: 0.90))
        .hoverEffect(.highlight)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Horizontal scrollable strip of unified sidebar filter chips with pure-GPU spring pill transitions.
public struct StudioSidebarFilterStrip: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isDirectorySearchAnimating) private var isDirectorySearchAnimating

    public let options: [StudioSidebarFilterOption]
    @Binding public var selection: String

    public init(options: [StudioSidebarFilterOption], selection: Binding<String>) {
        self.options = options
        self._selection = selection
    }

    public var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(options) { option in
                    StudioSidebarFilterChip(
                        title: option.title,
                        count: option.count,
                        systemImage: option.systemImage,
                        isSelected: selection == option.id
                    ) {
                        guard !isDirectorySearchAnimating else { return }
                        selection = option.id
                    }
                }
            }
            .padding(.trailing, 24)
            .padding(.vertical, 1)
        }
        .mask(
            HStack(spacing: 0) {
                Color.black
                LinearGradient(
                    stops: [
                        .init(color: .black, location: 0.0),
                        .init(color: .black.opacity(0.60), location: 0.52),
                        .init(color: .clear, location: 1.0)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(width: 24)
            }
        )
        .allowsHitTesting(!isDirectorySearchAnimating)
    }
}

/// Unified native section header inside every sidebar `List`.
public struct StudioSidebarSectionHeader: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    public let title: String
    public let countText: String?

    public init(_ title: String, countText: String? = nil) {
        self.title = title
        self.countText = countText
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(title)
                .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
                .foregroundStyle(palette.mutedInk)
                .lineLimit(1)
                .minimumScaleFactor(0.86)

            Spacer(minLength: 4)

            if let countText, !countText.isEmpty {
                Text(countText)
                    .font(EditorialFonts.scaledCode(11.5, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.mutedInk)
            }
        }
        .textCase(nil)
    }
}
