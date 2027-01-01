import SwiftUI
import UIKit

/// Text size used everywhere in the app: the reader's own 5-step preference combined with the system text size.
///
/// Views read the combined value from `\.studioFontScale`. Only the preference is stored, so changing the system
/// text size never rewrites what the reader picked.
public struct ReaderFontScale: Hashable, Codable, Sendable, Identifiable, CaseIterable {
    public enum Step: String, CaseIterable, Sendable {
        case compact, standard, comfortable, large, extraLarge
    }

    public let step: Step
    /// System text size as a percentage of the default (`.large` = 100).
    public let systemPercent: Int

    public init(step: Step, systemPercent: Int = 100) {
        self.step = step
        self.systemPercent = systemPercent
    }

    public static let compact = ReaderFontScale(step: .compact)
    public static let standard = ReaderFontScale(step: .standard)
    public static let comfortable = ReaderFontScale(step: .comfortable)
    public static let large = ReaderFontScale(step: .large)
    public static let extraLarge = ReaderFontScale(step: .extraLarge)

    /// The five preferences, without any system text size applied.
    public static let allCases: [ReaderFontScale] = Step.allCases.map { ReaderFontScale(step: $0) }

    public var id: String { rawValue }

    /// Unique per rendered size, so it is safe as a layout cache key.
    public var rawValue: String {
        systemPercent == 100 ? step.rawValue : "\(step.rawValue)@\(systemPercent)"
    }

    /// Zero-based index (`0...4`) of the preference.
    public var stepIndex: Int { Step.allCases.firstIndex(of: step) ?? 1 }

    /// Text is big enough that side-by-side layouts stop fitting, whether by preference or system setting.
    public var isLargeText: Bool { scaleMultiplier >= 1.22 }

    // MARK: Combining with the system text size

    public func applying(_ category: UIContentSizeCategory) -> ReaderFontScale {
        ReaderFontScale(step: step, systemPercent: Self.systemPercent(for: category))
    }

    /// The same system text size with another preference.
    public func withStep(of other: ReaderFontScale) -> ReaderFontScale {
        ReaderFontScale(step: other.step, systemPercent: systemPercent)
    }

    static func systemPercent(for category: UIContentSizeCategory) -> Int {
        switch category {
        case .extraSmall: return 88
        case .small: return 93
        case .medium: return 97
        case .extraLarge: return 108
        case .extraExtraLarge: return 116
        case .extraExtraExtraLarge: return 125
        case .accessibilityMedium: return 136
        case .accessibilityLarge: return 146
        case .accessibilityExtraLarge: return 156
        case .accessibilityExtraExtraLarge: return 164
        case .accessibilityExtraExtraExtraLarge: return 170
        default: return 100
        }
    }

    /// Body text takes the full system factor. Larger titles take less of it, so headings stay above the body
    /// without a single word filling a phone's width.
    private func systemFactor(forBase baseSize: CGFloat) -> CGFloat {
        let growth = CGFloat(systemPercent - 100) / 100
        let share = min(max((28 - baseSize) / 11, 0), 1) * 0.55 + 0.45
        return min(1 + growth * share, 2.0 / stepMultiplier)
    }

    /// Code takes less of the system factor than prose: it does not reflow as well.
    private var systemCodeFactor: CGFloat {
        min(1 + CGFloat(systemPercent - 100) / 100 * 0.72, 1.7 / stepCodeMultiplier)
    }

    // MARK: Persistence

    /// Gracefully decodes persisted and legacy values (`"small"`, `"comfortable"`, `"xl"`, etc.).
    public static func fromStored(_ raw: String) -> ReaderFontScale {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "compact", "small": return .compact
        case "comfortable", "mediumlarge", "medium_large": return .comfortable
        case "large", "big": return .large
        case "extralarge", "extra_large", "xlarge", "xl", "huge": return .extraLarge
        default: return .standard
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        self = Self.fromStored((try? container.decode(String.self)) ?? "standard")
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(step.rawValue)
    }

    // MARK: Preference steps

    public var displayName: String {
        switch step {
        case .compact: return "小"
        case .standard: return "标准"
        case .comfortable: return "偏大"
        case .large: return "大"
        case .extraLarge: return "特大"
        }
    }

    public var canStepDown: Bool { step != .compact }
    public var canStepUp: Bool { step != .extraLarge }

    public func steppedDown() -> ReaderFontScale {
        ReaderFontScale(step: Step.allCases[max(stepIndex - 1, 0)], systemPercent: systemPercent)
    }

    public func steppedUp() -> ReaderFontScale {
        ReaderFontScale(step: Step.allCases[min(stepIndex + 1, Step.allCases.count - 1)], systemPercent: systemPercent)
    }

    // MARK: Sizes

    private var stepMultiplier: CGFloat {
        switch step {
        case .compact: return 0.88
        case .standard: return 1.00
        case .comfortable: return 1.12
        case .large: return 1.22
        case .extraLarge: return 1.32
        }
    }

    private var stepCodeMultiplier: CGFloat {
        switch step {
        case .compact: return 0.90
        case .standard: return 1.00
        case .comfortable: return 1.08
        case .large: return 1.15
        case .extraLarge: return 1.22
        }
    }

    private var stepBodyPointSize: CGFloat { 15 + CGFloat(stepIndex) * 2 }

    public var bodyPointSize: CGFloat {
        Self.halfPoint(stepBodyPointSize * systemFactor(forBase: 17))
    }

    public var codePointSize: CGFloat {
        let base: CGFloat
        switch step {
        case .compact: base = 13.0
        case .standard: base = 14.5
        case .comfortable: base = 15.5
        case .large: base = 16.5
        case .extraLarge: base = 17.5
        }
        return Self.halfPoint(base * systemCodeFactor)
    }

    public var lineSpacing: CGFloat {
        let base: CGFloat
        switch step {
        case .compact: base = 7.0
        case .standard: base = 9.0
        case .comfortable: base = 10.5
        case .large: base = 11.5
        case .extraLarge: base = 12.5
        }
        return Self.halfPoint(base * (1 + (systemFactor(forBase: 17) - 1) * 0.65))
    }

    /// Prose multiplier for spacing and metrics derived from body text.
    public var scaleMultiplier: CGFloat { stepMultiplier * systemFactor(forBase: 17) }

    public var codeScaleMultiplier: CGFloat { stepCodeMultiplier * systemCodeFactor }

    /// Scales a base UI/prose point size and aligns to crisp 0.5pt Retina increments.
    public func scaledPoints(_ baseSize: CGFloat) -> CGFloat {
        Self.halfPoint(baseSize * stepMultiplier * systemFactor(forBase: baseSize))
    }

    /// Scales a base monospace/code point size and aligns to crisp 0.5pt Retina increments.
    public func scaledCodePoints(_ baseSize: CGFloat) -> CGFloat {
        Self.halfPoint(baseSize * codeScaleMultiplier)
    }

    /// Reader surfaces follow the body size ramp, which is steeper than the UI ramp, and land on whole points.
    public func readerPoints(_ baseSize: CGFloat) -> CGFloat {
        (baseSize * stepBodyPointSize / 17 * systemFactor(forBase: baseSize)).rounded()
    }

    public var scaleFactor: CGFloat { bodyPointSize / 17.0 }

    private static func halfPoint(_ value: CGFloat) -> CGFloat {
        (value * 2.0).rounded() / 2.0
    }
}
