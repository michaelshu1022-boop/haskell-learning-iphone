import XCTest
@testable import HaskellLearning

@MainActor
final class SystemEntryPocketLaunchTests: XCTestCase {
    private var suiteName = ""
    private var defaults: UserDefaults!

    override func setUp() async throws {
        suiteName = "system-entry-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
    }

    func testOpenTodayPocketDoesNotRewriteLearningChapter() async throws {
        let repository = await CurriculumFixture.repository()
        let store = AppStateStore(defaults: defaults)
        store.course.selectChapter(7, dateKey: AppStateStore.todayDateKey())
        let learningBefore = store.course.chapterId
        let activeBefore = store.activeChapterId

        store.openTodayPocketUnpack(source: SystemEntryLaunchSource.todayPocket)

        XCTAssertEqual(store.course.chapterId, learningBefore, "learning chapter must stay put")
        XCTAssertEqual(store.activeChapterId, activeBefore, "reader browse chapter must stay put")
        XCTAssertEqual(store.pendingForcePracticeVariantId, DailyLazySharingPocketGate.variantId)

        let request = try XCTUnwrap(store.dailySessionLaunchRequest)
        XCTAssertNil(request.preferredChapterId)
        XCTAssertEqual(request.preferredStep, "practice")
        XCTAssertTrue(request.forceTodayPocket)

        // Home may rebuild the plan before launch handling; force must survive that.
        let preview = try XCTUnwrap(
            DailyLessonPlan.build(
                repository: repository,
                store: store,
                preferredChapterId: request.preferredChapterId
            )
        )
        XCTAssertEqual(preview.targetChapter.id, learningBefore)
        XCTAssertEqual(preview.practiceTask.reductionVariant?.id, DailyLazySharingPocketGate.variantId)
        XCTAssertEqual(store.pendingForcePracticeVariantId, DailyLazySharingPocketGate.variantId)

        let plan = try XCTUnwrap(
            DailyLessonPlan.build(
                repository: repository,
                store: store,
                preferredChapterId: request.preferredChapterId
            )
        )
        XCTAssertEqual(plan.practiceTask.reductionVariant?.id, DailyLazySharingPocketGate.variantId)

        store.consumeDailyLessonLaunchRequest(id: request.id)
        XCTAssertEqual(
            store.pendingForcePracticeVariantId,
            DailyLazySharingPocketGate.variantId,
            "force must survive launch consume so session re-builds still see the pocket"
        )
        store.clearPendingForcePracticeVariant()
        XCTAssertNil(store.pendingForcePracticeVariantId)
    }

    func testOpenHackageSearchAllowsEmptyQuery() {
        let store = AppStateStore(defaults: defaults)
        store.activeMode = .reader
        store.openHackageFunctionSearch(query: "")
        XCTAssertEqual(store.activeMode, .hackage)
        XCTAssertEqual(store.hackageSearchQuery, "")
    }
}
