# Orvex RN 路线图与里程碑

更新日期：2026-12-03。只记录 React Native 项目。下表中的「已接入/已集成」指对应代码与 OpenSpec 主规范已合入 `main`，**不等于所有设备、协议分支、文件来源和编码格式均已完成全矩阵端到端验收**。具体证据边界见 [验证状态](verification/STATUS.md)，架构见 [架构](ARCHITECTURE.md)。

| 领域 | 最新源码状态（含 `add-player-hud-color-danmaku-polish`） | 仍需确认 / 已知边界 |
| --- | --- | --- |
| iOS/iPadOS 外壳 | iOS/iPadOS 26+、React Native 0.88.1 新架构，V2 统一视觉、5 标签栏（首页/媒体库/探索/播放记录/设置）、原生设置与减弱透明回退。 | iPad 多窗口、大字号边界回归及低级别视觉细节打磨。 |
| 本地文件和目录 | 系统 Files 选择器原地安全书签导入；多根目录、磁盘删除同步清理、同名消歧，`Documents/OrvexDownloads` 受管目录按稳定身份自动接入，以及 `@orvex/library/v1` 损坏/未知 schema 拒写保护。 | 提供方长周期授权续期、大目录性能及重启恢复边界。 |
| 媒体库和作品 | 按文件或作品浏览、递归扫描、搜索筛选、按需缩略图、Bangumi 人工确认与 TMDB/多平台评分聚合详情；远程媒体库已接入 Emby / Jellyfin（一期）、迅雷云盘直连（`OrvexThunderAuth` + `ThunderClient`）与 OpenList / WebDAV（二期）。 | 端到端多数据源、大库真机体验，以及迅雷风控续签 / WebDAV 弱网长期回归矩阵。 |
| 播放和进度 | 基于 `VLCKit 4.x`；原生全屏、页内迷你播放器、缩略图选集、恢复选项、相邻集自动推进、长按动态变速 HUD、`0.25–4×` 调速、手势控制、1 Hz 悬浮「播放信息 HUD」（双窗口掉帧守卫）及 `VLCAdjustFilter` 实时色彩预设/原画对比。 | 多编码容器矩阵及长周期连续旋转/多窗回归。 |
| 字幕、搜字与 AI 字幕 | 支持内嵌音字幕轨、`主 \| 副` 双字幕、本地与迅雷/ASSRT 搜字、实时样式与自定义字体、ASS 选择性覆盖与热加载，以及 Whisper+LLM 端侧离线 AI 字幕（含异步回调全分支会话归属守卫）。 | ASS 极端特效边界与多音轨 AI 提取矩阵。 |
| 系统画中画 | 已通过 `feature/ios-native-pip` 正式启用 `OrvexNativePiPDrawable` 与画中画字幕合成，支持退出小窗回到原会话；投屏期间禁用小窗。 | PGS/HDR/10-bit 扩展格式支持（当前按内嵌/文本合成约束工作）。 |
| 原生弹幕与 DLNA 投屏 | 已接入 120Hz 原生弹幕（静态预分轨、底部转滚动避让字幕、热度曲线 + 弹弹play v2 / HTTPS 反代 7 天缓存与切集取消/瞬时重试）与免组播 DLNA 投屏（本地 `206 Range` HTTP 供流 + 单播发现 + UPnP SOAP 控屏）。 | 已有海信电视局部实测记录，更多品牌 DLNA 渲染器字幕/Seek 兼容性及复杂弹幕屏蔽回归仍需实测。 |
| 资源探索与多引擎下载 | 已接入第 5 标签「探索」：RSS/Torznab/JSON 搜片、原生 `LibTorrent`（BEP-9 / `Revive`）、多线程动态窃取 HTTP（`Relink`）、AES-128 HLS、无 `eval` 提取与远端 aria2/qBittorrent/OpenList RPC。 | 弱网/断流长时 HTTP/HLS/磁力稳定性矩阵及远端 RPC/OpenList 多服务端兼容矩阵。 |

## 后续范围

1. 已完成 [仓库知识索引任务附录](tasks/repository-knowledge-index/task.md) 记录的 A1/A2/A3 静态风险修复（`bugfix/fix-static-risks-a1-a2-a3`）与对应单测/源码契约补充。
2. 探索与规划后续高阶媒体能力（如 Emby/Jellyfin 远程媒体库、`libmpv`/着色器/VideoToolbox 原生补帧技术评估等；尚未批准实施）。
3. Android / macOS / Windows 跨平台与数据库 schema v2 迁移仍处于未决定阶段。
