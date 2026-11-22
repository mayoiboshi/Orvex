# 字幕选择记忆与内置字幕优先

- 分级：M（现有播放器修复与明确追加范围）
- 状态：待验收
- 基线：Test31 `0702a2f221836e1db59a0fccfbfb07c98c4181fb`，独立 `staging/test32-subtitle-memory` 工作树。
- 2026-11-17：用户反馈再次打开字幕消失、菜单字过亮；授权修复同视频显式字幕选择记忆。追加明确要求：存在内置字幕时优先内置、同目录与导入入口置灰。截图已由独立审查实际查看；只显示父菜单。

## 实施边界

- 原生按 canonical mediaId + 已授权文件 identity（内部 Imports 可用稳定相对路径）+ 文件大小/修改时间隔离记忆。无可靠身份不猜测、不恢复，明确提示仅本次有效。
- Off、明确选择且唯一可识别的内置描述、已确认的手动外置字幕才持久化。自动推荐、智能匹配、默认轨道不写入；显式“恢复 VLC 默认”成功后写入 default 墓碑清除本视频记忆。
- 每媒体原子 plist；外置仅保留应用已有安全副本的独立 UUID hardlink/copy，最大32MiB。先确认选中再提交，不依赖退出/播放进度写入。替换成功后仅清理此前本记录拥有的副本。失败保留旧记录并显示未保存提示。
- 每次打开主动解析；仅 `parsedStatusDone` 的 genuine demux Text metadata，且对应 live ID 已出现才冻结内置清单。不把 injected SPU 或 -1 当内置。描述 codec/language/description/encoding 唯一匹配，不持久化 VLC 数字 ID。准备期间外置入口不放行；解析失败显示可重试状态，不假装无内置。
- 内置存在时禁用两个外置根按钮，即使显式 Off 仍禁用；字幕设置列出内置轨道及关闭。Off优先；手动有效内置描述其次；没有该选择时用真正当前内置/确定性第一条，默认不覆盖记忆。外置记忆不能覆盖当前媒体的内置存在性。
- 所有添加的外置 slave 使用 `enforce:NO`，在干净已解析清单上唯一新增 ID +实际选中回读后才确认/保存。注册后取消/超时隔离本会话，避免旧 A 冒充新 B。新手动命令取消旧恢复；session/generation/intent 阻止过期回调。
- 固定 VLC 源码 `src/input/input.c:1107–1140`：`sub-autodetect-file` 默认允许隐式扫描旁载。仅实际视频 media 设置 `:sub-autodetect-file=0`，由应用已有授权目录/导入/记忆路径控制添加。未修改或重编 VLC。
- Clear 分支主字/图标 #E6E6E6、副字 #BFBFBF，保持不透明前景与原 glyph shadow；箭头语义色、玻璃透明度、geometry不改。Increase Contrast、Reduce Transparency、pre26保持系统语义回退。

## 验证与限制

- Jest 源码合约覆盖 media identity、late readiness、实际确认后保存、取消隔离、嵌入优先、默认重置、保存失败、无稳定身份和 Clear palette；这是源码合约，不是 UIKit UI 测试。
- `bash scripts/test-subtitle-memory-host.sh` 在独立临时目录执行真实 Foundation 原子文件操作、hardlink、失败保留、same-key reset、跨键隔离、系统路径别名/子路径符号链接拒绝，以及真实使用的纯恢复策略（Off、唯一/重复/缺失描述、内置胜过外置、none）。不读取真实 app 数据。
- `npm test -- --runInBand`：69 suites / 386 tests 通过；`npm run typecheck` 通过；`npm run lint`：0 errors、9 个既有 inline-style warnings。Foundation host测试通过；签名 generic iOS Test32 编译通过。最终提交/签名证据由候选 validation 文件记录。
- 不访问、安装或启动任何设备/模拟器；没有读取用户视频/字幕内容。实际 native metadata readiness、关闭后立即重开、前后台/文件 provider、亮暗视频上的字色、VoiceOver disabled rows 仍需真机验收。
- 解析失败或轨道描述重复会 fail closed，需重开菜单重试/手动选择；无可靠媒体身份或不可读副本不承诺恢复。不存在跨剧集猜测或自动扩大目录权限。
