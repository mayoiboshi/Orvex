# ai-local-subtitles：端侧离线 AI 字幕生成与翻译

- 等级及依据：L；新增跨原生音频提取（AVFoundation / VLCKit 4.x）、`whisper.cpp` Metal GPU 推理、Silero VAD 过滤、iOS 26 Apple `Translation` 离线批处理、模型下载管理以及 RN 设置/播放器菜单交互，但复用既有 `OrvexSubtitleMemory` 与外挂字幕挂载链路。
- 状态：已实现与离线构建验证（真机现场识别与翻译待设备联机安装后实测）
- 当前阶段：Implementation Complete（Phase 1A–1B 全部代码、测试与 `OrvexRN-Test` iOS arm64 真机编译已完成）
- 工作树/分支/基线：`feature/ai-local-subtitles`（基于 `main` @ `da230a1`）
- 负责人及并发占用：单线程执行
- 阻碍：`iPhone 17 Pro Max`（`00008150-001A1C441E38401C`）当前处于 `unavailable` 状态，待设备连接后执行 `devicectl` 安装及真机实测
- 下一步：在设备连接后安装 `build/DerivedData/Build/Products/Test-iphoneos/OrvexRN.app` 并在真实 `MP4/MKV`（含动漫 BGM / 日语对白 / PiP / 关闭重开）场景实测验收

## 需求与验收标准

### 目标
1. 在无联网 API 依赖、不上传用户视频或音频的前提下，完全在 iPhone/iPad 本机生成并挂载字幕（`.srt`）。
2. 通过应用内**按需下载量化小模型**控制 App 安装包增量（仅增加约 3–5 MB 引擎代码/着色器），支持模型切换与删除释放空间。
3. 支持从播放器当前视频提取音频（兼容 `MP4/MOV` 与 `MKV` 等多音轨封装），自动切分说话片段、抑制动漫 BGM/静音段幻觉，并支持日语/英语识别后离线翻译为简体中文或双语字幕。
4. 生成结果自动挂载到当前 `VLCMediaPlayer` 并通过 `OrvexSubtitleMemory`（`route = @"ai"`）持久化，天然支持竖屏/全屏、画中画字幕合成、字幕延迟微调以及下次打开自动恢复。

### 非目标（Phase 1）
- 不引入云端 ASR / LLM 翻译 API 或账号体系。
- 不替换或重造 VLC 字幕渲染器（完全复用现有外挂 `.srt` 挂载和 ASS/PiP 合成管线）。
- Phase 1 先落地“当前剧集全片提取 + 后台生成 + 完成后自动挂载”，当前播放位置优先切片与 iOS 26 `SpeechAnalyzer` 轻量备用引擎留待 Phase 2。

## 批准记录

| 关卡 | 状态 | 日期与用户消息引用/原话 | 明确批准的版本、范围及未决项 |
| --- | --- | --- | --- |
| A：技术方向确认 | 已批准 | 2026-11-23：「认可，另外你可以安装了」 | 批准采用 `whisper.cpp (Metal) + Silero VAD + iOS 26 Apple Translation` 全离线小模型按需下载方案；模型下载支持 `hf-mirror.com` 镜像及 `huggingface.co` 切换。 |

## 技术设计

### 1. 整体数据流

```text
视频文件 URL + 当前选中音轨 ID
  └─▶ OrvexAudioExtractor
        ├─ MP4/MOV 等 AVAsset 可读容器：AVAssetReader 极速重采样
        └─ MKV / FLAC / Opus / AC3 等容器：VLCKit 4.x `:sout` 离屏导出临时 16kHz mono s16le WAV
              └─▶ OrvexWhisperEngine (whisper.cpp Metal GPU + Silero VAD ggml-silero-v5.1.2.bin)
                    ├─ VAD 过滤纯音乐/静音段，抑制 BGM 循环幻觉与重复句
                    └─ 输出带精确起止时间戳的原文段列表
                          ├─ 模式 A：原文 SRT
                          └─ 模式 B/C：OrvexAITranslator（iOS 26 TranslationSession 离线批量翻译 -> 中文 / 中外双语 SRT）
                                └─▶ OrvexSubtitleMemoryStoreFile (route = @"ai") + 实时挂载到当前 VLCMediaPlayer
                                      └─ 自动清理临时 WAV，释放 whisper_context
```

### 2. 音频提取（`OrvexAudioExtractor`）
- 目标格式：`16000 Hz`、单声道（1ch）、`16-bit little-endian PCM WAV`（24 分钟番剧临时文件约 46 MB）。
- 路由策略：
  - 先探测 `AVURLAsset` 是否存在可读音轨；若容器支持（`MP4/M4V/MOV`），用 `AVAssetReader` + `AVAssetReaderAudioMixOutput` 直接硬件解码重采样导出。
  - 对于 `MKV` 等封装格式，使用独立离屏 `VLCMediaPlayer` 实例配合 `:sout=#transcode{acodec=s16l,channels=1,samplerate=16000}:std{access=file,mux=wav,dst=...}` 按当前选定音轨导出临时 WAV。
- 生命周期约束：临时 WAV 存放于应用临时目录（`NSTemporaryDirectory()`），推理结束、取消或失败时必须在 `@finally`/清理路径中删除。

### 3. ASR 引擎与模型目录（`OrvexWhisperEngine` + `OrvexAIModelManager`）
- 引擎构建：`whisper.cpp` iOS `arm64` 静态库（`GGML_METAL=ON`、`GGML_METAL_EMBED_LIBRARY=ON`、`GGML_ACCELERATE=ON`、`GGML_BLAS=ON`），打包为本地 Pod `local_pods/WhisperCpp/whisper.xcframework`。
- 抗幻觉策略：
  - 集成 Silero VAD 模型 `ggml-silero-v5.1.2.bin`（~885 KB）先行检测有效人声区间，跳过 OP/ED 纯音乐与空白背景。
  - 配置重复片段去重、合理 `no_speech_thold` / `entropy_thold` 与单句长度切分，防止片头/片尾无台词阶段刷屏重复文本。
- 端侧小模型存储：
  - 存储路径：`Application Support/Orvex/AIModels/`，对目录及所有模型文件设置 `NSURLIsExcludedFromBackupKey = YES`（不计入 iCloud 备份）。
  - 下载源管理：默认使用国内可直连镜像 `hf-mirror.com`，支持在原生设置「AI 字幕模型」中一键切换为官方源 `huggingface.co`；下载采用临时 `.part` 文件 + 断点续传进度回调 + 字节大小/SHA-256 完整性校验后再原子重命名生效。
- 预置按需下载模型清单：
  1. **轻量通用（默认推荐）**：`ggml-small-q5_1.bin`（约 190 MB）—— 日/英/中多语种均衡。
  2. **日语番剧专精**：`ggml-kotoba-whisper-v2.0-q5_0.bin`（约 538 MB）—— 日语对话与番剧表达专精微调。
  3. **高精度多语**：`ggml-large-v3-turbo-q5_0.bin`（约 574 MB）—— 多语种综合准确率最高。
  4. **前置语音检测（VAD，自动随首个模型下载）**：`ggml-silero-v5.1.2.bin`（约 885 KB）。

### 4. 离线翻译（`OrvexAITranslator`）
- 基于 iOS 26 `Translation` 框架：
  - 使用 `TranslationSession(installedSource:target:)` 对 ASR 识别出的字幕段列表执行全离线批处理（`ja -> zh-Hans`、`en -> zh-Hans` 等）。
  - 若目标语种离线翻译包尚未就绪，调用 `TranslationSession.Configuration(...).prepareTranslation()` 触发系统官方语言包下载弹窗（0 MB 应用体积增量）。
  - 输出模式：支持 **原文**、**简体中文**、**双语（上译下原 / 上原下译）** 三种标准 `.srt` 格式。

### 5. 播放器、内存管理与持久化边界
- **并发与内存护栏**：全局串行任务队列，同一时刻仅允许 1 个生成任务运行，防止与 `VLCKit 4.x` 硬件解码抢占内存；识别结束立即释放 `whisper_context` 及其 KV/Metal 缓存，支持用户取消生成。
- **字幕记忆**：生成后的 `.srt` 直接调用 `OrvexSubtitleMemoryStoreFile`（`route = @"ai"`）写入 `Application Support/Orvex/SubtitleMemory/`，自动绑定当前视频身份 SHA-256 与修订键，并通过主玩家视图挂载激活；再次打开同一集无需重复推理。
- **UI 入口**：
  - 播放器字幕菜单增加「AI 生成字幕」入口（识别语种：自动 / 日语 / 英语 / 中文；输出模式：原文 / 简体中文 / 双语；进度条与取消；未装模型时引导下载）。
  - 原生设置页新增「AI 字幕模型」二级页，提供模型列表、下载进度/取消、删除释放空间、默认模型切换与下载源（`hf-mirror.com` / `huggingface.co`）切换。

## 分阶段实施计划

- [x] **Phase 1A**：搭建 `docs/tasks/ai-local-subtitles/task.md` 并编制可复现 `whisper.cpp` iOS `arm64`（Metal GPU + embedded metallib + Silero VAD）静态 `whisper.xcframework` 本地 Pod。
- [x] **Phase 1B-1（模型与提取）**：实现 `OrvexAIModelManager`（模型清单、镜像切换、下载进度与校验、防 iCloud 备份、删除清理）与 `OrvexAudioExtractor`（AVAssetReader + VLCKit 4.x MKV 转 WAV）。
- [x] **Phase 1B-2（推理与翻译）**：实现 `OrvexWhisperEngine`（Metal + Silero VAD 推理与防幻觉去重）、`OrvexAITranslator`（Swift iOS 26 `TranslationSession` 离线批处理）与 `OrvexAISubtitleService`（SRT 生成 + 写入 `OrvexSubtitleMemory` + 挂载）。
- [x] **Phase 1B-3（界面与集成测试）**：接入原生播放器「AI 字幕」菜单与竖屏字幕面板、设置页「AI 字幕」管理、Jest 单测与 `OrvexRN-Test` 真机包编译链接验收（纯 ObjC 桥 `OrvexAISubtitleBridge` 解耦 `.mm` 与 Swift 模块边界）。

## 验收与交接

| 标准/场景 | 环境与版本 | 准确命令/操作 | 通过/失败/未验证 | 截图或报告链接 |
| --- | --- | --- | --- | --- |
| Phase 1A：`whisper.xcframework` 构建与校验 | macOS + iOS SDK + CMake (`whisper.cpp` @ `5eaee0cc`) | `./scripts/build-whisper-ios.sh` / `./scripts/bootstrap-whisper.sh` | 通过（`arm64` Metal embedded `8.3M` 归档已生成） | [build-whisper-ios.sh](file:///Users/wanzhenyu/AntiGravityProjects/orvex_rn/scripts/build-whisper-ios.sh) |
| TypeScript / ESLint / Jest / diff-check | Node + Jest 86 suites / 491 tests | `make check` | 通过（0 TS/ESLint error；86/86 suites、491/491 tests 全绿） | [aiSubtitles.test.ts](file:///Users/wanzhenyu/AntiGravityProjects/orvex_rn/__tests__/aiSubtitles.test.ts) |
| 原生 PiP / ASS / EOF 契约脚本 | macOS clang++ standalone probe | `python3 scripts/test-ass-media-setup.py && python3 scripts/test-system-pip-boundary.py && python3 scripts/test-player-eof.py` | 通过（B8/B9、14 项 PiP 边界、17 项 EOF 契约全绿） | [test-system-pip-boundary.py](file:///Users/wanzhenyu/AntiGravityProjects/orvex_rn/scripts/test-system-pip-boundary.py) |
| iOS 真机目标编译与符号链接验证 | Xcode `OrvexRN-Test` (`generic/platform=iOS`, arm64) | `xcodebuild ... -scheme OrvexRN-Test ... build` & `nm -a ...` | 通过（已链接 `_whisper_init_from_file_with_params`、`_ggml_metal_init`、`OrvexAISubtitlesModule`） | [NativeComponents.mm](file:///Users/wanzhenyu/AntiGravityProjects/orvex_rn/ios/OrvexRN/NativeComponents.mm) |
| 真机安装与端到端长视频/翻译/PiP 实测 | `iPhone 17 Pro Max` (`00008150-001A1C441E38401C`) | `xcrun devicectl list devices` | 未执行（设备当前状态为 `unavailable`，待连接后安装实测） | — |
