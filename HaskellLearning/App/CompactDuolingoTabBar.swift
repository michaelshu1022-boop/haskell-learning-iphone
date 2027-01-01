import SwiftUI

// MARK: - Opaque Craft × Duolingo Tactile Bottom Tab Bar (Original Option B 2.5D Icons)

struct CompactDuolingoTabBar: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let selectedTab: CompactRootTab
    let activeReferenceMode: AppMode?
    let isLandscape: Bool
    let onSelect: (CompactRootTab) -> Void

    private static let popSpring: Animation = .spring(response: 0.26, dampingFraction: 0.72)

    init(
        selectedTab: CompactRootTab,
        activeReferenceMode: AppMode?,
        isLandscape: Bool,
        onSelect: @escaping (CompactRootTab) -> Void
    ) {
        self.selectedTab = selectedTab
        self.activeReferenceMode = activeReferenceMode
        self.isLandscape = isLandscape
        self.onSelect = onSelect
    }

    private var activeReferenceIndicatorText: String? {
        guard let activeReferenceMode else { return nil }
        switch activeReferenceMode {
        case .hackage:
            return "Hackage"
        case .patterns:
            return "模式"
        default:
            return nil
        }
    }

    var body: some View {
        HStack(spacing: isLandscape ? 6 : 4) {
            ForEach(CompactRootTab.allCases) { tab in
                tabItemButton(for: tab)
            }
        }
        .padding(.horizontal, isLandscape ? 10 : 6)
        .padding(.top, isLandscape ? 3 : 6)
        .padding(.bottom, isLandscape ? 3 : 4)
        .frame(maxWidth: .infinity)
        .frame(height: isLandscape ? CompactTabBarMetrics.landscapeBarHeight : nil)
        .background {
            palette.elevatedSurface
                .ignoresSafeArea(edges: .bottom)
        }
        .overlay(alignment: .top) {
            Rectangle()
                .fill(palette.hairline.opacity(palette.isDark ? 0.88 : 0.72))
                .frame(height: 0.75)
        }
        .shadow(
            color: Color.black.opacity(palette.isDark ? 0.24 : 0.04),
            radius: 6,
            x: 0,
            y: -1.5
        )
    }

    private func tabItemButton(for tab: CompactRootTab) -> some View {
        let isSelected = (selectedTab == tab)
        let kind = tab.iconKind
        let referenceCue = (tab == .reference) ? activeReferenceIndicatorText : nil
        let activeLabelColor = kind.foregroundAccent(isDark: palette.isDark)
        let inactiveLabelColor = palette.mutedInk
        let pillCornerRadius: CGFloat = isLandscape ? 10 : 13

        return Button {
            onSelect(tab)
        } label: {
            Group {
                if isLandscape {
                    HStack(spacing: 4.5) {
                        DuolingoTactileIconView(
                            kind: kind,
                            isActive: isSelected,
                            isDark: palette.isDark,
                            size: 18
                        )
                        .offset(y: (!reduceMotion && isSelected) ? -1 : 0)

                        HStack(spacing: 2.5) {
                            Text(tab.title)
                                .font(.system(size: 11.5, weight: isSelected ? .bold : .medium))
                                .foregroundStyle(isSelected ? activeLabelColor : inactiveLabelColor)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)

                            if referenceCue != nil {
                                Circle()
                                    .fill(kind.foregroundAccent(isDark: palette.isDark))
                                    .frame(width: 4.5, height: 4.5)
                                    .accessibilityHidden(true)
                            }
                        }
                    }
                    .padding(.horizontal, 6)
                    // Landscape bar is `landscapeBarHeight` 40pt — keep label ≤34 so the bar
                    // is neither stretched nor clipped. Full-width contentShape covers the slot.
                    .frame(maxWidth: .infinity, minHeight: 34, maxHeight: 34)
                    .contentShape(Rectangle())
                } else {
                    VStack(spacing: 2.5) {
                        DuolingoTactileIconView(
                            kind: kind,
                            isActive: isSelected,
                            isDark: palette.isDark,
                            size: 22
                        )
                        .offset(y: (!reduceMotion && isSelected) ? -1 : 0)

                        HStack(spacing: 2.5) {
                            Text(tab.title)
                                .font(.system(size: 10.5, weight: isSelected ? .bold : .medium))
                                .foregroundStyle(isSelected ? activeLabelColor : inactiveLabelColor)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)

                            if referenceCue != nil {
                                Circle()
                                    .fill(kind.foregroundAccent(isDark: palette.isDark))
                                    .frame(width: 4.5, height: 4.5)
                                    .accessibilityHidden(true)
                            }
                        }
                        .padding(.horizontal, 2)
                    }
                    .padding(.vertical, 4)
                    .frame(maxWidth: .infinity, minHeight: 46)
                }
            }
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: pillCornerRadius, style: .continuous)
                        .fill(kind.lipColor.opacity(palette.isDark ? 0.30 : 0.16))
                        .offset(y: 1.5)

                    RoundedRectangle(cornerRadius: pillCornerRadius, style: .continuous)
                        .fill(kind.tintFill(isDark: palette.isDark).opacity(palette.isDark ? 0.88 : 0.84))
                        .overlay(
                            RoundedRectangle(cornerRadius: pillCornerRadius, style: .continuous)
                                .strokeBorder(
                                    kind.faceColor.opacity(palette.isDark ? 0.28 : 0.18),
                                    lineWidth: palette.isHighContrast ? 1.15 : 0.75
                                )
                        )
                }
                .padding(.bottom, 1.5)
                .opacity(isSelected ? 1.0 : 0.0)
                .animation(
                    reduceMotion ? nil : .easeOut(duration: 0.16),
                    value: isSelected
                )
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(referenceCue.map { "\(tab.title) · \($0)" } ?? tab.title)
        .accessibilityIdentifier("compactDuolingoTab_\(tab.rawValue)")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : [.isButton])
        .accessibilityShowsLargeContentViewer {
            Image(systemName: tab.largeContentSymbol)
            Text(tab.title)
        }
        .accessibilityHint(
            (tab == .reference && isSelected && activeReferenceMode != nil)
                ? "再次轻点返回速查入口"
                : ""
        )
    }
}
