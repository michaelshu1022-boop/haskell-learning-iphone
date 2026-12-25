import Foundation
import SwiftUI

// MARK: - Pagination Entrance Modifier & Sidebar Rows

/// Smooth one-shot GPU entrance fade + 5pt rise strictly for newly appended `+60` paginated rows.
/// Uses a capped micro-stagger (<= 150ms) and settles to 0% idle CPU immediately after appearing.
struct HackagePaginationEntranceModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let revealRank: Int?
    @State private var isRevealed: Bool

    init(revealRank: Int?) {
        self.revealRank = revealRank
        self._isRevealed = State(initialValue: revealRank == nil)
    }

    func body(content: Content) -> some View {
        let visible = isRevealed || reduceMotion || revealRank == nil

        content
            .opacity(visible ? 1 : 0)
            .offset(y: visible ? 0 : 5)
            .onAppear {
                guard !isRevealed else { return }
                guard !reduceMotion, let rank = revealRank else {
                    isRevealed = true
                    return
                }
                let delay = Double(min(rank, 10)) * 0.015
                withAnimation(.easeOut(duration: 0.22).delay(delay)) {
                    isRevealed = true
                }
            }
    }
}

struct HackageSidebarEmptyStateView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    let title: String
    let message: String
    let resetLabel: String
    let onReset: () -> Void

    init(
        title: String,
        message: String,
        resetLabel: String,
        onReset: @escaping () -> Void
    ) {
        self.title = title
        self.message = message
        self.resetLabel = resetLabel
        self.onReset = onReset
    }

    var body: some View {
        VStack(spacing: 10) {
            StudioEmptyStateLottieView(size: 64)

            Text(title)
                .font(EditorialFonts.scaled(14, weight: .semibold, scale: fontScale))
                .foregroundStyle(palette.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            if !message.isEmpty {
                Text(message)
                    .font(EditorialFonts.scaled(12, scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Button(resetLabel, action: onReset)
                .buttonStyle(EditorialOutlineButtonStyle(compact: true))
                .padding(.top, 4)
        }
        .padding(.vertical, 24)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }
}

struct HackageSidebarLoadingRow: View {
    let message: String
    let palette: EditorialPalette
    let fontScale: ReaderFontScale

    init(message: String, palette: EditorialPalette, fontScale: ReaderFontScale) {
        self.message = message
        self.palette = palette
        self.fontScale = fontScale
    }

    var body: some View {
        HStack(spacing: 10) {
            ProgressView()
                .controlSize(.small)
                .tint(palette.accent)
            Text(message)
                .font(EditorialFonts.scaledFootnote(fontScale))
                .foregroundStyle(palette.secondaryInk)
        }
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }
}

struct HackageLoadMoreRow: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let shownCount: Int
    let totalCount: Int
    let action: () -> Void

    init(shownCount: Int, totalCount: Int, action: @escaping () -> Void) {
        self.shownCount = shownCount
        self.totalCount = totalCount
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "plus.circle")
                    .font(.system(size: 12, weight: .semibold))
                    .accessibilityHidden(true)

                Text("加载更多 · \(shownCount) / \(totalCount)")
                    .font(EditorialFonts.scaledFootnote(fontScale).monospacedDigit())
                    .fontWeight(.medium)
                    .lineLimit(1)
            }
            .foregroundStyle(palette.accent)
            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
            .padding(.horizontal, 12)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(palette.linen)
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: palette.isHighContrast ? 1.0 : 0.5)
            )
            .contentShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
        }
        .buttonStyle(StudioSidebarRowButtonStyle(reduceMotion: reduceMotion))
        .hoverEffect(.highlight)
        .listRowInsets(EdgeInsets(top: 6, leading: 8, bottom: 8, trailing: 8))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .accessibilityLabel("加载更多结果，当前已显示 \(shownCount) 项，共 \(totalCount) 项")
    }
}

private struct HackageSidebarRowContent: View, Equatable {
    let title: String
    let subtitle: String
    let trailingText: String?
    let matchTier: HoogleMatchTier
    let isSelected: Bool
    let isBookmarked: Bool
    let selectionPulseToken: Int
    let bookmarkBounceToken: Int
    let palette: EditorialPalette
    let fontScale: ReaderFontScale
    let legibilityWeight: LegibilityWeight?
    let reduceMotion: Bool

    private static func matchTagLabel(for tier: HoogleMatchTier) -> String? {
        switch tier {
        case .standard: return nil
        case .alphaEquivalent: return "α-等价"
        case .reorderedArgs: return "参数重排"
        }
    }

    var body: some View {
        let selectionSpring: Animation? = reduceMotion
            ? nil
            : .spring(response: 0.28, dampingFraction: 0.84)

        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2.5) {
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
                    .animation(selectionSpring, value: isSelected)

                Text(subtitle)
                    .font(EditorialFonts.scaled(12, scale: fontScale))
                    .foregroundStyle(isSelected ? palette.secondaryInk : palette.mutedInk)
                    .lineLimit(1)
                    .animation(selectionSpring, value: isSelected)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if let matchTag = Self.matchTagLabel(for: matchTier) {
                let isAlpha = matchTier == .alphaEquivalent
                Text(matchTag)
                    .font(EditorialFonts.scaled(10, weight: isAlpha ? .semibold : .medium, scale: fontScale))
                    .foregroundStyle(isAlpha ? palette.tintedSelectionInk : palette.tintedSelectionInk.opacity(0.88))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        Capsule()
                            .fill(isAlpha ? palette.tintedSelectionFill : palette.tintedSelectionFill.opacity(0.72))
                    )
                    .overlay(
                        Capsule()
                            .strokeBorder(
                                isAlpha
                                    ? palette.tintedSelectionBorder
                                    : palette.tintedSelectionBorder.opacity(0.78),
                                lineWidth: palette.isHighContrast ? 1.0 : 0.5
                            )
                    )
                    .fixedSize()
            }

            if isBookmarked {
                StudioBookmarkGlyph(
                    isBookmarked: true,
                    size: 10,
                    reduceMotion: reduceMotion,
                    bounceTrigger: bookmarkBounceToken
                )
                .transition(.scale(scale: 0.35).combined(with: .opacity))
            }

            if let trailingText, !trailingText.isEmpty {
                Text(trailingText)
                    .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale))
                    .foregroundStyle(isSelected ? palette.accent : palette.mutedInk)
                    .fixedSize()
                    .animation(selectionSpring, value: isSelected)
            }
        }
        .animation(
            reduceMotion ? nil : .spring(response: 0.30, dampingFraction: 0.56),
            value: isBookmarked
        )
        .padding(.leading, 16)
        .padding(.trailing, 10)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(palette.accentTint)
                .overlay(
                    RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                        .strokeBorder(
                            palette.tintedSelectionBorder.opacity(palette.isHighContrast ? 1.0 : 0.55),
                            lineWidth: palette.isHighContrast ? 1.0 : 0.5
                        )
                )
                .opacity(isSelected ? 1 : 0)
                .animation(selectionSpring, value: isSelected)
        )
        .overlay(alignment: .leading) {
            // Always mounted for invariant cell topology; pure-GPU vertical rail bloom + one-shot concentric pulse
            ZStack {
                StudioSidebarSelectPulse(
                    trigger: selectionPulseToken,
                    reduceMotion: reduceMotion
                )

                StudioSidebarSelectionRail(
                    isSelected: isSelected,
                    reduceMotion: reduceMotion
                )
            }
            .frame(width: 2.5, height: 18)
            .padding(.leading, 4)
            .accessibilityHidden(true)
        }
        .contentShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
    }
}

struct HackageSidebarRow: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let title: String
    let subtitle: String
    let trailingText: String?
    var matchTier: HoogleMatchTier = .standard
    let rowState: HackageSidebarRowState
    let paginationRevealRank: Int?
    let action: () -> Void
    let onToggleBookmark: () -> Void

    init(
        title: String,
        subtitle: String,
        trailingText: String?,
        matchTier: HoogleMatchTier = .standard,
        rowState: HackageSidebarRowState,
        paginationRevealRank: Int?,
        action: @escaping () -> Void,
        onToggleBookmark: @escaping () -> Void
    ) {
        self.title = title
        self.subtitle = subtitle
        self.trailingText = trailingText
        self.matchTier = matchTier
        self.rowState = rowState
        self.paginationRevealRank = paginationRevealRank
        self.action = action
        self.onToggleBookmark = onToggleBookmark
    }

    var body: some View {
        let isSelected = rowState.isSelected
        let isBookmarked = rowState.isBookmarked

        Button(action: action) {
            HackageSidebarRowContent(
                title: title,
                subtitle: subtitle,
                trailingText: trailingText,
                matchTier: matchTier,
                isSelected: isSelected,
                isBookmarked: isBookmarked,
                selectionPulseToken: rowState.selectionPulseToken,
                bookmarkBounceToken: rowState.bookmarkBounceToken,
                palette: palette,
                fontScale: fontScale,
                legibilityWeight: legibilityWeight,
                reduceMotion: reduceMotion
            )
            .equatable()
        }
        .buttonStyle(StudioSidebarRowButtonStyle(reduceMotion: reduceMotion))
        .hoverEffect(.highlight)
        .modifier(HackagePaginationEntranceModifier(revealRank: paginationRevealRank))
        .contextMenu {
            Button(action: onToggleBookmark) {
                Label(
                    isBookmarked ? "取消收藏" : "收藏",
                    systemImage: isBookmarked ? "bookmark.slash" : "bookmark"
                )
            }
        }
        .listRowInsets(EdgeInsets(top: 2, leading: 8, bottom: 2, trailing: 8))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
