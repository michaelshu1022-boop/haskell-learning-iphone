import Foundation
import SwiftUI

// MARK: - Daily Review Checkpoint Drill Stage View

/// Streamlined checkpoint retry stage:
/// - Clean `Ch.XX` meta header (strips redundant `"待攻克错题"` / `"章节检查点"` / `"经典巩固"` pills on Compact)
/// - Flat high-contrast option rows (vermilion `✕` on miss, jade `✓` on correct)
/// - Hides the disabled `"先答对这题再放行"` button until solved; smoothly animates in `"下一题 →"` / `"完成本轮"` once solved.
struct DailyReviewCheckpointStageView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    let entry: DailyReviewCheckpointEntry
    let isLastInQueue: Bool
    let selectedOptionIndex: Int?
    let wrongAttemptedIndices: Set<Int>
    let isSolved: Bool
    let wrongShakeCount: CGFloat
    let showDockExplanation: Bool
    let onSelectOption: (Int) -> Void
    let onToggleExplanation: () -> Void
    let onAdvance: () -> Void
    let onOpenChapterInReader: ((Int) -> Void)?

    private static let optionLabels: [String] = ["A", "B", "C", "D", "E", "F"]

    internal init(
        entry: DailyReviewCheckpointEntry,
        isLastInQueue: Bool,
        selectedOptionIndex: Int?,
        wrongAttemptedIndices: Set<Int>,
        isSolved: Bool,
        wrongShakeCount: CGFloat,
        showDockExplanation: Bool,
        onSelectOption: @escaping (Int) -> Void,
        onToggleExplanation: @escaping () -> Void,
        onAdvance: @escaping () -> Void,
        onOpenChapterInReader: ((Int) -> Void)?
    ) {
        self.entry = entry
        self.isLastInQueue = isLastInQueue
        self.selectedOptionIndex = selectedOptionIndex
        self.wrongAttemptedIndices = wrongAttemptedIndices
        self.isSolved = isSolved
        self.wrongShakeCount = wrongShakeCount
        self.showDockExplanation = showDockExplanation
        self.onSelectOption = onSelectOption
        self.onToggleExplanation = onToggleExplanation
        self.onAdvance = onAdvance
        self.onOpenChapterInReader = onOpenChapterInReader
    }

    private var isRegularWidth: Bool { horizontalSizeClass == .regular }
    private var hasWrongSelection: Bool { selectedOptionIndex != nil && !isSolved }
    private var shouldShowBottomDock: Bool { isSolved || hasWrongSelection }

    private var entryCategoryAccessibilityText: String {
        if entry.isUnmasteredMistake { return "待攻克错题" }
        if entry.isUnsolved { return "章节检查点" }
        return "经典巩固"
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    checkpointCard
                        .id(entry.id)

                    if let onOpenChapterInReader {
                        DailyReviewChapterReaderLinkRow(
                            chapterId: entry.chapterId,
                            onOpenChapterInReader: onOpenChapterInReader
                        )
                    }
                }
                .frame(maxWidth: EditorialMetrics.proseFocusedWidth, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity)
            }

            if shouldShowBottomDock {
                checkpointBottomDock
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion), value: isSolved)
        .animation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion), value: hasWrongSelection)
    }

    // MARK: - Question & Options Card

    private var checkpointCard: some View {
        let quiz = entry.quiz
        let trimmedCodeCheck = quiz.codeCheck?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let bevelColor: Color? = isSolved ? palette.verified.opacity(palette.isDark ? 0.36 : 0.24) : nil

        return VStack(alignment: .leading, spacing: 14) {
            checkpointMetaHeader

            EditorialInlineText(
                quiz.question,
                font: EditorialFonts.scaled(
                    17,
                    weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold),
                    scale: fontScale
                ),
                color: palette.ink,
                codePointSize: fontScale.codePointSize,
                lineSpacing: 4
            )

            if !trimmedCodeCheck.isEmpty {
                DailyReviewCompactCodeWell(code: trimmedCodeCheck, railColor: palette.subtleCodeRail, showLineNumbers: false)
            }

            VStack(spacing: 10) {
                ForEach(Array(quiz.options.enumerated()), id: \.offset) { idx, optionText in
                    optionRow(optionIndex: idx, optionText: optionText)
                }
            }
            .modifier(EditorialShakeEffect(animatableData: wrongShakeCount))
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .craftTactileCard(palette: palette, cornerRadius: StudioRadius.lg, bevelColor: bevelColor)
    }

    @ViewBuilder
    private var checkpointMetaHeader: some View {
        if isRegularWidth {
            HStack(spacing: 8) {
                Text("第 \(entry.chapterNumber) 章 · \(entry.chapterTitle)")
                    .font(EditorialFonts.scaled(11.5, weight: .bold, scale: fontScale))
                    .foregroundStyle(DuolingoTactileIconKind.reader.foregroundAccent(isDark: palette.isDark))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule(style: .continuous).fill(DuolingoTactileIconKind.reader.tintFill(isDark: palette.isDark)))
                    .lineLimit(1)

                Spacer(minLength: 4)

                CompactVisualStateChip(
                    regularLabel: entryCategoryAccessibilityText,
                    tone: entry.isUnmasteredMistake ? .fault : (entry.isUnsolved ? .accent : .verified),
                    isCompact: false,
                    accessibilityText: entryCategoryAccessibilityText
                )
            }
        } else {
            HStack(spacing: 6) {
                Text("Ch.\(entry.chapterNumber)")
                    .font(MicroLessonTypography.metaCode(scale: fontScale))
                    .foregroundStyle(palette.mutedInk)

                Text(entry.chapterTitle)
                    .font(MicroLessonTypography.meta(scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
                    .lineLimit(1)

                if entry.isUnmasteredMistake {
                    Circle().fill(palette.vermilion).frame(width: 6, height: 6).accessibilityHidden(true)
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("第 \(entry.chapterNumber) 章，\(entry.chapterTitle)，\(entryCategoryAccessibilityText)")
        }
    }

    private func optionRow(optionIndex: Int, optionText: String) -> some View {
        let isSelected = selectedOptionIndex == optionIndex
        let isCorrectOption = optionIndex == entry.quiz.correctIndex
        let wasRuledOut = wrongAttemptedIndices.contains(optionIndex)
        let isWrongHighlight = (isSelected && !isCorrectOption) || wasRuledOut

        let borderColor: Color = (isSelected && isCorrectOption)
            ? palette.verified
            : (isWrongHighlight ? palette.vermilion.opacity(isSelected ? 1.0 : 0.45) : palette.hairline)

        let fillColor: Color = (isSelected && isCorrectOption)
            ? palette.verifiedTint
            : (isSelected ? palette.vermilionTint : (wasRuledOut ? palette.vermilionTint.opacity(0.40) : palette.canvas))

        let circleFill: Color = (isSelected && isCorrectOption)
            ? palette.verified
            : (isWrongHighlight ? palette.vermilion : palette.folio)

        let labelChar = optionIndex < Self.optionLabels.count ? Self.optionLabels[optionIndex] : "\(optionIndex + 1)"

        return Button { onSelectOption(optionIndex) } label: {
            HStack(alignment: .top, spacing: 11) {
                ZStack {
                    Circle()
                        .fill(circleFill)
                        .overlay(
                            Circle().strokeBorder(
                                (isSelected && isCorrectOption) || isWrongHighlight ? Color.clear : borderColor,
                                lineWidth: 1.0
                            )
                        )

                    if isSelected && isCorrectOption {
                        Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(.white)
                    } else if isWrongHighlight {
                        Image(systemName: "xmark").font(.caption2.weight(.bold)).foregroundStyle(.white)
                    } else {
                        Text(labelChar)
                            .font(EditorialFonts.scaledCode(12, weight: .bold, scale: fontScale))
                            .foregroundStyle(palette.secondaryInk)
                    }
                }
                .frame(width: 26, height: 26)
                .padding(.top, 1)

                EditorialInlineText(
                    optionText,
                    font: EditorialFonts.scaled(14.5, scale: fontScale),
                    color: (wasRuledOut && !isSelected) ? palette.secondaryInk : palette.ink,
                    codePointSize: 13.5,
                    lineSpacing: 3
                )
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 11)
            .frame(minHeight: EditorialMetrics.minTapTarget)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(fillColor)
                    .overlay(
                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                            .strokeBorder(borderColor, lineWidth: isSelected ? 1.4 : 0.75)
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(StudioTactileButtonStyle(pressedScale: 0.985, pressedOpacity: 0.92))
        .disabled(isSolved)
        .accessibilityLabel("选项 \(labelChar)：\(optionText)")
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        .accessibilityIdentifier("dailyReviewCheckpointOption-\(optionIndex)")
    }

    // MARK: - Adaptive Feedback & Solved CTA Dock

    private var checkpointBottomDock: some View {
        let quiz = entry.quiz
        let trimmedExplanation = quiz.explanation.trimmingCharacters(in: .whitespacesAndNewlines)
        let dockTint: Color = isSolved ? palette.verifiedTint : palette.vermilionTint
        let topBorderColor: Color = isSolved ? palette.verified.opacity(0.38) : palette.vermilion.opacity(0.42)

        return VStack(spacing: 0) {
            Rectangle().fill(topBorderColor).frame(height: 1.5)

            VStack(alignment: .leading, spacing: 10) {
                if isSolved {
                    solvedFeedbackSection(quiz: quiz, trimmedExplanation: trimmedExplanation)

                    Button { onAdvance() } label: {
                        HStack(spacing: 7) {
                            Text(isLastInQueue ? "完成本轮" : "下一题")
                                .font(EditorialFonts.scaled(15, weight: .bold, scale: fontScale))
                            Image(systemName: isLastInQueue ? "checkmark.seal.fill" : "arrow.right")
                                .font(.caption.weight(.bold))
                                .accessibilityHidden(true)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(DuolingoTactileButtonStyle(kind: .reduction, foregroundColor: .white, cornerRadius: 14, lipHeight: 3.5))
                    .accessibilityIdentifier("dailyReviewNextCheckpointButton")
                } else if let chosen = selectedOptionIndex {
                    wrongFeedbackSection(quiz: quiz, chosenIndex: chosen, trimmedExplanation: trimmedExplanation)
                }
            }
            .frame(maxWidth: EditorialMetrics.proseFocusedWidth)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
        }
        .background {
            ZStack {
                palette.elevatedSurface
                dockTint
            }
            .ignoresSafeArea(edges: .bottom)
        }
    }

    private func solvedFeedbackSection(quiz: QuizQuestion, trimmedExplanation: String) -> some View {
        let feedback = CompanionVoice.quizSuccess(key: quiz.id, context: "这个概念检查点已经稳稳拿下了！")
        let needsExpandToggle = trimmedExplanation.count > 36

        return VStack(alignment: .leading, spacing: 6) {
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
                    onToggleExplanation()
                } label: {
                    HStack(spacing: 5) {
                        Text("解析").font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale)).foregroundStyle(palette.verified)
                        EditorialDisclosureChevron(isExpanded: showDockExplanation, tint: palette.verified)
                    }
                    .frame(minHeight: 30, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(showDockExplanation ? "收起完整解析" : "展开完整解析")
                .accessibilityIdentifier("dailyReviewCheckpointDockExplainToggle")
            }
        }
    }

    private func wrongFeedbackSection(quiz: QuizQuestion, chosenIndex: Int, trimmedExplanation: String) -> some View {
        let nudge = CompanionVoice.quizMiss(key: "\(quiz.id)-\(chosenIndex)")
        let hintLine = quiz.hint.trimmingCharacters(in: .whitespacesAndNewlines)
        let shortNudge = hintLine.isEmpty ? nudge.hint : hintLine

        return VStack(alignment: .leading, spacing: 6) {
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
                    onToggleExplanation()
                } label: {
                    HStack(spacing: 5) {
                        Text("解析").font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale)).foregroundStyle(palette.vermilion)
                        EditorialDisclosureChevron(isExpanded: showDockExplanation, tint: palette.vermilion)
                    }
                    .frame(minHeight: 30, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(showDockExplanation ? "收起解析" : "查看为什么")
                .accessibilityIdentifier("dailyReviewCheckpointDockWhyToggle")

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
    }
}
