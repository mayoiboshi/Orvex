# Tasks

## 1. OpenSpec 立项与模型协议扩展

- [x] 1.1 检出 `feature/downloader-engine-parity` 分支并编写 OpenSpec 提案、设计与规格文件，通过 `openspec validate "upgrade-downloader-engine-parity" --strict --no-interactive`
- [x] 1.2 扩展 `OrvexDownloadTypes.{h,mm}` 与 `src/downloads/downloadTypes.ts`，纳入 `hls` / `local-hls`、`activeSegments` / `totalSegments` / `completedSegments`、`headers`、`extractorHint` 与 `httpMaxSegments` 及远端后端类型

## 2. 原生多线程动态分片 HTTP 与 HLS/M3U8 引擎

- [x] 2.1 升级 `OrvexHTTPDownloadEngine.{h,mm}`：支持自定义请求头、`HEAD`/`GET bytes=0-0` 探测、可配置多段并发 `Range`、`pwrite` 原地并发写盘、空闲分片动态窃取（work-stealing）与分片表 `.orvexpart` 断点恢复及 `Relink` 延续分片进度
- [x] 2.2 新增 `OrvexHLSDownloadEngine.{h,mm}` 并注册到 Xcode 工程：支持 Master/Media M3U8 解析、`#EXT-X-MAP`、`#EXT-X-KEY`（`CommonCrypto` AES-128-CBC 解密）、并发拉取与重试、`.orvexpart/` 旁置目录断点恢复及顺序流式写入占位文件完成入库
- [x] 2.3 更新 `OrvexDownloadManager.{h,mm}` 与 `OrvexDownloadBridge.{h,mm}` 接入 `_hlsEngine`、`httpMaxSegments` 配置与带请求头/`extractorHint` 的 HTTP/HLS/Relink 原生接口

## 3. 幂等提取器、自动 Relink 与远端 RPC/OpenList 引擎

- [x] 3.1 更新 `src/downloads/manualLinkParser.ts` 支持 `.m3u8` 与网页直链嗅探识别；新建 `src/downloads/extractors.ts` 实现无 `eval` HTML 媒体嗅探提取与 OpenList 签名直链刷新，并编写对应单测
- [x] 3.2 新建 `src/downloads/remoteBackendStore.ts` 与 `src/downloads/remoteRpcClient.ts`，实现 aria2 JSON-RPC、qBittorrent WebUI v2 及 OpenList（目录浏览 / 直链获取 / 离线下载推送），并编写对应单测
- [x] 3.3 更新 `src/downloads/downloadBridge.ts` 与 `src/downloads/useDownloadController.ts`，接入 HLS 桥接、过期任务自动幂等 `Relink` 续传、OpenList 本地多线程拉取与远端任务轮询管控，并更新桥接单测

## 4. UI 升级与探索页交互

- [x] 4.1 新建 `src/downloads/RemoteBackendsModal.tsx`（aria2 / qBittorrent / OpenList 配置、连通测试、默认下载目标切换与 OpenList 目录浏览拉取）并增强 `src/downloads/ManualImportModal.tsx`
- [x] 4.2 更新 `src/screens/ExploreDownloadsScreen.tsx` 及其测试，增加 HTTP 并发分片设置、远端目标徽标、HLS 切片与并发线程进度展示、自动 Relink 重试按钮及远端任务暂停/恢复/移除控制（保持 `App.tsx < 1200` 行）

## 5. 全量校验、Release 真机构建与覆盖安装

- [x] 5.1 扩展 `__tests__/nativeDownloadContract.test.js` 校验多线程动态窃取、HLS AES-128 与工程注册，运行 `make check && npx eslint . --max-warnings=0 && openspec validate "upgrade-downloader-engine-parity" --strict --no-interactive` 确保 0 错误 0 警告
- [x] 5.2 完成 `OrvexRN-Production`（`Release`）`xcodebuild` 真机签名编译与 `codesign --verify --deep --strict` 校验，并覆盖安装到 iPhone 与 iPad 真机
