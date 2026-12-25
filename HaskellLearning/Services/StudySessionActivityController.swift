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
///   Starting a Daily session immediately dismisses any running or lingering `.ended` Review activity;
///   starting a Review session immediately dismisses any running or lingering `.ended` Daily activity first.
/// - Brief celebration hold: on session completion, updates the live activity to its Sage-green completed
///   state on the Dynamic Island for a short window before transitioning to `.end(..., dismissalPolicy: .after(...))`
///   so the Lock Screen summary card remains visible while preventing abrupt Dynamic Island disappearance.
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
    private static let dailyCompletionHoldSeconds: UInt64 = 12
    private static let reviewCompletionHoldSeconds: UInt64 = 10

    private var lastOperationTask: Task<Void, Never>?
    private var pendingCompletionEndTask: Task<Void, Never>?
    private var completionHoldToken: UInt64 = 0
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

        cancelPendingCompletionEnd()

        let safeChapterTitle = Self.sanitizeSingleLine(chapterTitle, fallback: "今日日课")
        let safeStepShortTitle = Self.sanitizeSingleLine(stepShortTitle, fallback: "精读")
        let safeStepIdentifier = Self.sanitizeIdentifier(stepIdentifier, fallback: "reading")
        let safeHeadline = Self.sanitizeSingleLine(headline, fallback: safeChapterTitle)
        let safeTotal = max(1, totalCount)
        let safeCompleted = min(max(0, completedCount), safeTotal)
        let safeStreak = max(0, streakDays)

        // Never present an uncompleted label (e.g. "λ 练习 3/3") once today's 3/3 goal is reached.
        let isAllDone = safeCompleted >= safeTotal
        let resolvedStepShortTitle = isAllDone ? "稳了" : safeStepShortTitle
        let resolvedStepIdentifier = isAllDone ? "result" : safeStepIdentifier
        let resolvedHeadline = isAllDone ? "今日三步全拿下！" : safeHeadline
        let deepLink = "haskelllearning://daily?source=liveactivity&step=\(resolvedStepIdentifier)"

        enqueue { [weak self] in
            guard let self else { return }
            self.cancelPendingCompletionEnd()

            let now = Date()
            let midnight = Self.nextLocalMidnight(after: now)

            await self.endExpiredActivities(now: now)

            let state = StudySessionAttributes.ContentState(
                sessionKind: .daily,
                stepShortTitle: resolvedStepShortTitle,
                stepIdentifier: resolvedStepIdentifier,
                completedCount: safeCompleted,
                totalCount: safeTotal,
                remainingReviewCount: 0,
                headline: resolvedHeadline,
                streakDays: safeStreak,
                isCompleted: isAllDone,
                deepLinkURLString: deepLink,
                updatedAt: now
            )
            let content = ActivityContent(state: state, staleDate: midnight)

            // Strict mutual exclusion across ALL non-dismissed activities (including lingering `.ended` banners).
            let activeAndEnded = Self.nonDismissedActivities()
            var matchingDaily: [Activity<StudySessionAttributes>] = []

            for activity in activeAndEnded {
                let isRunningSameDailyChapter =
                    Self.isRunning(activity) &&
                    activity.attributes.sessionKind == .daily &&
                    activity.attributes.chapterId == chapterId &&
                    activity.attributes.chapterTitle == safeChapterTitle &&
                    Calendar.current.isDate(activity.attributes.startedAt, inSameDayAs: now)

                if isRunningSameDailyChapter {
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
                _ = self.requestActivity(attributes: attributes, content: content)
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

        cancelPendingCompletionEnd()

        let safeChapterTitle = Self.sanitizeSingleLine(chapterTitle, fallback: "今日日课")
        let safeTotal = max(1, totalCount)
        let safeCompleted = safeTotal
        let safeStreak = max(0, streakDays)
        let deepLink = "haskelllearning://daily?source=liveactivity&step=result"

        enqueue { [weak self] in
            guard let self else { return }
            self.cancelPendingCompletionEnd()

            let now = Date()
            let midnight = Self.nextLocalMidnight(after: now)
            let dismissAt = min(now.addingTimeInterval(20 * 60), midnight)

            await self.endExpiredActivities(now: now)

            let state = StudySessionAttributes.ContentState(
                sessionKind: .daily,
                stepShortTitle: "稳了",
                stepIdentifier: "result",
                completedCount: safeCompleted,
                totalCount: safeTotal,
                remainingReviewCount: 0,
                headline: "今日三步全拿下！",
                streakDays: safeStreak,
                isCompleted: true,
                deepLinkURLString: deepLink,
                updatedAt: now
            )
            let content = ActivityContent(state: state, staleDate: dismissAt)

            let activeAndEnded = Self.nonDismissedActivities()
            var runningDaily: [Activity<StudySessionAttributes>] = []

            for activity in activeAndEnded {
                if Self.isRunning(activity) && activity.attributes.sessionKind == .daily {
                    runningDaily.append(activity)
                } else {
                    await activity.end(nil, dismissalPolicy: .immediate)
                }
            }

            let targetActivity: Activity<StudySessionAttributes>?
            if let primary = runningDaily.first {
                for duplicate in runningDaily.dropFirst() {
                    await duplicate.end(nil, dismissalPolicy: .immediate)
                }
                // First update in place so the Sage-green 3/3 celebration stays visible on the Dynamic Island.
                await primary.update(content)
                targetActivity = primary
            } else {
                // Gracefully display the brief completed state even if no activity was active beforehand.
                let attributes = StudySessionAttributes(
                    sessionKind: .daily,
                    chapterId: chapterId,
                    chapterTitle: safeChapterTitle,
                    startedAt: now
                )
                targetActivity = self.requestActivity(attributes: attributes, content: content)
            }

            if let completedActivity = targetActivity {
                self.scheduleDelayedEnd(
                    for: completedActivity,
                    content: content,
                    holdSeconds: Self.dailyCompletionHoldSeconds,
                    dismissAt: dismissAt
                )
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

        cancelPendingCompletionEnd()

        let safeChapterTitle = Self.sanitizeSingleLine(chapterTitle, fallback: "概念复习")
        let safeCardTitle = Self.sanitizeSingleLine(currentCardTitle, fallback: "概念复习")
        let safeTotal = max(1, totalCount)
        let safeReviewed = min(max(0, reviewedCount), safeTotal)
        let safeRemaining = max(0, remainingCount)
        let safeStreak = max(0, streakDays)
        let isAllDone = safeRemaining == 0
        let deepLink = "haskelllearning://review?source=liveactivity"

        enqueue { [weak self] in
            guard let self else { return }
            self.cancelPendingCompletionEnd()

            let now = Date()
            let midnight = Self.nextLocalMidnight(after: now)

            await self.endExpiredActivities(now: now)

            // Strict mutual exclusion: dismiss ALL non-dismissed Daily activities (including lingering `.ended`
            // Lock Screen banners from `.after(dismissAt)`) and any stale Review activities BEFORE requesting Review.
            let activeAndEnded = Self.nonDismissedActivities()
            var runningReview: [Activity<StudySessionAttributes>] = []

            for activity in activeAndEnded {
                let isRunningSameDayReview =
                    Self.isRunning(activity) &&
                    activity.attributes.sessionKind == .review &&
                    Calendar.current.isDate(activity.attributes.startedAt, inSameDayAs: now)

                if isRunningSameDayReview {
                    runningReview.append(activity)
                } else {
                    await activity.end(nil, dismissalPolicy: .immediate)
                }
            }

            let state = StudySessionAttributes.ContentState(
                sessionKind: .review,
                stepShortTitle: isAllDone ? "稳了" : "复习",
                stepIdentifier: "review",
                completedCount: isAllDone ? safeTotal : safeReviewed,
                totalCount: safeTotal,
                remainingReviewCount: safeRemaining,
                headline: isAllDone ? "本轮复习清仓啦！" : safeCardTitle,
                streakDays: safeStreak,
                isCompleted: isAllDone,
                deepLinkURLString: deepLink,
                updatedAt: now
            )
            let content = ActivityContent(state: state, staleDate: midnight)

            if let primary = runningReview.first {
                for duplicate in runningReview.dropFirst() {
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
                _ = self.requestActivity(attributes: attributes, content: content)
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

        cancelPendingCompletionEnd()

        let safeChapterTitle = Self.sanitizeSingleLine(chapterTitle, fallback: "概念复习")
        let safeTotal = max(1, totalCount)
        let safeReviewed = min(max(0, reviewedCount), safeTotal)
        let safeStreak = max(0, streakDays)
        let deepLink = "haskelllearning://review?source=liveactivity"

        enqueue { [weak self] in
            guard let self else { return }
            self.cancelPendingCompletionEnd()

            let now = Date()
            let midnight = Self.nextLocalMidnight(after: now)
            let dismissAt = min(now.addingTimeInterval(10 * 60), midnight)

            await self.endExpiredActivities(now: now)

            let state = StudySessionAttributes.ContentState(
                sessionKind: .review,
                stepShortTitle: "稳了",
                stepIdentifier: "review",
                completedCount: safeReviewed,
                totalCount: safeTotal,
                remainingReviewCount: 0,
                headline: "本轮复习清仓啦！",
                streakDays: safeStreak,
                isCompleted: true,
                deepLinkURLString: deepLink,
                updatedAt: now
            )
            let content = ActivityContent(state: state, staleDate: dismissAt)

            let activeAndEnded = Self.nonDismissedActivities()
            var runningReview: [Activity<StudySessionAttributes>] = []

            for activity in activeAndEnded {
                if Self.isRunning(activity) && activity.attributes.sessionKind == .review {
                    runningReview.append(activity)
                } else {
                    await activity.end(nil, dismissalPolicy: .immediate)
                }
            }

            let targetActivity: Activity<StudySessionAttributes>?
            if let primary = runningReview.first {
                for duplicate in runningReview.dropFirst() {
                    await duplicate.end(nil, dismissalPolicy: .immediate)
                }
                // First update in place so the completed Review state remains visible on Dynamic Island briefly.
                await primary.update(content)
                targetActivity = primary
            } else {
                let attributes = StudySessionAttributes(
                    sessionKind: .review,
                    chapterId: chapterId,
                    chapterTitle: safeChapterTitle,
                    startedAt: now
                )
                targetActivity = self.requestActivity(attributes: attributes, content: content)
            }

            if let completedActivity = targetActivity {
                self.scheduleDelayedEnd(
                    for: completedActivity,
                    content: content,
                    holdSeconds: Self.reviewCompletionHoldSeconds,
                    dismissAt: dismissAt
                )
            }
        }
        #endif
    }

    // MARK: - Cleanup & Termination

    public func endAllActivities(immediate: Bool = true) {
        #if canImport(ActivityKit)
        cancelPendingCompletionEnd()
        enqueue { [weak self] in
            self?.cancelPendingCompletionEnd()
            let policy: ActivityUIDismissalPolicy = immediate ? .immediate : .default
            for activity in Self.nonDismissedActivities() {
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

            // Enforce mutual exclusion invariant: if a running activity exists, dismiss all other
            // non-dismissed activities (including lingering `.ended` cards); otherwise keep at most 1 recent `.ended` card.
            let nonDismissed = Self.nonDismissedActivities()
            let running = nonDismissed
                .filter { Self.isRunning($0) }
                .sorted { $0.attributes.startedAt > $1.attributes.startedAt }

            if let primary = running.first {
                for extra in nonDismissed where extra.id != primary.id {
                    await extra.end(nil, dismissalPolicy: .immediate)
                }
            } else {
                let ended = nonDismissed.sorted { $0.attributes.startedAt > $1.attributes.startedAt }
                for extra in ended.dropFirst() {
                    await extra.end(nil, dismissalPolicy: .immediate)
                }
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

    private func cancelPendingCompletionEnd() {
        completionHoldToken &+= 1
        pendingCompletionEndTask?.cancel()
        pendingCompletionEndTask = nil
    }

    private func scheduleDelayedEnd(
        for activity: Activity<StudySessionAttributes>,
        content: ActivityContent<StudySessionAttributes.ContentState>,
        holdSeconds: UInt64,
        dismissAt: Date
    ) {
        cancelPendingCompletionEnd()
        let expectedToken = completionHoldToken
        let activityId = activity.id

        pendingCompletionEndTask = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(nanoseconds: holdSeconds * 1_000_000_000)
            } catch {
                return
            }
            guard !Task.isCancelled, let self, self.completionHoldToken == expectedToken else {
                return
            }
            self.enqueue { [weak self] in
                guard let self, self.completionHoldToken == expectedToken else {
                    return
                }
                guard let live = Activity<StudySessionAttributes>.activities.first(where: { $0.id == activityId }),
                      Self.isRunning(live) else {
                    return
                }
                await live.end(content, dismissalPolicy: .after(dismissAt))
            }
        }
    }

    /// SDK-future-proof check for whether an activity is currently live (`.active`, `.stale`, `.pending`, etc.)
    /// without enumerating newer SDK-only cases that cause exhaustiveness warnings on iOS 17 deployment targets.
    private static func isRunning(_ activity: Activity<StudySessionAttributes>) -> Bool {
        let state = activity.activityState
        return state != .ended && state != .dismissed
    }

    private static func runningActivities() -> [Activity<StudySessionAttributes>] {
        Activity<StudySessionAttributes>.activities.filter(isRunning)
    }

    /// Returns all activities not yet dismissed (including `.ended` banners lingering on Lock Screen).
    private static func nonDismissedActivities() -> [Activity<StudySessionAttributes>] {
        Activity<StudySessionAttributes>.activities.filter { activity in
            activity.activityState != .dismissed
        }
    }

    private func endExpiredActivities(now: Date) async {
        let calendar = Calendar.current
        for activity in Self.nonDismissedActivities() {
            let isSameDay = calendar.isDate(activity.attributes.startedAt, inSameDayAs: now)
            if !isSameDay {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    @discardableResult
    private func requestActivity(
        attributes: StudySessionAttributes,
        content: ActivityContent<StudySessionAttributes.ContentState>
    ) -> Activity<StudySessionAttributes>? {
        do {
            return try Activity<StudySessionAttributes>.request(
                attributes: attributes,
                content: content,
                pushType: nil
            )
        } catch {
            logger.error("Failed to start StudySession Live Activity: \(error.localizedDescription, privacy: .public)")
            return nil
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
