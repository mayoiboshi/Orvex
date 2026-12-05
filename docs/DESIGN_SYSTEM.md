# Orvex RN 设计规范（Orvex Glass V2）

更新日期：2026-11-26。本规范已随 `design-language-v2` 合入 `main` 并完成双真机验收，现行视觉令牌单一真源位于 [designTokens.ts](../src/ui/designTokens.ts)，基础容器与 V2 Chrome 原语位于 [surfaces.tsx](../src/ui/surfaces.tsx) 与 [V2Chrome.tsx](../src/ui/V2Chrome.tsx)（`PageHeaderV2`、`TopActionCapsule`、`SegmentedControlV2`、`FilterChipV2`、`GroupedListV2`）；原生玻璃组件 [OrvexGlassSurface.tsx](../src/native/OrvexGlassSurface.tsx) 支持 `dark` 浅/深着色契约。

## Liquid Glass 分层铁律

- iOS/iPadOS 26+ 使用 UIKit/SwiftUI 系统组件和 `UIGlassEffect` / SwiftUI `glassEffect`（`@expo/ui/swift-ui`、`OrvexGlassSurface`、`OrvexSystemTabs`、`OrvexSettings`）。
- **导航与操作浮层才用玻璃**：系统底部/顶部标签栏、迷你播放器配件、顶栏操作胶囊（`GlassActionCapsule`）、原生菜单、播放器视频浮控。
- **内容层保持实色与高对比**：媒体列表行（`MediaRow`）、作品卡片、空态卡、设置分组使用实色 `SurfaceCard`（`surface`），禁止父子重复叠加玻璃，不给海报和视频画面加玻璃遮罩。
- **降低透明度无损回退**：`OrvexGlassSurfaceProvider` 同步 `surfaceElevated` 到原生 `opaqueColor`；开启「降低透明度」或系统辅助功能时，所有玻璃层回退为高对比不透明抬升面与极细边框。

## 设计令牌基准（`src/ui/designTokens.ts`）

- **语义色板**：
  - Light：`canvas #F2F4F8` · `surface #FFFFFF` · `surfaceElevated #FFFFFF` · `label #0D1220` · `accent #2F6BFF` · `danger #E5484D` · `border rgba(100,120,155,0.18)` · `fillSecondary rgba(20,30,60,0.08)`
  - Dark：`canvas #07090E` · `surface #13161D` · `surfaceElevated #1E222C` · `label #F3F5FA` · `accent #6E9BFF` · `danger #FF6369` · `border rgba(135,152,182,0.28)` · `fillSecondary rgba(255,255,255,0.08)`
  - 媒体叠加固定色（不随主题变化）：`onMedia #FFFFFF` · `mediaScrim rgba(0,0,0,0.42)`
- **6 级同心圆角**：`xs: 8` · `s: 12` · `m: 16` · `l: 22` · `xl: 28` · `capsule: 999`（内圆角 = 外圆角 - 内边距）；另有仅限进度条、滑块轨道与小指示点的微圆角令牌 `hair: 2` 与 `tick: 4`。
- **字阶与间距**：对齐 iOS Dynamic Type（`largeTitle 34` ~ `caption2 11`，保留 `allowFontScaling`）；间距采用 4pt 网格（`4/8/12/16/20/24/32`），页边距 compact `20` / wide `32`。

## iPhone 与 iPad

- iPhone 优先单手触控、底部浮动原生标签栏、标签栏上方胶囊迷你播放器；播放器保留既有竖屏 V1（贴边 16:9 舞台 + 下方目录队列）与横屏 V2（无独立按钮玻璃的纯平控件栏防止 iOS 26 闪烁 + 底部缩略图选集栏 + 暗色质感统一二层菜单卡片）。
- iPad 使用顶部悬浮标签栏、宽松的多列网格与左右分栏播放页，按实际窗口宽度适配而不写死固定尺寸。

## 视觉验收

- 在 iOS 26 iPhone 与 iPad 上检查浅/深系统外观、降低透明度、大字体、横竖屏与可读性；网页原型（`prototypes/design-language-v2/`）仅作交互演示，不替代真机原生玻璃验收。
