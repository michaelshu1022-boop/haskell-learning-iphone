---
name: swift-software-engineering
description: >-
  Enforces Swift and SwiftUI software engineering discipline, module boundaries,
  file-size caps, and iOS 17 / Swift 6 maintainability guardrails for
  /home/box/haskell-learning-iphone. Agents MUST activate and follow this skill
  for EVERY Swift/SwiftUI feature, UX change, bug fix, or refactor in this
  repository to prevent oversized files from growing further and keep the iPhone
  codebase clean, modular, and maintainable.
---

# Swift & SwiftUI Software Engineering Guardrails

**Mandatory activation:** Every agent working on a Swift/SwiftUI feature, UX change, bug fix, or refactor in `HaskellLearning/` or `HaskellLearningWidget/` **MUST** activate and follow this skill. File-size limits, one-way module boundaries, and pre-commit verification gates are hard engineering requirements—never optional suggestions.

- High-level architecture map: `ARCHITECTURE.md`
- Full 49-file inventory, domain extraction recipes, and Swift cross-file visibility checklist: [references/module-boundaries.md](./references/module-boundaries.md)
- Automated size & growth guardrail script: [scripts/check_swift_sizes.py](./scripts/check_swift_sizes.py)

---

## 1. Before Editing Any Swift File (4-Step Triage)

Before writing code, classify the change so new logic lands in the right module and never bloats an existing monolith:

1. **Check the target file's size band** (`wc -l` or `python3 .agents/skills/swift-software-engineering/scripts/check_swift_sizes.py`).
2. **Assign a single architectural layer & role** using the boundary rules in Section 2.
3. **Extract first when touching a Watch or Oversized Freeze file:** Put any new `View`, sheet, card, model, state coordinator, or engine into a focused sibling `.swift` file (`150–400` lines) and leave only minimal wiring in the host file.
4. **Plan target registration & verification:** Any added, moved, or deleted `.swift` file requires running `python3 scripts/generate_xcodeproj.py` before running the repo verifiers.

---

## 2. Module Boundaries & One-Way Dependency Direction

This repository builds two iOS 17.0+ targets (`TARGETED_DEVICE_FAMILY = "1,2"`): the main app `HaskellLearning` (Swift 5.0) and the embedded `HaskellLearningWidgetExtension` (Swift 6.0 strict concurrency, `APPLICATION_EXTENSION_API_ONLY = YES`).

```text
App ──▶ Features ──▶ { Theme, LottieEngine, Services, Models }
Theme ──▶ Models        Services ──▶ Models
HaskellLearningWidgetExtension ──▶ StudySessionAttributes.swift + flashcards.json ONLY
```

### Layer Contracts

- **`HaskellLearning/App/`** (`HaskellLearningApp.swift`, `RootShellView.swift`):
  Root lifecycle, adaptive iPad Regular (`NavigationSplitView`) and iPhone Compact (`CompactRootWorkspaceView`, `CompactDuolingoTabBar`) shells, navigation routing, and root chrome **only**. Zero business logic, curriculum parsing, or domain computation.
- **`HaskellLearning/Features/<Domain>/`** (`Daily/`, `Reader/`, `Reduction/`, `Typeclass/`, `Hackage/`, `Mastery/`):
  Separate files strictly by role inside each domain folder:
  - `*View.swift` / `*SheetView.swift` / `*CardView.swift` — declarative SwiftUI presentation.
  - `*ViewModel.swift` / `*Coordinator.swift` / `*Store.swift` — `@Observable` UI state, selection isolation, and user-intent orchestration.
  - `*Engine.swift` / `*Cache.swift` / `*Builder.swift` / `*Renderer.swift` — pure off-main-thread computation, layout, AST/syntax parsing, audio DSP, or bitmap caching.
  - Never import `App/` shells or reach into private internals of another feature domain.
- **`HaskellLearning/Models/`** (`CurriculumModels.swift`, `AppStateStore.swift`, `StudySessionAttributes.swift`):
  Pure `Codable` / `Hashable` / `Sendable` domain schemas plus the root `@Observable` `AppStateStore` single source of truth. Zero SwiftUI presentation views.
- **`HaskellLearning/Services/`** (`CurriculumRepository.swift`, `StudySessionActivityController.swift`):
  Offline bundled JSON loading, pre-indexed search, Live Activity controller, and external system boundaries. Zero SwiftUI views.
- **`HaskellLearning/Theme/`** (`EditorialTheme.swift`, `DuolingoTactileIcons.swift`, `EditorialComponents.swift`, `StudioControlsComponents.swift`, `HaskellSyntaxHighlighter.swift`, `CompanionVoice.swift`):
  Semantic palette/typography/motion tokens, reusable tactile controls, syntax highlighting, and shared `CompanionVoice`. Zero feature-specific business rules or navigation state.
- **`HaskellLearning/LottieEngine/`** (`LottieModel.swift`, `LottieEvaluator.swift`, `LottiePlayerView.swift`):
  Pure-Swift `Canvas` Lottie player with `@tok:` token-governed playback and 0%-idle-CPU lifecycle guards (`docs/LOTTIE_DESIGN_SYSTEM.md`). Zero feature coupling.
- **`HaskellLearningWidget/`** (`HaskellLearningWidgetBundle.swift`, `DailyHaskellCardWidget.swift`, `StudySessionLiveActivity.swift`, `DailyCardStore.swift`):
  Swift 6.0 strict concurrency WidgetKit + Dynamic Island target. **ONLY** shares `HaskellLearning/Models/StudySessionAttributes.swift` and `HaskellLearning/Resources/Data/flashcards.json`. **NEVER** import app-only types (`CompanionVoice`, `AppStateStore`, `EditorialTheme`, `CurriculumRepository`) or call `UIDevice.current`.

---

## 3. Practical File & Type Size Limits (Zero-Bloat Policy)

Baseline across both targets: **49 Swift files (104,229 lines)** — 4 Healthy (`<= 500L`), 4 Watch (`501–799L`), and **41 Oversized Freeze (`>= 800L`)**.

| Band | Line Range | Policy & Action | `check_swift_sizes.py --diff` |
| :--- | :--- | :--- | :--- |
| **New `.swift` File** | Target `150–400`L | One cohesive responsibility per file. Split before hitting `500`L. | `> 500`L = `[WARN]`, `> 650`L = **`[FAIL]`** |
| **Watch Zone** (`HEAD` `500–799`L) | `500–799`L | Extract new subviews, models, or helpers into sibling files instead of crossing `800`L. | Crossing `>= 800`L = `[WARN]` |
| **Oversized Freeze** (`HEAD` `>= 800`L) | `>= 800`L | **Do NOT append** substantial new logic or ANY new `View`/`Model`/`Engine`/`Helper` type. Extract to a sibling file; leave minimal wiring only. | Net `> +60`L or `> 80` added without shrinking = **`[FAIL]`** |

### Heaviest Oversized Freeze Files (Never Append New Types Here)

- `HaskellLearning/Features/Daily/DailyLessonView.swift` (`5,401`L)
- `HaskellLearning/Theme/PixelWinterDiorama.swift` (`5,346`L)
- `HaskellLearning/Features/Reader/MonographLeafViews.swift` (`4,540`L)
- `HaskellLearning/Features/Typeclass/TypeclassGPUGraphEngine.swift` (`4,313`L)
- `HaskellLearning/Features/Reduction/StrudelSongStudioView.swift` (`4,094`L)
- `HaskellLearning/Features/Hackage/HackageExplorerView.swift` (`4,062`L)
- `HaskellLearning/Theme/StudioControlsComponents.swift` (`3,585`L)
- `HaskellLearning/Features/Typeclass/TypeclassGraphView.swift` (`3,540`L)
- `HaskellLearning/Services/CurriculumRepository.swift` (`3,424`L)
- Plus 32 other `>= 800`L files (including `ReductionLabView.swift` 3,247L, `PencilScratchpadView.swift` 3,225L, `ChapterPreparationEngine.swift` 3,137L, `TypeclassDockAndSheetViews.swift` 3,129L, `ReaderSurfaceEngines.swift` 3,039L, `RootShellView.swift` 2,981L, and both widget views).

See [references/module-boundaries.md](./references/module-boundaries.md) for the complete 49-file inventory and exact `// MARK:` extraction recipes for each domain.

### Function & SwiftUI `body` Hygiene

- Keep every SwiftUI `var body: some View` focused and scannable (**aim `<= 80` lines**).
- Extract a dedicated child `View` struct—not a giant computed property—whenever a subview owns `@State`, observes a fine-grained `@Observable` store, or defines an animation boundary. Child `View` structs give SwiftUI explicit diffing boundaries and prevent unnecessary parent invalidations and 120Hz Core Animation frame drops.
- Keep heavy parsing, syntax tokenization, CoreText measurement, and bitmap rendering off the main thread in `*Engine` / `*Cache` / `*Builder` types.

---

## 4. Swift, SwiftUI & Repo-Specific Pitfalls to Prevent

Guard against these codebase-specific build and runtime failures on every edit and extraction:

1. **Unregistered `.swift` files:** Every new `.swift` file under `HaskellLearning/` or `HaskellLearningWidget/` **MUST** be registered in `HaskellLearning.xcodeproj/project.pbxproj` via `python3 scripts/generate_xcodeproj.py`.
2. **Cross-file `struct` private memberwise `init` trap:** If an extracted `struct` has `private @State` or `private @Environment` stored properties alongside non-defaulted parameters, Swift synthesizes a **`private` memberwise `init`**. Always declare an explicit `internal` or `public init(...)` when moving a `View` to a sibling file.
3. **Non-`@ViewBuilder` `func ... -> some View`:** Any helper function returning `some View` that contains local `let`, `var`, or `guard` statements **must** use either `@ViewBuilder` or an explicit `return`.
4. **State mutation & `NavigationRequestObserver` faults:** Never mutate `@State` or `@Observable` state during `body` evaluation. Deduplicate `NavigationStack` path, sheet, and tab selection writes (`guard newValue != currentValue else { return }`) to avoid multi-update faults per frame.
5. **iOS 17.0 API ceiling:** Never introduce unguarded iOS 18+/26+ APIs (`Tab(`, `sidebarAdaptable`, `MeshGradient`, `glassEffect`, `onScrollGeometryChange`, `navigationTransition`). Gate newer APIs with `#available` or use iOS 17 equivalents.
6. **Reduced motion, iPhone memory budgets & Swift 6 widget concurrency:**
   - Honor `@Environment(\.accessibilityReduceMotion)` on animated transitions and keep Lottie playback at 0% idle CPU.
   - Respect `StudioDeviceProfile.isPhone` cache/bitmap limits (`EditorialComponents.swift`) on iPhone.
   - Keep `HaskellLearningWidget/` and shared `StudySessionAttributes.swift` strictly `Sendable` under Swift 6.0 with zero app-only imports or `UIDevice.current` calls.

See [references/module-boundaries.md](./references/module-boundaries.md) for concise Bad vs. Good Swift examples.

---

## 5. Mandatory Pre-Commit Verification Workflow

Before completing any Swift/SwiftUI task, run these checks from the repository root in order:

1. **Enforce file-size and oversized-growth limits** via [scripts/check_swift_sizes.py](./scripts/check_swift_sizes.py):
   ```bash
   python3 .agents/skills/swift-software-engineering/scripts/check_swift_sizes.py --diff
   ```
   *(Use without `--diff` anytime to inspect the full repository inventory.)* If any `[FAIL]` appears, extract cohesive sibling `.swift` files and re-run until `[PASS]`.
2. **Register new, moved, or removed `.swift` files in `project.pbxproj`:**
   ```bash
   python3 scripts/generate_xcodeproj.py
   ```
3. **Run all repository verification gates:**
   ```bash
   python3 scripts/verify_swift_project.py
   python3 scripts/verify_curriculum_contracts.py
   python3 scripts/verify_lottie_style.py --strict
   python3 scripts/verify_daily_pacing.py
   ```

Every applicable verifier must exit `0` before reporting the task done.
