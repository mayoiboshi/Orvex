# `JavdexLabs/Javdex` 技术调研报告

- **调研对象**：[JavdexLabs/Javdex](https://github.com/JavdexLabs/Javdex)
- **调研时间**：2026-12-01
- **适用项目**：`OrvexRN`（iOS / iPadOS 26+，React Native 0.88.1 New Architecture + `VLCKit 4.x` + 端侧 `WhisperCpp` / `LlamaCpp` AI 字幕 + 本地文件库 + 局域网投屏）

> [!CAUTION]
> **开源协议合规边界**：`JavdexLabs/Javdex` 采用 **`GPL-3.0-or-later`** 协议（仓库另有局部工具/运行时保留 MIT 声明）。本报告仅梳理其架构边界、安全契约与工程方法论供 Orvex 借鉴，**不得直接复制其受 GPL-3.0 约束的代码实现**。

---

## 1. 项目概览与架构定位

| 维度 | `Javdex` 实测情况 | 对 Orvex 的参考意义 |
| --- | --- | --- |
| **项目定位** | 面向私有视频库的本地优先管理工具：扫描建库、插件化元数据刮削、NFO 双向兼容、内置 `libmpv` 播放、本地 AI 日中字幕、Docker NAS 常驻与局域网 Web 访问 | 在**端侧 AI 字幕（Kotoba + HY-MT / Qwen）**、**本地媒体库权限与原子状态安全**及**大模型/Agent 文档治理**上与 Orvex 高度同构 |
| **技术栈与体量** | TypeScript Monorepo（Electron + React/Vite + Node + C/N-API `libmpv` + Docker）；GitHub 61 Stars，全仓 `3943` 文件（`apps/desktop` `1549`、`apps/server` `59`、`apps/web` `61`、`packages/*` `513`、`docs/` `1162` 含 33 篇 ADR 与近千份性能/评审记录） | 极重“合同与失败边界设计”的 TypeScript 大型媒体库工程典范 |

### Monorepo 关键分层

- `packages/contracts/`（132 文件）：前后端、桌面/服务端/Web 共享 DTO 与 API 合同。
- `packages/library/`（342 文件）：SQLite 数据库 Schema、迁移与通用媒体库模型。
- `packages/http/`（25 文件）：与 Electron 完全解耦的共享局域网 HTTP Range 服务、认证与设备配对逻辑（桌面端和独立 Docker Server 共用）。
- `apps/desktop/` / `apps/server/` / `apps/web/`：桌面主端、独立 NAS 服务端与只读响应式 Web 客户端（一套前端适配手机/平板/桌面/电视浏览器）。

---

## 2. 核心技术专题拆解（附 Orvex 对照）

### 2.1 本地 AI 日中字幕的工程契约（与 Orvex 同模型家族对齐）

- **文档位置**：`docs/AI_SUBTITLES_IMPLEMENTATION.md`
- **惊人巧合与关键工程实践**：
  1. **同源模型选型与强哈希校验**：
     - Javdex 同样选用 **Kotoba（ASR）** + **HY-MT2 7B / Qwen3（翻译）** 做纯本地日语→中文字幕推理，且所有权重的文件名、发布者、revision、字节大小与 **SHA-256** 集中登记在 `modelCatalog.ts`。
     - **严禁静默降级/跨家族替代**：缺少指定权重或用途不匹配时**直接明确失败**，绝不暗中切换到其他模型家族或在线 API。
  2. **独立校验短测 + 受控单次 CPU 回退**：
     - 配置验证按「识别模型 + 精度」串行跑一次短音频自检（不读用户影片或麦克风），正式生产任务优先抢占推理锁，旧验证结果通过代次（generation）隔离。
     - 当 GPU（CUDA / Vulkan / Metal）驱动或加速组件初始化失败时，**最多自动回退一次独立 CPU 工具并保持同一模型权重与精度**；用户主动取消、模型文件损坏或用途错误**绝不触发回退**。
  3. **独立任务目录与断电/改文件防护**：
     - 使用 `<userData>/subtitle-tasks` 独立单队列 + 分段检查点（不侵入主媒体库数据库表）。
     - 任务绑定**稳定资源身份、文件修订号、音轨 ID、识别与翻译模型**；每次启动或读取音频时重新核对文件修订。
     - **发布前二次修订校验**：临时文件写完后再次检查目标视频/输出修订，确认未变化后才以**原子重命名**发布，否则保留生成结果进入“等待确认”，避免静默覆盖。
- **与 Orvex 现状对照**：
  - Orvex 已具备 `WhisperCpp`（`small` / `kotoba-v2` / `large-v3-turbo`）+ `LlamaCpp`（`hy-mt-1.8b` / `qwen2.5-3b` / Apple System）本地字幕管线（`ios/OrvexRN/AISubtitles/`、`src/subtitles/aiSubtitles.ts`）。Javdex 的 **SHA-256 资产清单闭环**、**写前修订二次校验 + 原子重命名**、以及 **禁止 GPU 失败时暗自更换模型家族（仅限同权重切回 CPU）**，非常适合补齐到 Orvex 的端侧模型管理与字幕生成任务状态机中。

---

### 2.2 进程隔离的原生播放互操作与“固定色块自检”

- **文档位置**：`docs/BUILTIN_PLAYBACK.md`、`docs/reviews/windows-angle-finish-consolidation-2026-10-25.md`
- **关键工程实践**：
  1. **跨进程零拷贝纹理传递**：
     - Windows（NT 共享句柄）、macOS（Mach right + 三槽 `IOSurface`）、Linux（Helper + FD）将 `libmpv` 解码与 GL 渲染全部隔离在独立 utility process，主进程/UI 进程只传递抽象资源 ID，原生调用阻塞或驱动崩溃不会拖死主界面。
     - 严格三槽租约生命周期：只有在确认渲染完成（`glFinish`）且消费端完全关闭/释放 `VideoFrame` 后才按代次归还槽位；跨代跳转保留旧流最后一帧待新帧到达再替换，防止连续 Seek 闪黑。
  2. **“已知 640×360 色块自检”替代启发式黑屏检测**：
     - 许多播放器尝试检测“画面是否全黑”来判断渲染管线是否异常，但**真实影视片头或转场本来就有合法全黑帧**，极易误判回退。
     - Javdex 在接入真实片源前，临时挂载一个极短的 **固定 640×360 三原色/灰阶色块流** 验证真实显示通道与采样结果，确认 GPU 通路色彩正确后再切换真实影片——完全不受正片内容干扰。
  3. **统一 8-bit SDR BT.709 / sRGB / 203nit 色彩契约**：
     - 明确约定 CPU 解码在字幕合成前做 HDR→SDR 色调映射（防止字幕本身色彩被 tone mapping 扭曲），且自动化验收允许 GPU/CPU 最多 4 个字节值误差，并用三原色主通道断言防范红蓝通道反转（RB Swap）。
- **与 Orvex 现状对照**：
  - Orvex 运行在 iOS/iPadOS 单进程沙盒下，`VLCKit 4.x` 渲染由原生图层承载，不需要跨进程共享纹理；但**「不猜正片是否黑屏、用确定性固定基准验证通道」**以及**「HDR 映射不污染字幕色彩」**两条原则，对未来调试 HDR / ASS 字幕渲染色彩一致性很有启发。

---

### 2.3 声明式刮削插件与“不确定即待确认”原则

- **文档位置**：`docs/SCRAPER_PLUGIN_FORMAT.md`
- **关键工程实践**：
  1. **单文件 JSON 插件包（`.avscraper.json`）+ `supportedFields` 强白名单**：
     - 插件在受限 Worker 沙箱执行，禁止 `require` / `import` / 文件系统访问，仅暴露声明式宿主 `ctx`（`fetchPage`、`fetchBuffer`、`cheerio`、`helpers`、`browser`）。
     - **即使插件代码返回多余字段，宿主也会按 `supportedFields` 声明严格丢弃未声明字段**，限制越权污染资料库。
  2. **Cloudflare 人工验证与超时计费解耦**：
     - 在 `ctx.fetchPage(url, { timeoutMs })` 中，**一旦触发 Cloudflare 人机校验暂停常规超时计时**，切换至独立的 3 分钟人工验证上限，避免网络加载计时误杀需要用户点选验证的抓取任务。
  3. **不确定结果进入“待确认”，绝不静默覆盖**：
     - 与 Orvex 目录字幕智能匹配同源理念：刮削/匹配遇到多候选或低置信度时进入待确认队列，不静默写死。
  4. **受信任内置绑定隔离（`serviceBinding`）**：
     - 需要直连受保护后端或私密能力的内置插件通过独立 `serviceBinding` 鉴权注入，用户插件包出现该字段直接拒绝安装且不允许被外部导出/读取源码。
- **与 Orvex 现状对照**：
  - Orvex 在 [Bangumi / TMDB 元数据刮削](file:///Users/wanzhenyu/AntiGravityProjects/orvex_rn/src/metadata/) 中已经践行“不确定不自动合并”；若后续扩展更多在线元数据/字幕数据源，采用 `.json` 沙箱契约 + `supportedFields` 字段白名单能够大幅降低维护成本。

---

### 2.4 局域网只读 Web 服务与“电视六位配对码”安全模型

- **文档位置**：`docs/LAN_WEB.md`、`packages/http/src/`
- **关键工程实践**：
  1. **电视免遥控输入密码的 6 位配对码机制**：
     - 同一套只读 Web 前端同时适配手机/平板/电脑/电视浏览器。
     - 针对智能电视输入长密码极其痛苦的痛点：电视打开页面生成 **6 位配对码**，用户在手机/桌面端「核对设备名称 + 来源地址 + 只读范围」后批准，电视无需输密码即完成配对；二维码只携带局域网访问地址，**绝不把登录凭证写进二维码**。
  2. **严格的局域网安全边界**：
     - 仅监听本地 IPv4，校验 `Host`、同源 `Origin` 与 `Fetch Metadata` 头防御 CSRF，不信任 `X-Forwarded-*` 头。
     - 流式 HTTP Range 传输出文件前，先按资源 ID 校验归属当前有效启用根目录，再在打开后的文件描述符上**二次复核文件身份**，杜绝任意路径穿越；只读模式彻底隔离管理/删除/修改接口。
- **与 Orvex 现状对照**：
  - 与 Orvex 本地 HTTP Media Server（高熵随机 Token + 路径穿越拦截 + `OrvexCanonicalFileIdentity` 书签复核）安全思路高度共鸣；若 Orvex 未来做“浏览器扫码隔空访问手机媒体库”或“电视浏览器直连播放”，这套**无凭证二维码 + 6 位码批准配对**方案可零摩擦复用。

---

### 2.5 大型仓库的 AI Agent 文档治理规范

- **文档位置**：`AGENTS.md`
- **关键工程实践**：
  - 仓库含 3900+ 文件和 1100+ 篇文档，为防止 AI Agent 一上来盲目吞掉海量无关上下文，`AGENTS.md` 顶部直接给出**「按任务域查表（修改什么 → 必读 / 可选）」**，并显式单列**「不必引导 Agent 通读」**章节，将规范拆解为设计原则、组件契约、路由、产物格式与工作流五份正交文档。
- **与 Orvex 现状对照**：
  - 随着 Orvex 引入 OpenSpec（`openspec/specs/`）及 `docs/references/`、`docs/tasks/` 等文档越来越多，在 [`AGENTS.md`](file:///Users/wanzhenyu/AntiGravityProjects/orvex_rn/AGENTS.md) 维护清晰的按任务路由索引表，能显著节省 Agent 上下文并提高修改准确度。

---

## 3. 面向 Orvex 的可落地借鉴矩阵

| 优先级 | 借鉴能力 | 对应 Orvex 落点 | 预期收益 | 改动规模 |
| --- | --- | --- | --- | --- |
| **P0** | AI 字幕资产 SHA-256 闭环校验、失败同权重回退与发布前文件修订二次校验 | `ios/OrvexRN/AISubtitles/`、`src/settings/aiSubtitle*` | 消除端侧模型损坏/换权重错乱及并发写字幕竞态 | **S–M** |
| **P1** | 在 `AGENTS.md` 建立“改哪块读哪份文档”的精确索引路由表 | [AGENTS.md](file:///Users/wanzhenyu/AntiGravityProjects/orvex_rn/AGENTS.md) | 降低跨模块改动时 Agent 漏读关键约束或浪费上下文 | **S** |
| **P1** | 用固定确定性自检验证渲染/解码链路，避免启发式“黑屏误判” | 播放内核/画中画诊断测试 | 提升原生诊断脚本与回归验证可靠性 | **S** |
| **P2** | 局域网只读 Web 服务 + 电视浏览器「无凭证二维码 + 6 位码批准配对」 | 基于现有 `OrvexLocalMediaServer` 扩展 | 为不支持外挂字幕的电视浏览器提供一种无需 DLNA 接收端、直接原画流式浏览的补充方式 | **M–L** |
