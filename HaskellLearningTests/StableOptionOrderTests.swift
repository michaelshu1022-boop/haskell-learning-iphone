import XCTest
@testable import HaskellLearning

final class StableOptionOrderTests: XCTestCase {
    private var quizzes: [QuizQuestion] { CurriculumFixture.chapters.flatMap(\.quizzes) }

    func testEveryOrderIsAPermutation() {
        for count in 0...6 {
            for seed in 0..<50 {
                let order = StableOptionOrder.indices(count: count, key: "q\(seed)")
                XCTAssertEqual(order.sorted(), Array(0..<count))
            }
        }
    }

    func testOrderIsPinnedAcrossLaunches() {
        XCTAssertEqual(StableHash.fnv1a64("ch01-q1"), 0x3300_0B37_6755_B16A)
        XCTAssertEqual(StableOptionOrder.indices(count: 4, key: "ch01-q1"), [0, 3, 2, 1])
    }

    func testAlwaysPickingOnePositionDoesNotPayOff() {
        let fourWay = quizzes.filter { $0.options.count == 4 }
        XCTAssertGreaterThan(fourWay.count, 100)
        for position in 0..<4 {
            let hits = fourWay.filter { $0.displayOptions[position].originalIndex == $0.correctIndex }.count
            let share = Double(hits) / Double(fourWay.count)
            XCTAssertTrue((0.15...0.35).contains(share), "position \(position) wins \(share)")
        }
    }

    func testLabelsFollowTheScreenAndTextFollowsTheOriginalIndex() {
        for quiz in quizzes {
            let shown = quiz.displayOptions
            XCTAssertEqual(shown.map(\.label), Array(["A", "B", "C", "D", "E", "F"].prefix(shown.count)))
            for option in shown {
                XCTAssertEqual(option.text, quiz.options[option.originalIndex])
            }
        }
    }

    func testFirstTypedHoleCandidateIsNotAlwaysValid() {
        let holes = CurriculumFixture.typeclassGraph.typedHoles
        let firstValid = holes.filter { $0.displayCandidates.first?.isValid == true }.count
        XCTAssertLessThan(Double(firstValid) / Double(holes.count), 0.6)
        for hole in holes {
            XCTAssertEqual(Set(hole.displayCandidates.map(\.id)), Set(hole.candidates.map(\.id)))
        }
    }
}
