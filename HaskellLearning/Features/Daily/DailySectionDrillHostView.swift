import Foundation
import SwiftUI

/// Owns Step-2 chrome for `predictOutput` / `orderSteps` so `DailyPracticeStepView` stays wiring-only.
struct DailySectionDrillHostView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    let drill: SectionDrill
    let kind: DailyPracticeKind
    let estimatedMinutes: Int
    let onSolved: () -> Void
    let onComplete: () -> Void
    let onOpenReader: () -> Void

    @State private var selectedOptionIndex: Int?
    @State private var verifiedOptionIndex: Int?
    @State private var predictSolved = false
    @State private var predictWrongShake: CGFloat = 0

    @State private var orderedIndices: [Int] = []
    @State private var orderSolved = false
    @State private var orderWrongFeedback = false
    @State private var orderWrongShake: CGFloat = 0

    private var isRegularWidth: Bool {
        horizontalSizeClass == .regular
    }

    private var isSolved: Bool {
        switch kind {
        case .predictOutput: return predictSolved
        case .orderSteps: return orderSolved
        case .reduction, .typedHole: return true
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: MicroLessonRhythm.stageSpacing) {
                    header

                    switch kind {
                    case .predictOutput:
                        DailyPredictOutputCardView(
                            drill: drill,
                            estimatedMinutes: estimatedMinutes,
                            selectedOptionIndex: $selectedOptionIndex,
                            verifiedOptionIndex: $verifiedOptionIndex,
                            isSolved: predictSolved,
                            wrongShake: predictWrongShake
                        )
                    case .orderSteps:
                        DailyOrderStepsCardView(
                            drill: drill,
                            estimatedMinutes: estimatedMinutes,
                            orderedIndices: $orderedIndices,
                            isSolved: orderSolved,
                            showWrongFeedback: orderWrongFeedback,
                            wrongShake: orderWrongShake
                        )
                    case .reduction, .typedHole:
                        EmptyView()
                    }

                    Button {
                        StudioHaptics.selection()
                        onOpenReader()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "book")
                                .font(.caption.weight(.semibold))
                                .accessibilityHidden(true)
                            Text(isRegularWidth ? "打开本节精读" : "本节精读")
                                .font(MicroLessonTypography.meta(scale: fontScale))
                            Image(systemName: "arrow.up.right")
                                .font(.caption2.weight(.bold))
                                .accessibilityHidden(true)
                        }
                        .foregroundStyle(palette.secondaryInk)
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("打开本节精读")
                }
                .dailyAdaptiveColumn(isRegular: isRegularWidth)
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
            }

            pinnedBottomBar
        }
        .onAppear {
            if orderedIndices.isEmpty, kind == .orderSteps {
                orderedIndices = drill.scrambledStepIndices
            }
        }
    }

    private var header: some View {
        let modeTitle = kind.title
        let headerMeta = isRegularWidth
            ? "\(modeTitle) · 约 \(estimatedMinutes) 分钟"
            : modeTitle

        return Text(headerMeta)
            .font(MicroLessonTypography.metaCode(scale: fontScale))
            .foregroundStyle(palette.mutedInk)
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .accessibilityLabel("步骤 2，\(modeTitle)，约 \(estimatedMinutes) 分钟")
    }

    private var pinnedBottomBar: some View {
        VStack(spacing: 0) {
            HairlineDivider(structural: true)

            Button {
                handlePrimaryCTA()
            } label: {
                HStack(spacing: 7) {
                    Text(primaryLabel)
                        .font(EditorialFonts.scaled(15, weight: .bold, scale: fontScale))
                    Image(systemName: isSolved ? "arrow.right" : "checkmark")
                        .font(.caption.weight(.bold))
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(
                DuolingoTactileButtonStyle(
                    kind: isSolved ? .reduction : .workshop,
                    foregroundColor: .white,
                    cornerRadius: 14,
                    lipHeight: 3.5
                )
            )
            .disabled(!isSolved && kind == .predictOutput && selectedOptionIndex == nil)
            .accessibilityLabel(primaryAccessibilityLabel)
            .accessibilityIdentifier("dailyPracticeDrillCTA")
            .dailyAdaptiveColumn(isRegular: isRegularWidth)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .background(palette.elevatedSurface.ignoresSafeArea(edges: .bottom))
    }

    private var primaryLabel: String {
        if isSolved {
            return isRegularWidth ? "走起，看看速查对照" : "下一步"
        }
        switch kind {
        case .predictOutput:
            return isRegularWidth ? "核对答案" : "核对"
        case .orderSteps:
            return isRegularWidth ? "检查顺序" : "检查"
        case .reduction, .typedHole:
            return "下一步"
        }
    }

    private var primaryAccessibilityLabel: String {
        if isSolved { return "已完成练习，进入下一步速查对照" }
        switch kind {
        case .predictOutput: return "核对所选输出"
        case .orderSteps: return "检查步骤顺序"
        case .reduction, .typedHole: return "继续下一步"
        }
    }

    private func handlePrimaryCTA() {
        if isSolved {
            StudioHaptics.impact()
            onComplete()
            return
        }

        switch kind {
        case .predictOutput:
            guard let chosen = selectedOptionIndex else { return }
            verifiedOptionIndex = chosen
            if chosen == drill.correctIndex {
                predictSolved = true
                onSolved()
                StudioHaptics.success()
            } else {
                StudioHaptics.softError()
                if !reduceMotion {
                    withAnimation(EditorialMotion.gentleShake) {
                        predictWrongShake += 1
                    }
                }
            }
        case .orderSteps:
            let expected = Array(0..<drill.steps.count)
            if orderedIndices == expected {
                orderSolved = true
                orderWrongFeedback = false
                onSolved()
                StudioHaptics.success()
            } else {
                orderWrongFeedback = true
                StudioHaptics.softError()
                if !reduceMotion {
                    withAnimation(EditorialMotion.gentleShake) {
                        orderWrongShake += 1
                    }
                }
            }
        case .reduction, .typedHole:
            onComplete()
        }
    }
}
