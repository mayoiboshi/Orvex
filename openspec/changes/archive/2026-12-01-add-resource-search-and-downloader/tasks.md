# Tasks

## 1. LibTorrent iOS XCFramework 构建与依赖接入

- [x] 1.1 编写 `scripts/build-libtorrent-ios.sh` 与 `scripts/bootstrap-libtorrent.sh`（基于本机 `cmake`、`ninja` 与 iOS 26 SDK 编译静态 `arm64` `libtorrent-rasterbar` 2.x + OpenSSL 3 + Boost 头文件，开启 `-fvisibility=hidden` 符号隔离），生成 `local_pods/LibTorrent/libtorrent.xcframework` 并验证真机静态符号导出无冲突
- [x] 1.2 创建 `local_pods/LibTorrent/LibTorrent.podspec` 并在 `ios/Podfile` 中接入，执行 `pod install` 验证 Xcode workspace 编译链接成功；同步更新 `scripts/generate-open-source-licenses.cjs` 与 `src/about/openSourceLicenses.ts` 纳入 BSD-3-Clause / BSL-1.0 / Apache-2.0 声明并通过许可清单校验

## 2. 原生下载模型、引擎协议与磁盘唯一事实存储

- [x] 2.1 在 `ios/OrvexRN/Downloads/` 下新建 `OrvexDownloadTypes.{h,mm}` 与 `OrvexDownloadEngine.h`（纯头文件声明零 `@implementation`），定义 `OrvexDownloadTask`、`OrvexSelectableFile`、`OrvexSideFile` 及可扩展引擎协议（为未来远端 qBittorrent/aria2 RPC 保留接口）并注册到 `ios/OrvexRN.xcodeproj/project.pbxproj`
- [x] 2.2 实现 `OrvexDiskTruthStore.{h,mm}`：管理受管目录 `Documents/OrvexDownloads`、入队 `O_EXCL` 原子 `Placeholder` 占坑（APFS 大小写冲突消歧 `stem (N).ext`）、同级 `.orvexpart` / `.resume` 旁置路径生成与唯一确定性清理不变量，并补充契约/原生单测验证重名与未完成清理逻辑

## 3. 原生 libtorrent 引擎、HTTP 断点引擎与单线程调度器

- [x] 3.1 实现 `OrvexLibTorrentEngine.{h,mm}`：隔离 C++ `#include <libtorrent/...>` 于 `.mm` 内部，支持 `magnet:` 元数据探测（BEP-9）与 `.torrent` 文件解析列出视频 `Selectable File` 与字幕/弹幕 `Side File`、文件优先级筛选、已完成任务新勾选 `Revive` 续传、顺序下载开关、`fast-resume` 存读盘、切网 socket 重建及限速控制
- [x] 3.2 实现 `OrvexHTTPDownloadEngine.{h,mm}`：基于 `NSURLSession` Stream/Data 流与随机/顺序断点 `pwrite` 原地写入，记录真实未压缩 `totalBytes`（规避 `gzip` 压缩长度陷阱）并在链接返回 403/410 时支持验证等价长度后 `Relink` 续传
- [x] 3.3 实现 `OrvexDownloadManager.{h,mm}` 与 `OrvexDownloadBridge.{h,mm}`：严格贯彻单一串行 `_authorityQueue` 状态归属与 `OrvexRunOnMain` 单一主线程出站派发、前后台状态转换 `fast-resume` 保存、可选前台防休眠开关（`idleTimerDisabled`）及队列快照持久化；补充 `__tests__/nativeDownloadContract.test.js` 校验线程归属、头文件隔离与 Xcode 工程注册

## 4. TypeScript 多协议资源搜索引擎与链接导入解析

- [x] 4.1 创建 `src/downloads/downloadTypes.ts`、`src/downloads/searchSourceStore.ts`（持久化至 `@orvex/download-sources/v1`）与默认可开关预设模板（Mikan / Nyaa / DMHY 等标准 RSS 源），包含协议与路径安全白名单校验
- [x] 4.2 实现 `src/downloads/searchProviders.ts`：包含并发隔离超时的 RSS/Atom 解析器、Torznab 适配器及无 `eval` 声明式 JSON 路径选择器；实现 `src/downloads/manualLinkParser.ts` 解析粘贴的 `magnet:` / `http(s)://` 链接与提取规则；编写 `src/downloads/searchProviders.test.ts` 与 `src/downloads/manualLinkParser.test.ts` 验证全部协议解析与异常隔离

## 5. 下载桥接、受管目录自动入库与番剧详情联动

- [x] 5.1 创建 `src/downloads/downloadBridge.ts`（封装 `NativeModules.OrvexDownloadBridge` 与事件订阅及降级回退）与 `src/downloads/useDownloadController.ts`，并编写 `src/downloads/downloadBridge.test.ts` 验证状态迁移、选文件、Relink 与 Revive 指令
- [x] 5.2 更新 `src/app/useMediaCatalog.ts` 与 `ios/OrvexRN/Native/OrvexFolderAccess.mm`：自动注册并维护受管根目录 `Documents/OrvexDownloads`（保持容器相对身份稳定），在任务完成事件到达时增量扫描新视频与同目录字幕/弹幕 `Side File` 入库，确保「清空媒体记录」不物理删除已下载视频，并补充对应集成测试

## 6. 第五标签「探索」双分段界面与 Orvex Glass V2 适配

- [x] 6.1 更新 `src/app/AppChrome.tsx`（扩展 `APP_TABS` 与 `Tab` 为首页 / 媒体库 / 探索 / 播放记录 / 设置五个入口）与 `App.tsx`（挂载 `useDownloadController` 并严格控制 `App.tsx < 1200` 行）
- [x] 6.2 创建 `src/screens/ExploreDownloadsScreen.tsx` 及子弹窗组件（`src/downloads/DownloadFilePickerModal.tsx`、`src/downloads/ManualImportModal.tsx`、`src/downloads/SearchSourcesModal.tsx`）：提供「资源搜索 / 下载队列」双分段、做种/体积徽标、暂停/继续/限速/顺序下载/防休眠开关、HTTP 失效 `Relink` 提示、`Revive` 追加选集与「立即播放」直达；遵循 Orvex Glass V2 实色卡片与减弱透明无损回退，在 `src/screens/WorkDetailScreen.tsx` 增加「搜索资源」一键跳转入口，并补充前端组件测试

## 7. 全量质量门禁、Release 真机构建与实体设备验收

- [x] 7.1 运行 `make check && npx eslint . --max-warnings=0` 与 `openspec validate "add-resource-search-and-downloader" --strict --no-interactive`，确认 TypeScript、ESLint、全部 Jest 测试套件及 OpenSpec 严格校验 0 错误 0 警告
- [x] 7.2 在独立特性分支 `feature/search-and-downloader` 执行 `OrvexRN-Production`（`Release`）`xcodebuild` 真机签名编译并通过，覆盖安装到 iPhone 与 iPad 真机完成多源搜索、磁力/种子选文件下载、同目录字幕入库、立即播放及前后台断点续传真机验收

## Workflow follow-up

- 真机验收通过后，同步变更并归档 OpenSpec 变更至 `openspec/changes/archive/`，随后提交、合并进 `main` 并推送。
