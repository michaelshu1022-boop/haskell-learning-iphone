import Foundation
import SwiftUI

// MARK: - Step 1: 4-Stage Micro-Reading Slice (Concept -> Code -> Takeaway -> Practice)

struct DailyReadingStepView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    let task: DailyReadingTask
    let onOpenInReader: () -> Void
    let onCelebration: (StudioCelebrationKind, String, String?) -> Void
    let onComplete: () -> Void

    @State private var showExtraParagraphs: Bool = false
    @State private var selectedOptionIndex: Int? = nil
    @State private var exerciseVerified: Bool = false
    @State private var takeawayConfirmed: Bool = false
    @State private var wrongShakeCount: CGFloat = 0
    @State private var gateNudgeActive: Bool = false
    @State private var showDockExplanation: Bool = false

    private static let masteryGateAnchorId: String = "dailyReadingMasteryGateAnchor"

    init(
        task: DailyReadingTask,
        onOpenInReader: @escaping () -> Void,
        onCelebration: @escaping (StudioCelebrationKind, String, String?) -> Void,
        onComplete: @escaping () -> Void
    ) {
        self.task = task
        self.onOpenInReader = onOpenInReader
        self.onCelebration = onCelebration
        self.onComplete = onComplete
    }

    private var isRegularWidth: Bool { horizontalSizeClass == .regular }

    private var isQuizPassed: Bool {
        guard let quiz = task.takeawayQuiz else { return false }
        return selectedOptionIndex == quiz.correctIndex || store.isCheckpointSolved(quiz.id)
    }

    private var isExercisePassed: Bool {
        guard let exercise = task.exercise, let checkpointId = task.exerciseCheckpointId else { return false }
        return exerciseVerified || store.isCheckpointSolved(checkpointId) || store.isExerciseCompleted(exercise.id)
    }

    private var isCheckSatisfied: Bool {
        if task.takeawayQuiz != nil { return isQuizPassed }
        if task.exercise != nil { return isExercisePassed }
        if !task.takeawayNotes.isEmpty { return takeawayConfirmed }
        return true
    }

    private var hasCalloutStage: Bool {
        task.pitfall != nil || (task.derivation?.steps.isEmpty == false) || task.imperativeContrast != nil
    }

    private var hasPracticeStage: Bool {
        task.takeawayQuiz != nil || task.exercise != nil || !task.takeawayNotes.isEmpty
    }

    var body: some View {
        ScrollViewReader { scrollProxy in
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: MicroLessonRhythm.stageSpacing) {
                        conceptStage
                        if let snippet = task.keySnippet { codeStage(snippet: snippet) }
                        if hasCalloutStage { takeawayCalloutStage }
                        if hasPracticeStage { practiceStage }
                        fullChapterLink
                    }
                    .dailyAdaptiveColumn(isRegular: isRegularWidth)
                    .padding(.horizontal, 18)
                    .padding(.top, 18)
                    .padding(.bottom, 24)
                }

                readingBottomFeedbackDock(scrollProxy: scrollProxy)
            }
        }
        .onAppear { syncPersistedCheckpoints() }
    }

    private func syncPersistedCheckpoints() {
        if let quiz = task.takeawayQuiz {
            if let saved = store.quizAnswers[quiz.id] {
                selectedOptionIndex = saved
            } else if store.isCheckpointSolved(quiz.id) {
                selectedOptionIndex = quiz.correctIndex
            }
        }
        if let exercise = task.exercise, let checkpointId = task.exerciseCheckpointId {
            exerciseVerified = store.isCheckpointSolved(checkpointId) || store.isExerciseCompleted(exercise.id)
        }
    }

    // MARK: - Stage 1: Header & Concept Prose

    private var conceptStage: some View {
        VStack(alignment: .leading, spacing: MicroLessonRhythm.blockSpacing) {
            VStack(alignment: .leading, spacing: MicroLessonRhythm.compactSpacing) {
                Text("步骤 1 / 3 · 第 \(task.chapter.formattedNumber) 章 · \(task.sectionIndex)/\(task.totalSections) 节 · 约 \(task.estimatedMinutes) 分钟")
                    .font(MicroLessonTypography.metaCode(scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)

                Text(task.section.heading)
                    .font(MicroLessonTypography.title(scale: fontScale, serif: true))
                    .lineSpacing(MicroLessonTypography.titleLineSpacing(for: fontScale))
                    .foregroundStyle(palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: MicroLessonRhythm.blockSpacing) {
                ForEach(Array(task.previewParagraphs.enumerated()), id: \.offset) { _, paragraph in
                    proseParagraph(paragraph)
                }

                if !task.extraParagraphs.isEmpty {
                    if showExtraParagraphs {
                        ForEach(Array(task.extraParagraphs.enumerated()), id: \.offset) { _, paragraph in
                            proseParagraph(paragraph)
                        }
                    }

                    Button {
                        StudioHaptics.selection()
                        EditorialMotion.perform(EditorialMotion.disclosure, reduceMotion: reduceMotion) {
                            showExtraParagraphs.toggle()
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text(showExtraParagraphs ? "收起展开段落" : "展开本节其余 \(task.extraParagraphs.count) 段")
                                .font(MicroLessonTypography.sectionLabel(scale: fontScale))
                                .foregroundStyle(palette.accent)
                            EditorialDisclosureChevron(isExpanded: showExtraParagraphs, tint: palette.accent)
                        }
                        .frame(minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func proseParagraph(_ text: String) -> some View {
        EditorialInlineText(
            text,
            font: MicroLessonTypography.body(scale: fontScale),
            color: palette.ink,
            codePointSize: fontScale.codePointSize,
            lineSpacing: MicroLessonTypography.bodyLineSpacing(for: fontScale),
            scalesWithEnvironment: false
        )
    }

    // MARK: - Stage 2: Core Code

    @ViewBuilder
    private func codeStage(snippet: CodeSnippet) -> some View {
        let label = snippet.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "示例" : "核心代码"
        VStack(alignment: .leading, spacing: MicroLessonRhythm.compactSpacing) {
            Text(label)
                .font(MicroLessonTypography.sectionLabel(scale: fontScale))
                .foregroundStyle(palette.ink)

            CodePlateView(snippet: snippet, showLineNumbers: true)
        }
    }

    // MARK: - Stage 3: Takeaway & Callouts

    private var takeawayCalloutStage: some View {
        VStack(alignment: .leading, spacing: MicroLessonRhythm.blockSpacing) {
            Text("要点与延伸")
                .font(MicroLessonTypography.sectionLabel(scale: fontScale))
                .foregroundStyle(palette.ink)

            if let pitfall = task.pitfall { DailyReadingPitfallCard(pitfall: pitfall) }
            if let derivation = task.derivation, !derivation.steps.isEmpty { DailyReadingDerivationCard(derivation: derivation) }
            if let contrast = task.imperativeContrast { DailyReadingImperativeContrastCard(contrast: contrast) }
        }
    }

    // MARK: - Stage 4: Practice Gate

    private var practiceStage: some View {
        VStack(alignment: .leading, spacing: MicroLessonRhythm.blockSpacing) {
            HairlineDivider()

            Text("动手过关")
                .font(MicroLessonTypography.sectionLabel(scale: fontScale))
                .foregroundStyle(palette.ink)

            DailyReadingTakeawayCheckCard(
                task: task,
                isQuizPassed: isQuizPassed,
                gateNudgeActive: gateNudgeActive,
                masteryGateAnchorId: Self.masteryGateAnchorId,
                selectedOptionIndex: $selectedOptionIndex,
                takeawayConfirmed: $takeawayConfirmed,
                wrongShakeCount: $wrongShakeCount,
                showDockExplanation: $showDockExplanation,
                onCelebration: onCelebration
            )

            if let exercise = task.exercise, let exerciseIndex = task.exerciseIndex {
                DailyReadingExerciseCard(
                    task: task,
                    exercise: exercise,
                    index: exerciseIndex,
                    isMasteryGate: task.takeawayQuiz == nil,
                    isExercisePassed: isExercisePassed,
                    gateNudgeActive: gateNudgeActive,
                    exerciseVerified: $exerciseVerified,
                    onCelebration: onCelebration
                )
                .id(task.takeawayQuiz == nil ? Self.masteryGateAnchorId : "dailyReadingExerciseCard")
            }
        }
    }

    private var fullChapterLink: some View {
        Button {
            StudioHaptics.selection()
            onOpenInReader()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "book.pages")
                    .font(.caption.weight(.medium))
                    .accessibilityHidden(true)
                Text("看完整章节精读")
                    .font(MicroLessonTypography.meta(scale: fontScale))
                Image(systemName: "arrow.up.right")
                    .font(.caption2.weight(.semibold))
                    .accessibilityHidden(true)
            }
            .foregroundStyle(palette.mutedInk)
            .frame(minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Bottom Feedback Dock & Practice Gate CTA

    @ViewBuilder
    private func readingBottomFeedbackDock(scrollProxy: ScrollViewProxy) -> some View {
        let quiz = task.takeawayQuiz
        let hasWrongSelection = quiz != nil && selectedOptionIndex != nil && !isQuizPassed
        let hasCorrectQuiz = quiz != nil && isQuizPassed
        let dockTint: Color = hasCorrectQuiz
            ? palette.verifiedTint
            : (hasWrongSelection ? palette.faultTint : Color.clear)
        let topBorderColor: Color = hasCorrectQuiz
            ? palette.verified.opacity(palette.isDark ? 0.52 : 0.38)
            : (hasWrongSelection ? palette.vermilion.opacity(palette.isDark ? 0.55 : 0.42) : palette.hairline)

        VStack(spacing: 0) {
            Rectangle()
                .fill(topBorderColor)
                .frame(height: (hasCorrectQuiz || hasWrongSelection) ? 1.5 : 0.75)

            VStack(alignment: .leading, spacing: 10) {
                if let quiz, hasCorrectQuiz {
                    correctQuizFeedback(quiz: quiz)
                } else if let quiz, let chosen = selectedOptionIndex, hasWrongSelection {
                    wrongQuizFeedback(quiz: quiz, chosen: chosen)
                }

                dockPrimaryActionButton(hasCorrectQuiz: hasCorrectQuiz, scrollProxy: scrollProxy)
            }
            .dailyAdaptiveColumn(isRegular: isRegularWidth)
            .padding(.horizontal, MicroLessonRhythm.surfacePadding)
            .padding(.vertical, 12)
        }
        .background {
            ZStack { palette.elevatedSurface; dockTint }.ignoresSafeArea(edges: .bottom)
        }
        .animation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion), value: hasCorrectQuiz)
        .animation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion), value: hasWrongSelection)
    }

    @ViewBuilder
    private func correctQuizFeedback(quiz: QuizQuestion) -> some View {
        let feedback = CompanionVoice.quizSuccess(key: quiz.id, context: "核心直觉抓得稳稳的！")
        let explanation = quiz.explanation.trimmingCharacters(in: .whitespacesAndNewlines)

        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 9) {
                StudioVerificationLottieBadge(size: 28, isPlaying: !reduceMotion)
                VStack(alignment: .leading, spacing: 2) {
                    Text(feedback.title)
                        .font(MicroLessonTypography.sectionLabel(scale: fontScale))
                        .foregroundStyle(palette.verified)
                        .lineLimit(1)
                    if !explanation.isEmpty {
                        dockInlineCopy(explanation, color: palette.ink, lineLimit: showDockExplanation ? nil : 1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if explanation.count > 36 {
                dockExplanationToggle(
                    title: showDockExplanation ? "收起完整解析" : "展开完整解析",
                    tint: palette.verified,
                    identifier: "dailyReadingDockExplanationToggle"
                )
            }
        }
        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
    }

    @ViewBuilder
    private func wrongQuizFeedback(quiz: QuizQuestion, chosen: Int) -> some View {
        let nudge = CompanionVoice.quizMiss(key: "\(quiz.id)-\(chosen)")
        let hintLine = quiz.hint.trimmingCharacters(in: .whitespacesAndNewlines)
        let explanation = quiz.explanation.trimmingCharacters(in: .whitespacesAndNewlines)
        let shortNudge = hintLine.isEmpty ? nudge.hint : "提示：\(hintLine)"

        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 9) {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(palette.vermilion)
                    .padding(.top, 1)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(nudge.headline)
                        .font(MicroLessonTypography.sectionLabel(scale: fontScale))
                        .foregroundStyle(palette.vermilion)
                        .lineLimit(1)
                    dockInlineCopy(shortNudge, color: palette.ink, lineLimit: showDockExplanation ? nil : 2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if !explanation.isEmpty {
                dockExplanationToggle(
                    title: showDockExplanation ? "收起解析" : "为什么？",
                    tint: palette.vermilion,
                    identifier: "dailyReadingDockWhyToggle"
                )
                if showDockExplanation {
                    dockInlineCopy(explanation, color: palette.secondaryInk, lineLimit: nil)
                        .padding(.top, 2)
                }
            }
        }
        .modifier(EditorialShakeEffect(animatableData: wrongShakeCount))
        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
    }

    private func dockInlineCopy(_ text: String, color: Color, lineLimit: Int?) -> some View {
        EditorialInlineText(
            text,
            font: MicroLessonTypography.compactBody(scale: fontScale),
            color: color,
            codePointSize: fontScale.scaledCodePoints(13.5),
            lineSpacing: MicroLessonTypography.compactBodyLineSpacing(for: fontScale),
            lineLimit: lineLimit,
            scalesWithEnvironment: false
        )
    }

    private func dockExplanationToggle(title: String, tint: Color, identifier: String) -> some View {
        Button {
            StudioHaptics.selection()
            EditorialMotion.perform(EditorialMotion.disclosure, reduceMotion: reduceMotion) {
                showDockExplanation.toggle()
            }
        } label: {
            HStack(spacing: 5) {
                Text(title)
                    .font(MicroLessonTypography.meta(scale: fontScale))
                    .foregroundStyle(tint)
                EditorialDisclosureChevron(isExpanded: showDockExplanation, tint: tint)
            }
            .frame(minHeight: 30, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }

    @ViewBuilder
    private func dockPrimaryActionButton(hasCorrectQuiz: Bool, scrollProxy: ScrollViewProxy) -> some View {
        if isCheckSatisfied {
            Button {
                StudioHaptics.success()
                onComplete()
            } label: {
                HStack(spacing: 7) {
                    Text("解锁！冲下一关")
                        .font(MicroLessonTypography.subheading(scale: fontScale))
                        .lineLimit(1)
                        .minimumScaleFactor(0.88)
                    Image(systemName: "arrow.right")
                        .font(.caption.weight(.bold))
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(
                DuolingoTactileButtonStyle(
                    kind: hasCorrectQuiz ? .reduction : .reader,
                    foregroundColor: .white,
                    cornerRadius: 14,
                    lipHeight: 3.5
                )
            )
            .accessibilityIdentifier("dailyReadingCompleteButton")
        } else {
            Button {
                StudioHaptics.selection()
                EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                    scrollProxy.scrollTo(Self.masteryGateAnchorId, anchor: .center)
                }
                triggerGateNudge()
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "lock.fill")
                        .font(.caption.weight(.bold))
                        .accessibilityHidden(true)
                    Text("先答对上面这题再放行")
                        .font(MicroLessonTypography.sectionLabel(scale: fontScale))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(
                DuolingoTactileButtonStyle(
                    faceColor: palette.folio,
                    lipColor: palette.hairline,
                    foregroundColor: palette.secondaryInk,
                    cornerRadius: 14,
                    lipHeight: 3
                )
            )
            .accessibilityIdentifier("dailyReadingLockedGateButton")
        }
    }

    private func triggerGateNudge() {
        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) { gateNudgeActive = true }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 650_000_000)
            EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) { gateNudgeActive = false }
        }
    }
}
