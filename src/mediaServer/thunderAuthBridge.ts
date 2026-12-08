import {NativeModules, Platform} from 'react-native';

export const DEFAULT_THUNDER_USER_AGENT =
  'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15';

export type ThunderAuthorizedSession = {
  accessToken: string;
  refreshToken?: string;
  tokenType: string;
  captchaToken?: string;
  deviceId?: string;
  clientId?: string;
  userId?: string;
  apiBaseUrl?: string;
  extraHeaders?: Record<string, string>;
  userAgent: string;
  updatedAtMs: number;
};

type NativeThunderAuthSpec = {
  authorize(options: {requireFreshCapture?: boolean}): Promise<string>;
  silentRefresh?(options: Record<string, unknown>): Promise<string>;
  clearSession(): Promise<boolean>;
};

const nativeThunderAuth: NativeThunderAuthSpec | undefined =
  Platform.OS === 'ios' ? NativeModules.OrvexThunderAuth : undefined;

function sanitizeExtraHeaders(raw: unknown): Record<string, string> | undefined {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return undefined;
  const result: Record<string, string> = {};
  for (const [key, val] of Object.entries(raw as Record<string, unknown>)) {
    const cleanKey = key.trim().toLowerCase();
    if (!cleanKey.startsWith('x-') || typeof val !== 'string' || !val.trim()) continue;
    result[cleanKey] = val.trim();
  }
  return Object.keys(result).length > 0 ? result : undefined;
}

function parseThunderAuthPayload(raw: string): ThunderAuthorizedSession {
  let parsed: unknown;
  try {
    parsed = JSON.parse(raw);
  } catch {
    throw new Error('迅雷登录凭据解析失败，请重试');
  }
  if (!parsed || typeof parsed !== 'object') {
    throw new Error('迅雷登录凭据格式无效');
  }
  const obj = parsed as Record<string, unknown>;
  const accessToken = typeof obj.accessToken === 'string' ? obj.accessToken.trim() : '';
  if (!accessToken) {
    throw new Error('未获取到有效的迅雷访问令牌');
  }
  const extraHeaders = sanitizeExtraHeaders(obj.extraHeaders);
  return {
    accessToken,
    ...(typeof obj.refreshToken === 'string' && obj.refreshToken.trim()
      ? {refreshToken: obj.refreshToken.trim()}
      : {}),
    tokenType:
      typeof obj.tokenType === 'string' && obj.tokenType.trim()
        ? obj.tokenType.trim()
        : 'Bearer',
    ...(typeof obj.captchaToken === 'string' && obj.captchaToken.trim()
      ? {captchaToken: obj.captchaToken.trim()}
      : {}),
    ...(typeof obj.deviceId === 'string' && obj.deviceId.trim()
      ? {deviceId: obj.deviceId.trim()}
      : {}),
    ...(typeof obj.clientId === 'string' && obj.clientId.trim()
      ? {clientId: obj.clientId.trim()}
      : {}),
    ...(typeof obj.userId === 'string' && obj.userId.trim()
      ? {userId: obj.userId.trim()}
      : {}),
    ...(typeof obj.apiBaseUrl === 'string' && /^https?:\/\//i.test(obj.apiBaseUrl.trim())
      ? {apiBaseUrl: obj.apiBaseUrl.trim().replace(/\/+$/, '')}
      : {}),
    ...(extraHeaders ? {extraHeaders} : {}),
    userAgent:
      typeof obj.userAgent === 'string' && obj.userAgent.trim()
        ? obj.userAgent.trim()
        : DEFAULT_THUNDER_USER_AGENT,
    updatedAtMs:
      typeof obj.updatedAtMs === 'number' && Number.isFinite(obj.updatedAtMs)
        ? obj.updatedAtMs
        : Date.now(),
  };
}

export function isThunderAuthSupported(): boolean {
  return Boolean(nativeThunderAuth?.authorize);
}

export async function authorizeThunder(
  options: {requireFreshCapture?: boolean} = {},
): Promise<ThunderAuthorizedSession> {
  if (!nativeThunderAuth?.authorize) {
    throw new Error('当前环境不支持原生迅雷网页授权，请在 iOS 真机或模拟器中使用');
  }
  const raw = await nativeThunderAuth.authorize({
    requireFreshCapture: Boolean(options.requireFreshCapture),
  });
  return parseThunderAuthPayload(raw);
}

export async function silentRefreshThunder(): Promise<ThunderAuthorizedSession> {
  if (!nativeThunderAuth?.silentRefresh) {
    throw new Error('当前环境不支持迅雷风控凭证静默刷新');
  }
  const raw = await nativeThunderAuth.silentRefresh({});
  return parseThunderAuthPayload(raw);
}

export async function clearThunderSession(): Promise<boolean> {
  if (!nativeThunderAuth?.clearSession) return false;
  return nativeThunderAuth.clearSession();
}
