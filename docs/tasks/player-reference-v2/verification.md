# 播放器 V2 验证（2026-11-15 本地时间）

## 自动检查

- `npm run typecheck`：通过。
- `npm test -- --runInBand --silent --forceExit`：29 suites / 168 tests 通过。未带 forceExit 的全量运行同样 168 项通过，但出现既有异步句柄退出提示；不将此提示解释为没有异步资源问题。
- `npm run lint`：0 errors / 9 条既有 inline-style warnings。
- `git diff --check`：通过。
- 四张用户参考图已查看原始像素；隔离 HTML 脚本语法检查通过。原型没有被当作 RN 运行验收。

## 构建

工作目录为本任务隔离工作树，构建产物不提交。

```sh
xcodebuild -quiet -workspace ios/OrvexRN.xcworkspace \
  -scheme OrvexRN-Test -configuration Test \
  -destination 'platform=iOS Simulator,id=733EA679-634F-4A2C-A1C5-6273DE9A8B88' \
  -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO build-for-testing

xcodebuild -quiet -workspace ios/OrvexRN.xcworkspace \
  -scheme OrvexRN-Production -configuration Release \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO build
```

最终业务代码的 Test 和 Production 构建均 exit 0，日志 `build/player-build-v7.log`、`build/player-production-v7.log`。没有改变依赖锁文件、签名身份或播放引擎。

## 真实 UI 与媒体

测试设备均为 iOS 27.2 隔离模拟器：

- iPhone：`733EA679-634F-4A2C-A1C5-6273DE9A8B88`
- iPad：`9E7DC26F-E343-49C5-88E1-0D512CA23B67`

测试命令模板（`ID` 和 `METHOD` 替换为下列设备及方法；xctestrun 中设置 `ORVEX_VIDEO_IMPORT_FIXTURES=1`）：

```sh
xcodebuild test-without-building \
  -xctestrun build/DerivedData/Build/Products/Player-Reference.xctestrun \
  -destination 'platform=iOS Simulator,id=ID' \
  -only-testing:OrvexRNUITests/OrvexRNUITests/METHOD \
  -resultBundlePath build/player-reference-DEVICE-v7.xcresult
```

| 方法 | iPhone | iPad | 实际验证 |
| --- | --- | --- | --- |
| `testPlayerReferenceOverlayRealMKV` | PASS 95.365s | PASS 100.674s | 真实 MKV 导入、播放推进、菜单反复开关、锁定/解锁、双横屏方向；左上退出后同一视频回到竖屏，画面非黑且时间继续推进 |
| `testPlayerReferencePausedSeek` | PASS 56.494s | PASS 59.736s | 暂停时 +10/+10/-10 目标累积，不自动播放；恢复后由真实时间回调替代目标 |
| `testPlayerReferenceEpisodeRail` | PASS 36.228s | PASS 37.455s | 文件夹 MKV 实际缩略图、选集切换、切集清理旧定位目标、退出恢复 |
| `testPlayerReferenceCorruptFolderThumbnail` | PASS 61.190s（V8） | PASS 50.210s | 损坏文件失败后界面响应；授权提取器实际释放日志 |
| `testTabsAndNativeVideoPickerPresentationAndCancellation` | PASS 48.606s（V9） | PASS（V8） | 既有导航与选择器取消回归 |
| `testLibraryImportEntriesAndFolderCancellation` | PASS | PASS | 既有导入入口与文件夹取消回归 |

最终覆盖是分次运行合并后的每台 6 个不同方法通过，不是一次全部通过的 V7 suite。业务代码自 V7 后未改，V8/V9 仅修正测试准备步骤，最终 Test runner 构建 `build/player-build-v9-test-only.log` exit 0。

- V7 核心和导入取消：`build/player-reference-iphone-v7.xcresult`、`build/player-reference-ipad-v7.xcresult`。
- iPhone 损坏文件补测：`build/player-setup-retry-iphone-v8.xcresult`。
- iPad 导航/选择器补测：`build/player-setup-retry-ipad-v8.xcresult`。
- iPhone 导航/选择器补测：`build/player-tabs-iphone-v9.xcresult`。

这里只声明列出的真实 UI 用例，不宣称全部 XCTest 套件或所有媒体格式通过。测试素材为隔离模拟器预置的 2 分钟合成 MKV/双集副本及损坏文件；新模拟器必须先准备这些 fixture，不得直接套用于真机。

## 测试揭示并修正的问题

- 横屏 Safe Area：控件和选集栏避开左右刘海；视频仍为全幅。
- 选集栏曾与底部控制重叠：打开时隐藏冲突控件，徽标进入缩略图，标题不再重复集数。
- 文件夹 MKV 缩略图曾仅走 AVFoundation：现由专用 VLC 提取器持有已有文件授权直至自身销毁，主线程启动内部计时器；不会在 delegate 回调之后仍异步停止时提前撤销授权。成功提取在 `build/thumbnail-success-v6.log` 观察到两次 `scoped_thumbnail_producer_released`；iPad 损坏文件失败路径在 `build/thumbnail-corrupt-ipad-v7.log` 的 06:42:47.663 观察到释放。iPhone 损坏用例通过，但未单独捕获其释放日志。23 秒仅是调用方等待上限，未制造上游永久挂起，不能声称所有超时资源情形均覆盖。
- 暂停定位的画面实际移动，但公开 VLC 时间读值仍缓存旧值。现在单独显示“定位目标”，不伪造已确认 elapsed 或历史；真实恢复回调无论是否落入目标附近，都替代目标意图，避免高倍速/关键帧偏移导致目标一直残留。
- 最初 app-only 横屏截图发生坐标裁切；整屏截图与 accessibility bounds 证明实际全屏布局正确，之后改用整屏证据。
- 既有 UI 测试坐标 helper 曾对屏幕外按钮点击。测试改为明确竖屏和有限滚动到 hittable，不删除原有行为断言；不把此现象报告为已确认业务回归。

## 限制

- 本轮没有安装或启动任何物理 iPhone/iPad，没有卸载、清空数据或导入测试素材到真机。
- 未验证真机声音、用户实际片库、全部 MKV 编码、字幕内容准确性、PiP、双字幕、在线字幕搜索、性能和完整无障碍操作。未实现的能力没有做成假成功按钮。
- 损坏文件是立即失败路径，不是人为挂起的提取器超时；真正挂起恢复仍 Not Tested。
- Android 按用户要求暂不关注。

## 最终业务代码截图索引

均为模拟器整屏截图，使用合成色条视频而非用户真实影片；关键字幕浮层、选集栏与恢复播放画面已实际查看：

- iPhone 字幕浮层：`build/player-iphone-v7-attachments/5F73EF6A-33A8-422D-A5E1-04657AC7BACE.png`
- iPhone 音轨浮层：`build/player-iphone-v7-attachments/674E47A3-BC4B-4661-A9C9-4A8F74BB1FAD.png`
- iPhone 实际选集缩略图：`build/player-iphone-v7-attachments/6139638B-298D-4054-8234-8EEC52DB74C2.png`
- iPhone 退出全屏后继续推进：`build/player-iphone-v7-attachments/C822FBFC-C6A1-4181-BCA2-2C5B02FB96F1.png`
- iPhone 暂停连续定位目标：`build/player-iphone-v7-attachments/5A55F788-A896-419D-AA28-0A293BF928EC.png`
- iPhone 恢复后的真实时间对账：`build/player-iphone-v7-attachments/1DC86161-2027-4549-9FA6-9D422758266E.png`
- iPad 实际选集缩略图：`build/player-ipad-v7-attachments/3EE4C4C6-D25E-44F4-84C9-C8ECFE36D498.png`
- iPad 字幕浮层：`build/player-ipad-v7-attachments/14B8B6E5-6869-4EF3-BC1A-EBF2C4B636A6.png`
- iPad 退出全屏恢复：`build/player-ipad-v7-attachments/726E489E-0419-4096-A332-0AD664A79CC1.png`

图片与 xcresult 保留在本机 build 目录，不提交二进制产物。

## 清理

仅关闭本次启动、原先处于关闭状态的两台隔离模拟器，保留数据；测试和日志流进程已退出，其他模拟器未动。
