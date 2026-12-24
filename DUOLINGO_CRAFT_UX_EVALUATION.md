# Duolingo / Craft 学习体验评估（界面 · UI · 布局）

基于 `main@b44d3eb` 真实结构：`RootShellView` 的 Regular（iPad `NavigationSplitView`）与 Compact（iPhone `CompactDuolingoTabBar`）、`AppMode` 五工作区、`DuolingoTactileIcons` / `CraftTactileCardModifier`、精读专著管线、归约工坊、类型类图谱、Hackage / 实战模式、Widget 每日卡。目标不是照搬游戏化皮肤，而是把「工作室参考书」收成「可日更的手机学习节奏」。

---

## 现状与目标差

| 层面 | 现状 | Duolingo 参照 | Craft 参照 |
| :--- | :--- | :--- | :--- |
| 信息架构 | 五工作区并列，内容深度优先 | 单一日课路径：技能树 → 小节 → 结果 | 块编辑文档：一页一意、层级浅 |
| 界面节奏 | 打开即长文 / 仪器台 | 短会话、强反馈、可中断 | 留白、块间距、弱装饰 |
| UI 语言 | 已有 2.5D 触觉图标与 Craft 卡沿 | 大主按钮、彩色进度、庆祝态 | 中性纸面、细分割、轻投影 |
| 布局 | Compact 已拆壳，但归约/图谱仍偏 iPad 密度 | 一屏一事、底部单一 CTA | 单列流、少并行分段 |

已具备：`CompactDuolingoTabBar`、`DuolingoTactileButtonStyle`、`CraftTactileCardModifier`、`CompactReaderTopProgressBar`、归约 sticky dock、图谱 compact dock、`StudioHorizontalOverflowHintView`。缺口在**学习闭环与手机布局纪律**，不在缺图标。

---

## 1. 界面（信息架构与学习路径）

**问题**：`AppMode`（精读 / 归约 / 图谱 / Hackage / 模式）是并列工作室，没有「今日该学什么」的入口。Widget 每日卡存在，但主壳没有对应的日课会话。

**建议落地**：

1. **日课会话层**（新顶层或精读前的首页）：今日目标 = 1 节精读 + 3–5 步归约或 1 道 Typed Hole + 可选速查。完成后回结果页，再回 Tab。
2. **章节 → 任务切片**：把 `PreparedChapterContent.sectionsMeta` 映射为可勾选小节；「研读目标」改为可完成 checklist，而不是仅展开阅读。
3. **跨模块跳转改成任务卡**：`延伸精读` / `在图谱中查看` 改为「下一步建议」卡（一主行动 + 一次要跳过），避免用户掉进五个并列世界。
4. **速查降级为工具**：Hackage / 实战模式保留在「速查」，但日课路径里只以内联 inspector / 一张对照卡出现，减少「离开课程」。

---

## 2. UI（视觉层次、反馈、控件）

**已对齐 Duolingo/Craft 的部分**：模式色（蓝精读 / 绿归约 / 紫图谱 / 橙工坊 / 红速查）、按压唇边、Craft folio 卡。

**仍需改**：

1. **一屏一个主 CTA**：归约页同时有「观察/预测」「图形块/混合/纯代码」「自动演进」「下一步」——手机上应收敛为：主区表达式 + 底部唯一「下一步 / 轻点归约」；次级模式收进 overflow 或长按。
2. **成功态要可见**：Typed Holes 验证、归约到范式、习题勾选应统一走已有 Lottie（`verification_check_flourish` / `normal_form_seal_flourish`）+ `StudioHudToast`，全屏短暂庆祝，而不是安静变色。
3. **进度可视化**：精读顶栏「第 x/y 节」偏工具型；日课需要环形或条形「今日 2/5」与章节掌握色点（可复用书签/完成集合，无需重做 XP 系统——代码已标明旧成就键被忽略）。
4. **错误/提示更口语**：工程避坑、预测错误用短句 + 彩色边，少大段说明；详细原理折叠到「为什么」。
5. **触控反馈一致**：主路径按钮一律 `DuolingoTactileButtonStyle`；避免同一屏混用扁平 TextButton 与厚唇边按钮。

---

## 3. 布局（手机构图与节奏）

**硬约束（先修实测债）**：

1. 归约 sticky dock 必须坐在 `CompactDuolingoTabBar` **之上**（safeArea / 显式 bottom inset），禁止与 Tab 命中区重叠。
2. 横屏：归约改为单列「表达式 + 紧凑步进」或隐藏 Tab 进沉浸；图谱 dock 与 Tab 分层，勿叠在同一 y。
3. 代码块：优先在手机宽度内软换行或「关键标识符保留 + 次要参数折行」；「滑动 →」仅作后备。

**构图方向（Craft 阅读 + Duolingo 练习交替）**：

| 场景 | 建议布局 |
| :--- | :--- |
| 精读 | 单列：节标题 → 短段落 → 一块代码 → 一道即时题；顶进度条保留，底 Tab 常驻 |
| 归约练习 | 上 55% 表达式卡，下固定步进条；解说默认折叠 |
| Typed Holes | 已 wrapping，保持单列候选大触控条，去掉并行图示 |
| 图谱浏览 | 默认「今日相关 3 节点」列表 + 点进全屏画布；全图谱作进阶 |
| 实战对照 | 反模式 / 地道写法改为上下堆叠全宽，代码块限高 + 内部滚动 |

**节奏**：一次会话 5–8 分钟；长章节用节间「继续 / 休息」断点；离开日课再进五个工作室。

---

## 4. 建议改造顺序（可落地）

1. **P0 布局债**：归约/图谱与 Tab 的 safeArea 分层（对应 `SIMULATOR_TEST_ISSUES.md`）。
2. **日课壳**：Compact 增加「今日」入口，串 1 节精读 + 短归约/Holes。
3. **主 CTA 收敛**：归约与 Holes 底部只留一个触觉主按钮。
4. **代码手机排版**：精读/Hackage/实战统一换行策略。
5. **结果与连续感**：完成态动效 + 小节勾选；Widget 深度链接直接进入「今日未完成任务」。

---

## 5. 刻意不做的

- 不恢复已移除的 XP/成就体系作为主驱动。
- 不把 iPad Regular 三栏仪器台强行塞进竖屏。
- 不用纯游戏皮肤覆盖专著内容；Duolingo 借节奏与反馈，Craft 借留白与块结构。
