# Video Playback Specification

## Purpose
定义基于定制 `VLCKit 4.x` 的视频播放会话隔离、核心播控参数、iPhone 竖横屏及 iPad 宽屏既定布局、原生触控手势与 HUD 反馈、底部胶囊迷你播放器与原生系统画中画规范。

## Requirements

### Requirement: VLCKit 4.x 会话生命周期与核心播控
`OrvexVLCPlayer` SHALL 为每次媒体打开绑定独立的 `sessionId` 与递增 `viewGeneration`，丢弃来自旧播放器实例或过期会话的异步回调，并在持有对应安全书签作用域期间支持 `0.25×`–`4.0×` 倍速（默认列表含 `0.5` 到 `4.0`）、`full`/`fill`/`stretch` 画面适配及 `pause`/`next`/`listLoop`/`singleLoop` 播完策略。

#### Scenario: 切换分集时隔离旧会话回调并安全释放作用域
- **WHEN** 用户在目录或分集队列中切换至新视频
- **THEN** 旧 VLC 会话回调被 `sessionId` / `viewGeneration` 守卫丢弃，切集结束后旧文件作用域安全停止访问
- **AND** 全局偏好通过 `playerPreferenceStore` 与原生播放器双向同步

### Requirement: 双端既定播放页布局与全屏同宿主选集
播放器页面 MUST 遵循已冻结的多端排版：iPhone 竖屏呈现贴边 16:9 舞台与下方可滚动目录/分集队列；iPhone 横屏全屏采用无独立按钮玻璃边框的纯平控栏及底部横向选集缩略图栏；iPad 宽屏采用左右双栏并列展示；全屏切集 SHALL 保留在同一全屏宿主内。

#### Scenario: 全屏模式下打开选集栏并切换分集
- **WHEN** 用户在全屏播放器打开底部横向分集缩略图栏并点击另一集
- **THEN** 播放器直接在同一全屏宿主内加载目标分集，不退出全屏控制器再重新进入

### Requirement: 原生触控手势识别、保护区与亮度音量恢复
原生播放器视图 SHALL 识别左侧竖滑调节显示亮度、右侧竖滑调节 `MPVolumeView`/`AVAudioSession` 输出音量、横滑定位、两侧边缘双击快退/快进 10 秒、中间双击播放/暂停及长按临时加速与下拉锁定；关闭 `touchGestures` 后 MUST 仍保留单击切换控件显隐。

#### Scenario: 退出播放或退至后台时无损恢复系统亮度
- **WHEN** 用户通过左侧手势调高或调暗播放亮度后最小化、切后台、退出全屏或销毁播放器
- **THEN** 原生播放器自动将屏幕亮度恢复至进入播放会话前保存的原值
- **AND** 长按倍速结束或取消时恢复原先播放速率，双击误触由保护区隔离

### Requirement: 退出小窗迷你播放器与原生系统画中画
在启用 `@orvex/settings/mini-player/v1` 时，退出播放页 SHALL 将当前 `OrvexVLCPlayer` 宿主保留至底部胶囊迷你播放器 `MiniPlayerCard` 并同步退回应用；同时当 `ORVEX_NATIVE_PIP_DRAWABLE=1` 且画中画就绪时，播放器 MUST 通过 `OrvexNativePiPDrawable` 提供包含字幕合成的系统画中画。

#### Scenario: 进入与退出系统画中画返回原会话
- **WHEN** 用户点击画中画按钮或在播放中退至系统桌面
- **THEN** 视频画面与实时字幕合成进入系统画中画窗口，点击还原时回到原播放详情或全屏会话
