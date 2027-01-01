import XCTest
@testable import HaskellLearning

@MainActor
final class FirstPocketExperienceTests: XCTestCase {
    private var suiteName = ""
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "first-pocket-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        super.tearDown()
    }

    func testFreshInstallShouldPresentFirstPocket() {
        let store = AppStateStore(defaults: defaults)
        XCTAssertFalse(store.firstPocketExperienceCompleted)
        XCTAssertTrue(store.shouldPresentFirstPocketExperience)
    }

    func testSecondLaunchDoesNotPresentAgain() {
        let store = AppStateStore(defaults: defaults)
        FirstPocketExperienceActions.apply(.beginnerStart, to: store)
        store.flushPendingSaves()

        let relaunched = AppStateStore(defaults: defaults)
        XCTAssertTrue(relaunched.firstPocketExperienceCompleted)
        XCTAssertEqual(relaunched.firstPocketExperienceChoiceRaw, FirstPocketExperienceChoice.beginnerStart.rawValue)
        XCTAssertFalse(relaunched.shouldPresentFirstPocketExperience)
        XCTAssertTrue(relaunched.completedSectionKeys.isEmpty)
    }

    func testUpgradeWithExistingProgressMigratesWithoutWiping() {
        let seed = AppStateStore(defaults: defaults)
        seed.markSectionCompleted(chapterId: 1, sectionId: "ch01-pure-functional")
        seed.quizAnswers["ch01-q1"] = 2
        seed.flushPendingSaves()
        XCTAssertFalse(defaults.bool(forKey: FirstPocketExperienceGate.completedStorageKey))

        let upgraded = AppStateStore(defaults: defaults)
        XCTAssertTrue(upgraded.firstPocketExperienceCompleted)
        XCTAssertFalse(upgraded.shouldPresentFirstPocketExperience)
        XCTAssertTrue(upgraded.isSectionCompleted(chapterId: 1, sectionId: "ch01-pure-functional"))
        XCTAssertEqual(upgraded.quizAnswers["ch01-q1"], 2)
    }

    func testCodedSkipKnownMarksIntroSectionsOnly() {
        let store = AppStateStore(defaults: defaults)
        FirstPocketExperienceActions.apply(.codedSkipKnown, to: store)

        for sectionId in FirstPocketExperienceGate.skippableIntroSectionIds {
            XCTAssertTrue(store.isSectionCompleted(chapterId: 1, sectionId: sectionId))
        }
        XCTAssertFalse(store.isSectionCompleted(chapterId: 1, sectionId: "ch01-lazy-evaluation"))
        XCTAssertEqual(store.lastReadSectionId(for: 1), FirstPocketExperienceGate.resumeSectionId)
        XCTAssertEqual(store.firstPocketExperienceChoiceRaw, FirstPocketExperienceChoice.codedSkipKnown.rawValue)
    }

    func testSkipDoesNotRewriteProgress() {
        let store = AppStateStore(defaults: defaults)
        FirstPocketExperienceActions.apply(.skipped, to: store)
        XCTAssertTrue(store.completedSectionKeys.isEmpty)
        XCTAssertTrue(store.firstPocketExperienceCompleted)
        XCTAssertFalse(store.shouldPresentFirstPocketExperience)
    }

    func testForceDebugOverridesCompletedFlag() {
        let store = AppStateStore(defaults: defaults)
        store.markFirstPocketExperienceCompleted(choice: .skipped)
        store.debugForceFirstPocketExperience = true
        XCTAssertTrue(store.shouldPresentFirstPocketExperience)
        store.debugSkipFirstPocketExperience = true
        XCTAssertFalse(store.shouldPresentFirstPocketExperience)
    }

    func testGateTreatsOnlyLaterCourseChapterAsPriorStudy() {
        XCTAssertFalse(
            FirstPocketExperienceGate.hasExistingStudyProgress(
                completedSectionKeys: [],
                completedChapterIds: [],
                quizAnswerCount: 0,
                solvedCheckpointCount: 0,
                completedExerciseCount: 0,
                solvedTypedHoleCount: 0,
                dailyCompletedTaskCount: 0,
                practiceRecordCount: 0,
                flashcardReviewCount: 0,
                studyActiveDayCount: 0,
                lastReadSectionCount: 0,
                courseChapterId: 1,
                activeChapterId: 1
            )
        )
        XCTAssertTrue(
            FirstPocketExperienceGate.hasExistingStudyProgress(
                completedSectionKeys: [],
                completedChapterIds: [],
                quizAnswerCount: 0,
                solvedCheckpointCount: 0,
                completedExerciseCount: 0,
                solvedTypedHoleCount: 0,
                dailyCompletedTaskCount: 0,
                practiceRecordCount: 0,
                flashcardReviewCount: 0,
                studyActiveDayCount: 0,
                lastReadSectionCount: 0,
                courseChapterId: 2,
                activeChapterId: 1
            )
        )
    }
}
