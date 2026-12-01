# DLNA Casting Specification

## Purpose
定义 Orvex 纯 DLNA 投屏能力，包括本地安全 HTTP Range 媒体与字幕供流、独立安全书签租约持有、免组播权限的单播设备发现策略、UPnP 播控协议交互以及播放器内的投屏选择与遥控体验。

## Requirements

### Requirement: 本地安全 HTTP Range 媒体与字幕供流服务
系统 SHALL 在活跃投屏会话期间启动仅绑定当前 Wi-Fi 局域网 IPv4 接口的本地 HTTP 服务器，完整支持 `GET`、`HEAD` 与 `HTTP 206 Partial Content` 字节范围分块流式读取，并 MUST 为每次会话生成高熵随机路径 Token、拒绝路径穿越以及独立持有当前视频与字幕的 Apple security-scoped bookmark 租约，在停止投屏、切网或销毁时释放端口与作用域。

#### Scenario: 电视端通过 Range 请求拖动高码率本地视频进度
- **WHEN** 电视端在播放原地授权目录中的 MKV/MP4 视频时发送 `Range: bytes=<offset>-` 请求
- **THEN** 本地服务器以分段分块读盘方式返回 `206 Partial Content` 与 `Content-Range` 头，无需将整文件缓存在内存中

#### Scenario: 投屏期间独立维持书签作用域并在停止后释放
- **WHEN** 本地 VLC 解码因投屏而暂停或切换期间，用户主动结束投屏或退出播放会话
- **THEN** 投屏会话在结束前持续保有文件读权限以防断流，结束投屏后立即停用监听端口并释放安全书签作用域

#### Scenario: 外挂或在线字幕同步挂载为局域网可访问断点
- **WHEN** 当前视频已选定本地外挂、同目录或下载字幕时发起投屏
- **THEN** 本地服务器同时为该会话挂载对应 UTF-8 `.srt` 字幕资源端点供电视端或协议元数据引用

### Requirement: 免组播权限的 DLNA 单播设备发现与可扩展策略
系统 SHALL 仅声明 `NSLocalNetworkUsageDescription`（无需启用 `com.apple.developer.networking.multicast` entitlement），通过默认单播发现三件套定位局域网 DLNA 渲染器：向当前 `/24` 子网所有主机 `1900` 端口并发单播 `M-SEARCH`、优先单播探测持久化的最近已连设备（`UDN` 与 `locationURL`）、以及手动输入电视 IP 并探测常见 UPnP 描述端口，同时 MUST 在架构上保留标准 SSDP 组播发现策略扩展口。

#### Scenario: 通过单播子网探测与历史缓存发现同局域网电视
- **WHEN** 用户在已授权本地网络访问的前提下打开投屏设备列表
- **THEN** 系统优先直连验证最近已连设备存活状态，并并发单播扫描当前 `/24` 子网展示响应设备的友好名称与地址

#### Scenario: 对屏蔽单播 M-SEARCH 的电视采用手动 IP 连接
- **WHEN** 某电视固件丢弃非组播 `M-SEARCH` 包导致自动列表未显示该设备
- **THEN** 用户在面板输入电视局域网 IP 后，系统探测其常见 UPnP 端口与描述 XML 并将成功匹配的渲染器加入可选列表与历史缓存

#### Scenario: 本地网络权限未授权或离线时展示可操作指引
- **WHEN** 系统检测到本地网络权限被拒或当前无可用 Wi-Fi 局域网接口
- **THEN** 面板明确提示原因并提供前往系统设置或重扫入口，不发生空转或崩溃

### Requirement: UPnP AVTransport 与 RenderingControl 播放控制
系统 SHALL 解析目标 DLNA 设备的 UPnP 描述文档提取 `AVTransport` 与 `RenderingControl` 控制端点，严格进行 XML 转义后通过 SOAP 实现 `SetAVTransportURI`（携带 `DIDL-Lite` 元数据及可选外挂字幕扩展标签 `CaptionInfoEx` 与 `pv:subtitleFileUri`）、`Play`、`Pause`、`Seek`（`REL_TIME`）、`Stop`、`GetPositionInfo`、`GetTransportInfo` 与音量读写，并 MUST 在自然播完时按配置推进队列下一集。

#### Scenario: 推送媒体 URI 并实现 1 秒进度轮询与暂停控制
- **WHEN** 用户选中目标 DLNA 设备并启动投屏
- **THEN** 客户端依次下发转义后的媒体元数据 `SetAVTransportURI`、定位起始进度及 `Play` 指令，随后每秒轮询远端位置与传输状态

#### Scenario: 电视自然播完当前集数且队列存在下一集
- **WHEN** 轮询观测到设备状态变为 `STOPPED` 且远端进度已接近片尾且播完模式允许自动下一集
- **THEN** 系统自动为下一集生成新会话 Token 与媒体 URL，并向当前电视下发新 `SetAVTransportURI` 与 `Play`

### Requirement: 播放器投屏入口、设备选择浮层与遥控态交互
播放器横屏全屏控栏、竖屏控栏与竖屏更多面板 SHALL 提供投屏入口，点击弹出遵循 Orvex Glass V2 风格的设备选择面板（含缓存设备、局域网扫描列表、刷新与手动添加 IP）；投屏激活时播放器舞台 MUST 切换为原生遥控态覆层，展示当前设备名称与连接状态并提供暂停/继续、进度拖拽、音量调节、上/下一集、切换设备与结束投屏操作。

#### Scenario: 在投屏遥控态下切换设备或结束投屏
- **WHEN** 用户在电视播放过程中点击「切换设备」选择另一台渲染器或点击「结束投屏」
- **THEN** 切换设备时先停止旧设备会话再接入新设备，结束投屏时发送 `Stop`、关闭本地流服务并切回本地画面预览与控栏
