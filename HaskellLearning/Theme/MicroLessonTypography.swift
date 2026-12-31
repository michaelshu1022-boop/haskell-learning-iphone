import SwiftUI

// MARK: - 4-Tier Micro-Lesson Typographic Scale

/// Canonical 4-tier typographic scale shared across iPhone Home, Micro-Lesson steps,
/// and Reader leaf blocks:
///   1. Title      — primary lesson / hero headline (`heroTitle`, `title`)
///   2. Subheading — rhythm-stage & interactive block headers (`subheading`, `sectionLabel`)
///   3. Body       — comfortable prose sitting directly on `palette.canvas` (`body`, `compactBody`)
///   4. Meta       — quiet muted context, duration, step counters (`meta`, `metaCode`)
public enum MicroLessonTypography {
    // Tier 1: Title
    public static func heroTitle(scale: ReaderFontScale, serif: Bool = true) -> Font {
        EditorialFonts.scaled(25.5, weight: .bold, design: serif ? .serif : .default, scale: scale)
    }

    public static func title(scale: ReaderFontScale, serif: Bool = true) -> Font {
        EditorialFonts.scaled(22.5, weight: .bold, design: serif ? .serif : .default, scale: scale)
    }

    public static func titleLineSpacing(for scale: ReaderFontScale) -> CGFloat {
        max(scale.lineSpacing * 0.45, 3.5)
    }

    // Tier 2: Subheading
    public static func subheading(scale: ReaderFontScale) -> Font {
        EditorialFonts.scaled(16.5, weight: .semibold, scale: scale)
    }

    public static func sectionLabel(scale: ReaderFontScale) -> Font {
        EditorialFonts.scaled(13.5, weight: .semibold, scale: scale)
    }

    // Tier 3: Readable Body Prose
    public static func body(scale: ReaderFontScale) -> Font {
        EditorialFonts.readerBody(scale: scale, useSerif: false)
    }

    public static func bodyLineSpacing(for scale: ReaderFontScale) -> CGFloat {
        max(scale.lineSpacing, 8.0)
    }

    public static func compactBody(scale: ReaderFontScale) -> Font {
        EditorialFonts.scaled(15, weight: .regular, scale: scale)
    }

    public static func compactBodyLineSpacing(for scale: ReaderFontScale) -> CGFloat {
        max(scale.lineSpacing * 0.72, 6.0)
    }

    // Tier 4: Quiet Meta / Caption & Code
    public static func meta(scale: ReaderFontScale) -> Font {
        EditorialFonts.scaled(12.5, weight: .medium, scale: scale)
    }

    public static func metaCode(scale: ReaderFontScale) -> Font {
        EditorialFonts.scaledCode(11.5, weight: .medium, scale: scale).monospacedDigit()
    }

    public static func code(scale: ReaderFontScale) -> Font {
        EditorialFonts.scaledCode(13.5, weight: .regular, scale: scale)
    }
}

// MARK: - Vertical Rhythm Tokens (Concept -> Code -> Takeaway -> Practice)

/// Disciplined spacing tokens so every micro-lesson separates distinct stages cleanly
/// while keeping related elements visually grouped.
public enum MicroLessonRhythm {
    /// Generous vertical separation between major stages (Concept -> Code -> Takeaway -> Practice).
    public static let stageSpacing: CGFloat = 24
    /// Standard spacing between blocks within the same stage.
    public static let blockSpacing: CGFloat = 14
    /// Tight spacing between a quiet label and its immediately paired content.
    public static let compactSpacing: CGFloat = 8
    /// Internal breathing room for tinted code, callout, and interactive check surfaces.
    public static let surfacePadding: CGFloat = 16
}

// MARK: - Compact Bottom Tab Bar Metrics

/// Shared layout constants for iPhone bottom tab bar height and scroll clearance,
/// hosted in `Theme` so both `App` and `Features` depend strictly downward.
public enum CompactTabBarMetrics {
    public static let portraitBarHeight: CGFloat = 56
    public static let landscapeBarHeight: CGFloat = 40
    /// Generous bottom scroll clearance above `CompactDuolingoTabBar` so lower cards never feel cramped or clipped.
    public static let totalBottomInset: CGFloat = 32
}

// MARK: - Visual Label Budget (Anti-Clutter Guardrails)

/// Design-system guardrails enforcing the 3 visual principles on Compact iPhone:
/// 1) Let the layout explain, 2) Remove unnecessary secondary labels, 3) Make it visual.
public enum VisualLabelBudget {
    /// Maximum status pills allowed per card on Compact iPhone; extra states must use icons/dots.
    public static let maxStatusPillsPerCard: Int = 1
    /// Maximum header text tiers per card/stage (quiet meta + title; never stack helper prose).
    public static let maxHeaderTextTiers: Int = 2
    /// Recommended maximum Chinese character count for Compact primary CTAs.
    public static let compactPrimaryCTAMaxChars: Int = 6
    /// Hide pure category eyebrow labels on Compact when surface, accent rail, or icon communicates role.
    public static let hideCategoryEyebrowsOnCompact: Bool = true
}

// MARK: - Flat Surface Modifiers (Zero Nested Card Clutter)

public extension View {
    /// Calm tinted surface reserved exclusively for code plates, key callouts,
    /// and interactive quiz / exercise blocks so prose remains clean on `palette.canvas`.
    func microLessonTintedSurface(
        palette: EditorialPalette,
        tint: Color? = nil,
        border: Color? = nil,
        cornerRadius: CGFloat = StudioRadius.md
    ) -> some View {
        let fill = tint ?? (palette.isDark ? palette.folio : palette.elevatedSurface)
        let stroke = border ?? palette.hairline.opacity(palette.isDark ? 0.92 : 0.78)
        return self
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(fill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(stroke, lineWidth: 1)
            )
    }

    /// Single-layer Craft-style callout with a crisp left accent rail and no nested inner borders.
    func microLessonAccentRailCallout(
        palette: EditorialPalette,
        accent: Color,
        background: Color? = nil,
        cornerRadius: CGFloat = StudioRadius.md
    ) -> some View {
        let fill = background ?? accent.opacity(palette.isDark ? 0.14 : 0.075)
        let stroke = accent.opacity(palette.isDark ? 0.28 : 0.18)
        return self
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(fill)
            )
            .overlay(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(accent)
                    .frame(width: 3.5)
                    .padding(.vertical, 12)
                    .padding(.leading, 8)
            }
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(stroke, lineWidth: 1)
            )
    }
}
