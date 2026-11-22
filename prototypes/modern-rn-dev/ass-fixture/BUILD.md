# Isolated ASS app plumbing, NOT authorization to build/install

Third variant `ass-fixture` uses ONLY `build/modern-rn-ass-dev` for project,
bundle, wrapper, and RN output. Existing sample/stock outputs and Test50 untouched.
App target/product/scheme remains `OrvexModernDev` to reuse reviewed assembly names;
identity is `dev.orvex.orvex.rn.modern-ass-dev`, display `Orvex ASS Dev`, version
0.1/build1. A later install/sign decision requires its own explicit authorization;
no profile or identity assets are created here.

Dedicated `index-ass.js` exposes only fixed authored ASS start and actual-eligible
PiP controls, not a picker/general file/sidecar route. The normal index is untouched
by this plumbing slice. Dedicated `SceneAppDelegate.mm` creates a UIWindow using
its actual UIWindowScene BEFORE calling the RN factory, and matching disconnect
releases the window/root/factory; no UIApplication-global window fallback. Manifest
names the exact scene class, single application scene. No new permission strings.

## Inputs and run order (root executes only after joint source/build green light)
No dependency install, pod command, npx, code signing, device action or network.
Backend/wrapper assembly belongs to landscape; this script DOES NOT rebuild it.
Require its separately verified output at:
`build/modern-rn-ass-dev/WrapperDerivedData/Build/Products/Release-iphoneos/VLCKit.framework`.
Do not copy an earlier ordinary wrapper into this location.

```sh
cd "$ORVEX_REPO_ROOT"
export ORVEX_MODERN_DEV_VARIANT=ass-fixture
export ORVEX_EXISTING_RN_ROOT="$ORVEX_PINNED_RN_INPUT_ROOT"
export ORVEX_EXISTING_RN_PRODUCTS="$ORVEX_EXISTING_RN_ROOT/build/Test49DerivedData/Build/Products/Test-iphoneos"
export ORVEX_ASS_FIXTURE_RESOURCE="$PWD/build/selected-ass-fixture-v1/final/single-ass-qa.mkv"
export GEM_HOME=/opt/homebrew/Cellar/cocoapods/1.17.0_1/libexec
RUBY=/opt/homebrew/opt/ruby/bin/ruby

# Only after root authorizes the build phase; these write NEW isolated outputs.
python3 scripts/bundle-modern-dev-offline.py --variant ass-fixture --node-modules "$ORVEX_EXISTING_RN_ROOT/node_modules"
"$RUBY" prototypes/modern-rn-dev/generate-project.rb
"$RUBY" prototypes/modern-rn-dev/wire-controlled-pip.rb
xcodebuild -project build/modern-rn-ass-dev/OrvexModernDev.xcodeproj \
 -scheme OrvexModernDev -configuration Release -destination 'generic/platform=iOS' \
 -derivedDataPath build/modern-rn-ass-dev/RNDerivedData -jobs 2 \
 CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY= build
```

The Ruby dependency is existing xcodeproj 1.28.1 in the installed CocoaPods gem home.
System `/usr/bin/ruby` alone cannot load it; don't install a replacement gem.
Bundle command refuses an existing ASS output. Generator refuses an existing project.
Both generator/wire independently check exact known fixture bytes; native does too.
No old sample resource is added to this ASS variant.

Before executing heavy work, root owns one-heavy-lane and disk/headroom gates. Build
must preserve the reviewed backend receipt and hash all embedded framework/resource
bytes, plist, executable/debug UUIDs and app dSYM. No generated-media device import
is authorized, even if an unsigned build later succeeds.

## Checks completed at plumbing stage
Ruby syntax, Python compile, JSX parse; direct plist/variant/resource source contracts;
actual extracted SceneDelegate methods execute on fake UIKit to test attached window
before RN factory start, duplicate connect, wrong-scene and repeated disconnect.
Actual iOS arm64 syntax for SceneAppDelegate passes using recorded RN flags with
3 existing RN header/deprecated bridge API warnings. No RN window rendered, no App
build or link. Host ordering cannot prove UIKit/React teardown or AVKit appearance.

## Build 2 隔离复现

沿用上面的 `ass-fixture` 步骤，显式设置 `ORVEX_ASS_DEV_BUILD=2`，将全部
输出与 `xcodebuild` 的 project/derivedDataPath 指向 `build/modern-rn-ass-dev-b2`。
省略该变量仍为 Build 1；其它 variant 不接受值 2。先将已核验的 Build 1
`WrapperDerivedData/Build/Products/Release-iphoneos/VLCKit.framework` 完整
复制到新输出的相同相对位置，并核对整棵框架树；不构建或修改引擎。
按任务记录验证两版包仅 App 二进制、版本 plist 和 JS bundle 不同。
这不授权签名、安装或启动，也不改变原 Build 1 包。

## Build 3 首故障诊断

`ORVEX_ASS_DEV_BUILD=3` 使用全新 `build/modern-rn-ass-dev-b3` 输出。不要
复用 Build 1/2 的目录。先按 [诊断切片](../../modern-compositor/diagnostics/README.md)
生成/核对 iOS 对象；再运行
`python3 scripts/assemble-ass-diagnostic-archive.py --objects build/ass-first-failure`。
从 Build 1 复制干净 wrapper 源树到新输出，只在其 xcodebuild 中设置
`OTHER_LIBTOOLFLAGS=<绝对路径>/backend/libvlc-ass-diagnostic.a`，其它 ARM64、
Release、无签名 Metal/CoreImage 构建参数照旧。随后离线生成新 JS、project、
wire 并构建新 RN target。不重新构建整套 VLC，不动正式包。

## Build 4 协议与启动竞态修复

输出为 `build/modern-rn-ass-dev-b4`，环境变量 `ORVEX_ASS_DEV_BUILD=4`。
从冻结 Build 3 archive 只替换 renderer、publisher 和 typed controller。
先按 startup-gate 和 controller conformance 的专项测试生成已审查 ARM64
对象，再运行 `scripts/assemble-ass-startup-archive.py`，带精确 startup
receipt 路径和 SHA256；其它逻辑同 Build 3，wrapper 链接
`backend/libvlc-ass-startup.a`。用最终 wrapper / 内嵌 framework 的主类
runtime 协议表确认 typed protocol 存在；不能只查 selector 字符串。
不对正式版、旧产物或真机执行操作。

## Build 5 固定样本色度位置修复

Build 4 真机返回 `ASS-110/1`、附件 `77c0f/3ff`。保持普通路径的
原白名单，只在已绑定的同一固定 ASS 样本会话、512×288 直出 420v 上
接受实测的两个 `Left` 色度位置标记，不修改输入附件。
`ORVEX_ASS_DEV_BUILD=5` 使用独立的 `build/modern-rn-ass-dev-b5`：
先运行 `scripts/test-ass-chroma-left-pair.py`，复核输出 receipt 后按其
SHA256 调用 `scripts/assemble-ass-chroma-left-archive.py --receipt-sha …`。
只从冻结 Build 4 archive 替换 renderer、adapter、color bridge 三个对象。
wrapper 使用 `backend/libvlc-ass-chroma-left.a`，再离线生成 RN 包；
不运行整套 VLC 构建，不动正式版、旧包，也不授权装机。

## Build 6 恢复固定样本诊断

实装的 Build 5 项目没有定义这两个诊断宏；签名前后的可执行文件 UUID
匹配，文件里都缺失 `assFirstFailure` 和 `assBuild`，不是装错包。
本次只修正独立项目的版本条件：Build 3 起保留首故障，Build 4 起保留
实时原因与诊断兜底。普通和无字幕开发 variant 不启用任一宏。该改动不
改变冻结 Build 5，不调整播放、字幕或 PiP 门槛。

`ORVEX_ASS_DEV_BUILD=6` 输出到全新 `build/modern-rn-ass-dev-b6`。
保留并核对 Build 5 的完整已审查 `WrapperDerivedData/Build/Products/Release-iphoneos/VLCKit.framework`
和 `main.jsbundle`；不重建引擎或 Metro。按前述命令运行 project generator、
wire 与 RN xcodebuild，其中 project、derived data 使用新的 B6 路径。
审核新工程的 Debug/Release 配置都含
`ORVEX_ASS_FIRST_FAILURE=1` 和 `ORVEX_ASS_LIVE_CAUSES=1`，再核对成品
App 的 `assFirstFailure`、`assBuild`、`applyControlSnapshot:recordLiveFailure:`
及包文件清单，确保只改变 App 主可执行文件与版本 plist。
这不授权签名、安装或真机操作。

## Build 7 固定样本首帧时间边界

Build 6 报 `ASS-304/0`，512×288 BGRA，原始时间 1,021,334 µs，字幕区域 0。
冻结 MKV 中 AAC 延迟经 VLC 解封装后，视频与 ASS 均加 21,333 µs；
第一组字幕包在同时间戳的视频包之后。只将这次观察的 A 起点空帧作为
中性帧，不得推进验证；后续仍需要当前同帧的 A 区域及标记像素。
不改变原始时钟、字幕流、媒体文件、控制器或正式版本。

`ORVEX_ASS_DEV_BUILD=7` 使用独立 `build/modern-rn-ass-dev-b7`。先运行
`python3 scripts/test-ass-mux-timeline.py`，核验构建收据与单个 arm64
`OrvexASSWitness.o`，在冻结 Build 5 引擎档案的独立克隆中只替换该同名成员。
沿用 Build 5 wrapper 的链接配置构建 arm64 Release，并复用 Build 6 的 JS。
按 Build 6 方式验证成品两项诊断、包文件变化和 UUID。宿主验证覆盖合成
样本和发布门，不证明 iPhone 上 libass 最终产出或实际 PiP。不授权装机。

## Build 8 一次播放分段诊断

Build 7 在 A 起点后的下一帧 `1071334` 仍报 `ASS-304/0`、区域 0。
Mac 用相同 libass 0.17.5、样本内的实际 CodecPrivate 和四个字幕包重放：
未收到 A 包时没有图像，只有 A 文字包时有文字图像，两包俱全时 A 起点
与下一帧都能生成正确标记；B 和空档也正确。这不是 iPhone 解码链证明。

`ORVEX_ASS_DEV_BUILD=8` 为独立诊断构建，不动 0016 验证策略。使用
`scripts/test-ass-fixture-trace.py --compile` 的两个 arm64 对象，替换冻结
Build 7 档案中现有的 libass 插件、samplebufferdisplay 两个同名成员。
独立 wrapper、离线 JS 和 RN，只有 Build 8 开启 `ORVEX_ASS_PIPELINE_TRACE`。
保留首错误；新增轨道确认、ASS 开启、A/B 包/事件、交付尝试、图像和
画面实际收到的字幕区域指标。播完保留该次快照；没有 raw 日志或正式版变动。
计数不参与 PiP 就绪，未知链路仍保持失败。不授权装机。

## Build 9 修复固定样本轨道选项应用时序

Build 8 的真机诊断看到唯一匹配的轨，但未选中或确认。VLC 在 setter
同步打开 input 并读取 media 选项，不能等到 start 前才追加。Build 9
仅在固定样本路线先加已有选轨、字体及诊断项，再赋值给播放器。
保留同一轨道验证、发布和读取条件，不改其它变体。

`ORVEX_ASS_DEV_BUILD=9` 用新隔离输出，逐字节沿用 Build 8 wrapper
和 `main.jsbundle`；正如 Build 6 的独立 RN 打包步骤，使用新版本
生成、接线、构建。确认 B8 诊断仍存在、包内仅 App 和版本 plist
变化且 App/dSYM UUID 对应。构建不等于真机字幕或 PiP 验收，不授权装机。

## Build 10 固定样本缓冲池短暂过载

Build 9 真机选轨、解码和至少一帧合格 A 提交成功，随后
`ASS-110/2` 表示 CoreVideo 池到分配阈值。0018 保留两池三槽，仅对
确切固定样本、当前绑定的 PoolBusy 做有界暂停。恢复须同绑定、更新
帧重新通过原验证并实际 enqueue。持续过载使用现有回退，并给出
`ASS-501/1`（709 转换池）或 `ASS-501/2`（合成池）。
详见 [有界策略](../../modern-compositor/pool-pressure/README.md)。

`ORVEX_ASS_DEV_BUILD=10` 使用新隔离目录；核验
`scripts/test-ass-pool-pressure.py --compile` 收据，替换冻结 Build 8/9
档案的四个现有成员，再按之前配置构建 wrapper。复用 Build 9 JS 与样本，
验证新诊断和媒体选项顺序仍编入。宿主和无签名完成不等同真机字幕验收；
不授权装机。
