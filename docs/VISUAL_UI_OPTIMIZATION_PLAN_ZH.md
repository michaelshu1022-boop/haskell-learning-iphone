# iPhone 视觉与 UI/UX 优化方案（设计规划）

> **基线**：`main@21156f2`（仅设计规划，本次不改动任何 Swift 代码、`project.pbxproj` 或 `design/`）  
> **适用范围**：聚焦 **iPhone Compact（375–430pt 竖/横屏）**，完整保留 **iPad Regular** 现有布局与信息密度；所有实施严格遵守 `.agents/skills/swift-software-engineering/SKILL.md`（单文件软上限 `500L`、冻结线 `>= 800L` 只减不增或抽离同级文件、单向依赖 `App -> Features -> {Theme, LottieEngine, Services, Models}`）。

---

## 设计宪法：三条硬原则

1. **让布局替文字说话（Let the layout do the explaining）**  
   用空间层级、分段轨道、语义色彩与直接操作（点击卡片翻面、点击 `_` 填槽、点击 redex 归约、点击节点回看）传达结构与交互，禁止用旁白解释界面怎么点。
2. **砍掉多余的次级标签（Remove unnecessary secondary labels）**  
   同一信息一屏只说一次；删除眉标/kicker、括注双标题（`通俗词（术语）`）、与图标重复的“展开/收起/已完成”动词，以及整本书默认成立的 `Haskell` 兜底顶栏。
3. **让它视觉化（Make it visual）**  
   把原本折叠在文字背后的进度、类型形状、归约变换、代码求值结果、集群拓扑与间隔记忆熟练度，前置为一眼可扫的轻量视觉构件（分段轨、迷你色条、`⇒` 输出条、3D 翻牌、迷你拓扑图、实时拼图槽、Thunk/Heap 视觉芯片）。

---

## A. 全站 iPhone 视觉噪音审计（Visual Noise Audit）

审计覆盖 `main@21156f2` 全部 6 大核心模块（46 个 Swift 视图与主题文件）。以下均为代码库实证：

### 1. 首页 Home（6 文件 + `DailyMasteryWidgets.swift`）

| 噪音类型 | 文件与符号 | 行号与现存原文 | 问题诊断 |
|---|---|---|---|
| 进度四重重复 | `DailyLessonHomeCards.swift` `DailyHomeStatusStripView.body` / `DailyHomeHeroCardView.swift` / `DailyLessonHomePathView.swift` | L48 `"今日 \(clampedCompleted)/3"`、Hero L60 `"· 已通关"` + L95 进度条 + L100 `"1 精读 · 2 练习 · 3 速查"`、Path L46 `"今日三步安排 · X/3 已完成"` + L195 `"已完成"` | 同一进度在顶条、Hero、3 步提示和折叠列表重复 4 遍；展开行 `"已完成"` 与左侧绿色勾图标重复。 |
| 统计展开双重复 | `DailyLessonHomeCards.swift` `DailyHomeMasteryDisclosureView` / `DailyMasteryWidgets.swift` `DailyChapterMasteryMatrixView` | L333 `"学习进度 · 已推进 X 节 · 已精读 Y / 20 章"` vs L178 `"20 章掌握脉络"` + L185 同款统计句 | 展开掌握矩阵后，紧挨着渲染两行几乎一模一样的文字。 |
| 同屏 3 次 `"今日"` | `CompactRootTabViews.swift` / `DailyLessonHomeCards.swift` / `CompactDuolingoTabBar.swift` | L79 `.navigationTitle("今日")`、L48 `"今日 X/3"`、底栏 Tab `"今日"` | 导航栏标题与顶条、底栏三处撞词，且白占顶部 ~36pt 高度。 |
| Hero 文本干扰 | `DailyHomeHeroCardView.swift` `body` | L48 `"第 XX 章 · 第 k/N 节 · 约 M 分钟"`、L85 1–2 行 `greeting` | 三段元信息过长；首屏激励文案在 Compact 窄屏与 Serif 标题抢焦点。 |
| 次级卡文案过载 | `DailyLessonHomeCards.swift` `DailyHomeReviewEntryCardView` | L211–212 `"到期闪卡 X 张 · 待巩固检查点 Y 道"` / `"眼下 0 张到期 · 随时进来热身几张"` + L239 `"间隔记忆"` + L257 `"去刷卡"`/`"热身"` | 一张薄次级行堆了 4 组文案；0 待刷时仍用长句占高。 |
| 冗余分组与横屏文字 | `DailyLessonHomePathView.swift` / `CompactDuolingoTabBar.swift` | Path L93–129 展开行 3 排字（重复章号/时长）、L349 `"直达完整工坊"`；TabBar L98 横屏 `Text("·\(referenceCue)")` | 下方 3 个图标按钮已自解释；横屏拼接字符挤压标签，未与竖屏 L125 的 4.5pt 圆点统一。 |

### 2. 微课流 Micro-Lesson Flow（10 文件）

| 噪音类型 | 文件与符号 | 行号与现存原文 | 问题诊断 |
|---|---|---|---|
| 步骤号与时长连环重复 | `DailyLessonSessionView.swift` / `DailyReadingStepView.swift` / `DailyPracticeStepView.swift` / `DailyReferenceStepView.swift` / `DailyPracticeControls.swift` | Session L346 `"步骤 X / 3"`；Reading L108 `"步骤 1 / 3 · 第 XX 章 · k/N 节 · 约 M 分钟"`；Practice L130 `"步骤 2 / 3 · ... · 约 M 分钟"`；Reference L88 `"步骤 3 / 3 · 随堂速查 · 可选"`；Controls L46 & L241 再次拼 `"约 M 分钟"`，L264 重复 `relatedTypeclass` | 顶部栏刚写完步骤号，正文第一行又复述一遍；时长在卡片与头部重复 2 次。 |
| 结构眉标与双标题 | `DailyReadingStepView.swift` | L169/171 `"核心代码"`/`"示例"`、L183 `"要点与延伸"`、L199 `"动手过关"`、L435 `"先答对上面这题再放行"` | 代码板自有底色分隔；`"动手过关"` 紧贴下方 `"随堂小检验"` 造成双标题；长句重复锁图标。 |
| 折叠动词重复箭头 | `DailyReadingCalloutCards.swift` | L33 `"避坑提醒"`、L51 `"为什么？展开避坑说明"`/`"收起..."`、L89 `"展开反例 vs 正解代码对照"`、L104 `"常见误写（反例）"`、L112 `"推荐写法（正解）"`、L192 `"展开等式推导"`、L298 `"展开命令式 vs Haskell 对照"` | `"展开/收起"` 与右侧旋转 chevron 重复；朱红左轨+警示图标已标明避坑。 |
| 多重通关状态文案 | `DailyReadingQuizCardView.swift` / `DailyReadingExerciseCardView.swift` | Quiz L83 `"必过检查点"`/`"已解锁下一步"`、L229 `"确认要点后继续"` + L263 `"我已理解上述要点"`；Exercise L124 `"必过检验"`、L150 `"加餐小练（可选 · +1 分钟）"` + L156 `"不影响今日 5–8 分钟通关"` | 与底部通关闸门按钮重复表达“必须完成”；加餐题解释两遍“可选”。 |
| UI 操作说明书散文 | `DailyPracticeControls.swift` / `DailyPracticeStepView.swift` / `DailyReferenceStepView.swift` | Controls L247 `"观察 GHC 推断出的目标类型，挑出最契合空洞 `_` 的表达式。"`、L259 `"GHC 推断空洞类型"`、L330 `"候选表达式"`、L89 `"第 k / N 态"`（重复 L69 进度条）、L123 `"堆与 Thunk 状态"`、L148 `"退回上一步瞄一眼"`；Reference L146 `"先跳过速查，直接看今日战绩"` | 纯教学式旁白解释 UI 怎么玩；步骤计数与进度条重复。 |
| 结算页重复 + 死代码 | `DailyLessonResultView.swift` / `DailyLessonResultCards.swift` | Result L166 `"今日日课 · 第 XX 章 · X/3"`、L219 `"今日回看"`、L256 凑字尾句、L285–286 两行复习说明、L333 展开后与矩阵标题撞车；**`DailyLessonResultCards.swift` L6–171（165L）全仓零引用** | 存在 165 行已废弃卡片代码；底部 CTA 已有复习计数，卡片内仍写两行重复说明。 |

### 3. 精读与专著叶子 Reader & Monograph Leaves（14 文件）

| 噪音类型 | 文件与符号 | 行号与现存原文 | 问题诊断 |
|---|---|---|---|
| 40pt 顶栏挤三段字 + 章号 3 次重复 | `ReaderChromeOverlays.swift` `CompactReaderTopProgressBar` / `MonographOpenerLeaves.swift` `MonographOpenerView` | TopBar L480 `"第 XX 章"` + L503 `"已完成 X/Y 节"` + L524 `"第 k/N 节 · M 分钟"`；Opener L115 超大数字 + L181 `"第 XX 章"` + L347 `"已精读"` | 顶栏并行两个节数计数器被迫缩放字体；Compact 首屏章号出现 3 次。 |
| 目录双完成标 + 0 计数 | `ChapterSidebarView.swift` | L1748/1758 号码徽章已变翡翠绿 + L1791 尾部绿勾；筛选芯片 0 收藏仍显示 `0` | 完成态同一行双标识；缺顶部全书阅读细进度条。 |
| 强制 `"Haskell"` 顶栏与文字换行钮 | `MonographCodeLeaves.swift` `MonographCodePlateLeaf` / `MonographCompactWrapTogglePill` | L155/163 无标题仍画 `"Haskell"` 顶栏 + L32 `"已换行"`/`"单行"`；L230 `"输出"` 与 `arrow.turn.down.right` 并列 | 全书都是 Haskell，短代码块被无意义顶栏割碎节奏。 |
| 眉标堆叠与重复桥接卡 | `MonographProseAndMediaLeaves.swift` / `MonographPitfallAndBridgeLeaves.swift` / `MonographContrastAndDerivationLeaves.swift` / `MonographInteractiveBridgeLeaves.swift` | 要点 L334 `"核心要点"` + L293 `"已高亮 X 条"`；陷阱 L80 `"易错点"` + L98/99 双顶栏；对照/推导 L90 `"范式对照"`、L175 `"等式推导"`、L245 `"推演式"`；桥接 L73/67 重复步数且把表达式割裂到卡片外 L91/290；跨链 L149–218 四分组眉标 + `compactFeaturedNextStepCard` L247–290 与下方首个胶囊重复 | 视觉底色与纵轴排版已定义语义，额外眉标与重复推荐卡徒增滚动长度。 |
| 练习双入口 + 死按钮 + 测验重复进度条 | `MonographExerciseLeaves.swift` / `MonographExercisePracticeLeaves.swift` / `MonographQuizLeaves.swift` / `MonographFooterLeaves.swift` | Exercise L100 `"交互填空验证"` 与 L145 `"动手！开始填空验证"` 同屏双按钮；L271 填空教程句、L247 重复通过句、L298 `"验一下代码"`（L374 已自动校验）；Quiz L64 `"测"`、L138 `"主动检查点"`、L126 `"稳过"`/`"再试一发"`、每卡 L183 重复渲染整章 `ReaderSegmentedProgressStrip`；Footer L14–28 与 L82–102 连续两次重复下一章标题与章号 | 填空存在无效按钮与双入口；每道测验卡都在重复渲染同一条全局进度条。 |

### 4. 类型类图谱与 Typed Holes（8 文件）

| 噪音类型 | 文件与符号 | 行号与现存原文 | 问题诊断 |
|---|---|---|---|
| 首页卡片 6 标签混战 + 双重复入口 | `TypeclassDockAndSheetViews.swift` `TypeclassCompactCuratedNodesView` | L1717 标题 + L1729 计数 + L1916 `"配合第 X 章...· 点一张卡片，进画布看它们的亲戚关系"`；`curatedNodeCard` L1945–2040 单卡 6 组标签（含 `"进画布看关系"` 胶囊）；L2096 脊柱长句 + L2108/2190 `"已学 X/Y"` 重复圆点；L1826 底部 Typed Holes 卡重复顶部 Tab；L1878 底部浮层按钮重复 `spineEntryCard` | 首屏像目录列表而非视觉图谱；单卡胶囊过多导致信息失焦。 |
| 详情页括注双标题 + `"未开始"` 噪音 | `TypeclassDockAndSheetViews.swift` `TypeclassSpecimenSheetView` / `GeckoTypeDiagram.swift` | L2437 `showNotStarted: true` 显示 `"未开始"`；L2330 `"最少要写什么（最小完整定义）"`、L2654 `"必须遵守的铁律（代数定律）"`、L2711 `"常见好搭档（容器实例）"`；L2519–2542 纯文字亲戚列表 + L2577 `"点一下飞去隔壁簇"`；Gecko L37–45 `"2阶 高阶函数"` 徽标重复嵌套 `λ` 视觉槽 | 括注双标题拉长每段标题；亲戚关系本该是可视化继承链而非纯文本行。 |
| **关键视觉缺失**：Compact 默认折叠类型拼图 | `TypedHolesWorkbenchView.swift` | L603–609 每题重复 3 行 `"什么是类型空洞..."` 教程；L999 `compactDiagramDisclosure` 默认折叠 `GeckoTypeSignatureDiagram`（`"偷看类型拼图结构"`）；L836 `"挑一块拼图填进 `_`"`；L1160 二段式选+填 CTA；L1497 `"GHC 9.10 侦探线索（编译器原话）"`；L1552/1821 冗长比喻标题 | 最核心的视觉拼图在 iPhone 上默认藏进折叠文本里，反而每题用 3 行散文解释什么是空洞。 |

### 5. 归约实验台与交互工坊 Reduction Lab（5 文件）

| 噪音类型 | 文件与符号 | 行号与现存原文 | 问题诊断 |
|---|---|---|---|
| **关键视觉缺失**：Compact 默认隐藏可视化引擎 | `ReductionStepperView.swift` | L58 `localFadingLevel = .code` 且 L927 Compact 传 `onSelectFadingLevel: nil`，把 `ReductVisualEngine` 藏进 `"⋯"` 菜单 | 手机端打开归约台只能看纯代码，看不到核心的图形块归约引擎。 |
| 节点内嵌文字说明 + 顶部/底部双重复 | `ReductionStepperView.swift` / `ReductionStageSubViews.swift` / `ReductVisualEngine.swift` | Stepper L962 `"预测"` + L971 `"第 X / Y 步"`（重复底部轨）、L1013 `"为啥这一步这么变？展开拆解"`、L1089–1094 冗长主按钮；Stage L249 `"点它拆开！"`、L926 `"猜猜下一秒会变成啥？"`、L1007 `"差一点"`、L1859 `heapNote` 纯等宽长文、L2077 `"猜完解锁"`；Engine L1942 `"REDEX"` + L1955 `"轻点归约"` 塞进每个红底块 | 每个 redex 块内部多出两行说明文字撑爆表达式高度；堆与 Thunk 状态沦为纯文本。 |
| 媒体卡与工坊前置文字过长 | `ReductionConceptMediaCard.swift` / `InteractivePlaygroundsView.swift` | Media L145–149 `"概念精讲短片"` 眉标 + 3 层顶字 + 下方 4 层文字块；Playgrounds L87–95 每工坊顶部 2 行 `companionLabIntro` 散文 | 动画/交互工坊是绝对主角，却被上下文字块挤出首屏。 |

### 6. 每日复习与闪卡 & 共享 Theme 组件（`DailyReviewView.swift` + `EditorialComponents.swift`）

| 噪音类型 | 文件与符号 | 行号与现存原文 | 问题诊断 |
|---|---|---|---|
| 三层进度栏 + 卡片 5 枚次级标签 | `DailyReviewView.swift` | L263 副标题重复 L14/15 Tab；进度数重复出现在 L272 (`1/8`)、L351 (`8`)、L415/423 (`本轮已掌握 X 张 · 待再巩固 Y`)；卡头 L482–552 叠 5 组标签；正面 L624 `"先在脑子里偷偷演一遍，再点下面翻牌揭晓！"` 且**点卡片本身无法翻面**；背面 L654 `"答案揭晓"` + L728 `"一句话抓直觉"`；检查点 L1313 禁用态 `"先答对这题再放行"` | 闪卡界面最需要沉浸记忆，却被顶部三层计数和卡头 5 个标签填满；点击卡片本体不翻面违背肌肉记忆。 |
| 底层组件助长噪音 | `EditorialComponents.swift` | `EditorialSectionHeader` L944–1018 默认 3 层字；`StudioHorizontalOverflowHintView` L1064 `"滑动"` 遮盖代码；`CodePlateView` L1223 Compact 强画 44pt 顶栏 + L1506 `"输出"`；`PitfallCalloutView` L1639 `"踩坑预警 · "` + L1760/1766 双代码头 | 共享底层组件自带冗余文字，导致上层页面被动复制噪音。 |

---

## B. 分屏视觉重设计（Before vs After）

> 所有改造仅在 **iPhone Compact** 生效，iPad Regular 保持当前三栏/双栏与完整标签；所有 `accessibilityIdentifier` 保持 100% 不变，删除的视觉文字转为 `accessibilityLabel` 以保无障碍完整。

### 1. 首页 Home（`DailyLessonView` / `DailyHomeHeroCardView` / `DailyLessonHomeCards` / `DailyLessonHomePathView`）

- **精准删除的次级标签**：
  - 删 `CompactRootTabViews` L79 `.navigationTitle("今日")`（改紧凑自定义顶条，省 ~36pt）；删 `DailyHomeStatusStripView` L48 `"今日 X/3"`；删 `DailyHomeHeroCardView` L60 `"· 已通关"` 及 Compact L85 `greeting`；删 `DailyHomeReviewEntryCardView` L239 `"间隔记忆"`、0 项时 L212 长句、右侧 L257 `"去刷卡"`/`"热身"`；删 `DailyHomePathSectionView` L195 `"已完成"` 与重复章号副标题；删 `DailyHomeQuickLinksCardView` L349 `"直达完整工坊"`；`DailyChapterMasteryMatrixView` 加 `showHeader: Bool = false` 消除折叠双标题；`CompactDuolingoTabBar` 横屏用 4.5pt 圆点替代 `·Hackage`。
- **布局替代文字（Before → After）**：

```text
[Before - Compact 首屏]                  [After - Compact 首屏]
┌────────────────────────────┐          ┌────────────────────────────┐
│ 今日              [☀]      │          │ 🔥3  ● ● ● ○ ○ ○ ○  Ch.04⌄ │ ← 单行静默顶条
├────────────────────────────┤          ├────────────────────────────┤
│ 🔥3 · 今日 1/3 · ●●○○ ·换章│          │ ╭────────────────────────╮ │
│ ┌────────────────────────┐ │          │ │ ◔ 3/6 节          ⏱ 6m │ │ ← 环形微进度+时长
│ │ 第04章·第3/6节·约6分钟  │ │          │ │                        │ │
│ │ 模式匹配与守卫          │ │          │ │ 模式匹配与守卫          │ │ ← 绝对视觉焦点
│ │ 围巾袋熊陪你拆这一节…   │ │          │ │                        │ │
│ │ ████████░░░░░░         │ │          │ │  (✓)───(●)╌╌╌(○)      │ │ ← 3-Node 视觉轨道
│ │ ✓1精读 · ●2练习 · ○3速查│ │          │ │  精读    练习   速查    │ │
│ │ [    继续第 2 步    ]  │ │          │ │ [     继续第 2 步     ] │ │ ← 唯一强主 CTA
│ └────────────────────────┘ │          │ ╰────────────────────────╯ │
│ 概念复习 · 间隔记忆 · 热身 │          │ 🗂 概念复习       [12] ›   │ ← 高对比角标行
│ ▸ 今日三步安排 · 1/3 已完成│          │ ▸ 20 章进度 ▓▓▓▒░░░░░░ ›  │ ← 折叠态迷你色条
└────────────────────────────┘          └────────────────────────────┘
```

- **引入的具体视觉元件**：
  1. **3-Node 分段任务轨**（书本 → 归约/洞 → 速查）：完成态翡翠绿勾 + 实线连接，当前步琥珀高亮环，未开始镂空灰环 + 虚线，一眼替代进度条+文字步数。
  2. **20 章迷你横向掌握色条**（`MiniChapterMasteryBar`）：嵌入折叠行右侧，未展开即可看到 20 章翡翠/靛蓝/当前点分布。
  3. **极简复习数字角标**：有到期项显示高对比数字胶囊（如 `12`）与短副标 `8 闪卡 · 4 错题`；0 项时仅留静态翡翠绿勾，零废话。

### 2. 微课流 Micro-Lesson Flow（`DailyLessonSessionView` → `DailyLessonResultView`）

- **精准删除的次级标签**：
  - 删 `DailyLessonSessionView` L346 `"步骤 X / 3"` 与三步头部重复的 `"步骤 1/2/3 / 3 · ..."`；删 `DailyPracticeControls` L46/241 重复时长、L264 重复类型类、L247 操作说明书、L259 `"GHC 推断空洞类型"`、L330 `"候选表达式"`、L89 `"第 k/N 态"`；删 `DailyReadingStepView` L171 `"核心代码"`/`"示例"`、L183 `"要点与延伸"`、L199 `"动手过关"`；删 `DailyReadingCalloutCards` L33 `"避坑提醒"` 及所有 `"展开/收起"` 动词；删 `DailyReadingQuizCardView` L83 `"必过检查点"`、L229 `"确认要点后继续"`；删 `DailyReadingExerciseCardView` L124 `"必过检验"`、L156 重复可选句；删 `DailyReferenceStepView` L88 `"可选"`，L146 缩为 `"跳过"`；删 `DailyLessonResultCards.swift` L6–171 死代码与 `DailyLessonResultView` L166/219/256/285 冗余文本。
- **布局替代文字 & 引入的具体视觉元件**：
  1. **顶部 3 段式圆角进度轨（`DailySegmentedStepTrack`）**：替代连续条 + `"步骤 X / 3"`，三段各自独立着色，直接用分段位置回答“我在哪一步”。
  2. **Reading 清晰纸面视觉流**：`Ch.04 · 3/6` 静默元信息 → Serif 标题 → 无框正文 → 直接进入 `CodePlateView`（靠明暗底色自然切分阶段，无需 `"核心代码"` 小标题）→ 单层左轨避坑卡（反例红 `✕` / 正解绿 `✓` 色块，无 `"常见误写（反例）"` 长标题）→ 垂直等号连线推导块 → 紧凑单卡测验（锁图标 + `"完成上方检验"` 替代 10 字说教）。
  3. **Practice 可视化直操作**：
     - **归约切片**：顶部升级为**可点击节点时间轴**（轻点已走节点即可回看，砍掉 `"退回上一步瞄一眼"`），阶段底部用视觉 Thunk/Heap 芯片（`⏳ ×2` / `✓ WHNF`）替代 `"堆与 Thunk 状态"` 标题。
     - **Typed Hole 切片**：代码中的 `_` 渲染为**虚线拼图槽芯片**，选中候选时实时预览填入并切换为翡翠实底，紧贴下方高对比 `_ :: Type` 签章，彻底删除操作说明书。
  4. **Reference 与 Result 视觉精简**：Reference 用 `signature` 签章块 + `⇒` 输出胶囊条呈现 Hackage，红 `✕` / 绿 `✓` 色块呈现 Pattern；Result 精简为「庆祝印章 + 7 天迷你日历条 + 单卡（3 步图标行 + `明日 · Ch.04 4/6` 紧凑条 + 20 章迷你色条）」。

### 3. 精读与专著叶子（`ReaderChromeOverlays` + `Monograph*Leaves`）

- **精准删除的次级标签**：
  - `ReaderChromeOverlays` L480 `"第 XX 章"`、L503 与 L524 并发双节数计数；`MonographOpenerLeaves` Compact L181 `"第 XX 章"`、L347 `"已精读"`；`ChapterSidebarView` 尾部重复绿勾与 `0` 徽标；`MonographCodeLeaves` L163 `"Haskell"` 兜底顶栏、L32 `"已换行"`/`"单行"` 文字、L230 `"输出"`；`MonographProseAndMediaLeaves` L334 `"核心要点"`、L293 `"已高亮 X 条"`；`MonographPitfallAndBridgeLeaves` L80 `"易错点"`、L98/99 双顶栏、L149–218 四分组眉标与重复的 `compactFeaturedNextStepCard`；`MonographContrastAndDerivationLeaves` L90 `"范式对照"`、L175 `"等式推导"`、L245 `"推演式"`；`MonographInteractiveBridgeLeaves` L67/73 重复步数与 `"先接着往下读"`；`MonographExercise*` L100 重复入口、L271 教程句、L247 重复成功句、L298 死按钮；`MonographQuiz*` L64 `"测"`、L138 `"主动检查点"`、L126 `"稳过"`/`"再试一发"`、卡内重复进度条 L183；`MonographFooterLeaves` L14–28 重复下一章标题与章号。
- **布局替代文字 & 引入的具体视觉元件**：
  1. **34pt 单行分段阅读轨（`CompactReaderProgressRailView`）**：以章节小节分段色条（翡翠=已读、靛蓝=当前、淡灰=未读，支持点击直跳）+ 右侧极简 `3/6 ⌄`，取代 3 段挤字文字。
  2. **无头代码块 + 嵌入式求值输出条（`InlineCodeOutputStrip`）**：无标题代码块直接贴纸面呈现；超宽行仅在右上角浮置纯图标换行钮（`text.alignleft` / `arrow.left.and.right`）；运行输出改为紧凑 `⇒ result` 语义色条。
  3. **视觉 Diff 左轨 & 推导终结符**：陷阱/范式对照用朱红 `−` 左轨 vs 翡翠 `+` 左轨，砍掉文字顶栏；推导末步用翡翠 `∎` 终结圆点闭合 `01—02—03` 纵轴。
  4. **表达式居中桥接卡 & 去重跨链流**：归约/工坊桥接卡把高亮表达式作为卡片中心视觉，下方配步数圆点轨 `● ○ ○ ○` + 右侧 `进入 ↗`；文末跨链直接为图标着色的横向胶囊流；测验错选在字母圆章内直接切红 `✕`，练习错槽右上角现微小 `×` 提示点退。

### 4. 类型类图谱与 Typed Holes（`TypeclassDockAndSheetViews` / `TypedHolesWorkbenchView` / `GeckoTypeDiagram`）

- **精准删除的次级标签**：
  - 图谱：删 `curatedHeaderSubtitle` 教程句、单卡 6 标签精简为「名称 + 核心签名 + 单一进度点/环」（删 `categoryTitle` 胶囊、`"进画布看关系"` 胶囊）、删 `spineEntryCard` 长句与重复的 `"已学 X/Y"`、删 `clusterEntryCard` `"X 节点"` 与英文重复标签、删底部重复 Typed Holes 入口卡与重复浮层脊柱 CTA、详情页设 `showNotStarted: false` 去掉 `"未开始"`、删所有括注双标题（缩为 `"最小定义"` / `"代数定律"` / `"常见实例"`）、删 `"点一下飞去隔壁簇"`、删 `GeckoTypeDiagram` 重复的 `"X阶 函数"` 徽标。
  - Typed Holes：删每题 L603–609 3 行静态教程、删 `EditorialSectionHeader("挑一块拼图填进 `_`")`、删 `"先挑一块拼图"` 禁用字、删 `"跑出结果"`、缩 `"GHC 9.10 侦探线索（编译器原话）"` 为 `"GHC 9.10"`、删 `"破案锁定！空洞真身"` 改 `✓ _ :: Type`。
- **布局替代文字 & 引入的具体视觉元件**：
  1. **集群拓扑迷你画布（`TypeclassClusterMiniMapView`）**：在脊柱卡和五大家族卡内嵌轻量 SwiftUI `Canvas` 缩略图（节点按掌握态着色 + 贝塞尔继承边），用视觉图直接替代 `"Functor → Applicative → Monad 等 X 位"` 和 `"已学 X/Y"`。
  2. **可点击可视化继承链（`TypeclassLineageDiagramView`）**：详情页用 `[Functor] ──▶ [Applicative] ──▶ [Monad]` 节点流替换纯文本“超类/子类/关联”段落；悬浮摘要卡用微缩图元 `↑2 ↓4` + 顶部拖拽/上拉 `chevron.up` 替换 `"超类 2 · 子类 4"` 与 `"看详情"`。
  3. **纯图标紧凑相机条**：`− 100% + | ⌖ | ⤢ | ⛓` 释放 375pt 窄屏横向空间。
  4. **Typed Holes 视觉前置 + 1-Tap 拼图槽**：取消 Compact 下的折叠开关，把精简 `GeckoTypeSignatureDiagram` 常驻在代码板下方；代码内 `_` 变为**可点击虚线拼图槽**，轻点候选卡片直接弹簧吸附填入（正确变翡翠实底 + `InlineCodeOutputStrip` 显示 `⇒ 求值结果`，错误红框微抖），底栏仅在解题后滑出 `"下一题 →"`。

### 5. 归约实验台与工坊（`ReductionStepperView` / `ReductionStageSubViews` / `ReductVisualEngine` / `ReductionConceptMediaCard` / `InteractivePlaygroundsView`）

- **精准删除的次级标签**：
  - 删 `ReductVisualEngine` L1942 `"REDEX"` / `"范式 NF"` 与 L1955 `"轻点归约"` 内嵌行；删 `ReductionStageSubViews` L249 `"点它拆开！"`、L926 `"猜猜下一秒会变成啥？"`、L1007 `"差一点"`、L1814 提示长句、L1982 `"完整拆解足迹"`、L2077 `"猜完解锁"`；删 `ReductionStepperView` L971 重复的 `"第 X / Y 步"`、L1013/1019 冗长折叠头、L1335–1360 延伸逛逛长文案；删 `ReductionConceptMediaDrawer` L145 眉标、L257 `"分幕讲解"` 及 Compact 底部标签云；删 `InteractivePlaygroundsView` L116 Compact 2 行引文。
- **布局替代文字 & 引入的具体视觉元件**：
  1. **可视化归约默认前置 + 3 图标渐变切换**：在 Compact 舞台右上角直接露出极简 3 图标切换（`▪` 图形块 / `◫` 混合 / `<>` 代码），不再把 `ReductVisualEngine` 藏进 `"⋯"`；活跃 redex 仅靠朱红凸起胶囊 + 底部微脉冲条表达“可点”，点击即原地动画形变为翡翠归约结果。
  2. **共享交互步进轨（`SegmentedStepTrack`）**：单条圆点/分段轨道替代顶部 `"第 X / Y 步"` 胶囊与底部长副标，终点以翡翠圆点标示范式。
  3. **Thunk / Heap 视觉状态芯片**：将 `heapNote` / `ruleKind` 结构化为紧凑图标芯片（`⏳ ×N` Thunk 堆叠计数、`⇌ 共享` 指针徽标、`✓ WHNF/NF` 印章），置于舞台底边取代隐藏的等宽散文。
  4. **极简触觉底栏**：`[‹]` `[⚡ 拆一步 / ↺ 重来]` `[⋯]`，主按钮严格 `<= 4` 字。

### 6. 每日复习与闪卡（`DailyReviewView`）

- **精准删除的次级标签**：
  - 删 L263 重复副标题、L415/423/948/957 多层重复计数文字、L552 `"已复习 X 次 · 间隔 Y 天"`、L614/701 `"Haskell (参考代码)"`、L624 `"先在脑子里偷偷演一遍，再点下面翻牌揭晓！"`、L654 `"答案揭晓"`、L728 `"一句话抓直觉"`、L990–1022 重复检查点标签、L1313 禁用态 `"先答对这题再放行"`，缩短 L840/845 双行评分按钮与完成页长按钮。
- **布局替代文字 & 引入的具体视觉元件**：
  1. **单轨队列点阵条**：每张待刷卡占一格（翡翠=掌握、琥珀=重排、靛蓝=当前、淡灰=未刷），一口气替代三层进度文字。
  2. **真实 3D Y 轴翻牌 + 4 格 SRS 熟练度圆点**：点击卡片本体直接触发 `rotation3DEffect` 翻面（`reduceMotion` 退化为淡入，右下角仅放极微弱翻面图标）；卡头缩为 `Ch.04` + 4 格 SRS 圆点（`● ● ○ ○` 映射 `1d/3d/7d/14d`）。
  3. **紧凑底部评分双键**：翻转后浮出 `[↺ 重练]` ｜ `[✓ 掌握 +3d]`（直接把下次间隔印在按钮视觉胶囊里）；检查点未答对时隐藏禁用的下一题按钮，答对后动效滑出 `"下一题 →"`。

---

## C. 次级标签删减清单与 Token / 组件规范

### 1. 高优先级全站删减 Checklist（实施时逐项勾销）

- [ ] **全局红线**：每删一处可见标签，确认对应 `accessibilityIdentifier` 保留且语义写入 `accessibilityLabel`。
- [ ] **首页**：删 `.navigationTitle("今日")`、`"今日 X/3"`、`"· 已通关"`、Compact Hero `greeting`、`"间隔记忆"` / 0 项长句 / `"去刷卡"`、Path `"已完成"` 与重复章号、`"直达完整工坊"`、折叠双标题、`CompactDuolingoTabBar` 横屏文字拼接。
- [ ] **微课流**：删顶部/各步全部 `"步骤 X / 3"` 文字与重复 `"约 M 分钟"`、Reading 3 处结构小标题（`"核心代码"`/`"要点与延伸"`/`"动手过关"`）、全部折叠 `"展开/收起"` 动词、Quiz/Exercise 重复通关胶囊、Typed Hole 说明书与 `"候选表达式"`、Reduction `"第 k/N 态"`、Result 冗长说明及 `DailyLessonResultCards.swift` 165L 死代码。
- [ ] **精读与叶子**：删顶栏并发双计数器与重复章号、目录重复绿勾、无标题代码 `"Haskell"` 顶栏与 `"已换行"`/`"输出"` 文字、`"核心要点"`/`"已高亮"`/`"易错点"`/`"范式对照"`/`"等式推导"`/`"推演式"` 眉标、重复 `compactFeaturedNextStepCard` 与 4 组跨链眉标、练习双入口与死按钮 `"验一下代码"`、测验卡内重复进度条、页脚重复下一章标题。
- [ ] **图谱与 Typed Holes**：删今日图谱说明副标、单卡多余胶囊（限 1 个状态视觉点）、脊柱/家族长句与重复 `"已学 X/Y"`、重复底部入口卡与浮层 CTA、`"未开始"` 胶囊、全部括注双标题、Typed Holes 3 行静态教程与折叠开关。
- [ ] **归约与闪卡**：删 `REDEX`/`轻点归约` 内嵌行、`"点它拆开！"`、`"猜猜下一秒会变成啥？"`、`"差一点"`、`"猜完解锁"`、媒体卡眉标与 Compact 标签云、工坊引文散文；删闪卡 3 层重复计数、翻面教程句、`"答案揭晓"`、`"一句话抓直觉"`、禁用态 `"先答对这题再放行"`；删 `EditorialComponents` 的 `"滑动"` 遮罩字与 `"踩坑预警 · "` 前缀。

### 2. 防复发 Token 与共享组件规范（严禁继续膨胀 `EditorialComponents.swift`）

#### (1) 在 `HaskellLearning/Theme/MicroLessonTypography.swift`（现 `141L`）新增 `VisualLabelBudget`
```swift
public enum VisualLabelBudget {
    /// 单张卡片（Compact）最多允许的视觉状态胶囊数，超出必须转为图标/圆点或删除
    public static let maxStatusPillsPerCard: Int = 1
    /// 单个舞台/卡片头部最大字级层数（如 静默元信息 + 标题，禁止再叠副标题/说明句）
    public static let maxHeaderTextTiers: Int = 2
    /// Compact 主按钮推荐最大中文字符数（超过 6 字须砍动词或转图标）
    public static let compactPrimaryCTAMaxChars: Int = 6
    /// Compact 下默认隐藏纯分类眉标（依赖底色、左轨、图标或布局自解释）
    public static let hideCategoryEyebrowsOnCompact: Bool = true
}
```
附加 5 条评审铁律（写入 PR / 自查清单）：
1. **零操作说明书**：禁止在卡片内写“点一下……”“先在脑子里……”“挑一块填进……”等解释 UI 机制的句子。
2. **零动词叠图标**：存在旋转 chevron 时标题禁含“展开/收起”；存在绿色勾/红叉/锁图标时禁叠“已完成/差一点/先答对再放行”。
3. **零无意义默认标**：全书代码默认 Haskell，无标题代码块禁画 `"Haskell"` 顶栏；未学习节点禁画 `"未开始"` 胶囊；0 计数芯片禁显 `"0"`。
4. **零括注双标题**：标题择一表达（如 `"最小定义"`、`"代数定律"`、`"GHC 9.10"`），禁止 `A（B）` 式叠词。
5. **同屏单一事实源**：同一进度/计数（如 `X/3`、章号、到期数）在同一视口内最多出现 1 次。

#### (2) 新增 4 个轻量共享视觉组件（严格独立 sibling，单文件目标 `100–220L`）

| 新组件 / 文件路径 | 职责与视觉形式 | 复用场景 |
|---|---|---|
| `Theme/InlineCodeOutputStrip.swift` | 单行等宽求值输出条（翡翠 `⇒` / 朱红 `✕` 左标 + 结果值），零 `"输出"`/`"跑出结果"` 文字 | `MonographCodeLeaves`、`CodePlateView`、`TypedHolesWorkbenchView`、`DailyReferenceStepView` |
| `Theme/CompactVisualStateChip.swift` | 图标/圆点优先的状态芯片（Compact 纯图元或 `≤3` 字微标，Regular 可选短词） | 归约 Thunk/Heap 状态、图谱节点掌握环、闪卡 SRS 4 格圆点、Home 复习角标 |
| `Theme/SegmentedStepTrack.swift` | 共享分段进度/交互节点轨（支持只读分段与点击回看） | `DailyLessonSessionView`（3 段轨）、`DailyInlineReductionCardView`、`ReductionStepperView`、`TypedHolesWorkbenchView`、`DailyReviewView` 队列轨 |
| `MiniChapterMasteryBar`（归属 `Features/Daily/DailyMasteryWidgets.swift`，现 `314L`） | 20 段迷你横向掌握色条（高 `6pt`），嵌入折叠态标题右侧 | `DailyHomeMasteryDisclosureView`、`DailyLessonResultView` |

---

## D. 分阶段实施路线图与验收标准

### 阶段规划与文件模块化边界（严格遵守 `<= 500L` 与 `>= 800L` 冻结策略）

| 阶段 | 范围与核心交付 | 精确 Swift 目标文件与模块化策略 | 验收标准（Checkable） |
|---|---|---|---|
| **Phase 1**<br>共享视觉基建 + 首页与微课减负 | 落地 `VisualLabelBudget` 与 3 个共享 `Theme/` 组件；重构 Home 顶条/3-Node Hero/迷你色条与 Micro-Lesson 3 段轨、去重标题、清理 Result 死代码 | **新增**：`Theme/InlineCodeOutputStrip.swift`、`Theme/CompactVisualStateChip.swift`、`Theme/SegmentedStepTrack.swift`；<br>**修改（均 `<500L`）**：`Theme/MicroLessonTypography.swift`(141L)、`App/CompactRootTabViews.swift`(261L)、`App/CompactDuolingoTabBar.swift`(174L)、`Daily/DailyHomeHeroCardView.swift`(219L)、`Daily/DailyLessonHomeCards.swift`(393L)、`Daily/DailyLessonHomePathView.swift`(424L)、`Daily/DailyMasteryWidgets.swift`(314L)、`Daily/DailyLessonView.swift`(417L)、`Daily/DailyReadingCalloutCards.swift`(359L)、`Daily/DailyReadingQuizCardView.swift`(294L)、`Daily/DailyReadingExerciseCardView.swift`(305L)、`Daily/DailyPracticeStepView.swift`(346L)、`Daily/DailyReferenceStepView.swift`(378L)；<br>**拆分/瘦身防超 500L**：`DailyLessonSessionView.swift`(465L) 抽顶部条至 `DailyMasteryWidgets`；`DailyLessonResultView.swift`(463L) 配合清理 `DailyLessonResultCards.swift`(309L→~144L) 165L 死代码后回迁子块；`DailyReadingStepView.swift`(462L) 删冗余头并在需要时抽 `DailyReadingBottomDockView.swift`；`DailyPracticeControls.swift`(428L) 若增互动轨则拆为 `DailyInlineReductionCardView.swift` & `DailyInlineTypedHoleCardView.swift`。 | 1. 首页 Compact 首屏零 `"今日"` 三重撞词、无 `greeting` 抢戏、仅 1 处 `3-Node` 进度表达、折叠态自带 20 章迷你色条；<br>2. 微课顶部 3 段轨取代全部 `"步骤 X/3"`，Reading 无双标题/无 `"展开/收起"` 动词，Result 死代码清零；<br>3. `check_swift_sizes.py --diff` 全 `[PASS]`，零文件逼近 `500L`。 |
| **Phase 2**<br>精读与每日复习视觉重构 | 34pt 分段阅读轨、无头代码块 + `⇒` 输出条、视觉 Diff 左轨、练习/测验去噪、闪卡 3D 翻牌 + SRS 4 格圆点 + 队列点阵条 | **修改（`<500L` 净减行）**：`MonographOpenerLeaves.swift`(355L)、`MonographProseAndMediaLeaves.swift`(445L)、`MonographCodeLeaves.swift`(269L)、`MonographPitfallAndBridgeLeaves.swift`(304L)、`MonographContrastAndDerivationLeaves.swift`(296L)、`MonographInteractiveBridgeLeaves.swift`(419L)、`MonographExerciseLeaves.swift`(208L)、`MonographExercisePracticeLeaves.swift`(406L)、`MonographQuizLeaves.swift`(429L)、`MonographQuizBlockLeaves.swift`(266L)、`MonographFooterLeaves.swift`(310L)；<br>**冻结文件（`>=800L` 只减不增 + 必拆 sibling）**：<br>• `ReaderChromeOverlays.swift`(1,738L) → 抽 `CompactReaderProgressRailView.swift`；<br>• `ChapterSidebarView.swift`(1,994L) → 仅净减行去双徽标；<br>• `DailyReviewView.swift`(2,028L) → 拆为 `DailyReviewHeaderAndTrackView.swift`、`DailyReviewFlashcardView.swift`、`DailyReviewCheckpointView.swift`、`DailyReviewCompletionView.swift`；<br>• `Theme/EditorialComponents.swift`(2,593L) → 仅删 `"滑动"`/`"Haskell"`/`"踩坑预警 · "` 净减行。 | 1. Reader 顶栏压缩至 34pt 单行分段轨，无标题代码板零 `"Haskell"` 顶栏；<br>2. 陷阱/对照采用 `−`/`+` 视觉左轨，练习去除死按钮与双入口，页脚仅出现一次下一章标题；<br>3. `DailyReviewView` 点击卡片本体可 3D 翻牌，三层进度文字合并为单条队列点阵 + 4 格 SRS 圆点；<br>4. 冻结文件全部严格净减行。 |
| **Phase 3**<br>图谱、Typed Holes 与归约视觉优先改造 | 图谱集群迷你画布与可视化继承链、Typed Holes 常驻 `GeckoTypeDiagram` + 1-Tap 拼图槽、归约台 Compact 前置 `ReductVisualEngine` 与 Thunk/Heap 视觉芯片 | **修改（`<500L`）**：`TypeclassGraphView.swift`(465L，极简改动)、`TypeclassGraphStageLayoutView.swift`(397L)、`TypeclassSidebarView.swift`(356L)、`ReductionConceptMediaCard.swift`(470L，仅净减)、`InteractivePlaygroundsView.swift`(537L，净减至 `<500L`)；<br>**冻结文件（`>=800L` 只减不增 + 抽离新视觉组件至 sibling）**：<br>• `TypeclassDockAndSheetViews.swift`(3,129L) → 删冗余卡片/标签，抽 `TypeclassClusterMiniMapView.swift` 与 `TypeclassLineageDiagramView.swift`；<br>• `TypedHolesWorkbenchView.swift`(1,857L) → 删教程与折叠开关，抽 `TypedHoleDirectTapSlotView.swift`；<br>• `GeckoTypeDiagram.swift`(1,611L) → 仅净减行去重复阶数徽标与顶栏；<br>• `ReductionStepperView.swift`(2,191L) & `ReductVisualEngine.swift`(2,099L) → 仅净减行，去掉内嵌 `REDEX`/`轻点归约`；<br>• `ReductionStageSubViews.swift`(2,255L) → 删文字噪音，抽 `ReductionThunkMeterBarView.swift`。 | 1. 图谱首屏集群卡呈现迷你拓扑缩略图，单卡仅 1 个状态视觉符号，详情页以水平继承链替代纯文本关系列表；<br>2. Typed Holes Compact 首屏直接可见类型拼图且支持 1-Tap 填入；<br>3. 归约台 Compact 右上角直接切换图形块/混合/代码，活跃 redex 无内嵌文字说明，底部呈现 Thunk/Heap 视觉芯片；<br>4. 所有 `>=800L` 文件净行数下降。 |
| **Phase 4**<br>工程同步、静态守护与真机双色回归 | 注册全部新文件至 Xcode 工程；跑全量静态门禁；在 macOS/Xcode 模拟器执行 iPhone 竖/横屏 + 柔白/墨夜 + iPad Regular 视觉回归 | `HaskellLearning.xcodeproj/project.pbxproj`（通过 `python3 scripts/generate_xcodeproj.py` 同步） | 1. `check_swift_sizes.py --diff`、`verify_swift_project.py`、`verify_curriculum_contracts.py`、`verify_lottie_style.py --strict`、`verify_daily_pacing.py` 全部 **0 错误**；<br>2. iPad Regular 三栏/双栏、Live Activity、Widget 深链、全部 `accessibilityIdentifier` 零回归；<br>3. 柔白 & 墨夜双主题在 375pt（SE/mini）与 393/402pt（Pro）无截断、无叠层。 |

### iPad Regular 零破坏保护约束
- 所有 Compact 减负逻辑严格封装在 `!isRegularWidth`（或 `horizontalSizeClass == .compact`）分支或专属 Compact 视图内；
- `ChapterReaderView`、`TypeclassGraphView`（Regular 28 节点 5 簇全图）、`DailyLessonHomeView` Regular 展开路径与矩阵、以及桌面/分屏工具栏保持原貌不变；
- 任何新增共享组件（`InlineCodeOutputStrip`、`CompactVisualStateChip`、`SegmentedStepTrack`）提供 `compact: Bool` / `showTextLabels: Bool` 参数，确保 Regular 侧保留完整可读标签。
