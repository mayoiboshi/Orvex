# Test36 双击命中与独立反馈

- 等级 M；状态：待验收；阶段：isolated source topic。
- 基线：实际 Test35 `f205b16eae22244a9c8975e01fed77ff7750db91`。
- 来源：2026-11-17 用户 本地记录，右侧+10正常，左侧-10未触发；暂停提示过短；中心双击不应唤起整排控制。
- 不包含音量/HUD抑制新策略，不改变字幕匹配、导航退出、iPad或系统音量写入。

## 诊断与处理

- 原 fullscreen video 是整个window，原左区域仅物理0–56pt；controls使用safeArea。左cutout可占满原热区，safeLeft+12..+56又有真实锁按钮。未做设备触控复现，因此这是源码上的明确几何风险，非已实测唯一根因。
- 左侧固定小lane位于实际锁按钮转换到video坐标的右沿+8pt内侧；隐藏控件时位置不跳。inline保留至少24pt导航gutter。右侧保留用户已确认有效的原最右band。两侧同宽clamp(width*.08,32,56)，窄视图封顶可用宽度1/3，极窄不做错误seek。
- 控件实际hit区域、UIScreenEdgePan返回及横滑关系完全不改，不在按钮或菜单父层抢tap。
- Paused callback中的通用gesture取消会抹掉原共用badge，是暂停提示短的源码原因。现在中心双击使用独立sibling UILabel，播放/暂停同为0.9s；session生命周期和sequence防旧timer，不依附controls alpha，不被Paused通用清理隐藏。
- 中心双击冻结当前controls可见状态、使旧fade completion失效；toggle和延迟Playing/Paused尊重该意图，不显示整排按钮。badge过期不清意图，防迟到callback再次显示；单击/按钮/seek/菜单/旋转/切集/后台等恢复原交互。原来可见的controls保持可见，用户仍可单击隐藏。

## 验证

- `sh scripts/test-gesture-policy.sh`：PASS。生产C++ helper覆盖左右/中心、safeLeft大于旧band、相反横屏方向、窄视图、重复timer/迟到callback policy。
- `node node_modules/jest/bin/jest.js --runInBand --watchman=false`：72 suites / 418 tests PASS（既有open-handle退出警告，随后exit0）。最终针对性复测覆盖portrait projection、独立HUD、Test35系统百分比guard。
- `node node_modules/typescript/bin/tsc --noEmit`：PASS。
- `node node_modules/eslint/bin/eslint.js .`：0 errors / 9既有warnings；最终修改测试lint通过。
- `git diff --check`：PASS。
- 独立源码review修复了误插入system tabs recycle的cleanup，并加防回归测试；目前仅VLC生命周期调用。
- 本topic未执行UIKit编译、模拟器、设备查询、安装、媒体读取、签名或推送。后续集成任务负责generic UIKit编译。

## 待真机

左右横屏方向/portrait的实际左lane触控，controls可见/隐藏、lock/return/menu/button优先；中心快速连续双击与Paused/Playing延迟回调，0.9s反馈一致且无控制栏突然出现；原横滑、长按2×和原字幕匹配回归。
