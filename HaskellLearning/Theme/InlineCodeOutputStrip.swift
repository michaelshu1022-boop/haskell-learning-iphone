import SwiftUI

// MARK: - Inline Code-to-Output Evaluation Strip

/// Minimal monospaced evaluation strip (`⇒ <value>` or `✕ <error>`) with a crisp
/// semantic left accent rail, replacing verbose `"输出"` / `"跑出结果"` prose prefixes.
public struct InlineCodeOutputStrip: View {
    public enum Tone: Sendable, Equatable {
        case success
        case neutral
        case error
    }

    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    public let output: String
    public let tone: Tone
    public let symbol: String
    public let compact: Bool
    public let accessiblePrefix: String

    public init(
        output: String,
        tone: Tone = .success,
        symbol: String = "⇒",
        compact: Bool = true,
        accessiblePrefix: String = "求值结果"
    ) {
        self.output = output
        self.tone = tone
        self.symbol = symbol
        self.compact = compact
        self.accessiblePrefix = accessiblePrefix
    }

    private var accentColor: Color {
        switch tone {
        case .success:
            return palette.verified
        case .neutral:
            return palette.accent
        case .error:
            return palette.fault
        }
    }

    private var fillColor: Color {
        switch tone {
        case .success:
            return palette.verifiedTint.opacity(palette.isDark ? 0.52 : 0.72)
        case .neutral:
            return palette.accentTint.opacity(palette.isDark ? 0.45 : 0.65)
        case .error:
            return palette.faultTint.opacity(palette.isDark ? 0.52 : 0.72)
        }
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(symbol)
                .font(EditorialFonts.scaledCode(compact ? 12.5 : 13.5, weight: .bold, scale: fontScale))
                .foregroundStyle(accentColor)
                .accessibilityHidden(true)

            Text(output)
                .font(EditorialFonts.scaledCode(compact ? 12.5 : 13.5, weight: .medium, scale: fontScale))
                .foregroundStyle(tone == .error ? palette.fault : palette.ink)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)

            Spacer(minLength: 0)
        }
        .padding(.leading, 14)
        .padding(.trailing, 12)
        .padding(.vertical, compact ? 8 : 10)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(fillColor)
        )
        .overlay(alignment: .leading) {
            Capsule(style: .continuous)
                .fill(accentColor)
                .frame(width: 3)
                .padding(.vertical, 6)
                .padding(.leading, 5)
        }
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(accentColor.opacity(palette.isDark ? 0.30 : 0.20), lineWidth: 0.9)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(accessiblePrefix)：\(output)")
    }
}
