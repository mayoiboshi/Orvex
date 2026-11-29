# Home and History Specification

## Purpose
定义 Orvex 首页工作台展示、继续观看横向轨、最多 12 个自定义智能筛选模块，以及基于外部 Store 节流的播放历史断点记录与续播策略。

## Requirements

### Requirement: 首页 V2 页首与继续观看横向轨
首页（`HomePage`）SHALL 展示统一的 `PageHeaderV2` 与 `TopActionCapsule`（集成导入入口与工作台定制入口），并根据 `@orvex/settings/show-continue/v1` 控制「继续观看」横向轨显隐，仅收录满足 `isContinuingPlayback` 条件的未播完视频。

#### Scenario: 继续观看过滤并支持直达续播与资料修正
- **WHEN** 存在 `0 < positionMs < durationMs - min(1000, durationMs * 0.01)` 且未标记 `completed` 的历史条目时
- **THEN** 「继续观看」按最近播放时间展示条目并显示集数与剩余时长
- **AND** 点击直接从断点续播，长按打开番剧资料匹配面板 `AnimeMetadataSheet`

### Requirement: 首页自定义智能筛选模块
系统 SHALL 持久化首页模块配置于 `@orvex/settings/home-modules/v1`，包含内置的最近添加（`added`）、最近观看（`watched`）、最近未观看（`unwatched`）与最受好评（`rated`）模块，并允许用户创建、编辑、排序及显隐最多 12 个自定义 `smart` 模块；在模块配置未成功读取前 MUST 拒绝写回以防覆盖。

#### Scenario: 新建与排序自定义智能模块
- **WHEN** 用户在工作台定制页新增筛选规则并调整模块顺序
- **THEN** 系统校验不超过 12 个自定义 `smart` 模块并持久化至 `@orvex/settings/home-modules/v1`
- **AND** 首页按模块显隐与顺序投影渲染对应媒体卡片，底部避让原生 Tab 栏与迷你播放器

### Requirement: 播放进度外部 Store 节流与历史持久化
播放期间的高频时间轴进展 SHALL 先写入 `miniPlaybackStore` 以避免根组件频繁重渲染，并 MUST 按约 5 秒节流周期以及在暂停、自然结束、退入后台或退出播放页时立即刷盘至 `@orvex/library/v1` 的 `history`（最多保留最近 100 条媒体记录，时间单位为毫秒）。

#### Scenario: 播完、单条删除与清空播放历史
- **WHEN** 视频在 `history` 页被单条删除、触发二次确认清空或播放自然结束（EOF）
- **THEN** 自然结束显式记录 `completed: true` 而不依赖百分比猜想
- **AND** 历史页最多维护最近 100 条条目并支持断点直达续播

### Requirement: 重新打开视频的续播行为策略
系统 MUST 依据 `playerPreferenceStore` 中保存的 `reopen` 偏好（`resume` / `ask` / `restart`）决定再次打开已有断点记录视频时的起始行为。

#### Scenario: 按重新打开偏好处理已有断点
- **WHEN** 用户再次点击存在未播完历史进度的视频
- **THEN** `resume` 模式直接从历史断点起播，`restart` 模式从头起播，`ask` 模式弹窗提示用户选择继续或从头播放
