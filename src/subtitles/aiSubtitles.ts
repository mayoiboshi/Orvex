import {NativeEventEmitter, NativeModules} from 'react-native';

export type AISubtitleOutputMode = 'bilingual' | 'chinese' | 'original';
export type AISubtitleSourceLanguage = 'auto' | 'ja' | 'en' | 'zh';
export type AISubtitleMirrorSource = 'hf-mirror' | 'huggingface';
export type AIModelDownloadStatus = 'notDownloaded' | 'downloading' | 'downloaded';

export type AIModelDescriptor = {
  id: string;
  title: string;
  detail: string;
  fileName: string;
  repoPath: string;
  approxSizeBytes: number;
};

export type AIModelRuntimeState = {
  id: string;
  title: string;
  detail: string;
  fileName: string;
  approxSizeBytes: number;
  downloadedBytes: number;
  status: AIModelDownloadStatus;
  progress: number;
  error: string;
  selected: boolean;
};

export type AISubtitleJobState = {
  isGenerating: boolean;
  activeJobId: string;
  stage: 'idle' | 'preparing' | 'extracting' | 'transcribing' | 'translating' | 'saving' | string;
  progress: number;
  statusMessage: string;
  lastError: string;
};

export type AISubtitleRuntimeState = {
  selectedModelId: string;
  selectedModelTitle: string;
  selectedTranslationModelId: string;
  selectedTranslationModelTitle: string;
  outputMode: AISubtitleOutputMode;
  sourceLanguage: AISubtitleSourceLanguage;
  mirrorSource: AISubtitleMirrorSource;
  vadDownloaded: boolean;
  totalDownloadedBytes: number;
  cachedSubtitleCount: number;
  cachedSubtitleBytes: number;
  models: AIModelRuntimeState[];
  translationModels: AIModelRuntimeState[];
  job: AISubtitleJobState;
};

export type AISubtitleSegmentInput = {
  startMs: number;
  endMs: number;
  text: string;
  translatedText?: string;
};

export const AI_MODEL_CATALOG: AIModelDescriptor[] = [
  {
    id: 'small-q5_1',
    title: '轻量多语（推荐）',
    detail: '约 190 MB · 日/英/中均衡 · 速度快',
    fileName: 'ggml-small-q5_1.bin',
    repoPath: 'ggerganov/whisper.cpp/resolve/main/ggml-small-q5_1.bin',
    approxSizeBytes: 190_000_000,
  },
  {
    id: 'kotoba-v2-q5_0',
    title: '日语番剧专精',
    detail: '日漫强烈推荐 · 约 538 MB · Kotoba v2 · 日语准确率大幅提升',
    fileName: 'ggml-kotoba-whisper-v2.0-q5_0.bin',
    repoPath: 'kotoba-tech/kotoba-whisper-v2.0-ggml/resolve/main/ggml-kotoba-whisper-v2.0-q5_0.bin',
    approxSizeBytes: 538_000_000,
  },
  {
    id: 'large-v3-turbo-q5_0',
    title: '高精度多语',
    detail: '约 574 MB · Turbo · 多语种最高精度',
    fileName: 'ggml-large-v3-turbo-q5_0.bin',
    repoPath: 'ggerganov/whisper.cpp/resolve/main/ggml-large-v3-turbo-q5_0.bin',
    approxSizeBytes: 574_000_000,
  },
];

export const AI_TRANSLATION_MODEL_CATALOG: AIModelDescriptor[] = [
  {
    id: 'hy-mt-1.8b-q4',
    title: '混元翻译 1.8B（推荐）',
    detail: '约 1.13 GB · 腾讯 HY-MT 1.5 · 上下文离线翻译',
    fileName: 'HY-MT1.5-1.8B-Q4_K_M.gguf',
    repoPath: 'tencent/HY-MT1.5-1.8B-GGUF/resolve/main/HY-MT1.5-1.8B-Q4_K_M.gguf',
    approxSizeBytes: 1_133_080_512,
  },
  {
    id: 'qwen2.5-3b-q4',
    title: '通义千问 3B（高流畅）',
    detail: '约 2.10 GB · Qwen2.5 3B · 动漫口语更自然',
    fileName: 'qwen2.5-3b-instruct-q4_k_m.gguf',
    repoPath: 'Qwen/Qwen2.5-3B-Instruct-GGUF/resolve/main/qwen2.5-3b-instruct-q4_k_m.gguf',
    approxSizeBytes: 2_104_932_768,
  },
  {
    id: 'apple-system',
    title: 'Apple 系统离线翻译',
    detail: '0 MB · 极速轻量 · 无上下文',
    fileName: '',
    repoPath: '',
    approxSizeBytes: 0,
  },
];

export const AI_OUTPUT_MODE_LABELS: Record<AISubtitleOutputMode, string> = {
  bilingual: '双语对照',
  chinese: '仅简体中文',
  original: '仅原文',
};

export const AI_SOURCE_LANGUAGE_LABELS: Record<AISubtitleSourceLanguage, string> = {
  auto: '自动检测',
  ja: '日语',
  en: '英语',
  zh: '中文',
};

export const AI_MIRROR_SOURCE_LABELS: Record<AISubtitleMirrorSource, string> = {
  'hf-mirror': 'hf-mirror.com（镜像）',
  huggingface: 'huggingface.co（官方）',
};

export function modelDownloadURL(repoPath: string, mirrorSource: AISubtitleMirrorSource): string {
  const base = mirrorSource === 'huggingface' ? 'https://huggingface.co' : 'https://hf-mirror.com';
  return `${base}/${repoPath.replace(/^\/+/, '')}`;
}

export function formatStorageBytes(bytes: number): string {
  if (!Number.isFinite(bytes) || bytes <= 0) return '0 MB';
  const mb = bytes / (1000 * 1000);
  if (mb >= 1000) return `${(mb / 1000).toFixed(2)} GB`;
  if (mb >= 10) return `${Math.round(mb)} MB`;
  return `${mb.toFixed(1)} MB`;
}

function isPunctuationOrMusicOnly(text: string): boolean {
  const stripped = text.replace(/[\s\p{P}\p{S}♪♫★☆・ー…—~～]+/gu, '');
  return stripped.length === 0;
}

export function deduplicateAISubtitleSegments(segments: AISubtitleSegmentInput[]): AISubtitleSegmentInput[] {
  const cleaned: AISubtitleSegmentInput[] = [];
  for (const seg of segments) {
    const text = seg.text.trim();
    if (!text || isPunctuationOrMusicOnly(text)) continue;
    const startMs = Math.max(0, Math.round(seg.startMs));
    const endMs = Math.max(startMs + 200, Math.round(seg.endMs));
    const translated = seg.translatedText?.trim();
    cleaned.push({
      startMs,
      endMs,
      text,
      ...(translated ? {translatedText: translated} : {}),
    });
  }

  const result: AISubtitleSegmentInput[] = [];
  let i = 0;
  while (i < cleaned.length) {
    const anchor = cleaned[i];
    const norm = anchor.text.toLowerCase();
    let j = i + 1;
    while (j < cleaned.length && cleaned[j].text.toLowerCase() === norm) {
      j += 1;
    }
    if (j - i >= 3) {
      result.push(anchor);
    } else {
      for (let k = i; k < j; k += 1) {
        result.push(cleaned[k]);
      }
    }
    i = j;
  }
  return result;
}

export function mergeFragmentedAISubtitleSegments(segments: AISubtitleSegmentInput[]): AISubtitleSegmentInput[] {
  const merged: AISubtitleSegmentInput[] = [];
  for (const seg of segments) {
    const trimmed = seg.text.trim();
    if (!trimmed) continue;
    const prev = merged[merged.length - 1];
    if (prev) {
      const gapMs = seg.startMs - prev.endMs;
      const combinedDurationMs = seg.endMs - prev.startMs;
      const combinedLength = prev.text.length + trimmed.length;
      const endsWithTerminal = /[。！？.!?…]$/.test(prev.text);
      if (gapMs <= 350 && !endsWithTerminal && combinedDurationMs <= 6000 && combinedLength <= 44) {
        const lastChar = prev.text.charCodeAt(prev.text.length - 1);
        const firstChar = trimmed.charCodeAt(0);
        const needsSpace = lastChar < 128 && firstChar < 128 && !/\s/.test(prev.text[prev.text.length - 1]) && !/\s/.test(trimmed[0]);
        prev.text = `${prev.text}${needsSpace ? ' ' : ''}${trimmed}`;
        prev.endMs = Math.max(prev.endMs, seg.endMs);
        continue;
      }
    }
    const trans = seg.translatedText?.trim();
    merged.push({
      startMs: seg.startMs,
      endMs: seg.endMs,
      text: trimmed,
      ...(trans ? {translatedText: trans} : {}),
    });
  }
  return merged;
}

export function formatSRTTime(ms: number): string {
  const clamped = Math.max(0, Math.round(ms));
  const hours = Math.floor(clamped / 3600000);
  const minutes = Math.floor((clamped % 3600000) / 60000);
  const seconds = Math.floor((clamped % 60000) / 1000);
  const millis = clamped % 1000;
  return `${String(hours).padStart(2, '0')}:${String(minutes).padStart(2, '0')}:${String(seconds).padStart(2, '0')},${String(millis).padStart(3, '0')}`;
}

export function formatAISubtitleSRT(
  segments: AISubtitleSegmentInput[],
  outputMode: AISubtitleOutputMode,
): string {
  const lines: string[] = [];
  let index = 1;
  for (const seg of segments) {
    const orig = seg.text.trim();
    const trans = seg.translatedText?.trim() ?? '';
    if (!orig && !trans) continue;
    let body = orig;
    if (outputMode === 'chinese') {
      body = trans || orig;
    } else if (outputMode === 'bilingual') {
      body = trans && trans !== orig ? `${trans}\n${orig}` : orig;
    }
    const startMs = Math.max(0, Math.round(seg.startMs));
    const endMs = Math.max(startMs + 200, Math.round(seg.endMs));
    lines.push(`${index}\n${formatSRTTime(startMs)} --> ${formatSRTTime(endMs)}\n${body}\n`);
    index += 1;
  }
  return lines.join('\n');
}

export function defaultAISubtitleRuntimeState(): AISubtitleRuntimeState {
  return {
    selectedModelId: 'small-q5_1',
    selectedModelTitle: '轻量多语（推荐）',
    selectedTranslationModelId: 'hy-mt-1.8b-q4',
    selectedTranslationModelTitle: '混元翻译 1.8B（推荐）',
    outputMode: 'bilingual',
    sourceLanguage: 'auto',
    mirrorSource: 'hf-mirror',
    vadDownloaded: false,
    totalDownloadedBytes: 0,
    cachedSubtitleCount: 0,
    cachedSubtitleBytes: 0,
    models: AI_MODEL_CATALOG.map((item, idx) => ({
      id: item.id,
      title: item.title,
      detail: item.detail,
      fileName: item.fileName,
      approxSizeBytes: item.approxSizeBytes,
      downloadedBytes: 0,
      status: 'notDownloaded',
      progress: 0,
      error: '',
      selected: idx === 0,
    })),
    translationModels: AI_TRANSLATION_MODEL_CATALOG.map((item, idx) => ({
      id: item.id,
      title: item.title,
      detail: item.detail,
      fileName: item.fileName,
      approxSizeBytes: item.approxSizeBytes,
      downloadedBytes: 0,
      status: item.id === 'apple-system' ? 'downloaded' : 'notDownloaded',
      progress: item.id === 'apple-system' ? 1 : 0,
      error: '',
      selected: idx === 0,
    })),
    job: {
      isGenerating: false,
      activeJobId: '',
      stage: 'idle',
      progress: 0,
      statusMessage: '',
      lastError: '',
    },
  };
}

type NativeAISubtitlesSpec = {
  getState: () => Promise<AISubtitleRuntimeState>;
  setPreferences: (prefs: {
    modelId?: string;
    translationModelId?: string;
    outputMode?: string;
    sourceLanguage?: string;
    mirrorSource?: string;
  }) => Promise<AISubtitleRuntimeState>;
  downloadModel: (modelId: string) => Promise<AISubtitleRuntimeState>;
  cancelDownload: (modelId: string) => Promise<AISubtitleRuntimeState>;
  deleteModel: (modelId: string) => Promise<AISubtitleRuntimeState>;
  clearAllModels: () => Promise<AISubtitleRuntimeState>;
  clearCachedSubtitles?: () => Promise<AISubtitleRuntimeState>;
  cancelGeneration: () => Promise<AISubtitleRuntimeState>;
};

export function normalizeAISubtitleState(
  raw: Partial<AISubtitleRuntimeState> | null | undefined,
): AISubtitleRuntimeState {
  const fallback = defaultAISubtitleRuntimeState();
  if (!raw || typeof raw !== 'object') return fallback;
  return {
    ...fallback,
    ...raw,
    cachedSubtitleCount:
      typeof raw.cachedSubtitleCount === 'number' && Number.isFinite(raw.cachedSubtitleCount)
        ? raw.cachedSubtitleCount
        : 0,
    cachedSubtitleBytes:
      typeof raw.cachedSubtitleBytes === 'number' && Number.isFinite(raw.cachedSubtitleBytes)
        ? raw.cachedSubtitleBytes
        : 0,
    models: Array.isArray(raw.models) ? raw.models : fallback.models,
    translationModels: Array.isArray(raw.translationModels)
      ? raw.translationModels
      : fallback.translationModels,
    job: raw.job && typeof raw.job === 'object' ? {...fallback.job, ...raw.job} : fallback.job,
  };
}

function getNativeModule(): NativeAISubtitlesSpec | undefined {
  return NativeModules.OrvexAISubtitles as NativeAISubtitlesSpec | undefined;
}

export function hasNativeAISubtitlesModule(): boolean {
  return typeof getNativeModule()?.getState === 'function';
}

export async function getAISubtitleState(): Promise<AISubtitleRuntimeState> {
  const mod = getNativeModule();
  if (!mod?.getState) return defaultAISubtitleRuntimeState();
  return normalizeAISubtitleState(await mod.getState());
}

export async function setAISubtitlePreferences(prefs: {
  modelId?: string;
  translationModelId?: string;
  outputMode?: AISubtitleOutputMode;
  sourceLanguage?: AISubtitleSourceLanguage;
  mirrorSource?: AISubtitleMirrorSource;
}): Promise<AISubtitleRuntimeState> {
  const mod = getNativeModule();
  if (!mod?.setPreferences) return defaultAISubtitleRuntimeState();
  return normalizeAISubtitleState(await mod.setPreferences(prefs));
}

export async function downloadAISubtitleModel(modelId: string): Promise<AISubtitleRuntimeState> {
  const mod = getNativeModule();
  if (!mod?.downloadModel) {
    throw new Error('当前运行环境不支持离线 AI 模型下载');
  }
  return normalizeAISubtitleState(await mod.downloadModel(modelId));
}

export async function cancelAISubtitleModelDownload(modelId: string): Promise<AISubtitleRuntimeState> {
  const mod = getNativeModule();
  if (!mod?.cancelDownload) return defaultAISubtitleRuntimeState();
  return normalizeAISubtitleState(await mod.cancelDownload(modelId));
}

export async function deleteAISubtitleModel(modelId: string): Promise<AISubtitleRuntimeState> {
  const mod = getNativeModule();
  if (!mod?.deleteModel) return defaultAISubtitleRuntimeState();
  return normalizeAISubtitleState(await mod.deleteModel(modelId));
}

export async function clearAllAISubtitleModels(): Promise<AISubtitleRuntimeState> {
  const mod = getNativeModule();
  if (!mod?.clearAllModels) return defaultAISubtitleRuntimeState();
  return normalizeAISubtitleState(await mod.clearAllModels());
}

export async function clearCachedAISubtitles(): Promise<AISubtitleRuntimeState> {
  const mod = getNativeModule();
  if (!mod?.clearCachedSubtitles) return getAISubtitleState();
  return normalizeAISubtitleState(await mod.clearCachedSubtitles());
}

export async function cancelAISubtitleGeneration(): Promise<AISubtitleRuntimeState> {
  const mod = getNativeModule();
  if (!mod?.cancelGeneration) return defaultAISubtitleRuntimeState();
  return normalizeAISubtitleState(await mod.cancelGeneration());
}

export function subscribeAISubtitleState(listener: (state: AISubtitleRuntimeState) => void): () => void {
  const mod = getNativeModule();
  if (!mod) return () => {};
  const emitter = new NativeEventEmitter(NativeModules.OrvexAISubtitles);
  const sub = emitter.addListener('OrvexAISubtitlesStateChanged', state => {
    listener(normalizeAISubtitleState(state as Partial<AISubtitleRuntimeState>));
  });
  return () => sub.remove();
}
