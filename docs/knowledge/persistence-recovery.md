# 跨层契约：持久化、备份恢复与清空边界（`contract.persistence-recovery`）

本页汇总各存储层的读取分类、原子写保护、备份恢复及重置范围差异；全量键结构见 [DATA_MODEL.md](../DATA_MODEL.md) 与 [storage-keys.json](generated/storage-keys.json)。

## 1. 读取状态的五种合法语义

所有持久化模块在逻辑上须清晰区分以下五类情况：

1. **首次使用（`raw === null`）**：键尚不存在，可合法初始化为空状态并允许后续写入。
2. **合法空库**：`schemaVersion` 受支持且数组为空，可正常读写。
3. **已知 schema 含个别坏行**：保留有效条目并在解析层按条隔离异常项。
4. **损坏 JSON**：存在非空数据但解析失败。**目标约束**：不可当成空库并在普通写入时覆盖原数据。
5. **未知高版本 `schemaVersion`**：磁盘存在更高版本数据。**目标约束**：只读拒绝普通写回，避免旧版客户端覆盖新版数据。

## 2. 各 Store 现有实现对照（规格 vs 现状差异）

| 存储模块 | Key | 损坏 JSON / 未知 Schema 当前处理 | 写回与恢复保护 |
| --- | --- | --- | --- |
| `src/media/libraryStore.ts` + `libraryState.ts` | `@orvex/library/v1` | **[现状差异 A1 / confirmed-static]** `loadLibrary` 捕获 `JSON.parse` 异常返回 `emptyLibraryState()`；`parseLibraryState` 对非 `schemaVersion === 1` 也返回 `emptyLibraryState()`；`saveLibrary` 直接覆盖同一 key，导致损坏/未知版本数据会在后续保存时被覆盖 | 串行清空由 `catalogReset` 控制；A1 拒写保护尚未实施（独立修复路线见任务附录） |
| `src/metadata/metadataStore.ts` | `@orvex/metadata/anime/v1` | 遇到损坏或非 v1 版本时标记只读拒写状态 | 拒写保护防止普通写入覆盖未知 schema |
| `src/media/folderLibrary.ts` | `@orvex/folders/v1` + `.backup` | 主键损坏或未知 schema 时自动回退读取 `.backup` | 仅在当前主键有效时才先更新 `.backup`，防止回退后首写破坏唯一备份 |
| `src/subtitles/subtitleDirectoryTrustStore.ts` | `@orvex/subtitle-directory-trust/v1` + `pending-v1` | Fail-closed：存在未完成 `pending-v1` 时按待撤销/确认收敛 | 永不从备份恢复已撤销的目录信任 |
| `src/homepage/homeModulePreferences.ts` | `@orvex/settings/home-modules/v1` | 非法或损坏回退默认内建模块 | 未完成首次成功读取前拒绝写回覆盖用户布局 |

## 3. 清空媒体记录（`confirmCatalogReset`）边界

- **执行机制**（`src/media/catalogReset.ts`）：写入意图标记 `@orvex/catalog-reset/pending-v1` → 依次清除目标键并读回校验 → 移除 `pending-v1`；若启动时 `loadCatalogRecords` 检测到未完成 `pending-v1`，优先自动续跑清空。播放打开或目录扫描期间禁用入口。
- **清除范围**：`@orvex/library/v1`、`@orvex/folders/v1`（含 `.backup`）、`@orvex/file-reference-grants/v1`、`@orvex/subtitle-directory-trust/v1`（及 `pending-v1`）。
- **明确保留**：外观/播放/首页/排序设置、Bangumi 与 TMDB/评分资料及缓存（`@orvex/metadata/*`）、资源探索源与远端下载后端配置（`@orvex/download-*`）、原生 `NSUserDefaults` / `Application Support/Orvex/*` 字幕与 AI 模型，以及 **`Documents/OrvexDownloads/` 磁盘中已下载的视频与字幕文件本体**（可通过重扫受管目录恢复入库）。
