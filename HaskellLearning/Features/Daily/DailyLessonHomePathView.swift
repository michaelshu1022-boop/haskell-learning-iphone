import Foundation
import SwiftUI

// MARK: - Daily Lesson Home 3-Step Path, Primary CTA & Studio Quick Links

struct DailyHomePathSectionView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.legibilityWeight) private var legibilityWeight

    let plan: DailyLessonPlan
    let completedSet: Set<String>
    let firstUnfinished: DailyLessonStep
    let compactLandscape: Bool
    let onLaunchSession: (DailyLessonStep, Int) -> Void

    init(
        plan: DailyLessonPlan,
        completedSet: Set<String>,
        firstUnfinished: DailyLessonStep,
        compactLandscape: Bool = false,
        onLaunchSession: @escaping (DailyLessonStep, Int) -> Void
    ) {
        self.plan = plan
        self.completedSet = completedSet
        self.firstUnfinished = firstUnfinished
        self.compactLandscape = compactLandscape
        self.onLaunchSession = onLaunchSession
    }

    var body: some View {
        let step1Done = completedSet.contains(plan.readingTask.taskId)
        let step2Done = completedSet.contains(plan.practiceTask.taskId)
        let step3Done = completedSet.contains(plan.referenceTask.taskId)

        VStack(alignment: .leading, spacing: 8) {
            EditorialSectionHeader(title: "今日三步小闯关")

            VStack(spacing: 8) {
                dailyPathRowCard(
                    stepNumber: 1,
                    eyebrow: "精读切片 · 约 \(plan.readingTask.estimatedMinutes) 分钟",
                    title: plan.readingTask.section.heading,
                    subtitle: "第 \(plan.targetChapter.formattedNumber) 章第 \(plan.readingTask.sectionIndex)/\(plan.readingTask.totalSections) 节 · 含随堂要点检查",
                    iconKind: .reader,
                    isCompleted: step1Done,
                    isCurrentFocus: firstUnfinished == .reading,
                    compactLandscape: compactLandscape,
                    accessibilityId: "dailyTaskCard_reading"
                ) {
                    onLaunchSession(.reading, plan.targetChapter.id)
                }

                dailyPathRowCard(
                    stepNumber: 2,
                    eyebrow: "动手微练习 · 约 \(plan.practiceTask.estimatedMinutes) 分钟",
                    title: plan.practiceTask.primaryTitle,
                    subtitle: plan.practiceTask.primarySubtitle,
                    iconKind: plan.practiceTask.activeIconKind,
                    isCompleted: step2Done,
                    isCurrentFocus: firstUnfinished == .practice,
                    compactLandscape: compactLandscape,
                    accessibilityId: "dailyTaskCard_practice"
                ) {
                    onLaunchSession(.practice, plan.targetChapter.id)
                }

                dailyPathRowCard(
                    stepNumber: 3,
                    eyebrow: "速查对照卡（可选）· 约 \(plan.referenceTask.estimatedMinutes) 分钟",
                    title: plan.referenceTask.primaryTitle,
                    subtitle: plan.referenceTask.primarySubtitle,
                    iconKind: .reference,
                    isCompleted: step3Done,
                    isCurrentFocus: firstUnfinished == .reference,
                    compactLandscape: compactLandscape,
                    accessibilityId: "dailyTaskCard_reference"
                ) {
                    onLaunchSession(.reference, plan.targetChapter.id)
                }
            }
        }
    }

    private func dailyPathRowCard(
        stepNumber: Int,
        eyebrow: String,
        title: String,
        subtitle: String,
        iconKind: DuolingoTactileIconKind,
        isCompleted: Bool,
        isCurrentFocus: Bool,
        compactLandscape: Bool = false,
        accessibilityId: String,
        action: @escaping () -> Void
    ) -> some View {
        let bevel: Color? = {
            if isCompleted {
                return palette.jade.opacity(palette.isDark ? 0.36 : 0.24)
            }
            if isCurrentFocus {
                return iconKind.lipColor.opacity(palette.isDark ? 0.42 : 0.28)
            }
            return nil
        }()

        return Button {
            StudioHaptics.impact()
            action()
        } label: {
            HStack(alignment: .center, spacing: compactLandscape ? 10 : 12) {
                DuolingoTactileIconView(
                    kind: iconKind,
                    isActive: isCompleted || isCurrentFocus,
                    isDark: palette.isDark,
                    size: compactLandscape ? 32 : 34
                )

                VStack(alignment: .leading, spacing: 2.5) {
                    HStack(spacing: 6) {
                        Text("步骤 \(stepNumber)")
                            .font(EditorialFonts.scaledCode(10.5, weight: .bold, scale: fontScale).monospacedDigit())
                            .foregroundStyle(isCompleted ? palette.jade : iconKind.foregroundAccent(isDark: palette.isDark))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(isCompleted ? palette.jadeTint : iconKind.tintFill(isDark: palette.isDark))
                            )

                        Text(eyebrow)
                            .font(EditorialFonts.scaled(11, weight: .medium, scale: fontScale))
                            .foregroundStyle(palette.mutedInk)
                            .lineLimit(1)
                    }

                    EditorialInlineText(
                        title,
                        font: EditorialFonts.scaled(
                            compactLandscape ? 14 : 14.5,
                            weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                            scale: fontScale
                        ),
                        color: palette.ink,
                        codePointSize: 13,
                        lineSpacing: 1.5,
                        lineLimit: 1,
                        showCodeBackground: false
                    )

                    Text(subtitle)
                        .font(EditorialFonts.scaled(12, scale: fontScale))
                        .foregroundStyle(palette.secondaryInk)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if isCompleted {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(palette.jade)
                        .accessibilityHidden(true)
                } else {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(isCurrentFocus ? iconKind.foregroundAccent(isDark: palette.isDark) : palette.mutedInk)
                        .accessibilityHidden(true)
                }
            }
            .padding(compactLandscape ? 10 : 12)
            .frame(minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
            .craftTactileCard(
                palette: palette,
                cornerRadius: StudioRadius.md,
                bevelColor: bevel
            )
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.985, pressedOpacity: 0.94))
        .accessibilityLabel("步骤 \(stepNumber)，\(title)，\(isCompleted ? "已完成" : "待开始")")
        .accessibilityIdentifier(accessibilityId)
    }
}

struct DailyHomePrimaryCTAButton: View {
    @Environment(\.studioFontScale) private var fontScale

    let plan: DailyLessonPlan
    let completedCount: Int
    let firstUnfinished: DailyLessonStep
    let compactLandscape: Bool
    let onLaunchSession: (DailyLessonStep, Int) -> Void

    init(
        plan: DailyLessonPlan,
        completedCount: Int,
        firstUnfinished: DailyLessonStep,
        compactLandscape: Bool = false,
        onLaunchSession: @escaping (DailyLessonStep, Int) -> Void
    ) {
        self.plan = plan
        self.completedCount = completedCount
        self.firstUnfinished = firstUnfinished
        self.compactLandscape = compactLandscape
        self.onLaunchSession = onLaunchSession
    }

    private var dailyPrimaryInk: Color {
        Color(hex: 0x3A2400)
    }

    var body: some View {
        let ctaTitle = CompanionVoice.dailyPrimaryCTA(
            completedSteps: completedCount,
            totalSteps: 3
        )

        Button {
            StudioHaptics.impact()
            onLaunchSession(firstUnfinished, plan.targetChapter.id)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: completedCount >= 3 ? "checkmark.seal.fill" : "play.fill")
                    .font(.subheadline.weight(.bold))
                    .accessibilityHidden(true)
                Text(ctaTitle)
                    .font(
                        EditorialFonts.scaled(
                            compactLandscape ? 14.5 : 15.5,
                            weight: .bold,
                            scale: fontScale
                        )
                    )
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(
            DuolingoTactileButtonStyle(
                kind: .daily,
                foregroundColor: dailyPrimaryInk,
                cornerRadius: compactLandscape ? 12 : 14,
                lipHeight: compactLandscape ? 2.5 : 3.5,
                compact: compactLandscape
            )
        )
        .accessibilityIdentifier("dailyPrimaryCTAButton")
    }
}

struct DailyHomeQuickLinksCardView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    let plan: DailyLessonPlan
    let onOpenChapterInReader: (Int, String?) -> Void
    let onOpenStudioTab: (AppMode) -> Void

    init(
        plan: DailyLessonPlan,
        onOpenChapterInReader: @escaping (Int, String?) -> Void,
        onOpenStudioTab: @escaping (AppMode) -> Void
    ) {
        self.plan = plan
        self.onOpenChapterInReader = onOpenChapterInReader
        self.onOpenStudioTab = onOpenStudioTab
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("想逛远点？去完整工坊")
                .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
                .foregroundStyle(palette.mutedInk)

            HStack(spacing: 8) {
                studioQuickLinkChip(
                    title: "精读本章",
                    iconKind: .reader,
                    accessibilityId: "dailyOpenFullReader"
                ) {
                    onOpenChapterInReader(plan.targetChapter.id, plan.readingTask.section.id)
                }

                studioQuickLinkChip(
                    title: "归约工坊",
                    iconKind: .reduction,
                    accessibilityId: "dailyOpenFullReduction"
                ) {
                    if let scenario = plan.practiceTask.reductionScenario {
                        store.jumpToReduction(scenario.id)
                    }
                    onOpenStudioTab(.reduction)
                }

                studioQuickLinkChip(
                    title: "类型图谱",
                    iconKind: .graph,
                    accessibilityId: "dailyOpenFullTypeclass"
                ) {
                    onOpenStudioTab(.typeclass)
                }
            }
        }
        .padding(.top, 2)
    }

    private func studioQuickLinkChip(
        title: String,
        iconKind: DuolingoTactileIconKind,
        accessibilityId: String,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            StudioHaptics.selection()
            action()
        } label: {
            HStack(spacing: 6) {
                DuolingoTactileIconView(
                    kind: iconKind,
                    isActive: true,
                    isDark: palette.isDark,
                    size: 20
                )
                Text(title)
                    .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
            .padding(.horizontal, 8)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(palette.folio)
                    .overlay(
                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                            .strokeBorder(palette.hairline, lineWidth: 0.75)
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.97, pressedOpacity: 0.88))
        .accessibilityIdentifier(accessibilityId)
    }
}
