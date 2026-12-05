#import "OrvexWhisperEngine.h"
#import <whisper/whisper.h>
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <string>
#include <vector>

static NSError *OrvexWhisperError(NSInteger code, NSString *message)
{
  return [NSError errorWithDomain:@"OrvexWhisperEngine"
                             code:code
                         userInfo:@{NSLocalizedDescriptionKey: message ?: @"语音识别失败"}];
}

static uint16_t ReadLE16(const uint8_t *p)
{
  return (uint16_t)p[0] | ((uint16_t)p[1] << 8);
}

static uint32_t ReadLE32(const uint8_t *p)
{
  return (uint32_t)p[0] | ((uint32_t)p[1] << 8) | ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24);
}

struct OrvexMappedWAV {
  const int16_t *samples = nullptr;
  uint16_t channels = 0;
  size_t totalFrames = 0;
};

static bool ParseMono16kWAV(NSData *data, OrvexMappedWAV &outWAV, NSError **error)
{
  if (!data || data.length < 44) {
    if (error && !*error) *error = OrvexWhisperError(1, @"音频文件无效或过短");
    return false;
  }

  const uint8_t *bytes = (const uint8_t *)data.bytes;
  size_t len = (size_t)data.length;
  if (memcmp(bytes, "RIFF", 4) != 0 || memcmp(bytes + 8, "WAVE", 4) != 0) {
    if (error) *error = OrvexWhisperError(2, @"不支持的音频格式（非 WAV）");
    return false;
  }

  uint16_t audioFormat = 0;
  uint16_t channels = 0;
  uint32_t sampleRate = 0;
  uint16_t bitsPerSample = 0;
  const uint8_t *pcmPtr = NULL;
  size_t pcmBytes = 0;

  size_t pos = 12;
  while (pos + 8 <= len) {
    uint32_t chunkSize = ReadLE32(bytes + pos + 4);
    const uint8_t *chunkId = bytes + pos;
    size_t payloadStart = pos + 8;
    if (payloadStart > len) break;
    size_t available = std::min((size_t)chunkSize, len - payloadStart);

    if (memcmp(chunkId, "fmt ", 4) == 0 && available >= 16) {
      audioFormat = ReadLE16(bytes + payloadStart + 0);
      channels = ReadLE16(bytes + payloadStart + 2);
      sampleRate = ReadLE32(bytes + payloadStart + 4);
      bitsPerSample = ReadLE16(bytes + payloadStart + 14);
    } else if (memcmp(chunkId, "data", 4) == 0) {
      pcmPtr = bytes + payloadStart;
      pcmBytes = available;
      break;
    }

    size_t padded = (size_t)chunkSize + ((chunkSize & 1U) ? 1U : 0U);
    if (padded > len - payloadStart) break;
    pos = payloadStart + padded;
  }

  if (audioFormat != 1 || bitsPerSample != 16 || channels == 0 || sampleRate != 16000 || !pcmPtr || pcmBytes < 2) {
    if (error) *error = OrvexWhisperError(3, @"音频采样参数不符合 16kHz 16-bit PCM 要求");
    return false;
  }

  size_t totalFrames = pcmBytes / (2U * (size_t)channels);
  if (totalFrames == 0) {
    if (error) *error = OrvexWhisperError(1, @"音频文件无效或过短");
    return false;
  }
  outWAV.samples = (const int16_t *)pcmPtr;
  outWAV.channels = channels;
  outWAV.totalFrames = totalFrames;
  return true;
}

static void ExtractMono16kFloatSlice(const OrvexMappedWAV &wav,
                                     size_t startFrame,
                                     size_t frameCount,
                                     std::vector<float> &outSlice)
{
  if (startFrame >= wav.totalFrames || frameCount == 0) {
    outSlice.clear();
    return;
  }
  size_t count = std::min(frameCount, wav.totalFrames - startFrame);
  outSlice.resize(count);
  const int16_t *src = wav.samples + startFrame * (size_t)wav.channels;
  if (wav.channels == 1) {
    for (size_t i = 0; i < count; i++) {
      outSlice[i] = (float)src[i] / 32768.0f;
    }
  } else {
    for (size_t i = 0; i < count; i++) {
      float acc = 0.0f;
      for (uint16_t c = 0; c < wav.channels; c++) {
        acc += (float)src[i * wav.channels + c] / 32768.0f;
      }
      outSlice[i] = acc / (float)wav.channels;
    }
  }
}

struct OrvexWhisperRunState {
  BOOL (^isCancelled)(void);
  void (^progress)(double);
  size_t chunkIndex;
  size_t chunkCount;
};

static bool OrvexWhisperAbortCallback(void *userData)
{
  OrvexWhisperRunState *state = (OrvexWhisperRunState *)userData;
  return state && state->isCancelled && state->isCancelled();
}

static bool OrvexWhisperEncoderBeginCallback(struct whisper_context *ctx, struct whisper_state *state, void *userData)
{
  (void)ctx;
  (void)state;
  return !OrvexWhisperAbortCallback(userData);
}

static void OrvexWhisperProgressCallback(struct whisper_context *ctx, struct whisper_state *state, int progress, void *userData)
{
  (void)ctx;
  (void)state;
  OrvexWhisperRunState *runState = (OrvexWhisperRunState *)userData;
  if (runState && runState->progress) {
    double local = std::clamp((double)progress / 100.0, 0.0, 1.0);
    size_t count = std::max<size_t>(1, runState->chunkCount);
    double overall = ((double)runState->chunkIndex + local) / (double)count;
    runState->progress(std::clamp(overall, 0.0, 0.99));
  }
}

struct OrvexWhisperContextGuard {
  struct whisper_context *ctx;
  ~OrvexWhisperContextGuard()
  {
    if (ctx) {
      whisper_free(ctx);
      ctx = nullptr;
    }
  }
};

struct OrvexWhisperVadContextGuard {
  struct whisper_vad_context *vctx = nullptr;
  ~OrvexWhisperVadContextGuard()
  {
    if (vctx) {
      whisper_vad_free(vctx);
      vctx = nullptr;
    }
  }
};

struct OrvexWhisperVadSegmentsGuard {
  struct whisper_vad_segments *segments = nullptr;
  ~OrvexWhisperVadSegmentsGuard()
  {
    if (segments) {
      whisper_vad_free_segments(segments);
      segments = nullptr;
    }
  }
};

struct OrvexSpeechChunk {
  size_t startSample;
  size_t endSample;
  int64_t startMs;
};

static constexpr size_t kOrvexSampleRate = 16000;
static constexpr size_t kOrvexMaxChunkSamples = 25 * kOrvexSampleRate;      // 25s
static constexpr size_t kOrvexMaxMergeGapSamples = 800 * 16;                // 800ms
static constexpr size_t kOrvexMinChunkSamples = kOrvexSampleRate / 10;      // 100ms

static void AppendBoundedSpeechInterval(std::vector<OrvexSpeechChunk> &chunks, size_t startSample, size_t endSample)
{
  size_t pos = startSample;
  while (pos < endSample) {
    size_t sliceEnd = std::min(endSample, pos + kOrvexMaxChunkSamples);
    if (sliceEnd - pos >= kOrvexMinChunkSamples) {
      int64_t startMs = (int64_t)llround((double)pos / 16.0);
      chunks.push_back(OrvexSpeechChunk{pos, sliceEnd, startMs});
    }
    pos = sliceEnd;
  }
}

static std::vector<OrvexSpeechChunk> BuildSpeechChunks(const std::vector<float> &pcm,
                                                       NSString * _Nullable vadModelPath,
                                                       int nThreads)
{
  const size_t total = pcm.size();
  std::vector<OrvexSpeechChunk> chunks;
  if (total < kOrvexMinChunkSamples) {
    return chunks;
  }

  bool vadEvaluated = false;
  if (vadModelPath.length > 0 && [NSFileManager.defaultManager isReadableFileAtPath:vadModelPath]) {
    struct whisper_vad_context_params vadCtxParams = whisper_vad_default_context_params();
    vadCtxParams.n_threads = nThreads;
    vadCtxParams.use_gpu = false;

    OrvexWhisperVadContextGuard vadGuard;
    vadGuard.vctx = whisper_vad_init_from_file_with_params(vadModelPath.fileSystemRepresentation, vadCtxParams);
    if (vadGuard.vctx) {
      struct whisper_vad_params vp = whisper_vad_default_params();
      vp.threshold = 0.45f;
      vp.min_speech_duration_ms = 250;
      vp.min_silence_duration_ms = 300;
      vp.max_speech_duration_s = 22.0f;
      vp.speech_pad_ms = 180;

      OrvexWhisperVadSegmentsGuard segsGuard;
      segsGuard.segments = whisper_vad_segments_from_samples(vadGuard.vctx, vp, pcm.data(), (int)total);
      if (segsGuard.segments) {
        vadEvaluated = true;
        const int nVad = whisper_vad_segments_n_segments(segsGuard.segments);
        std::vector<std::pair<size_t, size_t>> intervals;
        intervals.reserve((size_t)std::max(0, nVad));
        for (int i = 0; i < nVad; i++) {
          float t0cs = whisper_vad_segments_get_segment_t0(segsGuard.segments, i);
          float t1cs = whisper_vad_segments_get_segment_t1(segsGuard.segments, i);
          size_t s0 = (size_t)std::clamp<long long>(llround((double)t0cs * 160.0), 0LL, (long long)total);
          size_t s1 = (size_t)std::clamp<long long>(llround((double)t1cs * 160.0), (long long)s0, (long long)total);
          if (s1 - s0 >= kOrvexMinChunkSamples) {
            if (!intervals.empty()) {
              auto &prev = intervals.back();
              if (s0 <= prev.second + kOrvexMaxMergeGapSamples && (s1 - prev.first) <= kOrvexMaxChunkSamples) {
                prev.second = std::max(prev.second, s1);
                continue;
              }
            }
            intervals.push_back({s0, s1});
          }
        }
        for (const auto &iv : intervals) {
          AppendBoundedSpeechInterval(chunks, iv.first, iv.second);
        }
      }
    }
  }

  // Only fall back to full-window chunking when VAD was unavailable or failed.
  // A clean zero-segment VAD result indicates no speech and remains empty.
  if (!vadEvaluated && chunks.empty()) {
    AppendBoundedSpeechInterval(chunks, 0, total);
  }
  return chunks;
}

@implementation OrvexWhisperEngine

+ (nullable NSArray<OrvexAISubtitleSegment *> *)transcribeWAVAtURL:(NSURL *)wavURL
                                                         modelPath:(NSString *)modelPath
                                                      vadModelPath:(nullable NSString *)vadModelPath
                                                          language:(NSString *)language
                                                  detectedLanguage:(NSString * _Nullable * _Nullable)detectedLanguage
                                                       isCancelled:(BOOL (^)(void))isCancelled
                                                          progress:(void (^ _Nullable)(double progress))progress
                                                             error:(NSError **)error
{
  if (modelPath.length == 0 || ![NSFileManager.defaultManager isReadableFileAtPath:modelPath]) {
    if (error) *error = OrvexWhisperError(10, @"离线识别模型文件不存在");
    return nil;
  }

  NSData *wavData = [NSData dataWithContentsOfURL:wavURL options:NSDataReadingMappedIfSafe error:error];
  OrvexMappedWAV wav;
  if (!ParseMono16kWAV(wavData, wav, error)) {
    return nil;
  }

  if (isCancelled && isCancelled()) {
    if (error) *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSUserCancelledError userInfo:@{NSLocalizedDescriptionKey: @"已取消生成"}];
    return nil;
  }

  int cpuCount = (int)NSProcessInfo.processInfo.activeProcessorCount;
  int nThreads = std::max(2, std::min(4, cpuCount));

  // Stream Silero VAD in bounded 10-minute windows (~36 MB float max) to avoid loading multi-hour PCM into memory.
  static constexpr size_t kOrvexVADWindowFrames = 16000 * 600;
  std::vector<OrvexSpeechChunk> chunks;
  for (size_t windowStart = 0; windowStart < wav.totalFrames; windowStart += kOrvexVADWindowFrames) {
    if (isCancelled && isCancelled()) {
      if (error) *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSUserCancelledError userInfo:@{NSLocalizedDescriptionKey: @"已取消生成"}];
      return nil;
    }
    size_t windowFrames = std::min(kOrvexVADWindowFrames, wav.totalFrames - windowStart);
    std::vector<float> windowPCM;
    ExtractMono16kFloatSlice(wav, windowStart, windowFrames, windowPCM);
    std::vector<OrvexSpeechChunk> windowChunks = BuildSpeechChunks(windowPCM, vadModelPath, nThreads);
    for (OrvexSpeechChunk &c : windowChunks) {
      c.startSample += windowStart;
      c.endSample += windowStart;
      c.startMs = (int64_t)llround((double)c.startSample / 16.0);
      chunks.push_back(c);
    }
  }
  if (chunks.empty()) {
    if (progress) progress(1.0);
    return @[];
  }

  if (isCancelled && isCancelled()) {
    if (error) *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSUserCancelledError userInfo:@{NSLocalizedDescriptionKey: @"已取消生成"}];
    return nil;
  }

  struct whisper_context_params cparams = whisper_context_default_params();
  cparams.use_gpu = true;

  struct whisper_context *ctx = whisper_init_from_file_with_params(modelPath.fileSystemRepresentation, cparams);
  if (!ctx) {
    if (error) *error = OrvexWhisperError(11, @"无法加载离线识别模型");
    return nil;
  }
  OrvexWhisperContextGuard guard{ctx};

  BOOL isKotoba = [modelPath.lowercaseString containsString:@"kotoba"];
  struct whisper_full_params wparams = isKotoba
      ? whisper_full_default_params(WHISPER_SAMPLING_GREEDY)
      : whisper_full_default_params(WHISPER_SAMPLING_BEAM_SEARCH);
  if (isKotoba) {
    wparams.greedy.best_of = 1;
  } else {
    wparams.beam_search.beam_size = 5;
  }
  wparams.n_threads = nThreads;
  wparams.translate = false;
  wparams.temperature = 0.0f;
  wparams.temperature_inc = 0.2f;
  wparams.no_context = true;
  wparams.vad = false;
  wparams.print_progress = false;
  wparams.print_realtime = false;
  wparams.print_timestamps = false;
  wparams.print_special = false;
  wparams.suppress_blank = true;
  wparams.suppress_nst = true;
  wparams.no_speech_thold = 0.6f;
  wparams.entropy_thold = 2.4f;
  wparams.logprob_thold = -1.0f;
  wparams.max_initial_ts = 1.0f;

  NSString *trimmedLang = [language stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
  std::string langStorage;
  std::string promptStorage;
  if (trimmedLang.length > 0 && ![trimmedLang isEqualToString:@"auto"]) {
    langStorage = trimmedLang.UTF8String;
    wparams.language = langStorage.c_str();
    if (!isKotoba) {
      if ([trimmedLang isEqualToString:@"ja"]) {
        promptStorage = "こんにちは。アニメの自然な日本語の会話です。句読点を付けて正確に書き起こします。";
        wparams.initial_prompt = promptStorage.c_str();
      } else if ([trimmedLang isEqualToString:@"zh"]) {
        promptStorage = "以下是简体中文的日常对话，请使用简体中文并加上标点。";
        wparams.initial_prompt = promptStorage.c_str();
      }
    }
  } else {
    wparams.language = "auto";
  }

  NSMutableArray<OrvexAISubtitleSegment *> *rawSegments = [NSMutableArray array];
  BOOL detectedLangAssigned = NO;
  const size_t chunkCount = chunks.size();

  for (size_t cIdx = 0; cIdx < chunkCount; cIdx++) {
    if (isCancelled && isCancelled()) {
      if (error) *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSUserCancelledError userInfo:@{NSLocalizedDescriptionKey: @"已取消生成"}];
      return nil;
    }

    const OrvexSpeechChunk &chunk = chunks[cIdx];
    int nSamples = (int)(chunk.endSample - chunk.startSample);
    if (nSamples <= 0) continue;

    std::vector<float> chunkPCM;
    ExtractMono16kFloatSlice(wav, chunk.startSample, (size_t)nSamples, chunkPCM);
    if ((int)chunkPCM.size() != nSamples) continue;

    OrvexWhisperRunState runState{isCancelled, progress, cIdx, chunkCount};
    wparams.progress_callback = OrvexWhisperProgressCallback;
    wparams.progress_callback_user_data = &runState;
    wparams.encoder_begin_callback = OrvexWhisperEncoderBeginCallback;
    wparams.encoder_begin_callback_user_data = &runState;
    wparams.abort_callback = OrvexWhisperAbortCallback;
    wparams.abort_callback_user_data = &runState;

    int rc = whisper_full(ctx, wparams, chunkPCM.data(), nSamples);
    if (isCancelled && isCancelled()) {
      if (error) *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSUserCancelledError userInfo:@{NSLocalizedDescriptionKey: @"已取消生成"}];
      return nil;
    }
    if (rc != 0) {
      if (error) *error = OrvexWhisperError(12, [NSString stringWithFormat:@"Whisper 识别失败 (code %d)", rc]);
      return nil;
    }

    if (detectedLanguage && !detectedLangAssigned) {
      int langId = whisper_full_lang_id(ctx);
      const char *langStr = langId >= 0 ? whisper_lang_str(langId) : nullptr;
      if (langStr) {
        *detectedLanguage = [NSString stringWithUTF8String:langStr];
        detectedLangAssigned = YES;
      }
    }

    int64_t chunkDurationMs = (int64_t)llround((double)nSamples / 16.0);
    int64_t chunkEndMs = chunk.startMs + chunkDurationMs;
    const int nSegments = whisper_full_n_segments(ctx);
    for (int i = 0; i < nSegments; i++) {
      const char *text = whisper_full_get_segment_text(ctx, i);
      if (!text) continue;
      int64_t rawT0 = whisper_full_get_segment_t0(ctx, i) * 10;
      int64_t rawT1 = whisper_full_get_segment_t1(ctx, i) * 10;
      int64_t t0 = chunk.startMs + std::max<int64_t>(0, rawT0);
      int64_t t1 = chunk.startMs + std::max<int64_t>(0, rawT1);
      t1 = std::min<int64_t>(t1, chunkEndMs + 200);
      if (t1 < t0 + 200) {
        t1 = std::min<int64_t>(chunkEndMs + 200, t0 + 400);
      }
      NSString *str = [NSString stringWithUTF8String:text];
      if (!str.length) continue;
      OrvexAISubtitleSegment *seg = [[OrvexAISubtitleSegment alloc] initWithStartMs:(NSInteger)t0
                                                                              endMs:(NSInteger)t1
                                                                               text:str];
      [rawSegments addObject:seg];
    }
  }

  if (progress) progress(1.0);
  NSArray<OrvexAISubtitleSegment *> *deduped = [OrvexAISubtitleFormatting deduplicateHallucinatedSegments:rawSegments];
  NSArray<OrvexAISubtitleSegment *> *merged = [OrvexAISubtitleFormatting mergeFragmentedSegments:deduped];
  return [OrvexAISubtitleFormatting sanitizeSegmentTimestamps:merged];
}

@end
