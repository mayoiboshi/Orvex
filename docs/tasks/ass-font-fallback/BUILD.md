# 固定 MobileVLCKit ASS 回退构建

此入口只在**新的独立目录**执行官方源码构建，不改 app vendored framework、Pods、bootstrap 或签名。它描述可复核的源码过程，不保证跨机器二进制逐字节相同。当前运行中的诊断构建是另一目录；不要为验证此脚本启动第二个完整构建。

## 来源和补丁

- 官方 VLCKit：https://github.com/videolan/vlckit ，固定 `a213fd113c5c014556b40765966e77d439f0ddf9`。
- 官方 VLC：https://github.com/videolan/vlc ，固定 `6de05adcbaf2e8b85fe86aad4169393098628119`。
- 按固定 VLCKit `libvlc/patches/*.patch` 顺序执行官方 patch queue，然后应用 `patches/mobilevlckit-ass-fallback.patch`。
- 自有补丁 SHA256：`c2822c2219d481fa0e2415ec0f0489b89ffc09356e54b2a74aa09f1402265290`。
- 仅添加可选 `ssa-fallback-family/file`，默认值仍为空；libass 不做样式覆盖或字体 provider 切换。

## 前置条件和运行

需要已安装并可用的 Xcode/iOS SDK、Python3、Meson、CMake、Ninja、Git、make、tar、xz。明确将这些既有工具加入 PATH；脚本不安装系统工具、处理系统权限或接受 Xcode 条款。上游还会构建其固定 extras/tools 和 contrib；需要网络或已可用下载源。失败时保留证据，不自动修复系统环境。

```sh
# 如使用既有 Python venv，将其 bin 与已安装构建工具 bin 放入 PATH。
# 只在确认要启动独立完整构建时执行：
bash scripts/build-mobilevlckit-ass-fallback.sh
# 可选，必须是全新绝对路径：
ORVEX_VLCKIT_BUILD_DIR=/absolute/new/dedicated/build \
  bash scripts/build-mobilevlckit-ass-fallback.sh
```

默认目录 `build/VLCKitASSFallback`。已有目录（即使上次失败）一律拒绝，防止 reset/clean 覆盖他人状态；失败后人工检查日志，再选择新的空路径。不要指向 app 工作树、已使用的诊断目录或共享依赖目录。

官方实际入口 `/bin/sh buildMobileVLCKit.sh -n -a aarch64 -v`。`MAKE_JOBS=1`，清除 `MAKEFLAGS/MFLAGS`，通过上游支持的 `VLC_PATH` 保存调用者工具路径。`-n` 防止官方脚本重置已应用补丁的源码，**不等于离线**；contrib 仍可能下载。`-a aarch64` 会构建 ARM64 设备和模拟器依赖，但不运行模拟器，也不接触手机。

## 产物和验证边界

- `artifacts/MobileVLCKit-3.7.5-ass-fallback.tar.xz`：上游完成的整个 `MobileVLCKit.xcframework`，根目录即该名字。
- 同目录 `.tar.xz.sha256`：仅在构建、归档完成后生成；没有预先承诺实际 framework 哈希。
- `evidence/manifest.txt`：固定源、工具路径/版本、Xcode/SDK/编译器、参数。
- `evidence/build.log`、原补丁、官方 patch 校验与应用记录、VLC local diff、下载 tarball 校验、XCFramework Info.plist。
- 产物仍需主实施检查实际 arm64 设备 slice、模块/选项、原生 app 构建/签名及许可证/对应源码交付。Info.plist 检查不是功能验收。
- 主实施拿到真实完成产物后，才在隔离候选中设置精确 archive SHA 和 app dependency hookup。此脚本不自动变更 app bootstrap/podspec、不复制插件到旧 framework、不签名或安装。

检查脚本可用 `bash -n scripts/build-mobilevlckit-ass-fallback.sh`；语法通过不表示已执行完整构建。相同依赖版本的主机 CoreText 探针亦不等同于 iOS 设备验收。

## 已知 shell 与 Xcode 27.2 归档兼容问题

上游声明 `#!/bin/sh`，必须用 `/bin/sh` 调用。直接用非POSIX bash会让生成 plugin header/xcconfig 的 echo 保留字面 `\n`，导致编译/链接失败。新的源码构建入口始终使用官方解释器；不要手改生成文件。已有诊断构建可在人工核对后以 `/bin/sh buildMobileVLCKit.sh -n -l -a aarch64 -v` 重新生成链接清单（`-l`只跳过已完成库构建）；本入口不复用或修改已有诊断目录。

固定上游脚本将 framework archive 的 `IPHONEOS_DEPLOYMENT_TARGET` 硬编码为9.0；已观察 Xcode27.2 最终归档以65退出，明确要求最低15.0。库完成不等于归档成功。

入口仅在退出码65、最后120行含原 iphoneos archive 命令和精确的9.0→最低15.0错误、无其他 `: error:` 时，重试同一生成项目的最终 archive。仅命令行改为 `IPHONEOS_DEPLOYMENT_TARGET=15.0`，保留 arm64/Release/禁用bitcode/SKIP_INSTALL=no；不改源码、项目或签名。任何其他错误停止，重试失败也停止。

固定 `-a aarch64` 官方包装仅包含设备 framework，虽然此前编译了模拟器依赖；恢复步骤保持同样范围，附带实际存在的dSYM，调用 `xcodebuild -create-xcframework`。实际输出为 `source/vlckit/build/MobileVLCKit.xcframework`。库内最低目标没有借此批量修改；app仍最低iOS26，仍需完整候选链接验证。

证据新增 upstream-build.log、archive-failure-tail.log、archive-ios15.log、create-xcframework.log与manifest。脚本只完成静态检查，尚未实际运行，不能把预期恢复当作通过的构建结果。

## 本次已验证制品（2026-11-16）

- 官方两套 arm64 库编译完成；按上文 `/bin/sh -n -l` 重生成后，命令行 iOS15 archive 成功，`xcodebuild -create-xcframework` 成功。
- 设备-only archive：`MobileVLCKit-3.7.5-ass-fallback-c2822c22-ios-arm64.tar.xz`；SHA256 `4bdc6961c64660d94fd4df07a27fe239894e1553aba51f251e786b64307d1b32`。
- 未嵌入签名前动态库 SHA256 `7bf581f9c11553033ec1505848997095e43032cf44d2356776724888cd334527`；arm64，包含新fallback配置及原Helvetica默认值。
- archive 位于隔离工作树 `build/downloads/`，不入Git、不发布。bootstrap只接受此已复核archive（可用 `ORVEX_VLC_FALLBACK_ARCHIVE` 指定其本地副本），并校验既有解压动态库；缺失/不符即退出，不回退stock、不覆盖不同框架。
- 重跑源码流程会生成另一个可审查制品，必须重新校验、测试并显式更新bootstrap校验值，不能绕过现有校验。新脚本完成语法/分支检查，尚未从零再跑一遍；上述实际分步构建证据不能冒充脚本端到端复跑。
- 本地依赖须是工作树内完整目录；Metro拒绝跨工作树node_modules symlink。本次使用已有锁定node_modules的APFS副本，Pod重新生成后lock只改变MobileVLCKit spec checksum，未升级其他依赖。
- 65 suites / 344 tests、typecheck通过；lint仅9条既有warning。专项3项为源码/资源契约，不是iPhone运行测试。
- Test29完成一次完整签名构建并通过严格codesign验证，bundle/Team与Test28一致；最终路径刷新后的提交构建与archive记录存入本地candidate目录。未查询、安装或启动手机。
