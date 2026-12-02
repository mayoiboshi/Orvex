# 变更提案：下载引擎全面对齐升级（多线程分片 HTTP、原生 HLS/M3U8、幂等自动 Relink 与远端/云离线中继）

## Why
当前 Orvex 的下载核心（V1）已经具备单线程权威状态模型（`ADR-0012`）、`O_EXCL` 磁盘唯一事实占位（`ADR-0014`）及旁置进度文件（`ADR-0015`）等工程骨架，但与 `Ghost-Downloader-3` 相比，在**实际吞吐火力**、**流媒体协议支持**、**过期链接自愈**以及**iOS 端云/远端离线协作**上仍有四项明显短板：
1. HTTP 下载目前每个任务仅使用单条顺序 `NSURLSessionDataTask`，在网盘、NAS 反代或 CDN 单连接限速场景下无法跑满带宽。
2. 缺少 `.m3u8` / HLS 并发切片与加密解密组装能力，无法离线缓存常见番剧流媒体源。
3. 当直链因鉴权时效返回 `403`/`410` 时，现有 `Relink` 仍需用户人工重新粘贴 URL，尚无幂等自动提取重绑定步骤。
4. 原生 `OrvexDownloadEngine` 已预留远端接口但尚未实现 aria2 / qBittorrent / OpenList 对接，iOS 移动端在纯 BT 死种或后台挂起场景下缺少云端或家庭 NAS 中继通道。

## What Changes
- **HTTP 多分片并发 + 动态窃取（Work-Stealing）引擎**：升级 `OrvexHTTPDownloadEngine`，支持自定义请求头（`Referer` / `User-Agent` / `Cookie` / `Authorization`）、`HEAD`/`GET bytes=0-0` 探测、`4..16` 段并发 Range 请求、按字节区间 `pwrite` 原地并发落盘、空闲线程动态窃取未完成大分片区间（work-stealing）以及分片表断点恢复。
- **原生 M3U8 / HLS 并发切片与 AES-128 解密引擎**：新增 `OrvexHLSDownloadEngine`，支持主/媒体播放列表解析、`#EXT-X-MAP` 与 `#EXT-X-BYTERANGE`、多连接并发拉取 `.ts`/fMP4 分片、`<CommonCrypto/CommonCryptor.h>` AES-128-CBC 解密、`.orvexpart/` 旁置目录断点恢复及无损流式组装写入 `O_EXCL` 占位文件。
- **无 `eval` 幂等提取器与过期自动 Relink**：在 TypeScript 层新增 `extractors.ts`（HTML 媒体直链嗅探 + OpenList `/api/fs/get` 签名直链刷新），为任务携带 `extractorHint`，在本地任务因 403/410 进入 `expired` 状态时自动刷新直链并校验未压缩字节总长度后无感 `Relink` 续传。
- **远端 RPC 与 OpenList 网盘/云离线中继**：实现 `@orvex/download-backends/v1` 配置存储与 `remoteRpcClient.ts`，支持 **aria2 JSON-RPC**、**qBittorrent WebUI v2** 及 **OpenList (AList)** 的连通测试、任务下发/暂停/恢复/删除与队列统一展示，以及 OpenList 目录浏览、高速多线程拉取与云离线推送。
- **探索页交互与配置升级**：新增 `RemoteBackendsModal.tsx`，增强 `ManualImportModal.tsx` 与 `ExploreDownloadsScreen.tsx`（HTTP 并发分片挡位、远端目标切换、HLS 切片进度、自动 Relink 快捷操作与远端任务管控），严格保持 `App.tsx` 不膨胀（`< 1200` 行）。

## Capabilities
### Modified Capabilities
- `resource-search-and-downloader`: 为资源搜索与下载器增加多线程动态分片 HTTP 加速、原生 M3U8/HLS 并发解密组装、幂等自动 `Relink` 以及 aria2 / qBittorrent / OpenList 远端与云离线后端对接规范。

## Impact
- **iOS Native**：`ios/OrvexRN/Downloads/` 新增 `OrvexHLSDownloadEngine.{h,mm}`，升级 `OrvexDownloadTypes.{h,mm}`、`OrvexHTTPDownloadEngine.{h,mm}`、`OrvexDownloadManager.{h,mm}` 与 `OrvexDownloadBridge.{h,mm}`，并在 `project.pbxproj` 注册新源文件。
- **TypeScript / UI**：新增 `src/downloads/{extractors,remoteBackendStore,remoteRpcClient}.ts`、`src/downloads/RemoteBackendsModal.tsx` 及对应单元测试；扩展 `downloadTypes.ts`、`manualLinkParser.ts`、`downloadBridge.ts`、`useDownloadController.ts`、`ManualImportModal.tsx`、`ExploreDownloadsScreen.tsx`。
- **OpenSpec**：同步扩展 `resource-search-and-downloader` 主规格，不破坏既有本地媒体库与玻璃视觉系统约束。
