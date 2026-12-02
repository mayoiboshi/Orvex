# 仓库知识索引检索评估报告

- **任务**：`repository-knowledge-index`（`chores/repository-knowledge-index`）
- **基线提交**：`93b2b020f1310c7c19a3403b3644478547fe43b5`
- **评估方法**：**单次可用性检查（Single-pass usability check）** — 依据执行路线第 10.5 节实事求是声明，**本报告不属于 12 次完全上下文隔离的 A/B 对照实验**。
- **A 组基线冻结说明**：工作树起始于干净基线 `93b2b020f1310c7c19a3403b3644478547fe43b5`（`main` / `origin/main`），无额外生产源码未提交改动，因此 A 组对照视图即提交 `93b2b02` 原始检出。

## 1. 环境限制与未运行 12 次独立 A/B 的具体条件

1. 本次实施与评估运行在单一连续上下文的受控执行环境内；虽然仓库内已有干净基线提交 `93b2b02` 可用于构造 A/B 双视图，但当前工具环境中的 `research` 只读子 agent 继承系统配置且无 Shell 执行权限，无法与主执行会话完全对等地运行 `npm run knowledge:find` 且完全隔离上下文/任务计划内容，同时未申请外部独立多会话 API 预算。
2. 按照路线第 10.5 节要求，绝不伪造 12 次独立运行；下文如实呈现 B 视图下 `npm run --silent knowledge:find -- "<问题>" --limit 3 --json` 针对六道冻结问题的首次实测结果、跨层证据核对与可观测成本，并提供后续在外部多会话隔离条件下补跑 A/B 的冻结运行模板。

## 2. 六题单次可用性检查实测（首轮结果，零后续调参）

> 说明：六题均使用 `--limit 3 --json` 执行；每题在 `0.44s` 内完成返回，`token` 数量不可由本地 CLI 观测，按规范记为 `null`。

| 题号 | 冻结问题 | Top-3 命中条目与得分 | 返回字符 / 耗时 / Token | 覆盖入口与验证边界核对 | 单次自评（入口/跨层/约束/状态/可操作，满分 10） | 关键错误 |
| --- | --- | --- | --- | --- | --- | --- |
| Q1 | 当前正式构建使用哪条 VLC/PiP 路径？哪些内容属于旧候选？哪些具体行为有验证记录？ | 1. `capability.video-playback` (154)<br>2. `flow.playback-presentation` (134)<br>3. `contract.native-build` (132) | 10,440 字符<br>441 ms<br>`token: null` | 直接指向 `VLCKit 4.x` (`local_pods/VLCKit`)、`ORVEX_NATIVE_PIP_DRAWABLE=1`、`OrvexNativePiPDrawable.mm`、`scripts/build-modern-vlckit-pip.sh`、`patches/vlckit4-pip-subtitle-compositor.patch`；明确将 `MobileVLCKit 3.7.5` (`scripts/bootstrap-mobilevlckit.sh`) 标为已取代历史参照；引用 `docs/verification/STATUS.md`（recorded）与 `scripts/test-system-pip-boundary.py`（`native-host`）并保留多容器/PGS/多窗边界限制。 | 10 / 10（2+2+2+2+2） | 无（0 关键错误） |
| Q2 | 同一个视频从单文件和文件夹两个入口出现时，什么时候可以复用身份与进度？清空记录影响哪些数据？ | 1. `capability.media-library` (262)<br>2. `contract.persistence-recovery` (202)<br>3. `contract.media-identity` (104) | 8,697 字符<br>436 ms<br>`token: null` | 直接定位 `canonicalIdentity`（`v1:document:<vol>:<inode>`）是唯一合法复用依据，区分 `UUID` / `Folders/<rootUUID>/<entryUUID>` / `grant` / `root.name`；定位 `catalogReset.ts`（`pending-v1`）清空 4 组媒体/目录/书签/目录信任键并保留设置/元数据/下载来源/`Documents/OrvexDownloads/` 本体；同时标出静态风险 A1（损坏/未知 schema 覆盖）与 A2（受管目录同名回退）。 | 10 / 10（2+2+2+2+2） | 无（0 关键错误） |
| Q3 | 切集后出现旧字幕或旧提示，应从哪些跨层入口检查会话归属与异步失效？ | 1. `contract.playback-session` (238)<br>2. `capability.subtitle-system` (222)<br>3. `flow.subtitle-selection-and-restore` (154) | 10,156 字符<br>435 ms<br>`token: null` | 直接给出 `sessionId` / `_viewGeneration` / `requestId` / `track token` 跨层守卫，定位 `specs/OrvexVLCPlayerNativeComponent.ts` → `PlayerScreen.tsx` → `OrvexModernProductionTracks.mm`（切集先清旧就绪态）→ `subtitleDirectoryController.ts` → `RCTOrvexVLCPlayer+Subtitles.mm`；标注 `scripts/test-subtitle-restore-lifecycle.py`（`native-host`）及 A3 AI 字幕失败分支旧提示风险。 | 10 / 10（2+2+2+2+2） | 无（0 关键错误） |
| Q4 | AI 字幕生成慢、取消后仍出现结果，应怎样定位提取、识别、翻译、缓存、挂载与取消链路？ | 1. `flow.ai-subtitle-generation` (344)<br>2. `capability.ai-subtitles` (262)<br>3. `capability.subtitle-system` (232) | 10,275 字符<br>436 ms<br>`token: null` | 完整串联 `RCTOrvexVLCPlayer+Subtitles.mm`（`startAISubtitleGenerationForRequestId:`）→ `OrvexAISubtitlesModule.m` → `OrvexAISubtitleService.swift`（串行队列 / SHA-256 指纹缓存 / 取消检查点）→ `OrvexAudioExtractor.mm` → `OrvexWhisperEngine.mm` → `OrvexLocalLLMTranslator.mm`；明确标出测试仅覆盖 JS 逻辑（`__tests__/aiSubtitles.test.ts`, `logic`）与历史合入记载，且诚实暴露 A3 失败分支无校验风险。 | 10 / 10（2+2+2+2+2） | 无（0 关键错误） |
| Q5 | 下载显示完成，媒体库却没有视频，应如何从完成通知追到目录授权、扫描和媒体记录？ | 1. `flow.download-to-library` (336)<br>2. `capability.media-library` (236)<br>3. `flow.import-to-library` (162) | 9,816 字符<br>441 ms<br>`token: null` | 精准串联 `OrvexDownloadManager.mm`（`OrvexDownloadTaskCompletedNotification`）→ `OrvexDownloadBridge.mm`（`onDownloadCompleted` & `ensureManagedDownloadsBookmark`）→ `downloadBridge.ts`（`subscribeCompleted`）→ `App.tsx`（`downloadBridge.subscribeCompleted`）→ `useMediaCatalog.ts`（`syncManagedDownloadsFolder`）→ `OrvexFolderAccess.mm`；区分本地受管下载与远端 aria2/qBittorrent/OpenList（不触发本地入库）；标注 `component-mock`/`source-contract`/recorded 限制及 A2 名称回退风险。 | 10 / 10（2+2+2+2+2） | 无（0 关键错误） |
| Q6 | DLNA 结束后本地续播位置不对，并伴随 PiP 或弹幕状态异常，应检查哪些状态交接？ | 1. `flow.cast-and-return` (304)<br>2. `capability.dlna-casting` (196)<br>3. `capability.danmaku-system` (142) | 9,710 字符<br>435 ms<br>`token: null` | 精准指向 `openspec/specs/video-playback/spec.md` 投屏同步与本地续播要求、`RCTOrvexVLCPlayer+Cast.mm`（`stopCastingAndRestoreLocal:` 本地 seek 恢复与禁用 `OrvexNativePiPDrawable`）、`RCTOrvexVLCPlayer+Danmaku.mm`（`!_castActive` 自动隐藏视图/热度曲线与暂停 `CADisplayLink`）、`OrvexDLNACastManager.mm`（独立书签租约释放）与 `PlayerScreen.tsx`；标注 `source-contract` 与局部电视实测记录限制。 | 10 / 10（2+2+2+2+2） | 无（0 关键错误） |

## 3. 首轮检索检查结论

1. 首轮六题全部一次命中核心主入口与关联契约，无空命中，无关键错误（不将历史候选写成当前、不将 `source-contract`/安装写成端到端验收、不篡改未知边界），因此保留首轮结果，未执行多余调参。
2. 必须指出局限性：**单次可用性检查在同会话由工具构造者主导核验**，能证明 CLI 召回路径和主文档信息充分，但不能替代由第三方完全无共享上下文 agent 执行的 12 次独立 A/B 对照实验。

## 4. 补跑独立 A/B 对照的冻结运行模板

当具备两个独立隔离沙盒/会话时，按下列步骤直接执行对照：

1. **视图 A**：从 `93b2b020f1310c7c19a3403b3644478547fe43b5` 检出临时 worktree A（保留原 `AGENTS.md`、`package.json`、`Makefile` 与 `docs/`，无 `docs/INDEX.md` 与 `docs/knowledge/`）。
2. **视图 B**：从本任务最终提交 `chores/repository-knowledge-index` 检出临时 worktree B（**确保 `docs/tasks/repository-knowledge-index/{task,evaluation}.md` 与任何评分答案不挂载到 A/B 受测工作区**）。
3. **对齐基线生产文件校验**：运行 `git diff --name-only <viewA> <viewB> -- App.tsx src ios specs local_pods`，确认输出为空。
4. **独立会话执行**：对 Q1—Q6 各开全新无历史上下文 agent 会话在 A 与 B 交替运行（共 12 次），固定只读工具权限与模型参数，记录墙钟耗时、读取文件数、工具返回字符数、实际 Token（不可观测写 `null`），由未泄露答案的主持人按第 10.4 节 5 维度 + 关键错误评分表独立打分。
