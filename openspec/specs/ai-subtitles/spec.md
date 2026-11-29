# AI Subtitles Specification

## Purpose
定义完全运行在 iOS 端侧的离线 AI 字幕生成引擎规范，覆盖音轨提取、`WhisperCpp` 语音识别、符号隔离 `LlamaCpp` / Apple `TranslationSession` 离线翻译、断点续传模型管理以及按视频指纹缓存与挂载流程。

## Requirements

### Requirement: 全端侧离线音频提取、语音识别与翻译流水线
`OrvexAISubtitles` SHALL 在本地执行「音频提取（MP4/MOV 使用 `AVAssetReader`，MKV 等容器使用离屏 `VLCMediaPlayer` `:sout` 导出 WAV）→ `OrvexWhisperEngine`（Metal + Silero VAD）语音转写 → `OrvexLocalLLMTranslator`（仅导出 `_llama_*` 符号的动态 `llama.xcframework`）或 iOS 26 `OrvexAITranslator` 离线翻译」生成 `.srt` 字幕，全程 MUST 不上传用户视频或音频至外部云端转写服务。

#### Scenario: 为当前无中文字幕的视频生成双语 AI 字幕
- **WHEN** 用户在播放器选择当前已配置识别与翻译模型触发生成 `bilingual` 模式字幕
- **THEN** 系统依次播报提取、转写、翻译、保存阶段进度并在完成后生成双语 `.srt` 自动挂载到当前播放器

#### Scenario: 根据配置仅生成原文或纯中文译文字幕
- **WHEN** `outputMode` 设为 `original` 或 `chinese`
- **THEN** 流水线在 `original` 模式下跳过翻译直出转写 `.srt`，在 `chinese` 模式下输出译文 `.srt`

### Requirement: 可断点续传的模型管理与镜像源切换
`OrvexAIModelManager` SHALL 在 `NSUserDefaults`（`orvex.aiSubtitles.*` 5 键）保存默认识别模型（如 `small-q5_1`、`kotoba-v2-q5_0`、`large-v3-turbo-q5_0`）、翻译模型（含内置免下载 `apple-system` 或可选 GGUF 模型）、源语言、输出模式与下载镜像源（`hf-mirror` / `huggingface`），并将模型及 Silero VAD 下载至 `Application Support/Orvex/AIModels/`；下载 MUST 支持 `.part` 断点续传与单/全量清理，且目录须设置 `isExcludedFromBackup = true`。

#### Scenario: 暂停后断点续传下载并单独删除占用模型
- **WHEN** 用户暂停正在下载的模型任务后再次点击或删除单个已下载模型
- **THEN** 继续下载复用已有 `.part` 缓存进度完成校验，删除操作释放本地磁盘与中断缓存且在后台生成任务期间锁定危险删除

### Requirement: 按视频 SHA-256 指纹缓存、任务取消与自动挂载复用
生成的 AI 字幕 SHALL 以视频指纹命名存储在 `Application Support/Orvex/AISubtitles/`（`<sha256>.json` + `.srt`），并与 `OrvexSubtitleMemory`（`route="ai"`）联动以实现后续打开同视频秒级复用；用户发起取消任务请求时，引擎 MUST 在安全点中止当前识别/翻译管线并允许清除全部已缓存字幕。

#### Scenario: 命中已有 AI 字幕指纹缓存或中途取消生成
- **WHEN** 同一视频指纹下已存在与目标模式匹配的 AI 字幕缓存或用户在生成中点击取消
- **THEN** 命中缓存时直接挂载已有 `.srt` 无需重复计算，点击取消后任务安全退出并恢复空闲状态
