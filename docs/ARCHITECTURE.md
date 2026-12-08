# Orvex RN 架构现状

更新日期：2026-12-02。本文件只记录 React Native 实现。启用候选开关、构建通过、真机安装和功能验收是不同状态。统一知识入口见 [docs/INDEX.md](INDEX.md)，现行行为规格见 [OpenSpec](../openspec/specs/)（注：根目录 `specs/` 为 RN Codegen 组件声明，非行为规格）。

## 平台与依赖

- UI/业务入口：React Native 0.88.1，React 19.3，TypeScript，New Architecture（Fabric）。
- 原生视图与模块桥接：7 个 Fabric Native Components（`OrvexVLCPlayer`、`OrvexGlassSurface`、`OrvexThumbnail`、`OrvexSymbol`、`OrvexSystemTabs`、`OrvexEdgeBackView`、`OrvexSettings`，声明位于根目录 `specs/*.ts`）、7 个 NativeModules（`OrvexFolderAccess`、`OrvexThunderAuth`、`OrvexAISubtitles`、`OrvexDanmaku`、`OrvexDLNACast`、`OrvexDownloadBridge`、`OrvexTestDiagnostics`）以及 `@expo/ui` 58.0.28（SwiftUI Menu/Button 试点）。
- Apple UI：iOS/iPadOS 26+，UIKit/SwiftUI 系统控件与 Liquid Glass 原生效果；统一设计令牌与实色内容原语见 [DESIGN_SYSTEM.md](DESIGN_SYSTEM.md)。
- 正式默认播放、AI 与下载引擎：`VLCKit 4.x`（`local_pods/VLCKit`，启用 `ORVEX_MODERN_PRODUCTION_MEDIA_PARSE=1` 与 `ORVEX_NATIVE_PIP_DRAWABLE=1`，附带 5 项本地补丁）、静态 `WhisperCpp`（Metal + Silero VAD）、符号隔离动态 `LlamaCpp`（仅导出 `_llama_*` 避免与 Whisper `_ggml_*` 冲突）以及静态 `LibTorrent`（`-fvisibility=hidden` 隔离，`libtorrent-rasterbar 2.x` + OpenSSL 3 + Boost）。上述构建配置当前面向 `ios-arm64` 真机 slice。
- 应用标识：`dev.orvex.orvex.rn`。

以上是批准的技术基线；具体版本集成、Xcode 构建、模拟器架构、文件访问和播放器行为须看验证记录，不以依赖声明推断成功。详见 [原生构建契约](knowledge/native-build.md)。

## 初始职责边界

```text
React Native / TypeScript
  页面、应用流程、展示状态、用户操作
          │ Fabric props/events
          ├────────────── Native Liquid Glass Views (UIKit/SwiftUI)
          └────────────── OrvexVLCPlayer（Fabric / UIKit）
                                  │
                         iOS 文件授权 → 当前播放会话 → 对应 VLC 引擎
```

- React Native 维护页面组合、跨页面产品状态与局部 `ErrorBoundary` 恢复边界；媒体库实时播放进度通过 `miniPlaybackStore` 与 5 秒节流检查点解耦根组件重渲染，播放器偏好由 `playerPreferenceStore` 单点驱动。
- 原生视觉层负责采用系统 Liquid Glass 的导航、标签栏（`OrvexSystemTabs`）、原生分组设置（`OrvexSettings`）、边缘返回手势（`OrvexEdgeBackView`）、弹层与工具操作；玻璃表面不承担媒体播放逻辑。
- Fabric `OrvexSymbol` 通过 `materialIconMap` 将符号名映射为 `MaterialIcons-Regular.otf` 字形码点传给原生视图渲染；图标尺寸与颜色由 RN props 控制，不依赖 JS 第三方图标包。
- `OrvexThumbnail` 与 `OrvexThumbnailCache` 按可视区域按需异步生成和缓存视频缩略图（文件夹来源用 `AVAssetImageGenerator` 在单次请求范围持有 scope，旧 `Imports` 与授权副本可回退 VLC）。
- `VLC Player View` 管理 VLC 播放器实例、视图挂载、媒体状态和释放；JS 接收必要事件并发送用户命令。iOS 输出音量通过隐藏在同一 Fabric host 的 `MPVolumeView` 设置，并由 `AVAudioSession.outputVolume` 观察；显示亮度由原生播放器读取/设置 `UIScreen`，保存进入播放时的原值并在最小化、后台、全屏退出和视图回收时恢复。
- 播放画面触摸手势由原生播放器视图识别，滑动和播放命令绑定当前 session/view generation；关闭手势时保留单击控件显隐。手势偏好与速度、画面适配等共用 `player-controls/v1`，老数据缺少该字段时默认开启。
- JS `libraryState` 管理 schema v1 媒体/历史状态，`libraryStore` 通过 AsyncStorage 键 `@orvex/library/v1` 持久化。视图只显示这些真实记录，不填充样例媒体。
- 文件夹来源另由 `folderLibrary` 使用 `@orvex/folders/v1` 保存根目录安全书签和相对目录条目，并用 `@orvex/folders/v1.backup` 保护最近有效快照，不更改 library schema v1。主索引 JSON/结构损坏或未知 schema 时回退到有效备份；写入只有在当前主索引有效时才先更新 backup，恢复后的首写不会覆盖唯一可恢复副本。iOS `OrvexFolderAccess` NativeModule 由系统文件夹 picker 建立 minimal security-scoped bookmark；TS 从不接收绝对路径。扫描 lease 在完成/取消后释放，thumbnail service 在单次请求内解析并持有 scope，文件夹来源只用 AVAssetImageGenerator；取消请求后由 generator completion callback 持有 scope 到实际完成。Imports 缩略图仍可回退到 VLC。播放器在当前媒体生命周期内持有 scope；release/switch/recycle 时停止访问。picker、书签解析后的根/子项元数据读取都在对应 scope 内；metadata read failure 与实际 symlink 分开拒绝。原生目录与播放路径拒绝 `..`、绝对路径和符号链接，并对 root/target 使用同一 symlink-resolved、standardized 路径形式做边界比较。RN 仅在 player/thumbnail props 和本进程队列 JSON 中临时传 bookmark；切集前按当前 root bookmark 和 entry path 重建 queue snapshot；库媒体行只保留 root UUID、entry UUID、根相对路径与 available，合成 media ID 为 `Folders/<rootUUID>/<entryUUID>`。
- `animeFilename` 仅从本地文件名派生展示标题、季/集数和年份，不会重写文件名或媒体 UUID；在此基础上，`src/metadata/`（`BangumiClient`、`MetadataController`、`metadataStore`、`AnimeMetadataSheet`）已接入 Bangumi API 检索、串行限流匹配、人工确认与按确认作品聚合（仅发送整理后标题，不上传文件路径或媒体）。
- 已注册的 `@orvex/*` AsyncStorage 持久化键、原生 `NSUserDefaults` / 文件缓存、备份恢复与重置边界见 [DATA_MODEL.md](DATA_MODEL.md) 与 [持久化恢复契约](knowledge/persistence-recovery.md)；非测试源码中的固定 `@orvex/` 键清单由 `docs/knowledge/generated/storage-keys.json` 自动提取。
- AsyncStorage 3.1.1 的 iOS TurboModule 在 RN 0.88 New Architecture 下需要显式 provider。应用自有 `OrvexRNDependencyProvider` 在 `moduleProviders` 中注册 `RNAsyncStorage`；它补足当前 codegen 生成的空映射，不修改依赖源码、Pods 或生成代码。模拟器已经验证存储读取、外观值写入及进程重启后的恢复；真实文件写入与真机恢复仍待验证。
- 单文件「导入视频」现在使用系统文档选择器原地打开，保存独立的安全书签，不复制、移动或修改原文件。引用和目录来源分别授权，播放与缩略图按需解析、协调读取并在使用期间持有作用域；解析失败保留媒体和历史以便重新授权。库和历史继续使用稳定媒体 ID。旧 `Imports/...` 副本仍可读取，不自动迁移或删除。
- Fabric `OrvexVLCPlayer` props 提供 `sourcePath`、`sourceMediaId`、`sessionId`、`startPositionMs` 和确认队列快照；播放事件携带 session ID 和相对路径/分集索引。原生过滤旧 VLC player 对象回调，JS 也丢弃过期 session、generation 与队列选择事件。原生全屏控制器在同一宿主内绘制分集缩略图选择层，并在切集时保留全屏呈现。
- JS 维护跨页的库/历史状态：约每 5 秒 checkpoint，暂停/结束/后台/退出播放器时立即排队保存；历史限制为最近 100 个媒体 UUID，时间单位为毫秒。详见 [ROADMAP](ROADMAP.md) schema 兼容说明。
- 文件引用与目录入口仅在已核实的持久文件身份一致时复用媒体 ID 和续播。未确认、同名不同文件或旧副本不自动合并；书签能打开也不单独作为去重证据。原生路径、过时授权或过期会话不得被旧回调重新发布。详见[单文件引用与查重](tasks/file-reference-dedup/task.md)。

## 系统画中画、双字幕系统、端侧 AI、弹幕、投屏与探索下载（已集成）

- **原生系统画中画（`OrvexNativePiPDrawable`）**：已随 `feature/ios-native-pip` 在正式构建中启用（`ORVEX_NATIVE_PIP_DRAWABLE=1`）。复用当前 `OrvexVLCPlayer` 会话与画面/字幕合成控制器（`vlckit4-pip-subtitle-compositor.patch`），竖屏与横屏播放页均在 `pipReady && !pipActive` 时展示画中画入口。（实验诊断开关 `ORVEX_CANONICAL_ASS_*` 保持关闭为 `0`。）详见 [播放会话契约](knowledge/playback-session.md)。
- **字幕系统 V2（`subtitle-system-v2`）**：由 `OrvexModernProductionTracks.{h,mm}`、`OrvexSubtitleStyle.{h,mm}`、`OrvexOnlineSubtitleService.{h,mm}`、`OrvexSubtitleMemory.h` 及 `vlckit4-ass-style-overrides.patch`、`vlckit4-subtitle-live-style-and-seek.patch` 协同支撑；支持 `主 | 副` 双轨并发（`selectTextTracks:`）、同目录与导入字幕解禁、迅雷直链/可选 ASSRT 在线搜字下载、ASS/SSA 选择性样式覆盖、自定义 `.ttf/.otf/.ttc` 字体导入、播放器零重开实时样式钩子（`orvex_vlc_set_live_subtitle_style`）以及 seek / 中途退出重进 / 切轨字幕热加载。
- **端侧离线 AI 字幕（`OrvexAISubtitles`）**：`OrvexAudioExtractor`（MP4/MOV 走 `AVAssetReader`，MKV 等走离屏 `VLCMediaPlayer` `:sout` WAV）→ `OrvexWhisperEngine`（Metal + Silero VAD）→ `OrvexLocalLLMTranslator`（`llama.xcframework`）或 iOS 26 `OrvexAITranslator`，生成 `.srt` 经 `OrvexSubtitleMemory`（`route="ai"`）复用与挂载。
- **原生 120Hz 弹幕（`OrvexDanmaku`）**：`src/danmaku/`（`danmakuBridge.ts`、`DanmakuSettingsModal.tsx`）+ `ios/OrvexRN/Danmaku/`（`OrvexDanmakuOverlayView` 120Hz `CADisplayLink`、`OrvexDanmakuHeatmapView`、`OrvexDanmakuService` 16MB MD5 + 弹弹play v2 / HTTPS 反代 7 天缓存）+ `RCTOrvexVLCPlayer+Danmaku.mm`；在迷你窗、系统画中画、选集层与 DLNA 投屏期间自动隐藏并暂停渲染。
- **DLNA 局域网投屏（`OrvexDLNACast`）**：`src/cast/dlnaCastBridge.ts` + `ios/OrvexRN/Cast/`（`OrvexLocalMediaServer` 本地 `206 Range` 供流、`OrvexDLNADiscovery` 免组播单播三件套、`OrvexDLNAClient` UPnP SOAP、`OrvexDLNACastManager` 状态机与安全书签租约）+ `RCTOrvexVLCPlayer+Cast.mm`；投屏时暂停本地 VLC、禁用 PiP 与弹幕、由远端进度推进 `miniPlaybackStore` 与历史，结束后回写本地续播位置。
- **资源探索与下载引擎（`OrvexDownloadBridge`）**：第 5 标签页 `ExploreDownloadsScreen` + `src/downloads/`（RSS/Atom/Torznab/无 `eval` JSON 搜片、无 `eval` 幂等直链提取、aria2 / qBittorrent / OpenList 远端 RPC 与动态 `/api/public/offline_download_tools` 离线工具选择）+ `ios/OrvexRN/Downloads/`（`OrvexLibTorrentEngine`、`OrvexHTTPDownloadEngine` 并发分片/动态窃取/`.orvexpart`/`Relink`、`OrvexHLSDownloadEngine` M3U8 + AES-128 解密、`OrvexDiskTruthStore` 与单串行 `_authorityQueue` `OrvexDownloadManager`）；本地受管目录 `Documents/OrvexDownloads` 完成后通过 `OrvexDownloadTaskCompletedNotification` → `App.tsx` → `syncManagedDownloadsFolder` 自动扫描入库。
- **远程媒体库与网盘直连（`src/mediaServer/`）**：统一支持 `Emby` / `Jellyfin`（`embyJellyfinClient.ts`、`RemoteLibraryBrowser`、`RemoteWorkDetailModal` 与 `Sessions/Playing` 双向进度同步）、**迅雷云盘直连（`OrvexThunderAuth` 原生桌面模式 `WKWebView` 官网登录授权 + `thunderClient.ts` Web API 原画起播/自动续签/云离线）** 与 `OpenList` / `WebDAV`（`openListMediaClient.ts`、`webdavClient.ts`、`RemoteTreeBrowser` 按层懒加载浏览与同目录字幕/队列联动，`@orvex/remote-playback-history/v1` 本机续播记录）；所有密码与 Token 均隔离存储于 iOS Keychain，WebDAV 认证在 `RCTOrvexVLCPlayer` 内通过 `OrvexSecureStoreCopySecretForKey` 同源校验后内存直读，迅雷直链通过 `sourceHttpUserAgent` 透传桌面 UA。

## 模块化代码布局

- **前端（TypeScript / React Native）**：[`App.tsx`](../App.tsx) 保持为顶层应用壳层与导航路由协调（严格低于 1200 行）；核心状态、页面与组件分布于 [`src/app/`](../src/app)、[`src/screens/`](../src/screens)（`LibraryScreen`、`HistoryScreen`、`WorkDetailScreen`、`SettingsScreen`、`ExploreDownloadsScreen`）、[`src/player/`](../src/player)、[`src/media/`](../src/media)、[`src/metadata/`](../src/metadata)、[`src/subtitles/`](../src/subtitles)、[`src/danmaku/`](../src/danmaku)、[`src/cast/`](../src/cast)、[`src/downloads/`](../src/downloads)、[`src/settings/`](../src/settings) 与 [`src/ui/`](../src/ui)。
- **iOS 原生（Objective-C++ / Swift）**：入口声明与各领域模块拆分为 `specs/*.ts` Codegen 声明、[`ios/OrvexRN/Native/`](../ios/OrvexRN/Native)、[`ios/OrvexRN/Player/`](../ios/OrvexRN/Player)（`RCTOrvexVLCPlayer` 及 `GesturesAndHUD`、`ControlsAndPresentation`、`EpisodePicker`、`Popovers`、`Enhancements`、`SubtitlePanel`、`Subtitles`、`Danmaku`、`Cast` 类别）、[`ios/OrvexRN/AISubtitles/`](../ios/OrvexRN/AISubtitles)、[`ios/OrvexRN/Danmaku/`](../ios/OrvexRN/Danmaku)、[`ios/OrvexRN/Cast/`](../ios/OrvexRN/Cast) 与 [`ios/OrvexRN/Downloads/`](../ios/OrvexRN/Downloads)，并由 `__tests__/modularArchitectureContract.test.js` 等原生契约测试持续守护体量与零头文件实现约束。
- **跨层知识索引**：[媒体身份](knowledge/media-identity.md)、[播放会话](knowledge/playback-session.md)、[持久化恢复](knowledge/persistence-recovery.md)、[原生构建](knowledge/native-build.md) 与 [六条关键流程](knowledge/flows.md)。

## 尚待验证的边界

- RN 0.88.1、Xcode 当前版本与 `VLCKit 4.x` / `WhisperCpp` / `LlamaCpp` 的真机 `arm64` 维护与多格式解码回归。
- Fabric 视图卸载、重挂、旋转、iPad 多窗口以及 VLC 渲染层与 RN overlay 的合成表现。
- 用户选择文件后的访问期限、重启恢复、音频会话、中断处理、字幕/音轨选择与播放事件顺序。
- 本地媒体库支持原地单文件引用、iOS 安全书签目录源，并兼容既有 Imports 副本；目录索引与主库分开持久化，重新授权失败保留旧条目/历史；**完整且目录可读的重新扫描发现文件已在磁盘删除时，同步从目录索引、主库及孤立历史中移除该条目**（若该媒体同时被其他来源支撑，则刷新 `sourceKind` 保留存活来源），取消扫描或某子目录读取失败时保留未访问条目；支持同名目录消歧、手动移除失效文件夹与失效单文件引用。媒体库页和播放详情均可浏览目录/breadcrumb，播放详情支持目录与队列的搜索及仅未播放筛选，同目录播放维持同一个播放器 host 中的队列切换；详情的 Bangumi collection 视图可与目录浏览切换。宽屏详情用左右两列，窄屏列表随同播放器页面纵向滚动。外部 Files provider 的长周期书签续期、设备重启恢复、大目录性能及多编码真机播放矩阵仍需持续完善。
- 原生全屏选集通过当前 session/generation 回传索引，切集时保留 fullscreen controller 和 video view；长周期真机多尺寸与连续旋转矩阵仍需持续回归。
- `VLCKit`（LGPL-2.1，见 `local_pods/VLCKit/COPYING.txt`）、`whisper.cpp` / `llama.cpp` 的开源许可证文本与分发合规材料。

## 参考

产品方向与经验原则见 [PRODUCT_VISION.md](PRODUCT_VISION.md)。旧 Flutter 验证资料只作为历史观察，不表示 RN 层已有同等行为。


## 同目录字幕推荐与明确作品确认（隔离候选）

`src/subtitles/subtitleDirectoryController.ts` 只借用当前已授权 folder lease，扫描视频直接父目录，并在每个异步边界核对 session / generation / 当前媒体、根授权与作品。纯 matcher 产生推荐和唯一候选，UIKit 保留最终智能开关、手动意图与 VLC 轨道来源防线。

目录确认独立存储在 `@orvex/subtitle-directory-trust/v1`，键域包含稳定根身份、根记录 ID、严格直接父路径及已确认 Bangumi 作品；无书签或新权限。pending-v1 标识只删除未完成确认或待撤销范围，不恢复旧信任副本。没有稳定作品/根身份则仅推荐/手动。具体边界、失败恢复及未验收项见 [任务记录](tasks/subtitle-match-trust/task.md)。
