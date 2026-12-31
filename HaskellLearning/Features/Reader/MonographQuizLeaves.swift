import SwiftUI

// MARK: - Brilliant.org Interwoven Active Checkpoint Subviews

/// Zero-`@Environment`, zero-`.animation` segmented progress track for scrolling Reader quiz rows.
struct ReaderSegmentedProgressStrip: View {
    let total: Int
    let completedIndices: Set<Int>
    let activeIndex: Int?
    let palette: EditorialPalette

    var body: some View {
        if total > 0 {
            HStack(spacing: total > 10 ? 3 : 4) {
                ForEach(0..<total, id: \.self) { index in
                    let isCompleted = completedIndices.contains(index)
                    let isActive = activeIndex == index
                    let fill: Color = isCompleted
                        ? palette.jade
                        : (isActive ? palette.accent.opacity(0.65) : palette.hairline)
                    Capsule(style: .continuous)
                        .fill(fill)
                        .frame(maxWidth: .infinity)
                        .frame(height: isActive ? 6 : 5)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("分段学习进度")
        }
    }
}

struct MonographQuizzesHeaderView: View {
    let header: PreparedQuizHeader

    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    init(header: PreparedQuizHeader) {
        self.header = header
    }

    private var solvedIndices: Set<Int> {
        var result: Set<Int> = []
        for (idx, quizId) in header.chapterQuizIds.enumerated() {
            let expected = header.quizAnswerMap[quizId]
            if store.isCheckpointSolved(quizId) || (expected != nil && store.quizAnswers[quizId] == expected) {
                result.insert(idx)
            }
        }
        return result
    }

    var body: some View {
        let total = max(header.chapterQuizIds.count, header.quizAnswerMap.count)
        let solved = solvedIndices

        VStack(alignment: .leading, spacing: 12) {
            HairlineDivider(structural: true)

            HStack(alignment: .firstTextBaseline, spacing: 10) {
                if horizontalSizeClass != .compact {
                    Text("测")
                        .font(EditorialFonts.scaled(13, weight: .semibold, design: .serif, scale: fontScale))
                        .foregroundStyle(palette.ink)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(palette.linen, in: RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                                .strokeBorder(palette.hairline, lineWidth: 0.5)
                        )
                        .accessibilityHidden(true)
                }

                Text(header.hasInlinePreCheckpoint ? "终章精通检验" : "随堂概念检验")
                    .font(EditorialFonts.scaledHeading(fontScale))
                    .foregroundStyle(palette.ink)

                Spacer(minLength: 8)

                Text(horizontalSizeClass == .compact ? "\(solved.count) / \(total)" : "已掌握 \(solved.count) / \(total)")
                    .font(EditorialFonts.scaledCode(12, weight: .semibold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(solved.count == total ? palette.jade : palette.accent)
                    .accessibilityLabel("已掌握 \(solved.count) / \(total)")
            }

            if horizontalSizeClass == .compact && total > 0 {
                DuolingoSpecularProgressBar(
                    progress: Double(solved.count) / Double(max(total, 1)),
                    fillColor: solved.count == total
                        ? palette.jade
                        : DuolingoTactileIconKind.reader.faceColor,
                    trackColor: palette.linen,
                    height: 7
                )
            } else {
                ReaderSegmentedProgressStrip(
                    total: total,
                    completedIndices: solved,
                    activeIndex: nil,
                    palette: palette
                )
            }
        }
    }
}

struct MonographQuizHeaderLeaf: View {
    let quiz: PreparedQuiz
    let solved: Bool
    let showSolveFlourish: Bool
    let lastAttemptWasWrong: Bool
    let solvedIndices: Set<Int>
    let totalCheckpoints: Int
    let fontScale: ReaderFontScale
    let palette: EditorialPalette
    let legibilityWeight: LegibilityWeight?

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    init(
        quiz: PreparedQuiz, solved: Bool, showSolveFlourish: Bool, lastAttemptWasWrong: Bool,
        solvedIndices: Set<Int>, totalCheckpoints: Int, fontScale: ReaderFontScale,
        palette: EditorialPalette, legibilityWeight: LegibilityWeight?
    ) {
        self.quiz = quiz; self.solved = solved; self.showSolveFlourish = showSolveFlourish
        self.lastAttemptWasWrong = lastAttemptWasWrong; self.solvedIndices = solvedIndices
        self.totalCheckpoints = totalCheckpoints; self.fontScale = fontScale
        self.palette = palette; self.legibilityWeight = legibilityWeight
    }

    var body: some View {
        if horizontalSizeClass == .compact {
            compactHeader
        } else {
            regularHeader
        }
    }

    private var compactHeader: some View {
        let dotSize: CGFloat = totalCheckpoints > 8 ? 5.5 : 7
        return HStack(alignment: .center, spacing: 8) {
            if quiz.isInlinePulse {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(solved ? palette.jade : palette.accent)
                    .accessibilityHidden(true)
            }
            HStack(spacing: totalCheckpoints > 8 ? 4 : 5.5) {
                ForEach(0..<totalCheckpoints, id: \.self) { index in
                    let isDone = solvedIndices.contains(index)
                    let isCurrent = index == quiz.quizIndex
                    let tone: Color = isDone ? palette.jade : (isCurrent ? palette.accent : palette.mutedInk.opacity(0.42))
                    let d = isCurrent ? dotSize + 1.5 : dotSize
                    Circle()
                        .fill(isDone ? palette.jade : (isCurrent ? palette.accent : .clear))
                        .overlay(Circle().strokeBorder(tone, lineWidth: 1.15))
                        .frame(width: d, height: d)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(quiz.isInlinePulse ? "主动检查点" : "检查点") 第 \(quiz.quizIndex + 1) / \(totalCheckpoints) 题，已掌握 \(solvedIndices.count) 题")

            Spacer(minLength: 8)

            if solved {
                if showSolveFlourish {
                    StudioVerificationLottieBadge(size: 24).frame(width: 20, height: 20)
                } else {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.jade)
                        .accessibilityLabel("已掌握")
                }
            } else if lastAttemptWasWrong {
                Image(systemName: "lightbulb.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.vermilion)
                    .accessibilityLabel("可查看提示再试")
            }
        }
    }

    private var regularHeader: some View {
        let leadFg: Color = solved ? palette.jade : (quiz.isInlinePulse ? palette.accent : palette.ink)
        let leadBg: Color = solved ? palette.jadeTint : (quiz.isInlinePulse ? palette.accentTint : palette.linen)
        let leadBorder: Color = (quiz.isInlinePulse || solved) ? .clear : palette.hairline
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 8) {
                HStack(spacing: 5) {
                    if quiz.isInlinePulse {
                        Image(systemName: "bolt.fill").font(.system(size: 10.5, weight: .semibold)).accessibilityHidden(true)
                    }
                    Text(quiz.isInlinePulse ? "主动检查点" : "检查点")
                        .font(EditorialFonts.scaled(11.5, weight: EditorialFonts.weight(for: legibilityWeight, regular: .semibold, bold: .bold), scale: fontScale))
                }
                .foregroundStyle(leadFg)
                .padding(.horizontal, quiz.isInlinePulse ? 9 : 8)
                .padding(.vertical, quiz.isInlinePulse ? 4 : 3.5)
                .background(Capsule().fill(leadBg))
                .overlay(Capsule().strokeBorder(leadBorder, lineWidth: 0.5))

                Text("\(quiz.quizIndex + 1) / \(totalCheckpoints)")
                    .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale).monospacedDigit())
                    .foregroundStyle(palette.mutedInk)
                Spacer(minLength: 8)

                if solved || lastAttemptWasWrong {
                    HStack(spacing: 4) {
                        if solved && showSolveFlourish {
                            StudioVerificationLottieBadge(size: 26).frame(width: 18, height: 18)
                        } else {
                            Image(systemName: solved ? "checkmark.seal.fill" : "lightbulb.fill").font(.caption2).accessibilityHidden(true)
                        }
                        Text(solved ? "稳过" : "再试一发")
                            .font(lastAttemptWasWrong && !solved
                                ? EditorialFonts.scaled(11, weight: .semibold, scale: fontScale)
                                : EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale))
                    }
                    .foregroundStyle(solved ? palette.jade : palette.vermilion)
                    .padding(.horizontal, 9).padding(.vertical, 4)
                    .background(Capsule().fill(solved ? palette.jadeTint : palette.vermilionTint))
                }
            }
            ReaderSegmentedProgressStrip(total: totalCheckpoints, completedIndices: solvedIndices, activeIndex: quiz.quizIndex, palette: palette)
        }
    }
}

struct MonographQuizOptionRow: View {
    let option: PreparedQuizOption
    let solved: Bool
    let isOptionCorrect: Bool
    let wasTriedWrong: Bool
    let shakeTrigger: Int
    let fontScale: ReaderFontScale
    let palette: EditorialPalette
    let onTap: () -> Void

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    init(
        option: PreparedQuizOption, solved: Bool, isOptionCorrect: Bool, wasTriedWrong: Bool,
        shakeTrigger: Int, fontScale: ReaderFontScale, palette: EditorialPalette, onTap: @escaping () -> Void
    ) {
        self.option = option; self.solved = solved; self.isOptionCorrect = isOptionCorrect
        self.wasTriedWrong = wasTriedWrong; self.shakeTrigger = shakeTrigger
        self.fontScale = fontScale; self.palette = palette; self.onTap = onTap
    }

    var body: some View {
        let isCompactWidth = horizontalSizeClass == .compact
        let showAsMasteredCorrect = solved && isOptionCorrect
        let isDimmedAfterSolve = solved && !isOptionCorrect
        let strokeColor: Color = showAsMasteredCorrect ? palette.jade.opacity(0.75) : (wasTriedWrong ? palette.vermilion.opacity(0.55) : palette.hairline)
        let fillColor: Color = showAsMasteredCorrect ? palette.jadeTint : (wasTriedWrong ? palette.vermilionTint : palette.canvas)
        let badgeBg: Color = showAsMasteredCorrect ? palette.jade : (wasTriedWrong ? palette.vermilion : palette.linen)
        let badgeFg: Color = (showAsMasteredCorrect || wasTriedWrong) ? palette.accentForeground : palette.secondaryInk
        let rowShape = RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
        let badgeShape = RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)

        Button(action: onTap) {
            HStack(alignment: .center, spacing: 12) {
                Group {
                    if isCompactWidth && wasTriedWrong {
                        Image(systemName: "xmark").font(.system(size: 11.5, weight: .bold))
                    } else {
                        Text(option.letter).font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale))
                    }
                }
                .foregroundStyle(badgeFg)
                .frame(width: 26, height: 26)
                .background(badgeBg, in: badgeShape)
                .accessibilityHidden(true)

                if !solved && !wasTriedWrong {
                    MonographProseSurfaceRepresentable(surface: option.surface).equatable().frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Text(option.text)
                        .font(EditorialFonts.scaledCaption(fontScale))
                        .foregroundStyle(isDimmedAfterSolve ? palette.mutedInk : (wasTriedWrong ? palette.secondaryInk : palette.ink))
                        .lineSpacing(4.5 * fontScale.scaleMultiplier)
                }
                Spacer(minLength: 8)

                if showAsMasteredCorrect {
                    Image(systemName: "checkmark.circle.fill").font(.body).foregroundStyle(palette.jade).accessibilityHidden(true)
                } else if wasTriedWrong && !isCompactWidth {
                    Text("差一点").font(EditorialFonts.scaled(11, weight: .medium, scale: fontScale)).foregroundStyle(palette.vermilion).lineLimit(1)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
            .background(fillColor, in: rowShape)
            .overlay(rowShape.strokeBorder(strokeColor, lineWidth: (showAsMasteredCorrect || wasTriedWrong) ? 1.25 : 0.6))
            .contentShape(rowShape)
        }
        .buttonStyle(StudioLiteTactileButtonStyle(pressedScale: 0.985, pressedOpacity: 0.90))
        .editorialShake(trigger: shakeTrigger, amplitude: 7)
        .disabled(solved)
        .accessibilityLabel("选项 \(option.letter)：\(option.rawText)" + (showAsMasteredCorrect ? "，正确答案" : (wasTriedWrong ? "，已尝试，可查看引导再选" : "")))
        .accessibilityAddTraits(showAsMasteredCorrect ? .isSelected : [])
    }
}

struct MonographQuizHintLeaf: View {
    let hint: AttributedString
    let lastAttemptWasWrong: Bool
    let fontScale: ReaderFontScale
    let palette: EditorialPalette

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    init(hint: AttributedString, lastAttemptWasWrong: Bool, fontScale: ReaderFontScale, palette: EditorialPalette) {
        self.hint = hint; self.lastAttemptWasWrong = lastAttemptWasWrong; self.fontScale = fontScale; self.palette = palette
    }

    var body: some View {
        let isCompactWidth = horizontalSizeClass == .compact
        let hintText = Text(hint)
            .font(EditorialFonts.scaledFootnote(fontScale))
            .foregroundStyle(palette.ink)
            .lineSpacing(5.5 * fontScale.scaleMultiplier)

        Group {
            if isCompactWidth {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "lightbulb.fill").font(.caption).foregroundStyle(palette.accent).padding(.top, 3).accessibilityHidden(true)
                    hintText
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("思路提示：\(String(hint.characters))")
            } else {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 5) {
                        Image(systemName: "lightbulb.fill").font(.caption).foregroundStyle(palette.accent).accessibilityHidden(true)
                        Text("思路提示").font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale)).foregroundStyle(palette.accent)
                    }
                    hintText
                }
            }
        }
        .padding(.leading, 13.5)
        .overlay(alignment: .leading) { Rectangle().fill(palette.accent).frame(width: 2.5).accessibilityHidden(true) }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous).fill(palette.accentTint))
        .padding(.top, 14)
        .transition(.opacity)
    }
}

struct MonographQuizDebriefLeaf: View {
    let quiz: PreparedQuiz
    let showSolveFlourish: Bool
    let fontScale: ReaderFontScale
    let palette: EditorialPalette
    let actionRouter: ReaderBlockActionRouter

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    init(
        quiz: PreparedQuiz, showSolveFlourish: Bool = false, fontScale: ReaderFontScale,
        palette: EditorialPalette, actionRouter: ReaderBlockActionRouter
    ) {
        self.quiz = quiz; self.showSolveFlourish = showSolveFlourish; self.fontScale = fontScale
        self.palette = palette; self.actionRouter = actionRouter
    }

    private var compactNextLabel: String {
        guard let raw = quiz.nextScrollLabel?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty, raw != "继续下一节", raw != "接着啃下一节" else { return "下一节" }
        return raw
    }

    var body: some View {
        let debriefShape = RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    if showSolveFlourish {
                        StudioVerificationLottieBadge(size: 26).frame(width: 22, height: 22)
                    } else {
                        Image(systemName: "checkmark.seal.fill").font(.caption).accessibilityHidden(true)
                    }
                    Text(CompanionVoice.quizSuccess(key: quiz.quizId, context: "").title)
                        .font(EditorialFonts.scaled(14.5, weight: .semibold, scale: fontScale))
                }
                .foregroundStyle(palette.jade)

                Text(quiz.explanation)
                    .font(EditorialFonts.scaledCaption(fontScale))
                    .foregroundStyle(palette.ink)
                    .lineSpacing(6 * fontScale.scaleMultiplier)
            }
            .padding(.leading, 14.5)
            .overlay(alignment: .leading) { Rectangle().fill(palette.jade).frame(width: 3).accessibilityHidden(true) }
            .padding(.horizontal, 16).padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(debriefShape.fill(palette.jadeTint))
            .overlay(debriefShape.strokeBorder(palette.jade.opacity(0.28), lineWidth: 0.75))

            if let nextAnchor = quiz.nextScrollAnchorId {
                if horizontalSizeClass == .compact {
                    Button {
                        StudioHaptics.tap()
                        actionRouter.scrollToAnchor(chapterId: quiz.chapterId, anchorId: nextAnchor)
                    } label: {
                        HStack(spacing: 5) {
                            Text(compactNextLabel).font(EditorialFonts.scaled(14, weight: .semibold, scale: fontScale))
                            Image(systemName: "arrow.down").font(.caption.weight(.bold)).accessibilityHidden(true)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(DuolingoTactileButtonStyle(kind: .reader, compact: true))
                    .accessibilityLabel(quiz.nextScrollLabel ?? "继续阅读下一节")
                } else {
                    HStack {
                        Spacer()
                        Button {
                            StudioHaptics.tap()
                            actionRouter.scrollToAnchor(chapterId: quiz.chapterId, anchorId: nextAnchor)
                        } label: {
                            HStack(spacing: 6) {
                                Text(quiz.nextScrollLabel ?? "继续下一节")
                                Image(systemName: "arrow.down").font(.caption.weight(.semibold)).accessibilityHidden(true)
                            }
                        }
                        .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
                        .accessibilityLabel(quiz.nextScrollLabel ?? "继续阅读下一节")
                    }
                }
            }
        }
        .padding(.top, 14)
        .transition(.opacity)
    }
}
