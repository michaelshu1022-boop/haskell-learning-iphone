import Foundation

/// Process-independent string hashing. `String.hashValue` is reseeded on every launch, so anything
/// that must look the same tomorrow has to go through this instead.
public enum StableHash {
    public static func fnv1a64(_ string: String) -> UInt64 {
        var hash: UInt64 = 14695981039346656037
        for byte in string.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1099511628211
        }
        return hash
    }
}

/// Per-question display order for answer options.
///
/// The order depends only on the question id, so a question looks identical every time it is opened.
/// Everything persisted or compared (`correctIndex`, `AppStateStore.quizAnswers`, candidate ids) keeps
/// using the order in the JSON; only the rows on screen move.
public enum StableOptionOrder {
    /// Original indices in the order they should appear on screen.
    public static func indices(count: Int, key: String) -> [Int] {
        guard count > 1 else { return Array(0..<max(count, 0)) }
        var order = Array(0..<count)
        var state = StableHash.fnv1a64(key)
        for upper in stride(from: count - 1, to: 0, by: -1) {
            let pick = Int(nextRandom(&state) % UInt64(upper + 1))
            order.swapAt(upper, pick)
        }
        return order
    }

    public static func label(forDisplayPosition position: Int) -> String {
        let letters = ["A", "B", "C", "D", "E", "F"]
        return position < letters.count ? letters[position] : "\(position + 1)"
    }

    /// SplitMix64. FNV-1a alone barely changes its high bits between ids such as `ch01-q1` and `ch01-q2`.
    private static func nextRandom(_ state: inout UInt64) -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

public struct DisplayedQuizOption: Identifiable, Equatable, Sendable {
    /// Index into `QuizQuestion.options`; the value to persist and compare with `correctIndex`.
    public let originalIndex: Int
    /// Letter for the on-screen position, not for `originalIndex`.
    public let label: String
    public let text: String

    public var id: Int { originalIndex }
}

public extension QuizQuestion {
    var displayOptions: [DisplayedQuizOption] {
        StableOptionOrder.indices(count: options.count, key: id).enumerated().map { position, index in
            DisplayedQuizOption(
                originalIndex: index,
                label: StableOptionOrder.label(forDisplayPosition: position),
                text: options[index]
            )
        }
    }
}

public extension TypedHoleChallenge {
    var displayCandidates: [TypedHoleCandidate] {
        StableOptionOrder.indices(count: candidates.count, key: id).map { candidates[$0] }
    }
}
