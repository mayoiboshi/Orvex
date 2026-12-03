# Change Proposal: 播放器专业 HUD、画面色彩调节对比与弹幕体验打磨

## Why

当前 Orvex 在 `VLCKit 4.x` 播放器和 120Hz 原生弹幕上已经具备扎实基础，但对照 `Tigerest-Theater` 在播放体验与性能可观测性上的打磨仍有三处高价值可提升空间：

1. **播放管线透明度与持续性能守护不足**：用户在真机或高码率片源下缺乏编解码器、动态范围、实时帧率与屏幕刷新率对比、缓冲与丢帧读数等脱敏诊断视图，也不具备“连续双 3 秒窗口掉帧判定且 Seek/暂停自动清零”的抗抖动性能守卫。
2. **缺少即时画面色彩预设与按住对比原画**：`VLCKit 4.x` 已内建 `VLCAdjustFilter`，但播放器尚无面向动漫/影视/夜视的预设档位、精细调节滑块以及「按住对比原画、松开恢复」的交互闭环。
3. **弹幕在双语字幕保护、Seek 后轨道稳定性与网络容错上可更精细**：底部固定弹幕容易压挡双语/外挂字幕；Seek 前后依赖动态尾部抢道可能导致同一条弹幕重新入场时跳行；弹幕服务请求缺少瞬时网络故障单次重试与切集取消。

> 严格合规边界：所有代码均为 OrvexRN 独立原创实现，不复制任何 GPL-2.0 源码；远端 Emby/Jellyfin 媒体库与 `libmpv`/补帧双核探索继续保留在 `docs/references/tigerest-theater-research.md` 后续路线图中。

## What Changes

1. **新增播放器专业信息 HUD（Stats for Nerds）与双窗口性能守卫**：
   - 新增非交互式 Liquid Glass 悬浮信息卡，展示视频编码与分辨率/动态范围、实时渲染帧率 vs 屏幕最大刷新率与性能守卫状态（流畅 / 轻微抖动 / 持续掉帧）、音频编码与声道、码率与设备热状态；全脱敏且默认关闭零额外开销。
2. **新增实时画面色彩调节、预设档位与按住对比原画**：
   - 基于 `VLCAdjustFilter` 提供 4 套预设（标准、清透动漫、影院浓郁、护眼柔光）、5 项滑块调节（亮度/对比度/饱和度/色相/Gamma）、一键重置及「按住对比原画」即时切换（标准档或对比期间自动关闭滤镜保证零额外损耗）。
3. **升级 120Hz 弹幕引擎与弹幕网络层**：
   - 新增默认开启的「底部弹幕转滚动（避让字幕）」设置并在双端保持同步；
   - 按视口与样式预计算静态弹幕轨道与前缀最大结束时间索引，通过二分定位与槽位绑定确保 Seek/时间偏移无跳行；
   - 为弹幕服务补齐切集/换源即刻取消在途请求与瞬时网络异常单次 1 秒延迟重试。

## Capabilities

### Modified Capabilities
- `video-playback`: 增加播放信息 HUD 与双窗口性能退化守卫、实时画面色彩调节预设与按住对比原画能力。
- `danmaku-system`: 增加弹幕静态预分轨防跳行、底部转滚动避让字幕以及在途请求取消与单次瞬时重试能力。

## Impact

- 原生层：`ios/OrvexRN/Player/`（新增 `OrvexPlayerDiagnosticsAndColor.{h,mm}` 与 `RCTOrvexVLCPlayer+DiagnosticsAndColor.mm`，更新 `Private.h` / `RCTOrvexVLCPlayer.mm` / `ControlsAndPresentation.mm` / `Popovers.mm`）及 `ios/OrvexRN/Danmaku/`（更新 `OrvexDanmakuTypes.{h,mm}` / `OrvexDanmakuOverlayView.{h,mm}` / `OrvexDanmakuService.{h,mm}` / `RCTOrvexVLCPlayer+Danmaku.mm`）。
- JS 层：`src/danmaku/danmakuBridge.ts`、`src/danmaku/DanmakuSettingsModal.tsx`、`src/player/PlayerScreen.tsx`、`src/player/PlayerAdvancedSheet.tsx`（`App.tsx` 保持不变）。
- 文档与测试：更新 `docs/references/tigerest-theater-research.md` 后续演进路线图；补充 JS/原生契约测试与 OpenSpec 增量规范。
