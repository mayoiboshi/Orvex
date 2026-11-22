# 播放详情搜索与未播放：验证

## 静态与组件

- `npm run typecheck` 通过。
- `npm test -- --runInBand`：30 suites / 171 tests 通过，`build/browser-full-tests-reviewed.log`。保留既有 Jest 异步句柄退出提示，不宣称已解决。
- `npm run lint`：0 errors / 9 既有 warnings，`build/browser-lint.log`；`git diff --check` 通过。
- 覆盖 filename/confirmed metadata/episode 匹配、trim/case、position=0/完成记录也属已播、组合筛选、不可用叶项仍禁用、非递归负例、目录/根保留、导航清query保留unplayed、模式保留条件、换媒体重置、合集原始index2及完整3项queue。
- 独立只读审查未发现 P1/P2；建议的不可用与非递归断言已补。

## 构建与真实 UI

Test：`xcodebuild -quiet -workspace ios/OrvexRN.xcworkspace -scheme OrvexRN-Test -configuration Test -destination 'platform=iOS Simulator,id=733EA679-634F-4A2C-A1C5-6273DE9A8B88' -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO build-for-testing`，exit 0。
Production：同 workspace、`OrvexRN-Production` / Release、generic iOS Simulator、CODE_SIGNING_ALLOWED=NO build，exit 0。日志 `build/browser-filter-build*.log`、`build/browser-filter-production.log`。

UI：`xcodebuild test-without-building -xctestrun build/DerivedData/Build/Products/Browser-Filter.xctestrun -destination 'platform=iOS Simulator,id=<device>' -only-testing:OrvexRNUITests/OrvexRNUITests/testPlayerBrowserSearchUnplayedAndQueueIntegrity -resultBundlePath build/browser-filter-<device>-v4.xcresult`。

- iPhone17 `733EA679-634F-4A2C-A1C5-6273DE9A8B88`：PASS 79.794s。
- iPad Pro11(M5) `9E7DC26F-E343-49C5-88E1-0D512CA23B67`：PASS 69.667s。
- 最终测试需 xctestrun 环境 `ORVEX_VIDEO_IMPORT_FIXTURES=1`、`ORVEX_BROWSER_FILTER_FIXTURE=OrvexBrowserFilterV4`；最后仅补缺失fixture时skip的测试guard并编译通过，V4显式参数的已通过路径不变。
- 都为 iOS27.2 Simulator，测试独立生成的 OrvexBrowserFilterV4 目录，不访问用户媒体。
- 实际播放01后未播过滤隐藏01；trim/case搜索03；清空/无结果恢复；无匹配仍显示Nested；进入Nested清query保留未播；过滤后打开03仍“第3集·3/3”且上一集可用/下一集禁用；03真实播放后也被未播过滤。
- 最终结果包 `build/browser-filter-{iphone,ipad}-v4.xcresult`，日志同名 `.log`，截图同名 `-attachments/`。iPhone搜索 `4777B035-A380-4D7B-8306-1CFBD738F5B2.png`、无结果 `86188D52-A922-4C2F-B459-2C4979B7CAFC.png`、队列 `61DC4AEB-AC85-4F02-A38D-8862AE855447.png`；iPad搜索 `5E09F7FA-1414-401F-8635-545C16CF3B5D.png`、队列 `6E14CFEF-04D6-497C-B747-953EB3BAE297.png`。已目检搜索、目录保留/空结果与实际第3集画面/3项队列。

## 失败修正与限制

首轮测试错误假定无元数据的素材会出现合集切换，改用真实目录模式；第二轮额外队列截图滚动方向不正确；第三轮RN重复AX文字节点导致单元素frame查询失败，改为firstMatch。应用代码未为这些测试修正改变，第四轮完整通过；不是宣称首次即全通过。

合集切换/原索引及元数据标题只经过组件/单元测试。真实用户片库、真机声音/媒体兼容、iPad横向独立侧栏、超大字体/完整VoiceOver、大库性能、Android均未在本切片新增验证。不包含目录回顶或虚拟化重构。

状态待验收。自动质量门槛通过，可协调仅iPhone匹配Test签名原位部署，但本任务未安装、启动物理设备或推送。两台本任务启动的模拟器已确认Shutdown，数据与合成fixture保留。iPad没有部署授权；不能把模拟器通过当作用户验收。
