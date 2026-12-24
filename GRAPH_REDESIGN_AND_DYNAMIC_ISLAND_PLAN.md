# 图谱重新设计与灵动岛方案

- 基线：`main` @ `181be8838446f1d1f83e81c6199c2f30e49fa3b5`
- 范围：只出方案，不改应用代码、工程文件或既有文档
- 日期：2026-12-24
- 本文依据当前仓库源码、离线 JSON，以及按 `TypeclassLayoutEngine` 复算的节点坐标。本轮**没有**在 iPhone / iPad 模拟器或真机上重新点验界面。凡写「模拟器看到裁切」均指任务给出的 `181be88` 实测结论；本轮用布局与相机公式独立核对了裁切成因。

---

## 0. 结论先说

图谱要改的是**手机上的空间模型**，不是再给现有 iPad 宽画布加一点边距。当前运行时画布约 **1382 × 848 pt**，节点固定 **156 × 56 pt**。Compact 竖屏为了让字可读，初始相机会把选中节点（默认 `Monad`）放到约 **0.92** 倍，于是 `Applicative` / `Alternative` 落到视口左侧之外，`Ord` / `Contravariant` 落到右侧之外。即便点「全景」，`computeFitScale` 又把缩放下限抬到 **0.40**，402 pt 宽的屏幕仍装不下整张图。

重新设计的主决定：

1. **iPhone Compact**：默认走「今日相关 + 五簇地图」；进入画布后一次只展开**一簇或一条学习脊柱**，节点按手机宽度重排，保证默认可读且左右节点完整可见。
2. **iPad Regular**：保留现有 28 节点 / 5 簇空间 DAG 与 GPU 画布，补上进度着色、选中谱系和详情层级；Split View 变窄时切到手机布局。
3. **灵动岛 / Live Activity**：只服务**正在进行的学习会话**（今日三步、到期复习）。桌面「每日概念」小组件继续做全天可翻转闪卡。仓库里目前**没有** ActivityKit、Live Activity 或灵动岛实现。

---

## 1. 现状（按当前代码）

### 1.1 图谱数据与布局

| 项 | 当前事实 | 出处 |
| :--- | :--- | :--- |
| 节点 / 边 / 簇 | **28** 节点、**34** 边、**5** 簇 | `HaskellLearning/Resources/Data/typeclass_graph.json` |
| 五簇 | `value-algebra`、`container-effect`、`mtl-effects`、`traversal-dual`、`generalised-morphism` | 同上 |
| 运行时布局 | `TypeclassLayoutEngine.compute` 按簇做 Sugiyama 分层，再拼成宽画布；JSON 里的 `x/y/width/height` **不参与**运行时排版 | `HaskellLearning/Models/CurriculumModels.swift` |
| 节点尺寸 | `nodeWidth = 156`，`nodeHeight = 56` | 同上 |
| 画布拼接 | `container-effect` 在左；`value-algebra` 与 `traversal-dual` 叠在右列；底行是 `mtl-effects` 与 `generalised-morphism` | 同上 `compute` |
| 本轮复算画布 | `canvasSize ≈ (1382, 848)` | 按上述引擎对当前 JSON 复算 |
| 缓存 | `TypeclassLayoutCache`，键为簇筛选 + 节点数 + 边数 | `CurriculumRepository.swift` |

本轮复算的关键世界坐标（ALL 筛选）：

| 节点 | 簇 | 世界矩形约值 |
| :--- | :--- | :--- |
| `Applicative` | `container-effect` | x=232–388，y=194–250 |
| `Alternative` | `container-effect` | x=232–388，y=308–364 |
| `Monad` | `container-effect` | x=412–568，y=308–364 |
| `Ord` | `value-algebra` | x=646–802，y=194–250 |
| `Contravariant` | `traversal-dual` | x=646–802，y=354–410 |
| 最右节点 `Bifoldable` / `Comonad` | 右列 | maxX ≈ 1330 |

`traversal-dual` 一层放下 4 个节点，簇宽被撑到约 **724 pt**，是整图变宽的主要来源之一。

### 1.2 导航、选中与详情

- Compact（iPhone / 窄宽度）：`RootShellView` 用五 Tab，图谱在「图谱」Tab。`TypeclassDetailView` 默认先显示 `TypeclassCompactCuratedNodesView`（「今日相关类型类」，3–4 个节点），点「进入全屏图谱」才把 `showFullscreenGraphCanvas` 设为 true。
- Regular（iPad）：`NavigationSplitView` 侧栏 + 全幅 GPU 画布；底部是悬浮标本卡 + 相机胶囊（缩小 / 放大 / 聚焦 / 全景）。
- 选中：点节点写入 `store.selectedTypeclassId`，相机按需 `focusNode`。详情走 `TypeclassSpecimenSheetHost`（中等 / 大 detent）。
- 跨模块：精读符号卡、Hackage、实战模式可通过 `store.jumpToTypeclass(_:)` 进入图谱；URL `haskelllearning://typeclass/<id>` 已在 `HaskellLearningApp.handleIncomingURL` 处理。
- 进度：侧栏 Typed Holes 行会读 `store.solvedTypedHoleIds`。图谱节点本身**没有**按章节完成或闪卡掌握度着色。`completedChapterIds`、`completedSectionKeys`、`flashcardReviewRecords`、`currentStudyStreakDays` 已在 `AppStateStore` 中。

### 1.3 相机与裁切相关实现

`TypeclassGPUGraphEngine.swift`：

- 画布宿主 `clipsToBounds = true`；`TypeclassGraphStageView` 再套 `.clipped()`。节点画出视口就会被切掉。
- Compact 竖屏（`size.width < 600`）初始相机 **不是全景**，而是对准 `selectedNodeId` / `Monad` / `Functor`，缩放约 **0.92**。注释写明这是为了避免整图缩到约 47% 后不可读。
- 「全景」走 `fitToViewport` → `computeFitScale`。公式会把结果夹在 **0.40 … 1.24**。
- Compact 竖屏 dock 指标仍按「底部浮层占 186 pt」计算 `usableCenter` / `dockSafeRect`。但 `TypeclassGraphView` 的 Compact 竖屏全屏画布已经改成 **VStack：画布在上、dock 在下**，底部 inset 被重复计算。这会把可用中心上移，但不改变「0.92 对准 Monad 时左右出屏」这一主因。

### 1.4 裁切成因（本轮公式核对）

任务给出的 `181be88` 模拟器结论：类型类图谱左侧仍裁切 `Applicative` / `Alternative`，右侧仍裁切 `Ord` / `Contra`（对应数据里的 `Contravariant`）。本轮未重跑模拟器，下面是代码与复算坐标的解释。

以 Compact 竖屏、视口宽 402 pt、缩放 0.92、焦点 `Monad` 为例：

- `Monad` 中心约 x=490。对准视口中心后，内容偏移约 250 pt。
- `Applicative` / `Alternative` 屏幕 x 约 **-36 … 107**，左缘出屏。
- `Ord` / `Contravariant` 屏幕 x 约 **344 … 488**，右缘出屏。
- 节点屏幕宽度约 156 × 0.92 ≈ **144 pt**，402 pt 宽的屏幕横向只能完整放下大约两个节点，而 `Monad` 左右各还有一列。

「全景」也解决不了整图：

- 402 pt 宽时，原始适配比例约 `382 / 1382 ≈ 0.276`，被抬到 **0.40**。
- 缩放后画布宽约 **553 pt**，仍宽于 402 pt 视口。复算里最左 `MonadPlus`、最右 `Bifoldable` 仍会出屏。
- 节点屏幕尺寸约 62 × 22 pt，标签不可读。所以「先全景再自己捏合」不能当作手机主路径。

iPad Regular 本轮未做模拟器复测。按同一套公式，834 × 1194 竖屏适配比例约 **0.59**，1194 × 834 横屏约 **0.84**，整图可以落入可用区域。iPad 上的问题更可能是节点偏小、进度不可见，以及 Split View 变窄后重新掉进 Compact 逻辑。这些 iPad 观感本轮标为**未验证**。

仓库内较旧的 `SIMULATOR_TEST_ISSUES.md` 基线是 `b44d3eb`，记录的是 dock / Tab 遮挡，**没有**写下 `Applicative` / `Ord` 左右裁切。不能用那份旧记录否定 `181be88` 的新结论。

### 1.5 今日日课、复习、连续学习

- Compact 默认 Tab 是「今日」。`DailyLessonHomeView` 展示三步进度（精读 / 练习 / 速查）、连续学习天数、到期复习入口。
- 三步定义在 `DailyLessonStep`：`reading` → `practice` → `reference` → `result`。练习在短归约与 Typed Hole 之间切换。
- 复习在应用内 `DailyReviewView`：到期闪卡 + 未掌握检查点。间隔为记住后 1 / 3 / 7 / 14 天。
- 连续学习只记日期键，`recordStudyActivity` / `currentStudyStreakDays`，无 XP。
- 深链：`haskelllearning://daily?chapter=&card=` 会 `triggerDailyLesson`。当前 **没有** `haskelllearning://review` 路由。

### 1.6 小组件与灵动岛

当前已实现：

- 扩展目标 `HaskellLearningWidgetExtension`，Bundle 只注册 `DailyHaskellCardWidget`。
- 尺寸：`.systemSmall` / `.systemMedium` / `.systemLarge` / `.accessoryRectangular`。
- 64 张闪卡，`DailyCardStore` 以 stride 23 做每日轮换；支持 `FlipDailyCardIntent`、`CycleDailyCardIntent`。
- 轻点走 `haskelllearning://daily?chapter=<id>&card=<id>`。`README.md` 仍写轻点进入章节，与当前 `DailyFlashcard.dailyURL` **不一致**；以代码为准。
- 交互状态写在 `UserDefaults.standard`，注释写明 **no App Group required**。主应用与扩展默认不共享进度字典。
- `HaskellLearning/Info.plist` 与 Widget `Info.plist` **没有** `NSSupportsLiveActivities`。
- 全仓库检索不到 `ActivityKit`、`ActivityConfiguration`、`LiveActivity`。

因此：桌面 / 锁屏小组件已经存在；灵动岛与 Live Activity 要从零加。iPad **没有**灵动岛硬件，Live Activity 在 iPad 上只会走锁屏 / 横幅，这一点按 Apple 平台能力陈述，本轮未在 iPad 上实测。

---

## 2. 图谱重新设计

### 2.1 设计目标

学习者打开「图谱」时，应立刻知道三件事：今天该看哪几个类型类、它们处在哪条超类链上、自己已经掌握到哪。手机上要能完整点到 `Applicative`、`Alternative`、`Ord`、`Contravariant`，而不是先看到被切掉的半个节点。

保留：

- 28 节点教学内容、5 簇、超类边与概念边
- GPU 三层画布、Typed Holes、标本详情 sheet
- 现有深链 `haskelllearning://typeclass/<id>`
- iPad 上的空间全图

改掉：

- 把 iPad 宽画布直接缩进 402 pt 屏幕
- Compact 初始 0.92 裁切左右邻接节点
- 「全景」名不副实（0.40 下限仍裁切）
- 图谱与学习进度脱节

### 2.2 信息架构：三层，而不是一张永远缩小的大图

```text
第 1 层  今日地图（Compact 默认，Regular 可作侧栏摘要）
         今日相关 3–4 节点 + 五簇入口 + 进度点

第 2 层  簇画布 / 脊柱画布（真正看图的地方）
         一次只排当前簇，或 Functor→Applicative→Monad 脊柱

第 3 层  节点详情
         现有标本 sheet：定律、实例、章节、Hackage、Typed Hole
```

Compact 继续保留「今日相关」列表，因为它已经按 `activeChapterId` 取节点，并在不足时回退到 `Functor` / `Applicative` / `Monad` / `Foldable`。重新设计时把它升级为第 1 层，而不是删掉。

第 2 层的默认镜头：

| 场景 | 默认画布 | 初始相机 |
| :--- | :--- | :--- |
| 从今日相关进入 | 该节点所属簇 | 适配整簇，选中节点居中且完整可见 |
| 从章节 / Hackage 深链进入 | 目标节点所属簇 | 同上 |
| 学习者点「脊柱」 | `Functor` `Applicative` `Alternative` `Monad` `MonadPlus` 等效应脊柱 | 适配脊柱包围盒 |
| 学习者点「全图」 | 仅 iPad Regular，或手机上的五簇缩略地图 | 整图或五簇卡片，节点名仍可读 |

### 2.3 布局：按屏幕家族分两套坐标

**手机布局（Compact，宽 < 600）**

- 新增 `TypeclassLayoutEngine` 的 Compact 配置，或并列一个 `TypeclassPhoneLayoutEngine`。不要复用 1382 pt 的 ALL 画布。
- 单簇画布目标宽度 ≤ 视口宽减 24 pt。节点可改为约 **132 × 52**，或保持 156 宽但每层最多 2 个节点。
- `traversal-dual` 现在一层 4 节点，手机上必须折成 2×2，否则单簇也会超宽。
- `container-effect` 保持自上而下的脊柱：`Functor` → `Applicative` → `Alternative | Monad` → 下层。这样 `Applicative` / `Alternative` 与 `Monad` 的左右关系变成上下或同层近邻，不再靠 0.92 裁切来「看清当前节点」。
- `Ord` 留在 `value-algebra`，`Contravariant` 留在 `traversal-dual`。它们只在打开对应簇或全图缩略时出现，不再作为 `Monad` 镜头的左右邻居被切掉。
- 概念边默认在簇内显示；跨簇概念边改成详情里的「关联」跳转，避免为了画长边再次拉宽画布。

**iPad 布局（Regular，宽 ≥ 600）**

- 继续使用当前五簇空间 DAG 与 `TypeclassGPUGraphEngine`。
- 全景适配保持按真实 `min(sx, sy)` 计算；Regular 上不必再靠 0.40 下限。
- 侧栏保留搜索、簇筛选、节点列表。选中后画布高亮祖先 / 后代 / 同伴，这一行为已有，予以保留。
- 节点增加一枚克制的进度标记：对应章节已完成、相关 Typed Hole 已解、或今日日课相关。不要做 XP 或勋章。

**宽度切换**

- `stageWidth < 600` 或 `horizontalSizeClass == .compact` 走手机布局。
- iPad Split View / Slide Over 变窄时重算布局并重新 fit，避免沿用 Regular 的 1382 pt 画布。

### 2.4 节点如何放进 iPhone 与 iPad

验收用的几何约束（实现时按真实安全区测量，下列为设计预算）：

| 设备 | 画布预算 | 节点策略 |
| :--- | :--- | :--- |
| iPhone 竖屏约 402 pt 宽 | 画布宽 ≤ 378 pt；dock 在画布下方，不再假装浮在画布上 | 默认整簇可见；节点标题完整；左右各留 ≥ 12 pt |
| iPhone 横屏约 874 × 402 | 画布吃满扣除顶栏与底 Tab 后的高度 | 单簇或脊柱；禁止再出现「字小到要猜」的 0.40 全图 |
| iPad 竖屏 / 横屏 Regular | 继续全幅空间图 | 28 节点同时可见；选中节点 ≥ 44 pt 点按热区 |
| iPad 窄分屏 | 与 iPhone 相同的簇画布 | 不把 Regular 全图硬塞进窄栏 |

点按热区继续遵守现有 `EditorialMetrics.minTapTarget`（44 pt）。若视觉节点小于 44 pt，热区向外扩，但不得让相邻热区重叠到误选。

### 2.5 导航

Compact：

1. 「图谱」Tab → 第 1 层今日地图。
2. 点节点 → 选中并打开详情 sheet；同时提供「在簇中查看」。
3. 点簇芯片 → 第 2 层该簇画布。
4. 画布内点节点 → 更新标本条；点「详情」打开现有 sheet。
5. 「返回」回到第 1 层，保留上次簇与选中节点。
6. 「Typed Holes」仍用现有子模式切换，不塞进画布手势。

Regular：

- 保持侧栏点选 + 画布聚焦。
- 增加与 Compact 相同的五簇芯片，便于从 `Ord` 跳到 `Contravariant` 而不靠在大图上寻找。
- 从精读「在图谱中定位」进入时，Regular 聚焦该节点；Compact 打开对应簇并选中该节点。

深链保持 `haskelllearning://typeclass/<id>`。实现簇画布后，深链应落到「目标簇 + 选中节点」，避免再走 0.92 裁切镜头。

### 2.6 选中与详情

- 单击：选中，更新标本条 / 侧栏，必要时把节点移入安全区。现有 `nudgeCameraIfNodeClipped` 可留作 Regular 的补救，Compact 上应靠布局保证默认不裁切。
- 双击或「详情」：打开现有 `TypeclassSpecimenSheetView`。sheet 继续提供章节、Hackage、模式、Typed Hole 跳转。
- 详情打开时，Compact 画布可保持选中高亮；不要再让详情按钮被 Tab 挡住。`181be88` 之前的旧模拟器记录提过「详情」被挡，当前 Compact 竖屏已把 dock 放到画布下方；本轮未复测，标为**未验证**。
- VoiceOver：节点读出名称、簇、超类、进度状态。Keep-Alive 离屏页的无障碍树问题旧记录标为未实测，本方案不把它写成已修复。

### 2.7 与学习进度的关系

图谱要从「一张静态代数海报」变成「今天学到哪」的地图。数据都已在 `AppStateStore` / JSON 里，缺的是映射到节点。

建议的节点状态（只显示一种主状态，避免徽章堆叠）：

| 状态 | 判定 | 视觉 |
| :--- | :--- | :--- |
| 今日相关 | 节点 `chapterId` 等于今日日课章节，或落在今日相关列表 | 靛蓝描边 |
| 已读章节 | `completedChapterIds` 含该 `chapterId`，或该章小节完成达到约定阈值 | 浅玉色点 |
| 已推导 | 该类型类关联的 Typed Hole 均在 `solvedTypedHoleIds` | 小勾 |
| 待复习 | 该章闪卡 `dueFlashcardCount` > 0 | 详情里给「去复习」，节点上最多一枚小点 |
| 未开始 | 以上皆否 | 默认中性节点 |

规则：

- 进度只反映已有学习记录，不新增一套图谱专用分数。
- 今日日课完成某章后，回到图谱应能看到对应节点状态变化。
- 从节点详情可跳到对应章节精读、相关 Typed Hole、到期复习。
- 连续学习天数留在「今日」页和灵动岛，不画进每个图谱节点。

### 2.8 明确不采用的做法

- 只把 ALL 画布左右各加几十 pt 边距。裁切来自镜头与画布宽度，边距解决不了。
- 把 Compact 初始缩放降到能看见左右节点、但字号不可读。
- 在手机上继续用 0.40 下限冒充全景。
- 为了手机重排而改 JSON 教学内容或删节点。

---

## 3. 灵动岛与 Live Activity

### 3.1 产品分工

| 表面 | 职责 | 停留时间 |
| :--- | :--- | :--- |
| 桌面 / 锁屏小组件 `DailyHaskellCardWidget` | 全天一张可翻转概念卡，可换卡 | 整天，午夜换卡 |
| Live Activity（有岛的 iPhone 上即灵动岛） | 当前这场学习还剩哪一步、点回去继续 | 一场日课或一场复习，结束后收起 |
| 应用内「今日」页 | 完整三步、连续天数、复习列表 | 打开应用时 |

灵动岛不承担：图谱浏览、Hackage 检索、归约逐步动画、闪卡正文阅读。那些界面需要的宽度和交互，岛上放不下。

### 3.2 哪些学习时刻进入灵动岛

只做两种 Live Activity，同一时间最多一个。

**A. 今日日课（主路径）**

启动时机：学习者在 `DailyLessonHomeView` 点「开始今日日课」，或经 `haskelllearning://daily` 进入未完成日课。

更新时机：完成精读步、练习步、速查步；进入结果页。

结束时机：三步完成并看到结果页后，保留约 15–30 分钟的「今日已完成」再结束；或学习者明确结束日课。跨过本地午夜则结束，避免隔夜残留。

内容来自现有状态：当前章节、`DailyLessonStep`、当日已完成任务数 / 3、`currentStudyStreakDays`。

**B. 到期复习（次路径）**

启动时机：从今日页进入 `DailyReviewView`，且到期闪卡或未掌握检查点数量 > 0。

更新时机：每提交一张闪卡或一个检查点。

结束时机：本轮复习队列清空，或学习者离开复习超过约定空闲时间。

若日课 Activity 仍在，复习开始时先结束或降级日课 Activity，避免岛上叠两条。

**不自动常驻的时刻**

- 仅因为「今天还没学」就在岛上挂一整天。那是小组件和今日页的事。
- 连续学习天数单独做一条常驻 Activity。天数可附在日课 Activity 的展开态里。
- 图谱探索、单次 Hackage 查询。

可选的轻量提醒（第二期，默认不做）：若当日 20:00 仍未 `hasStudiedToday`，且系统允许，发一条短 Live Activity「今日日课未完成」。必须可在设置里关闭。本轮不把它列入第一期验收。

### 3.3 紧凑、展开、最小三种呈现

遵循 ActivityKit 的 compact leading / compact trailing / minimal / expanded。文案用短中文，避免在岛上放代码块。

**今日日课**

| 呈现 | Leading | Trailing | 展开后 |
| :--- | :--- | :--- | :--- |
| Compact | `λ` + 当前步短名（精读 / 练习 / 速查） | `1/3` 这类进度 | — |
| Minimal | `λ` 或进度环 | — | — |
| Expanded | 第 N 章标题 | 三步进度条 | 当前步一句任务、连续天数、主按钮「继续」 |

**到期复习**

| 呈现 | Leading | Trailing | 展开后 |
| :--- | :--- | :--- | :--- |
| Compact | 复习图标 | 剩余张数，如 `5` | — |
| Minimal | 剩余张数 | — | — |
| Expanded | 「概念复习」 | 闪卡 / 检查点剩余 | 当前卡正面标题（一行截断）、按钮「继续复习」 |

锁屏 Live Activity 用同一套 `ContentState`，布局改成矩形卡片，不假设有岛。

Reduce Motion 时不做进度环动画，只改数字。高对比度沿用现有 `柔白` / `墨夜` 与 Studio Indigo，不引入新的庆祝动效。仓库的 Lottie 规范已把 WidgetKit 列为静态禁区；Live Activity 同样保持静态或系统允许的极短过渡。

### 3.4 深链

点按 Live Activity 必须回到对应学习现场，而不是只打开应用首页。

| 来源 | URL | 现有处理 |
| :--- | :--- | :--- |
| 日课 Activity | `haskelllearning://daily?source=liveactivity` | `daily` 路由已存在；需让 Compact 根壳切到「今日」Tab。当前 `triggerDailyLesson` 会把 `activeMode` 设为 `.reader`，Compact 观察者会因此切 Tab，实现时要核对最终落点是日课页还是精读页 |
| 日课某一步 | `haskelllearning://daily?source=liveactivity&step=practice` | **新查询参数**，现有路由会忽略未知 query，需补解析 |
| 复习 Activity | `haskelllearning://review?source=liveactivity` | **新路由**，现在会落到 `default: break` |
| 小组件 | 继续 `haskelllearning://daily?chapter=&card=` | 已实现 |

`source=liveactivity` 只用于统计与返回路径，不改变教学内容。

### 3.5 与现有桌面小组件的关系

- 小组件继续用 `DailyCardStore` 的每日轮换，不改成进度条。
- Live Activity 不显示闪卡背面长文。需要看概念时，仍点小组件进日课，或在应用内复习。
- 第一期 Live Activity 的 `ContentState` 由主应用在会话中 `Activity.update` 推送，**不必**先上 App Group。
- 若第二期要让小组件显示「今日 1/3」或到期张数，必须新增 App Group，并把 `AppStateStore` 的日课 / 复习摘要写成扩展可读的快照。当前小组件与主应用的 `UserDefaults.standard` 互不相通，不能假装已经共享连续天数。
- Widget Bundle 在现有 `DailyHaskellCardWidget` 之外增加 Live Activity 配置；桌面三种尺寸与锁屏矩形卡保持不变。

### 3.6 设备与系统约束

| 约束 | 方案含义 |
| :--- | :--- |
| 部署目标 iOS 17.0 | 可用 ActivityKit Live Activity |
| 灵动岛 | 仅部分 iPhone。无岛 iPhone 走锁屏 Live Activity |
| iPad | 无灵动岛。可做锁屏 Live Activity，但第一期以 iPhone 日课 / 复习为主；iPad 是否默认开启标为待产品确认 |
| `Info.plist` | 主应用需 `NSSupportsLiveActivities = YES`；若要频繁更新再评估 `NSSupportsLiveActivitiesFrequentUpdates` |
| 扩展 | Live Activity UI 放在 WidgetKit 扩展，Bundle 同时列出 Widget 与 Activity |
| 启动限制 | 必须由前台应用启动；后台刷新不能凭空创建一场日课 Activity |
| 数量与时长 | 系统会限制同时存在的 Activity 与展示时长，所以必须在完成或午夜结束 |
| 权限 | Live Activity 有系统开关；关闭时应用内日课流程保持原样 |
| 模拟器 | 可用带岛的 iPhone 模拟器看 Compact / Expanded，本轮未跑，标为未验证 |

### 3.7 实现提纲（仍不在本次提交中编码）

1. 新增共享模型 `StudySessionAttributes` / `ContentState`：会话种类（daily / review）、章节、步骤、完成数、剩余复习数、连续天数、深链。
2. 主应用增加 `StudySessionActivityController`：开始、更新、结束；监听日课步完成与复习提交。
3. Widget 扩展增加 Live Activity 的 Lock Screen 与 Dynamic Island UI。
4. `HaskellLearningApp.handleIncomingURL` 增加 `review` 路由与 `step` 参数。
5. Compact `RootModeSyncObserver` 保证从 Live Activity 回来时落在今日或复习，而不是停在上一次的图谱 Tab。
6. `project.yml` 与 `scripts/generate_xcodeproj.py` 同步 Info.plist 键、ActivityKit 链接、扩展源文件。
7. 设置页增加「学习进行时显示在灵动岛 / 锁屏」开关，默认开。

`AppStateStore` 继续作为进度真源。Activity 只是投影，不在扩展里重算间隔重复。

---

## 4. 实施顺序

本次提交只落方案。后续若开工，建议按依赖顺序，而不是先改相机常数。

1. **布局分家**：为 Compact 增加簇级 / 脊柱级布局；Regular 继续用现有 ALL 布局。先让 `Applicative`、`Alternative`、`Ord`、`Contravariant` 在各自默认画布上完整可见。
2. **Compact 信息架构**：今日地图 → 簇画布 → 详情。改初始相机为「适配当前簇」，并让「全景」等于当前画布真实适配。
3. **进度映射**：把章节完成、Typed Hole、今日相关画到节点与今日地图。
4. **Regular 打磨**：簇芯片、进度点、窄分屏切到 Compact 布局。
5. **Live Activity 骨架**：plist、Bundle、日课 Activity、深链回今日。
6. **复习 Activity 与开关**：复习路由、互斥、设置项。
7. **可选**：App Group + 小组件显示今日进度。不阻塞前六步。

图谱第 1–4 步与灵动岛第 5–6 步可并行，但深链与 Compact Tab 落点要一起验收。

---

## 5. 验收

下列条目供后续实现后检查。本轮**没有**执行这些界面验收。

### 5.1 图谱

- Compact 竖屏进入默认簇画布后，`Applicative`、`Alternative`、`Ord`、`Contravariant` 的标题与卡片左右边缘都在屏幕内，无需先平移。
- 从今日相关点进 `Monad` 时，同一脊柱上的 `Applicative` / `Alternative` 完整可见或可通过一次明确的簇内滚动到达，不再只露出被裁切的边。
- 「全景」后当前画布全部节点可见，缩放不再被 0.40 下限卡在裁切状态。
- iPhone 横屏可完成点选、详情、返回列表；底 Tab 不挡住主按钮。
- iPad Regular 仍能看到 28 节点全图；点选后谱系高亮与详情 sheet 仍可用。
- iPad 窄分屏改走簇画布，不出现左右裁切。
- 深链 `haskelllearning://typeclass/Ord` 与 `.../Contravariant` 落到对应簇并选中节点。
- 完成对应章节或 Typed Hole 后，节点进度状态更新。
- 详情可跳到章节、Hackage、Typed Hole。

### 5.2 灵动岛 / Live Activity

- 开始今日日课后，带岛 iPhone 出现 Compact 进度；展开可见当前步与「继续」。
- 完成一步后岛上数字从 `0/3` 递增；三步完成后进入完成态并最终结束。
- 点按 Activity 回到今日日课当前步，而不是无关 Tab。
- 开始复习后岛上显示剩余数量；点按进入 `DailyReviewView`。
- 日课与复习不同时占用两条 Activity。
- 关闭系统 Live Activity 或应用内开关后，日课与复习仍可在应用内完成。
- 现有每日概念小组件的翻转、换卡、深链行为保持不变。
- 无岛设备与 iPad 不出现「必须有灵动岛才能学」的路径。

### 5.3 本轮已核对与未验证

已核对（源码 / JSON / 布局复算）：

- 28 节点、5 簇、运行时 Sugiyama 宽画布
- Compact 初始 0.92 对准 `Monad` 时，左右邻接节点的出屏方向与任务所述一致
- 全景 0.40 下限导致 402 pt 宽无法装下 1382 pt 画布
- 无 ActivityKit / Live Activity / `NSSupportsLiveActivities`
- 小组件四尺寸、日课深链、无 App Group

未验证：

- 本轮未在 `181be88` 模拟器或真机上重新截取裁切画面
- iPad Regular / Split View 上的实际节点可读性
- 当前 Compact「详情」是否仍被 Tab 遮挡
- 灵动岛在 iOS 27 模拟器或真机上的实际尺寸与点按
- VoiceOver、真机触感、小组件在 iPhone 主屏上的实际排版

---

## 6. 主要改动面（供后续实现，本次不改）

| 区域 | 文件 |
| :--- | :--- |
| 布局 | `HaskellLearning/Models/CurriculumModels.swift`，必要时 `CurriculumRepository.swift` 的布局缓存键 |
| 画布与相机 | `HaskellLearning/Features/Typeclass/TypeclassGPUGraphEngine.swift` |
| Compact / Regular 结构 | `HaskellLearning/Features/Typeclass/TypeclassGraphView.swift`、`TypeclassDockAndSheetViews.swift` |
| 进度 | `HaskellLearning/Models/AppStateStore.swift` |
| 根导航与深链 | `HaskellLearning/App/RootShellView.swift`、`HaskellLearningApp.swift` |
| 日课 / 复习 | `HaskellLearning/Features/Daily/DailyLessonView.swift`、`DailyReviewView.swift` |
| 灵动岛 | 新建 Activity 模型与 UI；改 `HaskellLearningWidgetBundle.swift`、两端 `Info.plist`、`project.yml`、`scripts/generate_xcodeproj.py` |
| 小组件 | 第一期保持 `DailyHaskellCardWidget.swift`、`DailyCardStore.swift` 职责不变 |
