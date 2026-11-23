# ai-local-subtitles：端侧离线 AI 字幕生成与翻译

- 等级及依据：L；包含跨原生音频提取（AVFoundation / VLCKit 4.x）、`whisper.cpp` Metal GPU 推理（Beam Search + prompt + 碎句合并）、Silero VAD 过滤、动态隔离 `llama.cpp` Metal 端侧小 LLM 上下文翻译（HY-MT1.5 / Qwen2.5）及 Apple `Translation` 兜底、模型下载管理以及 RN 设置/播放器菜单交互，复用既有 `OrvexSubtitleMemory` 与外挂字幕挂载链路。
- 状态：已完成实现、全量测试、符号验证并安装至 `iPhone 17 Pro Max`（待真机使用新模型复测长视频翻译效果）
- 当前阶段：Phase 1C Complete（离线 ASR 质量优化 + 本地小 LLM 上下文翻译已集成并通过构建与真机安装）
- 工作树/分支/基线：`feature/ai-local-subtitles`（基于 `main` @ `da230a1`，增量基于 `b746a18`）
- 负责人及并发占用：单线程执行
- 阻碍：无（`iPhone 17 Pro Max` 已连接并完成测试包安装）
- 下一步：在真机端安装推荐模型「日语番剧专精」（`kotoba-v2-q5_0`）与「混元翻译 1.8B」（`hy-mt-1.8b-q4`）或「通义千问 3B」（`qwen2.5-3b-q4`），针对动漫番剧/长视频进行现场识别与上下文翻译验收。

## 需求与验收标准

### 目标
1. 在无联网 API 依赖、不上传用户视频或音频的前提下，完全在 iPhone/iPad 本机生成并挂载字幕（`.srt`）。
2. 通过应用内**按需下载量化小模型**控制 App 安装包增量，支持语音识别模型与本地翻译模型独立下载、切换与删除释放空间。
3. 支持从播放器当前视频提取音频（兼容 `MP4/MOV` 与 `MKV` 等多音轨封装），自动切分说话片段、抑制动漫 BGM/静音段幻觉、合并碎句，并用本地小 LLM 结合上下文与动漫/影视口语风格离线翻译为简体中文或双语字幕。
4. 生成结果自动挂载到当前 `VLCMediaPlayer` 并通过 `OrvexSubtitleMemory`（`route = @"ai"`）持久化，天然支持竖屏/全屏、画中画字幕合成、字幕延迟微调以及下次打开自动恢复。

### 非目标（Phase 1）
- 不引入云端 ASR / LLM 翻译 API 或账号体系。
- 不替换或重造 VLC 字幕渲染器（完全复用现有外挂 `.srt` 挂载和 ASS/PiP 合成管线）。
- 当前播放位置优先切片与 iOS 26 `SpeechAnalyzer` 轻量备用引擎留待 Phase 2。

## 批准记录

| 关卡 | 状态 | 日期与用户消息引用/原话 | 明确批准的版本、范围及未决项 |
| --- | --- | --- | --- |
| A：技术方向确认 | 已批准 | 2026-11-23：「认可，另外你可以安装了」 | 批准采用 `whisper.cpp (Metal) + Silero VAD + iOS 26 Apple Translation` 全离线小模型按需下载方案；模型下载支持 `hf-mirror.com` 镜像及 `huggingface.co` 切换。 |
| B：Phase 1C 离线 ASR + 本地 LLM 升级 | 已批准 | 2026-11-23：选中「离线优化 ASR + 引入本地小 LLM 翻译（按需下载 ~1.1GB 翻译模型如 Qwen/HY-MT，上下文批译+动漫口语风格，100% 离线）」 | 批准优化 Whisper 解码与碎句合并，并引入动态隔离 `llama.cpp` (`llama.xcframework`) 与 `hy-mt-1.8b-q4` / `qwen2.5-3b-q4` / `apple-system` 翻译引擎。 |

## 技术设计

### 1. 整体数据流

```text
视频文件 URL + 当前选中音轨 ID
  └─▶ OrvexAudioExtractor
        ├─ MP4/MOV 等 AVAsset 可读容器：AVAssetReader 极速重采样
        └─ MKV / FLAC / Opus / AC3 等容器：VLCKit 4.x `:sout` 离屏导出临时 16kHz mono s16le WAV
              └─▶ OrvexWhisperEngine (whisper.cpp Metal GPU + Silero VAD ggml-silero-v5.1.2.bin)
                    ├─ VAD 过滤纯音乐/静音段，Beam Search (`beam_size=5`, `temperature_inc=0.2`, `no_context=false`, 日/中 `initial_prompt`)
                    ├─ OrvexAISubtitleTypes.mergeFragmentedSegments（<=350ms 间隔、非终结标点、合并上限 6000ms / 44 字符）
                    └─ 输出连贯原文段列表
                          ├─ 模式 A：原文 SRT
                          └─ 模式 B/C：
                                ├─ 默认：OrvexLocalLLMTranslator（llama.framework Metal + 3 行滑动上下文 + hunyuan-dense / ChatML 模板）
                                └─ 兜底/系统选项：OrvexAITranslator（iOS 26 TranslationSession 离线批量翻译）
                                      └─▶ OrvexSubtitleMemoryStoreFile (route = @"ai") + 实时挂载到当前 VLCMediaPlayer
                                            └─ 自动清理临时 WAV，释放 whisper_context 与 llama_context
```

### 2. 音频提取（`OrvexAudioExtractor`）
- 目标格式：`16000 Hz`、单声道（1ch）、`16-bit little-endian PCM WAV`（24 分钟番剧临时文件约 46 MB）。
- 路由策略：
  - 先探测 `AVURLAsset` 是否存在可读音轨；若容器支持（`MP4/M4V/MOV`），用 `AVAssetReader` + `AVAssetReaderAudioMixOutput` 直接硬件解码重采样导出。
  - 对于 `MKV` 等封装格式，使用独立离屏 `VLCMediaPlayer` 实例配合 `:sout=#transcode{acodec=s16l,channels=1,samplerate=16000}:std{access=file,mux=wav,dst=...}` 按当前选定音轨导出临时 WAV。
- 生命周期约束：临时 WAV 存放于应用临时目录（`NSTemporaryDirectory()`），推理结束、取消或失败时必须在 `@finally`/清理路径中删除。

### 3. ASR 引擎与模型目录（`OrvexWhisperEngine` + `OrvexAIModelManager`）
- 引擎构建：`whisper.cpp` iOS `arm64` 静态库（`GGML_METAL=ON`、`GGML_METAL_EMBED_LIBRARY=ON`、`GGML_ACCELERATE=ON`、`GGML_BLAS=ON`），打包为本地 Pod `local_pods/WhisperCpp/whisper.xcframework`。
- 识别与抗幻觉策略：
  - 集成 Silero VAD 模型 `ggml-silero-v5.1.2.bin`（~885 KB）先行检测有效人声区间，跳过 OP/ED 纯音乐与空白背景。
  - 升级解码参数为 Beam Search（`beam_size = 5`、`temperature_inc = 0.2`、`no_context = false`），为日语与中文注入标点化 `initial_prompt`，提升专有名词与连续对话一致性。
  - 推理后先执行重复片断去重，再调用 `OrvexAISubtitleTypes.mergeFragmentedSegments:` 合并时间间隔 ≤ 350ms 且无句末标点的短碎句（单句合并上限 6000ms、44 字符）。
- 端侧小模型存储：
  - 存储路径：`Application Support/Orvex/AIModels/`，对目录及所有模型文件设置 `NSURLIsExcludedFromBackupKey = YES`（不计入 iCloud 备份）。
  - 下载源管理：默认使用国内可直连镜像 `hf-mirror.com`，支持在原生设置「AI 字幕模型」中一键切换为官方源 `huggingface.co`；下载采用临时 `.part` 文件 + 断点续传进度回调 + 字节大小/SHA-256 完整性校验后再原子重命名生效。
- 预置语音识别模型（按需下载）：
  1. **轻量通用（默认推荐）**：`ggml-small-q5_1.bin`（约 190 MB）—— 日/英/中多语种均衡。
  2. **日语番剧专精**：`ggml-kotoba-whisper-v2.0-q5_0.bin`（约 538 MB）—— 日语对话与番剧专有名词强烈推荐。
  3. **高精度多语**：`ggml-large-v3-turbo-q5_0.bin`（约 574 MB）—— 多语种综合准确率最高。
  4. **前置语音检测（VAD，自动随首个模型下载）**：`ggml-silero-v5.1.2.bin`（约 885 KB）。

### 4. 本地小 LLM 上下文翻译与系统兜底（`OrvexLocalLLMTranslator` + `OrvexAITranslator`）
- **动态库隔离架构**：通过 [scripts/build-llama-ios.sh](file:///Users/wanzhenyu/AntiGravityProjects/orvex_rn/scripts/build-llama-ios.sh) 构建 iOS `arm64` 动态 `@rpath/llama.framework/llama` 并打包为 `local_pods/LlamaCpp/llama.xcframework`，链接阶段限定 `-Wl,-exported_symbol,'_llama_*'`，完全隐藏 `llama.cpp` 内部 `_ggml_*` 符号，彻底避免与静态 `whisper.xcframework` 的 `_ggml_*` 符号冲突。
- **端侧上下文翻译（`OrvexLocalLLMTranslator`）**：
  - 使用 Metal 加速（`n_ctx = 2048`、`n_batch = 512`、`n_gpu_layers = 99`），逐条维护前 3 句滑动上下文窗口，按语种采用 HY-MT1.5 内置 `"hunyuan-dense"` 模板与 Qwen2.5 ChatML 模板执行低幻觉口语化翻译，并在每条译文后清理 KV 缓存（`llama_memory_clear`）与重置采样器（`llama_sampler_reset`）。
  - 预置翻译引擎清单：
    1. **混元翻译 1.8B（默认推荐）**：`hy-mt-1.8b-q4`（`HY-MT1.5-1.8B-Q4_K_M.gguf`，约 1.13 GB / `1133080512` 字节）。
    2. **通义千问 3B（进阶质量）**：`qwen2.5-3b-q4`（`qwen2.5-3b-instruct-q4_k_m.gguf`，约 2.10 GB / `2104932768` 字节）。
    3. **系统内置翻译（免下载兜底）**：`apple-system`（iOS 26 `TranslationSession` 离线批处理）。
- **输出模式**：支持 **原文**、**简体中文**、**双语（上译下原 / 上原下译）** 三种标准 `.srt` 格式。

### 5. 播放器、内存管理与持久化边界
- **并发与内存护栏**：全局串行任务队列，同一时刻仅允许 1 个生成任务运行，防止与 `VLCKit 4.x` 硬件解码抢占内存；识别与翻译结束均立即释放 `whisper_context` 与 `llama_context`，支持用户取消生成。
- **字幕记忆**：生成后的 `.srt` 直接调用 `OrvexSubtitleMemoryStoreFile`（`route = @"ai"`）写入 `Application Support/Orvex/SubtitleMemory/`，自动绑定当前视频身份 SHA-256 与修订键，并通过主玩家视图挂载激活；再次打开同一集无需重复推理。
- **UI 入口**：
  - 播放器原生 `"ai"` 菜单及竖屏字幕弹窗均提供识别模型（`识别模型`）与翻译引擎（`翻译引擎`）独立切换/下载入口，以及识别语种、输出模式与进度取消控制。
  - 原生设置页「AI 字幕」分组同时展示 ASR 模型与翻译模型列表（下载进度/取消、删除释放空间、默认模型切换与镜像源切换）。

## 分阶段实施计划

- [x] **Phase 1A**：搭建 `docs/tasks/ai-local-subtitles/task.md` 并编制可复现 `whisper.cpp` iOS `arm64`（Metal GPU + embedded metallib + Silero VAD）静态 `whisper.xcframework` 本地 Pod。
- [x] **Phase 1B-1（模型与提取）**：实现 `OrvexAIModelManager`与 `OrvexAudioExtractor`（AVAssetReader + VLCKit 4.x MKV 转 WAV）。
- [x] **Phase 1B-2（推理与翻译）**：实现 `OrvexWhisperEngine`、`OrvexAITranslator` 与 `OrvexAISubtitleService`。
- [x] **Phase 1B-3（界面与集成测试）**：接入原生播放器「AI 字幕」菜单与竖屏字幕面板、设置页「AI 字幕」管理、Jest 单测与 `OrvexRN-Test` 真机包编译链接验收。
- [x] **Phase 1C（ASR 优化与本地 LLM 翻译升级）**：升级 Whisper Beam Search + prompt + `mergeFragmentedSegments:` 碎句合并；构建动态符号隔离 `llama.xcframework`；实现 `OrvexLocalLLMTranslator` 与 `hy-mt-1.8b-q4` / `qwen2.5-3b-q4` / `apple-system` 翻译引擎接入与 UI 联动。

## 验收与交接

| 标准/场景 | 环境与版本 | 准确命令/操作 | 通过/失败/未验证 | 截图或报告链接 |
| --- | --- | --- | --- | --- |
| Phase 1A：`whisper.xcframework` 构建与校验 | macOS + iOS SDK + CMake (`whisper.cpp` @ `5eaee0cc`) | `./scripts/build-whisper-ios.sh` / `./scripts/bootstrap-whisper.sh` | 通过（`arm64` Metal embedded 归档已生成） | [build-whisper-ios.sh](file:///Users/wanzhenyu/AntiGravityProjects/orvex_rn/scripts/build-whisper-ios.sh) |
| Phase 1C：`llama.xcframework` 动态构建与符号隔离 | macOS + iOS SDK + CMake (`llama.cpp` 动态 framework) | `./scripts/build-llama-ios.sh` / `./scripts/bootstrap-llama.sh` | 通过（导出 `_llama_*`，零 `_ggml_*` 泄漏，archive SHA-256 `35665168...`） | [build-llama-ios.sh](file:///Users/wanzhenyu/AntiGravityProjects/orvex_rn/scripts/build-llama-ios.sh) |
| TypeScript / ESLint / Jest / diff-check | Node + Jest 86 suites / 492 tests | `make check` | 通过（0 TS 错误、0 ESLint 错误 / 49 warnings；86/86 suites、492/492 tests 全绿；`git diff --check` 通过） | [aiSubtitles.test.ts](file:///Users/wanzhenyu/AntiGravityProjects/orvex_rn/__tests__/aiSubtitles.test.ts) |
| 原生 PiP / ASS / EOF 契约脚本 | macOS clang++ standalone probe | `python3 scripts/test-ass-media-setup.py && python3 scripts/test-system-pip-boundary.py && python3 scripts/test-player-eof.py` | 通过（B8/B9、14 项 PiP 边界、17 项 EOF 契约全绿） | [test-system-pip-boundary.py](file:///Users/wanzhenyu/AntiGravityProjects/orvex_rn/scripts/test-system-pip-boundary.py) |
| iOS 真机目标编译与动态库符号检查 | Xcode `OrvexRN-Test` (`generic/platform=iOS`, arm64) | `xcodebuild ... -scheme OrvexRN-Test ... build`、`nm -a`、`otool -L`、`nm -gU` | 通过（链接 `OrvexLocalLLMTranslator`、Whisper/Metal 与 `@rpath/llama.framework/llama`；`llama.framework` 导出 `_llama_model_load_from_file` / `_llama_decode` 且无 `_ggml_*` 泄漏） | [OrvexLocalLLMTranslator.mm](file:///Users/wanzhenyu/AntiGravityProjects/orvex_rn/ios/OrvexRN/AISubtitles/OrvexLocalLLMTranslator.mm) |
| 真机安装验证 | `iPhone 17 Pro Max` (`00008150-001A1C441E38401C`) | `xcrun devicectl device install app --device 00008150-001A1C441E38401C build/DerivedData/Build/Products/Test-iphoneos/OrvexRN.app` | 已安装成功（`dev.orvex.orvex.rn`，未主动启动，待用户现场选用新模型实测长视频） | — |
