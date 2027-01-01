import Foundation

@MainActor
public enum FirstPocketExperienceActions {
    /// Marks the beat done and optionally skips known intros. Never clears existing progress.
    public static func apply(_ choice: FirstPocketExperienceChoice, to store: AppStateStore) {
        store.markFirstPocketExperienceCompleted(choice: choice)

        guard choice == .codedSkipKnown else { return }

        for sectionId in FirstPocketExperienceGate.skippableIntroSectionIds {
            store.markSectionCompleted(
                chapterId: FirstPocketExperienceGate.resumeChapterId,
                sectionId: sectionId
            )
        }
        store.recordLastReadSection(
            FirstPocketExperienceGate.resumeSectionId,
            for: FirstPocketExperienceGate.resumeChapterId
        )
        if store.activeChapterId != FirstPocketExperienceGate.resumeChapterId {
            store.activeChapterId = FirstPocketExperienceGate.resumeChapterId
        }
        store.course.advance(to: FirstPocketExperienceGate.resumeChapterId)
    }
}
