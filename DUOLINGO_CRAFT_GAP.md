# 学习体验差距：对照 Duolingo 与 Craft

- **基线**：`main@aa4190628a2bc902724dd031a9239cb551732aa4`
- **对照文档**：`DUOLINGO_CRAFT_UX_EVALUATION.md`（基于 `b44d3eb`，偏界面 / UI / 布局）
- **本文范围**：学习内容与学习闭环——日课路径、练习与反馈、进度与连续学习、复习、内容切片、阅读体验、完成与结果页
- **核实方式**：对照当前代码与离线课程数据；本次未在模拟器或真机上重跑学习流程
- **日期**：2026-12-24

上一份评估提出的「今日入口、小节切片、下一步建议卡、结果页」在 Compact（iPhone 宽度）上已经落地为可走通的日课壳。本文回答的是：这条壳距离 Duolingo 的日课节奏、以及 Craft 的阅读闭环，还差哪些**学习行为**。

---

## 0. 当前系统已经具备的学习资产

离线课程本身并不薄。`scripts/verify_curriculum_contracts.py` 与 JSON 清点结果：

| 资产 | 数量 | 主要落点 |
| :--- | ---: | :--- |
| 精读章节 / 小节 | 20 章 / 92 节 | `chapters.json`，`ChapterReaderView` |
| 随堂测验 / 精练习题 | 60 / 58 | 每章 3 道测验；习题 2–3 道 |
| 归约场景 / 变体 / 步骤 | 18 / 36 / 198 | `ReductionStepperView` |
| 类型类节点 / Typed Holes | 28 / 20 | `TypeclassGraphView` / `TypedHolesWorkbenchView` |
| Hackage 精选签名 | 62 | `HackageExplorerView` |
| 实战模式 | 20 | `PatternsCheatsheetView` |
| 概念闪卡 | 64 | 仅 WidgetKit：`DailyHaskellCardWidget` |
| 章节标称阅读时长 | 合计 501 分钟 | `chapters.json` 的 `readingMinutes` |

差距主要在**把这些资产编成可日更、可复习、可跨日累积的学习闭环**，而不是缺章节正文。

状态口径：

- **已实现**：当前代码有对应入口、数据与完成态，Compact 主路径可走到。
- **部分实现**：有壳或有局部能力，但覆盖面、掌握判定、跨模块同步或设备形态不完整。
- **缺失**：代码与数据中找不到对应学习行为。

---

## 1. 对照 Duolingo：日课节奏与掌握闭环

Duolingo 的学习体验核心是：打开即今日任务 → 短切片阅读/讲解 → 必须作答的练习 → 即时对错反馈 → 结果页 → 明日再来，并用复习把旧知识拉回。下面按闭环环节对照。

### 1.1 日课路径

| 能力 | 状态 | 依据 |
| :--- | :--- | :--- |
| Compact 默认进入「今日」 | 已实现 | `RootShellView` 中 `@State compactTab = .daily`；Tab 含 `今日 / 精读 / 归约 / 图谱 / 速查` |
| 今日三步路径（精读切片 → 微练习 → 速查卡） | 已实现 | `DailyLessonHomeView.todayPathSection`；`DailyLessonPlan` 固定 3 个 `taskId` |
| 5–8 分钟会话壳 | 已实现 | 首页文案「今日微课 · 约 5–8 分钟」；会话为 `DailyLessonSessionView` 全屏 |
| 未完成任务续做 | 已实现 | `DailyLessonPlan.firstUnfinishedStep`；主 CTA「继续未完成任务」 |
| Widget 深链进入今日未完成步 | 部分实现 | Widget 使用 `dailyURL` → `haskelllearning://daily?chapter=&card=`；`HaskellLearningApp` 的 `daily` 路由会 `triggerDailyLesson`。`card` 参数未被读取 |
| iPad Regular 日课入口 | 缺失 | `DailyLessonHomeView` 只挂在 `CompactRootWorkspaceView`；Regular 仍是五工作区 `NavigationSplitView` |
| 技能树 / 单元解锁 / 线性课程地图 | 缺失 | 仅有 20 章色点矩阵 `DailyChapterMasteryMatrixView`，章节可任意跳，无锁定与单元目标 |
| 按掌握度自适应选题 | 缺失 | 章节选择优先「当前章未完成小节」，练习按 `(chapter.id + daySeed)` 轮换，不根据错题或薄弱点 |

**差距判断**：Compact 上「今天学什么」已经从并列工作室收成一条三步路径，这是相对 `b44d3eb` 最大的闭环进展。距离 Duolingo 仍差两层：Regular/iPad 没有同一条日课；路径也还不是「课程地图 + 掌握门槛」，而是「今天从当前章切一节」。

量化依据：日课覆盖 1/92 节约 1.1% 的当日正文；三步任务相对 Duolingo 一课多题，题量是 1 道随堂检验 + 1 道归约或 1 道 Typed Hole。内容深度足够做参考书，单日提取练习密度低于 Duolingo。

### 1.2 练习与反馈

| 能力 | 状态 | 依据 |
| :--- | :--- | :--- |
| 日课内随堂选择 + 对错色 + 短反馈 + 折叠解析 | 已实现 | `DailyReadingStepView.takeawayCheckCard`；`CompactInlineFeedbackCallout` |
| 日课 Typed Hole：选候选 → 检验 → 对错反馈 | 已实现 | `DailyPracticeStepView.typedHolePrimaryCTA`；通过后才允许「继续」 |
| 日课短归约：单 CTA 逐步推进到范式 | 部分实现 | `reductionPrimaryCTA` 逐步点「下一步归约」；表达式、规则、解说可见。这是观察步进，不是先预测再揭晓 |
| 完整归约实验室的预测挑战 | 已实现（工作室，非日课默认） | `ReductionStepperView` 的 `isPredictModeActive` / `predictionDeckView`；日课内联归约未接入预测 |
| 完整精读测验：答对才记检查点 | 已实现 | `MonographQuizBlockView.handleOptionTap` 仅在 `option.id == quiz.correctIndex` 时 `markCheckpointSolved` |
| 日课测验写入章节检查点 | 缺失 | 日课只 `recordQuizAnswer`，不调用 `markCheckpointSolved` |
| 精读 58 道交互习题进入日课 | 缺失 | 习题由 `ChapterPreparationEngine` 编入章节正文；`DailyLessonPlan.buildReadingTask` 只取小节正文、一块代码、一道章级测验 |
| 错题重练 / 心形或生命值 / 即时重试队列 | 缺失 | 答错可改选；没有「本课错题再出一次」 |
| 练习必须通过才能完成该步 | 部分实现 | Typed Hole 需答对；归约需点到范式；精读步 CTA 在未答对时仍显示「标记本节已读 · 进入下一步」并直接 `onComplete` |

**差距判断**：反馈组件已经接近 Duolingo 的「短句 + 为什么折叠」。掌握门槛不一致：Typed Hole 卡住未通过者，精读切片允许跳过检验。日课归约偏演示，完整实验室才有预测。58 道习题和预测挑战留在工作室，没有编进每日提取练习。

### 1.3 进度与连续学习

| 能力 | 状态 | 依据 |
| :--- | :--- | :--- |
| 今日 3 项环形/条形进度 | 已实现 | `todayProgressCard` 显示 `completedCount/3`；`DailyProgressPillBar` |
| 20 章掌握色点 | 已实现 | `DailyChapterMasteryMatrixView`：完成 / 进行中 / 收藏 |
| 小节勾选与阅读进度文案 | 已实现 | Compact 精读 `MonographSectionChecklistButton`；顶栏「已完成 x/y 节」 |
| 日课完成写入当日任务集 | 已实现 | `AppStateStore.markDailyTaskCompleted`；按 `yyyy-MM-dd` 持久化 |
| 跨日连续学习（streak） | 缺失 | 日课矩阵注释写明 Zero Streaks；`dailyCompletedTasksByDate` 只保留 14 天，且无连续天数计算 |
| XP / 每日目标分钟 / 联赛 | 缺失（产品上刻意不做 XP） | `AppStateStore` 忽略旧成就键；上一份评估也写明不恢复 XP 主驱动 |
| 章节完成由小节自动汇总 | 缺失 | 「标记本章已精读」是页脚手动开关 `toggleChapterCompleted`，与 `completedSectionKeys` 无自动同步 |
| 日课进度与精读勾选双向同步 | 部分实现 | 日课完成精读会 `markSectionCompleted`；在精读里勾选小节不会回写 `daily::reading::...` |

**差距判断**：当日进度可视化已经够用。连续学习几乎空白：没有 streak、没有「昨天未完成」、没有 14 天以外的日历。章节「已精读」仍靠手动标记，92 个小节勾选不会自动点亮章完成。Duolingo 的习惯回路（连续天数、今日目标、明日提醒）目前只剩 Widget 概念卡，而且 Widget 打开的是日课章节，不是闪卡本身。

### 1.4 复习

| 能力 | 状态 | 依据 |
| :--- | :--- | :--- |
| 桌面/锁屏每日概念卡 | 已实现（系统 Widget） | 64 张 `flashcards.json`；`DailyCardStore` 互质步长轮换；可翻转/换卡 |
| App 内闪卡复习课 | 缺失 | `CurriculumRepository` 注释：daily flashcards live in WidgetKit extension；主应用不加载闪卡课 |
| 间隔重复（按遗忘曲线再练） | 缺失 | 无 SRS 状态、无到期队列 |
| 错题本 / 未掌握检查点列表 | 缺失 | `solvedCheckpointIds` 只服务章节内测验 UI |
| 已完成 Typed Hole 的再练入口 | 部分实现 | 日课优先未解 hole；全解完后从全池轮换。没有「到期复习」 |
| 14 天日课历史用于回顾 | 缺失 | 数据最多留 14 天，UI 只读「今天」 |

**差距判断**：复习是当前相对 Duolingo 最大的内容闭环缺口。闪卡资产在 Widget 里，主学习路径没有「今日复习 N 张 / 错题重做」。没有复习，日课只能向前切新小节，旧章掌握依赖用户自己回精读。

### 1.5 内容切片

| 能力 | 状态 | 依据 |
| :--- | :--- | :--- |
| 按未完成小节切今日精读 | 已实现 | `buildReadingTask` 取本章第一个未完成 `section` |
| 长小节先露 3 段，其余折叠 | 已实现 | `previewParagraphs` / `extraParagraphs` |
| 切片附一块关键代码 | 已实现 | `chosenSection.code ?? extraCodes?.first`，经 `CodePlateView` |
| 切片纳入推导、命令式对照、陷阱、嵌入归约 | 缺失 | `ChapterSection` 含 `imperativeContrast` / `derivation` / `pitfall` / `embedReduction`；日课阅读步未渲染这些字段 |
| 练习与当日小节主题对齐 | 部分实现 | 归约优先 `chapter.relatedReduction` 与 `relatedReductionIds`；第 2、3、4、7、8、9、10 章没有 `relatedReduction`，会落到邻近章场景 |
| 速查卡与本章引用对齐 | 部分实现 | 优先 `chapter.hackageRefs` 与 `relatedChapterIds`；对不上时用全库按日种子轮换 |
| 一节内「短段落 → 一块代码 → 一道即时题」 | 部分实现 | 日课阅读步接近该节奏；完整精读仍是长专著流，测验和习题在章末 |

**差距判断**：切片机制已经能把 14–32 分钟的章阅读收成「一节」。切片丢掉了小节里最能建立直觉的对照、推导和陷阱，日课阅读更像摘要。7 个章节的默认归约可能来自邻章，主题对齐不稳定。

### 1.6 完成与结果页

| 能力 | 状态 | 依据 |
| :--- | :--- | :--- |
| 日课结果页（清单、掌握点、回精读） | 已实现 | `DailyLessonResultView` |
| 步骤完成庆祝 | 已实现 | 精读/练习走 `studioCelebrationOverlay`；结果页全完成用 `StudioChapterCompleteSealLottie` |
| 完整精读章完成庆祝 | 已实现 | 页脚标记完成时 `kind: .chapterComplete` |
| 归约到范式 / Typed Hole 通过庆祝 | 已实现 | `ReductionStepperView`、`TypedHolesWorkbenchView`、日课练习步 |
| 结果页区分「3/3 收官」与「小步推进」 | 已实现 | `isFullComplete = completedCount >= 3`；速查可跳过，跳过后结果页显示未满 3 项 |
| 结果页给出明日任务或复习建议 | 缺失 | 主行动是「进入精读深入本章」和「返回今日日课」 |
| 完成后的分享/日历/提醒 | 缺失 | 无学习提醒、无完成分享 |

**差距判断**：完成态已经从「安静变色」推进到结果页 + Lottie + HUD。结果页仍是当日收束，没有把「明天继续哪一节 / 该复习哪张卡」接上。

### 1.7 Duolingo 对照小结

按上表 6 个闭环环节粗算（已实现=1，部分实现=0.5，缺失=0；只计本节列出的能力项，不含刻意不做的 XP/联赛）：

- 日课路径 8 项：3 已实现 + 2 部分 + 3 缺失 → 4.0/8
- 练习与反馈 9 项：4 已实现 + 3 部分 + 2 缺失 → 5.5/9
- 进度与连续学习 8 项：4 已实现 + 1 部分 + 3 缺失 → 4.5/8
- 复习 6 项：1 已实现 + 1 部分 + 4 缺失 → 1.5/6
- 内容切片 7 项：3 已实现 + 3 部分 + 1 缺失 → 4.5/7
- 完成与结果页 7 项：5 已实现 + 0 部分 + 2 缺失 → 5.0/7

合计约 **25.0 / 45 ≈ 56%**。这个比例只描述「Duolingo 式学习闭环能力项的覆盖」，不代表教学质量。内容资产覆盖远高于 56%；拉低分数的是复习、连续学习、iPad 日课入口、掌握门槛和习题入课。

相对 `b44d3eb`：当时主壳没有日课会话。现在 Compact 已具备可完成的三步日课。剩下的缺口从「没有今日」变成「今日还不是完整的掌握-复习-连续学习系统」。

---

## 2. 对照 Craft：阅读体验与文档闭环

Craft 的学习相关体验核心是：打开一页就能读、块结构清楚、今日页、目录浅、完成态安静但明确、相关页可跳转且不迷路。本应用的精读专著已经接近 Craft 的「一页深读」，日课则是另一套短页。

### 2.1 阅读体验

| 能力 | 状态 | 依据 |
| :--- | :--- | :--- |
| 长文单列精读、衬线标题、代码井 | 已实现 | `ChapterReaderView` + `MonographLeafViews` |
| Compact 代码默认软换行，可切回单行 | 已实现 | 精读 `forceSingleLine` 默认 `false`；`CodePlateView.compactForceSingleLine` 默认 `false`；Hackage / 模式同样默认换行 |
| 阅读进度不压正文 | 已实现（代码结构） | Compact 顶栏进度走 `safeAreaInset(edge: .top)` |
| 专注阅读 / 字号 / 黑白页 | 已实现 | `StudioAppearanceButton`、`isFocusReadingMode`（Regular 更完整） |
| 涂鸦与演算板 | 已实现 | `PencilScratchpadView`；Compact 文案已收成「手绘」「翻页」 |
| 日课短页阅读 | 已实现 | `DailyReadingStepView` 用 `EditorialInlineText`，不套游戏皮肤 |
| 日课阅读保留专著块（对照、推导、陷阱、符号点按速查） | 部分实现 | 日课有正文+代码+检验；符号 inspector、推导块、陷阱块留在完整精读 |
| 横屏精读可视区 | 部分实现 | 仍叠顶栏、进度与 Tab；本次未做横屏实测 |

**差距判断**：完整精读已经具备 Craft 式深读表面。日课短页可读，但块类型变少，点按符号查签名这条 Craft/工作室能力没有带进日课。阅读体验的剩余差距主要在「日课页是否仍是完整文档块」，以及横屏密度（需运行验证）。

### 2.2 今日页与文档层级

| 能力 | 状态 | 依据 |
| :--- | :--- | :--- |
| Compact「今日」作为首页 | 已实现 | 默认 Tab `.daily`，导航标题「今日日课」 |
| 今日页展示进度、路径、换章 | 已实现 | 进度卡、三步路径、章节菜单、20 章点阵 |
| iPad 今日页 | 缺失 | Regular 工作区无 `DailyLessonHomeView` |
| 一页一意、层级浅 | 部分实现 | 日课会话是单列短页；完整工作室仍是侧栏+详情+子模式 |
| 从今日页进入完整文档再返回今日 | 部分实现 | 「精读本章」会切到精读 Tab；返回依赖用户再点「今日」，会话不会自动恢复到刚才的步骤 |

**差距判断**：Craft 的 Daily Note 是「今天这一页」。Compact 今日页已经像 Daily Note + 任务列表。离开今日进入精读后，路径断开，要靠用户自己回到今日 Tab。iPad 没有今日页。

### 2.3 目录、跳转与相关页

| 能力 | 状态 | 依据 |
| :--- | :--- | :--- |
| 章节目录、搜索、筛选 | 已实现 | `ChapterSidebarView` |
| 精读内下一步建议卡（一主行动 + 跳过） | 已实现（Compact） | `CompactNextStepTaskCard` 用于归约桥、工坊桥、图谱延伸 |
| 代码符号点按 → Hackage / 图谱 | 已实现 | `ReaderSymbolInspectorCard` 与 `jumpToHackageIndexSignature` |
| 日课内链到完整工作室 | 已实现 | 阅读/练习/速查步都有「打开完整…」；结果页可回精读 |
| 建议卡完成后回到原阅读位置 | 部分实现 | 跳转会改 `activeMode` 与 Compact Tab；没有「做完练习自动弹回原小节」 |
| 反向链接式「谁引用了本节」 | 缺失 | 有章节 `hackageRefs`、知识图谱关联，没有 Craft 式反向链接面板 |

**差距判断**：跨模块跳转已经从裸链接收成建议卡，方向对。Craft 的相关页是「跳过去还能回到原块」；当前跳转会离开日课或精读上下文。

### 2.4 完成、收藏与回顾

| 能力 | 状态 | 依据 |
| :--- | :--- | :--- |
| 小节勾选、章完成、书签、高亮、笔记 | 已实现 | `completedSectionKeys`、`completedChapterIds`、`bookmarkedChapterIds`、`savedHighlightKeys`、`chapterNotes` |
| 书摘与笔记列表 | 已实现 | `ReaderChromeOverlays` 书摘入口 |
| Hackage 收藏 | 已实现 | 日课速查卡也可 `toggleHackageBookmark` |
| 今日完成清单可回看步骤 | 已实现 | 结果页 `resultTaskRow` 可 `onRevisitStep` |
| 按日归档的学习日志 | 缺失 | 无 Craft 式 Daily Note 正文，只有任务 ID 集合 |
| 闪卡作为可回顾卡片盒 | 部分实现 | Widget 可翻卡；App 内无卡片盒 |

**差距判断**：精读侧的收藏与笔记已经够 Craft。缺的是「今天写下/读过什么」的日志页，以及把 Widget 闪卡收进 App 内回顾。

### 2.5 Craft 对照小结

同样按能力项计分（已实现=1，部分实现=0.5，缺失=0）：

- 阅读体验 8 项：6 已实现 + 2 部分 → 7.0/8
- 今日页与层级 5 项：3 已实现 + 2 部分 → 4.0/5
- 目录跳转 6 项：4 已实现 + 1 部分 + 1 缺失 → 4.5/6
- 完成收藏回顾 6 项：4 已实现 + 1 部分 + 1 缺失 → 4.5/6

合计约 **20.0 / 25 = 80%**。Craft 向的阅读表面已经比较接近；拉低分数的是 iPad 今日页、日课块类型不全、跳转后回原位、以及缺少按日学习日志。

---

## 3. 两边合在一起：还差多少

把学习闭环收成一张总表：

| 闭环环节 | Duolingo 参照 | Craft 参照 | 当前 | 差距 |
| :--- | :--- | :--- | :--- | :--- |
| 打开后的第一屏 | 今日课程 | 今日页 | Compact 已是「今日」；iPad Regular 仍是精读工作室 | 中：设备形态分裂 |
| 内容切片 | 一课一小技能 | 一页一块 | 日课切 1 节，先露 3 段 | 中：切片丢掉推导/陷阱/对照 |
| 练习 | 必须作答、错了重来 | 阅读中的轻互动 | Typed Hole 有门槛；精读切片可跳过检验；习题未入日课 | 中大 |
| 反馈 | 即时对错 + 解析 | 安静、可展开 | 短反馈 + 折叠解析已有 | 小 |
| 进度 | 今日目标 + streak | 页完成与收藏 | 今日 3 项 + 色点 + 小节勾选；无 streak | 中大 |
| 复习 | 错题与间隔重复 | 回顾与卡片 | 仅 Widget 闪卡 | 大 |
| 结果页 | 课终庆祝 + 下一课 | 完成态 | 有结果页与庆祝；无明日/复习建议 | 中 |
| 深读 | 弱（Duolingo 不以长文为主） | 强 | 20 章专著、换行、涂鸦、符号速查 | 小（完整精读） |
| 跨页跳转 | 课内线性 | 相关页可往返 | 建议卡已有；返回原步骤弱 | 中 |

**具体结论**

1. **内容量已经超过「再写几章」阶段。** 20 章、92 节、60 测验、58 习题、18 归约、20 Holes、64 闪卡都在仓库里。缺的是编排与复习，不是从零生产课程。
2. **Compact 日课壳已经能走完「读 → 练 → 查 → 结果」。** 这是相对上一份评估的实质进展，不能再写成「没有今日入口」。
3. **距离 Duolingo 仍大约一半闭环能力。** 按上文 45 项口径约 56%。优先缺口是：复习、连续学习、练习门槛、习题入课、iPad 日课。
4. **距离 Craft 大约八成阅读闭环。** 按上文 25 项口径约 80%。优先缺口是：iPad 今日页、日课保留专著块、跳转回原位、按日回顾。
5. **两边共同的下一层**不是再加皮肤，而是把已有资产编进可重复的日常：今日未完成 → 必须掌握的一练 → 结果页指向明日切片或到期复习 → 跨日还能看见自己连续学了几天。

---

## 4. 建议的补齐顺序（只谈学习闭环）

1. **复习入口**：App 内做「今日复习」——到期闪卡或未掌握检查点，复用已有 64 张卡与 `solvedCheckpointIds`。
2. **掌握门槛对齐**：日课精读步与完整精读一样，答对检验再记完成；日课答对同步 `markCheckpointSolved`。
3. **切片补块**：日课阅读步带上本节 `pitfall` / `derivation` / `imperativeContrast` 的折叠块。
4. **习题入课**：每日从本章 2–3 道习题抽 1 道，避免日课只剩观察式归约。
5. **进度自动汇总**：小节全部勾选后提示或自动标记章完成；精读勾选回写当日日课任务。
6. **连续学习的最小集**：用已有按日任务集计算连续完成天数（需把 14 天裁剪与 streak 分开存）。
7. **iPad Regular 给今日页**：否则 universal 应用在 iPad 上仍没有 Duolingo/Craft 的第一屏。
8. **结果页下一步**：未完成则回未完成步；已完成则给出「明日将切的下一节」或「该复习的卡片」。

刻意保持的边界（与上一份评估一致）：不把 XP/联赛当作主驱动；不把 iPad 仪器台塞进竖屏；专著正文继续保持 Craft 纸面，Duolingo 只借节奏、反馈和完成态。
