import XCTest
@testable import HaskellLearning

/// Phase 4.5 baseline locks for 选题 / 进度迁移 / 选项顺序 (unit level).
@MainActor
final class Phase45SelectionMigrationOrderTests: XCTestCase {
    private var suiteName = ""
    private var defaults: UserDefaults!

    override func setUp() async throws {
        suiteName = "phase45-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
    }

    // MARK: 选题 (chapter + practice selection)

    func testSelectingChapterPinsTodaysLessonTargetWithoutAdvancingProgress() async throws {
        let repository = await CurriculumFixture.repository()
        let store = AppStateStore(defaults: defaults)
        let before = try XCTUnwrap(DailyLessonPlan.build(repository: repository, store: store))
        XCTAssertEqual(before.targetChapter.id, 1)

        store.course.selectChapter(5, dateKey: AppStateStore.todayDateKey())
        let after = try XCTUnwrap(DailyLessonPlan.build(repository: repository, store: store))
        XCTAssertEqual(after.targetChapter.id, 5)
        XCTAssertTrue(store.completedSectionKeys.isEmpty, "picking a chapter must not mark sections done")
    }

    func testPracticeSelectionStaysInsideLearnedScopeForChosenChapter() async throws {
        let repository = await CurriculumFixture.repository()
        let store = AppStateStore(defaults: defaults)
        store.course.selectChapter(3, dateKey: AppStateStore.todayDateKey())
        let plan = try XCTUnwrap(DailyLessonPlan.build(repository: repository, store: store))
        XCTAssertEqual(plan.targetChapter.id, 3)

        let order = CurriculumOrder(chapters: repository.chapters)
        let todayPosition = try XCTUnwrap(order.position(of: plan.readingTask.section.id))
        let unlocks = [
            plan.practiceTask.reductionVariant?.unlockSectionId,
            plan.practiceTask.typedHole?.unlockSectionId,
            plan.practiceTask.sectionDrill?.unlockSectionId
        ].compactMap { $0 }
        XCTAssertFalse(unlocks.isEmpty)
        for unlock in unlocks {
            let unlockPosition = try XCTUnwrap(order.position(of: unlock))
            XCTAssertLessThanOrEqual(unlockPosition, todayPosition)
        }
    }

    // MARK: 进度迁移

    func testLegacyActiveChapterMigratesOnceThenIgnoresFurtherLegacyWrites() throws {
        defaults.set(11, forKey: "haskell.activeChapterId")
        let first = DailyCourseProgress(defaults: defaults)
        XCTAssertEqual(first.chapterId, 11)

        defaults.set(19, forKey: "haskell.activeChapterId")
        let second = DailyCourseProgress(defaults: defaults)
        XCTAssertEqual(second.chapterId, 11, "migration must not re-run from legacy key after first load")
    }

    func testDailyTaskHistoryBeatsLegacyActiveChapterOnUpgrade() throws {
        let tasks = ["2026-11-02": ["daily-read-8-intro", "daily::practice::ch8"]]
        defaults.set(try JSONEncoder().encode(tasks), forKey: "haskell.dailyCompletedTasksByDate")
        defaults.set(2, forKey: "haskell.activeChapterId")
        XCTAssertEqual(DailyCourseProgress(defaults: defaults).chapterId, 8)
    }

    // MARK: 选项顺序

    func testQuizDisplayOptionsKeepStablePermutationAndCorrectIndexMapping() {
        let quizzes = CurriculumFixture.chapters.flatMap(\.quizzes)
        XCTAssertGreaterThan(quizzes.count, 100)
        for quiz in quizzes {
            let shown = quiz.displayOptions
            XCTAssertEqual(Set(shown.map(\.originalIndex)), Set(0..<quiz.options.count))
            XCTAssertEqual(shown.map(\.label), Array(["A", "B", "C", "D", "E", "F"].prefix(shown.count)))
            // correctIndex stays the curriculum index; UI maps via originalIndex.
            XCTAssertTrue((0..<quiz.options.count).contains(quiz.correctIndex))
            XCTAssertEqual(
                shown.first(where: { $0.originalIndex == quiz.correctIndex })?.text,
                quiz.options[quiz.correctIndex]
            )
        }
    }

    func testPredictOutputDrillOptionsUseStableOrderKeys() async throws {
        let repository = await CurriculumFixture.repository()
        let drills = repository.sectionDrills.filter { $0.kind == .predictOutput && !$0.options.isEmpty }
        XCTAssertFalse(drills.isEmpty)
        for drill in drills {
            let order = StableOptionOrder.indices(count: drill.options.count, key: drill.id)
            XCTAssertEqual(order.sorted(), Array(0..<drill.options.count))
            let again = StableOptionOrder.indices(count: drill.options.count, key: drill.id)
            XCTAssertEqual(order, again, "order must be pinned for drill \(drill.id)")
            XCTAssertTrue((0..<drill.options.count).contains(drill.correctIndex))
        }
    }
}
