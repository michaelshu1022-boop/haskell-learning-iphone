# HaskellLearning Architecture

> Universal iOS / iPadOS 17.0+ zero-dependency SwiftUI + UIKit + Metal application (`TARGETED_DEVICE_FAMILY = "1,2"`).
> Updated after the 2026-12-23 `improve-architecture` modular decomposition (20 -> 40 app Swift source files; zero behavior changes).

## Targets & Dependency Direction

```text
HaskellLearning (App Target, iOS 17.0+, Swift 5.0)
  ├── App/                Root lifecycle, adaptive Regular (iPad) & Compact (iPhone) shells
  ├── Features/           Domain workspaces (Reader, Reduction, Typeclass, Hackage, Mastery)
  ├── Theme/              Design tokens, Original Option B tactile icons, shared controls & syntax
  ├── LottieEngine/       Pure-Swift Canvas Lottie v5.x decoder, evaluator & 0%-idle-CPU player
  ├── Services/           Offline JSON curriculum loader (`CurriculumRepository`)
  ├── Models/             Pure curriculum schemas & `@Observable` state (`AppStateStore`)
  └── Shaders/            Metal shader surfaces (`StudioShaders.metal`)

HaskellLearningWidgetExtension (WidgetKit Extension, iOS 17.0+, Swift 6.0)
  └── Daily Haskell concept card widget reading bundled `flashcards.json`
```

**Dependency direction**: `App -> Features -> {Theme, LottieEngine, Services, Models}` and `Theme -> Models` (for `AppStateStore` appearance/font bindings). Pure preparation, parsing, caching, and syntax modules (`HaskellSyntaxHighlighter`, `ChapterPreparationEngine`, `ReductionScenarioCache`, `ReductVisualEngine`, `GeckoTypeDiagram`) stay isolated from root navigation shells.

---

## Modular Layout (After 2026-12-23 Decomposition)

### `HaskellLearning/Theme/`
- `EditorialTheme.swift` — Semantic `EditorialPalette` (柔白 / 墨夜 / High Contrast), 5-step `ReaderFontScale`, layout/motion tokens, compact sheet environment keys.
- `DuolingoTactileIcons.swift` — Original Option B (`Duolingo 轻立体积木`) 2.5D Canvas vector icons (`.reader`, `.reduction`, `.graph`, `.workshop`, `.reference`, `.settings`), `DuolingoTactileButtonStyle`, and `CraftTactileCardModifier`.
- `EditorialComponents.swift` — Core inline markdown renderer, paper grain/shader backdrops, badges, hairlines, headers, `StudioHorizontalOverflowHintView`, `CodePlateView`, `PitfallCalloutView`, fluid disclosure, HUD toast, and haptics.
- `StudioControlsComponents.swift` — `StudioLiquidSegmentedControl`, `StudioLiquidFilterChipBar`, `StudioAppearanceButton`, `StudioAppearancePopover`, sidebar search/list/motion/bookmark/share primitives.
- `HaskellSyntaxHighlighter.swift` — Pure O(n) Haskell tokenizer and 3-tone syntax palette (`EditorialSyntaxPalette`, `HaskellSyntaxHighlighter`).
- `EditorialConceptMediaCard.swift` — Paused-by-default 16:9 Manim HD video & Lottie concept player card.
- `PixelWinterDiorama.swift` — Isolated 60fps winter diorama search easter egg & sprite sheets.

### `HaskellLearning/Features/Reader/`
- `ChapterReaderView.swift` — Root reader orchestration, tap gate, row action router, isolated scroll/highlight state, `ReaderScrollCanvasView`, flat block dispatcher.
- `ChapterPreparationEngine.swift` — Off-main-thread pre-rendered chapter builder (`PreparedChapterBuilder`), `PreparedCodeSurface`, `PreparedProseSurface`, `ExercisePracticeExtractor`, LRU-48 cache.
- `ReaderSurfaceEngines.swift` — 120Hz UIKit scroll bridge, CALayer progress controller, GPU snapshot cross-dissolve, pre-rasterized UIKit CoreText code/prose surface pools (`MonographCodeSurfaceUIView`, `MonographProseSurfaceUIView`).
- `ReaderChromeOverlays.swift` — Top progress hairline, `CompactReaderTopProgressBar`, `AppleBooksReadingFolioPill`, `AppleBooksSectionScrubberPopover`, symbol inspector card, `ReaderDoodleToolbarContent`.
- `MonographLeafViews.swift` — `MonographOpenerView`, monograph prose/code/contrast/derivation/pitfall/bridge leaves, takeaways, interactive quizzes, `MonographExercisePracticeLeaf`, marginalia, chapter footer.
- `ChapterSidebarView.swift` — Chapter catalog, search, and compact sheet dismissal.
- `PencilScratchpadView.swift` — Apple Pencil & iPhone-first 2-row finger/scroll doodle engine.

### `HaskellLearning/Features/Typeclass/`
- `TypeclassGraphView.swift` — `TypeclassStudioCoordinator`, `TypeclassSidebarView`, `TypeclassDetailView`, `TypeclassGraphStageHost`, entrypoint shim.
- `TypeclassDockAndSheetViews.swift` — Desktop floating dock & compact iPhone Craft × Duolingo submode/camera/specimen dock, `TypeclassSpecimenSheetView`, `TypeclassChipFlowLayout`.
- `TypeclassGPUGraphEngine.swift` — Pure camera geometry, 120fps tiled GPU bitmap renderer, dot-grid tile cache, idle-gated prewarmer, `TypeclassGPUGraphHostView`.
- `TypedHolesWorkbenchView.swift` — Interactive Typed Holes workbench with wrapping mobile cards and unification verification.
- `GeckoTypeDiagram.swift` — Self-contained GeckoGraph visual type-signature AST, O(n) parser, and diagram renderer.

### `HaskellLearning/Features/Reduction/`
- `ReductionLabView.swift` — Reduction sidebar (isolated local sheet browsing submode), compact `等式归约 / 交互工坊` switcher, detail host.
- `ReductionStepperView.swift` — Root stepper orchestration, compact portrait sticky thumb dock, iPhone landscape 2-column workbench, auto-play guard.
- `ReductionScenarioCache.swift` — Interaction mode, playback speed, thread-safe O(1) scenario cache, deterministic prediction deck generator, O(n) expression highlighter.
- `ReductVisualEngine.swift` — `ReductExpressionParser`, progressive abstraction fading, Alligator-Eggs geometric glyphs, visual expression renderer.
- `ReductionStageSubViews.swift` — `ReductionHeroStage`, `ReductionPredictionDeck`, `ReductionProgressScrubber`, `ReductionTransportBar`, `ReductionStepInsightPanel`, `ReductionProofLedger`.
- `InteractivePlaygroundsView.swift` — Playgrounds detail hub, masthead, shared `StudioPrecisionScrubber`, audio active-mode guard.
- `CubeComposerLabView.swift` — Instrument 1: higher-order function pipeline composer.
- `EnsoDataflowLabView.swift` — Instrument 2: `Maybe`/`Either` monadic dataflow pipeline (single-column on iPhone, 2×2 / 4-column on iPad).
- `StrudelRhythmLabView.swift` — Instrument 3: 16-step radial rhythm cycle wheel.
- `StrudelSongStudioView.swift` — Instrument 4: 4-bar polyphonic song composer & pure-Swift real-time audio DSP engine.
- `OpticsLensLabView.swift` — Instrument 5: interactive Lens / Prism / Traversal playground.

### `HaskellLearning/Features/Hackage/`, `Mastery/`, `LottieEngine/`
- `HackageExplorerView.swift` — Curated `base` signatures & 13k+ Hackage index explorer.
- `PatternsCheatsheetView.swift` — Idiomatic vs. anti-pattern production Haskell reference.
- `LottieModel.swift` / `LottieEvaluator.swift` / `LottiePlayerView.swift` — Pure SwiftUI `Canvas` Lottie engine with `@tok:` 4-state Light/Dark/HC token palette and 0%-idle-CPU lifecycle guards (governed by `docs/LOTTIE_DESIGN_SYSTEM.md` & `scripts/verify_lottie_style.py`).

---

## Key Architectural Seams

1. **Compact vs. Regular Shell Isolation**: `RootShellView` separates iPad `regularWorkspace` (`NavigationSplitView` + Keep-Alive hosts) from iPhone `CompactRootWorkspaceView` (opaque `CompactDuolingoTabBar` + explicit `dismissCompactDirectorySheet` sheets).
2. **Off-Main-Thread Precomputation**: `ChapterPreparationEngine`, `ReductionScenarioCache`, and `TypeclassGPUGraphEngine` precompute CoreText metrics, syntax spans, prediction decks, and GPU bitmaps off the main thread so scrolling and panning stay at 120Hz.
3. **Deterministic Project Generation**: `scripts/generate_xcodeproj.py` discovers all `.swift` / `.metal` sources automatically; `scripts/verify_swift_project.py`, `scripts/verify_curriculum_contracts.py`, and `scripts/verify_lottie_style.py` act as automated CI gates.
