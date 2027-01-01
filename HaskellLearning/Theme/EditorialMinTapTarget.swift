import SwiftUI

// MARK: - Minimum 44pt Hit Target

/// Expands the interactive hit / accessibility frame to at least
/// `EditorialMetrics.minTapTarget` while keeping the visible glyph size unchanged.
///
/// Apply after the visual `.frame(...)` of icon / chip / close buttons.
/// Dense docks should keep modest spacing so the larger hit boxes do not
/// overlap primary CTAs; this modifier intentionally grows the layout slot
/// (SwiftUI reports AX frames from layout, which is what Simulator axe measures).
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
    /// Guarantee a ≥44×44pt tap / accessibility target around an already-sized visual control.
    func editorialMinTapTarget(alignment: Alignment = .center) -> some View {
        modifier(EditorialMinTapTargetModifier(alignment: alignment))
    }
}
