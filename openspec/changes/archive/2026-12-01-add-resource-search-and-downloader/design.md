# Design

## Context

Orvex 基于 React Native 0.88.1 New Architecture（Fabric）+ Objective-C++ 原生多媒体模块运行在 iOS / iPadOS 26+，现已具备基于 `OrvexFolderAccess` 的沙盒相对身份识别、自定义 `VLCKit 4.x` 播放、同目录字幕/弹幕扫描以及 DLNA 投屏能力（详见 `proposal.md`）。

本次新增「多协议在线资源搜索 + 本机 `libtorrent` 磁力/HTTP 下载器」，架构设计吸纳 [ghost-downloader-3-research.md](docs/references/ghost-downloader-3-research.md) 中的核心工程原则，并在法律合规上严格采用 **Clean-Room 独立实现**（不复制任何 GPL-3.0 代码）：原生 BT 核心选用 BSD-3-Clause 的 `libtorrent-rasterbar` 2.x。

## Goals / Non-Goals

**Goals:**
- 以独立构建脚本与 `local_pods/LibTorrent` XCFramework 形式集成 `libtorrent-rasterbar` 2.x（iOS `arm64` 静态库），隔离全部 Boost/OpenSSL 私有头文件避免污染主工程符号表。
- 贯彻「单一权威线程归属 + 主线程单出口派发」模型，确保后台会话、`NSURLSession` 与 UIKit / Fabric 事件之间零锁死锁、零非主线程 UI 访问。
- 以「磁盘即唯一事实来源（`O_EXCL` Placeholder + 原地写入 + 旁置 `.orvexpart`/`.resume`）」管理全部下载落盘与清理生命周期。
- 在 TypeScript 层提供声明式多协议搜索聚合（RSS/Atom 预设模板 + Torznab + 自定义 JSON 源 + 手动磁力/种子/直链解析），并与第 5 个 Tab「探索」、`WorkDetailScreen` 及本地媒体库自动入库打通。

**Non-Goals:**
- 不实现面向 App Store 的阉割或中继下载代理。
- 不实现越界 iOS 后台保活守护进程（仅提供前台防休眠开关 + 短时系统后台任务宽限以写盘 `fast-resume`）。
- 本期不交付远端 qBittorrent / aria2 RPC 登录与管理 UI，仅在原生引擎层定义 `OrvexDownloadEngine` 协议接口预留扩展。
- 不实现未完成 BT 分片的实时转码推流播放（支持顺序下载优先，但播放接入以完成后自动入库为主）。

## Domain Glossary（领域词汇与禁用混淆词）

| 正式术语 | 定义与生命周期 | `_Avoid_`（禁用混淆词） |
| --- | --- | --- |
| **Placeholder** | 任务入队时用 `O_EXCL` 在目标路径创建的空文件或空目录，作为命名冲突唯一事实来源 | `lock file` |
| **Part Path** | 旁置于成品路径同级的 `.orvexpart` 断点分片/字节位图及 `.resume` fast-resume 数据 | `temp`、`cache` |
| **Selectable File** | 多文件磁力/种子解析出的主媒体文件节点（支持独立勾选、优先级控制与事后 `Revive`） | `attachment` |
| **Side File** | 与视频同行或同组的字幕（`.srt`/`.ass`/`.ssa`/`.vtt`）、弹幕（`.xml`/`.json`）等伴生文件 | `sidecar` |
| **Relink** | HTTP 链接鉴权过期后替换新直链、核验未压缩总字节数一致并保留原 `Part Path` 续传 | `restart` |
| **Revive** | 已完成多文件任务新勾选额外 `Selectable File` 后安全回到下载态 | `reopen` |
| **Source Provider** | 仅解析远端/手动输入为标准化搜索结果条目的 JS 提取器，不承载大流量传输 | `downloader` |

## Decisions

### Decision 1: 引擎架构与单一权威线程归属
采用原生 `OrvexDownloadManager` 作为唯一权威状态调度器，内部通过两条专用队列隔离状态与传输 IO，并用 `OrvexDownloadEngine` 协议隔离具体协议后端（本机 `libtorrent`、HTTP 断点引擎及未来远端 RPC 后端）：

```mermaid
flowchart LR
  UI["ExploreDownloadsScreen / JS Bridge"] -->|"Commands"| Bridge["OrvexDownloadBridge (RCTBridgeModule)"]
  Bridge -->|"dispatch_async"| Auth["OrvexDownloadManager (Serial Authority Queue)"]
  Auth -->|"Protocol Command"| LT["OrvexLibTorrentEngine (lt::session Network Thread)"]
  Auth -->|"Protocol Command"| HTTP["OrvexHTTPDownloadEngine (NSURLSession)"]
  Auth -.->|"Reserved Protocol"| RPC["Future qBittorrent / aria2 RPC Engine"]
  LT -->|"Alerts / Progress"| Auth
  HTTP -->|"Range / Completion"| Auth
  Auth -->|"OrvexRunOnMain()"| Out["Single Main-Thread Event Emitter → RN"]
```

- **为什么选 `libtorrent-rasterbar` 2.x + `OrvexDownloadEngine` 协议而非纯 Swift/JS BT 实现**：`libtorrent` 在 DHT、uTP、PEX、BEP-9 磁力元数据拉取、fast-resume 与顺序下载上成熟度无可替代，且为 BSD-3-Clause 协议（兼容 Orvex 许可证栈，区别于 GPL-3.0 的 Aria2/Ghost-Downloader-3 代码）。通过抽象 `id<OrvexDownloadEngine>`，二期只需新增 `OrvexRemoteRPCEngine` 即可无需重写队列与 UI 接入 NAS 远端下载器。
- **为什么坚持单串行权威队列 + 单一主线程出口**：避免在下载器回调中散落 `@synchronized` / 互斥锁，所有 task 字典突变、`@orvex/downloads/v1` 快照生成与磁盘占位创建全部串行在 `_authorityQueue` 完成；向 JS 发送事件或操作 UIKit 前一律经 `OrvexRunOnMain` 收口。

### Decision 2: `LibTorrent` 静态 XCFramework 构建与符号隔离
参考 `scripts/build-whisper-ios.sh` 与 `local_pods/WhisperCpp/WhisperCpp.podspec`：
- 新增 `scripts/build-libtorrent-ios.sh`，基于本机已有的 `cmake` + `ninja` + Xcode iOS 26 SDK 编译 `arm64` 静态 `libtorrent.a`（以及最小静态 OpenSSL 3 `libssl.a`/`libcrypto.a` 以支持 HTTPS Tracker 和加密连接 + header-only Boost 1.x）。
- 产物打入 `local_pods/LibTorrent/libtorrent.xcframework` 并通过 `local_pods/LibTorrent/LibTorrent.podspec` 引入 `ios/Podfile`。
- 通过 `.mm` 隔离 C++ 实现（仅在 `.mm` 中 `#include <libtorrent/...>`，所有 `.h` 头文件保持纯 Objective-C 接口且绝不包含 `@implementation`），使用 `-fvisibility=hidden` 防止与 `VLCKit`/`LlamaCpp` 中的 C++ 或 OpenSSL 符号碰撞；同步更新 `scripts/generate-open-source-licenses.cjs` 纳入 `libtorrent-rasterbar`（BSD-3-Clause）、`Boost`（BSL-1.0）、`OpenSSL`（Apache-2.0）。

### Decision 3: 磁盘即唯一事实来源与旁置续传模型
所有下载成品默认写入 App 容器受管目录 `Documents/OrvexDownloads`：
1. **入队 `Placeholder` 占坑**：调度器在 `_authorityQueue` 使用 `open(path, O_CREAT | O_EXCL | O_WRONLY, 0644)`（目录型多文件任务使用 `mkdir(dirPath, 0755)`）确认目标名空闲；若 `EEXIST`（涵盖 APFS 大小写不敏感碰撞），按 `stem (N).ext` 递增尝试直至 `O_EXCL` 成功，绝不依赖“内存任务列表”判断重名。
2. **原地写入 + 旁置路径（`Part Path`）**：
   - 单文件 HTTP 任务直接原地写入目标路径 `p`（借助预分配/断点偏移直接 `pwrite`），同级 `{p}.orvexpart` 记录已下载范围、ETag、`Last-Modified`、真实未压缩 `totalBytes` 与原始 URI；完成后原子删除 `{p}.orvexpart`。
   - 磁力/种子任务落地至 `Documents/OrvexDownloads/<sanitized-torrent-name>/`，`libtorrent` 直接按勾选文件优先度写入目标文件夹内真实路径；快恢复数据统一存放在旁置 `<task-id>.resume`（受管 meta 目录 `/Application Support/OrvexDownloads/resume/` 或同级 `.resume`，并在取消/删除时一并原子清除；对用户未勾选的视频文件在 `libtorrent` 中设为 `dont_download` 避免产生零字节垃圾占位）。
3. **清理与空文件不变量**：
   - 未完成任务取消/删除时，清理其旁置 `.orvexpart`/`.resume` 并移除未完成的 `Placeholder`（保留同一合集目录中此前已完成且用户保留的视频，除非显式勾选「同时删除已下载文件」）。
   - **Relink 校验**：HTTP 直链返回 `403`/`410`/`416` 等失效状态时进入「链接过期，待更新」；用户更新 URL 后先发 `HEAD`（或 `Range: bytes=0-0`）校验未压缩实体长度（排除 `Content-Encoding: gzip/br` 压缩体误导）及 ETag/文件名兼容后衔接原 `.orvexpart` 断点续传。

### Decision 4: 搜索源协议与安全提取边界
Search 层完全在 TypeScript (`src/downloads/searchProviders.ts` 等) 实现，**严格遵循「提取与传输分离」**：
- **内置可开关预设模板**（默认含可关闭的 Mikan RSS、Nyaa RSS、动漫花园 DMHY RSS 等公开标准 XML/RSS 地址），用户可在源设置页随时启用/停用、修改镜像域名或恢复默认。
- **Torznab 适配**：支持配置 `baseUrl`（仅允许 `http://` 或 `https://`）、可选 `apiKey` 及分类筛选，解析标准 `<rss><channel><item>` 与 `torznab:attr`（`seeders`/`peers`/`size`/`magneturl`）。
- **自定义声明式 JSON 搜索源**：采用安全路径表达式（例如 JSONPath 风格的点号路径 `items[].title` + GET 请求模板 `{query}`），**禁止任何 `eval` / `Function` / 任意 JS 代码执行**；支持用户粘贴 JSON 导入及一键导出。
- **并发检索与故障隔离**：所有启用源使用 `Promise.allSettled` + 单源 8s 超时控制，单源网络报错只产生局部状态提示而不影响其余源展示；搜索结果中的下载链接进入统一规范化校验（仅放行 `magnet:?xt=urn:btih:...`、`http://`、`https://`）。

### Decision 5: 第 5 个底部 Tab、媒体库集成与 `App.tsx` 行数预算
- **`OrvexSystemTabs` 第 5 个标签**：在 `src/app/AppChrome.tsx` 的 `APP_TABS` 中将 `Tab` 扩展为 `'home' | 'library' | 'explore' | 'history' | 'settings'`（第 3 位放置 `探索`，图标 `safari` / `safari.fill` 或 `arrow.down.circle` / `arrow.down.circle.fill`），与首页、媒体库、播放记录、设置共同在 5 栏系统 `UITabBar` 下均匀分布（iOS 标准 5 Tab 上限内不触发「更多」折叠）。
- **模块化文件拆分（守护 `App.tsx < 1200` 行）**：所有探索/下载状态与回调抽离为自定义 Hook `src/downloads/useDownloadController.ts`（类似 `useMediaCatalog` / `useMetadataCatalog`）及页面组件 `src/screens/ExploreDownloadsScreen.tsx`，`App.tsx` 仅增加不超过 ~25 行的 Hook 挂载与页面切换，确保严格停留在 `1170` 行以内。
- **自动入库与清空记录保护**：`useMediaCatalog` 在初始化与收到原生任务完成事件时，确保受管根目录 `Documents/OrvexDownloads` 已注册（使用固定确定性 root ID 并借助既有 `OrvexFolderAccess` 容器相对身份消除重装偏移），增量扫描入库；`catalogReset` 仅清索引库键而不删除 `Documents/OrvexDownloads` 磁盘内容。

## Risks / Trade-offs

- **[Risk] iOS 后台挂起导致未完成磁力断流** → 提供前台「下载时保持屏幕常亮」可选开关、底部迷你窗播放他片时持续下载，并在 `applicationWillResignActive` 时同步触发 `libtorrent` `save_resume_data()` 落盘保证下次秒恢复；在 UI 明确提示 iOS 后台挂起边界，同时预留远端 RPC 接口支持二期对接 NAS。
- **[Risk] `libtorrent` + `OpenSSL` + `Boost` 增大安装包体积与构建耗时** → 通过 `scripts/build-libtorrent-ios.sh` 裁剪关闭 Python 绑定、示例与不需要的特性、仅打 `arm64` 真机静态库（Release + `-Os`/LTO 裁剪），以 prebuilt `XCFramework` 形式纳入 `local_pods/` 避免日常 `xcodebuild` 重复编译。
- **[Risk] iOS 局域网/蜂窝网切换或本地端口被占用导致 BT/DHT 僵死** → 使用随机端口 + `nw_path_monitor_t` 监听网络接口变化，切网时在 `_authorityQueue` 通知 `lt::session::reopen_network_sockets()`。
- **[Risk] 自定义搜索源响应结构异常或恶意字段注入** → 采用纯文本 XML/JSON 解析与白名单协议校验，过滤超长字符串与非法路径字符（`..`、`/`、`\`、控制字符）后才传递给原生命名逻辑。

## Migration Plan

1. 离线构建并缓存 `local_pods/LibTorrent/libtorrent.xcframework`（真机 `arm64` + 模拟器按需），通过 `pod install` 接入工程。
2. 增量新增原生模块与前端 `src/downloads/`，保持现有播放、字幕、弹幕、DLNA 投屏路径 100% 向后兼容；老版本用户升级后首次打开即自动挂载受管目录 `Documents/OrvexDownloads`（空目录时不污染媒体库列表，仅在有文件入库时显示）。
3. 若极端情况需要回滚，只需关闭预设搜索源或移除 `local_pods/LibTorrent` pod 引用，不影响已有本地媒体库、播放记录与外部授权目录数据。
