import Foundation
import SwiftUI

// MARK: - Daily Lesson Result Summary Card & Bottom Action Bar

struct DailyResultSummaryCard: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    let plan: DailyLessonPlan
    let completedSet: Set<String>
    let tomorrowSlice: DailyTomorrowSlice?
    let reviewSnapshot: DailyReviewSnapshot
    let isRegularWidth: Bool
    let onRevisitStep: (DailyLessonStep) -> Void
    let onTriggerReview: () -> Void

    internal init(
        plan: DailyLessonPlan,
        completedSet: Set<String>,
        tomorrowSlice: DailyTomorrowSlice?,
        reviewSnapshot: DailyReviewSnapshot,
        isRegularWidth: Bool,
        onRevisitStep: @escaping (DailyLessonStep) -> Void,
        onTriggerReview: @escaping () -> Void
    ) {
        self.plan = plan
        self.completedSet = completedSet
        self.tomorrowSlice = tomorrowSlice
        self.reviewSnapshot = reviewSnapshot
        self.isRegularWidth = isRegularWidth
        self.onRevisitStep = onRevisitStep
        self.onTriggerReview = onTriggerReview
    }

    private var hasReviewItems: Bool {
        reviewSnapshot.totalCount > 0
    }

    var body: some View {
        let readingDone = completedSet.contains(plan.readingTask.taskId)
        let practiceDone = completedSet.contains(plan.practiceTask.taskId)
        let referenceDone = completedSet.contains(plan.referenceTask.taskId)

        VStack(alignment: .leading, spacing: MicroLessonRhythm.blockSpacing) {
            // 1. 3-Step Visual Check Strip (Compact) / Detailed Recap List (Regular)
            if isRegularWidth {
                VStack(alignment: .leading, spacing: 8) {
                    regularTaskRow(step: .reading, title: plan.readingTask.section.heading, isDone: readingDone)
                    HairlineDivider()
                    regularTaskRow(step: .practice, title: plan.practiceTask.primaryTitle, isDone: practiceDone)
                    HairlineDivider()
                    regularTaskRow(step: .reference, title: plan.referenceTask.primaryTitle, isDone: referenceDone)
                }
            } else {
                HStack(spacing: 8) {
                    compactStepPill(step: .reading, detail: plan.readingTask.section.heading, isDone: readingDone)
                    compactStepPill(step: .practice, detail: plan.practiceTask.primaryTitle, isDone: practiceDone)
                    compactStepPill(step: .reference, detail: plan.referenceTask.primaryTitle, isDone: referenceDone)
                }
            }

            // 2. Compact Tomorrow Slice Preview Strip
            if let tomorrow = tomorrowSlice {
                HairlineDivider(structural: true)
                tomorrowPreviewStrip(tomorrow: tomorrow)
            }

            // 3. Compact Due-Review Visual Badge Row
            HairlineDivider(structural: true)
            reviewBadgeRow
        }
        .padding(MicroLessonRhythm.surfacePadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .microLessonTintedSurface(palette: palette, cornerRadius: StudioRadius.lg)
    }

    private func compactStepPill(step: DailyLessonStep, detail: String, isDone: Bool) -> some View {
        Button {
            StudioHaptics.selection()
            onRevisitStep(step)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: isDone ? "checkmark.circle.fill" : "circle.dashed")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(isDone ? palette.jade : palette.mutedInk)
                    .accessibilityHidden(true)
                Text(step.shortTitle)
                    .font(MicroLessonTypography.meta(scale: fontScale))
                    .foregroundStyle(isDone ? palette.ink : palette.secondaryInk)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
            .padding(.horizontal, 6)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(isDone ? palette.jadeTint.opacity(palette.isDark ? 0.35 : 0.55) : palette.folio)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(step.shortTitle)：\(detail.withoutInlineCodeMarks)，\(isDone ? "已完成" : "未完成，轻点回顾")")
    }

    private func regularTaskRow(step: DailyLessonStep, title: String, isDone: Bool) -> some View {
        Button {
            StudioHaptics.selection()
            onRevisitStep(step)
        } label: {
            HStack(spacing: 10) {
                DuolingoTactileIconView(
                    kind: step.iconKind,
                    isActive: isDone,
                    isDark: palette.isDark,
                    size: 24
                )
                VStack(alignment: .leading, spacing: 2) {
                    Text(step.shortTitle)
                        .font(MicroLessonTypography.meta(scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                    EditorialInlineText(
                        title,
                        font: MicroLessonTypography.compactBody(scale: fontScale),
                        codePointSize: fontScale.scaledCodePoints(13.5),
                        lineLimit: 1,
                        showCodeBackground: false,
                        scalesWithEnvironment: false
                    )
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: isDone ? "checkmark.circle.fill" : "chevron.right")
                    .font(isDone ? .body : .caption.weight(.semibold))
                    .foregroundStyle(isDone ? palette.jade : palette.accent)
            }
            .frame(minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(step.title)：\(title.withoutInlineCodeMarks)，\(isDone ? "已完成" : "去完成")")
    }

    private func tomorrowPreviewStrip(tomorrow: DailyTomorrowSlice) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: "sunrise.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(DuolingoTactileIconKind.reader.foregroundAccent(isDark: palette.isDark))
                    .accessibilityHidden(true)

                Text("明日 · Ch.\(tomorrow.chapter.formattedNumber) \(tomorrow.sectionIndex)/\(tomorrow.totalSections)")
                    .font(MicroLessonTypography.metaCode(scale: fontScale))
                    .foregroundStyle(DuolingoTactileIconKind.reader.foregroundAccent(isDark: palette.isDark))
                    .lineLimit(1)

                Spacer(minLength: 6)

                Text("\(tomorrow.estimatedTotalMinutes)m")
                    .font(MicroLessonTypography.metaCode(scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
            }

            EditorialInlineText(
                tomorrow.section.heading,
                font: MicroLessonTypography.subheading(scale: fontScale),
                codePointSize: fontScale.scaledCodePoints(15),
                lineLimit: 2,
                showCodeBackground: false,
                scalesWithEnvironment: false
            )
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("明日切片：第 \(tomorrow.chapter.formattedNumber) 章第 \(tomorrow.sectionIndex) 节，\(tomorrow.section.heading.withoutInlineCodeMarks)，约 \(tomorrow.estimatedTotalMinutes) 分钟")
        .accessibilityIdentifier("dailyResultTomorrowSliceCard")
    }

    @ViewBuilder
    private var reviewBadgeRow: some View {
        if hasReviewItems {
            Button {
                StudioHaptics.selection()
                onTriggerReview()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "rectangle.stack.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.verified)
                        .accessibilityHidden(true)

                    Text("待复习")
                        .font(MicroLessonTypography.sectionLabel(scale: fontScale))
                        .foregroundStyle(palette.ink)

                    Text("\(reviewSnapshot.flashcardCount) 闪卡 · \(reviewSnapshot.checkpointCount) 检查点")
                        .font(MicroLessonTypography.metaCode(scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)

                    Spacer(minLength: 4)

                    CompactVisualStateChip(
                        icon: nil,
                        compactLabel: "\(reviewSnapshot.totalCount)",
                        regularLabel: "\(reviewSnapshot.totalCount) 项",
                        tone: .verified,
                        isCompact: !isRegularWidth,
                        accessibilityText: "共 \(reviewSnapshot.totalCount) 项待复习"
                    )
                }
                .frame(minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("待复习 \(reviewSnapshot.totalCount) 项，包含 \(reviewSnapshot.flashcardCount) 张闪卡和 \(reviewSnapshot.checkpointCount) 个检查点")
            .accessibilityIdentifier("dailyResultReviewSuggestionCard")
        } else {
            HStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.jade)
                    .accessibilityHidden(true)

                Text("概念复习")
                    .font(MicroLessonTypography.sectionLabel(scale: fontScale))
                    .foregroundStyle(palette.ink)

                Spacer(minLength: 6)

                Button {
                    StudioHaptics.selection()
                    onTriggerReview()
                } label: {
                    HStack(spacing: 4) {
                        Text(isRegularWidth ? "随便翻几张旧卡热身" : "热身")
                            .font(MicroLessonTypography.meta(scale: fontScale))
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.bold))
                            .accessibilityHidden(true)
                    }
                    .foregroundStyle(palette.accent)
                    .frame(minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("眼下没有到期卡，点此随便翻几张旧卡热身")
                .accessibilityIdentifier("dailyResultReviewButton")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("dailyResultReviewSuggestionCard")
        }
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

    internal init(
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
                            Text(isRegularWidth ? "顺手复习（\(totalReviewCount) 项）" : "顺手复习 (\(totalReviewCount))")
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
                    .accessibilityLabel("顺手复习，共 \(totalReviewCount) 项")
                    .accessibilityIdentifier("dailyResultReviewButton")

                    HStack(spacing: 12) {
                        Button {
                            StudioHaptics.selection()
                            onEnterChapterReader()
                        } label: {
                            Text(isRegularWidth ? "进精读看全文" : "看全文")
                                .font(EditorialFonts.scaled(14, weight: .semibold, scale: fontScale))
                                .foregroundStyle(palette.accent)
                                .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.98, pressedOpacity: 0.78))
                        .accessibilityLabel("进精读看全文")
                        .accessibilityIdentifier("dailyResultEnterReaderButton")

                        Button {
                            StudioHaptics.selection()
                            onReturnHome()
                        } label: {
                            Text(isRegularWidth ? "先歇会儿 · 回主页" : "回主页")
                                .font(EditorialFonts.scaled(14, weight: .semibold, scale: fontScale))
                                .foregroundStyle(palette.secondaryInk)
                                .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.98, pressedOpacity: 0.78))
                        .accessibilityLabel("先歇会儿，回主页")
                        .accessibilityIdentifier("dailyResultReturnHomeButton")
                    }
                } else {
                    Button {
                        StudioHaptics.impact()
                        onEnterChapterReader()
                    } label: {
                        HStack(spacing: 7) {
                            Text(isRegularWidth ? "意犹未尽？进精读看全文" : "进精读看全文")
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
                    .accessibilityLabel("意犹未尽，进精读看全文")
                    .accessibilityIdentifier("dailyResultEnterReaderButton")

                    Button {
                        StudioHaptics.selection()
                        onReturnHome()
                    } label: {
                        Text(isRegularWidth ? "先歇会儿 · 回今日主页" : "回主页")
                            .font(EditorialFonts.scaled(14.5, weight: .semibold, scale: fontScale))
                            .foregroundStyle(palette.secondaryInk)
                            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.98, pressedOpacity: 0.78))
                    .accessibilityLabel("先歇会儿，回今日主页")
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
