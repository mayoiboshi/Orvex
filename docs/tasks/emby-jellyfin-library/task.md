# emby-jellyfin-library：Emby / Jellyfin 远程媒体库接入

- 等级及依据：L；跨服务器认证与凭据隔离、新媒体源抽象、首页/媒体库/详情页融合、直链流播带认证 Header 与字幕轨加载、以及播放进度双向同步，涉及多模块与核心播放链路。
- 状态：已完成
- 当前阶段：Acceptance（真机验收通过并合入 `main`）
- 工作树/分支/基线：`feature/emby-jellyfin-library`（已合并 `main` `e254200` 并完成合入）
- 负责人及并发占用：主智能体协调
- 阻碍：无
- 下一步：—

## 需求与验收标准

### 1. 一期交付目标
1. **多服务器管理与安全凭据**
   - 支持添加、编辑、删除、启用/停用多个 Emby / Jellyfin 服务器（`http://` / `https://` 基址 + 用户名/密码登录或直接 API Key 认证）。
   - 支持「测试连接」并识别服务端类型/版本/用户名；非敏感配置存 AsyncStorage，访问令牌与密码/API Key 隔离写入 iOS Keychain（复用 `OrvexSecureStore`）。
2. **首页与媒体库双端融合**
   - **首页**：
     - 「继续观看」融合远端服务器的 `Resume` 断点条目（带服务器名称/类型角标，并与本地记录去重或按最近观看排序）；
     - 「媒体来源」并列展示本地目录与已连接的 Emby / Jellyfin 服务器状态与快捷入口。
   - **媒体库**：
     - 顶部支持数据源筛选胶囊（「全部 / 本地 / <各已启用服务器>」），可切换浏览各个 Emby/Jellyfin 的视图分类（如动画、电影、剧集）、合集及搜索远端条目。
3. **远端作品详情与直链原画流式播放**
   - 点击远端剧集/电影打开统一风格的 `WorkDetailPage`，展示服务端海报/剧照、简介、分季与分集、以及流媒体内嵌音轨/内嵌字幕/外挂字幕标识。
   - 使用原生 `VLCMediaPlayer`（`Direct Play` 原画直链 + 自定义 HTTP Header / Token 认证）进行流式播放，支持无缝切换内嵌音轨、内嵌字幕及加载服务器下发的外挂字幕（如 `.ass` / `.srt` / `.vtt`）。
4. **播放进度双向同步**
   - **起播同步**：进入远端条目详情或点击播放前拉取服务端最新 `PlaybackPositionTicks`，断点准确续播。
   - **回写同步**：播放中节流上报、暂停/Seek/自然播完/退出播放页时调用服务端 Sessions Progress / Stopped 接口回写最新进度及已看状态（`Played`）；断网/超时失败不阻塞本地播放并给出明确非致命提示。

### 2. 非目标（本期不做，后续分期推进）
- 服务端 HLS 实时转码与转码码率选择（留作后续扩展）。
- 网盘接入（二期通过现有 OpenList / WebDAV 统一挂载进「媒体库」直连流播，涵盖百度网盘/阿里云盘/夸克/115 等）。
- 离线下载服务器媒体到本地受管目录。

### 3. 异常与空状态边界
- 服务器不可达、Token 过期（401/403）或切换网络导致 TLS 失败时，首页/媒体库降级展示明确错误徽标与一键「重新认证/重连」，不阻塞本地媒体库浏览与播放。
- 未配置任何远端服务器时，首页与媒体库保持与当前纯本地模式一致，仅在「媒体来源 / 管理」提供清晰接入入口。

### 4. 可观察验收标准
- 可在设置或「媒体来源」添加一台 Emby 或 Jellyfin 服务器，测试连接通过后，首页「媒体来源」与「媒体库」立即呈现远端内容。
- 在媒体库切换数据源并搜索，点击剧集可进入详情页并起播原画直链，画面、音轨与外挂字幕正常输出。
- 播放途中拖进度、暂停或退出后，在 Emby / Jellyfin Web 端或回到首页「继续观看」可见同步后的断点位置。

## 原型与设计评审

- 原型路径：[prototypes/emby-jellyfin-library/index.html](../../../prototypes/emby-jellyfin-library/index.html)（独立可交互 HTML 原型，纯模拟数据，不触碰任何生产入口或真实凭据）。
- 运行方式：在桌面浏览器直接打开该 HTML 文件即可交互；支持切换 **iPhone 竖屏 (390×844)**、**iPhone 横屏 (844×390)**、**iPad 宽屏 (1024×768)**、Safe Area 叠加线及浅色/深色外观。
- 原型覆盖界面：
  1. 首页融合态（本地 + Emby/Jellyfin 续播与来源分组）；
  2. 媒体库数据源切换态（全部 / 本地 / Emby / Jellyfin + 分类与搜索）；
  3. 服务器管理弹窗（多服务器列表、新增表单、测试连接成功/鉴权失败模拟）；
  4. 远端作品详情与直链流播模拟（原画直链 URL + 字幕/音轨切换 + 进度回写状态提示）。

### RN 可行性及平台边界评估

1. **VLCKit 4.x 远程直链与自定义认证 Header**：
   - Emby / Jellyfin 的 `Direct Play` 直链通常需要查询参数（如 `api_key=...&Static=true`）或 `X-Emby-Token` / `Authorization` HTTP Header。
   - **已验证需重点核对的原生边界**：现有 `RCTOrvexVLCPlayer` 通过 `VLCMedia` 打开 URL（当前主要用于本地安全书签与 DLNA 局域网/HTTP 源），需要在关卡 B 的技术设计阶段确认：`VLCMedia` 在定制 VLCKit 4.x 中是否支持通过 `options` 传递 `:http-user-agent` / 自定义 `X-Emby-Token`，或直接在 Emby/Jellyfin 官方支持的直链 Query Token（`api_key=` / `MediaSourceId` + `Static=true`）下由 VLCKit 原生消费；若服务端下发独立外挂字幕 URL，需确认复用现有 `addPlaybackSlave:` / 外挂字幕下载缓存路径（不污染本地受管库）。
2. **数据身份隔离（关键风险）**：
   - Emby/Jellyfin 远端条目 ID 必须使用稳定复合前缀（如 `emby:<serverId>:<itemId>` / `jellyfin:<serverId>:<itemId>`），严格与本地 `@orvex/library/v1` UUID 及安全书签域隔离，避免清空本地记录或重新授权文件夹时误删远端服务器配置或远端缓存。
3. **凭据与安全边界**：
   - 密码不建议长期明文驻留，登录交换 `AccessToken` 后仅将 `AccessToken`（及手动填写的 API Key）写入 `OrvexSecureStore`（iOS Keychain）。
   - 局域网自建 Emby/Jellyfin 常见 `http://192.168.x.x:8096`，需兼容 iOS ATS（现有工程局域网能力与 HTTP 配置将在关卡 B 核对）。
4. **双端尺寸与 Safe Area**：
   - iPhone 竖屏顶部来源筛选胶囊需防换行挤压，横屏与 iPad 宽屏（左右双栏 / 多列 Poster）可复用现有 `OrvexGlassSurface` 与 `LibraryGeometry` 响应式网格算法。

## 批准记录

| 关卡 | 状态 | 日期与用户消息引用/原话 | 明确批准的版本、范围及未决项 |
| --- | --- | --- | --- |
| A：需求与原型 | 已批准 | 2026-12-05（「可以！」） | 批准一期 Emby/Jellyfin 范围与 `prototypes/emby-jellyfin-library/index.html`；网盘统一留待二期 |
| B：技术设计与实施计划 | 已批准 | 2026-12-05（「可以！」） | 批准独立数据域（`@orvex/media-servers/v1` + Keychain）、统一协议客户端、复合 ID 瞬态映射、`VLCMedia` 直链最小增量扩展与 4 阶段实施计划 |

## 技术设计

### 1. 重大架构选择（需随关卡 B 一并审批）
1. **独立远端媒体服务器数据域（Keychain 凭据隔离）**：
   - 服务器列表与非敏感元数据（`id`、`kind: 'emby' | 'jellyfin'`、`name`、`baseUrl`、`userId`、`username`、`enabled`）存 AsyncStorage `@orvex/media-servers/v1`。
   - 访问令牌 `accessToken` / 手动 `apiKey` 通过既有 `src/settings/secureStore.ts`（原生 `OrvexSecureStore`）隔离写入 iOS Keychain（键格式 `mediaServer.token.<id>`），严禁落盘明文凭据，亦严禁混入 `@orvex/library/v1`。
2. **统一 Emby / Jellyfin 协议适配层（`src/mediaServer/embyJellyfinClient.ts`）**：
   - 两者的用户级 REST 接口高度同源（`/Users/AuthenticateByName`、`/System/Info/Public`、`/Users/{userId}/Views`、`/Users/{userId}/Items`、`/Users/{userId}/Items/Resume`、`/Shows/{seriesId}/Episodes`、`Direct Play` 流直链 `/Videos/{itemId}/stream?Static=true&MediaSourceId=...&api_key=...`、外挂字幕端点 `/Videos/{itemId}/{mediaSourceId}/Subtitles/{index}/Stream.<format>?api_key=...`、播放上报 `/Sessions/Playing` / `/Sessions/Playing/Progress` / `/Sessions/Playing/Stopped`）。
   - 用统一适配器 + 细微 Header/字段兼容分支（`Authorization: MediaBrowser Client="Orvex", Device="iOS", DeviceId="...", Version="1.0.0", Token="..."` 与 `X-Emby-Token`），避免重复维护两套几乎相同的客户端。
3. **远端条目瞬态映射与复合身份隔离**：
   - 远端条目不写入 `@orvex/library/v1`；所有路由与缓存统一使用复合键 `emby:<serverId>:<itemId>` 或 `jellyfin:<serverId>:<itemId>`，保证清空本地记录/重新授权目录不会破坏远端库，也不污染本地 `fileIdentity` 查重。
   - 点击播放时构造瞬态 `ImportedMedia` 视图对象（`sourceKind: 'remote'`、`remoteStreamUrl`、`remoteSubtitles`、`remoteServerId`、`remoteItemId`），复用现有 `App.tsx` 播放队列、会话守卫（`sessionId`/`viewGeneration`）与 `PlayerScreen`。
4. **原生播放器最小增量扩展（`RCTOrvexVLCPlayer`）**：
   - `RCTOrvexVLCPlayer.mm` 打开来源时识别 `http://` / `https://` 直链：直接通过 `VLCMedia mediaWithURL:url` 打开，附加 `:network-caching=1500` 保证局域网/公网直链抗抖动，**跳过**本地安全书签获取与本地文件目录弹窗（仍可按媒体指纹记忆音轨/字幕选择）。
   - 当传入服务端下发的外挂字幕列表（URL + 语言 + 编码格式 `.ass`/`.srt`/`.vtt`）时，在 `OrvexModernProductionTracks` 解析就绪后展示并允许用户通过 `addPlaybackSlave:` 挂载服务端外挂字幕。
   - 局域网 `http://` 访问继续复用 `Info.plist` 中已配置的 `NSAllowsLocalNetworking = true`。

### 2. 新增模块与接入边界
- **新增目录 `src/mediaServer/`**：
  - `mediaServerTypes.ts`：服务器配置、认证信息、远端媒体视图/作品/剧集/字幕流、播放上报负载类型。
  - `mediaServerStore.ts`：AsyncStorage + `OrvexSecureStore`（Keychain）读写、HTTP/HTTPS 地址校验、`schemaVersion: 1` 损坏保护。
  - `embyJellyfinClient.ts`：统一 Emby / Jellyfin REST 客户端、测试连接、认证换 Token、分页目录与续播拉取、Direct Play 直链构造与字幕流解析、10,000,000 ticks/s 进度互转与进度回写。
  - `useMediaServers.ts`：连接态管理、首页/媒体库聚合数据刷新、并发/卸载守卫与失败降级错误状态。
  - `MediaServerModal.tsx`：多服务器列表、启用/停用、测试连接与认证表单弹窗（复用 Orvex Glass V2）。
- **既有文件最小改造点**：
  - `src/home/HomePage.tsx`：首页「继续观看」混排远端 `Resume` 条目（含服务端角标与进度条）；「媒体来源」列出已接入 Emby/Jellyfin 服务器并可一键直达媒体库或管理弹窗。
  - `src/screens/LibraryScreen.tsx`：顶部数据源胶囊切换（「全部 / 本地 / 各启用服务器」）、远端分类视图与搜索（复用 `LibraryGeometry` 响应式网格）。
  - `src/screens/WorkDetailScreen.tsx`：兼容展示远端作品海报/简介/分集/音轨与外挂字幕标签，直接拉取最新断点起播。
  - `App.tsx` & `specs/OrvexVLCPlayerNativeComponent.ts` & `ios/OrvexRN/Player/RCTOrvexVLCPlayer*.mm`：打通远端直链起播、服务端外挂字幕挂载与播放中/暂停/Seek/EOF/退出进度双向回写。

### 3. 兼容性、性能与风险控制
- 大库分页：服务端目录拉取默认分页（如 `Limit=40`）并按服务器/分类懒加载，避免一次性拉取阻塞 JS 线程。
- 断网/过期降级：401/网络错误仅标记对应服务器为 `offline` / `unauthorized` 并提示「重连/重新登录」，不阻塞本地库与其它已连接服务器。
- 进度回写节流与幂等：播放中按 10 秒节流上报 `Sessions/Playing/Progress`（同时保留本地展示缓存），暂停/Seek/EOF/退出立即触发上报并用 `PlaySessionId` 防串台，网络失败不弹窗打断观看。

## 分阶段实施计划

- [x] **阶段 1（P1）：服务器配置存储、协议客户端与服务器管理界面**
  - 产出：`src/mediaServer/mediaServerTypes.ts`、`mediaServerStore.ts`、`embyJellyfinClient.ts`、`useMediaServers.ts`、`MediaServerModal.tsx`，并接入首页「Emby / Jellyfin」媒体服务器管理入口。
  - 验证：`mediaServerStore.test.ts`、`embyJellyfinClient.test.ts`、`MediaServerModal.test.tsx` 与全量 `make check`（109 套件 / 593 用例）通过。
- [x] **阶段 2（P2）：首页融合与媒体库多数据源浏览/搜索**
  - 产出：更新 `HomePage.tsx`（远端服务器续播横向轨 + 「媒体来源」多服务器在线/异常状态行）、新增 `RemoteLibraryBrowser.tsx` 并在 `LibraryScreen.tsx` 接入顶部数据源胶囊切换与搜索分页，已接入 `App.tsx`。
  - 验证：`RemoteLibraryBrowser.test.tsx`、`HomePage.test.tsx` 与全量 `make check` 通过。
- [x] **阶段 3（P3）：远端详情页 + 原生 `VLCKit` 直链流播与服务端外挂字幕**
  - 产出：新增 `RemoteWorkDetailModal.tsx` 与 `MediaServerOverlays.tsx`，扩展 `RCTOrvexVLCPlayer.mm` 支持 `http(s)` 原画直链（`:network-caching=1500`）及 `addRemoteSubtitles` 外挂字幕挂载（由 `PlayerScreen.tsx` 下发）。
  - 验证：`__tests__/nativeRemoteStreamContract.test.js`、`RemoteWorkDetailModal.test.tsx` 与 `xcodebuild` 编译通过。
- [x] **阶段 4（P4）：播放进度双向同步 + 最终文档与知识库收口**
  - 产出：新增 `remotePlaybackSync.ts`（`RemotePlaybackSyncController`），接通起播拉取断点与播中/暂停/EOF/退出进度双向回写（不污染本地 `@orvex/library/v1`）；同步更新 `docs/DATA_MODEL.md` 与 `docs/knowledge/generated/storage-keys.json`。
  - 验证：`remotePlaybackSync.test.ts`、`npm run knowledge:check -- --strict-review` 与全量 `make check` 通过，覆盖安装双端真机待用户验收。

## 验收与交接

| 标准/场景 | 环境与版本 | 准确命令/操作 | 通过/失败/未验证 | 截图或报告链接 |
| --- | --- | --- | --- | --- |
| 关卡 A 原型交互审阅 | 桌面浏览器 | 打开 `prototypes/emby-jellyfin-library/index.html` | 已批准 | — |
| 静态校验与全量单测 | macOS 工作区 | `make check && git diff --check` | 通过（typecheck、eslint、113 suites / 603 tests、knowledge:check） | — |
| 真机覆盖安装与播放/横屏修复验收 | 本地 Jellyfin 12.4.0 + iOS 26 真机 | `make install-device-fast` 后用户真机点播与横屏弹窗复看 | 通过（用户确认播放与横屏弹窗/图标修复验收通过） | — |
