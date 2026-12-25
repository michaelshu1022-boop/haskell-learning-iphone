import SwiftUI

// MARK: - Interactive Blank-Fill Exercise Practice Leaf

struct MonographExercisePracticeLeaf: View {
    let exercise: PreparedExercise
    let isCompleted: Bool
    let fontScale: ReaderFontScale
    let palette: EditorialPalette
    let reduceMotion: Bool
    let onVerified: () -> Void

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var filledChoiceIds: [String?]
    @State private var verificationState: VerificationState = .editing
    @State private var mismatchShakeTrigger: Int = 0
    @State private var showVerifiedFlourish: Bool = false
    @State private var flourishTask: Task<Void, Never>? = nil

    private enum VerificationState: Equatable {
        case editing
        case verified
        case mismatch
    }

    init(
        exercise: PreparedExercise,
        isCompleted: Bool,
        fontScale: ReaderFontScale,
        palette: EditorialPalette,
        reduceMotion: Bool,
        onVerified: @escaping () -> Void
    ) {
        self.exercise = exercise
        self.isCompleted = isCompleted
        self.fontScale = fontScale
        self.palette = palette
        self.reduceMotion = reduceMotion
        self.onVerified = onVerified
        self._filledChoiceIds = State(initialValue: Array(repeating: nil, count: exercise.practice.expectedTokens.count))
    }

    private var activeBlankIndex: Int? {
        filledChoiceIds.firstIndex(where: { $0 == nil })
    }

    private var usedChoiceIds: Set<String> {
        Set(filledChoiceIds.compactMap { $0 })
    }

    private func choiceText(for choiceId: String?) -> String? {
        guard let choiceId else { return nil }
        return exercise.practice.choices.first(where: { $0.id == choiceId })?.text
    }

    private func slotIsCorrect(_ index: Int) -> Bool {
        guard index < exercise.practice.expectedTokens.count,
              let text = choiceText(for: filledChoiceIds[index]) else {
            return false
        }
        return text == exercise.practice.expectedTokens[index]
    }

    var body: some View {
        let practice = exercise.practice
        let isVerified = verificationState == .verified || (isCompleted && verificationState == .editing && filledChoiceIds.allSatisfy { $0 == nil })
        let borderTint: Color = {
            switch verificationState {
            case .verified:
                return palette.jade.opacity(palette.isHighContrast ? 0.65 : 0.42)
            case .mismatch:
                return palette.vermilion.opacity(palette.isHighContrast ? 0.65 : 0.42)
            case .editing:
                return isCompleted ? palette.jade.opacity(0.28) : palette.hairline
            }
        }()

        VStack(alignment: .leading, spacing: 12) {
            if practice.expectedTokens.count > 1 {
                let filledCount = filledChoiceIds.compactMap { $0 }.count
                let progressColor: Color = {
                    switch verificationState {
                    case .verified:
                        return palette.jade
                    case .mismatch:
                        return palette.vermilion
                    case .editing:
                        return isVerified ? palette.jade : DuolingoTactileIconKind.reader.faceColor
                    }
                }()
                DuolingoSpecularProgressBar(
                    progress: isVerified
                        ? 1.0
                        : Double(filledCount) / Double(max(practice.expectedTokens.count, 1)),
                    fillColor: progressColor,
                    trackColor: palette.linen,
                    height: 6
                )
            }

            practiceTemplateWell(practice: practice, borderTint: borderTint)
                .editorialShake(trigger: mismatchShakeTrigger, amplitude: 6)
            candidateTokenTray(practice: practice)
            verificationFeedbackFooter(practice: practice, isVerified: isVerified)
        }
        .padding(.leading, horizontalSizeClass == .compact ? 0 : 36)
        .padding(.top, 14)
        .transition(.opacity)
        .onDisappear {
            flourishTask?.cancel()
            flourishTask = nil
            showVerifiedFlourish = false
        }
    }

    private func practiceTemplateWell(
        practice: PreparedExercisePractice,
        borderTint: Color
    ) -> some View {
        let wellShape = RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
        return VStack(alignment: .leading, spacing: 8) {
            ForEach(practice.lines) { line in
                EditorialFlowLayout(horizontalSpacing: 5, verticalSpacing: 6) {
                    ForEach(line.segments) { segment in
                        if let blankIdx = segment.blankIndex {
                            blankSlotButton(index: blankIdx)
                        } else {
                            Text(HaskellSyntaxHighlighter.highlight(segment.text))
                                .font(EditorialFonts.scaledCode(13.5, scale: fontScale))
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.vertical, 4)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.codeWell, in: wellShape)
        .overlay(wellShape.strokeBorder(borderTint, lineWidth: verificationState == .editing ? 0.6 : 1.1))
    }

    private func candidateTokenTray(practice: PreparedExercisePractice) -> some View {
        EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
            ForEach(practice.choices) { choice in
                let isUsed = usedChoiceIds.contains(choice.id)
                Button {
                    ReaderInteractiveTapGate.markHandled()
                    handleChoiceTap(choice)
                } label: {
                    Text(choice.text)
                        .font(EditorialFonts.scaledCode(13, weight: .medium, scale: fontScale))
                        .strikethrough(isUsed, color: palette.tintedSelectionInk.opacity(0.58))
                        .foregroundStyle(isUsed ? palette.tintedSelectionInk.opacity(0.58) : palette.ink)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .frame(minHeight: 34)
                        .background(
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .fill(isUsed ? palette.tintedSelectionFill.opacity(0.55) : palette.canvas)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .strokeBorder(
                                    isUsed ? palette.hairline : palette.structuralRule.opacity(0.55),
                                    lineWidth: isUsed ? 0.5 : 0.6
                                )
                        )
                        .contentShape(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous))
                }
                .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
                .disabled(isUsed || verificationState == .verified)
                .accessibilityLabel("候选符号 \(choice.text)\(isUsed ? "，已填入" : "")")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func verificationFeedbackFooter(
        practice: PreparedExercisePractice,
        isVerified: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if horizontalSizeClass == .compact && verificationState == .mismatch {
                CompactInlineFeedbackCallout(
                    tone: .error,
                    shortMessage: "红框里的拼图好像放串位置啦！点一下红框取出来重塞试试～",
                    whyTitle: "为什么？",
                    detailedExplanation: String(exercise.hint.characters),
                    initiallyExpanded: false
                )
                .id("exercise-mismatch-\(exercise.exerciseId)-\(mismatchShakeTrigger)")
            }

            if verificationState == .verified {
                let successCopy = CompanionVoice.exerciseSuccess(
                    key: exercise.exerciseId,
                    context: "练习 \(exercise.numberLabel) 稳稳拿下"
                )
                HStack(alignment: .center, spacing: 10) {
                    if showVerifiedFlourish {
                        StudioVerificationLottieBadge(size: 26)
                            .frame(width: 22, height: 22)
                    } else {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.jade)
                            .accessibilityHidden(true)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(successCopy.title)
                            .font(EditorialFonts.scaled(13.5, weight: .semibold, scale: fontScale))
                            .foregroundStyle(palette.jade)
                        Text(successCopy.toast)
                            .font(EditorialFonts.scaled(12, scale: fontScale))
                            .foregroundStyle(palette.secondaryInk)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.leading, 14)
                .padding(.trailing, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .leading) {
                    Rectangle()
                        .fill(palette.jade)
                        .frame(width: 3)
                        .accessibilityHidden(true)
                }
                .background(
                    RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                        .fill(palette.jadeTint)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                        .strokeBorder(palette.jade.opacity(0.28), lineWidth: 0.75)
                )
                .transition(.opacity)
            }

            HStack(spacing: 10) {
                if verificationState == .verified {
                    Text("已通过本题填空验证")
                        .font(EditorialFonts.scaled(12, weight: .medium, scale: fontScale))
                        .foregroundStyle(palette.jade)
                } else if verificationState == .mismatch {
                    if horizontalSizeClass != .compact {
                        HStack(spacing: 5) {
                            Image(systemName: "exclamationmark.circle.fill")
                                .font(.caption.weight(.semibold))
                                .accessibilityHidden(true)
                            Text("标红的空位差一丢丢，点一下取出来重填～")
                                .font(EditorialFonts.scaled(12.5, weight: .medium, scale: fontScale))
                        }
                        .foregroundStyle(palette.vermilion)
                    }
                } else if isVerified {
                    HStack(spacing: 5) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption.weight(.semibold))
                            .accessibilityHidden(true)
                        Text("这道题已经拿下了，想练手感随时重填")
                            .font(EditorialFonts.scaled(12.5, weight: .medium, scale: fontScale))
                    }
                    .foregroundStyle(palette.jade)
                } else {
                    Text("按顺序轻点下面代码积木填进去（\(filledChoiceIds.compactMap { $0 }.count) / \(practice.expectedTokens.count)）")
                        .font(EditorialFonts.scaled(12, weight: .regular, scale: fontScale))
                        .foregroundStyle(palette.mutedInk)
                }

                Spacer(minLength: 4)

                if filledChoiceIds.contains(where: { $0 != nil }) {
                    StudioResetButton(
                        title: "重置",
                        reduceMotion: reduceMotion
                    ) {
                        ReaderInteractiveTapGate.markHandled()
                        resetPractice()
                    }
                }
            }

            if horizontalSizeClass == .compact && verificationState != .verified && !filledChoiceIds.contains(where: { $0 == nil }) {
                Button {
                    ReaderInteractiveTapGate.markHandled()
                    verifyCurrentBlanks()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.shield.fill")
                            .font(.caption.weight(.bold))
                            .accessibilityHidden(true)
                        Text("验一下代码")
                            .font(EditorialFonts.scaled(14, weight: .semibold, scale: fontScale))
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(DuolingoTactileButtonStyle(kind: .reader, compact: true))
                .accessibilityLabel("核验当前填空答案")
            }
        }
    }

    @ViewBuilder
    private func blankSlotButton(index: Int) -> some View {
        let filledText = choiceText(for: filledChoiceIds[index])
        let isNextActive = (activeBlankIndex == index && verificationState == .editing)
        let isCorrectSlot = (verificationState == .verified) || (verificationState == .mismatch && slotIsCorrect(index))
        let isWrongSlot = (verificationState == .mismatch && !slotIsCorrect(index))

        let bgColor: Color = {
            if isCorrectSlot { return palette.jadeTint }
            if isWrongSlot { return palette.vermilionTint }
            if filledText != nil { return palette.accentTint }
            return isNextActive ? palette.accentTint.opacity(0.65) : palette.canvas
        }()

        let fgColor: Color = {
            if isCorrectSlot { return palette.jade }
            if isWrongSlot { return palette.vermilion }
            if filledText != nil { return palette.accent }
            return isNextActive ? palette.accent : palette.mutedInk
        }()

        let borderColor: Color = {
            if isCorrectSlot { return palette.jade.opacity(0.65) }
            if isWrongSlot { return palette.vermilion.opacity(0.75) }
            if isNextActive { return palette.accent }
            return filledText != nil ? palette.accent.opacity(0.45) : palette.structuralRule.opacity(0.45)
        }()

        let slotShape = RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)

        Button {
            ReaderInteractiveTapGate.markHandled()
            guard filledChoiceIds[index] != nil else { return }
            StudioHaptics.tap()
            filledChoiceIds[index] = nil
            verificationState = .editing
        } label: {
            Text(filledText ?? " \(index + 1) ")
                .font(EditorialFonts.scaledCode(13, weight: .semibold, scale: fontScale))
                .foregroundStyle(fgColor)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .frame(minWidth: 38, minHeight: 28)
                .background(bgColor, in: slotShape)
                .overlay(
                    slotShape.strokeBorder(
                        borderColor,
                        lineWidth: (isNextActive || isWrongSlot || isCorrectSlot) ? 1.1 : 0.7
                    )
                )
                .contentShape(slotShape)
        }
        .buttonStyle(StudioLiteTactileButtonStyle(reduceMotion: reduceMotion))
        .disabled(filledText == nil)
        .accessibilityLabel("空位 \(index + 1)：\(filledText ?? "待填")")
        .accessibilityHint(filledText != nil ? "轻点清除当前空位" : "")
    }

    private func handleChoiceTap(_ choice: PreparedExerciseTokenChoice) {
        guard verificationState != .verified,
              let nextIdx = activeBlankIndex else { return }
        StudioHaptics.selection()
        filledChoiceIds[nextIdx] = choice.id

        // Auto-verify once all blank slots are filled
        if !filledChoiceIds.contains(where: { $0 == nil }) {
            verifyCurrentBlanks()
        }
    }

    private func verifyCurrentBlanks() {
        let allCorrect = exercise.practice.expectedTokens.indices.allSatisfy { slotIsCorrect($0) }
        if allCorrect {
            verificationState = .verified
            StudioHaptics.success()
            onVerified()
            flourishTask?.cancel()
            showVerifiedFlourish = true
            flourishTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 550_000_000)
                guard !Task.isCancelled else { return }
                showVerifiedFlourish = false
            }
        } else {
            verificationState = .mismatch
            mismatchShakeTrigger &+= 1
            StudioHaptics.softError()
        }
    }

    private func resetPractice() {
        flourishTask?.cancel()
        flourishTask = nil
        showVerifiedFlourish = false
        filledChoiceIds = Array(repeating: nil, count: exercise.practice.expectedTokens.count)
        verificationState = .editing
    }
}
