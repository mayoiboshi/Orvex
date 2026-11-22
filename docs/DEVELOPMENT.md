# 本地开发与设备安装

更新日期：2026-11-22。使用仓库根目录的锁文件；当前 RN 为 0.88.1，iOS 最低支持 26.0。开发机需安装 Node.js/npm、Xcode 和 CocoaPods；仅在需要模拟器验证时安装相应运行时。

## 常用检查

```bash
npm run typecheck
npm test -- --runInBand
npm run lint
git diff --check
```

把类型检查、Jest、原生 arm64 检查、App 构建和真机验收分别记录，不用其中一项替代其他项。已知问题和最新结果见 [验证状态](verification/STATUS.md)。

## iOS 变体

- **RN Test / Production**：使用 `dev.orvex.orvex.rn`，安装其中一个会原位替换另一个。当前保留 Test 50 作为稳定对照；不要用画中画包覆盖它。
- **Orvex PiP Candidate**：独立 Bundle ID `dev.orvex.orvex.rn.pip.candidate`。只有隔离候选打开画中画开关，默认稳定目标保持原样。Build 4 目前只有 Mac 上的未签名构建，不是已经装到手机的版本。
- `make build-ios-simulator` 构建 Test 模拟器目标；`make test-ios-ui` 运行 XCTest；`make build-ios-production` 构建 Production。Test 专用诊断与文件共享不属于 Production。

## 构建依赖

以同一仓库为入口。锁定的 CocoaPods 产物、RN/Hermes 缓存、已核对的图标资源以及现代 VLC 引擎放在本机忽略的 `build/support/`；其中的构建脚本和缓存不是 Git 源码，也不会随克隆获取。换机器需按锁文件重建依赖并核对候选引擎版本；不要混用旧播放引擎、随机下载的二进制或不同 ABI 的产物。整包构建要检查实际链接及嵌入的引擎、Hermes 与原版资源。缓存迁移后，单个原生文件的语法检查不等于整包重建成功。

## 真机签名和安装

使用本机 Xcode、现有开发身份和匹配 App ID 的有效描述文件；不要把账号凭据、证书、描述文件、签名包或设备标识放进仓库。安装前先在本机确认设备、App ID 和构建号。稳定 RN Test 的安装入口为：

```bash
make install-device DEVICE="$IOS_DEVICE_UDID"
```

此目标仅用于稳定 RN；独立画中画候选应验证候选签名后按其独立身份安装。安装不启动应用、不卸载其他应用、不清数据。安装成功只证明设备接受了包，实际播放、字幕和画中画恢复仍需另外验收。
