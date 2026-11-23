#import "OrvexLocalLLMTranslator.h"
#import <llama/llama.h>
#include <algorithm>
#include <cstring>
#include <string>
#include <vector>

static NSError *OrvexLocalLLMError(NSInteger code, NSString *message)
{
  return [NSError errorWithDomain:@"OrvexLocalLLMTranslator"
                             code:code
                         userInfo:@{NSLocalizedDescriptionKey: message ?: @"本地 AI 翻译失败"}];
}

struct OrvexLlamaModelGuard {
  llama_model *model = nullptr;
  ~OrvexLlamaModelGuard()
  {
    if (model) {
      llama_model_free(model);
      model = nullptr;
    }
  }
};

struct OrvexLlamaContextGuard {
  llama_context *ctx = nullptr;
  ~OrvexLlamaContextGuard()
  {
    if (ctx) {
      llama_free(ctx);
      ctx = nullptr;
    }
  }
};

struct OrvexLlamaSamplerGuard {
  llama_sampler *smpl = nullptr;
  ~OrvexLlamaSamplerGuard()
  {
    if (smpl) {
      llama_sampler_free(smpl);
      smpl = nullptr;
    }
  }
};

struct OrvexLlamaBatchGuard {
  llama_batch_ext *batch = nullptr;
  ~OrvexLlamaBatchGuard()
  {
    if (batch) {
      llama_batch_ext_free(batch);
      batch = nullptr;
    }
  }
};

static bool OrvexLlamaAbortCallback(void *userData)
{
  BOOL (^isCancelled)(void) = (__bridge BOOL (^)(void))userData;
  return isCancelled && isCancelled();
}

static NSString *OrvexLanguageDisplayName(NSString *sourceLanguage)
{
  NSString *lower = [sourceLanguage.lowercaseString stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
  if ([lower hasPrefix:@"ja"]) return @"日语";
  if ([lower hasPrefix:@"en"]) return @"英语";
  if ([lower hasPrefix:@"ko"]) return @"韩语";
  return @"外语";
}

static std::string OrvexFormatPrompt(const llama_model *model,
                                     NSString *modelId,
                                     NSString *sourceLanguage,
                                     const std::vector<std::string> &contextLines,
                                     const std::string &currentLine)
{
  bool isHunyuan = [modelId.lowercaseString containsString:@"hy-mt"];
  std::string ctxBlock;
  for (size_t i = 0; i < contextLines.size(); i++) {
    if (!ctxBlock.empty()) ctxBlock += "\n";
    ctxBlock += contextLines[i];
  }

  std::string userText;
  std::string systemText;

  if (isHunyuan) {
    userText = "将以下文本翻译为中文，注意只需要输出翻译后的结果，不要额外解释：\n\n" +
        currentLine;
  } else {
    NSString *langName = OrvexLanguageDisplayName(sourceLanguage);
    systemText = [NSString stringWithFormat:
        @"你是专业的影视动漫中文字幕翻译。请根据上文语境，将【待翻译】的%@台词自然、准确、口语化地翻译成简体中文。人名与专有名词保持前后一致，只输出最终中文译文，不要解释，不要加引号或序号。",
        langName].UTF8String;
    if (!ctxBlock.empty()) {
      userText = "【上文】\n" + ctxBlock + "\n\n【待翻译】\n" + currentLine;
    } else {
      userText = "【待翻译】\n" + currentLine;
    }
  }

  std::vector<llama_chat_message> msgs;
  if (!systemText.empty()) {
    msgs.push_back({"system", systemText.c_str()});
  }
  msgs.push_back({"user", userText.c_str()});

  const char *tmpl = llama_model_chat_template(model, nullptr);
  if (tmpl != nullptr) {
    size_t estSize = std::max<size_t>(512, (systemText.size() + userText.size()) * 2 + 256);
    std::vector<char> buf(estSize);
    int32_t res = llama_chat_apply_template(tmpl, msgs.data(), msgs.size(), true, buf.data(), (int32_t)buf.size());
    if (res > (int32_t)buf.size()) {
      buf.resize((size_t)res + 1);
      res = llama_chat_apply_template(tmpl, msgs.data(), msgs.size(), true, buf.data(), (int32_t)buf.size());
    }
    if (res > 0) {
      return std::string(buf.data(), (size_t)res);
    }
  }

  if (isHunyuan) {
    return "<｜hy_User｜>" + userText + "<｜hy_Assistant｜>";
  }
  std::string fallback;
  if (!systemText.empty()) {
    fallback += "<|im_start|>system\n" + systemText + "<|im_end|>\n";
  }
  fallback += "<|im_start|>user\n" + userText + "<|im_end|>\n<|im_start|>assistant\n";
  return fallback;
}

static NSString *OrvexCleanTranslatedText(const std::string &rawOutput)
{
  NSString *str = [NSString stringWithUTF8String:rawOutput.c_str()];
  if (str.length == 0) return @"";

  // Remove any leftover special markers if emitted cleanly in text.
  for (NSString *marker in @[@"<|im_end|>", @"<|endoftext|>", @"<｜hy_place▁holder▁no▁2｜>"]) {
    str = [str stringByReplacingOccurrencesOfString:marker withString:@""];
  }

  NSArray<NSString *> *lines = [str componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet];
  NSString *picked = @"";
  for (NSString *line in lines) {
    NSString *trimmed = [line stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (trimmed.length > 0) {
      picked = trimmed;
      break;
    }
  }
  if (picked.length == 0) return @"";

  for (NSString *prefix in @[@"译文：", @"译文:", @"翻译：", @"翻译:", @"中文：", @"中文:"]) {
    if ([picked hasPrefix:prefix]) {
      picked = [[picked substringFromIndex:prefix.length] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
      break;
    }
  }

  if (picked.length >= 2) {
    unichar first = [picked characterAtIndex:0];
    unichar last = [picked characterAtIndex:picked.length - 1];
    BOOL matchingASCII = (first == '"' && last == '"') || (first == '\'' && last == '\'');
    BOOL matchingCJK = (first == u'“' && last == u'”');
    if (matchingASCII || matchingCJK) {
      picked = [[picked substringWithRange:NSMakeRange(1, picked.length - 2)]
          stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    }
  }
  return picked;
}

static bool OrvexProcessTokenSlice(llama_context *ctx,
                                   llama_batch_ext *batch,
                                   const llama_token *tokens,
                                   int32_t n_tokens,
                                   llama_pos pos0,
                                   bool outputLastLogit)
{
  llama_batch_ext_clear(batch);
  for (int32_t i = 0; i < n_tokens; i++) {
    int32_t idx = llama_batch_ext_add_token(batch, 0, tokens[i]);
    if (idx < 0) return false;
    llama_pos pos = pos0 + i;
    if (!llama_batch_ext_set_pos(batch, idx, &pos)) return false;
  }
  if (outputLastLogit && n_tokens > 0) {
    llama_batch_ext_set_output_logits(batch, n_tokens - 1, true);
  }
  return llama_process(ctx, LLAMA_PROCESS_TYPE_DECODE, batch) == 0;
}

@implementation OrvexLocalLLMTranslator

+ (void)ensureBackendInitialized
{
  static dispatch_once_t onceToken;
  dispatch_once(&onceToken, ^{
    llama_backend_init();
  });
}

+ (BOOL)translateSegments:(NSArray<OrvexAISubtitleSegment *> *)segments
                modelPath:(NSString *)modelPath
                  modelId:(NSString *)modelId
           sourceLanguage:(NSString *)sourceLanguage
              isCancelled:(BOOL (^)(void))isCancelled
                 progress:(void (^ _Nullable)(double progress))progress
                    error:(NSError **)error
{
  if (segments.count == 0) {
    if (progress) progress(1.0);
    return YES;
  }
  if (modelPath.length == 0 || ![NSFileManager.defaultManager isReadableFileAtPath:modelPath]) {
    if (error) *error = OrvexLocalLLMError(1, @"本地翻译模型文件不存在");
    return NO;
  }
  if (isCancelled && isCancelled()) {
    if (error) *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSUserCancelledError userInfo:@{NSLocalizedDescriptionKey: @"已取消生成"}];
    return NO;
  }

  [self ensureBackendInitialized];

  llama_model_params mparams = llama_model_default_params();
  mparams.n_gpu_layers = 99;
  OrvexLlamaModelGuard modelGuard;
  modelGuard.model = llama_model_load_from_file(modelPath.fileSystemRepresentation, mparams);
  if (!modelGuard.model) {
    if (error) *error = OrvexLocalLLMError(2, @"无法加载本地离线翻译模型");
    return NO;
  }

  const llama_vocab *vocab = llama_model_get_vocab(modelGuard.model);
  if (!vocab) {
    if (error) *error = OrvexLocalLLMError(3, @"离线翻译模型词表无效");
    return NO;
  }

  int cpuCount = (int)NSProcessInfo.processInfo.activeProcessorCount;
  llama_context_params cparams = llama_context_default_params();
  cparams.n_ctx = 2048;
  cparams.n_batch = 512;
  cparams.n_threads = std::max(2, std::min(4, cpuCount));
  cparams.n_threads_batch = cparams.n_threads;
  cparams.no_perf = true;
  if (isCancelled) {
    cparams.abort_callback = OrvexLlamaAbortCallback;
    cparams.abort_callback_data = (__bridge void *)isCancelled;
  }

  OrvexLlamaContextGuard ctxGuard;
  ctxGuard.ctx = llama_init_from_model(modelGuard.model, cparams);
  if (!ctxGuard.ctx) {
    if (error) *error = OrvexLocalLLMError(4, @"无法初始化离线翻译推理上下文");
    return NO;
  }

  OrvexLlamaBatchGuard batchGuard;
  batchGuard.batch = llama_batch_ext_init(ctxGuard.ctx);
  if (!batchGuard.batch) {
    if (error) *error = OrvexLocalLLMError(5, @"无法分配离线翻译批处理缓冲");
    return NO;
  }

  llama_sampler_chain_params sparams = llama_sampler_chain_default_params();
  sparams.no_perf = true;
  OrvexLlamaSamplerGuard samplerGuard;
  samplerGuard.smpl = llama_sampler_chain_init(sparams);
  llama_sampler_chain_add(samplerGuard.smpl, llama_sampler_init_top_k(20));
  llama_sampler_chain_add(samplerGuard.smpl, llama_sampler_init_top_p(0.8f, 1));
  llama_sampler_chain_add(samplerGuard.smpl, llama_sampler_init_penalties(llama_vocab_n_tokens(vocab), 64, 1.08f, 0.0f, 0.0f));
  llama_sampler_chain_add(samplerGuard.smpl, llama_sampler_init_temp(0.25f));
  llama_sampler_chain_add(samplerGuard.smpl, llama_sampler_init_dist(42));

  const NSUInteger total = segments.count;
  const int32_t chunkLimit = (int32_t)cparams.n_batch;
  bool isHunyuan = [modelId.lowercaseString containsString:@"hy-mt"];
  NSError *decodeError = nil;

  auto decodePrompt = [&](const std::string &prompt, int32_t maxGenTokens) -> NSString * {
    int32_t needed = -llama_tokenize(vocab, prompt.c_str(), (int32_t)prompt.size(), nullptr, 0, true, true);
    if (needed <= 0) return @"";

    std::vector<llama_token> promptTokens((size_t)needed);
    int32_t tokCount = llama_tokenize(vocab, prompt.c_str(), (int32_t)prompt.size(), promptTokens.data(), needed, true, true);
    if (tokCount <= 0) return @"";
    promptTokens.resize((size_t)tokCount);
    if (tokCount > (int32_t)cparams.n_ctx - maxGenTokens - 8) {
      tokCount = (int32_t)cparams.n_ctx - maxGenTokens - 8;
      promptTokens.resize((size_t)std::max(1, tokCount));
    }

    llama_memory_clear(llama_get_memory(ctxGuard.ctx), true);
    llama_sampler_reset(samplerGuard.smpl);

    int32_t offset = 0;
    while (offset < (int32_t)promptTokens.size()) {
      int32_t sliceLen = std::min(chunkLimit, (int32_t)promptTokens.size() - offset);
      bool isLastSlice = (offset + sliceLen) == (int32_t)promptTokens.size();
      if (!OrvexProcessTokenSlice(ctxGuard.ctx, batchGuard.batch, promptTokens.data() + offset, sliceLen, offset, isLastSlice)) {
        if (isCancelled && isCancelled()) {
          decodeError = [NSError errorWithDomain:NSCocoaErrorDomain code:NSUserCancelledError userInfo:@{NSLocalizedDescriptionKey: @"已取消生成"}];
        } else {
          decodeError = OrvexLocalLLMError(6, @"本地翻译解码失败");
        }
        return nil;
      }
      offset += sliceLen;
    }

    std::string outputUtf8;
    llama_pos nPos = (llama_pos)promptTokens.size();
    for (int32_t step = 0; step < maxGenTokens; step++) {
      if (isCancelled && isCancelled()) {
        decodeError = [NSError errorWithDomain:NSCocoaErrorDomain code:NSUserCancelledError userInfo:@{NSLocalizedDescriptionKey: @"已取消生成"}];
        return nil;
      }
      llama_token nextTok = llama_sampler_sample(samplerGuard.smpl, ctxGuard.ctx, -1);
      if (llama_vocab_is_eog(vocab, nextTok)) {
        break;
      }

      char pieceBuf[256];
      int32_t pieceLen = llama_token_to_piece(vocab, nextTok, pieceBuf, (int32_t)sizeof(pieceBuf), 0, false);
      if (pieceLen < 0) {
        std::vector<char> bigBuf((size_t)(-pieceLen));
        pieceLen = llama_token_to_piece(vocab, nextTok, bigBuf.data(), -pieceLen, 0, false);
        if (pieceLen > 0) outputUtf8.append(bigBuf.data(), (size_t)pieceLen);
      } else if (pieceLen > 0) {
        outputUtf8.append(pieceBuf, (size_t)pieceLen);
      }

      if (!OrvexProcessTokenSlice(ctxGuard.ctx, batchGuard.batch, &nextTok, 1, nPos, true)) {
        if (isCancelled && isCancelled()) {
          decodeError = [NSError errorWithDomain:NSCocoaErrorDomain code:NSUserCancelledError userInfo:@{NSLocalizedDescriptionKey: @"已取消生成"}];
          return nil;
        }
        break;
      }
      nPos += 1;
    }

    return OrvexCleanTranslatedText(outputUtf8);
  };

  for (NSUInteger idx = 0; idx < total; idx++) {
    if (isCancelled && isCancelled()) {
      if (error) *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSUserCancelledError userInfo:@{NSLocalizedDescriptionKey: @"已取消生成"}];
      return NO;
    }

    OrvexAISubtitleSegment *seg = segments[idx];
    NSString *trimmedSrc = [seg.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (trimmedSrc.length == 0) {
      if (progress) progress((double)(idx + 1) / (double)total);
      continue;
    }

    std::vector<std::string> contextLines;
    if (!isHunyuan) {
      NSUInteger ctxStart = idx > 2 ? (idx - 2) : 0;
      for (NSUInteger c = ctxStart; c < idx; c++) {
        NSString *prevTxt = [segments[c].text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (prevTxt.length > 0) {
          contextLines.push_back(prevTxt.UTF8String);
        }
      }
    }

    int32_t maxGenTokens = std::min<int32_t>(128, std::max<int32_t>(32, (int32_t)trimmedSrc.length * 3 + 16));
    std::string prompt = OrvexFormatPrompt(modelGuard.model, modelId, sourceLanguage, contextLines, trimmedSrc.UTF8String);
    NSString *cleaned = decodePrompt(prompt, maxGenTokens);
    if (cleaned == nil) {
      if (error) *error = decodeError ?: OrvexLocalLLMError(6, @"本地翻译解码失败");
      return NO;
    }

    if (!isHunyuan && !contextLines.empty()) {
      NSUInteger lengthCap = MAX((NSUInteger)36, trimmedSrc.length * 3);
      if (cleaned.length > lengthCap) {
        std::string soloPrompt = OrvexFormatPrompt(modelGuard.model, modelId, sourceLanguage, {}, trimmedSrc.UTF8String);
        NSString *retryCleaned = decodePrompt(soloPrompt, maxGenTokens);
        if (retryCleaned == nil) {
          if (error) *error = decodeError ?: OrvexLocalLLMError(6, @"本地翻译解码失败");
          return NO;
        }
        if (retryCleaned.length > 0) {
          cleaned = retryCleaned;
        }
      }
    }

    seg.translatedText = cleaned.length > 0 ? cleaned : trimmedSrc;
    if (progress) progress((double)(idx + 1) / (double)total);
  }

  return YES;
}

@end
