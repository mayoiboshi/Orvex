# Media Library Specification

## Purpose
定义 Orvex 本地媒体库的导入来源、Apple 安全书签隔离访问、目录树与面包屑浏览、持久文件身份查重、磁盘删除同步清理以及可恢复清空媒体记录的行为契约。

## Requirements

### Requirement: 原地单文件引用导入与旧副本兼容
系统 SHALL 通过 iOS 系统文档选择器建立原地 security-scoped bookmark 来导入单个视频，不复制、移动或修改用户原始文件，并将授权凭据单独持久化至 `@orvex/file-reference-grants/v1`，同时保持对历史 `Imports/<uuid>/<filename>` 本地副本的兼容读取。

#### Scenario: 导入本地单个视频而不产生文件拷贝
- **WHEN** 用户在首页或媒体库触发「导入视频」并选择本地或 iCloud Drive 文件
- **THEN** 系统建立最小安全书签并关联或创建稳定小写 UUID 媒体记录
- **AND** `@orvex/library/v1` 不存储书签本体或设备绝对路径

#### Scenario: 断开的单文件引用保留历史以便重授权
- **WHEN** 原地单文件引用的安全书签解析失败或目标文件暂不可访问
- **THEN** 系统保留该媒体条目与播放历史记录并展示可重授权或手动清理提示

### Requirement: 文件夹安全书签授权与路径边界校验
系统 SHALL 通过 `OrvexFolderAccess` 建立目录安全书签并保存于 `@orvex/folders/v1`，同时以 `@orvex/folders/v1.backup` 维护最近一次有效快照；所有目录扫描与子路径访问 MUST 验证位于已授权根目录内部，拒绝包含 `..`、绝对路径或目录外符号链接的路径。

#### Scenario: 目录浏览、同名消歧与原子快照保护
- **WHEN** 用户授权多个本地目录并在媒体库中展开子目录或触发写入
- **THEN** 存在同名根目录时展示父级路径或卷标特征以消歧，支持面包屑切换与 `OrvexEdgeBackView` 边缘返回
- **AND** 主键损坏时回退至 `.backup`，且仅在当前主键有效时轮转更新备份

#### Scenario: 单个文件夹重新授权或移除
- **WHEN** 某文件夹根目录书签失效时用户触发重新授权或手动移除该目录
- **THEN** 重新授权保留既有条目与播放历史并更新书签，移除则清理对应目录条目与无其余存活来源支持的媒体

### Requirement: 持久文件身份查重与磁盘删除同步清理
系统 MUST 仅在两端均具备已核验的持久文件身份（`v1:document:<vol>:<inode>`）且一致时才复用同一 `mediaId` 与续播记录；禁止仅凭文件名、路径或可打开书签自动合并媒体。当完整目录扫描确认文件已从磁盘删除时，系统 SHALL 同步清理目录索引与无存活来源的媒体记录。

#### Scenario: 完整扫描清理已删除文件但保护多来源存活媒体
- **WHEN** 一次可读且未取消的目录重扫发现某文件已在磁盘删除
- **THEN** 若该媒体同时关联有效单文件引用，系统重绑定 `sourceKind` 与 `relativePath` 并保留媒体与历史
- **AND** 若无其他存活来源支持，则移除该媒体记录及其孤立历史条目

#### Scenario: 子目录读取失败或扫描取消时保护未访问条目
- **WHEN** 目录扫描被取消或部分子目录读取报错
- **THEN** 系统保留尚未访问到的已有目录条目而不误删

### Requirement: 媒体库持久化、瞬态字段剥离与按需缩略图
`libraryStore` SHALL 将库与历史序列化到 `@orvex/library/v1`，并在落盘前剥离 `fileGrant` 与 `folderGrant` 瞬态字段；列表排序由 `@orvex/settings/library-sort/v1`（`added`/`name` 升降序）控制；`OrvexThumbnail` MUST 按可视区域按需异步生成并缓存视频缩略图。

#### Scenario: 缩略图按可视区域与来源引擎按需生成
- **WHEN** 媒体行进入 `ThumbnailVisibilityViewport` 可视范围
- **THEN** 文件夹来源在单次请求作用域内使用 `AVAssetImageGenerator` 生成缩略图，`Imports` 副本与授权单文件在需要时回退 VLC，离开视口或取消时释放作用域

### Requirement: 中断可恢复的清空媒体记录流程
当用户显式确认清空媒体记录时，系统 MUST 先写入意图标记 `@orvex/catalog-reset/pending-v1`，再依次清除 `@orvex/library/v1`、`@orvex/folders/v1`（含 `.backup`）、`@orvex/file-reference-grants/v1` 与 `@orvex/subtitle-directory-trust/v1` 并读回校验，最后移除 pending 标记。

#### Scenario: 清理中断后启动自动续跑完成
- **WHEN** 清空媒体记录过程被终止且 `@orvex/catalog-reset/pending-v1` 在下次启动时仍存在
- **THEN** 系统优先恢复并完成全部目标键的清理且不删除用户外观、播放设置、Bangumi/TMDB 资料及端侧 AI 模型
- **AND** 在播放器开启或目录扫描进行中禁用清空入口

### Requirement: 受管下载目录接入与清空媒体保护
系统 SHALL 自动将应用沙盒受管目录 `Documents/OrvexDownloads` 作为固定容器相对身份根目录接入文件夹媒体库，支持与用户外部授权文件夹一致的剧集浏览、缩略图生成及同目录字幕自动识别；当用户执行「清空媒体记录」操作时，系统 MUST 保留 `Documents/OrvexDownloads` 内已下载的视频及字幕文件本体不被物理删除。

#### Scenario: 应用重装或覆盖安装后受管下载目录保持身份稳定
- **WHEN** 用户重新签名覆盖安装应用后在播放器中打开先前已下载到本地的剧集并扫描同目录字幕
- **THEN** 受管下载目录基于容器相对路径计算位置身份，保持前后一致而不误报「目录身份已变化」

#### Scenario: 清空媒体记录后不物理删除已下载成品
- **WHEN** 用户在「设置 › 媒体记录」确认清空媒体记录
- **THEN** 媒体库索引与历史记录按规范清空，而 `Documents/OrvexDownloads` 磁盘中的视频与字幕文件完整保留且可通过重扫恢复入库
