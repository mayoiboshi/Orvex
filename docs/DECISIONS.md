# Orvex RN 技术决定

本页只记录当前明确选定的方案和其验证状态。计划、实现与验收分开陈述。

## D1：独立 React Native 实现

- 选择 React Native 0.88.1 稳定版及 New Architecture；RN 仓库与 Flutter 源仓库分离，Bundle ID 使用 `dev.orvex.orvex.rn`。
- 原因：单独建立 RN 技术路线，避免覆盖 Flutter 安装和数据。
- 状态：已批准；工程与版本集成结果见本地提交和验证记录。

## D2：最低 iOS/iPadOS 26，原生 Liquid Glass

- 首版最低系统为 iOS/iPadOS 26。导航、标准控件与定制玻璃表面通过 UIKit/SwiftUI 官方 API 呈现。
- 原因：Liquid Glass 是 26 系统 API，用户接受不支持更早系统。
- 边界：普通模糊/半透明不是 Liquid Glass；视频内容本身不加玻璃层。实际界面须在 iOS 26 模拟器观察。

## D3：正式播放引擎升级为 VLCKit 4.x（已取代原 MobileVLCKit 3.7.5）

- **[已被 `feature/ios-native-pip` + `feature/subtitle-system-v2` 升级取代]** 初版使用 MobileVLCKit 3.7.5；自 `da230a1` 起 `main` 正式目标切换为源码定制的 `VLCKit 4.x`（`local_pods/VLCKit`，基于 `3d0f0fa7`，`ORVEX_MODERN_PRODUCTION_MEDIA_PARSE=1`、`ORVEX_NATIVE_PIP_DRAWABLE=1`），集成系统画中画合成、ASS 字体回退、ASS 选择性样式覆盖、实时零重开样式同步及 seek/切轨字幕热加载 5 项本地补丁。
- 许可证文本与静态归属保留于 `local_pods/VLCKit/COPYING.txt` 与 `openSourceLicenses.json`。

## D4：GitHub 远端协作与分支交付闭环（已更新）

- 经用户明确授权已配置 GitHub 远端 `origin`（`git@github.com:mayoiboshi/Orvex.git`，原仓库名 `orvex_rn`，2026-12 重命名；本地工作目录仍为 `orvex_rn`）。新功能在 `feature/*`（含原型），缺陷修复在 `bugfix/*`，杂项与架构整理在 `chores/*` 进行；真机验收通过后合入 `main` 并推送 `origin/main`。
- 不将个人开发凭据、签名私钥、本机缓存、构建产物或私人媒体提交入库；不得继承 Flutter App 的设备安装授权而覆盖其 App。

## D5：版本化 RN 媒体库（单文件复制策略已被 D10 取代）

- **[部分已被 D10 取代]** 初版将用户选中的单个文件复制进 `Documents/Imports/<UUID>/<safe filename>`；自 D10 起，新选单文件与文件夹均改用 iOS 原地安全书签引用（不复制原文件），旧 `Imports/` 副本仅保留只读兼容与播放能力。
- `@orvex/library/v1`（schemaVersion 1）作为媒体与播放记录主索引的决定继续有效：业务身份为 UUID，历史保存毫秒进度且最多 100 条；坏记录按条隔离；不读取/导入 Flutter App 私有数据。
- 状态：已集成并用于设备测试；详见 `docs/DATA_MODEL.md`。

## D6：字幕同步延迟使用独立偏好与 VLC 回读

- 采用 `@react-native-community/slider` 5.2.2 稳定版（精确锁定），在 RN 播放页 page sheet 提供 -10 至 +10 秒、0.1 秒步进的延迟设置。
- 偏好保存在 `@orvex/settings/subtitle-delay/v1`，不改变媒体库 schema 或 `player-controls/v1`。仅当 Native VLC 对匹配会话/代次/请求的 `currentVideoSubTitleDelay` 回读与目标值相符时确认 UI；手动设置确认后再持久化。每个新 media generation 等字幕轨道状态 ready 后恢复一次。
- 原生 bridge 以微秒读写 `VLCMediaPlayer.currentVideoSubTitleDelay`；同时在播放器全屏暗色卡片「字幕设置」中提供 `-0.5s` / `恢复同步` / `+0.5s` 快捷步进，二者共用 `OrvexSubtitleStyle` / `subtitleDelay` 同步语义。
- 状态：已随 `subtitle-system-v2` 合入 `main` 并完成真机验收。

## D7：最小化播放保留 VLC Fabric 宿主

- 播放页最小化时不卸载 `OrvexVLCPlayer`。将同一播放器页面保留在全屏覆盖层中并隐藏，底层继续显示标签页；展开时复用同一 Fabric host、sessionId、媒体和分集队列。最小化按原版行为暂停，迷你卡通过同一受 session/generation/requestId 校验的 `playPause` 命令继续播放；显式关闭仍 checkpoint 并释放 host。
- 原因：RN 原先将播放器页与 Fabric host 绑定，离开播放页会销毁 VLC 视图并结束当前会话；复用该 host 才能保留原位置与队列，而无需重开媒体。
- 状态：RN 状态测试确认 host 实例、会话及队列身份跨最小化/展开保持；首页续播主卡恢复同一会话；iOS Simulator 构建通过。真实媒体、声音与真机行为仍未验收，见 STATUS。

## D8：原生全屏选集叠层复用当前 VLC 宿主

- UIKit 全屏由 `OrvexFullscreenViewController` 独立呈现，React Native `Modal` 不作为其选集覆盖层。选集按钮与横向缩略图队列直接挂在该控制器内，队列数据来自 RN 当前播放快照；选中索引回传后由 RN 校验 session/generation 并选择媒体。
- 切队列媒体时，在原有全屏控制器和 video view 内停止旧 VLC 播放器并打开新媒体，保持全屏方向与显示层所有权；不创建第二个并行播放器。
- 状态：RN 队列事件测试及 iOS Simulator build 通过；原生 overlay 真机/模拟器运行时画面、旋转及真实媒体切集未验收，见 STATUS。

## D9：触控手势与 iOS 音量/亮度控制

- 播放手势在原生 `OrvexVLCPlayer` 视图中识别：双击播放/暂停、横向滑动按屏幕宽度换算跳转时间、长按临时 2×、左侧竖滑亮度、右侧竖滑音量。`touchGestures` 写入现有 `player-controls/v1`，旧偏好没有此字段时默认开启；临时速率不覆盖用户默认速率。
- iOS 系统输出音量使用附着于当前窗口播放器宿主的 `MPVolumeView` 公开滑杆与 `AVAudioSession.outputVolume` KVO；系统音量不可用时退回 VLC 音量。屏幕亮度使用当前 `UIWindowScene` 屏幕的 `UIScreen.brightness`，保存并在最小化、应用失活、全屏退出和视图回收时恢复原值。iOS Simulator 明确返回系统音量/亮度不可用，不把 VLC 增益伪装成系统音量。
- 音量和亮度滑块通过 session/generation/requestId 保护并按控制类型合并拖动中的最新预览值；失败恢复到最后已确认值，不将显示控制写入偏好。真实物理音量、亮度和视频手势仍需真机验收，见 STATUS。
- 状态：兼容偏好/App 测试、实时预览合并与回滚测试、类型/Lint 检查和 iOS Simulator build 已通过；`MPVolumeView.showsRouteButton` 有上游弃用警告。真实视频、实体音量键和屏幕亮度仍 Not Tested，见 STATUS。

## D10：原地单文件引用和目录来源分别授权

- 新选单文件保存安全书签而非视频副本，不改变原文件。目录授权与单文件授权独立解析、独立续期，某一路失效不删除媒体或播放历史。
- 只有可核实的同一持久文件身份才允许跨入口复用媒体 ID，未知身份和同名不同文件保守分开。旧 Imports 仍按相对路径播放，不默认合并、迁移或清理。文件授权与候选引擎无关；详见[单文件引用与查重](tasks/file-reference-dedup/task.md)。

## D11：同一播放会话的系统画中画（已正式合入 `main`）

- 已通过 `feature/ios-native-pip`（`2611c96` / `da230a1`）将 `OrvexNativePiPDrawable` 与 `vlckit4-pip-subtitle-compositor.patch` 正式合入 `main`（`ORVEX_NATIVE_PIP_DRAWABLE=1`），在保持原有 RN 路由与 VLC 会话的前提下直接向 `VLCPictureInPictureWindowControlling` 发起系统画中画并在退出时回到原播放器。
- 原 `ORVEX_CANONICAL_ASS_*` 诊断开关继续保持 `0`。

## D14：端侧离线 AI 字幕架构与动态库符号隔离

- 采用静态 `WhisperCpp`（Metal + Silero VAD `ggml-silero-v5.1.2.bin`）+ 仅导出 `_llama_*` 符号的动态 `LlamaCpp`（防止与 Whisper `_ggml_*` 符号冲突）+ iOS 26 `TranslationSession` 兜底；全流程在串行 `OperationQueue` 内离线执行，结果写入 `OrvexSubtitleMemory`（`route="ai"`）复用。
- 模型与生成字幕均存入 `Application Support/Orvex/{AIModels,AISubtitles}` 并设置 `NSURLIsExcludedFromBackupKey = YES`。
- 状态：已随 `feature/ai-local-subtitles`（`8f27275`）合入 `main` 并通过真机验收。

## D15：字幕系统 V2（双字幕 + 选择性 ASS 覆盖 + 暗色卡片统一弹窗）

- 播放器字幕菜单扁平化为「主字幕 | 副字幕」双槽位（底层调用 VLCKit 4.x `selectTextTracks:` / `deselectAllTextTracks`），解除内嵌字幕对本地/网络/AI 字幕的互斥限制；仅当操作主槽位且无副字幕互斥冲突时写回 `OrvexSubtitleMemory`。
- 样式持久化归属原生 `OrvexSubtitleStyle`（`NSUserDefaults` + `Documents/SubtitleFonts/`）并通过 `orvex_vlc_set_live_subtitle_style` 原子钩子在 `vout_subpictures.c` / `libass.c` / `freetype.c` 实时热生效；配合 `input.c` / `mkv` 15s SPU 回溯与缓存回放修复 seek 与中途重进/切轨延迟问题。
- 播放器内嵌弹窗（字幕、倍速、音轨、设置）统一采用暗色半透明卡片 + `OrvexSubtitleBarSlider` / 内联色板。
- 状态：已随 `feature/subtitle-system-v2`（`59fafa1`）合入 `main` 并于 2026-11-26 通过真机验收。

## D12：Orvex Glass V2 统一设计令牌与实色内容层边界

- 以 `src/ui/designTokens.ts` 作为全应用唯一视觉令牌真源（浅/深双语义色板、6 级同心圆角 `8/12/16/22/28/999`、4pt 间距网格、Dynamic Type 11 级字阶），并以 `src/ui/surfaces.tsx` 提供 `SurfaceCard`、`PageHeader`、`GlassActionCapsule`。
- Liquid Glass（`OrvexGlassSurface` / SwiftUI `glassEffect`）严格限定于导航栏、迷你播放器配件、操作胶囊、菜单与播放器浮控；列表行（`MediaRow`）、卡片与设置分组保持高对比实色容器，杜绝父子叠玻璃。既有播放器页面布局保持原样不变。
- 状态：已合入 `main` 并于 2026-11-22 通过 iPhone 17 Pro Max / iPad Pro 2022 双真机验收（见 [design-language](tasks/design-language/task.md)）。

## D13：目录完整重扫移除已删除条目与失效来源清理

- 当文件夹完整扫描完成且对应目录可读时，磁盘上已消失的文件条目直接从 `@orvex/folders/v1` 与 `@orvex/library/v1`（连同孤立播放历史）移除；仅在用户取消扫描或子目录读取失败时保留未访问条目；同目录重命名/移动仍按 `identity` 复用。
- 若同一媒体同时被单文件引用等其他来源支撑，移除某一来源时自动重绑 `sourceKind` 与访问字段而不删除存活来源。
- 媒体库文件夹选项菜单对同名目录做首子项消歧，支持「移除文件夹」与对失效单文件引用弹出「从媒体库移除」。
- 状态：已合入 `main` 并通过真机验收。

## D16：原生 120Hz 弹幕渲染与多源匹配

- 选用 `CADisplayLink`（`CAFrameRateRangeMake(60, 120, 120)`）+ `CALayer` 复用池 + 后台位图预热（`OrvexDanmakuOverlayView`）直接嵌入 `_videoView` 与 `_controlsContainer` 之间，并由 `OrvexDanmakuService` 结合同目录 `.xml`/`.json` 边车、16MB MD5 / 弹弹play v2（含 HTTPS 反代）提供 7 天缓存与关键词/正则屏蔽。
- 状态：已合入 `main`，详细规格见 [danmaku-system](../openspec/specs/danmaku-system/spec.md)。

## D17：免组播 DLNA 投屏与本地安全 HTTP Range 供流（取代早期“暂不交付”）

- **[取代早期 `ROADMAP` 未交付边界]** 采用 `Network.framework` 本地 `NWListener` HTTP `206 Range` 供流（`OrvexLocalMediaServer`，随机 128-bit Token + 独立安全书签租约）+ 免组播三件套单播发现（`OrvexDLNADiscovery`）+ UPnP SOAP 控屏（`OrvexDLNAClient`），仅需 `NSLocalNetworkUsageDescription`。
- 状态：已随 `add-dlna-casting`（[tasks](../openspec/changes/archive/2026-12-01-add-dlna-casting/tasks.md)）合入 `main`。

## D18：探索资源搜索与多线程本地 + 远端中继下载架构（取代“未决定下载架构”）

- **[已决定，取代原「未决定：下载架构」]** 探索标签页整合多协议搜片（RSS / Atom / Torznab / 无 `eval` JSON）、本地三引擎（静态 `LibTorrent`、`OrvexHTTPDownloadEngine` 并发分片与动态窃取 / `.orvexpart` / `Relink`、`OrvexHLSDownloadEngine` M3U8 + AES-128 解密）、无 `eval` 幂等提取自愈，以及远端 aria2 JSON-RPC / qBittorrent WebUI / OpenList 离线与网盘本地高速拉取。
- 本地引擎由 `OrvexDownloadManager` 单串行 `_authorityQueue` 管理状态并由 `OrvexDiskTruthStore` 维护 `Documents/OrvexDownloads/` 事实文件；完成后同步入库，保留与远端任务（不自动入本地库）的明确边界。
- 状态：已随 `add-resource-search-and-downloader` 与 `upgrade-downloader-engine-parity`（[tasks](../openspec/changes/archive/2026-12-02-upgrade-downloader-engine-parity/tasks.md)）合入 `main`。

## 未决定

- Android、macOS、Windows 支持；独立持久化数据库、远端同步与 Emby/Jellyfin 远程媒体源插件。
- schema v1 之后的数据格式升级/迁移协议（A1/A2/A3 三项静态风险已于 `bugfix/fix-static-risks-a1-a2-a3` 完成修复）。
- 除现有已落地页面之外的后续视觉细节。
