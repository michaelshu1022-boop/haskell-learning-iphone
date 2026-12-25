#if DEBUG
import SwiftUI
import UIKit

// MARK: - Wave 24 `#if DEBUG` On-Device Benchmark Notification Hooks (ZERO Release Impact)

struct TypeclassW24DebugBenchmarkObserver: View {
    @Environment(AppStateStore.self) private var store
    @Environment(CurriculumRepository.self) private var repository
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    let onEnsureGraphMounted: () -> Void
    let onEnsureHolesMounted: () -> Void

    @State private var studio = TypeclassStudioCoordinator.shared
    @State private var activeTask: Task<Void, Never>? = nil

    init(
        onEnsureGraphMounted: @escaping () -> Void,
        onEnsureHolesMounted: @escaping () -> Void
    ) {
        self.onEnsureGraphMounted = onEnsureGraphMounted
        self.onEnsureHolesMounted = onEnsureHolesMounted
    }

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onReceive(NotificationCenter.default.publisher(for: Notification.Name("w24.typeclass.runPanZoomSweep"))) { _ in
                activeTask?.cancel()
                activeTask = Task { @MainActor in
                    onEnsureGraphMounted()
                    if store.typeclassSubmode != .graph {
                        var tx = Transaction()
                        tx.disablesAnimations = true
                        withTransaction(tx) {
                            store.typeclassSubmode = .graph
                        }
                    }

                    // Wait up to 3.0s for the GPU graph host to mount and attach
                    var waited = 0
                    while studio.debugRunPanZoomSweep == nil && waited < 60 {
                        try? await Task.sleep(nanoseconds: 50_000_000)
                        guard !Task.isCancelled else { return }
                        waited += 1
                    }

                    // Brief settle so initial layout & fit complete cleanly
                    try? await Task.sleep(nanoseconds: 150_000_000)
                    guard !Task.isCancelled else { return }

                    if let runner = studio.debugRunPanZoomSweep {
                        runner {
                            NotificationCenter.default.post(
                                name: Notification.Name("w24.typeclass.panZoomDone"),
                                object: nil,
                                userInfo: ["status": "PASS"]
                            )
                        }
                    } else {
                        NotificationCenter.default.post(
                            name: Notification.Name("w24.typeclass.panZoomDone"),
                            object: nil,
                            userInfo: ["status": "FAIL_NOT_MOUNTED"]
                        )
                    }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: Notification.Name("w24.typedholes.runAutoFollow"))) { _ in
                activeTask?.cancel()
                activeTask = Task { @MainActor in
                    onEnsureHolesMounted()
                    let holes = repository.typeclassGraph.typedHoles
                    guard let targetHole = holes.first(where: { $0.unificationSteps.count >= 4 }) ?? holes.first else {
                        NotificationCenter.default.post(
                            name: Notification.Name("w24.typedholes.autoFollowDone"),
                            object: nil,
                            userInfo: [
                                "stepsAdvanced": 0,
                                "initialOffsetY": 0.0,
                                "finalOffsetY": 0.0,
                                "offsetDeltaY": 0.0,
                                "autoScrolled": false
                            ]
                        )
                        return
                    }

                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        store.typeclassSubmode = .typedHoles
                        store.selectedTypedHoleId = targetHole.id
                        store.resetTypedHole(holeId: targetHole.id)
                        studio.showGhcHintByHole[targetHole.id] = true
                        studio.revealedStepsCountByHole[targetHole.id] = 1
                    }

                    await repository.prewarmTypedHoles(
                        isHighContrast: palette.isHighContrast,
                        fontScale: fontScale,
                        priorityHoleId: targetHole.id
                    )
                    guard !Task.isCancelled else { return }

                    // Wait up to 2.5s for the Typed Holes UIScrollView to resolve & lay out
                    var waited = 0
                    while studio.debugTypedHolesScrollView == nil && waited < 50 {
                        try? await Task.sleep(nanoseconds: 50_000_000)
                        guard !Task.isCancelled else { return }
                        waited += 1
                    }

                    try? await Task.sleep(nanoseconds: 220_000_000)
                    guard !Task.isCancelled else { return }

                    if let sv = studio.debugTypedHolesScrollView {
                        sv.setContentOffset(CGPoint(x: sv.contentOffset.x, y: -sv.adjustedContentInset.top), animated: false)
                    }
                    try? await Task.sleep(nanoseconds: 100_000_000)
                    guard !Task.isCancelled else { return }

                    let initialOffsetY = Double(studio.debugTypedHolesScrollView?.contentOffset.y ?? 0)
                    let totalSteps = targetHole.unificationSteps.count
                    var stepsAdvanced = 0

                    if totalSteps > 1 {
                        for nextStep in 2...totalSteps {
                            guard !Task.isCancelled else { return }
                            withAnimation(.easeOut(duration: 0.24)) {
                                studio.revealedStepsCountByHole[targetHole.id] = nextStep
                            }
                            stepsAdvanced += 1
                            try? await Task.sleep(nanoseconds: 320_000_000)
                        }
                    }

                    try? await Task.sleep(nanoseconds: 240_000_000)
                    guard !Task.isCancelled else { return }

                    let finalOffsetY = Double(studio.debugTypedHolesScrollView?.contentOffset.y ?? 0)
                    let deltaY = finalOffsetY - initialOffsetY

                    NotificationCenter.default.post(
                        name: Notification.Name("w24.typedholes.autoFollowDone"),
                        object: nil,
                        userInfo: [
                            "stepsAdvanced": stepsAdvanced,
                            "initialOffsetY": initialOffsetY,
                            "finalOffsetY": finalOffsetY,
                            "offsetDeltaY": deltaY,
                            "autoScrolled": finalOffsetY > initialOffsetY + 20.0
                        ]
                    )
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: Notification.Name("W24BenchmarkSwitchTypeclassSubmode"))) { note in
                let mode = (note.userInfo?["mode"] as? String)?.lowercased() ?? "graph"
                var tx = Transaction()
                tx.disablesAnimations = true
                if mode == "holes" || mode == "typedholes" {
                    onEnsureHolesMounted()
                    withTransaction(tx) {
                        store.typeclassSubmode = .typedHoles
                    }
                } else {
                    onEnsureGraphMounted()
                    withTransaction(tx) {
                        store.typeclassSubmode = .graph
                    }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: Notification.Name("W24BenchmarkAdvanceTypedHoleStep"))) { _ in
                onEnsureHolesMounted()
                let holes = repository.typeclassGraph.typedHoles
                let activeHole = store.selectedTypedHoleId.flatMap { repository.typedHole(id: $0) }
                    ?? holes.first(where: { $0.unificationSteps.count >= 4 })
                    ?? holes.first
                guard let hole = activeHole else { return }
                if store.typeclassSubmode != .typedHoles || store.selectedTypedHoleId != hole.id {
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        store.typeclassSubmode = .typedHoles
                        store.selectedTypedHoleId = hole.id
                    }
                }
                let total = max(hole.unificationSteps.count, 1)
                let current = min(max(studio.revealedStepsCountByHole[hole.id] ?? 1, 1), total)
                let next = current < total ? (current + 1) : 1
                withAnimation(.easeOut(duration: 0.24)) {
                    studio.revealedStepsCountByHole[hole.id] = next
                }
            }
            .onDisappear {
                activeTask?.cancel()
                activeTask = nil
            }
    }
}
#endif
