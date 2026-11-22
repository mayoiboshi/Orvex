# iPhone 横屏字幕二级菜单 V1

- 等级及依据：M，原生菜单与授权目录、异步轨道选择联动。
- 状态：待验收
- 当前阶段：Acceptance
- 工作树/分支/基线：Orvex_RN_native_tabs / implementation/homepage-modules-v1 / 78f87d0。
- 负责人及并发占用：实施负责 App/原生；独立评审负责纯匹配器与回归后复审。
- 阻碍：真机验收尚未完成。
- 下一步：静态复审、最终构建、按既有授权仅覆盖原 iPhone Test；不自动启动。

## 需求与批准

协调线程已确认用户批准原型及技术实施范围（2026-11-16）。原型为右侧单个玻璃面板：字幕设置→关闭字幕；同目录字幕→重新扫描、智能匹配开关、候选列表；导入字幕→从文件选择。二级返回与关闭不暂停、不跳转。此阶段不添加字体、AI、双字幕、持久字幕记忆或新的文件夹授权。旧竖屏/其他设备菜单保持原路径。

## 技术设计与实施

- [x] NativeComponents.mm：只替换 iPhone 横屏字幕入口，安全区内可滚动面板，长文件名中间截断；当前轨道来自 VLC 实际索引，确认成功后才标记目录来源。
- [x] App.tsx：仅复用当前媒体已授权 folderGrant，列举视频直接父目录；验证当前视频身份，拒绝过期/撤销授权；每次扫描 acquire/release 配对，晚到结果按序号/会话/原生代际丢弃。
- [x] localSubtitleMatcher.ts：纯函数校验根、父路径及候选名，唯一完整名→语言后缀→保守同系列同集匹配；冲突与并列不自动。超过 1000 项时明确提示不完整且禁用自动选择。
- [x] 原生重新解析视频身份与字幕路径、拒绝越界/链接，持有授权到受协调复制完成；沿用 SRT/ASS/SSA/VTT 和会话内临时文件机制。
- [x] 智能匹配每个新播放会话默认关闭；手动字幕/关闭意图阻止之后自动覆盖。关闭智能、离开面板、旋转、后台或切换会话使待处理操作失效。
- [x] 目录字幕 enforce:NO 注册，在当前意图有效时才选轨。必须先完成本地媒体解析并观察到内置文本轨道，且串行新增轨道唯一，才认领来源。已注册但未确认的取消/超时会隔离本媒体会话，防止迟到 A 被认作 B；手动导入后也不再猜测新目录轨道身份。已确认缓存轨道仍可选；提示重新打开视频或手动导入。VLC 通常不暴露字幕文件名，不能声称具备精确文件到轨道 API。
- [ ] 最终签名构建及原 iPhone 覆盖安装，必须同 Team/bundle/profile，无降级、卸载、数据重置、自动启动、iPad 或推送。

## 验证与限制

- `npm run typecheck`：通过。
- `npm test -- --runInBand`：62 suites / 334 tests 通过，包括授权失效、过量候选不自动、旧扫描晚到、匹配歧义与原生生命周期源码契约。
- `npm run lint`：0 errors，9 项既有 warning；`git diff --check`：通过。
- `bash build/deploy-subtitle-menu-27/build-test.sh`：Test 27 generic iOS 构建通过；codesign deep/strict、bundle、Team/证书、profile、entitlements 与 Test 26 基线一致；尚未安装。
- 原生源码契约测试不等同 UIKit/VLC 真机执行；真实字幕渲染、ASS 样式、VLC 解析/轨道枚举时序、触控、安全区、VoiceOver、快速关闭/旋转/切集：Not Tested，须原 iPhone 用户媒体验收。
- 未读取用户媒体；不访问隔离字幕记忆工作树、不合并其持久记忆功能。没有新依赖、权限申请、资料库格式或播放器恢复策略改动。


## 最终交接（2026-11-16）

- 实施提交：`ae65a70`；独立复审已通过，仍须真实 VLC/触控验收。
- 最终检查退出 0：typecheck；62 suites / 334 tests；lint 0 errors / 9 既有 warnings；diff check；签名 Test 27 构建与同身份/profile/entitlements 校验。
- 已尝试严格安装前查询：原 iPhone 返回 CoreDeviceError 4016，不可满足当前连接/使用条件；未执行安装、未启动。最后已验证已安装版本仍为之前的 Test 26，当前无法重新查询，不能声称仍在线。
- 失败查询记录：`build/install-iphone-ae65a70.ekCo9Y/inquiry.log`。不存在成功安装回执。
- 候选及 guard：`build/deploy-subtitle-menu-27/`，`built-commit` 指向实施提交；`test-device-artifact.sha` 保护实际签名产物。从仓库目录运行 `zsh build/deploy-subtitle-menu-27/install.sh`，只允许之前原 iPhone Test 26 的相同 registration 基线升级到 27；其他版本或设备均停止。允许候选之后仅文档提交，代码必须完全相同。
- 后续：设备可达后重试；安装返回不确定时先核对 registration，不盲目重装。用户自行打开验收，禁止自动启动/卸载/重置数据/降级/其他设备/推送。
