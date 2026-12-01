# Proposal

## Why

Orvex 目前仅能播放用户提前拷贝或授权的本地与局域网文件夹视频，缺少应用内发现番剧资源并直接下载入库的闭环能力。参考 [ghost-downloader-3-research.md](docs/references/ghost-downloader-3-research.md) 提炼的多线程单一权威归属、磁盘唯一事实占位、旁置断点续传与提取/执行解耦原则（严格遵守 GPL-3.0 零代码复制边界），需要在 Orvex 中落地原生的在线资源搜索整合与磁力/直链下载器，并结合现有媒体库、同目录字幕匹配、弹幕与 DLNA 投屏形成完整端侧观影闭环。

## What Changes

- **原生磁力与 HTTP 下载引擎**：新增静态构建的 `libtorrent-rasterbar` 2.x（BSD-3-Clause）iOS `arm64` XCFramework（`local_pods/LibTorrent`）与可扩充抽象下载引擎接口 `OrvexDownloadEngine`（同时预留 qBittorrent / aria2 等远端 RPC 引擎扩展点），支持 `magnet:` 磁力链接、`.torrent` 种子文件解析选文件与 HTTP(S) Range 断点续传。
- **单一权威线程与磁盘唯一事实模型**：所有下载状态机由串行权威队列拥有、通过主线程单出口向 RN 派发；入队即以 `O_EXCL` 创建磁盘 `Placeholder` 作为冲突唯一事实来源，采用原地写入 + 同级旁置 `.orvexpart` / `.resume` 快恢复文件，并支持 HTTP 直链过期校验等价后 `Relink` 续传与完成任务追加选集 `Revive`。
- **多协议在线资源搜索与手动导入**：在 TypeScript 层构建标准协议资源检索管线，支持 RSS/Atom（含可一键开关的 Mikan / Nyaa / DMHY 等常用预设模板）、Torznab（Jackett / Prowlarr）、用户导入自定义声明式 JSON 源，以及手动粘贴 `magnet:` / HTTP(S) 直链与选取本地 `.torrent`；提取器只返回结构化元数据，下载全权交由主引擎执行；番剧详情页支持一键跳转预设关键词搜索。
- **第 5 个底部标签「探索」与自动入库**：在底部导航扩展第 5 个 Tab `探索`（`explore`），提供「资源搜索 / 下载队列」双分段页面及选文件、导入链接、搜索源管理弹窗；在受管下载根目录（`Documents/OrvexDownloads`）下按剧集/目录组织成品、字幕与弹幕等 `Side File` 并自动接入本地媒体库，同时保护清空媒体记录不误删磁盘已下载成品。

## Capabilities

### New Capabilities

- `resource-search-and-downloader`: 定义多协议在线资源聚合搜索、自定义源管理、手动磁力/种子/直链导入与选文件、原生 `libtorrent` 单一权威线程下载引擎（及远程 RPC 扩展接口）、磁盘占位与旁置续传状态机，以及「探索」下载双分段界面与完成自动入库行为。

### Modified Capabilities

- `settings-and-design-system`: 扩展原生底部标签壳层 `OrvexSystemTabs` 与 `APP_TABS` 支持第 5 个「探索」入口，同时维持 `App.tsx < 1200` 行与零 `.h` `@implementation` 工程护栏。
- `media-library`: 新增受管下载目录（`Documents/OrvexDownloads`）的自动接入与容器相对身份稳定性契约，并明确「清空媒体记录」操作不删除磁盘已下载视频文件。

## Impact

- **原生工程与三方构建**：`scripts/build-libtorrent-ios.sh`、`local_pods/LibTorrent/`、`ios/Podfile`、`ios/OrvexRN/Downloads/`、`ios/OrvexRN/Info.plist`、`ios/OrvexRN.xcodeproj/project.pbxproj`、`scripts/generate-open-source-licenses.cjs`、`src/about/openSourceLicenses.ts`。
- **前端与导航层**：`src/app/AppChrome.tsx`、`App.tsx`（保持协调壳层低于 1200 行）、`src/downloads/`、`src/screens/ExploreDownloadsScreen.tsx`、`src/screens/WorkDetailScreen.tsx`、`src/app/useMediaCatalog.ts`。
- **持久化存储键**：`@orvex/download-sources/v1`、`@orvex/downloads/v1`（及对应原生 Application Support 下的快速恢复状态与受管目录 `Documents/OrvexDownloads`）。

## Out of Scope

- **App Store 上架合规适配**：本变更面向个人开发签名真机分发场景，不做无 BT 审查妥协。
- **iOS 后台长期无感 P2P 做种/下载**：受 iOS 系统挂起机制限制，本机磁力下载以「前台活跃（含可选防休眠开关与切出看片期间持续）+ 切后台前保存 fast-resume 断点」为主，不包含越界后台保活；24 小时离线挂机需在二期基于预留 `OrvexDownloadEngine` RPC 协议接入远端 qBittorrent/aria2。
- **远端 RPC 下载器 UI 面板与管理页面**：本阶段先冻结原生 `OrvexDownloadEngine` 接口边界与引擎标识字段，暂不交付远端 NAS 登录/管理表单 UI。
- **边下边播实时转码**：本阶段支持在 `libtorrent` 中启用顺序下载（Sequential Download）及下载完成后自动入库播放，不提供未完成分片的实时转码供流。
