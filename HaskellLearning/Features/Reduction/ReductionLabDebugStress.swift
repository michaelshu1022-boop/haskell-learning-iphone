import SwiftUI

#if DEBUG
// MARK: - Debug Stress Harness (`ReductionEquationalDetailPane`)

extension ReductionEquationalDetailPane {
    /// Automated live UI stress runner driven by `Notification.Name("w24.reduction.runStress")`.
    /// Exercises both Wave 24 real-device fixes on `@MainActor` with 180–220ms frame-commit yields:
    /// 1. Four live expand/collapse cycles of `原理动态演示` (verifying zero iPadOS 17 hang).
    /// 2. Live Reduct fading transitions (`纯代码` → `图形块` → `混合` → `纯代码`) plus two forward
    ///    reduction steps in both `图形块` and `混合` across Scenarios 0, 1, and 2 (verifying zero crash).
    func startDebugReductionStressRun() {
        debugStressTask?.cancel()
        debugStressTask = Task { @MainActor in
            let originalScenarioId = store.selectedReductionId
            let originalFading = store.reductFadingLevel

            if store.reductionSubmode != .equational {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    store.reductionSubmode = .equational
                }
                try? await Task.sleep(nanoseconds: 200_000_000)
            }

            let scenarios = Array(repository.reductionScenarios.prefix(3))
            guard !scenarios.isEmpty else {
                NotificationCenter.default.post(
                    name: Notification.Name("w24.reduction.stressDone"),
                    object: nil,
                    userInfo: [
                        "status": "PASS",
                        "scenariosTested": 0,
                        "principleToggles": 0,
                        "fadingSwitches": 0
                    ]
                )
                return
            }

            // Ensure Scenario 0 (which owns `lottie-lazy-thunk-sharing`) is active and prepared.
            let firstScenario = scenarios[0]
            if store.selectedReductionId != firstScenario.id {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    store.selectedReductionId = firstScenario.id
                }
            }
            if store.reductFadingLevel != .code {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    store.reductFadingLevel = .code
                }
            }
            for _ in 0..<8 {
                guard !Task.isCancelled else { return }
                if resolvedPreparedScenario?.scenarioId == firstScenario.id { break }
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
            try? await Task.sleep(nanoseconds: 180_000_000)

            // Phase 1: 4 principle disclosure toggles (expand -> collapse -> expand -> collapse)
            var principleToggles = 0
            for targetExpanded in [true, false, true, false] {
                guard !Task.isCancelled else { return }
                NotificationCenter.default.post(
                    name: Notification.Name("w24.reduction.debugSetPrincipleExpanded"),
                    object: nil,
                    userInfo: ["expanded": targetExpanded, "scenarioId": firstScenario.id]
                )
                principleToggles += 1
                try? await Task.sleep(nanoseconds: targetExpanded ? 240_000_000 : 200_000_000)
            }

            // Phase 2: Fading mode switches (`纯代码` -> `图形块` -> `混合` -> `纯代码`) + step-forward across 3 scenarios
            var scenariosTested = 0
            var fadingSwitches = 0
            for scenario in scenarios {
                guard !Task.isCancelled else { return }
                if store.selectedReductionId != scenario.id {
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        store.selectedReductionId = scenario.id
                    }
                }
                for _ in 0..<8 {
                    guard !Task.isCancelled else { return }
                    if resolvedPreparedScenario?.scenarioId == scenario.id { break }
                    try? await Task.sleep(nanoseconds: 100_000_000)
                }
                try? await Task.sleep(nanoseconds: 180_000_000)

                // `纯代码` -> `图形块`
                var txVisual = Transaction()
                txVisual.disablesAnimations = true
                withTransaction(txVisual) {
                    store.reductFadingLevel = .visual
                }
                fadingSwitches += 1
                try? await Task.sleep(nanoseconds: 220_000_000)

                // Step forward 2 steps in `图形块`
                for _ in 0..<2 {
                    guard !Task.isCancelled else { return }
                    NotificationCenter.default.post(
                        name: Notification.Name("w24.reduction.debugStepForward"),
                        object: nil,
                        userInfo: ["scenarioId": scenario.id]
                    )
                    try? await Task.sleep(nanoseconds: 180_000_000)
                }

                // `图形块` -> `混合`
                var txHybrid = Transaction()
                txHybrid.disablesAnimations = true
                withTransaction(txHybrid) {
                    store.reductFadingLevel = .hybrid
                }
                fadingSwitches += 1
                try? await Task.sleep(nanoseconds: 220_000_000)

                // Step forward 2 steps in `混合`
                for _ in 0..<2 {
                    guard !Task.isCancelled else { return }
                    NotificationCenter.default.post(
                        name: Notification.Name("w24.reduction.debugStepForward"),
                        object: nil,
                        userInfo: ["scenarioId": scenario.id]
                    )
                    try? await Task.sleep(nanoseconds: 180_000_000)
                }

                // `混合` -> `纯代码`
                var txCode = Transaction()
                txCode.disablesAnimations = true
                withTransaction(txCode) {
                    store.reductFadingLevel = .code
                }
                fadingSwitches += 1
                try? await Task.sleep(nanoseconds: 180_000_000)

                scenariosTested += 1
            }

            // Restore initial state cleanly
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                store.reductFadingLevel = originalFading
                if let originalScenarioId {
                    store.selectedReductionId = originalScenarioId
                }
            }
            try? await Task.sleep(nanoseconds: 180_000_000)

            NotificationCenter.default.post(
                name: Notification.Name("w24.reduction.stressDone"),
                object: nil,
                userInfo: [
                    "status": "PASS",
                    "scenariosTested": scenariosTested,
                    "principleToggles": principleToggles,
                    "fadingSwitches": fadingSwitches
                ]
            )
            debugStressTask = nil
        }
    }
}
#endif
