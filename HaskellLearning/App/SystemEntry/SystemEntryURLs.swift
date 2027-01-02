import Foundation

/// Deep-link contracts for Phase 4.3 system entry (Shortcuts / Spotlight / widgets / controls).
enum SystemEntryURLs {
    static let scheme = "haskelllearning"

    /// Opens today's lazy-sharing pocket practice without naming a chapter.
    static var todayPocket: URL {
        URL(string: "\(scheme)://pocket")!
    }

    /// Opens Hackage search. Empty `query` focuses the search field only.
    static func hackageSearch(query: String = "") -> URL {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return URL(string: "\(scheme)://hackage")!
        }
        let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? trimmed
        return URL(string: "\(scheme)://hackage?q=\(encoded)")!
    }
}
