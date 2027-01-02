import XCTest
@testable import HaskellLearning

final class QuizMissReasonTests: XCTestCase {
    private func quiz(notes: [String]) -> QuizQuestion {
        QuizQuestion(
            id: "q",
            question: "?",
            options: ["a", "b", "c"],
            correctIndex: 1,
            optionNotes: notes,
            hint: " hint ",
            explanation: ""
        )
    }

    func testEachWrongOptionGetsItsOwnReason() {
        let quiz = quiz(notes: ["why a", "", "why c"])
        XCTAssertEqual(quiz.missReason(for: 0), "why a")
        XCTAssertEqual(quiz.missReason(for: 2), "why c")
    }

    func testFallsBackToTheHint() {
        XCTAssertEqual(quiz(notes: []).missReason(for: 0), "hint")
        XCTAssertEqual(quiz(notes: ["why a", "", "why c"]).missReason(for: 9), "hint")
    }
}
