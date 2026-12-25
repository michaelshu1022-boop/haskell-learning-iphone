import Foundation
import SwiftUI

// MARK: - Inline Quiz / Takeaway Mastery Gate Card

struct DailyReadingTakeawayCheckCard: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    let task: DailyReadingTask
    let isQuizPassed: Bool
    let gateNudgeActive: Bool
    let masteryGateAnchorId: String
    @Binding var selectedOptionIndex: Int?
    @Binding var takeawayConfirmed: Bool
    @Binding var wrongShakeCount: CGFloat
    @Binding var showDockExplanation: Bool
    let onCelebration: (StudioCelebrationKind, String, String?) -> Void

    private static let optionLabels: [String] = ["A", "B", "C", "D", "E", "F"]

    init(
        task: DailyReadingTask,
        isQuizPassed: Bool,
        gateNudgeActive: Bool,
        masteryGateAnchorId: String,
        selectedOptionIndex: Binding<Int?>,
        takeawayConfirmed: Binding<Bool>,
        wrongShakeCount: Binding<CGFloat>,
        showDockExplanation: Binding<Bool>,
        onCelebration: @escaping (StudioCelebrationKind, String, String?) -> Void
    ) {
        self.task = task
        self.isQuizPassed = isQuizPassed
        self.gateNudgeActive = gateNudgeActive
        self.masteryGateAnchorId = masteryGateAnchorId
        self._selectedOptionIndex = selectedOptionIndex
        self._takeawayConfirmed = takeawayConfirmed
        self._wrongShakeCount = wrongShakeCount
        self._showDockExplanation = showDockExplanation
        self.onCelebration = onCelebration
    }

    var body: some View {
        if let quiz = task.takeawayQuiz {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 6) {
                    Image(systemName: isQuizPassed ? "checkmark.seal.fill" : "checkmark.bubble.fill")
                        .font(.subheadline)
                        .foregroundStyle(isQuizPassed ? palette.verified : DuolingoTactileIconKind.reader.foregroundAccent(isDark: palette.isDark))
                    Text("随堂小检验")
                        .font(EditorialFonts.scaled(13, weight: .bold, scale: fontScale))
                        .foregroundStyle(isQuizPassed ? palette.verified : DuolingoTactileIconKind.reader.foregroundAccent(isDark: palette.isDark))

                    Spacer(minLength: 4)

                    Text(isQuizPassed ? "已解锁下一步" : "必过检查点")
                        .font(EditorialFonts.scaled(10.5, weight: .bold, scale: fontScale))
                        .foregroundStyle(isQuizPassed ? palette.verified : DuolingoTactileIconKind.reader.foregroundAccent(isDark: palette.isDark))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(isQuizPassed ? palette.verifiedTint : DuolingoTactileIconKind.reader.tintFill(isDark: palette.isDark))
                        )
                }

                EditorialInlineText(
                    quiz.question,
                    font: EditorialFonts.scaled(
                        15,
                        weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                        scale: fontScale
                    ),
                    color: palette.ink,
                    codePointSize: 13.5,
                    lineSpacing: 3
                )

                VStack(spacing: 8) {
                    ForEach(Array(quiz.options.enumerated()), id: \.offset) { idx, optionText in
                        let isChosen = selectedOptionIndex == idx
                        let isCorrect = idx == quiz.correctIndex
                        let borderColor: Color = {
                            guard isChosen else { return palette.hairline }
                            return isCorrect ? palette.verified : palette.vermilion
                        }()
                        let fillColor: Color = {
                            guard isChosen else { return palette.canvas }
                            return isCorrect ? palette.verifiedTint : palette.vermilionTint
                        }()

                        Button {
                            EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                                selectedOptionIndex = idx
                                showDockExplanation = false
                            }
                            store.recordQuizAnswer(idx, for: quiz.id, isCorrect: isCorrect)
                            if isCorrect {
                                store.markCheckpointSolved(quiz.id)
                                StudioHaptics.success()
                                let feedback = CompanionVoice.quizSuccess(
                                    key: quiz.id,
                                    context: "第 \(task.chapter.formattedNumber) 章随堂检验已拿下"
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
                            } else {
                                StudioHaptics.softError()
                                if !reduceMotion {
                                    withAnimation(EditorialMotion.gentleShake) {
                                        wrongShakeCount += 1
                                    }
                                }
                            }
                        } label: {
                            HStack(alignment: .top, spacing: 10) {
                                Text(idx < Self.optionLabels.count ? Self.optionLabels[idx] : "\(idx + 1)")
                                    .font(EditorialFonts.scaledCode(12, weight: .bold, scale: fontScale))
                                    .foregroundStyle(isChosen ? (isCorrect ? palette.verified : palette.vermilion) : palette.secondaryInk)
                                    .frame(width: 24, height: 24)
                                    .background(
                                        Circle()
                                            .fill(palette.folio)
                                            .overlay(Circle().strokeBorder(borderColor, lineWidth: 1))
                                    )

                                EditorialInlineText(
                                    optionText,
                                    font: EditorialFonts.scaled(14, scale: fontScale),
                                    color: palette.ink,
                                    codePointSize: 13,
                                    lineSpacing: 2.5
                                )
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .frame(minHeight: EditorialMetrics.minTapTarget)
                            .background(
                                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                    .fill(fillColor)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                            .strokeBorder(borderColor, lineWidth: isChosen ? 1.3 : 0.75)
                                    )
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .modifier(EditorialShakeEffect(animatableData: wrongShakeCount))
            }
            .padding(15)
            .craftTactileCard(
                palette: palette,
                cornerRadius: StudioRadius.md,
                bevelColor: gateNudgeActive
                    ? DuolingoTactileIconKind.reader.faceColor.opacity(0.65)
                    : (isQuizPassed ? palette.verified.opacity(0.32) : nil)
            )
            .id(masteryGateAnchorId)
        } else if task.exercise == nil && !task.takeawayNotes.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("本节核心要点")
                    .font(EditorialFonts.scaled(13, weight: .bold, scale: fontScale))
                    .foregroundStyle(DuolingoTactileIconKind.reader.foregroundAccent(isDark: palette.isDark))

                ForEach(task.takeawayNotes, id: \.self) { note in
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "sparkle")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(palette.accent)
                            .padding(.top, 4)
                        EditorialInlineText(
                            note,
                            font: EditorialFonts.scaled(14, scale: fontScale),
                            color: palette.ink,
                            codePointSize: 13,
                            lineSpacing: 3
                        )
                    }
                }

                Button {
                    StudioHaptics.success()
                    takeawayConfirmed = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: takeawayConfirmed ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(takeawayConfirmed ? palette.verified : palette.secondaryInk)
                        Text(takeawayConfirmed ? "已确认掌握本节要点" : "我已理解上述要点")
                            .font(EditorialFonts.scaled(13.5, weight: .semibold, scale: fontScale))
                            .foregroundStyle(takeawayConfirmed ? palette.verified : palette.ink)
                    }
                    .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(15)
            .craftTactileCard(
                palette: palette,
                cornerRadius: StudioRadius.md,
                bevelColor: gateNudgeActive ? DuolingoTactileIconKind.reader.faceColor.opacity(0.65) : nil
            )
            .id(masteryGateAnchorId)
        }
    }
}
