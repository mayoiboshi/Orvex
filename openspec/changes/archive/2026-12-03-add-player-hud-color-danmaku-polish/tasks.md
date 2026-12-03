# Tasks: 播放器专业 HUD、色彩调节对比与弹幕体验打磨

## 1. 立项与规范定义
- [x] 1.1 创建特性分支 `feature/player-hud-color-danmaku-polish`
- [x] 1.2 编写 OpenSpec `proposal.md`、`design.md`、`tasks.md` 与 `video-playback` / `danmaku-system` 增量规范并通过严格校验

## 2. 弹幕引擎与网络层升级
- [x] 2.1 在 `OrvexDanmakuTypes.{h,mm}` 增加 `bottomToScroll`（默认开启，持久化到 `orvex.danmaku.bottomToScroll`）
- [x] 2.2 在 `OrvexDanmakuOverlayView.{h,mm}` 实现按视口与样式一次性静态预分轨、滚动双判据防追尾、底部转滚动避让字幕与二分检索渲染
- [x] 2.3 在 `OrvexDanmakuService.{h,mm}` 与 `RCTOrvexVLCPlayer+Danmaku.mm` 增加在途请求追踪取消与瞬时网络异常 1 秒延迟单次重试，并在原生面板加入「底部转滚动」开关
- [x] 2.4 在 `src/danmaku/danmakuBridge.ts` 与 `src/danmaku/DanmakuSettingsModal.tsx` 同步 `bottomToScroll` 状态与设置开关

## 3. 原生播放信息 HUD、双窗口守卫与画面色彩对比
- [x] 3.1 新增 `OrvexPlayerDiagnosticsAndColor.{h,mm}` 实现 `VLCAdjustFilter` 4 套预设/5 项滑块调节、中性旁路、`OrvexPlaybackPerfGuard` 双 3 秒窗口退化守卫与脱敏 Liquid Glass HUD
- [x] 3.2 新增 `RCTOrvexVLCPlayer+DiagnosticsAndColor.mm` 并在 `project.pbxproj` 注册新源码文件，实现 1 Hz 生命周期定时器与「按住对比原画」弹窗视图
- [x] 3.3 在 `RCTOrvexVLCPlayer+Private.h`、`RCTOrvexVLCPlayer.mm`、`RCTOrvexVLCPlayer+ControlsAndPresentation.mm` 与 `RCTOrvexVLCPlayer+Popovers.mm` 完成 HUD 挂载迁移、设置入口、弹窗销毁恢复色彩与控制命令派发

## 4. 竖屏高级菜单接入与路线图文档更新
- [x] 4.1 在 `src/player/PlayerScreen.tsx` 与 `src/player/PlayerAdvancedSheet.tsx` 新增「画面与诊断」控制组（预设切换、打开精细调节、HUD 开关）
- [x] 4.2 在 `docs/references/tigerest-theater-research.md` 记录本轮已采纳项与保留的 Emby/Jellyfin、`libmpv`/补帧后续路线图

## 5. 测试补全、全量校验与真机编译验证
- [x] 5.1 扩展 `danmakuBridge.test.ts`、`DanmakuSettingsModal.test.tsx`、`__tests__/nativeDanmakuContract.test.js` 并新增 `__tests__/nativeDiagnosticsAndColorContract.test.js`
- [x] 5.2 运行 `openspec validate --strict`、`make check`、`npx eslint . --max-warnings=0`、`xcodebuild` Release 编译签名校验及真机覆盖安装验证
