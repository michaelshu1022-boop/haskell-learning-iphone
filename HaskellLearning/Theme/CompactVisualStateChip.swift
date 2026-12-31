import SwiftUI

// MARK: - Icon-First Compact Visual State Chip

/// Lightweight visual state chip prioritizing glyphs and semantic color over prose.
/// On Compact iPhone it renders glyph/dot + optional ultra-short token (`<= 3` chars);
/// on Regular width it can display a fuller label while sharing one component contract.
public struct CompactVisualStateChip: View {
    public enum Tone: Sendable, Equatable {
        case accent
        case verified
        case warning
        case fault
        case neutral
    }

    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    public let icon: String?
    public let compactLabel: String?
    public let regularLabel: String?
    public let tone: Tone
    public let isCompact: Bool
    public let dashedBorder: Bool
    public let accessibilityText: String

    public init(
        icon: String? = nil,
        compactLabel: String? = nil,
        regularLabel: String? = nil,
        tone: Tone = .neutral,
        isCompact: Bool = true,
        dashedBorder: Bool = false,
        accessibilityText: String
    ) {
        self.icon = icon
        self.compactLabel = compactLabel
        self.regularLabel = regularLabel
        self.tone = tone
        self.isCompact = isCompact
        self.dashedBorder = dashedBorder
        self.accessibilityText = accessibilityText
    }

    private var foregroundColor: Color {
        switch tone {
        case .accent: return palette.accent
        case .verified: return palette.verified
        case .warning: return palette.warn
        case .fault: return palette.fault
        case .neutral: return palette.secondaryInk
        }
    }

    private var backgroundColor: Color {
        switch tone {
        case .accent: return palette.accentTint
        case .verified: return palette.verifiedTint
        case .warning: return palette.warnTint
        case .fault: return palette.faultTint
        case .neutral: return palette.folio
        }
    }

    private var displayedText: String? {
        isCompact ? compactLabel : (regularLabel ?? compactLabel)
    }

    public var body: some View {
        HStack(spacing: 4) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: isCompact ? 10.5 : 11.5, weight: .semibold))
                    .foregroundStyle(foregroundColor)
            }

            if let displayedText, !displayedText.isEmpty {
                Text(displayedText)
                    .font(MicroLessonTypography.metaCode(scale: fontScale))
                    .foregroundStyle(foregroundColor)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, displayedText == nil ? 6.5 : 8)
        .padding(.vertical, 4)
        .background(
            Capsule(style: .continuous)
                .fill(dashedBorder ? Color.clear : backgroundColor)
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(
                    foregroundColor.opacity(palette.isDark ? 0.38 : 0.28),
                    style: dashedBorder
                        ? StrokeStyle(lineWidth: 1, dash: [3, 2.5])
                        : StrokeStyle(lineWidth: 0.85)
                )
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }
}

// MARK: - Compact Mastery / SRS Dots

/// 4-dot (or N-dot) visual mastery indicator mapping familiarity / SRS interval
/// levels (`1d / 3d / 7d / 14d+`) into glanceable filled vs hollow dots.
public struct VisualMasteryDots: View {
    @Environment(\.editorialPalette) private var palette

    public let filledCount: Int
    public let totalCount: Int
    public let dotSize: CGFloat
    public let tint: Color?
    public let accessibilityText: String

    public init(
        filledCount: Int,
        totalCount: Int = 4,
        dotSize: CGFloat = 6.5,
        tint: Color? = nil,
        accessibilityText: String
    ) {
        self.filledCount = filledCount
        self.totalCount = max(totalCount, 1)
        self.dotSize = dotSize
        self.tint = tint
        self.accessibilityText = accessibilityText
    }

    public var body: some View {
        let clamped = min(max(filledCount, 0), totalCount)
        let activeColor = tint ?? palette.jade

        return HStack(spacing: 4) {
            ForEach(0..<totalCount, id: \.self) { index in
                let isFilled = index < clamped
                Circle()
                    .fill(isFilled ? activeColor : Color.clear)
                    .overlay(
                        Circle()
                            .strokeBorder(
                                isFilled ? activeColor : palette.mutedInk.opacity(0.45),
                                lineWidth: 1.1
                            )
                    )
                    .frame(width: dotSize, height: dotSize)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }
}
