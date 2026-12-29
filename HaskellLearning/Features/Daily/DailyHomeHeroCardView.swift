import Foundation
import SwiftUI

// MARK: - Primary Above-the-Fold Daily Hero Card

/// Single unmistakable focal card on Home that owns the first iPhone viewport:
/// Tier-4 quiet meta -> Tier-1 serif lesson title -> Tier-3 companion greeting
/// -> single horizontal progress bar + subtle 3-step micro-indicator -> Primary CTA.
struct DailyHomeHeroCardView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight

    let plan: DailyLessonPlan
    let completedSet: Set<String>
    let completedCount: Int
    let firstUnfinished: DailyLessonStep
    let compactLandscape: Bool
    let onLaunchSession: (DailyLessonStep, Int) -> Void

    init(
        plan: DailyLessonPlan,
        completedSet: Set<String>,
        completedCount: Int,
        firstUnfinished: DailyLessonStep,
        compactLandscape: Bool = false,
        onLaunchSession: @escaping (DailyLessonStep, Int) -> Void
    ) {
        self.plan = plan
        self.completedSet = completedSet
        self.completedCount = completedCount
        self.firstUnfinished = firstUnfinished
        self.compactLandscape = compactLandscape
        self.onLaunchSession = onLaunchSession
    }

    var body: some View {
        let clampedCompleted = min(max(completedCount, 0), 3)
        let fraction = CGFloat(clampedCompleted) / 3.0
        let isAllDone = clampedCompleted >= 3
        let greeting = CompanionVoice.dailyGreeting(
            streakDays: store.currentStudyStreakDays,
            completedSteps: clampedCompleted,
            totalSteps: 3,
            chapterId: plan.targetChapter.id
        )
        let metaLine = "第 \(plan.targetChapter.formattedNumber) 章 · 第 \(plan.readingTask.sectionIndex)/\(plan.readingTask.totalSections) 节 · 约 \(plan.estimatedTotalMinutes) 分钟"

        VStack(alignment: .leading, spacing: compactLandscape ? 10 : MicroLessonRhythm.blockSpacing) {
            // Tier 4: Quiet muted context line (no capsule badge wall)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(metaLine)
                    .font(MicroLessonTypography.meta(scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.mutedInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.86)

                if isAllDone {
                    Text("· 已通关")
                        .font(MicroLessonTypography.meta(scale: fontScale))
                        .foregroundStyle(palette.jade)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)
            }

            // Tier 1: Prominent Serif Hero Title + Tier 3: Calm 1-line companion greeting
            VStack(alignment: .leading, spacing: compactLandscape ? 5 : MicroLessonRhythm.compactSpacing) {
                EditorialInlineText(
                    plan.readingTask.section.heading,
                    font: compactLandscape
                        ? MicroLessonTypography.title(scale: fontScale, serif: true)
                        : MicroLessonTypography.heroTitle(scale: fontScale, serif: true),
                    color: palette.ink,
                    codePointSize: fontScale.scaledCodePoints(compactLandscape ? 18 : 20.5),
                    lineSpacing: MicroLessonTypography.titleLineSpacing(for: fontScale),
                    lineLimit: compactLandscape ? 2 : 3,
                    showCodeBackground: false,
                    scalesWithEnvironment: false
                )
                .fixedSize(horizontal: false, vertical: true)

                Text(greeting)
                    .font(MicroLessonTypography.compactBody(scale: fontScale))
                    .lineSpacing(compactLandscape ? 2 : 3)
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(compactLandscape ? 1 : 2)
                    .fixedSize(horizontal: false, vertical: !compactLandscape)
            }

            // Progress cluster: ONE sleek horizontal bar + subtle inline 3-step micro-indicator
            VStack(alignment: .leading, spacing: 9) {
                DailyProgressPillBar(
                    progress: fraction,
                    isComplete: isAllDone
                )

                stepMicroIndicatorRow
            }
            .padding(.top, compactLandscape ? 0 : 2)

            // ONE unmistakable full-width Primary CTA directly inside the Hero Card
            DailyHomePrimaryCTAButton(
                plan: plan,
                completedCount: clampedCompleted,
                firstUnfinished: firstUnfinished,
                compactLandscape: compactLandscape,
                onLaunchSession: onLaunchSession
            )
            .padding(.top, compactLandscape ? 2 : 4)
        }
        .padding(compactLandscape ? 14 : 18)
        .craftTactileCard(
            palette: palette,
            cornerRadius: StudioRadius.lg,
            bevelColor: DuolingoTactileIconKind.daily.lipColor.opacity(palette.isDark ? 0.32 : 0.20)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dailyProgressCard")
    }

    private var stepMicroIndicatorRow: some View {
        let step1Done = completedSet.contains(plan.readingTask.taskId)
        let step2Done = completedSet.contains(plan.practiceTask.taskId)
        let step3Done = completedSet.contains(plan.referenceTask.taskId)

        return HStack(spacing: 6) {
            stepMicroItem(
                number: 1,
                label: DailyLessonStep.reading.shortTitle,
                isDone: step1Done,
                isCurrent: !step1Done && firstUnfinished == .reading
            )

            stepDotSeparator

            stepMicroItem(
                number: 2,
                label: DailyLessonStep.practice.shortTitle,
                isDone: step2Done,
                isCurrent: !step2Done && firstUnfinished == .practice
            )

            stepDotSeparator

            stepMicroItem(
                number: 3,
                label: DailyLessonStep.reference.shortTitle,
                isDone: step3Done,
                isCurrent: !step3Done && firstUnfinished == .reference
            )

            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "今日三步：1 精读\(step1Done ? "已完成" : "待开始")，2 练习\(step2Done ? "已完成" : "待开始")，3 速查\(step3Done ? "已完成" : "待开始")"
        )
    }

    private var stepDotSeparator: some View {
        Text("·")
            .font(MicroLessonTypography.meta(scale: fontScale))
            .foregroundStyle(palette.mutedInk.opacity(0.65))
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private func stepMicroItem(
        number: Int,
        label: String,
        isDone: Bool,
        isCurrent: Bool
    ) -> some View {
        let textColor: Color = {
            if isDone { return palette.jade }
            if isCurrent { return palette.ink }
            return palette.mutedInk
        }()

        HStack(spacing: 4) {
            if isDone {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(palette.jade)
                    .accessibilityHidden(true)
            } else if isCurrent {
                Circle()
                    .fill(DuolingoTactileIconKind.daily.faceColor)
                    .frame(width: 6.5, height: 6.5)
                    .accessibilityHidden(true)
            } else {
                Circle()
                    .strokeBorder(palette.mutedInk.opacity(0.45), lineWidth: 1)
                    .frame(width: 6.5, height: 6.5)
                    .accessibilityHidden(true)
            }

            Text("\(number) \(label)")
                .font(
                    EditorialFonts.scaled(
                        12,
                        weight: EditorialFonts.weight(
                            for: legibilityWeight,
                            regular: (isDone || isCurrent) ? .semibold : .medium,
                            bold: .bold
                        ),
                        scale: fontScale
                    )
                    .monospacedDigit()
                )
                .foregroundStyle(textColor)
                .lineLimit(1)
                .minimumScaleFactor(0.88)
        }
    }
}
