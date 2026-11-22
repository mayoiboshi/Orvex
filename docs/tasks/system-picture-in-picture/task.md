# 系统画中画：正式集成首阶段

- 等级：L，涉及视频输出、原生会话生命周期与后台行为。
- 状态：开发中
- 当前阶段：Implementation / 独立 Orvex ASS Dev Build 10 固定样本已通过真机验收；正式播放器右上角入口仍未开放。
- 基线：Test49 `15d738e3939cae7328bd0c267a8eacfedb6238ba`。
- 分支：`feature/system-pip-integration`；独立工作树 `Orvex_RN_system_pip`。
- 批准：2026-11-18 根线程转交用户 `本地记录` 与随后“好”，允许开始正式接入。保留已工作的 P0 12；不将该授权解释为正式49直接换引擎、安装或重签。
- 并行：P0 内封字幕验证由另一工作树负责；本树不改它、不读取用户媒体，当前接线只使用隔离的框架组件重链接。四声道修复在稳定后端的独立候选，不等同于现代后端也通过。
- 阻碍：普通入口仍仅内联；无字幕实验模式须使用当前会话中满足严格输出条件的本地文件。实时字幕像素尚未进入用户可见 PiP；启停、前后台、真实媒体与声音没有 RN 真机证据。正式目标继续保留定制 MobileVLCKit 3.7.5。
- 下一步：先区分无字幕系统验证与有字幕输出接管。字幕方案需能无双字幕、无旧字幕复现，真实停止确认后安全恢复内联；之后才考虑贴近生产播放器的入口。

## 用户行为与边界

播放器右上方提供真正系统PiP入口，和App底部迷你条区分。只能迁移当前单一播放会话：同一媒体来源授权、实际时间、播放/暂停意图、音轨、字幕、速度、队列，不创建第二路播放器或音频。返回App恢复同一会话，不从头播放。
未具备兼容后端、可用controller或当前会话时不显示误导入口。横屏位于第二按钮行，不占用时间/标题/网络状态首行。维持Test49玻璃/hidden路由修复，不再使用祖先opacity隐藏真实玻璃。

不复制P0 proof-only视频合成代码到正式播放器，不使用私有API、伪视频通话PiP、AVPlayer第二播放器、低级CPU帧回调或黑画面占位。不中途热切换同名VLC类/框架。

## F1 已实现

现有原生 `tracksJson` 增加可选 `pictureInPicture` 字段，沿用外层事件的sessionId/mediaId/generation，旧JS消费者忽略额外字段即可，不改Fabric schema或存储。当前值：

```json
{"schemaVersion":1,"available":false,"backend":"mobilevlckit-3.7.5","reason":"renderer-not-integrated"}
```

这是当前目标的真实报告，不是设备不支持或需要用户授权的推断。没有可用后台时仍不创建PiP UI。现有原生command入口遇到 `pictureInPicture` 在session/generation/请求序号验证及主线程再次核对后返回 `controlFailed`；不返回成功、不改变媒体/播放状态、不释放授权。没有新增自动启动、网络、定时器或权限。

## 兼容性清单：不能替换头文件后直接编译

证据来自稳定49的NativeComponents.mm和现有P0 build12原framework公开头文件；后者是只读历史来源，后续产物必须另做精确固定和哈希核验。

| 稳定播放器依赖 | 现代后端差异/风险 | 进入正式后端前的完成条件 |
| --- | --- | --- |
| MobileVLCKit导入、VLCMediaPlayer UIView drawable | VLCKit同名ObjC类/不同ABI，PiP需完整VLCPictureInPictureDrawable协议及ready回调 | 独立目标/配置只链接一个引擎；不得同进程混装两个同名VLC框架 |
| mediaPlayerStateChanged:NSNotification | 现代公开delegate为mediaPlayerStateChanged:VLCMediaPlayerState | 适配捕获的状态值；保留一次EOF、Error不当EOF、Stopping/Stopped区别 |
| currentAudioTrackIndex/videoSubTitlesIndexes及names | 现代轨道对象、选择状态和发现回调不同 | 显式轨道标识映射、默认音轨、关闭字幕、旧回调隔离；不把列表索引当永久身份 |
| 字幕文件/目录scope与3.x ASS fallback选项 | 现代字幕合成/内封及外挂路径仍需独立验证 | 保留scope到真实停止；中文字体、位置/缩放/延迟、关闭/切轨、内封+外挂验收通过 |
| 同步play/stop及view销毁 | 现代异步启动/Stopping/Stopped、PiP controller延迟ready | 单会话owner持有资源；close先作废epoch，Stopped后释放，旧ready不能附着新会话 |
| 续播/seek、duration、自然EOF | 时间就绪、 seekable与暂停seek行为存在差异 | 现有resume/EOF/gesture host测试迁移；真实音视频不跳0、不重复下一集 |
| UIView全屏与保留隐藏路由 | PiP输出由系统持有，App hidden不应销毁输出 | 独立PiP presentation状态，不复用playerVisible=false自动暂停条件 |
| 音频中断/亮度/系统音量观察 | 后台、来电与PiP活跃范围不相同 | 单路音频，用户暂停优先；亮度恢复与音量HUD生命周期不扩大到后台 |
| 硬解、HDR/色彩、尺寸/字幕覆盖 | proof仅验证有限样本，不代表生产普适 | 真机VideoToolbox/功耗/内存与实际媒体矩阵；不以CPU合成“修好”替代既有能力 |

依赖选择：本树保持3.7.5锁定与定制ASS包不动。若采用已验证现代源码后端，先新增隔离原生配置/适配实现并独立验收，稳定VLC3目标继续作为回退基线；两者不能作为同进程热切换。是否最终切换默认后端必须以依赖兼容、设备回归和用户验收为依据，不能仅因为P0按钮有浮窗就宣称可替代。

## 后续实施顺序

1. F2 依赖与原生适配：确定精确现代源码/补丁/framework manifest；逐项迁移上述API，不改变RN源文件身份、队列和进度存储。无需先搬迁全部UI。
2. F3 同一会话PiP：controller ready绑定session+generation+renderer owner；开始/停止/失败/恢复均从真实系统回调报告。调用start仅表示请求，不表示active。
3. F4 UI与路由：右上入口只在当前controller ready且系统允许时出现；系统PiP期间保留会话，不同时激活迷你条的自动暂停路径；关闭App内mini不应无意关闭另一会话。恢复完成前不销毁系统承载画面。
4. F5 媒体与终止：目录/文件/字幕lease、来电、锁屏、前后台、EOF、切集、快速三轮进出、取消选择、失败恢复、短文件自然结束，均覆盖迟到回调。
5. F6 单独候选验收：准确版本与签名/产物核验后由根线程处理安装，不覆盖稳定49直到满足既有交付条件。不得用编译成功代替画面、声音、字幕、功耗验收。

## F1 当时的验证

- `python3 scripts/test-system-pip-boundary.py`：14项通过。抽取真实能力函数及command入场/异步再次验证/拒绝分支，在Foundation宿主编译执行；播放器是stand-in，未使用任何媒体。
- `python3 scripts/test-player-eof.py`：17项通过。现有真实源码抽取的EOF/恢复回归，VLC/UI mocked。
- `python3 scripts/test-display-host.py`：89项通过；实际源码抽取，UIKit/screen mocked。
- `bash scripts/test-gesture-policy.sh`：通过。
- 独立审查发现missing-player可能沿用上一条command归因；已将PiP专属拒绝置于异步session/generation再次验证之后、missing-player判断之前，并增加预置seek的回归断言。
- 初始host编译开启-Werror暴露两个未变前缀的warning（未使用value及有/无符号比较）；仅在抽取宿主编译屏蔽这两项，不改正式入场逻辑。
- iOS26 arm64源码抽取语法检查：`xcrun --sdk iphoneos clang++ -target arm64-apple-ios26.0 -isysroot "$(xcrun --sdk iphoneos --show-sdk-path)" -std=c++17 -fobjc-arc -fsyntax-only build/system-pip-boundary/probe.mm` 通过；不代表完整RN目标链接。
- 完整UIKit/RN App构建、真实PiP、音视频/字幕、后台、硬解与资源：**Not Tested**。为优先P0、避免大依赖复制，没有安装依赖、签名或构建引擎。
- 主仓未提交改动、稳定49、P0 12、Flutter、签名配置均不修改。仅一个25MB量级新工作树；没有删除/移动旧目录。

## 后续代码与验证

| 提交 / 对象 | 已验证 | 仍未验证 |
| --- | --- | --- |
| `17218ba`、`14c8c2d`、`7aa804d` | 固定公开兼容 API，迁移单会话轨道标识与排队播放、真正停止和资源释放 | 真实媒体完整轨道、恢复与自然结束矩阵 |
| `e661e68` | 独立 RN 开发目标 iPhone 无签名构建通过。受控样片沿 RN、Fabric、同一原生播放器和系统 AVKit 控制器接线；声明成功须等真实回调。当前只对该样片开放内部入口 | 未安装、未运行真机。普通文件仍仅内联；未将该构建描述为正式 PiP |
| `0484e37` | Mac 宿主用软件与 Metal 路径验证 496 项；固定 BGRA、三输出缓冲上限，处理合成透明度与有/无字幕的连续帧 | 该合成器未编入上述 iPhone 包。实际 VLC 字幕区域、解码格式、字幕切换及 iPhone 功耗尚未验证 |

包的来源与边界见 [独立开发目标](../../../prototypes/modern-rn-dev/README.md)、[适配层](../../../prototypes/modern-rn-adapter/README.md)及[合成器](../../../prototypes/modern-compositor/README.md)。保持 P0 与 RN 独立验收：P0 通过的外挂字幕不代表正式播放器已接入；稳定 Build 49 未覆盖。

`08d2b8e` / `f78f29e` / `e6469ed`：实际 renderer 回调可在默认关闭的 shadow 里借用当前 SPU 作有界合成。支持范围仅限合格的 effective Rec.709 420v 等已验证输入；Mac 宿主的颜色向量与实际结构测试已过。候选丢弃，未接管正式画面，VLC 真机像素未验证。

`ce92936` / `202ca69` / `ac49e23`：独立实验包显式本地无字幕模式沿原单播放器/租约；当前输出资格与 AVKit possible 各自验证。失败层、资格失效、迟到回调被隔离，停止请求不是停止确认。不合格格式不开放入口，仍继续内联。正式和普通模式都没改变。构建记录及边界见 [独立开发包](../../../prototypes/modern-rn-dev/README.md#stock-no-subtitle-package-checkpoint)。


## 固定 ASS 样本真机反馈（2026-11-19）

- 原 iPhone 上的独立 Orvex ASS Dev Build 1 可启动样本；用户报告没有出现「进入系统 PiP」，页面显示阶段 0（`本地记录`）。未看到小窗或字幕的真机证据；正式 RN Test 50 未更改。
- 代码确认两处缺陷：原全宽试播区的 16:9 fit 可能被 VLC 取整为 1320×742，当前合成适配器的精确比例门对第一个普通帧也生效；该样本此时永远不进合成路径。未读取原设备的实际 viewport 或首个拒绝原因，不能断言这就是唯一根因。旧版终止时先清空 renderer evidence 再向 RN 发送 ended/stopped，也会把结束页显示的阶段重置为 0。
- Build 2 候选仅改独立样本页：居中固定 320×180pt，仍使用原审核引擎、精确比例与字幕门；在屏幕上保留本次关键观测至下一次播放。按钮继续只由活的原生可用性控制，不信任历史诊断。不改变正式入口、普通播放、真实轨道兼容范围；不增加日志采集或上传。
- 本地验证：`test-ass-dev-observation.py`（真实 ObjC++ 历史状态、1×/2×/3× viewport 整数算术、实时按钮合约）、`test-ass-app-plumbing.py`、`test-ass-launch-control.py`、`test-modern-pip-presentation.sh`、`test-modern-dev-picker.py`、`test-modern-dev-reuse.py`、`test-modern-stock-mode.py` 通过；其中 AVKit/VLC 宿主试验使用替身。独立 Release generic iOS ARM64 无签名构建通过，Build 2 与 Build 1 的 101 个包文件中仅 App 二进制、Info.plist 与 JS bundle 不同；样本和唯一的 VLCKit 引擎逐字节一致。未签名、安装或运行 Build 2；仍需 iPhone 手动验收。

## Build 2 真机结果与首故障诊断

- 在原 iPhone 原位更新独立测试包，正式 RN 保持 Test 50。用户报告「阶段 0，字幕帧验证已撤销，未开启小窗」（`本地记录`）。这表明已登记的实时渲染验证对象被撤销，不代表字幕轨曾确认，也不能定位是绑定、格式、时序或像素判定。没有进入 PiP 的真机证据。
- 已在宿主 CoreVideo 制造已知 709/SAR NV12 缓冲，加入 VLC 请求的左右色度位置元数据（Top/Bottom Field = Left）会被严格白名单拒绝；未证实真机传出这些键。源码还存在 publisher 先可见、AVKit binding 后建立的交错窗口。两者均为排查分支，不把任一假设当作真机根因。
- Build 3 诊断候选仅覆盖同一个内置样本：按本次运行保存第一个导致撤销的固定数值摘要（阶段、帧时间、格式、尺寸、附件位掩码和状态码），可在测试页播完后复制。不记录字幕文字、帧像素、文件路径或用户媒体，不采集/上传系统日志，不降低进入小窗的条件，不改变正式版。
- 宿主按冻结旧代码复现了“未绑定提交被拒 → renderer 撤销 → 稍后绑定不能恢复”的交错（32 检查，合成像素与假 AVKit）；仍不能用来推断真机顺序。新增 first-failure 专项 36 检查、三 ARM 对象和开关 0/1、RN 启动/诊断锁和跨线程保留检查通过；专用 VLCKit wrapper 与 RN Release generic iOS ARM64 无签名构建通过。101 包文件相较 Build 2 仅框架二进制、App 二进制、Info.plist、JS bundle 不同；未签名、安装或真机验证。

## Build 3 无诊断回报与 Build 4 修复候选

- Build 3 独立测试包原位装到原 iPhone，正式 RN 保持 50。用户报告字幕帧验证仍撤销（`本地记录`），明确没有诊断行（`本地记录`）。
- 证实冻结 renderer 依赖控制器的真实 `OrvexPiPDrainPreparing` 协议身份，但原控制器仅在没有实现的分类声明中写了协议。抽取实际声明的 Foundation 宿主试验：原 `conformsToProtocol` 为 false，修复后 true；原 ARM 对象主类协议表也不含该协议。此分支原本直接撤销、不记原因，与反馈吻合。修复仅把协议加入真实主类声明，不绕过检查或改变 AVKit 方法。
- 同时修复已复现的独立启动竞态：在固定 ASS 路线的主线程完成同一 controller/layer binding 前，渲染线程不把早到帧当出错；最多 128 帧或 5 秒，超限后仍永久撤销并走同一解码器回退。迟到绑定只按真实 drain 处理，不虚构成功。普通路径和字幕/媒体资格检查不放宽；页面显示已运行的 build，未覆盖原因有显式码，不再只显示撤销。
- 通过 143 项 startup host 断言、实际声明的 Foundation 反例/修复、iOS ARM64 对象 gate0/1 与现有 RN 轨道/诊断/视图测试。独立 VLCKit wrapper 与 RN Release generic iOS ARM64 无签名构建成功。真正成品里的控制器协议表相较 Build 3 唯一新增目标协议；101 文件仅 App/框架二进制、版本 plist 和 JS 变化，内置素材与其它资源不变。未签名、安装或真机运行 Build 4。

## Build 4 真机反馈与 Build 5 范围（2026-11-20）

- 独立 ASS Dev 从 Build 3 原位更新为 4，正式 RN Test 50 保持原样。用户打开内置样本，阶段仍为 0；截图显示 `ASS-110/1`（Unsupported），512×288 / 960×540、420v/CVPX NV12、附件 `77c0f`、VLC 描述符 `3ff`。首个失败帧无字幕区域，未走到字幕像素或系统小窗验证。
- `77c0f` 对应 exact BT.709 和方形像素，另带两个 exact `Left` 色度位置附件；旧 bridge 白名单拒绝这两项。0015 只对已绑定、同一现有固定 ASS witness、直接 512×288 420v 路径接受这一对值，保持其他校验、默认入口与输入数据不变。
- 真实 CoreVideo 附件宿主检查 42 项（含缺半对、错误值、错误类型、未知/裁剪附件、709/PAR 和会话范围）；三个 arm64 对象和默认关闭分支语法编译通过。该结果不验证 iPhone 上的 Core Image 输出或真实 PiP。Build 5 需要独立装机和手动验收。
- Build 5 独立 wrapper 与 RN Release generic iOS arm64 均构建成功。复用原素材、JS 及其余资源；未签名、未装机，未验证后续字幕像素或系统小窗。

## Build 5–7 真机结果与下一步（2026-11-20）

- 原 iPhone 独立 ASS Dev 先后更新到 Build 5/6/7，Test 50 保持不变。Build 5 仍撤销，成品漏编两项诊断开关；Build 6 在同一引擎、JS、样本复原并核验两项开关。
- Build 6 的 `ASS-304/0` 在时间 1,021,334 µs、实际 512×288 BGRA，字幕区域为 0。0016 校正固定样本的 mux 时间原点，只把恰好在 A 起点的空帧作为不能推进阶段的中性帧。40 项实际 witness/publisher 宿主断言与独立构建通过。
- Build 7 真机在下一帧 1,071,334 µs 再报 `ASS-304/0`，区域仍为 0、阶段 0（`本地记录`）。通过了此前首帧拦截，但仍未证实小窗或字幕。大小为 0 指当前送入合成器的区域数，不能推知字幕轨是否选中、libass 是否有图像、后续时点是否产出。
- 不继续放宽首帧范围。先在宿主排查固定样本有效性；再用独立测试版把每次播放的轨道确认、字幕解码/交付、显示层输入分开观测。只记录固定样本的有界数值，不改正式播放、字幕像素门、PTS 或 PiP 准入，不为取证要求用户反复重播。

## Build 8 真机定位：媒体选项加得太晚（2026-11-20）

- Build 8 单次原位装机，Test 50 未改。3 秒的真机截图（`本地记录`）显示轨道总数 1、匹配 1、选中 0、实际/有效确认 0/0；A 时段到达显示层的是 38 个无 SPU 的帧。未入小窗；这张截图早于 B，不评价 B。解码计数全零也可能因同样迟加的诊断选项本身没生效。
- 钉住的 VLCKit `setMedia:` 立即调用 `libvlc_media_player_set_media`；VLC 在 `SetCurrentMedia → OpenNextMedia → input_Create → input_item_ApplyOptions` 同步读入选项。独立 RN 旧顺序先赋 media、后加精确字幕轨和诊断选项，因此这些选项没有进入本次 input。
- Build 9 仅调整隔离固定样本加载的顺序，先配置媒体，再交给播放器；继续要求真实选轨回调与当前轨一致，不改字幕帧判定、核心引擎、媒体或正式路径。

## Build 9 真机推进至阶段 1；缓冲池耗尽（2026-11-20）

- 独立 ASS Dev 8→9，Test 50 未改。5 秒截图 `本地记录`：找到并选中唯一轨，实际/有效 ACK 1/1；ASS 解码器成功启动，A 包 2/2、交付尝试 1；A 的非空解码 63 次，显示层收到非空字幕区域 62 次，最早 1,021,334 µs。阶段 1 表示真实合格 A 样本已提交，入口曾就绪，不等于系统小窗实际打开或在其中看见 A/B。
- 第一个失败是 `ASS-110/2`、原始时间 1,221,334 µs、有 1 个区域。状态 2 精确对应 CoreVideo 分配阈值耗尽；色彩转换与合成输出均有三槽池，旧诊断未区分来源。Mac 使用真实 CoreVideo/CMSampleBuffer 可复现三帧持有导致下一帧分配失败、释放后恢复；未据此断言设备是哪一层持有。
- Build 10 候选仅在固定样本加入短暂的缓冲拥堵处理：跳过的帧不能授予证明，期间不开放新小窗请求，只能靠同一绑定的更新且合格的真实提交恢复；持续过载按原路径回退。保持两个池上限、所有其它格式/轨道/像素和 AVKit 生命周期约束。仅为独立测试，不承诺真机验收。


## Build 10 真机结果与独立本地候选（2026-11-20）

- 独立 Orvex ASS Dev Build 10 仅用固定内嵌单轨样本验收；用户回复「没问题了！」（`本地记录`），截图确认 A、B 及阶段 3。无需让用户重复检验这个样本。未覆盖普通媒体的外挂/多轨字幕、切轨、拖动或正式播放器。
- `e0e63acc29d00d54297bb10688fc568cdb0d14c2` 的「Orvex 本地 PiP」Build 1 是独立开发包，复用冻结后端，完成无签名 iOS arm64 构建；当前只准入符合严格条件且没有字幕轨的本地视频。该包未签名、未安装、未运行真机，也不等于正式 RN 播放器候选。
- 当前 feature 工作树仍基于 Test 49；Test 50 的四声道修复 `9310f64` 在平行的稳定后端分支。迁移到现代后端前，不得把单帧、单样片或主机测试当作 Test 50 的音频回归已通过；正式包未构建或装机，手机上的 Test 50 和 ASS Dev 10 均不动。

### 正式下一步的验收门槛

1. 让 renderer 按当前输入、选轨/外挂身份及单调 revision 准入实际合成像素，而不是按 RN 的“选中”确认或固定样本时间点判断。切轨、字幕切换/关闭、seek、切集、销毁时使旧 revision 的待交付帧失效。先在已接线的宿主测试中构造迟到旧字幕、合法无字幕间隔和拒绝候选；不能只以类型匹配、像素非空或找到了一个轨道授予资格。
2. 将真实字幕证据与受控的同会话恢复、已验证的受限缓冲策略接起来。不合格媒体仍保持内联播放，不能通过重开/第二播放器或未结束 PiP 时换层恢复。先在独立候选验证普通本地内嵌与外挂路径；稳定播放器入口仍按 fail-closed 处理。
3. 将独立后端资格与正式 UI/生命周期接入分开核验：同一个媒体、同一播放时间/意图、声音与字幕选择保持；横屏按钮在右上控制行，不能占状态行或借用应用内迷你条。另行以实际媒体比较 Test 50 的声音与现有兼容范围，通过后才把候选列为正式真机验收。

### 同会话停止所有权回归

独立适配层不再让已丢失 controller/layer 绑定的旧会话向系统发出停止请求；普通停止请求等待匹配的真实回调，重复点击不再次下发。若有效绑定在取消后收到真实迟到的 didStart，仍补发停止。主机反例刻意用同一 controller 更换不同 layer，只验证旧请求不干扰新拥有者，不是支持在活跃小窗上复用 controller；实际流程仍要求停止/排空并以新绑定开始。宿主 74/88 项、实际 renderer 转发 82 项、本地开发模式准入合约与 iOS arm64 语法检查通过；AVKit 为替身、无设备运行。现有独立候选的二进制未重建，稳定版、签名和手机未改。

### 系统恢复回调接线（2026-11-21，独立源码）

新增默认关闭的 `0019-inline-restore`：真正的 AVKit 恢复回调只在匹配的已启动会话、controller 和输出层仍有效时，询问当前已挂载的内联视图是否已在前台、可见、使用同一层。失败或非主线程请求只回答未恢复；成功回答也不伪造停止，不重新打开媒体、不改变进度或音轨。此增量仅是对**已呈现**的页面作真实确认，不负责把后台场景带到前台，也不导航回播放页。

主机执行真实回调源码和 broker 的 90 项检查（AVKit 为替身），覆盖未真实启动、错层、重入换绑定、停止前后和非主线程。实际 renderer 与 RN 原生接线的 iOS arm64 语法在开关 0/1 通过，另通过既有 74/88 项 presenter 回归和本地候选合约。未重链框架/包或运行设备；稳定版和固定 ASS 样本不受影响。

要支持从其他 App 点小窗返回，接下一步：在同一 scene 记录有时限且绑定 session/generation/renderer 的待恢复请求；scene 激活后重新呈现现有保留播放路线，只在同一输出视图真实挂载并可见后答复 AVKit，切集/EOF 等退役与超时答复失败。仍要另行验证普通内嵌 ASS 像素归属、正式播放页右上入口、不回退 Test 50 音频与真机后台恢复。

### ASS 字幕来源：解码器到合成批次（2026-11-21，独立源码）

普通内嵌 ASS 的首段证据接入真实解码分配与 SPU 区域合并：每条字幕的私有数据记下不可变的解码器实例号及实际完成 flush 后的 epoch；合成批次校验实际入队的每个区域，遇到混合 epoch、混合来源、未知来源、OSD 或追加失败不得授予整个批次的证明。未改 VLC 公共结构。默认关闭，实际宿主函数测试和三处 iOS arm64 源码开关 0/1 语法检查已通过；没有打包或真机回放。详见 [producer provenance](../../../prototypes/modern-compositor/provenance/README.md)。

下一步将真实选中的 ES / 输入和此实例/epoch 对应起来，由渲染器提交时核验；seek 请求、切轨、源更换等先撤销旧许可，再等正确新一代实际输出，不能只依赖选轨 ACK 或 flush 回调。此改动没有开放任何新的小窗入口或改动 Test 50。

### ASS 来源实时性：实际主字幕轨和解码刷新（2026-11-21，独立源码）

0021 绑定真正经 VLC 选中的主节目主字幕解码器；标记和批次持有同一只可撤销的编号和 epoch，不持有解码器对象。core 收到 flush 立即撤销，实际 flush 完成后只允许仍选中的新一代。接到取消选轨或销毁时旧批次也永久失效。宿主 ASan 测试覆盖撤销后的缓存和生命周期，真实源代码编译检查开关 0/1 均通过；未运行播放器/真机。

还未将这份证明随合成帧带到 AVKit 的实际入队点，也未接 App 命令发出时的撤销。下游必须同时核对 App 会话、选轨和 renderer，准备与提交时均重验，不能只靠读取一次批次状态。所有正式入口继续关闭，Test 50 未改。
