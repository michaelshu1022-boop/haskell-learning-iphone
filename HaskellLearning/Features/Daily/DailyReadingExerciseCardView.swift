import Foundation
import SwiftUI

// MARK: - Inline Chapter Exercise Micro-Challenge Card

struct DailyReadingExerciseCard: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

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

        VStack(alignment: .leading, spacing: 12) {
            if isMasteryGate {
                HStack(alignment: .center, spacing: 8) {
                    if verified {
                        StudioVerificationLottieBadge(size: 22, isPlaying: !reduceMotion)
                    } else {
                        Image(systemName: "pencil.and.outline")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.accent)
                    }

                    Text("精练习题微挑战")
                        .font(EditorialFonts.scaled(13, weight: .bold, scale: fontScale))
                        .foregroundStyle(verified ? palette.verified : palette.accent)

                    Text("第 \(index + 1)/\(max(task.chapter.exercises.count, 1)) 题")
                        .font(EditorialFonts.scaledCode(11, weight: .medium, scale: fontScale).monospacedDigit())
                        .foregroundStyle(palette.mutedInk)

                    Spacer(minLength: 4)

                    if verified {
                        Text("已验证")
                            .font(EditorialFonts.scaled(10.5, weight: .bold, scale: fontScale))
                            .foregroundStyle(palette.verified)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(palette.verifiedTint)
                            )
                    } else {
                        Text("必过检验")
                            .font(EditorialFonts.scaled(10.5, weight: .bold, scale: fontScale))
                            .foregroundStyle(DuolingoTactileIconKind.reader.foregroundAccent(isDark: palette.isDark))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(DuolingoTactileIconKind.reader.tintFill(isDark: palette.isDark))
                            )
                    }
                }
            } else {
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
                                .font(EditorialFonts.scaled(13, weight: .bold, scale: fontScale))
                                .foregroundStyle(verified ? palette.verified : palette.ink)
                                .lineLimit(1)
                                .minimumScaleFactor(0.9)

                            Text("第 \(index + 1)/\(max(task.chapter.exercises.count, 1)) 题 · 不影响今日 5–8 分钟通关")
                                .font(EditorialFonts.scaled(11.5, scale: fontScale).monospacedDigit())
                                .foregroundStyle(palette.mutedInk)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        if verified {
                            Text("已验证")
                                .font(EditorialFonts.scaled(10.5, weight: .bold, scale: fontScale))
                                .foregroundStyle(palette.verified)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2.5)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(palette.verifiedTint)
                                )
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

            if isExpanded {
                if !isMasteryGate {
                    HairlineDivider()
                }

                EditorialInlineText(
                    exercise.prompt,
                    font: EditorialFonts.scaled(
                        14.5,
                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .medium, bold: .semibold),
                        scale: fontScale
                    ),
                    color: palette.ink,
                    codePointSize: 13,
                    lineSpacing: 3.5
                )

                // Collapsible hint & solution disclosures (Craft calm paper style)
                VStack(alignment: .leading, spacing: 6) {
                    if !trimmedHint.isEmpty {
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
                                Text(showExerciseHint ? "收起提示" : "查看提示")
                                    .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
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
                                trimmedHint,
                                font: EditorialFonts.scaled(13, scale: fontScale),
                                color: palette.secondaryInk,
                                codePointSize: 12.5,
                                lineSpacing: 3
                            )
                            .padding(11)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                    .fill(palette.canvas)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                            .strokeBorder(palette.hairline, lineWidth: 0.75)
                                    )
                            )
                        }
                    }

                    if !trimmedSolution.isEmpty {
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
                                Text(showExerciseSolution ? "收起参考解答" : "核对参考解答")
                                    .font(EditorialFonts.scaled(12.5, weight: .semibold, scale: fontScale))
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
                                code: trimmedSolution,
                                showLineNumbers: false,
                                railColor: palette.jade
                            )
                        }
                    }
                }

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
                            .font(EditorialFonts.scaled(13.5, weight: .bold, scale: fontScale))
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
        .padding(isMasteryGate || showBonusExercise ? 15 : 13)
        .craftTactileCard(
            palette: palette,
            cornerRadius: StudioRadius.md,
            bevelColor: (isMasteryGate && gateNudgeActive)
                ? DuolingoTactileIconKind.reader.faceColor.opacity(0.65)
                : (verified ? palette.verified.opacity(0.32) : nil)
        )
        .accessibilityIdentifier("dailyReadingExerciseChallengeCard")
    }
}
