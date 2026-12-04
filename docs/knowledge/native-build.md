# 跨层契约：原生构建、Codegen、引擎与宏切换（`contract.native-build`）

本页明确原生层的真实构建路径、7 个 Fabric 组件与 7 个 NativeModules 入口、本地 XCFramework 构建配方及历史实验边界；原生静态提取事实见 [native-interfaces.json](generated/native-interfaces.json)。

## 1. 工程结构、依赖与编译宏

- **iOS 主配置**：`ios/Podfile`（`RCT_NEW_ARCH_ENABLED=1`、`platform :ios, '26.0'`）挂载 4 个本地 Pod：`VLCKit`、`WhisperCpp`、`LlamaCpp`、`LibTorrent`，所有原生编译单元须在 `ios/OrvexRN.xcodeproj/project.pbxproj` 登记；头文件（`.h`）严禁包含 `@implementation`。
- **Scheme 与 Macros**：
  - 正式发布：`OrvexRN-Production`（`Release` 归档）与测试变体 `OrvexRN-Test`（`Test` 归档，共用 Bundle ID `dev.orvex.orvex.rn`）。
  - 启用正式宏（`project.pbxproj`）：`ORVEX_MODERN_PRODUCTION_MEDIA_PARSE=1`、`ORVEX_NATIVE_PIP_DRAWABLE=1`。
  - 历史/关闭实验宏：`ORVEX_CANONICAL_ASS_SEEK`、`ORVEX_CANONICAL_ASS_DRAWABLE`、`ORVEX_CANONICAL_ASS_MANUAL`（保持 `0`，对应早期 ASS/PiP 实验诊断路径）；`ORVEX_TEST_DIAGNOSTICS=1` 仅存在于 `Test` 配置。
- **本地 XCFramework 与源码补丁**（当前面向 `arm64` 真机 slice）：
  - `VLCKit 4.x`：`scripts/bootstrap-vlckit.sh` + `scripts/build-modern-vlckit-pip.sh`（基于 `3d0f0fa7` 与 `patches/` 下 5 项本地 `vlckit4-*.patch` 补丁：PiP 字幕合成、ASS 字体回退、ASS 选择性样式覆盖、实时热修改样式与 seek/切轨字幕热加载，另加停播原因回调补丁）。
  - `WhisperCpp`：`scripts/bootstrap-whisper.sh` + `scripts/build-whisper-ios.sh`（Metal + Silero VAD）。
  - `LlamaCpp`：`scripts/bootstrap-llama.sh` + `scripts/build-llama-ios.sh`（动态 `.xcframework`，仅导出 `_llama_*` 符号隔离 Whisper `_ggml_*`）。
  - `LibTorrent`：`scripts/bootstrap-libtorrent.sh` + `scripts/build-libtorrent-ios.sh`（`-fvisibility=hidden` 静态隔离 `libtorrent-rasterbar 2.x` + OpenSSL 3 + Boost）。
- **历史基线提示**：早期 `MobileVLCKit 3.7.5`（`scripts/bootstrap-mobilevlckit.sh`）及独立 PiP 候选（`Build 3`/`Build 4` / `dev.orvex.orvex.rn.pip.candidate`）属于已被正式 `VLCKit 4.x` 路线取代的历史参照。

## 2. Fabric 组件与 NativeModules 桥接表

- **7 个 Fabric Codegen 组件**（声明于根目录 `specs/*.ts`，在 `package.json` `codegenConfig.ios.componentProvider` 映射；注意区分 `specs/` 与产品行为规格 `openspec/specs/`）：
  `OrvexVLCPlayer`（`RCTOrvexVLCPlayer`）、`OrvexGlassSurface`（`RCTOrvexGlassSurface`）、`OrvexThumbnail`（`RCTOrvexThumbnail`）、`OrvexSymbol`（`RCTOrvexSymbol`）、`OrvexSystemTabs`（`RCTOrvexSystemTabs`）、`OrvexEdgeBackView`（`RCTOrvexEdgeBackView`）、`OrvexSettings`（`RCTOrvexSettings`）。
- **7 个 NativeModules**：
  `OrvexFolderAccess`（安全书签与目录）、`OrvexSecureStore`（iOS Keychain 敏感凭据存储）、`OrvexAISubtitles`（离线 AI 字幕与模型下载）、`OrvexDanmaku`（弹幕偏好与鉴权测试/缓存）、`OrvexDLNACast`（DLNA 发现与投屏）、`OrvexDownloadBridge`（原生下载与受管目录书签）、`OrvexTestDiagnostics`（Test 诊断事件日志）。
- **TurboModule 依赖提供器**：`ios/OrvexRN/OrvexRNDependencyProvider.h` 在 `moduleProviders` 显式补全 `RNAsyncStorage` 注册以支持 AsyncStorage 3.1.1 在 RN 0.88.1 New Architecture 下正常运行。

## 3. 验证层级边界（严禁混淆）

`source-contract`（如 `__tests__/native*Contract.test.js` 静态检查源码字串/pbxproj）与 `xcodebuild` / `devicectl` 覆盖安装，**均不等于**真实播放、硬解、声音、弹幕渲染、DLNA 投屏或文件授权恢复的端到端验收；所有验证必须标注证据层级与实际范围。
