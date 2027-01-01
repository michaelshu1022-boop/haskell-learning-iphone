import XCTest
@testable import HaskellLearning

final class DailyLazySharingPocketTests: XCTestCase {
    func testGateOnlyMatchesLazySharingLetSharing() {
        XCTAssertTrue(DailyLazySharingPocketGate.applies(scenarioId: "lazy-sharing", variantId: "let-sharing"))
        XCTAssertFalse(DailyLazySharingPocketGate.applies(scenarioId: "lazy-sharing", variantId: "take-infinite"))
        XCTAssertFalse(DailyLazySharingPocketGate.applies(scenarioId: "discount", variantId: "let-sharing"))
    }

    func testCannotUnpackOrFinishWithoutACorrectJudgment() {
        var progress = DailyLazySharingPocketProgress()
        XCTAssertFalse(progress.unpackIfAllowed())
        XCTAssertFalse(progress.allowsStepAdvance(fromStepIndex: 0))
        XCTAssertFalse(progress.allowsCompletion(atNormalForm: true))

        progress.select("twice-copy")
        XCTAssertEqual(
            progress.verifySelection(),
            DailyLazySharingPocketCatalog.judgmentOptions.first(where: { $0.id == "twice-copy" })?.missReason
        )
        XCTAssertFalse(progress.judgmentPassed)
        XCTAssertFalse(progress.unpackIfAllowed())
    }

    func testCorrectJudgmentThenUnpackThenStepsUnlockCompletion() {
        var progress = DailyLazySharingPocketProgress()
        progress.select(DailyLazySharingPocketCatalog.correctOptionId)
        XCTAssertNil(progress.verifySelection())
        XCTAssertEqual(progress.phase, .readyToUnpack)
        XCTAssertFalse(progress.allowsStepAdvance(fromStepIndex: 0))

        XCTAssertTrue(progress.unpackIfAllowed())
        XCTAssertEqual(progress.phase, .walking)
        XCTAssertTrue(progress.allowsStepAdvance(fromStepIndex: 0))
        XCTAssertFalse(progress.allowsCompletion(atNormalForm: false))
        XCTAssertTrue(progress.allowsCompletion(atNormalForm: true))
    }

    func testCatalogHasExactlyOneCorrectOption() {
        let correct = DailyLazySharingPocketCatalog.judgmentOptions.filter(\.isCorrect)
        XCTAssertEqual(correct.count, 1)
        XCTAssertEqual(correct.first?.title, "1 次")
    }
}
