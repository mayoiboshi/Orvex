import type {DownloadState, DownloadTaskSnapshot} from '../downloads/downloadTypes';
import {setSecret} from '../settings/secureStore';
import {MediaServerApiError, type EmbyJellyfinClientOptions} from './embyJellyfinClient';
import {mediaServerTokenKey} from './mediaServerStore';
import type {MediaServerConfig, RemoteTreeEntry, RemoteTreeSubtitleEntry} from './mediaServerTypes';
import {
  attachMatchedSubtitlesToTreeEntries,
  isRemoteSubtitleFilename,
  isRemoteVideoFilename,
  joinRemoteTreePath,
  normalizeRemoteTreePath,
  parentRemoteTreePath,
  sortTreeEntries,
} from './remoteTreeMediaUtils';
import {
  DEFAULT_THUNDER_USER_AGENT,
  isThunderAuthSupported,
  silentRefreshThunder,
  type ThunderAuthorizedSession,
} from './thunderAuthBridge';

export const THUNDER_API_BASE = 'https://api-pan.xunlei.com';
export const THUNDER_AUTH_TOKEN_URL = 'https://xluser-ssl.xunlei.com/v1/auth/token';

const DEFAULT_TIMEOUT_MS = 12_000;
const MAX_LIST_PAGES = 5;
const TOKEN_EXPIRED_CODES = new Set([10, 16, 4121, 4122]);

export type ThunderSessionCredentials = {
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
  updatedAtMs?: number;
};

export type ThunderClientOptions = EmbyJellyfinClientOptions & {
  onCredentialsUpdated?: (serverId: string, serialized: string) => void;
  persistSecret?: (key: string, value: string) => Promise<void>;
  silentRefresh?: () => Promise<ThunderAuthorizedSession>;
};

export type ThunderTestResult = {
  serverName: string;
  userId?: string;
};

export type ThunderResolvedPlayback = {
  name: string;
  size: number;
  streamUrl: string;
  downloadUrl: string;
  userAgent: string;
  subtitles: Array<{url: string; title: string; isDefault?: boolean}>;
};

type RawThunderFile = {
  id?: string;
  kind?: string;
  name?: string;
  size?: string | number;
  modified_time?: string;
  created_time?: string;
  trashed?: boolean;
  phase?: string;
  web_content_link?: string;
  medias?: Array<{
    is_origin?: boolean;
    media_name?: string;
    link?: {url?: string};
  }>;
};

type RawThunderTask = {
  id?: string;
  name?: string;
  file_name?: string;
  file_size?: string | number;
  progress?: number;
  phase?: string;
  message?: string;
  status?: string;
  created_time?: string;
  updated_time?: string;
  params?: {url?: string; target_file_id?: string};
};

function asRecord(value: unknown): Record<string, unknown> | null {
  return value && typeof value === 'object' && !Array.isArray(value)
    ? (value as Record<string, unknown>)
    : null;
}

export function normalizeThunderDeviceId(raw?: string): string | undefined {
  if (typeof raw !== 'string') return undefined;
  const trimmed = raw.trim();
  if (!trimmed) return undefined;
  const wdiMatch = /^wdi10\.([0-9a-fA-F]{32})/.exec(trimmed);
  if (wdiMatch) return wdiMatch[1];
  return trimmed;
}

function sanitizeExtraHeaders(raw: unknown): Record<string, string> | undefined {
  const obj = asRecord(raw);
  if (!obj) return undefined;
  const out: Record<string, string> = {};
  for (const [k, v] of Object.entries(obj)) {
    const cleanKey = k.trim().toLowerCase();
    if (!cleanKey.startsWith('x-') || typeof v !== 'string' || !v.trim()) continue;
    out[cleanKey] = v.trim();
  }
  return Object.keys(out).length > 0 ? out : undefined;
}

export function parseThunderCredentials(raw?: string): ThunderSessionCredentials | null {
  if (typeof raw !== 'string') return null;
  const trimmed = raw.trim();
  if (!trimmed) return null;
  if (!trimmed.startsWith('{')) {
    return {
      accessToken: trimmed,
      tokenType: 'Bearer',
      userAgent: DEFAULT_THUNDER_USER_AGENT,
    };
  }
  try {
    const parsed = asRecord(JSON.parse(trimmed));
    if (!parsed) return null;
    const accessToken =
      typeof parsed.accessToken === 'string'
        ? parsed.accessToken.trim()
        : typeof parsed.access_token === 'string'
          ? parsed.access_token.trim()
          : '';
    if (!accessToken) return null;
    const rawRefresh =
      typeof parsed.refreshToken === 'string'
        ? parsed.refreshToken.trim()
        : typeof parsed.refresh_token === 'string'
          ? parsed.refresh_token.trim()
          : undefined;
    const rawTokenType =
      typeof parsed.tokenType === 'string'
        ? parsed.tokenType.trim()
        : typeof parsed.token_type === 'string'
          ? parsed.token_type.trim()
          : 'Bearer';
    const rawCaptcha =
      typeof parsed.captchaToken === 'string'
        ? parsed.captchaToken.trim()
        : typeof parsed.captcha_token === 'string'
          ? parsed.captcha_token.trim()
          : undefined;
    const explicitDevice =
      typeof parsed.deviceId === 'string'
        ? parsed.deviceId.trim()
        : typeof parsed.device_id === 'string'
          ? parsed.device_id.trim()
          : '';
    const deviceId =
      explicitDevice ||
      (typeof parsed.rawDeviceId === 'string'
        ? normalizeThunderDeviceId(parsed.rawDeviceId)
        : undefined);
    const rawClient =
      typeof parsed.clientId === 'string'
        ? parsed.clientId.trim()
        : typeof parsed.client_id === 'string'
          ? parsed.client_id.trim()
          : undefined;
    const rawUser =
      typeof parsed.userId === 'string'
        ? parsed.userId.trim()
        : typeof parsed.user_id === 'string'
          ? parsed.user_id.trim()
          : undefined;
    const apiBaseUrl =
      typeof parsed.apiBaseUrl === 'string' && /^https?:\/\//i.test(parsed.apiBaseUrl.trim())
        ? parsed.apiBaseUrl.trim().replace(/\/+$/, '')
        : undefined;
    const extraHeaders = sanitizeExtraHeaders(parsed.extraHeaders);
    const userAgent =
      typeof parsed.userAgent === 'string' && parsed.userAgent.trim()
        ? parsed.userAgent.trim()
        : DEFAULT_THUNDER_USER_AGENT;
    const updatedAtMs =
      typeof parsed.updatedAtMs === 'number' && Number.isFinite(parsed.updatedAtMs)
        ? parsed.updatedAtMs
        : undefined;
    return {
      accessToken,
      ...(rawRefresh ? {refreshToken: rawRefresh} : {}),
      tokenType: rawTokenType || 'Bearer',
      ...(rawCaptcha ? {captchaToken: rawCaptcha} : {}),
      ...(deviceId ? {deviceId} : {}),
      ...(rawClient ? {clientId: rawClient} : {}),
      ...(rawUser ? {userId: rawUser} : {}),
      ...(apiBaseUrl ? {apiBaseUrl} : {}),
      ...(extraHeaders ? {extraHeaders} : {}),
      userAgent,
      ...(updatedAtMs !== undefined ? {updatedAtMs} : {}),
    };
  } catch {
    return null;
  }
}

export function serializeThunderCredentials(creds: ThunderSessionCredentials): string {
  return JSON.stringify({
    accessToken: creds.accessToken,
    ...(creds.refreshToken ? {refreshToken: creds.refreshToken} : {}),
    tokenType: creds.tokenType || 'Bearer',
    ...(creds.captchaToken ? {captchaToken: creds.captchaToken} : {}),
    ...(creds.deviceId ? {deviceId: creds.deviceId} : {}),
    ...(creds.clientId ? {clientId: creds.clientId} : {}),
    ...(creds.userId ? {userId: creds.userId} : {}),
    ...(creds.apiBaseUrl ? {apiBaseUrl: creds.apiBaseUrl} : {}),
    ...(creds.extraHeaders ? {extraHeaders: creds.extraHeaders} : {}),
    userAgent: creds.userAgent || DEFAULT_THUNDER_USER_AGENT,
    updatedAtMs: creds.updatedAtMs ?? Date.now(),
  });
}

function parseByteSize(raw: unknown): number {
  if (typeof raw === 'number' && Number.isFinite(raw) && raw >= 0) return raw;
  if (typeof raw === 'string') {
    const parsed = Number(raw);
    if (Number.isFinite(parsed) && parsed >= 0) return parsed;
  }
  return 0;
}

function parseTimestampMs(raw: unknown): number | undefined {
  if (typeof raw !== 'string' || !raw.trim()) return undefined;
  const ts = Date.parse(raw);
  return Number.isFinite(ts) ? ts : undefined;
}

function deriveOfflineTaskName(uri: string, customName?: string): string {
  if (customName?.trim()) return customName.trim().slice(0, 180);
  const dnMatch = /[?&]dn=([^&]+)/i.exec(uri);
  if (dnMatch) {
    try {
      const decoded = decodeURIComponent(dnMatch[1].replace(/\+/g, ' ')).trim();
      if (decoded) return decoded.slice(0, 180);
    } catch {
      // ignore malformed dn
    }
  }
  const cleanUrl = uri.split('?')[0] ?? '';
  const tail = cleanUrl.split('/').filter(Boolean).pop();
  if (tail && !tail.includes(':')) {
    try {
      return decodeURIComponent(tail).slice(0, 180);
    } catch {
      return tail.slice(0, 180);
    }
  }
  return `离线任务-${Date.now()}`;
}

function mapThunderTaskPhase(phase?: string): DownloadState {
  switch (phase) {
    case 'PHASE_TYPE_COMPLETE':
      return 'completed';
    case 'PHASE_TYPE_RUNNING':
      return 'downloading';
    case 'PHASE_TYPE_PENDING':
      return 'queued';
    case 'PHASE_TYPE_ERROR':
      return 'error';
    default:
      return 'queued';
  }
}

export class ThunderClient {
  private readonly fetcher: typeof fetch;
  private readonly timeoutMs: number;
  private readonly onCredentialsUpdated?: (serverId: string, serialized: string) => void;
  private readonly persistSecret: (key: string, value: string) => Promise<void>;
  private readonly silentRefresh?: () => Promise<ThunderAuthorizedSession>;
  private readonly credsByServerId = new Map<string, ThunderSessionCredentials>();
  private readonly folderIdCache = new Map<string, Map<string, string>>();
  private readonly refreshInFlight = new Map<string, Promise<ThunderSessionCredentials | null>>();
  private readonly captchaRefreshInFlight = new Map<string, Promise<ThunderSessionCredentials | null>>();

  constructor(options: ThunderClientOptions = {}) {
    this.fetcher = options.fetcher ?? fetch;
    this.timeoutMs = options.timeoutMs ?? DEFAULT_TIMEOUT_MS;
    this.onCredentialsUpdated = options.onCredentialsUpdated;
    this.persistSecret = options.persistSecret ?? setSecret;
    this.silentRefresh =
      options.silentRefresh ?? (isThunderAuthSupported() ? silentRefreshThunder : undefined);
  }

  clearCache(serverId?: string): void {
    if (serverId) {
      this.folderIdCache.delete(serverId);
      this.credsByServerId.delete(serverId);
      return;
    }
    this.folderIdCache.clear();
    this.credsByServerId.clear();
  }

  private resolveCredentials(
    server: Pick<MediaServerConfig, 'id' | 'accessToken'>,
  ): ThunderSessionCredentials {
    const parsedFromServer = parseThunderCredentials(server.accessToken);
    const cached = this.credsByServerId.get(server.id);
    if (cached && parsedFromServer) {
      const chosen =
        (parsedFromServer.updatedAtMs ?? 0) > (cached.updatedAtMs ?? 0)
          ? parsedFromServer
          : cached;
      this.credsByServerId.set(server.id, chosen);
      return chosen;
    }
    if (cached) return cached;
    if (parsedFromServer) {
      this.credsByServerId.set(server.id, parsedFromServer);
      return parsedFromServer;
    }
    throw new MediaServerApiError('迅雷云盘未授权或凭据已清空，请点击「刷新迅雷授权」。', 'unauthorized', 401);
  }

  private buildHeaders(
    creds: ThunderSessionCredentials,
    extraHeaders?: HeadersInit_,
  ): Record<string, string> {
    // React Native's RCTNetworking.mm uses `addValue:forHTTPHeaderField:` instead of `setValue:`,
    // so mixed-case duplicate keys (e.g. `x-captcha-token` + `X-Captcha-Token`) concatenate into
    // `"tok, tok"` on the wire and fail Xunlei's shield check (error_code=9).
    const deduped = new Map<string, [string, string]>();
    const setHeader = (key: string, val: string) => {
      const lower = key.trim().toLowerCase();
      if (!lower || !val.trim()) return;
      deduped.set(lower, [key.trim(), val.trim()]);
    };

    if (creds.extraHeaders) {
      for (const [k, v] of Object.entries(creds.extraHeaders)) {
        const cleanKey = k.trim().toLowerCase();
        if (!cleanKey.startsWith('x-') || !v.trim()) continue;
        setHeader(cleanKey, v);
      }
    }
    setHeader('Accept', 'application/json');
    setHeader('Authorization', `${creds.tokenType || 'Bearer'} ${creds.accessToken}`);
    setHeader('User-Agent', creds.userAgent || DEFAULT_THUNDER_USER_AGENT);
    setHeader('Origin', 'https://pan.xunlei.com');
    setHeader('Referer', 'https://pan.xunlei.com/');
    if (creds.deviceId) setHeader('X-Device-Id', creds.deviceId);
    if (creds.captchaToken) setHeader('X-Captcha-Token', creds.captchaToken);
    if (creds.clientId) setHeader('X-Client-Id', creds.clientId);
    if (extraHeaders && typeof extraHeaders === 'object' && !Array.isArray(extraHeaders)) {
      for (const [k, v] of Object.entries(extraHeaders as Record<string, string>)) {
        if (typeof v === 'string') setHeader(k, v);
      }
    }

    const headers: Record<string, string> = {};
    for (const [name, value] of deduped.values()) {
      headers[name] = value;
    }
    return headers;
  }

  private async fetchWithTimeout(
    url: string,
    init: RequestInit,
    externalSignal?: AbortSignal,
  ): Promise<Response> {
    const controller = new AbortController();
    const onAbort = () => controller.abort();
    if (externalSignal) {
      if (externalSignal.aborted) controller.abort();
      else externalSignal.addEventListener('abort', onAbort, {once: true});
    }
    const timer = setTimeout(() => controller.abort(), this.timeoutMs);
    try {
      return await this.fetcher(url, {...init, signal: controller.signal});
    } catch (err) {
      if (externalSignal?.aborted) {
        throw new MediaServerApiError('请求已取消。', 'cancelled');
      }
      if (err instanceof Error && err.name === 'AbortError') {
        throw new MediaServerApiError('连接迅雷云盘超时。', 'timeout');
      }
      throw new MediaServerApiError(
        err instanceof Error ? err.message : '无法连接迅雷云盘服务。',
        'network',
      );
    } finally {
      clearTimeout(timer);
      externalSignal?.removeEventListener('abort', onAbort);
    }
  }

  private async refreshAccessToken(
    serverId: string,
    creds: ThunderSessionCredentials,
    signal?: AbortSignal,
  ): Promise<ThunderSessionCredentials | null> {
    if (!creds.refreshToken || !creds.clientId) return null;
    const inflight = this.refreshInFlight.get(serverId);
    if (inflight) return inflight;

    const promise = (async (): Promise<ThunderSessionCredentials | null> => {
      try {
        const res = await this.fetchWithTimeout(
          THUNDER_AUTH_TOKEN_URL,
          {
            method: 'POST',
            headers: {
              'Content-Type': 'application/json',
              'User-Agent': creds.userAgent || DEFAULT_THUNDER_USER_AGENT,
              Origin: 'https://pan.xunlei.com',
              Referer: 'https://pan.xunlei.com/',
              ...(creds.deviceId ? {'X-Device-Id': creds.deviceId} : {}),
              ...(creds.clientId ? {'X-Client-Id': creds.clientId} : {}),
            },
            body: JSON.stringify({
              grant_type: 'refresh_token',
              refresh_token: creds.refreshToken,
              client_id: creds.clientId,
            }),
          },
          signal,
        );
        if (!res.ok) return null;
        const payload = asRecord(await res.json().catch(() => null));
        const nextAccess =
          typeof payload?.access_token === 'string' ? payload.access_token.trim() : '';
        if (!nextAccess) return null;
        const nextCreds: ThunderSessionCredentials = {
          ...creds,
          accessToken: nextAccess,
          refreshToken:
            typeof payload?.refresh_token === 'string' && payload.refresh_token.trim()
              ? payload.refresh_token.trim()
              : creds.refreshToken,
          tokenType:
            typeof payload?.token_type === 'string' && payload.token_type.trim()
              ? payload.token_type.trim()
              : creds.tokenType,
          userId:
            typeof payload?.user_id === 'string' && payload.user_id.trim()
              ? payload.user_id.trim()
              : typeof payload?.sub === 'string' && payload.sub.trim()
                ? payload.sub.trim()
                : creds.userId,
          updatedAtMs: Date.now(),
        };
        this.credsByServerId.set(serverId, nextCreds);
        const serialized = serializeThunderCredentials(nextCreds);
        await this.persistSecret(mediaServerTokenKey(serverId), serialized).catch(() => undefined);
        this.onCredentialsUpdated?.(serverId, serialized);
        return nextCreds;
      } finally {
        this.refreshInFlight.delete(serverId);
      }
    })();

    this.refreshInFlight.set(serverId, promise);
    return promise;
  }

  private async refreshCaptchaSession(
    serverId: string,
    prevCreds: ThunderSessionCredentials,
  ): Promise<ThunderSessionCredentials | null> {
    if (!this.silentRefresh) return null;
    const inflight = this.captchaRefreshInFlight.get(serverId);
    if (inflight) return inflight;

    const refresher = this.silentRefresh;
    const promise = (async (): Promise<ThunderSessionCredentials | null> => {
      try {
        const session = await refresher();
        const nextCreds: ThunderSessionCredentials = {
          accessToken: session.accessToken,
          refreshToken: session.refreshToken ?? prevCreds.refreshToken,
          tokenType: session.tokenType || prevCreds.tokenType || 'Bearer',
          captchaToken: session.captchaToken ?? prevCreds.captchaToken,
          deviceId: session.deviceId ?? prevCreds.deviceId,
          clientId: session.clientId ?? prevCreds.clientId,
          userId: session.userId ?? prevCreds.userId,
          apiBaseUrl: session.apiBaseUrl ?? prevCreds.apiBaseUrl,
          extraHeaders: session.extraHeaders ?? prevCreds.extraHeaders,
          userAgent: session.userAgent || prevCreds.userAgent || DEFAULT_THUNDER_USER_AGENT,
          updatedAtMs: Date.now(),
        };
        this.credsByServerId.set(serverId, nextCreds);
        const serialized = serializeThunderCredentials(nextCreds);
        await this.persistSecret(mediaServerTokenKey(serverId), serialized).catch(() => undefined);
        this.onCredentialsUpdated?.(serverId, serialized);
        return nextCreds;
      } catch {
        return null;
      } finally {
        this.captchaRefreshInFlight.delete(serverId);
      }
    })();

    this.captchaRefreshInFlight.set(serverId, promise);
    return promise;
  }

  private async requestJson<T>(
    server: Pick<MediaServerConfig, 'id' | 'baseUrl' | 'accessToken'>,
    pathWithQuery: string,
    init: RequestInit = {},
    signal?: AbortSignal,
    allowRefresh = true,
    allowCaptchaRefresh = true,
  ): Promise<T> {
    const creds = this.resolveCredentials(server);
    const baseUrl = (creds.apiBaseUrl || server.baseUrl || THUNDER_API_BASE).replace(/\/+$/, '');
    const url = pathWithQuery.startsWith('http') ? pathWithQuery : `${baseUrl}${pathWithQuery}`;
    const headers = this.buildHeaders(
      creds,
      init.headers as Record<string, string> | undefined,
    );
    const res = await this.fetchWithTimeout(url, {...init, headers}, signal);
    const text = await res.text();
    let payload: unknown = null;
    if (text) {
      try {
        payload = JSON.parse(text);
      } catch {
        payload = null;
      }
    }
    const obj = asRecord(payload);
    const errorCode =
      typeof obj?.error_code === 'number' ? obj.error_code : undefined;
    const errorStr = typeof obj?.error === 'string' ? obj.error : undefined;
    const errorDesc =
      typeof obj?.error_description === 'string'
        ? obj.error_description
        : typeof obj?.message === 'string'
          ? obj.message
          : undefined;

    if (errorCode === 9 || errorStr === 'captcha_invalid') {
      if (allowCaptchaRefresh) {
        const refreshed = await this.refreshCaptchaSession(server.id, creds);
        if (refreshed) {
          return this.requestJson<T>(server, pathWithQuery, init, signal, allowRefresh, false);
        }
      }
      const diag = `code=${errorCode ?? '-'}, captcha=${creds.captchaToken ? 'yes' : 'no'}, device=${creds.deviceId ? 'yes' : 'no'}`;
      throw new MediaServerApiError(
        `迅雷风控验证码已过期（${diag}），请点击「刷新迅雷授权」或重新登录。`,
        'unauthorized',
        401,
      );
    }

    const isTokenExpired =
      res.status === 401 ||
      (errorCode !== undefined && TOKEN_EXPIRED_CODES.has(errorCode)) ||
      errorStr === 'unauthenticated' ||
      errorStr === 'token_expired';

    if (isTokenExpired) {
      if (allowRefresh) {
        const refreshed = await this.refreshAccessToken(server.id, creds, signal);
        if (refreshed) {
          return this.requestJson<T>(
            server,
            pathWithQuery,
            init,
            signal,
            false,
            allowCaptchaRefresh,
          );
        }
      }
      throw new MediaServerApiError(
        '迅雷登录凭据已失效，请点击「刷新迅雷授权」重新登录。',
        'unauthorized',
        401,
      );
    }

    if (!res.ok || (errorCode !== undefined && errorCode !== 0)) {
      const failureKind =
        res.status === 403
          ? 'unauthorized'
          : res.status === 404
            ? 'notFound'
            : res.status >= 500
              ? 'unavailable'
              : 'invalidResponse';
      throw new MediaServerApiError(
        errorDesc || `迅雷云盘请求失败（HTTP ${res.status}）`,
        failureKind,
        res.status,
      );
    }

    return (payload ?? {}) as T;
  }

  private getServerFolderCache(serverId: string): Map<string, string> {
    let cache = this.folderIdCache.get(serverId);
    if (!cache) {
      cache = new Map<string, string>([['/', '']]);
      this.folderIdCache.set(serverId, cache);
    }
    return cache;
  }

  private invalidateDirCachePrefix(serverId: string, dirPath: string): void {
    const cache = this.folderIdCache.get(serverId);
    if (!cache) return;
    const normalized = normalizeRemoteTreePath(dirPath);
    if (normalized === '/') {
      this.folderIdCache.set(serverId, new Map([['/', '']]));
      return;
    }
    const prefix = `${normalized}/`;
    for (const key of cache.keys()) {
      if (key.startsWith(prefix)) cache.delete(key);
    }
  }

  private async listRawFolder(
    server: Pick<MediaServerConfig, 'id' | 'baseUrl' | 'accessToken'>,
    parentId: string,
    signal?: AbortSignal,
    maxPages = MAX_LIST_PAGES,
  ): Promise<RawThunderFile[]> {
    const filters = JSON.stringify({
      phase: {eq: 'PHASE_TYPE_COMPLETE'},
      trashed: {eq: false},
    });
    const collected: RawThunderFile[] = [];
    let pageToken = '';
    for (let page = 0; page < maxPages; page += 1) {
      const qs = new URLSearchParams({
        space: '',
        __type: 'drive',
        parent_id: parentId,
        with_audit: 'true',
        limit: '100',
        filters,
        ...(pageToken ? {page_token: pageToken} : {}),
      });
      const data = await this.requestJson<{files?: RawThunderFile[]; next_page_token?: string}>(
        server,
        `/drive/v1/files?${qs.toString()}`,
        {method: 'GET'},
        signal,
      );
      if (Array.isArray(data.files)) collected.push(...data.files);
      const next = typeof data.next_page_token === 'string' ? data.next_page_token.trim() : '';
      if (!next) break;
      pageToken = next;
    }
    return collected;
  }

  private async resolveFolderId(
    server: Pick<MediaServerConfig, 'id' | 'baseUrl' | 'accessToken'>,
    dirPath: string,
    signal?: AbortSignal,
  ): Promise<string> {
    const normalized = normalizeRemoteTreePath(dirPath);
    if (normalized === '/') return '';
    const cache = this.getServerFolderCache(server.id);
    const cached = cache.get(normalized);
    if (cached !== undefined) return cached;

    const segments = normalized.split('/').filter(Boolean);
    let currentPath = '/';
    let currentId = '';
    for (const seg of segments) {
      const nextPath = joinRemoteTreePath(currentPath, seg);
      const hit = cache.get(nextPath);
      if (hit !== undefined) {
        currentPath = nextPath;
        currentId = hit;
        continue;
      }
      const files = await this.listRawFolder(server, currentId, signal);
      for (const file of files) {
        if (file.kind === 'drive#folder' && file.id && file.name) {
          cache.set(joinRemoteTreePath(currentPath, file.name), file.id);
        }
      }
      const resolvedId = cache.get(nextPath);
      if (!resolvedId) {
        throw new MediaServerApiError(`找不到迅雷云盘目录：${nextPath}`, 'notFound', 404);
      }
      currentPath = nextPath;
      currentId = resolvedId;
    }
    return currentId;
  }

  async testConnection(
    server: Pick<MediaServerConfig, 'id' | 'name' | 'baseUrl' | 'accessToken'>,
    signal?: AbortSignal,
  ): Promise<ThunderTestResult> {
    const creds = this.resolveCredentials(server);
    const filters = JSON.stringify({
      phase: {eq: 'PHASE_TYPE_COMPLETE'},
      trashed: {eq: false},
    });
    const qs = new URLSearchParams({
      space: '',
      __type: 'drive',
      parent_id: '',
      with_audit: 'true',
      limit: '20',
      filters,
    });
    await this.requestJson<{files?: RawThunderFile[]}>(
      server,
      `/drive/v1/files?${qs.toString()}`,
      {method: 'GET'},
      signal,
    );
    return {
      serverName: server.name?.trim() || '迅雷云盘',
      userId: creds.userId,
    };
  }

  async listDirectory(
    server: Pick<MediaServerConfig, 'id' | 'baseUrl' | 'accessToken'>,
    dirPath: string,
    signal?: AbortSignal,
    refresh = false,
  ): Promise<RemoteTreeEntry[]> {
    const normalized = normalizeRemoteTreePath(dirPath);
    if (refresh) {
      this.invalidateDirCachePrefix(server.id, normalized);
    }
    const parentId = await this.resolveFolderId(server, normalized, signal);
    const rawFiles = await this.listRawFolder(server, parentId, signal);
    const cache = this.getServerFolderCache(server.id);

    const entries: RemoteTreeEntry[] = [];
    const subtitles: RemoteTreeSubtitleEntry[] = [];

    for (const item of rawFiles) {
      const id = typeof item.id === 'string' ? item.id.trim() : '';
      const name = typeof item.name === 'string' ? item.name.trim() : '';
      if (!id || !name || item.trashed) continue;
      const isDir = item.kind === 'drive#folder';
      const entryPath = joinRemoteTreePath(normalized, name);
      if (isDir) {
        cache.set(entryPath, id);
      } else if (isRemoteSubtitleFilename(name)) {
        subtitles.push({name, path: entryPath, sign: id});
      }
      entries.push({
        id,
        name,
        path: entryPath,
        isDir,
        size: parseByteSize(item.size),
        modifiedMs: parseTimestampMs(item.modified_time ?? item.created_time),
        isVideo: !isDir && isRemoteVideoFilename(name),
      });
    }

    return sortTreeEntries(attachMatchedSubtitlesToTreeEntries(entries, subtitles));
  }

  private async fetchFileDetail(
    server: Pick<MediaServerConfig, 'id' | 'baseUrl' | 'accessToken'>,
    fileId: string,
    signal?: AbortSignal,
  ): Promise<RawThunderFile> {
    return this.requestJson<RawThunderFile>(
      server,
      `/drive/v1/files/${encodeURIComponent(fileId)}?thumbnail_size=SIZE_LARGE`,
      {method: 'GET'},
      signal,
    );
  }

  async resolvePlayback(
    server: Pick<MediaServerConfig, 'id' | 'baseUrl' | 'accessToken'>,
    entryOrPath: RemoteTreeEntry | string,
    dirEntries?: RemoteTreeEntry[],
    signal?: AbortSignal,
  ): Promise<ThunderResolvedPlayback> {
    const creds = this.resolveCredentials(server);
    let targetEntry: RemoteTreeEntry | undefined =
      typeof entryOrPath === 'string' ? undefined : entryOrPath;

    if (!targetEntry) {
      const targetPath = normalizeRemoteTreePath(entryOrPath as string);
      targetEntry = dirEntries?.find(item => item.path === targetPath);
      if (!targetEntry) {
        const listed = await this.listDirectory(
          server,
          parentRemoteTreePath(targetPath),
          signal,
        );
        targetEntry = listed.find(item => item.path === targetPath);
      }
    }

    if (!targetEntry?.id) {
      throw new MediaServerApiError('无法定位迅雷云盘文件 ID。', 'notFound', 404);
    }

    const detail = await this.fetchFileDetail(server, targetEntry.id, signal);
    const originMediaUrl = detail.medias
      ?.find(m => m.is_origin && m.link?.url)
      ?.link?.url?.trim();
    const firstMediaUrl = detail.medias?.find(m => m.link?.url)?.link?.url?.trim();
    const webContentUrl =
      typeof detail.web_content_link === 'string' ? detail.web_content_link.trim() : '';
    const streamUrl = originMediaUrl || firstMediaUrl || webContentUrl;
    const downloadUrl = webContentUrl || streamUrl;
    if (!streamUrl) {
      throw new MediaServerApiError('迅雷云盘未返回可播放地址，请稍后重试。', 'invalidResponse', 502);
    }

    const subtitleRefs = (targetEntry.subtitleEntries ?? []).slice(0, 4);
    const subtitles: Array<{url: string; title: string; isDefault?: boolean}> = [];
    if (subtitleRefs.length > 0) {
      const resolvedSubs = await Promise.allSettled(
        subtitleRefs.map(async (sub, idx) => {
          if (sub.url) return {url: sub.url, title: sub.name, isDefault: idx === 0};
          if (!sub.sign) return null;
          const subDetail = await this.fetchFileDetail(server, sub.sign, signal);
          const subUrl =
            (typeof subDetail.web_content_link === 'string' &&
              subDetail.web_content_link.trim()) ||
            subDetail.medias?.find(m => m.link?.url)?.link?.url?.trim();
          return subUrl ? {url: subUrl, title: sub.name, isDefault: idx === 0} : null;
        }),
      );
      for (const item of resolvedSubs) {
        if (item.status === 'fulfilled' && item.value) subtitles.push(item.value);
      }
    }

    return {
      name: detail.name?.trim() || targetEntry.name,
      size: parseByteSize(detail.size) || targetEntry.size,
      streamUrl,
      downloadUrl,
      userAgent: creds.userAgent || DEFAULT_THUNDER_USER_AGENT,
      subtitles,
    };
  }

  async addOfflineTask(
    server: Pick<MediaServerConfig, 'id' | 'baseUrl' | 'accessToken'>,
    uri: string,
    name?: string,
    parentId = '',
    signal?: AbortSignal,
  ): Promise<string | undefined> {
    const data = await this.requestJson<{task?: {id?: string}; file?: {id?: string}}>(
      server,
      '/drive/v1/files',
      {
        method: 'POST',
        headers: {'Content-Type': 'application/json'},
        body: JSON.stringify({
          kind: 'drive#file',
          name: deriveOfflineTaskName(uri, name),
          parent_id: parentId,
          upload_type: 'UPLOAD_TYPE_URL',
          url: {url: uri},
        }),
      },
      signal,
    );
    return data.task?.id?.trim() || data.file?.id?.trim() || undefined;
  }

  async listOfflineTasks(
    server: Pick<MediaServerConfig, 'id' | 'name' | 'baseUrl' | 'accessToken'>,
    signal?: AbortSignal,
  ): Promise<DownloadTaskSnapshot[]> {
    const data = await this.requestJson<{tasks?: RawThunderTask[]}>(
      server,
      '/drive/v1/tasks?type=offline&limit=100',
      {method: 'GET'},
      signal,
    );
    const now = Date.now();
    const tasks: DownloadTaskSnapshot[] = [];
    for (const raw of data.tasks ?? []) {
      const id = typeof raw.id === 'string' ? raw.id.trim() : '';
      if (!id) continue;
      const totalBytes = parseByteSize(raw.file_size);
      const rawProgress = typeof raw.progress === 'number' && Number.isFinite(raw.progress) ? raw.progress : 0;
      const progress = Math.min(1, Math.max(0, rawProgress > 1 ? rawProgress / 100 : rawProgress));
      const state = mapThunderTaskPhase(raw.phase);
      const createdAtMs = parseTimestampMs(raw.created_time) ?? now;
      const updatedAtMs = parseTimestampMs(raw.updated_time) ?? createdAtMs;
      tasks.push({
        taskId: `remote:${server.id}:thunder:${id}`,
        engineKind: 'remote-rpc',
        kind: raw.params?.url?.startsWith('magnet:') ? 'magnet' : 'http',
        title: raw.file_name?.trim() || raw.name?.trim() || `迅雷离线 #${id}`,
        sourceURI: raw.params?.url?.trim() || id,
        savePath: '/',
        state,
        progress: state === 'completed' ? 1 : progress,
        totalBytes,
        downloadedBytes: Math.round(totalBytes * (state === 'completed' ? 1 : progress)),
        downloadRateBps: 0,
        uploadRateBps: 0,
        numPeers: 0,
        numSeeds: 0,
        hasMetadata: true,
        sequential: false,
        keepAwake: false,
        ...(state === 'error' && raw.message ? {errorMessage: raw.message} : {}),
        remoteBackendId: server.id,
        remoteBackendName: server.name,
        files: [],
        createdAtMs,
        updatedAtMs,
      });
    }
    return tasks;
  }

  async deleteOfflineTask(
    server: Pick<MediaServerConfig, 'id' | 'baseUrl' | 'accessToken'>,
    taskId: string,
    deleteFiles = false,
    signal?: AbortSignal,
  ): Promise<void> {
    const qs = new URLSearchParams({
      task_ids: taskId,
      delete_files: deleteFiles ? 'true' : 'false',
    });
    await this.requestJson<Record<string, unknown>>(
      server,
      `/drive/v1/tasks?${qs.toString()}`,
      {method: 'DELETE'},
      signal,
    );
  }
}
