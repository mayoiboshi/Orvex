# iPhone 设置原生分组与导航

- 等级：L（整页重设计），状态：待验收，阶段：Acceptance。
- 原型与技术范围：2026-11-16 协调线程确认用户批准。原型 Library libfile_d7ad88769b40819183b9a18d2fd8f945；HTML 本机下载 helper 要求 Python >=3.10，当前默认 3.9 未能下载，按协调线程明确给出的完整交互与布局范围实施。
- 隔离工作树 Orvex_RN_settings_native / implementation/iphone-settings-native，从 9acd5fc 建立。原活跃 checkout、字幕 Test 27 构建、安装脚本及 HEAD 不变。
- 范围：iPhone 设置首页六类，使用偏好（外观/播放/首页）、媒体与资料（媒体记录/资料匹配）、应用（关于）。不透明 system grouped 内容，原生 UITableView 分隔行，局部 UINavigationController 二级页/返回/侧滑，只有导航使用系统 glass。iPad 原设置及其他 tabs 不变。
- 复用：现有保存回调、播放器偏好存储、清空记录确认弹窗、ActionSheet 选项、许可 Modal。原生仅展示模型并发出经过 JS 校验的操作 ID，不增加存储或播放职责。
- 计划：实现局部原生导航及受控行；复用偏好控制并验证回调；类型/lint/组件/源码契约检查；独立签名构建与复审。任何部署须用户明确报告 iPhone 已连接；不探测、不安排重试。
- 验收：源码与 mock 不代表真实 UIKit、侧滑取消、Dynamic Type、VoiceOver、暗色或真实设备点按。设备体验 Not Tested。


## 实施与验证

- UIKit 实现 `ios/OrvexRN/NativeSettings.inc`；Fabric spec 只传显示模型、insets、外观与操作事件。局部 stack 保留原生 push/back/interactive-pop，didShow 才恢复 tab，JSON 更新不重建 stack。
- `src/settings/NativeSettings.tsx` 校验行 ID、类型和禁用状态，映射现有回调。`usePlayerPreferencesEditor.ts` 从旧组件原样提取读写生命周期；iPad 旧 inline groups 不变。
- 根页/详情分别留出实际 tab/mini-player 遮挡范围，保持全局 mini-player 位置不变；错误和清空结果仅变化后且当前页面可见时 announcement。
- 独立评审已通过源码检查。取消侧滑、Dynamic Type + mini-player 最后一行可达性、ActionSheet/许可 Modal 与 VoiceOver 真机验收 Not Tested。未访问 iPhone、未启动 app、未安装。
- typecheck 通过；完整 Jest 64 suites / 341 tests 通过（含 iPad 保持旧控件、选项取消、disabled/未知操作、存储回调、原生导航源码契约）；lint 0 errors，9 项既有 warning。Jest 有既有 open-handle 延迟退出警告，不属于 UIKit 执行证据。
- CocoaPods 独立本地依赖克隆，`pod install --project-directory=ios --no-repo-update` 成功；仅 ReactCodegen checksum 改变，无依赖版本变化。新的 codegen provider 记录在 package.json。
- 独立签名构建：`xcodebuild -quiet -workspace ios/OrvexRN.xcworkspace -scheme OrvexRN-Test -configuration Test -destination 'generic/platform=iOS' -derivedDataPath "$PWD/build/SettingsDerivedData" CODE_SIGN_STYLE=Automatic CODE_SIGN_IDENTITY='Apple Development' CURRENT_PROJECT_VERSION=28 build`。成功退出；编译包含 SDK/Expo 已有诊断。签名 deep/strict 验证通过；Team、证书身份、bundle、profile、entitlements 与原字幕 Test 27 完全一致。
- Test 28 基于 9acd5fc，完整包含 ae65a70 字幕实现。原活跃树仍 9acd5fc，四项字幕产物 sha 已再次核对一致。

## 后续安装边界

不生成自动安装或定时重试承诺。用户明确报告原 iPhone 已连接后，协调线程再核对最新意图与安装状态。只允许原设备/同 bundle/同 Team/Profile；核对候选 commit、clean tree、archive 与 app hash、codesign、当前 registration，确认目前为 26 或 27 才考虑升级 28。已为 28 跳过，超过 28/未知安装来源/签名或设备变化则停止。若 27 已安装，必须使用其实际成功回执核对当前 registration，不能猜安装 URL；26 可对照旧成功回执。单次互斥、安装后独立查询 28 + URL 与 install 回执交叉验证；不卸载、降级、启动 app 或清数据。此候选不修改原字幕 27 安装脚本。
