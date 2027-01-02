import Foundation
import SwiftUI

// MARK: - Horizontal Connector Track Line

private struct HorizontalTrackLine: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return path
    }
}

// MARK: - Primary Above-the-Fold Daily Hero Card

/// Single unmistakable focal card on Home that owns the first iPhone viewport:
/// compact visual section progress ring + duration -> prominent Serif lesson title
/// -> 3-Node Visual Track (精读 -> 练习 -> 速查) -> Primary CTA.
struct DailyHomeHeroCardView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    let plan: DailyLessonPlan
    let completedSet: Set<String>
    let completedCount: Int
    let firstUnfinished: DailyLessonStep
    let isRegularWidth: Bool
    let compactLandscape: Bool
    let onLaunchSession: (DailyLessonStep, Int) -> Void

    internal init(
        plan: DailyLessonPlan,
        completedSet: Set<String>,
        completedCount: Int,
        firstUnfinished: DailyLessonStep,
        isRegularWidth: Bool = false,
        compactLandscape: Bool = false,
        onLaunchSession: @escaping (DailyLessonStep, Int) -> Void
    ) {
        self.plan = plan
        self.completedSet = completedSet
        self.completedCount = completedCount
        self.firstUnfinished = firstUnfinished
        self.isRegularWidth = isRegularWidth
        self.compactLandscape = compactLandscape
        self.onLaunchSession = onLaunchSession
    }

    private var practiceNodeSymbol: String {
        switch plan.practiceTask.effectiveKind(preferred: nil) {
        case .reduction:
            return "bolt.fill"
        case .typedHole:
            return "puzzlepiece.extension.fill"
        case .predictOutput:
            return "text.quote"
        case .orderSteps:
            return "list.number"
        }
    }

    var body: some View {
        let clampedCompleted = min(max(completedCount, 0), 3)
        let isAllDone = clampedCompleted >= 3
        let greeting = CompanionVoice.dailyGreeting(
            streakDays: store.currentStudyStreakDays,
            completedSteps: clampedCompleted,
            totalSteps: 3,
            chapterId: plan.targetChapter.id
        )

        VStack(alignment: .leading, spacing: compactLandscape ? 11 : MicroLessonRhythm.blockSpacing) {
            heroTopMetaRow(isAllDone: isAllDone)

            // Tier 1: Prominent Serif Hero Title (unmistakable focal point on Compact)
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
                .accessibilityHint(isRegularWidth ? "" : greeting)

                if isRegularWidth {
                    Text(greeting)
                        .font(MicroLessonTypography.compactBody(scale: fontScale))
                        .lineSpacing(3)
                        .foregroundStyle(palette.secondaryInk)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            // Visual 3-Node Step Track replacing progress bar + text micro-indicators
            threeNodeVisualTrack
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

    private func heroTopMetaRow(isAllDone: Bool) -> some View {
        let currentSection = plan.readingTask.sectionIndex
        let totalSections = max(plan.readingTask.totalSections, 1)
        let ringProgress = min(max(CGFloat(currentSection) / CGFloat(totalSections), 0.08), 1.0)
        let minutes = plan.estimatedTotalMinutes
        let accessibleSummary = "第 \(plan.targetChapter.formattedNumber) 章，第 \(currentSection) 共 \(totalSections) 节，约 \(minutes) 分钟\(isAllDone ? "，今日已通关" : "")"

        return HStack(alignment: .center, spacing: 8) {
            HStack(spacing: 6) {
                sectionProgressRing(progress: ringProgress, isComplete: isAllDone)

                if isRegularWidth {
                    Text("第 \(plan.targetChapter.formattedNumber) 章 · 第 \(currentSection)/\(totalSections) 节")
                        .font(MicroLessonTypography.meta(scale: fontScale).monospacedDigit())
                        .foregroundStyle(palette.mutedInk)
                        .lineLimit(1)
                } else {
                    Text("\(currentSection)/\(totalSections) 节")
                        .font(MicroLessonTypography.metaCode(scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            HStack(spacing: 4) {
                Image(systemName: "clock")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.mutedInk)
                    .accessibilityHidden(true)

                Text(isRegularWidth ? "约 \(minutes) 分钟" : "\(minutes)m")
                    .font(MicroLessonTypography.metaCode(scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibleSummary)
    }

    private func sectionProgressRing(progress: CGFloat, isComplete: Bool) -> some View {
        let tint = isComplete ? palette.jade : palette.accent
        return ZStack {
            Circle()
                .stroke(palette.hairline.opacity(palette.isDark ? 0.9 : 0.78), lineWidth: 2)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(tint, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: 13.5, height: 13.5)
        .accessibilityHidden(true)
    }

    private var threeNodeVisualTrack: some View {
        let step1Done = completedSet.contains(plan.readingTask.taskId)
        let step2Done = completedSet.contains(plan.practiceTask.taskId)
        let step3Done = completedSet.contains(plan.referenceTask.taskId)
        let nodeSize: CGFloat = compactLandscape ? 25 : 29

        let step1State = step1Done ? "已完成" : (firstUnfinished == .reading ? "进行中" : "待开始")
        let step2State = step2Done ? "已完成" : (firstUnfinished == .practice ? "进行中" : "待开始")
        let step3State = step3Done ? "已完成" : (firstUnfinished == .reference ? "进行中" : "待开始")

        return HStack(alignment: .top, spacing: 0) {
            trackNode(
                symbol: "book.fill",
                label: DailyLessonStep.reading.shortTitle,
                isDone: step1Done,
                isCurrent: !step1Done && firstUnfinished == .reading,
                nodeSize: nodeSize
            )

            trackConnector(isCompleted: step1Done, nodeSize: nodeSize)

            trackNode(
                symbol: practiceNodeSymbol,
                label: DailyLessonStep.practice.shortTitle,
                isDone: step2Done,
                isCurrent: !step2Done && firstUnfinished == .practice,
                nodeSize: nodeSize
            )

            trackConnector(isCompleted: step2Done, nodeSize: nodeSize)

            trackNode(
                symbol: "bookmark.fill",
                label: DailyLessonStep.reference.shortTitle,
                isDone: step3Done,
                isCurrent: !step3Done && firstUnfinished == .reference,
                nodeSize: nodeSize
            )
        }
        .padding(.horizontal, 4)
        .animation(
            EditorialMotion.resolve(.spring(response: 0.34, dampingFraction: 0.8), reduceMotion: reduceMotion),
            value: completedSet
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("今日三步：精读\(step1State)，练习\(step2State)，速查\(step3State)")
    }

    private func trackConnector(isCompleted: Bool, nodeSize: CGFloat) -> some View {
        Group {
            if isCompleted {
                HorizontalTrackLine()
                    .stroke(palette.jade, style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
            } else {
                HorizontalTrackLine()
                    .stroke(
                        palette.mutedInk.opacity(palette.isDark ? 0.38 : 0.32),
                        style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [4, 3.5])
                    )
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: nodeSize)
        .padding(.horizontal, 6)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func trackNode(
        symbol: String,
        label: String,
        isDone: Bool,
        isCurrent: Bool,
        nodeSize: CGFloat
    ) -> some View {
        let activeTint = DuolingoTactileIconKind.daily.foregroundAccent(isDark: palette.isDark)
        let activeRing = DuolingoTactileIconKind.daily.faceColor
        let activeFill = DuolingoTactileIconKind.daily.tintFill(isDark: palette.isDark)
        let labelColor: Color = {
            if isDone { return palette.jade }
            if isCurrent { return palette.ink }
            return palette.mutedInk
        }()

        VStack(spacing: compactLandscape ? 4 : 5) {
            ZStack {
                if isDone {
                    Circle()
                        .fill(palette.jade)
                    Image(systemName: "checkmark")
                        .font(.system(size: compactLandscape ? 10.5 : 12, weight: .bold))
                        .foregroundStyle(Color.white)
                } else if isCurrent {
                    Circle()
                        .fill(activeFill)
                        .overlay(
                            Circle()
                                .strokeBorder(activeRing, lineWidth: 2)
                        )
                    Image(systemName: symbol)
                        .font(.system(size: compactLandscape ? 10.5 : 12, weight: .semibold))
                        .foregroundStyle(activeTint)
                } else {
                    Circle()
                        .strokeBorder(
                            palette.mutedInk.opacity(palette.isDark ? 0.42 : 0.34),
                            lineWidth: 1.25
                        )
                    Image(systemName: symbol)
                        .font(.system(size: compactLandscape ? 10 : 11.5, weight: .medium))
                        .foregroundStyle(palette.mutedInk.opacity(0.82))
                }
            }
            .frame(width: nodeSize, height: nodeSize)

            Text(label)
                .font(
                    EditorialFonts.scaled(
                        compactLandscape ? 11 : 11.5,
                        weight: EditorialFonts.weight(
                            for: legibilityWeight,
                            regular: (isDone || isCurrent) ? .semibold : .medium,
                            bold: .bold
                        ),
                        scale: fontScale
                    )
                )
                .foregroundStyle(labelColor)
                .lineLimit(1)
        }
        .frame(minWidth: 42)
    }
}
