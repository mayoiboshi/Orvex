# Orvex RN 技术决定

本页只记录当前明确选定的方案和其验证状态。计划、实现与验收分开陈述。

## D1：独立 React Native 实现

- 选择 React Native 0.88.1 稳定版及 New Architecture；RN 仓库与 Flutter 源仓库分离，Bundle ID 使用 `dev.orvex.orvex.rn`。
- 原因：单独建立 RN 技术路线，避免覆盖 Flutter 安装和数据。
- 状态：已批准；工程与版本集成结果见本地提交和验证记录。

## D2：最低 iOS/iPadOS 26，原生 Liquid Glass

- 首版最低系统为 iOS/iPadOS 26。导航、标准控件与定制玻璃表面通过 UIKit/SwiftUI 官方 API 呈现。
- 原因：Liquid Glass 是 26 系统 API，用户接受不支持更早系统。
- 边界：普通模糊/半透明不是 Liquid Glass；视频内容本身不加玻璃层。实际界面须在 iOS 26 模拟器观察。

## D3：正式播放默认使用 MobileVLCKit 3.7.5

- 采用 MobileVLCKit 3.7.5，使用 Fabric 原生播放器视图对 RN 提供必要的控制和事件。
- 不将现代 VLCKit 作为正式默认依赖。它仅用于单独编译的系统画中画候选，同一包不同时链接两套引擎；二进制架构、打包与许可证仍按各自入口核对。
- 官方 3.7.5 CocoaPods 归档内的 NEWS/头文件仍标注较旧的 libVLC 版本，二进制字符串显示 libVLC 3.0.24（VideoLAN 3.0.24 稳定版）；当前尚未从运行时 API 查询版本，见验证状态。
- 完成状态：选型已批准，构建/播放验收以 `docs/verification/STATUS.md` 为准。

## D4：本地仓库，不默认发布

- 只建立 `Orvex_RN` 本地 Git 仓库，不配置远端或推送。
- 只有用户另行授权后才能发布、上架或改变签名团队；不得继承 Flutter App 的设备安装授权而覆盖其 App。

## D5：私有媒体副本与版本化 RN 媒体库

- 导入使用 iOS 文档选择器，并将用户选中的单个文件复制进 `Documents/Imports/<UUID>/<safe filename>`；先写 UUID 临时目录，再同卷移动到稳定目录。源文件保持不变。
- 业务身份是 UUID，文件定位使用相对路径；不同导入副本即使标题相同也分别保留。AsyncStorage 使用精确依赖版本 3.1.1、键 `@orvex/library/v1` 和 schemaVersion 1。历史保存毫秒进度且最多 100 个条目。
- 兼容性：这是 RN 新仓库的首个数据格式，不存在待迁移的旧 RN 用户数据；不读取/导入 Flutter App 私有数据。坏记录按条隔离；无法解析的顶层 JSON 或未知 schema 读取为空库，后续成功写入会以 schema v1 替换该单键数据。
- 状态：实现及模拟测试已接入；设备真实导入、播放、退出重启后的恢复尚未验证。

## D6：字幕同步延迟使用独立偏好与 VLC 回读

- 采用 `@react-native-community/slider` 5.2.2 稳定版（精确锁定），在 RN 播放页 page sheet 提供 -10 至 +10 秒、0.1 秒步进的延迟设置。
- 偏好保存在 `@orvex/settings/subtitle-delay/v1`，不改变媒体库 schema 或 `player-controls/v1`。仅当 Native VLC 对匹配会话/代次/请求的 `currentVideoSubTitleDelay` 回读与目标值相符时确认 UI；手动设置确认后再持久化。每个新 media generation 等字幕轨道状态 ready 后恢复一次。
- 原生 bridge 以微秒读写 MobileVLCKit `currentVideoSubTitleDelay`。Flutter 与 RN 是不同 bundle，不从 Flutter 沙盒迁移偏好。
- 状态：实现、偏好/UI 自动测试和 iOS Simulator build 已通过；真实字幕时间偏移、外置字幕及真机行为仍未验收，见 STATUS。

## D7：最小化播放保留 VLC Fabric 宿主

- 播放页最小化时不卸载 `OrvexVLCPlayer`。将同一播放器页面保留在全屏覆盖层中并隐藏，底层继续显示标签页；展开时复用同一 Fabric host、sessionId、媒体和分集队列。最小化按原版行为暂停，迷你卡通过同一受 session/generation/requestId 校验的 `playPause` 命令继续播放；显式关闭仍 checkpoint 并释放 host。
- 原因：RN 原先将播放器页与 Fabric host 绑定，离开播放页会销毁 VLC 视图并结束当前会话；复用该 host 才能保留原位置与队列，而无需重开媒体。
- 状态：RN 状态测试确认 host 实例、会话及队列身份跨最小化/展开保持；首页续播主卡恢复同一会话；iOS Simulator 构建通过。真实媒体、声音与真机行为仍未验收，见 STATUS。

## D8：原生全屏选集叠层复用当前 VLC 宿主

- UIKit 全屏由 `OrvexFullscreenViewController` 独立呈现，React Native `Modal` 不作为其选集覆盖层。选集按钮与横向缩略图队列直接挂在该控制器内，队列数据来自 RN 当前播放快照；选中索引回传后由 RN 校验 session/generation 并选择媒体。
- 切队列媒体时，在原有全屏控制器和 video view 内停止旧 VLC 播放器并打开新媒体，保持全屏方向与显示层所有权；不创建第二个并行播放器。
- 状态：RN 队列事件测试及 iOS Simulator build 通过；原生 overlay 真机/模拟器运行时画面、旋转及真实媒体切集未验收，见 STATUS。

## D9：触控手势与 iOS 音量/亮度控制

- 播放手势在原生 `OrvexVLCPlayer` 视图中识别：双击播放/暂停、横向滑动按屏幕宽度换算跳转时间、长按临时 2×、左侧竖滑亮度、右侧竖滑音量。`touchGestures` 写入现有 `player-controls/v1`，旧偏好没有此字段时默认开启；临时速率不覆盖用户默认速率。
- iOS 系统输出音量使用附着于当前窗口播放器宿主的 `MPVolumeView` 公开滑杆与 `AVAudioSession.outputVolume` KVO；系统音量不可用时退回 VLC 音量。屏幕亮度使用当前 `UIWindowScene` 屏幕的 `UIScreen.brightness`，保存并在最小化、应用失活、全屏退出和视图回收时恢复原值。iOS Simulator 明确返回系统音量/亮度不可用，不把 VLC 增益伪装成系统音量。
- 音量和亮度滑块通过 session/generation/requestId 保护并按控制类型合并拖动中的最新预览值；失败恢复到最后已确认值，不将显示控制写入偏好。真实物理音量、亮度和视频手势仍需真机验收，见 STATUS。
- 状态：兼容偏好/App 测试、实时预览合并与回滚测试、类型/Lint 检查和 iOS Simulator build 已通过；`MPVolumeView.showsRouteButton` 有上游弃用警告。真实视频、实体音量键和屏幕亮度仍 Not Tested，见 STATUS。

## D10：原地单文件引用和目录来源分别授权

- 新选单文件保存安全书签而非视频副本，不改变原文件。目录授权与单文件授权独立解析、独立续期，某一路失效不删除媒体或播放历史。
- 只有可核实的同一持久文件身份才允许跨入口复用媒体 ID，未知身份和同名不同文件保守分开。旧 Imports 仍按相对路径播放，不默认合并、迁移或清理。文件授权与候选引擎无关；详见[单文件引用与查重](tasks/file-reference-dedup/task.md)。

## D11：同一播放会话的系统画中画

- 候选保留正式 RN 路由和原 VLC 播放宿主，仅在编译时选现代 VLCKit。真正 AVKit 控制器绑定当前合成输出并确认启动后才算进入画中画；系统恢复回原播放会话。不以按钮、旧字幕帧、解码请求回执或应用内迷你条当成功。
- 首轮仅验证受支持的本地普通内嵌 ASS。视口取整修复只认相同 VLC 算法复算出的精确整数位置和尺寸，保留所有格式、色彩、字幕来源和系统生命周期检查。PGS、HDR、10-bit 或外挂字幕画中画不因本修复获得支持。
- 状态：候选实现与本地验证和正式默认入口分开；构建、安装、实际显示字幕、拖动后恢复及系统返原窗口分别验收。未完成端到端真机验收，不视为正式支持。详见[系统画中画](tasks/system-picture-in-picture/task.md)及[验证状态](verification/STATUS.md)。

## 未决定

- Android、macOS、Windows 支持；持久化数据库、远端同步、媒体源插件和下载架构。
- schema v1 之后的数据格式升级/迁移协议及清理已导入媒体的用户操作。
- 除首个播放垂直切片外的具体导航/媒体库视觉细节。
