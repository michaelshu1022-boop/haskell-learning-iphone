import XCTest

/// UI coverage for Phase 1.3 / 4.5 first-pocket onboarding (Simulator).
final class FirstPocketUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments += [
            "-forceFirstPocketExperience",
            "-UITesting",
        ]
        app.launch()
    }

    /// Fresh forced first-pocket cover: intro + skip-all path returns to Today without crashing.
    func testFirstPocketSkipAllReturnsToToday() {
        let intro = app.descendants(matching: .any)["firstPocketIntroSentence"]
        XCTAssertTrue(intro.waitForExistence(timeout: 20), "first-pocket intro should appear")

        let skip = app.descendants(matching: .any)["firstPocketSkipAll"]
        XCTAssertTrue(skip.waitForExistence(timeout: 5))
        skip.tap()

        let todayTab = app.descendants(matching: .any)["compactDuolingoTab_daily"]
        XCTAssertTrue(todayTab.waitForExistence(timeout: 15), "Today tab should be reachable after skip")

        let progress = app.descendants(matching: .any)["dailyProgressCard"]
        XCTAssertTrue(progress.waitForExistence(timeout: 15), "Today progress card should show after first-pocket dismissal")
    }

    /// Judgment → unpack sealed pocket → “没写过代码” beginner start.
    func testFirstPocketBeginnerPathThroughCodingPrompt() {
        let intro = app.descendants(matching: .any)["firstPocketIntroSentence"]
        XCTAssertTrue(intro.waitForExistence(timeout: 20))

        // Correct judgment id from DailyLazySharingPocketCatalog: once-shared
        let correct = app.descendants(matching: .any)["dailyLazySharingJudgment_once-shared"]
        XCTAssertTrue(correct.waitForExistence(timeout: 12), "judgment options should appear")
        correct.tap()

        let commit = app.descendants(matching: .any)["dailyLazySharingJudgmentCommit"]
        XCTAssertTrue(commit.waitForExistence(timeout: 5))
        commit.tap()

        let pocket = app.descendants(matching: .any)["dailyLazySharingPocketCapsule"]
        XCTAssertTrue(pocket.waitForExistence(timeout: 8))
        // Capsule becomes tappable after judgment; VoiceOver action name is「拆开」.
        pocket.tap()

        let coding = app.descendants(matching: .any)["firstPocketCodingPrompt"]
        XCTAssertTrue(coding.waitForExistence(timeout: 12), "coding prompt should follow unpack")

        // Choice rows may sit below the fold after unpack feedback.
        var noCode = app.buttons["firstPocketCodedNo"]
        if !noCode.waitForExistence(timeout: 2) {
            noCode = app.descendants(matching: .any)["firstPocketCodedNo"]
        }
        if !noCode.waitForExistence(timeout: 2) {
            app.swipeUp()
            // Fallback to Chinese title if identifier is collapsed into the parent group.
            let byTitle = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "还没写过")).firstMatch
            if byTitle.waitForExistence(timeout: 4) {
                byTitle.tap()
            } else {
                XCTFail("「还没写过」choice should be reachable after unpack")
                return
            }
        } else {
            if !noCode.isHittable { app.swipeUp() }
            noCode.tap()
        }

        let progress = app.descendants(matching: .any)["dailyProgressCard"]
        XCTAssertTrue(progress.waitForExistence(timeout: 15))
    }
}
