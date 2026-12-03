import {NativeModules} from 'react-native';
import {useCallback, useEffect, useState} from 'react';

export const DEFAULT_DANMAKU_API_BASE_URL = 'https://api.dandanplay.net';

export type DanmakuChConvertMode = 0 | 1 | 2;

export type DanmakuPreferences = {
  enabled: boolean;
  autoLoad: boolean;
  areaRatio: number;
  opacity: number;
  fontScale: number;
  speedScale: number;
  maxOnScreen: number;
  allowScroll: boolean;
  allowTop: boolean;
  allowBottom: boolean;
  bottomToScroll: boolean;
  allowColor: boolean;
  chConvert: DanmakuChConvertMode;
  blockRules: string[];
  appId: string;
  appSecret: string;
  apiBaseUrl: string;
};

export type DanmakuState = DanmakuPreferences & {
  cachedCount: number;
  cachedBytes: number;
};

export type DanmakuConnectionResult = {
  ok: boolean;
  message: string;
};

export const defaultDanmakuPreferences = (): DanmakuPreferences => ({
  enabled: true,
  autoLoad: true,
  areaRatio: 0.5,
  opacity: 0.85,
  fontScale: 1.0,
  speedScale: 1.0,
  maxOnScreen: 60,
  allowScroll: true,
  allowTop: true,
  allowBottom: true,
  bottomToScroll: true,
  allowColor: true,
  chConvert: 1,
  blockRules: [],
  appId: '',
  appSecret: '',
  apiBaseUrl: DEFAULT_DANMAKU_API_BASE_URL,
});

const defaultState = (): DanmakuState => ({
  ...defaultDanmakuPreferences(),
  cachedCount: 0,
  cachedBytes: 0,
});

let memoryFallbackState: DanmakuState = defaultState();
const listeners = new Set<(state: DanmakuState) => void>();

function notifyListeners(state: DanmakuState) {
  for (const listener of listeners) {
    listener(state);
  }
}

export function validateDanmakuApiBaseUrl(raw: string): string {
  const trimmed = raw.trim().replace(/\/+$/, '');
  if (!trimmed) return DEFAULT_DANMAKU_API_BASE_URL;
  try {
    const parsed = new URL(trimmed);
    if (parsed.protocol !== 'https:' || !parsed.hostname || parsed.username || parsed.password) {
      return DEFAULT_DANMAKU_API_BASE_URL;
    }
    const cleanPath = parsed.pathname === '/' ? '' : parsed.pathname.replace(/\/+$/, '');
    return `${parsed.origin}${cleanPath}`;
  } catch {
    return DEFAULT_DANMAKU_API_BASE_URL;
  }
}

export function validateDanmakuBlockRule(raw: string): {ok: true; rule: string} | {ok: false; error: string} {
  const trimmed = raw.trim();
  if (!trimmed) {
    return {ok: false, error: '请输入屏蔽词内容'};
  }
  if (trimmed.length > 200) {
    return {ok: false, error: '屏蔽词长度不能超过 200 个字符'};
  }
  let regexBody: string | null = null;
  if (trimmed.startsWith('re:')) {
    regexBody = trimmed.slice(3);
  } else if (trimmed.length >= 3 && trimmed.startsWith('/') && trimmed.endsWith('/')) {
    regexBody = trimmed.slice(1, -1);
  }
  if (regexBody !== null) {
    if (!regexBody) {
      return {ok: false, error: '正则表达式不能为空'};
    }
    if (regexBody.length > 120) {
      return {ok: false, error: '正则表达式长度不能超过 120 个字符'};
    }
    try {
      RegExp(regexBody, 'i');
    } catch {
      return {ok: false, error: '正则表达式语法无效'};
    }
  }
  return {ok: true, rule: trimmed};
}

export function summarizeDanmakuSettings(state: Pick<DanmakuPreferences, 'enabled' | 'appId' | 'apiBaseUrl' | 'blockRules'>): string {
  const status = state.enabled ? '已开启' : '已关闭';
  const hasCustomApi =
    validateDanmakuApiBaseUrl(state.apiBaseUrl).toLowerCase() !== DEFAULT_DANMAKU_API_BASE_URL;
  const source = state.appId.trim() ? '弹弹play' : hasCustomApi ? '自定义源' : '本地 XML';
  if (state.blockRules.length > 0) {
    return `${status} · ${source} · ${state.blockRules.length} 屏蔽词`;
  }
  return `${status} · ${source}`;
}

export function normalizeDanmakuState(value: unknown): DanmakuState {
  const base = defaultState();
  if (typeof value !== 'object' || value === null || Array.isArray(value)) {
    return base;
  }
  const raw = value as Record<string, unknown>;
  const rules = Array.isArray(raw.blockRules)
    ? [
        ...new Set(
          raw.blockRules
            .filter((item): item is string => typeof item === 'string' && item.trim().length > 0)
            .map(item => item.trim().slice(0, 200)),
        ),
      ].slice(0, 200)
    : [];
  const ch = raw.chConvert === 0 || raw.chConvert === 1 || raw.chConvert === 2 ? raw.chConvert : 1;
  return {
    enabled: typeof raw.enabled === 'boolean' ? raw.enabled : base.enabled,
    autoLoad: typeof raw.autoLoad === 'boolean' ? raw.autoLoad : base.autoLoad,
    areaRatio: typeof raw.areaRatio === 'number' && Number.isFinite(raw.areaRatio) ? Math.min(1, Math.max(0.25, raw.areaRatio)) : base.areaRatio,
    opacity: typeof raw.opacity === 'number' && Number.isFinite(raw.opacity) ? Math.min(1, Math.max(0.2, raw.opacity)) : base.opacity,
    fontScale: typeof raw.fontScale === 'number' && Number.isFinite(raw.fontScale) ? Math.min(1.5, Math.max(0.75, raw.fontScale)) : base.fontScale,
    speedScale: typeof raw.speedScale === 'number' && Number.isFinite(raw.speedScale) ? Math.min(1.6, Math.max(0.6, raw.speedScale)) : base.speedScale,
    maxOnScreen: typeof raw.maxOnScreen === 'number' && Number.isSafeInteger(raw.maxOnScreen) ? Math.min(120, Math.max(20, raw.maxOnScreen)) : base.maxOnScreen,
    allowScroll: typeof raw.allowScroll === 'boolean' ? raw.allowScroll : base.allowScroll,
    allowTop: typeof raw.allowTop === 'boolean' ? raw.allowTop : base.allowTop,
    allowBottom: typeof raw.allowBottom === 'boolean' ? raw.allowBottom : base.allowBottom,
    bottomToScroll:
      typeof raw.bottomToScroll === 'boolean' ? raw.bottomToScroll : base.bottomToScroll,
    allowColor: typeof raw.allowColor === 'boolean' ? raw.allowColor : base.allowColor,
    chConvert: ch,
    blockRules: rules,
    appId: typeof raw.appId === 'string' ? raw.appId.replace(/[\r\n]/g, '').trim().slice(0, 256) : '',
    appSecret: typeof raw.appSecret === 'string' ? raw.appSecret.replace(/[\r\n]/g, '').trim().slice(0, 512) : '',
    apiBaseUrl: typeof raw.apiBaseUrl === 'string'
      ? validateDanmakuApiBaseUrl(raw.apiBaseUrl)
      : DEFAULT_DANMAKU_API_BASE_URL,
    cachedCount: typeof raw.cachedCount === 'number' && Number.isFinite(raw.cachedCount) ? Math.max(0, raw.cachedCount) : 0,
    cachedBytes: typeof raw.cachedBytes === 'number' && Number.isFinite(raw.cachedBytes) ? Math.max(0, raw.cachedBytes) : 0,
  };
}

type NativeDanmakuModule = {
  getState?: () => Promise<unknown>;
  updatePreferences?: (patch: Partial<DanmakuPreferences>) => Promise<unknown>;
  testConnection?: (params: {appId: string; appSecret: string; apiBaseUrl: string}) => Promise<unknown>;
  clearCache?: () => Promise<unknown>;
};

function nativeModule(): NativeDanmakuModule | undefined {
  return NativeModules?.OrvexDanmaku as NativeDanmakuModule | undefined;
}

export async function getDanmakuState(): Promise<DanmakuState> {
  const mod = nativeModule();
  if (typeof mod?.getState === 'function') {
    const next = normalizeDanmakuState(await mod.getState());
    memoryFallbackState = next;
    return next;
  }
  return memoryFallbackState;
}

export async function updateDanmakuPreferences(patch: Partial<DanmakuPreferences>): Promise<DanmakuState> {
  const sanitizedPatch: Partial<DanmakuPreferences> = {...patch};
  if (typeof sanitizedPatch.apiBaseUrl === 'string') {
    sanitizedPatch.apiBaseUrl = validateDanmakuApiBaseUrl(sanitizedPatch.apiBaseUrl);
  }
  const mod = nativeModule();
  if (typeof mod?.updatePreferences === 'function') {
    const next = normalizeDanmakuState(await mod.updatePreferences(sanitizedPatch));
    memoryFallbackState = next;
    notifyListeners(next);
    return next;
  }
  const merged = normalizeDanmakuState({...memoryFallbackState, ...sanitizedPatch});
  memoryFallbackState = merged;
  notifyListeners(merged);
  return merged;
}

export async function testDanmakuConnection(params: {
  appId: string;
  appSecret: string;
  apiBaseUrl: string;
}): Promise<DanmakuConnectionResult> {
  const cleanUrl = validateDanmakuApiBaseUrl(params.apiBaseUrl);
  const mod = nativeModule();
  if (typeof mod?.testConnection === 'function') {
    const res = await mod.testConnection({
      appId: params.appId.trim(),
      appSecret: params.appSecret.trim(),
      apiBaseUrl: cleanUrl,
    });
    if (typeof res === 'object' && res !== null) {
      const obj = res as {ok?: unknown; message?: unknown};
      return {
        ok: Boolean(obj.ok),
        message: typeof obj.message === 'string' ? obj.message : '',
      };
    }
  }
  const isOfficial = cleanUrl.toLowerCase() === DEFAULT_DANMAKU_API_BASE_URL;
  if (isOfficial && (!params.appId.trim() || !params.appSecret.trim())) {
    return {
      ok: false,
      message: '官方域名 api.dandanplay.net 需填写 AppId 与 AppSecret；使用自定义免签反代请先修改 API 地址。',
    };
  }
  return {ok: true, message: '参数格式校验通过'};
}

export async function clearDanmakuCache(): Promise<DanmakuState> {
  const mod = nativeModule();
  if (typeof mod?.clearCache === 'function') {
    const next = normalizeDanmakuState(await mod.clearCache());
    memoryFallbackState = next;
    notifyListeners(next);
    return next;
  }
  const next: DanmakuState = {...memoryFallbackState, cachedCount: 0, cachedBytes: 0};
  memoryFallbackState = next;
  notifyListeners(next);
  return next;
}

export function resetMemoryDanmakuFallbackForTests() {
  memoryFallbackState = defaultState();
}

export function subscribeDanmakuState(listener: (state: DanmakuState) => void): () => void {
  listeners.add(listener);
  return () => {
    listeners.delete(listener);
  };
}

export function useDanmakuSettingsSummary() {
  const [state, setState] = useState<DanmakuState>(() => memoryFallbackState);

  const reload = useCallback(() => {
    getDanmakuState()
      .then(loaded => setState(loaded))
      .catch(() => undefined);
  }, []);

  useEffect(() => {
    if (typeof nativeModule()?.getState === 'function') {
      reload();
    }
    return subscribeDanmakuState(next => setState(next));
  }, [reload]);

  return {
    state,
    summary: summarizeDanmakuSettings(state),
    reload,
  };
}
