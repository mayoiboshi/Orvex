# Orvex RN 功能概览与规格导航

更新日期：2026-12-03。本文件提供现行产品能力的高层概览与规格导航；**完整、具有约束力的行为要求与验证场景以 [OpenSpec 行为规格](../openspec/specs/) 为准**，本文件不重复复制全文。统一知识索引见 [docs/INDEX.md](INDEX.md)，已核实技术演进见 [ROADMAP.md](ROADMAP.md)。

## 现行 OpenSpec 能力规格目录（10 项）

| 能力域 | 行为规格入口 | 能力概要 |
| --- | --- | --- |
| 首页与历史记录 | [home-and-history](../openspec/specs/home-and-history/spec.md) | `PageHeaderV2` + `TopActionCapsule`、继续观看横向轨（`isContinuingPlayback`）、最多 12 个自定义智能筛选模块、外部 Store 节流与 5s 检查点历史（上限 100 条）、重开续播策略（`resume`/`ask`/`restart`） |
| 媒体库与文件访问 | [media-library](../openspec/specs/media-library/spec.md) | 原地单文件安全书签引用（兼容旧 `Imports/`）、多文件夹根目录书签与同名消歧、完整重扫磁盘删除清理、`v1:document:<vol>:<inode>` 持久身份查重、中断可恢复清空（`catalogReset`）、受管目录 `Documents/OrvexDownloads` 接入与清空保护 |
| 作品详情与元数据 | [metadata-and-work-detail](../openspec/specs/metadata-and-work-detail/spec.md) | `animeFilename` 保守片名解析、Bangumi 串行限流检索与人工确认/忽略（`@orvex/metadata/anime/v1`）、可选 TMDB v3 与多平台评分聚合（`@orvex/metadata/{providers,enrichment}/v1`）、作品聚合详情页 `WorkDetailScreen` |
| 视频播放与系统画中画 | [video-playback](../openspec/specs/video-playback/spec.md) | `VLCKit 4.x` 会话与代次隔离、iPhone 竖屏 V1 / 横屏 V2 全屏同宿主选集 / iPad 双栏、原生触控手势与亮度恢复、底部胶囊迷你播放器、`OrvexNativePiPDrawable` 系统画中画、投屏期间状态交接、1 Hz 悬浮「播放信息 HUD」（双窗口掉帧守卫）及基于 `VLCAdjustFilter` 的实时色彩预设与按住对比原画 |
| 字幕系统 V2 | [subtitle-system](../openspec/specs/subtitle-system/spec.md) | 扁平双槽位 `主字幕 \| 副字幕` 并发渲染（解除内嵌与外挂互斥）、同目录推荐与作品级显式信任、迅雷直链/可选 ASSRT 在线搜字、SHA-256 字幕记忆、零重开实时样式覆盖与自定义字体 |
| 端侧离线 AI 字幕 | [ai-subtitles](../openspec/specs/ai-subtitles/spec.md) | 本机音频提取（`AVAssetReader` / 离屏 `:sout` WAV）→ `WhisperCpp`（Metal + Silero VAD）→ 动态符号隔离 `LlamaCpp` / Apple `TranslationSession` 离线翻译、`hf-mirror`/`huggingface` 断点模型管理、按视频指纹缓存与取消 |
| 原生弹幕系统 | [danmaku-system](../openspec/specs/danmaku-system/spec.md) | `OrvexDanmakuOverlayView` 120Hz `CADisplayLink` + 静态预分轨防跳行 + 底部转滚动避让字幕、`OrvexDanmakuHeatmapView` 热度曲线、同目录边车与弹弹play API v2 / HTTPS 反代 7 天缓存（含瞬时重试与切集取消）、关键词与正则实时过滤、投屏/画中画/迷你窗自动隐藏暂停 |
| DLNA 局域网投屏 | [dlna-casting](../openspec/specs/dlna-casting/spec.md) | `OrvexLocalMediaServer` 本地安全 HTTP `206 Range` 供流与独立安全书签租约、免组播单播三件套发现、UPnP SOAP 控屏与字幕头传递、1 秒轮询及自然播完推进、原生遥控态覆层 |
| 资源探索与多协议下载 | [resource-search-and-downloader](../openspec/specs/resource-search-and-downloader/spec.md) | 第 5 标签页「探索（资源搜索 / 下载队列）」、RSS/Atom/Torznab/无 `eval` JSON 搜片、原生 `LibTorrent`（BEP-9 / `Revive`）+ 多线程动态窃取 HTTP（`.orvexpart` / `Relink`）+ AES-128 HLS 下载引擎、无 `eval` 幂等提取自愈、远端 aria2 / qBittorrent / OpenList RPC 与网盘拉取、完成后自动入库 |
| 设置与视觉系统 V2 | [settings-and-design-system](../openspec/specs/settings-and-design-system/spec.md) | 原生 `OrvexSettings` 七大分类导航、Orvex Glass V2 视觉令牌（`designTokens.ts`）、Apple Liquid Glass 分层边界与降低透明度实色退火、`OrvexSystemTabs` 5 标签栏及 `App.tsx < 1200` 行架构护栏 |

> 注：未包含的行为细节、异常边界与验收标准请直接查阅上表对应的 `spec.md` 与 [docs/INDEX.md](INDEX.md)。
