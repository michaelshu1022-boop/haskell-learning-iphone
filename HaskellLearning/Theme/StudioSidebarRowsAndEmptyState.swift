import SwiftUI

// MARK: - Unified Sidebar Rows, Index Badge & Empty State

/// Unified native iPadOS sidebar row shared identically across all 5 workspace sidebars.
/// Soft tonal selection highlight, inline-markdown title (zero raw backticks), concise 1-line subtitle,
/// automatic `@Environment(\.studioFontScale)` typography scaling, zero CSS borders, zero shadows, zero blur layers.
public struct StudioSidebarRow<Leading: View, Trailing: View>: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    public let title: String
    public let subtitle: String?
    public let isSelected: Bool
    public let isMonospacedTitle: Bool
    public let titleLineLimit: Int?
    public let action: () -> Void
    private let leading: Leading
    private let trailing: Trailing

    public init(
        title: String,
        subtitle: String? = nil,
        isSelected: Bool,
        isMonospacedTitle: Bool = false,
        titleLineLimit: Int? = 2,
        action: @escaping () -> Void,
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.title = title
        self.subtitle = subtitle
        self.isSelected = isSelected
        self.isMonospacedTitle = isMonospacedTitle
        self.titleLineLimit = titleLineLimit
        self.action = action
        self.leading = leading()
        self.trailing = trailing()
    }

    public var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 8) {
                leading

                VStack(alignment: .leading, spacing: 2.5) {
                    if isMonospacedTitle {
                        Text(title)
                            .font(EditorialFonts.scaledCode(
                                14,
                                weight: EditorialFonts.weight(
                                    for: legibilityWeight,
                                    regular: isSelected ? .semibold : .medium,
                                    bold: .bold
                                ),
                                scale: fontScale
                            ))
                            .foregroundStyle(isSelected ? palette.accent : palette.ink)
                            .lineLimit(1)
                    } else {
                        EditorialInlineText(
                            title,
                            font: EditorialFonts.scaled(
                                14,
                                weight: EditorialFonts.weight(
                                    for: legibilityWeight,
                                    regular: isSelected ? .semibold : .medium,
                                    bold: .bold
                                ),
                                scale: fontScale
                            ),
                            color: isSelected ? palette.accent : palette.ink,
                            codePointSize: 12.5,
                            lineSpacing: 1.5,
                            lineLimit: titleLineLimit,
                            showCodeBackground: false
                        )
                        .fixedSize(horizontal: false, vertical: true)
                    }

                    if let subtitle, !subtitle.isEmpty {
                        EditorialInlineText(
                            subtitle,
                            font: EditorialFonts.scaled(12, scale: fontScale),
                            color: isSelected ? palette.secondaryInk : palette.mutedInk,
                            codePointSize: 11.5,
                            lineSpacing: 1,
                            lineLimit: 1,
                            showCodeBackground: false
                        )
                        .minimumScaleFactor(0.90)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                trailing
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: EditorialMetrics.sidebarRowCornerRadius, style: .continuous)
                    .fill(isSelected ? palette.accentTint : Color.clear)
            )
            .overlay(alignment: .leading) {
                StudioSidebarSelectionRail(isSelected: isSelected, reduceMotion: reduceMotion)
                    .padding(.leading, 2.5)
            }
            .contentShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
        }
        .buttonStyle(StudioSidebarRowButtonStyle(reduceMotion: reduceMotion))
        .hoverEffect(.highlight)
        .listRowInsets(EdgeInsets(top: 2, leading: 8, bottom: 2, trailing: 8))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

public extension StudioSidebarRow where Leading == EmptyView, Trailing == EmptyView {
    init(
        title: String,
        subtitle: String? = nil,
        isSelected: Bool,
        isMonospacedTitle: Bool = false,
        titleLineLimit: Int? = 2,
        action: @escaping () -> Void
    ) {
        self.init(
            title: title,
            subtitle: subtitle,
            isSelected: isSelected,
            isMonospacedTitle: isMonospacedTitle,
            titleLineLimit: titleLineLimit,
            action: action,
            leading: { EmptyView() },
            trailing: { EmptyView() }
        )
    }
}

public extension StudioSidebarRow where Trailing == EmptyView {
    init(
        title: String,
        subtitle: String? = nil,
        isSelected: Bool,
        isMonospacedTitle: Bool = false,
        titleLineLimit: Int? = 2,
        action: @escaping () -> Void,
        @ViewBuilder leading: () -> Leading
    ) {
        self.init(
            title: title,
            subtitle: subtitle,
            isSelected: isSelected,
            isMonospacedTitle: isMonospacedTitle,
            titleLineLimit: titleLineLimit,
            action: action,
            leading: leading,
            trailing: { EmptyView() }
        )
    }
}

public extension StudioSidebarRow where Leading == EmptyView {
    init(
        title: String,
        subtitle: String? = nil,
        isSelected: Bool,
        isMonospacedTitle: Bool = false,
        titleLineLimit: Int? = 2,
        action: @escaping () -> Void,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.init(
            title: title,
            subtitle: subtitle,
            isSelected: isSelected,
            isMonospacedTitle: isMonospacedTitle,
            titleLineLimit: titleLineLimit,
            action: action,
            leading: { EmptyView() },
            trailing: trailing
        )
    }
}

/// Compact tabular monospace index badge for `StudioSidebarRow` (e.g., "01", "P1", "λ").
public struct StudioSidebarIndexBadge: View {
    @Environment(\.editorialPalette) private var palette

    public let text: String
    public let isSelected: Bool
    public let isCompleted: Bool

    public init(_ text: String, isSelected: Bool = false, isCompleted: Bool = false) {
        self.text = text
        self.isSelected = isSelected
        self.isCompleted = isCompleted
    }

    public var body: some View {
        Text(text)
            .font(EditorialFonts.monoNumeral)
            .fontWeight(.semibold)
            .foregroundStyle(
                isSelected
                    ? palette.accentForeground
                    : (isCompleted ? palette.verified : palette.mutedInk)
            )
            .frame(minWidth: 26, minHeight: 24)
            .padding(.horizontal, 4)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                    .fill(
                        isSelected
                            ? palette.accent
                            : (isCompleted ? palette.verifiedTint : palette.linen)
                    )
            )
    }
}

/// Unified empty state for sidebar search/filter misses.
public struct StudioSidebarEmptyState: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    public let systemImage: String
    public let title: String
    public let message: String
    public let resetLabel: String?
    public let onReset: (() -> Void)?

    public init(
        systemImage: String = "magnifyingglass",
        title: String,
        message: String = "",
        resetLabel: String? = "重置筛选",
        onReset: (() -> Void)? = nil
    ) {
        self.systemImage = systemImage
        self.title = title
        self.message = message
        self.resetLabel = resetLabel
        self.onReset = onReset
    }

    public var body: some View {
        VStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.system(size: fontScale.scaledPoints(20), weight: .regular))
                .foregroundStyle(palette.mutedInk)
                .accessibilityHidden(true)

            Text(title)
                .font(EditorialFonts.scaled(13.5, weight: .semibold, scale: fontScale))
                .foregroundStyle(palette.secondaryInk)
                .multilineTextAlignment(.center)

            if !message.isEmpty {
                Text(message)
                    .font(EditorialFonts.scaled(12, scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
                    .multilineTextAlignment(.center)
            }

            if let resetLabel, let onReset {
                Button(resetLabel, action: onReset)
                    .buttonStyle(EditorialOutlineButtonStyle(compact: true))
                    .padding(.top, 4)
            }
        }
        .padding(.vertical, 28)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }
}
