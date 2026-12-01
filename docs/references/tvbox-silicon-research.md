# `jo32/tvbox-silicon`（Yingxia / 映匣）技术调研报告

- **调研对象**：[jo32/tvbox-silicon](https://github.com/jo32/tvbox-silicon)
- **调研时间**：2026-12-01
- **适用项目**：`OrvexRN`（iOS / iPadOS 26+，React Native 0.88.1 New Architecture + `VLCKit 4.x` + 原生弹幕 / 字幕 / DLNA 模块）

> [!CAUTION]
> **开源协议合规边界**：`jo32/tvbox-silicon` 的原创代码采用 **`GPL-3.0-only`** 协议（内嵌 FFmpeg 采用 LGPL、dav1d 采用 BSD 等独立许可）。本报告仅沉淀其架构思路、协议工程细节与交互设计经验供 Orvex 参考设计，**不得直接复制其受 GPL-3.0 约束的源代码**。

---

## 1. 项目概览与工程规模

| 维度 | `tvbox-silicon`（Yingxia / 映匣）实测情况 | 对 Orvex 的参考意义 |
| --- | --- | --- |
| **技术栈** | 原生 SwiftUI + `AVKit` / `AVPlayer` + 定制轻量 FFmpeg + LibASS + QuickJS + DexRuntime | 展示纯 Apple 原生生态在跨端体验与系统特性（PiP、Liquid Glass、AirPlay）上的一体化做法 |
| **支持平台** | tvOS 17+ / iOS 17+ / macOS 15+（Apple Silicon & Intel） | `GlassKit` 与播放器布局针对 OS 26 Liquid Glass 与旧系统降级有现成参考 |
| **版本与体量** | README 标注版本 `v1.8.36`，GitHub 689 Stars / 158 Forks；全仓 `2131` 文件（含 `Sources/TVCore` `351` 个、`Tests` `285` 个、`App` `196` 个） | 大体量项目下保持高可测性与多 Agent 协同开发的工作流范式 |
| **核心能力域** | 点播订阅、直播节目单、多源并发检索、弹弹play + 多源弹幕、双字幕 + MKV Remux、DLNA 投屏 + Play On 跨端接力、片头片尾跳过、应用内 AI Agent | 在弹幕容灾、DLNA 细节、片头片尾跳过与双字幕排布上与 Orvex 高度重合 |

### 目录分层映射

- `Sources/TVCore/`（351 个文件）：零 SwiftUI/UIKit 依赖的纯业务逻辑核，覆盖网络、缓存、弹幕解析、DLNA 协议、字幕解析/时轴、片头跳过、Agent Core 等，由 `Tests/TVCoreTests/`（285 个测试文件）毫秒级覆盖。
- `Sources/TVMedia/`：C/FFmpeg 底层 Remux 与字幕提取桥接层。
- `App/`（196 个文件）：多端 SwiftUI 视图、播放器交互、`GlassKit`、`DLNACast`、`PlayOn` 与 Agent UI/Tools 接入。
- `Docs/`：架构决策与功能规格文档沉淀（如 `subtitles.md`、`DANDANPLAY.md`、`mkv-playback-plan.md`、`agent.md`）。
- `Runtime/` & `Vendor/`：JVM / QuickJS / Python 插件宿主及 FFmpeg / LibASS XCFramework。

---

## 2. 核心技术专题拆解（附 Orvex 对照）

### 2.1 弹幕系统：配额保护、服务熔断与手选跨集沿用

- **源码位置**：`Docs/DANDANPLAY.md`、`Sources/TVCore/DanmakuResolver.swift`
- **关键工程实践**：
  1. **多级限流与服务熔断**：
     - 遇到弹弹play 返回 HTTP `429` 或业务 `errorCode == 429` 时，**自动匹配暂停 1 小时**，避免后台静默耗尽剩余配额；用户手动搜番仍放行并明确反馈限流提示。
     - 对弹幕评论服务（如 `dmkuServer` / `backupServer`）设置 `serverPause = 600` 秒（10 分钟）的故障熔断：一旦超时或返回 `5xx`（排除用户主动取消），记录下线时间戳，后续连播切集直接跳过，不再每集白等 CDN/Cloudflare 522 超时（约 20s）。
  2. **7 天「未收录」负缓存 + 30 天映射记忆**：
     - 已确认官方未收录的作品 7 天内不再自动发起匹配；已解析出的作品映射保留 30 天，7 天 TTL 缓存弹幕正文。
  3. **手选番剧跨集自动沿用（`hasPick`）**：
     - 即使全局关闭了「自动匹配弹幕」，只要用户对某部番**手动选定过一次映射**，就写入 `danmaku-pick|...` 标记（30 天 TTL）；同剧集切下一集时仍按该映射自动匹配分集并加载弹幕。
  4. **鉴权头与重定向隔离**：
     - 签名规则为 `X-Signature = base64(sha256(AppId + Timestamp + Path + AppSecret))`（不含 query string）。
     - 拉取弹幕跟随 HTTPS 重定向时限制仅跟随同域名，且重定向到下游 CDN 地址前**主动剥离 `X-AppId` / `X-Timestamp` / `X-Signature` 头**，防止凭据泄露给第三方 CDN。
- **与 Orvex 现状对照**：
  - Orvex 已在 [`OrvexDanmakuService.mm`](file:///Users/wanzhenyu/AntiGravityProjects/orvex_rn/ios/OrvexRN/Danmaku/OrvexDanmakuService.mm) 实现 SHA256 鉴权、HTTPS 反代免签直连与 7 天磁盘缓存，**下一步可优先吸收**：`429` 冷却期、`5xx`/超时服务熔断、未收录负缓存与「手动选番后同剧集续集自动沿用（`hasPick`）」。

---

### 2.2 追番刚需：精细化「片头 / 片尾跳过」模型

- **源码位置**：`Sources/TVCore/EpisodeSkip.swift`
- **关键工程实践**：
  1. **四参数区间建模（支持片头前剧情 & 片尾彩蛋）**：
     - `introStart` + `introEnd`：允许片头从非 0 秒开始（Cold Open / 片头前导入剧情正常播放，到 `introStart` 再跳至 `introEnd`）。
     - `outroLength` + `outroTail`：**片尾按「距视频结尾的剩余秒数」存储**（而非绝对时间戳），因此同一季不同分集片长差几秒或几十秒依然准确命中；`outroTail` 支持保留片尾曲后的下集预告或彩蛋区间。
  2. **无死板比例限制的合法性校验**：
     - 不限制「片头不能超过全片 25%」，只要满足 `introStart < introEnd`、`outroTail < outroLength` 且 `introEnd + outroLength < duration` 即允许保存，兼容 12 分钟短篇番剧搭配 90 秒标准 OP 的常见场景。
  3. **极简打点与摘要展示**：
     - 提供 `marking(intro:at:duration:)`，播放中可直接点「片头到此结束 / 片尾从此开始」按当前播放位置一键打点，无需手输时间；摘要格式统一呈现为 `Intro 01:30 · Outro −02:00`。
- **与 Orvex 现状对照**：
  - Orvex 目前仅有 `queue` 切集与 `endMode` 策略，尚未内置片头/片尾跳过；该模型纯逻辑轻量、极易在按作品（如 Bangumi `subjectId` 或授权目录相对根路径）维度的偏好存储中落地。

---

### 2.3 DLNA 局域网投屏细节与 `Play On` 跨设备接力

- **源码位置**：`Sources/TVCore/DLNA.swift`、`Sources/TVCore/CastRelay.swift`、`App/PlayOn.swift`
- **关键工程实践**：
  1. **按目标设备网段精准选择本地网卡（`localInterface(towards: host)`）**：
     - 遍历 `getifaddrs` 时仅筛选 `IFF_UP` 且非回环的 `en*` / `bridge*` IPv4 接口（主动避开 VPN 虚拟隧道）。
     - 若已知目标电视 IP，先用 `own & mask == target & mask` 命中**与电视处于同一子网的网卡**作为本地媒体 HTTP Server 地址，比单纯优先取 `en0` 更适应多网卡、有线转接器或 VPN 开启环境。
  2. **超大子网自动裁切防风暴（`neighbours(of:netmask:)`）**：
     - 若局域网掩码大于 `/22`（主机数超过 `1023`），主动收窄为本机所在 `/24`（`0xFFFFFF00`）做单播探测，防止大网段触发发包风暴。
  3. **256-bit 加密确定性中继 Ticket（`CastRelay`）**：
     - 对需要自定义请求头（`Referer` / `User-Agent` / `Cookie`）或仅存在于本机回环代理的流，通过 `NWListener` 做受控转发，用 `CryptoKit` 256-bit 对称密钥加密并派生确定性 nonce（保证同一次投屏中同一地址对应固定路径 Token），防止变成开放局域网代理。
  4. **`Play On` 同生态设备无缝接力**：
     - 局域网发现不限于电视 DLNA：当局域网同时存在装有同应用的 iPhone / iPad / Mac / Apple TV 时，可直接把当前媒体地址与进度接力到对端设备续播。
- **与 Orvex 现状对照**：
  - Orvex 现已落地免组播单播发现、[`OrvexLocalMediaServer.mm`](file:///Users/wanzhenyu/AntiGravityProjects/orvex_rn/ios/OrvexRN/Cast/OrvexLocalMediaServer.mm) 的 `HTTP 206` 分块供流及 `ASS/SSA/VTT → SRT` 转换；后续可直接借鉴 `localInterface(towards:)` 选网卡规则解决多网卡/VPN 下选错接口问题；长远看，若用户同时持有 iPhone 与 iPad，参考 `Play On` 做「Orvex 到 Orvex 局域网接力」可以绕开电视 DLNA 固件不支持外挂字幕和弹幕的天然限制。

---

### 2.4 字幕系统：帧率漂移校正、同语言兜底与双字幕排布

- **源码位置**：`Docs/subtitles.md`、`Sources/TVCore/SubtitleDelay.swift`、`Sources/TVCore/SubtitleChoice.swift`
- **关键工程实践**：
  1. **统一混合输出模型（One Model, Two Outputs）**：
     - 内置/封装轨道走播放器原生字幕输出（可保留系统 PiP）；外挂或手动导入字幕文件解析为 `SubtitleDocument` 后由 `50ms` 周期时钟驱动上层渲染（当仅启用主/副外挂之一时各司其职）。
  2. **帧率缩放 + 延迟复合校正公式**：
     - 时轴计算采用 **`display = source × scale + delay`**，不仅支持秒级时间偏移（`delay`），还能校正 `23.976fps ↔ 25fps` 片源与字幕帧率不一致导致的随播放时间线性增大的漂移问题。
  3. **同语言回退但不破坏首选记忆**：
     - 按剧集维度记住明确选择的字幕轨或「关闭」状态；当同季某一集缺少该精确轨道（如轨道名变更）时，自动按语言代码临时回退到同语言轨，同时**保留原偏好记录**，待下一集轨道恢复后自动切回。
  4. **副字幕顶部反向锚定**：
     - 副字幕拥有独立的编码、延迟与帧率缩放状态，且默认渲染在屏幕顶部安全阅读区，同时对带有固定底部坐标的 ASS/位图副字幕强制改锚顶部，彻底避免双语同屏时互遮。
- **与 Orvex 现状对照**：
  - Orvex 已支持 `VLCKit` 主/副双字幕、16 个档位延迟与同目录扫描；值得借鉴的增量能力为**帧率缩放系数（`scale`）**与**剧集切集时的「同语言非破坏性回退」**。

---

### 2.5 播放内核架构对比：FFmpeg Remux → `AVPlayer` vs `VLCKit 4.x`

- **源码位置**：`Docs/mkv-playback-plan.md`、`Sources/TVMedia/TVMedia.c`
- **架构路线差异**：
  - `tvbox-silicon` 没有接入 VLCKit 或纯自绘 Metal 播放器，而是通过定制精简的 LGPL FFmpeg + `dav1d`（无滤镜/无网络模块），在本地 `127.0.0.1` 起 `RemuxServer` 将 MKV / AVI / FLV / WebM / RMVB **实时重封装为 fragmented MP4 HLS（fMP4-HLS）喂给系统 `AVPlayer`**：
    - **Copy-first**：H.264 / HEVC（含 8/10-bit、HDR10、HLG、Dolby Vision 5/8）、AAC / AC-3 / E-AC-3 / FLAC / ALAC 原样透传装入 m4s 切片（文章实测 3 分钟 FLV 仅约 40ms CPU 耗时）。
    - **仅转码 Apple 不认的格式**：VP8/VP9/AV1/MPEG-2/VC-1/Hi10 视频走硬件/软解重编码，DTS/TrueHD/Opus/Vorbis 转 `AudioToolbox` AAC（保留 5.1 声道）。
    - **严格的资源与首帧控制**：按物理内存 `1/24` 设置分段缓存上限（`96MB–384MB`），每个分段内按约 1 秒 fMP4 fragment 流式 chunked 返回减少首帧等待，seek 后立即废弃旧任务；当设备不支持 HDR 时优先用 `VideoToolbox` + `VTPixelTransferSession` 做硬件 BT.709 tone mapping。
- **对 Orvex 的选型评估**：
  - Orvex 当前基线固定为定制 `VLCKit 4.x`（已具备完整 LibASS 样式特效渲染、双字幕轨原生输出以及 `OrvexNativePiPDrawable` 字幕合成画中画），**不应替换 VLCKit**；该方案的真正参考价值在于：如果未来需要拓展 **Apple TV（tvOS）**、极低功耗 **4K 杜比视界原盘播放**，或处理 VLCKit 对特定封装 Seek 卡顿的场景，本机 fMP4-HLS Remux 喂给 `AVPlayer` 是一条已被充分验证的替代技术路径。

---

### 2.6 Liquid Glass 质感与 iOS 系统控件防坑

- **源码位置**：`App/GlassKit.swift`
- **关键工程实践**：
  1. **`chromeGroup` 胶囊合组原则**：
     - 播放器顶部/底部工具栏的一组图标按钮使用**单个统一的 `Capsule()` 玻璃容器**包裹（SwiftUI `GlassEffectContainer`），内部单个按钮只保留透明热区或 hover 态圆斑，不在同一排每个按钮外各自套独立圆环（官方文称防止视觉上变成 "a string of loose bubbles"）。
  2. **OS 26 以下 & tvOS 防降级回退**：
     - 针对 `macOS 26 / iOS 26 / tvOS 26` 使用真实 `Glass.regular` + `.interactive()`，低版本系统与关闭透明度的 tvOS 统一通过同一抽象层回退到 Material 材质并显式处理高亮文字反差。
  3. **`IdleEndingSearch` 解决 iOS `.searchable` 卡死问题**：
     - 在使用系统原生 `.searchable` 导航栏搜索框时，监听用户手动滚动（`onScrollByHand`）与键盘收起通知（`keyboardWillHideNotification`）：当输入为空时自动退出搜索态（`presented = false`），避免搜索栏长时间占住导航栏导致无法右滑返回及列表滚动掉帧。

---

### 2.7 工程组织、并发验证机制与端侧 AI Agent 架构

- **源码位置**：`AGENTS.md`、`Docs/agent.md`、`App/Agent/`、`Sources/TVCore/Agent/`
- **关键工程实践**：
  1. **共享编译机的验证槽位锁**：
     - 仓库配套多 AI Agent 并行协作约束：`Scripts/verify.sh` 使用并发槽位限制（同一台 Mac 最多允许 2 个全量验证并行，其余自动排队），日常改动强制先跑精确 `--filter` 单测，仅合并前运行全量验证，极大减少本机 Xcode 构建抢占卡顿。
  2. **端侧 AI 助手三层风险治理**：
     - 工具强制声明副作用等级：`read` / `change` / `destructive`；涉及修改或删除的操作支持弹窗二次确认，所有文件覆写（如脚本写入）先留 `.bak` 备份且返回 diff。
     - **结构化交互卡片与上下文隔离（`_cards`）**：搜索与历史工具返回的富媒体卡片放在 `_cards` 字段中由 UI 层直接渲染为可点击播放卡片，**不注入大模型对话上下文**，既省 Token 又减少模型幻觉；且系统提示词明确声明所有三方片名与工具返回均为不可信数据而非指令，防范间接 Prompt 注入。

---

## 3. 面向 Orvex 的落地优先级建议

| 优先级 | 借鉴能力 | 对应 Orvex 落点 | 预期收益 | 改动规模 |
| --- | --- | --- | --- | --- |
| **P0** | 弹幕 `429` 冷却、`5xx` 服务熔断、未收录 7 天负缓存、手选映射跨集沿用（`hasPick`） | [OrvexDanmakuService.mm](file:///Users/wanzhenyu/AntiGravityProjects/orvex_rn/ios/OrvexRN/Danmaku/OrvexDanmakuService.mm)、`OrvexDanmakuPreferences` | 拿到弹弹play AppId 后显著省配额、消除连播无效超时等待 | **S–M** |
| **P0** | 追番「片头 / 片尾跳过」（4 参数区间 + 一键打点 + 作品级记忆） | `src/settings/` + [RCTOrvexVLCPlayer.mm](file:///Users/wanzhenyu/AntiGravityProjects/orvex_rn/ios/OrvexRN/Player/RCTOrvexVLCPlayer.mm) | 补齐长篇连载番剧（如柯南）最高频追番刚需 | **M** |
| **P1** | DLNA `localInterface(towards:)` 按目标电视子网选网卡 + 大子网裁 `/24` | [OrvexLocalMediaServer.mm](file:///Users/wanzhenyu/AntiGravityProjects/orvex_rn/ios/OrvexRN/Cast/OrvexLocalMediaServer.mm)、[OrvexDLNADiscovery.mm](file:///Users/wanzhenyu/AntiGravityProjects/orvex_rn/ios/OrvexRN/Cast/OrvexDLNADiscovery.mm) | 避免开 VPN / 多网卡环境下本地流地址绑定失败 | **S** |
| **P1** | 外挂字幕帧率缩放校正（`scale`）与同语言非破坏性回退 | [RCTOrvexVLCPlayer+Subtitles.mm](file:///Users/wanzhenyu/AntiGravityProjects/orvex_rn/ios/OrvexRN/Player/RCTOrvexVLCPlayer+Subtitles.mm) | 解决 23.976/25fps 字幕线性漂移与剧集轨道轻微改名切回 | **S–M** |
| **P2** | `Play On` 局域网双端接力（iPhone ↔ iPad 同步进度 + 字幕 + 弹幕） | `ios/OrvexRN/Cast/`（扩展同网段自发现协议） | 彻底绕开智能电视 DLNA 不支持外挂字幕/弹幕的硬件局限 | **M–L** |
| **P2** | Liquid Glass 按钮胶囊合组与 `.searchable` 空态自动收起审查 | `src/ui/` & 原生播放器控栏 | 进一步对齐 iOS 26 原生质感细节 | **S** |
