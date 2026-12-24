import Foundation

// MARK: - Standalone Widget Flashcard Model

/// Lightweight, Sendable mirror of `HaskellLearning/Resources/Data/flashcards.json`
/// so the WidgetKit extension stays lean and self-contained inside strict memory budgets.
public struct DailyFlashcard: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let chapterId: Int
    public let stageLabel: String
    public let category: String
    public let frontTitle: String
    public let frontPrompt: String
    public let frontCode: String
    public let backAnswer: String
    public let backCode: String
    public let intuitionNote: String

    public init(
        id: String,
        chapterId: Int,
        stageLabel: String,
        category: String,
        frontTitle: String,
        frontPrompt: String,
        frontCode: String,
        backAnswer: String,
        backCode: String,
        intuitionNote: String
    ) {
        self.id = id
        self.chapterId = chapterId
        self.stageLabel = stageLabel
        self.category = category
        self.frontTitle = frontTitle
        self.frontPrompt = frontPrompt
        self.frontCode = frontCode
        self.backAnswer = backAnswer
        self.backCode = backCode
        self.intuitionNote = intuitionNote
    }

    /// Two-digit zero-padded chapter number, e.g. `"01"`, `"14"`.
    public var formattedChapterNumber: String {
        String(format: "%02d", chapterId)
    }

    /// Deep-link URL handled by `HaskellLearningApp` to open the corresponding chapter in 精读.
    public var chapterURL: URL {
        URL(string: "haskelllearning://chapter/\(chapterId)")
            ?? URL(string: "haskelllearning://chapter/1")!
    }

    /// Deep-link URL handled by `HaskellLearningApp` to enter Today's unfinished daily task.
    public var dailyURL: URL {
        let encodedId = id.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? id
        return URL(string: "haskelllearning://daily?chapter=\(chapterId)&card=\(encodedId)")
            ?? chapterURL
    }

    // MARK: Precomputed Display Snippets (Zero Heavy Logic in Widget View)

    /// Concise 1–2 line Haskell signature/code preview tailored for `.systemSmall`.
    public var compactCodePreview: String {
        let backNonComments = Self.nonCommentLines(in: backCode)
        if !backNonComments.isEmpty {
            return Self.trimLines(backNonComments, maxLines: 2)
        }
        let frontLines = Self.nonEmptyLines(in: frontCode)
        if !frontLines.isEmpty, !frontCode.contains("?") {
            return Self.trimLines(frontLines, maxLines: 2)
        }
        let cleanedComments = Self.nonEmptyLines(in: backCode).map(Self.stripLeadingCommentMarker)
        if !cleanedComments.isEmpty {
            return Self.trimLines(cleanedComments, maxLines: 2)
        }
        return frontTitle
    }

    /// Crisp 2-line Haskell code/signature excerpt tailored for `.systemMedium`.
    public var mediumCodeSnippet: String {
        let backNonComments = Self.nonCommentLines(in: backCode)
        if !backNonComments.isEmpty {
            return Self.trimLines(backNonComments, maxLines: 2)
        }
        let frontLines = Self.nonEmptyLines(in: frontCode)
        if !frontLines.isEmpty, !frontCode.contains("?") {
            return Self.trimLines(frontLines, maxLines: 2)
        }
        return Self.trimLines(Self.nonEmptyLines(in: backCode), maxLines: 2)
    }

    /// Archival multi-line Haskell code block tailored for `.systemLarge` (up to 4 lines).
    public var largeCodeBlock: String {
        let backLines = Self.nonEmptyLines(in: backCode)
        let backNonComments = Self.nonCommentLines(in: backCode)
        if !backNonComments.isEmpty {
            return Self.trimLines(backLines, maxLines: 4)
        }
        let frontLines = Self.nonEmptyLines(in: frontCode)
        if !frontLines.isEmpty, !frontCode.contains("?") {
            var combined = Array(frontLines.prefix(2))
            if let firstNote = backLines.first {
                combined.append(firstNote)
            }
            return Self.trimLines(combined, maxLines: 4)
        }
        return Self.trimLines(backLines, maxLines: 4)
    }

    /// Razor-sharp 1–2 line Haskell type signature or primary expression for `.accessoryRectangular`.
    public var lockScreenSignature: String {
        let backSignatures = Self.nonCommentLines(in: backCode)
            .map(Self.stripInlineComment)
            .filter { $0.contains("::") }
        if !backSignatures.isEmpty {
            return Self.trimLines(backSignatures, maxLines: 2)
        }

        let frontSignatures = Self.nonCommentLines(in: frontCode)
            .map(Self.stripInlineComment)
            .filter { $0.contains("::") && !$0.contains("?") }
        if !frontSignatures.isEmpty {
            return Self.trimLines(frontSignatures, maxLines: 2)
        }

        let backCodeLines = Self.nonCommentLines(in: backCode)
            .map(Self.stripInlineComment)
            .filter { !$0.isEmpty }
        if !backCodeLines.isEmpty {
            return Self.trimLines(backCodeLines, maxLines: 2)
        }

        let frontCodeLines = Self.nonCommentLines(in: frontCode)
            .map(Self.stripInlineComment)
            .filter { !$0.isEmpty && !$0.contains("?") }
        if !frontCodeLines.isEmpty {
            return Self.trimLines(frontCodeLines, maxLines: 2)
        }

        return compactCodePreview
    }

    /// Clean prose summary for Back Face explanations (normalized single-line whitespace).
    public var conciseAnswerSummary: String {
        Self.normalizeProse(backAnswer)
    }

    /// Concise guiding question for Front Face Medium/Large layouts.
    public var conciseFrontPrompt: String {
        Self.normalizeProse(frontPrompt)
    }

    /// Crisp core intuition takeaway for Back Face layouts (falls back to `conciseAnswerSummary`).
    public var conciseIntuitionNote: String {
        let normalized = Self.normalizeProse(intuitionNote)
        return normalized.isEmpty ? conciseAnswerSummary : normalized
    }

    private static func normalizeProse(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "  ", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func nonEmptyLines(in text: String) -> [String] {
        text
            .split(separator: "\n", omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    private static func nonCommentLines(in text: String) -> [String] {
        nonEmptyLines(in: text).filter { !$0.hasPrefix("--") }
    }

    private static func stripLeadingCommentMarker(_ line: String) -> String {
        var s = line.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("--") {
            s = String(s.dropFirst(2)).trimmingCharacters(in: .whitespaces)
        }
        return s
    }

    private static func stripInlineComment(_ line: String) -> String {
        guard let commentRange = line.range(of: "--") else {
            return line.trimmingCharacters(in: .whitespaces)
        }
        return line[..<commentRange.lowerBound].trimmingCharacters(in: .whitespaces)
    }

    private static func trimLines(_ lines: [String], maxLines: Int) -> String {
        lines.prefix(maxLines).joined(separator: "\n")
    }
}

// MARK: - Interactive Daily Card Snapshot State

/// Resolved display state for a widget timeline entry, combining the deterministic
/// daily deck rotation with persisted interactive flip and daily-cycle state.
public struct DailyCardState: Sendable, Hashable {
    public let card: DailyFlashcard
    public let isFlipped: Bool
    public let cardIndex: Int
    public let totalCards: Int

    public init(
        card: DailyFlashcard,
        isFlipped: Bool,
        cardIndex: Int,
        totalCards: Int
    ) {
        self.card = card
        self.isFlipped = isFlipped
        self.cardIndex = cardIndex
        self.totalCards = totalCards
    }
}

// MARK: - Daily Non-Repeating Card Engine

/// Deterministic daily flashcard selector backed by bundled `flashcards.json`.
///
/// Rotation Guarantee:
/// For a deck of size `N >= 2` (64 cards in production), `dayOrdinal` (integer calendar days since
/// 2025-01-01 in local timezone) is mapped via an affine permutation with a coprime stride
/// `gcd(stride, N) == 1` (`stride = 23` for `N = 64`):
///
///     index(d) = ((d mod N) * stride + offset) mod N
///
/// Mathematical invariants proved for ALL integers `d` (past, present, and 10+ years ahead):
/// 1. Strict daily non-repetition: `index(d + 1) - index(d) ≡ stride ≢ 0 (mod N)` ⇒ `card(d).id != card(d + 1).id`.
/// 2. Full deck coverage in every sliding `N`-day window: for ANY `d`, the `N` consecutive days
///    `[d, d + 1, ..., d + N - 1]` visit every card `0 ..< N` exactly once with zero duplicates.
public struct DailyCardStore: Sendable {
    public static let shared = DailyCardStore(bundle: .main)

    /// Preferred prime stride (`gcd(23, 64) == 1`). Jumps ~7 chapters ahead each day so even
    /// consecutive days never repeat the same chapter.
    public static let preferredStride: Int = 23
    private static let phaseOffset: Int = 7

    // Interactive state keys stored in UserDefaults (standard by default; no App Group required).
    private static let dailyOffsetDayKey = "com.michaelshu.haskelllearning.widget.dailyOffset.day"
    private static let dailyOffsetValueKey = "com.michaelshu.haskelllearning.widget.dailyOffset.value"
    private static let flipCompositeKey = "com.michaelshu.haskelllearning.widget.flip.compositeKey"
    private static let flipValueKey = "com.michaelshu.haskelllearning.widget.flip.isFlipped"

    public let cards: [DailyFlashcard]
    public let suiteName: String?

    public init(cards: [DailyFlashcard], suiteName: String? = nil) {
        self.cards = cards.isEmpty ? [Self.fallbackCard] : cards
        self.suiteName = suiteName
    }

    public init(bundle: Bundle = .main, suiteName: String? = nil) {
        let loaded = Self.loadBundledCards(from: bundle)
        self.cards = loaded.isEmpty ? [Self.fallbackCard] : loaded
        self.suiteName = suiteName
    }

    /// Loads cards directly from a known JSON file URL (useful for standalone verification harnesses).
    public static func loadCards(from url: URL) throws -> [DailyFlashcard] {
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode([DailyFlashcard].self, from: data)
    }

    /// Resolves `flashcards.json` from the widget `.appex` bundle root or `Data/` subdirectory.
    private static func loadBundledCards(from bundle: Bundle) -> [DailyFlashcard] {
        let candidateURLs: [URL?] = [
            bundle.url(forResource: "flashcards", withExtension: "json"),
            bundle.url(forResource: "flashcards", withExtension: "json", subdirectory: "Data"),
            bundle.url(forResource: "flashcards", withExtension: "json", subdirectory: "Resources/Data")
        ]

        for candidate in candidateURLs {
            guard let url = candidate else { continue }
            if let decoded = try? loadCards(from: url), !decoded.isEmpty {
                return decoded
            }
        }
        return [fallbackCard]
    }

    // MARK: Persistence Helpers (Safe `.standard` Default)

    private func resolveDefaults() -> UserDefaults {
        if let suiteName, !suiteName.isEmpty, let suiteDefaults = UserDefaults(suiteName: suiteName) {
            return suiteDefaults
        }
        return .standard
    }

    /// Calendar day key (`YYYY-MM-DD`) used to scope flip & daily-cycle offsets cleanly per day.
    public static func dayStorageKey(for date: Date, calendar: Calendar = .current) -> String {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        return String(
            format: "%04d-%02d-%02d",
            comps.year ?? 2026,
            comps.month ?? 1,
            comps.day ?? 1
        )
    }

    /// Persisted same-day cycle offset; automatically resets to `0` on the next calendar day.
    public func dailyOffset(for date: Date, calendar: Calendar = .current) -> Int {
        guard cards.count > 1 else { return 0 }
        let defaults = resolveDefaults()
        let todayKey = Self.dayStorageKey(for: date, calendar: calendar)
        guard defaults.string(forKey: Self.dailyOffsetDayKey) == todayKey else {
            return 0
        }
        let stored = defaults.integer(forKey: Self.dailyOffsetValueKey)
        return Self.positiveMod(stored, cards.count)
    }

    /// Persisted flip boolean scoped to the exact calendar day and card identifier.
    public func isFlipped(forCardId cardId: String, on date: Date, calendar: Calendar = .current) -> Bool {
        let defaults = resolveDefaults()
        let expectedComposite = "\(Self.dayStorageKey(for: date, calendar: calendar))|\(cardId)"
        guard defaults.string(forKey: Self.flipCompositeKey) == expectedComposite else {
            return false
        }
        return defaults.bool(forKey: Self.flipValueKey)
    }

    /// Resolves `(card, isFlipped, cardIndex, totalCards)` for the widget timeline at `date`.
    public func currentState(for date: Date, calendar: Calendar = .current) -> DailyCardState {
        let offset = dailyOffset(for: date, calendar: calendar)
        let idx = cardIndex(for: date, dailyOffset: offset, calendar: calendar)
        let activeCard = cards[idx]
        let flipped = isFlipped(forCardId: activeCard.id, on: date, calendar: calendar)
        return DailyCardState(
            card: activeCard,
            isFlipped: flipped,
            cardIndex: idx,
            totalCards: cards.count
        )
    }

    /// Toggles the front/back flip state for today's active card and persists synchronously.
    @discardableResult
    public func toggleFlip(for date: Date = Date(), calendar: Calendar = .current) -> DailyCardState {
        let defaults = resolveDefaults()
        let offset = dailyOffset(for: date, calendar: calendar)
        let idx = cardIndex(for: date, dailyOffset: offset, calendar: calendar)
        let activeCard = cards[idx]
        let composite = "\(Self.dayStorageKey(for: date, calendar: calendar))|\(activeCard.id)"
        let nextFlipped = !isFlipped(forCardId: activeCard.id, on: date, calendar: calendar)

        defaults.set(composite, forKey: Self.flipCompositeKey)
        defaults.set(nextFlipped, forKey: Self.flipValueKey)

        return DailyCardState(
            card: activeCard,
            isFlipped: nextFlipped,
            cardIndex: idx,
            totalCards: cards.count
        )
    }

    /// Advances today's card offset by one coprime step, landing cleanly on the new card's front face.
    @discardableResult
    public func advanceDailyCard(for date: Date = Date(), calendar: Calendar = .current) -> DailyCardState {
        let defaults = resolveDefaults()
        let todayKey = Self.dayStorageKey(for: date, calendar: calendar)
        let currentOffset = dailyOffset(for: date, calendar: calendar)
        let nextOffset = cards.count > 1 ? ((currentOffset + 1) % cards.count) : 0

        defaults.set(todayKey, forKey: Self.dailyOffsetDayKey)
        defaults.set(nextOffset, forKey: Self.dailyOffsetValueKey)

        let idx = cardIndex(for: date, dailyOffset: nextOffset, calendar: calendar)
        let nextCard = cards[idx]
        let composite = "\(todayKey)|\(nextCard.id)"
        defaults.set(composite, forKey: Self.flipCompositeKey)
        defaults.set(false, forKey: Self.flipValueKey)

        return DailyCardState(
            card: nextCard,
            isFlipped: false,
            cardIndex: idx,
            totalCards: cards.count
        )
    }

    // MARK: Calendar Day Ordinal & Permutation

    /// Integer calendar days elapsed since 2025-01-01 (local `startOfDay`).
    /// Uses `Calendar.dateComponents([.day], from:to:)` so DST 23h/25h transitions stay exact.
    public static func dayOrdinal(for date: Date, calendar: Calendar = .current) -> Int {
        var anchorComponents = DateComponents()
        anchorComponents.year = 2025
        anchorComponents.month = 1
        anchorComponents.day = 1

        let anchorStart: Date
        if let builtAnchor = calendar.date(from: anchorComponents) {
            anchorStart = calendar.startOfDay(for: builtAnchor)
        } else {
            anchorStart = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_735_689_600))
        }

        let targetStart = calendar.startOfDay(for: date)
        return calendar.dateComponents([.day], from: anchorStart, to: targetStart).day ?? 0
    }

    /// Computes a stride strictly coprime to `count` (returns `23` when `count == 64`).
    public static func coprimeStride(for count: Int) -> Int {
        guard count > 2 else { return 1 }
        var candidate = preferredStride % count
        if candidate < 2 {
            candidate = 2
        }
        for delta in 0..<count {
            let trial = ((candidate - 1 + delta) % (count - 1)) + 1
            if greatestCommonDivisor(trial, count) == 1 {
                return trial
            }
        }
        return 1
    }

    /// Deterministic coprime-stride permutation mapping any `dayOrdinal` into `0 ..< count`.
    public static func cardIndex(forDayOrdinal dayOrdinal: Int, count: Int) -> Int {
        guard count > 1 else { return 0 }
        let stride = coprimeStride(for: count)
        let normalizedDay = positiveMod(dayOrdinal, count)
        let offset = phaseOffset % count
        return (normalizedDay * stride + offset) % count
    }

    /// Returns the deterministic index in `cards` for a given calendar date and optional same-day offset.
    public func cardIndex(
        for date: Date,
        dailyOffset: Int = 0,
        calendar: Calendar = .current
    ) -> Int {
        let ordinal = Self.dayOrdinal(for: date, calendar: calendar) + dailyOffset
        return Self.cardIndex(forDayOrdinal: ordinal, count: cards.count)
    }

    /// Returns today's (or any date's) Haskell concept card.
    public func card(
        for date: Date,
        dailyOffset: Int = 0,
        calendar: Calendar = .current
    ) -> DailyFlashcard {
        let idx = cardIndex(for: date, dailyOffset: dailyOffset, calendar: calendar)
        return cards[idx]
    }

    /// Representative placeholder card used synchronously in `placeholder(in:)`.
    public var placeholderCard: DailyFlashcard {
        cards.first ?? Self.fallbackCard
    }

    /// Computes the exact local midnight `startOfDay` of the next calendar day.
    public static func nextMidnight(after date: Date, calendar: Calendar = .current) -> Date {
        let todayStart = calendar.startOfDay(for: date)
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: todayStart) {
            return calendar.startOfDay(for: tomorrow)
        }
        return todayStart.addingTimeInterval(86_400)
    }

    /// Formats `YYYY.MM.DD` purely via `Calendar` components (Sendable & zero `DateFormatter` overhead).
    public static func fullDateStamp(for date: Date, calendar: Calendar = .current) -> String {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        return String(
            format: "%04d.%02d.%02d",
            comps.year ?? 2026,
            comps.month ?? 1,
            comps.day ?? 1
        )
    }

    /// Formats `MM.DD` purely via `Calendar` components for compact Small/Medium headers.
    public static func shortDateStamp(for date: Date, calendar: Calendar = .current) -> String {
        let comps = calendar.dateComponents([.month, .day], from: date)
        return String(
            format: "%02d.%02d",
            comps.month ?? 1,
            comps.day ?? 1
        )
    }

    // MARK: Math Helpers

    private static func positiveMod(_ value: Int, _ modulus: Int) -> Int {
        let remainder = value % modulus
        return remainder >= 0 ? remainder : remainder + modulus
    }

    private static func greatestCommonDivisor(_ a: Int, _ b: Int) -> Int {
        var x = abs(a)
        var y = abs(b)
        while y != 0 {
            let t = x % y
            x = y
            y = t
        }
        return x
    }

    // MARK: Hardcoded Resilience Fallback

    public static let fallbackCard = DailyFlashcard(
        id: "fc-01",
        chapterId: 1,
        stageLabel: "第一阶段 · 纯函数基石",
        category: "核心概念",
        frontTitle: "引用透明（Referential Transparency）",
        frontPrompt: "什么是引用透明？为什么它是 Haskell 能够安全执行等式推理的前提？",
        frontCode: "let x = f 42 in x + x  ==  f 42 + f 42",
        backAnswer: "若一个表达式在程序任何位置都能被其求值结果替换，且不改变程序外部可观察行为，则称它具有引用透明性。纯函数没有隐式副作用，开发者与编译器都能像代数化简一样安全重构表达式。",
        backCode: "-- 纯函数：永远满足引用透明\nsquare :: Int -> Int\nsquare n = n * n",
        intuitionNote: "把函数当成数学公式而非指令步骤：看到等号 = 就真的意味着左右两端在任何上下文都可互换。"
    )
}
