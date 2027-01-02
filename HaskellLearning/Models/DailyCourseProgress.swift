import Foundation
import Observation

/// Where the learner is in the daily course.
///
/// Kept apart from `AppStateStore.activeChapterId`, which only tracks the chapter open in the reader.
/// Browsing, review, widgets and deep links may move the reader; only the home chapter menu and
/// starting a lesson from home move the course.
@MainActor
@Observable
public final class DailyCourseProgress {
    enum StorageKey {
        static let chapterId = "haskell.dailyChapterId"
        static let pinnedDateKey = "haskell.dailyChapterPinnedDateKey"
        static let practiceRecords = "haskell.dailyPracticeRecords"
        static let legacyActiveChapterId = "haskell.activeChapterId"
        static let legacyCompletedTasksByDate = "haskell.dailyCompletedTasksByDate"
    }

    @ObservationIgnored private let defaults: UserDefaults

    public private(set) var chapterId: Int

    /// Day on which the learner picked `chapterId` by hand. On that day the chapter is used even when it
    /// is already finished, so picking a finished chapter to redo it works.
    public private(set) var pinnedDateKey: String?

    /// Exercises the learner has finished, oldest first, one entry per exercise.
    public private(set) var practiceRecords: [PracticeRecord] = []

    public init(defaults: UserDefaults) {
        self.defaults = defaults
        let saved = defaults.integer(forKey: StorageKey.chapterId)
        if saved >= 1 {
            chapterId = saved
        } else {
            chapterId = Self.migratedChapterId(from: defaults)
            defaults.set(chapterId, forKey: StorageKey.chapterId)
        }
        pinnedDateKey = defaults.string(forKey: StorageKey.pinnedDateKey)
        if let data = defaults.data(forKey: StorageKey.practiceRecords),
           let records = try? JSONDecoder().decode([PracticeRecord].self, from: data) {
            practiceRecords = records
        }
    }

    /// The learner chose this chapter as the one to study.
    public func selectChapter(_ id: Int, dateKey: String) {
        setChapter(id)
        pinnedDateKey = dateKey
        defaults.set(dateKey, forKey: StorageKey.pinnedDateKey)
    }

    /// The course moved on to the chapter of a lesson started from home.
    public func advance(to id: Int) {
        guard id != chapterId else { return }
        setChapter(id)
        pinnedDateKey = nil
        defaults.removeObject(forKey: StorageKey.pinnedDateKey)
    }

    // MARK: Practice history

    public func recordPractice(_ kind: DailyPracticeKind, id: String, chapterId: Int, dateKey: String) {
        practiceRecords.removeAll { $0.kind == kind && $0.id == id }
        practiceRecords.append(PracticeRecord(kind: kind, id: id, chapterId: chapterId, dateKey: dateKey))
        if let data = try? JSONEncoder().encode(practiceRecords) {
            defaults.set(data, forKey: StorageKey.practiceRecords)
            ProgressCloudSyncEngine.bumpLocalStamp(defaults: defaults, localKey: StorageKey.practiceRecords)
        }
    }

    public func lastPracticeDateKey(_ kind: DailyPracticeKind, id: String) -> String? {
        practiceRecords.last { $0.kind == kind && $0.id == id }?.dateKey
    }

    public func practicesDone(on dateKey: String, chapterId: Int) -> [PracticeRecord] {
        practiceRecords.filter { $0.dateKey == dateKey && $0.chapterId == chapterId }
    }

    /// Reloads practice history from UserDefaults without touching `chapterId` / pin.
    public func reloadPracticeRecordsFromDefaults() {
        guard let data = defaults.data(forKey: StorageKey.practiceRecords),
              let records = try? JSONDecoder().decode([PracticeRecord].self, from: data) else {
            return
        }
        practiceRecords = records
    }

    private func setChapter(_ id: Int) {
        let clamped = max(id, 1)
        guard chapterId != clamped else { return }
        chapterId = clamped
        defaults.set(clamped, forKey: StorageKey.chapterId)
    }

    /// Before this type existed the course followed `activeChapterId`, which browsing overwrote. The most
    /// recent daily reading is the better witness of where the learner really was.
    private static func migratedChapterId(from defaults: UserDefaults) -> Int {
        if let data = defaults.data(forKey: StorageKey.legacyCompletedTasksByDate),
           let tasksByDate = try? JSONDecoder().decode([String: [String]].self, from: data) {
            for dateKey in tasksByDate.keys.sorted(by: >) {
                if let chapterId = tasksByDate[dateKey]?.reversed().lazy.compactMap(DailyTaskId.readingChapterId).first {
                    return chapterId
                }
            }
        }
        return max(defaults.integer(forKey: StorageKey.legacyActiveChapterId), 1)
    }
}

public enum DailyPracticeKind: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case reduction
    case typedHole
    case predictOutput
    case orderSteps

    public var id: String { rawValue }
}

public struct PracticeRecord: Codable, Equatable, Sendable {
    public let kind: DailyPracticeKind
    public let id: String
    public let chapterId: Int
    public let dateKey: String
}

/// Parses the daily task ids written by `DailyLessonPlan`.
public enum DailyTaskId {
    public static func readingChapterId(_ taskId: String) -> Int? {
        leadingInt(in: taskId, after: "daily-read-") ?? leadingInt(in: taskId, after: "daily::reading::ch")
    }

    /// Chapter for any daily task, so `ch1` never matches a task that belongs to `ch12`.
    public static func chapterId(_ taskId: String) -> Int? {
        readingChapterId(taskId)
            ?? leadingInt(in: taskId, after: "daily::practice::ch")
            ?? leadingInt(in: taskId, after: "daily::reference::ch")
    }

    private static func leadingInt(in taskId: String, after prefix: String) -> Int? {
        guard taskId.hasPrefix(prefix) else { return nil }
        return Int(taskId.dropFirst(prefix.count).prefix { $0.isNumber })
    }
}
