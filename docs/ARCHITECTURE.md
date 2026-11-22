# Orvex RN 架构现状

更新日期：2026-11-22。本文件只记录 React Native 实现。启用候选开关、构建通过、真机安装和功能验收是不同状态。

## 平台与依赖

- UI/业务入口：React Native 0.88.1，TypeScript，New Architecture。
- 原生视图桥接：Fabric Native Components；按实际需要提供 React Native 可组合的原生视图。
- Apple UI：iOS/iPadOS 26+，UIKit/SwiftUI 系统控件与 Liquid Glass 原生效果。
- 正式默认播放：MobileVLCKit 3.7.5（libVLC 3.x 稳定线）。独立画中画候选以编译开关选择现代 VLCKit；每个包只链接自己对应的一个引擎，不在运行时切换。
- 应用标识：`dev.orvex.orvex.rn`。

以上是批准的技术基线；具体版本集成、Xcode 构建、模拟器架构、文件访问和播放器行为须看验证记录，不以依赖声明推断成功。

## 初始职责边界

```text
React Native / TypeScript
  页面、应用流程、展示状态、用户操作
          │ Fabric props/events
          ├────────────── Native Liquid Glass Views (UIKit/SwiftUI)
          └────────────── OrvexVLCPlayer（Fabric / UIKit）
                                  │
                         iOS 文件授权 → 当前播放会话 → 对应 VLC 引擎
```

- React Native 维护页面组合和跨页面产品状态。
- 原生视觉层负责采用系统 Liquid Glass 的导航、弹层、工具操作与必要平台行为；玻璃表面不承担媒体播放逻辑。
- Fabric `OrvexSymbol` 使用 UIKit `UIImage.systemImageNamed` 渲染导航、搜索、添加、媒体/历史空态、封面类型和外观选项图标；图标尺寸与颜色由 RN props 控制，不依赖第三方图标包。
- `VLC Player View` 管理 VLC 播放器实例、视图挂载、媒体状态和释放；JS 接收必要事件并发送用户命令。iOS 输出音量通过隐藏在同一 Fabric host 的 `MPVolumeView` 设置，并由 `AVAudioSession.outputVolume` 观察；显示亮度由原生播放器读取/设置 `UIScreen`，保存进入播放时的原值并在最小化、后台、全屏退出和视图回收时恢复。
- 播放画面触摸手势由原生播放器视图识别，滑动和播放命令绑定当前 session/view generation；关闭手势时保留单击控件显隐。手势偏好与速度、画面适配等共用 `player-controls/v1`，老数据缺少该字段时默认开启。
- JS `libraryState` 管理 schema v1 媒体/历史状态，`libraryStore` 通过 AsyncStorage 键 `@orvex/library/v1` 持久化。视图只显示这些真实记录，不填充样例媒体。
- 文件夹来源另由 `folderLibrary` 使用 `@orvex/folders/v1` 保存根目录安全书签和相对目录条目，并用 `@orvex/folders/v1.backup` 保护最近有效快照，不更改 library schema v1。主索引 JSON/结构损坏或未知 schema 时回退到有效备份；写入只有在当前主索引有效时才先更新 backup，恢复后的首写不会覆盖唯一可恢复副本。iOS `OrvexFolderAccess` NativeModule 由系统文件夹 picker 建立 minimal security-scoped bookmark；TS 从不接收绝对路径。扫描 lease 在完成/取消后释放，thumbnail service 在单次请求内解析并持有 scope，文件夹来源只用 AVAssetImageGenerator；取消请求后由 generator completion callback 持有 scope 到实际完成。Imports 缩略图仍可回退到 VLC。播放器在当前媒体生命周期内持有 scope；release/switch/recycle 时停止访问。picker、书签解析后的根/子项元数据读取都在对应 scope 内；metadata read failure 与实际 symlink 分开拒绝。原生目录与播放路径拒绝 `..`、绝对路径和符号链接，并对 root/target 使用同一 symlink-resolved、standardized 路径形式做边界比较。RN 仅在 player/thumbnail props 和本进程队列 JSON 中临时传 bookmark；切集前按当前 root bookmark 和 entry path 重建 queue snapshot；库媒体行只保留 root UUID、entry UUID、根相对路径与 available，合成 media ID 为 `Folders/<rootUUID>/<entryUUID>`。
- `animeFilename` 仅从本地文件名派生展示标题、季/集数和年份；不会重写文件名、媒体 UUID、相对路径或搜索源，也不代表已接入 Bangumi 匹配。
- AsyncStorage 3.1.1 的 iOS TurboModule 在 RN 0.88 New Architecture 下需要显式 provider。应用自有 `OrvexRNDependencyProvider` 在 `moduleProviders` 中注册 `RNAsyncStorage`；它补足当前 codegen 生成的空映射，不修改依赖源码、Pods 或生成代码。模拟器已经验证存储读取、外观值写入及进程重启后的恢复；真实文件写入与真机恢复仍待验证。
- 单文件「导入视频」现在使用系统文档选择器原地打开，保存独立的安全书签，不复制、移动或修改原文件。引用和目录来源分别授权，播放与缩略图按需解析、协调读取并在使用期间持有作用域；解析失败保留媒体和历史以便重新授权。库和历史继续使用稳定媒体 ID。旧 `Imports/...` 副本仍可读取，不自动迁移或删除。
- Fabric `OrvexVLCPlayer` props 提供 `sourcePath`、`sourceMediaId`、`sessionId`、`startPositionMs` 和确认队列快照；播放事件携带 session ID 和相对路径/分集索引。原生过滤旧 VLC player 对象回调，JS 也丢弃过期 session、generation 与队列选择事件。原生全屏控制器在同一宿主内绘制分集缩略图选择层，并在切集时保留全屏呈现。
- JS 维护跨页的库/历史状态：约每 5 秒 checkpoint，暂停/结束/后台/退出播放器时立即排队保存；历史限制为最近 100 个媒体 UUID，时间单位为毫秒。详见 [ROADMAP](ROADMAP.md) schema 兼容说明。
- 文件引用与目录入口仅在已核实的持久文件身份一致时复用媒体 ID 和续播。未确认、同名不同文件或旧副本不自动合并；书签能打开也不单独作为去重证据。原生路径、过时授权或过期会话不得被旧回调重新发布。详见[单文件引用与查重](tasks/file-reference-dedup/task.md)。

## 系统画中画（独立候选，默认关闭）

- 候选沿用真实 `App.tsx` 播放入口、Fabric 宿主、同一 VLC 会话及选中音字幕轨。局部画面由该会话合成后送入 AVKit，不重开视频、不另建解码器，也不以应用内迷你条代替系统画中画。原生控制只接受当前会话、代次、媒体和实际输出一致的结果；恢复必须回到原窗口和播放会话。
- 当前只面向符合合成约束的本地视频与已选中的普通内嵌 ASS；字幕空档必须由同一解码链路证实。拖进度、切换轨道或换集后，旧证据作废，需要实际新画面及对应字幕证明。只有 AVKit 实际确认启动才标记为已开启。
- 候选修复了 VLC 将 16:9 视口按物理像素向下取整时被误拒的问题：仅在原尺寸、方像素、窗口内的受支持 fit 模式下复算同一 VLC 布局并比对位置和尺寸，不改正式播放器排版，也不放宽到任意裁切、缩放或误差。宿主验证不是整条真机验收。PGS、HDR、10-bit、外挂字幕画中画不在本候选的支持范围内；不支持或未能证明时继续正常内联播放。

## 尚待验证的边界

- RN 0.88.1、Xcode 当前版本和 MobileVLCKit 3.7.5 的 iOS 26 模拟器/真机架构兼容。
- Fabric 视图卸载、重挂、旋转、iPad 多窗口以及 VLC 渲染层与 RN overlay 的合成表现。
- 用户选择文件后的访问期限、重启恢复、音频会话、中断处理、字幕/音轨选择与播放事件顺序。
- 本地媒体库支持原地单文件引用、iOS 安全书签目录源，并兼容既有 Imports 副本；目录索引与 Imports 库分开持久化，重新授权失败保留旧条目/历史，完整扫描确认消失的条目标记 unavailable。取消扫描会合并已发现条目且保留未访问旧条目状态；旧 scan generation 不得覆盖新扫描结果。媒体库页和播放详情均可浏览目录/breadcrumb，同目录播放维持同一个播放器 host 中的队列切换；详情的 Bangumi collection 视图可与目录浏览切换。宽屏详情用左右两列，窄屏列表随同播放器页面纵向滚动。播放器详情的目录/queue 面板尚未实现搜索和仅未播放筛选。外部 Files provider 的书签续期、设备重启授权、真实文件缩略图和视频播放/声音尚未验收。AirPlay/DLNA、跨设备同步或 Flutter 私有数据导入未实现。外挂字幕和 Bangumi 资料已接入 RN，但实际媒体、网络与设备覆盖以验证记录为准。
- 原生全屏选集通过当前 session/generation 回传索引，切集时保留 fullscreen controller 和 video view；真实全屏叠层、缩略图加载、方向连续性和实际媒体切集尚未运行时验收。
- MobileVLCKit 的许可证文本、发布二进制与应用分发方式的合规材料。

## 参考

产品方向与经验原则见 [PRODUCT_VISION.md](PRODUCT_VISION.md)。旧 Flutter 验证资料只作为历史观察，不表示 RN 层已有同等行为。


## 同目录字幕推荐与明确作品确认（隔离候选）

`src/subtitles/subtitleDirectoryController.ts` 只借用当前已授权 folder lease，扫描视频直接父目录，并在每个异步边界核对 session / generation / 当前媒体、根授权与作品。纯 matcher 产生推荐和唯一候选，UIKit 保留最终智能开关、手动意图与 VLC 轨道来源防线。

目录确认独立存储在 `@orvex/subtitle-directory-trust/v1`，键域包含稳定根身份、根记录 ID、严格直接父路径及已确认 Bangumi 作品；无书签或新权限。pending-v1 标识只删除未完成确认或待撤销范围，不恢复旧信任副本。没有稳定作品/根身份则仅推荐/手动。具体边界、失败恢复及未验收项见 [任务记录](tasks/subtitle-match-trust/task.md)。
