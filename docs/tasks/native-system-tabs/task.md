# iPhone 系统原生 Liquid Glass 标签栏

- 状态：待验收；限定范围：iPhone原生系统标签栏，其他开发继续暂停。
- 用户明确批准当前方案及iPhone覆盖安装，消息本地记录。安装由协调方执行，本任务只实现/验证/签名构建，不安装、不启动。
- 候选独立于开发主线，以已安装的8fee836为基线。未包含随后年份评分、类型筛选、历史分页、本地分组或字幕开发。

## 实现

Fabric host覆盖根内容尺寸，正规的UIViewController containment装入UITabBarController；保持现有RN页面与状态为内容所有者，不替换window.rootViewController、不搬动UIKit私有子视图、不把tabBar单独摘出。透明空内容controller只承载系统标签栏导航状态；不是四页原生内容导航迁移。

- UITabBarController.mode=TabBar，tabBarMinimizeBehavior=Never。UIKit默认样式拥有Liquid Glass材质及Home指示器上方布局，未叠加自制glass/background。
- 命中仅限公开tabBar边界，其余穿透至RN内容。四个入口及图标保持原有Material Icons，通过模板UIImage提供系统tab item。
- 原生选择回传现有setSelectedWorkKey(null)/setTab；受控selectedIndex同步RN导航。初始/重启仍首页，无新增持久化。
- 原生测量tabBar在host中占用底部高度，RN内容和mini-player据此避让，不重复加safeArea。显示player时隐藏原生bar/host和无障碍树。
- 以iPhone/iPad idiom判断；旋转iPhone不误切iPad策略。iPad仍原RN栏，明确不是本任务系统tab方案。

## 公开API依据

本机iPhoneOS SDK UIKit/UITabBarController.h：mode、tabBarHidden（iOS18+）、tabBarMinimizeBehavior（iOS26+）；最低系统26。标准addChild/didMove/willMove/removeFromParent生命周期与tabBarController delegate、UITabBarItem APIs。
Apple https://developer.apple.com/videos/play/wwdc2025/284/ 及 https://developer.apple.com/documentation/TechnologyOverviews/adopting-liquid-glass 可作产品方向参考；本轮以已安装SDK声明核实编译。

## 验证

- npm run typecheck通过。
- npm test -- --runInBand --forceExit：31 suites/174 tests通过，build/native-tabs-tests.log。Jest明示UIKit stand-in，仅证明桥接选择/布局参数、重建、player隐藏、mini-player独立定位、iPad回退；不证明玻璃或真实触控。既有异步句柄问题未修复。
- npm run lint：0 errors/9既有warnings，build/native-tabs-lint.log；git diff --check通过。
- 独立源码审查未发现明确P1/P2。
- 未跑模拟器，遵守用户要求。未启动真机。

## 依赖与签名

MobileVLCKit symlink指向当前主RN根合法本地包；不修改该源目录。初次node_modules symlink使Expo path解析漂移，deployment模式拒绝；改为本地APFS克隆既有依赖。新增Fabric组件要求ReactCodegen校验和更新，Podfile.lock仅该checksum改变，无版本/依赖漂移，未改Podfile/项目签名配置。

签名Test构建exit0：
`xcodebuild -quiet -workspace ios/OrvexRN.xcworkspace -scheme OrvexRN-Test -configuration Test -destination "id=$IOS_DEVICE_UDID" -derivedDataPath build/DeviceDerivedData -allowProvisioningUpdates CODE_SIGN_STYLE=Automatic CODE_SIGN_IDENTITY='Apple Development' PRODUCT_BUNDLE_IDENTIFIER=dev.orvex.orvex.rn build`
日志build/native-tabs-device-build.log。包含既有Expo/Swift/Hermes warnings及工具exit0伴随诊断，最终xcodebuild exit0；不能宣称无警告。
产物build/DeviceDerivedData/Build/Products/Test-iphoneos/OrvexRN.app，codesign --verify --deep --strict通过；bundle dev.orvex.orvex.rn，沿用既有Team/signing，MaterialIcons字体存在。无安装/启动/推送。

## 用户真机验收清单（Not Tested）

四入口点按/重选退出作品详情；栏外滚动/按钮透传；mini播放暂停、展开返回；播放器/原生全屏隐藏恢复；原生选择器/RN modal；横竖屏/Home指示器间距及末项可达；VoiceOver/大字/减少透明度；图标与实际玻璃效果。签名或Jest通过不代表这些已经验收。
