import {normalizeMediaServerBaseUrl} from './mediaServerStore';
import {
  formatRemoteCompositeId,
  type MediaServerConfig,
  type MediaServerKind,
  type RemoteAudioStream,
  type RemoteLibraryView,
  type RemoteMediaItem,
  type RemoteMediaItemType,
  type RemotePlaybackProgressPayload,
  type RemoteSubtitleStream,
} from './mediaServerTypes';

export const EMBY_TICKS_PER_MS = 10_000;
const DEFAULT_TIMEOUT_MS = 12_000;
const CLIENT_NAME = 'Orvex';
const CLIENT_DEVICE = 'iOS';
const CLIENT_DEVICE_ID = 'orvex-rn-ios';
const CLIENT_VERSION = '1.0.0';

export type MediaServerFailureKind =
  | 'cancelled'
  | 'timeout'
  | 'unauthorized'
  | 'notFound'
  | 'invalidResponse'
  | 'unavailable'
  | 'network';

export class MediaServerApiError extends Error {
  constructor(
    message: string,
    readonly kind: MediaServerFailureKind,
    readonly statusCode?: number,
  ) {
    super(message);
    this.name = 'MediaServerApiError';
  }
}

export type EmbyJellyfinClientOptions = {
  fetcher?: typeof fetch;
  timeoutMs?: number;
};

type RequestOptions = {
  method?: 'GET' | 'POST';
  token?: string;
  body?: unknown;
  signal?: AbortSignal;
};

export function msToEmbyTicks(ms: number): number {
  if (!Number.isFinite(ms) || ms <= 0) return 0;
  return Math.round(ms * EMBY_TICKS_PER_MS);
}

export function embyTicksToMs(ticks: unknown): number {
  if (typeof ticks !== 'number' || !Number.isFinite(ticks) || ticks <= 0) return 0;
  return Math.round(ticks / EMBY_TICKS_PER_MS);
}

function asRecord(value: unknown): Record<string, unknown> | null {
  return value && typeof value === 'object' && !Array.isArray(value)
    ? (value as Record<string, unknown>)
    : null;
}

function asString(value: unknown): string | undefined {
  return typeof value === 'string' && value.trim() ? value.trim() : undefined;
}

function asNumber(value: unknown): number | undefined {
  return typeof value === 'number' && Number.isFinite(value) ? value : undefined;
}

function buildAuthHeader(token?: string): string {
  const parts = [
    `Client="${CLIENT_NAME}"`,
    `Device="${CLIENT_DEVICE}"`,
    `DeviceId="${CLIENT_DEVICE_ID}"`,
    `Version="${CLIENT_VERSION}"`,
  ];
  if (token) parts.push(`Token="${token}"`);
  return `MediaBrowser ${parts.join(', ')}`;
}

function normalizeSubtitleExtension(codec?: string): string {
  const normalized = (codec ?? '').trim().toLowerCase();
  if (normalized === 'ass' || normalized === 'ssa') return 'ass';
  if (normalized === 'vtt' || normalized === 'webvtt') return 'vtt';
  return 'srt';
}

function buildImageUrl(
  baseUrl: string,
  itemId: string,
  tag?: string,
  imageType: 'Primary' | 'Backdrop' = 'Primary',
  maxWidth = 600,
): string | undefined {
  if (!tag) return undefined;
  return `${baseUrl}/Items/${encodeURIComponent(itemId)}/Images/${imageType}?maxWidth=${maxWidth}&tag=${encodeURIComponent(tag)}&quality=90`;
}

/** Unified REST client for both Emby and Jellyfin media servers. */
export class EmbyJellyfinClient {
  private readonly fetcher: typeof fetch;
  private readonly timeoutMs: number;

  constructor(options: EmbyJellyfinClientOptions = {}) {
    this.fetcher = options.fetcher ?? fetch;
    this.timeoutMs = Math.max(100, options.timeoutMs ?? DEFAULT_TIMEOUT_MS);
  }

  /** Fetch public server metadata without authentication to verify reachability. */
  async getPublicInfo(
    rawBaseUrl: string,
    signal?: AbortSignal,
  ): Promise<{serverName: string; version?: string; serverId?: string; detectedKind?: MediaServerKind}> {
    const baseUrl = this.requireBaseUrl(rawBaseUrl);
    const data = asRecord(await this.requestJson(baseUrl, '/System/Info/Public', {signal}));
    if (!data) {
      throw new MediaServerApiError('服务器返回的公共信息格式无效。', 'invalidResponse');
    }
    const product = asString(data.ProductName)?.toLowerCase() ?? '';
    const detectedKind: MediaServerKind | undefined = product.includes('jellyfin')
      ? 'jellyfin'
      : product.includes('emby')
        ? 'emby'
        : undefined;
    return {
      serverName: asString(data.ServerName) ?? '媒体服务器',
      version: asString(data.Version),
      serverId: asString(data.Id),
      detectedKind,
    };
  }

  /** Exchange username & password for a persistent `AccessToken` without keeping the password. */
  async authenticateByName(
    rawBaseUrl: string,
    username: string,
    password: string,
    signal?: AbortSignal,
  ): Promise<{accessToken: string; userId: string; username: string}> {
    const baseUrl = this.requireBaseUrl(rawBaseUrl);
    const cleanUser = username.trim();
    if (!cleanUser) {
      throw new MediaServerApiError('请输入用户名。', 'invalidResponse');
    }
    const data = asRecord(
      await this.requestJson(baseUrl, '/Users/AuthenticateByName', {
        method: 'POST',
        body: {Username: cleanUser, Pw: password},
        signal,
      }),
    );
    const accessToken = asString(data?.AccessToken);
    const user = asRecord(data?.User);
    const userId = asString(user?.Id);
    if (!accessToken || !userId) {
      throw new MediaServerApiError('登录失败：服务器未返回有效的访问令牌。', 'invalidResponse');
    }
    return {
      accessToken,
      userId,
      username: asString(user?.Name) ?? cleanUser,
    };
  }

  /** Verify an API Key and resolve a target `userId` when not explicitly supplied. */
  async verifyApiKey(
    rawBaseUrl: string,
    apiKey: string,
    preferredUserId?: string,
    signal?: AbortSignal,
  ): Promise<{accessToken: string; userId: string; username?: string}> {
    const baseUrl = this.requireBaseUrl(rawBaseUrl);
    const token = apiKey.trim();
    if (!token) {
      throw new MediaServerApiError('请输入有效的 API Key 或访问令牌。', 'unauthorized');
    }
    if (preferredUserId?.trim()) {
      const user = asRecord(
        await this.requestJson(baseUrl, `/Users/${encodeURIComponent(preferredUserId.trim())}`, {
          token,
          signal,
        }),
      );
      const userId = asString(user?.Id) ?? preferredUserId.trim();
      return {accessToken: token, userId, username: asString(user?.Name)};
    }
    const users = await this.requestJson(baseUrl, '/Users', {token, signal});
    if (!Array.isArray(users) || users.length === 0) {
      throw new MediaServerApiError('已通过鉴权，但未找到可用的媒体库用户。', 'invalidResponse');
    }
    const first = asRecord(users[0]);
    const userId = asString(first?.Id);
    if (!userId) {
      throw new MediaServerApiError('服务器返回的用户列表格式无效。', 'invalidResponse');
    }
    return {accessToken: token, userId, username: asString(first?.Name)};
  }

  /** Fetch user-accessible library views (Movies, TV Shows, Anime, etc.). */
  async getViews(server: MediaServerConfig, signal?: AbortSignal): Promise<RemoteLibraryView[]> {
    const {userId, token} = this.requireCredentials(server);
    const payload = asRecord(
      await this.requestJson(server.baseUrl, `/Users/${encodeURIComponent(userId)}/Views`, {
        token,
        signal,
      }),
    );
    const rawItems = Array.isArray(payload?.Items) ? payload.Items : [];
    const views: RemoteLibraryView[] = [];
    for (const raw of rawItems) {
      const rec = asRecord(raw);
      const id = asString(rec?.Id);
      const name = asString(rec?.Name);
      if (!id || !name) continue;
      views.push({
        id,
        serverId: server.id,
        name,
        collectionType: asString(rec?.CollectionType),
      });
    }
    return views;
  }

  /** Fetch in-progress resume items across the server for the Home "Continue Watching" row. */
  async getResumeItems(
    server: MediaServerConfig,
    limit = 16,
    signal?: AbortSignal,
  ): Promise<RemoteMediaItem[]> {
    const {userId, token} = this.requireCredentials(server);
    const clampedLimit = Math.max(1, Math.min(50, Math.floor(limit)));
    const query =
      `Recursive=true&Limit=${clampedLimit}&MediaTypes=Video` +
      `&Fields=Overview,MediaSources,PrimaryImageAspectRatio&EnableImageTypes=Primary,Backdrop`;
    const payload = asRecord(
      await this.requestJson(
        server.baseUrl,
        `/Users/${encodeURIComponent(userId)}/Items/Resume?${query}`,
        {token, signal},
      ),
    );
    const rawItems = Array.isArray(payload?.Items) ? payload.Items : [];
    return rawItems
      .map(raw => this.parseMediaItem(server, raw))
      .filter((item): item is RemoteMediaItem => item !== null);
  }

  /** Fetch paginated items for a library view or search term. */
  async getLibraryItems(
    server: MediaServerConfig,
    options: {
      parentId?: string;
      searchTerm?: string;
      includeItemTypes?: string;
      startIndex?: number;
      limit?: number;
    } = {},
    signal?: AbortSignal,
  ): Promise<{items: RemoteMediaItem[]; totalRecordCount: number}> {
    const {userId, token} = this.requireCredentials(server);
    const startIndex = Math.max(0, Math.floor(options.startIndex ?? 0));
    const limit = Math.max(1, Math.min(100, Math.floor(options.limit ?? 40)));
    const params = [
      'Recursive=true',
      `StartIndex=${startIndex}`,
      `Limit=${limit}`,
      `IncludeItemTypes=${encodeURIComponent(options.includeItemTypes ?? 'Series,Movie,Video')}`,
      'SortBy=DateCreated,SortName',
      'SortOrder=Descending',
      'Fields=Overview,MediaSources,PrimaryImageAspectRatio',
      'EnableImageTypes=Primary,Backdrop',
    ];
    if (options.parentId) params.push(`ParentId=${encodeURIComponent(options.parentId)}`);
    if (options.searchTerm?.trim()) params.push(`SearchTerm=${encodeURIComponent(options.searchTerm.trim())}`);

    const payload = asRecord(
      await this.requestJson(
        server.baseUrl,
        `/Users/${encodeURIComponent(userId)}/Items?${params.join('&')}`,
        {token, signal},
      ),
    );
    const rawItems = Array.isArray(payload?.Items) ? payload.Items : [];
    const items = rawItems
      .map(raw => this.parseMediaItem(server, raw))
      .filter((item): item is RemoteMediaItem => item !== null);
    const totalRecordCount = asNumber(payload?.TotalRecordCount) ?? items.length;
    return {items, totalRecordCount};
  }

  /** Fetch fresh metadata & playback ticks for a single item right before starting playback. */
  async getItemDetail(
    server: MediaServerConfig,
    itemId: string,
    signal?: AbortSignal,
  ): Promise<RemoteMediaItem> {
    const {userId, token} = this.requireCredentials(server);
    const raw = await this.requestJson(
      server.baseUrl,
      `/Users/${encodeURIComponent(userId)}/Items/${encodeURIComponent(itemId)}`,
      {token, signal},
    );
    const item = this.parseMediaItem(server, raw);
    if (!item) {
      throw new MediaServerApiError('服务器返回的作品详情无效。', 'invalidResponse');
    }
    return item;
  }

  /** Fetch ordered episodes for a remote Series. */
  async getShowEpisodes(
    server: MediaServerConfig,
    seriesId: string,
    signal?: AbortSignal,
  ): Promise<RemoteMediaItem[]> {
    const {userId, token} = this.requireCredentials(server);
    const query =
      `UserId=${encodeURIComponent(userId)}&Fields=Overview,MediaSources&EnableImageTypes=Primary,Backdrop`;
    const payload = asRecord(
      await this.requestJson(
        server.baseUrl,
        `/Shows/${encodeURIComponent(seriesId)}/Episodes?${query}`,
        {token, signal},
      ),
    );
    const rawItems = Array.isArray(payload?.Items) ? payload.Items : [];
    return rawItems
      .map(raw => this.parseMediaItem(server, raw))
      .filter((item): item is RemoteMediaItem => item !== null);
  }

  async reportPlaybackStart(
    server: MediaServerConfig,
    payload: RemotePlaybackProgressPayload,
    signal?: AbortSignal,
  ): Promise<void> {
    await this.postPlaybackSession(server, '/Sessions/Playing', payload, signal);
  }

  async reportPlaybackProgress(
    server: MediaServerConfig,
    payload: RemotePlaybackProgressPayload,
    signal?: AbortSignal,
  ): Promise<void> {
    await this.postPlaybackSession(server, '/Sessions/Playing/Progress', payload, signal);
  }

  async reportPlaybackStopped(
    server: MediaServerConfig,
    payload: RemotePlaybackProgressPayload,
    signal?: AbortSignal,
  ): Promise<void> {
    await this.postPlaybackSession(server, '/Sessions/Playing/Stopped', payload, signal);
  }

  buildDirectStreamUrl(server: MediaServerConfig, itemId: string, mediaSourceId?: string): string {
    const {token} = this.requireCredentials(server);
    const params = ['Static=true', `api_key=${encodeURIComponent(token)}`];
    if (mediaSourceId) params.push(`MediaSourceId=${encodeURIComponent(mediaSourceId)}`);
    return `${server.baseUrl}/Videos/${encodeURIComponent(itemId)}/stream?${params.join('&')}`;
  }

  private async postPlaybackSession(
    server: MediaServerConfig,
    endpoint: string,
    payload: RemotePlaybackProgressPayload,
    signal?: AbortSignal,
  ): Promise<void> {
    const {token} = this.requireCredentials(server);
    await this.requestJson(server.baseUrl, endpoint, {
      method: 'POST',
      token,
      signal,
      body: {
        ItemId: payload.itemId,
        ...(payload.mediaSourceId ? {MediaSourceId: payload.mediaSourceId} : {}),
        PlaySessionId: payload.playSessionId,
        PositionTicks: msToEmbyTicks(payload.positionMs),
        IsPaused: payload.isPaused,
        PlayMethod: 'DirectPlay',
      },
    });
  }

  private parseMediaItem(server: MediaServerConfig, raw: unknown): RemoteMediaItem | null {
    const rec = asRecord(raw);
    const itemId = asString(rec?.Id);
    const name = asString(rec?.Name);
    const rawType = asString(rec?.Type);
    if (!itemId || !name) return null;

    const itemType: RemoteMediaItemType =
      rawType === 'Series' || rawType === 'Movie' || rawType === 'Episode' ? rawType : 'Video';
    const userData = asRecord(rec?.UserData);
    const durationMs = embyTicksToMs(rec?.RunTimeTicks);
    const positionMs = embyTicksToMs(userData?.PlaybackPositionTicks);
    const played = userData?.Played === true;
    const lastPlayedRaw = asString(userData?.LastPlayedDate);
    const lastPlayedMs = lastPlayedRaw ? Date.parse(lastPlayedRaw) : NaN;

    const imageTags = asRecord(rec?.ImageTags);
    const primaryTag = asString(imageTags?.Primary);
    const backdropTags = Array.isArray(rec?.BackdropImageTags) ? rec.BackdropImageTags : [];
    const backdropTag = asString(backdropTags[0]);
    const seriesId = asString(rec?.SeriesId);
    const seriesPrimaryTag = asString(rec?.SeriesPrimaryImageTag);

    const posterUrl = primaryTag
      ? buildImageUrl(server.baseUrl, itemId, primaryTag, 'Primary', 600)
      : seriesId && seriesPrimaryTag
        ? buildImageUrl(server.baseUrl, seriesId, seriesPrimaryTag, 'Primary', 600)
        : undefined;
    const backdropUrl = backdropTag
      ? buildImageUrl(server.baseUrl, itemId, backdropTag, 'Backdrop', 1280)
      : undefined;

    const mediaSources = Array.isArray(rec?.MediaSources) ? rec.MediaSources : [];
    const primarySource = asRecord(mediaSources[0]);
    const mediaSourceId = asString(primarySource?.Id) ?? (itemType !== 'Series' ? itemId : undefined);
    const {audioStreams, subtitleStreams} = this.parseStreams(server, itemId, primarySource);

    const directStreamUrl =
      itemType !== 'Series' && server.accessToken
        ? this.buildDirectStreamUrl(server, itemId, mediaSourceId)
        : undefined;

    return {
      compositeId: formatRemoteCompositeId(server.kind, server.id, itemId),
      serverId: server.id,
      kind: server.kind,
      serverName: server.name,
      itemId,
      itemType,
      name,
      originalTitle: asString(rec?.OriginalTitle),
      overview: asString(rec?.Overview),
      productionYear: asNumber(rec?.ProductionYear),
      communityRating: asNumber(rec?.CommunityRating),
      seriesId,
      seriesName: asString(rec?.SeriesName),
      seasonId: asString(rec?.SeasonId),
      seasonNumber: asNumber(rec?.ParentIndexNumber),
      episodeNumber: asNumber(rec?.IndexNumber),
      durationMs,
      positionMs,
      played,
      ...(Number.isFinite(lastPlayedMs) ? {lastPlayedAtMs: lastPlayedMs} : {}),
      ...(posterUrl ? {posterUrl} : {}),
      ...(backdropUrl ? {backdropUrl} : {}),
      ...(mediaSourceId ? {mediaSourceId} : {}),
      ...(directStreamUrl ? {directStreamUrl} : {}),
      audioStreams,
      subtitleStreams,
    };
  }

  private parseStreams(
    server: MediaServerConfig,
    itemId: string,
    primarySource: Record<string, unknown> | null,
  ): {audioStreams: RemoteAudioStream[]; subtitleStreams: RemoteSubtitleStream[]} {
    const rawStreams = Array.isArray(primarySource?.MediaStreams) ? primarySource.MediaStreams : [];
    const mediaSourceId = asString(primarySource?.Id) ?? itemId;
    const audioStreams: RemoteAudioStream[] = [];
    const subtitleStreams: RemoteSubtitleStream[] = [];

    for (const raw of rawStreams) {
      const stream = asRecord(raw);
      const type = asString(stream?.Type);
      const index = asNumber(stream?.Index);
      if (index === undefined) continue;
      const language = asString(stream?.Language);
      const displayTitle =
        asString(stream?.DisplayTitle) ?? asString(stream?.Title) ?? language ?? `轨道 ${index}`;
      const codec = asString(stream?.Codec);
      const isDefault = stream?.IsDefault === true;

      if (type === 'Audio') {
        audioStreams.push({index, language, displayTitle, codec, isDefault});
      } else if (type === 'Subtitle') {
        const isExternal = stream?.IsExternal === true;
        const isText = stream?.IsTextSubtitleStream !== false;
        const rawDeliveryUrl = asString(stream?.DeliveryUrl);
        let deliveryUrl: string | undefined;
        if (isText && server.accessToken) {
          if (rawDeliveryUrl && /^https?:\/\//i.test(rawDeliveryUrl)) {
            deliveryUrl = rawDeliveryUrl;
          } else if (rawDeliveryUrl && rawDeliveryUrl.startsWith('/')) {
            const sep = rawDeliveryUrl.includes('?') ? '&' : '?';
            deliveryUrl = `${server.baseUrl}${rawDeliveryUrl}${rawDeliveryUrl.includes('api_key=') ? '' : `${sep}api_key=${encodeURIComponent(server.accessToken)}`}`;
          } else if (isExternal) {
            const ext = normalizeSubtitleExtension(codec);
            deliveryUrl = `${server.baseUrl}/Videos/${encodeURIComponent(itemId)}/${encodeURIComponent(mediaSourceId)}/Subtitles/${index}/Stream.${ext}?api_key=${encodeURIComponent(server.accessToken)}`;
          }
        }
        subtitleStreams.push({
          index,
          language,
          displayTitle,
          codec,
          isExternal,
          isDefault,
          ...(deliveryUrl ? {deliveryUrl} : {}),
        });
      }
    }
    return {audioStreams, subtitleStreams};
  }

  private requireBaseUrl(rawBaseUrl: string): string {
    const normalized = normalizeMediaServerBaseUrl(rawBaseUrl);
    if (!normalized) {
      throw new MediaServerApiError('请输入有效的 http:// 或 https:// 服务器地址。', 'invalidResponse');
    }
    return normalized;
  }

  private requireCredentials(server: MediaServerConfig): {userId: string; token: string} {
    const token = server.accessToken?.trim();
    const userId = server.userId?.trim();
    if (!token || !userId) {
      throw new MediaServerApiError('服务器未登录或凭据已失效，请重新认证。', 'unauthorized', 401);
    }
    return {userId, token};
  }

  private async requestJson(
    baseUrl: string,
    path: string,
    options: RequestOptions = {},
  ): Promise<unknown> {
    const controller = new AbortController();
    let timedOut = false;
    const timer = setTimeout(() => {
      timedOut = true;
      controller.abort();
    }, this.timeoutMs);

    const onCallerAbort = () => controller.abort();
    if (options.signal?.aborted) {
      clearTimeout(timer);
      throw new MediaServerApiError('请求已取消。', 'cancelled');
    }
    options.signal?.addEventListener('abort', onCallerAbort, {once: true});

    try {
      const headers: Record<string, string> = {
        Accept: 'application/json',
        'X-Emby-Authorization': buildAuthHeader(options.token),
        Authorization: buildAuthHeader(options.token),
      };
      if (options.token) {
        headers['X-Emby-Token'] = options.token;
      }
      if (options.body !== undefined) {
        headers['Content-Type'] = 'application/json';
      }

      const response = await this.fetcher(`${baseUrl}${path}`, {
        method: options.method ?? 'GET',
        headers,
        signal: controller.signal,
        ...(options.body !== undefined ? {body: JSON.stringify(options.body)} : {}),
      });

      if (response.status === 401 || response.status === 403) {
        throw new MediaServerApiError('服务器认证已失效，请重新登录。', 'unauthorized', response.status);
      }
      if (response.status === 404) {
        throw new MediaServerApiError('媒体条目或接口不存在。', 'notFound', 404);
      }
      if (!response.ok) {
        throw new MediaServerApiError(
          `服务器返回异常状态 (${response.status})。`,
          'unavailable',
          response.status,
        );
      }
      if (response.status === 204) return null;
      const text = await response.text();
      if (!text.trim()) return null;
      try {
        return JSON.parse(text);
      } catch {
        throw new MediaServerApiError('服务器响应不是有效的 JSON。', 'invalidResponse');
      }
    } catch (error) {
      if (error instanceof MediaServerApiError) throw error;
      if (timedOut) throw new MediaServerApiError('连接服务器超时，请检查网络或地址。', 'timeout');
      if (options.signal?.aborted) throw new MediaServerApiError('请求已取消。', 'cancelled');
      throw new MediaServerApiError(
        error instanceof Error ? error.message : '无法连接到媒体服务器。',
        'network',
      );
    } finally {
      clearTimeout(timer);
      options.signal?.removeEventListener('abort', onCallerAbort);
    }
  }
}
