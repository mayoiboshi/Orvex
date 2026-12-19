# Orvex RN 协作规范

## 项目边界

- 本仓库是 Orvex 的独立 React Native 实现，代码与 Git 仓库位于本地目录 `orvex_rn`（GitHub 仓库名 `Orvex`，Xcode 工程 `OrvexRN`；许可 PolyForm Strict 1.0.0，见 `LICENSE`）。独立的 Flutter 源仓库是产品理念、历史里程碑与学习笔记的来源；不得从本仓库反向修改它。
- 当前只交付 **iPhone 与 iPad**，最低系统为 **iOS/iPadOS 26**。正式版产品标识为 `dev.orvex.orvex.rn`（显示名 `Orvex`，`OrvexRN-Production` Release），开发测试版产品标识为 `dev.orvex.orvex.rn.test`（显示名 `OrvexRN Test`，`OrvexRN-Test` Test），两版可在同一真机并存且沙盒/Keychain 互不干扰（并与 Flutter 版并存）。
- 固定基线为 **React Native 0.88.1、New Architecture、VLCKit 4.x（`local_pods/VLCKit`，基于 `3d0f0fa7` 含 ASS 回退/样式覆盖/实时更新与 seek 热加载/系统画中画合成补丁）以及端侧 `WhisperCpp` / `LlamaCpp`（均为 iOS 26+ `arm64` 本地 XCFramework）**。JS 依赖使用稳定版；原生 VLCKit/Whisper/Llama 均通过 `scripts/build-*.sh` 锁定修订与补丁哈希构建。
- iOS/iPadOS 界面采用 Apple 原生 Liquid Glass API；普通半透明/模糊效果不得标作 Liquid Glass。清晰区分 React Native 页面、UIKit/SwiftUI 原生控件与播放器视图的职责。
- 小步交付可观察行为，不预建空接口、通用插件框架或大型工作流。统一知识入口见 `docs/INDEX.md`，现行行为规格与场景见 `openspec/specs/`（注：根目录 `specs/` 为 RN Codegen 组件声明，而非产品行为规格），实际架构见 `docs/ARCHITECTURE.md`，采用中的决定见 `docs/DECISIONS.md`，数据契约见 `docs/DATA_MODEL.md`，功能概览见 `docs/FEATURES.md`，进度见 `docs/ROADMAP.md`。
- 功能以旧版 Flutter 为追齐基准，UI 与交互参考 VidHub，iOS 采用真正的 Apple Liquid Glass；按阶段汇报已验证进展、待验收项、阻碍和下一步。总体方向不跳过 L 级需求的原型与技术设计审批关卡。
- 设计、跨模块实施或审查工作优先通过子智能体协同；主智能体负责协调、交叉核验与最终质量把关。S/M/L 分级规则见下文。

## 分支、分级与交付闭环

- **分支命名与隔离**：所有改动均从 `main` 切出独立分支，不直接在 `main` 堆叠未验收代码：
  - `feature/<slug>`：新功能与需求开发。**M/L 级交互原型直接放在同一 `feature/*` 分支的 `prototypes/<slug>/` 下**，不再拆成独立原型/实现双分支。
  - `bugfix/<slug>`：缺陷修复与稳定性/回归修复。
  - `chores/<slug>`：文档、流程、脚本、工具链维护与架构重构。
- **影响与风险分级（S/M/L）**：不按代码行数分级；无法确定时说明暂定等级及升级条件，未定位的崩溃不算明确低风险修改。

| 级别 | 典型范围 | 最小流程 |
| --- | --- | --- |
| S | 行为明确、低风险的局部视觉、文案或功能修改 | 目标与验收 → 实现 → 针对性验证；不强制任务文档或原型 |
| M | 沿用现有架构的多组件功能或完整小流程 | 简短方案 → 必要时原型 → 实现 → 验收；任务记录保持简短 |
| L | 整页重设计、跨模块功能、核心链路或重大架构/存储/依赖/签名变化 | 需求 → 原型 → 设计评审（关卡 A） → 技术设计 → 实施计划（关卡 B） → 实现 → 验收 |

- **L 级双关卡**：
  - **关卡 A**：用户明确批准需求范围与具体原型版本。
  - **关卡 B**：用户明确批准技术方案与分阶段实施计划后才可正式实现；重大架构选择须显式列出。
- **原型边界**：原型优先可运行、可交互，放在独立目录并用模拟数据，不改生产入口、不接真实凭据或迁移数据；覆盖 iPhone 与 iPad 尺寸、Safe Area、横竖屏与返回/手势差异。网页视觉原型不能替代 RN 可行性评估。
- **每轮自动覆盖安装（已授权常驻闭环）**：每轮代码改动通过 `make check` 后，**自动构建并覆盖安装测试版 `OrvexRN Test`（`dev.orvex.orvex.rn.test`）到当前已连接的物理设备**（`make install-device-fast` / `xcodebuild` + `devicectl`），保留“不自动启动、不清数据、不卸载”红线，随后由用户打开真机验收。
- **验收后自动合入与推送（已授权常驻闭环）**：用户明确确认真机验收通过后，自动更新任务状态为 `已完成` 及 `docs/tasks/README.md` 索引，提交剩余变更，合并回 `main` 并推送到 `origin/main`（仍严禁将凭据、私钥、本机缓存或私人媒体入库）；合入 `main` 后**自动构建并覆盖安装正式版 `Orvex`（`dev.orvex.orvex.rn`）** 到已连接的物理设备（`make install-device-release`），保留不启动/不清数据/不卸载红线。
- 每个 M/L 任务在 `docs/tasks/<id>/task.md` 维护一份主记录（模板见 `docs/tasks/TEMPLATE.md`）。状态仅用：`待设计`、`待确认`、`可开发`、`开发中`、`待验收`、`已完成`；另记当前阶段与阻碍。

## 实施要求

- 优先复用 React Native 与 Apple 标准控件。跨 RN 与原生的抽象只在真实交互需要时建立。
- 播放会话管理命令顺序、生命周期与进度；`VLCKit`（`VLCMediaPlayer`）负责媒体播放。处理播放器销毁、视图重建、旧会话回调和失败状态，避免过期事件覆盖新会话。
- 文件身份使用稳定标识，避免只依赖会因容器变化而失效的绝对路径。更改持久化格式时同步更新 `docs/DATA_MODEL.md` 并说明旧数据兼容与恢复路径。
- 保留用户已有修改。不顺手升级依赖或修改 Pods、生成代码及构建产物。
- 物理设备只使用用户自备媒体；不在真机导入生成测试素材，不清空/卸载应用数据。构建、安装成功均不等同于播放验收。

## 验证与文档规范

- 构建和清理前核对 [本地产物规则](docs/BUILD_ARTIFACTS.md)（`make disk-check`）。
- 提交前必须执行 `make check`（`typecheck` + `lint` + 全量 `npm test -- --runInBand --forceExit` + `knowledge:check` + `git diff --check`）；原生代码或依赖变更须经 `xcodebuild` 验证。
- 区分静态检查、mock/组件测试、原生契约检查、模拟器运行与真机验收，报告执行的准确命令及结果；未执行的环节明确标为 `Not Tested`。
- 实际架构、长期决策、设计规范与测试现状分别在 `docs/ARCHITECTURE.md`、`docs/DECISIONS.md`、`docs/DESIGN_SYSTEM.md`、`docs/TESTING.md` 与 `docs/verification/STATUS.md` 维护；合并回 `main` 时同步更新受影响的核心文档。
- 最终用中文说明修改、理由、实际验证和限制，并附仓库文件链接。

## 知识索引与维护约定

1. 开始任务时优先从 `docs/INDEX.md` 或 `npm run knowledge:find -- "<问题或模块词>" --limit 3` 定位关联能力、契约与流程。
2. 分别阅读现行行为规格（`openspec/specs/`）、跨层契约（`docs/knowledge/`）与实际源码；发现差异时如实区分“规格要求”“代码观察”与“待解决差异”，不互相掩盖。
3. 修改模块职责、存储键、持久化恢复政策、跨层协议或原生构建入口时，同步更新相应说明与 `docs/knowledge/manifest.json`。
4. 修改源码后运行 `npm run knowledge:impact -- --base <commit>` 识别可能受影响的条目（包括多个条目的共同入口如 `App.tsx`）。
5. 更新说明或来源后执行 `npm run knowledge:build` 与 `npm run knowledge:check`；只有在真正核对相关源码与正文差异之后才可运行 `npm run knowledge:review -- --id <id> --reason "<具体复核依据>"`。
6. 严禁把实验原型、OpenSpec `archive` 历史设计或源码字符串断言直接当作当前真实功能验收；也不得将 `build` 或 `check` 伪装成真实设备测试或人工语义复核。
