import XCTest
@testable import HaskellLearning

@MainActor
final class DailyPracticeSelectorTests: XCTestCase {
    private var suiteName = ""
    private var defaults: UserDefaults!

    override func setUp() async throws {
        suiteName = "practice-tests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
    }

    private func exerciseId(_ task: DailyPracticeTask) -> String? {
        switch task.defaultKind {
        case .reduction:
            return task.reductionVariant?.id
        case .typedHole:
            return task.typedHole?.id
        case .predictOutput, .orderSteps:
            return task.sectionDrill?.id
        }
    }

    private func unlockSectionId(_ task: DailyPracticeTask) -> String? {
        switch task.effectiveKind(preferred: nil) {
        case .reduction:
            return task.reductionVariant?.unlockSectionId
        case .typedHole:
            return task.typedHole?.unlockSectionId
        case .predictOutput, .orderSteps:
            return task.sectionDrill?.unlockSectionId
        }
    }

    private func finish(_ plan: DailyLessonPlan, in store: AppStateStore, now: Date) throws {
        let task = plan.practiceTask
        let id = try XCTUnwrap(exerciseId(task))
        store.course.recordPractice(task.defaultKind, id: id, chapterId: plan.targetChapter.id, dateKey: plan.dateKey)
        if task.defaultKind == .typedHole { store.solvedTypedHoleIds.insert(id) }
        store.course.advance(to: plan.targetChapter.id)
        store.markSectionCompleted(chapterId: plan.targetChapter.id, sectionId: plan.readingTask.section.id)
        plan.allTaskIds.forEach { store.markDailyTaskCompleted($0, now: now) }
    }

    /// Studies the whole course one section a day, for every possible day of the year to start on.
    func testNoLessonEverReachesPastTodaysSection() async throws {
        let repository = await CurriculumFixture.repository()
        let order = CurriculumOrder(chapters: repository.chapters)
        let sections = repository.chapters.flatMap { chapter in chapter.sections.map { (chapter, $0) } }
        XCTAssertEqual(sections.count, 139)

        for daySeed in 1...365 {
            let store = AppStateStore(defaults: defaults)
            for (position, entry) in sections.enumerated() {
                let scope = DailyLessonPlan.learnedScope(
                    repository: repository, store: store, todaySectionId: entry.1.id
                )
                let practice = DailyLessonPlan.buildPracticeTask(
                    chapter: entry.0, scope: scope, repository: repository, store: store,
                    dateKey: "any-day", daySeed: daySeed + position
                )
                let reference = DailyLessonPlan.buildReferenceTask(
                    chapter: entry.0, scope: scope, repository: repository, daySeed: daySeed + position
                )
                XCTAssertNotNil(exerciseId(practice), entry.1.id)
                XCTAssertNotNil(reference.hackageSignature, entry.1.id)
                let unlocks = [
                    practice.reductionVariant.map(\.unlockSectionId),
                    practice.typedHole.map(\.unlockSectionId),
                    practice.sectionDrill.map(\.unlockSectionId),
                    reference.hackageSignature.map(\.unlockSectionId),
                    reference.fpPattern.map(\.unlockSectionId)
                ].compactMap { $0 }
                for unlock in unlocks {
                    let unlockPosition = try XCTUnwrap(order.position(of: try XCTUnwrap(unlock)))
                    XCTAssertLessThanOrEqual(unlockPosition, position, "\(entry.1.id) got \(unlock ?? "")")
                }
            }
        }
    }

    /// Each section prefers its own dedicated Step-2 practice on a fresh path day.
    func testEverySectionGetsDedicatedPracticeOnPath() async throws {
        let repository = await CurriculumFixture.repository()
        let store = AppStateStore(defaults: defaults)
        var day = Date(timeIntervalSince1970: 1_767_243_600)
        var coveredDedicated = 0

        for _ in 0..<139 {
            let plan = try XCTUnwrap(DailyLessonPlan.build(repository: repository, store: store, now: day))
            let todayId = plan.readingTask.section.id
            let unlock = try XCTUnwrap(unlockSectionId(plan.practiceTask))
            XCTAssertEqual(unlock, todayId, "section \(todayId) should get its own practice, got \(unlock)")
            if unlock == todayId { coveredDedicated += 1 }
            try finish(plan, in: store, now: day)
            day = day.addingTimeInterval(86_400)
        }

        XCTAssertEqual(coveredDedicated, 139)
    }

    func testWholeCourseHasNoBackToBackRepeats() async throws {
        let repository = await CurriculumFixture.repository()
        let store = AppStateStore(defaults: defaults)
        var day = Date(timeIntervalSince1970: 1_767_243_600)
        var done: [String] = []

        for _ in 0..<139 {
            let plan = try XCTUnwrap(DailyLessonPlan.build(repository: repository, store: store, now: day))
            done.append(try XCTUnwrap(exerciseId(plan.practiceTask)))
            try finish(plan, in: store, now: day)
            day = day.addingTimeInterval(86_400)
        }

        XCTAssertEqual(Set(done).count, 139)
        for (previous, next) in zip(done, done.dropFirst()) {
            XCTAssertNotEqual(previous, next)
        }
    }

    func testFirstDayUsesTheFirstSectionsOwnExercise() async throws {
        let repository = await CurriculumFixture.repository()
        let plan = try XCTUnwrap(DailyLessonPlan.build(repository: repository, store: AppStateStore(defaults: defaults)))
        XCTAssertEqual(plan.practiceTask.reductionVariant?.id, "discount-substitution")
        XCTAssertNil(plan.practiceTask.typedHole)
        XCTAssertNil(plan.practiceTask.sectionDrill)
        XCTAssertFalse(plan.practiceTask.canSwitchModality)
        XCTAssertNil(plan.referenceTask.fpPattern)
    }

    func testSolvingAnExerciseDoesNotSwapItOut() async throws {
        let repository = await CurriculumFixture.repository()
        let store = AppStateStore(defaults: defaults)
        store.course.selectChapter(6, dateKey: AppStateStore.todayDateKey())
        for section in repository.chapters[5].sections.prefix(4) {
            store.markSectionCompleted(chapterId: 6, sectionId: section.id)
        }
        let before = try XCTUnwrap(DailyLessonPlan.build(repository: repository, store: store))
        let hole = try XCTUnwrap(before.practiceTask.typedHole)

        store.solvedTypedHoleIds.insert(hole.id)
        store.course.recordPractice(.typedHole, id: hole.id, chapterId: 6, dateKey: before.dateKey)

        let relaunched = AppStateStore(defaults: defaults)
        for candidate in [store, relaunched] {
            let after = try XCTUnwrap(DailyLessonPlan.build(repository: repository, store: candidate))
            XCTAssertEqual(after.practiceTask.typedHole?.id, hole.id)
            XCTAssertEqual(after.practiceTask.defaultKind, .typedHole)
        }
        let tomorrow = Date().addingTimeInterval(86_400)
        let next = try XCTUnwrap(DailyLessonPlan.build(repository: repository, store: store, now: tomorrow))
        XCTAssertNotEqual(next.practiceTask.typedHole?.id, hole.id)
    }

    func testUnannotatedExercisesAreNeverPicked() {
        let order = CurriculumOrder(chapters: [])
        let scope = LearnedScope(order: order, todaySectionId: "x", completedSectionIds: ["x"])
        let candidates = [
            DailyPracticeSelector.Candidate(id: "a", unlockSectionId: nil, lastDoneDateKey: nil),
            DailyPracticeSelector.Candidate(id: "b", unlockSectionId: "x", lastDoneDateKey: nil)
        ]
        XCTAssertNil(DailyPracticeSelector.pick(from: candidates, scope: scope))
    }

    func testSectionDrillsDecodeAndCoverOrphans() async throws {
        let repository = await CurriculumFixture.repository()
        XCTAssertEqual(repository.sectionDrills.count, 88)
        XCTAssertTrue(repository.sectionDrills.contains { $0.kind == .predictOutput })
        XCTAssertTrue(repository.sectionDrills.contains { $0.kind == .orderSteps })
        let unlocks = Set(repository.sectionDrills.map(\.unlockSectionId))
        XCTAssertEqual(unlocks.count, 88)
    }
}
