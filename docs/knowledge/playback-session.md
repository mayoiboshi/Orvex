# 跨层契约：播放会话、代次、命令与生命周期（`contract.playback-session`）

本页梳理播放器在 `App.tsx`、`PlayerScreen.tsx`、`specs/OrvexVLCPlayerNativeComponent.ts` 与 `ios/OrvexRN/Player/RCTOrvexVLCPlayer*.mm` 之间的会话归属与状态所有权；行为要求见 [video-playback spec](../../openspec/specs/video-playback/spec.md)、[subtitle-system spec](../../openspec/specs/subtitle-system/spec.md) 与 [ai-subtitles spec](../../openspec/specs/ai-subtitles/spec.md)。

## 1. 四级隔离令牌与防串台守卫

| 令牌 | 产生与递增方 | 携带链路 | 过期处理规则 |
| --- | --- | --- | --- |
| `sessionId` | JS 播放请求建立（`App.tsx`） | Prop `sessionId` → 原生 `_sessionId` → 事件 `PlaybackEvent.sessionId` / 命令 JSON | 会话切换、关闭或不同会话异步回调到达时直接丢弃 |
| `viewGeneration` | 原生 `RCTOrvexVLCPlayer` 每次开片递增 `_viewGeneration` | `tracksJson` / `PlaybackEvent.generation` → JS 命令携带 `generation` | 与当前 `_viewGeneration` 不一致的队列点击、亮度/音量滑块、字幕/AI 回调不得修改状态 |
| `requestId` | JS 每次 `applyControlCommand` 单调递增 | `controlCommand` JSON (`sessionId` + `generation` + `requestId`) → `controlApplied`/`controlFailed` | `requestNumber <= _lastControlRequestId` 直接丢弃；滑动预览按控制类型合并后确认 |
| `track token` | `OrvexModernProductionTracks`（`ORVEX_MODERN_PRODUCTION_MEDIA_PARSE=1`） | 原生 `selectTextTracks:` / `audioTracks` → `tracksJson` 回传 JS | 切集打开新媒体时先清空旧轨道快照与 `ready` 状态，待新媒体实际 ready 后才恢复字幕/延迟 |

## 2. 状态所有权矩阵

| 状态 | 权威所有者 | 消费 / 同步方式 | 清理边界 |
| --- | --- | --- | --- |
| 播放速率 `rate` 与画面 `fit` | `playerPreferenceStore`（全局单点外部 store）+ VLC 实际回读确认 | 原生应用成功并回读相符后才广播 `controlApplied` 更新持久化偏好 | 临时长按倍速不覆盖用户持久 `preferredRate` |
| 运行期高频时间轴（毫秒） | `VLCMediaPlayer` 事件 → `miniPlaybackStore`（外部 store） | `MiniPlayerCard` 订阅 `useMiniPlaybackFrame` 避免触发 `App` 根重渲染 | 5 秒节流 + 暂停/EOF/后台/退出立即写入 `@orvex/library/v1` |
| 系统音量与屏幕亮度 | 原生宿主 `MPVolumeView` + `AVAudioSession.outputVolume` KVO；`UIScreen.brightness` | 模拟器不可用时不伪装；仅提交预览，不覆盖应用设置 | 进入播放保存 `_originalBrightness`；最小化/后台/全屏退出/销毁时无损恢复 |
| 宿主展示呈现（内联 / 全屏 / 迷你窗 / PiP） | 同一 `RCTOrvexVLCPlayer` Fabric 实例 + `OrvexFullscreenViewController` / `OrvexNativePiPDrawable` | 全屏切换复用 `_videoView` / `_danmakuOverlayView` / `_controlsContainer` 与 `_player` | `source change` / `prepareForRecycle` / `dealloc` 幂等归还视图并关闭弹层 |

## 3. 异步回调归属与已登记现状风险

- **正常归属规则**：所有异步子任务（外挂字幕读取/下载、同目录字幕扫描、在线搜字下载、端侧 AI 字幕生成、弹幕网络匹配）进入前捕获 `__weak owner/player/media` 及 `session`/`generation`/任务令牌，回调主线程前均须再次校验仍然一致。
- **已登记静态风险 [A3 / confirmed-static]**：在 `ios/OrvexRN/Player/RCTOrvexVLCPlayer+Subtitles.mm` 的 `startAISubtitleGenerationForRequestId:` 完成回调中，成功分支检查了 `weakPlayer` / `weakMedia` / `_viewGeneration` / `_sessionId`；但**失败分支（`errorMessage.length > 0 || srtURL == nil`）在核验 `player/media/session/generation` 之前直接修改 `owner->_aiSubtitleStatusNotice` 并调用 `[owner renderSubtitlePanel]`**。若视频 A 触发任务后切到 B，A 的异步失败可能污染 B 的字幕提示。该风险目前只记录为现状差异，不在知识索引轮次修改业务代码。
