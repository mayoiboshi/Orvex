# F2：现代后端适配契约与进入条件

状态：只读API审计完成，尚未实现现代runtime adapter。F1之后的源码研究检查点，不改变NativeComponents、Pod、工程、资源或二进制。没有添加不被调用的空壳protocol/状态机，也没有按钮。

## 固定证据

- 稳定Test49：15d738e；F1：d73310e。现有定制MobileVLCKit3.7.5继续唯一生产后端。
- 实际两份VLCMediaPlayer.h SHA256由 `scripts/audit-system-pip-api.py` 固定并先校验；任何字节变化都停止，不用静默新版本替代。
- 现代来源是P0 `build/final-isolated-build-20261118/WrapperDerivedData/Build/Products/Release-iphoneos/VLCKit.framework`，不是最初官方alpha包。固定wrapper源3d0f0fa7031eab1a67c817c98a495e1c68fc998c，VLC源f7caf7922478f6cb7f1654b813d0c462d3e86f4a，加P0累计补丁。完整补丁/编译选项仍须在进入runtime前汇总锁定，头文件hash不证明binary来源或ABI兼容。
- Build12 ACCEPTANCE.json仅接受指定真实文件与外挂字幕的独立P0。Build14 manifest声明复用12/13 framework，SHA256为041d3d80ec52ec522443949bad7d022f3a7df6bf0e15729e585300db38d319d5；Build14改动是App轨道/SPU策略，不是新引擎或全格式验收。

## 必须实现的具体适配契约

| 原消费者 | 新后端事实 | 适配责任与验收 |
| --- | --- | --- |
| notification state回调、Ended/Buffering枚举 | state值回调；无Ended/Buffering，另有buffering回调及Stopping | 不把Stopped自动当自然EOF。依据真实底层结束原因、显式stop/replace/error意图和epoch决定一次性next；若wrapper不能表达原因，先补可验证边界而不是靠接近duration猜测 |
| 数字audio/subtitle索引 | audioTracks/textTracks、字符串ID与选择回调 | session+generation内维护RN数字token到当前字符串ID映射；不持久化数组位置。切集清空，旧选择拒绝，回调确认后才报告applied；text off调用deselectAllTextTracks |
| char* videoAspectRatio、videoCropGeometry | NSString* aspect、crop ratio setter | 复制字符串所有权，解析/校验比例并区分清除；不能把旧char*赋值直接迁移，crop清除语义须查实现/测试 |
| 字幕delay | 两版均微秒 | 保留秒↔微秒边界与实际读回，不因升级重置用户设置 |
| play/stop/time/seek | 异步启动、Stopping、BOOL seek acceptance与completion | 接受请求不等于完成。保持用户暂停意图和现有resume时序；capture owner/session/generation，completion恰好一次；停止后才释放scope和允许下一会话 |
| 当前UIView与tracksJson | PiP drawable/controller延迟ready | 绑定同一renderer owner和同一player；start请求只进入pending，active必须来自系统回调，失效ready不得接管新会话 |

RN会话身份、媒体/目录/字幕lease、队列、当前时间、速度、音轨与字幕选择属于同一owner。进入/退出PiP仅改变presentation，不新建解码器；mini与系统PiP分别建模，不能沿用隐藏route就暂停的路径。正式适配需完整盘点所有_player调用（音量、尺寸、字幕样式和加载选项亦在范围），本18项审计不是全量覆盖。

## compositor与依赖边界

可复用的是同一路CVPixelBuffer+同帧字幕区域在sample-buffer之前合成、PTS/alpha/几何校验及clear/flush生命周期；不是fixture App、测试端点或诊断UI。Build12 visible-dimension修正是false-default、实验宏受限路径，适用H264/709/无HDR/正常几何/正偶数<=1080p与窄alignment条件。不能删掉门槛后宣称支持任意格式，也不能把proof的终止播放策略带入正式播放器。未验证的HDR/P010/旋转/SAR/crop/色彩组合应继续正常内联播放并关闭对应PiP能力；若运行时无法安全保留内联路径，现代candidate尚不能进入默认目标。

Build14的spu=true修复证明SPU需在vout初始化时存在；其不匹配轨道ID sentinel是显式选择proof策略，不直接覆盖正式默认字幕/记忆恢复行为。正式版需在第一帧前确定恢复策略，区分用户关闭、自动字幕和明确选择。字体fallback、编解码模块、硬解、HDR、资源、license均逐项核验；模块存在不证明实际硬解，Build12通过不证明所有音视频格式。

## 下一次需要明确的runtime目标决策

建议在当前隔离树新增实验target/config，而不是再复制工作树：单target只链接一种VLC，单进程不混装同名ObjC类。复用既有RN源码与会话输入输出，不先搬UI。先独立基本播放/轨道/EOF/lease，再接PiP。必须先批准工程/依赖设置变更，并固定完整补丁序列、二进制hash、SDK、架构、资源/license及可重复构建记录；当前未进行。

稳定3.7.5替代方案不是同等轻量：回移PiP需移植输出模块、CVPX/时钟、系统controller及字幕合成，保留老API虽减少RN迁移，却增加跨大版本native维护和相同媒体/资源验证成本。低级帧回调增加CPU字幕/硬解风险；第二AVPlayer违背单会话且存在格式/音轨差异。故推荐现代隔离candidate，但不能据此批准默认换引擎。

## 可复现检查与限制

运行：`python3 scripts/audit-system-pip-api.py --stable-header <现有3.7.5/VLCMediaPlayer.h> --modern-header <现有Build12框架/VLCMediaPlayer.h>`。

18项PASS：精确header字节校验、12项差异/保留事实及6个真实稳定消费者关联。脚本只读，输出JSON到stdout，不加载framework、不读媒体、不下载依赖。校验失败非兼容；校验成功也不是编译/链接或运行证据。完整adapter、编译seam、App、设备PiP和性能均Not Tested。暂不增加compiled seam：未确定真实EOF结束原因与全轨道身份契约前，独立未消费类型层只会形成虚假进度；下阶段应随实际target消费一起编译。
