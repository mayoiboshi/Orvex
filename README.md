# Orvex

> iOS / iPadOS 26 影音播放器 · 本地与 Emby / Jellyfin / WebDAV / OpenList 媒体库 · VLCKit 播放、字幕与端侧 AI 字幕、120Hz 弹幕、局域网投屏 · 源码公开，禁止商用、禁止修改与再分发 · PolyForm Strict 1.0.0

Orvex 的独立 React Native 影音播放器（仓库原名 `orvex_rn`）。当前面向 iPhone 和 iPad，重点是本地媒体管理、多源资源探索与下载、字幕与 AI 字幕、120Hz 弹幕、局域网投屏与续播。Flutter 版是另一个项目，不共享应用数据。此处不声明 Android 或桌面版已交付。

## 许可

本项目以 [PolyForm Strict License 1.0.0](LICENSE) 发布（源码可见，**并非 OSI 定义的开源许可**）：

- 允许：个人学习、研究、测试、私人娱乐，以及教育、公益、政府等非商业机构的**非商业**使用。
- 禁止：**商业用途**、**修改或基于本软件制作衍生作品**、**分发本软件**（含再发布构建产物）。
- 第三方组件（如 VLCKit、whisper.cpp、llama.cpp、libtorrent、React Native 等）保留各自原有许可，不受上述条款覆盖；清单见应用内「开源许可」与 `src/about/openSourceLicenses.json`。
- 如需商业或其他授权，请通过 GitHub 联系作者。

## 当前状态

- 默认 iOS 工程使用 React Native 0.88.1 新架构、iOS/iPadOS 26+、原生 Liquid Glass、`VLCKit 4.x`（`local_pods/VLCKit`，正式构建启用 `ORVEX_MODERN_PRODUCTION_MEDIA_PARSE=1` 与 `ORVEX_NATIVE_PIP_DRAWABLE=1`）、静态 `WhisperCpp`、动态符号隔离 `LlamaCpp` 与静态 `LibTorrent`。设备测试与正式发布包共用 `dev.orvex.orvex.rn`。
- 早期 `MobileVLCKit 3.7.5` 与独立 PiP 候选（`Build 3` / `Build 4`）为历史对照基线，已由 `VLCKit 4.x` 正式路径取代；详见 [原生构建契约](docs/knowledge/native-build.md) 与 [技术决定](docs/DECISIONS.md)。
- 本地单文件和文件夹使用系统文件选择器授权，引用原位置，不主动复制视频；受管下载目录 `Documents/OrvexDownloads` 作为容器相对身份根目录自动接入媒体库。具体行为要求见 [OpenSpec 行为规格](openspec/specs/)；构建、安装与真实设备/媒体验收是不同的验证维度，详见 [验证状态](docs/verification/STATUS.md)。

## 开发入口

```bash
make install-deps
make check
npm run knowledge:find -- "关键问题或模块词" --limit 3
make build-ios-simulator
```

iOS 构建需要支持 iOS 26+ 的 Xcode、CocoaPods 与 `local_pods/` 本地 XCFramework（`scripts/bootstrap-*.sh` 准备）。开发者签名与真机安装见 [开发指南](docs/DEVELOPMENT.md)；构建、安装和真实媒体验收是三个不同的验证步骤。

## 知识与项目资料导航

- **统一入口**：[知识总索引](docs/INDEX.md) · [OpenSpec 行为规格](openspec/specs/) · [知识索引协议](docs/knowledge/protocol.md)
- **协作与架构**：[协作规范](AGENTS.md) · [架构现状](docs/ARCHITECTURE.md) · [数据模型与持久化](docs/DATA_MODEL.md) · [技术决定](docs/DECISIONS.md)
- **跨层契约与流程**：[媒体身份契约](docs/knowledge/media-identity.md) · [播放会话契约](docs/knowledge/playback-session.md) · [持久化恢复契约](docs/knowledge/persistence-recovery.md) · [原生构建契约](docs/knowledge/native-build.md) · [关键跨层流程](docs/knowledge/flows.md)
- **功能、设计与验证**：[功能概览](docs/FEATURES.md) · [路线图](docs/ROADMAP.md) · [设计规范](docs/DESIGN_SYSTEM.md) · [验证状态](docs/verification/STATUS.md) · [测试规范](docs/TESTING.md) · [构建产物规则](docs/BUILD_ARTIFACTS.md)
