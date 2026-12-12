# ipad-feature-parity：iPad 功能与体验对齐 iPhone

- 等级及依据：M；沿用现有原生组件与播放器能力（`OrvexSettings`、全屏多页字幕面板、双击/手势/居中 HUD），对 iPad 解除手机限定并补齐宽屏阅读宽度与底栏隐藏联动
- 状态：待验收
- 当前阶段：Acceptance
- 工作树/分支/基线：`feature/ipad-feature-parity`（基于 `main` `9065b36`）
- 负责人及并发占用：无并发占用
- 阻碍：无
- 下一步：用户在 `iPad Pro 2022`（`Orvex` 正式版）及 `iPhone 17 Pro Max`（`OrvexRN Test`）完成真机验收；确认后合入 `main` 并触发常规发布流程

## 需求与验收标准

1. **全屏新版多页字幕面板**：iPad 全屏点击字幕或设置中的「字幕设置」直接打开完整 Liquid Glass 多页字幕面板（主/副双字幕、在线搜字幕、字幕目录扫描/智能匹配、AI 离线字幕配置与生成、样式与实时延迟）。
2. **原生分组设置页 + AI 字幕管理**：iPad 设置页统一使用 `NativeSettings`（原生 `UINavigationController` + `UITableViewStyleInsetGrouped`），完整接入 AI 字幕模型管理与全部分组设置，宽屏开启 `cellLayoutMarginsFollowReadableWidth`，进入二级子页时隐藏底部悬浮胶囊栏。
3. **播放器手势与紧凑 HUD**：iPad 开放左右边缘双击 ±10 秒与中间双击播放/暂停，统一锁屏/弹窗手势拦截、系统音量监听、居中紧凑胶囊 HUD 与控制栏防误显逻辑；保留手机形态专属特性（竖屏播放页、横屏锁定、手机边缘右滑返回与底部系统 TabBar）。
4. **导航栏保持**：iPad 保留底部 JS Liquid Glass 悬浮胶囊栏（`bottom-tab-bar`），不切换为 iPadOS 26 顶部 `UITabBarController`。

## 分阶段实施计划

- [x] 分支与 M 级任务记录创建
- [x] 全屏多页字幕面板解除 `UIUserInterfaceIdiomPhone` 限制
- [x] iPad 设置页接入 `NativeSettings`、宽屏可读宽度与子页底栏隐藏
- [x] 播放器双击、锁屏拦截、手势与居中 HUD 对齐
- [x] 更新契约测试、宿主测试并通过 `make check` 及双设备真机安装
- [x] 跟进修复：iPad 全屏无动画同帧迁移消除黑屏闪烁 + 移除长按松手触发的 `scheduleAudioVideoResyncIfNeeded` 关键帧回跳（新增 `fullscreenRotationContract.test.js` iPad 契约校验，全量 652 tests 通过并重装双设备）
- [x] 跟进修复 2：修复「播完自动下一集」（补齐继续观看/同系列/同目录队列解析、远端合集与纯编号队列接续、解耦 `playbackEndMode` 回调守卫）与长按倍速升档主线程去阻塞/缓冲提升（全量 `make check` 121 suites / 654 tests 通过并重装双设备）
- [x] 跟进修复 3：解除同目录本地字幕 `loadDirectorySubtitle:` 在 VLCKit 4.x 下要求 `[self subtitleInventoryParseCompleted] && _subtitleInventoryResolved` 的死锁，改为实时内嵌轨就绪或本地解析完成任一满足即可挂载目录字幕（全量 `make check` 121 suites / 654 tests 通过并重装双设备）

## 验收与交接

| 标准/场景 | 环境与版本 | 准确命令/操作 | 通过/失败/未验证 | 截图或报告链接 |
| --- | --- | --- | --- | --- |
| 静态检查与全量单测 | macOS / Jest | `make check`（`tsc --noEmit`、`eslint .`、121 suites / 654 tests、`knowledge:check`、`git diff --check`） | 通过 | — |
| 手势策略宿主单测 | macOS / clang++ | `bash scripts/test-gesture-policy.sh` | 通过 | — |
| 显示宿主与亮度读写单测 | macOS / ObjC host | `python3 scripts/test-display-host.py`（92 assertions） | 通过 | — |
| 历史 EOF 宿主探针 | macOS / clang++ | `python3 scripts/test-player-eof.py` | Not Tested（既有旧 stub 缺 `applySavedVideoAdjustToPlayer` 等后续 selector，与本分支无关） | — |
| iPad 正式版编译与安装 | `iPad Pro 2022` (`Orvex`, `Release`) | `make install-device-release DEVICE=00008112-001E68A9112A201E`（保留数据，不自动启动） | 已安装待验收 | — |
| iPhone 测试版编译与安装 | `iPhone 17 Pro Max` (`OrvexRN Test`, `Test`) | `make install-device-fast DEVICE=00008150-001A1C441E38401C`（保留数据，不自动启动） | 已安装待验收 | — |
| iPad 真机交互与播放验收 | `iPad Pro 2022` (`Orvex`) | 核对全屏多页字幕面板、设置 AI 字幕页、左右双击 ±10s 与居中 HUD、锁屏拦截 | 未验证（待用户验收） | — |
