# Architecture & Refactoring Fix Log

## 2026-12-23 — Cross-File `private` Memberwise Initializer Hazard on Split Structs

- **Context**: During the `improve-architecture` split of `InteractivePlaygroundsView.swift` into 6 per-instrument files (`CubeComposerLabView.swift`, `EnsoDataflowLabView.swift`, `StrudelRhythmLabView.swift`, `StrudelSongStudioView.swift`, `OpticsLensLabView.swift`), `StudioPrecisionScrubber` was promoted from `private struct` to `internal struct` so `EnsoDataflowLabView.swift` could instantiate it.
- **Bug Found**: `StudioPrecisionScrubber` contained `@Environment(...) private var` and `@State private var` properties alongside non-default stored parameters (`label`, `valueText`, `@Binding var value`, `range`, `accentColor`, `accessibilityLabel`) without an explicit `init(...)`. In Swift, any `private` stored property causes the compiler to synthesize a `private` memberwise initializer, which fails to compile across file boundaries even when the `struct` itself is `internal`.
- **Fix**: Added an explicit `internal init(...)` on `StudioPrecisionScrubber` (and verified all 296 non-private structs across all 40 Swift files with a static memberwise-initializer auditor — 0 remaining hazards).
- **Rule:** Whenever a SwiftUI `struct` containing any `private` or `fileprivate` stored property (including `@State private var` or `@Environment(...) private var`) is promoted for cross-file instantiation, always declare an explicit `internal` (or `public`) `init(...)` matching its call sites.
