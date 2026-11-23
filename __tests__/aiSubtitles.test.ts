/* eslint-env jest */
import {
  AI_MODEL_CATALOG,
  cancelAISubtitleGeneration,
  cancelAISubtitleModelDownload,
  clearAllAISubtitleModels,
  deduplicateAISubtitleSegments,
  defaultAISubtitleRuntimeState,
  deleteAISubtitleModel,
  downloadAISubtitleModel,
  formatAISubtitleSRT,
  formatSRTTime,
  formatStorageBytes,
  getAISubtitleState,
  hasNativeAISubtitlesModule,
  modelDownloadURL,
  setAISubtitlePreferences,
  subscribeAISubtitleState,
} from '../src/subtitles/aiSubtitles';

describe('aiSubtitles utilities and fallback bridge', () => {
  test('formats SRT timestamps and bilingual/chinese/original outputs cleanly', () => {
    expect(formatSRTTime(0)).toBe('00:00:00,000');
    expect(formatSRTTime(3723045)).toBe('01:02:03,045');

    const segments = [
      {startMs: 500, endMs: 2400, text: 'おはようございます', translatedText: '早上好'},
      {startMs: 3000, endMs: 3100, text: 'Hello'},
    ];

    expect(formatAISubtitleSRT(segments, 'bilingual')).toBe(
      '1\n00:00:00,500 --> 00:00:02,400\n早上好\nおはようございます\n\n2\n00:00:03,000 --> 00:00:03,200\nHello\n',
    );
    expect(formatAISubtitleSRT(segments, 'chinese')).toBe(
      '1\n00:00:00,500 --> 00:00:02,400\n早上好\n\n2\n00:00:03,000 --> 00:00:03,200\nHello\n',
    );
    expect(formatAISubtitleSRT(segments, 'original')).toBe(
      '1\n00:00:00,500 --> 00:00:02,400\nおはようございます\n\n2\n00:00:03,000 --> 00:00:03,200\nHello\n',
    );
  });

  test('deduplicates repeated hallucinations (>= 3) and removes pure punctuation or music symbols', () => {
    const deduped = deduplicateAISubtitleSegments([
      {startMs: 100, endMs: 400, text: '   ♪ ♫ ... ～  '},
      {startMs: 500, endMs: 900, text: 'Thank you for watching.'},
      {startMs: 1000, endMs: 1400, text: 'thank you for watching.'},
      {startMs: 1500, endMs: 1900, text: 'Thank you for watching.'},
      {startMs: 2000, endMs: 2600, text: 'ええ'},
      {startMs: 2700, endMs: 3200, text: 'ええ'},
      {startMs: 3300, endMs: 3600, text: '！？……'},
    ]);

    expect(deduped).toEqual([
      {startMs: 500, endMs: 900, text: 'Thank you for watching.'},
      {startMs: 2000, endMs: 2600, text: 'ええ'},
      {startMs: 2700, endMs: 3200, text: 'ええ'},
    ]);
  });

  test('builds mirror URLs and formats storage sizes accurately', () => {
    const repo = AI_MODEL_CATALOG[0].repoPath;
    expect(modelDownloadURL(repo, 'hf-mirror')).toBe(
      'https://hf-mirror.com/ggerganov/whisper.cpp/resolve/main/ggml-small-q5_1.bin',
    );
    expect(modelDownloadURL(`/${repo}`, 'huggingface')).toBe(
      'https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-small-q5_1.bin',
    );

    expect(formatStorageBytes(0)).toBe('0 MB');
    expect(formatStorageBytes(885_000)).toBe('0.9 MB');
    expect(formatStorageBytes(190_000_000)).toBe('190 MB');
    expect(formatStorageBytes(1_302_000_000)).toBe('1.30 GB');
  });

  test('falls back safely when native OrvexAISubtitles module is unavailable', async () => {
    expect(hasNativeAISubtitlesModule()).toBe(false);
    const defaults = defaultAISubtitleRuntimeState();
    expect(await getAISubtitleState()).toEqual(defaults);
    expect(await setAISubtitlePreferences({outputMode: 'chinese'})).toEqual(defaults);
    expect(await cancelAISubtitleModelDownload('small-q5_1')).toEqual(defaults);
    expect(await deleteAISubtitleModel('small-q5_1')).toEqual(defaults);
    expect(await clearAllAISubtitleModels()).toEqual(defaults);
    expect(await cancelAISubtitleGeneration()).toEqual(defaults);
    await expect(downloadAISubtitleModel('small-q5_1')).rejects.toThrow('当前运行环境不支持离线 AI 模型下载');
    const unsubscribe = subscribeAISubtitleState(() => {});
    expect(() => unsubscribe()).not.toThrow();
  });

  test('dispatches to native OrvexAISubtitles module when registered', async () => {
    const {NativeModules} = require('react-native');
    const customState = {
      ...defaultAISubtitleRuntimeState(),
      selectedModelId: 'kotoba-v2-q5_0',
      selectedModelTitle: '日语番剧专精',
      mirrorSource: 'huggingface',
    };
    const mockBridge = {
      getState: jest.fn().mockResolvedValue(customState),
      setPreferences: jest.fn().mockResolvedValue(customState),
      downloadModel: jest.fn().mockResolvedValue(customState),
      cancelDownload: jest.fn().mockResolvedValue(customState),
      deleteModel: jest.fn().mockResolvedValue(customState),
      clearAllModels: jest.fn().mockResolvedValue(customState),
      cancelGeneration: jest.fn().mockResolvedValue(customState),
      addListener: jest.fn(),
      removeListeners: jest.fn(),
    };
    NativeModules.OrvexAISubtitles = mockBridge;
    try {
      expect(hasNativeAISubtitlesModule()).toBe(true);
      expect(await getAISubtitleState()).toEqual(customState);
      await setAISubtitlePreferences({modelId: 'kotoba-v2-q5_0'});
      expect(mockBridge.setPreferences).toHaveBeenCalledWith({modelId: 'kotoba-v2-q5_0'});
      await downloadAISubtitleModel('kotoba-v2-q5_0');
      expect(mockBridge.downloadModel).toHaveBeenCalledWith('kotoba-v2-q5_0');
      await cancelAISubtitleModelDownload('kotoba-v2-q5_0');
      expect(mockBridge.cancelDownload).toHaveBeenCalledWith('kotoba-v2-q5_0');
      await clearAllAISubtitleModels();
      expect(mockBridge.clearAllModels).toHaveBeenCalledTimes(1);
    } finally {
      delete NativeModules.OrvexAISubtitles;
    }
  });
});
