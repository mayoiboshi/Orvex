import {
  clearDanmakuCache,
  DEFAULT_DANMAKU_API_BASE_URL,
  defaultDanmakuPreferences,
  getDanmakuState,
  normalizeDanmakuState,
  resetMemoryDanmakuFallbackForTests,
  summarizeDanmakuSettings,
  testDanmakuConnection,
  updateDanmakuPreferences,
  validateDanmakuApiBaseUrl,
  validateDanmakuBlockRule,
} from './danmakuBridge';

describe('danmakuBridge', () => {
  beforeEach(() => {
    resetMemoryDanmakuFallbackForTests();
  });

  it('validates HTTPS API URLs and rejects insecure HTTP or credentials', () => {
    expect(validateDanmakuApiBaseUrl('https://danmaku.example.com/proxy/')).toBe(
      'https://danmaku.example.com/proxy',
    );
    expect(validateDanmakuApiBaseUrl('http://api.dandanplay.net')).toBe(
      DEFAULT_DANMAKU_API_BASE_URL,
    );
    expect(validateDanmakuApiBaseUrl('https://user:pass@danmaku.example.com')).toBe(
      DEFAULT_DANMAKU_API_BASE_URL,
    );
  });

  it('validates plain keyword and regex block rules safely', () => {
    expect(validateDanmakuBlockRule('  剧透  ')).toEqual({ok: true, rule: '剧透'});
    expect(validateDanmakuBlockRule('re:^前方高能$')).toEqual({ok: true, rule: 're:^前方高能$'});
    expect(validateDanmakuBlockRule('/abc.*/')).toEqual({ok: true, rule: '/abc.*/'});
    expect(validateDanmakuBlockRule('re:[invalid(')).toEqual({
      ok: false,
      error: '正则表达式语法无效',
    });
    expect(validateDanmakuBlockRule('re:')).toEqual({
      ok: false,
      error: '正则表达式不能为空',
    });
  });

  it('updates fallback preferences, validates official vs proxy test rules, and clears cache', async () => {
    const initial = await getDanmakuState();
    expect(initial.enabled).toBe(true);
    expect(initial.bottomToScroll).toBe(true);
    expect(summarizeDanmakuSettings(defaultDanmakuPreferences())).toBe('已开启 · 本地 XML');

    const failOfficial = await testDanmakuConnection({
      appId: '',
      appSecret: '',
      apiBaseUrl: DEFAULT_DANMAKU_API_BASE_URL,
    });
    expect(failOfficial.ok).toBe(false);

    const okProxy = await testDanmakuConnection({
      appId: '',
      appSecret: '',
      apiBaseUrl: 'https://proxy.example.com',
    });
    expect(okProxy.ok).toBe(true);

    const updated = await updateDanmakuPreferences({
      appId: 'my_app',
      appSecret: 'my_secret',
      blockRules: ['剧透'],
      chConvert: 1,
      bottomToScroll: false,
    });
    expect(updated.bottomToScroll).toBe(false);
    expect(summarizeDanmakuSettings(updated)).toBe('已开启 · 弹弹play · 1 屏蔽词');

    const cleared = await clearDanmakuCache();
    expect(cleared.cachedCount).toBe(0);

    expect(normalizeDanmakuState(null).apiBaseUrl).toBe(DEFAULT_DANMAKU_API_BASE_URL);
    expect(normalizeDanmakuState(null).bottomToScroll).toBe(true);
  });
});
