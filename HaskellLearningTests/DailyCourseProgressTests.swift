import XCTest
@testable import HaskellLearning

@MainActor
final class DailyCourseProgressTests: XCTestCase {
    private var suiteName = ""
    private var defaults: UserDefaults!
    private static var loadedRepository: CurriculumRepository?

    override func setUp() async throws {
        suiteName = "course-tests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
    }

    private func repository() async -> CurriculumRepository {
        if let loaded = Self.loadedRepository { return loaded }
        let repository = CurriculumRepository(bundle: .main, autoLoad: false)
        await repository.loadCoreDatasetsIfNeeded()
        await repository.ensureCoreSecondaryLoaded()
        Self.loadedRepository = repository
        return repository
    }

    private func completeChapter(_ chapter: Chapter, in store: AppStateStore) {
        for section in chapter.sections {
            store.markSectionCompleted(chapterId: chapter.id, sectionId: section.id)
        }
    }

    // MARK: Migration

    func testFreshInstallStartsAtChapterOne() {
        XCTAssertEqual(DailyCourseProgress(defaults: defaults).chapterId, 1)
    }

    func testUpgradePrefersTheLastDailyReadingOverTheBrowsedChapter() throws {
        let tasks = ["2026-12-01": ["daily-read-2-a"], "2026-12-03": ["daily-read-4-b", "daily::practice::ch4"]]
        defaults.set(try JSONEncoder().encode(tasks), forKey: "haskell.dailyCompletedTasksByDate")
        defaults.set(17, forKey: "haskell.activeChapterId")
        XCTAssertEqual(DailyCourseProgress(defaults: defaults).chapterId, 4)
    }

    func testUpgradeWithoutDailyHistoryKeepsTheOldChapter() {
        defaults.set(6, forKey: "haskell.activeChapterId")
        XCTAssertEqual(DailyCourseProgress(defaults: defaults).chapterId, 6)
        defaults.set(9, forKey: "haskell.activeChapterId")
        XCTAssertEqual(DailyCourseProgress(defaults: defaults).chapterId, 6, "migration must run only once")
    }

    func testTaskIdsDoNotMatchByPrefix() {
        XCTAssertEqual(DailyTaskId.chapterId("daily::practice::ch12"), 12)
        XCTAssertEqual(DailyTaskId.chapterId("daily-read-1-ch01-static-types"), 1)
        XCTAssertNil(DailyTaskId.chapterId("something-else"))
    }

    // MARK: Browsing leaves the course alone

    func testBrowsingAnyChapterKeepsTodaysLesson() async throws {
        let repository = await repository()
        let store = AppStateStore(defaults: defaults)
        let before = try XCTUnwrap(DailyLessonPlan.build(repository: repository, store: store))
        before.allTaskIds.forEach { store.markDailyTaskCompleted($0) }
        let streak = store.currentStudyStreakDays

        for chapter in repository.chapters {
            store.jumpToChapter(chapter.id)
            store.triggerDailyLesson(preferredChapterId: chapter.id)
            let after = try XCTUnwrap(DailyLessonPlan.build(repository: repository, store: store))
            XCTAssertEqual(after.allTaskIds, before.allTaskIds)
            XCTAssertEqual(store.todayCompletedCount(among: after.allTaskIds), 3)
            XCTAssertEqual(store.currentStudyStreakDays, streak)
        }
    }

    func testReviewScopeFollowsTheCourseNotTheReader() async {
        let repository = await repository()
        let store = AppStateStore(defaults: defaults)
        store.jumpToChapter(18)
        let due = store.dueFlashcards(from: repository.flashcards, limit: 100)
        XCTAssertFalse(due.isEmpty)
        XCTAssertTrue(due.allSatisfy { $0.chapterId == 1 })
    }

    func testBonusRoundNeverDealsCardsFromLaterChapters() async {
        let repository = await repository()
        let store = AppStateStore(defaults: defaults)
        store.course.selectChapter(5, dateKey: "2026-01-01")
        for card in repository.flashcards where card.chapterId == 5 {
            store.recordFlashcardReview(cardId: card.id, remembered: true)
        }
        let bonus = store.voluntaryRefresherFlashcards(from: repository.flashcards, limit: 100)
        XCTAssertFalse(bonus.isEmpty)
        XCTAssertTrue(bonus.allSatisfy { $0.chapterId <= 5 })
    }

    // MARK: Advancing

    func testPickingAChapterSurvivesRelaunchAndContinuesFromThere() async throws {
        let repository = await repository()
        var store = AppStateStore(defaults: defaults)
        store.course.selectChapter(7, dateKey: AppStateStore.todayDateKey())
        store = AppStateStore(defaults: defaults)
        let now = Date()
        XCTAssertEqual(DailyLessonPlan.build(repository: repository, store: store, now: now)?.targetChapter.id, 7)

        completeChapter(repository.chapters[6], in: store)
        let nextDay = now.addingTimeInterval(86_400)
        XCTAssertEqual(DailyLessonPlan.build(repository: repository, store: store, now: nextDay)?.targetChapter.id, 8)
    }

    func testFinishedChapterCanStillBePickedForToday() async {
        let repository = await repository()
        let store = AppStateStore(defaults: defaults)
        completeChapter(repository.chapters[0], in: store)
        XCTAssertEqual(DailyLessonPlan.build(repository: repository, store: store)?.targetChapter.id, 2)
        store.course.selectChapter(1, dateKey: AppStateStore.todayDateKey())
        XCTAssertEqual(DailyLessonPlan.build(repository: repository, store: store)?.targetChapter.id, 1)
    }

    /// The result screen promises a section for tomorrow; the next day's plan has to keep that promise.
    func testTomorrowPreviewMatchesTheNextDaysPlanThroughTheWholeCourse() async throws {
        let repository = await repository()
        let store = AppStateStore(defaults: defaults)
        store.course.selectChapter(18, dateKey: "2000-01-01")
        var day = Date(timeIntervalSince1970: 1_767_243_600)
        let total = repository.chapters.reduce(0) { $0 + $1.sections.count }
        var visited: Set<String> = []
        for _ in 0..<total {
            let plan = try XCTUnwrap(DailyLessonPlan.build(repository: repository, store: store, now: day))
            XCTAssertTrue(visited.insert(plan.readingTask.section.id).inserted)
            store.course.advance(to: plan.targetChapter.id)
            store.markSectionCompleted(chapterId: plan.targetChapter.id, sectionId: plan.readingTask.section.id)
            store.markDailyTaskCompleted(plan.readingTask.taskId, now: day)
            guard visited.count < total else { break }
            let promised = try XCTUnwrap(DailyLessonPlan.nextTomorrowSlice(repository: repository, store: store, after: plan))
            day = day.addingTimeInterval(86_400)
            let next = try XCTUnwrap(DailyLessonPlan.build(repository: repository, store: store, now: day))
            XCTAssertEqual(next.readingTask.section.id, promised.section.id)
        }
        XCTAssertEqual(visited.count, total)
    }
}
