# 活跃任务与上下文入口

先读根目录 [AGENTS.md](../../AGENTS.md)，再读当前任务。每项 M/L 需求使用 [TEMPLATE.md](TEMPLATE.md) 建立一份主记录；S 不要求套完整模板。新功能原型与实现统一留在同一 `feature/*` 分支，验收通过后合入 `main` 并同步更新本索引。

## 活跃与近期任务

| 任务 | 等级 | 状态 | 当前阶段 | 下一步 |
| --- | --- | --- | --- | --- |
| [iPad 功能与体验对齐 iPhone](ipad-feature-parity/task.md) | M | 待验收 | Acceptance | 已安装 `Orvex` 至 `iPad Pro 2022` 及 `OrvexRN Test` 至 `iPhone 17 Pro Max`，待真机验收后合入 `main` |
| [远程媒体库二期（OpenList / WebDAV / 迅雷云盘直连）](openlist-webdav-library/task.md) | L | 已完成 | Acceptance（已合入 `main`） | 后续小问题单独开分支修复 |
| [Emby / Jellyfin 远程媒体库接入](emby-jellyfin-library/task.md) | L | 已完成 | Acceptance（已合入 `main`） | — |
| [iOS UI 风格统一（令牌收敛与弹窗规范化）](ui-token-unification/task.md) | M | 已完成 | Acceptance（已合入 `main`） | — |
| [仓库知识索引建设（K0—K6）](repository-knowledge-index/task.md) | M | 已完成 | Acceptance（已合入 `main`） | — |
| [播放器字幕系统重构与增强](subtitle-system-v2/task.md) | L | 已完成 | Acceptance（真机验收通过并合入 `main`） | — |
| [端侧离线 AI 字幕生成与翻译](ai-local-subtitles/task.md) | L | 已完成 | Acceptance（真机验收通过并合入 `main`） | 后续按需优化识别与翻译效果 |
| [Orvex Glass V2 设计语言统一](design-language/task.md) | L | 已完成 | Acceptance（已通过并合入 `main`） | — |
| [系统画中画正式集成](system-picture-in-picture/task.md) | L | 已完成 | Acceptance（已随 `da230a1` 正式合入 `main`） | — |
| [Flutter 功能追齐与稳定性基线](flutter-parity/task.md) | L | 待设计 | Requirements | 核对差距并优先明确真实导入/播放验收；未批准整批实施 |
| [移动端 UI 方向](ui-direction/task.md) | L | 待设计 | Requirements | 仅试点范围评估；完整设计语言已由 `design-language` 落地 |

## 待验收与历史任务索引（按时间/域归档）

> 以下任务代码均已集成在当前基线或对应主题切片中，尚未逐一补录最终真机闭环签收；若重启或大改请先核对当前 `main` 现状。

| 任务 | 等级 | 状态 | 当前阶段 | 摘要 / 备注 |
| --- | --- | --- | --- | --- |
| [单文件引用与查重](file-reference-dedup/task.md) | L | 已完成 | Acceptance | 原地安全书签与持久身份去重已集成 |
| [媒体记录清空与恢复](library-record-reset/task.md) | M | 待验收 | Acceptance | `catalogReset` pending 恢复已集成 |
| [媒体库根目录与浏览打磨](library-root-polish/task.md) | M | 已完成 | Acceptance | 根目录管理、浏览与重授权已集成 |
| [单文件 MKV 类型筛选](video-import-types/task.md) | M | 待验收 | Acceptance | 5 项 UI 测试通过；待用户实际 MKV 样本确认 |
| [首页重设计 V1.1](homepage-redesign/task.md) | L | 待验收 | Acceptance | 已覆写并被 `design-language` 进一步统一 |
| [首页模块自定义 V1](homepage-modules/task.md) | L | 待验收 | Acceptance | 197 tests 通过；待真机验收 |
| [iPhone 系统原生标签栏](native-system-tabs/task.md) | L | 待验收 | Acceptance | `OrvexSystemTabs` 已集成 |
| [iPhone 设置原生分组与导航](native-settings/task.md) | L | 待验收 | Acceptance | `OrvexSettings` 已集成 |
| [作品详情边缘返回手势](work-detail-edge-back/task.md) | M | 待验收 | Acceptance | `OrvexEdgeBackView` 已集成 |
| [播放器参考图 V2](player-reference-v2/task.md) | L | 待验收 | Acceptance | 横屏舞台与锚定控件，真机保留原布局 |
| [iPhone 竖屏播放页 V1](portrait-player/task.md) | L | 待验收 | Acceptance | 竖屏 16:9 舞台与目录队列，真机保留原布局 |
| [播放页目录/剧集筛选](player-browser-filter/task.md) | M | 待验收 | Acceptance | 双模拟器筛选与完整队列通过 |
| [播放续播与位置恢复](player-resume/task.md) | M | 已完成 | Acceptance | 续播恢复基线 |
| [自然结束与重新播放恢复](player-natural-eof/task.md) | M | 待验收 | Acceptance | 原生 EOF/resume 宿主验证通过 |
| [退出播放页与迷你播放器](mini-player-exit/task.md) | M | 待验收 | Acceptance | 保留 VLC 宿主与胶囊迷你播放器 |
| [播放器单次旋转控制](player-single-rotation/task.md) | M | 待验收 | Acceptance | 避免全屏切换反复旋转 |
| [iPhone 横屏选集与轻量控件](landscape-episode-picker/task.md) | M | 待验收 | Acceptance | 横向缩略图选集栏 |
| [横屏状态首行与短反馈胶囊](landscape-status/task.md) | M | 待验收 | Acceptance | 横屏状态首行与反馈胶囊 |
| [iPhone 边缘手势与百分比HUD](phone-gesture-hud/task.md) | M | 待验收 | Acceptance | 滑动与百分比 HUD |
| [双击命中与独立反馈](double-tap-feedback/task.md) | M | 待验收 | Acceptance | 双击安全区与独立 0.9s 反馈 |
| [播放宿主、亮度与居中百分比](display-host-repair/task.md) | M | 待验收 | Acceptance | 亮度与音量宿主修复 |
| [iPhone 横屏字幕二级菜单](subtitle-menu/task.md) | M | 待验收 | Acceptance | 横屏二级字幕菜单 |
| [iPhone 字幕小浮层 V2](subtitle-popover-v2/task.md) | M | 待验收 | Acceptance | 锚定字幕浮层 |
| [同目录字幕推荐与作品范围确认](subtitle-match-trust/task.md) | M | 待验收 | Acceptance | 同目录字幕推荐与信任范围 |
| [字幕选择记忆与内置字幕优先](subtitle-memory/task.md) | M | 待验收 | Acceptance | 字幕记忆与来源优先级 |
| [字幕恢复就绪与子菜单材质](subtitle-restore-readiness/task.md) | M | 待验收 | Acceptance | 解析就绪与目录记忆恢复 |
| [智能按集数匹配](subtitle-episode-only/task.md) | M | 待验收 | Acceptance | 唯一集数匹配保护 |
| [ASS 字体缺失回退](ass-font-fallback/task.md) | L | 已完成 | Acceptance | 2026-11-22 已构建，并已并入 `VLCKit 4.x` `vlckit4-ass-fallback.patch` |
| [首次竖屏玻璃附着](initial-glass-attachment/task.md) | S | 待验收 | Acceptance | 首次竖屏玻璃材质附着修复 |
| [保留播放器玻璃重显](retained-glass-reshow/task.md) | S | 已归档 | 已取代 | 已由 `Test46`–`Test49` 与 `33af926` 取代 |
| [玻璃显示有限诊断](glass-diagnostics/task.md) | S | 待验收 | Test46 | 仅观测诊断开关 |
| [竖屏玻璃祖先透明度](portrait-glass-opacity/task.md) | S | 待验收 | Test47 | 465 项回归与签名构建通过 |
| [六处竖屏玻璃独立衬底](portrait-visual-floor/task.md) | S | 待验收 | Test48 | 独立可见衬底 |
| [保留播放器路由原生显隐](retained-route-hidden/task.md) | S | 待验收 | Test49 | 限定保留宿主 hidden |

## 记录边界

- 产品愿景、路线图、实际架构、长期技术决策、数据契约、现行功能规格及设计系统集中维护在 `docs/*.md`；任务只链接相关内容，不写流水账。
- 状态与阶段分开：原型审批后技术设计仍可为“待设计”；技术计划待批为“待确认”；两关通过才“可开发”。阻碍使用任务内字段，不新增状态。
