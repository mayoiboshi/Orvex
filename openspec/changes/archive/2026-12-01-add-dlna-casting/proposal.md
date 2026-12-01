# Proposal

## Why

Orvex 当前仅支持 iOS/iPadOS 本机播放、底部胶囊迷你窗与原生系统画中画，用户在客厅大屏观看本地 MKV/HEVC/MP4 番剧时缺乏直接投屏能力。本变更在不引入第三方网络库且无需申请 Apple `com.apple.developer.networking.multicast` 组播权限的前提下，通过免组播单播发现三件套与本地安全 HTTP Range 供流，为 Orvex 提供开箱可用的纯 DLNA 投屏体验。

## What Changes

- 新增原生 DLNA 投屏模块 `ios/OrvexRN/Cast/`（基于 Apple `Network.framework`、`CFNetwork`/BSD UDP socket 与 `NSXMLParser`，零新增 CocoaPods 依赖）：
  - **本地 HTTP Range 媒体与字幕服务**：内置 `NWListener` 服务器支持 `GET`/`HEAD`、`206 Partial Content` 分块流式读取及一次性随机 Session Token，并为原地单文件引用与授权目录在投屏期间独立持有 security-scoped bookmark 租约；同步挂载当前外挂/在线/AI 字幕的 UTF-8 `.srt` 端点。
  - **免组播权限的 DLNA 单播发现策略**：仅依赖 `Info.plist` `NSLocalNetworkUsageDescription`，默认组合 `/24` 局域网并发单播 UDP `M-SEARCH`、最近已连设备 `UDN + locationURL` 缓存秒连及手动输入电视 IP/UPnP 描述端口探测，同时在策略接口层预留可插拔标准 SSDP 组播扩展点。
  - **UPnP `AVTransport` / `RenderingControl` 控制客户端与会话状态机**：支持设备 XML 解析、`SetAVTransportURI`（含 `DIDL-Lite` 元数据及主流字幕扩展字段 `CaptionInfoEx` / `pv:subtitleFileUri`）、`Play`/`Pause`/`Seek`/`Stop`/`GetPositionInfo`/`GetTransportInfo`/`SetVolume`、1 秒状态轮询与播完自动推播下一集。
- **播放器控制与形态联动**：
  - 在 `RCTOrvexVLCPlayer`（`+Cast.mm`）接入全屏与竖屏投屏按钮、Liquid Glass 投屏设备选择器与投屏中原生遥控态覆层（播放/暂停、时间轴定位、音量调节、上/下一集、切换设备、结束投屏）。
  - 投屏激活时暂停本地 VLC 解码与音频、隐藏并暂停弹幕 `CADisplayLink`、禁用系统画中画，并持续向 `miniPlaybackStore` 与播放历史检查点回传远端进度；结束或断开投屏后自动将电视最新进度无缝同步回本地播放器续播。
- **Non-goals（明确不纳入本变更）**：不支持 AirPlay 2 接管、Chromecast、服务器端实时视频转码、屏幕镜像以及将弹幕或复杂 ASS 特效叠加渲染到电视画面。

## Capabilities

### New Capabilities
- `dlna-casting`: 纯 DLNA 投屏基础设施与交互能力，覆盖本地安全 HTTP Range 媒体/字幕供流、独立安全书签租约管理、免组播单播发现三件套（含可扩展策略接口）、UPnP SOAP 控制客户端及播放器设备选择与遥控态 UI。

### Modified Capabilities
- `video-playback`: 增加投屏期间暂停本地解码、进度同步驱动历史检查点与断连本地无缝续播要求，并明确投屏激活时系统画中画禁用及胶囊迷你窗呈现投屏状态。
- `danmaku-system`: 更新多形态显隐联动要求，明确 DLNA 投屏激活期间隐藏弹幕渲染层及热度曲线并暂停 `CADisplayLink` 渲染时钟。

## Impact

- **iOS 权限与原生工程**：`ios/OrvexRN/Info.plist`（新增 `NSLocalNetworkUsageDescription`）、`ios/OrvexRN.xcodeproj/project.pbxproj`、`ios/OrvexRN/Cast/*`（新建纯 `.h`/`.mm` 编译单元）。
- **原生播放器集成**：`ios/OrvexRN/Player/RCTOrvexVLCPlayer+Private.h`、`RCTOrvexVLCPlayer+Cast.mm`（新建）及 `RCTOrvexVLCPlayer.mm` / `ControlsAndPresentation.mm` / `Popovers.mm` 中的轻量化状态与按钮钩子。
- **React Native 层与测试**：`src/cast/*`（投屏桥接、类型与最近设备/状态读取）、`src/player/PlayerScreen.tsx`、`src/player/PlayerAdvancedSheet.tsx`、`src/player/MiniPlayerCard.tsx`，以及新增单元测试与 `__tests__/nativeCastContract.test.js`。
