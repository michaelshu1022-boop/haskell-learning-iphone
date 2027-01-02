import CoreGraphics
import Foundation

// MARK: - 1. Chapters Dataset (`chapters.json` -> `[Chapter]`)

public struct Epigraph: Codable, Hashable, Sendable {
    public let quote: String
    public let source: String?

    public init(quote: String, source: String? = nil) {
        self.quote = quote
        self.source = source
    }
}

public struct ImperativeContrast: Codable, Hashable, Sendable {
    public let title: String
    public let imperativeLabel: String?
    public let imperative: String
    public let haskell: String
    public let insight: String

    public init(
        title: String,
        imperativeLabel: String? = nil,
        imperative: String,
        haskell: String,
        insight: String
    ) {
        self.title = title
        self.imperativeLabel = imperativeLabel
        self.imperative = imperative
        self.haskell = haskell
        self.insight = insight
    }
}

public struct DerivationStep: Codable, Hashable, Sendable, Identifiable {
    public let expression: String
    public let note: String

    public var id: String { "\(expression)::\(note)" }

    public init(expression: String, note: String) {
        self.expression = expression
        self.note = note
    }
}

public struct SectionDerivation: Codable, Hashable, Sendable {
    public let title: String
    public let steps: [DerivationStep]

    public init(title: String, steps: [DerivationStep]) {
        self.title = title
        self.steps = steps
    }
}

public struct PitfallCallout: Codable, Hashable, Sendable {
    public let title: String
    public let body: String
    public let wrongCode: String?
    public let rightCode: String?

    public init(
        title: String,
        body: String,
        wrongCode: String? = nil,
        rightCode: String? = nil
    ) {
        self.title = title
        self.body = body
        self.wrongCode = wrongCode
        self.rightCode = rightCode
    }
}

public struct CodeSnippet: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let title: String
    public let description: String
    public let code: String
    public let displayCode: String?
    public let typeQuery: String?
    public let expectedOutput: String?

    public var renderedCode: String {
        if let displayCode, !displayCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return displayCode
        }
        return code
    }

    public init(
        id: String,
        title: String,
        description: String,
        code: String,
        displayCode: String? = nil,
        typeQuery: String? = nil,
        expectedOutput: String? = nil
    ) {
        self.id = id
        self.title = title
        self.description = description
        self.code = code
        self.displayCode = displayCode
        self.typeQuery = typeQuery
        self.expectedOutput = expectedOutput
    }
}

public struct ChapterSection: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let heading: String
    public let lead: String?
    public let content: [String]
    public let imperativeContrast: ImperativeContrast?
    public let derivation: SectionDerivation?
    public let keyPoints: [String]?
    public let pitfall: PitfallCallout?
    public let code: CodeSnippet?
    public let extraCodes: [CodeSnippet]?
    public let embedReduction: String?

    private enum CodingKeys: String, CodingKey {
        case id, heading, lead, content, imperativeContrast, derivation
        case keyPoints, pitfall, code, extraCodes, embedReduction
    }

    public init(
        id: String,
        heading: String,
        lead: String? = nil,
        content: [String],
        imperativeContrast: ImperativeContrast? = nil,
        derivation: SectionDerivation? = nil,
        keyPoints: [String]? = nil,
        pitfall: PitfallCallout? = nil,
        code: CodeSnippet? = nil,
        extraCodes: [CodeSnippet]? = nil,
        embedReduction: String? = nil
    ) {
        self.id = id
        self.heading = heading
        self.lead = lead
        self.content = content
        self.imperativeContrast = imperativeContrast
        self.derivation = derivation
        self.keyPoints = keyPoints
        self.pitfall = pitfall
        self.code = code
        self.extraCodes = extraCodes
        self.embedReduction = embedReduction
    }
}

public struct PitfallSummaryItem: Codable, Hashable, Sendable, Identifiable {
    public let title: String
    public let detail: String

    public var id: String { title }

    public init(title: String, detail: String) {
        self.title = title
        self.detail = detail
    }
}

public struct QuizQuestion: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let question: String
    public let options: [String]
    public let correctIndex: Int
    /// Why each wrong option is wrong, parallel to `options`; the correct entry is empty.
    public let optionNotes: [String]
    public let hint: String
    public let explanation: String
    public let codeCheck: String?
    public let sectionId: String?

    private enum CodingKeys: String, CodingKey {
        case id, question, options, correctIndex, optionNotes, hint, explanation, codeCheck, sectionId
    }

    public init(
        id: String,
        question: String,
        options: [String],
        correctIndex: Int,
        optionNotes: [String] = [],
        hint: String,
        explanation: String,
        codeCheck: String? = nil,
        sectionId: String? = nil
    ) {
        self.id = id
        self.question = question
        self.options = options
        self.correctIndex = correctIndex
        self.optionNotes = optionNotes
        self.hint = hint
        self.explanation = explanation
        self.codeCheck = codeCheck
        self.sectionId = sectionId
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.question = try c.decode(String.self, forKey: .question)
        self.options = try c.decode([String].self, forKey: .options)
        self.correctIndex = try c.decode(Int.self, forKey: .correctIndex)
        self.optionNotes = try c.decodeIfPresent([String].self, forKey: .optionNotes) ?? []
        self.hint = try c.decodeIfPresent(String.self, forKey: .hint) ?? ""
        self.explanation = try c.decodeIfPresent(String.self, forKey: .explanation) ?? ""
        self.codeCheck = try c.decodeIfPresent(String.self, forKey: .codeCheck)
        let rawSectionId = try c.decodeIfPresent(String.self, forKey: .sectionId)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        self.sectionId = (rawSectionId?.isEmpty == false) ? rawSectionId : nil
    }

    /// Shown after a wrong pick: the reason for that option, or the question's hint when none is written.
    public func missReason(for optionIndex: Int) -> String {
        let note = optionNotes.indices.contains(optionIndex) ? optionNotes[optionIndex] : ""
        return (note.isEmpty ? hint : note).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

public struct ChapterExercise: Codable, Hashable, Sendable, Identifiable {
    public let prompt: String
    public let hint: String
    public let solution: String

    public var id: String { prompt }

    public init(prompt: String, hint: String, solution: String) {
        self.prompt = prompt
        self.hint = hint
        self.solution = solution
    }
}

public struct Chapter: Codable, Hashable, Sendable, Identifiable {
    public let id: Int
    public let slug: String
    public let partNumber: String
    public let lyahTitle: String
    public let title: String
    public let subtitle: String
    public let stage: String
    public let stageLabel: String
    public let difficulty: String
    public let readingMinutes: Int
    public let summary: String
    public let epigraph: Epigraph?
    public let learningGoals: [String]
    public let relatedReduction: String?
    public let relatedLab: String?
    public let hackageRefs: [String]
    public let sections: [ChapterSection]
    public let pitfallsSummary: [PitfallSummaryItem]?
    public let takeaways: [String]?
    public let nextChapterPreview: String?
    public let quizzes: [QuizQuestion]
    public let exercises: [ChapterExercise]

    public var formattedNumber: String {
        String(format: "%02d", id)
    }

    private enum CodingKeys: String, CodingKey {
        case id, slug, partNumber, lyahTitle, title, subtitle, stage, stageLabel
        case difficulty, readingMinutes, summary, epigraph, learningGoals
        case relatedReduction, relatedLab, hackageRefs
        case sections, pitfallsSummary, takeaways, nextChapterPreview, quizzes, exercises
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(Int.self, forKey: .id)
        self.slug = try c.decodeIfPresent(String.self, forKey: .slug) ?? "ch-\(id)"
        self.partNumber = try c.decodeIfPresent(String.self, forKey: .partNumber) ?? String(format: "%02d", id)
        self.lyahTitle = try c.decodeIfPresent(String.self, forKey: .lyahTitle) ?? ""
        self.title = try c.decode(String.self, forKey: .title)
        self.subtitle = try c.decodeIfPresent(String.self, forKey: .subtitle) ?? ""
        self.stage = try c.decodeIfPresent(String.self, forKey: .stage) ?? "core"
        self.stageLabel = try c.decodeIfPresent(String.self, forKey: .stageLabel) ?? "核心篇章"
        self.difficulty = try c.decodeIfPresent(String.self, forKey: .difficulty) ?? "进阶"
        self.readingMinutes = try c.decodeIfPresent(Int.self, forKey: .readingMinutes) ?? 15
        self.summary = try c.decodeIfPresent(String.self, forKey: .summary) ?? ""
        self.epigraph = try c.decodeIfPresent(Epigraph.self, forKey: .epigraph)
        self.learningGoals = try c.decodeIfPresent([String].self, forKey: .learningGoals) ?? []
        self.relatedReduction = try c.decodeIfPresent(String.self, forKey: .relatedReduction)
        self.relatedLab = try c.decodeIfPresent(String.self, forKey: .relatedLab)
        self.hackageRefs = try c.decodeIfPresent([String].self, forKey: .hackageRefs) ?? []
        self.sections = try c.decodeIfPresent([ChapterSection].self, forKey: .sections) ?? []
        self.pitfallsSummary = try c.decodeIfPresent([PitfallSummaryItem].self, forKey: .pitfallsSummary)
        self.takeaways = try c.decodeIfPresent([String].self, forKey: .takeaways)
        self.nextChapterPreview = try c.decodeIfPresent(String.self, forKey: .nextChapterPreview)
        self.quizzes = try c.decodeIfPresent([QuizQuestion].self, forKey: .quizzes) ?? []
        self.exercises = try c.decodeIfPresent([ChapterExercise].self, forKey: .exercises) ?? []
    }
}

// MARK: - 2. Chapter Knowledge Dataset (`chapter_knowledge.json` -> `[ChapterKnowledge]`)

public struct GhcExtensionItem: Codable, Hashable, Sendable, Identifiable {
    public let name: String
    public let pragma: String
    public let since: String
    public let status: String
    public let summary: String
    public let example: String

    public var id: String { name }
}

public struct DeepInsightItem: Codable, Hashable, Sendable, Identifiable {
    public let title: String
    public let tag: String
    public let source: String
    public let body: String
    public let code: String?

    public var id: String { title }
}

public struct ChapterKnowledge: Codable, Hashable, Sendable, Identifiable {
    public let chapterId: Int
    public let ghcExtensions: [GhcExtensionItem]
    public let deepInsights: [DeepInsightItem]
    public let relatedReductionIds: [String]
    public let relatedTypeclassIds: [String]

    public var id: Int { chapterId }

    private enum CodingKeys: String, CodingKey {
        case chapterId, ghcExtensions, deepInsights, relatedReductionIds, relatedTypeclassIds
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.chapterId = try c.decode(Int.self, forKey: .chapterId)
        self.ghcExtensions = try c.decodeIfPresent([GhcExtensionItem].self, forKey: .ghcExtensions) ?? []
        self.deepInsights = try c.decodeIfPresent([DeepInsightItem].self, forKey: .deepInsights) ?? []
        self.relatedReductionIds = try c.decodeIfPresent([String].self, forKey: .relatedReductionIds) ?? []
        self.relatedTypeclassIds = try c.decodeIfPresent([String].self, forKey: .relatedTypeclassIds) ?? []
    }
}

// MARK: - 3. Equational Reduction Scenarios (`reduction_scenarios.json` -> `[ReductionScenario]`)

public struct ReductionStep: Codable, Hashable, Sendable, Identifiable {
    public let before: String
    public let redex: String
    public let after: String
    public let rule: String
    public let ruleKind: String
    public let explanation: String
    public let heapNote: String?

    public var id: String { "\(before)|\(redex)|\(after)|\(rule)" }

    public var fullExpression: String {
        "\(before)\(redex)\(after)"
    }
}

public struct ReductionVariant: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let label: String
    public let shortLabel: String
    public let expression: String
    public let summary: String
    public let relatedChapterId: Int
    /// Section after which this exercise only uses material the learner has met.
    public let unlockSectionId: String?
    public let steps: [ReductionStep]

    /// `steps` lists expression states, so N states are N - 1 rewrites. The UI counts rewrites as "步".
    public var rewriteCount: Int { max(steps.count - 1, 0) }

    private enum CodingKeys: String, CodingKey {
        case id, label, shortLabel, expression, summary, relatedChapterId, unlockSectionId, steps
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.label = try c.decode(String.self, forKey: .label)
        self.shortLabel = try c.decodeIfPresent(String.self, forKey: .shortLabel) ?? label
        self.expression = try c.decode(String.self, forKey: .expression)
        self.summary = try c.decodeIfPresent(String.self, forKey: .summary) ?? ""
        self.relatedChapterId = try c.decodeIfPresent(Int.self, forKey: .relatedChapterId) ?? 1
        self.unlockSectionId = try c.decodeIfPresent(String.self, forKey: .unlockSectionId)
        self.steps = try c.decodeIfPresent([ReductionStep].self, forKey: .steps) ?? []
    }
}

public struct ReductionScenario: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let num: String
    public let title: String
    public let shortTitle: String
    public let enTitle: String
    public let tagline: String
    public let relatedChapterId: Int
    public let relatedChapterLabel: String
    public let variants: [ReductionVariant]

    private enum CodingKeys: String, CodingKey {
        case id, num, title, shortTitle, enTitle, tagline, relatedChapterId, relatedChapterLabel, variants
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.num = try c.decodeIfPresent(String.self, forKey: .num) ?? "01"
        self.title = try c.decode(String.self, forKey: .title)
        self.shortTitle = try c.decodeIfPresent(String.self, forKey: .shortTitle) ?? title
        self.enTitle = try c.decodeIfPresent(String.self, forKey: .enTitle) ?? ""
        self.tagline = try c.decodeIfPresent(String.self, forKey: .tagline) ?? ""
        self.relatedChapterId = try c.decodeIfPresent(Int.self, forKey: .relatedChapterId) ?? 1
        self.relatedChapterLabel = try c.decodeIfPresent(String.self, forKey: .relatedChapterLabel) ?? "第 \(relatedChapterId) 章"
        self.variants = try c.decodeIfPresent([ReductionVariant].self, forKey: .variants) ?? []
    }
}

// MARK: - 4. Typeclass Graph & Typed Holes (`typeclass_graph.json` -> `TypeclassGraphDataset`)

public struct TypeclassCluster: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let labelZh: String
    public let labelEn: String
    public let x: Double
    public let y: Double
    public let width: Double
    public let height: Double

    private enum CodingKeys: String, CodingKey {
        case id, labelZh, labelEn, x, y, width, height
    }

    public init(
        id: String,
        labelZh: String,
        labelEn: String,
        x: Double = 0,
        y: Double = 0,
        width: Double = 0,
        height: Double = 0
    ) {
        self.id = id
        self.labelZh = labelZh
        self.labelEn = labelEn
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.labelZh = try c.decode(String.self, forKey: .labelZh)
        self.labelEn = try c.decodeIfPresent(String.self, forKey: .labelEn) ?? labelZh
        self.x = try c.decodeIfPresent(Double.self, forKey: .x) ?? 0
        self.y = try c.decodeIfPresent(Double.self, forKey: .y) ?? 0
        self.width = try c.decodeIfPresent(Double.self, forKey: .width) ?? 0
        self.height = try c.decodeIfPresent(Double.self, forKey: .height) ?? 0
    }
}

public struct TypeclassLaw: Codable, Hashable, Sendable, Identifiable {
    public let name: String
    public let equation: String
    public let explanation: String

    public var id: String { "\(name)::\(equation)" }
}

public struct TypeclassInstanceExample: Codable, Hashable, Sendable, Identifiable {
    public let container: String   // e.g. "Maybe", "[]", "Either e", "(->) r", "IO"
    public let snippet: String     // concise Haskell instance implementation/behavior
    public let note: String        // 1-line intuition

    public var id: String { container }

    // Backwards-compatible aliases matching legacy `TypeclassInstanceNote` JSON & view accessors
    public var typeName: String { container }
    public var behavior: String { note }
    public var example: String? { snippet.isEmpty ? nil : snippet }

    public init(container: String, snippet: String, note: String) {
        self.container = container
        self.snippet = snippet
        self.note = note
    }

    public init(typeName: String, behavior: String, example: String? = nil) {
        self.container = typeName
        self.snippet = example ?? ""
        self.note = behavior
    }

    private enum CodingKeys: String, CodingKey {
        case container, snippet, note
        case typeName, behavior, example
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let container = try c.decodeIfPresent(String.self, forKey: .container) {
            self.container = container
            let decodedSnippet = try c.decodeIfPresent(String.self, forKey: .snippet)
                ?? (try c.decodeIfPresent(String.self, forKey: .example) ?? "")
            let decodedNote = try c.decodeIfPresent(String.self, forKey: .note)
                ?? (try c.decodeIfPresent(String.self, forKey: .behavior) ?? "")
            self.snippet = decodedSnippet
            self.note = decodedNote
        } else {
            self.container = try c.decode(String.self, forKey: .typeName)
            self.note = try c.decodeIfPresent(String.self, forKey: .behavior) ?? ""
            self.snippet = try c.decodeIfPresent(String.self, forKey: .example) ?? ""
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(container, forKey: .container)
        try c.encode(snippet, forKey: .snippet)
        try c.encode(note, forKey: .note)
    }
}

public typealias TypeclassInstanceNote = TypeclassInstanceExample

public struct TypeclassNode: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let cluster: String
    public let x: Double
    public let y: Double
    public let kind: String
    public let kindShort: String
    public let module: String
    public let hackageUrl: String
    public let chapterId: Int
    public let chapterLabel: String
    public let superclasses: [String]
    public let subclasses: [String]
    public let companions: [String]?
    public let intuition: String
    public let minimalDefinition: String
    public let coreSignature: String
    public let laws: [TypeclassLaw]
    public let instances: [TypeclassInstanceExample]

    private enum CodingKeys: String, CodingKey {
        case id, cluster, x, y, kind, kindShort, module, hackageUrl
        case chapterId, chapterLabel, superclasses, subclasses, companions
        case intuition, minimalDefinition, coreSignature, laws, instances
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.cluster = try c.decodeIfPresent(String.self, forKey: .cluster) ?? "core"
        self.x = try c.decodeIfPresent(Double.self, forKey: .x) ?? 0
        self.y = try c.decodeIfPresent(Double.self, forKey: .y) ?? 0
        self.kind = try c.decodeIfPresent(String.self, forKey: .kind) ?? "(* -> *) -> Constraint"
        self.kindShort = try c.decodeIfPresent(String.self, forKey: .kindShort) ?? kind
        self.module = try c.decodeIfPresent(String.self, forKey: .module) ?? "Prelude"
        self.hackageUrl = try c.decodeIfPresent(String.self, forKey: .hackageUrl) ?? "https://hackage.haskell.org/package/base"
        self.chapterId = try c.decodeIfPresent(Int.self, forKey: .chapterId) ?? 1
        self.chapterLabel = try c.decodeIfPresent(String.self, forKey: .chapterLabel) ?? "第 \(chapterId) 章"
        self.superclasses = try c.decodeIfPresent([String].self, forKey: .superclasses) ?? []
        self.subclasses = try c.decodeIfPresent([String].self, forKey: .subclasses) ?? []
        self.companions = try c.decodeIfPresent([String].self, forKey: .companions)
        self.intuition = try c.decodeIfPresent(String.self, forKey: .intuition) ?? ""
        self.minimalDefinition = try c.decodeIfPresent(String.self, forKey: .minimalDefinition) ?? ""
        self.coreSignature = try c.decodeIfPresent(String.self, forKey: .coreSignature) ?? ""
        self.laws = try c.decodeIfPresent([TypeclassLaw].self, forKey: .laws) ?? []
        self.instances = try c.decodeIfPresent([TypeclassInstanceExample].self, forKey: .instances) ?? []
    }
}

public struct TypeclassEdgeLabelPos: Codable, Hashable, Sendable {
    public let x: Double
    public let y: Double
}

public struct TypeclassEdge: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let from: String
    public let to: String
    public let relation: String
    public let label: String?
    public let path: String?
    public let labelPos: TypeclassEdgeLabelPos?
}

public struct TypedHoleStep: Codable, Hashable, Sendable, Identifiable {
    public let step: Int
    public let source: String
    public let constraint: String
    public let detail: String

    public var id: Int { step }
}

public struct TypedHoleCandidate: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let code: String
    public let typeSignature: String
    public let isValid: Bool
    public let evalResult: String?
    public let ghcError: String?
    public let explanation: String

    private enum CodingKeys: String, CodingKey {
        case id, code, typeSignature, isValid, evalResult, ghcError, explanation
    }
}

public struct TypedHoleChallenge: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let title: String
    public let conceptTag: String
    public let relatedTypeclass: String?
    public let unlockSectionId: String?
    public let exprBefore: String
    public let exprAfter: String
    public let holeDisplay: String
    public let fullTemplate: String
    public let inferredHoleType: String
    public let ghcHoleDiagnostic: String
    public let unificationSteps: [TypedHoleStep]
    public let candidates: [TypedHoleCandidate]

    private enum CodingKeys: String, CodingKey {
        case id, title, conceptTag, relatedTypeclass, unlockSectionId, exprBefore, exprAfter
        case holeDisplay, fullTemplate, inferredHoleType, ghcHoleDiagnostic
        case unificationSteps, candidates
    }
}

public struct TypeclassGraphDataset: Codable, Hashable, Sendable {
    public let clusters: [TypeclassCluster]
    public let nodes: [TypeclassNode]
    public let edges: [TypeclassEdge]
    public let typedHoles: [TypedHoleChallenge]

    public static let empty = TypeclassGraphDataset(clusters: [], nodes: [], edges: [], typedHoles: [])
}

// MARK: - 4a. Pre-Warmed Typed Holes Render Models (0ms Instant Tab Switch)

public struct PreparedTypedHoleCandidate: Identifiable, Sendable {
    public let candidate: TypedHoleCandidate
    public let highlightedCode: AttributedString
    public let highlightedTypeSignature: AttributedString
    public let renderedExplanation: AttributedString

    public var id: String { candidate.id }

    public init(
        candidate: TypedHoleCandidate,
        highlightedCode: AttributedString,
        highlightedTypeSignature: AttributedString,
        renderedExplanation: AttributedString
    ) {
        self.candidate = candidate
        self.highlightedCode = highlightedCode
        self.highlightedTypeSignature = highlightedTypeSignature
        self.renderedExplanation = renderedExplanation
    }
}

public struct PreparedTypedHoleStep: Identifiable, Sendable {
    public let step: TypedHoleStep
    public let highlightedConstraint: AttributedString
    public let renderedDetail: AttributedString

    public var id: Int { step.id }

    public init(
        step: TypedHoleStep,
        highlightedConstraint: AttributedString,
        renderedDetail: AttributedString
    ) {
        self.step = step
        self.highlightedConstraint = highlightedConstraint
        self.renderedDetail = renderedDetail
    }
}

public struct PreparedTypedHole: Identifiable, Sendable {
    public let cacheKey: String
    public let hole: TypedHoleChallenge
    public let renderedTitle: AttributedString
    public let highlightedExprBefore: AttributedString
    public let highlightedExprAfter: AttributedString
    public let highlightedInferredType: AttributedString
    public let diagnosticText: AttributedString
    public let candidates: [PreparedTypedHoleCandidate]
    public let candidatesById: [String: PreparedTypedHoleCandidate]
    public let unificationSteps: [PreparedTypedHoleStep]

    public var id: String { hole.id }

    public init(
        cacheKey: String,
        hole: TypedHoleChallenge,
        renderedTitle: AttributedString,
        highlightedExprBefore: AttributedString,
        highlightedExprAfter: AttributedString,
        highlightedInferredType: AttributedString,
        diagnosticText: AttributedString,
        candidates: [PreparedTypedHoleCandidate],
        unificationSteps: [PreparedTypedHoleStep]
    ) {
        self.cacheKey = cacheKey
        self.hole = hole
        self.renderedTitle = renderedTitle
        self.highlightedExprBefore = highlightedExprBefore
        self.highlightedExprAfter = highlightedExprAfter
        self.highlightedInferredType = highlightedInferredType
        self.diagnosticText = diagnosticText
        self.candidates = candidates
        self.candidatesById = Dictionary(uniqueKeysWithValues: candidates.map { ($0.id, $0) })
        self.unificationSteps = unificationSteps
    }
}

/// Thread-safe off-main-thread builder for `PreparedTypedHole` instances.
public enum PreparedTypedHoleBuilder {
    public static func cacheKey(paletteKey: String, fontScale: ReaderFontScale) -> String {
        "\(paletteKey)::\(fontScale.rawValue)"
    }

    public static func build(
        hole: TypedHoleChallenge,
        palette: EditorialPalette,
        fontScale: ReaderFontScale
    ) -> PreparedTypedHole {
        let onDark = palette.isDark
        let titleCodeSize = fontScale.scaledCodePoints(22)
        let explanationCodeSize = fontScale.scaledCodePoints(14)
        let detailCodeSize = fontScale.scaledCodePoints(13)

        let renderedTitle = EditorialInlineMarkdown.render(
            hole.title,
            palette: palette,
            codePointSize: titleCodeSize,
            showCodeBackground: false
        )
        let exprBefore = HaskellSyntaxHighlighter.highlight(hole.exprBefore, onDarkWell: onDark)
        let exprAfter = HaskellSyntaxHighlighter.highlight(hole.exprAfter, onDarkWell: onDark)
        let inferredType = HaskellSyntaxHighlighter.highlight(hole.inferredHoleType, onDarkWell: onDark)
        let diagnostic = AttributedString(hole.ghcHoleDiagnostic)

        let preparedCandidates = hole.displayCandidates.map { candidate in
            PreparedTypedHoleCandidate(
                candidate: candidate,
                highlightedCode: HaskellSyntaxHighlighter.highlight(candidate.code, onDarkWell: onDark),
                highlightedTypeSignature: HaskellSyntaxHighlighter.highlight(candidate.typeSignature, onDarkWell: onDark),
                renderedExplanation: EditorialInlineMarkdown.render(
                    candidate.explanation,
                    palette: palette,
                    codePointSize: explanationCodeSize,
                    showCodeBackground: true
                )
            )
        }

        let preparedSteps = hole.unificationSteps.map { step in
            PreparedTypedHoleStep(
                step: step,
                highlightedConstraint: HaskellSyntaxHighlighter.highlight(step.constraint, onDarkWell: onDark),
                renderedDetail: EditorialInlineMarkdown.render(
                    step.detail,
                    palette: palette,
                    codePointSize: detailCodeSize,
                    showCodeBackground: true
                )
            )
        }

        return PreparedTypedHole(
            cacheKey: cacheKey(paletteKey: palette.cacheKey, fontScale: fontScale),
            hole: hole,
            renderedTitle: renderedTitle,
            highlightedExprBefore: exprBefore,
            highlightedExprAfter: exprAfter,
            highlightedInferredType: inferredType,
            diagnosticText: diagnostic,
            candidates: preparedCandidates,
            unificationSteps: preparedSteps
        )
    }

    public static func buildAll(
        holes: [TypedHoleChallenge],
        palette: EditorialPalette,
        fontScale: ReaderFontScale
    ) -> [PreparedTypedHole] {
        holes.map { build(hole: $0, palette: palette, fontScale: fontScale) }
    }
}

// MARK: - 4b. Typeclass Progress State, Presentation Modes & Precomputed Layout Geometry

/// Single-primary-state learning progress marker for Typeclass Graph nodes (Plan §2.7).
/// Precedence: `todayRelevant` > `holeSolved` > `chapterRead` > `dueReview` > `notStarted`.
public enum TypeclassNodeProgressState: String, CaseIterable, Hashable, Sendable {
    case todayRelevant
    case holeSolved
    case chapterRead
    case dueReview
    case notStarted

    public var accessibilityLabel: String {
        switch self {
        case .todayRelevant: return "今日相关"
        case .holeSolved: return "已推导"
        case .chapterRead: return "已读章节"
        case .dueReview: return "待复习"
        case .notStarted: return "未开始"
        }
    }
}

/// Presentation mode governing how `TypeclassLayoutEngine` lays out the graph for Regular vs. Compact viewports.
public enum TypeclassCanvasPresentationMode: Equatable, Hashable, Sendable {
    case regularAll
    case regularCluster(String)
    case compactCluster(clusterId: String, maxCanvasWidth: CGFloat)
    case compactSpine(maxCanvasWidth: CGFloat)

    /// Floors `maxCanvasWidth` into 8pt buckets (minimum 280pt) so cache lookups stay O(1)
    /// across minor safe-area / rotation fluctuations while strictly never exceeding `maxCanvasWidth`.
    public static func quantizedCompactWidth(_ width: CGFloat) -> Int {
        let clamped = max(280, width.isFinite ? width : 378)
        return max(280, Int(floor(clamped / 8.0)) * 8)
    }

    public var cacheKey: String {
        switch self {
        case .regularAll:
            return "ALL"
        case .regularCluster(let clusterId):
            return clusterId
        case .compactCluster(let clusterId, let maxCanvasWidth):
            return "compact::cluster::\(clusterId)::w\(Self.quantizedCompactWidth(maxCanvasWidth))"
        case .compactSpine(let maxCanvasWidth):
            return "compact::spine::w\(Self.quantizedCompactWidth(maxCanvasWidth))"
        }
    }

    public var isCompact: Bool {
        switch self {
        case .regularAll, .regularCluster:
            return false
        case .compactCluster, .compactSpine:
            return true
        }
    }
}

public struct PrecomputedTypeclassCluster: Identifiable, Equatable, Sendable {
    public let cluster: TypeclassCluster
    public let rect: CGRect

    public var id: String { cluster.id }

    public init(cluster: TypeclassCluster, rect: CGRect) {
        self.cluster = cluster
        self.rect = rect
    }
}

public struct PrecomputedTypeclassNode: Identifiable, Equatable, Sendable {
    public let node: TypeclassNode
    public let rect: CGRect
    public let layer: Int
    public let normalizedCenter: CGPoint

    public var id: String { node.id }
    public var center: CGPoint { CGPoint(x: rect.midX, y: rect.midY) }

    public init(node: TypeclassNode, rect: CGRect, layer: Int, normalizedCenter: CGPoint) {
        self.node = node
        self.rect = rect
        self.layer = layer
        self.normalizedCenter = normalizedCenter
    }
}

public struct PrecomputedTypeclassEdge: Identifiable, Equatable, Sendable {
    public let edge: TypeclassEdge
    public let start: CGPoint
    public let control1: CGPoint
    public let control2: CGPoint
    public let end: CGPoint
    public let arrowTip: CGPoint
    public let arrowLeft: CGPoint
    public let arrowRight: CGPoint
    public let labelText: String?
    public let labelCenter: CGPoint?
    public let isSuperclass: Bool

    public var id: String { edge.id }

    public init(
        edge: TypeclassEdge,
        start: CGPoint,
        control1: CGPoint,
        control2: CGPoint,
        end: CGPoint,
        arrowTip: CGPoint,
        arrowLeft: CGPoint,
        arrowRight: CGPoint,
        labelText: String?,
        labelCenter: CGPoint?,
        isSuperclass: Bool
    ) {
        self.edge = edge
        self.start = start
        self.control1 = control1
        self.control2 = control2
        self.end = end
        self.arrowTip = arrowTip
        self.arrowLeft = arrowLeft
        self.arrowRight = arrowRight
        self.labelText = labelText
        self.labelCenter = labelCenter
        self.isSuperclass = isSuperclass
    }
}

public struct PrecomputedTypeclassLayout: Equatable, Sendable {
    public let layoutKey: String
    public let canvasSize: CGSize
    public let clusters: [PrecomputedTypeclassCluster]
    public let nodes: [PrecomputedTypeclassNode]
    public let nodesById: [String: PrecomputedTypeclassNode]
    public let edges: [PrecomputedTypeclassEdge]

    public init(
        layoutKey: String,
        canvasSize: CGSize,
        clusters: [PrecomputedTypeclassCluster],
        nodes: [PrecomputedTypeclassNode],
        nodesById: [String: PrecomputedTypeclassNode],
        edges: [PrecomputedTypeclassEdge]
    ) {
        self.layoutKey = layoutKey
        self.canvasSize = canvasSize
        self.clusters = clusters
        self.nodes = nodes
        self.nodesById = nodesById
        self.edges = edges
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.layoutKey == rhs.layoutKey && lhs.canvasSize == rhs.canvasSize
    }

    public static let empty = PrecomputedTypeclassLayout(
        layoutKey: "empty",
        canvasSize: CGSize(width: 960, height: 640),
        clusters: [],
        nodes: [],
        nodesById: [:],
        edges: []
    )
}

/// Pure, thread-safe Sugiyama DAG auto-layout engine executed once off-main-thread during repository load.
public enum TypeclassLayoutEngine {
    /// Canonical top-down effect spine node ordering for `.compactSpine` and `CurriculumRepository.effectSpineNodeIds()`.
    public static let canonicalEffectSpineNodeIds: [String] = [
        "Functor",
        "Applicative",
        "Alternative",
        "Monad",
        "MonadPlus",
        "MonadFail",
        "MonadIO",
        "MonadTrans"
    ]

    private static let nodeWidth: CGFloat = 156
    private static let nodeHeight: CGFloat = 56
    private static let hGap: CGFloat = 24
    private static let vGap: CGFloat = 58
    private static let clusterPadX: CGFloat = 20
    private static let clusterPadTop: CGFloat = 48
    private static let clusterPadBottom: CGFloat = 18
    private static let clusterGapX: CGFloat = 38
    private static let clusterGapY: CGFloat = 38
    private static let outerMargin: CGFloat = 32

    /// Unified entry point dispatching Regular modes directly to the preserved 28-node 5-cluster DAG
    /// and Compact modes to `computeCompact(dataset:mode:)`.
    public static func compute(
        dataset: TypeclassGraphDataset,
        mode: TypeclassCanvasPresentationMode
    ) -> PrecomputedTypeclassLayout {
        switch mode {
        case .regularAll:
            return compute(dataset: dataset, clusterFilter: "ALL")
        case .regularCluster(let clusterId):
            return compute(dataset: dataset, clusterFilter: clusterId)
        case .compactCluster, .compactSpine:
            return computeCompact(dataset: dataset, mode: mode)
        }
    }

    /// Phone / narrow Split View layout engine guaranteeing `canvasSize.width <= maxCanvasWidth`,
    /// at most 2 nodes per horizontal row, >= 44pt tap targets (`52pt` height), and intra-canvas edges only.
    public static func computeCompact(
        dataset: TypeclassGraphDataset,
        mode: TypeclassCanvasPresentationMode
    ) -> PrecomputedTypeclassLayout {
        let visibleNodes: [TypeclassNode]
        let clusterMeta: TypeclassCluster
        let targetWidth: CGFloat
        let isSpine: Bool

        switch mode {
        case .regularAll:
            return compute(dataset: dataset, clusterFilter: "ALL")
        case .regularCluster(let clusterId):
            return compute(dataset: dataset, clusterFilter: clusterId)
        case .compactCluster(let clusterId, let maxCanvasWidth):
            visibleNodes = dataset.nodes.filter { $0.cluster == clusterId }
            clusterMeta = dataset.clusters.first(where: { $0.id == clusterId })
                ?? TypeclassCluster(id: clusterId, labelZh: clusterId, labelEn: clusterId)
            targetWidth = CGFloat(TypeclassCanvasPresentationMode.quantizedCompactWidth(maxCanvasWidth))
            isSpine = false
        case .compactSpine(let maxCanvasWidth):
            let byId = Dictionary(uniqueKeysWithValues: dataset.nodes.map { ($0.id, $0) })
            let spineNodes = canonicalEffectSpineNodeIds.compactMap { byId[$0] }
            visibleNodes = spineNodes.isEmpty
                ? dataset.nodes.filter { $0.cluster == "container-effect" }
                : spineNodes
            clusterMeta = TypeclassCluster(
                id: "effect-spine",
                labelZh: "核心效应脊柱",
                labelEn: "Effect Spine"
            )
            targetWidth = CGFloat(TypeclassCanvasPresentationMode.quantizedCompactWidth(maxCanvasWidth))
            isSpine = true
        }

        guard !visibleNodes.isEmpty else { return .empty }

        // Compact canvases render ONLY intra-canvas edges (cross-cluster links live in Specimen Sheet).
        let visibleNodeIds = Set(visibleNodes.map(\.id))
        let visibleEdges = dataset.edges.filter {
            visibleNodeIds.contains($0.from) && visibleNodeIds.contains($0.to)
        }

        let rows = buildCompactRows(
            clusterId: clusterMeta.id,
            isSpine: isSpine,
            nodes: visibleNodes,
            edges: visibleEdges
        )

        // Generous world-space margins enclosing full card height, selected 1.036x scale,
        // 3.6pt outer halo + 2pt stroke, and progress badges without bottom-row clipping (e.g. MonadFix).
        let compactOuterMargin: CGFloat = 16
        let compactClusterPadX: CGFloat = targetWidth >= 340 ? 14 : 10
        let compactClusterPadTop: CGFloat = 44
        let compactClusterPadBottom: CGFloat = 22
        let compactHGap: CGFloat = targetWidth >= 340 ? 16 : 12
        let compactVGap: CGFloat = rows.count >= 5 ? 32 : 40
        let compactNodeHeight: CGFloat = 52

        let maxTwoColNodeWidth = floor(
            (targetWidth - compactOuterMargin * 2 - compactClusterPadX * 2 - compactHGap) / 2.0
        )
        let compactNodeWidth = min(148, max(108, maxTwoColNodeWidth))

        let maxCountInRow = min(2, max(1, rows.map(\.count).max() ?? 1))
        let contentWidth = CGFloat(maxCountInRow) * compactNodeWidth + CGFloat(max(0, maxCountInRow - 1)) * compactHGap
        let maxClusterWidth = targetWidth - compactOuterMargin * 2
        let minHeaderWidth = min(maxClusterWidth, 220)
        let clusterWidth = min(maxClusterWidth, max(contentWidth + compactClusterPadX * 2, minHeaderWidth))
        let innerWidth = max(contentWidth, clusterWidth - compactClusterPadX * 2)

        let contentHeight = CGFloat(rows.count) * compactNodeHeight + CGFloat(max(0, rows.count - 1)) * compactVGap
        let clusterHeight = compactClusterPadTop + contentHeight + compactClusterPadBottom
        let clusterRect = CGRect(
            x: compactOuterMargin,
            y: compactOuterMargin,
            width: clusterWidth,
            height: clusterHeight
        )
        let baseCanvasSize = CGSize(
            width: clusterWidth + compactOuterMargin * 2,
            height: clusterHeight + compactOuterMargin * 2
        )

        var laidOutNodes: [PrecomputedTypeclassNode] = []
        laidOutNodes.reserveCapacity(visibleNodes.count)
        var nodesById: [String: PrecomputedTypeclassNode] = [:]
        nodesById.reserveCapacity(visibleNodes.count)

        for (rowIdx, row) in rows.enumerated() {
            let y = clusterRect.minY + compactClusterPadTop + CGFloat(rowIdx) * (compactNodeHeight + compactVGap)
            let rowWidth = CGFloat(row.count) * compactNodeWidth + CGFloat(max(0, row.count - 1)) * compactHGap
            let startX = clusterRect.minX + compactClusterPadX + (innerWidth - rowWidth) * 0.5

            for (colIdx, node) in row.enumerated() {
                let x = startX + CGFloat(colIdx) * (compactNodeWidth + compactHGap)
                let rect = CGRect(x: x, y: y, width: compactNodeWidth, height: compactNodeHeight)
                let norm = CGPoint(
                    x: min(max(rect.midX / baseCanvasSize.width, 0.05), 0.95),
                    y: min(max(rect.midY / baseCanvasSize.height, 0.05), 0.95)
                )
                let laid = PrecomputedTypeclassNode(
                    node: node,
                    rect: rect,
                    layer: rowIdx,
                    normalizedCenter: norm
                )
                laidOutNodes.append(laid)
                nodesById[laid.id] = laid
            }
        }

        let laidOutEdges = routeEdges(
            edges: visibleEdges,
            nodesById: nodesById,
            allNodes: laidOutNodes,
            compactCanvasBounds: CGRect(origin: .zero, size: baseCanvasSize)
        )

        // Guarantee `canvasSize` strictly encloses cluster frame, every node card + selected halo/stroke/progress dot,
        // and all routed edge geometry + label pills with comfortable outer breathing margin.
        var visualMaxX = clusterRect.maxX
        var visualMaxY = clusterRect.maxY
        let nodeVisualPadding: CGFloat = 10
        for item in laidOutNodes {
            visualMaxX = max(visualMaxX, item.rect.maxX + nodeVisualPadding)
            visualMaxY = max(visualMaxY, item.rect.maxY + nodeVisualPadding)
        }
        for edge in laidOutEdges {
            visualMaxX = max(visualMaxX, edge.start.x + 6, edge.end.x + 6, edge.arrowTip.x + 6)
            visualMaxY = max(visualMaxY, edge.start.y + 6, edge.end.y + 6, edge.arrowTip.y + 6)
            if let labelCenter = edge.labelCenter {
                visualMaxX = max(visualMaxX, labelCenter.x + 34)
                visualMaxY = max(visualMaxY, labelCenter.y + 14)
            }
        }
        let canvasSize = CGSize(
            width: max(baseCanvasSize.width, ceil(visualMaxX + compactOuterMargin)),
            height: max(baseCanvasSize.height, ceil(visualMaxY + compactOuterMargin))
        )

        return PrecomputedTypeclassLayout(
            layoutKey: "\(mode.cacheKey)::\(laidOutNodes.count)::\(laidOutEdges.count)",
            canvasSize: canvasSize,
            clusters: [PrecomputedTypeclassCluster(cluster: clusterMeta, rect: clusterRect)],
            nodes: laidOutNodes,
            nodesById: nodesById,
            edges: laidOutEdges
        )
    }

    private static func buildCompactRows(
        clusterId: String,
        isSpine: Bool,
        nodes: [TypeclassNode],
        edges: [TypeclassEdge]
    ) -> [[TypeclassNode]] {
        let curatedTemplate: [[String]]? = {
            if isSpine {
                return [
                    ["Functor"],
                    ["Applicative"],
                    ["Alternative", "Monad"],
                    ["MonadPlus", "MonadFail"],
                    ["MonadTrans", "MonadIO"]
                ]
            }
            switch clusterId {
            case "container-effect":
                return [
                    ["Functor"],
                    ["Applicative"],
                    ["Alternative", "Monad"],
                    ["MonadPlus", "MonadFail"],
                    ["MonadFix"]
                ]
            case "value-algebra":
                return [
                    ["Eq", "Semigroup"],
                    ["Ord", "Monoid"],
                    ["Show"]
                ]
            case "traversal-dual":
                return [
                    ["Foldable", "Bifunctor"],
                    ["Traversable", "Bifoldable"],
                    ["Bitraversable", "Contravariant"]
                ]
            case "mtl-effects":
                return [
                    ["MonadTrans", "MonadIO"],
                    ["MonadReader", "MonadState"],
                    ["MonadWriter", "MonadError"]
                ]
            case "generalised-morphism":
                return [
                    ["Category", "Profunctor"],
                    ["Arrow", "Comonad"]
                ]
            default:
                return nil
            }
        }()

        if let template = curatedTemplate {
            let nodesById = Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, $0) })
            var rows: [[TypeclassNode]] = []
            var placedIds: Set<String> = []
            for templateRow in template {
                let resolved = templateRow.compactMap { nid -> TypeclassNode? in
                    guard let node = nodesById[nid], placedIds.insert(nid).inserted else { return nil }
                    return node
                }
                if !resolved.isEmpty {
                    rows.append(resolved)
                }
            }
            let remaining = nodes.filter { !placedIds.contains($0.id) }
            if !remaining.isEmpty {
                rows.append(contentsOf: foldTopologicalRowsMaxTwo(nodes: remaining, edges: edges))
            }
            return rows
        }

        return foldTopologicalRowsMaxTwo(nodes: nodes, edges: edges)
    }

    private static func foldTopologicalRowsMaxTwo(
        nodes: [TypeclassNode],
        edges: [TypeclassEdge]
    ) -> [[TypeclassNode]] {
        guard !nodes.isEmpty else { return [] }

        let nodeIds = Set(nodes.map(\.id))
        let indexById = Dictionary(uniqueKeysWithValues: nodes.enumerated().map { ($0.element.id, $0.offset) })
        var parents: [String: [String]] = [:]
        var children: [String: [String]] = [:]
        var inDegree: [String: Int] = Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, 0) })
        var incidentIds: Set<String> = []

        for edge in edges {
            guard nodeIds.contains(edge.from), nodeIds.contains(edge.to), edge.from != edge.to else {
                continue
            }
            incidentIds.insert(edge.from)
            incidentIds.insert(edge.to)
            if edge.relation == "superclass" {
                children[edge.from, default: []].append(edge.to)
                parents[edge.to, default: []].append(edge.from)
                inDegree[edge.to, default: 0] += 1
            }
        }

        var layerOf: [String: Int] = Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, 0) })
        var queue = nodes.filter { (inDegree[$0.id] ?? 0) == 0 }.map(\.id)

        while !queue.isEmpty {
            let u = queue.removeFirst()
            let uLayer = layerOf[u] ?? 0
            for v in children[u] ?? [] {
                layerOf[v] = max(layerOf[v] ?? 0, uLayer + 1)
                let nextDeg = (inDegree[v] ?? 1) - 1
                inDegree[v] = nextDeg
                if nextDeg == 0 {
                    queue.append(v)
                }
            }
        }

        let maxLayer = layerOf.values.max() ?? 0
        var layers: [[TypeclassNode]] = Array(repeating: [], count: maxLayer + 1)
        for node in nodes {
            layers[layerOf[node.id] ?? 0].append(node)
        }

        // Keep connected roots together on Row 0 when Layer 0 overflows 2 nodes, deferring isolated nodes cleanly.
        var trailingIsolated: [TypeclassNode] = []
        if !layers.isEmpty && layers[0].count > 2 {
            let connected = layers[0].filter { incidentIds.contains($0.id) }
            let isolated = layers[0].filter { !incidentIds.contains($0.id) }
            if !connected.isEmpty && !isolated.isEmpty {
                layers[0] = connected
                trailingIsolated = isolated
            }
        }

        if layers.count > 1 {
            var orderIndex: [String: CGFloat] = [:]
            func refreshIndices() {
                for row in layers {
                    for (idx, n) in row.enumerated() {
                        orderIndex[n.id] = CGFloat(idx)
                    }
                }
            }
            refreshIndices()

            for _ in 0..<2 {
                for l in 1..<layers.count {
                    layers[l].sort { a, b in
                        let pa = parents[a.id] ?? []
                        let pb = parents[b.id] ?? []
                        let ba = pa.isEmpty ? (orderIndex[a.id] ?? 0) : pa.compactMap { orderIndex[$0] }.reduce(0, +) / CGFloat(pa.count)
                        let bb = pb.isEmpty ? (orderIndex[b.id] ?? 0) : pb.compactMap { orderIndex[$0] }.reduce(0, +) / CGFloat(pb.count)
                        if abs(ba - bb) > 0.01 { return ba < bb }
                        return (indexById[a.id] ?? 0) < (indexById[b.id] ?? 0)
                    }
                    refreshIndices()
                }
            }
        }

        var folded: [[TypeclassNode]] = []
        for layer in layers where !layer.isEmpty {
            var idx = 0
            while idx < layer.count {
                let end = min(idx + 2, layer.count)
                folded.append(Array(layer[idx..<end]))
                idx = end
            }
        }
        if !trailingIsolated.isEmpty {
            var idx = 0
            while idx < trailingIsolated.count {
                let end = min(idx + 2, trailingIsolated.count)
                folded.append(Array(trailingIsolated[idx..<end]))
                idx = end
            }
        }
        return folded
    }

    public static func compute(
        dataset: TypeclassGraphDataset,
        clusterFilter: String = "ALL"
    ) -> PrecomputedTypeclassLayout {
        let visibleNodes: [TypeclassNode] = clusterFilter == "ALL"
            ? dataset.nodes
            : dataset.nodes.filter { $0.cluster == clusterFilter }

        guard !visibleNodes.isEmpty else { return .empty }

        let visibleNodeIds = Set(visibleNodes.map(\.id))
        let visibleEdges = dataset.edges.filter {
            visibleNodeIds.contains($0.from) && visibleNodeIds.contains($0.to)
        }

        var nodesByCluster: [String: [TypeclassNode]] = [:]
        for node in visibleNodes {
            nodesByCluster[node.cluster, default: []].append(node)
        }

        var orderedClusters: [TypeclassCluster] = []
        var seenClusterIds: Set<String> = []
        for cluster in dataset.clusters {
            if let list = nodesByCluster[cluster.id], !list.isEmpty {
                orderedClusters.append(cluster)
                seenClusterIds.insert(cluster.id)
            }
        }
        for (cid, list) in nodesByCluster where !seenClusterIds.contains(cid) && !list.isEmpty {
            orderedClusters.append(TypeclassCluster(id: cid, labelZh: cid, labelEn: cid))
        }

        struct LocalClusterLayout {
            let cluster: TypeclassCluster
            let size: CGSize
            let localNodes: [(node: TypeclassNode, localRect: CGRect, layer: Int)]
        }

        var localLayouts: [String: LocalClusterLayout] = [:]
        for cluster in orderedClusters {
            let clusterNodes = nodesByCluster[cluster.id] ?? []
            let local = layoutSingleCluster(
                cluster: cluster,
                nodes: clusterNodes,
                allEdges: visibleEdges
            )
            localLayouts[cluster.id] = LocalClusterLayout(
                cluster: cluster,
                size: local.size,
                localNodes: local.nodes
            )
        }

        var clusterOrigins: [String: CGPoint] = [:]

        if orderedClusters.count == 1, let only = orderedClusters.first {
            clusterOrigins[only.id] = CGPoint(x: outerMargin, y: outerMargin)
        } else {
            let canonicalIds: Set<String> = [
                "container-effect",
                "value-algebra",
                "traversal-dual",
                "mtl-effects",
                "generalised-morphism"
            ]

            let leftSpineWidth = localLayouts["container-effect"]?.size.width ?? 0
            let leftSpineHeight = localLayouts["container-effect"]?.size.height ?? 0

            if localLayouts["container-effect"] != nil {
                clusterOrigins["container-effect"] = CGPoint(x: outerMargin, y: outerMargin)
            }

            let rightColX = leftSpineWidth > 0 ? (outerMargin + leftSpineWidth + clusterGapX) : outerMargin
            var rightCursorY = outerMargin

            if let vaBox = localLayouts["value-algebra"] {
                clusterOrigins["value-algebra"] = CGPoint(x: rightColX, y: rightCursorY)
                rightCursorY += vaBox.size.height + clusterGapY
            }

            if let travBox = localLayouts["traversal-dual"] {
                clusterOrigins["traversal-dual"] = CGPoint(x: rightColX, y: rightCursorY)
                rightCursorY += travBox.size.height + clusterGapY
            }

            let topTierBottomY = max(
                leftSpineHeight > 0 ? (outerMargin + leftSpineHeight) : outerMargin,
                rightCursorY - clusterGapY
            )
            let bottomRowY = topTierBottomY + clusterGapY

            var bottomCursorX = outerMargin
            var bottomRowMaxY = bottomRowY

            if let mtlBox = localLayouts["mtl-effects"] {
                clusterOrigins["mtl-effects"] = CGPoint(x: bottomCursorX, y: bottomRowY)
                bottomCursorX += mtlBox.size.width + clusterGapX
                bottomRowMaxY = max(bottomRowMaxY, bottomRowY + mtlBox.size.height)
            }

            if let gmBox = localLayouts["generalised-morphism"] {
                let preferredX: CGFloat = {
                    if let travOrigin = clusterOrigins["traversal-dual"],
                       let travBox = localLayouts["traversal-dual"] {
                        return travOrigin.x + max(0, travBox.size.width - gmBox.size.width)
                    }
                    return bottomCursorX
                }()
                let finalX = max(preferredX, bottomCursorX)
                clusterOrigins["generalised-morphism"] = CGPoint(x: finalX, y: bottomRowY)
                bottomRowMaxY = max(bottomRowMaxY, bottomRowY + gmBox.size.height)
            }

            let extraIds = orderedClusters.map(\.id).filter { !canonicalIds.contains($0) }
            if !extraIds.isEmpty {
                var extraX = outerMargin
                let extraY = bottomRowMaxY + clusterGapY
                for cid in extraIds {
                    guard let box = localLayouts[cid] else { continue }
                    clusterOrigins[cid] = CGPoint(x: extraX, y: extraY)
                    extraX += box.size.width + clusterGapX
                }
            }
        }

        var laidOutClusters: [PrecomputedTypeclassCluster] = []
        var rawNodes: [(node: TypeclassNode, rect: CGRect, layer: Int)] = []
        var maxX: CGFloat = 0
        var maxY: CGFloat = 0

        for cluster in orderedClusters {
            guard let local = localLayouts[cluster.id],
                  let origin = clusterOrigins[cluster.id] else { continue }
            let worldClusterRect = CGRect(origin: origin, size: local.size)
            laidOutClusters.append(PrecomputedTypeclassCluster(cluster: cluster, rect: worldClusterRect))
            maxX = max(maxX, worldClusterRect.maxX)
            maxY = max(maxY, worldClusterRect.maxY)

            for item in local.localNodes {
                let worldRect = item.localRect.offsetBy(dx: origin.x, dy: origin.y)
                rawNodes.append((node: item.node, rect: worldRect, layer: item.layer))
            }
        }

        let canvasSize = CGSize(
            width: max(680, maxX + outerMargin),
            height: max(420, maxY + outerMargin)
        )

        var laidOutNodes: [PrecomputedTypeclassNode] = []
        laidOutNodes.reserveCapacity(rawNodes.count)
        var nodesById: [String: PrecomputedTypeclassNode] = [:]
        nodesById.reserveCapacity(rawNodes.count)

        for item in rawNodes {
            let norm = CGPoint(
                x: min(max(item.rect.midX / canvasSize.width, 0.05), 0.95),
                y: min(max(item.rect.midY / canvasSize.height, 0.05), 0.95)
            )
            let laid = PrecomputedTypeclassNode(
                node: item.node,
                rect: item.rect,
                layer: item.layer,
                normalizedCenter: norm
            )
            laidOutNodes.append(laid)
            nodesById[laid.id] = laid
        }

        let laidOutEdges = routeEdges(
            edges: visibleEdges,
            nodesById: nodesById,
            allNodes: laidOutNodes
        )

        return PrecomputedTypeclassLayout(
            layoutKey: "\(clusterFilter)::\(laidOutNodes.count)::\(laidOutEdges.count)",
            canvasSize: canvasSize,
            clusters: laidOutClusters,
            nodes: laidOutNodes,
            nodesById: nodesById,
            edges: laidOutEdges
        )
    }

    // MARK: - Single Cluster Sugiyama Layering & Barycenter Ordering

    private static func layoutSingleCluster(
        cluster: TypeclassCluster,
        nodes: [TypeclassNode],
        allEdges: [TypeclassEdge]
    ) -> (size: CGSize, nodes: [(node: TypeclassNode, localRect: CGRect, layer: Int)]) {
        let clusterNodeIds = Set(nodes.map(\.id))
        let indexById = Dictionary(uniqueKeysWithValues: nodes.enumerated().map { ($0.element.id, $0.offset) })

        var parents: [String: [String]] = [:]
        var children: [String: [String]] = [:]
        var inDegree: [String: Int] = Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, 0) })

        for edge in allEdges where edge.relation == "superclass" {
            guard clusterNodeIds.contains(edge.from), clusterNodeIds.contains(edge.to), edge.from != edge.to else {
                continue
            }
            children[edge.from, default: []].append(edge.to)
            parents[edge.to, default: []].append(edge.from)
            inDegree[edge.to, default: 0] += 1
        }

        var layerOf: [String: Int] = Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, 0) })
        var queue = nodes.filter { (inDegree[$0.id] ?? 0) == 0 }.map(\.id)

        while !queue.isEmpty {
            let u = queue.removeFirst()
            let uLayer = layerOf[u] ?? 0
            for v in children[u] ?? [] {
                layerOf[v] = max(layerOf[v] ?? 0, uLayer + 1)
                let nextDeg = (inDegree[v] ?? 1) - 1
                inDegree[v] = nextDeg
                if nextDeg == 0 {
                    queue.append(v)
                }
            }
        }

        let maxLayer = layerOf.values.max() ?? 0
        var layers: [[TypeclassNode]] = Array(repeating: [], count: maxLayer + 1)
        for node in nodes {
            let l = layerOf[node.id] ?? 0
            layers[l].append(node)
        }

        if layers.count == 1 && layers[0].count > 3 {
            let all = layers[0]
            let split = (all.count + 1) / 2
            layers = [Array(all.prefix(split)), Array(all.dropFirst(split))]
        }

        if layers.count > 1 {
            var orderIndex: [String: CGFloat] = [:]
            func refreshIndices() {
                for row in layers {
                    for (idx, n) in row.enumerated() {
                        orderIndex[n.id] = CGFloat(idx)
                    }
                }
            }
            refreshIndices()

            for _ in 0..<2 {
                for l in 1..<layers.count {
                    layers[l].sort { a, b in
                        let pa = parents[a.id] ?? []
                        let pb = parents[b.id] ?? []
                        let ba = pa.isEmpty ? (orderIndex[a.id] ?? 0) : pa.compactMap { orderIndex[$0] }.reduce(0, +) / CGFloat(pa.count)
                        let bb = pb.isEmpty ? (orderIndex[b.id] ?? 0) : pb.compactMap { orderIndex[$0] }.reduce(0, +) / CGFloat(pb.count)
                        if abs(ba - bb) > 0.01 { return ba < bb }
                        return (indexById[a.id] ?? 0) < (indexById[b.id] ?? 0)
                    }
                    refreshIndices()
                }
                for l in stride(from: layers.count - 2, through: 0, by: -1) {
                    layers[l].sort { a, b in
                        let ca = children[a.id] ?? []
                        let cb = children[b.id] ?? []
                        let ba = ca.isEmpty ? (orderIndex[a.id] ?? 0) : ca.compactMap { orderIndex[$0] }.reduce(0, +) / CGFloat(ca.count)
                        let bb = cb.isEmpty ? (orderIndex[b.id] ?? 0) : cb.compactMap { orderIndex[$0] }.reduce(0, +) / CGFloat(cb.count)
                        if abs(ba - bb) > 0.01 { return ba < bb }
                        return (indexById[a.id] ?? 0) < (indexById[b.id] ?? 0)
                    }
                    refreshIndices()
                }
            }
        }

        let maxCountInRow = max(1, layers.map(\.count).max() ?? 1)
        let rowGap: CGFloat = maxCountInRow >= 4 ? 20 : hGap
        let contentWidth = CGFloat(maxCountInRow) * nodeWidth + CGFloat(max(0, maxCountInRow - 1)) * rowGap
        let headerMinWidth: CGFloat = 210
        let innerWidth = max(contentWidth, headerMinWidth)

        let totalWidth = innerWidth + clusterPadX * 2
        let effectiveVGap: CGFloat = (cluster.id == "mtl-effects" && layers.count == 2) ? 34 : vGap
        let contentHeight = CGFloat(layers.count) * nodeHeight + CGFloat(max(0, layers.count - 1)) * effectiveVGap
        let totalHeight = clusterPadTop + contentHeight + clusterPadBottom

        var positionedById: [String: CGRect] = [:]
        var result: [(node: TypeclassNode, localRect: CGRect, layer: Int)] = []

        for (layerIdx, row) in layers.enumerated() {
            let rowWidth = CGFloat(row.count) * nodeWidth + CGFloat(max(0, row.count - 1)) * rowGap
            let startX = clusterPadX + (innerWidth - rowWidth) * 0.5
            let y = clusterPadTop + CGFloat(layerIdx) * (nodeHeight + effectiveVGap)

            var xs: [CGFloat] = row.enumerated().map { idx, _ in
                startX + CGFloat(idx) * (nodeWidth + rowGap)
            }

            if layerIdx > 0 {
                for (idx, node) in row.enumerated() {
                    let pIds = parents[node.id] ?? []
                    let pRects = pIds.compactMap { positionedById[$0] }
                    if !pRects.isEmpty {
                        let desiredCenterX = pRects.map(\.midX).reduce(0, +) / CGFloat(pRects.count)
                        let desiredX = min(
                            max(desiredCenterX - nodeWidth * 0.5, clusterPadX),
                            totalWidth - clusterPadX - nodeWidth
                        )
                        xs[idx] = desiredX
                    }
                }
                for idx in 1..<xs.count {
                    let minAllowed = xs[idx - 1] + nodeWidth + rowGap
                    if xs[idx] < minAllowed {
                        xs[idx] = minAllowed
                    }
                }
                let maxAllowedRight = totalWidth - clusterPadX - nodeWidth
                if let last = xs.last, last > maxAllowedRight {
                    let shift = last - maxAllowedRight
                    for idx in xs.indices {
                        xs[idx] -= shift
                    }
                    for idx in stride(from: xs.count - 2, through: 0, by: -1) {
                        let maxAllowed = xs[idx + 1] - nodeWidth - rowGap
                        if xs[idx] > maxAllowed {
                            xs[idx] = maxAllowed
                        }
                    }
                }
            }

            for (idx, node) in row.enumerated() {
                let rect = CGRect(x: xs[idx], y: y, width: nodeWidth, height: nodeHeight)
                positionedById[node.id] = rect
                result.append((node: node, localRect: rect, layer: layerIdx))
            }
        }

        return (CGSize(width: totalWidth, height: totalHeight), result)
    }

    // MARK: - Obstacle-Aware Cubic Bézier Edge Router & Label Placement

    private enum PortSide {
        case top, bottom, left, right
    }

    private struct PortKey: Hashable {
        let nodeId: String
        let side: PortSide
    }

    private static func routeEdges(
        edges: [TypeclassEdge],
        nodesById: [String: PrecomputedTypeclassNode],
        allNodes: [PrecomputedTypeclassNode],
        compactCanvasBounds: CGRect? = nil
    ) -> [PrecomputedTypeclassEdge] {
        var edgeSides: [String: (fromSide: PortSide, toSide: PortSide)] = [:]
        var portBuckets: [PortKey: [(edgeId: String, sortCoord: CGFloat)]] = [:]

        for edge in edges {
            guard let src = nodesById[edge.from], let dst = nodesById[edge.to] else { continue }
            let dx = dst.center.x - src.center.x
            let dy = dst.center.y - src.center.y

            let sides: (PortSide, PortSide) = {
                if edge.relation == "superclass" {
                    if dy > 28 {
                        return (.bottom, .top)
                    } else if dy < -28 {
                        return (.top, .bottom)
                    } else {
                        return dx >= 0 ? (.right, .left) : (.left, .right)
                    }
                } else {
                    if abs(dx) > abs(dy) * 1.15 {
                        return dx >= 0 ? (.right, .left) : (.left, .right)
                    } else {
                        return dy >= 0 ? (.bottom, .top) : (.top, .bottom)
                    }
                }
            }()

            edgeSides[edge.id] = sides
            let outSort = (sides.0 == .top || sides.0 == .bottom) ? dst.center.x : dst.center.y
            let inSort = (sides.1 == .top || sides.1 == .bottom) ? src.center.x : src.center.y
            portBuckets[PortKey(nodeId: src.id, side: sides.0), default: []].append((edge.id, outSort))
            portBuckets[PortKey(nodeId: dst.id, side: sides.1), default: []].append((edge.id, inSort))
        }

        var portOffsets: [String: (fromFrac: CGFloat, toFrac: CGFloat)] = [:]
        var fromFracByEdge: [String: CGFloat] = [:]
        var toFracByEdge: [String: CGFloat] = [:]
        let edgesById = Dictionary(uniqueKeysWithValues: edges.map { ($0.id, $0) })

        for (key, list) in portBuckets {
            let sorted = list.sorted { $0.sortCoord < $1.sortCoord }
            let count = sorted.count
            for (idx, item) in sorted.enumerated() {
                let frac: CGFloat = count == 1
                    ? 0.5
                    : (0.18 + 0.64 * CGFloat(idx) / CGFloat(count - 1))
                if let sides = edgeSides[item.edgeId], let edge = edgesById[item.edgeId] {
                    if edge.from == key.nodeId && sides.fromSide == key.side {
                        fromFracByEdge[item.edgeId] = frac
                    }
                    if edge.to == key.nodeId && sides.toSide == key.side {
                        toFracByEdge[item.edgeId] = frac
                    }
                }
            }
        }
        for edge in edges {
            portOffsets[edge.id] = (fromFracByEdge[edge.id] ?? 0.5, toFracByEdge[edge.id] ?? 0.5)
        }

        var placedLabelRects: [CGRect] = []
        var result: [PrecomputedTypeclassEdge] = []
        result.reserveCapacity(edges.count)

        for edge in edges {
            guard let src = nodesById[edge.from],
                  let dst = nodesById[edge.to],
                  let sides = edgeSides[edge.id] else { continue }

            let fracs = portOffsets[edge.id] ?? (0.5, 0.5)
            let start = portPoint(on: src.rect, side: sides.fromSide, fraction: fracs.fromFrac)
            let end = portPoint(on: dst.rect, side: sides.toSide, fraction: fracs.toFrac)

            let dist = hypot(end.x - start.x, end.y - start.y)
            let handle: CGFloat = compactCanvasBounds == nil
                ? min(max(dist * 0.35, 34), 130)
                : min(max(dist * 0.32, 22), 72)

            var c1 = offsetPoint(start, along: sides.fromSide, distance: handle)
            var c2 = offsetPoint(end, along: sides.toSide, distance: handle)

            let obstacles = allNodes.filter { $0.id != src.id && $0.id != dst.id }
            let clearance = adjustControlPointsForObstacles(
                start: start,
                c1: c1,
                c2: c2,
                end: end,
                obstacles: obstacles,
                compactCanvasBounds: compactCanvasBounds
            )
            c1 = clearance.c1
            c2 = clearance.c2

            let tangent = CGVector(dx: end.x - c2.x, dy: end.y - c2.y)
            let arrow = makeArrowVertices(at: end, direction: tangent, size: edge.relation == "superclass" ? 9.0 : 8.0)

            var labelCenter: CGPoint? = nil
            if let label = edge.label, !label.isEmpty {
                labelCenter = chooseCollisionFreeLabelPoint(
                    label: label,
                    start: start,
                    c1: c1,
                    c2: c2,
                    end: end,
                    allNodes: allNodes,
                    placedLabels: &placedLabelRects,
                    compactCanvasBounds: compactCanvasBounds
                )
            }

            result.append(
                PrecomputedTypeclassEdge(
                    edge: edge,
                    start: start,
                    control1: c1,
                    control2: c2,
                    end: end,
                    arrowTip: arrow.tip,
                    arrowLeft: arrow.left,
                    arrowRight: arrow.right,
                    labelText: edge.label,
                    labelCenter: labelCenter,
                    isSuperclass: edge.relation == "superclass"
                )
            )
        }

        return result
    }

    private static func portPoint(on rect: CGRect, side: PortSide, fraction: CGFloat) -> CGPoint {
        let f = min(max(fraction, 0.14), 0.86)
        switch side {
        case .top:    return CGPoint(x: rect.minX + rect.width * f, y: rect.minY)
        case .bottom: return CGPoint(x: rect.minX + rect.width * f, y: rect.maxY)
        case .left:   return CGPoint(x: rect.minX, y: rect.minY + rect.height * f)
        case .right:  return CGPoint(x: rect.maxX, y: rect.minY + rect.height * f)
        }
    }

    private static func offsetPoint(_ pt: CGPoint, along side: PortSide, distance: CGFloat) -> CGPoint {
        switch side {
        case .top:    return CGPoint(x: pt.x, y: pt.y - distance)
        case .bottom: return CGPoint(x: pt.x, y: pt.y + distance)
        case .left:   return CGPoint(x: pt.x - distance, y: pt.y)
        case .right:  return CGPoint(x: pt.x + distance, y: pt.y)
        }
    }

    private static func cubicPoint(start: CGPoint, c1: CGPoint, c2: CGPoint, end: CGPoint, t: CGFloat) -> CGPoint {
        let u = 1.0 - t
        let tt = t * t
        let uu = u * u
        let uuu = uu * u
        let ttt = tt * t
        let x = uuu * start.x + 3 * uu * t * c1.x + 3 * u * tt * c2.x + ttt * end.x
        let y = uuu * start.y + 3 * uu * t * c1.y + 3 * u * tt * c2.y + ttt * end.y
        return CGPoint(x: x, y: y)
    }

    private static func adjustControlPointsForObstacles(
        start: CGPoint,
        c1: CGPoint,
        c2: CGPoint,
        end: CGPoint,
        obstacles: [PrecomputedTypeclassNode],
        compactCanvasBounds: CGRect? = nil
    ) -> (c1: CGPoint, c2: CGPoint) {
        func clampPoint(_ pt: CGPoint) -> CGPoint {
            guard let bounds = compactCanvasBounds else { return pt }
            let inset: CGFloat = 6
            return CGPoint(
                x: min(max(pt.x, bounds.minX + inset), bounds.maxX - inset),
                y: min(max(pt.y, bounds.minY + inset), bounds.maxY - inset)
            )
        }

        let base1 = clampPoint(c1)
        let base2 = clampPoint(c2)

        func hitCount(_ a: CGPoint, _ b: CGPoint) -> Int {
            var hits = 0
            for step in 1...7 {
                let t = CGFloat(step) / 8.0
                let pt = cubicPoint(start: start, c1: a, c2: b, end: end, t: t)
                for obs in obstacles where obs.rect.insetBy(dx: -8, dy: -8).contains(pt) {
                    hits += 1
                    break
                }
            }
            return hits
        }

        if hitCount(base1, base2) == 0 {
            return (base1, base2)
        }

        let dx = end.x - start.x
        let dy = end.y - start.y
        let len = max(hypot(dx, dy), 1)
        let nx = -dy / len
        let ny = dx / len

        var best = (base1, base2)
        var bestHits = hitCount(base1, base2)

        let magnitudes: [CGFloat] = compactCanvasBounds == nil
            ? [50, 90, 140]
            : [28, 52, 82, 114]

        for mag in magnitudes {
            for sign in [CGFloat(1), -1] {
                let shiftX = nx * mag * sign
                let shiftY = ny * mag * sign
                let cand1 = clampPoint(CGPoint(x: base1.x + shiftX, y: base1.y + shiftY))
                let cand2 = clampPoint(CGPoint(x: base2.x + shiftX, y: base2.y + shiftY))
                let h = hitCount(cand1, cand2)
                if h < bestHits {
                    bestHits = h
                    best = (cand1, cand2)
                    if h == 0 { return best }
                }
            }
        }
        return best
    }

    private static func chooseCollisionFreeLabelPoint(
        label: String,
        start: CGPoint,
        c1: CGPoint,
        c2: CGPoint,
        end: CGPoint,
        allNodes: [PrecomputedTypeclassNode],
        placedLabels: inout [CGRect],
        compactCanvasBounds: CGRect? = nil
    ) -> CGPoint {
        let estW = max(56, CGFloat(label.count) * 11.0 + 16)
        let estH: CGFloat = 21
        let candidateTs: [CGFloat] = [0.50, 0.40, 0.60, 0.32, 0.68]
        let normalOffsets: [CGFloat] = [0, -16, 16, -28, 28]

        let dx = end.x - start.x
        let dy = end.y - start.y
        let len = max(hypot(dx, dy), 1)
        let nx = -dy / len
        let ny = dx / len

        let safeBounds = compactCanvasBounds?.insetBy(dx: 6, dy: 6)

        for t in candidateTs {
            let base = cubicPoint(start: start, c1: c1, c2: c2, end: end, t: t)
            for off in normalOffsets {
                let pt = CGPoint(x: base.x + nx * off, y: base.y + ny * off)
                let rect = CGRect(x: pt.x - estW * 0.5, y: pt.y - estH * 0.5, width: estW, height: estH)
                if let safeBounds, !safeBounds.contains(rect) {
                    continue
                }
                let hitsNode = allNodes.contains { $0.rect.insetBy(dx: -6, dy: -6).intersects(rect) }
                let hitsLabel = placedLabels.contains { $0.insetBy(dx: -4, dy: -4).intersects(rect) }
                if !hitsNode && !hitsLabel {
                    placedLabels.append(rect)
                    return pt
                }
            }
        }

        var fallback = cubicPoint(start: start, c1: c1, c2: c2, end: end, t: 0.5)
        if let safeBounds {
            let minX = min(safeBounds.midX, safeBounds.minX + estW * 0.5)
            let maxX = max(safeBounds.midX, safeBounds.maxX - estW * 0.5)
            let minY = min(safeBounds.midY, safeBounds.minY + estH * 0.5)
            let maxY = max(safeBounds.midY, safeBounds.maxY - estH * 0.5)
            fallback = CGPoint(
                x: min(max(fallback.x, minX), maxX),
                y: min(max(fallback.y, minY), maxY)
            )
        }
        placedLabels.append(CGRect(x: fallback.x - estW * 0.5, y: fallback.y - estH * 0.5, width: estW, height: estH))
        return fallback
    }

    private static func makeArrowVertices(
        at tip: CGPoint,
        direction: CGVector,
        size: CGFloat
    ) -> (tip: CGPoint, left: CGPoint, right: CGPoint) {
        let length = hypot(direction.dx, direction.dy)
        guard length > 0.001 else { return (tip, tip, tip) }
        let ux = direction.dx / length
        let uy = direction.dy / length
        let px = -uy
        let py = ux

        let base = CGPoint(x: tip.x - ux * size, y: tip.y - uy * size)
        let left = CGPoint(x: base.x + px * size * 0.44, y: base.y + py * size * 0.44)
        let right = CGPoint(x: base.x - px * size * 0.44, y: base.y - py * size * 0.44)
        return (tip, left, right)
    }
}

// MARK: - 5. Hackage Curated Signatures (`hackage_signatures.json` -> `[HackageSignature]`)

public struct HackageSignature: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let module: String
    public let signature: String
    public let hackageUrl: String
    public let category: String
    public let unlockSectionId: String?
    public let summary: String
    public let laws: [TypeclassLaw]?
    public let complexity: String?
    public let example: String?
    public let pitfall: String?
}

// MARK: - 6. Hackage Full Index (`hackage_index.json` -> `HackageIndexDataset`)

public struct HackageCorePackage: Codable, Hashable, Sendable, Identifiable {
    public let name: String
    public let version: String?
    public let modules: [String]?
    public let hackage_url: String?

    public var id: String { name }
}

public struct HackageIndexSignature: Codable, Hashable, Sendable, Identifiable {
    public let p: String
    public let m: String
    public let k: String
    public let n: String
    public let t: String
    public let d: String?
    public let ms: [String]?

    private enum CodingKeys: String, CodingKey {
        case p, m, k, n, t, d, ms
    }

    public init(
        p: String,
        m: String,
        k: String,
        n: String,
        t: String = "",
        d: String? = nil,
        ms: [String]? = nil
    ) {
        self.p = p
        self.m = m
        self.k = k
        self.n = n
        self.t = t
        self.d = d
        self.ms = ms
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.p = try container.decode(String.self, forKey: .p)
        self.m = try container.decode(String.self, forKey: .m)
        self.k = try container.decode(String.self, forKey: .k)
        self.n = try container.decode(String.self, forKey: .n)
        // Some typeclass/data declarations in hackage_index.json omit `t`.
        self.t = try container.decodeIfPresent(String.self, forKey: .t) ?? ""
        self.d = try container.decodeIfPresent(String.self, forKey: .d)
        self.ms = try container.decodeIfPresent([String].self, forKey: .ms)
    }

    public var id: String { "\(p)::\(m)::\(k)::\(n)::\(t)" }

    public var packageName: String { p }
    public var moduleName: String { m }
    public var kind: String { k }
    public var symbolName: String { n }
    public var typeSignature: String { t }
    public var docSummary: String? { d }

    public var hackageUrl: String {
        let dashed = m.replacingOccurrences(of: ".", with: "-")
        return "https://hackage.haskell.org/package/\(p)/docs/\(dashed).html"
    }
}

public struct HackageIndexPackage: Codable, Hashable, Sendable, Identifiable {
    public let n: String
    public let v: String
    public let vc: Int?
    public let s: String?
    public let c: String?
    public let l: String?
    public let r: Int?

    public var id: String { n }

    public var name: String { n }
    public var version: String { v }
    public var versionCount: Int { vc ?? 1 }
    public var synopsis: String { s ?? "" }
    public var category: String { c ?? "Uncategorized" }
    public var license: String { l ?? "" }
    public var reverseDeps: Int { r ?? 0 }

    public var hackageUrl: String {
        "https://hackage.haskell.org/package/\(n)"
    }
}

public struct HackageIndexCategory: Codable, Hashable, Sendable, Identifiable {
    public let category: String
    public let count: Int
    public let top: [String]?

    public var id: String { category }
}

public struct HackageIndexDataset: Codable, Hashable, Sendable {
    public let core_packages: [HackageCorePackage]?
    public let signatures: [HackageIndexSignature]
    public let packages: [HackageIndexPackage]
    public let categories: [HackageIndexCategory]?

    public var corePackages: [HackageCorePackage] { core_packages ?? [] }

    public static let empty = HackageIndexDataset(
        core_packages: [],
        signatures: [],
        packages: [],
        categories: []
    )
}

// MARK: - 7. FP Real-World Patterns (`fp_patterns.json` -> `[FPPatternItem]`)

public struct FPPatternItem: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let num: String
    public let title: String
    public let enTitle: String
    public let category: String
    public let difficulty: String
    public let summary: String
    public let problemStatement: String
    public let solutionExplanation: String
    public let antiPatternCode: String
    public let idiomaticCode: String
    public let relatedChapterIds: [Int]
    public let unlockSectionId: String?
    public let keyTakeaways: [String]

    private enum CodingKeys: String, CodingKey {
        case id, num, title, enTitle, category, difficulty, summary
        case problemStatement, solutionExplanation, antiPatternCode, idiomaticCode
        case relatedChapterIds, unlockSectionId, keyTakeaways
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.num = try c.decodeIfPresent(String.self, forKey: .num) ?? "01"
        self.title = try c.decode(String.self, forKey: .title)
        self.enTitle = try c.decodeIfPresent(String.self, forKey: .enTitle) ?? ""
        self.category = try c.decodeIfPresent(String.self, forKey: .category) ?? "架构模式"
        self.difficulty = try c.decodeIfPresent(String.self, forKey: .difficulty) ?? "进阶"
        self.summary = try c.decodeIfPresent(String.self, forKey: .summary) ?? ""
        self.problemStatement = try c.decodeIfPresent(String.self, forKey: .problemStatement) ?? ""
        self.solutionExplanation = try c.decodeIfPresent(String.self, forKey: .solutionExplanation) ?? ""
        self.antiPatternCode = try c.decodeIfPresent(String.self, forKey: .antiPatternCode) ?? ""
        self.idiomaticCode = try c.decodeIfPresent(String.self, forKey: .idiomaticCode) ?? ""
        self.relatedChapterIds = try c.decodeIfPresent([Int].self, forKey: .relatedChapterIds) ?? []
        self.unlockSectionId = try c.decodeIfPresent(String.self, forKey: .unlockSectionId)
        self.keyTakeaways = try c.decodeIfPresent([String].self, forKey: .keyTakeaways) ?? []
    }
}

// MARK: - 8. Concept Flashcards (`flashcards.json` -> `[FlashcardItem]`)

public struct FlashcardItem: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let chapterId: Int
    public let unlockSectionId: String?
    public let stageLabel: String
    public let category: String
    public let frontTitle: String
    public let frontPrompt: String
    public let frontCode: String?
    public let backAnswer: String
    public let backCode: String?
    public let intuitionNote: String

    private enum CodingKeys: String, CodingKey {
        case id, chapterId, unlockSectionId, stageLabel, category, frontTitle, frontPrompt
        case frontCode, backAnswer, backCode, intuitionNote
    }
}

// MARK: - 9. Concept Animations & Manim Videos (`animations_manifest.json` -> `[AnimationManifestItem]`)

public struct ConceptStoryBeat: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public let timeRange: String
    public let startSeconds: Double
    public let title: String
    public let formula: String?
    public let explanation: String

    public init(
        id: String,
        timeRange: String,
        startSeconds: Double,
        title: String,
        formula: String? = nil,
        explanation: String
    ) {
        self.id = id
        self.timeRange = timeRange
        self.startSeconds = startSeconds
        self.title = title
        self.formula = formula
        self.explanation = explanation
    }
}

public struct AnimationManifestItem: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let description: String
    public let kind: String
    public let resourceName: String
    public let durationLabel: String
    public let concepts: [String]
    public let relatedChapterId: Int?
    public let relatedChapterIds: [Int]?
    public let relatedReductionIds: [String]?
    public let keyTakeaway: String?
    public let storyBeats: [ConceptStoryBeat]?

    public var isLottie: Bool { kind.lowercased() == "lottie" }
    public var isVideo: Bool { kind.lowercased() == "video" }

    /// Effective related chapter IDs prioritizing explicit `relatedChapterIds` over legacy single `relatedChapterId`.
    public var effectiveChapterIds: [Int] {
        if let ids = relatedChapterIds, !ids.isEmpty {
            return ids
        }
        if let single = relatedChapterId {
            return [single]
        }
        return []
    }

    /// Excludes decorative masthead/brand pulse assets from chapter and reduction concept cards.
    public var isMastheadOrChromeAsset: Bool {
        resourceName == "lambda_masthead_pulse" || id == "lottie-lambda-masthead-pulse"
    }

    public init(
        id: String,
        title: String,
        subtitle: String,
        description: String,
        kind: String,
        resourceName: String,
        durationLabel: String,
        concepts: [String] = [],
        relatedChapterId: Int? = nil,
        relatedChapterIds: [Int]? = nil,
        relatedReductionIds: [String]? = nil,
        keyTakeaway: String? = nil,
        storyBeats: [ConceptStoryBeat]? = nil
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.description = description
        self.kind = kind
        self.resourceName = resourceName
        self.durationLabel = durationLabel
        self.concepts = concepts
        self.relatedChapterId = relatedChapterId
        self.relatedChapterIds = relatedChapterIds
        self.relatedReductionIds = relatedReductionIds
        self.keyTakeaway = keyTakeaway
        self.storyBeats = storyBeats
    }
}

// MARK: - 10. Reader Tap-to-Inspect & Hoogle Match Tier Contracts

public struct ReaderSymbolInspectionResult: Equatable, Sendable {
    public let symbol: String
    public let moduleName: String
    public let signature: String
    public let summary: String
    public let hackageCuratedId: String?
    public let typeclassId: String?
    public let hackageIndexSignature: HackageIndexSignature?

    public init(
        symbol: String,
        moduleName: String,
        signature: String,
        summary: String,
        hackageCuratedId: String? = nil,
        typeclassId: String? = nil,
        hackageIndexSignature: HackageIndexSignature? = nil
    ) {
        self.symbol = symbol
        self.moduleName = moduleName
        self.signature = signature
        self.summary = summary
        self.hackageCuratedId = hackageCuratedId
        self.typeclassId = typeclassId
        self.hackageIndexSignature = hackageIndexSignature
    }
}

public enum HoogleMatchTier: String, Equatable, Hashable, Sendable {
    case standard
    case alphaEquivalent
    case reorderedArgs
}
