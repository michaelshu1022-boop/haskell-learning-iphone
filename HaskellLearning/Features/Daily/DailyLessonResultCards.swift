import Foundation
import SwiftUI

// MARK: - Daily Lesson Result Subcards & Bottom Action Bar

struct DailyResultTomorrowSliceCard: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight

    let tomorrow: DailyTomorrowSlice

    init(tomorrow: DailyTomorrowSlice) {
        self.tomorrow = tomorrow
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "sunrise.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(DuolingoTactileIconKind.reader.foregroundAccent(isDark: palette.isDark))
                    .accessibilityHidden(true)
                Text("明天切片 · 约 \(tomorrow.estimatedTotalMinutes) 分钟")
                    .font(
                        EditorialFonts.scaled(
                            13,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .bold, bold: .bold),
                            scale: fontScale
                        )
                    )
                    .monospacedDigit()
                    .foregroundStyle(DuolingoTactileIconKind.reader.foregroundAccent(isDark: palette.isDark))

                Spacer(minLength: 6)

                Text("第 \(tomorrow.chapter.formattedNumber) 章 · \(tomorrow.sectionIndex)/\(tomorrow.totalSections) 节")
                    .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.mutedInk)
            }

            Text(tomorrow.section.heading)
                .font(
                    EditorialFonts.scaled(
                        15.5,
                        weight: .bold,
                        design: .serif,
                        scale: fontScale
                    )
                )
                .foregroundStyle(palette.ink)
                .fixedSize(horizontal: false, vertical: true)

            Text("《\(tomorrow.chapter.title)》· 明天约 \(tomorrow.estimatedTotalMinutes) 分钟，咱们接着把函数式直觉养得更顺手！")
                .font(EditorialFonts.scaledFootnote(fontScale))
                .foregroundStyle(palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .craftTactileCard(
            palette: palette,
            cornerRadius: StudioRadius.lg,
            bevelColor: DuolingoTactileIconKind.reader.lipColor.opacity(palette.isDark ? 0.30 : 0.18)
        )
        .accessibilityIdentifier("dailyResultTomorrowSliceCard")
    }
}

struct DailyResultReviewSuggestionCard: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight

    let dueCount: Int
    let unmasteredCount: Int
    let totalCount: Int
    let onTriggerReview: () -> Void

    init(
        dueCount: Int,
        unmasteredCount: Int,
        totalCount: Int,
        onTriggerReview: @escaping () -> Void
    ) {
        self.dueCount = dueCount
        self.unmasteredCount = unmasteredCount
        self.totalCount = totalCount
        self.onTriggerReview = onTriggerReview
    }

    private var hasReviewItems: Bool {
        totalCount > 0
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                DuolingoTactileIconView(
                    kind: .reduction,
                    isActive: hasReviewItems,
                    isDark: palette.isDark,
                    size: 24
                )
                Text(hasReviewItems ? "趁热打铁 · 今日待复习" : "顺手热身 · 概念复习")
                    .font(
                        EditorialFonts.scaled(
                            13.5,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .bold, bold: .bold),
                            scale: fontScale
                        )
                    )
                    .foregroundStyle(palette.ink)

                Spacer(minLength: 4)

                if hasReviewItems {
                    Text("\(totalCount) 项待刷")
                        .font(EditorialFonts.scaledCode(11, weight: .bold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(palette.verified)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(
                            Capsule(style: .continuous)
                                .fill(palette.verifiedTint)
                        )
                }
            }

            Text(
                hasReviewItems
                    ? "眼下有 \(dueCount) 张到期概念卡、\(unmasteredCount) 个待巩固检查点，点下方按钮 2 分钟就能顺手巩固！"
                    : "眼下没有到期卡，记忆库干干净净；想随便翻几张旧卡热身也随时欢迎！"
            )
            .font(EditorialFonts.scaled(13.5, scale: fontScale).monospacedDigit())
            .foregroundStyle(palette.secondaryInk)
            .fixedSize(horizontal: false, vertical: true)

            if !hasReviewItems {
                Button {
                    StudioHaptics.selection()
                    onTriggerReview()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "rectangle.stack")
                            .font(.caption.weight(.semibold))
                            .accessibilityHidden(true)
                        Text("随便翻几张旧卡热身")
                            .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.bold))
                            .accessibilityHidden(true)
                    }
                    .foregroundStyle(palette.accent)
                    .frame(minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("dailyResultReviewButton")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .craftTactileCard(
            palette: palette,
            cornerRadius: StudioRadius.lg,
            bevelColor: DuolingoTactileIconKind.reduction.lipColor.opacity(palette.isDark ? 0.32 : 0.20)
        )
        .accessibilityIdentifier("dailyResultReviewSuggestionCard")
    }
}

struct DailyResultBottomActionBar: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    let totalReviewCount: Int
    let isRegularWidth: Bool
    let onTriggerReview: () -> Void
    let onEnterChapterReader: () -> Void
    let onReturnHome: () -> Void

    init(
        totalReviewCount: Int,
        isRegularWidth: Bool,
        onTriggerReview: @escaping () -> Void,
        onEnterChapterReader: @escaping () -> Void,
        onReturnHome: @escaping () -> Void
    ) {
        self.totalReviewCount = totalReviewCount
        self.isRegularWidth = isRegularWidth
        self.onTriggerReview = onTriggerReview
        self.onEnterChapterReader = onEnterChapterReader
        self.onReturnHome = onReturnHome
    }

    private var hasReviewItems: Bool {
        totalReviewCount > 0
    }

    private var dailyPrimaryInk: Color {
        Color(hex: 0x3A2400)
    }

    var body: some View {
        VStack(spacing: 0) {
            HairlineDivider(structural: true)

            VStack(spacing: 6) {
                if hasReviewItems {
                    Button {
                        StudioHaptics.impact()
                        onTriggerReview()
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "rectangle.stack.fill")
                                .font(.caption.weight(.bold))
                                .accessibilityHidden(true)
                            Text("顺手复习（\(totalReviewCount) 项）")
                                .font(EditorialFonts.scaled(15, weight: .bold, scale: fontScale).monospacedDigit())
                            Image(systemName: "arrow.right")
                                .font(.caption.weight(.bold))
                                .accessibilityHidden(true)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(
                        DuolingoTactileButtonStyle(
                            kind: .reduction,
                            foregroundColor: .white,
                            cornerRadius: 14,
                            lipHeight: 3.5
                        )
                    )
                    .accessibilityIdentifier("dailyResultReviewButton")

                    HStack(spacing: 12) {
                        Button {
                            StudioHaptics.selection()
                            onEnterChapterReader()
                        } label: {
                            Text("进精读看全文")
                                .font(EditorialFonts.scaled(14, weight: .semibold, scale: fontScale))
                                .foregroundStyle(palette.accent)
                                .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.98, pressedOpacity: 0.78))
                        .accessibilityIdentifier("dailyResultEnterReaderButton")

                        Button {
                            StudioHaptics.selection()
                            onReturnHome()
                        } label: {
                            Text("先歇会儿 · 回主页")
                                .font(EditorialFonts.scaled(14, weight: .semibold, scale: fontScale))
                                .foregroundStyle(palette.secondaryInk)
                                .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.98, pressedOpacity: 0.78))
                        .accessibilityIdentifier("dailyResultReturnHomeButton")
                    }
                } else {
                    Button {
                        StudioHaptics.impact()
                        onEnterChapterReader()
                    } label: {
                        HStack(spacing: 7) {
                            Text("意犹未尽？进精读看全文")
                                .font(EditorialFonts.scaled(15, weight: .bold, scale: fontScale))
                            Image(systemName: "arrow.right")
                                .font(.caption.weight(.bold))
                                .accessibilityHidden(true)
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
                    .accessibilityIdentifier("dailyResultEnterReaderButton")

                    Button {
                        StudioHaptics.selection()
                        onReturnHome()
                    } label: {
                        Text("先歇会儿 · 回今日主页")
                            .font(EditorialFonts.scaled(14.5, weight: .semibold, scale: fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.98, pressedOpacity: 0.78))
                    .accessibilityIdentifier("dailyResultReturnHomeButton")
                }
            }
            .dailyAdaptiveColumn(isRegular: isRegularWidth)
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 8)
        }
        .background(palette.elevatedSurface.ignoresSafeArea(edges: .bottom))
    }
}
