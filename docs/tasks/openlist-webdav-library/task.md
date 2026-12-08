# openlist-webdav-library：远程媒体库二期（OpenList / WebDAV 云盘入库与离线闭环）

- 等级及依据：L；跨首页/媒体库/探索下载/播放器/安全存储多模块，扩展远程媒体源协议（`openlist` + `webdav`）、修复 OpenList 代理直链与离线工具链路、涉及原生播放器认证头/代理边界评估及远端续播断点存储。
- 状态：已完成
- 当前阶段：Acceptance（已合入 `main`）
- 工作树/分支/基线：`feature/openlist-webdav-library`（基于 `main` `d59d112`）
- 负责人及并发占用：主智能体协调
- 阻碍：无
- 下一步：后续小问题另开独立 `bugfix/*` 分支修复

## 需求与验收标准

### 1. 二期交付目标
1. **多协议远端来源统一管理（OpenList + WebDAV）**
   - 在远程来源管理弹窗中新增 `OpenList` 与 `WebDAV`（与一期 `Emby` / `Jellyfin` 并列）。
   - `OpenList` 支持地址、账号密码或永久 Token、默认根路径、传输模式（默认优先代理 `/p` 以兼容迅雷/115 等强 UA 校验网盘 vs 直链 `raw_url`），以及探测并绑定默认离线工具（`/api/public/offline_download_tools`）。
   - `WebDAV` 支持地址、Basic 认证（用户名/密码）与默认子路径。
   - 所有密码与 Token 凭据统一隔离存入 `OrvexSecureStore`（iOS Keychain）；支持一键导入/复用探索页已配置的 OpenList 后端。
2. **首页与媒体库融合（目录树型远端浏览器）**
   - **首页**：「媒体来源」并列展示本地目录、Emby / Jellyfin、OpenList 与 WebDAV 来源及其在线/异常状态；「继续观看」融合 OpenList / WebDAV 本机记录的远端播放断点（带来源角标与进度条）。
   - **媒体库**：顶部来源胶囊支持切换至 `OpenList` / `WebDAV`；针对目录树型来源提供面包屑路径导航、列表/网格视图切换、当前目录筛选、同目录外挂字幕角标与「直接播放 / 缓存本地」双操作。
3. **云端原画流播、同目录字幕与队列连播**
   - `OpenList` 优先通过服务端代理路径 `/p<encodedPath>?sign=<sign>`（由服务端自动附带迅雷 `DownloadUserAgent` 等头并支持 `206 Range` 拖拽）或 `raw_url` 播放；利用 `/api/fs/get` 的 `related` 字段及同目录文件名匹配自动加载云端 `.ass` / `.srt` / `.vtt` 外挂字幕，并将同目录相邻视频自动组成播放队列支持无缝切集。
   - `WebDAV` 通过 `PROPFIND (Depth: 1)` 按需浏览目录、匹配同目录外挂字幕并支持原画直连流播。
   - 远端播放断点以稳定复合身份（`openlist:<serverId>:<path>` / `webdav:<serverId>:<path>`）独立持久化，严格隔离于本地 `@orvex/library/v1` 与本地安全书签域。
4. **探索页 OpenList 修复与迅雷离线闭环**
   - 修复 [src/downloads/remoteRpcClient.ts](../../../src/downloads/remoteRpcClient.ts) 对 `/api/fs/get` 中 `data.header`（实为 OpenList 目录 Markdown 头部说明文本，而非 HTTP 请求头）的误判，支持以代理流安全拉取到本地。
   - 取消 `addRemoteBackendTask` 的 `tool: 'aria2'` 硬编码，动态查询 OpenList `/api/public/offline_download_tools` 接口，支持用户选择 `Thunder`、`ThunderBrowser`、`ThunderX`、`115 Cloud`、`PikPak`、`aria2` 等可用工具一键推送云端秒离，并衔接「前往媒体库播放」或「高速拉回本地」。

### 2. 非目标（本期不做）
- 不在 Orvex 客户端内自研直连迅雷 / 115 / 夸克私有逆向协议，也不将 OpenList Go 核心内嵌打包进 iOS App（遵守 AGPL-3.0 协议隔离与 App Store 合规边界）。
- 不对 OpenList / WebDAV 执行后台全盘递归扫描或批量抽帧拉取视频缩略图（防止高频请求触发迅雷等网盘风控或封号）。
- 不提供网盘文件上传、移动、重命名或删除写入管理（保持安全只读浏览 + 离线任务推送边界）。
- SMB / NFS 协议留待后续独立评估。

### 3. 异常与空状态边界
- OpenList Token 过期（401/403）、迅雷上游异常（`empty token` / `need verify` / 500）、WebDAV 401/403 或网络断开时，仅在对应来源降级展示明确错误提示与「重试 / 编辑配置 / 检查 OpenList 后台」指引，绝不阻塞本地媒体库或其他已连接来源。
- 若关闭代理模式使用 `raw_url` 直链起播失败，界面给出切换为「OpenList 代理流（迅雷/115 推荐）」的明确提示。

### 4. 可观察验收标准
- 添加 OpenList 与 WebDAV 来源并测试连接通过后，首页「媒体来源」与「媒体库」来源胶囊立即呈现对应来源。
- 在媒体库切换到 OpenList（挂载迅雷云盘）浏览子目录，可看到目录面包屑、视频条目与同目录外挂字幕匹配标记；点击播放可通过 `/p` 代理流或直链原画起播、拖动进度、自动挂载云端外挂字幕并支持同目录切集；退出后首页「继续观看」保留断点。
- 点击「缓存本地」可经本机多线程 HTTP 下载引擎拉取至受管下载目录并自动入库。
- 在探索页搜片向 OpenList 推送离线任务时，可切换选择 `Thunder` / `ThunderBrowser` / `aria2` 等可用工具（非写死 `aria2`）并正常轮询任务状态。

## 原型与设计评审

- 原型路径：[prototypes/openlist-webdav-library/index.html](../../../prototypes/openlist-webdav-library/index.html)（单文件自包含 HTML 原型，零外部 CDN，纯模拟数据，不修改任何生产代码或真实凭据）。
- 运行方式：直接在桌面浏览器打开该 HTML 文件即可交互；支持切换 **iPhone 竖屏 (390×844)**、**iPhone 横屏 (844×390)**、**iPad 宽屏 (1024×768)**、**深色 / 浅色外观**、**Safe Area 叠加线** 及 **异常状态模拟器（迅雷 Token 失效 / 401）**。
- 原型覆盖界面：
  1. **首页**：本地 + Emby/Jellyfin + OpenList + WebDAV 混合「继续观看」与「媒体来源」列表；
  2. **媒体库（目录树型浏览器）**：数据源胶囊切换、面包屑路径导航、网格/列表模式切换、目录内搜索、同目录外挂字幕徽标、「播 / 缓存」双按钮及降级错误条；
  3. **来源管理与新增弹窗**：`Emby` / `Jellyfin` / `OpenList` / `WebDAV` 四协议切换，含 OpenList 代理模式开关、离线工具探测标签、「从探索页已有 OpenList 导入」与测试连接模拟；
  4. **视频播放与队列预览页**：展示代理流链路信息、自动挂载云端 `.ass` 字幕、同目录分集队列切换、高速缓存入口与本机断点记录提示；
  5. **探索页（迅雷离线闭环）**：搜片结果推送至 `OpenList` 并选择 `Thunder` / `ThunderBrowser` / `aria2` 离线工具，队列秒离后支持直达媒体库播放或拉回本地。

### RN 可行性及平台边界评估
1. **OpenList `/p` 代理流与自定义 HTTP Header 边界**：
   - OpenList 迅雷驱动返回的直链 `raw_url` 强依赖安卓客户端 `DownloadUserAgent`，且 OpenList `/api/fs/get` 响应中的 `data.header` 字段实为目录说明文本而非 HTTP 请求头。
   - 优先使用 OpenList 服务端代理路径 `/p<encodedPath>?sign=<sign>` 可由服务端自动附带迅雷 `DownloadUserAgent` 并支持 `206 Range`，使现有 `RCTOrvexVLCPlayer`、`OrvexDLNACastManager` 与 `OrvexHTTPDownloadEngine` 零改造即可工作；同时保留在关卡 B 评估为 `OrvexVLCPlayer` 补充可选 `:http-user-agent` 透传的可行性（用于直链模式或自定义 Header）。
2. **WebDAV Basic Auth 与 VLCKit / ATS 兼容边界**：
   - WebDAV 标准目录遍历依赖 XML `PROPFIND (Depth: 1)` 响应解析；Basic Auth 凭据可通过受控 HTTP Header 传入，或在受控播放器会话内按需注入（不写入异步存储、不在错误/日志与 URL 展示中泄露凭据）。局域网 `http://` 沿用现有 `NSAllowsLocalNetworking = true`。
3. **复合身份隔离与远端续播存储**：
   - OpenList / WebDAV 不提供 Emby/Jellyfin 式的服务端进度同步接口，因此续播断点需在本机以独立结构存储，严禁混入 `@orvex/library/v1`；条目标识统一使用 `openlist:<serverId>:<normalizedPath>` 与 `webdav:<serverId>:<normalizedPath>`（对路径做规范化以避免编码差异产生重复记录）。
4. **与探索页 `@orvex/download-backends/v1` 的共存与复用**：
   - 探索页已有 `RemoteBackendConfig`（支持 `openlist`），但未迁移出旧配置；二期应支持从探索页既有 OpenList 后端一键导入或同步至媒体库来源列表，同时保持两个模块在未导入场景下互不破坏，且全部 OpenList 凭据统一收口 `OrvexSecureStore`。
5. **目录按层懒加载与防网盘风控护栏**：
   - 严禁后台全盘递归扫描、严禁在进入目录时对每个视频逐个调用 `/api/fs/get` 或远程抽帧生成缩略图；严格在用户点击进入具体目录时按层请求单级列表 + `AbortController` 取消过时请求，仅在播放或缓存具体文件时按需调用 `/api/fs/get` 取播放地址与同目录 `related` 字幕。

## 批准记录

| 关卡 | 状态 | 日期与用户消息引用/原话 | 明确批准的版本、范围及未决项 |
| --- | --- | --- | --- |
| A：需求与原型 | 已批准 | 2026-12-06（「确认」） | 批准二期 OpenList/WebDAV 需求范围与 `prototypes/openlist-webdav-library/index.html`；不自研迅雷私有逆向协议、不做后台全盘递归扫描 |
| B：技术设计与实施计划 | 已批准 | 2026-12-06（「确认」） | 批准 5 项重大架构选择与 P1–P5 分阶段实施计划 |

## 技术设计

### 1. 重大架构选择（需随关卡 B 一并审批）
1. **向后兼容扩展 `@orvex/media-servers/v1` + 统一 Keychain 凭据隔离**
   - `MediaServerKind` 扩展为 `'emby' | 'jellyfin' | 'openlist' | 'webdav'`；保持 `schemaVersion: 1` 不破坏一期已有 Emby/Jellyfin 配置。
   - `MediaServerConfig` 仅新增可选字段：`rootPath?: string`（默认 `/`）、`transportMode?: 'proxy' | 'direct'`（OpenList 默认 `'proxy'`）、`offlineTool?: string`、`authMode?: 'password' | 'token'`。
   - 所有密码与 Token 统一写入 `OrvexSecureStore`（Keychain service `dev.orvex.orvex.rn.secrets`，account 键 `mediaServer.token.<serverId>`），严禁以 `user:pass@host` 形式或明文落盘 AsyncStorage；同时保留探索页 `@orvex/download-backends/v1` 向后兼容，并在来源管理弹窗提供「从探索页 OpenList 导入」快捷复用。
2. **目录树型协议客户端解耦 + `RemoteTreeBrowser` 独立浏览组件**
   - 保持 `src/mediaServer/embyJellyfinClient.ts` 纯净，仅负责 Emby / Jellyfin，不混入目录树协议分支。
   - 新增 `src/mediaServer/openListMediaClient.ts`：严格对齐 OpenList `server/handles/fsread.go` 与 `offline_download.go` 契约，修复 `/api/fs/get` 中 `data.header`（实为目录 Markdown 文案 `string`）误判；`proxy` 模式默认构造 `<baseUrl>/p<encodedPath>?sign=<sign>`（若 OpenList 已开启 WebProxy 返回 `/p/...` 则直接复用，避免双拼路径），利用 `/api/fs/get` 的 `related` 及同目录同名/前缀规则自动匹配 `.ass` / `.srt` / `.vtt` 云端外挂字幕，并组建同目录视频队列。
   - 新增 `src/mediaServer/webdavClient.ts`：零三方依赖轻量 RFC 4918 `PROPFIND (Depth: 1)` XML 解析器，兼容 `d:`/`D:`/`DAV:`/无前缀命名空间与 URL 解码路径，提取目录、视频与同目录字幕，准确区分 401/403 鉴权失败与网络错误。
   - 新增 `src/mediaServer/RemoteTreeBrowser.tsx`：负责 OpenList / WebDAV 面包屑路径导航、列表/网格切换、目录内筛选、字幕匹配角标、「直接播放 / 缓存本地」双操作及降级错误条；严格按层懒加载 + `AbortController` 取消过期请求，禁止后台递归扫描或批量视频抽帧缩略图。
3. **独立本机远端续播存储（`@orvex/remote-playback-history/v1`）与复合身份隔离**
   - 扩展 `formatRemoteCompositeId` / `parseRemoteCompositeId` 支持 `openlist:<serverId>:<normalizedPath>` 与 `webdav:<serverId>:<normalizedPath>`（对路径做标准化归一化），与本地 `@orvex/library/v1` 及安全书签域严格隔离。
   - 新增 `src/mediaServer/remotePlaybackHistoryStore.ts`（AsyncStorage 键 `@orvex/remote-playback-history/v1`，`schemaVersion: 1`，上限 100 条，含损坏 JSON 与未知 schema 拒写保护）。
   - `RemotePlaybackSyncController` 按来源类型分流：`emby`/`jellyfin` 维持服务端 `Sessions/Playing` 回写；`openlist`/`webdav` 走本机 5 秒节流检查点 + 暂停/EOF/退出即时落盘，并在 `useMediaServers` 中与 Emby/Jellyfin Resume 条目按最近观看合并排序后供给首页「继续观看」。
4. **原生播放器最小安全增量扩展（WebDAV Keychain 内存直读 + 可选 UA 透传）**
   - 基于对仓库固定 `VLCKit.xcframework`（`ios-arm64`）二进制符号核查：`http-user-agent`、`http-referrer`、`http-reconnect` 原生支持，而 VLC 4.x 新 HTTP 访问模块通过 URL userinfo 自动协商 Basic/Digest Auth（无 `:http-user`/`:http-pwd` 选项）。
   - 在 `specs/OrvexVLCPlayerNativeComponent.ts` 仅新增可选非敏感/透传 props：`sourceHttpAuthKey?: string`（Keychain account 键）、`sourceHttpAuthUser?: string`、`sourceHttpUserAgent?: string`。
   - 在 `ios/OrvexRN/Native/OrvexFolderAccess.mm` 暴露内部 Keychain 读取辅助函数，由 `RCTOrvexVLCPlayer.mm` 在打开远端 URL 与 `addRemoteSubtitles` 时仅在内存瞬间读取密码组装临时认证 `NSURL`（严格校验同源 `host` 匹配，防跨站凭据外泄），**绝不**将密码写入 JS props、`_relativePath`、`_castCurrentMediaURL`、`_subtitleMemoryKey`、`PlaybackEvent` 或任何诊断日志；同时对非本地流附加 `:http-reconnect=1` 及可选 `:http-user-agent`。OpenList `/p` 代理流无需注入 Basic Auth。
5. **探索页 OpenList 协议修复、动态离线工具闭环与 `App.tsx` 行数护栏**
   - `RemoteBackendConfig` 增加可选 `offlineTool?: string` 与 `transportMode?: 'proxy' | 'direct'`；`remoteRpcClient.ts` 新增 `listOpenListOfflineTools(backend, targetPath)` 调用 `/api/public/offline_download_tools`，取消 `addRemoteBackendTask` 的 `tool: 'aria2'` 硬编码；修复 `getOpenListFileDirectUrl` 对 `data.header` 的误读并优先支持代理流拉取到本地，打通「探索搜片 → 迅雷云离线 → 媒体库播放 / 拉回本地」闭环。
   - 鉴于 `App.tsx` 当前已达 1196 行（`__tests__/modularArchitectureContract.test.js` 强门禁 `< 1200` 行），二期接入保持 `App.tsx` **零净增行数**，将所有新增状态与编排收敛至 `src/mediaServer/`、`src/downloads/` 与对应 Screen 组件内部。

### 2. 新增与改动文件边界
- **新增模块**：
  - `src/mediaServer/openListMediaClient.ts`（OpenList 目录、直链/代理流、同目录字幕、队列构造）
  - `src/mediaServer/webdavClient.ts`（WebDAV `PROPFIND` 客户端、XML 解析与安全 URL 构造）
  - `src/mediaServer/remotePlaybackHistoryStore.ts`（`@orvex/remote-playback-history/v1` 本机远端续播存储）
  - `src/mediaServer/RemoteTreeBrowser.tsx`（目录树型浏览器，含面包屑、列表/网格、「播/缓存」与降级条）
- **增量修改**：
  - `src/mediaServer/mediaServerTypes.ts`、`mediaServerStore.ts`、`useMediaServers.ts`、`remotePlaybackSync.ts`、`MediaServerModal.tsx`
  - `src/downloads/downloadTypes.ts`、`remoteBackendStore.ts`、`remoteRpcClient.ts`、`extractors.ts`、`useDownloadController.ts`、`RemoteBackendsModal.tsx`、`ExploreDownloadsScreen.tsx`
  - `src/home/HomePage.tsx`、`src/screens/LibraryScreen.tsx`、`src/player/PlayerScreen.tsx`、`src/media/libraryState.ts`
  - `specs/OrvexVLCPlayerNativeComponent.ts`、`ios/OrvexRN/Native/OrvexFolderAccess.{h,mm}`、`ios/OrvexRN/Player/RCTOrvexVLCPlayer.mm`

### 3. 兼容性、性能与风险控制
- **旧数据无损升级**：一期 `@orvex/media-servers/v1` 与探索页 `@orvex/download-backends/v1` 均保留 `schemaVersion: 1`，缺省字段按默认值解析（OpenList 默认 `transportMode = 'proxy'`）。
- **防网盘风控与取消安全**：目录切层、筛选或切换来源立即触发 `AbortController.abort()`；不后台递归抓目录、不对远端文件批量调 `/api/fs/get` 或抽帧。
- **凭据安全**：WebDAV/OpenList 密码仅在 iOS Keychain 持久化；原生播放日志、错误文案、字幕记忆 Key 与投屏状态严禁包含密码或带 auth 的原始 URL（DLNA 投屏若遇需要认证的 WebDAV 流明确提示暂不支持直投或需先缓存本地）。

## 分阶段实施计划

- [x] **阶段 1（P1）：OpenList 协议修复与动态离线工具 + WebDAV 客户端 + 远端续播存储**
  - 产出：`src/mediaServer/openListMediaClient.ts`、`webdavClient.ts`、`remotePlaybackHistoryStore.ts`、`remoteTreeMediaUtils.ts`；更新 `mediaServerTypes.ts`、`mediaServerStore.ts`、`remoteRpcClient.ts`、`downloadTypes.ts`、`remoteBackendStore.ts`。
  - 影响范围：仅纯逻辑层与存储层，不改 UI 与原生代码。
  - 验证方式：`openListMediaClient.test.ts`、`webdavClient.test.ts`、`remotePlaybackHistoryStore.test.ts`、`mediaServerStore.test.ts`、`remoteRpcClient.test.ts`、`extractors.test.ts` 与 `tsc` 通过。
- [x] **阶段 2（P2）：多协议来源管理、`useMediaServers` 统一编排与探索页迅雷离线闭环**
  - 产出：更新 `remotePlaybackSync.ts`、`useMediaServers.ts`、`MediaServerModal.tsx`、`RemoteBackendsModal.tsx`、`ExploreDownloadsScreen.tsx`、`src/media/libraryState.ts`。
  - 影响范围：来源增删改查、探索页导出/导入 OpenList、动态选择 `Thunder`/`ThunderBrowser`/`aria2` 推离线与本机远端续播。
  - 验证方式：`MediaServerModal.test.tsx`、`remotePlaybackSync.test.ts` 通过。
- [x] **阶段 3（P3）：目录树型浏览器 `RemoteTreeBrowser` + 首页/媒体库融合 + 一键缓存到本地**
  - 产出：新增 `src/mediaServer/RemoteTreeBrowser.tsx`；更新 `src/screens/LibraryScreen.tsx`、`src/home/HomePage.tsx`、`App.tsx`（保持 1196 行，零净增）。
  - 影响范围：首页继续观看与媒体来源展示、媒体库目录树浏览与触发本机下载。
  - 验证方式：`RemoteTreeBrowser.test.tsx`、`HomePage.test.tsx` 与 `__tests__/modularArchitectureContract.test.js` 通过。
- [x] **阶段 4（P4）：原生 `OrvexVLCPlayer` WebDAV Keychain 内存直读、可选 UA 透传与同目录队列/云端字幕联动**
  - 产出：更新 `specs/OrvexVLCPlayerNativeComponent.ts`、`src/native/OrvexVLCPlayer.tsx`、`src/player/PlayerScreen.tsx`、`ios/OrvexRN/Native/OrvexFolderAccess.{h,mm}`、`ios/OrvexRN/Player/RCTOrvexVLCPlayer+Private.h`、`RCTOrvexVLCPlayer.mm`、`RCTOrvexVLCPlayer+Cast.mm`，重新运行 `pod install` 刷新 Codegen。
  - 影响范围：远端流播认证注入、同目录云端字幕挂载、DLNA 需鉴权 WebDAV 拦截提示与断点记录。
  - 验证方式：`__tests__/nativeRemoteAuthContract.test.js` 与 `__tests__/nativeRemoteStreamContract.test.js` 通过，原生随 `OrvexRN-Test` 编译通过。
- [x] **阶段 5（P5）：核心文档与知识索引同步、全量门禁与真机覆盖安装验收**
  - 产出：更新 `docs/DATA_MODEL.md`、`docs/ARCHITECTURE.md`、`docs/ROADMAP.md` 并运行 `npm run knowledge:build` 同步生成物；完成全量 `make check` 与双真机 `make install-device-fast` 覆盖安装。
  - 验证方式：`make check`（118 套件 635 用例）通过，`make install-device-fast` 构建并覆盖安装至 `iPad Pro 2022` 与 `iPhone 17 Pro Max` 成功。
- [x] **增量扩展（P6 · M 级）：迅雷云盘直连（无需 OpenList 服务端，官网桌面网页登录 + Web API）**
  - 背景：用户个人使用场景下无现成 OpenList 服务，按「已批准增量扩展」在同分支补齐直连迅雷云盘通道。
  - 产出：
    - 原生 `ios/OrvexRN/Native/OrvexThunderAuth.{h,mm}`（桌面模式 `WKWebView` 官网登录 `pan.xunlei.com`，被动观测网络头 + `localStorage` 提取凭据、持久化 `WKWebsiteDataStore`、`WebKit.framework` 显式链接）；
    - `src/mediaServer/thunderAuthBridge.ts` 与 `src/mediaServer/thunderClient.ts`（目录分页、`medias[].link.url` 优先、同目录字幕、401/`error_code=16` 自动 `refresh_token`、`error_code=9` 一键刷新授权、云离线增/查/删）；
    - `MediaServerModal.tsx`、`RemoteTreeBrowser.tsx`、`useMediaServers.ts`、`LibraryScreen.tsx`、`HomePage.tsx` 及 `src/downloads/` 探索页自动同步已授权迅雷云盘作为云离线投递目标。
  - 验证方式：`thunderClient.test.ts`、`__tests__/nativeThunderAuthContract.test.js`、`MediaServerModal.test.tsx`、`RemoteTreeBrowser.test.tsx` 及全量 `make check` + `make install-device-fast`。

## 验收与交接

| 标准/场景 | 环境与版本 | 准确命令/操作 | 通过/失败/未验证 | 截图或报告链接 |
| --- | --- | --- | --- | --- |
| 关卡 A 原型交互审阅 | 桌面浏览器 | 打开 [prototypes/openlist-webdav-library/index.html](../../../prototypes/openlist-webdav-library/index.html) | 已批准 | — |
| 静态类型、Lint、全量 Jest 与知识库检查 | macOS 工作区 | `make check`（`tsc --noEmit`、`eslint .`、120 suites / 646 tests、`knowledge:check`、`git diff --check`） | 通过 | — |
| 原生工程构建与真机覆盖安装 | `OrvexRN-Test` (Test-iphoneos) + `iPad Pro 2022` (`00008112-001E68A9112A201E`) + `iPhone 17 Pro Max` (`00008150-001A1C441E38401C`) | 修复重复大小写请求头与 `/drive/v1/files` 200 校验门控后执行 `make install-device-fast`（不自动启动、不清数据、不卸载） | 构建与双真机覆盖安装均通过 | — |
| 真机功能验收（迅雷云盘直连授权/目录/点播/云离线 + OpenList/WebDAV 集成） | 物理 `iPhone 17 Pro Max` / `iPad Pro 2022` | 用户于 2026-12-08 确认本轮验收通过；遗留细节问题转后续独立 `bugfix/*` 分支处理 | 已通过（用户确认） | — |
