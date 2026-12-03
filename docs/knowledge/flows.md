# Orvex 关键跨层流程手册（`flow.*`）

本手册按统一结构梳理 Orvex 六条跨 TS / Native 的核心业务链路，帮助定位实现入口、资源所有权与验证边界。完整产品要求以 [OpenSpec 行为规格](../../openspec/specs/) 为准。

---

## 导入与授权进入媒体库

- **触发动作**：用户在首页或媒体库菜单点击「导入视频（单文件）」或「添加文件夹」。
- **入口与顺序**：
  1. `App.tsx` / `src/screens/LibraryScreen.tsx` 调用 `src/app/useMediaCatalog.ts`（`pickVideoReference` / `pickFolderRoot`）。
  2. `src/media/folderAccess.ts` 通过 `NativeModules.OrvexFolderAccess` 调用 `pickFileReference:` 或 `pickFolder:`（`ios/OrvexRN/Native/OrvexFolderAccess.mm`），在 `startAccessingSecurityScopedResource` 内提取最小安全书签及可选 `canonicalIdentity`（`v1:document:<vol>:<inode>`）。
  3. 目录通过 `acquireFolder:` → `listFolder:` 递归列出受支持媒体并经 `scanFolderRoot` 映射相对路径 `Folders/<rootUUID>/<entryUUID>`。
  4. `src/media/referenceCatalog.ts` / `folderLibrary.ts` 基于持久文件身份核验查重后经 `libraryStore.saveLibrary` 与 `saveFolderLibrary` 持久化并刷新展示（注入运行期瞬态 `fileGrant`/`folderGrant`）。
- **状态与资源所有者**：书签分别持久化于 `@orvex/file-reference-grants/v1` 与 `@orvex/folders/v1`（含 `.backup`）；主库 `@orvex/library/v1` 禁止存书签；目录扫描 lease 在完成/取消/`finally` 时释放。
- **失败与取消**：用户取消 picker（返回空/取消错误）不改库状态；文件夹子目录读取失败或扫描取消时保留未访问到的已有条目，不误删；持久身份无法确认时不按文件名合并。
- **关联契约**：`contract.media-identity`、`contract.persistence-recovery`。
- **现有验证**：`src/media/folderLibrary.test.ts`、`src/media/referenceCatalog.test.ts`、`__tests__/nativeFileReferenceContract.test.js`（逻辑与源码契约层）；iOS File Provider 长周期续期与真机多种盘符矩阵属未完全覆盖边界。
- **尚未确定的关系**：A1（损坏/未知 `@orvex/library/v1` 写覆盖保护）与 A2（受管下载目录同名回退）静态风险尚未修改代码。

---

## 播放器多形态呈现与会话交接

- **触发动作**：点击续播卡/剧集/历史进入播放器、点击全屏或旋转、退出播放页收起至迷你播放条或发起系统画中画。
- **入口与顺序**：
  1. `App.tsx` 生成单调 `sessionId` 打开 `src/player/PlayerScreen.tsx`，渲染单一 `OrvexVLCPlayer`（`src/native/OrvexVLCPlayer.tsx` ↔ `specs/OrvexVLCPlayerNativeComponent.ts` ↔ `ios/OrvexRN/Player/RCTOrvexVLCPlayer.mm`）。
  2. 原生打开来源后递增 `_viewGeneration`，创建绑定当前会话的 `VLCMediaPlayer`，挂载 `_videoView`、`OrvexDanmakuOverlayView`（位于画面之上、控件之下）、`_controlsContainer`、`OrvexPlaybackStatsHUDView`（非交互式悬浮 HUD，仅在开启且非画中画/投屏/选集时按 1 Hz 采样）与 `OrvexNativePiPDrawable`，并应用已保存的 `VLCAdjustFilter` 画面色彩配置（标准中性档关闭滤镜）。
  3. 切换横屏全屏由 `RCTOrvexVLCPlayer+ControlsAndPresentation.mm`（`attachFullscreenContent` / `restoreContentToHost`）在同一宿主内迁移 `_videoView`、`_danmakuOverlayView`、`_controlsContainer` 与 `_statsHUDView` 到 `OrvexFullscreenViewController`；切集保持全屏宿主。
  4. 启用 `@orvex/settings/mini-player/v1` 时退出详情页将同一 `OrvexVLCPlayer` 宿主移至隐藏覆盖层并显示底部 `MiniPlayerCard`（订阅 `miniPlaybackStore`）；进入系统 PiP 由 `OrvexNativePiPDrawable`（`vlckit4-pip-subtitle-compositor.patch`）合成画面与字幕。
- **状态与资源所有者**：会话态由 `sessionId` + `_viewGeneration` + `requestId` 守卫；屏幕原始亮度与按住对比原画态由原生 `RCTOrvexVLCPlayer` 保存与恢复；文件安全书签 scope 由当前原生播放会话持有。
- **失败与取消**：过期会话/代次事件被原生和 JS 双向丢弃；进入迷你窗、PiP、选集或退后台时暂停手势、弹幕渲染与 HUD 采样计时器并恢复亮度/临时倍速；关闭设置弹层自动退出原画对比并恢复当前调色；Seek/暂停/缓冲/停播自动清零双窗口性能退化守卫；显式关闭触发立即进度保存与释放播放器。
- **关联契约**：`contract.playback-session`、`contract.media-identity`、`contract.native-build`。
- **现有验证**：`__tests__/nativePlaybackEnhancementsContract.test.js`、`__tests__/nativeSystemTabs` / `scripts/test-player-eof.py` / `scripts/test-system-pip-boundary.py` / `scripts/test-display-host.py`；多窗分屏与全格式真机旋转边界仍需持续验证。
- **尚未确定的关系**：PGS/HDR 扩展字幕在小窗下的系统合成边界以现有声明范围为准。

---

## 字幕选择、记忆与恢复

- **触发动作**：开播自动恢复历史字幕选择、用户在「主字幕 | 副字幕」双槽位切换内嵌/同目录/外挂/在线字幕或调节样式与延迟。
- **入口与顺序**：
  1. `VLCMedia` 解析完成后由 `OrvexModernProductionTracks` 输出可用轨道快照（`tracksJson`），切集先清空旧就绪状态避免旧轨抢先恢复。
  2. 原生按优先级检查同目录授权扫描（JS `subtitleDirectoryController` 结合 `@orvex/subtitle-directory-trust/v1` 回传 `subtitleDirectoryResult`）、迅雷/ASSRT 在线搜字（`OrvexOnlineSubtitleService` 下载至 `Application Support/Orvex/OnlineSubtitles/`）或 `OrvexSubtitleMemory`（`Application Support/Orvex/SubtitleMemory/` 按媒体指纹 SHA-256 的 `.plist`）。
  3. 选中轨道调用 `OrvexModernProductionTrackCommands`（底层 VLCKit 4.x `selectTextTracks:` / `deselectAllTextTracks`）并发挂载主副双轨；实时样式与自定义字体通过 `OrvexSubtitleStyle` + `orvex_vlc_set_live_subtitle_style` 生效；主槽无副轨冲突时写回记忆并在 seek/重开时通过 15s SPU 回溯补丁热加载。
- **状态与资源所有者**：目录显式信任归属 `@orvex/subtitle-directory-trust/v1`（`pending-v1` fail-closed）；时间偏移归属 `@orvex/settings/subtitle-delay/v1`（回读 VLC 微秒值确认）；外挂字幕会话副本存于 `Application Support/Orvex/ExternalSubtitles/<session UUID>/`。
- **失败与取消**：取消文件选择器通过 `_cancelledSubtitlePickers` 隔离迟到回调；非授权目录或失效 generation 的异步扫描结果直接丢弃；在线搜索失败保留明确提示。
- **关联契约**：`contract.playback-session`、`contract.persistence-recovery`、`contract.native-build`。
- **现有验证**：`__tests__/subtitleDirectoryController.test.ts`、`__tests__/nativeSubtitlePanelContract.test.js`、`__tests__/nativeSubtitleMemoryContract.test.js`、`scripts/test-subtitle-restore-lifecycle.py`、`scripts/test-modern-production-tracks.sh` 与 2026-11-26 `subtitle-system-v2` 归档验收记载；ASS 极端特效与纯 HTTPS 兜底矩阵仍有限制。
- **尚未确定的关系**：`startAISubtitleGenerationForRequestId:` 失败分支归属风险（见下条 AI 字幕流程及 A3）。

---

## 端侧 AI 字幕生成与挂载

- **触发动作**：用户在字幕面板点击「AI 离线生成字幕」，或在生成过程中点击「取消 AI 字幕生成」。
- **入口与顺序**：
  1. JS/原生面板触发请求经 `RCTOrvexVLCPlayer+Subtitles.mm`（`startAISubtitleGenerationForRequestId:`）发起，或设置页经 `src/settings/useAISubtitleSettings.ts` 与 `src/subtitles/aiSubtitles.ts` 管理模型/镜像源（`hf-mirror` / `huggingface`）。
  2. 原生桥接 `OrvexAISubtitlesModule.m`（`OrvexAISubtitleBridge`）调用 Swift 协调器 `OrvexAISubtitleService.swift`：先查 `Application Support/Orvex/AISubtitles/<sha256>.json` 缓存，未命中则进串行 `OperationQueue`。
  3. 流水线依次执行：`OrvexAudioExtractor`（MP4/MOV 走 `AVAssetReader`，MKV 等走离屏 `VLCMediaPlayer` `:sout` WAV）→ `OrvexWhisperEngine`（Metal GPU + Silero VAD）→ `OrvexLocalLLMTranslator`（仅导出 `_llama_*` 的 `llama.xcframework`）或 iOS 26 `OrvexAITranslator` → 生成 `.srt` 并缓存后通过 completion 挂载至主/副槽并写回 `OrvexSubtitleMemory`（`route="ai"`）。
- **状态与资源所有者**：模型配置 5 键存 `NSUserDefaults`（`orvex.aiSubtitles.*`）；模型与字幕均置 `isExcludedFromBackup = true`；模型下载 `.part` 断点续传由 `OrvexAIModelManager.swift` 管理。
- **失败与取消**：`cancelGeneration:` 在安全检查点中止识别/翻译并广播 `OrvexAISubtitlesStateChanged`；正常成功分支校验 `weakPlayer` / `weakMedia` / `_viewGeneration` / `_sessionId`。
- **关联契约**：`contract.playback-session`、`contract.native-build`、`contract.persistence-recovery`。
- **现有验证**：`__tests__/aiSubtitles.test.ts` 与 `openspec/specs/ai-subtitles/spec.md`（以及 2026-11-26 合入记录）；缺少 `host`/`device` 对多音轨提取矩阵的全覆盖验证。
- **尚未确定的关系**：**[已知静态风险 A3 / confirmed-static]** `RCTOrvexVLCPlayer+Subtitles.mm` `startAISubtitleGenerationForRequestId:` 的失败/空结果分支在核对会话与代次前即修改 `_aiSubtitleStatusNotice` 并刷新面板。

---

## 下载完成后进入媒体库

- **触发动作**：本地下载任务完成所有分片或种子文件，或者用户在「后端与网盘」界面显式将 OpenList 文件拉取到本地下载队列。
- **入口与顺序**：
  1. 原生引擎（`OrvexLibTorrentEngine`、`OrvexHTTPDownloadEngine` 或 `OrvexHLSDownloadEngine`）完成数据落盘、校验/解密组装与旁置进度清理后，在 `OrvexDownloadManager.mm` 发出 `OrvexDownloadTaskCompletedNotification`。
  2. `OrvexDownloadBridge.mm` 监听通知并向 JS 派发 `onDownloadCompleted` 事件。
  3. `src/downloads/downloadBridge.ts`（`subscribeCompleted`）触发 `App.tsx` 的完成监听回调（`downloadBridge.subscribeCompleted` → `syncDownloadedRef.current(task.savePath)`），调用 `src/app/useMediaCatalog.ts` 的 `syncManagedDownloadsFolder`。
  4. `syncManagedDownloadsFolder` 通过 `OrvexDownloadBridge.ensureManagedDownloadsBookmark` 获取 `Documents/OrvexDownloads` 容器相对身份书签，经 `folderAccess.acquire` 匹配/注册受管 `FolderRootV1` 并执行 `scanFolderRoot`，将视频及同目录 `.srt`/`.ass`/`.xml` 自动入库供「立即播放」与字幕/弹幕识别。
- **本地与远端路由重要区别（严禁混为一谈）**：
  - **仅本地原生下载任务**（magnet / torrent / HTTP / HLS 及从 OpenList 触发的「高速下载到本机」本地任务）会落盘 `Documents/OrvexDownloads/` 并触发上述完成事件与自动入库。
  - **推送至远端 aria2 JSON-RPC、qBittorrent WebUI 或 OpenList 离线任务**的任务文件停留在远端服务器目录中，仅通过 `src/downloads/remoteRpcClient.ts` 在下载队列轮询远端状态与进度控制，**不会自动写入本地 `Documents/OrvexDownloads` 或触发 `syncManagedDownloadsFolder`**；需另行在 OpenList 网盘浏览器发起本地下载方能入本地库。
- **状态与资源所有者**：本地落盘事实文件与旁置 `.orvexpart`/`.resume` 由 `OrvexDiskTruthStore` 与单串行 `_authorityQueue` 管理；受管目录根保存于 `@orvex/folders/v1`；媒体索引归 `@orvex/library/v1`；清空媒体记录保留受管目录磁盘文件本体。
- **失败与取消**：HTTP 403/410 进入 `expired` 后若携带 `extractorHint`，`useDownloadController` 自动调用 `src/downloads/extractors.ts` `runIdempotentExtract` 并触发等价长度校验 `relinkHttpDownload`；取消/删除任务（`deleteFiles=YES`）清理占位与旁置进度文件。
- **关联契约**：`contract.media-identity`、`contract.persistence-recovery`、`contract.native-build`。
- **现有验证**：`src/downloads/downloadBridge.test.ts`、`src/downloads/extractors.test.ts`、`src/downloads/remoteRpcClient.test.ts`、`__tests__/nativeDownloadContract.test.js`，以及归档任务 `2026-12-01` / `2026-12-02` 中记载的 Release 构建、装机与人工验收；跨所有远端服务器版本的兼容性仍未全矩阵验证。
- **尚未确定的关系**：**[已知静态风险 A2 / confirmed-static]** `useMediaCatalog.ts` `syncManagedDownloadsFolder` 仍含 `|| root.name === managed.name` 按名称回退风险，遇到同名不同身份目录时可能扫描错授权目录。

---

## DLNA 投屏与本地续播恢复

- **触发动作**：用户在播放页或全屏控栏点击投屏图标选中渲染器、在遥控态拖动/切集，或点击「结束投屏」/电视断连。
- **入口与顺序**：
  1. `src/cast/dlnaCastBridge.ts`（或原生浮层 `RCTOrvexVLCPlayer+Cast.mm`）调用 `OrvexDLNACastManager` 启动免组播单播发现（`OrvexDLNADiscovery` 并发 `/24` UDP 探测、校验 `orvex.dlna.recentDevices.v1`、支持手动 IP 探测）。
  2. 选中渲染器后，`RCTOrvexVLCPlayer+Cast.mm` 记录本地当前进度、暂停本地 `VLCMediaPlayer`、禁用 `OrvexNativePiPDrawable` 并隐藏与暂停 `OrvexDanmakuOverlayView` / `OrvexDanmakuHeatmapView`。
  3. `OrvexDLNACastManager` 启动 `OrvexLocalMediaServer`（绑定 Wi-Fi `en0` IPv4、生成 128-bit 随机 Session Token、提供视频 `HTTP 206 Range` 供流及可选 UTF-8 `.srt` 字幕端点、独立持有安全书签租约），经 `OrvexDLNAClient` SOAP 下发 `SetAVTransportURI` 与 `Play`。
  4. 投屏期间每秒轮询 `GetPositionInfo` / `GetTransportInfo`，发 `orvexDLNACastStateChanged` 与播放进度更新 `miniPlaybackStore`、5 秒节流检查点及迷你卡遥控状态；自然播完按 `endMode` 推进下一集并重签 Token/URL。
  5. 用户结束投屏或电视异常断开时，调用 `stopCastingAndRestoreLocal:`，停止本地 HTTP 服务并释放独立书签租约，将最近已知 `positionMs` 精准 seek 回写的本地 `VLCMediaPlayer` 后恢复控栏与弹幕/PiP 可用状态。
- **状态与资源所有者**：本地安全书签独立租约与端口由 `OrvexLocalMediaServer` / `OrvexDLNACastManager` 持有；最近设备存 `NSUserDefaults`（`orvex.dlna.recentDevices.v1`）；历史进度继续归 `@orvex/library/v1`。
- **失败与取消**：无 Wi-Fi、本地网络权限被拒或电视无响应时返回结构化中文错误提示并释放 socket/租约，不影响原本地播放文件。
- **关联契约**：`contract.playback-session`、`contract.media-identity`、`contract.native-build`。
- **现有验证**：`src/cast/dlnaCastBridge.test.ts`、`__tests__/nativeCastContract.test.js`、`openspec/changes/archive/2026-12-01-add-dlna-casting/tasks.md` 记载的海信电视局域网发现与起播验收；外挂字幕在多品牌电视渲染器的兼容差异属已声明限制。
- **尚未确定的关系**：不同厂商 UPnP 固件在 Seek `REL_TIME` 与自然 `STOPPED` 状态上报上的长尾兼容差异尚需多机型覆盖。
