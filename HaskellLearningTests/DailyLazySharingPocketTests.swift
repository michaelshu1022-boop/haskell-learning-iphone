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

    func testJudgmentDisplayOrderIsStableShuffleByQuestionId() {
        let firstOpen = DailyLazySharingPocketCatalog.displayJudgmentOptions
        let secondOpen = DailyLazySharingPocketCatalog.displayJudgmentOptions
        XCTAssertEqual(firstOpen.map(\.id), secondOpen.map(\.id), "same question id must reopen with the same order")
        XCTAssertEqual(
            Set(firstOpen.map(\.id)),
            Set(DailyLazySharingPocketCatalog.judgmentOptions.map(\.id))
        )
        XCTAssertEqual(firstOpen.map(\.label), ["A", "B", "C"])
        // Catalog declares the correct option first; display order must not keep it glued to A.
        XCTAssertNotEqual(
            firstOpen.map(\.id),
            DailyLazySharingPocketCatalog.judgmentOptions.map(\.id)
        )
        XCTAssertNotEqual(
            firstOpen.first?.id,
            DailyLazySharingPocketCatalog.correctOptionId,
            "correct option must not always sit in position A"
        )
        // Scoring still keys off option id, independent of on-screen letter.
        var progress = DailyLazySharingPocketProgress()
        progress.select(DailyLazySharingPocketCatalog.correctOptionId)
        XCTAssertNil(progress.verifySelection())
    }

    func testOpenedPocketDoesNotKeepMidUnpackNarration() {
        let midUnpackHeap = "正在拆开 x 的待算小包 (1 + 2)"
        let sealed = DailyLazySharingPocketCatalog.displayStepCopy(
            rule: "乘法催着拆左边",
            explanation: "原始说明",
            heapNote: midUnpackHeap,
            hasUnpacked: false
        )
        XCTAssertEqual(sealed.heapNote, midUnpackHeap)

        let opened = DailyLazySharingPocketCatalog.displayStepCopy(
            rule: "乘法催着拆左边",
            explanation: "原始说明",
            heapNote: midUnpackHeap,
            hasUnpacked: true
        )
        XCTAssertFalse(opened.heapNote?.contains("正在拆开") == true)
        XCTAssertTrue(opened.heapNote?.contains("x = 3") == true)
        XCTAssertEqual(opened.rule, "小包已经拆开")

        let shared = DailyLazySharingPocketCatalog.displayStepCopy(
            rule: "共享！",
            explanation: "小本本已更新",
            heapNote: "小本本已更新：x = 3 · 命中缓存，省了 1 次加法！",
            hasUnpacked: true
        )
        XCTAssertEqual(shared.rule, "共享！")
        XCTAssertEqual(shared.heapNote, "小本本已更新：x = 3 · 命中缓存，省了 1 次加法！")
        XCTAssertEqual(DailyLazySharingPocketCatalog.stepIndexAfterUnpack(stepCount: 6), 2)
    }
}
