# Design: 播放器 HUD、色彩对比与弹幕静态分轨设计

## Architecture Overview

1. **Zero-Overhead By Default (`Stats HUD` & `VLCAdjustFilter`)**
   - `OrvexPlaybackStatsHudEnabled()` 默认返回 `NO`。仅当开关开启、播放器可见、已加载媒体且不处于 PiP、DLNA 投屏或选集浮层期间才启动 1 Hz 采样定时器；切后台、关闭或进入 PiP/投屏立即停止计时。
   - `OrvexApplyVideoAdjustToPlayer` 在 `bypassForCompare == YES` 或配置处于中性标准档（`brightness=1.0, contrast=1.0, saturation=1.0, hue=0.0, gamma=1.0`）时显式设置 `player.adjustFilter.enabled = NO` 并调用 `resetParametersIfNeeded`，保证标准播放路径完全旁路滤镜管线。
   - 所有数值基于 `VLCMediaFilterParameter` 的 `minValue` / `maxValue` 进行安全钳位。

2. **Double-Window Performance Guard (`OrvexPlaybackPerfGuard`)**
   - 采样器每秒读取 `player.media.statistics` 累加计数（`displayedPictures`、`latePictures`、`lostPictures`），检测计数回退（媒体切换或底层重置）时自动重建基线，避免无符号减法下溢。
   - 当 3 秒滚动窗口内（耗时 ≥ 2.5s）存在标称帧率 `expectedFps >= 10` 且满足 `measuredFps < expectedFps * 0.90` 并伴随 `deltaLost > 0 || deltaLate >= 2` 时，记为 1 次退化窗口；连续 2 个窗口退化才切为 `OrvexPerfHealthDegraded`（持续掉帧）。
   - 发生暂停、缓冲、Seek 或换片时调用 `resetForDiscontinuity`，立刻清零窗口状态与连续计数，杜绝误报。

3. **Desensitized Liquid Glass HUD**
   - HUD 视图 `userInteractionEnabled = NO`，在 `attachFullscreenContent` 与 `restoreContentToHost` 中迁移并锚定在安全区左上角（位于 `_controlsContainer` 之上，保持 `_danmakuOverlayView` 严格夹在 `_videoView` 与 `_controlsContainer` 之间）。
   - 快照只提取编码/分辨率/HDR/帧率/屏幕刷新率/码率/丢帧/热状态等脱敏指标，绝不记录或显示媒体路径、URL、片名与弹幕正文。

4. **Deterministic Static Danmaku Layout & Cancellation/Retry**
   - `OrvexDanmakuOverlayView` 通过 C++ `std::vector<OrvexDanmakuScheduledSlot>` 对排序后的 `_filteredComments` 一次性预计算轨道与 `maxEndTimeSoFar` 前缀最大值：
     - 快速确定性宽度估算（CJK 全角 `1.0 * fontSize`、ASCII `0.58 * fontSize` + 横向边距 `10pt`）确保万级弹幕毫秒级完成排布而不阻塞主线程；
     - 当 `c.mode == OrvexDanmakuModeBottom && _prefs.bottomToScroll` 时路由至滚动轨道；
     - 滚动追及严格校验头尾间距 `>= 20pt` 与不追尾条件；渲染帧仅用 `std::upper_bound` 二分定位 `startTime <= t` 并回溯活跃槽位，层实例与槽位一一绑定，彻底消除 Seek 前后跳行；
     - `OrvexDanmakuService` 跟踪在途 `NSURLSessionDataTask`，切集/换源时 `cancelActiveRequests` 即刻中止旧请求；仅在超时/连接丢失/网关 502-504 且未被取消时等待 1 秒单次自动重试，对 401/403/404/429 及空结果零重试。
