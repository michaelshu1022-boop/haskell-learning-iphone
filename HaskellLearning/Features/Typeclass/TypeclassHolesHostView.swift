import SwiftUI

/// Non-observable fallback cache box for `TypeclassHolesWorkspaceHost` so switching holes NEVER
/// triggers a second full-tree body evaluation via `@State` mutation.
@MainActor
private final class LastPreparedTypedHoleBox {
    var value: PreparedTypedHole? = nil
}

/// Isolated host for the Typed Holes Workbench.
/// Consumes strictly non-blocking `cachedPreparedTypedHole` lookups so prewarmed holes render in
/// a single pass (<0.1ms) while cold misses prioritize off-main-thread building without blocking `@MainActor`.
struct TypeclassHolesWorkspaceHost: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    let stageWidth: CGFloat
    let isHolesActive: Bool

    @State private var studio = TypeclassStudioCoordinator.shared
    @State private var fallbackBox = LastPreparedTypedHoleBox()

    init(stageWidth: CGFloat, isHolesActive: Bool) {
        self.stageWidth = stageWidth
        self.isHolesActive = isHolesActive
    }

    private var dataset: TypeclassGraphDataset {
        repository.typeclassGraph
    }

    private var activeHole: TypedHoleChallenge? {
        if let id = store.selectedTypedHoleId, let matched = repository.typedHole(id: id) {
            return matched
        }
        return dataset.typedHoles.first
    }

    private var activePreparedHole: PreparedTypedHole? {
        guard let hole = activeHole else { return nil }
        if let cached = repository.cachedPreparedTypedHole(
            id: hole.id,
            isHighContrast: palette.isHighContrast,
            fontScale: fontScale
        ) {
            return cached
        }
        if let fallback = fallbackBox.value, fallback.id == hole.id {
            return fallback
        }
        return nil
    }

    var body: some View {
        if isHolesActive {
            let hole = activeHole
            let prepared = activePreparedHole
            let selectedCandidateId = hole.flatMap { store.selectedTypedHoleCandidateById[$0.id] }
            let coldMissTaskKey: String? = (prepared == nil)
                ? hole.map { "\($0.id)::\(palette.isHighContrast)::\(fontScale.rawValue)" }
                : nil

            TypedHolesWorkbenchView(
                hole: hole,
                allHoles: dataset.typedHoles,
                preparedHole: prepared,
                isHolesActive: isHolesActive,
                selectedCandidateId: selectedCandidateId,
                relatedTypeclassNode: hole?.relatedTypeclass.flatMap { repository.typeclassNode(id: $0) },
                stageWidth: stageWidth,
                isTwoColumnLayout: horizontalSizeClass == .regular && verticalSizeClass != .compact && stageWidth >= 940,
                onSelectCandidate: { candidate, currentHole in
                    testCandidate(candidate, for: currentHole)
                },
                onResetHole: { currentHole in
                    resetHole(currentHole)
                },
                onAdvanceToNextHole: {
                    advanceToNextTypedHole()
                }
            )
            .onAppear {
                if let prepared {
                    fallbackBox.value = prepared
                }
            }
            .onChange(of: hole?.id) { _, _ in
                if let prepared = activePreparedHole {
                    fallbackBox.value = prepared
                }
            }
            .onChange(of: repository.preparedTypedHolesRevision) { _, _ in
                if let prepared = activePreparedHole {
                    fallbackBox.value = prepared
                }
            }
            .task(id: coldMissTaskKey) {
                guard coldMissTaskKey != nil, let targetId = hole?.id else { return }
                await repository.prewarmTypedHoles(
                    isHighContrast: palette.isHighContrast,
                    fontScale: fontScale,
                    priorityHoleId: targetId
                )
            }
        } else {
            // Strictly 0 TypedHolesWorkbenchView body evaluations, layout passes, or revision churn while on Graph!
            Color.clear
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private func testCandidate(_ candidate: TypedHoleCandidate, for hole: TypedHoleChallenge) {
        withAnimation(EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion)) {
            store.recordTypedHoleSelection(
                holeId: hole.id,
                candidateId: candidate.id,
                isSolved: candidate.isValid
            )
        }
        if candidate.isValid {
            StudioHaptics.success()
        } else {
            StudioHaptics.softError()
            studio.wrongShakeTriggerByKey["\(hole.id)::\(candidate.id)", default: 0] &+= 1
        }
    }

    private func resetHole(_ hole: TypedHoleChallenge) {
        withAnimation(EditorialMotion.resolve(EditorialMotion.disclosure, reduceMotion: reduceMotion)) {
            store.resetTypedHole(holeId: hole.id)
        }
    }

    private func advanceToNextTypedHole() {
        let holes = dataset.typedHoles
        guard !holes.isEmpty else { return }
        StudioHaptics.impact()

        let currentIndex = activeHole.flatMap { current in
            holes.firstIndex(where: { $0.id == current.id })
        } ?? 0
        let target = holes[(currentIndex + 1) % holes.count]

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            store.selectedTypedHoleId = target.id
        }
    }
}
