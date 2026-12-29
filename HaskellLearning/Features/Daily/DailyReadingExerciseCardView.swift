import Foundation
import SwiftUI

// MARK: - Inline Chapter Exercise Micro-Challenge Card

struct DailyReadingExerciseCard: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let task: DailyReadingTask
    let exercise: ChapterExercise
    let index: Int
    let isMasteryGate: Bool
    let isExercisePassed: Bool
    let gateNudgeActive: Bool
    @Binding var exerciseVerified: Bool
    let onCelebration: (StudioCelebrationKind, String, String?) -> Void

    @State private var showBonusExercise: Bool = false
    @State private var showExerciseHint: Bool = false
    @State private var showExerciseSolution: Bool = false

    init(
        task: DailyReadingTask,
        exercise: ChapterExercise,
        index: Int,
        isMasteryGate: Bool,
        isExercisePassed: Bool,
        gateNudgeActive: Bool,
        exerciseVerified: Binding<Bool>,
        onCelebration: @escaping (StudioCelebrationKind, String, String?) -> Void
    ) {
        self.task = task
        self.exercise = exercise
        self.index = index
        self.isMasteryGate = isMasteryGate
        self.isExercisePassed = isExercisePassed
        self.gateNudgeActive = gateNudgeActive
        self._exerciseVerified = exerciseVerified
        self.onCelebration = onCelebration
    }

    var body: some View {
        let verified = isExercisePassed
        let checkpointId = task.exerciseCheckpointId ?? "exercise-\(task.chapter.id)-\(index)"
        let trimmedHint = exercise.hint.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSolution = exercise.solution.trimmingCharacters(in: .whitespacesAndNewlines)
        let isExpanded = isMasteryGate || showBonusExercise
        let cardBorder: Color? = {
            if isMasteryGate && gateNudgeActive {
                return palette.accent.opacity(palette.isDark ? 0.85 : 0.72)
            }
            if verified {
                return palette.verified.opacity(palette.isDark ? 0.52 : 0.38)
            }
            return nil
        }()

        VStack(alignment: .leading, spacing: MicroLessonRhythm.blockSpacing) {
            if isMasteryGate {
                masteryGateHeader(verified: verified)
            } else {
                bonusExerciseHeader(verified: verified)
            }

            if isExpanded {
                if !isMasteryGate {
                    HairlineDivider()
                }

                EditorialInlineText(
                    exercise.prompt,
                    font: MicroLessonTypography.subheading(scale: fontScale),
                    color: palette.ink,
                    codePointSize: fontScale.scaledCodePoints(14.5),
                    lineSpacing: MicroLessonTypography.compactBodyLineSpacing(for: fontScale),
                    scalesWithEnvironment: false
                )

                if !trimmedHint.isEmpty || !trimmedSolution.isEmpty {
                    disclosuresSection(hint: trimmedHint, solution: trimmedSolution)
                }

                verifyButton(verified: verified, checkpointId: checkpointId)
            }
        }
        .padding(MicroLessonRhythm.surfacePadding)
        .microLessonTintedSurface(
            palette: palette,
            border: cardBorder,
            cornerRadius: StudioRadius.md
        )
        .accessibilityIdentifier("dailyReadingExerciseChallengeCard")
    }

    @ViewBuilder
    private func masteryGateHeader(verified: Bool) -> some View {
        HStack(alignment: .center, spacing: 8) {
            if verified {
                StudioVerificationLottieBadge(size: 22, isPlaying: !reduceMotion)
            } else {
                Image(systemName: "pencil.and.outline")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.accent)
                    .accessibilityHidden(true)
            }

            Text("精练习题微挑战")
                .font(MicroLessonTypography.sectionLabel(scale: fontScale))
                .foregroundStyle(verified ? palette.verified : palette.ink)

            Text("第 \(index + 1)/\(max(task.chapter.exercises.count, 1)) 题")
                .font(MicroLessonTypography.metaCode(scale: fontScale))
                .foregroundStyle(palette.mutedInk)

            Spacer(minLength: 4)

            HStack(spacing: 4) {
                Image(systemName: verified ? "checkmark" : "lock.fill")
                    .font(.caption2.weight(.semibold))
                    .accessibilityHidden(true)
                Text(verified ? "已验证" : "必过检验")
                    .font(MicroLessonTypography.meta(scale: fontScale))
            }
            .foregroundStyle(verified ? palette.verified : palette.mutedInk)
        }
    }

    @ViewBuilder
    private func bonusExerciseHeader(verified: Bool) -> some View {
        Button {
            StudioHaptics.selection()
            EditorialMotion.perform(EditorialMotion.disclosure, reduceMotion: reduceMotion) {
                showBonusExercise.toggle()
            }
        } label: {
            HStack(alignment: .center, spacing: 8) {
                if verified {
                    StudioVerificationLottieBadge(size: 22, isPlaying: !reduceMotion)
                } else {
                    Image(systemName: "pencil.and.outline")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.accent)
                        .accessibilityHidden(true)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("加餐小练（可选 · +1 分钟）")
                        .font(MicroLessonTypography.sectionLabel(scale: fontScale))
                        .foregroundStyle(verified ? palette.verified : palette.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.9)

                    Text("第 \(index + 1)/\(max(task.chapter.exercises.count, 1)) 题 · 不影响今日 5–8 分钟通关")
                        .font(MicroLessonTypography.meta(scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if verified {
                    Text("已验证")
                        .font(MicroLessonTypography.meta(scale: fontScale))
                        .foregroundStyle(palette.verified)
                }

                EditorialDisclosureChevron(
                    isExpanded: showBonusExercise,
                    tint: verified ? palette.verified : palette.accent
                )
            }
            .frame(minHeight: EditorialMetrics.minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(showBonusExercise ? "收起加餐小练" : "展开加餐小练（可选 · +1 分钟）")
        .accessibilityIdentifier("dailyReadingBonusExerciseToggle")
    }

    @ViewBuilder
    private func disclosuresSection(hint: String, solution: String) -> some View {
        VStack(alignment: .leading, spacing: MicroLessonRhythm.compactSpacing) {
            if !hint.isEmpty {
                Button {
                    StudioHaptics.selection()
                    EditorialMotion.perform(EditorialMotion.disclosure, reduceMotion: reduceMotion) {
                        showExerciseHint.toggle()
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "lightbulb")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(palette.accent)
                            .accessibilityHidden(true)
                        Text(showExerciseHint ? "收起提示" : "查看提示")
                            .font(MicroLessonTypography.meta(scale: fontScale))
                            .foregroundStyle(palette.accent)
                        EditorialDisclosureChevron(isExpanded: showExerciseHint, tint: palette.accent)
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if showExerciseHint {
                    EditorialInlineText(
                        hint,
                        font: MicroLessonTypography.compactBody(scale: fontScale),
                        color: palette.secondaryInk,
                        codePointSize: fontScale.scaledCodePoints(13.5),
                        lineSpacing: MicroLessonTypography.compactBodyLineSpacing(for: fontScale),
                        scalesWithEnvironment: false
                    )
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                            .fill(palette.canvas)
                    )
                }
            }

            if !solution.isEmpty {
                Button {
                    StudioHaptics.selection()
                    EditorialMotion.perform(EditorialMotion.disclosure, reduceMotion: reduceMotion) {
                        showExerciseSolution.toggle()
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "doc.text.magnifyingglass")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(palette.secondaryInk)
                            .accessibilityHidden(true)
                        Text(showExerciseSolution ? "收起参考解答" : "核对参考解答")
                            .font(MicroLessonTypography.meta(scale: fontScale))
                            .foregroundStyle(palette.secondaryInk)
                        EditorialDisclosureChevron(isExpanded: showExerciseSolution, tint: palette.secondaryInk)
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: EditorialMetrics.minTapTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if showExerciseSolution {
                    CodePlateView(
                        title: "参考解答",
                        code: solution,
                        showLineNumbers: false,
                        railColor: palette.jade
                    )
                }
            }
        }
    }

    @ViewBuilder
    private func verifyButton(verified: Bool, checkpointId: String) -> some View {
        Button {
            exerciseVerified = true
            store.markCheckpointSolved(checkpointId)
            store.markExerciseCompleted(exercise.id)
            StudioHaptics.success()
            let feedback = CompanionVoice.exerciseSuccess(
                key: exercise.id,
                context: "第 \(task.chapter.formattedNumber) 章微挑战已攻克"
            )
            onCelebration(
                .verification,
                feedback.title,
                feedback.subtitle
            )
            store.showHud(
                icon: "checkmark.circle.fill",
                message: feedback.toast,
                badge: feedback.badge,
                tone: .jade
            )
        } label: {
            HStack(spacing: 6) {
                Image(systemName: verified ? "checkmark.circle.fill" : "checkmark.shield")
                    .font(.caption.weight(.bold))
                    .accessibilityHidden(true)
                Text(verified ? "已拿下这道微挑战" : "我搞定啦！点我打卡")
                    .font(MicroLessonTypography.sectionLabel(scale: fontScale))
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(
            DuolingoTactileButtonStyle(
                kind: verified ? .reduction : .reader,
                foregroundColor: .white,
                cornerRadius: 12,
                lipHeight: 3,
                compact: true
            )
        )
        .accessibilityIdentifier("dailyReadingVerifyExerciseButton")
    }
}
