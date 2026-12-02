# 本地开发与设备安装

更新日期：2026-12-02。使用仓库根目录的锁文件；当前 RN 为 0.88.1，iOS 最低支持 26.0。开发机需安装 Node.js >= 22.11、npm、Xcode 和 CocoaPods；仅在需要模拟器验证时安装相应运行时。

## 常用检查

```bash
npm run typecheck
npm test -- --runInBand --forceExit
npm run lint
npm run knowledge:check
git diff --check
```

或使用 `make check` 一次串联 `typecheck`、`lint`、`test`、`knowledge-check` 与 `git diff --check`。把类型检查、Jest、原生宿主测试（`scripts/test-*.py`）、知识检查、App 构建和真机验收分别记录，不用其中一项替代其他项。已知问题和最新结果见 [验证状态](verification/STATUS.md)。

## 知识索引最短维护路径

```bash
npm run knowledge:find -- "问题关键词" --limit 3
npm run knowledge:impact -- --base <基线提交>
npm run knowledge:build
npm run knowledge:status
npm run knowledge:review -- --id <条目ID> --reason "具体核对内容"
npm run knowledge:check -- --strict-review
```

## iOS 变体

- **RN Test / Production**：使用同一 Bundle ID `dev.orvex.orvex.rn`，安装其中一个会原位替换另一个。当前正式基线已启用 `VLCKit 4.x`、`ORVEX_MODERN_PRODUCTION_MEDIA_PARSE=1`、`ORVEX_NATIVE_PIP_DRAWABLE=1`、`WhisperCpp`、`LlamaCpp` 与 `LibTorrent`。
- **历史对照（MobileVLCKit 3.7.5 / 早期 PiP 候选 `Build 3` / `Build 4`）**：`Build 4` 仅在早期历史阶段用于 `dev.orvex.orvex.rn.pip.candidate` 候选验证，已被并入正式 `VLCKit 4.x` 基线取代；详见 [原生构建契约](knowledge/native-build.md)。
- `make build-ios-simulator` 构建 Test 模拟器目标（仅 `local_pods` 若缺模拟器切片会受限于真机 slice）；`make build-ios-production` 面向通用 iOS 构建 Production（需按 [TESTING.md](TESTING.md) 使用 `-destination 'generic/platform=iOS'` 验证 `arm64` 真机切片）。Test 专用诊断（`ORVEX_TEST_DIAGNOSTICS=1`）与文件共享不属于 Production。

## 构建依赖

以同一仓库为入口。本地源代码构建出的 XCFramework（`local_pods/{VLCKit,WhisperCpp,LlamaCpp,LibTorrent}`）与 CocoaPods 产物通过 `make ios-deps` 或对应 `scripts/bootstrap-*.sh` / `scripts/build-*-ios.sh` 准备。请先执行 `make disk-check` 确认磁盘余量高于 [构建产物规则](BUILD_ARTIFACTS.md) 阈值。

## 真机签名和安装

使用本机 Xcode、现有开发身份和匹配 App ID 的有效描述文件；不要把账号凭据、证书、描述文件、签名包或设备标识放进仓库。安装入口见 [Makefile](../Makefile)：

```bash
make install-device-fast DEVICE="$IOS_DEVICE_UDID"
make install-device-release DEVICE="$IOS_DEVICE_UDID"
```

安装不启动应用、不卸载其他应用、不清数据。安装成功只证明设备接受了包，实际播放、字幕、弹幕、投屏、下载和恢复仍需另外验收。
