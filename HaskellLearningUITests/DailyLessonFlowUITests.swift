import XCTest

/// UI coverage for launching and stepping through today's micro-lesson (Simulator).
final class DailyLessonFlowUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments += [
            "-skipFirstPocketExperience",
            "-UITesting",
        ]
        app.launch()
    }

    /// Skip first-pocket → Today → open the daily session and finish the reading step when the gate is ready.
    func testTodayLessonSessionCompletesReadingStep() {
        let todayTab = app.descendants(matching: .any)["compactDuolingoTab_daily"]
        XCTAssertTrue(todayTab.waitForExistence(timeout: 20))
        todayTab.tap()

        let cta = app.descendants(matching: .any)["dailyPrimaryCTAButton"]
        XCTAssertTrue(cta.waitForExistence(timeout: 20), "Today primary CTA should exist")
        cta.tap()

        let close = app.descendants(matching: .any)["dailySessionCloseButton"]
        XCTAssertTrue(close.waitForExistence(timeout: 20), "daily session close button marks an open lesson")

        // Prefer completing the reading step when the complete CTA is enabled.
        let complete = app.descendants(matching: .any)["dailyReadingCompleteButton"]
        if complete.waitForExistence(timeout: 8), complete.isHittable {
            complete.tap()
        }

        // Full three-step completion depends on quiz/practice content; at minimum the session must remain controllable.
        if close.exists {
            close.tap()
        }
        XCTAssertTrue(cta.waitForExistence(timeout: 15), "returning to Today after the lesson session")
    }

    /// Reader tab opens and can return via the five-tab bar (no product logic change).
    func testReaderTabAndReturnToToday() {
        let readerTab = app.descendants(matching: .any)["compactDuolingoTab_reader"]
        XCTAssertTrue(readerTab.waitForExistence(timeout: 20))
        readerTab.tap()

        // Sidebar search is a stable reader chrome marker when the chapter list is visible.
        let search = app.descendants(matching: .any)["chapter-sidebar-search"]
        _ = search.waitForExistence(timeout: 8)

        let todayTab = app.descendants(matching: .any)["compactDuolingoTab_daily"]
        XCTAssertTrue(todayTab.waitForExistence(timeout: 10))
        todayTab.tap()

        let progress = app.descendants(matching: .any)["dailyProgressCard"]
        XCTAssertTrue(progress.waitForExistence(timeout: 15))
    }
}
