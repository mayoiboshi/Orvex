# 技术设计：下载引擎全面对齐升级（多线程分片、HLS、自动 Relink 与远端中继）

## Architecture Decisions

### 1. 多分片并发 HTTP Range + 动态窃取（`OrvexHTTPDownloadEngine`）
- 沿用 `ADR-0014` `O_EXCL` 占位与 `ADR-0015` 原地 `pwrite` + `.orvexpart` 旁置 JSON 状态的设计，但将单流 `{downloadedBytes, totalBytes}` 升级为分片表 `{totalBytes, supportsRange, etag, sourceURI, headers, segments: [{start, end, cursor}]}`。
- 探测阶段优先使用 `HEAD`（附加 `Accept-Encoding: identity` 与自定义头）；若服务端返回 `403`/`405`/`501` 或缺失 `Content-Length`，自动回退到 `GET` + `Range: bytes=0-0` 解析 `Content-Range` 与 `Accept-Ranges`。
- 当 `supportsRange == YES` 且 `totalBytes >= 4 MiB` 时按 `min(httpMaxSegments, totalBytes / 2MiB)` 划分区间并发拉取（默认 `8` 线程，上限 `16`）。
- **动态窃取（Work-Stealing）**：任意分片 `cursor > end` 完成时，检索同一任务中剩余未下载字节最多且 `remaining >= 2 MiB` 的活跃分片，将其在 `mid = other.cursor + remaining / 2` 对半拆分，立即启动新 `NSURLSessionDataTask` 接管 `[mid + 1, oldEnd]`，消除尾部慢连接长尾。
- 若任一分片收到 `HTTP 403` / `410`，立即取消同任务其他分片、保存最新分片游标表并进入 `OrvexDownloadStateExpired`，供 `Relink` 校验总长后无缝续传。

### 2. 原生 M3U8 / HLS 并发切片引擎（`OrvexHLSDownloadEngine`）
- 继承 `OrvexDownloadEngine` 协议并在独立 `_hlsQueue` 上运行，所有事件经过 `OrvexDownloadManager` 单一 `_authorityQueue` 汇流并经主线程单出口派发。
- 解析支持 `#EXT-X-STREAM-INF` 主播放列表（自动择优最高带宽流）、`#EXT-X-MAP` 初始化段（fMP4）、`#EXT-X-BYTERANGE` 与 `#EXT-X-KEY`（`NONE` 与 `AES-128`，显式或序列号大端 16 字节 IV，调用苹果系统 `<CommonCrypto/CommonCryptor.h>` 解密，拒绝 `SAMPLE-AES` DRM）。
- 旁置目录 `{finalPath}.orvexpart/` 存储 `manifest.json`、`init.bin` 与按序号命名的分片 `seg_XXXXXX.bin`，最多 `6` 并发拉取与单分片最多 `3` 次指数/短间隔重试。全部完成后按序流式拷贝写入 `task.savePath` 占位文件并由 `OrvexDiskTruthStore` 清理旁置目录。

### 3. 无 `eval` 幂等提取与过期自动 Relink
- TypeScript 层禁止动态执行脚本（无 `eval` / `Function`）：提供可组合的声明式 HTML 直链提取器（支持 `<video>` / `<source>` / `og:video` / 常见播放器脚本字符串中 `.m3u8` 与直链视频 URL）及 OpenList `/api/fs/get` 签名 URL 刷新器。
- 提取结果为下载任务注入可序列化的 `extractorHint` 与请求头 `headers`（如 `Referer`），持久化至原生 `tasks.json`；当 `useDownloadController` 观察到含 `extractorHint` 的任务迁移到 `expired` 时，自动（每轮过期仅触发一次防死循环）重调提取器并执行 `downloadBridge.relinkHttpDownload` 续传。

### 4. 远端 RPC 与 OpenList 网盘/云离线中继
- 完全在 TypeScript 层基于标准 `fetch` 与 JSON/表单协议实现 `aria2`（JSON-RPC 2.0）、`qBittorrent`（WebUI Cookie Auth `/api/v2/*`）及 `OpenList`（`/api/fs/list`、`/api/fs/get`、`/api/fs/add_offline_download`），密钥与连接配置保存在 AsyncStorage（`@orvex/download-backends/v1`）。
- 搜索结果和手动导入链接可根据当前选定的 `dispatchTarget` 路由到本机引擎、远端 aria2/qBittorrent 或 OpenList 离线下载；OpenList 浏览面板还支持选定网盘视频后一键以本地多线程 HTTP 分片引擎全速拉取到本地入库并支持自动 Relink。
