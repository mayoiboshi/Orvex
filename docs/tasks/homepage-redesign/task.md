# HOME-V1：媒体中心首页原型

- 等级：L；状态：待验收；当前阶段：Acceptance / iPhone/iPad 已覆盖安装，P4 最终自动回归及真机体验待确认。
- 原型版本：V1.1；分支：prototype/homepage-v1，独立 worktree Orvex_RN_homepage_prototype。
- 关卡 A：2026-11-14 已批准 V1.1 方向与既定首页范围。关卡 B：2026-11-14 已批准技术方案与分阶段实现；P0 iOS 验证通过；按用户最新范围继续 iPhone/iPad 首页实施。
- 授权范围：2026-11-14 用户要求开始开发；助手先制作隔离原型。其后已获关卡 B 正式实现批准，见下方审批记录。

## 范围与行为

功能依据 Flutter `lib/features/library/presentation/library_views.dart` 的首页、媒体库、播放记录和设置四入口，以及继续观看、按作品聚合最近添加、本地媒体库。不是迁移 Flutter 视觉；也不增加 VidHub 的云盘/NAS/会员功能。

V1 推荐一个方向：清晰内容分区、海报为主体、浅蓝操作色、轻量浮动操作层。iOS 正式方案必须使用原生 Liquid Glass；网页模糊仅用于原型布局与层级示意，不能作为材质验收。卡片不普遍叠玻璃。

原型：已退出当前工作区，见本地 Git `085b896`。

全部虚构数据与原创 SVG 封面，无网络、凭据、真实文件、播放器和持久化。支持首页、媒体库、历史、设置占位；续播占位；作品聚合详情/选集；搜索；导入入口与取消；正常/空/错误/缺封面/长标题；iPhone/iPad/Android 尺寸、大字体、降低透明度。

## 已批准的首页方向（关卡 A）

- 首页顺序：继续观看 → 最近添加（作品聚合）→ 我的媒体库。
- 首个续播用大横幅，另外两项为紧凑续播卡；最近添加为海报网格。
- 四个底部导航；搜索与导入在顶部；作品先到详情，续播直接到播放器。
- 浅蓝强调色和深色首版方向。浅色方案尚未制作，不代表排除系统浅色。

## 技术可行性（非已批准实施）

- RN 可复用现有媒体聚合、观看记录、导航及文件入口；正式实现不得使用原型假数据。
- Apple 原生 `UIGlassEffect`/SwiftUI `glassEffect` 与 RN 内容分层，优先玻璃导航/操作层，不覆盖大量内容。
- Expo UI SwiftUI 仅 Apple 平台；Android 需独立原生材质/交互。尚未评估本项目锁定 RN 版本兼容性，不安装依赖。
- 网页的系统返回按钮只是模拟，不证明 Android 系统返回、边缘手势或 iOS Safe Area 实际可用。
- 原生触摸、VoiceOver/TalkBack、性能、对比度、真 Liquid Glass、真实导入/播放均 Not Tested。

参考：
- https://apps.apple.com/us/app/vidhub-video-library-player/id1659622164 （功能和内容组织参考，不复制资产）
- https://docs.expo.dev/versions/latest/sdk/ui/
- https://docs.expo.dev/versions/latest/sdk/glass-effect/
- https://developer.apple.com/documentation/swiftui/view/glasseffect(_:in:)

## 验收目标

原型评审验证信息层级、导航去向和布局，不替代 RN 可行性评估。批准 A 后再完成组件/数据/原生边界、平台差异和逐阶段实施计划，等待 B 后集成。

## 本轮验证

- JavaScript 语法检查通过，无远端图片或脚本依赖。
- Node mock-DOM 检查通过：首屏渲染、导航、详情、关闭、导入模拟、搜索、空状态、错误重试。该检查不证明真实触摸或 CSS 布局。
- 浏览器预览被本地 file URL 安全策略阻止，未尝试绕过。实际截图、浏览器触摸与布局：Not Tested，待允许的预览方式或用户本地打开检查。
- 未运行 RN/原生或真机测试，未更改生产业务。

## V1.1 继续设计（2026-11-14）

用户喜欢 V1 并要求继续设计，未明确批准最终原型，因此关卡 A/B 仍未通过。维持既有内容层级和视觉方向，不做正式集成。

- 新增 360px 小屏模式，优化不同设备安全区预览；切设备保留大字体/降低透明度选择。
- 海报标题两行显示；详情完整显示长标题；缩窄屏幕时操作行自动换行。
- 加强大字体、iPad 网格和弹层高度处理；搜索输入避免移动浏览器小字号自动放大。
- 弹层支持焦点圈定、关闭后恢复触发焦点，模拟返回可从播放占位退回作品详情。
- 全部仍为离线模拟数据，网页材质非原生 Liquid Glass；真正 RN Safe Area、系统返回与辅助功能仍需正式技术方案/设备验证。

V1.1 验证：JS 语法、git diff 检查、mock-DOM 的嵌套返回/焦点恢复/无障碍开关保留/长标题详情/导入取消/空与错误状态恢复均通过。未重新绕过先前 file URL 安全限制；本轮未取得浏览器渲染或真实触摸证据，布局与原生平台验证仍 Not Tested。


## 技术设计与分阶段计划（2026-11-14，待关卡 B）

### 审批记录和边界

用户在收到 V1.1 后明确说“可以的，先开始做吧！”（消息 本地记录）。批准范围为已展示首页 V1.1 的信息层级、深色/浅蓝方向与交互去向；不把媒体库/设置占位当作全页重写授权。关卡 A 通过；本节技术选型和正式实现尚待关卡 B。原型网页未做浏览器渲染验证的限制仍保留，不以喜欢原型代替 RN 验收。

### 代码核对

- 基线 `72876ae`，RN 0.88.1 / React 19.3.0 / New Architecture；Xcode 27.2、Node 26.12.1。package.json 无 Expo。
- App.tsx 的 HomePage 已接 history、media、metadataRecords、libraryReady、storageIssue、showContinue 及打开/续播回调。只逐步抽取首页组件，不全面重写 5000 行 App。
- 复用 metadataLibrary 的 buildRecentWorks / buildAnimeLibraryWorks，保留稳定 media id、确认匹配后聚合、未确认文件独立展示规则，不新增存储格式。
- homeRecentGridLayout 原注释为匹配 Flutter 断点；此次改为依据获批原型的窗口宽度/字体缩放，不照搬 Flutter 像素。
- OrvexGlassSurface 现为 Fabric 原生组件，UIKit 内部使用 UIGlassEffect；已有降低透明度与不拦截交互设置。它不是假玻璃，但实际材质/触控仍须运行核验。
- iOS 最低 26；SceneDelegate 自建 RCTReactNativeFactory 与自定义 dependency provider，MobileVLCKit 本地 pod、Test configuration 需保留。Android 仅有工程骨架不等于播放器等效实现。

### 推荐技术方案（需批准的决定）

1. **渐进引入 Expo Modules + Expo UI，不迁移整个 App。** 当前官方 SDK 58 对应 RN 0.88/React 19.3，与当前版本族匹配；这只是兼容性依据，不是已构建通过。采用稳定 SDK 58 兼容版本并锁定，实施第一步核对精确 peer dependencies；不使用 canary、不顺带升级 RN、React、VLC。
2. Expo UI 用于小范围原生操作控件，RN 继续负责内容列表和数据状态。保留既有导航状态和播放器，不增加 Expo Router、EAS、账号、OTA 或 prebuild 重写原生目录。
3. iOS 首页玻璃壳优先复用已有 OrvexGlassSurface，Expo UI SwiftUI 负责适合的原生按钮/菜单试点；不同时为同一视觉层重复叠加原生玻璃。暂不另装 expo-glass-effect，因已有同类 API 实现。若试点显示必须替换，提出单独变更而非静默扩大范围。
4. Expo 手工接入要适配 SceneDelegate/Factory、自定义 provider 和 Pods/构建脚本，不能直接用安装器覆盖。官方资料说明既有 RN 可增量配置 expo；验收包括冷启动、后台恢复、文件选择、VLC mount 与 Test/Production 构建。
5. 平台边界用小型控件适配器封装。SwiftUI 组件只在 iOS 引用；Android 使用 Expo UI Universal/Compose 对应控件或 RN 等效操作，不能加载 Apple-only native component。Android 玻璃感与 iOS 原生 Liquid Glass 分开验收；不声称这次首页就完成 Android 播放引擎。

### 组件与数据流

拟抽取 `src/home/HomePage.tsx`、`HomeContinueSection`、`RecentWorksGrid`、`HomeLibrarySummary`，以及只负责派生数据的 home view-model。顶层继续拥有库/历史/播放器生命周期，通过明确回调传入；不建立新全局状态库。

继续观看取有效历史并关联现有 media id，过滤失效引用，遵守 showContinue。最近添加先从完整库聚合再排序截取，点击作品进入已有作品详情、续播进入已有播放会话。封面失败回退既有本地缩略图/占位；加载、空库、存储失败分开显示，不写入原型假数据。搜索首版复用媒体库筛选语义，若要新增全局检索需重新确认范围。

布局依据窗口宽度和 SafeArea inset，支持 360/393/430 手机宽度、iPad 横竖/分屏和字体放大；底部内容留出导航/mini-player 区域。Android 返回优先关闭弹层、退出详情，再遵守系统返回，不拦截全部退出。手势热区和 VoiceOver/TalkBack 标签单独验证。降低透明度时允许实色背景以保证可读性，不把无障碍回退当缺陷。

### 逐步实施与验收

- P0（接入可行性）：在专用实现分支增量配置 Expo Modules/@expo/ui，并放一个隔离原生控件试点；验证两种 iOS 构建、已有 XCTest、冷启动/播放器 mount 和 Android 编译。失败则保留日志并停在这里，不改用预览版本或换架构。
- P1（首页骨架）：抽取首页与布局 tokens，mock 只用于测试；获批 V1.1 布局接现有回调，真坐标点击导航/顶部操作必须可达。
- P2（真实数据）：继续观看、最近作品、媒体库摘要和状态视图；单测覆盖失效记录、重复条目、确认/未确认聚合、排序和封面失败，不改变数据 schema。
- P3（原生材质/适配）：接原生玻璃操作层和 Expo UI 控件，测试小屏/iPad/Android、大字体、降低透明度、返回/取消/重复点击与焦点。
- P4（交付验收）：跑 lint/typecheck/Jest、Test/Production 模拟器构建与 XCTest；对照 V1.1 同状态截图，记录运行环境。实际导入→播放声音→返回→重启续播单独验证；真机由用户打开验收，不自行启动、不清库、不导入生成素材。

每步独立本地提交，测试未执行标 Not Tested。实现分支必须先确定最新稳定性基线，原型分支只保留设计/原型；不合并主仓已有未提交改动。接入或功能回归可撤回对应独立提交，无数据迁移。关卡 B 批准后才能执行上述 P0 起的业务/依赖改动。

### 官方资料核对（2026-11-14）

- SDK 58 兼容表（RN 0.88、React 19.3、Node >=22.13.x）：https://docs.expo.dev/versions/latest/
- 既有 RN 增量接入说明（当前针对 RN 0.88）：https://docs.expo.dev/bare/installing-expo-modules/
- Expo UI 平台/逐组件接入：https://docs.expo.dev/versions/latest/sdk/ui/
- SwiftUI Host 大小与 RN 混用边界：https://docs.expo.dev/versions/latest/sdk/ui/swift-ui/host/
- 原生玻璃/平台限制：https://docs.expo.dev/versions/latest/sdk/glass-effect/
- UIKit 原生 API：https://developer.apple.com/documentation/uikit/uiglasseffect

本轮只读核对代码及官方资料并编写技术方案，没有安装 Expo、构建、业务实现或真机运行；Expo+VLC+自定义 SceneDelegate 的集成可行性仍待 P0 实测，不宣称已兼容。

## 关卡 B 批准（2026-11-14）

用户在收到渐进 Expo Modules + @expo/ui、保留 VLC/导航/UIGlassEffect、不用 prebuild/Router/EAS/OTA 的技术方案后明确回复“确认”（本地记录）。批准按 P0–P4 分阶段实施；P0 不通过不得悄悄升级基础版本或扩大架构。此前“待批准”的段落为历史设计记录，现以本条批准为准。

P0 位于独立 implementation/homepage-p0 工作树；不改主仓未提交文件，不安装或启动真机 App。

## P0 implementation evidence (2026-11-14)

- Dedicated worktree Orvex_RN_homepage_p0 / branch implementation/homepage-p0 from 0861e43. Main and prototype worktrees untouched.
- Added pinned expo 58.0.25 and @expo/ui 58.0.28 (SDK 58 bundledNativeModules match). Existing same-path locked package versions unchanged; RN 0.88.1, React 19.3.0, VLC 3.7.5 unchanged.
- Manual Expo factory/scene integration retains OrvexRNDependencyProvider, bundle name/URL, Debug menu and iOS 26 minimum. Expo scene forwards lifecycle/linking. No prebuild, Router, EAS or OTA.
- Pods generated Expo provider/build phase and aggregated privacy manifest; no Pods/SDK source patch. VLC archive SHA-256 verified.
- Simulator-only --expo-ui-p0 entry exercises SwiftUI Host/Button and native events. Probe is bundled in JS but cannot be selected by physical-device launch arguments; normal app routes and storage unchanged.

Checks:
- npm run typecheck: passed.
- npm run lint: 0 errors / 9 pre-existing App.tsx warnings.
- npm test -- --runInBand: 24 suites / 134 tests passed.
- xcodebuild -quiet -workspace ios/OrvexRN.xcworkspace -scheme OrvexRN-Test -configuration Test -destination 'generic/platform=iOS Simulator' -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO build: passed after correcting import access to official internal import Expo.
- xcodebuild test -quiet -workspace ios/OrvexRN.xcworkspace -scheme OrvexRN-Test -configuration Test -destination 'platform=iOS Simulator,name=iPhone 17' -derivedDataPath build/DerivedData -resultBundlePath build/p0-ui.xcresult CODE_SIGNING_ALLOWED=NO: 2/2 passed, iPhone 17 / iOS 27.2; verified via xcresulttool summary. Covers original tabs/VLC mount/Files open-cancel plus native Expo button repeated clicks and cold relaunch.
- Production simulator build: passed (exit 0), xcodebuild -quiet -workspace ios/OrvexRN.xcworkspace -scheme OrvexRN-Production -configuration Release -destination 'generic/platform=iOS Simulator' -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO build.
- Android first `./gradlew :app:assembleDebug`: failed before compilation, JVM 8 configured while Gradle requires >=17.
- Android retry using the existing Homebrew JDK 17.0.21.0.3 only for the command: `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home/bin:$PATH ./gradlew :app:assembleDebug`. RN and Expo Gradle plugins compiled; build failed after 1m 22s (28 tasks executed), configuring `:app`: `SDK location not found`. No APK produced. Common SDK paths (`~/Library/Android/sdk`, `~/Android/Sdk`, Homebrew android-commandlinetools) and RN/Flutter local.properties sdk.dir checks found no existing SDK location. This does not prove no SDK exists elsewhere. No system settings changed, no new software installed. Next requirement: identify an existing Android SDK location, or obtain approval to install/configure the required SDK; keep Android compilation/runtime unverified meanwhile.

Not Tested: actual media selection/copy/decode/audio/resume, background recovery, physical devices, Android runtime, Debug/Metro. Expo autolinking adds EXPO_CONFIGURATION_RELEASE to configs including Debug; only Test/Production are checked here. npm reported 17 audit findings (9 low/8 moderate); no audit fix or broad dependency upgrade. Native warnings remain. No physical device install/launch/data deletion. P0 is not a full-platform pass; do not proceed to P1 without resolving or explicitly accepting its Android verification boundary.

## P1 首页骨架（2026-11-14）

- 用户最新明确“先不关注 android”：停止 Android 构建/SDK 工作，不安装 SDK；Android 编译与运行仍为未验证，不再阻塞已批准的 iPhone/iPad 阶段。该范围更新覆盖此前 P0 的 Android 前置检查条件，不代表 Android 已支持。
- 已抽离 `src/home/HomePage.tsx` 和首页布局 tokens；共享 MediaCover/按钮/SectionHeading/样式与展示格式函数独立成模块，没有从新组件反向导入 App。
- V1.1 布局：全幅续播主卡、另外两张紧凑续播卡、统一海报网格、实色媒体库卡；顶部品牌/标题与两个独立原生玻璃按钮同行，保留四导航及 Safe Area/mini-player 避让。已有系统外观偏好继续生效，不强制改成深色。
- 原媒体/历史状态、导航与播放/元数据回调不变，没有生产假数据、存储迁移或新增依赖。Expo 控件可行性已在 P0 验证，P1 顶部继续复用真实 UIKit UIGlassEffect，不把实色卡称作玻璃。
- 验证证据见 [STATUS：HOME-V1.1 P1](../../verification/STATUS.md#home-v11-p1-2026-11-14)。代码审查未发现新增阻断；当前不是完整首页验收。
- 下一阶段 P2：整理真实首页派生数据，修复已有失效首条历史挡住有效续播的问题，完善有效/重复记录、作品排序、空/错误状态及统计测试。随后 P3/P4 需填充媒体下的横幅与网格视觉、缩略图可见性/回收、大字体与深色实际运行验收。搜索仍复用媒体库入口，不宣称有新搜索弹层。

## P2 真实派生数据与状态（2026-11-14）

- 新增只读 `homeViewModel`，首页标题统计与内容使用同一投影：缺失媒体历史先排除，同 ID 最新历史优先，最新完成状态不被旧进度复活；有效续播按更新时间排序，主卡和两张紧凑卡之外的活跃播放保留 mini-player。进入作品详情时也保留 mini-player。
- 沿用现有已确认 Bangumi 作品聚合规则，全库聚合后才取最近 8 项，媒体库摘要统计完整作品/文件数；未确认文件仍保留独立身份。没有改写历史、导入路径、schema、元数据或播放会话。续播入口使用同一投影对应的进度。
- 加载、空库、错误提示与已有内容分开；错误不会隐藏已知媒体或清库，不伪造重试成功。非空但没有续播时引导浏览媒体库，不冒充空库。
- 增加仅模拟器 `--home-p2` 内存演示入口，使用生产 HomePage/可见性容器和模拟媒体记录，空路径令原生缩略图提前返回，不访问媒体、缓存、storage 或网络。回调明确显示“未播放”，不等同于实际媒体验证。
- 验证见 [STATUS：HOME-V1.1 P2](../../verification/STATUS.md#home-v11-p2-2026-11-14)。普通字号深色以及系统 Dynamic Type accessibility-large（实测 fontScale 2.14）的 iPhone/iPad 非空内容布局与点击均已运行；测试后字号恢复 large。
- 下一步 P3：主页完整外壳（含顶部/底部导航）的深色/大字、降低透明度与 VoiceOver、实际海报/缩略图滚出/滚回行为；P4 仍需真实导入/播放/声音/续播验收。Android 继续暂不关注。

## P3 完整页面材质与适配（2026-11-14）

- 修复动态字号下的底部避让：实际测量底栏与 mini-player 高度，同一数值驱动浮动定位、滚动底部 padding 与缩略图遮挡范围。导航允许两行，手机大字号将“播放记录”按两词换行，完整 accessibilityLabel 保持不变。
- 首页分区操作和资料按钮采用至少 44pt 热区；分区可换行；主标题/分区增加 header 语义。原生玻璃表面明确作为装饰，不接收触摸、不加入无障碍树，真实操作按钮保持可访问。
- 继续使用既有 UIKit `UIGlassEffectStyleRegular`，减少透明时关闭 effect 并采用不透明色。没有叠加网页模糊或把实色内容卡称作 Liquid Glass。Expo UI 的 SDK/原生试点仍为 P0 已验证成果，本阶段不另换正式导航框架。
- 使用新建空的 Orvex P3 isolated iPhone/iPad 模拟器，不修改原有模拟器或真机数据。完整正式页面深色、系统大字号、应用“减少透明效果”前后截图/点按/自动无障碍审计已验证；这不是 VoiceOver 实际朗读/焦点顺序验收。
- 原首页 hero 的真实 native thumbnail visible 属性经滚动验证 visible→hidden→visible。iPad 首轮因样例内容放得下而滚动不足，修正专用诊断入口的测试空间后通过；不改生产页面内容。空路径不会触发真实解码，不能据此宣称验证解码取消或缓存性能。
- 证据与限制见 [STATUS：HOME-V1.1 P3](../../verification/STATUS.md#home-v11-p3-2026-11-14)。整体首页仍待验收，P4 需要最终构建以及用户真实媒体/真机体验，尤其声音、续播与 VoiceOver；Android 继续不推进。


## P4 交付验证与安装（2026-11-14）

- 实测发现并修复播放器安全区/滚动容器和 Fabric 缩略图绘制两个明确问题。最终 iPad 模拟器截图已显示真实生成片画面、首页缩略图和冷启保存的 0:22 进度。
- 最终真机 Test 构建、签名校验及用户授权的 iPad Pro 2022 同 bundle 覆盖安装成功。未启动真机、未卸载、未清库、未导入生成素材。用户可自行打开 OrvexRN Test。
- 证据见 [STATUS：P4 收尾与 iPad 覆盖安装](../../verification/STATUS.md#p4-收尾与-ipad-覆盖安装2026-11-14)。早先两台初步续播 UI 测试成功，但最终 opt-in 测试仍需重跑修正后的控件时间采样；不将旧通过当作最终全绿。最终 Production 修复版也待复核。
- 用户验收：用自己的媒体确认首页入口/缩略图与导航，导入后画面和声音，播放一段后返回首页并重启续播；发现闪退请记录选择文件的来源/格式和发生步骤。实际 VoiceOver 朗读/焦点、字幕和格式兼容性仍单列未验。未经确认不将任务改为“已完成”。

- 用户随后追加安装到 iPhone；复用同一已签名构建成功覆盖安装 iPhone 17 Pro Max，未启动。两台均等待用户自行打开验收。

## 2026-11-14 夜间反馈范围

用户认可整体原型，要求继续开发、明早验收；补齐 Flutter 风格的其他续播横向视频缩略图，修正主卡整块深色遮挡，连续背景渐变、可用剧集信息/剩余时间、播放按钮时间同行及底栏选中胶囊。沿用已批准设计，不扩大架构。首页真实数据缺失保持缺失，不写入假记录。用户随后优先报告媒体库两导入入口闪退，先修复并回归该链路；播放页重设计另走原型关卡，不在本轮直接改版。

用户授权修好后两台设备同 bundle 覆盖安装，禁止卸载、清数据、自动启动或导入测试媒体。安装以可达/签名与安全回归为前提，不能因夜间交付而跳过。Android 仍不推进。

夜间交付：视觉对齐、事件参数崩溃修复、Test/Production构建及 iPhone/iPad 模拟器真实/三条内存数据/2.14倍大字验证完成，证据见 STATUS“夜间首页对齐与媒体库导入回归”。iPad已覆盖安装最新修复，iPhone真机不可达尚未更新。文件夹用户特定闪退未复现且无日志；本地模拟器完整路径通过，不等同根治。任务继续待验收。
