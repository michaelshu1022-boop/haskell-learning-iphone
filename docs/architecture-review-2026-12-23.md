# Architecture Check-In & Refactoring Plan (2026-12-23)

> **Scope**: `/home/box/haskell-learning-iphone` (`HaskellLearning/` iOS 17+ Universal SwiftUI + UIKit + Metal target).
> **Trigger**: Post-milestone check-in (`improve-architecture`) following the Phase 2 iPhone UX & Original Option B tactile icon milestone (`2b5c610`). Five Swift files exceed 6,000–12,900 lines each and together account for **52,408 lines (~64%)** of the app codebase.
> **Constraint**: Strictly behavior-preserving structural decomposition (file splitting + method extraction). Zero new features, zero behavioral changes, one refactor per local commit.

---

## Survey Baseline (Post-`2b5c610`)

| File | Lines | Top-Level Types | Largest Type | Signal |
|---|---:|---:|---|---|
| `HaskellLearning/Features/Reader/ChapterReaderView.swift` | 12,933 | 139 | `PreparedChapterBuilder` (1,282L), `ChapterReaderView` (842L) | `> 1,000L` file & `> 400L` types |
| `HaskellLearning/Theme/EditorialComponents.swift` | 12,544 | 78 | `PixelWinterDioramaRenderer` (5,083L), `EditorialConceptMediaCard` (1,012L) | `> 1,000L` file & `> 400L` types |
| `HaskellLearning/Features/Typeclass/TypeclassGraphView.swift` | 10,846 | 76 | `TypedHolesWorkbenchView` (1,192L), `TypeclassGPUGraphHostView` (1,155L) | `> 1,000L` file & `> 400L` types |
| `HaskellLearning/Features/Reduction/InteractivePlaygroundsView.swift` | 9,780 | 80 | `StrudelSongStudioView` (1,459L), `OpticsLensLabView` (1,035L) | `> 1,000L` file & `> 400L` types |
| `HaskellLearning/Features/Reduction/ReductionStepperView.swift` | 6,305 | 51 | `ReductionStepperView` (1,533L), `ReductExpressionParser` (1,010L) | `> 1,000L` file & `> 400L` types |

- **Drifted `private struct` copies across codebase**: `0` duplicates found.
- **Verification baseline**: `verify_swift_project.py` (PASS, 0 errors), `verify_curriculum_contracts.py` (PASS, 0 errors), `verify_lottie_style.py --strict` (PASS, 8/8 gates), `verify_lottie_style.py --self-test` (11/11).

---

## 1. Editorial Shared Components & Diorama Separation  [Strong]

- **Files**: `HaskellLearning/Theme/EditorialComponents.swift` (12,544 lines)
- **Signal**: File > 1,000 lines (12.5× threshold); unrelated 5,083-line pixel-art winter diorama easter egg sits inside the shared design-system components file alongside the Haskell syntax highlighter, concept media player, and segmented/appearance controls.
- **Problem**: Every UI tweak to `CodePlateView`, `StudioAppearancePopover`, or filter chips opens and re-parses 12.5k lines including sprite bitmaps and media playback logic.
- **Proposal**: Split along cohesive module boundaries inside `HaskellLearning/Theme/`:
  - `EditorialComponents.swift` (inline markdown, paper grain, badges, dividers, headers, overflow hint, `CodePlateView`, `PitfallCalloutView`, fluid disclosure)
  - `StudioControlsComponents.swift` (`StudioLiquidSegmentedControl`, `StudioLiquidFilterChipBar`, `StudioAppearanceButton`, `StudioAppearancePopover`, sidebar primitives, Wave 29 controls; extract oversized body builders into helper methods)
  - `HaskellSyntaxHighlighter.swift` (`HaskellSyntaxHighlighter` pure tokenizer & 3-tone syntax palette)
  - `EditorialConceptMediaCard.swift` (`EditorialConceptMediaCard` Manim HD video & Lottie concept stage + extracted stage/control helpers)
  - `PixelWinterDiorama.swift` (self-contained 5k-line winter diorama renderer & sprite sheets)
- **Benefits**: High locality (editing theme controls or syntax highlighting touches a focused <1,500-line file); deletion test passes for every module (each encapsulates real complexity, zero pass-throughs).
- **Proof of same behavior**: Identical public/internal symbol surfaces; `generate_xcodeproj.py` + `verify_swift_project.py` + `verify_lottie_style.py --strict` + cross-file Swift visibility audit pass with 0 errors.
- **Plan**: 1 atomic commit (`refactor(theme): split EditorialComponents into focused modules and extract helpers`).

---

## 2. Reader Preparation, UIKit Raster Engines & Monograph Leaves  [Strong]

- **Files**: `HaskellLearning/Features/Reader/ChapterReaderView.swift` (12,933 lines)
- **Signal**: File > 1,000 lines (12.9× threshold); mixes off-main-thread chapter pre-rendering/LRU caching, UIKit CoreText pre-rasterized code/prose surface pools, floating chrome popovers, and 8 families of SwiftUI monograph leaf views.
- **Problem**: Editing a compact iPhone progress bar or quiz leaf requires navigating past 7,000 lines of CoreText rasterizers and `UIScrollView` delegate plumbing.
- **Proposal**: Split inside `HaskellLearning/Features/Reader/`:
  - `ChapterReaderView.swift` (root view, state/routers, `ReaderScrollCanvasView`, block dispatcher, scroll modifiers + extracted preparation & layout helpers)
  - `ChapterPreparationEngine.swift` (`PreparedCodeSurface`, `PreparedProseSurface`, `ExercisePracticeExtractor`, `PreparedChapterBuilder`, LRU cache)
  - `ReaderSurfaceEngines.swift` (`ReaderScrollViewBridge`, `ReaderProgressBarController`, cross-dissolve, `ReaderCodeRasterCache`, `MonographCodeSurfaceUIView`, `ReaderProseRasterCache`, `MonographProseSurfaceUIView`)
  - `ReaderChromeOverlays.swift` (top hairline, symbol inspector overlay/card, `CompactReaderTopProgressBar`, `AppleBooksReadingFolioPill`, `AppleBooksSectionScrubberPopover`, `ReaderDoodleToolbarContent`)
  - `MonographLeafViews.swift` (`MonographOpenerView`, pre-rendered prose/code/quote/table leaves, division headers, takeaways, quizzes, `MonographExercisePracticeLeaf`, marginalia, spread footer + extracted leaf sub-builders)
- **Benefits**: Clear seam between pure off-main-thread preparation, UIKit 120Hz surface pools, chrome overlays, and SwiftUI monograph leaves; isolates future iPhone/iPad reader maintenance.
- **Proof of same behavior**: Identical public/internal interfaces; `generate_xcodeproj.py` + `verify_swift_project.py` + `verify_curriculum_contracts.py` + `verify_lottie_style.py --strict` + cross-file visibility audit pass with 0 errors.
- **Plan**: 1 atomic commit (`refactor(reader): split ChapterReaderView into preparation, surface, chrome, and leaf modules`).

---

## 3. Typeclass GPU Graph Engine, Docks, Typed Holes & GeckoGraph  [Strong]

- **Files**: `HaskellLearning/Features/Typeclass/TypeclassGraphView.swift` (10,846 lines)
- **Signal**: File > 1,000 lines (10.8× threshold); 4 distinct subsystems (`TypeclassSidebarView` + detail shell, GPU tiled bitmap canvas engine, `TypedHolesWorkbenchView`, and `GeckoTypeSignatureParser`/diagram AST) coexist in one file.
- **Problem**: Layout changes to the iPhone specimen dock or Typed Holes workbench are entangled with 3,000+ lines of CoreText world geometry, `UIScrollView` GPU bitmap tiling, and the GeckoGraph type-signature parser.
- **Proposal**: Split inside `HaskellLearning/Features/Typeclass/`:
  - `TypeclassGraphView.swift` (studio state, `TypeclassSidebarView`, adjacency store & rows, `TypeclassDetailView`, `TypeclassGraphStageHost`, entrypoint shim + extracted helpers)
  - `TypeclassDockAndSheetViews.swift` (floating & compact iPhone Craft×Duolingo docks, camera pills, specimen cards, `TypeclassSpecimenSheetView`, `TypeclassChipFlowLayout` + extracted helpers)
  - `TypeclassGPUGraphEngine.swift` (camera geometry/state, `TypeclassGraphStageView`, dot-grid tile cache, `TypeclassCanvasRenderCache`, `TypeclassWorldBitmapCache`, `TypeclassGPUGraphPrewarmer`, `TypeclassGPUGraphHostView`)
  - `TypedHolesWorkbenchView.swift` (`TypedHolesWorkbenchView` + extracted expression/candidate/verification sub-builders)
  - `GeckoTypeDiagram.swift` (GeckoGraph AST, tokenizer/parser `GeckoTypeSignatureParser`, `GeckoTypeSignatureDiagram`, `GeckoTypeNodeView`)
- **Benefits**: Clean separation between GPU graph viewport, mobile/desktop chrome, Typed Holes trainer, and reusable Gecko type-signature renderer.
- **Proof of same behavior**: Identical public/internal interfaces; all repo verifiers + cross-file visibility audit pass with 0 errors.
- **Plan**: 1 atomic commit (`refactor(typeclass): split TypeclassGraphView into graph, dock, GPU engine, holes, and Gecko modules`).

---

## 4. Interactive Playgrounds Per-Instrument Decomposition  [Strong]

- **Files**: `HaskellLearning/Features/Reduction/InteractivePlaygroundsView.swift` (9,780 lines)
- **Signal**: File > 1,000 lines (9.8× threshold); 5 completely independent interactive instruments (including a 560-line real-time polyphonic audio DSP engine and 1,459-line song studio view) are concatenated in one file.
- **Problem**: Fixing compact layout in `EnsoDataflowLabView` or `OpticsLensLabView` touches a 9.8k-line file shared with unrelated audio DSP and Cube Composer puzzles.
- **Proposal**: Split inside `HaskellLearning/Features/Reduction/`:
  - `InteractivePlaygroundsView.swift` (viewport width env, `InteractivePlaygroundsDetailView`, masthead/switcher, shared `StudioPrecisionScrubber` + extracted helpers)
  - `CubeComposerLabView.swift` (Instrument 1: `CubeComposerLabView`, puzzles, cube tiles + extracted helpers)
  - `EnsoDataflowLabView.swift` (Instrument 2: `EnsoDataflowLabView`, pure monadic evaluation, `EnsoWireCanvas` + extracted node/connector builders)
  - `StrudelRhythmLabView.swift` (Instrument 3: `StrudelRhythmLabView`, `StrudelCycleWheelCanvas`, transforms & pure cycle evaluation)
  - `StrudelSongStudioView.swift` (Instrument 4: `StrudelSongStudioView`, `StudioSongTemplates`, `StudioSongDSPState` DSP engine + extracted section/DSP helpers)
  - `OpticsLensLabView.swift` (Instrument 5: `OpticsLensLabView` + extracted lens/prism/traversal sub-builders)
- **Benefits**: 1-to-1 correspondence between the 5 curriculum labs and 5 source files; zero cross-lab coupling.
- **Proof of same behavior**: Identical public/internal interfaces; all repo verifiers + cross-file visibility audit pass with 0 errors.
- **Plan**: 1 atomic commit (`refactor(reduction): split InteractivePlaygroundsView into per-instrument lab modules`).

---

## 5. Reduction Stepper Engine, Reduct Visual Parser & Stage Subviews  [Strong]

- **Files**: `HaskellLearning/Features/Reduction/ReductionStepperView.swift` (6,305 lines)
- **Signal**: File > 1,000 lines (6.3× threshold); `ReductionStepperView` alone is 1,533 lines and shares the file with `ReductExpressionParser` (1,010 lines), scenario/prediction cache builders, and all stage/transport/proof-ledger UI components.
- **Problem**: Updating compact sticky transport or landscape 2-column orchestration requires wading through the Alligator-Eggs parser and deterministic prediction deck generator.
- **Proposal**: Split inside `HaskellLearning/Features/Reduction/`:
  - `ReductionStepperView.swift` (`ReductionStepperView` orchestration, derived state, header, layout modes, actions & auto-play — with extracted helper methods breaking up large computed bodies)
  - `ReductionScenarioCache.swift` (interaction mode, playback speed, syntax palette, thread-safe O(1) scenario cache, `PreparedReductionVariant`, prediction deck generator, O(n) Haskell highlighter)
  - `ReductVisualEngine.swift` (`ReductExpressionParser`, progressive fading, geometric binding glyphs, visual expression renderer)
  - `ReductionStageSubViews.swift` (`ReductionHeroStage`, `ReductionPredictionDeck`, `ReductionProgressScrubber`, `ReductionTransportBar`, `ReductionStepInsightPanel`, `ReductionProofLedger`, rule kind semantics, safe subscript helper + extracted builders)
- **Benefits**: Separates pure parsing/caching/highlighting from SwiftUI stage chrome and root orchestration.
- **Proof of same behavior**: Identical public/internal interfaces; all repo verifiers + cross-file visibility audit pass with 0 errors.
- **Plan**: 1 atomic commit (`refactor(reduction): split ReductionStepperView into stepper, cache, visual engine, and stage subviews`).

---

## Top Recommendation & Considered-Not-Recommended

- **Top Recommendation**: Execute all 5 `Strong` cards sequentially as 5 atomic, behavior-preserving local commits (plus `ARCHITECTURE.md` update), keeping every intermediate commit valid under `generate_xcodeproj.py` and `verify_swift_project.py`.
- **Considered, not recommended now**:
  - Splitting `HackageExplorerView.swift` (3,655L), `CurriculumRepository.swift` (3,246L), or `ReductionLabView.swift` (2,954L) in the same pass — defer to a follow-up check-in to keep this pass focused on the 5 largest hot spots (`5,700–12,900L`).
  - Splitting into separate Swift Package targets (`AppCore` / `AppEngine`) — `project.yml` and `scripts/generate_xcodeproj.py` intentionally generate a single zero-SPM iOS app target + WidgetKit extension; reorganizing into cohesive source modules within the existing target delivers maximum maintainability leverage without disturbing Xcode signing/build plumbing on Linux.
