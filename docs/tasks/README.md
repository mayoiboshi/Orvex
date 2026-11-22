# 活跃任务与上下文入口

先读根目录 AGENTS.md，再读当前任务。每项 M/L 需求使用 [TEMPLATE.md](TEMPLATE.md) 建立一份主记录；S 不要求套完整模板。不要为七阶段建立七份重复文档。

| 任务 | 等级 | 状态 | 当前阶段 | 下一步 |
| --- | --- | --- | --- | --- |
| [系统画中画正式集成](system-picture-in-picture/task.md) | L | 开发中 | Build 9 真机到阶段 1，随后缓冲池满 | 固定样本有界恢复；不放宽字幕验证，Test 50 不变 |
| [竖屏玻璃祖先透明度](portrait-glass-opacity/task.md) | S | 待验收 | Test47真机证据修复 | 465项回归、签名构建及复审GO；待三轮重进/旋转真机验证 |
| [玻璃显示有限诊断](glass-diagnostics/task.md) | S | 待验收 | Test46仅观测候选 | 458项检查与签名构建/复审GO；待手动复现后单文件取证 |
| [保留播放器玻璃重显](retained-glass-reshow/task.md) | S | 开发中 | Test45真机仍失败 | 停止推测修复，转Test46受控取证 |
| [首次竖屏玻璃附着](initial-glass-attachment/task.md) | S | 待验收 | Test44有限生命周期候选 | 446项回归及签名构建通过；源码复审GO，待首次竖屏原失败场景真机复验 |
| [横屏状态首行与短反馈胶囊](landscape-status/task.md) | M | 待验收 | Test43隔离候选 | 442项回归与签名generic构建通过；独立复审GO，待真机验收 |
| [退出播放页与迷你播放器](mini-player-exit/task.md) | M | 待验收 | 独立实现 | 431项测试通过，交接Test42合并构建与真机验收 |
| [自然结束与重新播放恢复](player-natural-eof/task.md) | M | 待验收 | Test38 隔离修复 | 424 项回归及原生 EOF host 通过，独立复核 GO；待真机验收 |
| [播放宿主、亮度与居中百分比](display-host-repair/task.md) | M | 待验收 | Test37隔离候选 | host与89项亮度主机回归通过，待真实设备验收 |
| [双击命中与独立反馈](double-tap-feedback/task.md) | M | 待验收 | Test36 isolated source | 418 tests及host policy通过；待generic UIKit编译/真机验收 |
| [智能按集数匹配](subtitle-episode-only/task.md) | M | 待验收 | Test34 隔离候选 | 唯一集数匹配与保护已验证；待真机体验 |
| [iPhone 边缘手势与百分比HUD](phone-gesture-hud/task.md) | M | 待验收 | Test35隔离集成 | 71 suites/414 tests通过；待最终签名候选和真机验收 |
| [字幕恢复就绪与子菜单材质](subtitle-restore-readiness/task.md) | M | 待验收 | Test33 隔离验证 | 已复现并修复生命周期及无docID目录记忆缺口；待最终候选/真机验收 |
| [字幕选择记忆与内置字幕优先](subtitle-memory/task.md) | M | 待验收 | Test32 隔离候选 | 记忆/来源检测/柔和Clear字色；无设备操作，待最终候选与真机验收 |
| [ASS 字体缺失回退](ass-font-fallback/task.md) | L（专项批准） | 待验收 | 隔离 Test29 staging | 固定源码framework与host probe通过；待最终候选记录及用户报告手机连接后的真机验收 |
| [iPhone 字幕小浮层 V2](subtitle-popover-v2/task.md) | M | 待验收 | Acceptance | 独立视觉候选；342 tests、unsigned simulator build 通过；未安装，匹配信任另提交 |
| [同目录字幕推荐与作品范围确认](subtitle-match-trust/task.md) | M | 待验收 | Acceptance | 隔离App/native接线、66 suites/372 tests与无签名Simulator编译；未安装 |
| [iPhone 设置原生分组与导航](native-settings/task.md) | L | 待验收 | Acceptance | 隔离 Test 28，待用户报告原 iPhone 已连接再考虑安装 |
| [iPhone 横屏字幕二级菜单](subtitle-menu/task.md) | M | 待验收 | Acceptance | 334 tests 与签名 Test 27 通过；复审通过；原 iPhone 查询 4016，待连接后安装及用户验收 |
| [iPhone 横屏选集与轻量控件](landscape-episode-picker/task.md) | M | 待验收 | Acceptance | 原型已确认；自动检查通过，真机体验待验收 |
| [iPhone 竖屏播放页 V1](portrait-player/task.md) | L | 待验收 | Acceptance | f72cee9 已覆盖原 iPhone；用户验收画面及触控 |
| [首页模块自定义 V1](homepage-modules/task.md) | L | 待验收 | Acceptance | A/B 已确认；197 tests、签名 Test 通过，未安装；用户真机验收 |
| [iPhone系统原生标签栏](native-system-tabs/task.md) | L（专项批准） | 待验收 | Acceptance | 8fee836独立候选，签名Test通过；真机由用户验收 |
| [播放页目录/剧集筛选](player-browser-filter/task.md) | M | 待验收 | Acceptance | 双模拟器筛选/完整队列通过；可协调 iPhone Test 部署，未安装 |
| [播放器参考图 V2](player-reference-v2/task.md) | L | 待验收 | Acceptance | 真实 iPhone/iPad 模拟器验收通过，未安装真机；保留 VLC，等待用户验收 |
| [Flutter 功能追齐与稳定性基线](flutter-parity/task.md) | L | 待设计 | Requirements | 核对差距并优先明确真实导入/播放验收；未批准整批实施 |
| [首页重设计 V1.1](homepage-redesign/task.md) | L | 待验收 | Acceptance / iPhone/iPad 已覆盖安装 | 用户自行打开验收；P4 最终自动回归与 Production 修复版待复核；Android 暂不关注 |
| [移动端 UI 方向](ui-direction/task.md) | L | 待设计 | Requirements | 明确试点范围，评估 Expo UI 与当前架构的兼容性；尚未批准安装或集成 |
| [单文件 MKV 类型筛选](video-import-types/task.md) | M | 待验收 | Acceptance / 5 项 UI 测试通过 | 实际用户 MKV 与设备交付待确认，本轮未安装真机 |

## 记录边界

- 用户已恢复 Flutter 功能追齐目标；首页已通过 A/B 审批并分阶段实施；其他需求不以总体方向跳过大型需求审批。
- 产品愿景、路线图、实际架构、长期技术决策及设计系统继续使用已有文档；任务只链接相关内容。测试产物链接到现有验证记录，不复制日志。
- 历史 `docs/plans/` 不批量搬迁；重启相关需求时链接原计划并说明当前有效范围。
- 状态与阶段分开：原型审批后技术设计仍可为“待设计”；技术计划待批为“待确认”；两关通过才“可开发”。阻碍使用任务内字段，不新增状态。
- 每次交接只更新事实、证据和下一步，不写流水账。跨需求长期有效的决定才提炼至 DECISIONS。

## 当前工作树提示（2026-11-14，只是检查时快照）

最新稳定性成果位于 `rn-stability-import/Orvex_RN` 工作树，本次对照基线 HEAD 为 `3d8ae0d`、detached；本规范在该工作树落地。主仓 main 存在其他未提交改动。下次必须重新核对状态，未经确认不合并、清理或覆盖主仓；此记录不指定永久开发主线。

- [六处竖屏玻璃独立衬底](portrait-visual-floor/task.md)：Test48 待验收；真实玻璃保留，普通衬底提供可见底面。

- [保留播放器路由原生显隐](retained-route-hidden/task.md)：Test49 待验收；撤回48衬底，限定保留宿主hidden。
