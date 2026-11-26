# Orvex RN 数据模型与持久化契约

更新日期：2026-11-26。本文件集中记录当前 `main` 基线中全部 16 个 `@orvex/*` `AsyncStorage` 持久化键、原生 `NSUserDefaults` / 文件缓存契约、备份/崩溃恢复机制与重置边界。

## AsyncStorage 持久化键全量清单（共 16 键）

| 序号 | 键名 | 所属模块 | Schema / 结构 | 默认值与读写不变量 | 随清空记录重置 |
| --- | --- | --- | --- | --- | --- |
| 1 | `@orvex/library/v1` | `src/media/libraryStore.ts` | `LibraryStateV1`: `{schemaVersion: 1, media: ImportedMedia[], history: PlaybackRecord[], catalogSources?: CatalogSource[]}` | 默认空数组；`history` 最多保留最近 100 条（按 `updatedAtMs` 倒序）；损坏 JSON 在内存中隔离，不直接覆盖磁盘；禁止保存文件引用或目录安全书签本体 | 是 |
| 2 | `@orvex/folders/v1` | `src/media/folderLibrary.ts` | `FolderLibraryV1`: `{schemaVersion: 1, roots: FolderRootV1[], entries: FolderEntryV1[]}` | 默认空目录；`roots` 保存 Apple minimal security-scoped bookmark（`grant`）与 UUID；`entries` 只保存根相对路径（禁止绝对路径与 `..`） | 是 |
| 3 | `@orvex/folders/v1.backup` | `src/media/folderLibrary.ts` | `FolderLibraryV1` 最近一次有效快照 | 主键损坏或未知 Schema 时回退到此备份；仅当主键校验有效时才轮转备份，避免恢复后的首次写入覆盖唯一备份 | 是 |
| 4 | `@orvex/file-reference-grants/v1` | `src/media/fileReferenceStore.ts` | `{schemaVersion: 1, grants: Record<string, {grant, canonicalIdentity?}>}` | 仅保存单文件原地引用的安全书签与可核验 `v1:document:<vol>:<inode>` 身份，与 `@orvex/library/v1` 隔离 | 是 |
| 5 | `@orvex/catalog-reset/pending-v1` | `src/media/catalogReset.ts` | 字符串 `'confirmed'` | **仅作中断恢复意图标记，非备份**。用户显式确认清空记录后先写入，待清理与读回校验全部完成后删除；重启若发现未完成则优先续跑清空 | 清理完成后移除 |
| 6 | `@orvex/metadata/anime/v1` | `src/metadata/metadataStore.ts` | `AnimeMetadataStateV1`: `{schemaVersion: 1, automatic, records, queryCache}` | 仅存 Bangumi 元数据匹配结果与搜索缓存（7 天 TTL / 200 条上限），与媒体库和播放历史彻底解耦；遇到未知高版本 Schema 时拒绝覆盖 | 否（单独保留） |
| 7 | `@orvex/subtitle-directory-trust/v1` | `src/subtitles/subtitleDirectoryTrustStore.ts` | `{schemaVersion: 1, scopes: SubtitleDirectoryTrustScope[]}` | 最多 10000 项同目录外挂字幕显式信任作用域（`rootId` + `rootIdentity` + `parent` + `workId`）；失败封闭（Fail closed），不从备份恢复已撤销信任 | 是 |
| 8 | `@orvex/subtitle-directory-trust/pending-v1` | `src/subtitles/subtitleDirectoryTrustStore.ts` | 未完成撤销/确认意图对象 | 若上一次确认/撤销写入中断，下次读取时自动收敛清理对应 scope 后移除 | 随 trust 清理收敛 |
| 9 | `@orvex/settings/appearance/v1` | `src/settings/appearanceStore.ts` | `'system' \| 'light' \| 'dark'` | 默认 `'system'` | 否 |
| 10 | `@orvex/settings/reduce-transparency/v1` | `src/settings/transparencyPreferenceStore.ts` | `'true' \| 'false'`（字符串布尔） | 默认 `false` | 否 |
| 11 | `@orvex/settings/player-controls/v1` | `src/settings/playerPreferenceStore.ts` | `PlayerPreferences` JSON：`{rate: PlaybackRate, fit: VideoFit, reopen?: ReopenBehavior, autoNext: boolean, touchGestures: boolean}`（`rate` ∈ `{0.5, 0.75, 1, 1.25, 1.5, 2, 3, 4}`；`fit` ∈ `'full' \| 'fill'`；`reopen` ∈ `'resume' \| 'ask' \| 'restart'`） | 缺省或非法字段回退默认值（`rate: 1`、`fit: 'full'`、`autoNext: false`、`touchGestures: true`） | 否 |
| 12 | `@orvex/settings/subtitle-delay/v1` | `src/settings/subtitleDelayPreferenceStore.ts` | `{delaySeconds: number}` JSON | 默认 `0`，限制 `[-10, 10]` 秒，步进 `0.1` 秒，写入串行化 | 否 |
| 13 | `@orvex/settings/mini-player/v1` | `src/settings/miniPlayerPreferenceStore.ts` | `'true' \| 'false'` | 默认开启（非 `'false'` 即为 `true`），读写串行化 | 否 |
| 14 | `@orvex/settings/show-continue/v1` | `src/settings/homePreferenceStore.ts` | `'true' \| 'false'` | 默认开启（非 `'false'` 即为 `true`） | 否 |
| 15 | `@orvex/settings/library-sort/v1` | `src/settings/librarySortPreferenceStore.ts` | `'added:asc' \| 'added:desc' \| 'name:asc' \| 'name:desc'` | 默认 `'added:desc'` | 否 |
| 16 | `@orvex/settings/home-modules/v1` | `src/homepage/homeModulePreferences.ts` | `{schemaVersion: 1, modules: HomeModule[]}` JSON | 内置 `added`/`watched`/`unwatched`/`rated` + 最多 12 个自定义 `smart` 模块；未成功 load 前拒绝保存，写入失败不覆盖原布局 | 否 |

## 核心域实体与跨表不变量

### 1. 媒体标识（`ImportedMedia.id`）与去重规则
- 稳定标识为小写 UUID；目录来源行以合成路径 `Folders/<rootUUID>/<entryUUID>` 作为稳定挂载点，`folderPath` 只保存相对于 root 的正斜杠路径，严禁存绝对路径。
- 仅当 `canonicalIdentity` 满足 `^v1:document:[^:\s]+:[0-9]+$` 且两端均已核实一致时，单文件引用与目录入口才复用同一 `mediaId` 与续播记录；禁止仅凭文件名、路径猜想或可打开书签合并媒体。
- 当同一个 `mediaId` 同时关联单文件引用与目录入口、且其中一条来源被移除或磁盘删除时，需同步重绑定存活来源并刷新 `sourceKind` / `relativePath`。

### 2. 临时瞬态字段剥离
- `ImportedMedia.fileGrant` 与 `ImportedMedia.folderGrant` 属于运行期瞬态字段：仅在原生播放、缩略图生成、队列切集时按需注入，序列化入 `@orvex/library/v1` 时必须剥离，确保书签只存在于 `@orvex/folders/v1` 与 `@orvex/file-reference-grants/v1`。

### 3. 播放进度与自然结束
- 运行期高频进度仅更新外部 store `miniPlaybackStore`（供胶囊迷你播放器消费），通过 5 秒节流检查点或暂停/退出/后台时机持久化到 `@orvex/library/v1` 的 `history`。
- 进度续播是否算“继续观看”（`isContinuingPlayback`）：未标记 `completed`、且 `0 < positionMs < durationMs - min(1000, durationMs * 0.01)`；自然播放结束（EOF）由原生状态显式上报并保留可重新播控语义，不靠阈值猜测完成状态。

### 4. 运行期状态边界
- 播放器控制偏好由全局单点外部 store（`playerPreferenceStore` + `useSyncExternalStore`）同步读写，禁止页面与设置页各自持有一份互不同步的状态副本。
- 危险重置操作（`confirmCatalogReset`）清空 `@orvex/library/v1`、`@orvex/folders/v1`（含 `.backup`）、`@orvex/file-reference-grants/v1` 与 `@orvex/subtitle-directory-trust/v1`；保留用户视觉/播放设置偏好、`@orvex/metadata/anime/v1` 元数据快照以及原生 `NSUserDefaults` / `Application Support/Orvex/*` 字幕与 AI 模型数据。

## 原生 `NSUserDefaults` 与磁盘持久化清单

| 类别 | 存储位置 / 键前缀 | 内容与不变量 | 清空范围 |
| --- | --- | --- | --- |
| 字幕全局样式（11 键） | `NSUserDefaults`: `orvex.subtitleStyle.*`（`fontScale`、`positionPercent`、`opacity`、`bold`、`shadowEnabled.v2`、`textColorHex`、`outlineColorHex`、`outlineEnabled`、`backgroundEnabled`、`fontName`、`fontPath`） | 由 `OrvexSubtitleStyle.h` 读写，默认 `shadowEnabled = NO`、`positionPercent = 8`，`fontPath` 关联自定义字体 | 字幕设置「重置」恢复默认样式（保留已导入字体文件） |
| 自定义字幕字体 | `Documents/SubtitleFonts/` | 用户导入的 `.ttf` / `.otf` / `.ttc` 字体文件（受 `CTFontManagerRegisterFontsForURL` 注册与名称去重约束） | 用户在字体子页单独删除 |
| 媒体字幕选择记忆 | `Application Support/Orvex/SubtitleMemory/` | 二进制 `.plist` 记录（`kind`: `'off' \| 'embedded' \| 'file' \| 'default'`, `route`, `file`, `name`, `descriptor`）及不可变外挂字幕副本，以 `OrvexSubtitleMediaMemoryKey` 的 SHA-256 命名 | 单文件 `32 MiB` 上限，受递归锁序列化保护 |
| 在线字幕搜索与缓存 | `NSUserDefaults`: `orvex.onlineSubtitle.assrtToken`；目录 `Application Support/Orvex/OnlineSubtitles/` | ASSRT 用户可选 API Token；下载字幕暂存 `<safeId>.<ext>`（上限 `10 MiB`）后再复制导入 `ExternalSubtitles` | Token 可在搜字页清除 |
| 端侧 AI 字幕配置（5 键）与模型/缓存 | `NSUserDefaults`: `orvex.aiSubtitles.*`（`selectedModelId`、`selectedTranslationModelId`、`outputMode`、`sourceLanguage`、`mirrorSource`）；目录 `Application Support/Orvex/AIModels/` 与 `AISubtitles/` | 按需下载的 Whisper `.bin` / Silero VAD / GGUF `.gguf` 模型（含 `.part` 断点续传）及 SHA-256 视频指纹缓存 `<sha256>.json` + `.srt`，均设置 `isExcludedFromBackup = true` | 设置页「AI 字幕」支持单模型删改、清空全部模型与清空 AI 字幕缓存 |
