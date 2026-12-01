# `XiaoYouChR/Ghost-Downloader-3` 技术调研报告

- **调研对象**：[XiaoYouChR/Ghost-Downloader-3](https://github.com/XiaoYouChR/Ghost-Downloader-3)
- **调研时间**：2026-12-01
- **适用项目**：`OrvexRN`（iOS / iPadOS 26+，React Native 0.88.1 New Architecture + 原生多线程/文件授权/DLNA/AI 任务调度）

> [!CAUTION]
> **开源协议合规边界**：`XiaoYouChR/Ghost-Downloader-3` 采用 **`GPL-3.0`**（GNU General Public License v3.0）协议。本报告仅提炼其任务模型、并发线程归属、磁盘状态机与插件化架构经验供 Orvex 参考，**严禁直接复制其受 GPL-3.0 约束的代码实现**。

---

## 1. 项目概览与工程地位

| 维度 | `Ghost-Downloader-3` 实测情况 | 对 Orvex 的参考意义 |
| --- | --- | --- |
| **项目定位** | 跨平台多协议智能下载器（HTTP / BT / Magnet / FTP / M3U8 / MPEG-DASH / eD2k / YouTube / Bilibili / GitHub / HuggingFace），提供浏览扩展嗅探、CLI `ghd` 与 `aria2` 兼容 RPC | 在**复杂多步骤异步任务状态机**、**并发线程所有权**、**磁盘冲突与断点安全**以及**轻量脚本宿主封装**上工程沉淀极深 |
| **技术栈与体量** | Python + PySide6 / Qt + `asyncio` + `wreq`（TLS 指纹）+ LGPL 精简自编 FFmpeg；GitHub **22,022 Stars / 1,524 Forks**；跨 Windows / macOS / Linux / Android；全仓 `555` 文件、`27+` 篇精炼 ADR 与严谨 `GLOSSARY.md` | 不盲目堆复杂度，通过少而硬的“唯一事实来源”原则消灭大量跨平台并发 Bug |

---

## 2. 核心技术专题拆解（附 Orvex 对照）

### 2.1 以“单一权威线程归属”根治跨线程竞态（`ADR-0012`）

- **文档位置**：`docs/adr/0012-thread-ownership.md`、`app/engine.py`
- **核心设计**：
  - 将整个引擎明确划分为三个权责边界，**只允许通过一个入口切线程**：
    - **`D`（Dispatcher 线程，桌面为 Qt 主线程）**：拥有**全部服务状态**与配置写入权限（`cfg.set`、`TaskService`、任务状态等只在 `D` 线程修改）。
    - **`L`（asyncio Event Loop 线程）**：拥有所有 socket、HTTP/BT 连接与异步协程，禁止直接触碰 UI/服务状态。
    - **`J`（外部胶水层，如 Android JVM 线程）**：**不拥有任何状态**，所有引擎调用必须经过统一的 `request` 入口切入 `D`，且 `D`/`L` 绝不同步反向阻塞等待彼此。
  - **为什么否定“散落加锁”和“每个方法各自切线程装饰器”**：
    - ADR 明确指出：每个方法自己切线程“漏掉一个就是一个竞态”；给服务加互斥锁“锁住的是症状”，同步发射事件信号时极易把锁带进 UI 视图和其他服务引发死锁。
    - 统一线程归属后，甚至连本地 Loopback Server 的 `stop(); start()` 在同一 tick 内串联调用都不再需要额外状态机。
- **与 Orvex 现状对照（强共鸣）**：
  - Orvex 此前正好踩过同款坑：`OrvexDLNAClient` 在 `NSURLSession` 后台线程直接触发回调，导致 `updateCastUIState` 在非主线程修改 `UIButton.tintColor` 被 UIKit `SIGTRAP` 强杀。
  - Orvex 的 [`OrvexModernProductionTrackCommands.mm`](file:///Users/wanzhenyu/AntiGravityProjects/orvex_rn/ios/OrvexRN/OrvexModernProductionTrackCommands.mm) 与 [`OrvexDLNAClient.mm`](file:///Users/wanzhenyu/AntiGravityProjects/orvex_rn/ios/OrvexRN/Cast/OrvexDLNAClient.mm) 应坚持这一原则：**所有外部网络、VLC 回调与工作线程在边界出口（统一 `OrvexRunOnMain` / serial queue）收口后，才允许触碰播放器会话与 UIKit 状态**。

---

### 2.2 「磁盘即唯一事实来源」的原子占位与零合并原地写入（`ADR-0014` & `ADR-0015`）

- **文档位置**：`docs/adr/0014-disk-is-the-truth-for-name-conflict.md`、`docs/adr/0015-part-path-beside-each-output.md`、`GLOSSARY.md`
- **关键工程实践**：
  1. **加入队列时立即用 `O_EXCL` 创建 `Placeholder`（`ADR-0014`）**：
     - 以磁盘上的实际存在作为**“命名冲突”的唯一事实来源**，抛弃“先查内存中旧任务路径 + 再查磁盘”的双事实来源方案（后者会导致文件被删但内存记录仍在而误加 `(1)`，且字符串比对在 Windows/macOS 大小写不敏感文件系统上必然失效）。
     - 在任务 `add` 时即用系统原子操作（`O_EXCL`）在目标目录创建 0 字节文件或空文件夹占住目标名，覆盖时优先调用 `moveToTrash` 移入回收站。
  2. **原地写入 + 同级 `{最终路径}.ghd` 旁置进度（`ADR-0015`）**：
     - 下载过程**直接向成品最终路径 `p` 原地写入**（避免传统的临时文件夹搬运或分块合并 I/O 爆发），而未完成的断点进度或中间分片（音视频分流/M3U8 切片）统一放在同级的 **`{p}.ghd`**（纯进度元数据为文件，含中间切片时为文件夹）。
     - 清理逻辑收敛成唯一一条极简基类规则：创建 `Placeholder` 时清残余 `.ghd`；任务完成后删成品旁的 `.ghd`；移除任务时统一删全部 `.ghd` 与空占位；**零字节成品由各 Step 自行判定是否保留（例如无字幕时跳过并释放对应旁白 Placeholder），基类不靠文件大小瞎猜**。
- **与 Orvex 现状对照**：
  - Orvex 目前在离线 AI 模型下载、在线/AI 字幕缓存（`OrvexExternalSubtitle` / `OrvexOnlineSubtitles` / `OrvexAISubtitle`）及未来若做媒体离线下载/转存时，可直接使用这一「`.partial` / `{p}.ghd` 旁置 + 原子重命名 / `Placeholder` 唯一事实来源」模型，消除半成品残留和大小写文件名冲突漏洞。

---

### 2.3 统一泛化语言词汇表（`GLOSSARY.md`）防“名词漂移”

- **文档位置**：`GLOSSARY.md`、`GLOSSARY-MAP.md`
- **关键工程实践**：
  - 仓库单独维护一份带 **`_Avoid_`（禁用混淆词）** 的领域词汇表，例如严格区分：
    - **Placeholder**（加入即原子创建的空占位，_Avoid_: lock file） vs **Part Path**（旁置 `.ghd`，_Avoid_: temp / cache）；
    - **Side File**（字幕、弹幕、封面等附属文件，_Avoid_: sidecar） vs **Selectable File**（任务内可选子文件）；
    - **Replace**（新任务接管旧任务路径、只移除旧记录不删盘） vs **Relink**（链接失效后换新地址、校验为同一文件并保留原 `.ghd` 进度续传） vs **Revive**（已完成任务因新勾选文件/新启用字幕等 Side File 回到下载态）；
    - **File Size**（浏览器上报的大小可能是 gzip 传输压缩后大小，**只作初值**，必须以真实下载请求服务器返回的未经压缩长度为准）。
- **与 Orvex 现状对照**：
  - Orvex 已用 OpenSpec 统一规格语言，但随着媒体库区分「复制导入 / 单文件引用 / 授权文件夹」、「主字幕 / 副字幕 / 同目录 / 在线 / AI 字幕」以及「DLNA 投屏 / 本地播放」，在文档中显式约定术语及禁用混淆词（`_Avoid_`），能显著减少后续新需求和多个 Agent 协作时的语义歧义。

---

### 2.4 Feature Packs 插件化架构与运行时极简瘦身（`ADR-0007`）

- **源码与文档位置**：`app/models/pack.py`、`features/*`（14 个独立 Pack）、`docs/adr/0007-yt-dlp-library-mode-with-wreq.md`
- **关键工程实践**：
  1. **统一 `FeaturePack` + `TaskParser` + `Step` 管线抽象**：
     - 全仓将 `http`、`bittorrent`、`ed2k`、`ftp`、`m3u8`、`bili_pack`、`yt_dlp_pack`、`ffmpeg_pack` 等全部收口为可独立启用/按优先级匹配的 `FeaturePack`（通过 `PackConfig.__init_subclass__` 自动挂载配置项到全局 `cfg`）。
     - UI 卡片（`DraftCard` / `TaskCard` / `DetailCard` / `RuntimeCard`）与核心 `TaskStep` 通过契约接口绑定，实现协议扩展不污染核心调度器（`Engine` 仅 67 行）。
  2. **第三方提取器瘦身与“幂等提取 Step”解决链接过期（`ADR-0007`）**：
     - 将原本需要 ~130MB 外部可执行文件 + Deno 的方案，压缩为仅按需下载 ~7MB 的 **`yt_dlp` wheel + QuickJS-NG**，且全部走延迟导入（`importlib.import_module`）隔离在主二进制之外；提取器**只负责解出直链 URL**，真实下载全权交回主引擎的 `HttpTaskStep` + `wreq`（全局限速、断点续传、浏览器 TLS 指纹统一管控）。
     - **固定 4 步任务结构 + 幂等 `ExtractStep`**：任务运行时绝不动态增删 Step；将第 1 步设为幂等步骤，恢复暂停超过 6 小时的任务时自动检测链接过期并重新解析填入第 2/3 步的新 URL，**直接衔接原有 `.ghd` 字节断点继续下载**（因为同格式流字节范围稳定），无需重头来过。
- **与 Orvex 现状对照**：
  - 对 Orvex 极具启发的两点：
    1. **「URL 失效时校验内容等价后自动 Relink 续传 / 幂等重解析」**：如果 Orvex 未来增加 NAS 直链/115/阿里云盘或剧集离线缓存，令牌/直链过期重抓不应丢失本地已下载字节；
    2. **轻量化脚本宿主思路**：如果后续允许扩展字幕源/弹幕源脚本解析，只需“纯提取出数据/地址 + 由 Orvex 主引擎统一下载与鉴权”，不要让脚本自己发大流量下载请求。

---

### 2.5 其他实用工程细节

- **`Side File` 伴生交付意识**：下载视频时把字幕、弹幕（如 `features/bili_pack/danmaku.py`）、封面作为主成品的同前缀 `Side File` 并行或按需 `Revive` 拉取，天然适合本地媒体库无缝识别。
- **浏览传输压缩陷阱（`File Size` 校验）**：警惕 CDN 返回经 `gzip`/`br` 压缩后的 `Content-Length` 与实际落地字节不一致，做断点续传校验时以未压缩真实字节范围为准。
- **自编译极简 LGPL FFmpeg（`ADR-0002`）**：裁剪掉不需要的滤镜/编码器大幅降低打包体积（与 `tvbox-silicon` 思路一致）。

---

## 3. 面向 Orvex 的可落地借鉴矩阵

| 优先级 | 借鉴能力 | 对应 Orvex 落点 | 预期收益 | 改动规模 |
| --- | --- | --- | --- | --- |
| **P0** | 严格“单一权威线程归属 + 唯一入口派发”契约审查 | `ios/OrvexRN/Cast/`、`Player/`、`AISubtitles/` 所有异步回调边界 | 杜绝后台回调误触 UIKit 或跨线程竞争播放器状态导致 `SIGTRAP` 闪退 | **S** |
| **P1** | `O_EXCL` 磁盘唯一事实 + 旁置 `.partial`/`.ghd` 原地原子发布模型 | `OrvexAISubtitle` 模型/字幕下载、`OrvexOnlineSubtitleDownload` | 消除重名冲突竞态、大小写文件名漏洞及中断后残缺文件污染 | **S–M** |
| **P1** | 在核心文档补充明确边界词汇表与 `_Avoid_` 禁用混淆词列表 | `docs/DATA_MODEL.md` / `openspec/config.yaml` | 统一“授权引用 / 复制文件 / 旁白资源 / 字幕槽位”等术语，减少多轮研发歧义 | **S** |
| **P2** | 链接过期“幂等重提取 + 保持原断点续传（Relink）”与 `Side File` 联动 | 未来远端直链缓存 / 离线下载能力 | 解决有时效鉴权的网络片源暂停几小时后断点无法恢复的痛点 | **M** |
