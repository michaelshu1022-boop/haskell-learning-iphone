import SwiftUI

// MARK: - Isolated Exercise Disclosures & Block Container

struct MonographExerciseDisclosuresLeaf: View {
    let exercise: PreparedExercise
    let showHint: Bool
    let showSolution: Bool
    let fontScale: ReaderFontScale
    let isWideDetail: Bool
    let palette: EditorialPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if showHint {
                Text(exercise.hint)
                    .font(EditorialFonts.scaledCaption(fontScale))
                    .foregroundStyle(palette.secondaryInk)
                    .lineSpacing(6 * fontScale.scaleMultiplier)
                    .padding(.leading, 12)
                    .overlay(alignment: .leading) {
                        Rectangle()
                            .fill(palette.accent.opacity(0.75))
                            .frame(width: 2)
                            .accessibilityHidden(true)
                    }
                    .padding(.leading, 36)
                    .padding(.top, 14)
            }

            if showSolution {
                MonographCodePlateLeaf(plate: exercise.solutionPlate, fontScale: fontScale, isWideDetail: isWideDetail, palette: palette)
                    .padding(.leading, 36)
                    .padding(.top, 14)
            }
        }
    }
}

struct MonographExerciseBlockView: View {
    let chapterId: Int
    let exerciseIndex: Int
    let exercise: PreparedExercise
    let fontScale: ReaderFontScale
    let isWideDetail: Bool
    let actionRouter: ReaderBlockActionRouter?

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showPractice: Bool = false
    @State private var showHint: Bool = false
    @State private var showSolution: Bool = false

    init(
        chapterId: Int = 0,
        exerciseIndex: Int = 0,
        exercise: PreparedExercise,
        fontScale: ReaderFontScale,
        isWideDetail: Bool,
        actionRouter: ReaderBlockActionRouter? = nil
    ) {
        self.chapterId = chapterId
        self.exerciseIndex = exerciseIndex
        self.exercise = exercise
        self.fontScale = fontScale
        self.isWideDetail = isWideDetail
        self.actionRouter = actionRouter
    }

    var body: some View {
        let isCompleted = store.isExerciseCompleted(exercise.exerciseId)
        let isCompactWidth = horizontalSizeClass == .compact
        let showCompactPrimaryPracticeCTA = isCompactWidth && !showPractice && !isCompleted
        let cardShape = RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)

        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                VStack(spacing: 4) {
                    Text(exercise.numberLabel)
                        .font(EditorialFonts.scaledCode(12.5, weight: .bold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(isCompleted ? palette.verified : palette.accent)
                    if isCompleted {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(palette.verified)
                            .accessibilityLabel("已验证完成")
                    }
                }
                .frame(minWidth: 24, alignment: .leading)
                .padding(.top, 4)

                MonographProseSurfaceRepresentable(surface: exercise.promptSurface)
                    .equatable()
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 6) {
                if !showCompactPrimaryPracticeCTA {
                    StudioDisclosureChip(
                        title: isCompactWidth ? "填空验证" : "交互填空验证",
                        expandedTitle: isCompactWidth ? "填空验证" : "收起填空",
                        systemImage: isCompleted ? "checkmark.circle.fill" : "pencil.and.outline",
                        isExpanded: $showPractice,
                        tint: isCompleted ? palette.verified : palette.accent,
                        reduceMotion: reduceMotion
                    ) { _ in
                        ReaderInteractiveTapGate.markHandled()
                    }
                }

                StudioDisclosureChip(
                    title: "思路提示",
                    expandedTitle: isCompactWidth ? "思路提示" : "隐藏思路",
                    systemImage: showHint ? "lightbulb.fill" : "lightbulb",
                    isExpanded: $showHint,
                    reduceMotion: reduceMotion
                ) { _ in
                    ReaderInteractiveTapGate.markHandled()
                }

                StudioDisclosureChip(
                    title: "参考解答",
                    expandedTitle: isCompactWidth ? "参考解答" : "收起解答",
                    systemImage: showSolution ? "doc.text.fill" : "doc.text.magnifyingglass",
                    isExpanded: $showSolution,
                    reduceMotion: reduceMotion
                ) { _ in
                    ReaderInteractiveTapGate.markHandled()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 36)

            if showCompactPrimaryPracticeCTA {
                Button {
                    ReaderInteractiveTapGate.markHandled()
                    StudioHaptics.impact()
                    EditorialMotion.perform(EditorialMotion.disclosure, reduceMotion: reduceMotion) {
                        showPractice = true
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "pencil.and.outline")
                            .font(.caption.weight(.bold))
                            .accessibilityHidden(true)
                        Text("开始填空验证")
                            .font(EditorialFonts.scaled(14, weight: .semibold, scale: fontScale))
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(DuolingoTactileButtonStyle(kind: .reader, compact: true))
                .accessibilityLabel("展开练习 \(exercise.numberLabel) 交互填空验证")
            }

            if showPractice {
                MonographExercisePracticeLeaf(
                    exercise: exercise,
                    isCompleted: isCompleted,
                    fontScale: fontScale,
                    palette: palette,
                    reduceMotion: reduceMotion,
                    onVerified: {
                        store.markExerciseCompleted(exercise.exerciseId)
                        if chapterId > 0 {
                            store.markCheckpointSolved("exercise-\(chapterId)-\(exerciseIndex)")
                        } else {
                            store.markCheckpointSolved(exercise.exerciseId)
                        }
                        let feedback = CompanionVoice.exerciseSuccess(
                            key: exercise.exerciseId,
                            context: "练习 \(exercise.numberLabel) 稳稳拿下"
                        )
                        actionRouter?.celebrate(
                            kind: .verification,
                            title: feedback.title,
                            subtitle: feedback.subtitle
                        )
                        store.showHud(
                            icon: "checkmark.circle.fill",
                            message: feedback.toast,
                            badge: feedback.badge,
                            tone: .jade
                        )
                    }
                )
            }

            if showHint || showSolution {
                MonographExerciseDisclosuresLeaf(
                    exercise: exercise,
                    showHint: showHint,
                    showSolution: showSolution,
                    fontScale: fontScale,
                    isWideDetail: isWideDetail,
                    palette: palette
                )
            }
        }
        .padding(20)
        .background(palette.folio, in: cardShape)
        .overlay(
            cardShape.strokeBorder(
                isCompleted ? palette.verified.opacity(palette.isHighContrast ? 0.50 : 0.25) : palette.hairline,
                lineWidth: palette.isHighContrast ? 1.25 : 0.5
            )
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
    }
}
