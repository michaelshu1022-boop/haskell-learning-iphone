import Foundation

// MARK: - What the learner has been taught so far

/// Every section of the course in reading order, used to decide whether an exercise is fair yet.
public struct CurriculumOrder: Sendable {
    private let positions: [String: Int]

    public init(chapters: [Chapter]) {
        var positions: [String: Int] = [:]
        for chapter in chapters {
            for section in chapter.sections where positions[section.id] == nil {
                positions[section.id] = positions.count
            }
        }
        self.positions = positions
    }

    public func position(of sectionId: String) -> Int? {
        positions[sectionId]
    }
}

/// The learner's reach on one day: everything up to today's section, plus sections finished earlier.
///
/// Sections before today's count as known even when unread, because starting at a later chapter is a
/// statement that the earlier ones are familiar.
public struct LearnedScope: Sendable {
    let order: CurriculumOrder
    let todayPosition: Int
    let completedSectionIds: Set<String>

    public init(order: CurriculumOrder, todaySectionId: String, completedSectionIds: Set<String>) {
        self.order = order
        self.todayPosition = order.position(of: todaySectionId) ?? 0
        self.completedSectionIds = completedSectionIds
    }

    /// Position of the section that unlocks an item, or nil when the learner is not there yet.
    /// Items without an unlock section never qualify, so unannotated data cannot leak into a lesson.
    public func unlockedPosition(_ sectionId: String?) -> Int? {
        guard let sectionId, let position = order.position(of: sectionId) else { return nil }
        return position <= todayPosition || completedSectionIds.contains(sectionId) ? position : nil
    }
}

// MARK: - Practice selection

public enum DailyPracticeSelector {
    public struct Candidate: Equatable, Sendable {
        public let id: String
        public let unlockSectionId: String?
        /// Sort key for the day it was last done. Nil means never; an empty string means done on an unknown day.
        public let lastDoneDateKey: String?

        public init(id: String, unlockSectionId: String?, lastDoneDateKey: String?) {
            self.id = id
            self.unlockSectionId = unlockSectionId
            self.lastDoneDateKey = lastDoneDateKey
        }
    }

    public struct Pick: Equatable, Sendable {
        public let id: String
        fileprivate let rank: Rank
    }

    /// New exercises first and, among those, the one closest behind today's section.
    /// After that, whichever was done longest ago.
    fileprivate struct Rank: Comparable, Sendable {
        let lastDone: String?
        let distance: Int

        static func < (lhs: Rank, rhs: Rank) -> Bool {
            switch (lhs.lastDone, rhs.lastDone) {
            case (nil, .some): return true
            case (.some, nil): return false
            case let (.some(left), .some(right)) where left != right: return left < right
            default: return lhs.distance < rhs.distance
            }
        }
    }

    /// Returns nil when nothing is unlocked; callers must not fall back to the full catalogue.
    public static func pick(from candidates: [Candidate], scope: LearnedScope) -> Pick? {
        candidates.compactMap { candidate -> Pick? in
            guard let position = scope.unlockedPosition(candidate.unlockSectionId) else { return nil }
            let distance = abs(scope.todayPosition - position)
            return Pick(id: candidate.id, rank: Rank(lastDone: candidate.lastDoneDateKey, distance: distance))
        }
        .min { lhs, rhs in
            if lhs.rank < rhs.rank { return true }
            if rhs.rank < lhs.rank { return false }
            return lhs.id < rhs.id
        }
    }

    /// Shows whichever kind has the better exercise today, alternating by day when they tie.
    public static func preferredKind(reduction: Pick?, typedHole: Pick?, daySeed: Int) -> DailyPracticeKind {
        guard let typedHole else { return .reduction }
        guard let reduction else { return .typedHole }
        if reduction.rank < typedHole.rank { return .reduction }
        if typedHole.rank < reduction.rank { return .typedHole }
        return daySeed.isMultiple(of: 2) ? .reduction : .typedHole
    }

    // MARK: Reference cards

    /// Rotates through the unlocked items tied to this chapter. Without any, rotates through the few
    /// most recently unlocked ones.
    public static func rotatingReference<Item>(
        from items: [Item],
        scope: LearnedScope,
        daySeed: Int,
        unlockSectionId: (Item) -> String?,
        isRelated: (Item) -> Bool
    ) -> Item? {
        let unlocked = items.compactMap { item in
            scope.unlockedPosition(unlockSectionId(item)).map { (item: item, position: $0) }
        }
        let related = unlocked.filter { isRelated($0.item) }.map(\.item)
        let pool = related.isEmpty
            ? unlocked.sorted { $0.position > $1.position }.prefix(4).map(\.item)
            : related
        return pool.isEmpty ? nil : pool[abs(daySeed) % pool.count]
    }
}

// MARK: - Building step 2 and step 3 of the plan

extension DailyLessonPlan {
    @MainActor
    static func learnedScope(
        repository: CurriculumRepository,
        store: AppStateStore,
        todaySectionId: String
    ) -> LearnedScope {
        LearnedScope(
            order: CurriculumOrder(chapters: repository.chapters),
            todaySectionId: todaySectionId,
            completedSectionIds: store.completedSectionIds
        )
    }

    @MainActor
    static func buildPracticeTask(
        chapter: Chapter,
        scope: LearnedScope,
        repository: CurriculumRepository,
        store: AppStateStore,
        dateKey: String,
        daySeed: Int
    ) -> DailyPracticeTask {
        let course = store.course
        let variants = repository.reductionScenarios.flatMap { scenario in
            scenario.variants.filter { $0.steps.count >= 2 }.map { (scenario: scenario, variant: $0) }
        }
        let holes = repository.typeclassGraph.typedHoles

        // Whatever was already done today for this chapter stays put, so finishing an exercise never
        // swaps it for another one while its result is still on screen.
        let doneToday = course.practicesDone(on: dateKey, chapterId: chapter.id)

        #if DEBUG
        if let forcedId = store.debugForceDailyPracticeVariantId,
           let forced = variants.first(where: { $0.variant.id == forcedId }) {
            return DailyPracticeTask(
                taskId: "daily::practice::ch\(chapter.id)",
                defaultKind: .reduction,
                reductionScenario: forced.scenario,
                reductionVariant: forced.variant,
                typedHole: nil
            )
        }
        #endif

        let variantPick = DailyPracticeSelector.pick(
            from: variants.map {
                .init(
                    id: $0.variant.id,
                    unlockSectionId: $0.variant.unlockSectionId,
                    lastDoneDateKey: course.lastPracticeDateKey(.reduction, id: $0.variant.id)
                )
            },
            scope: scope
        )
        let holePick = DailyPracticeSelector.pick(
            from: holes.map {
                .init(
                    id: $0.id,
                    unlockSectionId: $0.unlockSectionId,
                    lastDoneDateKey: course.lastPracticeDateKey(.typedHole, id: $0.id)
                        ?? (store.solvedTypedHoleIds.contains($0.id) ? "" : nil)
                )
            },
            scope: scope
        )

        let variantId = doneToday.last { $0.kind == .reduction }?.id ?? variantPick?.id
        let holeId = doneToday.last { $0.kind == .typedHole }?.id ?? holePick?.id
        let chosenVariant = variants.first { $0.variant.id == variantId }

        return DailyPracticeTask(
            taskId: "daily::practice::ch\(chapter.id)",
            defaultKind: doneToday.last?.kind
                ?? DailyPracticeSelector.preferredKind(reduction: variantPick, typedHole: holePick, daySeed: daySeed),
            reductionScenario: chosenVariant?.scenario,
            reductionVariant: chosenVariant?.variant,
            typedHole: holes.first { $0.id == holeId }
        )
    }

    @MainActor
    static func buildReferenceTask(
        chapter: Chapter,
        scope: LearnedScope,
        repository: CurriculumRepository,
        daySeed: Int
    ) -> DailyReferenceTask {
        let chapterRefs = Set(chapter.hackageRefs)
        let signature = DailyPracticeSelector.rotatingReference(
            from: repository.hackageSignatures,
            scope: scope,
            daySeed: daySeed,
            unlockSectionId: \.unlockSectionId,
            isRelated: { chapterRefs.contains($0.id) }
        )
        let pattern = DailyPracticeSelector.rotatingReference(
            from: repository.fpPatterns,
            scope: scope,
            daySeed: daySeed,
            unlockSectionId: \.unlockSectionId,
            isRelated: { $0.relatedChapterIds.contains(chapter.id) }
        )
        let prefersSignature = (chapter.id + daySeed).isMultiple(of: 2)

        return DailyReferenceTask(
            taskId: "daily::reference::ch\(chapter.id)",
            defaultKind: pattern == nil || (prefersSignature && signature != nil) ? .hackage : .pattern,
            hackageSignature: signature,
            fpPattern: pattern
        )
    }
}
