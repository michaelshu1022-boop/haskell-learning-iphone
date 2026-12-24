import AppIntents
import SwiftUI
import WidgetKit

// MARK: - iPadOS 17 Interactive Widget Intents

/// Toggles the front/back face of today's Haskell concept card directly on the Home Screen.
public struct FlipDailyCardIntent: AppIntent {
    public static let title: LocalizedStringResource = "翻转每日概念卡"
    public static let description: IntentDescription? = IntentDescription("在概念正面与核心解析背面之间切换当前桌面卡片。")
    public static let isDiscoverable: Bool = false

    public init() {}

    public func perform() async throws -> some IntentResult {
        _ = DailyCardStore.shared.toggleFlip()
        WidgetCenter.shared.reloadTimelines(ofKind: DailyHaskellCardWidget.widgetKind)
        return .result()
    }
}

/// Cycles to the next non-repeating Haskell concept card for today without opening the app.
/// Automatically resets to the scheduled daily card on the next calendar day.
public struct CycleDailyCardIntent: AppIntent {
    public static let title: LocalizedStringResource = "下一张概念卡"
    public static let description: IntentDescription? = IntentDescription("在桌面小组件上切换到另一张 Haskell 核心概念卡。")
    public static let isDiscoverable: Bool = false

    public init() {}

    public func perform() async throws -> some IntentResult {
        _ = DailyCardStore.shared.advanceDailyCard()
        WidgetCenter.shared.reloadTimelines(ofKind: DailyHaskellCardWidget.widgetKind)
        return .result()
    }
}

// MARK: - Timeline Entry

public struct DailyHaskellCardEntry: TimelineEntry, Sendable {
    public let date: Date
    public let card: DailyFlashcard
    public let isFlipped: Bool
    public let cardIndex: Int
    public let totalCards: Int
    public let fullDateText: String
    public let shortDateText: String

    public init(
        date: Date,
        card: DailyFlashcard,
        isFlipped: Bool = false,
        cardIndex: Int = 0,
        totalCards: Int = 64,
        calendar: Calendar = .current
    ) {
        self.date = date
        self.card = card
        self.isFlipped = isFlipped
        self.cardIndex = cardIndex
        self.totalCards = totalCards
        self.fullDateText = DailyCardStore.fullDateStamp(for: date, calendar: calendar)
        self.shortDateText = DailyCardStore.shortDateStamp(for: date, calendar: calendar)
    }

    public init(
        date: Date,
        state: DailyCardState,
        calendar: Calendar = .current
    ) {
        self.init(
            date: date,
            card: state.card,
            isFlipped: state.isFlipped,
            cardIndex: state.cardIndex,
            totalCards: state.totalCards,
            calendar: calendar
        )
    }

    public var relevance: TimelineEntryRelevance? {
        TimelineEntryRelevance(score: 60, duration: 86_400)
    }
}

// MARK: - Timeline Provider

public struct DailyHaskellCardProvider: TimelineProvider {
    public typealias Entry = DailyHaskellCardEntry

    public init() {}

    public func placeholder(in context: Context) -> DailyHaskellCardEntry {
        DailyHaskellCardEntry(
            date: Date(),
            card: DailyCardStore.shared.placeholderCard,
            isFlipped: false,
            cardIndex: 0,
            totalCards: DailyCardStore.shared.cards.count
        )
    }

    public func getSnapshot(
        in context: Context,
        completion: @escaping (DailyHaskellCardEntry) -> Void
    ) {
        let now = Date()
        if context.isPreview {
            let idx = DailyCardStore.shared.cardIndex(for: now)
            let card = DailyCardStore.shared.cards[idx]
            completion(
                DailyHaskellCardEntry(
                    date: now,
                    card: card,
                    isFlipped: false,
                    cardIndex: idx,
                    totalCards: DailyCardStore.shared.cards.count
                )
            )
        } else {
            let state = DailyCardStore.shared.currentState(for: now)
            completion(DailyHaskellCardEntry(date: now, state: state))
        }
    }

    public func getTimeline(
        in context: Context,
        completion: @escaping (Timeline<DailyHaskellCardEntry>) -> Void
    ) {
        let calendar = Calendar.current
        let now = Date()
        let tomorrowMidnight = DailyCardStore.nextMidnight(after: now, calendar: calendar)

        let todayState = DailyCardStore.shared.currentState(for: now, calendar: calendar)
        let tomorrowState = DailyCardStore.shared.currentState(for: tomorrowMidnight, calendar: calendar)

        let todayEntry = DailyHaskellCardEntry(
            date: now,
            state: todayState,
            calendar: calendar
        )
        let tomorrowEntry = DailyHaskellCardEntry(
            date: tomorrowMidnight,
            state: tomorrowState,
            calendar: calendar
        )

        let timeline = Timeline(
            entries: [todayEntry, tomorrowEntry],
            policy: .after(tomorrowMidnight)
        )
        completion(timeline)
    }
}

// MARK: - 2+1 Editorial Monochrome Widget Palette (Matches App 柔白 / 墨夜)

private struct WidgetEditorialPalette: Sendable {
    let canvas: Color
    let codeWell: Color
    let controlFill: Color
    let ink: Color
    let secondaryInk: Color
    let mutedInk: Color
    let accent: Color
    let accentTint: Color
    let accentHairline: Color
    let codeInk: Color
    let codeComment: Color
    let hairline: Color
    let isDark: Bool

    static func resolved(
        colorScheme: ColorScheme,
        contrast: ColorSchemeContrast
    ) -> WidgetEditorialPalette {
        let isHighContrast = (contrast == .increased)
        if colorScheme == .dark {
            // 墨夜 (#0D0F13) + Signature Studio Indigo (#6D84F6)
            return WidgetEditorialPalette(
                canvas: Color(widgetHex: 0x0D0F13),
                codeWell: Color(widgetHex: 0x151922),
                controlFill: Color(widgetHex: 0x1A1F2B),
                ink: Color(widgetHex: 0xECEDF0),
                secondaryInk: isHighContrast ? Color(widgetHex: 0xD2D8E3) : Color(widgetHex: 0xA2AAB9),
                mutedInk: isHighContrast ? Color(widgetHex: 0xB4BCCB) : Color(widgetHex: 0x848C9E),
                accent: isHighContrast ? Color(widgetHex: 0x99ADFF) : Color(widgetHex: 0x6D84F6),
                accentTint: Color(widgetHex: 0x6D84F6, alpha: isHighContrast ? 0.28 : 0.18),
                accentHairline: Color(widgetHex: 0x6D84F6, alpha: isHighContrast ? 0.60 : 0.36),
                codeInk: Color(widgetHex: 0xE6EAF2),
                codeComment: isHighContrast ? Color(widgetHex: 0xA8B1C4) : Color(widgetHex: 0x7E889C),
                hairline: Color(widgetHex: 0xECEDF0, alpha: isHighContrast ? 0.24 : 0.10),
                isDark: true
            )
        } else {
            // 柔白 (#FAF9F6) + Signature Studio Indigo (#2442A6)
            return WidgetEditorialPalette(
                canvas: Color(widgetHex: 0xFAF9F6),
                codeWell: Color(widgetHex: 0xF2F1EC),
                controlFill: Color(widgetHex: 0xECEBE5),
                ink: Color(widgetHex: 0x16171B),
                secondaryInk: isHighContrast ? Color(widgetHex: 0x2D303A) : Color(widgetHex: 0x545863),
                mutedInk: isHighContrast ? Color(widgetHex: 0x454954) : Color(widgetHex: 0x646975),
                accent: isHighContrast ? Color(widgetHex: 0x1A328A) : Color(widgetHex: 0x2442A6),
                accentTint: Color(widgetHex: 0x2442A6, alpha: isHighContrast ? 0.18 : 0.11),
                accentHairline: Color(widgetHex: 0x2442A6, alpha: isHighContrast ? 0.45 : 0.26),
                codeInk: Color(widgetHex: 0x16171B),
                codeComment: isHighContrast ? Color(widgetHex: 0x434854) : Color(widgetHex: 0x626875),
                hairline: Color(widgetHex: 0x16171B, alpha: isHighContrast ? 0.22 : 0.09),
                isDark: false
            )
        }
    }
}

private extension Color {
    init(widgetHex hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}

// MARK: - Lightweight Editorial Text & Haskell Syntax Formatting (Zero Heavy Regex)

private enum WidgetEditorialText {
    private static let haskellKeywords: Set<String> = [
        "class", "data", "deriving", "do", "else", "if", "import", "in",
        "infix", "infixl", "infixr", "instance", "let", "module", "newtype",
        "of", "qualified", "then", "type", "where", "case"
    ]

    /// Renders inline `` `code` `` spans cleanly as crisp monospace accent runs without raw backticks.
    static func inlineProse(
        _ raw: String,
        codeColor: Color,
        codePointSize: CGFloat
    ) -> AttributedString {
        guard raw.contains("`") else {
            return AttributedString(raw)
        }

        var result = AttributedString()
        var remaining = raw[...]
        var isCode = false

        while let tickIndex = remaining.firstIndex(of: "`") {
            let segment = remaining[..<tickIndex]
            if !segment.isEmpty {
                var part = AttributedString(segment)
                if isCode {
                    part.font = .system(size: codePointSize, weight: .medium, design: .monospaced)
                    part.foregroundColor = codeColor
                }
                result.append(part)
            }
            isCode.toggle()
            remaining = remaining[remaining.index(after: tickIndex)...]
        }

        if !remaining.isEmpty {
            result.append(AttributedString(remaining))
        }
        return result
    }

    /// 2+1 Monochrome syntax highlighting: neutral ink + Studio Indigo keywords/arrows + dimmed comments.
    static func highlightedCode(
        _ code: String,
        palette: WidgetEditorialPalette,
        isFullColor: Bool
    ) -> AttributedString {
        let lines = code.split(separator: "\n", omittingEmptySubsequences: false)
        var result = AttributedString()

        for (index, rawLine) in lines.enumerated() {
            let line = String(rawLine)
            if index > 0 {
                result.append(AttributedString("\n"))
            }

            if let commentRange = line.range(of: "--") {
                let codePart = String(line[..<commentRange.lowerBound])
                let commentPart = line[commentRange.lowerBound...]
                if !codePart.isEmpty {
                    result.append(highlightCodeSegment(codePart, palette: palette, isFullColor: isFullColor))
                }
                var commentAttr = AttributedString(commentPart)
                commentAttr.foregroundColor = isFullColor ? palette.codeComment : .secondary
                result.append(commentAttr)
            } else {
                result.append(highlightCodeSegment(line, palette: palette, isFullColor: isFullColor))
            }
        }
        return result
    }

    private static func highlightCodeSegment(
        _ segment: String,
        palette: WidgetEditorialPalette,
        isFullColor: Bool
    ) -> AttributedString {
        guard isFullColor else {
            var plain = AttributedString(segment)
            plain.foregroundColor = .primary
            return plain
        }

        var result = AttributedString()
        var i = segment.startIndex

        while i < segment.endIndex {
            let ch = segment[i]

            // Multi-character Haskell type/monad operators (::, ->, =>, <-, >>=)
            if let opLen = matchAccentOperator(in: segment, at: i) {
                let end = segment.index(i, offsetBy: opLen)
                var part = AttributedString(segment[i..<end])
                part.foregroundColor = palette.accent
                result.append(part)
                i = end
                continue
            }

            // Identifier / keyword scan
            if ch.isLetter || ch == "_" {
                var end = segment.index(after: i)
                while end < segment.endIndex {
                    let next = segment[end]
                    if next.isLetter || next.isNumber || next == "_" || next == "'" {
                        end = segment.index(after: end)
                    } else {
                        break
                    }
                }
                let word = String(segment[i..<end])
                var part = AttributedString(word)
                part.foregroundColor = haskellKeywords.contains(word) ? palette.accent : palette.codeInk
                result.append(part)
                i = end
                continue
            }

            // Neutral punctuation, literals, and whitespace
            let end = segment.index(after: i)
            var part = AttributedString(segment[i..<end])
            part.foregroundColor = palette.codeInk
            result.append(part)
            i = end
        }

        return result
    }

    private static func matchAccentOperator(in text: String, at index: String.Index) -> Int? {
        let tail = text[index...]
        if tail.hasPrefix(">>=") || tail.hasPrefix("=<<") || tail.hasPrefix("<*>") || tail.hasPrefix("<$>") {
            return 3
        }
        if tail.hasPrefix("::") || tail.hasPrefix("->") || tail.hasPrefix("=>") || tail.hasPrefix("<-") {
            return 2
        }
        return nil
    }
}

// MARK: - Root Widget View (Adapts Cleanly to Small, Medium, Large, and Lock Screen)

public struct DailyHaskellCardWidgetView: View {
    public let entry: DailyHaskellCardEntry
    private let familyOverride: WidgetFamily?

    @Environment(\.widgetFamily) private var environmentFamily
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.widgetRenderingMode) private var renderingMode

    public init(entry: DailyHaskellCardEntry, familyOverride: WidgetFamily? = nil) {
        self.entry = entry
        self.familyOverride = familyOverride
    }

    /// Exposed canvas color (`柔白` `#FAF9F6` / `墨夜` `#0D0F13`) for standalone preview/snapshot harnesses.
    public static func canvasColor(for colorScheme: ColorScheme) -> Color {
        WidgetEditorialPalette.resolved(colorScheme: colorScheme, contrast: .standard).canvas
    }

    private var effectiveFamily: WidgetFamily {
        familyOverride ?? environmentFamily
    }

    private var isFullColor: Bool {
        renderingMode == .fullColor
    }

    private var palette: WidgetEditorialPalette {
        WidgetEditorialPalette.resolved(
            colorScheme: colorScheme,
            contrast: colorSchemeContrast
        )
    }

    public var body: some View {
        Group {
            switch effectiveFamily {
            case .systemSmall:
                SmallDailyCardLayout(
                    entry: entry,
                    palette: palette,
                    isFullColor: isFullColor
                )
            case .systemMedium:
                MediumDailyCardLayout(
                    entry: entry,
                    palette: palette,
                    isFullColor: isFullColor
                )
            case .systemLarge:
                LargeDailyCardLayout(
                    entry: entry,
                    palette: palette,
                    isFullColor: isFullColor
                )
            case .accessoryRectangular:
                AccessoryRectangularDailyCardLayout(
                    entry: entry
                )
            default:
                MediumDailyCardLayout(
                    entry: entry,
                    palette: palette,
                    isFullColor: isFullColor
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetURL(entry.card.dailyURL)
        .containerBackground(for: .widget) {
            if isFullColor && effectiveFamily != .accessoryRectangular {
                palette.canvas
            } else {
                Color.clear
            }
        }
    }
}

// MARK: - Quiet Interactive Widget Controls (Icon-Only Editorial Pills)

private struct WidgetFlipButton: View {
    let isFlipped: Bool
    let palette: WidgetEditorialPalette
    let isFullColor: Bool
    let compact: Bool

    var body: some View {
        Button(intent: FlipDailyCardIntent()) {
            Image(systemName: isFlipped ? "arrow.uturn.backward" : "arrow.2.squarepath")
                .font(.system(size: compact ? 9.5 : 10, weight: .semibold))
                .foregroundStyle(iconForeground)
                .frame(width: compact ? 24 : 26, height: compact ? 20 : 22)
                .background(
                    Capsule(style: .continuous)
                        .fill(pillFill)
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(pillStroke, lineWidth: 0.5)
                )
        }
        .buttonStyle(.plain)
        .widgetAccentable(isFlipped)
        .accessibilityLabel(isFlipped ? "翻回概念正面" : "翻转查看核心解析")
    }

    private var iconForeground: Color {
        guard isFullColor else { return .primary }
        return isFlipped ? palette.accent : palette.mutedInk
    }

    private var pillFill: Color {
        guard isFullColor else {
            return Color.primary.opacity(isFlipped ? 0.14 : 0.06)
        }
        return isFlipped ? palette.accentTint : palette.controlFill
    }

    private var pillStroke: Color {
        guard isFullColor else {
            return Color.primary.opacity(isFlipped ? 0.30 : 0.14)
        }
        return isFlipped ? palette.accentHairline : palette.hairline
    }
}

private struct WidgetCycleNextButton: View {
    let palette: WidgetEditorialPalette
    let isFullColor: Bool

    var body: some View {
        Button(intent: CycleDailyCardIntent()) {
            Image(systemName: "chevron.right")
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(isFullColor ? palette.mutedInk : .secondary)
                .frame(width: 22, height: 22)
                .background(
                    Capsule(style: .continuous)
                        .fill(isFullColor ? palette.controlFill : Color.primary.opacity(0.06))
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(
                            isFullColor ? palette.hairline : Color.primary.opacity(0.14),
                            lineWidth: 0.5
                        )
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("切换下一张概念卡")
    }
}

// MARK: - 1. Small Layout (.systemSmall) — Compact Interactive Front ↔ Back Tile

private struct SmallDailyCardLayout: View {
    let entry: DailyHaskellCardEntry
    let palette: WidgetEditorialPalette
    let isFullColor: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Quiet top line: λ Ch.XX + flip icon pill
            HStack(alignment: .center, spacing: 4) {
                Text("λ")
                    .font(.system(size: 12.5, weight: .bold, design: .serif))
                    .foregroundStyle(isFullColor ? palette.accent : .primary)
                    .widgetAccentable()

                Text("Ch.\(entry.card.formattedChapterNumber)")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(isFullColor ? palette.mutedInk : .secondary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                WidgetFlipButton(
                    isFlipped: entry.isFlipped,
                    palette: palette,
                    isFullColor: isFullColor,
                    compact: true
                )
            }

            if entry.isFlipped {
                smallBackContent
            } else {
                smallFrontContent
            }
        }
    }

    @ViewBuilder
    private var smallFrontContent: some View {
        Spacer(minLength: 6)

        Text(entry.card.frontTitle)
            .font(.system(size: 14, weight: .semibold, design: .serif))
            .foregroundStyle(isFullColor ? palette.ink : .primary)
            .lineSpacing(1.5)
            .lineLimit(2)
            .minimumScaleFactor(0.80)
            .layoutPriority(1)

        Spacer(minLength: 6)

        WidgetCodePlate(
            code: entry.card.compactCodePreview,
            fontSize: 9.5,
            lineLimit: 2,
            verticalPadding: 5.5,
            cornerRadius: 6,
            leadingBarWidth: 2,
            palette: palette,
            isFullColor: isFullColor
        )
    }

    @ViewBuilder
    private var smallBackContent: some View {
        Spacer(minLength: 6)

        Text(entry.card.frontTitle)
            .font(.system(size: 11.5, weight: .semibold, design: .serif))
            .foregroundStyle(isFullColor ? palette.ink : .primary)
            .lineLimit(1)
            .minimumScaleFactor(0.82)

        Spacer(minLength: 5)

        Text(
            WidgetEditorialText.inlineProse(
                entry.card.conciseIntuitionNote,
                codeColor: isFullColor ? palette.accent : .primary,
                codePointSize: 9.5
            )
        )
        .font(.system(size: 10.5, weight: .regular))
        .foregroundStyle(isFullColor ? palette.secondaryInk : .primary)
        .lineSpacing(1.7)
        .lineLimit(5)
        .minimumScaleFactor(0.88)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 8)
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 1, style: .continuous)
                .fill(isFullColor ? palette.accent.opacity(0.85) : Color.primary.opacity(0.65))
                .frame(width: 2)
                .widgetAccentable()
        }

        Spacer(minLength: 0)
    }
}

// MARK: - 2. Medium Layout (.systemMedium) — Editorial Interactive 2-Zone Card

private struct MediumDailyCardLayout: View {
    let entry: DailyHaskellCardEntry
    let palette: WidgetEditorialPalette
    let isFullColor: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Quiet top line: λ Ch.XX + flip / next-card icon pills
            HStack(alignment: .center, spacing: 5) {
                Text("λ")
                    .font(.system(size: 13, weight: .bold, design: .serif))
                    .foregroundStyle(isFullColor ? palette.accent : .primary)
                    .widgetAccentable()

                Text("Ch.\(entry.card.formattedChapterNumber)")
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(isFullColor ? palette.mutedInk : .secondary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                WidgetFlipButton(
                    isFlipped: entry.isFlipped,
                    palette: palette,
                    isFullColor: isFullColor,
                    compact: false
                )

                if !entry.isFlipped {
                    WidgetCycleNextButton(
                        palette: palette,
                        isFullColor: isFullColor
                    )
                }
            }

            if entry.isFlipped {
                mediumBackContent
            } else {
                mediumFrontContent
            }
        }
    }

    @ViewBuilder
    private var mediumFrontContent: some View {
        Spacer(minLength: 5)

        Text(entry.card.frontTitle)
            .font(.system(size: 16, weight: .semibold, design: .serif))
            .foregroundStyle(isFullColor ? palette.ink : .primary)
            .lineLimit(1)
            .minimumScaleFactor(0.78)
            .layoutPriority(1)

        Spacer(minLength: 6)

        WidgetCodePlate(
            code: entry.card.mediumCodeSnippet,
            fontSize: 10.5,
            lineLimit: 2,
            verticalPadding: 6,
            cornerRadius: 8,
            leadingBarWidth: 2.5,
            palette: palette,
            isFullColor: isFullColor
        )

        Spacer(minLength: 6)

        Text(
            WidgetEditorialText.inlineProse(
                entry.card.conciseFrontPrompt,
                codeColor: isFullColor ? palette.accent : .primary,
                codePointSize: 10
            )
        )
        .font(.system(size: 10.5, weight: .regular))
        .foregroundStyle(isFullColor ? palette.secondaryInk : .secondary)
        .lineSpacing(1.5)
        .lineLimit(2)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var mediumBackContent: some View {
        Spacer(minLength: 5)

        Text(
            WidgetEditorialText.inlineProse(
                entry.card.conciseAnswerSummary,
                codeColor: isFullColor ? palette.accent : .primary,
                codePointSize: 10
            )
        )
        .font(.system(size: 11, weight: .regular))
        .foregroundStyle(isFullColor ? palette.ink.opacity(0.90) : .primary)
        .lineSpacing(1.7)
        .lineLimit(3)
        .frame(maxWidth: .infinity, alignment: .leading)

        Spacer(minLength: 6)

        WidgetIntuitionPlate(
            text: entry.card.conciseIntuitionNote,
            fontSize: 10,
            lineLimit: 2,
            verticalPadding: 5,
            palette: palette,
            isFullColor: isFullColor
        )

        Spacer(minLength: 0)
    }
}

// MARK: - 3. Large Layout (.systemLarge) — Full Archival Monograph Specimen Card

private struct LargeDailyCardLayout: View {
    let entry: DailyHaskellCardEntry
    let palette: WidgetEditorialPalette
    let isFullColor: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Quiet top line: λ Ch.XX · category + flip / next-card controls
            HStack(alignment: .center, spacing: 5) {
                Text("λ")
                    .font(.system(size: 14, weight: .bold, design: .serif))
                    .foregroundStyle(isFullColor ? palette.accent : .primary)
                    .widgetAccentable()

                Text("Ch.\(entry.card.formattedChapterNumber) · \(entry.card.category)")
                    .font(.system(size: 11, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(isFullColor ? palette.mutedInk : .secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)

                Spacer(minLength: 6)

                WidgetFlipButton(
                    isFlipped: entry.isFlipped,
                    palette: palette,
                    isFullColor: isFullColor,
                    compact: false
                )

                if !entry.isFlipped {
                    WidgetCycleNextButton(
                        palette: palette,
                        isFullColor: isFullColor
                    )
                }
            }

            if entry.isFlipped {
                largeBackContent
            } else {
                largeFrontContent
            }
        }
    }

    @ViewBuilder
    private var largeFrontContent: some View {
        Spacer(minLength: 12)

        Text(entry.card.frontTitle)
            .font(.system(size: 19.5, weight: .semibold, design: .serif))
            .foregroundStyle(isFullColor ? palette.ink : .primary)
            .lineSpacing(2)
            .lineLimit(2)
            .minimumScaleFactor(0.84)
            .layoutPriority(1)

        Spacer(minLength: 8)

        Text(
            WidgetEditorialText.inlineProse(
                entry.card.conciseFrontPrompt,
                codeColor: isFullColor ? palette.accent : .primary,
                codePointSize: 11.5
            )
        )
        .font(.system(size: 12.5, weight: .regular))
        .foregroundStyle(isFullColor ? palette.secondaryInk : .secondary)
        .lineSpacing(2.0)
        .lineLimit(3)

        Rectangle()
            .fill(isFullColor ? palette.hairline : Color.primary.opacity(0.16))
            .frame(height: 0.5)
            .padding(.vertical, 12)

        WidgetCodePlate(
            code: entry.card.largeCodeBlock,
            fontSize: 11,
            lineLimit: 5,
            verticalPadding: 9,
            cornerRadius: 8,
            leadingBarWidth: 2.5,
            palette: palette,
            isFullColor: isFullColor
        )

        Spacer(minLength: 0)
    }

    @ViewBuilder
    private var largeBackContent: some View {
        Spacer(minLength: 10)

        Text(entry.card.frontTitle)
            .font(.system(size: 16.5, weight: .semibold, design: .serif))
            .foregroundStyle(isFullColor ? palette.ink : .primary)
            .lineLimit(1)
            .minimumScaleFactor(0.82)

        Spacer(minLength: 8)

        Text(
            WidgetEditorialText.inlineProse(
                entry.card.conciseAnswerSummary,
                codeColor: isFullColor ? palette.accent : .primary,
                codePointSize: 11
            )
        )
        .font(.system(size: 12, weight: .regular))
        .foregroundStyle(isFullColor ? palette.ink.opacity(0.90) : .primary)
        .lineSpacing(2.2)
        .lineLimit(6)
        .frame(maxWidth: .infinity, alignment: .leading)

        Rectangle()
            .fill(isFullColor ? palette.hairline : Color.primary.opacity(0.16))
            .frame(height: 0.5)
            .padding(.vertical, 10)

        WidgetIntuitionPlate(
            text: entry.card.conciseIntuitionNote,
            fontSize: 11.5,
            lineLimit: 3,
            verticalPadding: 7,
            palette: palette,
            isFullColor: isFullColor
        )

        Spacer(minLength: 8)

        HStack(spacing: 4) {
            Text("第 \(entry.card.formattedChapterNumber) 章精读")
                .font(.system(size: 10.5, weight: .medium))
                .monospacedDigit()
            Image(systemName: "arrow.up.right")
                .font(.system(size: 9, weight: .semibold))
        }
        .foregroundStyle(isFullColor ? palette.accent : .primary)
        .widgetAccentable()
    }
}

// MARK: - 4. Lock Screen / StandBy Layout (.accessoryRectangular)

private struct AccessoryRectangularDailyCardLayout: View {
    let entry: DailyHaskellCardEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("λ")
                    .font(.system(size: 12.5, weight: .bold, design: .serif))
                    .widgetAccentable()

                Text(entry.card.frontTitle)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
            }
            .foregroundStyle(.primary)

            Text(entry.card.lockScreenSignature)
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineSpacing(1.2)
                .lineLimit(2)
                .minimumScaleFactor(0.80)
                .widgetAccentable()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "每日概念，\(entry.card.frontTitle)，\(entry.card.lockScreenSignature)"
        )
    }
}

// MARK: - Shared Editorial Plates

private struct WidgetCodePlate: View {
    let code: String
    let fontSize: CGFloat
    let lineLimit: Int
    let verticalPadding: CGFloat
    let cornerRadius: CGFloat
    let leadingBarWidth: CGFloat
    let palette: WidgetEditorialPalette
    let isFullColor: Bool

    var body: some View {
        Text(
            WidgetEditorialText.highlightedCode(
                code,
                palette: palette,
                isFullColor: isFullColor
            )
        )
        .font(.system(size: fontSize, weight: .regular, design: .monospaced))
        .lineSpacing(1.8)
        .lineLimit(lineLimit)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, verticalPadding)
        .padding(.leading, leadingBarWidth > 2 ? 15 : 11)
        .padding(.trailing, leadingBarWidth > 2 ? 9 : 7)
        .background(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(isFullColor ? palette.codeWell : Color.primary.opacity(0.06))
        )
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: leadingBarWidth / 2, style: .continuous)
                .fill(isFullColor ? palette.accent.opacity(0.84) : Color.primary.opacity(0.65))
                .frame(width: leadingBarWidth)
                .padding(.vertical, verticalPadding)
                .padding(.leading, leadingBarWidth > 2 ? 6.5 : 4.5)
                .widgetAccentable()
        }
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(
                    isFullColor ? palette.hairline : Color.primary.opacity(0.14),
                    lineWidth: 0.5
                )
        )
    }
}

private struct WidgetIntuitionPlate: View {
    let text: String
    let fontSize: CGFloat
    let lineLimit: Int
    let verticalPadding: CGFloat
    let palette: WidgetEditorialPalette
    let isFullColor: Bool

    var body: some View {
        Text(
            WidgetEditorialText.inlineProse(
                text,
                codeColor: isFullColor ? palette.accent : .primary,
                codePointSize: max(fontSize - 0.5, 9.5)
            )
        )
        .font(.system(size: fontSize, weight: .regular))
        .foregroundStyle(isFullColor ? palette.secondaryInk : .secondary)
        .lineSpacing(1.8)
        .lineLimit(lineLimit)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, verticalPadding)
        .padding(.leading, 13)
        .padding(.trailing, 9)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(isFullColor ? palette.codeWell : Color.primary.opacity(0.06))
        )
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 1, style: .continuous)
                .fill(isFullColor ? palette.accent.opacity(0.85) : Color.primary.opacity(0.65))
                .frame(width: 2)
                .padding(.vertical, verticalPadding)
                .padding(.leading, 5.5)
                .widgetAccentable()
        }
    }
}

// MARK: - Widget Configuration

public struct DailyHaskellCardWidget: Widget {
    nonisolated public static let widgetKind: String = "DailyHaskellCardWidget"
    public let kind: String = DailyHaskellCardWidget.widgetKind

    public init() {}

    public var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: DailyHaskellCardProvider()) { entry in
            DailyHaskellCardWidgetView(entry: entry)
        }
        .configurationDisplayName("λ 每日概念")
        .description("每日呈现一张可翻转的 Haskell 核心概念卡片。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular])
    }
}

// MARK: - Xcode Canvas Previews

#if DEBUG
#Preview("小尺寸 · 正面 / 背面", as: .systemSmall) {
    DailyHaskellCardWidget()
} timeline: {
    DailyHaskellCardEntry(date: Date(), card: DailyCardStore.shared.card(for: Date()), isFlipped: false)
    DailyHaskellCardEntry(date: Date(), card: DailyCardStore.shared.card(for: Date()), isFlipped: true)
}

#Preview("中尺寸 · 正面 / 背面", as: .systemMedium) {
    DailyHaskellCardWidget()
} timeline: {
    DailyHaskellCardEntry(date: Date(), card: DailyCardStore.shared.card(for: Date()), isFlipped: false)
    DailyHaskellCardEntry(date: Date(), card: DailyCardStore.shared.card(for: Date()), isFlipped: true)
}

#Preview("大尺寸 · 正面 / 背面", as: .systemLarge) {
    DailyHaskellCardWidget()
} timeline: {
    DailyHaskellCardEntry(date: Date(), card: DailyCardStore.shared.card(for: Date()), isFlipped: false)
    DailyHaskellCardEntry(date: Date(), card: DailyCardStore.shared.card(for: Date()), isFlipped: true)
}

#Preview("锁屏 · 每日概念", as: .accessoryRectangular) {
    DailyHaskellCardWidget()
} timeline: {
    DailyHaskellCardEntry(date: Date(), card: DailyCardStore.shared.card(for: Date()), isFlipped: false)
}
#endif
