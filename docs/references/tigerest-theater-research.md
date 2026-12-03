# `Tigerest/Tigerest-Theater`（大河影院）技术调研报告

- **调研对象**：[Tigerest/Tigerest-Theater](https://github.com/Tigerest/Tigerest-Theater)
- **调研时间**：2026-12-01
- **适用项目**：`OrvexRN`（iOS / iPadOS 26+，React Native 0.88.1 New Architecture + `VLCKit 4.x` + 原生弹幕 / 字幕 / DLNA / 端侧 AI 模块）

> [!CAUTION]
> **开源协议合规边界**：`Tigerest/Tigerest-Theater` 采用 **`GPL-2.0`**（GNU General Public License v2.0）协议。本报告仅分析并沉淀其架构设计、算法工程经验与性能排查方法论供 Orvex 参考，**严禁直接复制其受 GPL-2.0 约束的源码**。

---

## 1. 项目概览与架构定位

| 维度 | `Tigerest-Theater` 实测情况 | 对 Orvex 的参考意义 |
| --- | --- | --- |
| **项目定位** | 跨平台 Emby / Jellyfin 播放器，深度整合 `mpv`（`gpu-next`）、UOSC、87 套 GLSL 着色器、弹幕、补帧与评论区 | 在“高画质播放 + 原生 Apple 体验 + 弹幕 + 性能诊断”方向高度可对标 |
| **支持平台与体量** | Windows / macOS / iPhone & iPad / Android / Apple TV（v3.1.1 / Android 3.1.0）；GitHub 311 Stars，全仓 `1614` 文件（`apple/` `233`、`src/` `232`、`tests/` `232`、`resources/` `218`、`docs/` `184`） | `apple/Core` 纯 Swift 核心包与 `apple/App` 视图层的解耦方式非常值得参考 |
| **原生 Apple 架构** | `apple/App/`（SwiftUI + `MPVEngine`）与 `apple/Core/`（零 UI 依赖 Swift Package `AppleCore`，配独立 `AppleCoreTests`）并行于桌面 C++/Qt（`src/`） | 通过纯核心 Swift/TS 模块收敛业务规则，桌面与移动端共用一致逻辑 |

---

## 2. 核心技术专题拆解（附 Orvex 对照）

### 2.1 Apple 端实时补帧、异步滤镜队列与 Metal 色彩管线优化

- **源码与文档位置**：
  - `apple/Core/Sources/AppleCore/NativeInterpolationPolicy.swift`
  - `apple/Core/Sources/AppleCore/RifePerformanceGuard.swift`
  - `docs/apple/2026-10-16-ipad-sustained-rife.md`
- **关键工程实践**：
  1. **系统原生 VideoToolbox 补帧降级策略（`NativeInterpolationPolicy`）**：
     - 封装 `tigerest-vtfi` mpv 滤镜参数拼接（`mode=quality|efficient`、`target=<displayFps|60>|factor=2`），在不支持 `quality` 后端的 tvOS 等设备自动降级 `efficient`。
     - 当启用原生补帧且原硬解策略为 `videotoolbox-copy` 时，自动切为零拷贝 `videotoolbox` 直通滤镜（`hardwareDecoding(_:interpolating:)`）。
     - 针对分辨率（最高 1080p）、源帧率（最高 30fps）、HDR、隔行扫描、性能跟不上降级等状态输出清晰、每集一次性的中文提示文案与一行式诊断摘要。
  2. **双窗口连续卡顿守卫（`RifePerformanceGuard`）**：
     - 至少累计 30 次推理预测后开始检测，每 3 秒窗口计算实际交付帧对吞吐：`deliveredPairs = (pairs - firstPairs) - (drops - firstDrops) / 2`。
     - 只有**连续两个 3 秒窗口**出现 `throughput < fps * 0.9` 且（P95 推理耗时超单帧预算或产生丢帧）才判定持续性能不足并触发降级；**一旦发生暂停、缓冲或 Seek，立即清零连续计数**，避免误杀。
  3. **iPad 持续补帧掉帧的真因定位与异步 Metal 改造**：
     - 项目团队在 M5 iPad Pro 实测长片发现“播放 8 分钟后持续掉帧”，最初怀疑过热降频，但通过只读诊断拆解发现：
       - **线程阻塞**：同步滤镜直接卡在 mpv 控制/播放线程上，导致送帧和属性读取抖动；改造为 `vf_tigerest_rife_async.c` 私有有界队列（输入最多 `2 帧 / 64 MiB`、输出最多 `4 帧 / 128 MiB`），Seek 时清空双端队列防止旧帧串入。
       - **隐藏瓶颈不在 GPU 推理而在 CPU 色彩转换**：实测硬件帧下载仅 ~0.1ms，但 NV12→GBRPF32 走 `swscale` 占用 **~13ms CPU**（与整帧 `41.7ms` 预算相比毫无余量）；**提高线程 QoS（21→25）完全无效**。
       - **Metal 替代 `swscale` + 严格归一化对齐**：将 8-bit BT.709 NV12→GBRPF32 双线性色度采样与矩阵转换迁移到 Metal，保留 FFmpeg `libswscale/output.c` 同款 `256/257` 增益归一化（17 组合成像素对照最大误差降至 `0.00005990` < `1/4096`），转换中位耗时从 ~13ms 降至 **1.59–2.41ms**，11 分钟真机连续实测保持零渲染/解码丢帧；非目标格式/失败场景同帧自动回退 `swscale` 且不逐帧重试 GPU 初始化。
- **与 Orvex 现状对照**：
  - Orvex 的端侧 AI 字幕同样面临 Metal + CPU 协同时的资源预算与温控约束（`WhisperCpp` / `LlamaCpp`）。`RifePerformanceGuard` 的「双窗口连续退化判定 + Seek/暂停清零」与 `ipad-sustained-rife.md` 的「分段拆解 wall/CPU/转换耗时、用真机真实片源复验而非只信合成短测」排查方法非常值得直接采用。

---

### 2.2 弹幕静态轨道分配与防遮挡策略

- **源码位置**：`apple/Core/Sources/AppleCore/Danmaku/DanmakuLayout.swift`
- **关键工程实践**：
  1. **按片源/样式/视口一次性计算静态轨道**：
     - 注释明确指出：如果每帧只按当前时间窗重算轨道，前面旧弹幕消失后会导致画面中正在飞的弹幕突然“跳行”。`DanmakuLayout` 一次性对全量排序后弹幕完成碰撞判定与 `lane` 分配。
  2. **底部弹幕默认改走滚动轨道以保护字幕**：
     - `DanmakuLayout.scrolls(_:)` 将模式 `1...4`（包含模式 4 的底部固定弹幕）统一映射到滚动轨道，仅顶部固定弹幕走上方固定通道，避免传统“底部弹幕压死底栏字幕”的观感问题（更适合番剧外挂/双语字幕场景）。
  3. **追及碰撞双判据 + 二分检索渲染**：
     - 滚动追及同时判定头尾间距（`elapsed * old.speed >= old.width + 20`）和终点不追尾（`speed <= old.speed || width - (old.end - comment.time) * speed >= 20`）。
     - 渲染每帧通过二分查找定位时间窗起点，并设同屏硬上限 `180` 条，保证极端密集弾幕下 `O(log N)` 查询复杂度。
- **与 Orvex 现状对照**：
  - Orvex 的 [`OrvexDanmakuOverlayView.mm`](file:///Users/wanzhenyu/AntiGravityProjects/orvex_rn/ios/OrvexRN/Danmaku/OrvexDanmakuOverlayView.mm) 已实现 120Hz `CADisplayLink`、`CALayer` 复用池、位图预热队列、紧凑缩放、密度热度曲线与屏蔽正则；可以对照补齐**静态预分轨防跳行**与「可选将底部弹幕转滚动避让字幕区」策略。

---

### 2.3 受控开放的 `mpv.conf` 规则校验与「专业模式」诊断体系

- **源码位置**：`apple/Core/Sources/AppleCore/MPVConfigurationPolicy.swift`、`README.md`
- **关键工程实践**：
  1. **白名单逐行校验 + 着色器路径越权防护**：
     - 限制配置文件总大小 `<= 64KB`，仅放行明确白名单参数（`scale`/`cscale`/`dscale`/`tscale`/`deband*`/`tone-mapping`/`glsl-shaders`/`sub-*` 等）。
     - 针对 `glsl-shaders` 规范化路径后强制检查前缀必须落在 `shaderRoot` 内，禁止 `:` 与 `..` 路径穿越；其他键值只允许 `^[A-Za-z0-9_.+-]+$`。
  2. **AI 协同调参导出（Copy for AI）**：
     - 在配置编辑器中内置「复制给 AI」，将客户端内置选项约束说明 + 当前完整配置一次性复制给大模型修改，并在写坏时支持一键还原默认档位。
  3. **专业模式实时渲染管线监控**：
     - 按 `F2` 进入左右分栏调试视图，左侧播放、右侧即时调参并支持按住按钮与原画对比；底部直出“解码 → 着色器链 → 缩放 → GPU 帧耗时 → 屏幕实测刷新率 → CPU/GPU 负载与丢帧计数”。
- **与 Orvex 现状对照**：
  - Orvex 的播放器面板偏向简洁 Apple Liquid Glass 控栏，无需暴露复杂 `mpv.conf` 文本编辑给普通用户；但「安全白名单策略」以及在诊断面板暴露 **解码器状态、丢帧/缓冲与音画同步误差读数**，对排查真机硬解/字幕兼容性问题很有价值。

---

### 2.4 Emby / Jellyfin 跨别名作品去重与防误合并

- **源码与文档位置**：`docs/apple/2026-10-16-ipad-sustained-rife.md`（“首页修复验证”节）、`apple/Core/Sources/AppleCore/Emby/`
- **关键工程实践**：
  - 实测生产服务器返回两张重复作品卡片（不同内部 `Series ID`），定位根因为同一作品存在多个别名 ID，但 `PresentationUniqueKey` 一致。
  - 修复原则：**按类型 + `PresentationUniqueKey` 合并；无标识时才回退内部 ID，绝不按相似标题合并**；批量详情请求显式关闭服务器默认合并以便拿齐所有别名标识，并在合并去重后再判断首页列表条数是否收满。
- **与 Orvex 现状对照**：
  - 与 Orvex 本地媒体库坚守的“文件身份必须基于 `NSURLDocumentIdentifierKey + NSURLVolumeUUIDStringKey`、严禁按片名/标题合并条目”原则完全一致；若未来接入 Emby / Jellyfin / WebDAV 远程源，必须延续「以唯一稳定标识合并、关闭标题猜测合并」的约束。

---

### 2.5 诊断与正式构建严格隔离的工程纪律

- **关键实践**：
  - 所有探针级高频性能采样只收集脱敏数字与枚举（绝不落盘弹幕正文、媒体 URL 或设备隐私），且通过独立编译开关隔离，正式签名 Release 构建严格排除诊断入口。
  - 明确区分**合成夹具短测**与**真实片源长时播放复测**，不把合成短测当成已彻底解决真机掉帧的证据。

---

## 3. 面向 Orvex 的可落地借鉴矩阵

| 优先级 | 借鉴能力 | 对应 Orvex 落点 | 预期收益 | 改动规模 |
| --- | --- | --- | --- | --- |
| **P0** | 弹幕可选「底部弹幕转滚动避让字幕」与静态分轨防跳行复核 | [OrvexDanmakuOverlayView.mm](file:///Users/wanzhenyu/AntiGravityProjects/orvex_rn/ios/OrvexRN/Danmaku/OrvexDanmakuOverlayView.mm) | 双语/外挂字幕与弹幕同屏时减少底部遮挡与跳行 | **S** |
| **P1** | 双窗口退化守卫 + 性能监控字段（区分热节流、解码丢帧与推理/转换耗时） | 端侧 AI 字幕任务调度与诊断日志 | 避免 AI 推理或后续管线在高热/低余量下误触发或长期卡顿 | **S–M** |
| **P1** | 严格遵循“脱敏采样 + 正式包剥离探针 + 长时真实片源复验”性能验证准则 | `docs/verification/` 与原生调试构建脚本 | 提升性能排查可信度，避免合成夹具掩盖真机瓶颈 | **S** |
| **P2** | 如未来接入 Emby/Jellyfin 远端媒体库：按 `PresentationUniqueKey` 去重与详情页别名收敛 | 未来远端媒体源适配层 | 复用严谨的防误合并规则，保持首页与续播记录清洁 | **M** |

---

## 4. 后续演进路线图（已排期保留项）

> 2026-12-02 已优先落地 **播放信息 HUD（含双 3 秒窗口退化守卫）**、**`VLCAdjustFilter` 画面色彩预设/精细滑块/按住对比原画**、**弹幕静态预分轨防跳行**、**底部弹幕转滚动避让字幕** 以及 **弹幕网络超时单次重试与切集取消**。以下两项重资产能力明确保留为后续独立阶段目标：

### 4.1 远端 Emby / Jellyfin 媒体库接入（保留方向 1）
- **定位**：将 Orvex 从“本地媒体库 + 下载器 + 投屏”扩展为完整 NAS 个人影院客户端。
- **核心设计约束**：
  - 严格延续按「类型 + `PresentationUniqueKey`」合并去重，无唯一标识时回退内部 ID，绝不按相似片名合并条目。
  - 直连串流音视频同时无缝复用 Orvex 既有的 **主副双字幕、端侧 Whisper/Llama AI 字幕、120Hz 原生弹幕与 DLNA 投屏**。
  - 服务器地址、凭据与会话历史继续遵循与现有模块一致的隔离存储与严格 HTTPS/输入校验规范。

### 4.2 双核播放引擎探索：可选 `libmpv` + Anime4K 着色器链 + VideoToolbox 原生补帧（保留方向 3）
- **定位**：在不破坏现有 `VLCKit 4.x` 主力稳定性与 Apple 原生 Liquid Glass 播放体验的前提下，探索画质与流畅度上限。
- **关键工程约束**：
  - 默认引擎继续保持 `VLCKit 4.x`，仅以实验性/可选后端形式评估 `libmpv`（`gpu-next`）及其内置 `.glsl` 着色器预设（Anime4K 等）与 iOS/iPadOS `VideoToolbox` 零拷贝原生补帧。
  - 必须继续采用本轮验证的 **双窗口性能退化守卫**、**有界异步队列** 与 **正式 Release 包隔离非脱敏诊断日志**，并用真实长片实机复验帧率与热节流表现。
