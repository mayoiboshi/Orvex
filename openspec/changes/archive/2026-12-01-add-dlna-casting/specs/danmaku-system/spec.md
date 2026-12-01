# Spec Delta

## MODIFIED Requirements

### Requirement: 多形态显隐联动与双端控制入口
全屏播放右下角 SHALL 提供原生 Liquid Glass 弹幕胶囊按钮（点击弹出含「基础调节 / 屏蔽过滤 / 弹幕源切换」三页的 `danmakuPanel`，长按快速开关弹幕），竖屏 `PlayerAdvancedSheet` 与全局 `Settings › 播放`（`DanmakuSettingsModal`）提供对应配置入口；当进入底部迷你播放器、系统画中画、全屏选集层、交互退场或 DLNA 投屏激活状态时，引擎 MUST 自动隐藏弹幕视图与热度曲线并暂停 `CADisplayLink`。

#### Scenario: 切换至底部迷你窗或画中画时自动暂停弹幕渲染
- **WHEN** 玩家关闭全屏/详情进入底部迷你播放条或进入系统画中画
- **THEN** `_danmakuOverlayView` 隐藏且 `CADisplayLink` 暂停以节省能耗，仅保留已加载弹幕内存状态待回到播放页立即恢复

#### Scenario: 投屏激活期间隐藏弹幕层并暂停渲染时钟
- **WHEN** 玩家在本地正在渲染弹幕时连接 DLNA 设备开始投屏
- **THEN** 本地 `_danmakuOverlayView` 与 `_danmakuHeatmapView` 自动隐藏并暂停 `CADisplayLink`，待结束投屏回到本地播放时按恢复后的进度同步恢复弹幕渲染
