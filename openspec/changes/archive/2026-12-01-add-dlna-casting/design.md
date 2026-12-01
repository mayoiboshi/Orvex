# Design

## Context

Orvex 基于 React Native 0.88.1（Fabric）与 `VLCKit 4.x` 运行在 iOS/iPadOS 26+，视频来源包括系统文件选择器建立的原地 security-scoped bookmark 单文件与授权目录。根据已确认方案（见 `proposal.md`）：
- 当前开发者账号尚未申请 Apple `com.apple.developer.networking.multicast` 组播权限，因此本变更先实现**零新增第三方依赖的纯 DLNA 投屏**，在仅声明 `NSLocalNetworkUsageDescription` 的前提下解决设备发现、本地文件供流、电视控制与状态回流问题。
- 所有原生 `.h` 文件严禁内联 `@implementation`，RN 协调层需保持精简（`App.tsx < 1200` 行），视觉上延续 Orvex Glass V2 分层契约。

## Goals / Non-Goals

**Goals:**
- 在不依赖组播 entitlement 与不新增 CocoaPods 的条件下，提供可靠的 DLNA 局域网设备发现、连接与播控闭环。
- 完整支持原地安全书签大体积视频（MKV/HEVC/MP4 等）通过 `HTTP 206` Range 流式供流与外挂字幕 URI 透传。
- 确保投屏与本地 VLC 解码、120Hz 弹幕、系统画中画、迷你播放器及历史检查点状态完全一致。
- 在架构上通过发现策略抽象，保证未来获批组播权限时无需重构即可启用标准 SSDP 组播。

**Non-Goals:**
- 不实现 AirPlay 2 / Chromecast 投屏，不做服务端实时视频转码、屏幕镜像或电视端弹幕叠加。
- 不依赖 Apple 组播 entitlement（`com.apple.developer.networking.multicast`）作为上线前置条件。

## Decisions

### 1. 本地供流服务：`Network.framework` (`NWListener`) + 独立 Security-Scoped 租约
- **方案选择**：使用系统 `Network.framework`（`NWListener` / `NWConnection` + `NSFileHandle` 分块异步读盘）自研 `OrvexLocalMediaServer`，替代引入重型 CocoaPods HTTP 库。
- **依据**：零外部依赖与最小包体增幅；能够精细控制 TCP 读缓冲区与流控背压（单次读取 256KB，防止 4K 蓝光原盘导致 iOS 内存飙升），并原生集成按会话随机 128-bit Token 校验与本地网络接口过滤（优先活跃 `en0` IPv4，跳过 `lo0`/`utun`）。
- **租约解耦**：投屏期间本地 `VLCMediaPlayer` 会暂停甚至进入低占用态，因此由 `OrvexDLNACastManager` 单独持有一份针对当前媒体及外挂字幕的 `OrvexFolderScope` / security-scoped bookmark，仅在投屏停止、切集或网络失效时调用 `stopAccessingSecurityScopedResource`。

### 2. 免组播发现策略：单播发现三件套 + 可插拔发现策略接口
- **备选比较**：纯标准 SSDP 组播（`239.255.255.250:1900`）在未获批 Apple 组播权限时会直接失败；纯手动输入 IP 又会损害开箱体验。
- **最终决策**：定义 `OrvexDLNADiscoveryStrategy` 协议，默认组合 `OrvexDLNAUnicastDiscovery` 三层流水线：
  1. **最近已连设备快检（0~150ms）**：从 `NSUserDefaults`（`orvex.dlna.recentDevices.v1`）读取已成功连接的 `UDN + locationURL + friendlyName`，并行发起短超时 HTTP `GET description.xml` 验证存活。
  2. **并发单播 `/24` 子网 `M-SEARCH`（约 1~2.5s）**：计算本机局域网 IPv4 `/24` 网段（限制最多 254 个主机），分批以单播 UDP 发往 `<host>:1900`（请求 `ST: urn:schemas-upnp-org:device:MediaRenderer:1` 与 `urn:schemas-upnp-org:service:AVTransport:1` 兼容不同电视），仅解析来自该网段目标地址回包的 `LOCATION`。
  3. **手动输入 TV IP / 常见端口探测兜底**：针对丢弃单播 `M-SEARCH` 的电视固件，用户输入 IP 后并发探测常见 UPnP 描述端口及路径（如 `49152/49153/1900/8008/8200/38520` 等，兼容直接输入完整 `http://ip:port/...` 描述 URL），拉取 `deviceType` 包含 `MediaRenderer` 的设备并缓存进历史列表。
- **未来扩展**：保留 `OrvexDLNAMulticastDiscovery` 占位协议实现，后续工程签名加上 `com.apple.developer.networking.multicast` 后可直接注入策略合集合并去重。

### 3. UPnP `AVTransport` / `RenderingControl` SOAP 客户端与字幕兼容策略
- 通过 `NSXMLParser` 严格解析设备描述 XML，提取 `urn:schemas-upnp-org:service:AVTransport:1` 与 `urn:schemas-upnp-org:service:RenderingControl:1` 的 `<controlURL>`（支持相对路径按 `URLWithString:relativeToURL:` 拼接）。
- `SetAVTransportURI` 生成标准 `DIDL-Lite` 元数据并做好双重 XML 实体转义；若当前播放器已启用外挂/在线/AI 字幕且存在可用本地文件，则同步导出规范化 UTF-8 `.srt` 到 `/sub/<token>/subtitle.srt`：
  - 优先随 `SetAVTransportURI` 附带兼容广泛的 `DIDL-Lite` 字幕扩展头（`<sec:CaptionInfoEx sec:type="srt">` 与 `pv:subtitleFileUri`）及标准 `<res protocolInfo="http-get:*:text/srt:*">`；若电视忽略外挂头，则保持视频正常直投而不阻断播放。
- 定时每 1 秒调用 `GetPositionInfo` + `GetTransportInfo`（合并错峰以减轻低性能电视芯片负载），当连续观察到 `STOPPED` 且本地记录已播放接近尾声（`duration - position <= 5s` 或进入末段）时按 `endMode` 触发下一集推流。

### 4. 播放器原生 UI 与 RN 状态桥接方式（避免高频重渲染与 Codegen 震荡）
- **决策**：沿用 Orvex 弹幕模块已被验证的成熟模式：原生播放控制与 HUD/浮层由 `RCTOrvexVLCPlayer+Cast.mm` 原生管理，通过现有 `OrvexVLCPlayer` Codegen 的 `controlCommand` + `onPlaybackEvent`（新增事件语义如 `castStateChanged` / `castProgress` 或借用控制命令通道）联动；同时新增轻量化 `NativeModules.OrvexDLNACast` 供竖屏列表、迷你窗与设置摘要同步读取状态，避免改写 Fabric Codegen C++ `Props` 带来大量额外重编。
- **遥控态视图与冲突互斥**：
  - 投屏激活时，`_castRemoteOverlayView` 覆盖在 `_videoView` 上方并保持现有横/竖屏控栏中的返回、选集、倍速/高级菜单、音量与进度交互语义顺畅衔接；播放/暂停、进度条拖拽直接转由 `OrvexDLNACastManager` 路由到电视 SOAP 接口。
  - `_danmakuOverlayView`、`updateDanmakuVisibilityAndChrome` 以及 `refreshNativePictureInPictureButton` 统一检查 `_castActive` 标志：一旦 `_castActive == YES`，立即隐藏弹幕与热度曲线、暂停 `CADisplayLink` 并禁用 PiP 按钮。

## Risks / Trade-offs

- **严格依赖组播 SSDP 的电视固件自动列表搜不到** → 已通过「历史设备秒连缓存 + 手动输入 IP 多端口探测 + UI 内清晰指引」兜底，并预留可零重构开启的 `OrvexDLNAMulticastDiscovery`。
- **iOS 熄屏或切后台长周期投屏保活限制** → 电视端靠 `HTTP Range` 自主拉流；若 iPhone 锁屏太久 iOS 可能挂起本机 TCP 监听，将导致电视下一段缓冲或下一集切集失败。缓解方式：在活跃投屏时保持静音/音频后台会话协同 `MPNowPlayingInfoCenter` 锁屏播控（依赖已有 `UIBackgroundModes: audio`）延长后台可达时间，并在断连恢复回到前台时提示用户与同步最新记录进度。
- **不同品牌电视对字幕头与 SEEK 格式差异** → 部分老电视不识别外挂 `DIDL-Lite` 字幕，属协议端固有能力差异，须确保未识别字幕时视频本体仍可正常投屏播放；`Seek` 统一使用标准 `REL_TIME` (`HH:MM:SS`)。
- **安全边界（局域网暴露面）** → 随机 128-bit Session Token 仅放行当前活跃单媒体与单字幕文件；结束投屏或停用本地网络时立即停服并销毁 Token。

## Migration Plan

- 纯新增可选项能力，不修改既有 `@orvex/library/v1`、`@orvex/folders/v1` 或历史数据 Schema。
- `Info.plist` 新增 `NSLocalNetworkUsageDescription` 对已有用户升级安装透明无感（仅在首次触发投屏扫描时弹出系统局域网权限授权框）。
- 回滚策略：若上线前或测试期间需屏蔽，可直接隐藏投屏入口按钮或回退 `feature/dlna-casting` 分支合并。
