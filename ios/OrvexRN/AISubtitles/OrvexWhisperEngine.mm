#import "OrvexWhisperEngine.h"
#import <whisper/whisper.h>
#include <algorithm>
#include <cstdint>
#include <cstring>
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

static bool LoadMono16kFloatPCM(NSURL *wavURL, std::vector<float> &outPCM, NSError **error)
{
  NSData *data = [NSData dataWithContentsOfURL:wavURL options:NSDataReadingMappedIfSafe error:error];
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
  outPCM.resize(totalFrames);
  const int16_t *samples = (const int16_t *)pcmPtr;
  if (channels == 1) {
    for (size_t i = 0; i < totalFrames; i++) {
      outPCM[i] = (float)samples[i] / 32768.0f;
    }
  } else {
    for (size_t i = 0; i < totalFrames; i++) {
      float acc = 0.0f;
      for (uint16_t c = 0; c < channels; c++) {
        acc += (float)samples[i * channels + c] / 32768.0f;
      }
      outPCM[i] = acc / (float)channels;
    }
  }
  return !outPCM.empty();
}

struct OrvexWhisperRunState {
  BOOL (^isCancelled)(void);
  void (^progress)(double);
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
    double clamped = std::clamp((double)progress / 100.0, 0.0, 1.0);
    runState->progress(clamped);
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

  std::vector<float> pcmf32;
  if (!LoadMono16kFloatPCM(wavURL, pcmf32, error)) {
    return nil;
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

  struct whisper_full_params wparams = whisper_full_default_params(WHISPER_SAMPLING_BEAM_SEARCH);
  wparams.beam_search.beam_size = 5;
  int cpuCount = (int)NSProcessInfo.processInfo.activeProcessorCount;
  wparams.n_threads = std::max(2, std::min(4, cpuCount));
  wparams.translate = false;
  wparams.temperature = 0.0f;
  wparams.temperature_inc = 0.2f;
  wparams.no_context = false;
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
    if ([trimmedLang isEqualToString:@"ja"]) {
      promptStorage = "こんにちは。アニメの自然な日本語の会話です。句読点を付けて正確に書き起こします。";
      wparams.initial_prompt = promptStorage.c_str();
    } else if ([trimmedLang isEqualToString:@"zh"]) {
      promptStorage = "以下是简体中文的日常对话，请使用简体中文并加上标点。";
      wparams.initial_prompt = promptStorage.c_str();
    }
  } else {
    wparams.language = "auto";
  }

  std::string vadStorage;
  if (vadModelPath.length > 0 && [NSFileManager.defaultManager isReadableFileAtPath:vadModelPath]) {
    vadStorage = vadModelPath.fileSystemRepresentation;
    wparams.vad = true;
    wparams.vad_model_path = vadStorage.c_str();
    wparams.vad_params = whisper_vad_default_params();
    wparams.vad_params.threshold = 0.45f;
    wparams.vad_params.min_silence_duration_ms = 250;
    wparams.vad_params.speech_pad_ms = 120;
  }

  OrvexWhisperRunState runState{isCancelled, progress};
  wparams.progress_callback = OrvexWhisperProgressCallback;
  wparams.progress_callback_user_data = &runState;
  wparams.encoder_begin_callback = OrvexWhisperEncoderBeginCallback;
  wparams.encoder_begin_callback_user_data = &runState;
  wparams.abort_callback = OrvexWhisperAbortCallback;
  wparams.abort_callback_user_data = &runState;

  int rc = whisper_full(ctx, wparams, pcmf32.data(), (int)pcmf32.size());
  if (isCancelled && isCancelled()) {
    if (error) *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSUserCancelledError userInfo:@{NSLocalizedDescriptionKey: @"已取消生成"}];
    return nil;
  }
  if (rc != 0) {
    if (error) *error = OrvexWhisperError(12, [NSString stringWithFormat:@"Whisper 识别失败 (code %d)", rc]);
    return nil;
  }

  if (detectedLanguage) {
    int langId = whisper_full_lang_id(ctx);
    const char *langStr = langId >= 0 ? whisper_lang_str(langId) : nullptr;
    *detectedLanguage = langStr ? [NSString stringWithUTF8String:langStr] : nil;
  }

  const int nSegments = whisper_full_n_segments(ctx);
  NSMutableArray<OrvexAISubtitleSegment *> *rawSegments = [NSMutableArray arrayWithCapacity:(NSUInteger)std::max(0, nSegments)];
  for (int i = 0; i < nSegments; i++) {
    const char *text = whisper_full_get_segment_text(ctx, i);
    if (!text) continue;
    int64_t t0 = whisper_full_get_segment_t0(ctx, i) * 10;
    int64_t t1 = whisper_full_get_segment_t1(ctx, i) * 10;
    NSString *str = [NSString stringWithUTF8String:text];
    if (!str.length) continue;
    OrvexAISubtitleSegment *seg = [[OrvexAISubtitleSegment alloc] initWithStartMs:(NSInteger)t0
                                                                            endMs:(NSInteger)t1
                                                                             text:str];
    [rawSegments addObject:seg];
  }

  if (progress) progress(1.0);
  NSArray<OrvexAISubtitleSegment *> *deduped = [OrvexAISubtitleFormatting deduplicateHallucinatedSegments:rawSegments];
  return [OrvexAISubtitleFormatting mergeFragmentedSegments:deduped];
}

@end
