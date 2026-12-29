import Foundation
import SwiftUI

// MARK: - Inline Quiz / Takeaway Mastery Gate Card

struct DailyReadingTakeawayCheckCard: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
            quizCard(for: quiz)
        } else if task.exercise == nil && !task.takeawayNotes.isEmpty {
            takeawayNotesCard
        }
    }

    @ViewBuilder
    private func quizCard(for quiz: QuizQuestion) -> some View {
        let cardBorder: Color? = {
            if gateNudgeActive {
                return palette.accent.opacity(palette.isDark ? 0.85 : 0.72)
            }
            if isQuizPassed {
                return palette.verified.opacity(palette.isDark ? 0.52 : 0.38)
            }
            return nil
        }()

        VStack(alignment: .leading, spacing: MicroLessonRhythm.blockSpacing) {
            HStack(spacing: 6) {
                Image(systemName: isQuizPassed ? "checkmark.seal.fill" : "checkmark.bubble.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(isQuizPassed ? palette.verified : palette.accent)
                    .accessibilityHidden(true)

                Text("随堂小检验")
                    .font(MicroLessonTypography.sectionLabel(scale: fontScale))
                    .foregroundStyle(isQuizPassed ? palette.verified : palette.ink)

                Spacer(minLength: 4)

                HStack(spacing: 4) {
                    Image(systemName: isQuizPassed ? "checkmark" : "lock.fill")
                        .font(.caption2.weight(.semibold))
                        .accessibilityHidden(true)
                    Text(isQuizPassed ? "已解锁下一步" : "必过检查点")
                        .font(MicroLessonTypography.meta(scale: fontScale))
                }
                .foregroundStyle(isQuizPassed ? palette.verified : palette.mutedInk)
            }

            EditorialInlineText(
                quiz.question,
                font: MicroLessonTypography.subheading(scale: fontScale),
                color: palette.ink,
                codePointSize: fontScale.scaledCodePoints(14.5),
                lineSpacing: MicroLessonTypography.compactBodyLineSpacing(for: fontScale),
                scalesWithEnvironment: false
            )

            VStack(spacing: MicroLessonRhythm.compactSpacing) {
                ForEach(Array(quiz.options.enumerated()), id: \.offset) { idx, optionText in
                    quizOptionRow(quiz: quiz, idx: idx, optionText: optionText)
                }
            }
            .modifier(EditorialShakeEffect(animatableData: wrongShakeCount))
        }
        .padding(MicroLessonRhythm.surfacePadding)
        .microLessonTintedSurface(
            palette: palette,
            border: cardBorder,
            cornerRadius: StudioRadius.md
        )
        .id(masteryGateAnchorId)
    }

    @ViewBuilder
    private func quizOptionRow(quiz: QuizQuestion, idx: Int, optionText: String) -> some View {
        let isChosen = selectedOptionIndex == idx
        let isCorrect = idx == quiz.correctIndex
        let fillColor: Color = {
            guard isChosen else { return palette.canvas }
            return isCorrect ? palette.verifiedTint : palette.faultTint
        }()
        let borderColor: Color = {
            guard isChosen else { return palette.hairline.opacity(palette.isDark ? 0.92 : 0.78) }
            return isCorrect ? palette.verified : palette.vermilion
        }()
        let badgeFill: Color = {
            guard isChosen else { return palette.folio }
            return isCorrect ? palette.verified : palette.vermilion
        }()
        let badgeInk: Color = isChosen ? .white : palette.secondaryInk

        Button {
            handleOptionSelection(quiz: quiz, idx: idx, isCorrect: isCorrect)
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Text(idx < Self.optionLabels.count ? Self.optionLabels[idx] : "\(idx + 1)")
                    .font(MicroLessonTypography.metaCode(scale: fontScale))
                    .foregroundStyle(badgeInk)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(badgeFill))

                EditorialInlineText(
                    optionText,
                    font: MicroLessonTypography.compactBody(scale: fontScale),
                    color: palette.ink,
                    codePointSize: fontScale.scaledCodePoints(13.5),
                    lineSpacing: MicroLessonTypography.compactBodyLineSpacing(for: fontScale),
                    scalesWithEnvironment: false
                )
                .frame(maxWidth: .infinity, alignment: .leading)

                if isChosen {
                    Image(systemName: isCorrect ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(isCorrect ? palette.verified : palette.vermilion)
                        .padding(.top, 2)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
            .frame(minHeight: EditorialMetrics.minTapTarget)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(fillColor)
                    .overlay(
                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                            .strokeBorder(borderColor, lineWidth: isChosen ? 1.4 : 0.85)
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func handleOptionSelection(quiz: QuizQuestion, idx: Int, isCorrect: Bool) {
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
    }

    private var takeawayNotesCard: some View {
        let cardBorder: Color? = {
            if gateNudgeActive {
                return palette.accent.opacity(palette.isDark ? 0.85 : 0.72)
            }
            if takeawayConfirmed {
                return palette.verified.opacity(palette.isDark ? 0.52 : 0.38)
            }
            return nil
        }()

        return VStack(alignment: .leading, spacing: MicroLessonRhythm.blockSpacing) {
            HStack(spacing: 6) {
                Text("本节核心要点")
                    .font(MicroLessonTypography.sectionLabel(scale: fontScale))
                    .foregroundStyle(palette.ink)

                Spacer(minLength: 4)

                Text(takeawayConfirmed ? "已确认" : "确认要点后继续")
                    .font(MicroLessonTypography.meta(scale: fontScale))
                    .foregroundStyle(takeawayConfirmed ? palette.verified : palette.mutedInk)
            }

            VStack(alignment: .leading, spacing: MicroLessonRhythm.compactSpacing) {
                ForEach(task.takeawayNotes, id: \.self) { note in
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "sparkle")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(palette.accent)
                            .padding(.top, 5)
                            .accessibilityHidden(true)

                        EditorialInlineText(
                            note,
                            font: MicroLessonTypography.compactBody(scale: fontScale),
                            color: palette.ink,
                            codePointSize: fontScale.scaledCodePoints(13.5),
                            lineSpacing: MicroLessonTypography.compactBodyLineSpacing(for: fontScale),
                            scalesWithEnvironment: false
                        )
                    }
                }
            }

            Button {
                StudioHaptics.success()
                takeawayConfirmed = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: takeawayConfirmed ? "checkmark.circle.fill" : "circle")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(takeawayConfirmed ? palette.verified : palette.secondaryInk)
                    Text(takeawayConfirmed ? "已确认掌握本节要点" : "我已理解上述要点")
                        .font(MicroLessonTypography.sectionLabel(scale: fontScale))
                        .foregroundStyle(takeawayConfirmed ? palette.verified : palette.ink)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(minHeight: EditorialMetrics.minTapTarget)
                .background(
                    RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                        .fill(takeawayConfirmed ? palette.verifiedTint : palette.canvas)
                        .overlay(
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .strokeBorder(
                                    takeawayConfirmed ? palette.verified : palette.hairline,
                                    lineWidth: takeawayConfirmed ? 1.4 : 0.85
                                )
                        )
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(MicroLessonRhythm.surfacePadding)
        .microLessonTintedSurface(
            palette: palette,
            border: cardBorder,
            cornerRadius: StudioRadius.md
        )
        .id(masteryGateAnchorId)
    }
}
