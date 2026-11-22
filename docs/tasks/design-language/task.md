# DESIGN-LANGUAGE-V2：全应用设计语言统一与 Liquid Glass 落地

- 等级及依据：L；跨首页、媒体库、作品详情、播放记录、设置（非原生回退/弹窗）、迷你播放器与通用菜单/Sheet 的全局视觉令牌与组件边界统一；不改播放引擎、不改播放器页面布局、不改存储 schema。
- 状态：待验收
- 当前阶段：Acceptance
- 工作树/分支/基线：原型保留于 `prototype/design-language-v2`（`cf37d3e`）；实现分支 `implementation/design-language-v2`（基于 `803cf5e`，含 P0–P3 独立提交）。
- 负责人及并发占用：当前会话；未触碰主分支及既有工作树。
- 阻碍：无（iPad Pro 2022 与 iPhone 17 Pro Max 均已安装 `OrvexRN-Test` 待用户打开验收）。
- 下一步：用户在 **iPhone 17 Pro Max** 和 **iPad Pro 2022** 打开 **OrvexRN** 验收设计语言（浅/深色、Liquid Glass、降低透明度、迷你播放器与保留的播放器布局）。

## 需求与验收标准

### 现状问题（代码审计依据）
- **圆角与字阶碎片化**：`src/ui/styles.ts`、`src/home/homeStyles.ts` 与 `App.tsx` 并存 10+ 种圆角（`8/12/13/14/16/17/18/20/22/24/28`）和 14 种离散字号（`9–30pt`）。
- **内容层滥用玻璃**：`HomePage.tsx`（HOME-V1.1）与 `NativeSettings` 已采用实色内容层，但 `App.tsx` 中的 `MediaRow`（每条媒体/历史行均叠了 `OrvexGlassSurface`）、`WorkDetailPage` 摘要卡、媒体库/历史空态卡仍在使用 `GlassCard` / `OrvexGlassSurface`，造成页面间视觉语言割裂。
- **页头与导航骨架不统一**：四个根页面的标题区高度、右上角玻璃操作胶囊形态、底部标签栏与迷你播放器衔接缺少统一约束。

### 目标与明确边界
- **统一范围**：首页、媒体库（作品/文件夹）、作品详情、播放记录、设置（保持 iOS 原生分组，统一回退页与弹窗）、迷你播放器（标签栏上方胶囊配件）、导入/排序/更多菜单、Bangumi 匹配 Sheet。
- **明确保留不变（用户 2026-11-22 指示）**：播放器页面布局保持现有 OrvexRN 实现不变（iPhone 竖屏 `portrait-player` V1、横屏 `player-reference-v2` + 底部横向选集栏 `landscape-episode-picker`、锚定字幕浮层 `subtitle-popover-v2`、iPad 宽屏双栏）。不改 `RCTOrvexVLCPlayer` 布局、不改 `PlayerFolderBrowser` 结构及 `orvex-glass-playlist-search/filter` 诊断标识。
- **平台与材质**：仅交付 iOS/iPadOS 26+；所有玻璃继续使用 Apple 原生 `UIGlassEffect`（`OrvexGlassSurface`）与 SwiftUI `glassEffect` / 系统控件（`@expo/ui/swift-ui`、`OrvexSystemTabs`、`OrvexSettings`、`OrvexSymbol`），不用普通半透明/模糊冒充；「降低透明度」下所有玻璃无损回退为高对比不透明抬升面。
- **非目标**：不新增第三方 UI/主题库或依赖，不升级 RN/Expo/MobileVLCKit，不改动 AsyncStorage schema 或文件授权逻辑，不涉及 Android/桌面。

## 原型与设计评审

- 隔离原型目录：`prototypes/design-language-v2/`（`index.html`、`styles.css`、`data.js`、`screens.js`、`player.js`、`app.js`），离线虚构数据。
- 原型已根据反馈回对齐现有播放器布局；JS 语法检查全部通过。
- 网页 `backdrop-filter` 仅用于原型示意，不替代 iOS 26 模拟器/真机真实 Liquid Glass 验收。

## 批准记录

| 关卡 | 状态 | 日期与用户消息引用/原话 | 明确批准的版本、范围及未决项 |
| --- | --- | --- | --- |
| A：需求与原型 | 已确认 | 2026-11-22 用户：“播放器页面我比较喜欢现在的布局，保留一下” → “比较满意，可以继续，编写一轮完成该需求的技术方案” | 批准 Orvex Glass V2 原型的视觉语言与页面骨架（首页/媒体库/作品详情/播放记录/设置/迷你播放器/Sheet），并明确保留现有播放器页面布局不变。 |
| B：技术设计与实施计划 | 已确认 | 2026-11-22 用户：“确认” | 批准技术方案及 P0–P3 分阶段实施计划；零新增依赖、不改播放器布局与存储 schema。 |

---

## 技术设计

### 1. 架构原则与零新增依赖
- **不引入新依赖**：复用现有 RN 0.88.1、Fabric 原生组件（`OrvexGlassSurface`、`OrvexSystemTabs`、`OrvexSettings`、`OrvexSymbol`、`OrvexEdgeBackView`、`OrvexThumbnail`）以及已锁定的 `@expo/ui` 58.0.28（SwiftUI Button / Menu）。
- **不引入通用动画/主题框架**：只建立一个极简、零运行时开销的纯 TS 令牌模块 `src/ui/designTokens.ts` 和少量可组合展示原语，遵循 `DESIGN_SYSTEM.md` 边界。
- **不触碰核心播放与存储链路**：`OrvexVLCPlayer`、`libraryState`/`folderLibrary`/`fileReferenceStore`、`metadataController`、`subtitleDirectoryController` 及所有持久化 key 均零改动。

### 2. 设计令牌层（新增 `src/ui/designTokens.ts`）

将分散在 `App.tsx`、`src/ui/styles.ts`、`src/home/homeStyles.ts` 和 `src/native/OrvexGlassSurface.tsx` 的硬编码值收敛为单一真源：

| 类别 | 令牌 | Light | Dark | 说明 |
| --- | --- | --- | --- | --- |
| 背景画布 | `canvas` | `#F2F4F8` | `#07090E` | 替换原 `#EEF2F7` / `#0B0E15` |
| 内容实色面 | `surface` | `#FFFFFF` | `#13161D` | 列表分组、卡片、空态容器 |
| 抬升/回退面 | `surfaceElevated` | `#FFFFFF` | `#1E222C` | 同步传入 `OrvexGlassSurfaceProvider.opaqueColor` |
| 文字层级 | `label` / `labelSecondary` / `labelTertiary` | `#0D1220` / `rgba(40,48,66,0.68)` / `rgba(40,48,66,0.42)` | `#F3F5FA` / `rgba(225,232,245,0.62)` / `rgba(225,232,245,0.36)` | 统一对比度 |
| 分割线 / 填充 | `separator` / `fill` | `rgba(30,40,60,0.10)` / `rgba(120,130,150,0.14)` | `rgba(255,255,255,0.09)` / `rgba(140,150,175,0.16)` | 替代各处散落 rgba |
| 语义色 | `accent` / `accentSoft` / `onAccent` / `danger` | `#2F6BFF` / `rgba(47,107,255,0.12)` / `#FFFFFF` / `#E5484D` | `#6E9BFF` / `rgba(110,155,255,0.16)` / `#06102A` / `#FF6369` | 同步传入 `OrvexSystemTabs.tintHex` 与 `NativeSettings.accent` |
| 同心圆角 | `radius` | `xs: 8, s: 12, m: 16, l: 22, xl: 28, capsule: 999` | 同左 | 替换所有 `13/14/17/18/20/24` 散落值 |
| 字阶 | `type` | `largeTitle: 34, title1: 28, title2: 22, title3: 20, headline: 17, body: 17, callout: 16, subhead: 15, footnote: 13, caption: 12` | 同左 | 对齐 iOS Dynamic Type，保留 `allowFontScaling` |
| 间距 | `space` | `1: 4, 2: 8, 3: 12, 4: 16, 5: 20, 6: 24, 8: 32` | 同左 | 4pt 网格，页边距 compact `20` / wide `32` |

### 3. 原生与 RN 组件边界映射

| 视觉元素 | 实现方式（iOS 26） | 变更幅度 | 降低透明度回退 |
| --- | --- | --- | --- |
| **内容容器**（列表分组、海报卡、空态卡、作品简介、媒体来源行） | 新增纯 RN `SurfaceCard` / `GroupedList`（实色 `surface` + `radius.l` + 极细 `separator`），**移除**内容层上的 `GlassCard` / `OrvexGlassSurface` | 中（收敛 `MediaRow`、`WorkDetailPage`、空态卡） | 本身即实色，天然高对比 |
| **根页顶栏 + 操作胶囊** | 新增轻量 `PageHeader`（统一 `largeTitle` + 副标题）与 `GlassActionCapsule`（复用 `OrvexGlassSurface` + `@expo/ui` Menu/Button，固定 44pt 触控目标） | 中（统一首页/媒体库/播放记录/作品详情顶栏） | `OrvexGlassSurface` 自动切 `surfaceElevated` |
| **底部标签栏** | 继续复用 `OrvexSystemTabs`（`UITabBarController` 原生 Liquid Glass），同步新 `tintHex`；iPad 宽屏顶部胶囊栏同步 `radius.capsule` 与新令牌 | 极小（仅传新 token，不改 `NativeComponents.mm` 标签控制器结构） | 系统原生自动处理 |
| **迷你播放器（标签栏配件）** | 调整 `MiniPlayerCard` 形态：胶囊圆角（`radius.capsule`）+ 圆形缩略图 + 底部细进度线 + 紧贴 `OrvexSystemTabs` 上方，保留外层 `OrvexGlassSurface`；**完全保留**既有 `playPause` / `expand` / `close` 与 D7 隐藏宿主机制 | 小（纯样式与布局调整，不动会话逻辑） | `OrvexGlassSurface` 自动切 `surfaceElevated` + 1px 描边 |
| **菜单与弹窗 Sheet** | 导入/排序/更多继续使用 `@expo/ui` SwiftUI `Menu`；`AnimeMetadataSheet` 与 `HomeCustomizationSheet` 统一 `radius.xl`、grabber 与 `SurfaceCard` 分组样式 | 小 | 实色抬升面 |
| **设置页** | iOS 继续复用 `NativeSettings`（`OrvexSettings` 原生分组），同步 `accent`；非原生回退 `SettingsGroup` 从 `GlassCard` 改为 `SurfaceCard` | 极小 | 原生自动处理 |
| **播放器页面** | **保留现有布局不变**：`PlayerPage`、`PlayerFolderBrowser`、`RCTOrvexVLCPlayer` 均不改布局，仅自然继承更新后的 `accent` / `canvas`（若发现播放器内对比度受影响则保留原值） | 零布局改动 | 保持现有行为 |

### 4. 原生层改动评估（重要决定）
- **本轮不修改 `ios/OrvexRN/NativeComponents.mm` 的播放器与标签栏逻辑**，仅检查 `OrvexGlassSurfaceProvider` 传入的 `opaqueColor` 是否已足够覆盖降透明回退。
- **是否需要扩展 `OrvexGlassSurface` 支持 `tinted` 原生材质？**
  - 当前主 CTA（如首页「继续播放」、作品详情「播放第 1 集」）在 iOS 上已有 `HomeGlassButton.ios.tsx`（`@expo/ui` SwiftUI `Button` 的 `buttonStyle('glass')` + `tint`）。可直接复用或封装为 `GlassPrimaryButton`（iOS 用 SwiftUI `glass` + `tint`，降透明时切 `borderedProminent`），**无需修改 Objective-C++ 原生组件或重新跑 Fabric codegen**，大幅降低原生编译与回归风险。

### 5. 兼容性、测试与风险控制
- **测试 ID 与无障碍兼容**：保留所有现有 `testID`（如 `home-hero`、`native-bottom-tab-bar`、`mini-player-card`、`portrait-current-media`、`orvex-glass-playlist-search/filter` 等），避免破坏既有 71 个 Jest 套件和 `OrvexRNUITests`。
- **已知风险与对策**：
  1. `App.tsx` 体积较大（4643 行）：通过先抽 `src/ui/designTokens.ts` 和轻量 `src/ui/surfaces.tsx`（`SurfaceCard`、`PageHeader`、`GlassActionCapsule`），分页面小步替换，不做大爆炸重写。
  2. 移除 `MediaRow` 的 `OrvexGlassSurface` 后，某些旧单测若断言了 `MediaRow` 内部的玻璃视图数量，需在对应阶段核对并更新预期（保留测试意图，不删覆盖）。
  3. 动态字体（Dynamic Type）与 iPad 分屏宽度变化：继续沿用现有 `width` 断点与 `minHeight: 44`，不写死单行高度截断标题。
  4. 本机尚未跑 `npm ci` / `pod install`：实施前在阶段 0 先验证现有 `typecheck` 与 Jest 基线全绿。

---

## 分阶段实施计划

每阶段独立本地提交、独立验证；任一阶段出现回归可单独回退，不阻塞现有稳定功能。

- [x] **P0：基线检查与设计令牌建立**（提交 `223f0a4`）
  - **范围**：安装锁定 JS 依赖（`npm ci`），跑基线 `typecheck` + `jest`；新增 `src/ui/designTokens.ts` 与轻量基础组件 `src/ui/surfaces.tsx`（`SurfaceCard`、`PageHeader`、`GlassActionCapsule`），更新 `OrvexGlassSurfaceProvider` 的 `opaqueColor`。
  - **验证**：`npm run typecheck`、`eslint` 0 errors、新增 `designTokens.test.ts` & `surfaces.test.tsx` + `OrvexGlassSurface.test.tsx` 全绿。

- [x] **P1：根页骨架统一（首页 + 迷你播放器 + 标签栏配色）**（提交 `8da253d`）
  - **范围**：将 `HomePage.tsx`、`homeStyles.ts`、`HomeCustomizationSheet.tsx`、`MiniPlayerCard` 与根容器画布/`OrvexSystemTabs` 切到统一令牌；`MiniPlayerCard` 改为胶囊配件形态（保留 D7 会话逻辑与所有 `testID`）。
  - **验证**：`typecheck`、`HomePage.test.tsx`、`HomeCustomizationSheet.test.tsx`、`HomeGlassButton.test.tsx`、`OrvexSystemTabs.test.tsx`、`App.test.tsx`（5 suites / 66 tests）通过。

- [x] **P2：媒体库、作品详情与播放记录去“脏玻璃”统一**（提交 `e6c6d37`）
  - **范围**：`LibraryPage`、`WorkDetailPage`、`HistoryPage`、`MediaRow`、`AnimeMetadataSheet` 与空态卡统一采用实色 `SurfaceCard`（移除 `MediaRow` 及内容卡上的 `OrvexGlassSurface`，消除父子叠玻璃），对齐 6 级同心圆角与字阶。
  - **验证**：`typecheck`、`App.test.tsx`、`metadataUi.test.tsx`、`Library*.test.tsx`、`mediaComponents.test.tsx`（6 suites / 63 tests）通过。

- [x] **P3：设置页对齐、播放器零回归核查与整体验收准备**（本提交）
  - **范围**：`NativeSettings` 自动继承新 `accent`，非原生回退 `SettingsGroup` 切换为 `SurfaceCard`；核验 `PlayerPage` 与 `PlayerFolderBrowser` 布局及诊断标识未受改动。
  - **验证**：`npm run typecheck`、`npm run lint`（0 errors）、`git diff --check`、全量 Jest 78/83 suites（463/471 tests）通过；剩余 5 个失败为基线 `803cf5e` 上既有 `NativeComponents.mm` 原生源码契约测试（本次未改动 `NativeComponents.mm`）。

## 验收与交接

| 标准/场景 | 环境与版本 | 准确命令/操作 | 通过/失败/未验证 | 截图或报告链接 |
| --- | --- | --- | --- | --- |
| 原型 JS 语法检查 | 本机 Node 26.13.1 | `for f in prototypes/design-language-v2/*.js; do node --check "$f"; done` | 通过 | `prototypes/design-language-v2/index.html` |
| TypeScript 类型检查 | Node 26.13.1 / TS 6.0.3 | `npm run typecheck` | 通过（0 errors） | — |
| ESLint 检查 | ESLint 8.57.1 | `npm run lint` | 通过（0 errors） | — |
| 全量 Jest 单元与组件回归 | Jest 29.6.3 | `npm test -- --runInBand --forceExit` | 78/83 通过（463/471）；新增与全部 JS/UI 套件 100% 通过，5 个失败为基线 `803cf5e` 既有原生契约失败 | — |
| MobileVLCKit 源码构建 | Mac / Xcode 27.2 | `bash scripts/build-mobilevlckit-ass-fallback.sh` | 通过（arm64 XCFramework，SHA256 `9957596f...`） | — |
| iOS 真机构建与安装（Test） | iPad Pro 2022 (`00008112-001E68A9112A201E`) & iPhone 17 Pro Max (`00008150-001A1C441E38401C`) | `xcodebuild ... -scheme OrvexRN-Test -configuration Test` + `xcrun devicectl device install app` | 已构建并安装到两台真机（`dev.orvex.orvex.rn`） | — |
| 真机 Liquid Glass 观感、触控与降透明 | iPad Pro 2022 / iPhone 17 Pro Max | 用户打开应用验收 | 未验证（待用户真机打开验收） | — |
