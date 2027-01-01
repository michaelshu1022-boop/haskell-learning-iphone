import Foundation

/// Light Step-2 drill kinds used when a section has no reduction / Typed Hole yet.
public enum SectionDrillKind: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case predictOutput
    case orderSteps

    public var id: String { rawValue }

    public var practiceKind: DailyPracticeKind {
        switch self {
        case .predictOutput: return .predictOutput
        case .orderSteps: return .orderSteps
        }
    }
}

public struct SectionDrillStep: Codable, Equatable, Hashable, Sendable {
    public let expression: String
    public let note: String

    public init(expression: String, note: String = "") {
        self.expression = expression
        self.note = note
    }
}

/// One section-bound micro-exercise from `section_drills.json`.
public struct SectionDrill: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: String
    public let kind: SectionDrillKind
    public let unlockSectionId: String
    public let prompt: String
    public let title: String?
    public let code: String?
    public let options: [String]
    public let correctIndex: Int
    public let optionNotes: [String]
    public let steps: [SectionDrillStep]
    public let explanation: String?

    public enum CodingKeys: String, CodingKey {
        case id, kind, unlockSectionId, prompt, title, code
        case options, correctIndex, optionNotes, steps, explanation
    }

    public init(
        id: String,
        kind: SectionDrillKind,
        unlockSectionId: String,
        prompt: String,
        title: String? = nil,
        code: String? = nil,
        options: [String] = [],
        correctIndex: Int = 0,
        optionNotes: [String] = [],
        steps: [SectionDrillStep] = [],
        explanation: String? = nil
    ) {
        self.id = id
        self.kind = kind
        self.unlockSectionId = unlockSectionId
        self.prompt = prompt
        self.title = title
        self.code = code
        self.options = options
        self.correctIndex = correctIndex
        self.optionNotes = optionNotes
        self.steps = steps
        self.explanation = explanation
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        kind = try c.decode(SectionDrillKind.self, forKey: .kind)
        unlockSectionId = try c.decode(String.self, forKey: .unlockSectionId)
        prompt = try c.decode(String.self, forKey: .prompt)
        title = try c.decodeIfPresent(String.self, forKey: .title)
        code = try c.decodeIfPresent(String.self, forKey: .code)
        options = try c.decodeIfPresent([String].self, forKey: .options) ?? []
        correctIndex = try c.decodeIfPresent(Int.self, forKey: .correctIndex) ?? 0
        optionNotes = try c.decodeIfPresent([String].self, forKey: .optionNotes) ?? []
        steps = try c.decodeIfPresent([SectionDrillStep].self, forKey: .steps) ?? []
        explanation = try c.decodeIfPresent(String.self, forKey: .explanation)
    }

    public func optionNote(at index: Int) -> String {
        guard optionNotes.indices.contains(index) else { return "" }
        return optionNotes[index]
    }
}

public struct SectionDrillDataset: Codable, Equatable, Sendable {
    public let drills: [SectionDrill]

    public init(drills: [SectionDrill]) {
        self.drills = drills
    }

    public static let empty = SectionDrillDataset(drills: [])
}

public extension SectionDrill {
    var displayOptions: [DisplayedQuizOption] {
        StableOptionOrder.indices(count: options.count, key: id).enumerated().map { position, index in
            DisplayedQuizOption(
                originalIndex: index,
                label: StableOptionOrder.label(forDisplayPosition: position),
                text: options[index]
            )
        }
    }

    /// Stable scrambled order for step-sorting drills (never the identity order).
    var scrambledStepIndices: [Int] {
        let count = steps.count
        guard count > 1 else { return Array(0..<count) }
        var order = StableOptionOrder.indices(count: count, key: "\(id)::order")
        if order == Array(0..<count) {
            order.swapAt(0, count - 1)
        }
        return order
    }
}
