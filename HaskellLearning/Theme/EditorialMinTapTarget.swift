import SwiftUI

// MARK: - Minimum 44pt Hit Target

/// Expands the interactive hit box to `EditorialMetrics.minTapTarget` without forcing
/// the visible glyph to grow. Apply after the visual `.frame(...)` of icon/close buttons.
struct EditorialMinTapTargetModifier: ViewModifier {
    var alignment: Alignment = .center

    func body(content: Content) -> some View {
        content
            .frame(
                minWidth: EditorialMetrics.minTapTarget,
                minHeight: EditorialMetrics.minTapTarget,
                alignment: alignment
            )
            .contentShape(Rectangle())
    }
}

extension View {
    /// Guarantee a ≥44×44pt tap target around an already-sized visual control.
    func editorialMinTapTarget(alignment: Alignment = .center) -> some View {
        modifier(EditorialMinTapTargetModifier(alignment: alignment))
    }
}
