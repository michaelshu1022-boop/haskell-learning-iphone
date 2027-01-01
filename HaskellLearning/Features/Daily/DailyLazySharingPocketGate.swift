import Foundation

/// Gates the daily `lazy-sharing` / `let-sharing` pocket prototype.
///
/// Other reduction variants keep the old “tap 拆一步 until NF” path. This gate only fires for the
/// one scenario that teaches sharing: guess how many times `1 + 2` runs, unpack the sealed thunk,
/// then walk the remaining rewrites by hand.
public enum DailyLazySharingPocketGate {
    public static let scenarioId = "lazy-sharing"
    public static let variantId = "let-sharing"

    public static func applies(scenarioId: String?, variantId: String?) -> Bool {
        scenarioId == Self.scenarioId && variantId == Self.variantId
    }

    public static func applies(scenario: ReductionScenario?, variant: ReductionVariant?) -> Bool {
        applies(scenarioId: scenario?.id, variantId: variant?.id)
    }
}

/// Progress through the pocket beat. Judgment comes first; unpacking is unlocked only after a correct guess.
public enum DailyLazySharingPocketPhase: String, Equatable, Sendable {
    /// Sealed thunk is on screen; the learner must pick how many times addition runs.
    case judging
    /// Correct guess recorded; the capsule is waiting for an explicit “拆开”.
    case readyToUnpack
    /// Pocket opened; remaining rewrites advance with the normal stepper.
    case walking
}

public struct DailyLazySharingJudgmentOption: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let detail: String
    public let isCorrect: Bool
    public let missReason: String

    public init(id: String, title: String, detail: String, isCorrect: Bool, missReason: String = "") {
        self.id = id
        self.title = title
        self.detail = detail
        self.isCorrect = isCorrect
        self.missReason = missReason
    }
}

public enum DailyLazySharingPocketCatalog {
    /// One key prediction for this lesson: Call-by-Need shares the thunk, so addition runs once.
    public static let judgmentPrompt = "小本本还没拆开。`1 + 2` 全程会算几次？"

    public static let judgmentOptions: [DailyLazySharingJudgmentOption] = [
        DailyLazySharingJudgmentOption(
            id: "once-shared",
            title: "1 次",
            detail: "算完记在小本本，两个 `x` 都抄同一份答案",
            isCorrect: true
        ),
        DailyLazySharingJudgmentOption(
            id: "twice-copy",
            title: "2 次",
            detail: "左边算一遍，右边再算一遍",
            isCorrect: false,
            missReason: "那是按名调用的抄作业：每个 `x` 各自拆包。Haskell 默认会把答案记在小本本上。"
        ),
        DailyLazySharingJudgmentOption(
            id: "eager-zero",
            title: "先算完再进 let",
            detail: "一见到 `1 + 2` 就立刻算掉，跟用没用无关",
            isCorrect: false,
            missReason: "那是急不可耐的求值。这里先打成待算小包，真有人用到 `x` 才拆。"
        )
    ]

    public static var correctOptionId: String {
        judgmentOptions.first(where: \.isCorrect)?.id ?? "once-shared"
    }
}

/// Pure stepper for the pocket beat. Safe to unit-test without SwiftUI.
public struct DailyLazySharingPocketProgress: Equatable, Sendable {
    public var phase: DailyLazySharingPocketPhase
    public var selectedOptionId: String?
    public var verifiedOptionId: String?
    public var wrongOptionIds: Set<String>
    public var judgmentPassed: Bool

    public init(
        phase: DailyLazySharingPocketPhase = .judging,
        selectedOptionId: String? = nil,
        verifiedOptionId: String? = nil,
        wrongOptionIds: Set<String> = [],
        judgmentPassed: Bool = false
    ) {
        self.phase = phase
        self.selectedOptionId = selectedOptionId
        self.verifiedOptionId = verifiedOptionId
        self.wrongOptionIds = wrongOptionIds
        self.judgmentPassed = judgmentPassed
    }

    public var canUnpack: Bool { phase == .readyToUnpack || phase == .walking }
    public var hasUnpacked: Bool { phase == .walking }

    public mutating func select(_ optionId: String) {
        selectedOptionId = optionId
    }

    /// Returns the miss reason when the guess is wrong; nil when it passes.
    @discardableResult
    public mutating func verifySelection(
        options: [DailyLazySharingJudgmentOption] = DailyLazySharingPocketCatalog.judgmentOptions
    ) -> String? {
        guard let selectedOptionId,
              let option = options.first(where: { $0.id == selectedOptionId }) else {
            return "先选出你的判断"
        }
        verifiedOptionId = selectedOptionId
        if option.isCorrect {
            judgmentPassed = true
            if phase == .judging {
                phase = .readyToUnpack
            }
            return nil
        }
        wrongOptionIds.insert(option.id)
        return option.missReason
    }

    public mutating func unpackIfAllowed() -> Bool {
        guard judgmentPassed else { return false }
        phase = .walking
        return true
    }

    /// Daily completion needs both the judgment and the last rewrite state.
    public func allowsCompletion(atNormalForm: Bool) -> Bool {
        judgmentPassed && hasUnpacked && atNormalForm
    }

    /// Block “拆一步” until the sealed pocket has been opened on purpose.
    public func allowsStepAdvance(fromStepIndex stepIndex: Int) -> Bool {
        if stepIndex == 0 { return hasUnpacked }
        return judgmentPassed
    }
}
