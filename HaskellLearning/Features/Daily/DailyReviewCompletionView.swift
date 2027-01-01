import Foundation
import SwiftUI

// MARK: - Daily Review Completion Summary View

/// Clean, celebratory completion summary for Daily Review.
/// Preserves the Lottie verification badge, study continuity pill, metric tiles,
/// and all secondary deck-reload / tab-switch / finish callbacks with concise copy.
struct DailyReviewCompletionView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    let completedTab: DailyReviewTab
    let streakDays: Int
    let rememberedCount: Int
    let solvedCheckpointCount: Int
    let needsReinforceCount: Int
    let hasOtherUnfinishedTab: Bool
    let otherTabRemainingCount: Int
    let remainingDueCards: Int
    let hasFlashcardsAvailable: Bool
    let onSwitchToOtherTab: () -> Void
    let onReloadFlashcards: (Bool) -> Void
    let onFinish: () -> Void

    internal init(
        completedTab: DailyReviewTab,
        streakDays: Int,
        rememberedCount: Int,
        solvedCheckpointCount: Int,
        needsReinforceCount: Int,
        hasOtherUnfinishedTab: Bool,
        otherTabRemainingCount: Int,
        remainingDueCards: Int,
        hasFlashcardsAvailable: Bool,
        onSwitchToOtherTab: @escaping () -> Void,
        onReloadFlashcards: @escaping (Bool) -> Void,
        onFinish: @escaping () -> Void
    ) {
        self.completedTab = completedTab
        self.streakDays = streakDays
        self.rememberedCount = rememberedCount
        self.solvedCheckpointCount = solvedCheckpointCount
        self.needsReinforceCount = needsReinforceCount
        self.hasOtherUnfinishedTab = hasOtherUnfinishedTab
        self.otherTabRemainingCount = otherTabRemainingCount
        self.remainingDueCards = remainingDueCards
        self.hasFlashcardsAvailable = hasFlashcardsAvailable
        self.onSwitchToOtherTab = onSwitchToOtherTab
        self.onReloadFlashcards = onReloadFlashcards
        self.onFinish = onFinish
    }

    private var isRegularWidth: Bool {
        horizontalSizeClass == .regular
    }

    private var dailyPrimaryInk: Color {
        Color(hex: 0x3A2400)
    }

    private var headlineText: String {
        if completedTab == .flashcards {
            return CompanionVoice.reviewAllClearTitle(rememberedCount: rememberedCount)
        }
        return solvedCheckpointCount == 0 ? "检查点已清零" : "检查点全拿下"
    }

    /// Nothing was due, so there is no result to recap and the subtitle has to explain the empty page.
    private var isEmptyVisit: Bool {
        rememberedCount == 0 && solvedCheckpointCount == 0 && needsReinforceCount == 0
    }

    private var subtitleText: String {
        if completedTab == .flashcards {
            return CompanionVoice.reviewAllClearSubtitle(rememberedCount: rememberedCount)
        }
        if solvedCheckpointCount == 0 {
            return "眼下没有卡壳的检查点，去精读新章节或刷几张闪卡吧。"
        }
        return "刚攻克 \(solvedCheckpointCount) 道检查点，已同步回精读章节。"
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 18) {
                    celebrationHeader
                    if !isEmptyVisit {
                        metricsSummaryCard
                    }
                    secondaryActionsSection
                }
                .frame(maxWidth: EditorialMetrics.proseFocusedWidth)
                .padding(.horizontal, 16)
                .padding(.vertical, 20)
                .frame(maxWidth: .infinity)
            }

            pinnedFinishFooter
        }
    }

    // MARK: - Celebration Hero

    private var celebrationHeader: some View {
        VStack(spacing: 10) {
            StudioVerificationLottieBadge(size: 44, isPlaying: !reduceMotion)
                .padding(.top, 8)

            Text(headlineText)
                .font(
                    EditorialFonts.scaled(
                        23,
                        weight: .bold,
                        design: .serif,
                        scale: fontScale
                    )
                )
                .foregroundStyle(palette.ink)
                .multilineTextAlignment(.center)
                .accessibilityLabel(isEmptyVisit ? headlineText : "\(headlineText)。\(subtitleText)")

            if isRegularWidth || isEmptyVisit {
                Text(subtitleText)
                    .font(EditorialFonts.scaledFootnote(fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 6) {
                Image(systemName: "flame.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(DuolingoTactileIconKind.daily.foregroundAccent(isDark: palette.isDark))
                    .accessibilityHidden(true)
                Text(streakDays > 0 ? "连续 \(streakDays) 天" : "第 1 天")
                    .font(EditorialFonts.scaled(13, weight: .bold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(DuolingoTactileIconKind.daily.foregroundAccent(isDark: palette.isDark))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(
                Capsule(style: .continuous)
                    .fill(DuolingoTactileIconKind.daily.tintFill(isDark: palette.isDark))
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(DuolingoTactileIconKind.daily.lipColor.opacity(0.32), lineWidth: 0.75)
            )
            .padding(.top, 2)
            .accessibilityLabel(streakDays > 0 ? "连续打卡 \(streakDays) 天" : "今天开启第 1 天")
            .accessibilityIdentifier("dailyReviewStreakPill")
        }
    }

    // MARK: - Concise Metric Recap Card

    private var metricsSummaryCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                metricTile(
                    value: "\(rememberedCount)",
                    label: "掌握闪卡",
                    tint: palette.verified,
                    fill: palette.verifiedTint
                )

                metricTile(
                    value: "\(solvedCheckpointCount)",
                    label: "攻克检查点",
                    tint: palette.accent,
                    fill: palette.accentTint
                )
            }

            if needsReinforceCount > 0 {
                HairlineDivider()

                HStack(spacing: 8) {
                    Circle()
                        .fill(palette.warn)
                        .frame(width: 7, height: 7)
                        .accessibilityHidden(true)
                    Text("\(needsReinforceCount) 张待再巩固")
                        .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale).monospacedDigit())
                        .foregroundStyle(palette.secondaryInk)
                }
                .accessibilityLabel("另有 \(needsReinforceCount) 张闪卡留在待巩固队列")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .craftTactileCard(
            palette: palette,
            cornerRadius: StudioRadius.md,
            bevelColor: palette.verified.opacity(palette.isDark ? 0.34 : 0.22)
        )
    }

    private func metricTile(
        value: String,
        label: String,
        tint: Color,
        fill: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(EditorialFonts.scaled(24, weight: .bold, design: .serif, scale: fontScale).monospacedDigit())
                .foregroundStyle(tint)
            Text(label)
                .font(EditorialFonts.scaled(12.5, weight: .medium, scale: fontScale))
                .foregroundStyle(palette.secondaryInk)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(fill.opacity(palette.isDark ? 0.55 : 0.72))
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(tint.opacity(0.24), lineWidth: 0.75)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label) \(value)")
    }

    // MARK: - Secondary Actions & Pinned Finish Footer

    @ViewBuilder
    private var secondaryActionsSection: some View {
        if hasOtherUnfinishedTab {
            Button {
                StudioHaptics.selection()
                onSwitchToOtherTab()
            } label: {
                HStack(spacing: 8) {
                    Image(
                        systemName: completedTab == .flashcards
                            ? DailyReviewTab.checkpoints.systemImage
                            : DailyReviewTab.flashcards.systemImage
                    )
                    .font(.subheadline.weight(.semibold))
                    .accessibilityHidden(true)
                    Text(
                        completedTab == .flashcards
                            ? "继续检查点 · \(otherTabRemainingCount)"
                            : "继续闪卡 · \(otherTabRemainingCount)"
                    )
                    .font(EditorialFonts.scaled(14.5, weight: .semibold, scale: fontScale).monospacedDigit())
                }
                .foregroundStyle(palette.accent)
                .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
                .background(
                    RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                        .fill(palette.accentTint.opacity(0.75))
                        .overlay(
                            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                                .strokeBorder(palette.accent.opacity(0.28), lineWidth: 0.75)
                        )
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.98, pressedOpacity: 0.88))
        }

        if completedTab == .flashcards && remainingDueCards > 0 {
            Button {
                StudioHaptics.selection()
                onReloadFlashcards(false)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption.weight(.bold))
                        .accessibilityHidden(true)
                    Text("再刷一轮 · \(remainingDueCards)")
                        .font(EditorialFonts.scaled(13.5, weight: .medium, scale: fontScale).monospacedDigit())
                }
                .foregroundStyle(palette.secondaryInk)
                .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("再刷一轮到期闪卡，剩余 \(remainingDueCards) 张")
        } else if completedTab == .flashcards && hasFlashcardsAvailable {
            Button {
                StudioHaptics.selection()
                onReloadFlashcards(true)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.caption.weight(.bold))
                        .accessibilityHidden(true)
                    Text("热身抽卡")
                        .font(EditorialFonts.scaled(13.5, weight: .medium, scale: fontScale))
                }
                .foregroundStyle(palette.secondaryInk)
                .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("随机抽取旧卡热身复习")
        }
    }

    private var pinnedFinishFooter: some View {
        VStack(spacing: 0) {
            HairlineDivider(structural: true)

            Button {
                StudioHaptics.impact()
                onFinish()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.subheadline.weight(.bold))
                        .accessibilityHidden(true)
                    Text(isRegularWidth ? "收工！返回今日日课" : "返回日课")
                        .font(EditorialFonts.scaled(15.5, weight: .bold, scale: fontScale))
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(
                DuolingoTactileButtonStyle(
                    kind: .daily,
                    foregroundColor: dailyPrimaryInk,
                    cornerRadius: 14,
                    lipHeight: 3.5
                )
            )
            .frame(maxWidth: EditorialMetrics.proseFocusedWidth)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .accessibilityLabel("返回今日日课")
            .accessibilityIdentifier("dailyReviewFinishButton")
        }
        .background(palette.elevatedSurface.ignoresSafeArea(edges: .bottom))
    }
}
