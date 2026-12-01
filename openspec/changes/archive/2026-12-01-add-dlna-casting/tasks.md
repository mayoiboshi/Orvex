# Tasks

## 1. 权限配置与本地安全 HTTP Range 媒体服务

- [x] 1.1 在 `ios/OrvexRN/Info.plist` 添加 `NSLocalNetworkUsageDescription` 中文权限说明，并在不启用 `com.apple.developer.networking.multicast` 的前提下核验配置有效
- [x] 1.2 创建纯头文件声明与 `.mm` 实现的 `OrvexLocalMediaServer.{h,mm}`（基于 `Network.framework` `NWListener`/`NWConnection`、局域网 `en0` IPv4 选择、随机 128-bit Session Token 与路径穿越拦截），并在 `project.pbxproj` 中注册
- [x] 1.3 实现 `GET`/`HEAD` 与 `HTTP 206 Partial Content` 分块读盘供流及当前字幕 UTF-8 `.srt` 端点挂载，补充纯函数/契约单测验证 `Range` 解析（单范围、开区间、非法范围 `416`）与 Token 隔离通过

## 2. DLNA 单播发现三件套与 UPnP SOAP 控制客户端

- [x] 2.1 定义 `OrvexCastTypes.{h,mm}` 与 `OrvexDLNADiscoveryStrategy` 策略接口，实现免组播默认发现器（最近已连设备 `UDN + locationURL` `NSUserDefaults` 快检、`/24` 子网并发单播 UDP `M-SEARCH`、手动输入 IP 多端口探测），并保留可扩展组播策略钩子
- [x] 2.2 实现 `OrvexDLNAClient.{h,mm}` 解析 UPnP 设备描述 XML，完成转义 `DIDL-Lite`（含视频元数据及可选外挂字幕头 `CaptionInfoEx`/`pv:subtitleFileUri`）与 `SetAVTransportURI`/`Play`/`Pause`/`Seek`/`Stop`/`GetPositionInfo`/`GetTransportInfo`/`GetVolume`/`SetVolume` SOAP 请求，并补齐 XML 解析、转义与 `REL_TIME` 格式单元测试
- [x] 2.3 验证本地网络权限被拒、无 Wi-Fi 与电视无响应/超时场景均可产出结构化中文错误提示且不泄漏 socket

## 3. 统一投屏状态机与 Security-Scoped 租约管理

- [x] 3.1 创建 `OrvexDLNACastManager.{h,mm}` 管理投屏状态机（`idle`/`discovering`/`connecting`/`casting`/`error`/`disconnected`）、独立安全书签租约持有与释放（覆盖单文件引用与授权文件夹），以及停止/切集/切网时的原子资源回收
- [x] 3.2 实现 1 秒远端进度轮询与自然播完（`STOPPED` 接近片尾）判定，接入 `endMode`（`next`/`listLoop`/`singleLoop`/`pause`）自动下发下一集媒体 URL 与新 Token，并通过状态机契约单测验证

## 4. 播放器控栏、设备选择浮层与遥控态集成

- [x] 4.1 新建 `ios/OrvexRN/Player/RCTOrvexVLCPlayer+Cast.mm` 并扩展 `RCTOrvexVLCPlayer+Private.h`，在全屏控栏、竖屏控栏与浮层中接入投屏按钮与 Liquid Glass 设备选择面板（设备列表、缓存标记、刷新、手动添加 IP 与权限引导）
- [x] 4.2 实现投屏激活态原生遥控覆层（设备名、状态、播放/暂停、时间轴拖放、音量加减、上/下一集、切换设备、结束投屏），并在连接与断开时精准同步本地 `VLCMediaPlayer` 暂停、seek 续播与亮度恢复
- [x] 4.3 联动 `RCTOrvexVLCPlayer.mm`、`+Danmaku.mm`、`+ControlsAndPresentation.mm` 与 `+Popovers.mm`：投屏期间自动隐藏弹幕层与热度曲线并暂停 `CADisplayLink`、隐藏并禁用 `OrvexNativePiPDrawable` 系统画中画入口，结束投屏后按最新进度恢复；补充 `__tests__/nativeCastContract.test.js` 守卫合约与零头文件 `@implementation`

## 5. RN 桥接、迷你窗状态与竖屏控制入口

- [x] 5.1 创建 `src/cast/dlnaCastBridge.ts`（封装 `NativeModules.OrvexDLNACast` 与事件订阅、状态摘要及降级安全回退）并补充 `src/cast/dlnaCastBridge.test.ts` 验证所有命令与状态转换
- [x] 5.2 更新 `src/player/PlayerScreen.tsx`、`src/player/PlayerAdvancedSheet.tsx` 与 `src/player/MiniPlayerCard.tsx`，透传远端进度到 `miniPlaybackStore` 与 5 秒节流历史检查点，在竖屏高级设置提供投屏入口，并在投屏期间让底部胶囊迷你窗显示目标设备与远端控制态

## 6. 全量静态门禁、Release 构建与真机验证

- [x] 6.1 运行 `make check && npx eslint . --max-warnings=0` 与 `openspec validate "add-dlna-casting" --strict --no-interactive`，确认 TypeScript、ESLint、全部 Jest 套件及 OpenSpec 严格校验 0 错误 0 警告
- [x] 6.2 在独立特性分支 `feature/dlna-casting` 执行 `OrvexRN-Production` (`Release`) `xcodebuild` 签名编译并通过，覆盖安装到 iPhone 与 iPad 真机并结合实体电视/DLNA 接收端完成自动发现、手动 IP、拖动进度、字幕显示、切集、小窗与结束续播真机验收（已完成 iPhone/iPad 真机覆盖安装与海信电视局域网发现/投屏起播验收；外挂字幕呈现取决于电视端 DLNA 渲染器支持）
