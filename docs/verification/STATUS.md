# Orvex RN 验证状态

本文件只记录此仓库的实际证据。Flutter 源仓库的构建和设备记录不算 RN 验证。统一知识索引与各验证层级边界见 [docs/INDEX.md](../INDEX.md) 与 [TESTING.md](../TESTING.md)。

## 2026-12-08：远程媒体库二期（OpenList / WebDAV / 迅雷云盘直连，`feature/openlist-webdav-library`）

- **已合入 `main` 范围**：
  - `OpenList` + `WebDAV` 远程树形浏览与流播：`openListMediaClient.ts`（优先 `/p` 代理流 + 同目录外挂字幕 + `/api/public/offline_download_tools` 动态离线）、`webdavClient.ts`（RFC 4918 `PROPFIND Depth: 1` XML 解析 + Keychain `OrvexSecureStoreCopySecretForKey` 同源内存直读 Basic Auth）、`RemoteTreeBrowser.tsx`、`remotePlaybackHistoryStore.ts`（`@orvex/remote-playback-history/v1`，与本地 `@orvex/library/v1` 隔离）、`RCTOrvexVLCPlayer` 新增 `sourceHttpAuthKey` / `sourceHttpAuthUser` / `sourceHttpUserAgent` 与鉴权 WebDAV 禁止直投保护。
  - **迅雷云盘直连（`thunder`）**：新增原生模块 `ios/OrvexRN/Native/OrvexThunderAuth.{h,mm}`（桌面模式 `WKWebView` 官网登录 `pan.xunlei.com`、`WebKit.framework` 显式链接、仅在真实 `/drive/v1/files` 返回 `HTTP 200` 且无非零 `error_code` 时完成提取并保留原始 `X-Device-Id` 与 `x-*` 请求头、`silentRefresh` 后台隐身静默续签）、`src/mediaServer/thunderAuthBridge.ts`、`src/mediaServer/thunderClient.ts`（大小写去重请求头防 RN `RCTNetworking.mm` `addValue:` 拼接、`medias[].link.url` 优先、401/`error_code=16` 自动 `refresh_token`、`error_code=9` 静默续签重试、`@orvex/media-servers/v1` + Keychain 隔离、探索页自动同步迅雷云离线目标）。
- **自动化验证**：`npm run knowledge:build && make check` 通过（`tsc --noEmit` 0 错误、`eslint .` 0 错误、Jest `120/120` 套件 / `646/646` 用例通过、`knowledge:check` 通过、`git diff --check` 通过）；`App.tsx` 保持 1196 行（`< 1200` 架构守卫通过）。
- **真机构建与用户验收**：`OrvexRN-Test`（`dev.orvex.orvex.rn`）通过 `make install-device-fast` 无损覆盖安装至物理 `iPad Pro 2022`（`00008112-001E68A9112A201E`）与 `iPhone 17 Pro Max`（`00008150-001A1C441E38401C`），并于 2026-12-08 获用户确认本轮验收通过；后续零星小问题将按要求单开分支修复。
- **未覆盖边界**：真实多品牌 OpenList / WebDAV 服务端长时弱网、2 小时以上超长流媒体拖动与全部风控滑块异常分支矩阵仍未逐一独立复验，后续小问题将在独立 `bugfix/*` 分支跟进。

## 2026-12-04：A1/A2/A3 静态风险修复与全局 Code Review 债务清零

- **已合入 `main` 范围**：
  - `ca7ed37`（`bugfix/fix-static-risks-a1-a2-a3`）：完成 A1（`@orvex/library/v1` 损坏/未知 Schema 拒写保护）、A2（`syncManagedDownloadsFolder` 移除按名称回退）与 A3（AI 字幕异步失败分支前置会话/代次归属校验）。
  - `86e1af1`（`bugfix/global-review-batch1-native`）：完成原生弹幕 `CADisplayLink` 离屏释放、DLNA `OrvexLocalMediaServer` / `OrvexDLNADiscovery` 析构安全修复与限流/`controlURL` 同源校验、HTTP/HLS 下载引擎 `pwrite` 错误终止 / `HTTP 200` 回退修复 / `AES-128` 缺密钥拒写、播放器 `std::atomic` 令牌 / 音量 KVO 快照 / PiP 代次与弱引用 / 投屏回调归属 / `_statsHUDTimer` 析构清理，以及 RN 大库 `Map` 索引化（O(N)）、异步初始化与写队列收敛、提取器环回过滤与体积限制、Store 未知 Schema 拒写保护。上述两批已由 `iPad Pro 2022`（`00008112-001E68A9112A201E`）与 `iPhone 17 Pro Max`（`00008150-001A1C441E38401C`）真机装机并获用户验收确认通过。
  - `bugfix/debt-final-cleanup`（待验收合入）：新增 `OrvexSecureStore` 将三大凭据 Store 敏感密钥无损迁移至 iOS Keychain、将 `OrvexWhisperEngine` 改造为 10 分钟窗口分片流式解码以消除长片 WAV OOM 风险，并完成 `contract.native-build` 知识复核（`20/20` 严格通过）与历史分支清理。
- **自动化验证与真机范围**：`make check`、`npm run knowledge:check -- --strict-review` 及 `OrvexRN-Test` 双物理设备覆盖安装状态以各提交/收尾汇报为准；2 小时以上超长电影 Whisper 实测与 Keychain 跨大版本升级实机迁移属尚未全矩阵覆盖边界。

## 2026-12-03：播放器 HUD、实时色彩、弹幕增强与原生设置视觉对齐（`feature/player-hud-color-danmaku-polish`）

- **OpenSpec 归档**：已完成 `add-player-hud-color-danmaku-polish` 主规范同步与归档（[归档记录](../../openspec/changes/archive/2026-12-03-add-player-hud-color-danmaku-polish/tasks.md)），同步覆盖播放信息 HUD（1 Hz 脱敏采样与双窗口性能退化守卫）、`VLCAdjustFilter` 实时色彩预设/原画对比、弹幕静态预分轨防跳行、底部转滚动避让字幕、切集取消与瞬时重试、`OrvexSettings` Orvex Glass V2 视觉配色对齐，以及 `prepareForRecycle` 复用状态重置与异步打开占位修复。
- **自动化验证**：`make check`（`tsc --noEmit` 0 错误、`eslint` 0 错误、Jest `106/106` 套件 / `567/567` 测项通过、`knowledge:check` 通过、`git diff --check` 通过）、`npx eslint . --max-warnings=0` 与 `openspec validate --all --strict --no-interactive` 全部通过。
- **真机构建、签名与实测验收**：`OrvexRN-Production` Release 增量构建成功（`** BUILD SUCCEEDED **`）并通过 `codesign --verify --deep --strict` 校验；已无损覆盖安装至物理 `iPhone 17 Pro Max`（`00008150-001A1C441E38401C`）与 `iPad Pro 2022`（`00008112-001E68A9112A201E`），并于 2026-12-03 获用户真机实测验收确认通过。
- **未验证边界**：HDR 10-bit 峰值亮度（EDR headroom）动态切换矩阵、长时播放高热状态节流退化样本，以及多第三方弹幕反代服务兼容矩阵仍属未验证范围（`Not Tested`）。

## 2026-12-02：当前主线验证导航（`main` @ `93b2b02`）

- 自 2026-11-26 历史汇总之后，主线已通过 OpenSpec 归档合入 `danmaku-system`、`dlna-casting`（[归档记录](../../openspec/changes/archive/2026-12-01-add-dlna-casting/tasks.md)）、`add-resource-search-and-downloader`（[归档记录](../../openspec/changes/archive/2026-12-01-add-resource-search-and-downloader/tasks.md)）与 `upgrade-downloader-engine-parity`（[归档记录](../../openspec/changes/archive/2026-12-02-upgrade-downloader-engine-parity/tasks.md)）。
- 近期 `upgrade-downloader-engine-parity` 合入（`93b2b02`）对应的**该记录记载**验证范围包括：`make check`（104 suites / 556 tests）、`npx eslint . --max-warnings=0`、`openspec validate --all --strict --no-interactive`（10/10）、`OrvexRN-Production` Release 真机构建与 iPhone/iPad 覆盖安装及用户确认；`add-dlna-casting` 记载了海信电视局域网发现/投屏起播局部实测与全量 `make check`。**上述历史记录不代表本知识索引维护轮次重新执行了真机构建或端到端播放验收**；未覆盖的多品牌设备、长时弱网与编码兼容矩阵仍属未验证范围。
- 以下历史章节保留原提交时的时间快照与结论，仅作历史背景与基线对照，不对其版本、范围或结果做事后改写。

## 2026-11-26：历史汇总快照（`main` @ `59fafa1`）

- **引擎与构建基线**：主线已全面采用 `VLCKit 4.x`（`local_pods/VLCKit`，启用 `ORVEX_MODERN_PRODUCTION_MEDIA_PARSE=1` 与 `ORVEX_NATIVE_PIP_DRAWABLE=1`）、静态 `WhisperCpp` 与动态符号隔离 `LlamaCpp`；支持 iOS 26+ `arm64` 真机目标 `OrvexRN-Test`（Bundle ID `dev.orvex.orvex.rn`）。
- **近期已合入真机验收功能**：
  - `fcfc253`（`feature/design-language-v2-ui-alignment`）：V2 浅/深玻璃视觉语言、媒体库网格与 A1 播放页交互统一。
  - `da230a1`（`feature/ios-native-pip`）：`OrvexNativePiPDrawable` 系统画中画与字幕合成正式合入默认构建。
  - `8f27275`（`feature/ai-local-subtitles`）：端侧离线 AI 字幕生成与模型管理（Whisper Metal + Silero VAD + HY-MT1.5 / Qwen2.5）。
  - `33af926`（`bugfix/player-glass-tap-flicker`）：去按钮独立玻璃防闪烁、暗色浮层衬底、动态长按变速 HUD 与多次 seek/变速音画同步修复。
  - `59fafa1`（`feature/subtitle-system-v2`）：扁平化双字幕菜单、迅雷/ASSRT 在线搜字、暗色卡片统一浮层、`OrvexSubtitleStyle` 实时样式与自定义字体、ASS 选择性样式覆盖、seek 与中途重进/切轨字幕热加载（已于 2026-11-26 在 `iPhone 17 Pro Max` 验收通过）。
- **自动化验证状态**：`make check`（TypeScript 0 error、ESLint 0 error、Jest `86/86` 套件 / `497/497` 用例、`git diff --check`）及原生主机脚本 `test-player-eof.py`、`test-system-pip-boundary.py`、`test-ass-media-setup.py` 全部通过。

## 2026-11-22：历史基线快照（已被 2026-11-26 记录取代）

- **基线状态**：已合入 Orvex Glass V2 设计语言与原型（保留既有 `PlayerPage` 排版），并完成 `MobileVLCKit` 3.7.5（libVLC 3.0.24 + ASS 字体回退补丁）源码构建挂载于本地 `local_pods/MobileVLCKit/MobileVLCKit.xcframework`；当前正依次推进稳定性修复、流程与文档同步、性能安全与模块化清理四批重构，全部本地门禁汇总见 [TESTING.md](../TESTING.md)。
- **真机安装**：测试配置为 `OrvexRN-Test`（Bundle ID `dev.orvex.orvex.rn`），支持对已连接物理 iPhone/iPad 原位覆盖安装（不清空用户数据、不主动拉起 App）。待全部修复批次合并后再向用户汇报真机装机结果并等待验收；验收前不执行 `git push origin main`。

## 2026-11-22：画中画候选与稳定对照

- **稳定对照：RN Test 50。** 画中画使用独立候选，不覆盖 Test 50；最近一次真机安装核对仍保留 Test 50。
- **真机：候选 Build 3。** 用受控的单条内嵌 ASS 测试片，实测状态 `A09/R11`：尚无可用画中画控制器，渲染问题落在合成阶段。该片不是 PGS 样本；不能用此前 PGS 的结果判断 ASS。未确认画中画实际启用、字幕持续或退出小窗恢复。
- **仅 Mac：候选 Build 4（`085b896`）。** 改进字幕合成几何与诊断；独立 iOS arm64 未签名 App 已构建，核对到唯一现代 VLC 引擎与原版 Hermes/图标资源。未签名、未装机，不能声称修复已在真机通过。
- **本地检查：** TypeScript 与 iOS arm64 原生检查通过；Jest 仍有 8 项在基线上也失败，不能标为全绿。迁入本机 `build/support/` 后，Build 4 原生入口的 arm64 语法检查通过，尚未用迁移后的支持依赖做一次完整链接。
- **待验证：** 用同一条确知含 ASS 的测试片在真机验证按钮出现、进入画中画后仍有字幕、离开小窗恢复到原播放位置；PGS 不在本候选的支持范围内。


## 2026-11-15：播放详情目录/剧集搜索筛选

- 独立 M 切片，复用现有历史和元数据，不修改媒体库筛选、原生播放器、权限或数据格式。过滤只影响展示，不缩减/重排队列。
- TypeScript、30 suites / 171 tests、lint 0 errors / 9 既有 warnings、Test/Production simulator builds 通过；iPhone/iPad 各一条综合真实 UI 测试通过。实际验证三集目录、搜索/未播、空结果恢复、子目录导航与过滤后仍为第 3 集 / 3 集。合集原始索引和元数据标题匹配是组件/单元证据，不冒称真实合集验收。
- [完整验证记录](../tasks/player-browser-filter/verification.md) 保存命令、结果包、截图与测试前提修正。本次未安装真机/推送；可由协调方按授权串行部署 iPhone Test，用户验收仍待完成。

## 2026-11-15：首页品牌位置微调（S，待用户验收）

- 用户反馈 iPhone 首页左上 Logo 偏低。首页既有顶部额外留白为 20pt；只将窄屏首页品牌 wrapper 视觉上移 8pt，不改变字体、图案、布局占位、标题、搜索/导入按钮或内容流。其他 tab、作品详情及宽屏 iPad 不变，原 Safe Area padding 保留。
- TypeScript、Jest 29 suites / 169 tests、lint 0 errors / 9 既有 warnings、Test simulator build 通过；结果日志 `build/brand-lift-{tests,lint,build}.log`。
- iPhone/iPad 普通字号，以及 iPhone XXXL，各执行 `testUnifiedBrandAcrossMainTabs` 通过。iPhone wordmark 首页 y 从 90 到 82pt，其他 tab 仍 70pt，x=52、67×12pt 不变；iPad 首页 y72/其他 y40、x69.5、67×12pt 不变。XXXL 实测 81×16.333pt，首页 y79.667，目检与状态栏、标题、按钮无重叠。
- 结果包 `build/brand-lift-{iphone,ipad,iphone-xxxl}.xcresult`；截图位于同名 `-attachments/` 目录。已目检 iPhone 常规/XXXL 首页。模拟器字体恢复 large，测试启动的两台模拟器已关闭；本轮未重新跑播放器 UI 测试，未安装真机或推送。真机视觉验收仍待用户确认。

## 2026-11-15：统一页面品牌（S，待用户验收）

- 首页、媒体库、播放记录、设置及使用同一品牌标题的页面统一复用 `src/ui/BrandHeading.tsx`；采用首页原值：标志容器 28pt、图案 18pt、文字 10pt/700、字距 2.2、图文间距 8pt。删除 tab 专属尺寸分支，避免漂移。
- 仅品牌 wrapper 补偿媒体库与首页不同的水平 inset；页面内容/网格、子页返回标题、播放器逻辑不改。页面原有纵向间距保留。
- `npm run typecheck`、`npm test -- --runInBand --silent --forceExit`（29 suites / 169 tests）、`npm run lint`（0 errors / 9 既有 warnings）、`git diff --check` 通过。Jest 使用 forceExit，未宣称消除既有异步句柄提示。
- `OrvexRN-Test` Test simulator build-for-testing、`OrvexRN-Production` Release simulator build 均 exit 0；日志 `build/brand-build-{test,production}.log`。
- iPhone 17 / iPad Pro 11-inch (M5)、iOS 27.2 Simulator 各 3/3 UI tests 通过：`testUnifiedBrandAcrossMainTabs`、`testTabsAndNativeVideoPickerPresentationAndCancellation`、`testPlayerReferenceOverlayRealMKV`。覆盖四 tab 实际点按和截图、系统选择器取消、真实生成 MKV 播放及退出横屏回同一视频继续播放。
- 四 tab wordmark 实测尺寸均 67×12pt；iPhone 左边界 x=52、iPad x=69.5。结果包 `build/brand-iphone.xcresult` / `build/brand-ipad.xcresult`，截图 `build/brand-{iphone,ipad}-attachments/`，测试日志 `build/brand-test-{iphone,ipad}.log`。目检 iPhone 首页/媒体库、iPad 首页/设置，品牌大小和水平对齐一致、无遮挡。
- 本次未安装/启动真机、未推送，测试用模拟器已恢复关闭并保留数据。所有业务详情页逐页验收、真机/深色/超大字体额外视觉验收均 Not Tested；用户此前收到的是播放器 `05da2eb`，不是本次品牌修复。

## 2026-11-15：播放器参考图 V2

- 独立分支 `implementation/player-reference-v2`，基线 `d0becc9`；原生 VLC 覆盖控件、玻璃浮层、实际选集缩略图、安全区和诚实的暂停定位目标状态。
- TypeScript、Jest 29 suites / 168 tests、lint（0 errors / 9 warnings）及 Test/Production 构建通过；两种模拟器各 6 个不同 UI 方法分次验证通过，包括退出全屏后同视频竖屏继续播放。没有真机安装/启动，也不宣称用户实际媒体已通过。
- 完整命令、结果包、真实截图、失败修正与资源释放证据集中在 [任务验证记录](../tasks/player-reference-v2/verification.md)，不重复日志。状态：待用户验收。

## 2026-11-14：首页与 Material 图标对齐

- 对照用户提供的 Flutter/RN 首页截图。两张图的库内容不同：Flutter 显示 5 部视频/4 部可续播，RN 显示 1 部/1 部；横向续播轨和最近添加卡片数由实际记录决定，不伪造占位数据。确认的布局差异是 RN 搜索/导入原先与品牌同排，现移到标题和统计右侧，iPhone 顶部留白也按原版调整；首页品牌缩至原版尺寸并复用 Orvex 圆形标记。
- 导航、搜索、媒体库操作等 `OrvexSymbol` 改用 Flutter Material 图标字形和显式 code point 映射；Test/Production plist 注册随包字体。`view_list_rounded` 使用 U+F028A（补充私用区），原实现只接受一个 UTF-16 单元会将其隐藏；现在转换为 surrogate pair。其他组件仍使用系统 SF Symbols 的场景没有顺带改动。
- 桌面 App 图标此前没有图像：RN 的 `AppIcon.appiconset/Contents.json` 没有任何文件引用。现把 Flutter iOS `AppIcon.icon` 分层资源原样接入 RN 主资源，并删除空 placeholder set；Test/Production 保持 `ASSETCATALOG_COMPILER_APPICON_NAME=AppIcon`。构建产物 `CFBundlePrimaryIcon` 指向 `AppIcon`，Assets.car 中包含 1024×1024 iPhone/iPad 图标及 Dark 外观。
- 验证：`npm run typecheck` 通过；`npm run lint` 0 errors / 9 条既有 inline-style warnings；`npm test -- --runInBand --forceExit` 通过（24 suites / 134 tests）；`git diff --check` 通过。暗色 iPhone 17 / iOS 27.2 Simulator 上 `xcodebuild test -quiet -workspace ios/OrvexRN.xcworkspace -scheme OrvexRN-Test -configuration Test -destination 'platform=iOS Simulator,id=<本地标识>' -derivedDataPath build/DerivedData -resultBundlePath /tmp/OrvexRN-Home-Icons-Final-2.xcresult CODE_SIGNING_ALLOWED=NO` 通过（1 UI test）。截图附件 `Home heading and actions` 记录了品牌、标题旁操作行和底部 Material 图标。Test 与 Production simulator builds 均 exit 0。`Podfile.lock` 只更新校验和以同步 Test CocoaPods 配置，没有依赖版本变化。
- 桌面图标构建验证：`make build-ios-simulator` 与 `make build-ios-production` 均 exit 0；随后 Test 1.0 (1) 已用 `make install-device DEVICE=$IOS_DEVICE_UDID` 和 `make install-device DEVICE=$IOS_DEVICE_UDID` 安装到 iPhone 17 Pro Max 与 iPad Pro 2022。两台设备查询均显示 `OrvexRN Test`；同 Bundle ID 原位更新/安装，没有启动 App 或清理数据。
- **Not Tested**：用户尚未打开新安装版本，因此两台物理设备的首页视觉/触控仍待验收；也未用相同媒体与观看记录重拍 Flutter/RN 对比。模拟器测试数据为空，不表示非空片库已做真机视觉验收。

## 2026-11-14：隔离模拟器导入稳定性与 UI 自动化

- 范围：只在隔离 worktree `导入稳定性验证工作树`（基线 `59cf7fc`）工作。加入原生 XCTest UI target 和 `OrvexRN-Test` / `OrvexRN-Production` schemes；Test 配置沿用 Release 的 RN/PODS ABI/link 设置，仅启用 `ORVEX_TEST_DIAGNOSTICS=1`，使用独立 `Info-Test.plist` 开文件共享；Production 的宏明确为 0，沿用现有 Info.plist。`make install-device` 指向 Test 配置但本轮未执行。Test 与 Production 共用 `dev.orvex.orvex.rn` bundle ID。
- 根据可复现的模拟器崩溃，在 `RCTOrvexVLCPlayer updateProps:oldProps:` 首次 Fabric mount 时 `oldProps == nullptr`，此前访问旧 props 导致 `EXC_BAD_ACCESS`；现在从已存在的 `_props` 或默认 props 安全生成比较快照，并在 super 调用前留存。iPhone 17 新建模拟器点击首页“导入视频”后，PlayerPage/native host 可挂载且不再崩溃。
- UI 测试用真实 XCTest 坐标触摸覆盖首页、媒体库、历史、设置、Home 导入入口、原生“选择视频”及系统文件选择器打开/取消。首轮发现 `GlassCard` 的播放器内容继承 `flex:1` 后在 ScrollView 中塌缩，播放器之后的说明文字覆盖了原生按钮；已让播放器卡片按原生播放器高度自然测量，并增加 `isHittable` 回归断言。修复后 iPhone 17 / iOS 27.2 Simulator 测试 1/1 通过，文件选择器出现并能取消回到播放器。结果及截图在 `/tmp/OrvexRN-Test-PickerFix.xcresult`。
- 命令结果：Test 与 Production 的 iOS Simulator build 均 exit 0；Test Info.plist 已核对文件共享两项为 true、显示名 `OrvexRN Test`，Production 不包含文件共享键。`xcodebuild test -quiet -workspace ios/OrvexRN.xcworkspace -scheme OrvexRN-Test -configuration Test -destination 'platform=iOS Simulator,id=<本地标识>' -derivedDataPath build/DerivedData-Test -resultBundlePath /tmp/OrvexRN-Test-PickerFix.xcresult CODE_SIGNING_ALLOWED=NO` exit 0（1 test passed）。CocoaPods `Test` 映射为 `:release` 后重跑 pod install，`Podfile.lock` 与主 checkout 相同。
- 两份 `OrvexRN-2026-11-13-234821.ips`、`...234839.ips` 均来自 iPad Simulator `<本地标识>`，SIGABRT/`RCTViewComponentView updateProps`，不是物理 iPhone 证据。已知 `RCTOrvexGlassSurface _props` 修复在 `13d7127`（23:57）加入，晚于两份约 23:48 的 crash；当前基线 `59cf7fc` 已包含该修复。它解释旧模拟器 Fabric 崩溃，不证明用户报告的物理 iPhone 导入问题根因。当前 worktree 新增的 VLC player null-oldProps 修复则由本轮 iPhone 模拟器真实触摸路径复现/验证。
- **Not Tested**：物理 iPhone/iPad、用户媒体、Documents/File Provider 实际选中文件、copy、安全作用域授权/文件副本、解码播放。没有把 `test/fixtures/generated.mp4` 放入模拟器；当前 UI 自动化只验证选择器打开/取消，不声称端到端导入覆盖。Test-only 诊断日志只接受固定事件名，不包含路径、文件名或媒体内容。

## 2026-11-14：触控手势与系统音量/亮度

- 范围：`player-controls/v1` 增加向后兼容的 `touchGestures`，缺失字段默认开启；设置页可关闭。原生播放器支持单击显隐控制、双击播放/暂停、横向拖动按画面宽度换算 90 秒定位、长按临时 2×并恢复原速、左半画面竖滑亮度、右半竖滑音量。手势和延迟回调绑定 sessionId 与 view generation；最小化、后台、切源、全屏退出和视图回收时取消手势/恢复临时速率。
- iOS 设备系统音量用同一播放器 host 内隐藏 `MPVolumeView` slider 设置、通过 `AVAudioSession.outputVolume` KVO 观察实体按键和路由变化；系统量不可用（包括模拟器）时走 VLC 音量。亮度使用 `UIScreen.brightness`，保存初始值并在退出场景时恢复。播放器设置页的音量/亮度滑块在拖动中以 session/generation/requestId 校验并合并最新预览值；仅显示原生确认值，失败回滚到最后确认水平。系统音量变化显示短时 HUD。
- 检查：`make typecheck` 通过；`make lint` 0 errors、9 条 inline-style warnings；`npx jest __tests__/App.test.tsx __tests__/playerPreferenceStore.test.ts --runInBand --watch=false --forceExit` 通过（13 项），覆盖偏好默认/旧记录兼容、手势开关 Native prop、音量/亮度滑块连续预览合并、命令确认和失败回滚；`make build-ios-simulator` 通过；`git diff --check` 通过。
- 构建警告：上游 `MPVolumeView.showsRouteButton` 弃用提示，以及 slider、safe-area-context 与现有 Xcode 脚本警告；无构建错误。
- **Not Tested**：真机实体音量键/耳机/外接输出事件，真实屏幕亮度调整及恢复，用户视频上的手势、进度变化、播放声音和 HUD 视觉；iPad/iPhone 真机交互。Simulator 明确不支持系统音量/亮度，本地回退只验证 VLC 增益 UI/协议。

## 2026-11-14：全屏播放器分集选择

- 范围：有序队列长度大于 1 时，iOS 原生全屏控制区显示“选集”。选择后在同一 `OrvexFullscreenViewController` 中以横向卡片叠层展示队列缩略图、标题和当前集；返回索引时 RN 校验 sessionId 与 view generation 后复用现有队列切集路径。缩略图复用 `OrvexThumbnailCache`，请求结果还校验队列 revision 和当前 cell 身份；遮罩、关闭按钮及 Escape 关闭选择层，不退出全屏。
- 切集时先停止并释放旧 `VLCMediaPlayer`，再由同一 Fabric host/video view 创建下一媒体；fullscreen controller、方向状态与原生宿主保留，并向新会话回传 `fullscreenChanged(true)`。退出全屏和播放器回收仍走原生命周期。
- 检查：`make typecheck` 通过；`npx jest __tests__/App.test.tsx --runInBand --watch=false --forceExit` 通过（10 项，含有效分集选择切至下一媒体、队列 currentIndex 更新和 Fabric host 身份保持）；`make lint` 0 errors、9 条 inline-style warnings；`make build-ios-simulator` 通过；`git diff --check` 通过。
- **Not Tested**：iOS Simulator 中真实全屏控制、叠层画面、缩略图、旋转、跨分集切换及实际播放连续性；iPad/iPhone 真机、声音和真实媒体。自动测试只验证 RN 事件校验和队列属性；构建成功不等同于 UIKit 全屏交互通过。

## 2026-11-14：播放页迷你播放卡

- 范围：播放页新增“收起”入口；返回标签页时保留同一个 `OrvexVLCPlayer` Fabric host、会话 ID、媒体和分集队列，按 Flutter 行为暂停。迷你卡显示本地缩略图、标题、当前状态/时间与进度，可继续播放并展开回原会话；首页续播主卡已展示同一未完播项目时隐藏重复迷你卡，点按该主卡会恢复当前会话而不新开 VLC 来源。显式“关闭视频”仍保存最新有效进度、清除请求并释放播放器。
- 原生新增 `playPause` 明确目标状态命令，复用既有 sessionId、view generation 和单调 requestId 校验；暂停/继续由 VLC 事件回传实际播放状态，控制确认不写入播放偏好。
- 检查：`make typecheck` 通过；`make lint` 0 errors、9 条 inline-style warnings；`npx jest __tests__/App.test.tsx --runInBand --watch=false --forceExit` 通过（10 项）。新增测试确认最小化、标签切换、首页同项续播及展开后原生 host 实例、sessionId 和队列保持不变，并覆盖暂停/继续命令、进度展示、首页重复卡隐藏和显式关闭释放。
- `make build-ios-simulator` 通过；Xcode 输出 Slider / safe-area-context 上游和现有构建脚本警告，无构建错误。`git diff --check` 通过。
- **Not Tested**：使用真实媒体观察迷你卡视觉与缩略图、VLC 实际暂停/继续、播放声音和连续进度；iPad/iPhone 真机交互。Jest 使用 mock VLC 事件；模拟器构建不等于播放验收。

## 2026-11-14：VLC 字幕同步延迟

- 范围：播放页字幕区新增原版式“字幕设置…” page sheet 和原生 Slider，提供 -10…+10 秒、0.1 秒步进及 0 秒重置。延迟用独立 AsyncStorage 键保存；缺失/损坏/越界值回退到 0。原生命令复用已有 sessionId、generation、单调 requestId 校验，设置 VLC `currentVideoSubTitleDelay`（微秒）并回读；仅匹配且回读成功后更新确认值，手动调整再保存。每个 generation 在字幕轨道状态 ready 后恢复一次，不改现有播放器偏好或媒体库 schema。
- 检查：`npm run typecheck` 通过；`npx jest src/settings/subtitleDelayPreferenceStore.test.ts __tests__/App.test.tsx --runInBand --watch=false --forceExit` 通过（2 suites / 12 tests，含偏好边界/独立键、generation 首次恢复、滑杆范围步长、手动回读后保存）。`npm run lint` 0 errors，7 条既有 `App.tsx` inline-style warnings；`git diff --check` 通过；`make build-ios-simulator` 通过，MobileVLCKit 3.7.5 SHA-256 校验通过。
- 构建提示：Slider 5.2.2 的 iOS 实现有 3 条上游 Objective-C++ 编译警告，`react-native-safe-area-context` 有字段初始化顺序警告；另有既存 Xcode/React Native 构建脚本与空符号对象提示。没有构建错误。
- 独立复核发现并修复一项 P2：播放器在同 session 切换媒体时清空旧 tracks，避免 generation 已更新但仍按上一个媒体的 `subtitleReady` 提前恢复；回归用例确认新媒体 `opened` 后不发命令，fresh tracks 快照 ready 后才恢复。复核后无 P1/P2。
- 未使用 GUI 或真实视频/字幕观察时间偏移；字幕菜单视觉、正负偏移方向、重启恢复、切换字幕轨道/外置字幕以及 iPad/iPhone 真机行为仍 Not Tested。桌面原版 App 当前不可观察时，以 Flutter 源码和现有截图为对照证据，不视为视觉验收。

## 基线

- 工程迁移开始：2026-11-13。
- React Native：0.88.1 stable；VLCKit：4.x（`3d0f0fa7` + 5 项本地补丁）+ `WhisperCpp` + `LlamaCpp`；最低 iOS/iPadOS：26；Bundle ID：`dev.orvex.orvex.rn`。
- 已初始化本地 Git 仓库；工程基线通过适用检查后建立本地初始提交。

## 验证记录

| 日期 | 范围 | 命令/设备 | 结果 |
| --- | --- | --- | --- |
| 2026-11-14 | 关于页显示 RN 应用版本 | `make typecheck` / `make lint` / `git diff --check` | TypeScript passed; ESLint 0 errors / 7 existing inline-style warnings; diff check passed; GUI Not Tested | 设置页 About 行增加 iOS 工程当前 `MARKETING_VERSION` 1.0，同时保留 React Native/MobileVLCKit 版本；未添加尚未迁移的数据来源或许可证入口。GUI Not Tested；未新增或运行测试。 |
| 2026-11-14 | 媒体库海报网格标题/副标题层级对齐原版 | `make typecheck` / `make lint` / `git diff --check` | TypeScript passed; ESLint 0 errors / 7 existing inline-style warnings; diff check passed; GUI Not Tested | 文件/作品网格移除封面内重复文件名，使用明确 2:3 海报后在下方显示标题和副标题；文件显示本地格式，作品显示集数或单文件。移除网格整卡 2:3 锁高，使标题不挤在封面内。缩略图可见性和点播 UUID 保持不变。GUI Not Tested；未新增或运行测试。 |
| 2026-11-14 | 首页最近添加本地格式说明对齐原版 | `make typecheck` / `make lint` / `git diff --check` | TypeScript passed; ESLint 0 errors / 7 existing inline-style warnings; diff check passed; GUI Not Tested | 无 Bangumi subject 时，首页最近添加副标题从导入日期改为大写扩展名与“本地视频”；无有效扩展名时只显示“本地视频”。标题、16:9 本地帧、缩略图调度与点播 UUID 不变。GUI Not Tested；未新增或运行测试。 |
| 2026-11-14 | 首页最近添加卡片封面比例对齐原版 | `make typecheck` / `make lint` / `git diff --check` | TypeScript passed; ESLint 0 errors / 7 existing inline-style warnings; diff check passed; GUI Not Tested | RN 首页无 Bangumi 作品资料时，最近添加项目采用 16:9 本地视频帧；横向尺寸按 47%/23% 卡片宽度与现有首页宽度限制计算。缩略图可见性调度、标题、点播 UUID 不变。媒体库作品 poster 和续播主卡比例不变。 |
| 2026-11-14 | 播放记录观看位置与时间拆行 | `make typecheck` / `make lint` / `git diff --check` | TypeScript passed; ESLint 0 errors / 7 existing inline-style warnings; diff check passed; GUI Not Tested | HistoryPage 的行现在把观看位置/总时长和最近播放时间分别显示，避免合并成单行后被窄屏截断。未添加“已看完/未看完”状态，因为 RN library schema v1 没有持久化该语义的字段。GUI 与窄屏文字观察 Not Tested；未新增/运行测试。 |
| 2026-11-14 | 首页续播进度信息对齐原版 | `make typecheck` / `make lint` / `git diff --check` | TypeScript passed; ESLint 0 errors / 7 existing inline-style warnings; diff check passed; GUI Not Tested | 续播主卡将“已观看”前缀从时长信息移到独立百分比标签，与原版同时显示播放时间/总时长和观看百分比；百分比限制在 0–100%。无续播时的说明文案不变。未使用媒体样本观察窄屏换行和 iPad 宽屏显示；未运行测试。 |
| 2026-11-14 | 播放记录封面比例与进度位置对齐原版 | `make typecheck` / `make lint` / `git diff --check` | TypeScript passed; ESLint 0 errors / 7 existing inline-style warnings; diff check passed; visual Not Tested | 播放记录行改用 16:9 横向本地缩略图，宽度按可用卡片宽度选 80pt 或 112pt；缩略图未就绪时显示原色块和播放图标，封面下缘叠加 2pt 播放进度。仅 HistoryPage 显式启用，媒体库紧凑行继续使用原 2:3 竖版封面。未新增或运行测试。 |
| 2026-11-14 | 媒体库排序偏好持久化 | `make typecheck` / `make lint` / `git diff --check` | TypeScript passed; ESLint 0 errors / 7 existing inline-style warnings; diff check passed | RN 媒体库排序字段和方向改为保存在独立 AsyncStorage 偏好键，启动时恢复；选择名称默认升序、最近添加默认降序，后续可单独切换方向。读取失败使用默认排序，保存失败仅提示且不影响当前排序。对齐原版保存与重启恢复行为；RN 当前仅支持最近添加/名称，原版的年份/评分选项需作品资料能力。GUI 与运行时恢复 Not Tested。 |
| 2026-11-14 | 设置页移除原版没有的自动保存说明行 | `npm run typecheck` / `npm run lint` / `git diff --check` | TypeScript passed; ESLint 0 errors / 7 existing inline-style warnings; diff check passed; GUI Not Tested | 移除“自动保存播放进度 / 始终开启”行及分隔线，实际自动保存行为不变；播放设置区现在保留默认行为/速度/画面适配及外置字幕状态。未在设置 GUI 核对空间变化，Mac 当前锁定。 |
| 2026-11-14 | 首页续播主卡封面比例和宽度对齐原版 | `make typecheck` / `make lint` / `make build-ios-simulator` / `git diff --check` | TypeScript passed; ESLint 0 errors / 7 existing inline-style warnings; iOS Simulator build passed with existing dependency/build-script warnings; nonempty GUI Not Tested | 续播封面按可用首页卡片宽度的 24% 计算并夹在 72–128pt，较窄卡片上限 112pt，使用明确的 2:3 宽高，避免基础固定高度覆盖 aspect ratio。阈值按原版动态字号限制。空库布局不变。没有用户媒体可用于观察非空续播卡，也未导入生成素材；非空视觉为 Not Tested。 |
| 2026-11-14 | 设置页主题选择单行化，对齐原版 | `make typecheck` / `make lint` / `make build-ios-simulator` / `git diff --check` | TypeScript passed; ESLint 0 errors / 7 existing inline-style warnings; iOS Simulator build passed with existing dependency/build-script warnings; ActionSheet GUI Not Tested | 将三行主题选项改为原版的单行“主题 + 当前值”布局；iOS 原生选项菜单仍含跟随系统/浅色/深色，标记当前选择并保留原持久化逻辑，iPad 以触发行定位菜单。Mac 锁屏，未观察菜单视觉和真实点击切换。 |
| 2026-11-14 | 播放页当前媒体标题与来源头部 | `make typecheck` / `make lint` / `make build-ios-simulator` / `git diff --check` | TypeScript passed; ESLint 0 errors / 7 existing inline-style warnings; iOS Simulator build passed with existing dependency/build-script warnings; GUI Not Tested | 播放页页首改为当前媒体的解析标题，副标题标明本地视频；移除内容区重复的“本地播放 / VLC”标题，靠近原版播放头部信息层级。构建通过，但未从媒体库实际进入播放器观察标题裁切/行为；Mac 锁定，均 Not Tested。 |
| 2026-11-14 | iPad Pro 11-inch (M5) Simulator，iOS 27.2：RN 安装与启动 | `make build-ios-simulator`；`xcrun simctl install/launch/io screenshot` | Build passed with existing CocoaPods, React Native dependency-script and `react-native-safe-area-context` warnings; app launched; home screenshot captured | 启动后等待 5 秒观察到完整空库首页，截图见 [playback-defaults/ipad-home-launch.png](playback-defaults/ipad-home-launch.png)。仅证明 iPad Simulator 可启动及空库首页渲染；未交互打开设置、ActionSheet、重新打开提示或播放器，均 Not Tested。 |
| 2026-11-14 | 播放设置与重新打开行为对齐 | `npm run typecheck` / `npm run lint` / `git diff --check` | TypeScript passed; ESLint 0 errors / 7 existing inline-style warnings; diff check passed; native action sheet GUI and playback behavior Not Tested | 设置页新增重新打开（续播/询问/从头）、默认速度和画面适配选项，复用 `@orvex/settings/player-controls/v1`；旧数据无 reopen 时沿用原版默认的续播。普通打开从播放历史读取未完成进度，询问行为用原生 Alert 提供取消/从头/继续，明确的续播入口始终按其传入进度。偏好写入排队，读取等待先前写入完成，避免切页时读到旧值；播放页仍只以 VLC 确认的速度/适配写回。iPad 选项菜单使用触发行原生 view anchor。未运行 Jest；后续 `make build-ios-simulator` 通过且 app 在 iPad 模拟器启动，见相邻记录。设置页 ActionSheet、重新打开提示的交互和真媒体播放仍 Not Tested；Mac 当前锁定。 |
| 2026-11-14 | 首页续播区响应断点对齐原版：`npm run typecheck` / `npm run lint` / `git diff --check` | TypeScript passed; ESLint 0 errors / 7 pre-existing inline-style warnings; diff check passed; GUI Not Tested | 原版在首页可用宽度至少 950pt 且 `14pt` 经系统字号缩放后不超过 20pt 时，才并排显示续播主卡与横轨。RN 单独对续播区按窗口宽度减去首页左右 inset 计算可用宽度，并读取 `fontScale`；其它首页与媒体库断点不变。Mac 当前锁定，RN GUI/模拟器动态字体与窄分屏截图未测试；未运行 Jest。 |
| 2026-11-14 | RN 首页/各页标题字号对齐：原版源码与已存截图静态比对；`git diff --check` | Diff check passed; GUI Not Tested | 对照 Flutter `OrvexTheme` 的 28pt 页面标题、首页 16pt 区块标题、其他 20pt 区块标题、20pt 卡片标题与 12pt bodySmall 摘要，统一 RN 窄屏/宽屏层级。原版首页与 RN 图片分辨率和媒体数据状态不完全相同，未作运行时画面验收；Mac 当前锁屏，iPhone/iPad GUI 对照 Not Tested。 |
| 2026-11-14 | RN VLC 外置字幕最小闭环 | `make typecheck` / `make lint` / `npm test -- --runInBand` / `make build-ios-simulator` / `git diff --check` | Checks passed with warnings; GUI and real media Not Tested | 播放页新增 iOS 文件选择入口，限定 SRT/ASS/SSA/WebVTT；授权 URL 经 `NSFileCoordinator` 读取并原子复制到 `Application Support/Orvex/ExternalSubtitles/<session UUID>/`，不改变媒体 schema。原生校验 sessionId、requestId、view generation；VLC 3.7.5 公共 `addPlaybackSlave:type:enforce:` 将文件加入当前播放器，失败恢复之前的字幕 index 并清理新文件，成功后刷新 VLC 轨道快照；播放会话切换/释放时删除会话字幕副本；取消 picker 记录其自身身份并忽略迟到回调，过期复制仅清理所属空目录。现有“关闭字幕”及内嵌轨选项可关闭或切回，UI 状态报告取消/成功/失败。App Jest 覆盖命令的 session/generation、成功显示及过期代次和失败反馈；完整 10 suites / 33 tests 通过。TypeScript 通过；ESLint 0 errors、7 条动态样式 warnings；iOS Simulator build exit 0，保留 safe-area-context 字段顺序、RN 构建脚本与 CocoaPods 提示；diff check 通过。UIDocumentPicker security scope、File Provider 复制、VLC 实际字幕加载/轨道索引与 SRT/ASS/WebVTT 文件表现未用真实文件或 GUI 验收，均 Not Tested。 |
| 2026-11-14 | RN VLC 播放控制：速度、画面适配、内嵌音轨/字幕 | `make typecheck` / `make lint` / `npm test -- --runInBand` / `make build-ios-simulator` / `git diff --check` | Checks passed with warnings; GUI and real media Not Tested | 播放页加入原生 Liquid Glass 控制面板：VLC 速度 0.5/0.75/1/1.25/1.5/2，完整显示或按播放器 bounds 裁剪填满，内嵌音轨/字幕列举、切换及关闭。填满仅设置 `videoCropGeometry`，不改 aspect ratio 拉伸；横竖屏布局变化时按 bounds 重算。音轨/字幕分别等待实际可选 track index 或 `VLCMediaDelegate.mediaDidFinishParsing` 后标记 ready 并捕获各自默认轨道；未 ready 的空快照不写入默认值，真实 parse 后确认没有默认 ID 时 Auto 项禁用并给出说明。命令带 sessionId、递增 requestId 和原生视图 generation；原生回报应用/失败及 VLC rate readback，旧 session/generation 命令与快照静默丢弃。速度/适配偏好写独立 AsyncStorage 键 `@orvex/settings/player-controls/v1`，不改媒体 schema。Jest 10 suites / 33 tests 通过，含设置默认/非法值/持久化、session 命令、失败不持久化、旧 session 忽略及 JS 未 ready 快照禁用 Auto；TypeScript 通过；ESLint 0 errors、7 条动态样式 warnings；`make build-ios-simulator` exit 0，保留 RN safe-area-context、Xcode 脚本与 CocoaPods 提示；diff check 通过。原生 track-ready 分支不能由 Jest mock VLC 验证；未用 GUI 检查面板，没有真文件验证 VLC parse 回调、裁剪效果、速度支持、默认轨道和真实字幕/声音，均 Not Tested。 |
| 2026-11-14 | RN VLC 原生全屏 | `make typecheck` / `make lint` / `npm test -- --runInBand` / `make build-ios-simulator` / `git diff --check` | Checks passed with warnings; GUI and real media Not Tested | UIKit fullscreen VC 只承载原生播放器 Fabric view 内既有 `_videoView` 与 `_controlsContainer`；不移动 Fabric host、不建 RN Modal、不重建 VLCMediaPlayer，drawable 始终保持同一 video view。iPhone plist 允许 landscape；因此横屏也对应用其他页面可用，但那些页面的横屏布局尚未 GUI 验证。全屏请求 scene landscape，错误回调保持当前方向，退出后请求恢复进入前方向。状态栏在全屏隐藏，control container 使用 fullscreen safe area；视频点击显隐，播放时约 3 秒收起，拖动进度时不收起，后台取消 timer、回到 active 时显示并恢复计时。controls container 以 pass-through hitTest 让空白区域触达底层 video tap recognizer，控件本身仍可点；全屏按钮也会随 Reduce Transparency 偏好在原生玻璃与不透明背景间切换。source change、prepareForRecycle、dealloc 幂等归还视图并关闭全屏；presentation 动画期间 owner 释放时由 presentation completion 关闭 modal，dismiss 动画期间 owner 释放时由 dismiss completion 独立恢复方向，避免重复 dismiss。App Jest 验证事件同步的播放器 accessibility label；UIKit 生命周期竞态分支无法由 Jest 直接执行，依靠原生 simulator build 做编译验证；真实方向变化/VC 转场/视频连续性无法由 Jest 覆盖，GUI 与真媒体全屏 Not Tested。 |
| 2026-11-14 | RN 可见媒体帧缩略图与 iOS 缓存：`make typecheck` / `make lint` / `npm test -- --runInBand` / `make build-ios-simulator` / `git diff --check` | Checks Passed with warnings; GUI/media visual Not Tested | 新原生 `OrvexThumbnail` Fabric view 调用独立安全服务：相对路径验证共用播放器 `URLForRelativePath` 边界，不创建 `VLCMediaPlayer`；AVFoundation 提帧失败时尝试 MobileVLCKit 公共 `VLCMediaThumbnailer` delegate，成功和 timeout 一次性完成，失败静默回退占位。提取使用 preferred track transform、15%（上限 90 秒）、最大 480×270，JPEG 原子发布；缓存 key 为版本 + UUID + relativePath + size + mtime 的 SHA-256，`Caches/OrvexThumbnails` 单串行队列 LRU 限 128 MiB / 2000 项，cache hit 更新访问时间。根 ScrollView viewport + 横向轨道用共享 120ms 调度器；条目通过 `measureLayout(viewportHost)` 取嵌套坐标，只向 viewport/根 ScrollView 相交的项发起提帧；项离屏时恢复色块占位并清原生 UIImage，卸载时注销且不触发卸载后的 state 更新。接入续播主卡、横轨、最近添加、首页媒体库堆叠、媒体库网格/紧凑列表及播放记录；未修改 schema、UUID 或相对路径。单测覆盖长列表根可视框、嵌套 item 坐标、横向 offset 与滚动节流/卸载监听；完整 Jest 9 suites / 30 tests passed。`make typecheck` passed；ESLint 0 errors、7 条动态样式警告；iOS Simulator build passed，提示来自 RN safe-area-context 与 CocoaPods build scripts；diff check passed。未导入或生成素材，未安装设备。GUI锁定且无真实媒体素材，缩略图解码与各格式回退实际表现均 Not Tested；不能据此宣称真文件覆盖验收。 |
| 2026-11-14 | 减少透明效果用户偏好与系统跟随：`make typecheck` / `make lint` / `npm test -- --runInBand` / `make build-ios-simulator` / `git diff --check` | Passed with warnings; GUI visual Not Tested | 设置开关保存到独立 AsyncStorage 键；读取/监听 iOS reduce transparency 并在应用回到前台时重读。用户开关或系统状态开启时，RN 原生玻璃表面和 VLC 选择视频/播放按钮都使用按明暗主题选取的不透明背景；关闭时恢复 UIGlassEffect。单测覆盖偏好默认/持久化；App 测试覆盖开关和系统事件对原生 props 的影响，并检查 VLC controls 接收设置。`make typecheck` 通过；ESLint 0 errors、7 条动态样式警告；Jest 8 suites / 28 tests 通过；iOS Simulator 构建通过，包含 RN safe-area-context 编译器及常规构建脚本警告；diff check 通过。未改 schema 或依赖；未安装真机。未用 GUI 观察设置/玻璃降级效果。 |
| 2026-11-14 | 媒体库响应式网格列数与间距：`make typecheck` / `make lint` / `git diff --check` | Typecheck passed; lint 0 errors / 8 warnings; visual Not Tested | 使用原版约 174pt 的卡片宽度计算列数，并限制为 2–6 列；卡片比例仍为 2:3，间距调整为横向 16pt、纵向 22pt。类型检查通过、lint 0 错误 / 8 条动态样式警告、diff check 通过。当前模拟器媒体库为空，iPad 非空列数与卡片视觉未观察；未运行 Jest。 |
| 2026-11-14 | 播放记录页首说明：`make typecheck` / `make lint` / `git diff --check` | Typecheck passed; lint 0 errors / 8 warnings | 页首说明按原版改为“查看观看进度，继续上次播放。”不更改记录内容和播放行为。类型检查通过、lint 0 错误 / 8 条动态样式警告、diff check 通过；未在模拟器视觉检查，未运行 Jest。 |
| 2026-11-14 | 媒体库页首本地视频数量：`make typecheck` / `make lint` / `git diff --check` | Typecheck passed; lint 0 errors / 8 warnings | 页首摘要按原版显示 `${media.length} 部本地视频`，加载期间显示读取状态；列表筛选计数仍独立显示当前结果数量。未更改导入或过滤行为。类型检查通过、lint 0 错误 / 8 条动态样式警告、diff check 通过；本轮未在模拟器观察媒体库页，未运行 Jest。 |
| 2026-11-14 | 媒体库空态与搜索无结果文案：`make typecheck` / `make lint` / `git diff --check` | Typecheck passed; lint 0 errors / 8 warnings | 按原版更换空库与无匹配标题、说明；保留 RN 私有副本提示与播放器导入入口，空/搜索分支判断和媒体状态未改。类型检查通过、lint 0 错误 / 8 条动态样式警告、diff check 通过；本轮未在模拟器观察空态，也未运行 Jest。 |
| 2026-11-14 | 设置分组顺序与名称：`make typecheck` / `make lint` / `git diff --check` | Typecheck passed; lint 0 errors / 8 warnings; visual Not Tested | 按原版顺序排列外观、播放、首页、资料匹配、关于；将 RN 播放与番剧资料分组名改为“播放”“资料匹配”。不改变开关、偏好持久化或未接入功能状态。类型检查通过、lint 0 错误 / 8 条动态样式警告、diff check 通过；本轮未在模拟器打开设置页，未运行 Jest。 |
| 2026-11-14 | 播放记录页计数与空态说明：`make typecheck` / `make lint` / `git diff --check` | Typecheck passed; lint 0 errors / 8 warnings | 列表计数改用“条记录”；空态说明与前往媒体库按钮一致，提示从媒体库播放后查看进度。历史数据、排序和续播行为未更改。类型检查通过，lint 0 错误 / 8 条动态样式警告，diff check 通过；本轮未在模拟器交互验证，也未运行 Jest。 |
| 2026-11-14 | 媒体库搜索与网格标题排布：`make typecheck` / `make lint` / `git diff --check` | Typecheck passed; lint 0 errors / 8 warnings; visual Not Tested | 按原版将搜索框置于“全部视频”与筛选数量之前，导入操作保留在页首；空/有结果分支和媒体点击行为未更改。类型检查通过，lint 0 错误 / 8 条动态样式警告，diff check 通过。模拟器未观察媒体库页，未运行 Jest。 |
| 2026-11-14 | 首页媒体库入口的非空预览堆叠：`make typecheck` / `make lint` / `git diff --check` | Typecheck passed; lint 0 errors / 8 warnings; visual Not Tested | 空库保留原集合符号；有媒体时按最近导入顺序显示最多三个色块类型占位并层叠，媒体身份和点击入口不变。与原版入口中多张封面的层次布局对齐；尚不是视频帧缩略图或 Bangumi 海报。当前模拟器媒体库为空，非空视觉未测；未运行 Jest。 |
| 2026-11-14 | 播放记录空态导航：`make typecheck` / `make lint` / `git diff --check` | Typecheck passed; lint 0 errors / 8 warnings | 将空播放记录操作改为前往媒体库，遵循原版空态导航；有记录时续播点按与数据不变。类型检查通过、lint 0 错误 / 8 条动态样式警告、diff check 通过；空历史点按本轮未在模拟器观察，未运行 Jest。 |
| 2026-11-14 | 首页续播轨道与 iPad 宽屏排布：`make typecheck` / `make lint` / `git diff --check` | Typecheck passed; lint 0 errors / 8 warnings; non-empty visual Not Tested | 去除 RN 原有 2/3 项上限，保留所有有对应媒体的未完播历史；续播轨道改为可横向滚动，宽屏且有多条续播时与主卡并排，窄屏上下排布。未更改历史排序、续播筛选、媒体 UUID 或播放行为。当前模拟器媒体库为空，非空并排比例、横向滑动和大字号边界未做运行时观察；未运行 Jest。 |
| 2026-11-14 | 首页空库统计文案对齐：`make typecheck` / `make lint` / `git diff --check` + iPhone 17、iPad Pro 11-inch (M5) / iOS 27.2 Simulator | Typecheck passed; lint 0 errors / 8 warnings; screenshots observed | 加载时显示读取状态；空库显示“添加视频，建立你的媒体库。”；有媒体时显示文件数与续播数，无未完播项或关闭续播时显示“随时开始观看”。截图：[iPhone](home-layout/iphone17-home-header-empty.png)、[iPad](home-layout/ipad-home-header-empty.png)。模拟器当前无媒体；非空分支按原版源码静态核对，未运行 Jest。 |
| 2026-11-13 | `npm ci` | Passed | RN 0.88.1 锁定依赖安装成功 |
| 2026-11-13 | `pod install --project-directory=ios` | Passed | New Architecture codegen 和 MobileVLCKit 3.7.5 XCFramework 集成成功 |
| 2026-11-13 | `make typecheck` | Passed | TypeScript 检查通过 |
| 2026-11-13 | `make lint` | Passed with warnings | ESLint 退出码 0；`App.tsx` 有 4 条动态样式 `react-native/no-inline-styles` 警告 |
| 2026-11-13 | `make build-ios-simulator` | Passed with dependency warnings | Xcode 27.2 / iOS 27.2 SDK，iOS 26 deployment target；arm64 与 x86_64 Simulator slices 编译。React Native/Pods headers 有编译器警告，CocoaPods 提示 RN 后续将弃用直接运行 `pod install` |
| 2026-11-13 | `xcodebuild -quiet -workspace ios/OrvexRN.xcworkspace -scheme OrvexRN -configuration Release -destination 'generic/platform=iOS' -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO build` | Passed (unsigned) | Release device slice 编译通过；产物含 `main.jsbundle`，Bundle ID 为 `dev.orvex.orvex.rn`。签名与设备安装尚未执行 |
| 2026-11-13 | iPad Pro 11-inch (M5) Simulator / iOS 27.2 | Partial | App launched with Metro; home and native Liquid Glass/Player views rendered. File picker playback, dark mode, rotation and iPhone layout not checked. Screenshot is local build output only. |
| 2026-11-13 | `MobileVLCKit 3.7.5` 归档检查 | Partial | 设备/模拟器 XCFramework slices 与 LGPL 许可已确认；归档文档中的 libVLC 版本标注过旧，二进制字符串显示 3.0.24；尚未查询运行时版本 |
| 2026-11-14 | RN 四入口媒体 UI | Implemented; visual behavior Not Tested | 首页显示真实最近添加和续播内容，媒体库展示已导入副本，播放记录可点播续播；无媒体时显示诚实空状态，不填充假数据。文件夹扫描、资料和播放偏好尚未接入。外观偏好已持久化；新界面尚未由 GUI 模拟器观察 |
| 2026-11-14 | 外观偏好持久化：`make typecheck`、`make lint`、`npm test -- --runInBand` | Passed with warnings | TypeScript 检查通过；ESLint 0 errors、6 条原有动态样式 warnings；Jest 3 suites / 7 tests 全部通过。AsyncStorage 保存 `system`/`light`/`dark`；冷启动加载、缺失或未知值回退到 system。快速切换串行保存，读写失败显示状态提示；iOS 设置重启与系统外观联动尚未通过 GUI 验收 |
| 2026-11-14 | `npm test -- --runInBand` | Passed | 2 suites / 5 tests；包括 AsyncStorage 持久化往返、坏记录隔离、Unicode 文件名、媒体 UUID 与路径匹配、同标题文件身份分离、历史上限与结束归零 |
| 2026-11-14 | AsyncStorage 3.1.1 + CocoaPods/codegen | Passed | 精确依赖 3.1.1 已加入锁文件；Fabric event emitter codegen 成功，Pods 集成完成。由于新 Pod 默认 deployment target 为 13.0 曾导致首轮构建失败，Podfile post_install 现统一 Pods target 到用户选定的 iOS 26.0 |
| 2026-11-14 | RN schema v1 行为与恢复边界 | Implemented; device recovery Not Tested | 媒体副本写入 `Documents/Imports/<UUID>/<safe filename>`；JS 仅持久化 UUID/相对路径，checkpoint 单位为毫秒、最多保留 100 个 UUID 历史。没有旧 RN 私有数据可迁移；不导入 Flutter 私有数据。无法解析的顶层 JSON/未知 schema 读取为空库，坏条目单独丢弃；本地模拟测试不等于真机重启恢复 |
| 2026-11-14 | 首页首屏布局对齐 / iPad Pro 11-inch (M5) Simulator / iOS 27.2 | Partial | 原版参考图 [after-834-light-top.png](../../../Orvex/docs/verification/home-polish/after-834-light-top.png) 的首页统计、搜索/导入、续播、本地媒体库和最近添加结构已落地；本轮按参考缩小 iPad 宽屏品牌标记、页面与分区标题，顶部操作合为原生 Liquid Glass 胶囊（44 pt 按钮），底部导航收至约 500×56 pt（标签触控区至少 48 pt）。最新 Metro bundle 空库截图为 [ipad-home-polished.png](home-layout/ipad-home-polished.png)。仅观察空库布局与底部导航；导入后网格、搜索/导入点击和手机尺寸仍未测试 |
| 2026-11-14 | iPad Simulator AsyncStorage 运行时诊断 | Initially Failed; Fixed | `xcrun simctl spawn <本地标识> log show --last 3m --style compact --predicate 'process == "OrvexRN" AND (eventMessage CONTAINS[c] "Failed to load Orvex" OR eventMessage CONTAINS[c] "AsyncStorage")'` 捕获 `Native module is null, cannot access legacy storage`。linker 和 codegen artifacts 已存在，但生成的 `RCTModuleProviders.mm` 映射为空；原因是 RN 0.88 的 provider list 没有注册 `RNAsyncStorage`，不是数据库或 appData 损坏。 |
| 2026-11-14 | AsyncStorage provider 修复 / `make build-ios-simulator` | Passed with warnings | 新增 app-owned `OrvexRNDependencyProvider`，将已链接的 AsyncStorage module 注册为 `RNAsyncStorage`，在 `SceneDelegate` 使用；没有改 node_modules、Pods 或生成文件，也未清除/重装模拟器 appData。构建通过，保留 React Native/Pods 编译警告及 CocoaPods 弃用提示。 |
| 2026-11-14 | AsyncStorage 模拟器运行时读写与进程重启恢复 | Passed | 在 iPad Pro 11-inch (M5) / iOS 27.2 Simulator 连接 Metro，使用临时开发探针只对外观键 `@orvex/settings/appearance/v1` 写入 `dark`；`simctl terminate` 后再次 `simctl launch`，画面恢复深色，证明值已写入并跨进程保存。之后将同一键恢复为 `system`，再次终止/启动后回到浅色；当前源码已移除探针，appData 保留。截图：[深色恢复](asyncstorage-runtime/appearance-dark-after-relaunch.png)、[恢复 system](asyncstorage-runtime/appearance-system-restored.png)。结束前的 Unified Log 查询未发现 AsyncStorage 模块错误。此项不覆盖导入媒体/播放历史真机恢复。 |
| 2026-11-14 | iPad 宽屏首页精修 | `make typecheck` / `make lint` / `git diff --check` + iPad Pro 11-inch (M5) Simulator / iOS 27.2 | TypeScript 检查通过；ESLint 0 errors、9 条动态样式 warnings；diff check 通过。最新 bundle 截图保存于仓库 `home-layout/ipad-home-polished.png`；空库首页、标题层级、头部胶囊和约 500×56 pt 浮动导航已肉眼观察。 |
| 2026-11-14 | `make typecheck` / `make lint` / `make build-ios-simulator` | Passed with warnings | TypeScript 通过；ESLint 0 errors、6 条 `react-native/no-inline-styles` warnings；iOS Simulator build 通过。RN/Pods nullability、safe-area 编译警告，以及 CocoaPods 直接调用弃用提示和脚本阶段重复执行提示仍存在 |
| 2026-11-14 | RN 媒体库网格：`make typecheck` / `make lint` / `npm test -- --runInBand` / `git diff --check` | Checks Passed with warnings; visual Not Tested | 将旧的剧集/文件夹占位切换改为真实文件名大小写无关过滤、结果计数、2:3 色块卡片网格和常驻导入按钮；卡片回调原 `ImportedMedia` 对象（含同一 UUID），不新增媒体字段或伪造作品信息。网格列数按可用宽度调整。最新 Metro 启动并由 iPad Pro 11-inch (M5) / iOS 27.2 Simulator 进程连接，日志确认连到本机 8081；Mac 锁屏且无法打开 Simulator GUI，故没有肉眼确认空库/搜索布局。真实非空数据态未验证，也未导入素材或改动 appData。 |
| 2026-11-14 | 首页继续观看偏好：`make typecheck` / `make lint` / `npm test -- --runInBand` / `git diff --check` | Passed with warnings; visual Not Tested | 新增 AsyncStorage 偏好键 `@orvex/settings/show-continue/v1`，缺失/未知值默认开启；关闭后隐藏继续观看标题与历史轨道，首页仍显示原版式空状态导入 Hero，播放记录数据不变。TypeScript 通过；ESLint 0 errors、9 条动态内联样式 warnings；当时 Jest 4 suites / 9 tests 全通过（含偏好开关持久化往返）；diff check 通过。GUI 冷启动恢复、开关后首页实际布局观察未执行；未导入素材或改动 appData。 |
| 2026-11-14 | RN iPhone 首页顺序与空状态对齐：`make typecheck` / `make lint` / `npm test -- --runInBand` / `git diff --check` + iPhone 17 / iOS 27.2 Simulator | Checks Passed with warnings; empty-state screenshot observed | 将最近添加（最多 8 项）移到本地媒体库入口前，并仅在存在真实导入媒体时显示；空库不再显示最近添加空卡片。无可续播内容时按原版纵向显示图标、说明与导入按钮；关闭“显示继续观看”时源码保留空状态 Hero、隐藏标题和历史轨道。`make typecheck` 通过；ESLint 0 errors、9 条动态样式 warnings；Jest 4 suites / 9 tests 通过；diff check 通过。iPhone 17 / iOS 27.2 Simulator 通过 Metro 加载当前 JS，空库首页截图：[iphone17-home.png](home-layout/iphone17-home.png)；观察到 Hero 与媒体库入口布局，空库无最近添加占位，浮动导航留有滚动底部间距。未导入媒体、未改 appData；非空近期网格及 `showContinue=false` 未在运行时展示。 |
| 2026-11-14 | RN 播放记录卡片补进度与时间：`make typecheck` / `make lint` / `npm test -- --runInBand` / `git diff --check` | Passed with warnings; visual Not Tested | 类型检查通过；ESLint 0 errors、9 条 `react-native/no-inline-styles` warnings；Jest 3 suites / 7 tests 全通过；diff check 通过。使用现有 `positionMs`、`durationMs` 与 `updatedAtMs` 展示播放进度条、今日/昨日或本地日期时间；无效时间显示“最近播放时间未知”，比例限制在 0–100%。未修改持久化 schema、完成状态推断或续播回调。Mac 锁屏阻止打开 Simulator GUI；非空记录卡视觉观察 Not Tested。 |
| 2026-11-14 | 首页续播轨仅保留未完播记录：`make typecheck` / `make lint` / `npm test -- --runInBand` / `git diff --check` | Passed with warnings | 主卡与紧凑续播轨共用 `isContinuingPlayback`，只取 `0 < positionMs < durationMs`；结束后 position 归零的记录仍留在持久化历史，播放记录页保持展示全部有效记录。TypeScript 通过；ESLint 0 errors、9 条动态样式 warnings；Jest 4 suites / 10 tests 通过，含零位置、正常进度、达到/超过总时长边界；diff check 通过。模拟器没有混合未完播/已结束记录，筛选差异仅由单元测试覆盖。|
| 2026-11-14 | 标签栏 SF Symbols：`make typecheck` / `make lint` / `npm test -- --runInBand` / `make build-ios-simulator` / `git diff --check` + iPhone 17、iPad Pro 11-inch (M5) / iOS 27.2 Simulator | Build/checks Passed with warnings; icon screenshots observed | 新增 Fabric `OrvexSymbol`，以 UIKit `UIImage.systemImageNamed` 绘制标签栏图标：`house`、`play.rectangle.on.rectangle`、`clock.arrow.circlepath`、`gearshape`，选中态使用相应填充符号；缺失符号回退 `questionmark.circle`。未新增依赖。TypeScript 通过、ESLint 0 errors / 9 warnings、Jest 4 suites / 10 tests、iOS Simulator 构建通过；构建保留既有 RN safe-area / CocoaPods 脚本提示。iPhone 首页截图：[iphone17-home-symbols.png](home-layout/iphone17-home-symbols.png)，iPad 首页截图：[ipad-home-symbols.png](home-layout/ipad-home-symbols.png)；两个尺寸的四个系统图标均实际渲染，齿轮不再是 emoji。真机和 iOS 26 运行时未测。 |
| 2026-11-14 | 常用原生 SF Symbols：`make typecheck` / `make lint` / `npm test -- --runInBand` / `make build-ios-simulator` / `git diff --check` + iPhone 17、iPad Pro 11-inch (M5) / iOS 27.2 Simulator | Build/checks Passed with warnings; home screenshots observed | 首页搜索/添加、库搜索前缀、导入按钮、集合/空态图标、媒体封面播放/音乐标记和外观选择标记改由 `OrvexSymbol` 绘制。搜索、添加、集合符号显示在两设备首页截图：[iPhone](home-layout/iphone17-icons-complete.png)、[iPad](home-layout/ipad-home-icons-complete.png)；没有导入媒体，因此封面类型和非空/无结果状态未在运行时触发。TypeScript 通过；ESLint 0 errors、8 条既有动态样式 warnings；Jest 5 suites / 16 tests 通过；iOS Simulator 构建通过，保留既有 safe-area 与 CocoaPods 脚本提示。 |
| 2026-11-14 | RN 文件名解析与本地标题/集数显示：`make typecheck` / `make lint` / `npm test -- --runInBand` / `git diff --check` | Passed with warnings; non-empty visual Not Tested | 新增纯函数解析常见动画发布文件名的标题、集数、季数、年份，并清理发布组与编码标签；首页和媒体库卡片展示本地解析结果，媒体搜索仍使用原始完整文件名，播放回调与存储仍用原 UUID/路径。无联网匹配，不改 schema，不合并同名副本。TypeScript 通过；ESLint 0 errors、9 条动态样式 warnings；Jest 5 suites / 16 tests 通过，含中文方括号组、SxxExx、四位集数/年份、技术标签和短名称；diff check 通过。模拟器库为空，非空显示布局 Not Tested。 |
| 2026-11-14 | RN 文件名标题显示统一：`make typecheck` / `make lint` / `npm test -- --runInBand` / `git diff --check` | Checks Passed with warnings; non-empty visual Not Tested | 续播主卡、紧凑续播项、播放记录行统一使用本地解析标题/集数；搜索和无障碍标签保留完整原文件名。解析无标题时回退到 basename，Jest 增加路径输入的 basename 回退断言。TypeScript 通过；ESLint 0 errors、9 条 `react-native/no-inline-styles` warnings；Jest 5 suites / 16 tests 通过；diff check 通过。模拟器库为空，非空视觉未测。 |
| 2026-11-14 | RN 媒体库“仅未播放”筛选：`make typecheck` / `make lint` / `npm test -- --runInBand` / `git diff --check` | Checks Passed with warnings; device visual Not Tested | 以当前 `mediaId` 对应的任意播放记录判定已播放，完播归零仍排除；查询与筛选组合，计数和空状态按组合结果显示；空库继续显示原始导入引导，未加载或空库时隐藏筛选开关。搜索或筛选激活时栏目标题为“当前结果”，否则为“全部视频”。新增原生玻璃风格、`switch` 无障碍角色及已勾选状态的开关。未改 schema。TypeScript 通过；ESLint 0 errors、8 条 `react-native/no-inline-styles` warnings；Jest 6 suites / 19 tests 通过，新增 3 项覆盖无历史、完播归零和筛选/搜索组合；diff check 通过。未安装真机或导入素材。 |
| 2026-11-14 | RN iPad 根内容响应 inset：`make typecheck` / `make lint` / `npm test -- --runInBand` / `git diff --check` | Checks Passed with warnings; device visual Not Tested | 根内容 padding 按 tab 对齐原版：首页、播放记录和设置按窗口宽度 4% 计算并 clamp 到 16–48pt；媒体库宽度小于 600pt 时为 20pt，否则为 36pt，网格可用宽度按同一 inset 扣除两侧留白。现有 safe-area padding、maxWidth 1440 与宽屏排布未改。TypeScript 通过；ESLint 0 errors、7 条 `react-native/no-inline-styles` warnings；Jest 6 suites / 19 tests 通过；diff check 通过。未做设备视觉观察。 |
| 2026-11-14 | RN 媒体库按解析标题与集数搜索：`make typecheck` / `make lint` / `npm test -- --runInBand` / `git diff --check` | Checks Passed with warnings | 媒体库查询现在匹配原始文件名及本地 `animeDisplayTitle` 派生标题/集数，并继续叠加“仅未播放”历史过滤；未接入 Bangumi 或改动媒体身份。TypeScript 通过；ESLint 0 errors、7 条 `react-native/no-inline-styles` warnings；Jest 6 suites / 20 tests 通过，增加对 `Show - 01 [1080p].mkv` 按“第 1 集”和原文件名搜索及完播过滤组合的覆盖；diff check 通过。 |
| 2026-11-14 | RN 媒体库海报网格/紧凑列表切换：`make typecheck` / `make lint` / `npm test -- --runInBand` / `git diff --check` | Checks Passed with warnings; device visual Not Tested | 按文件显示，不做作品聚合；工具区增加可访问的原生玻璃布局切换，列表复用 `MediaRow` 并以导入日期为副标题。左侧显示 42×63pt（2:3）的色块/标题占位，不是真实视频缩略图；播放记录行仍保留原图标。模式保留在 `HomeScreen` 本次运行状态，筛选、解析标题和 UUID 点播保持一致。App 层 Jest 验证网格切列表、封面比例、跨 tab 保留及点按后向 VLC bridge 传递同一 media UUID。TypeScript 通过；ESLint 0 errors、7 条 `react-native/no-inline-styles` warnings；Jest 6 suites / 21 tests 通过；diff check 通过。未安装设备。 |
| 2026-11-14 | RN 媒体库最近添加/名称排序：`make typecheck` / `make lint` / `npm test -- --runInBand` / `git diff --check` | Checks Passed with warnings | 默认按 `importedAtMs` 降序；名称按 Flutter `naturalCompare` 数字段规则比较，不将长数字转换成有限精度数；相同名称保持输入顺序。提供最近添加/名称和升/降序选择，切换字段时分别采用添加降序、名称升序默认方向；再次选择当前字段保持方向。排序在搜索/未播放筛选后应用，网格/列表共用结果，状态仅在本次运行保存。未提供年份/评分选项。纯函数用例覆盖默认/名称/方向/超长数字/同名稳定及筛选组合；App 层覆盖字段和方向控件、网格/列表、跨 tab 状态与原 UUID 点播。TypeScript 通过；ESLint 0 errors、7 条 `react-native/no-inline-styles` warnings；Jest 7 suites / 25 tests 通过；diff check 通过。 |
| 2026-11-14 | RN 播放记录独立续播/从头播放操作：`make typecheck` / `make lint` / `npm test -- --runInBand` / `git diff --check` | Checks Passed with warnings | 历史行改为外层玻璃容器，主信息区与尾部播放控件为同级 Pressable，避免嵌套点击。两处都按 `isContinuingPlayback` 计算开始位置：`0 < positionMs < durationMs` 传当前进度并显示“继续播放”，否则显示“从头播放”并传 0。没有增加 `completed` 字段或推断完播。App 层 Jest 覆盖正常进度的整行/尾部点击、零进度尾部点击、位置等于总时长的整行点击，并核对传给 VLC bridge 的 `startPositionMs`；既有 `isContinuingPlayback` 用例也覆盖超过总时长。TypeScript 通过；ESLint 0 errors、7 条 `react-native/no-inline-styles` warnings；Jest 7 suites / 26 tests 通过；diff check 通过。 |
| 2026-11-14 | RN 本地派生作品/分集视图与 P2 修正：`make typecheck` / `make lint` / `npm test -- --runInBand` / `git diff --check` | Checks Passed with warnings; visual Not Tested | selector 只接受明确集号语法（SxxExx、方括号集号、EP/E、中文第 N 集、带空格的连字符集号），The 100/101 等裸尾随数字不用于分组；season 缺省与 season 1 归一到同组，season>1 和年份仍隔离。同名副本保留各自 UUID，按集序排序。媒体库作品/文件切换可打开分集；筛选只决定作品概览是否出现，详情仍完整显示分集，“播放第一集”及单集操作均向播放器传原媒体 UUID。作品模式下未聚合单文件以扩展名剥离后的原 basename 显示，例如 The 100、Show 07。首页最近添加仍按导入文件展示最多 8 项；因没有已确认的 Bangumi subject，当前不按本地标题聚合首页 recent work。未改 `@orvex/library/v1`、媒体路径、UUID 或 history；未接 Bangumi。TypeScript 通过；ESLint 0 errors、7 条既有动态样式 warnings；Jest 11 suites / 38 tests 通过，含裸数字误判、season混合、筛选后仍显示全集、首集播放及网格/列表 basename 标题回归；`git diff --check` 通过。模拟器非空库视觉观察、真机和真实媒体播放 Not Tested。 |
| 2026-11-14 | `xcrun simctl install <本地标识> build/DerivedData/Build/Products/Debug-iphonesimulator/OrvexRN.app` + `xcrun simctl launch <本地标识> dev.orvex.orvex.rn` | Partial | iPad Pro 11-inch (M5) / iOS 27.2 Simulator 安装成功，启动命令返回进程号；当前环境无 Simulator GUI，无法确认界面已渲染或点击新导航。RN Metro 已启动并开始打包，无错误输出；视觉与交互验收仍 Not Tested |
| 2026-11-14 | About 开源许可清单 | `node scripts/generate-open-source-licenses.cjs` / `make typecheck` / `make lint` / `make build-ios-simulator` / `git diff --check` | Checks/build passed with existing warnings; GUI Not Tested | 设置页增加可点击“开源许可”入口，以 iOS `pageSheet` 展示可滚动依赖清单和可选择的许可文本详情；页面复用原生 `UIGlassEffect` 表面。生成脚本从非 dev lock entries 输出 446 个去重包元数据及找到的许可文件，并内嵌 CocoaPods acknowledgements Markdown 全文（29,994 bytes）。40 个包未找到按文件名识别的许可文本，仍保留其包自带声明；生成器不从 README 推断文本。TypeScript 通过；ESLint 0 errors、7 条既有 inline-style warnings；iOS Simulator 构建通过，保留 CocoaPods、安全区 C++、RN 构建脚本等既有提示；diff check 通过。未运行测试；GUI、实际打开许可页与真机均 Not Tested。 |
| — | 签名及真机安装 | Not Tested | iPad Pro 2022 与 iPhone 17 Pro Max 当前均显示 unavailable；`make install-device DEVICE=<udid>` 已准备，设备恢复连接后可运行 |
| — | MobileVLCKit 真文件播放/声音/字幕 | Not Tested | 桥接已接入；尚未选取自备媒体完成端到端播放验收 |
| — | 物理设备播放 | Not Tested | 使用用户自备视频和字幕后验收 |

记录时写出确切命令、RN/VLC/Xcode 版本、模拟器/设备型号、OS、媒体格式与用户观察。未执行项保留 `Not Tested`。

## Bangumi metadata Phase A 基础模块（2026-11-14）

- 范围：新增 `animeModels` 防御式 subject/episode/record/cache 解析、独立 AsyncStorage 键 `@orvex/metadata/anime/v1` 与只读 Bangumi v0 client；subject summary 限 2,000 字符，query-cache 最多 200 项且序列化 JSON 不超过 512 KiB，超限从最旧缓存开始淘汰，不删除确认记录。此切片未接入 UI、controller、媒体库或播放链路。subject 关联/候选只接受 `type=2` 动画；`getEpisodes` 明确用 `type=0` 读取正片，特别篇等其他 type 暂未请求。客户端默认 User-Agent 为 `OrvexRN/1.0 (iOS; dev.orvex.orvex.rn)`，来自 iOS `MARKETING_VERSION=1.0` 与 RN Bundle ID，不包含个人设备用户名。客户端不会下载海报；目前仅解析 HTTPS 海报元数据，后续图片请求必须另加主机和重定向白名单。
- 检查：`npm run typecheck` 通过；`npx jest src/metadata --runInBand --watch=false` 通过（3 suites / 14 tests，覆盖 summary 截断、缓存 200 项/512 KiB 上限及保留确认记录、未来 schema 拒写、API 请求最小间隔、检索体与分页过滤、episode type/subject 边界、429 Retry-After、取消/超时和非法响应）；`npm run lint` 0 errors，7 条既有 `App.tsx` inline-style warnings。未改原生代码，未运行 iOS build；UI、真实网络/真机与实际 Bangumi 配额行为均 Not Tested。

## Bangumi metadata Phase B1 控制层（2026-11-14）

- 范围：增加显式名称/别名精确匹配器和季、年份、分集上界冲突检查；controller 串行处理自动候选，支持取消、重试、手动搜索、确认/忽略及媒体变更后的过期结果保护。只有分页完整且唯一精确匹配才自动确认；未知或不完整分页进入待确认。metadata 总快照限 4 MiB，先清查询缓存，再清可重建候选；保留人工确认和已匹配关联，超出保护数据预算时拒绝覆盖并回报错误。未接设置或媒体库 UI。
- 检查：`npm run typecheck` 通过；`npx jest src/metadata --runInBand --watch=false` 通过（5 suites / 35 tests）；`npm run lint` 0 errors、7 条既有 `App.tsx` inline-style warnings；`git diff --check` 通过。未改原生代码，未运行 iOS build；Bangumi 真实网络及 UI/真机行为 Not Tested。

## Bangumi metadata Phase B2 设置与人工确认 UI（2026-11-14）

- 范围：设置页接入自动匹配开关、当前队列/处理状态、失败/未找到重试和匹配状态/查询缓存本地保存说明；仅在 `libraryReady` 后成功初始化 `MetadataController`，初始化失败会展示错误和重试入口，成功前禁用写操作。订阅快照并在 HomeScreen 卸载时取消请求。媒体库文件/作品网格、紧凑行和 WorkDetail 有资料入口；pageSheet 支持查看当前记录/候选及组内状态摘要、编辑解析标题并搜索、获取 subject 详情后确认、手动 ID、重试、替换关系和忽略。请求结果按 AbortSignal、查询修订号和当前 request identity 过滤；组操作明示作用范围，`confirmMany`/`ignoreMany` 单次持久化，保存失败回滚整组并恢复受影响的自动队列项，逐文件人工决定优先保留。成功/部分保留结果留在 sheet 展示。检索仅发送解析后的片名，不发送路径、视频或字幕；候选图片只显示 HTTPS `lain.bgm.tv` host，其他地址用占位，不作下载或缓存。未改 library schema、Bangumi 自动匹配规则、播放器或 C 阶段资料卡/首页聚合。
- 检查：`npm run typecheck` 通过；`npx jest src/metadata --runInBand --watch=false` 通过（6 suites / 44 tests，包含初始化前拒绝写入/搜索、批量确认保留单文件人工关联、单次写入、整组失败回滚和恢复原 manual retry 队列项、UI 查询隐私/分组提示/候选确认、旧标题搜索响应隔离、元数据快照变化时保留编辑表单、关闭重开时旧请求不影响新 spinner，以及设置开关/重试回调）。`npm run lint` 0 errors、7 条既有 `App.tsx` inline-style warnings；新 metadata 组件未新增 inline-style warnings。`git diff --check` 通过。未运行 iOS build，未观察 iPad/iPhone pageSheet，未访问真实 Bangumi API；海报实际加载、真实网络、iOS/iPadOS 真机行为仍 Not Tested。

## Bangumi metadata Phase C 作品资料展示与首页聚合（2026-11-14）

- 范围：新增纯 selector，将当前有效、已确认且 subject `type=2` 的关联用于作品/文件列表和 Home recent。手工关系允许文件重命名后保持；自动关系需 matcher version、解析查询与媒体 fingerprint 均当前。自动 series 聚合要求已知总集数大于 1；人工确认的 TV subject 总集数缺失时，可按明确集号语法聚合；自动记录未知上界时保持 UUID 单项。电影/非 series、无集号、待确认与不同 subject 的条目保持独立 UUID，重复 UUID 输入去重。作品详情按本地 season/episode 排序，未知集数稳定放尾；组代表项以原输入顺序中导入时间最新者决定。单集、电影和“播放第一集”仍使用原媒体 UUID。
- Home 对全库聚合并按最近导入排序后取最多 8 项；确认 series 和确认的电影/非 series 展示 Bangumi 标题、2:3 海报、年份、评分和来源，series 打开作品详情、单项仍播放该文件；资料入口分别作用于同组或单 UUID。未确认条目沿用 `animeDisplayTitle` 与本地缩略图。WorkDetail 仅保存所选 key 并从最新 library/metadata 重派生；关联更改/忽略后详情随之更新，key 消失或媒体被移除时回到列表。媒体库搜索 label/placeholder 为“搜索作品或文件名”，查询纳入当前确认 subject 的原名、中文名和 aliases。远端图片只允许 `https://lain.bgm.tv` 并由 viewport 可见性触发，失败回退本地缩略图/占位；不缓存海报文件。
- 检查：`npm run typecheck` 通过；`npx jest src/metadata __tests__/animeFilename.test.ts __tests__/App.test.tsx --runInBand --watch=false` 通过（9 suites / 67 tests，包含忽略关联后详情回到列表用例）；`npm run lint` 通过（0 errors、7 条既有 `App.tsx` `react-native/no-inline-styles` warnings）；`git diff --check` 通过。普通尾随数字如 `The 100`/`Show 07` 保持片名，3–4 位零填充尾数（如 Conan 0615）保留作集号语法；显式集号模式未改变。matcher version 从 1 升至 2 以使旧自动结果失效重查、保留人工关系。增加 TV 总集数未知/自动未知上界、Conan 语法、实时关联更改和确认非 series 单项 UUID 播放覆盖。未运行 iOS 构建；非空 GUI 页面、真实网络和 iPad/iPhone 真机行为 Not Tested。

## Bangumi metadata Phase D iOS Simulator 启动检查（2026-11-14）

- 命令：`make build-ios-simulator`；`xcrun simctl install <本地标识> build/DerivedData/Build/Products/Debug-iphonesimulator/OrvexRN.app`；`xcrun simctl launch <本地标识> dev.orvex.orvex.rn`；`xcrun simctl io <本地标识> screenshot /tmp/orvex-rn-ipad-sim.png`。
- 结果：iOS Simulator Debug build 成功；MobileVLCKit 3.7.5 bootstrap SHA-256 校验通过。Xcode 输出 operating-system placeholder、libtool 无符号对象、`react-native-safe-area-context` designated initializer 顺序及脚本重复运行提示，但无构建错误。iPad Pro 11-inch M5 / iOS 27.2 模拟器成功安装和启动；截图显示首页空库与 iPad 宽屏布局。截图只证明空库首屏渲染，未验证非空 media cards、Bangumi sheet、点击行为、真实 API、音视频或真机表现。
- 实体 iPad Pro 2022 与 iPhone 17 Pro Max 在 `xcrun devicectl list devices` 中均为 `unavailable`；未签名安装到物理设备。该 RN 仓库要求物理设备安装符合 RN 当前授权范围，原 Flutter 仓库既有授权不自动转用。设备、非空媒体、真请求和画面/声音验收均 Not Tested。

## Bangumi confirmed-work playback queue（2026-11-14）

- 范围：从已确认 Bangumi 分集作品详情启动播放时，将当前作品的有序 `ImportedMedia` 列表保留为播放器会话快照；播放页提供上一集、下一集和原生 `pageSheet` 选集，切换仍按原媒体 UUID/现有 sessionId 管理。手动切到另一 UUID 前，用当前 session 的最新有效 frame 更新对应 history 并排入本地持久化；`ended` frame 不重复 checkpoint，避免覆盖结束事件写下的零位置完成记录。设置页“自动播放下一集”默认关闭并保存在现有播放器偏好键；旧偏好 JSON 缺字段时回退关闭。自动推进只接受同一已确认队列中唯一、明确的相邻集号：同季集号 +1，或下一季第 1 集；未知、跳集和重复目标集号不会自动推进。手动选集允许到队列任意条目。队列只在启动时读取确认作品文件快照；后续忽略/替换资料不动态重排该会话队列，但 UUID 与媒体路径仍沿用库内原条目，因此该条目在其仍存在时继续可播放。Flutter 的 `PlaybackSession` 同样把 playlist 保存为不可变会话列表，手动选集沿用该列表；RN 本轮尚未实现原生全屏 VLC 控件内选集。
- 检查：`npm run typecheck` 通过；`npm test -- --runInBand --watch=false src/media/playbackQueue.test.ts __tests__/playerPreferenceStore.test.ts __tests__/App.test.tsx` 通过（3 suites / 15 tests）；Jest 报告测试结束后有异步句柄，并在约 41 秒后以退出码 0 结束。`npm run lint` 0 errors、7 条既有 `App.tsx` 动态样式 warnings；`git diff --check` 通过。未运行 iOS build、未启动模拟器、未安装或启动真机；非空 iPad 视觉、真实媒体播放与声音/字幕切换均 Not Tested。
- 主线程复核（2026-11-14）：`npm run typecheck`、同一目标 Jest 命令、`npm run lint`、`git diff HEAD~4..HEAD --check` 和 `make build-ios-simulator` 均通过。Jest 本次退出码 0，仍显示异步句柄提示；Lint 仍为 0 errors / 7 warnings。iOS Simulator build 成功，MobileVLCKit 3.7.5 校验通过；Xcode 保留安全区 C++ 字段顺序、libtool 空对象、scheme placeholder 和构建脚本重复运行提示。独立代码复核先发现并修复两条 P2（切集前缺少最新进度 checkpoint；关闭后迟到 ended 可能自动重开及 ended 位置被覆盖），最终复核无 P1/P2。未安装或启动真机。主机桌面当前锁定，原版 App 和新增选集 pageSheet 未做 GUI/VoiceOver 实际观察；iPad 非空库、实际媒体播放、声音/字幕和真机行为继续标记 Not Tested。

## iPad 首页最近添加网格原版布局追齐（2026-11-14）

- 首页最近添加卡片不再在宽屏固定为约 23% 宽度。新增纯布局计算，按内容宽度 140/200/172pt 目标尺寸与 12/16pt 间距动态决定 1–6 列；字号缩放超过原版阈值时预留额外宽度并降低列数。资料操作从卡片下方独立行移至海报右上角，使用 UIKit `UIGlassEffect` surface 与 SF Symbol。
- 检查：`npm run typecheck` 通过；`npm run lint` 0 errors / 7 条原有 `App.tsx` 动态样式 warnings；`npx jest src/media/homeRecentGrid.test.ts __tests__/App.test.tsx --runInBand --watch=false` 通过（2 suites / 12 tests；Jest 有异步句柄提示，退出码 0）；`make build-ios-simulator` 通过，MobileVLCKit 3.7.5 SHA-256 校验通过，保留既有 Xcode/CocoaPods 编译提示；`git diff --check` 通过。内容宽度断点、iPhone 2 列、iPad 3/4/6 列与大字减少列数均有纯函数断言。原版桌面当前锁定；非空 iPad/iPhone 页面实际渲染、海报点击命中与 VoiceOver 尚未 GUI/真机观察，标记 Not Tested。

## 文件夹根目录媒体库与递归浏览（2026-11-14）

- 实现：新增独立 `@orvex/folders/v1` 根书签/条目索引和 `@orvex/folders/v1.backup`；主索引 JSON/结构损坏或未知 schema 时回退到有效备份。主索引有效时下一次保存先更新备份再发布新主索引；从备份恢复后的首次写不会用坏主索引覆盖唯一有效备份；primary 与 backup 写入序列化。没有改变 `@orvex/library/v1` schema v1 和单文件 Imports 路径。原生 folder picker 建立 minimal security-scoped bookmark，JS 只保存/传递不透明书签。根和文件身份优先使用 volume/document resource identity；根资源身份不可用时，原生只回传规范化位置的 SHA-256 摘要用于校验同一根，不回传或持久化绝对路径。目录文件获得稳定 UUID，使用 `Folders/<rootUUID>/<entryUUID>` 相对 ID，与既有历史、播放器和队列共享身份。相同标题副本不合并；只有旧条目本身没有原生文件身份时才允许按 path/size/mtime 回退匹配。授权重试在双方身份可比较时要求完全相等，否则只接受完全相同的书签，避免把旧历史指向其他根目录。
- 媒体库 UI 支持添加多个根、递归扫描/取消/重扫/重新授权、自然排序的根内目录树及 breadcrumb；同一目录视频形成有序手动播放队列。成功完整扫描确认移除的旧视频保留为 unavailable；授权/不可读目录失败时保留旧索引与 history，只在根上记录 issue。取消会合并已发现条目，将取消状态写入 root issue，未访问旧条目保持可用状态且不更新 `scannedAtMs`；若取消的旧请求晚于新扫描返回，则旧 partial 结果丢弃。切集前按当前 folder root/entry 刷新队列 bookmark/path，保留稳定 UUID 和新 session；旧 session 的迟到进度不会写入当前媒体历史。扫描、native thumbnail 和播放分别持有短时或当前会话 security scope；picker/书签解析后的根与子项属性均在 scope 内读取，provider metadata 读取失败与已确认 symlink 分开处理；目录名和相对路径拒绝 traversal，原生拒绝符号链接并用对称标准化路径比较根边界。文件夹视频 thumbnail 只尝试 AVAssetImageGenerator，超时调用 cancel 并由 generator completion callback 保持 scope 直到 AV 操作结束；Imports 保持原有 VLC fallback。
- 检查：`npm run typecheck` 通过；`npm run lint` 0 errors / 9 条 `react-native/no-inline-styles` warnings（原有动态主题/布局样式，文件夹 UI 没有新增警告）；`npm test -- --runInBand` 通过（23 suites / 130 tests），包含根/文件夹扫描模型、合成身份与严格 identity fallback、已移除条目保留、backup 损坏/未知 schema/结构损坏 fallback、并发序列写入与恢复后保存、partial cancel 与 root issue 持久化、旧 scan 迟到结果隔离、同目录队列、书签不进入 library、history checkpoint、grant refresh 切集和旧 session progress 隔离、授权失败保留历史与拒绝不匹配重新授权；`git diff --check` 通过。`xcodebuild -workspace ios/OrvexRN.xcworkspace -scheme OrvexRN -configuration Debug -destination 'platform=iOS Simulator,id=<本地标识>' -derivedDataPath <本机构建目录>/OrvexRN-FolderParity build -quiet` 通过，目标为 iPhone 17 / iOS 27.2 Simulator；本轮 Xcode 提示 RN bundle phase 会重复运行，无编译错误。项目当前没有 XCTest target；native folder picker/security-scope 实际行为由编译验证，未做原生运行时单元测试。
- **Not Tested**：真实 Files/File Provider 书签和授权续期、应用重启后的目录重新授权、AVAssetImageGenerator 在真实视频格式上的缩略图提取/超时取消回调、VLC 文件夹视频播放/同目录切换的模拟器运行时体验，以及 iPad/iPhone 真机。文件夹缩略图的 VLC fallback 已禁用，避免异步提取器在 scope 释放后继续读源文件；Imports 仍保留原 fallback。若主索引和 backup 同时损坏，RN 会安全回退为空索引；目前没有第二级/云端恢复。未选择真机文件、未清除或迁移用户数据。

## 播放详情目录与队列浏览（2026-11-14）

- 文件夹视频打开后，播放详情默认选择当前根/父目录，显示 breadcrumb、当前视频标记、当前目录视频与子目录；目录按自然顺序排列。点子目录只改变详情面板路径，点视频则以同目录队列启动新 session，切换前沿用当前有效进度 checkpoint。其 queue 仍通过稳定 file UUID 合成 ID，并在切集时用当前 `folderIndex` 重新读取 bookmark/path。Bangumi collection 及现有 `buildAnimeLibraryWorks` 派生出的多项 confirmed work 可在“浏览同一剧集/浏览文件夹”之间切换；目录切回系列视图按当前媒体 ID 确认 selected item，切换时由 `openPlayer` 保持 session/history/generation 规则。
- 手机详情以同一纵向可滚动页面容纳播放器/设置与列表；屏幕宽度至少 1000pt 时用 row 布局将播放器/信息留在左列、360pt 播放列表放在右侧。`OrvexVLCPlayer` React 节点保持在同一 PlayerPage/main column 中。文件行使用现有缩略图服务的 16:9 预览（手机 128×72pt，iPad 120×67.5pt）；iPad 侧栏使用扩展后的 `ThumbnailVisibilityViewport` 局部滚动，以局部 offset 触发 visible/not-visible 与缓存请求/释放。
- 检查：`npm run typecheck` 通过；`npm run lint` 0 errors / 9 existing `react-native/no-inline-styles` warnings；`npm test -- --runInBand --forceExit __tests__/App.test.tsx` 通过（1 suite / 16 tests）；`npm test -- --runInBand --forceExit` 通过（23 suites / 131 tests）；iPhone 17 / iOS 27.2 Simulator workspace build exit 0；`git diff --check` 通过。App 测试覆盖目录嵌套导航/breadcrumb、当前项和同目录切集队列、切集 checkpoint 与 session、更换模式到同一剧集/目录、iPad 两列与 16:9 sidebar、局部 thumbnail viewport 与 host 身份在目录导航后保持。Jest 不带 `--forceExit` 时测试全部 pass 但因遗留异步句柄不自然退出；上述 exit 0 使用 repo 既有 `--forceExit` 参数。iPad 模拟仅通过 `Dimensions` 仿真布局，没有 GUI 截图或观察。
- **Not Tested**：iPhone/iPad GUI 上的播放器详情版式、侧栏滚动/缩略图可见性、VoiceOver、真实文件缩略图与 VLC 连续播放；Player detail 内搜索与仅未播放筛选未实现。侧栏行当前一次性创建，播放状态更新时会重新计算作品分组，大目录性能尚未测量；播放器最小化后隐藏详情仍保持挂载，侧栏缩略图请求尚未与 `playerVisible` 联动；目录/面包屑切换不会回到列表顶部，和 Flutter 原版行为有差异。外部 Files provider / 真机限制见上节。导航和同目录 queue 纯 App 层验证，不代表真实媒体播放验收。

## iPhone 17 Pro Max 开发版安装（2026-11-14）

- 命令：`make install-device DEVICE=$IOS_DEVICE_UDID`。
- 结果：Release 开发签名构建成功，`devicectl` 安装 `dev.orvex.orvex.rn` 到已连接的 iPhone 17 Pro Max；未启动 App、未卸载、未清理数据、未导入媒体。iOS 版本未单独查询。
- **Not Tested**：安装成功不等同于真机验收；本次未启动应用，播放器画面、触控、声音、字幕、目录授权和缩略图均由用户后续验收。iPad Pro 2022 当前 unavailable，未安装。

## RN 底部导航触控修复与 iPhone 覆盖安装（2026-11-14）

- 原因与修复：主滚动层的 `zIndex: 1` 高于默认层级的绝对定位标签栏，iOS 命中测试可能由滚动层拦截。将底部导航容器提升到 `zIndex: 4`，确保四个导航按钮处于可点按层级；增加 App 回归断言验证层级与媒体库切换回调。
- 检查：`npm test -- --runInBand --forceExit __tests__/App.test.tsx` 通过（1 suite / 17 tests）；`npm run typecheck` 通过；`npm run lint` 无错误、9 条既有 `react-native/no-inline-styles` warnings；`make build-ios-simulator` 通过；`git diff --check` 通过。构建保留 CocoaPods 弃用提示及依赖/Xcode 警告。
- 安装：`make install-device DEVICE=$IOS_DEVICE_UDID` Release 开发签名构建和 `devicectl` 安装成功，覆盖安装至 iPhone 17 Pro Max；未启动 App、未卸载、未清理数据、未导入媒体。
- **Not Tested**：本轮未启动真机 App，用户仍需打开后验证底部栏点按；iPad Pro 2022 当前 unavailable。


## HOME-V1.1 P1 (2026-11-14)

- 范围：已批准首页的视图抽离与布局，工作树 `Orvex_RN_homepage_p0` / `implementation/homepage-p0`。Android 依用户最新指示暂不关注，未安装 SDK；没有真机安装/启动、数据清理或媒体导入。
- `npm run typecheck` 通过；`npm run lint` 0 errors / 8 existing-or-moved inline-style warnings；`npm test -- --runInBand` 25 suites / 149 tests 通过并退出 0，仍有测试结束后的异步句柄提示。新增网格测试覆盖 360/393/430 手机、834/1024/1366 iPad、窄分屏及大字体布局计算；组件测试验证主卡+两续播卡、海报形态与原回调。这些不是实际触控证据。
- `xcodebuild -quiet -workspace ios/OrvexRN.xcworkspace -scheme OrvexRN-Test -configuration Test -destination 'generic/platform=iOS Simulator' -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO build` 通过。
- `xcodebuild test -quiet -workspace ios/OrvexRN.xcworkspace -scheme OrvexRN-Test -configuration Test -destination 'platform=iOS Simulator,name=iPhone 17' -destination 'platform=iOS Simulator,name=iPad Pro 11-inch (M5)' -derivedDataPath build/DerivedData -resultBundlePath build/p1-ui.xcresult CODE_SIGNING_ALLOWED=NO` 通过。xcresulttool summary 独立核对：2 个测试在 2 台 iOS 27.2 arm64 模拟器上共 4 次通过、0 失败/跳过。实际坐标点按首页搜索、媒体库摘要、四导航、导入入口、原生 Files 打开/取消，以及 Expo native button 重复点击/冷重启。
- 已查看 XCTest 导出的 iPhone/iPad 首页截图：当前系统浅色、空库状态，标题/两个独立玻璃操作/媒体库卡/底部导航无可见遮挡；不能以空库截图证明填充媒体的横幅/海报正常。截图保存在本机 `build/p1-ui-attachments/`，测试结果 `build/p1-ui.xcresult`，均非提交产物。
- Not Tested：填充真实媒体后的新横幅/网格视觉、hero 缩略图滚出/滚回可见性、深色和大字体实际布局、iPad 分屏/横屏、真实播放声音/续播、VoiceOver、physical devices、Android。P1 未重跑 Production（P0 已过），首页最终验收仍待 P2–P4。


## HOME-V1.1 P2 (2026-11-14)

- Typecheck 通过，lint 0 errors/8既有 warnings；`npm test -- --runInBand` 26 suites/159 tests 通过并退出 0（保留异步句柄提示）。新增缺失媒体、历史重复/完成/非法值、同时间戳、全库计数/排序、已确认作品聚合与未确认文件、错误不清除既有内容及 mini-player 可见性断言。组件回调测试不是实际媒体播放。
- 正常字号：`xcodebuild test -quiet -workspace ios/OrvexRN.xcworkspace -scheme OrvexRN-Test -configuration Test -destination 'platform=iOS Simulator,name=iPhone 17' -destination 'platform=iOS Simulator,name=iPad Pro 11-inch (M5)' -derivedDataPath build/DerivedData -resultBundlePath build/p2-ui.xcresult CODE_SIGNING_ALLOWED=NO` 通过。3 tests × 2 devices = 6 次通过，包括真实导航/导入取消/P0原生按钮及 P2 非空内存内容续播/媒体卡点击。
- 真实大字：先记录两模拟器 content_size=large，再通过 `xcrun simctl ui <simulator-id> content_size accessibility-large` 临时调整；用上述 XCTest 命令追加 `-only-testing:OrvexRNUITests/OrvexRNUITests/testHomeP2InMemoryCallbacksAndLayout`、结果目录 `build/p2-large-ui.xcresult`。1 test × 2 devices = 2 次通过；xcresulttool summary 独立核对 0 failed。截图显示系统 fontScale 2.14，手机降为 2 列/iPad 4 列；长标题折行、省略和续播点按可用。退出 trap 恢复原值，并独立读取确认两台均为 large。
- 已实际查看普通深色非空主页和大字海报网格截图，产物 `build/p2-evidence/{iphone-dark,ipad-dark,iphone-large-grid,ipad-large-grid}.png`。这些是生产 HomePage 组件在隔离内存 harness 中的渲染，包含真实原生玻璃资料按钮；顶部调试控件不是正式首页 header。样例全部缺封面回退，无实际视频或网络图片。结果不代表完整 app 深色/大字或真实媒体验收。
- Not Tested：实际封面成功/失败下载、hero 缩略图可见性触发/回收、VoiceOver、降低透明度、完整 app 大字体顶部/底部导航、真机及真实导入/播放/音频/续播。未碰真机数据，Android 未推进。
- Production 复核：`xcodebuild -quiet -workspace ios/OrvexRN.xcworkspace -scheme OrvexRN-Production -configuration Release -destination 'generic/platform=iOS Simulator' -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO build` 退出 0，未安装或启动真机。保留既有 Xcode/Pods 构建警告。


## HOME-V1.1 P3 (2026-11-14)

- 静态/组件：`npm run typecheck` 通过；`npm run lint` 0 errors / 8 既有 warnings；`npm test -- --runInBand` 最终 27 suites / 163 tests 通过、退出 0。测试覆盖测量后的底栏遮挡区域、装饰玻璃透明度/触摸/无障碍属性、大字号视觉换行与完整读屏标签。
- 环境：新建空的 `Orvex P3 isolated iPhone`（iPhone 17）及 `Orvex P3 isolated iPad`（iPad Pro 11-inch M5），iOS 27.2 arm64，深色。没有更改原有模拟器应用数据，没有物理设备安装/启动/媒体操作。
- 运行命令基础：`xcodebuild test -quiet -workspace ios/OrvexRN.xcworkspace -scheme OrvexRN-Test -configuration Test -destination 'platform=iOS Simulator,id=<P3-iPhone-id>' -destination 'platform=iOS Simulator,id=<P3-iPad-id>' -derivedDataPath build/DerivedData -resultBundlePath <result> CODE_SIGNING_ALLOWED=NO`。正常字号全套 5 tests × 2 devices 首轮 9/10 通过，唯一失败是 iPad 专用非空样例不足以把 hero 滚出屏幕；独立滚动入口补充测试空间后用 `-only-testing:OrvexRNUITests/OrvexRNUITests/testHomeP3HeroThumbnailVisibilityTransitions` 与 `-only-testing:OrvexRNUITests/OrvexRNUITests/testHomeP3FullPageAccessibilityAndMaterials` 重跑，`build/p3-recheck.xcresult` 4/4 通过。此前全套的原导航、Files 打开/取消、P0 按钮和 P2 非空回调测试均通过。
- 系统大字：仅对新 P3 模拟器临时设置 `simctl ui <id> content_size accessibility-large`，上述两项测试在 `build/p3-large.xcresult` 4/4 通过。每轮先在应用中设置玻璃基线、再开减少透明、最后关闭；避免复跑截图状态污染。退出 trap 恢复原 content_size=large，并独立读回确认。
- 完整正式页面 XCTest 无障碍审计项目为 contrast、hitRegion、sufficientElementDescription、trait、textClipped，在正常/大字号及减少透明前后均通过。它不是实际 VoiceOver 朗读、Rotor 或焦点导航测试，也不覆盖所有无障碍类别。
- hero 原生 testID 记录 visible 状态，真实滚出/滚回断言通过。该测试使用纯内存记录和空路径，验证测量/可见性传递，不读取媒体或启动真实解码。NativeComponents 中 `_visible=false` 清除图像的代码核对不等于解码/缓存实测。
- 已查看正式空库首页深色玻璃/不透明回退、完整大字页面截图，保存在 `build/p3-evidence/`（不提交构建产物）。P2 非空内容截图依旧是独立内存 harness，不能与正式页面截图混淆。
- Not Tested：实际 VoiceOver 朗读与焦点顺序、系统设置中的 Reduce Transparency 开关、真实视频缩略图解码/取消/缓存、播放声音/续播、真机、iPad 分屏/横屏实测、Android。本阶段 Production 未重跑（P2 已通过），P4 需最终核对。没有清库或重置任何用户设备数据。
- 最终大字复核：`build/p3-large-verified.xcresult` 的完整页面测试在两台各通过一次（2/2，退出 0），包含最后一张媒体库卡可完全滚到实测导航栏上方的几何断言、自然两行的视觉标签及未改动的完整无障碍标签。相应 `*-large-clearance.png` 截图一并保存。


## HOME-V1.1 P4（2026-11-14，验证进行中）

- 首轮 Production simulator Release 构建退出 0，命令：`xcodebuild -quiet -workspace ios/OrvexRN.xcworkspace -scheme OrvexRN-Production -configuration Release -destination 'generic/platform=iOS Simulator' -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO build`。该结果早于本节安全区/缩略图修复，不能冒充最终修复版构建。
- 使用现有 ffmpeg 生成 120 秒、640×360、24fps H.264/AAC 动态测试图和合成音，不含用户媒体。仅放入新建隔离模拟器的 Files 本地存储，通过正常首页→选择视频→系统 picker 导入；不直接修改 Imports、library 或 AsyncStorage。
- 初步通过：`build/p4-media-iphone2.xcresult` 和 `build/p4-media-ipad2.xcresult` 各 1/1；VLC 实际时长 02:00，截图显示不同动态测试图帧（iPhone 00:14→00:24），首页真实进度冷启后仍在，续播读数 iPhone 约 00:28、iPad 约 00:21。多次调试导入了同名但不同 UUID 的记录，这两轮不能独自证明本轮导入 ID 与冷启 hero 的严格对应。
- 测试修正：首轮 iPhone 因原生控件自动隐藏而无法读取时间；首轮 iPad 因 Files 使用无空格“我的iPad”而找不到入口。修正 UI 测试后初步通过。追加缩略图等待后，`build/p4-media-final.xcresult` 两台在续播阶段再次受自动隐藏影响失败；改为唤回控件并一次捕获读数，不以旧成功掩盖该失败。
- 续播检查用单调时间对比：位置须不低于播放前下界，且大于点击后的实际经过时间 +5 秒，避免从零播放足够久产生假阳性。测试只在 simulator 编译环境及显式 `ORVEX_P4_MEDIA=1` 时启用，默认跳过；可用 `ORVEX_P4_FILENAME` 指定唯一生成片名。测试参数通过本地 xctestrun 的 EnvironmentVariables/TestingEnvironmentVariables 传递，不修改生产入口。
- 发现并最小修复播放器安全区：其 ThumbnailVisibilityViewport 未设 scrollable，普通 View 分支忽略 contentContainerStyle，导致原有顶部安全区和边距无效。现显式启用 scrollable，不设第二个 root，不更改播放/存储逻辑。新增组件回归；静态检查 typecheck 通过、lint 0 errors / 8 warnings、Jest 27 suites / 164 tests 通过并最终退出 0（出现延迟退出提示）。
- 发现真实缩略图问题：ready-visible 已触发、隔离实例缓存 JPG 也正确，但首页截图仍为纯色。正在验证将 UIImageView 交给 Fabric `contentView` 托管的最小修复；不能以 ready 事件当作图片已显示。
- 用户随后明确要求安装到 iPad。已只读确认 iPad Pro 2022 连接且安装有 `OrvexRN Test` / `dev.orvex.orvex.rn`；后续仅可同 bundle 开发签名覆盖安装，不卸载、不清库、不自动启动、不导入合成片到真机。安装结果另行记录。
- Not Tested：真实音频听感、字幕/格式矩阵、真实文件 provider 授权续期、后台恢复、VoiceOver 人工朗读与焦点、真机运行、Android。合成音轨存在不等于听到声音。首页整体仍未完成用户验收。


### P4 收尾与 iPad 覆盖安装（2026-11-14）

- 缩略图修复已得到真实画面证据：`RCTOrvexThumbnail` 与 RN 0.88 官方 Image component 一样使用 `self.contentView = _imageView`，去掉绕过 Fabric 的手动 frame/层级调整。重新编译后，在先前已验证的隔离 iPad 通过系统 Files 导入唯一片名 `OrvexP4Verified.mp4`，播放器出现真实动态图；单独冷启同一模拟器等待 12 秒后，首页主卡、最近添加及媒体库叠卡都显示正确缩略图，记录 0:22 / 2:00。已人工查看 `build/p4-evidence/ipad-native-contentview-home.png`；不是仅凭 ready 事件。
- 已查看 `build/p4-evidence/ipad-fixed-player.png`：顶部品牌与关闭按钮在状态栏下，实际视频图像与下方设置可见。原生播放与既有数据 schema 没有更改。
- **自动验收边界**：新建 P4 final iPhone/iPad 的 Files 面板持续空白，`p4-media-clean`/`p4-media-verified-ipad` 未进入成功导入；返回原隔离 iPad 后导入/动态图成功，但 `p4-media-verified-warm-ipad.xcresult` 在截图后读取自动隐藏的时间标签失败。随后把首个进度读数改为截图前捕获，并用带 XCTest Swift 模块路径的 `xcrun swiftc -typecheck ... OrvexRNUITests.swift` 通过。**最终 opt-in P4 测试修改尚未整轮重跑，不能写成最终两台全绿**。早先两台的初步续播通过证据保留，但修复版完整冷启续播自动回归仍待复核。
- 真机 Test 构建命令：`xcodebuild -quiet -workspace ios/OrvexRN.xcworkspace -scheme OrvexRN-Test -configuration Test -destination 'id=<已连接 iPad>' -derivedDataPath build/DerivedData -allowProvisioningUpdates CODE_SIGN_STYLE=Automatic CODE_SIGN_IDENTITY='Apple Development' PRODUCT_BUNDLE_IDENTIFIER=dev.orvex.orvex.rn build`，退出 0。包含最终安全区/缩略图代码；保留既有依赖/脚本警告。`codesign --verify --deep --strict` 通过，bundle 与既有工程 Team 一致；没有更改签名身份或持久化结构。
- 用户明确要求安装后执行 `xcrun devicectl device install app --device <iPad> build/DerivedData/Build/Products/Test-iphoneos/OrvexRN.app --json-output build/p4-evidence/ipad-install.json`，退出 0，回执 `outcome=success`。安装后 `device info apps` 确认 iPad Pro 2022 上为 OrvexRN Test / dev.orvex.orvex.rn / 1.0 (1)。同 bundle 覆盖安装，不卸载、不清理库、不启动、不导入合成媒体到真机；未读取用户媒体库，不能宣称已逐条核验数据完整性。
- 最终 Production Release simulator 未在这两个修复后重跑；最终真机 Test 构建成功不替代 Production 验证。用户自行打开 iPad 验收首页、真实文件导入、画面/声音、返回首页和重启续播；VoiceOver、真实音轨/字幕和系统 Reduce Transparency 仍 Not Tested。Android 继续不推进。


### P4 iPhone 追加覆盖安装（2026-11-14）

- 用户明确追加要求安装到 iPhone。只读确认 iPhone 17 Pro Max 已连接且已有同 bundle OrvexRN Test；现有 embedded development profile 包含该设备，签名校验已通过，无需重签或重编译。
- 复用上述 iPad 已安装的同一 Test-iphoneos/OrvexRN.app，执行 `xcrun devicectl device install app --device <iPhone> ... --json-output build/p4-evidence/iphone-install.json`。退出 0、回执 outcome=success；安装后只读 apps 查询确认 OrvexRN Test / dev.orvex.orvex.rn / 1.0 (1)。
- 仅同 bundle 覆盖安装，未卸载、清库、启动或导入素材；未读取用户库进行逐条数据核验。iPhone/iPad 实际运行均由用户自行打开验收；此前测试和 Production 缺口不因安装成功而消失。


## VIDEO-IMPORT MKV 单文件筛选（2026-11-14）

- 保留 `UTTypeMovie/UTTypeVideo`，追加 `mp4/mkv/mov/m4v/webm/avi/ts` 的扩展 UTType；没有放开通用 Data。列表与已有目录扫描一致，并增加 Jest 源码契约测试防止漂移。不换 VLC，不改库 schema、文件身份或原子复制流程。
- 选择回调在取得 scope 后、创建 Imports 前检查本地普通文件和候选视频类型/扩展名；拒绝时释放 scope、复位导入状态，以独立提示处理，不发送当前播放 error 或覆盖旧标题。此分支经代码审查；直接触发独立 UIAlert 的异常 provider 路径未运行验证。界面文案改为“视频由 VLC 播放，界面与系统文件选择器使用 iOS 原生控件”。
- `npm run typecheck` 通过；`npm run lint` 0 errors / 8 existing warnings；`npm test -- --runInBand` 28 suites / 165 tests 通过、退出 0；`git diff --check` 通过。
- 原生构建：`xcodebuild build-for-testing -quiet -workspace ios/OrvexRN.xcworkspace -scheme OrvexRN-Test -configuration Test -destination 'platform=iOS Simulator,id=<本地标识>' -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO` 退出 0，包含最终拒绝分支修正。
- 真实样本：用既有 ffmpeg 将此前生成的 120 秒 640×360 H.264/AAC 动态测试片 remux 为 MKV/MOV，另保留 MP4 与大写 `.MKV`。ffprobe 确认 MKV 为 matroska、120.023 秒；不是改后缀伪造容器。TXT、SRT 为纯文字对照。仅放置于已创建的隔离 iPad Files 本地存储，不直接写 Imports/AsyncStorage、不动真机。
- XCTest 通过 `ORVEX_VIDEO_IMPORT_FIXTURES=1` 显式开启，编译级排除真机；本地 xctestrun 在 EnvironmentVariables 和 TestingEnvironmentVariables 中传参。`xcodebuild test-without-building -quiet -xctestrun build/DerivedData/Build/Products/Orvex-MKV.xctestrun -destination 'platform=iOS Simulator,id=<本地标识>' -only-testing:OrvexRNUITests/OrvexRNUITests/<方法> -resultBundlePath <结果>`：`mkv-first.xcresult` 的 testMKVImportAndVLCPlayback 1/1 通过；`mkv-regression.xcresult` 的 testUppercaseMKVImportAndVLCPlayback、testMP4ImportAndVLCPlayback、testMOVImportAndVLCPlayback、testNonVideoPickerProtectionAndCancellation 共 4/4 通过。两轮均 exit 0，并用 xcresulttool summary 独立确认。
- 运行结果：系统 Files 的 MKV 可点，TXT/SRT 灰色；选择 MKV 后复制成功、VLC 出现真实测试图并推进时间，首页出现当前样本。测试以暂停后的稳定读数比较，避免原控件自动隐藏竞态。MOV/MP4 各 2→11 秒，大写 MKV 3→12 秒；MKV 截图显示 00:11 / 02:00 的真实帧。非视频点击保持 picker、不导入，并可取消返回播放器。截图在 `build/mkv-evidence/`，已查看 MKV 可选与实际播放画面。
- 边界：这是候选类型筛选，不是内容真实性检测。伪装扩展名、`.ts` 文本歧义、其它容器/编码组合、真实声音/字幕、第三方/云 Files provider、实际用户 MKV、iPhone 本轮运行及真机均未验证。原生拒绝提示的异常 provider 分支未通过 UI 触发；不能把灰色 TXT 测试说成该分支已实测。本轮未重新构建 Production，也未在真机安装、启动或导入。

## 夜间首页对齐与媒体库导入回归（2026-11-14）

范围：用户批准首页原型的视觉收敛及反馈中的视频入口闪退；不改播放架构/数据格式，不推进 Android，播放页重设计未开始。

代码：
- 主卡移除整块 scrim，使用 RN 0.88 已内置并在 iOS 实测的 `backgroundImage` linear-gradient；全幅真实缩略图连续显示。其余两张续播卡加入横向缩略图和同一可见性回收协议。解析得到集号才显示，剩余时间取真实记录；按钮与时间同行/大字可换行；原生玻璃导航上加强选中胶囊。
- `PrimaryButton` 的无参契约现在真正丢弃触摸事件；首页/媒体库 onOpenPlayer 显式包装，避免 PressEvent 被当作 ImportedMedia。

复现/根因：`build/library-import-before.xcresult` 的实际 iPad 模拟器测试先完成文件夹打开/取消，随后点击媒体库“导入视频”出现 SIGABRT。隔离模拟器日志 23:41:38 报 `RCTFatalException: Cannot read property 'split' of undefined`；修复前新增单测确认回调实际收到 nativeEvent，而非零参数。不是把所有导入问题推测成同一根因。

自动检查：`npm run typecheck` 通过；`npm test -- --runInBand` 29 suites / 167 tests 通过且最终退出 0（曾提示异步句柄延迟退出）；`npm run lint` 0 errors / 10 warnings（其中两条来自新 tab 内联样式）。独立 `jest src/ui/mediaComponents.test.tsx src/home/HomePage.test.tsx --runInBand --detectOpenHandles --watch=false` 2 suites / 6 tests 通过并正常退出，无新 open handle。`git diff --check` 通过。

构建：iOS Test `xcodebuild build-for-testing ... -scheme OrvexRN-Test -configuration Test -destination platform=iOS Simulator,id=<本地标识> -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO` 通过；Production `xcodebuild -quiet -workspace ios/OrvexRN.xcworkspace -scheme OrvexRN-Production -configuration Release -destination generic/platform=iOS Simulator -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO build` 通过（/tmp/orvex-night-production.log）。

实际 UI 结果（仅自有隔离 iOS 27.2 模拟器）：
- `night-ipad-run.xcresult`：首页三条内存续播数据点击、媒体库两导入入口打开/取消、真实 H264/AAC MKV 导入播放各通过；第四项文件夹已成功选取并扫描出按钮，但测试误查 staticText，首次失败保留记录。
- 修正只查实际按钮后，`night-folder-ipad.xcresult` 1/1 通过：系统选择本地目录、扫描 MKV、点击目录内视频并获得 VLC 02:00 画面。没有生产文件夹逻辑“猜修”。
- `night-iphone.xcresult` 首页三条模拟数据点按通过；文件夹系统 UI 初次出现空白内容/缺取消，不是 App 崩溃。暖启动独立重试 `night-import-iphone-retry.xcresult` 1/1 通过，两入口打开取消正常。
- 已目视 `build/night-evidence/ipad-current.png`：真实生成视频缩略图连续覆盖主卡、渐变、时间按钮、两张续播缩略图与选中胶囊；`iphone-attachments/<本地标识>.png`：手机三条内存演示布局。模拟数据明确标记，不播放/不落库。

边界：用户报告的文件夹闪退尚无真机日志或特定 provider 复现；iPad crashLogs 可访问但没有 Orvex 记录，iPhone 暂不可达/CoreDevice 4016。只证明本地模拟器路径通过，不声称已根治该反馈。没有用户真机播放、音频/字幕/VoiceOver人工验收，也不代表 Flutter 功能追齐完成。生成素材仅在自有测试模拟器；用户资料与媒体未改动。

最终补充：
- `night-mkv-iphone.xcresult` 1/1 通过，真实 MKV 导入后画面时间前进；首页真图见 `build/night-evidence/iphone-mkv/<本地标识>.png`（已目视）。
- `night-large-ipad.xcresult`、`night-large-iphone.xcresult` 各 1/1 通过，系统 accessibility-large，内存诊断显示 fontScale 2.14，截图位于 `build/night-evidence/{ipad-large,iphone-large}`。测试后均恢复 large 字号。大字号页面可滚动、播放按钮与时间换行，不把截图当作 VoiceOver 验收。
- 最终 Test-iphoneos 签名构建通过（/tmp/orvex-night-device-build.log）。codesign --verify --deep --strict 通过，bundle 仍 dev.orvex.orvex.rn，沿用既有 team；安装前核实同 bundle 已存在。
- 用户夜间授权范围内覆盖安装 iPad Pro 2022 成功，`build/night-evidence/ipad-install.json` outcome=success，安装后只读 apps 查询确认。没有卸载、清库、真机启动或写入生成素材。没有逐条读取用户库，因此不宣称逐条数据验收。
- iPhone 17 Pro Max 两次只读连接检查均 unavailable/CoreDevice4016，未执行本次覆盖安装。等待恢复连接后按原授权继续；旧安装不包含本轮修复，不能报告两台都已更新。
