# Spec Delta

## MODIFIED Requirements

### Requirement: 原生导航壳层与工程架构护栏
系统导航与交互壳层 SHALL 由原生 `OrvexSystemTabs`、`OrvexEdgeBackView` 与按字形映射的 `OrvexSymbol` 驱动，底部标签栏包含首页、媒体库、探索、播放记录与设置五个核心入口；工程结构 MUST 遵守 `__tests__/modularArchitectureContract.test.js` 持续校验的边界：`App.tsx` 保持为协调壳层且行数严格低于 `1200` 行，所有 `ios/OrvexRN/` 下的 `.h` 头文件严禁包含 `@implementation`。

#### Scenario: 静态契约测试守护架构与头文件分离约束
- **WHEN** 运行 `make check` 对前后端及原生目录执行校验
- **THEN** `App.tsx` 行数限制及原生头文件零 `@implementation` 契约全部验证通过

#### Scenario: 切换至「探索」第五标签页并保持 Liquid Glass 与减弱透明适配
- **WHEN** 用户点击底部原生标签栏中的「探索」标签或在开启「降低透明度」后浏览该页面
- **THEN** `OrvexSystemTabs` 正常切换至探索/下载双分段视图，标签栏与顶栏行动胶囊应用原生玻璃或高对比度实色回退且列表行保持实色底面
