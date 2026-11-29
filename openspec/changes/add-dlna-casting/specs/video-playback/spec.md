# Spec Delta

## ADDED Requirements

### Requirement: 投屏期间播放器状态同步与本地续播恢复
当播放器激活 DLNA 投屏时，原生播放器 SHALL 记录当前本地位置、暂停本地 `VLCMediaPlayer` 解码与音频输出并由远端轮询进度持续驱动 `miniPlaybackStore` 与 5 秒节流播放历史检查点；当用户结束投屏或电视异常断连时，播放器 MUST 将最近已知的远端 `positionMs` 精准回写至本地媒体并恢复本地控栏状态。

#### Scenario: 投屏中途结束并精确从远端进度无缝恢复本地播放
- **WHEN** 用户先在电视上投屏观看至第 12 分 30 秒，随后点击结束投屏
- **THEN** 本地播放器退出遥控态覆层，自动 seek 至约 12 分 30 秒处衔接续播或保持可立即播放状态

#### Scenario: 投屏过程中持续记录播放历史进度
- **WHEN** 电视持续推进播放位置超过 5 秒或暂停、切集
- **THEN** `PlaybackEvent` 携带当前会话 ID 与远端进度上报至 JS 层，确保历史列表与继续观看准确反映大屏观看进度

## MODIFIED Requirements

### Requirement: 退出小窗迷你播放器与原生系统画中画
在启用 `@orvex/settings/mini-player/v1` 时，退出播放页 SHALL 将当前 `OrvexVLCPlayer` 宿主保留至底部胶囊迷你播放器 `MiniPlayerCard` 并同步退回应用；同时在非投屏状态下，当 `ORVEX_NATIVE_PIP_DRAWABLE=1` 且画中画就绪时，播放器 MUST 通过 `OrvexNativePiPDrawable` 提供包含字幕合成的系统画中画，而在 DLNA 投屏激活期间系统画中画 MUST 保持禁用，胶囊迷你窗则呈现投屏目标设备与远端控制态。

#### Scenario: 进入与退出系统画中画返回原会话
- **WHEN** 用户点击画中画按钮或在播放中退至系统桌面
- **THEN** 视频画面与实时字幕合成进入系统画中画窗口，点击还原时回到原播放详情或全屏会话

#### Scenario: 投屏期间禁用系统画中画并在迷你窗展示投屏状态
- **WHEN** 当前视频正在通过 DLNA 投屏时用户退出播放页收起至底部胶囊迷你播放器
- **THEN** 原生系统画中画入口在投屏期间隐藏或禁用，迷你播放卡片状态栏显示投屏目标设备名与实时进度并支持暂停与返回遥控页
