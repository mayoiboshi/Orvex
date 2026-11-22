# iPhone 横屏字幕小浮层 V2

- 等级：M，范围内视觉调整；状态：待验收。
- 基线：Test 28 `f1e7759158a388616604e9d543b933612bcdea36`。
- 用户批准：2026-11-16，消息 `本地记录`，批准《Orvex-字幕菜单-小浮层原型.html》V2。
- 隔离分支：`implementation/subtitle-popover-v2`。不修改字体候选，不打包签名、查询或安装手机。

## 本提交边界

仅 iPhone 横屏字幕菜单视觉：CC 附近按内容大小弹出三行父浮层；SF Symbols、当前字幕状态与对齐箭头；子浮层在点击行附近独立展开，父视图保留；收起子层返回原行无障碍焦点；外点仍由整屏按钮消耗并退出。浅色原生 UIGlassEffect 与语义文字颜色，减少透明效果时使用不透明背景。父层仅将内容颜色淡化，背景不改为半透明替代。

沿用既有取消和生命周期、目录授权、扫描和加载命令。没有新字幕匹配策略、持久化或权限。匹配建议与目录信任虽已另获批准，必须在独立提交中实施和验证。

## 验证

- 两张参考截图已在本机实际查看；批准 HTML 的结构与交互已阅读。
- `npm test -- --runInBand __tests__/nativeSubtitlePanelContract.test.js __tests__/localSubtitleMatcher.test.ts`：10/10。
- `npm run typecheck`：通过。
- `npm run lint`：0 errors，9 项既有 inline-style warnings。
- `git diff --check`：通过。
- 最终 `npm test -- --runInBand`：64 suites / 342 tests 通过，exit 0；Jest 提示既有 open handles。
- 最终 `xcodebuild -quiet -workspace ios/OrvexRN.xcworkspace -scheme OrvexRN-Test -configuration Test -destination 'generic/platform=iOS Simulator' -derivedDataPath build/DerivedData -jobs 2 CODE_SIGNING_ALLOWED=NO build`：exit 0。首次增量捕获 VoiceOver 常量名错误，已依本机 UIKit 头文件修复，最终重跑通过。
- 独立源码审查提出长子层可能盖住父层，已恒留 36 pt 父层条带；补充专用 VoiceOver escape 与同页刷新滚动/焦点恢复。最终窄复核 GO，父按钮会话/代次守卫保留，无剩余源码阻断；不代表视觉或真机验收。
- 锁定 stock 依赖克隆到独立工作树；未修改依赖版本、Podfile.lock、其他工作树或字体 build 29。
- 尚未进行模拟器交互、屏幕视觉或真机验收。静态 source contract 不是触摸/VoiceOver 证据。

## 待验收

父子浮层在 iPhone 小屏/大字、横屏安全区下的定位和文件名可读性；外点只退出而不触发 seek/play；收起与重新展开；扫描或异步加载中退出；关闭字幕与系统文件选择器；VoiceOver 焦点、减少透明效果；原有 iPad/竖屏/音频菜单不变。

## Test31：字幕专用 Clear Glass（2026-11-17，待验收）

用户批准仅让父/子字幕浮层更通透，协调线程授权隔离候选，不授权设备查询/安装。本轮从已验证 Test30 `568cacd11b1ae6a2db832648f985e856bf9fdc85` 创建 `staging/test31-subtitle-clear`，不改变既有候选。

- 专用 `OrvexSubtitleGlassEffect` 在 iOS26 使用原生 `UIGlassEffectStyleClear`；其他控件仍使用原 regular helper；低版本分支为系统 material blur。
- 保留父/子几何、层级、布局、内容淡化、焦点、滚动、关闭与所有字幕扫描/匹配/信任/选择行为。未改播放器或VLC。
- Clear分支不再强制Light黑字，改为Dark语义前景，只有文字/符号附小范围黑色glyph shadow改善亮画面对比；无面板wide黑wash，无effect view alpha降低。
- 应用和系统Reduce Transparency任一开启，仍用无effect、不透明system grouped背景、Light语义文字，清除glyph shadow。系统通知和既有props更新同时刷新已开两层，不重建菜单/扫描上下文。观察者在dealloc配对移除。
- 原custom VLC archive、font/许可证、依赖锁、bundle/signing配置完全沿用30，没有重编VLC。
- 自动检查：68 suites / 378 tests（detectOpenHandles，exit0）、typecheck通过，lint0 errors/9既有warnings，diff check通过。新增3项仅源码契约，不是真实视觉验收。
- generic iOS签名候选构建记录在本树build目录；最终签名/校验/commit记录随candidate保留。本轮没有模拟器或设备操作，明暗视频、真实VLC底层采样、触控/VoiceOver、实时辅助功能切换均Not Tested。API选型和编译成功不能证明实际视频透出效果或所有画面对比达标。
- 本次Test31 generic iOS签名构建成功；严格codesign验证通过，与Test30同bundle/Team/profile/entitlements。独立窄源码复核PASS；glyph shadow是否被UIKit内部裁切、极亮视频下secondaryLabel对比仍属Not Tested，不保证实际对比度。
