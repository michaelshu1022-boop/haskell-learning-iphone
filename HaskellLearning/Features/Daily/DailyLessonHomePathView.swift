import Foundation
import SwiftUI

// MARK: - Daily Lesson Home 3-Step Path (Progressive Disclosure), Primary CTA & Studio Quick Links

/// Collapsible 3-step breakdown below the fold:
/// collapsed by default on Compact iPhone behind `"今日三步"` + visual 3-dot state indicator,
/// expanded by default on iPad Regular. Reveals a clean flat grouped list (no nested bevels).
struct DailyHomePathSectionView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    let plan: DailyLessonPlan
    let completedSet: Set<String>
    let firstUnfinished: DailyLessonStep
    let isRegularWidth: Bool
    let compactLandscape: Bool
    let onLaunchSession: (DailyLessonStep, Int) -> Void

    @State private var isExpanded: Bool

    internal init(
        plan: DailyLessonPlan,
        completedSet: Set<String>,
        firstUnfinished: DailyLessonStep,
        isRegularWidth: Bool,
        compactLandscape: Bool = false,
        onLaunchSession: @escaping (DailyLessonStep, Int) -> Void
    ) {
        self.plan = plan
        self.completedSet = completedSet
        self.firstUnfinished = firstUnfinished
        self.isRegularWidth = isRegularWidth
        self.compactLandscape = compactLandscape
        self.onLaunchSession = onLaunchSession
        self._isExpanded = State(initialValue: isRegularWidth)
    }

    var body: some View {
        let step1Done = completedSet.contains(plan.readingTask.taskId)
        let step2Done = completedSet.contains(plan.practiceTask.taskId)
        let step3Done = completedSet.contains(plan.referenceTask.taskId)
        let completedCount = (step1Done ? 1 : 0) + (step2Done ? 1 : 0) + (step3Done ? 1 : 0)
        let accessibleSummary = "今日三步安排 · \(completedCount)/3 已完成"
        let headerWeight = EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold)

        VStack(alignment: .leading, spacing: 0) {
            Button {
                StudioHaptics.selection()
                let anim = EditorialMotion.resolve(.easeInOut(duration: 0.22), reduceMotion: reduceMotion)
                withAnimation(anim) { isExpanded.toggle() }
            } label: {
                HStack(alignment: .center, spacing: 10) {
                    Text(isRegularWidth ? accessibleSummary : "今日三步")
                        .font(EditorialFonts.scaled(13.5, weight: headerWeight, scale: fontScale).monospacedDigit())
                        .foregroundStyle(palette.ink)
                        .lineLimit(1)

                    if !isRegularWidth {
                        compactThreeStepDots(step1Done: step1Done, step2Done: step2Done, step3Done: step3Done)
                    }

                    Spacer(minLength: 4)

                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(palette.mutedInk)
                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, compactLandscape ? 12 : 14)
                .padding(.vertical, 11)
                .frame(minHeight: EditorialMetrics.minTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(accessibleSummary)
            .accessibilityHint(isExpanded ? "轻点收起今日三步详情" : "轻点展开今日三步详情")
            .accessibilityIdentifier("dailyPathDisclosureButton")

            if isExpanded {
                HairlineDivider().padding(.horizontal, compactLandscape ? 12 : 14)

                VStack(spacing: 0) {
                    dailyPathFlatRow(
                        stepNumber: 1,
                        eyebrow: "精读切片 · 约 \(plan.readingTask.estimatedMinutes) 分钟",
                        title: plan.readingTask.section.heading,
                        subtitle: "第 \(plan.targetChapter.formattedNumber) 章第 \(plan.readingTask.sectionIndex)/\(plan.readingTask.totalSections) 节 · 含随堂要点检查",
                        compactMeta: "精读 · \(plan.readingTask.estimatedMinutes)m",
                        iconKind: .reader,
                        isCompleted: step1Done,
                        isCurrentFocus: firstUnfinished == .reading,
                        accessibilityId: "dailyTaskCard_reading"
                    ) { onLaunchSession(.reading, plan.targetChapter.id) }

                    HairlineDivider().padding(.leading, 48).padding(.trailing, 14)

                    dailyPathFlatRow(
                        stepNumber: 2,
                        eyebrow: "动手微练习 · 约 \(plan.practiceTask.estimatedMinutes) 分钟",
                        title: plan.practiceTask.primaryTitle,
                        subtitle: plan.practiceTask.primarySubtitle,
                        compactMeta: "\(plan.practiceTask.effectiveKind(preferred: nil).title) · \(plan.practiceTask.estimatedMinutes)m",
                        iconKind: plan.practiceTask.activeIconKind,
                        isCompleted: step2Done,
                        isCurrentFocus: firstUnfinished == .practice,
                        accessibilityId: "dailyTaskCard_practice"
                    ) { onLaunchSession(.practice, plan.targetChapter.id) }

                    HairlineDivider().padding(.leading, 48).padding(.trailing, 14)

                    dailyPathFlatRow(
                        stepNumber: 3,
                        eyebrow: "速查对照卡（可选）· 约 \(plan.referenceTask.estimatedMinutes) 分钟",
                        title: plan.referenceTask.primaryTitle,
                        subtitle: plan.referenceTask.primarySubtitle,
                        compactMeta: "\(plan.referenceTask.defaultKind.title) · \(plan.referenceTask.estimatedMinutes)m",
                        iconKind: .reference,
                        isCompleted: step3Done,
                        isCurrentFocus: firstUnfinished == .reference,
                        accessibilityId: "dailyTaskCard_reference"
                    ) { onLaunchSession(.reference, plan.targetChapter.id) }
                }
            }
        }
        .microLessonTintedSurface(palette: palette, cornerRadius: StudioRadius.md)
    }

    private func compactThreeStepDots(step1Done: Bool, step2Done: Bool, step3Done: Bool) -> some View {
        let states: [(done: Bool, current: Bool)] = [
            (step1Done, !step1Done && firstUnfinished == .reading),
            (step2Done, !step2Done && firstUnfinished == .practice),
            (step3Done, !step3Done && firstUnfinished == .reference)
        ]
        return HStack(spacing: 4.5) {
            ForEach(0..<3, id: \.self) { idx in
                let item = states[idx]
                let fill: Color = item.done
                    ? palette.jade
                    : (item.current ? DuolingoTactileIconKind.daily.tintFill(isDark: palette.isDark) : Color.clear)
                let stroke: Color = item.done
                    ? palette.jade
                    : (item.current ? DuolingoTactileIconKind.daily.faceColor : palette.mutedInk.opacity(0.42))
                Circle()
                    .fill(fill)
                    .overlay(Circle().strokeBorder(stroke, lineWidth: item.current ? 1.5 : 1.1))
                    .frame(width: item.current ? 7.5 : 7, height: item.current ? 7.5 : 7)
            }
        }
        .accessibilityHidden(true)
    }

    private func dailyPathFlatRow(
        stepNumber: Int,
        eyebrow: String,
        title: String,
        subtitle: String,
        compactMeta: String,
        iconKind: DuolingoTactileIconKind,
        isCompleted: Bool,
        isCurrentFocus: Bool,
        accessibilityId: String,
        action: @escaping () -> Void
    ) -> some View {
        let titleWeight = EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold)

        return Button {
            StudioHaptics.impact()
            action()
        } label: {
            HStack(alignment: .center, spacing: 11) {
                stepLeadingMarker(
                    stepNumber: stepNumber,
                    iconKind: iconKind,
                    isCompleted: isCompleted,
                    isCurrentFocus: isCurrentFocus
                )

                VStack(alignment: .leading, spacing: 2) {
                    if isRegularWidth {
                        Text(eyebrow)
                            .font(MicroLessonTypography.meta(scale: fontScale).monospacedDigit())
                            .foregroundStyle(palette.mutedInk)
                            .lineLimit(1)
                    }

                    EditorialInlineText(
                        title,
                        font: EditorialFonts.scaled(14, weight: titleWeight, scale: fontScale),
                        color: palette.ink,
                        codePointSize: fontScale.scaledCodePoints(12.5),
                        lineSpacing: 1.5,
                        lineLimit: 1,
                        showCodeBackground: false,
                        scalesWithEnvironment: false
                    )

                    Text(isRegularWidth ? subtitle : compactMeta)
                        .font(MicroLessonTypography.meta(scale: fontScale).monospacedDigit())
                        .foregroundStyle(palette.secondaryInk)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if isRegularWidth && isCompleted {
                    Text("已完成")
                        .font(MicroLessonTypography.meta(scale: fontScale))
                        .foregroundStyle(palette.jade)
                        .lineLimit(1)
                } else {
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(isCurrentFocus ? palette.accent : palette.mutedInk)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, compactLandscape ? 12 : 14)
            .padding(.vertical, compactLandscape ? 9 : 11)
            .frame(minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.99, pressedOpacity: 0.90))
        .accessibilityLabel("步骤 \(stepNumber)，\(title)，\(compactMeta)，\(isCompleted ? "已完成" : "待开始")")
        .accessibilityIdentifier(accessibilityId)
    }

    @ViewBuilder
    private func stepLeadingMarker(
        stepNumber: Int,
        iconKind: DuolingoTactileIconKind,
        isCompleted: Bool,
        isCurrentFocus: Bool
    ) -> some View {
        if isCompleted {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(palette.jade)
                .frame(width: 24, height: 24)
                .accessibilityHidden(true)
        } else {
            let accent = isCurrentFocus ? iconKind.foregroundAccent(isDark: palette.isDark) : palette.secondaryInk
            let fill = isCurrentFocus ? iconKind.tintFill(isDark: palette.isDark) : palette.folio
            let stroke = isCurrentFocus ? accent.opacity(0.40) : palette.hairline

            Text("\(stepNumber)")
                .font(MicroLessonTypography.metaCode(scale: fontScale))
                .foregroundStyle(accent)
                .frame(width: 24, height: 24)
                .background(
                    Circle()
                        .fill(fill)
                        .overlay(Circle().strokeBorder(stroke, lineWidth: 1))
                )
                .accessibilityHidden(true)
        }
    }
}

// MARK: - Primary Hero Tactile CTA Button

struct DailyHomePrimaryCTAButton: View {
    @Environment(\.studioFontScale) private var fontScale

    let plan: DailyLessonPlan
    let completedCount: Int
    let firstUnfinished: DailyLessonStep
    let compactLandscape: Bool
    let onLaunchSession: (DailyLessonStep, Int) -> Void

    internal init(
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

    private var dailyPrimaryInk: Color { Color(hex: 0x3A2400) }

    var body: some View {
        let ctaTitle = CompanionVoice.dailyPrimaryCTA(completedSteps: completedCount, totalSteps: 3)

        Button {
            StudioHaptics.impact()
            onLaunchSession(firstUnfinished, plan.targetChapter.id)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: completedCount >= 3 ? "checkmark.seal.fill" : "play.fill")
                    .font(.subheadline.weight(.bold))
                    .accessibilityHidden(true)
                Text(ctaTitle)
                    .font(EditorialFonts.scaled(compactLandscape ? 14.5 : 15.5, weight: .bold, scale: fontScale))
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

// MARK: - Quiet Below-the-Fold Studio Shortcuts

struct DailyHomeQuickLinksCardView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    let plan: DailyLessonPlan
    let isRegularWidth: Bool
    let onOpenChapterInReader: (Int, String?) -> Void
    let onOpenStudioTab: (AppMode) -> Void

    internal init(
        plan: DailyLessonPlan,
        isRegularWidth: Bool = false,
        onOpenChapterInReader: @escaping (Int, String?) -> Void,
        onOpenStudioTab: @escaping (AppMode) -> Void
    ) {
        self.plan = plan
        self.isRegularWidth = isRegularWidth
        self.onOpenChapterInReader = onOpenChapterInReader
        self.onOpenStudioTab = onOpenStudioTab
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MicroLessonRhythm.compactSpacing) {
            if isRegularWidth {
                Text("直达完整工坊")
                    .font(MicroLessonTypography.meta(scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
                    .padding(.horizontal, 2)
            }

            HStack(spacing: 8) {
                studioQuickLinkChip(title: "精读本章", iconKind: .reader, accessibilityId: "dailyOpenFullReader") {
                    onOpenChapterInReader(plan.targetChapter.id, plan.readingTask.section.id)
                }

                studioQuickLinkChip(title: "归约工坊", iconKind: .reduction, accessibilityId: "dailyOpenFullReduction") {
                    if let scenario = plan.practiceTask.reductionScenario {
                        store.jumpToReduction(scenario.id)
                    }
                    onOpenStudioTab(.reduction)
                }

                studioQuickLinkChip(title: "类型图谱", iconKind: .graph, accessibilityId: "dailyOpenFullTypeclass") {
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
            HStack(spacing: 5.5) {
                DuolingoTactileIconView(kind: iconKind, isActive: true, isDark: palette.isDark, size: 18)
                Text(title)
                    .font(MicroLessonTypography.meta(scale: fontScale))
                    .foregroundStyle(palette.secondaryInk)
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
                            .strokeBorder(palette.hairline.opacity(palette.isDark ? 0.85 : 0.72), lineWidth: 0.75)
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.97, pressedOpacity: 0.88))
        .accessibilityIdentifier(accessibilityId)
    }
}
