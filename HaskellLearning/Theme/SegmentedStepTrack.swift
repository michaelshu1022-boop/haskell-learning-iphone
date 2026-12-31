import SwiftUI

// MARK: - Shared Segmented Step & Queue Track

/// Unified visual step/queue track used across Micro-Lesson sessions (3-segment bar),
/// Reduction Lab / Typed Holes (clickable step timeline), and Daily Review (colored queue bar).
/// Replaces duplicated `"步骤 X / Y"` / `"第 X / Y 步"` / multi-layer progress text.
public struct SegmentedStepTrack: View {
    public enum SegmentState: Sendable, Equatable {
        case pending
        case current
        case completed
        case attention
    }

    @Environment(\.editorialPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public let states: [SegmentState]
    public let barHeight: CGFloat
    public let spacing: CGFloat
    public let onSelectIndex: ((Int) -> Void)?
    public let accessibilityText: String

    public init(
        states: [SegmentState],
        barHeight: CGFloat = 6,
        spacing: CGFloat = 5,
        onSelectIndex: ((Int) -> Void)? = nil,
        accessibilityText: String
    ) {
        self.states = states
        self.barHeight = barHeight
        self.spacing = spacing
        self.onSelectIndex = onSelectIndex
        self.accessibilityText = accessibilityText
    }

    /// Convenience initializer for linear step flows (`0..<total`, active `currentIndex`).
    public init(
        totalSteps: Int,
        currentIndex: Int,
        completedIndices: Set<Int> = [],
        barHeight: CGFloat = 6,
        spacing: CGFloat = 5,
        onSelectIndex: ((Int) -> Void)? = nil,
        accessibilityText: String
    ) {
        let count = max(totalSteps, 1)
        let clampedCurrent = min(max(currentIndex, 0), count - 1)
        self.states = (0..<count).map { idx in
            if completedIndices.contains(idx) {
                return .completed
            }
            if idx == clampedCurrent {
                return .current
            }
            if idx < clampedCurrent {
                return .completed
            }
            return .pending
        }
        self.barHeight = barHeight
        self.spacing = spacing
        self.onSelectIndex = onSelectIndex
        self.accessibilityText = accessibilityText
    }

    private func fillColor(for state: SegmentState) -> Color {
        switch state {
        case .completed:
            return palette.jade
        case .current:
            return palette.accent
        case .attention:
            return palette.warn
        case .pending:
            return palette.hairline.opacity(palette.isDark ? 0.85 : 0.72)
        }
    }

    public var body: some View {
        HStack(spacing: spacing) {
            ForEach(Array(states.enumerated()), id: \.offset) { index, state in
                segmentView(index: index, state: state)
            }
        }
        .animation(
            reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.82),
            value: states
        )
        .accessibilityElement(children: onSelectIndex == nil ? .ignore : .contain)
        .accessibilityLabel(accessibilityText)
    }

    @ViewBuilder
    private func segmentView(index: Int, state: SegmentState) -> some View {
        let capsule = Capsule(style: .continuous)
            .fill(fillColor(for: state))
            .frame(height: state == .current ? barHeight + 1.5 : barHeight)
            .frame(maxWidth: .infinity)

        if let onSelectIndex {
            Button {
                StudioHaptics.selection()
                onSelectIndex(index)
            } label: {
                capsule
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("第 \(index + 1) 步")
        } else {
            capsule
        }
    }
}
