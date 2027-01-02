import Foundation

/// End-of-season mini project: additive curriculum content that never replaces
/// daily lessons, quizzes, or section drills, and never blocks existing entries.
public struct SeasonProject: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let seasonId: String
    public let seasonLabel: String
    public let title: String
    public let subtitle: String
    public let unlockAfterChapterId: Int
    public let minutes: Int
    public let goal: String
    public let starterCode: String
    public let walkthrough: [String]
    public let checkpointPrompt: String
    public let checkpointAnswer: String
    public let takeaway: String

    public init(
        id: String,
        seasonId: String,
        seasonLabel: String,
        title: String,
        subtitle: String,
        unlockAfterChapterId: Int,
        minutes: Int,
        goal: String,
        starterCode: String,
        walkthrough: [String],
        checkpointPrompt: String,
        checkpointAnswer: String,
        takeaway: String
    ) {
        self.id = id
        self.seasonId = seasonId
        self.seasonLabel = seasonLabel
        self.title = title
        self.subtitle = subtitle
        self.unlockAfterChapterId = unlockAfterChapterId
        self.minutes = minutes
        self.goal = goal
        self.starterCode = starterCode
        self.walkthrough = walkthrough
        self.checkpointPrompt = checkpointPrompt
        self.checkpointAnswer = checkpointAnswer
        self.takeaway = takeaway
    }
}

struct SeasonProjectDataset: Codable, Hashable, Sendable {
    let projects: [SeasonProject]
}
