import {
  parseAnimeEpisode,
  parseAnimeSubject,
  type AnimeEpisode,
  type AnimeSubject,
} from './animeModels';

const API_BASE = 'https://api.bgm.tv';
export const BANGUMI_USER_AGENT = 'OrvexRN/1.0 (iOS; dev.orvex.orvex.rn)';
const REQUEST_TIMEOUT_MS = 12_000;
const MIN_REQUEST_INTERVAL_MS = 600;

export type BangumiPage<T> = {
  total: number | null;
  limit: number;
  offset: number;
  data: T[];
};

export type BangumiFailureKind =
  | 'cancelled'
  | 'timeout'
  | 'rateLimited'
  | 'authorization'
  | 'notFound'
  | 'invalidResponse'
  | 'unavailable'
  | 'network';

export class BangumiApiError extends Error {
  constructor(
    message: string,
    readonly kind: BangumiFailureKind,
    readonly retryAfterMs?: number,
  ) {
    super(message);
    this.name = 'BangumiApiError';
  }
}

export type BangumiClientOptions = {
  baseUrl?: string;
  /** Override only if the app identity/version changes; never include media/user data. */
  userAgent?: string;
  fetcher?: typeof fetch;
  minimumRequestIntervalMs?: number;
  timeoutMs?: number;
};

type RequestOptions = {signal?: AbortSignal};

/** Read-only v0 client. Pagination is explicit; callers own page limits and cancellation. */
export class BangumiClient {
  private readonly baseUrl: string;
  private readonly fetcher: typeof fetch;
  private readonly minInterval: number;
  private readonly timeout: number;
  private lastRequestAt = 0;
  private requestQueue: Promise<void> = Promise.resolve();
  private cooldownUntil = 0;
  private readonly userAgent: string;

  constructor(options: BangumiClientOptions) {
    this.baseUrl = (options.baseUrl ?? API_BASE).replace(/\/$/, '');
    let parsedBaseUrl: URL;
    try {
      parsedBaseUrl = new URL(this.baseUrl);
    } catch {
      throw new TypeError('Bangumi API base URL must be a valid HTTPS URL.');
    }
    if (parsedBaseUrl.protocol !== 'https:') {
      throw new TypeError('Bangumi API base URL must use HTTPS.');
    }
    this.userAgent = options.userAgent ?? BANGUMI_USER_AGENT;
    if (!this.userAgent.trim() || /[\r\n]/.test(this.userAgent)) {
      throw new TypeError('A non-empty, single-line Bangumi User-Agent is required.');
    }
    this.fetcher = options.fetcher ?? fetch;
    this.minInterval = Math.max(0, options.minimumRequestIntervalMs ?? MIN_REQUEST_INTERVAL_MS);
    this.timeout = Math.max(1, options.timeoutMs ?? REQUEST_TIMEOUT_MS);
  }

  async searchSubjects(
    keyword: string,
    page: {limit?: number; offset?: number} = {},
    options: RequestOptions = {},
  ): Promise<BangumiPage<AnimeSubject>> {
    const query = keyword.trim();
    if (query.length < 2) return {total: 0, limit: 0, offset: 0, data: []};
    const limit = boundedInteger(page.limit ?? 10, 1, 20);
    const offset = boundedInteger(page.offset ?? 0, 0, 100_000);
    const value = await this.request(`/v0/search/subjects?limit=${limit}&offset=${offset}`, {
      method: 'POST',
      signal: options.signal,
      body: JSON.stringify({keyword: query, sort: 'match', filter: {type: [2]}}),
    });
    return parsePage(value, parseAnimeSubject, limit, offset, item => item.type === 2);
  }

  async getSubject(subjectId: number, options: RequestOptions = {}): Promise<AnimeSubject> {
    const id = requirePositiveId(subjectId, 'subject');
    const subject = parseAnimeSubject(await this.request(`/v0/subjects/${id}`, options));
    if (!subject || subject.id !== id || subject.type !== 2) {
      throw new BangumiApiError('Bangumi 返回的作品资料无效。', 'invalidResponse');
    }
    return subject;
  }

  async getEpisodes(
    subjectId: number,
    page: {limit?: number; offset?: number} = {},
    options: RequestOptions = {},
  ): Promise<BangumiPage<AnimeEpisode>> {
    const id = requirePositiveId(subjectId, 'subject');
    const limit = boundedInteger(page.limit ?? 100, 1, 200);
    const offset = boundedInteger(page.offset ?? 0, 0, 100_000);
    const value = await this.request(
      `/v0/episodes?subject_id=${id}&type=0&limit=${limit}&offset=${offset}`,
      options,
    );
    return parsePage(value, parseAnimeEpisode, limit, offset, episode => episode.subjectId === id && episode.type === 0);
  }

  private request(path: string, init: RequestInit & {signal?: AbortSignal; body?: string} = {}): Promise<unknown> {
    const run = this.requestQueue.catch(() => undefined).then(async () => {
      await this.throttle(init.signal);
      const now = Date.now();
      if (now < this.cooldownUntil) {
        throw new BangumiApiError(
          'Bangumi 正在限流，请稍后重试。', 'rateLimited', this.cooldownUntil - now,
        );
      }
      return this.fetchJson(path, init);
    });
    this.requestQueue = run.then(() => undefined, () => undefined);
    return run;
  }

  private async throttle(signal?: AbortSignal): Promise<void> {
    if (signal?.aborted) throw cancelledError();
    const wait = Math.max(0, this.minInterval - (Date.now() - this.lastRequestAt));
    if (wait > 0) await waitFor(wait, signal);
    if (signal?.aborted) throw cancelledError();
    this.lastRequestAt = Date.now();
  }

  private async fetchJson(path: string, init: RequestInit & {signal?: AbortSignal; body?: string}): Promise<unknown> {
    const controller = new AbortController();
    let timedOut = false;
    const abortFromCaller = () => controller.abort();
    if (init.signal?.aborted) throw cancelledError();
    init.signal?.addEventListener('abort', abortFromCaller, {once: true});
    const timer = setTimeout(() => {
      timedOut = true;
      controller.abort();
    }, this.timeout);
    try {
      const response = await this.fetcher(`${this.baseUrl}${path}`, {
        method: init.method ?? 'GET',
        headers: {
          Accept: 'application/json',
          'Content-Type': 'application/json',
          'User-Agent': this.userAgent,
        },
        ...(init.body ? {body: init.body} : {}),
        signal: controller.signal,
      });
      if (response.status === 429) {
        const retryMs = parseRetryAfter(response.headers.get('Retry-After'));
        this.cooldownUntil = Date.now() + retryMs;
        throw new BangumiApiError('Bangumi 正在限流，请稍后重试。', 'rateLimited', retryMs);
      }
      if (response.status === 401 || response.status === 403) {
        throw new BangumiApiError(`Bangumi 拒绝访问（${response.status}）。`, 'authorization');
      }
      if (response.status === 404) throw new BangumiApiError('Bangumi 条目不存在。', 'notFound');
      if (!response.ok) {
        throw new BangumiApiError(`Bangumi 服务暂不可用（${response.status}）。`, 'unavailable');
      }
      try {
        return await response.json() as unknown;
      } catch {
        throw new BangumiApiError('Bangumi 返回内容不是有效 JSON。', 'invalidResponse');
      }
    } catch (error) {
      if (error instanceof BangumiApiError) throw error;
      if (init.signal?.aborted) throw cancelledError();
      if (timedOut) throw new BangumiApiError('Bangumi 请求超时。', 'timeout');
      throw new BangumiApiError('无法连接 Bangumi。', 'network');
    } finally {
      clearTimeout(timer);
      init.signal?.removeEventListener('abort', abortFromCaller);
    }
  }
}

function parsePage<T>(
  value: unknown,
  parseItem: (value: unknown) => T | null,
  requestedLimit: number,
  requestedOffset: number,
  accept: (value: T) => boolean,
): BangumiPage<T> {
  if (!isObject(value) || !Array.isArray(value.data)) {
    throw new BangumiApiError('Bangumi 分页响应格式无效。', 'invalidResponse');
  }
  const total = numberField(value.total);
  const limit = numberField(value.limit) ?? requestedLimit;
  const offset = numberField(value.offset) ?? requestedOffset;
  if ((total !== null && total < 0) || limit < 0 || offset < 0) {
    throw new BangumiApiError('Bangumi 分页信息无效。', 'invalidResponse');
  }
  const data: T[] = [];
  for (const row of value.data) {
    const item = parseItem(row);
    if (item !== null && accept(item)) data.push(item);
  }
  return {total, limit, offset, data};
}

function isObject(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}
function numberField(value: unknown): number | null {
  return typeof value === 'number' && Number.isSafeInteger(value) ? value : null;
}
function boundedInteger(value: number, min: number, max: number): number {
  if (!Number.isFinite(value)) return min;
  return Math.min(max, Math.max(min, Math.floor(value)));
}
function requirePositiveId(value: number, kind: string): number {
  if (!Number.isSafeInteger(value) || value <= 0) {
    throw new BangumiApiError(`Bangumi ${kind} ID 无效。`, 'invalidResponse');
  }
  return value;
}
function parseRetryAfter(value: string | null): number {
  if (value === null) return 60_000;
  const seconds = Number(value);
  if (Number.isFinite(seconds) && seconds >= 0) return Math.min(seconds * 1000, 24 * 60 * 60 * 1000);
  const date = Date.parse(value);
  return Number.isFinite(date) ? Math.max(0, Math.min(date - Date.now(), 24 * 60 * 60 * 1000)) : 60_000;
}
function cancelledError(): BangumiApiError {
  return new BangumiApiError('Bangumi 请求已取消。', 'cancelled');
}
function waitFor(ms: number, signal?: AbortSignal): Promise<void> {
  return new Promise((resolve, reject) => {
    const timer = setTimeout(done, ms);
    function done() {
      signal?.removeEventListener('abort', abort);
      resolve();
    }
    function abort() {
      clearTimeout(timer);
      signal?.removeEventListener('abort', abort);
      reject(cancelledError());
    }
    signal?.addEventListener('abort', abort, {once: true});
  });
}
