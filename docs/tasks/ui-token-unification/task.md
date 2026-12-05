# ui-token-unification：iOS UI 风格统一（令牌收敛与弹窗 Chrome 规范化）

- 等级及依据：M（沿用 Orvex Glass V2 现有架构与分层规范，跨模块收敛圆角、字阶、语义色板与弹窗样式；不改信息架构与原生玻璃分层；若需改造导航结构或新增原生玻璃组件则升级为 L 并走双关卡）
- 状态：待验收
- 当前阶段：Acceptance（B0–B5 均已完成，待双端真机视觉验收后合入 `main`）
- 工作树/分支/基线：`/Users/wanzhenyu/AntiGravityProjects/orvex_rn-ui-unification` / `chores/ui-token-unification`（基于 `main` `9e0ed72`）
- 负责人及并发占用：主智能体；与 `feature/emby-jellyfin-library` 主工作区通过独立 worktree 隔离
- 阻碍：无
- 下一步：用户在 iPhone 与 iPad 真机验收浅/深色、降低透明度、大字体、各弹窗与横竖屏表现；确认后合入 `main`

## 需求与验收标准

沿用 [DESIGN_SYSTEM.md](../../DESIGN_SYSTEM.md) 与 [designTokens.ts](../../../src/ui/designTokens.ts) 基准，消除绕开设计令牌的硬编码样式，并统一 8 个 `pageSheet` 弹窗的内容 Chrome：

| # | 目标 | 可验证标准 |
|---|---|---|
| G1 | 圆角只用 6 级令牌 + 具名微圆角 | `src/` 非测试代码中 `borderRadius: <数字>` 仅允许使用 `orvexRadius`（含仅限进度条/滑块轨/小指示点的 `hair: 2` 与 `tick: 4`） |
| G2 | 字号走 Dynamic Type 字阶 | 消除 `12.5 / 13.5 / 9 / 10` 等非字阶字号；`fontSize` 字面量清零（播放器弹幕/字幕渲染除外） |
| G3 | 颜色走语义色板 | `styles.ts`、`WorkDetailScreen`、`homeStyles`、`AnimeMetadataSheet` 的十六进制/rgba 迁入 `OrvexPalette` |
| G4 | 弹窗内容样式统一 | 8 个 `pageSheet` 弹窗共用 `SheetChrome` 页眉 + 分组列表 + 主/次按钮原语 |
| G5 | 防回退 | ESLint `no-restricted-syntax` 规则禁止新增硬编码圆角/字号/颜色 |

非目标：不改信息架构、不改播放器横屏 V2 控件栏、不升级依赖；原生 SwiftUI `Button` 与 `Pressable` 混用问题在 B1–B3 期间只记录不改，最后整理清单交用户决策。

## 令牌收敛映射规则

- **圆角**：`20 → l (22)`、`24 → l (22)`（浮层容器 `xl (28)`）、`18 → m (16)`、`9/6 → xs (8)`、`1/1.5/2/3/4 → hair (2) / tick (4)`（仅限进度条/滑块轨/小指示点）；成对检查嵌套同心圆角（内圆角 = 外圆角 − 内边距）。
- **字号与字重**：`14 / 13.5 → footnote (13)`（默认）或 `subhead (15)`、`12.5 → caption (12)`、`10 / 9 → caption2 (11)`、`30 → title1 (28)`；消除 `'800'` 字重。
- **语义色板补充**：新增 `border`（Light `rgba(100,120,155,0.18)` / Dark `rgba(135,152,182,0.28)`）、`fillSecondary`（Light `rgba(20,30,60,0.08)` / Dark `rgba(255,255,255,0.08)`）、`onMedia`（`#FFFFFF`）、`mediaScrim`（`rgba(0,0,0,0.42)`）。

## 分阶段实施计划

- [x] **B0**：补全 `designTokens.ts`、`designTokens.test.ts` 与 `DESIGN_SYSTEM.md`（`make check` 106/584 通过）
- [x] **B1**：迁移 `src/ui/styles.ts`、`mediaComponents.tsx`、`MediaRow.tsx`、`LibraryWorkArtwork.tsx`（`styles.ts` 硬编码圆角/字号归零，仅保留视频纯黑 `#000000` 与 `borderRadius: 0`；`make check` 106/584 通过）
- [x] **B2**：在 `V2Chrome.tsx` 新增 `SheetHeaderV2` 与 `SheetButtonV2` 原语并统一 8 个 `pageSheet` 弹窗（8 个弹窗硬编码圆角/字号/UI 色清零；`make check` 106/584 通过）
- [x] **B3**：迁移 `WorkDetailScreen`、`ExploreDownloadsScreen`、`homeStyles`、`HistoryScreen`（4 个文件 UI 硬编码清零，仅保留评分品牌色与渐变；`make check` 106/584 通过）
- [x] **B4**：收敛小组件（`ImportToast`、`*Menu`、fallback、`MetadataSettingsControls`、`V2Chrome`、`libraryGeometry` 硬编码清零）
- [x] **B5**：配置 `.eslintrc.js` `no-restricted-syntax` 防回退规则（豁免 `*.test.*`、`designTokens.ts`、`diagnostics/`、`player/`）并汇总控件混用清单

## 原生 SwiftUI Button 与 Pressable 混用核对清单（仅记录，未改动）

1. **原生 SwiftUI 菜单/按钮层（`@expo/ui/swift-ui`）**：共 6 个 iOS 专用组件（[HomeCustomizeMenu.ios.tsx](../../../src/ui/HomeCustomizeMenu.ios.tsx)、[HomeGlassButton.ios.tsx](../../../src/ui/HomeGlassButton.ios.tsx)、[LibraryImportMenu.ios.tsx](../../../src/ui/LibraryImportMenu.ios.tsx)、[LibraryOptionsMenu.ios.tsx](../../../src/ui/LibraryOptionsMenu.ios.tsx)、[LibrarySortControl.ios.tsx](../../../src/ui/LibrarySortControl.ios.tsx)、[SettingsOptionMenu.ios.tsx](../../../src/ui/SettingsOptionMenu.ios.tsx)），均属于顶部导航操作或系统菜单触发器，符合 Liquid Glass 分层铁律。
2. **RN `Pressable` 交互层**：
   - 内容/表单/列表交互（`ExploreDownloadsScreen` 14 处、`RemoteBackendsModal` 10 处、`WorkDetailScreen` 7 处、`AnimeMetadataSheet` 7 处、`DanmakuSettingsModal` 7 处、`HomePage` 4 处、`MediaRow` 3 处、`V2Chrome` 分段/芯片/列表行 7 处）保持实色容器 + `Pressable`，符合“内容层保持实色与高对比”。
   - **待确认项（跨层观感差异）**：`TopActionCapsule`（`V2Chrome.tsx`）和 `MediaRow` 尾部 `OrvexGlassSurface` 按钮使用 `Pressable + OrvexGlassSurface` 叠加自绘按压，而相邻顶栏菜单按钮（`LibraryImportMenu.ios.tsx`、`HomeCustomizeMenu.ios.tsx`）使用 SwiftUI `Menu / Button`，在按压反馈与系统菜单展开动画上存在差异；后续如需统一为纯 SwiftUI 胶囊或统一按压态，可单开任务评估。

## 验收与交接

| 标准/场景 | 环境与版本 | 准确命令/操作 | 通过/失败/未验证 | 截图或报告链接 |
| --- | --- | --- | --- | --- |
| B0 静态与单测 | macOS worktree (`chores/ui-token-unification`) | `make check` | 通过（typecheck、lint、106 suites / 584 tests、knowledge:check、git diff --check） | — |
| B0 知识库影响检查 | macOS worktree | `npm run knowledge:impact -- --base main` | 通过（命中 `capability.settings-and-design-system`，状态 `needs-review`） | — |
| B1 静态与单测 | macOS worktree (`chores/ui-token-unification`) | `make check` | 通过（typecheck、lint、106 suites / 584 tests、knowledge:check、git diff --check） | — |
| B2 静态与单测 | macOS worktree (`chores/ui-token-unification`) | `make check` | 通过（typecheck、lint、106 suites / 584 tests、knowledge:check、git diff --check） | — |
| B3 静态与单测 | macOS worktree (`chores/ui-token-unification`) | `make check` | 通过（typecheck、lint、106 suites / 584 tests、knowledge:check、git diff --check） | — |
| B4+B5 静态、ESLint 防回退与单测 | macOS worktree (`chores/ui-token-unification`) | `make check` | 通过（`typecheck`、`lint` 含 `no-restricted-syntax`、106 suites / 584 tests、`knowledge:check`、`git diff --check`） | — |
| 双端真机视觉验收 | iOS 26 iPhone & iPad | 浅/深色 × 降低透明度 × 大字体 × 横竖屏 | 未验证 | — |
