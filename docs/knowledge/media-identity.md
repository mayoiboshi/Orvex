# 跨层契约：媒体身份、授权与受管目录（`contract.media-identity`）

本页汇总跨 TypeScript 与 iOS 原生的文件/目录身份规则与授权生命周期；行为要求以 [media-library spec](../../openspec/specs/media-library/spec.md) 与 [DATA_MODEL.md](../DATA_MODEL.md) 为准。

## 1. 五类核心标识区分（严禁混用）

| 标识 | 形式与归属 | 生命周期与语义 | 禁止用法 |
| --- | --- | --- | --- |
| `mediaId` (`ImportedMedia.id`) | 小写 UUID（`src/media/libraryState.ts`） | `@orvex/library/v1` 主键与播放历史关联键 | 不直接编码设备绝对路径 |
| `canonicalIdentity` | `^v1:document:[^:\s]+:[0-9]+$`（`NSURLVolumeUUIDStringKey` + `NSURLDocumentIdentifierKey`） | 由原生在 `startAccessingSecurityScopedResource` 作用域内提取 | **唯一**允许跨单文件引用与目录入口合并去重的凭证 |
| `folderRootId` / `folderEntryId` | 小写 UUID（保存于 `@orvex/folders/v1`） | 目录根书签与目录下文件条目 ID，合成挂载路径 `Folders/<rootUUID>/<entryUUID>` | 不可仅凭显示名称 `root.name` 当身份 |
| `folderPath` / `relativePath` | 根相对正斜杠路径或受管挂载点 | 禁止包含 `..`、绝对路径或目录外符号链接（`OrvexFolderAccess.mm` 规范化校验） | 禁止跨根直接拼接传递 |
| `fileGrant` / `folderGrant` | Apple minimal security-scoped bookmark（隔离存于 `@orvex/file-reference-grants/v1` 与 `@orvex/folders/v1`） | 运行期瞬态注入 `ImportedMedia`；落盘 `@orvex/library/v1` 时必须剥离 | 能打开 bookmark 不单独等于同一文件身份 |

## 2. 合并、重绑与磁盘删除策略

- **去重合并**：见 `src/media/referenceCatalog.ts` 与 `src/media/folderLibrary.ts`。仅当两端都具备合法且一致的 `canonicalIdentity` 时才复用现有 `mediaId` 与历史进度；禁止按文件名、显示标题或大小猜测合并。
- **多来源重绑**：同一 `mediaId` 可同时关联单文件引用与目录入口；完整且可读的目录重扫发现磁盘删除时，若仍存在有效单文件引用则刷新 `sourceKind` 保留媒体与历史，否则同步清理目录条目与孤立历史。扫描取消或子目录读取失败时保留未访问条目。

## 3. 安全书签 Lease 生命周期（谁获取、谁持有、何时释放）

| 消费者 | 获取方与时机 | 持有方 | 释放时机 |
| --- | --- | --- | --- |
| 目录扫描 / 字幕目录扫描 | `folderAccess.acquire(grant)`（`OrvexFolderAccess.mm` `acquireFolder:`） | TS 调用方借用句柄 + 原生作用域表 | 完成、`finally` 或 `releaseFolder:` 立即释放 |
| 视频播放器 | `RCTOrvexVLCPlayer` 打开源文件/目录内文件时通过 `OrvexFolderScope` 获取 | 原生播放器当前播放会话 | 切集、`releaseCurrentMedia`、视图回收或取消打开时释放 |
| 缩略图提取 | `OrvexThumbnailCache.mm` 单次请求作用域（文件夹走 `AVAssetImageGenerator`） | 生成回调直至完成/取消 | 回调结束即停止访问作用域 |
| DLNA 局域网投屏 | `OrvexDLNACastManager` 启动 `OrvexLocalMediaServer` 时独立解析视频与字幕 URL | 投屏会话独立租约（即使本地 VLC 已暂停） | 结束投屏、切网或停止服务时释放 |

## 4. 受管下载目录与匹配边界

- **目标规格约束**：`Documents/OrvexDownloads/`（`OrvexDownloadBridge.mm` `ensureManagedDownloadsBookmark:`）基于容器相对位置生成稳定身份并固定名称 `Orvex 下载`，重签或覆盖安装后应稳定复用原受管 `FolderRootV1`，且「清空媒体记录」必须保留磁盘中已下载的视频与字幕文件本体。
- **身份匹配实现**：`src/app/useMediaCatalog.ts` 的 `syncManagedDownloadsFolder` 通过 `findManagedDownloadsRoot`（`src/media/folderLibrary.ts`）仅按稳定 `identity`（或无 `identity` 旧条目的精确 `grant`/`managedGrant`）匹配受管目录根，不再按显示名称 `root.name === managed.name` 回退，从而避免误扫同名外部授权目录；命中后如 `grant` 或 `identity` 刷新则串行同步更新并持久化。
