# 代码功能审计

- **基线**：`main@aa4190628a2bc902724dd031a9239cb551732aa4`
- **范围**：主要功能是否接通、入口是否可达、今日日课与精读/归约/图谱/速查的跳转和状态、`f5f5587..aa41906` 声称修复是否在代码中落地、未注册文件、死代码、状态不同步、编译风险
- **约束**：只审计，不改应用代码
- **日期**：2026-12-24

## 核实等级

| 等级 | 含义 |
| :--- | :--- |
| **已核实** | 当前源码、工程文件或静态脚本的直接证据 |
| **仅静态推断** | 根据控制流推断运行时行为，本次没有在模拟器/真机上点过 |
| **未能验证** | 环境不具备编译或运行条件，不能当作通过 |

本次环境是 Linux，没有 `xcodebuild` / `swiftc` / iOS Simulator。因此：

- **没有编译验证**
- **没有模拟器或真机运行验证**
- 静态脚本 `verify_swift_project.py`、`verify_curriculum_contracts.py` 已跑通，只证明工程登记、资源与 JSON 契约，不证明 Swift 能编过或 UI 能点通

---

## 1. 构建与静态检查

| 项 | 结果 | 等级 |
| :--- | :--- | :--- |
| `python3 scripts/verify_swift_project.py` | PASSED，0 errors。报告 41 个应用 Swift 文件、3 个 Widget 文件、45 个 sources、0 dangling UUID | 已核实（静态） |
| `python3 scripts/verify_curriculum_contracts.py` | PASSED，0 errors。9 份 JSON、20 章、18 归约、28 节点、20 holes、20 模式、62 精选签名、64 闪卡 | 已核实（静态） |
| Xcode / Swift 编译 | 本机无 `xcodebuild`、`swiftc`、`swift` | 未能验证 |
| iPhone 模拟器安装与点击 | 无 Simulator | 未能验证 |

`DailyLessonView.swift` 已写入 `HaskellLearning.xcodeproj/project.pbxproj`（`DailyLessonView.swift in Sources`）。磁盘上 45 个 `.swift`/`.metal` 源均能在 pbxproj 中找到文件名，**未注册文件列表为空**。

---

## 2. 主要功能模块是否接通

| 模块 | 入口 | 视图符号 | 数据 | 结论 | 等级 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| 今日日课 | Compact Tab `.daily`；URL `haskelllearning://daily` | `DailyLessonHomeView` / `DailyLessonSessionView` | `DailyLessonPlan.build` 读章节、归约、holes、Hackage、模式 | Compact 已挂载。Regular 未挂载 | 已核实 |
| 精读 | Compact Tab `.reader`；Regular 默认 `.reader`；URL `chapter` | `ChapterReaderView` | `chapters.json` 在 Phase 1 加载 | 接通 | 已核实 |
| 归约 | Compact Tab `.reduction`；URL `reduction` | `ReductionDetailView` / `ReductionStepperView` | `reduction_scenarios.json` 在 Phase 1 加载 | 接通 | 已核实 |
| 类型类图谱 / Typed Holes | Compact Tab `.typeclass`；URL `typeclass` / `typedhole` | `TypeclassDetailView` | `typeclass_graph.json` 在 Phase 2 `ensureCoreSecondaryLoaded` | 接通；冷启动后需等 Phase 2 | 已核实 |
| Hackage 速查 | Compact「速查」→ Hackage；URL `hackage` | `HackageDetailView` | 精选签名 Phase 1；全量索引按需 `loadHackageIndexIfNeeded` | 接通 | 已核实 |
| 实战模式 | Compact「速查」→ 模式；URL `pattern` | `PatternsDetailView` | `fp_patterns.json` 在 Phase 2 | 接通 | 已核实 |
| 交互工坊 | 速查枢纽 `onOpenWorkshop`；精读建议卡 | 五座 playground 视图 | 章节 `relatedLab` | 从 Compact 可达，入口在速查而非独立 Tab | 已核实 |
| Widget 每日卡 | 主屏/锁屏 Widget | `DailyHaskellCardWidget` | 扩展自带 `flashcards.json` | 扩展资源已登记 | 已核实 |
| App 内闪卡课 | 无 | `FlashcardItem` 仅模型定义 | 主应用 `CurriculumRepository` 不解码闪卡 | 主路径不可达 | 已核实 |

根壳分流：`RootShellView.body` 在 `horizontalSizeClass == .regular` 走 `regularWorkspace`，否则走 `CompactRootWorkspaceView`。今日日课只出现在后者。

---

## 3. 今日日课与其他模块的跳转和状态

### 3.1 已接通的跳转（代码路径存在）

| 从 | 到 | 关键符号 | 等级 |
| :--- | :--- | :--- | :--- |
| 今日首页「精读本章」 | 精读 Tab，并滚到当日小节 | `onOpenChapterInReader` → `openChapterInReader` → `jumpToSection` / `jumpToChapter`，`compactTab = .reader` | 已核实 |
| 今日首页「归约工坊」 | 归约 Tab，并选中当日场景 | 先 `store.jumpToReduction(scenario.id)`，再 `openStudioMode(.reduction)` | 已核实 |
| 今日首页「类型图谱」 | 图谱 Tab | `openStudioMode(.typeclass)`；**不**预选当日相关节点 | 已核实 |
| 日课阅读步「打开完整精读章节」 | 同上精读跳转，并关闭会话 | `DailyLessonSessionView` 的 `onOpenChapterInReader` 先 `activeSession = nil` | 已核实 |
| 日课练习步「打开完整归约/Holes」 | 对应工作室，并带场景或 hole id | `jumpToReduction` / `jumpToTypedHole` 后 `onOpenStudioTab` | 已核实 |
| 日课速查步「在 Hackage / 模式中展开」 | 速查 Tab 并选中签名或模式 | `jumpToHackageCurated` / `jumpToPattern` | 已核实 |
| 结果页「进入精读深入本章」 | 精读当日小节 | `onEnterChapterReader` | 已核实 |
| Widget 轻点 | 今日日课，可带 chapter | `widgetURL(entry.card.dailyURL)`；`handleIncomingURL` case `"daily"` → `triggerDailyLesson` | 已核实 |
| URL `chapter` / `reduction` / `typeclass` / `hackage` / `pattern` | 对应 `jumpTo*` | `HaskellLearningApp.handleIncomingURL` | 已核实 |
| Compact 外部 `activeMode` 变化 | 同步 Tab / 速查 path | `RootModeSyncObserver.syncCompactNavigation` | 已核实 |
| 精读建议卡 | 归约 / 工坊 / 图谱 | `MonographReductionBridgeView` 等调用 `jumpToReduction` / `jumpToPlayground` / `jumpToTypeclass` | 已核实 |

### 3.2 状态同步问题

**1. 今日 Tab 不改写 `store.activeMode`**

- 依据：`CompactRootWorkspaceView.syncStoreMode(for:)` 对 `.daily` 只触发 `ensureCoreSecondaryLoaded()`，不设置 `activeMode`。
- 影响：用户从归约回到「今日」后，`activeMode` 仍可能是 `.reduction`。Compact 当前只渲染 `activeCompactTabContent`，所以界面仍显示日课。Regular 不使用 `compactTab`。
- 等级：已核实（代码）；对 Keep-Alive / 预热观察者的实际影响为仅静态推断。

**2. 日课测验不写入章节检查点**

- 依据：日课 `DailyReadingStepView` 调用 `store.recordQuizAnswer(idx, for: quiz.id, ...)`。完整精读 `MonographQuizBlockView.handleOptionTap` 在答对时还调用 `store.markCheckpointSolved(quiz.quizId)`。`DailyLessonView.swift` 中没有 `markCheckpointSolved`。
- 影响：同一题 ID（如 `ch01-q1`）在日课答对后，`quizAnswers` 会更新；精读 `isSolved` 也认 `quizAnswers[quizId] == correctIndex`，所以精读侧多半仍显示已掌握。但 `solvedCheckpointIds` 与依赖该集合的计数可能落后。
- 等级：已核实（写入路径不同）；精读 UI 是否仍显示已掌握为仅静态推断。

**3. 精读小节勾选不回写日课任务**

- 依据：精读 `MonographSectionChecklistButton` 只 `toggleSectionCompleted`。日课完成精读步才会 `markDailyTaskCompleted(plan.readingTask.taskId)`。`buildReadingTask` 选节时看 `isSectionCompleted`，但今日进度环看的是 `dailyCompletedTasksByDate`。
- 影响：用户在精读勾完当日小节，今日 3 项仍可能显示 0/3。
- 等级：已核实。

**4. 日课完成精读会勾选小节，但不自动标记章完成**

- 依据：阅读步 `onComplete` 调用 `markSectionCompleted`。章完成只来自页脚/侧栏 `toggleChapterCompleted`。
- 等级：已核实。

**5. 日课首页「类型图谱」不定位当日节点**

- 依据：`studioQuickLinkChip("类型图谱")` 只 `onOpenStudioTab(.typeclass)`。练习步打开完整 Holes 时才会 `jumpToTypedHole`。
- 等级：已核实。

**6. Widget `card` 参数被丢弃**

- 依据：`DailyFlashcard.dailyURL` 生成 `haskelllearning://daily?chapter=\(chapterId)&card=\(encodedId)`。`handleIncomingURL` 的 `"daily"` 分支只读 `chapter`/`id` 与 `source`，没有读 `card`。
- 影响：Widget 打开的是该章今日日课，不会打开或定位那张闪卡。主应用也没有闪卡课可定位。
- 等级：已核实。

**7. 启动请求可能在 Phase 2 数据就绪前被消费**

- 依据：`DailyLessonHomeView.handleLaunchRequestIfNeeded` 只要求 `repository.isCoreLoaded`。Typed Holes 与 `fpPatterns` 在 `isCoreSecondaryLoaded` 之后才有数据。`onAppear` 会立刻 `handleLaunchRequestIfNeeded` 并 `onConsumeLaunchRequest`。`.task` 虽会先 `ensureCoreSecondaryLoaded`，但 `onAppear` 可并行先跑。
- 影响：若 Widget/深链在 Phase 2 完成前打开会话，`DailyLessonSessionView.plan` 是启动时的常量；练习可能落到仅归约，速查可能缺模式卡。首页 `activePlan` 会随 repository 刷新，已打开的 session 不会重建 plan。
- 等级：仅静态推断（竞态窗口取决于加载时序）。

**8. 会话顶栏允许跳到未完成步骤**

- 依据：`sessionTopBar` 的步骤胶囊直接 `advanceStep(to: step)`，不检查前一步是否完成。
- 影响：可以未做练习就进入速查或之后再回结果页；结果页按当日完成集合显示「去补做」。
- 等级：已核实。

**9. 从日课跳进工作室后，会话被关掉**

- 依据：`onOpenStudioTab` 先 `activeSession = nil` 再切 Tab。
- 影响：用户从练习步进入完整实验室后，要自己回到「今日」再开日课；未点完成的步骤不会自动记完成。
- 等级：已核实。

**10. 大屏 iPhone 横屏可能离开 Compact 壳**

- 依据：根壳用 `horizontalSizeClass == .regular` 切换 Regular 工作室。部分 iPhone 横屏会变成 regular 宽度。
- 影响：横屏后可能看不到「今日」Tab，日课会话若已present，其宿主 Compact 树会被替换。
- 等级：仅静态推断（未在具体机型上旋转验证）。

---

## 4. 声称已修复的问题：代码上是否处理

`f5f5587..aa41906` 的提交说明如下。下面只根据当前代码判断「有没有对应处理」，**不把静态阅读写成模拟器复测通过**。

| 声称 | 代码证据 | 静态结论 | 运行 |
| :--- | :--- | :--- | :--- |
| 新增 Compact 今日日课 `DailyLessonView` | 文件存在且已登记；`CompactRootWorkspaceView` 在 `case .daily` 创建 `DailyLessonHomeView`；默认 `compactTab = .daily` | 已落地 | 未能验证 |
| VStack 分离 Tab，避免内容与 Tab 重叠 | `CompactRootWorkspaceView.body` 为 `VStack { activeCompactTabContent; CompactDuolingoTabBar }`，内容区 `.clipped()` | 结构上 Tab 不再 overlay 在内容上 | 未能验证 |
| 仅当前 Tab 进入无障碍树 | Compact 用 `switch compactTab` 只挂当前页，不再 Keep-Alive 五页。Regular 仍 Keep-Alive，但 `KeepAliveVisibilityModifier` 对非活跃槽 `.accessibilityHidden(!isActive)`，侧栏另有 `SidebarAccessibilitySyncLeaf` | Compact 结构已改；Regular 有隐藏处理 | 未能验证 VoiceOver |
| 归约竖屏步进条与 Tab 重叠 | 归约 Compact 竖屏走 `compactPortraitStickyDockLayout`：`VStack` 上滚下 `compactSinglePrimaryDock`；根壳 Tab 在内容 VStack 之下 | 代码按「dock 在内容底部、Tab 在壳底部」分层 | 未能验证 |
| 归约横屏步进控件出屏 | `isPhoneLandscapeWorkbench` 走 `phoneLandscapeWorkbenchLayout`，底部同样钉 `compactSinglePrimaryDock(..., isLandscape: true)`；更窄横屏走 `narrowLandscapeFallbackLayout` | 代码有横屏专用布局 | 未能验证 |
| 归约 Compact 收敛为单主 CTA | `compactSinglePrimaryDock`：上一步 44pt + 一个 `DuolingoTactileButtonStyle` 主按钮 + overflow | 已落地 | 未能验证 |
| 图谱横屏 dock 被 Tab 压住 | 横屏全屏画布改为顶部瘦控件 + 画布；注释写明 slim landscape dock | 有对应分支 | 未能验证 |
| 图谱竖屏「详情」被 Tab 挡住 | `isCompactPortrait` 分支用 `VStack` 把画布与 dock 上下排列，注释写明详情 CTA 避开 Tab | 有对应分支 | 未能验证 |
| 图谱默认「今日相关」列表 | Compact 且未进全屏时渲染 `TypeclassCompactCuratedNodesView` | 已落地 | 未能验证 |
| Typed Holes Compact 主 CTA 收敛 | `TypedHolesWorkbenchView` 使用 `typed_holes_primary_next_cta` + `DuolingoTactileButtonStyle` | 已落地 | 未能验证 |
| 手机代码默认软换行 | 精读 `forceSingleLine` 初始 `false`；`CodePlateView.compactForceSingleLine` 初始 `false`；Hackage / 模式 Compact 默认 `usesWrappedLayout` | 已落地 | 未能验证 |
| 小节勾选 | `MonographSectionChecklistButton`、研读目标 Compact 勾选、进度文案「已完成 x/y 节」；状态在 `completedSectionKeys` | 已落地 | 未能验证 |
| 下一步建议卡 | `CompactNextStepTaskCard` 用于归约桥、工坊桥、图谱延伸 | 已落地 | 未能验证 |
| 完成庆祝 | 日课 `studioCelebrationOverlay`；精读测验/章完成；归约范式；Holes 通过 | 已落地 | 未能验证 |
| 涂鸦「手绘模式」被省略 | Compact 涂鸦切换可见文案为「手绘」「翻页」，并 `fixedSize`；完整无障碍标签仍为「手绘模式」 | 可见文案已缩短 | 未能验证 |
| Hackage 角标仍写「单行滚动」 | Compact 换行开关文案为「已换行」/「单行」 | 已落地 | 未能验证 |
| 目录搜索动画期间误点筛选芯片 | `StudioSearchTransitionGuard` + `ChapterSidebarView` 包裹搜索与芯片；芯片 `allowsHitTesting(!isDirectorySearchAnimating)` | 有防护代码 | 未能验证 |
| Widget 深链进入今日未完成任务 | Widget `dailyURL`；App `daily` 路由；`handleLaunchRequestIfNeeded` 打开 `firstUnfinishedStep` | 主路径已接；`card` 未用 | 未能验证 |

`SIMULATOR_TEST_ISSUES.md` 仍停留在 `b44d3eb` 的实测记录，**没有**一份基于 `aa41906` 的新模拟器报告。旧问题是否在真机上消失，本次不能确认。

---

## 5. 未注册文件、死代码、文档漂移

### 5.1 未注册文件

- 磁盘 45 个应用/Widget 源文件均出现在 `project.pbxproj`。
- `DailyLessonView.swift` 已注册。
- 等级：已核实。

### 5.2 死代码 / 主路径不可达

| 符号 | 情况 | 等级 |
| :--- | :--- | :--- |
| `FlashcardItem` | 模型留在 `CurriculumModels.swift`；主应用无解码、无复习 UI。闪卡只在 Widget 扩展的 `DailyFlashcard` | 已核实 |
| `DailyLessonHomeView` | 仅 Compact 根壳引用；Regular / 独立章节窗口不可达 | 已核实 |
| `DailyFlashcard.chapterURL` | Widget 已改用 `dailyURL`；`chapterURL` 仍保留 | 已核实（仍可能被预览或其他调用，未做全量引用穷尽） |
| README 设备形态 | `README.md` 仍写 `TARGETED_DEVICE_FAMILY = "2"`；`project.yml` 与 pbxproj 为 `"1,2"` | 已核实（文档漂移，不影响编译） |

未发现「磁盘有 Swift 文件但未加入 target」的情况。

### 5.3 编译风险（静态）

| 风险 | 依据 | 等级 |
| :--- | :--- | :--- |
| 无法在本环境编译 3210 行的 `DailyLessonView.swift` 及本轮改动的多文件 | 无 Swift 工具链 | 未能验证 |
| `StudioSearchTransitionGuard.body` 在 `content` 回调里直接改 `@State isSearchAnimating` | `StudioControlsComponents.swift` 约 1862–1868 行。SwiftUI 不允许在 view update 期间改 state，可能出运行时警告或丢更新 | 仅静态推断 |
| `DailyLessonSessionView.plan` 为启动时快照 | 见 §3.2 第 7 条 | 仅静态推断 |
| Phase 1 不含 `typeclass_graph` / `fp_patterns` | `CurriculumRepository.loadCoreDatasetsIfNeeded` 与 `ensureCoreSecondaryLoaded` | 已核实 |
| `triggerDailyLesson` 把 `preferredChapterId` 限制在 `1...20` | 与当前 20 章一致；若日后增章需同步 | 已核实 |
| 工程静态检查通过 | `verify_swift_project.py` | 已核实（静态） |

---

## 6. 日课内部功能是否自洽

| 行为 | 代码 | 结论 | 等级 |
| :--- | :--- | :--- | :--- |
| 无章节数据时显示加载占位 | `activePlan == nil` →「正在编排今日日课…」 | 有 | 已核实 |
| 今日任务 ID 稳定 | 阅读 `daily::reading::chN::sectionId`；练习/速查 `daily::practice::chN` / `daily::reference::chN` | 同一天同一章任务 ID 稳定 | 已核实 |
| 已完成阅读节当天保持不变 | `buildReadingTask` 若今日已完成某 reading task，继续用该 `sectionId` | 有 | 已核实 |
| 精读步可不答题就完成 | CTA 不检查 `isCheckSatisfied`，未通过时文案为「标记本节已读 · 进入下一步」 | 完成门槛松 | 已核实 |
| 归约步需点到最后一态 | `isAtNormalForm` 之后才 `onComplete` | 有门槛，但是逐步揭晓 | 已核实 |
| Typed Hole 需检验通过 | `holeSolved` 之后才继续 | 有门槛 | 已核实 |
| 速查可跳过且不记完成 | `onSkipToResult` 只 `advanceStep(to: .result)`，不 `markDailyTaskCompleted` | 结果页可显示未满 3 项 | 已核实 |
| 结果页可回补未完成步 | `resultTaskRow` → `onRevisitStep` | 有 | 已核实 |
| 换章只影响本次会话选择 | `selectedChapterOverride` 是 View `@State`，不持久化 | 杀进程后回到推荐章 | 已核实 |
| 日课进度最多留 14 天 | `prunedDailyCompletedTasks(..., maxDays: 14)` | 有裁剪，无 streak UI | 已核实 |

---

## 7. 总表：模块接通与主要缺陷

**已核实接通**

- 五工作室 + Compact 五 Tab（含今日）+ 速查枢纽 + Widget + 既有 URL 路由。
- 日课三步会话、结果页、与精读/归约/Holes/Hackage/模式的跳出跳转。
- 小节勾选、日课当日任务、庆祝 overlay 的代码路径。
- 声称的布局/换行/单 CTA/建议卡，在源码中都有对应实现。

**已核实仍在的功能缺陷**

- iPad Regular 没有今日日课入口。
- 日课测验不写 `solvedCheckpointIds`。
- 精读勾选与今日任务集不同步。
- 章完成与小节勾选不同步。
- Widget `card` 参数未消费；主应用无闪卡复习。
- 今日首页进图谱不带当日节点。
- 今日 Tab 不更新 `activeMode`。

**仅静态推断**

- 深链日课与 Phase 2 加载的竞态。
- 大屏 iPhone 横屏掉进 Regular 壳。
- 搜索 Guard 在 `body` 里改 state。
- 声称修复后的点击热区、横屏可视高度、VoiceOver。

**未能验证**

- 任何编译、安装、模拟器点击、横竖屏、Widget 实机轻点。

---

## 8. 审计结论

当前代码已经把「今日日课」接进 Compact 主壳，并把日课与精读、归约、Typed Holes、Hackage、模式之间的跳出跳转写进了明确的 store API。`DailyLessonView.swift` 已注册，静态工程检查与课程契约检查通过。

功能上还不能视为「修复完成且运行通过」：本环境没有编译，也没有模拟器复测；`SIMULATOR_TEST_ISSUES.md` 仍是旧基线。状态层仍有几处不同步（日课测验与检查点、精读勾选与今日任务、章完成与小节、Widget 卡片参数）。Regular 宽度下今日日课整段不可达。

若要关闭本审计中的「未能验证」项，需要在 macOS + Xcode 上执行一次 Debug 构建，并在 iPhone 模拟器上重跑：今日三步、Widget 深链、归约/图谱与 Tab 分层、横屏、代码换行、VoiceOver。
