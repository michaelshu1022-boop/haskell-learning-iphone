import Foundation
import OSLog
#if canImport(ActivityKit)
import ActivityKit
#endif

// MARK: - Study Session Live Activity Controller

/// Coordinates iOS Live Activities & Dynamic Island for Daily Lessons and Review Sessions.
///
/// Guarantees:
/// - Strict mutual exclusion: at most 1 active `Activity<StudySessionAttributes>` at any time.
///   Starting a Daily session ends any Review activity; starting a Review session ends any Daily activity first.
/// - Local-midnight expiration: automatically cleans up activities started on a previous local calendar day.
/// - Safe no-op behavior when disabled by user preference, disallowed by system authorization, or on platforms
///   without ActivityKit. Never throws to callers.
@MainActor
public final class StudySessionActivityController {
    public static let shared = StudySessionActivityController()

    private let logger = Logger(
        subsystem: "com.michaelshu.haskelllearning.ipad",
        category: "StudySessionLiveActivity"
    )

    #if canImport(ActivityKit)
    private var lastOperationTask: Task<Void, Never>?
    #endif

    private init() {}

    // MARK: - Daily Session Lifecycle

    public func startOrUpdateDailySession(
        chapterId: Int,
        chapterTitle: String,
        stepShortTitle: String,
        stepIdentifier: String,
        completedCount: Int,
        totalCount: Int,
        headline: String,
        streakDays: Int,
        enabled: Bool
    ) {
        #if canImport(ActivityKit)
        guard enabled, ActivityAuthorizationInfo().areActivitiesEnabled else {
            return
        }

        let safeChapterTitle = Self.sanitizeSingleLine(chapterTitle, fallback: "今日日课")
        let safeStepShortTitle = Self.sanitizeSingleLine(stepShortTitle, fallback: "精读")
        let safeStepIdentifier = Self.sanitizeIdentifier(stepIdentifier, fallback: "reading")
        let safeHeadline = Self.sanitizeSingleLine(headline, fallback: safeChapterTitle)
        let safeTotal = max(1, totalCount)
        let safeCompleted = min(max(0, completedCount), safeTotal)
        let safeStreak = max(0, streakDays)
        let deepLink = "haskelllearning://daily?source=liveactivity&step=\(safeStepIdentifier)"

        enqueue { [weak self] in
            guard let self else { return }
            let now = Date()
            let midnight = Self.nextLocalMidnight(after: now)

            await self.endExpiredActivities(now: now)

            let state = StudySessionAttributes.ContentState(
                sessionKind: .daily,
                stepShortTitle: safeStepShortTitle,
                stepIdentifier: safeStepIdentifier,
                completedCount: safeCompleted,
                totalCount: safeTotal,
                remainingReviewCount: 0,
                headline: safeHeadline,
                streakDays: safeStreak,
                isCompleted: false,
                deepLinkURLString: deepLink,
                updatedAt: now
            )
            let content = ActivityContent(state: state, staleDate: midnight)

            let liveActivities = Self.runningActivities()
            var matchingDaily: [Activity<StudySessionAttributes>] = []

            for activity in liveActivities {
                let isSameDailyChapter =
                    activity.attributes.sessionKind == .daily &&
                    activity.attributes.chapterId == chapterId &&
                    activity.attributes.chapterTitle == safeChapterTitle &&
                    Calendar.current.isDate(activity.attributes.startedAt, inSameDayAs: now)

                if isSameDailyChapter {
                    matchingDaily.append(activity)
                } else {
                    await activity.end(nil, dismissalPolicy: .immediate)
                }
            }

            if let primary = matchingDaily.first {
                for duplicate in matchingDaily.dropFirst() {
                    await duplicate.end(nil, dismissalPolicy: .immediate)
                }
                await primary.update(content)
            } else {
                let attributes = StudySessionAttributes(
                    sessionKind: .daily,
                    chapterId: chapterId,
                    chapterTitle: safeChapterTitle,
                    startedAt: now
                )
                self.requestActivity(attributes: attributes, content: content)
            }
        }
        #endif
    }

    public func finishDailySession(
        chapterId: Int,
        chapterTitle: String,
        completedCount: Int,
        totalCount: Int,
        streakDays: Int,
        enabled: Bool
    ) {
        #if canImport(ActivityKit)
        guard enabled, ActivityAuthorizationInfo().areActivitiesEnabled else {
            return
        }

        let safeTotal = max(1, totalCount)
        let safeCompleted = min(max(0, completedCount), safeTotal)
        let safeStreak = max(0, streakDays)
        let deepLink = "haskelllearning://daily?source=liveactivity&step=result"

        enqueue { [weak self] in
            guard let self else { return }
            let now = Date()
            let midnight = Self.nextLocalMidnight(after: now)
            let dismissAt = min(now.addingTimeInterval(20 * 60), midnight)

            await self.endExpiredActivities(now: now)

            let state = StudySessionAttributes.ContentState(
                sessionKind: .daily,
                stepShortTitle: "已完成",
                stepIdentifier: "result",
                completedCount: safeCompleted,
                totalCount: safeTotal,
                remainingReviewCount: 0,
                headline: "今日日课已达成",
                streakDays: safeStreak,
                isCompleted: true,
                deepLinkURLString: deepLink,
                updatedAt: now
            )
            let content = ActivityContent(state: state, staleDate: dismissAt)

            let liveActivities = Self.runningActivities()
            var dailyActivities: [Activity<StudySessionAttributes>] = []

            for activity in liveActivities {
                if activity.attributes.sessionKind == .daily {
                    dailyActivities.append(activity)
                } else {
                    await activity.end(nil, dismissalPolicy: .immediate)
                }
            }

            if let primary = dailyActivities.first {
                for duplicate in dailyActivities.dropFirst() {
                    await duplicate.end(nil, dismissalPolicy: .immediate)
                }
                await primary.end(content, dismissalPolicy: .after(dismissAt))
            }
        }
        #endif
    }

    // MARK: - Review Session Lifecycle

    public func startOrUpdateReviewSession(
        chapterId: Int,
        chapterTitle: String,
        remainingCount: Int,
        reviewedCount: Int,
        totalCount: Int,
        currentCardTitle: String,
        streakDays: Int,
        enabled: Bool
    ) {
        #if canImport(ActivityKit)
        guard enabled, ActivityAuthorizationInfo().areActivitiesEnabled else {
            return
        }

        let safeChapterTitle = Self.sanitizeSingleLine(chapterTitle, fallback: "概念复习")
        let safeCardTitle = Self.sanitizeSingleLine(currentCardTitle, fallback: "概念复习")
        let safeTotal = max(1, totalCount)
        let safeReviewed = min(max(0, reviewedCount), safeTotal)
        let safeRemaining = max(0, remainingCount)
        let safeStreak = max(0, streakDays)
        let deepLink = "haskelllearning://review?source=liveactivity"

        enqueue { [weak self] in
            guard let self else { return }
            let now = Date()
            let midnight = Self.nextLocalMidnight(after: now)

            await self.endExpiredActivities(now: now)

            // Strict mutual exclusion: end any Daily activity FIRST before starting/updating Review.
            let liveActivities = Self.runningActivities()
            var reviewActivities: [Activity<StudySessionAttributes>] = []

            for activity in liveActivities {
                if activity.attributes.sessionKind == .daily {
                    await activity.end(nil, dismissalPolicy: .immediate)
                } else if activity.attributes.sessionKind == .review &&
                            Calendar.current.isDate(activity.attributes.startedAt, inSameDayAs: now) {
                    reviewActivities.append(activity)
                } else {
                    await activity.end(nil, dismissalPolicy: .immediate)
                }
            }

            let state = StudySessionAttributes.ContentState(
                sessionKind: .review,
                stepShortTitle: safeRemaining == 0 ? "已完成" : "复习",
                stepIdentifier: "review",
                completedCount: safeReviewed,
                totalCount: safeTotal,
                remainingReviewCount: safeRemaining,
                headline: safeCardTitle,
                streakDays: safeStreak,
                isCompleted: safeRemaining == 0,
                deepLinkURLString: deepLink,
                updatedAt: now
            )
            let content = ActivityContent(state: state, staleDate: midnight)

            if let primary = reviewActivities.first {
                for duplicate in reviewActivities.dropFirst() {
                    await duplicate.end(nil, dismissalPolicy: .immediate)
                }
                await primary.update(content)
            } else {
                let attributes = StudySessionAttributes(
                    sessionKind: .review,
                    chapterId: chapterId,
                    chapterTitle: safeChapterTitle,
                    startedAt: now
                )
                self.requestActivity(attributes: attributes, content: content)
            }
        }
        #endif
    }

    public func finishReviewSession(
        chapterId: Int,
        chapterTitle: String,
        reviewedCount: Int,
        totalCount: Int,
        streakDays: Int,
        enabled: Bool
    ) {
        #if canImport(ActivityKit)
        guard enabled, ActivityAuthorizationInfo().areActivitiesEnabled else {
            return
        }

        let safeTotal = max(1, totalCount)
        let safeReviewed = min(max(0, reviewedCount), safeTotal)
        let safeStreak = max(0, streakDays)
        let deepLink = "haskelllearning://review?source=liveactivity"

        enqueue { [weak self] in
            guard let self else { return }
            let now = Date()
            let dismissAt = now.addingTimeInterval(10 * 60)

            await self.endExpiredActivities(now: now)

            let state = StudySessionAttributes.ContentState(
                sessionKind: .review,
                stepShortTitle: "已完成",
                stepIdentifier: "review",
                completedCount: safeReviewed,
                totalCount: safeTotal,
                remainingReviewCount: 0,
                headline: "本轮复习已完成",
                streakDays: safeStreak,
                isCompleted: true,
                deepLinkURLString: deepLink,
                updatedAt: now
            )
            let content = ActivityContent(state: state, staleDate: dismissAt)

            let liveActivities = Self.runningActivities()
            var reviewActivities: [Activity<StudySessionAttributes>] = []

            for activity in liveActivities {
                if activity.attributes.sessionKind == .review {
                    reviewActivities.append(activity)
                } else {
                    await activity.end(nil, dismissalPolicy: .immediate)
                }
            }

            if let primary = reviewActivities.first {
                for duplicate in reviewActivities.dropFirst() {
                    await duplicate.end(nil, dismissalPolicy: .immediate)
                }
                await primary.end(content, dismissalPolicy: .after(dismissAt))
            }
        }
        #endif
    }

    // MARK: - Cleanup & Termination

    public func endAllActivities(immediate: Bool = true) {
        #if canImport(ActivityKit)
        enqueue {
            let policy: ActivityUIDismissalPolicy = immediate ? .immediate : .default
            for activity in Activity<StudySessionAttributes>.activities {
                await activity.end(nil, dismissalPolicy: policy)
            }
        }
        #endif
    }

    public func cleanupStaleOrExpiredActivities() {
        #if canImport(ActivityKit)
        enqueue { [weak self] in
            guard let self else { return }
            let now = Date()
            await self.endExpiredActivities(now: now)

            // Enforce mutual exclusion invariant: at most 1 active activity remains.
            let remaining = Self.runningActivities()
                .sorted { $0.attributes.startedAt > $1.attributes.startedAt }
            for extra in remaining.dropFirst() {
                await extra.end(nil, dismissalPolicy: .immediate)
            }
        }
        #endif
    }

    // MARK: - Internal Helpers

    #if canImport(ActivityKit)
    private func enqueue(_ operation: @escaping @MainActor () async -> Void) {
        let previous = lastOperationTask
        lastOperationTask = Task { @MainActor in
            await previous?.value
            await operation()
        }
    }

    private static func runningActivities() -> [Activity<StudySessionAttributes>] {
        Activity<StudySessionAttributes>.activities.filter { activity in
            switch activity.activityState {
            case .active, .stale:
                return true
            case .ended, .dismissed:
                return false
            @unknown default:
                return true
            }
        }
    }

    private func endExpiredActivities(now: Date) async {
        let calendar = Calendar.current
        for activity in Activity<StudySessionAttributes>.activities {
            let isSameDay = calendar.isDate(activity.attributes.startedAt, inSameDayAs: now)
            if !isSameDay {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    private func requestActivity(
        attributes: StudySessionAttributes,
        content: ActivityContent<StudySessionAttributes.ContentState>
    ) {
        do {
            _ = try Activity<StudySessionAttributes>.request(
                attributes: attributes,
                content: content,
                pushType: nil
            )
        } catch {
            logger.error("Failed to start StudySession Live Activity: \(error.localizedDescription, privacy: .public)")
        }
    }

    private static func nextLocalMidnight(after date: Date) -> Date {
        let calendar = Calendar.current
        let startOfToday = calendar.startOfDay(for: date)
        return calendar.date(byAdding: .day, value: 1, to: startOfToday)
            ?? date.addingTimeInterval(24 * 60 * 60)
    }

    private static func sanitizeSingleLine(_ raw: String, fallback: String) -> String {
        let collapsed = raw
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "`", with: "")
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return collapsed.isEmpty ? fallback : collapsed
    }

    private static func sanitizeIdentifier(_ raw: String, fallback: String) -> String {
        let allowed = raw.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) || $0 == "_" || $0 == "-" }
        let cleaned = String(String.UnicodeScalarView(allowed)).lowercased()
        return cleaned.isEmpty ? fallback : cleaned
    }
    #endif
}
