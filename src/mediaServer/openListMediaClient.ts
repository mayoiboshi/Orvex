import {
  buildOpenListProxyUrl,
  listOpenListOfflineTools,
} from '../downloads/remoteRpcClient';
import {MediaServerApiError, type EmbyJellyfinClientOptions} from './embyJellyfinClient';
import {normalizeMediaServerBaseUrl} from './mediaServerStore';
import type {
  MediaServerConfig,
  RemoteTreeEntry,
  RemoteTreeSubtitleEntry,
} from './mediaServerTypes';
import {
  attachMatchedSubtitlesToTreeEntries,
  isRemoteSubtitleFilename,
  isRemoteVideoFilename,
  joinRemoteTreePath,
  normalizeRemoteTreePath,
  parentRemoteTreePath,
  sortTreeEntries,
} from './remoteTreeMediaUtils';

const DEFAULT_TIMEOUT_MS = 12_000;

export type OpenListTestResult = {
  serverName: string;
  version: string;
  offlineTools: string[];
};

export type OpenListResolvedPlayback = {
  name: string;
  size: number;
  streamUrl: string;
  directRawUrl?: string;
  isProxy: boolean;
  subtitles: Array<{url: string; title: string; isDefault?: boolean}>;
};

function asRecord(value: unknown): Record<string, unknown> | null {
  return value && typeof value === 'object' && !Array.isArray(value)
    ? (value as Record<string, unknown>)
    : null;
}

export class OpenListMediaClient {
  private readonly fetcher: typeof fetch;
  private readonly timeoutMs: number;
  private readonly tokenCache = new Map<string, string>();

  constructor(options: EmbyJellyfinClientOptions = {}) {
    this.fetcher = options.fetcher ?? fetch;
    this.timeoutMs = options.timeoutMs ?? DEFAULT_TIMEOUT_MS;
  }

  private cacheKey(server: Pick<MediaServerConfig, 'id' | 'baseUrl' | 'username' | 'accessToken'>): string {
    return `${server.id}::${server.baseUrl}::${server.username ?? ''}::${server.accessToken ?? ''}`;
  }

  private async fetchWithTimeout(
    url: string,
    init: RequestInit,
    externalSignal?: AbortSignal,
  ): Promise<Response> {
    const controller = new AbortController();
    const onExternalAbort = () => controller.abort();
    if (externalSignal) {
      if (externalSignal.aborted) controller.abort();
      else externalSignal.addEventListener('abort', onExternalAbort, {once: true});
    }
    const timer = setTimeout(() => controller.abort(), this.timeoutMs);
    try {
      return await this.fetcher(url, {...init, signal: controller.signal});
    } catch (err) {
      if (externalSignal?.aborted) {
        throw new MediaServerApiError('请求已取消。', 'cancelled');
      }
      if (err instanceof Error && err.name === 'AbortError') {
        throw new MediaServerApiError('连接 OpenList 超时。', 'timeout');
      }
      throw new MediaServerApiError(
        err instanceof Error ? err.message : '无法连接 OpenList 服务器。',
        'network',
      );
    } finally {
      clearTimeout(timer);
      externalSignal?.removeEventListener('abort', onExternalAbort);
    }
  }

  private async resolveAuthToken(
    server: Pick<MediaServerConfig, 'id' | 'baseUrl' | 'username' | 'accessToken' | 'authMode'>,
    forceRefresh = false,
    signal?: AbortSignal,
  ): Promise<string | undefined> {
    const useTokenDirect = server.authMode === 'token' || (!server.username && Boolean(server.accessToken));
    if (useTokenDirect) {
      return server.accessToken?.trim() || undefined;
    }
    if (!server.username?.trim()) {
      return undefined;
    }
    if (!server.accessToken?.trim()) {
      throw new MediaServerApiError('OpenList 密码登录模式缺少密码。', 'unauthorized', 401);
    }
    const key = this.cacheKey(server);
    if (!forceRefresh) {
      const cached = this.tokenCache.get(key);
      if (cached) return cached;
    }
    const cleanBase = server.baseUrl.replace(/\/+$/, '');
    const res = await this.fetchWithTimeout(
      `${cleanBase}/api/auth/login`,
      {
        method: 'POST',
        headers: {'Content-Type': 'application/json'},
        body: JSON.stringify({username: server.username.trim(), password: server.accessToken}),
      },
      signal,
    );
    if (res.status === 401 || res.status === 403) {
      throw new MediaServerApiError('OpenList 用户名或密码错误。', 'unauthorized', res.status);
    }
    if (!res.ok) {
      throw new MediaServerApiError(`OpenList 登录失败（HTTP ${res.status}）`, 'unavailable', res.status);
    }
    const payload = asRecord(await res.json());
    const code = typeof payload?.code === 'number' ? payload.code : 200;
    const data = asRecord(payload?.data);
    const token = typeof data?.token === 'string' ? data.token.trim() : '';
    if (code !== 200 || !token) {
      const msg = typeof payload?.message === 'string' && payload.message ? payload.message : 'OpenList 认证失败。';
      throw new MediaServerApiError(msg, code === 401 || code === 403 ? 'unauthorized' : 'unauthorized', code);
    }
    this.tokenCache.set(key, token);
    return token;
  }

  private async postApi(
    server: MediaServerConfig,
    endpoint: string,
    body: Record<string, unknown>,
    signal?: AbortSignal,
    retried = false,
  ): Promise<Record<string, unknown>> {
    const cleanBase = normalizeMediaServerBaseUrl(server.baseUrl);
    if (!cleanBase) {
      throw new MediaServerApiError('OpenList 服务器地址无效。', 'invalidResponse');
    }
    const token = await this.resolveAuthToken(server, retried, signal);
    const res = await this.fetchWithTimeout(
      `${cleanBase}${endpoint}`,
      {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          ...(token ? {Authorization: token} : {}),
        },
        body: JSON.stringify(body),
      },
      signal,
    );
    if (res.status === 401 || res.status === 403) {
      if (!retried && server.username && server.authMode !== 'token') {
        this.tokenCache.delete(this.cacheKey(server));
        return this.postApi(server, endpoint, body, signal, true);
      }
      throw new MediaServerApiError('OpenList 认证已失效或无权限访问。', 'unauthorized', res.status);
    }
    if (!res.ok) {
      throw new MediaServerApiError(`OpenList 请求失败（HTTP ${res.status}）`, 'unavailable', res.status);
    }
    const payload = asRecord(await res.json());
    if (!payload) {
      throw new MediaServerApiError('OpenList 返回了无效响应。', 'invalidResponse');
    }
    const code = typeof payload.code === 'number' ? payload.code : 200;
    const message = typeof payload.message === 'string' ? payload.message : '';
    if (code === 401 || code === 403) {
      if (!retried && server.username && server.authMode !== 'token') {
        this.tokenCache.delete(this.cacheKey(server));
        return this.postApi(server, endpoint, body, signal, true);
      }
      throw new MediaServerApiError(message || 'OpenList 认证失效。', 'unauthorized', code);
    }
    if (code !== 200) {
      throw new MediaServerApiError(message || `OpenList 返回错误（${code}）`, 'unavailable', code);
    }
    return payload;
  }

  async testConnection(
    config: Pick<MediaServerConfig, 'id' | 'baseUrl' | 'username' | 'accessToken' | 'authMode' | 'rootPath'>,
    signal?: AbortSignal,
  ): Promise<OpenListTestResult> {
    const cleanBase = normalizeMediaServerBaseUrl(config.baseUrl);
    if (!cleanBase) {
      throw new MediaServerApiError('请输入有效的 OpenList http:// 或 https:// 地址。', 'invalidResponse');
    }
    const tempServer: MediaServerConfig = {
      id: config.id || 'test-openlist',
      kind: 'openlist',
      name: 'OpenList',
      baseUrl: cleanBase,
      username: config.username,
      accessToken: config.accessToken,
      authMode: config.authMode,
      rootPath: normalizeRemoteTreePath(config.rootPath),
      enabled: true,
    };
    const rootPath = normalizeRemoteTreePath(config.rootPath);
    await this.postApi(
      tempServer,
      '/api/fs/list',
      {path: rootPath, page: 1, per_page: 20, refresh: false},
      signal,
    );
    let offlineTools: string[] = [];
    try {
      offlineTools = await listOpenListOfflineTools(
        {
          id: tempServer.id,
          name: tempServer.name,
          kind: 'openlist',
          baseUrl: cleanBase,
          username: tempServer.authMode === 'token' ? undefined : tempServer.username,
          secret: tempServer.accessToken,
          enabled: true,
        },
        rootPath,
        this.fetcher,
      );
    } catch {
      offlineTools = [];
    }
    return {
      serverName: 'OpenList',
      version: 'OpenList',
      offlineTools,
    };
  }

  async listDirectory(
    server: MediaServerConfig,
    dirPath: string,
    signal?: AbortSignal,
    refresh = false,
  ): Promise<RemoteTreeEntry[]> {
    const normalizedDir = normalizeRemoteTreePath(dirPath);
    const payload = await this.postApi(
      server,
      '/api/fs/list',
      {path: normalizedDir, page: 1, per_page: 200, refresh},
      signal,
    );
    const data = asRecord(payload.data);
    const content = Array.isArray(data?.content) ? data.content : [];
    const entries: RemoteTreeEntry[] = [];
    const subtitles: RemoteTreeSubtitleEntry[] = [];

    for (const rawItem of content) {
      const item = asRecord(rawItem);
      const name = typeof item?.name === 'string' ? item.name.trim() : '';
      if (!name) continue;
      const isDir = Boolean(item?.is_dir);
      const itemPath = joinRemoteTreePath(normalizedDir, name);
      const size = typeof item?.size === 'number' && Number.isFinite(item.size) ? Math.max(0, item.size) : 0;
      const sign = typeof item?.sign === 'string' && item.sign.trim() ? item.sign.trim() : undefined;
      const modifiedRaw = typeof item?.modified === 'string' ? Date.parse(item.modified) : NaN;
      const modifiedMs = Number.isFinite(modifiedRaw) ? modifiedRaw : undefined;

      if (!isDir && isRemoteSubtitleFilename(name)) {
        subtitles.push({name, path: itemPath, ...(sign ? {sign} : {})});
        continue;
      }

      const isVideo = !isDir && isRemoteVideoFilename(name);
      entries.push({
        id: itemPath,
        name,
        path: itemPath,
        isDir,
        size,
        ...(modifiedMs !== undefined ? {modifiedMs} : {}),
        ...(sign ? {sign} : {}),
        isVideo,
      });
    }

    return sortTreeEntries(attachMatchedSubtitlesToTreeEntries(entries, subtitles));
  }

  async resolvePlayback(
    server: MediaServerConfig,
    filePath: string,
    dirEntries?: RemoteTreeEntry[],
    signal?: AbortSignal,
  ): Promise<OpenListResolvedPlayback> {
    const normalizedPath = normalizeRemoteTreePath(filePath);
    const cleanBase = server.baseUrl.replace(/\/+$/, '');
    const payload = await this.postApi(server, '/api/fs/get', {path: normalizedPath}, signal);
    const data = asRecord(payload.data);
    const name =
      typeof data?.name === 'string' && data.name.trim()
        ? data.name.trim()
        : normalizedPath.split('/').pop() || 'video.mp4';
    const size = typeof data?.size === 'number' && Number.isFinite(data.size) ? Math.max(0, data.size) : 0;
    const sign = typeof data?.sign === 'string' && data.sign.trim() ? data.sign.trim() : undefined;
    const directRawUrl = typeof data?.raw_url === 'string' && data.raw_url.trim() ? data.raw_url.trim() : undefined;
    const rawAlreadyProxy = Boolean(directRawUrl && directRawUrl.startsWith(`${cleanBase}/p/`));
    const preferProxy = (server.transportMode ?? 'proxy') !== 'direct';

    const streamUrl = preferProxy
      ? rawAlreadyProxy
        ? directRawUrl!
        : buildOpenListProxyUrl(cleanBase, normalizedPath, sign)
      : directRawUrl || buildOpenListProxyUrl(cleanBase, normalizedPath, sign);

    const parentDir = parentRemoteTreePath(normalizedPath);
    const subtitles: Array<{url: string; title: string; isDefault?: boolean}> = [];
    const seenSubUrls = new Set<string>();

    const related = Array.isArray(data?.related) ? data.related : [];
    for (const rel of related) {
      const relObj = asRecord(rel);
      const relName = typeof relObj?.name === 'string' ? relObj.name.trim() : '';
      if (!relName || !isRemoteSubtitleFilename(relName)) continue;
      const relPath = joinRemoteTreePath(parentDir, relName);
      const relSign = typeof relObj?.sign === 'string' && relObj.sign.trim() ? relObj.sign.trim() : undefined;
      const subUrl = buildOpenListProxyUrl(cleanBase, relPath, relSign);
      if (seenSubUrls.has(subUrl)) continue;
      seenSubUrls.add(subUrl);
      subtitles.push({url: subUrl, title: relName, isDefault: subtitles.length === 0});
    }

    const matchingDirEntry = dirEntries?.find(item => item.path === normalizedPath);
    for (const sub of matchingDirEntry?.subtitleEntries ?? []) {
      const subUrl = sub.url || buildOpenListProxyUrl(cleanBase, sub.path, sub.sign);
      if (seenSubUrls.has(subUrl)) continue;
      seenSubUrls.add(subUrl);
      subtitles.push({url: subUrl, title: sub.name, isDefault: subtitles.length === 0});
    }

    return {
      name,
      size,
      streamUrl,
      ...(directRawUrl ? {directRawUrl} : {}),
      isProxy: preferProxy || rawAlreadyProxy || !directRawUrl,
      subtitles,
    };
  }

  /** Build a stream URL for a sibling entry in the same directory (used for episode queue items). */
  buildQueuedEntryUrl(server: MediaServerConfig, entry: RemoteTreeEntry): string {
    const cleanBase = server.baseUrl.replace(/\/+$/, '');
    return buildOpenListProxyUrl(cleanBase, entry.path, entry.sign);
  }
}
