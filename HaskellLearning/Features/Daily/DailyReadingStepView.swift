import Foundation
import SwiftUI

// MARK: - Step 1: Inline Micro-Reading Slice + Craft Callouts + Mastery Gate

struct DailyReadingStepView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight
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

    private var isRegularWidth: Bool {
        horizontalSizeClass == .regular
    }

    private var isQuizPassed: Bool {
        guard let quiz = task.takeawayQuiz else { return false }
        return selectedOptionIndex == quiz.correctIndex || store.isCheckpointSolved(quiz.id)
    }

    private var isExercisePassed: Bool {
        guard let exercise = task.exercise, let checkpointId = task.exerciseCheckpointId else { return false }
        return exerciseVerified || store.isCheckpointSolved(checkpointId) || store.isExerciseCompleted(exercise.id)
    }

    private var isCheckSatisfied: Bool {
        if task.takeawayQuiz != nil {
            return isQuizPassed
        }
        if task.exercise != nil {
            return isExercisePassed
        }
        if !task.takeawayNotes.isEmpty {
            return takeawayConfirmed
        }
        return true
    }

    var body: some View {
        ScrollViewReader { scrollProxy in
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        // Header eyebrow & section title
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 8) {
                                Text("步骤 1 · 精读切片")
                                    .font(EditorialFonts.scaled(11.5, weight: .bold, scale: fontScale))
                                    .foregroundStyle(DuolingoTactileIconKind.reader.foregroundAccent(isDark: palette.isDark))
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background(
                                        Capsule(style: .continuous)
                                            .fill(DuolingoTactileIconKind.reader.tintFill(isDark: palette.isDark))
                                    )

                                Text("第 \(task.chapter.formattedNumber) 章 · \(task.sectionIndex)/\(task.totalSections) 节 · 约 \(task.estimatedMinutes) 分钟")
                                    .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale).monospacedDigit())
                                    .foregroundStyle(palette.mutedInk)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                            }

                            Text(task.section.heading)
                                .font(
                                    EditorialFonts.scaled(
                                        22,
                                        weight: .bold,
                                        design: .serif,
                                        scale: fontScale
                                    )
                                )
                                .foregroundStyle(palette.ink)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        // Monograph prose slice (strictly Craft paper-clean, zero cartoon skin over prose!)
                        VStack(alignment: .leading, spacing: 12) {
                            ForEach(Array(task.previewParagraphs.enumerated()), id: \.offset) { _, paragraph in
                                EditorialInlineText(
                                    paragraph,
                                    font: EditorialFonts.readerBody(scale: fontScale),
                                    color: palette.ink,
                                    codePointSize: fontScale.codePointSize,
                                    lineSpacing: fontScale.lineSpacing
                                )
                            }

                            if !task.extraParagraphs.isEmpty {
                                if showExtraParagraphs {
                                    ForEach(Array(task.extraParagraphs.enumerated()), id: \.offset) { _, paragraph in
                                        EditorialInlineText(
                                            paragraph,
                                            font: EditorialFonts.readerBody(scale: fontScale),
                                            color: palette.ink,
                                            codePointSize: fontScale.codePointSize,
                                            lineSpacing: fontScale.lineSpacing
                                        )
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
                                            .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
                                            .foregroundStyle(palette.accent)
                                        EditorialDisclosureChevron(isExpanded: showExtraParagraphs, tint: palette.accent)
                                    }
                                    .frame(minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        // Key code snippet via CodePlateView (soft-wraps cleanly on Compact iPhone)
                        if let snippet = task.keySnippet {
                            CodePlateView(
                                snippet: snippet,
                                showLineNumbers: true
                            )
                        }

                        // Calm Craft Pitfall Callout + optional collapsible wrong/right code contrast
                        if let pitfall = task.pitfall {
                            DailyReadingPitfallCard(pitfall: pitfall)
                        }

                        // Calm Craft Equational Derivation Disclosure
                        if let derivation = task.derivation, !derivation.steps.isEmpty {
                            DailyReadingDerivationCard(derivation: derivation)
                        }

                        // Calm Craft Imperative vs Haskell Contrast Disclosure
                        if let contrast = task.imperativeContrast {
                            DailyReadingImperativeContrastCard(contrast: contrast)
                        }

                        // Primary Inline Mastery Check (Quiz or fallback takeaways)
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

                        // Chapter Exercise Micro-Challenge Card (serves as mastery gate when chapter has no quiz)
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

                        // Subtle optional link to full chapter reader
                        Button {
                            StudioHaptics.selection()
                            onOpenInReader()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "book.pages")
                                    .font(.caption.weight(.semibold))
                                Text("想看上下文？打开完整精读章节")
                                    .font(EditorialFonts.scaled(13, weight: .medium, scale: fontScale))
                                Image(systemName: "arrow.up.right")
                                    .font(.caption2.weight(.bold))
                            }
                            .foregroundStyle(palette.secondaryInk)
                            .frame(minHeight: EditorialMetrics.minTapTarget)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    .dailyAdaptiveColumn(isRegular: isRegularWidth)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 16)
                }

                // Pinned Signature Duolingo Bottom Feedback Dock & Mastery-Gated Tactile CTA
                readingBottomFeedbackDock(scrollProxy: scrollProxy)
            }
        }
        .onAppear {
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
    }

    @ViewBuilder
    private func readingBottomFeedbackDock(scrollProxy: ScrollViewProxy) -> some View {
        let quiz = task.takeawayQuiz
        let hasWrongSelection = quiz != nil && selectedOptionIndex != nil && !isQuizPassed
        let hasCorrectQuiz = quiz != nil && isQuizPassed
        let dockTint: Color = {
            if hasCorrectQuiz { return palette.verifiedTint }
            if hasWrongSelection { return palette.vermilionTint }
            return Color.clear
        }()
        let topBorderColor: Color = {
            if hasCorrectQuiz { return palette.verified.opacity(0.38) }
            if hasWrongSelection { return palette.vermilion.opacity(0.42) }
            return palette.hairline
        }()

        VStack(spacing: 0) {
            Rectangle()
                .fill(topBorderColor)
                .frame(height: (hasCorrectQuiz || hasWrongSelection) ? 1.5 : 0.75)

            VStack(alignment: .leading, spacing: 10) {
                if let quiz, hasCorrectQuiz {
                    let feedback = CompanionVoice.quizSuccess(
                        key: quiz.id,
                        context: "核心直觉抓得稳稳的！"
                    )
                    let trimmedExplanation = quiz.explanation.trimmingCharacters(in: .whitespacesAndNewlines)
                    let needsExpandToggle = trimmedExplanation.count > 36

                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .center, spacing: 9) {
                            StudioVerificationLottieBadge(size: 28, isPlaying: !reduceMotion)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(feedback.title)
                                    .font(EditorialFonts.scaled(14.5, weight: .bold, scale: fontScale))
                                    .foregroundStyle(palette.verified)
                                    .lineLimit(1)

                                if !trimmedExplanation.isEmpty {
                                    EditorialInlineText(
                                        trimmedExplanation,
                                        font: EditorialFonts.scaled(12.5, scale: fontScale),
                                        color: palette.ink,
                                        codePointSize: 12,
                                        lineSpacing: 2.5,
                                        lineLimit: showDockExplanation ? nil : 1
                                    )
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        if needsExpandToggle {
                            Button {
                                StudioHaptics.selection()
                                EditorialMotion.perform(EditorialMotion.disclosure, reduceMotion: reduceMotion) {
                                    showDockExplanation.toggle()
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    Text(showDockExplanation ? "收起完整解析" : "展开完整解析")
                                        .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
                                        .foregroundStyle(palette.verified)
                                    EditorialDisclosureChevron(isExpanded: showDockExplanation, tint: palette.verified)
                                }
                                .frame(minHeight: 30, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("dailyReadingDockExplanationToggle")
                        }
                    }
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                } else if let quiz, let chosen = selectedOptionIndex, hasWrongSelection {
                    let nudge = CompanionVoice.quizMiss(key: "\(quiz.id)-\(chosen)")
                    let hintLine = quiz.hint.trimmingCharacters(in: .whitespacesAndNewlines)
                    let trimmedExplanation = quiz.explanation.trimmingCharacters(in: .whitespacesAndNewlines)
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
                                    .font(EditorialFonts.scaled(14.5, weight: .bold, scale: fontScale))
                                    .foregroundStyle(palette.vermilion)
                                    .lineLimit(1)

                                EditorialInlineText(
                                    shortNudge,
                                    font: EditorialFonts.scaled(12.5, scale: fontScale),
                                    color: palette.ink,
                                    codePointSize: 12,
                                    lineSpacing: 2.5,
                                    lineLimit: showDockExplanation ? nil : 2
                                )
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        if !trimmedExplanation.isEmpty {
                            Button {
                                StudioHaptics.selection()
                                EditorialMotion.perform(EditorialMotion.disclosure, reduceMotion: reduceMotion) {
                                    showDockExplanation.toggle()
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    Text(showDockExplanation ? "收起解析" : "为什么？")
                                        .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
                                        .foregroundStyle(palette.vermilion)
                                    EditorialDisclosureChevron(isExpanded: showDockExplanation, tint: palette.vermilion)
                                }
                                .frame(minHeight: 30, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("dailyReadingDockWhyToggle")

                            if showDockExplanation {
                                EditorialInlineText(
                                    trimmedExplanation,
                                    font: EditorialFonts.scaled(12.5, scale: fontScale),
                                    color: palette.secondaryInk,
                                    codePointSize: 12,
                                    lineSpacing: 3
                                )
                                .padding(.top, 2)
                            }
                        }
                    }
                    .modifier(EditorialShakeEffect(animatableData: wrongShakeCount))
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                }

                if isCheckSatisfied {
                    Button {
                        StudioHaptics.success()
                        onComplete()
                    } label: {
                        HStack(spacing: 7) {
                            Text("解锁！冲下一关")
                                .font(EditorialFonts.scaled(15, weight: .bold, scale: fontScale))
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
                                .font(EditorialFonts.scaled(14.5, weight: .semibold, scale: fontScale))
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
            .dailyAdaptiveColumn(isRegular: isRegularWidth)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .background {
            ZStack {
                palette.elevatedSurface
                dockTint
            }
            .ignoresSafeArea(edges: .bottom)
        }
        .animation(
            EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
            value: hasCorrectQuiz
        )
        .animation(
            EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
            value: hasWrongSelection
        )
    }

    private func triggerGateNudge() {
        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
            gateNudgeActive = true
        }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 650_000_000)
            EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                gateNudgeActive = false
            }
        }
    }
}
