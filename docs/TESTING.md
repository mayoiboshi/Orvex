# Orvex RN 验证与构建规范

更新日期：2026-12-02。本文件规定日常开发分支与合并前门禁命令、测试分层边界、物理设备覆盖安装方法以及人工真机冒烟核对表。

## 1. 本地门禁（每次合并前必跑）

```bash
make check
python3 scripts/test-ass-media-setup.py
python3 scripts/test-system-pip-boundary.py
python3 scripts/test-player-eof.py
bash scripts/test-modern-production-media-parse.sh
bash scripts/test-modern-production-tracks.sh
make disk-check
```

- `make typecheck`（`npm run typecheck`）：全仓 TypeScript 严格类型检查，要求 0 错误。
- `make lint`（`npm run lint`）：ESLint 检查（要求 0 错误，`build/` 与 `prototypes/` 已排除）。
- `make test`（`npm test -- --runInBand --forceExit`）：运行 `__tests__/` 与 `src/` 下全部单元、状态机、UI 渲染、知识工具及原生源码契约测试。
- `make knowledge-check`（`npm run knowledge:check`）：只读校验 `docs/knowledge/manifest.json` 结构、路径边界、引用完整性以及 `docs/INDEX.md`、`storage-keys.json`、`native-interfaces.json` 与当前确定性生成结果的一致性；完成条目复核后可执行 `npm run knowledge:check -- --strict-review` 确保无过期 `active` 条目。
- **验证分层边界**：在检索与报告验证结果时，必须严格区分纯逻辑单测（`logic`）、Mock 组件/桥接测试（`component-mock`）、源码静态结构与 pbxproj 断言（`source-contract`）、宿主 clang 编译执行测试（`native-host`）、模拟器 UI 自动化（`ui-simulator`）与真机设备验收（`device`），不得以 `source-contract` 或构建/安装成功替代真实运行验收。
- `scripts/test-*.py` / `scripts/test-*.sh`：在 macOS 本机使用 `clang++ -std=c++17` 直接编译并测试从生产源码抽取的 EOF/恢复、系统画中画边界、ASS 媒体配置、VLC 轨道与解析状态机。
- `git diff --check`：禁止空白尾缀或冲突标记。
- `make disk-check`：核对磁盘可用空间（低于 45 GiB 告警，低于 35 GiB 阻断 iOS 构建；详见 [BUILD_ARTIFACTS.md](BUILD_ARTIFACTS.md)）。

## 2. iOS 依赖、构建与真机覆盖安装

> 注意：当前源码构建的 `local_pods/VLCKit/VLCKit.xcframework`、`local_pods/WhisperCpp/whisper.xcframework`、`local_pods/LlamaCpp/llama.xcframework` 仅含 `ios-arm64` 真机切片；执行 Xcode 构建时请使用 `-destination 'generic/platform=iOS'`（可配 `CODE_SIGNING_ALLOWED=NO`）或具体真机 UDID。

- **首次或依赖变动准备**：`make ios-deps`（依次执行 `scripts/bootstrap-vlckit.sh`、`scripts/bootstrap-whisper.sh`、`scripts/bootstrap-llama.sh` 与 `pod install --project-directory=ios --silent`）
- **真机快速覆盖安装（保留现有用户媒体与数据库，安装后不自动启动 App）**：
  ```bash
  make install-device-fast DEVICE=<UDID>
  # 若不指定 DEVICE，自动对当前 connected/paired 且处于可用状态的 iPhone/iPad 安装 Test 配置
  ```
- **完整重编签名安装（含 Pod / MobileVLCKit 校验）**：
  ```bash
  make install-device DEVICE=<UDID>
  ```
- 安装载体配置为 Scheme `OrvexRN-Test`、Configuration `Test`、Bundle ID `dev.orvex.orvex.rn`。构建产物落在仓库忽略目录 `build/DerivedData`，用后可按 [BUILD_ARTIFACTS.md](BUILD_ARTIFACTS.md) 清理旧产物。

## 3. 真机手测冒烟清单（验收阶段）

每次迭代合并入 `main` 并覆盖安装到真机后，需重点核对以下链路（**严禁破坏既有 `PlayerPage` 竖屏 V1 / 横屏 V2 布局**）：

1. **导入、目录与删除同步**
   - 单文件导入可原地起播，同名同目录/外部盘消歧名称清晰可辨。
   - 文件夹授权扫描后在系统“文件”应用删除某个测试视频，回 App 触发重新扫描，确认该条目从目录与媒体库同步移除且无残余“引用暂不可用”占位。
2. **播放核心、手势与字幕**
   - iPhone 竖屏进入播放页（16:9 舞台 + 下方目录队列）、旋转横屏进入 V2 舞台与横向缩略图选集、切集保持全屏、点击字幕按钮展示扁平化双槽位浮层（`主 | 副` 双字幕、本地与在线搜字、端侧 AI 字幕、实时样式与自定义字体、ASS 选择性覆盖、seek 与退出重进热加载）。
   - 左右边缘滑动亮度/音量反馈居中准确，退出播放时屏幕亮度恢复；启用迷你播放器时退出播放页底部出现胶囊并在点击后无缝恢复当前会话。
   - 若播放含内嵌 ASS 字幕视频，确认字幕字体回退显示正常。
3. **Bangumi 元数据、首页与设置**
   - 作品详情页可浏览 Bangumi 资料与切换候选/目录视图，且不阻塞本地队列切换；修改播放手势或排序等设置后返回即刻生效，重启后配置保留。
4. **多尺寸与视觉回退**
   - 核对 iPhone 与 iPad 分屏视图，以及系统“减弱透明度”或深浅外观切换时的文本与按钮可读性。
