import SwiftUI

// MARK: - Isolated Interactive Quiz Block Orchestrator

struct MonographQuizBlockView: View {
    let quiz: PreparedQuiz
    let fontScale: ReaderFontScale
    let isWideDetail: Bool
    let actionRouter: ReaderBlockActionRouter

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight

    @State private var wrongAttemptOptionIds: Set<Int> = []
    @State private var wrongShakeTriggers: [Int: Int] = [:]
    @State private var lastAttemptWasWrong: Bool = false
    @State private var showHint: Bool = false
    @State private var showCodeCheck: Bool = false
    @State private var showSolveFlourish: Bool = false
    @State private var flourishTask: Task<Void, Never>? = nil

    init(
        quiz: PreparedQuiz,
        fontScale: ReaderFontScale,
        isWideDetail: Bool,
        actionRouter: ReaderBlockActionRouter
    ) {
        self.quiz = quiz
        self.fontScale = fontScale
        self.isWideDetail = isWideDetail
        self.actionRouter = actionRouter
    }

    private var isSolved: Bool {
        store.isCheckpointSolved(quiz.quizId) || store.quizAnswers[quiz.quizId] == quiz.correctIndex
    }

    private var solvedIndicesInChapter: Set<Int> {
        var result: Set<Int> = []
        for (idx, qid) in quiz.chapterQuizIds.enumerated() {
            if store.isCheckpointSolved(qid) || (qid == quiz.quizId && isSolved) {
                result.insert(idx)
            }
        }
        return result
    }

    var body: some View {
        let solved = isSolved
        let solvedIndices = solvedIndicesInChapter
        let totalCheckpoints = max(quiz.chapterQuizIds.count, 1)
        let isCompactWidth = horizontalSizeClass == .compact
        let cardShape = RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)

        HStack(alignment: .top, spacing: 0) {
            Capsule(style: .continuous)
                .fill(solved ? palette.jade : (quiz.isInlinePulse ? palette.accent : palette.structuralRule))
                .frame(width: 2.5)
                .padding(.leading, 6)
                .padding(.vertical, 12)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 14) {
                MonographQuizHeaderLeaf(
                    quiz: quiz,
                    solved: solved,
                    showSolveFlourish: showSolveFlourish,
                    lastAttemptWasWrong: lastAttemptWasWrong,
                    solvedIndices: solvedIndices,
                    totalCheckpoints: totalCheckpoints,
                    fontScale: fontScale,
                    palette: palette,
                    legibilityWeight: legibilityWeight
                )

                MonographProseSurfaceRepresentable(surface: quiz.questionSurface)
                    .equatable()
                    .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: 10) {
                    ForEach(quiz.options) { option in
                        MonographQuizOptionRow(
                            option: option,
                            solved: solved,
                            isOptionCorrect: option.id == quiz.correctIndex,
                            wasTriedWrong: !solved && wrongAttemptOptionIds.contains(option.id),
                            shakeTrigger: wrongShakeTriggers[option.id] ?? 0,
                            fontScale: fontScale,
                            palette: palette,
                            onTap: { handleOptionTap(option) }
                        )
                    }
                }

                // Unified disclosure chips & reset control (44pt hit targets, tactile detent, rotating chevron)
                EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 6) {
                    if !solved {
                        StudioDisclosureChip(
                            title: "思路引导",
                            expandedTitle: isCompactWidth ? "思路引导" : "收起引导",
                            systemImage: showHint ? "lightbulb.fill" : "lightbulb",
                            isExpanded: $showHint,
                            reduceMotion: reduceMotion
                        ) { _ in
                            ReaderInteractiveTapGate.markHandled()
                        }
                    }

                    if quiz.codeCheckSurface != nil {
                        StudioDisclosureChip(
                            title: "心算表达式",
                            expandedTitle: isCompactWidth ? "心算表达式" : "收起推演式",
                            systemImage: "function",
                            isExpanded: $showCodeCheck,
                            tint: palette.accent,
                            reduceMotion: reduceMotion
                        ) { _ in
                            ReaderInteractiveTapGate.markHandled()
                        }
                    }

                    if solved || !wrongAttemptOptionIds.isEmpty {
                        StudioResetButton(
                            title: "重新作答",
                            reduceMotion: reduceMotion
                        ) {
                            ReaderInteractiveTapGate.markHandled()
                            flourishTask?.cancel()
                            flourishTask = nil
                            showSolveFlourish = false
                            toggleAnimated {
                                wrongAttemptOptionIds.removeAll()
                                lastAttemptWasWrong = false
                                showHint = false
                                store.quizAnswers.removeValue(forKey: quiz.quizId)
                                store.solvedCheckpointIds.remove(quiz.quizId)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if horizontalSizeClass == .compact && lastAttemptWasWrong && !solved {
                    let nudge = CompanionVoice.quizMiss(key: "\(quiz.quizId)-\(wrongAttemptOptionIds.count)")
                    CompactInlineFeedbackCallout(
                        tone: .error,
                        shortMessage: nudge.headline,
                        whyTitle: "为什么？",
                        detailedExplanation: "\(nudge.hint)\n\n\(String(quiz.hint.characters))",
                        initiallyExpanded: false
                    )
                    .id("\(quiz.quizId)-miss-\(wrongAttemptOptionIds.count)")
                    .padding(.top, 4)
                    .transition(.opacity)
                } else if showHint && !solved {
                    MonographQuizHintLeaf(
                        hint: quiz.hint,
                        lastAttemptWasWrong: lastAttemptWasWrong,
                        fontScale: fontScale,
                        palette: palette
                    )
                }

                if showCodeCheck, let codeCheckSurface = quiz.codeCheckSurface {
                    MonographAdaptiveCodeSurface(
                        surface: codeCheckSurface,
                        palette: palette,
                        forceSingleLine: false
                    )
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .background(palette.codeWell, in: RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                            .strokeBorder(palette.hairline, lineWidth: 0.5)
                    )
                    .transition(.opacity)
                }

                if solved {
                    MonographQuizDebriefLeaf(
                        quiz: quiz,
                        showSolveFlourish: showSolveFlourish,
                        fontScale: fontScale,
                        palette: palette,
                        actionRouter: actionRouter
                    )
                }
            }
            .padding(.leading, 14)
            .padding(.trailing, isCompactWidth ? 16 : 20)
            .padding(.vertical, isCompactWidth ? 16 : 20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(palette.folio, in: cardShape)
        .overlay(
            cardShape.strokeBorder(
                solved ? palette.jade.opacity(palette.isHighContrast ? 0.55 : 0.28) : palette.hairline,
                lineWidth: palette.isHighContrast ? 1.25 : 0.6
            )
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        .onDisappear {
            flourishTask?.cancel()
            flourishTask = nil
            showSolveFlourish = false
        }
    }

    private func handleOptionTap(_ option: PreparedQuizOption) {
        ReaderInteractiveTapGate.markHandled()
        guard !isSolved else { return }
        if option.id == quiz.correctIndex {
            StudioHaptics.success()
            toggleAnimated {
                lastAttemptWasWrong = false
                showHint = false
                store.recordQuizAnswer(option.id, for: quiz.quizId, isCorrect: nil)
                store.markCheckpointSolved(quiz.quizId)
            }
            let totalCheckpoints = max(quiz.chapterQuizIds.count, 1)
            let feedback = CompanionVoice.quizSuccess(
                key: quiz.quizId,
                context: "检查点 \(quiz.quizIndex + 1)/\(totalCheckpoints) 已拿下"
            )
            actionRouter.celebrate(
                kind: .verification,
                title: feedback.title,
                subtitle: feedback.subtitle
            )
            store.showHud(
                icon: "checkmark.seal.fill",
                message: feedback.toast,
                badge: "\(quiz.quizIndex + 1)/\(totalCheckpoints)",
                tone: .jade
            )
            flourishTask?.cancel()
            showSolveFlourish = true
            flourishTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 550_000_000)
                guard !Task.isCancelled else { return }
                showSolveFlourish = false
            }
        } else {
            StudioHaptics.softError()
            wrongAttemptOptionIds.insert(option.id)
            wrongShakeTriggers[option.id, default: 0] += 1
            toggleAnimated {
                lastAttemptWasWrong = true
                showHint = horizontalSizeClass != .compact
            }
        }
    }

    private func toggleAnimated(_ action: () -> Void) {
        if reduceMotion {
            action()
        } else {
            withAnimation(EditorialMotion.disclosure) {
                action()
            }
        }
    }
}
