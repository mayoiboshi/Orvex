# Settings and Design System Specification

## Purpose
定义 Orvex 原生设置中心七大分类导航、Orvex Glass V2 统一设计令牌与 Apple Liquid Glass 分层铁律、辅助功能减弱透明无损回退，以及跨端原生导航壳层与模块化架构护栏。

## Requirements

### Requirement: 原生分组设置中心与七大顶层分类
`NativeSettings`（`OrvexSettingsNativeComponent`）SHALL 统一驱动 iPhone 原生 UIKit Navigation Stack 分组列表与 iPad 宽屏设置布局，固定包含外观、播放（含重开策略、退出自动小窗、触控手势、播完行为、默认倍速、默认适配、字幕能力摘要与弹幕设置入口）、首页、AI 字幕（二级子页及模型管理）、媒体记录、资料匹配（自动开关、TMDB/评分源弹窗入口与失败重试）及关于（版本与开源许可）七大分类，同时兼容 JS 设置回退页。

#### Scenario: 切换全局偏好即时同步至播放器与对应页面
- **WHEN** 用户在设置中修改主题外观、减弱透明、首页继续观看或播放默认速率与播完策略
- **THEN** 各对应 Store 原子持久化并即时通知已挂载组件刷新表现

### Requirement: Orvex Glass V2 视觉令牌与 Liquid Glass 分层约束
界面视觉 SHALL 以 `src/ui/designTokens.ts` 作为浅/深色板（Light `#F2F4F8`/`#FFFFFF`/`#2F6BFF`、Dark `#07090E`/`#13161D`/`#6E9BFF`）、6 级同心圆角（`8/12/16/22/28/999`）与对齐 iOS Dynamic Type 字阶的单一真源；原生 Liquid Glass（`UIGlassEffect` / `OrvexGlassSurface`）MUST 仅用于标签栏、顶栏行动胶囊、迷你播放条、原生菜单与播放器浮层，严禁对列表内容行、作品卡片或视频画面叠加玻璃。

#### Scenario: 开启「降低透明度」或系统辅助功能时无损退火
- **WHEN** `@orvex/settings/reduce-transparency/v1` 或系统 `isReduceTransparencyEnabled` 为开启状态
- **THEN** `OrvexGlassSurfaceProvider` 同步 `surfaceElevated` 实色到原生 `opaqueColor`，所有玻璃表面切换为高对比不透明抬升面与细边框

### Requirement: 原生导航壳层与工程架构护栏
系统导航与交互壳层 SHALL 由原生 `OrvexSystemTabs`、`OrvexEdgeBackView` 与按字形映射的 `OrvexSymbol` 驱动，底部标签栏包含首页、媒体库、探索、播放记录与设置五个核心入口；工程结构 MUST 遵守 `__tests__/modularArchitectureContract.test.js` 持续校验的边界：`App.tsx` 保持为协调壳层且行数严格低于 `1200` 行，所有 `ios/OrvexRN/` 下的 `.h` 头文件严禁包含 `@implementation`。

#### Scenario: 静态契约测试守护架构与头文件分离约束
- **WHEN** 运行 `make check` 对前后端及原生目录执行校验
- **THEN** `App.tsx` 行数限制及原生头文件零 `@implementation` 契约全部验证通过

#### Scenario: 切换至「探索」第五标签页并保持 Liquid Glass 与减弱透明适配
- **WHEN** 用户点击底部原生标签栏中的「探索」标签或在开启「降低透明度」后浏览该页面
- **THEN** `OrvexSystemTabs` 正常切换至探索/下载双分段视图，标签栏与顶栏行动胶囊应用原生玻璃或高对比度实色回退且列表行保持实色底面
