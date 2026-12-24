# 灵动岛、图谱与稳定性模拟器测试报告

本报告记录 2026-12-24 在 macOS Xcode **模拟器**上对干净 `main` 的验证结果。全部界面与日志均来自模拟器，不是真机。

## 环境与构建

- 仓库：`https://github.com/michaelshu1022-boop/haskell-learning-iphone`
- 分支：`main`
- HEAD：`345ec6e43bc345f7f49a6a215985a5b9fdd6257d`（`Merge pull request #2`）
- 该 HEAD 包含：`1170809`、`c808b6b`、`fdb13b9`、`413f3c0c63a568556a85f65376f185165aa1a2ab`
- 测试前执行：`git fetch origin && git checkout main && git pull --ff-only origin main`，工作区无本地修改
- Xcode：27.2，Build version `27B52`（`/Applications/Xcode-27.2.app`）
- iPhone 模拟器：`iPhone 27.2`，设备类型 `iPhone-18-Pro`（带灵动岛），iOS 27.2，UDID `9F256545-D5C8-4211-A20D-E169D3D3E5D2`
- iPad 模拟器：`iPad 27.2`，设备类型 `iPad-Air-13-inch-M4`（Regular 宽度），iOS 27.2，UDID `1C9F2A1A-71E4-4C35-96E0-1BD4CD241EA8`

干净 Debug 构建（未改代码）：

- `HaskellLearning`：`** BUILD SUCCEEDED **`
- `HaskellLearningWidgetExtension`：`** BUILD SUCCEEDED **`
- 0 个 compiler error
- 警告 1：`HaskellLearning/Services/StudySessionActivityController.swift:362:13: warning: switch must be exhaustive`（缺少 `.pending`）
- 警告 2：`appintentsmetadataprocessor: warning: Metadata extraction skipped, no AppIntents.framework dependency found`

## 结论

| 项目 | 结果 |
|---|---|
| 1. 灵动岛 / Live Activity | 部分通过 |
| 2. 图谱重新设计 | 部分通过 |
| 3. 流畅性与稳定性 | 通过（无崩溃；有运行时警告） |
| 4. 旧问题复查 | 未通过 |

## 1. 灵动岛 / Live Activity

结果：部分通过。测试设备为 iPhone 模拟器。

通过项：

- Compact 显示 `λ 精读` / `0/3`，随后可见 `λ 练习 1/3`、`λ 速查 2/3`
- 锁屏 Live Activity 显示第 01 章精读卡片与 `0/3`；日课完成后锁屏显示 `已完成`、`3/3`、`今日日课已达成`
- 深链 `haskelllearning://daily?source=liveactivity` 落到今日日课；`haskelllearning://daily?source=liveactivity&step=practice` 落到步骤 2 练习；`haskelllearning://review?source=liveactivity` 落到概念复习
- 点击 Live Activity 回到日课精读页
- 开始概念复习后，Compact 显示 `复习 16`；掌握一张后变为 `15`。同一时刻只看到一条 Live Activity
- 设置关闭「灵动岛 / 锁屏显示进度」后，主屏不再显示 Live Activity；日课与复习流程仍可进入
- 主屏小组件 `DailyHaskellCardWidget` 可添加，点击后打开应用

具体问题：

- `02_dynamic_island_expanded.png` 中，Expanded 灵动岛左上角「第 01 章」的「第」被圆角裁切，右上角「0/3」的「3」也被圆角裁切，进度显示为 `0/`
- 首次完成到 `3/3` 后，主屏 Compact 灵动岛消失。稍后重试时 Compact 出现 `λ 练习 3/3`
- 复习进行中的锁屏截图未见 Live Activity 卡片
- 复习数量不一致：今日页「到期闪卡 2 张」，复习页「到期闪卡 8」，灵动岛 Compact 显示 `16`

## 2. 图谱重新设计

结果：部分通过。

### iPhone Compact

通过项：

- Layer 1 显示「今日相关类型类」与节点；下滑后可见五簇入口和进度点
- 竖屏默认视图中，`Applicative`、`Alternative`、`Ord`、`Contravariant` 完整可见
- 「全景」从放大状态回到 `96%`，没有停在旧的 `0.40`
- 节点详情可跳到第 11 章、Hackage、Typed Hole
- Typed Hole 完成后，`Monad` 节点出现绿色对勾
- 深链 `haskelllearning://typeclass/Ord` 与 `haskelllearning://typeclass/Contravariant` 打开对应簇并选中节点
- 竖屏下「详情」按钮位于底栏上方

具体问题：

- 容器簇默认视图和「全景」后，`MonadFix` 被画布底边裁切
- 横屏默认视图：容器簇中 `Functor` 顶边被裁切；值代数簇中 `Eq` 被裁切。`Applicative` 本身可见
- 从第 11 章返回后落到今日地图，没有回到原先的簇和选中节点
- 从 Hackage 返回后落到「速查」页

### iPad Regular

通过项：

- 可见 28 节点空间图、五簇筛选、选中谱系高亮、详情 sheet
- 侧栏列出全部 28 个节点
- 详情 sheet 可打开 `Contravariant`

## 3. 流畅性与稳定性

结果：通过（无崩溃；有运行时警告）。

- `~/Library/Logs/DiagnosticReports` 中没有 HaskellLearning 崩溃报告
- 未检出应用发出的 `Modifying state during view update`
- 快速切 Tab、进出簇、缩放平移、旋转、日课、复习、归约、阅读、设置过程中，应用保持可操作
- 本次没有采集 FPS，因此没有帧率、掉帧仪器数据

RSS（`ps`，单位 KB）：

- iPhone `HaskellLearning` PID `8771`：`326624` → `460976` → `541040` → `569600`
- 同一次采样的物理足迹：`82.5 MB`，与 RSS 分开记录
- iPhone `HaskellLearningWidgetExtension`：PID `8725` 测到 `122704`、`168128`；PID `8927` 测到 `174640`、`174816`、`173280`
- iPad `HaskellLearning` PID `23377`：`606032`、`605984`
- iPad `HaskellLearningWidgetExtension` PID `23379`：`151856`

SwiftUI fault：

```
2026-12-24 06:05:09.009 F  HaskellLearning[8771:be5a] [com.apple.SwiftUI:Invalid Configuration] Update NavigationRequestObserver tried to update multiple times per frame.
2026-12-24 06:33:38.347 F  HaskellLearning[28760:1f77a] [com.apple.SwiftUI:Invalid Configuration] Update NavigationRequestObserver tried to update multiple times per frame.
```

Core Animation：

- iPhone 模拟器在 `2026-12-24 05:30:00` 至 `06:45:00` 的 `log show` 中，`HaskellLearning` 进程出现 `107` 次：
  `[com.apple.coreanimation:API] cannot add handler to 0 from 0 - dropping`
- iPad 模拟器同一时间窗内，`HaskellLearning` 进程出现 `9` 次同一条日志

Metal / GPU：

```
2026-12-24 05:37:50.750 E  HaskellLearning[4197:6bdf] (libCoreFSCache.dylib) fopen failed for data file: errno = 2 (No such file or directory)
2026-12-24 05:37:51.441 E  HaskellLearning[4197:6bdf] (libCoreFSCache.dylib) fopen failed for data file: errno = 2 (No such file or directory)
2026-12-24 05:37:51.448 E  HaskellLearning[4197:6bdf] [com.apple.renderbox:error] building pipeline plane_color-ca16feba4 took 0.697578 seconds
```

ActivityKit：

```
2026-12-24 05:40:25.972 E  HaskellLearning[4197:83b3] [com.apple.activitykit:api] Updating content for activity E8F2DB41-22EA-4C09-8BA8-6902E4471CD6
2026-12-24 05:40:25.965 Df HaskellLearning[4197:83b5] [com.apple.activitykit:watchdog] Watchdog will fire in 10.000000s
2026-12-24 05:40:25.968 Df HaskellLearning[4197:83b5] [com.apple.activitykit:watchdog] Cancelling watchdog
2026-12-24 05:41:19.994 Df HaskellLearning[4197:7fcf] [com.apple.activitykit:outputClient] Sending activity changes: ... state: ActivityKit.ActivityState.ended ...
```

WidgetKit / App Intents：

```
2026-12-24 06:31:13.604 E  HaskellLearningWidgetExtension[28800:1f93e] [com.apple.appintents:Metadata] Failed to load metadata from XPC cache, falling back to the static cache
```

## 4. 旧问题复查

结果：未通过。

- 「开始今日日课」在竖屏挡住步骤 2 卡片；横屏该按钮压在「20 章掌握脉络 / 已精读 0 / 20」上
- 归约页默认视图中，「前往延伸精读」底边被步进条挡住。下滑后按钮完整可见
- 日课已显示 `今日 3 / 3 项` 时，今日页仍显示 `已精读 0 / 20`

## 5. 未验证项

- Dynamic Island Minimal
- 复习 Live Activity 的锁屏卡片
- iPad 宽度小于 600pt 的回退布局。Slide Over 尝试停在 App Library
- FPS / 掉帧仪器数据
