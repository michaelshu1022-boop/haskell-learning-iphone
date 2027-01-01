import SwiftUI

// MARK: - Reduction VoiceOver Custom Actions & Step Rotor

/// Attaches named VoiceOver custom actions for reduction transport without
/// changing visible chrome. Actions no-op when disabled by step bounds / mode.
struct ReductionTransportVoiceOverModifier: ViewModifier {
    let isAtFirstStep: Bool
    let isAtLastStep: Bool
    let isAutoPlaying: Bool
    let isPredictMode: Bool
    let onReset: () -> Void
    let onPrevious: () -> Void
    let onTogglePlay: () -> Void
    let onNext: () -> Void

    func body(content: Content) -> some View {
        content
            .accessibilityAction(named: Text("重置到第 1 步")) {
                onReset()
            }
            .accessibilityAction(named: Text("上一步")) {
                guard !isAtFirstStep else { return }
                onPrevious()
            }
            .accessibilityAction(named: Text(isPredictMode ? "跳过本步直接查看下一步" : "下一步")) {
                guard !isAtLastStep else { return }
                onNext()
            }
            .accessibilityAction(named: Text(isAutoPlaying ? "暂停自动演进" : "开始自动演进")) {
                guard !isPredictMode else { return }
                onTogglePlay()
            }
    }
}

extension View {
    func reductionTransportVoiceOverActions(
        isAtFirstStep: Bool,
        isAtLastStep: Bool,
        isAutoPlaying: Bool,
        isPredictMode: Bool,
        onReset: @escaping () -> Void,
        onPrevious: @escaping () -> Void,
        onTogglePlay: @escaping () -> Void,
        onNext: @escaping () -> Void
    ) -> some View {
        modifier(
            ReductionTransportVoiceOverModifier(
                isAtFirstStep: isAtFirstStep,
                isAtLastStep: isAtLastStep,
                isAutoPlaying: isAutoPlaying,
                isPredictMode: isPredictMode,
                onReset: onReset,
                onPrevious: onPrevious,
                onTogglePlay: onTogglePlay,
                onNext: onNext
            )
        )
    }
}

/// VoiceOver rotor that jumps among reduction steps.
/// When `hideRuleSpoiler` is true (predict-mode anti-spoiler), current and later
/// steps omit `step.rule` — matching the scrubber accessibility labels.
struct ReductionStepVoiceOverRotorModifier: ViewModifier {
    let steps: [PreparedReductionStep]
    let currentIndex: Int
    let hideRuleSpoiler: Bool
    let onJump: (Int) -> Void

    func body(content: Content) -> some View {
        content.accessibilityRotor("归约步骤") {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                let label = stepRotorLabel(index: index, step: step)
                AccessibilityRotorEntry(label, id: "reduction-step-\(index)", prepare: {
                    onJump(index)
                })
            }
        }
    }

    private func stepRotorLabel(index: Int, step: PreparedReductionStep) -> String {
        let marker = index == currentIndex ? "当前，" : ""
        // Mirror ReductionProgressScrubber: spoilers hide rule text for current+future steps.
        let spoilerHidesRule = hideRuleSpoiler && index >= currentIndex
        if spoilerHidesRule {
            return "\(marker)第 \(index + 1) 个状态"
        }
        let rule = step.rule.trimmingCharacters(in: .whitespacesAndNewlines)
        if rule.isEmpty {
            return "\(marker)第 \(index + 1) 步"
        }
        return "\(marker)第 \(index + 1) 步，\(rule)"
    }
}

extension View {
    func reductionStepVoiceOverRotor(
        steps: [PreparedReductionStep],
        currentIndex: Int,
        hideRuleSpoiler: Bool = false,
        onJump: @escaping (Int) -> Void
    ) -> some View {
        modifier(
            ReductionStepVoiceOverRotorModifier(
                steps: steps,
                currentIndex: currentIndex,
                hideRuleSpoiler: hideRuleSpoiler,
                onJump: onJump
            )
        )
    }
}
