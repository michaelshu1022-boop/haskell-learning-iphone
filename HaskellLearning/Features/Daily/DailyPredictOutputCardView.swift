import Foundation
import SwiftUI

/// Step-2 light drill: guess the output (or a short conceptual check with the same chrome).
struct DailyPredictOutputCardView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let drill: SectionDrill
    let estimatedMinutes: Int
    @Binding var selectedOptionIndex: Int?
    @Binding var verifiedOptionIndex: Int?
    let isSolved: Bool
    let wrongShake: CGFloat

    internal init(
        drill: SectionDrill,
        estimatedMinutes: Int,
        selectedOptionIndex: Binding<Int?>,
        verifiedOptionIndex: Binding<Int?>,
        isSolved: Bool,
        wrongShake: CGFloat
    ) {
        self.drill = drill
        self.estimatedMinutes = estimatedMinutes
        self._selectedOptionIndex = selectedOptionIndex
        self._verifiedOptionIndex = verifiedOptionIndex
        self.isSolved = isSolved
        self.wrongShake = wrongShake
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MicroLessonRhythm.stageSpacing) {
            VStack(alignment: .leading, spacing: MicroLessonRhythm.compactSpacing) {
                EditorialInlineText(
                    drill.title?.nilIfBlank ?? "先猜输出",
                    font: MicroLessonTypography.title(scale: fontScale, serif: true),
                    color: palette.ink,
                    codePointSize: fontScale.scaledCodePoints(19),
                    lineSpacing: MicroLessonTypography.titleLineSpacing(for: fontScale),
                    showCodeBackground: false,
                    scalesWithEnvironment: false
                )

                Text("先猜输出 · 约 \(estimatedMinutes) 分钟")
                    .font(MicroLessonTypography.metaCode(scale: fontScale))
                    .foregroundStyle(palette.mutedInk)
            }

            EditorialInlineText(
                drill.prompt,
                font: MicroLessonTypography.subheading(scale: fontScale),
                color: palette.ink,
                codePointSize: fontScale.scaledCodePoints(14.5),
                lineSpacing: MicroLessonTypography.compactBodyLineSpacing(for: fontScale),
                scalesWithEnvironment: false
            )

            if let code = drill.code?.nilIfBlank {
                Text(HaskellSyntaxHighlighter.highlight(code))
                    .font(EditorialFonts.scaledCode(13.5, weight: .medium, scale: fontScale))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(MicroLessonRhythm.surfacePadding)
                    .microLessonTintedSurface(
                        palette: palette,
                        tint: palette.codeWell,
                        border: isSolved ? palette.verified.opacity(palette.isDark ? 0.55 : 0.45) : nil,
                        cornerRadius: StudioRadius.md
                    )
                    .accessibilityLabel("题目代码")
            }

            VStack(spacing: MicroLessonRhythm.compactSpacing) {
                ForEach(drill.displayOptions) { option in
                    optionRow(option)
                }
            }
            .modifier(EditorialShakeEffect(animatableData: wrongShake))

            if let verified = verifiedOptionIndex {
                feedbackCallout(for: verified)
            }
        }
    }

    @ViewBuilder
    private func optionRow(_ option: DisplayedQuizOption) -> some View {
        let idx = option.originalIndex
        let isChosen = selectedOptionIndex == idx
        let isCorrect = idx == drill.correctIndex
        let showVerdict = verifiedOptionIndex == idx
        let fillColor: Color = {
            guard showVerdict || (isChosen && isSolved) else { return palette.canvas }
            return isCorrect ? palette.verifiedTint : palette.faultTint
        }()
        let borderColor: Color = {
            guard showVerdict || (isChosen && isSolved) else {
                return palette.hairline.opacity(palette.isDark ? 0.92 : 0.78)
            }
            return isCorrect ? palette.verified : palette.vermilion
        }()
        let badgeFill: Color = {
            guard showVerdict || (isChosen && isSolved) else { return palette.folio }
            return isCorrect ? palette.verified : palette.vermilion
        }()
        let badgeInk: Color = (showVerdict || (isChosen && isSolved)) ? .white : palette.secondaryInk

        Button {
            guard !isSolved else { return }
            EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                selectedOptionIndex = idx
            }
            StudioHaptics.selection()
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Text(option.label)
                    .font(MicroLessonTypography.metaCode(scale: fontScale))
                    .foregroundStyle(badgeInk)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(badgeFill))

                EditorialInlineText(
                    option.text,
                    font: MicroLessonTypography.compactBody(scale: fontScale),
                    color: palette.ink,
                    codePointSize: fontScale.scaledCodePoints(13.5),
                    lineSpacing: MicroLessonTypography.compactBodyLineSpacing(for: fontScale),
                    scalesWithEnvironment: false
                )
                .frame(maxWidth: .infinity, alignment: .leading)

                if showVerdict {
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
                            .strokeBorder(borderColor, lineWidth: showVerdict || (isChosen && isSolved) ? 1.4 : 0.85)
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isSolved)
        .accessibilityLabel("选项 \(option.label)：\(option.text.withoutInlineCodeMarks)")
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .accessibilityIdentifier("dailyPredictOption-\(idx)")
    }

    @ViewBuilder
    private func feedbackCallout(for index: Int) -> some View {
        let correct = index == drill.correctIndex
        let note = drill.optionNote(at: index).trimmingCharacters(in: .whitespacesAndNewlines)
        let body: String = {
            if correct {
                return drill.explanation?.nilIfBlank ?? "对上了。对照代码再默念一遍会更稳。"
            }
            return note.isEmpty ? "还不是这句的结果。再对照代码看一眼。" : note
        }()

        VStack(alignment: .leading, spacing: 6) {
            Text(correct ? "答对了" : "还差一点")
                .font(MicroLessonTypography.meta(scale: fontScale))
                .foregroundStyle(correct ? palette.verified : palette.vermilion)
            EditorialInlineText(
                body,
                font: MicroLessonTypography.compactBody(scale: fontScale),
                color: palette.secondaryInk,
                codePointSize: fontScale.scaledCodePoints(13),
                lineSpacing: MicroLessonTypography.compactBodyLineSpacing(for: fontScale),
                scalesWithEnvironment: false
            )
        }
        .padding(MicroLessonRhythm.surfacePadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .microLessonTintedSurface(
            palette: palette,
            tint: correct ? palette.verifiedTint : palette.faultTint,
            border: (correct ? palette.verified : palette.vermilion).opacity(palette.isDark ? 0.55 : 0.4),
            cornerRadius: StudioRadius.md
        )
        .accessibilityIdentifier("dailyPredictFeedback")
    }
}

private extension String {
    var nilIfBlank: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
