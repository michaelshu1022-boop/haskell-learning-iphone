import XCTest

/// UI coverage for today's micro-lesson and compact Reader tab (Simulator).
final class DailyLessonFlowUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        try launchAppForDailyFlow()
    }

    /// Today → reading quiz unlock → practice → reference → result. Every step must appear.
    func testTodayLessonCompletesReadingPracticeReferenceAndResult() {
        openTodayHome()

        let cta = element("dailyPrimaryCTAButton")
        XCTAssertTrue(cta.waitForExistence(timeout: 20), "Today primary CTA must exist")
        cta.tap()

        XCTAssertTrue(
            element("dailySessionCloseButton").waitForExistence(timeout: 20),
            "daily session must open"
        )

        unlockReadingMasteryGateAndComplete()
        completeForcedReductionPractice()
        completeReferenceStep()

        let resultHome = element("dailyResultReturnHomeButton")
        XCTAssertTrue(
            resultHome.waitForExistence(timeout: 20),
            "daily result screen must appear after reference"
        )
        resultHome.tap()

        XCTAssertTrue(
            element("dailyProgressCard").waitForExistence(timeout: 15),
            "returning home from result must show Today progress"
        )
    }

    /// Reader tab must expose stable Reader chrome, then return to Today.
    func testReaderTabShowsStableChromeAndReturnsToToday() {
        let readerTab = element("compactDuolingoTab_reader")
        XCTAssertTrue(readerTab.waitForExistence(timeout: 20))
        readerTab.tap()

        // Compact Reader chrome: directory control is always on-screen; search lives in the sidebar sheet.
        let directory = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@", "打开章节目录"))
            .firstMatch
        XCTAssertTrue(
            directory.waitForExistence(timeout: 15),
            "Reader tab must show the chapter-directory control"
        )
        directory.tap()

        let search = element("chapter-sidebar-search")
        XCTAssertTrue(
            search.waitForExistence(timeout: 12),
            "opening the Reader directory must reveal chapter-sidebar-search"
        )

        // Compact directory sheet dismisses via toolbar "完成".
        let done = app.buttons["完成"]
        XCTAssertTrue(done.waitForExistence(timeout: 8), "directory sheet must offer 完成")
        done.tap()

        let todayTab = element("compactDuolingoTab_daily")
        XCTAssertTrue(todayTab.waitForExistence(timeout: 10))
        todayTab.tap()

        XCTAssertTrue(
            element("dailyProgressCard").waitForExistence(timeout: 15),
            "Today progress card must return after leaving Reader"
        )
    }

    // MARK: - Helpers

    private func launchAppForDailyFlow() throws {
        var launched = false
        var lastMessage = "launch did not reach foreground"
        for attempt in 1...3 {
            app = XCUIApplication()
            app.launchArguments = [
                "-uiTestResetProgress",
                "-skipFirstPocketExperience",
                // Keep Step 2 on a known reduction path so the test can finish practice without guessing drills.
                "-forceDailyPracticeVariant",
                "discount-substitution",
                "-UITesting",
            ]
            app.terminate()
            app.launch()
            if app.wait(for: .runningForeground, timeout: 20) {
                launched = true
                break
            }
            lastMessage = "launch attempt \(attempt) did not reach foreground"
            RunLoop.current.run(until: Date().addingTimeInterval(2))
        }
        XCTAssertTrue(launched, lastMessage)
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier]
    }

    private func openTodayHome() {
        let todayTab = element("compactDuolingoTab_daily")
        XCTAssertTrue(todayTab.waitForExistence(timeout: 20), "Today tab must exist")
        todayTab.tap()
        XCTAssertTrue(
            element("dailyProgressCard").waitForExistence(timeout: 15),
            "Today home must show dailyProgressCard"
        )
    }

    /// Locked gate → answer takeaway quiz by originalIndex → `dailyReadingCompleteButton`.
    private func unlockReadingMasteryGateAndComplete() {
        let complete = element("dailyReadingCompleteButton")
        let locked = element("dailyReadingLockedGateButton")

        if !complete.waitForExistence(timeout: 3) {
            XCTAssertTrue(
                locked.waitForExistence(timeout: 12),
                "reading step must show either complete or locked gate"
            )
            locked.tap()

            var unlocked = false
            for index in 0..<8 {
                let option = element("dailyReadingQuizOption-\(index)")
                if !option.waitForExistence(timeout: 1.5) {
                    // Quiz may sit below the fold after the gate nudge scroll.
                    app.swipeUp()
                    guard option.waitForExistence(timeout: 1.5) else { continue }
                }
                if !option.isHittable {
                    option.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
                } else {
                    option.tap()
                }
                if complete.waitForExistence(timeout: 2.5) {
                    unlocked = true
                    break
                }
            }
            XCTAssertTrue(unlocked, "answering the reading quiz must unlock dailyReadingCompleteButton")
        }

        XCTAssertTrue(complete.waitForExistence(timeout: 8), "dailyReadingCompleteButton must be present")
        if !complete.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(complete.isHittable, "dailyReadingCompleteButton must be tappable")
        complete.tap()
    }

    /// `discount-substitution` has 3 steps: advance twice, then finish into reference.
    private func completeForcedReductionPractice() {
        let reductionCTA = element("dailyPracticeReductionCTA")
        XCTAssertTrue(
            reductionCTA.waitForExistence(timeout: 20),
            "practice step must show dailyPracticeReductionCTA for forced discount-substitution"
        )

        let referenceComplete = element("dailyReferenceCompleteButton")
        for _ in 0..<6 {
            if referenceComplete.waitForExistence(timeout: 0.8) {
                break
            }
            XCTAssertTrue(reductionCTA.exists, "reduction CTA must remain until practice finishes")
            if reductionCTA.isHittable {
                reductionCTA.tap()
            } else {
                reductionCTA.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.45))
        }
        XCTAssertTrue(
            referenceComplete.waitForExistence(timeout: 12),
            "finishing practice must reveal dailyReferenceCompleteButton"
        )
    }

    private func completeReferenceStep() {
        let referenceComplete = element("dailyReferenceCompleteButton")
        XCTAssertTrue(
            referenceComplete.waitForExistence(timeout: 12),
            "reference step must show dailyReferenceCompleteButton"
        )
        if !referenceComplete.isHittable {
            referenceComplete.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        } else {
            referenceComplete.tap()
        }
    }
}
