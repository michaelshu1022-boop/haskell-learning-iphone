import Foundation
import SwiftUI

/// Step-2 light drill: put derivation steps into the right order.
struct DailyOrderStepsCardView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let drill: SectionDrill
    let estimatedMinutes: Int
    @Binding var orderedIndices: [Int]
    let isSolved: Bool
    let showWrongFeedback: Bool
    let wrongShake: CGFloat

    internal init(
        drill: SectionDrill,
        estimatedMinutes: Int,
        orderedIndices: Binding<[Int]>,
        isSolved: Bool,
        showWrongFeedback: Bool,
        wrongShake: CGFloat
    ) {
        self.drill = drill
        self.estimatedMinutes = estimatedMinutes
        self._orderedIndices = orderedIndices
        self.isSolved = isSolved
        self.showWrongFeedback = showWrongFeedback
        self.wrongShake = wrongShake
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MicroLessonRhythm.stageSpacing) {
            VStack(alignment: .leading, spacing: MicroLessonRhythm.compactSpacing) {
                EditorialInlineText(
                    drill.title?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty ?? "把步骤排好序",
                    font: MicroLessonTypography.title(scale: fontScale, serif: true),
                    color: palette.ink,
                    codePointSize: fontScale.scaledCodePoints(19),
                    lineSpacing: MicroLessonTypography.titleLineSpacing(for: fontScale),
                    showCodeBackground: false,
                    scalesWithEnvironment: false
                )

                Text("排好序 · 约 \(estimatedMinutes) 分钟")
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

            VStack(spacing: MicroLessonRhythm.compactSpacing) {
                ForEach(Array(orderedIndices.enumerated()), id: \.offset) { displayPosition, stepIndex in
                    stepRow(displayPosition: displayPosition, stepIndex: stepIndex)
                }
            }
            .modifier(EditorialShakeEffect(animatableData: wrongShake))

            if isSolved || showWrongFeedback {
                feedbackCallout
            }
        }
        .onAppear {
            if orderedIndices.isEmpty {
                orderedIndices = drill.scrambledStepIndices
            }
        }
    }

    @ViewBuilder
    private func stepRow(displayPosition: Int, stepIndex: Int) -> some View {
        let step = drill.steps[stepIndex]
        let border: Color = {
            if isSolved { return palette.verified.opacity(palette.isDark ? 0.55 : 0.4) }
            if showWrongFeedback { return palette.vermilion.opacity(palette.isDark ? 0.55 : 0.4) }
            return palette.hairline.opacity(palette.isDark ? 0.92 : 0.78)
        }()

        HStack(alignment: .top, spacing: 10) {
            Text("\(displayPosition + 1)")
                .font(MicroLessonTypography.metaCode(scale: fontScale))
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(Circle().fill(isSolved ? palette.verified : DuolingoTactileIconKind.workshop.faceColor))

            VStack(alignment: .leading, spacing: 4) {
                Text(HaskellSyntaxHighlighter.highlight(step.expression))
                    .font(EditorialFonts.scaledCode(13.5, weight: .medium, scale: fontScale))
                    .frame(maxWidth: .infinity, alignment: .leading)
                if !step.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    EditorialInlineText(
                        step.note,
                        font: MicroLessonTypography.compactBody(scale: fontScale),
                        color: palette.secondaryInk,
                        codePointSize: fontScale.scaledCodePoints(12.5),
                        lineSpacing: MicroLessonTypography.compactBodyLineSpacing(for: fontScale),
                        scalesWithEnvironment: false
                    )
                }
            }

            if !isSolved {
                VStack(spacing: 4) {
                    moveButton(systemName: "chevron.up", disabled: displayPosition == 0) {
                        moveStep(from: displayPosition, by: -1)
                    }
                    moveButton(systemName: "chevron.down", disabled: displayPosition >= orderedIndices.count - 1) {
                        moveStep(from: displayPosition, by: 1)
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(palette.canvas)
                .overlay(
                    RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                        .strokeBorder(border, lineWidth: isSolved || showWrongFeedback ? 1.4 : 0.85)
                )
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("第 \(displayPosition + 1) 步：\(step.expression)")
        .accessibilityIdentifier("dailyOrderStep-\(displayPosition)")
    }

    private func moveButton(systemName: String, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.caption.weight(.bold))
                .foregroundStyle(disabled ? palette.mutedInk.opacity(0.45) : palette.secondaryInk)
                .frame(width: EditorialMetrics.minTapTarget - 8, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled || isSolved)
        .accessibilityLabel(systemName == "chevron.up" ? "上移一步" : "下移一步")
    }

    private func moveStep(from index: Int, by delta: Int) {
        let destination = index + delta
        guard orderedIndices.indices.contains(index), orderedIndices.indices.contains(destination) else { return }
        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
            orderedIndices.swapAt(index, destination)
        }
        StudioHaptics.selection()
    }

    private var feedbackCallout: some View {
        let body = isSolved
            ? (drill.explanation?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
                ?? "顺序对了。顺着箭头再走一遍，印象会更深。")
            : "顺序还没对上。看看哪一步其实更早发生，再调一下。"

        return VStack(alignment: .leading, spacing: 6) {
            Text(isSolved ? "顺序正确" : "再排一次")
                .font(MicroLessonTypography.meta(scale: fontScale))
                .foregroundStyle(isSolved ? palette.verified : palette.vermilion)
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
            tint: isSolved ? palette.verifiedTint : palette.faultTint,
            border: (isSolved ? palette.verified : palette.vermilion).opacity(palette.isDark ? 0.55 : 0.4),
            cornerRadius: StudioRadius.md
        )
        .accessibilityIdentifier("dailyOrderFeedback")
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
