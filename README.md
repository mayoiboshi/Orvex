# Orvex RN

Orvex 的独立 React Native 影音播放器。当前面向 iPhone 和 iPad，重点是本地媒体管理、播放、字幕和续播。Flutter 版是另一个项目，不共享应用数据。此处不声明 Android 或桌面版已交付。

## 当前状态

- 默认 iOS 工程使用 React Native 0.88.1 新架构、iOS/iPadOS 26+、原生 Liquid Glass 和 MobileVLCKit 3.7.5。设备测试版的应用标识为 `dev.orvex.orvex.rn`。
- 本地单文件和文件夹使用系统文件选择器授权，引用原位置，不主动复制视频。媒体库支持目录和作品浏览、Bangumi 资料确认、播放历史和续播。
- 系统画中画在独立开发分支与独立候选 App 中验证，使用单独的 VLC/VLCKit 构建，不是日常版已开启的功能。最新候选 Build 4 已在 Mac 构建，未装机；ASS 小窗尚未完成真机验收。普通播放能显示某种字幕，不代表小窗也支持它。

## 开发入口

```bash
make install-deps
make typecheck
npm test -- --runInBand --forceExit
make build-ios-simulator
```

模拟器构建需要支持 iOS 26+ 的 Xcode、CocoaPods 和匹配锁文件的依赖。首次构建会下载并校验固定的 MobileVLCKit。开发者签名与真机安装见 [开发指南](docs/DEVELOPMENT.md)；构建、安装和真实媒体验收是三个不同的验证步骤。

## 项目资料

- [协作规范](AGENTS.md) · [产品愿景](docs/PRODUCT_VISION.md) · [路线图](docs/ROADMAP.md)
- [架构](docs/ARCHITECTURE.md) · [技术决定](docs/DECISIONS.md) · [设计规范](docs/DESIGN_SYSTEM.md)
- [本地工作区与版本](docs/LOCAL_WORKSPACE.md) · [验证状态](docs/verification/STATUS.md) · [构建产物规则](docs/BUILD_ARTIFACTS.md)
