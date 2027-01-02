import SwiftUI

// MARK: - Minimum 44pt Hit Target

/// Expands the interactive hit / accessibility frame to at least
/// `EditorialMetrics.minTapTarget` on **both** axes while keeping the visible
/// glyph size unchanged. Use for standalone icon / close / chip buttons.
///
/// Do **not** use on dense equal-width horizontal segment rails (chapter progress
/// dots, multi-section scrubbers): forcing `minWidth: 44` per segment overflows
/// iPhone portrait when a chapter has ~10 sections. Prefer
/// `editorialMinTapHeight()` there so width stays a flexible share and hits
/// do not steal from neighbors.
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

/// Height-only ≥44pt hit expansion for dense horizontal segment strips.
/// Width remains whatever the parent proposes (`maxWidth: .infinity` share),
/// so ten sections still fit beside a progress capsule on a 375–402pt phone.
struct EditorialMinTapHeightModifier: ViewModifier {
    var alignment: Alignment = .center

    func body(content: Content) -> some View {
        content
            .frame(minHeight: EditorialMetrics.minTapTarget, alignment: alignment)
            .contentShape(Rectangle())
    }
}

extension View {
    /// Guarantee a ≥44×44pt tap / accessibility target around an already-sized visual control.
    func editorialMinTapTarget(alignment: Alignment = .center) -> some View {
        modifier(EditorialMinTapTargetModifier(alignment: alignment))
    }

    /// Guarantee ≥44pt tap **height** without forcing `minWidth: 44`.
    /// For equal-width segment rails that must share the row without overflowing.
    func editorialMinTapHeight(alignment: Alignment = .center) -> some View {
        modifier(EditorialMinTapHeightModifier(alignment: alignment))
    }
}
