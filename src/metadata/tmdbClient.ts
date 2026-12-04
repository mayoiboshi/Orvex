import {normalizedAnimeTitle} from '../media/animeFilename';
import {
  DEFAULT_TMDB_API_BASE_URL,
  DEFAULT_TMDB_IMAGE_BASE_URL,
  validateHttpsBaseUrl,
} from './metadataProviderStore';
import {
  buildTmdbImageUrl,
  type TmdbCastMember,
  type TmdbEpisodeDetail,
  type TmdbSearchResult,
  type TmdbSeasonSummary,
  type TmdbWorkEnrichment,
} from './tmdbModels';

const DEFAULT_TIMEOUT_MS = 12_000;

export type TmdbFailureKind =
  | 'missingCredentials'
  | 'cancelled'
  | 'timeout'
  | 'authorization'
  | 'rateLimited'
  | 'notFound'
  | 'invalidResponse'
  | 'unavailable'
  | 'network';

export class TmdbApiError extends Error {
  constructor(
    message: string,
    readonly kind: TmdbFailureKind,
  ) {
    super(message);
    this.name = 'TmdbApiError';
  }
}

export type TmdbClientOptions = {
  apiKey: string;
  baseUrl?: string;
  imageBaseUrl?: string;
  fetcher?: typeof fetch;
  timeoutMs?: number;
};

type RequestOptions = {
  language?: string;
  signal?: AbortSignal;
};

function isBearerToken(apiKey: string): boolean {
  const trimmed = apiKey.trim();
  return trimmed.split('.').length === 3 || trimmed.length > 40;
}

function asObject(value: unknown): Record<string, unknown> | null {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
    ? value as Record<string, unknown>
    : null;
}

function asString(value: unknown, max = 5000): string {
  return typeof value === 'string' ? value.trim().slice(0, max) : '';
}

function asPositiveInt(value: unknown): number | null {
  return typeof value === 'number' && Number.isSafeInteger(value) && value > 0 ? value : null;
}

function asNonNegativeInt(value: unknown): number | null {
  return typeof value === 'number' && Number.isSafeInteger(value) && value >= 0 ? value : null;
}

function asFiniteNumber(value: unknown): number | null {
  return typeof value === 'number' && Number.isFinite(value) ? value : null;
}

function cancelledError(): TmdbApiError {
  return new TmdbApiError('已取消 TMDB 请求。', 'cancelled');
}

function normalizeScore(value: unknown): number | null {
  const raw = asFiniteNumber(value);
  if (raw === null || raw <= 0 || raw > 10) return null;
  return Number(raw.toFixed(1));
}

function pickClearlogoUrl(imagesRaw: unknown, imageBaseUrl: string): string | null {
  const images = asObject(imagesRaw);
  if (!images || !Array.isArray(images.logos)) return null;
  type LogoCandidate = {
    url: string;
    langRank: number;
    voteAverage: number;
    voteCount: number;
  };
  const candidates: LogoCandidate[] = [];
  for (const item of images.logos) {
    const row = asObject(item);
    if (!row) continue;
    const filePath = asString(row.file_path, 500);
    // React Native <Image> does not support .svg assets natively.
    if (!filePath || filePath.toLowerCase().endsWith('.svg')) continue;
    const url = buildTmdbImageUrl(filePath, 'w500', imageBaseUrl);
    if (!url) continue;
    const iso = row.iso_639_1 === null ? null : asString(row.iso_639_1, 10).toLowerCase();
    const langRank = iso === 'zh' ? 0 : iso === 'en' ? 1 : iso === null ? 2 : 3;
    if (langRank === 3) continue;
    candidates.push({
      url,
      langRank,
      voteAverage: asFiniteNumber(row.vote_average) ?? 0,
      voteCount: asFiniteNumber(row.vote_count) ?? 0,
    });
  }
  candidates.sort(
    (left, right) =>
      left.langRank - right.langRank ||
      right.voteAverage - left.voteAverage ||
      right.voteCount - left.voteCount,
  );
  return candidates[0]?.url ?? null;
}

function pickContentRating(ratingsRaw: unknown): string {
  const container = asObject(ratingsRaw);
  if (!container || !Array.isArray(container.results)) return '';
  const entries = container.results
    .map(asObject)
    .filter((row): row is Record<string, unknown> => row !== null)
    .map(row => ({
      country: asString(row.iso_3166_1, 8).toUpperCase(),
      rating: asString(row.rating, 32),
    }))
    .filter(entry => entry.rating.length > 0);
  const preferred =
    entries.find(entry => entry.country === 'US') ??
    entries.find(entry => entry.country === 'JP') ??
    entries[0];
  return preferred?.rating ?? '';
}

function pickMovieContentRating(releaseDatesRaw: unknown): string {
  const container = asObject(releaseDatesRaw);
  if (!container || !Array.isArray(container.results)) return '';
  const entries: Array<{country: string; rating: string}> = [];
  for (const item of container.results) {
    const row = asObject(item);
    if (!row || !Array.isArray(row.release_dates)) continue;
    const country = asString(row.iso_3166_1, 8).toUpperCase();
    for (const rel of row.release_dates) {
      const relObj = asObject(rel);
      const cert = asString(relObj?.certification, 32);
      if (cert) {
        entries.push({country, rating: cert});
        break;
      }
    }
  }
  const preferred =
    entries.find(entry => entry.country === 'US') ??
    entries.find(entry => entry.country === 'JP') ??
    entries[0];
  return preferred?.rating ?? '';
}

function extractCast(raw: Record<string, unknown>, imageBaseUrl: string): TmdbCastMember[] {
  const aggregate = asObject(raw.aggregate_credits);
  const regular = asObject(raw.credits);
  const list = Array.isArray(aggregate?.cast)
    ? aggregate.cast
    : Array.isArray(regular?.cast)
      ? regular.cast
      : [];
  const members: TmdbCastMember[] = [];
  const seen = new Set<number>();
  for (const item of list) {
    const row = asObject(item);
    if (!row) continue;
    const id = asPositiveInt(row.id);
    const name = asString(row.name, 200);
    if (id === null || !name || seen.has(id)) continue;
    seen.add(id);
    let character = asString(row.character, 200);
    if (!character && Array.isArray(row.roles)) {
      const firstRole = asObject(row.roles[0]);
      if (firstRole) character = asString(firstRole.character, 200);
    }
    members.push({
      id,
      name,
      character,
      profileUrl: buildTmdbImageUrl(row.profile_path, 'w300', imageBaseUrl),
    });
    if (members.length >= 16) break;
  }
  return members;
}

export class TmdbClient {
  private readonly apiKey: string;
  private readonly baseUrl: string;
  private readonly imageBaseUrl: string;
  private readonly fetcher: typeof fetch;
  private readonly timeoutMs: number;

  constructor(options: TmdbClientOptions) {
    this.apiKey = options.apiKey.replace(/[\r\n]/g, '').trim();
    this.baseUrl = validateHttpsBaseUrl(options.baseUrl ?? '', DEFAULT_TMDB_API_BASE_URL);
    this.imageBaseUrl = validateHttpsBaseUrl(options.imageBaseUrl ?? '', DEFAULT_TMDB_IMAGE_BASE_URL);
    this.fetcher = options.fetcher ?? fetch;
    this.timeoutMs = Math.max(1, options.timeoutMs ?? DEFAULT_TIMEOUT_MS);
  }

  async verifyCredentials(options: {signal?: AbortSignal} = {}): Promise<{ok: true}> {
    await this.requestJson('/3/configuration', {}, options.signal);
    return {ok: true};
  }

  async searchTv(
    query: string,
    options: RequestOptions & {year?: number} = {},
  ): Promise<TmdbSearchResult[]> {
    const trimmed = query.trim();
    if (!trimmed) return [];
    const params: Record<string, string> = {
      query: trimmed,
      language: options.language ?? 'zh-CN',
      include_adult: 'false',
    };
    if (options.year !== undefined && Number.isSafeInteger(options.year) && options.year > 1900) {
      params.first_air_date_year = String(options.year);
    }
    const raw = await this.requestJson('/3/search/tv', params, options.signal);
    const obj = asObject(raw);
    if (!obj || !Array.isArray(obj.results)) {
      throw new TmdbApiError('TMDB 搜索响应格式无效。', 'invalidResponse');
    }
    const items: TmdbSearchResult[] = [];
    for (const rowRaw of obj.results) {
      const row = asObject(rowRaw);
      if (!row) continue;
      const id = asPositiveInt(row.id);
      const name = asString(row.name, 500);
      if (id === null || !name) continue;
      const countries = Array.isArray(row.origin_country)
        ? row.origin_country.filter((c): c is string => typeof c === 'string' && c.trim().length > 0)
        : [];
      items.push({
        id,
        mediaType: 'tv',
        name,
        originalName: asString(row.original_name, 500),
        firstAirDate: asString(row.first_air_date, 32),
        overview: asString(row.overview, 2000),
        posterUrl: buildTmdbImageUrl(row.poster_path, 'w500', this.imageBaseUrl),
        backdropUrl: buildTmdbImageUrl(row.backdrop_path, 'w780', this.imageBaseUrl),
        voteAverage: normalizeScore(row.vote_average),
        originCountries: countries,
      });
    }
    return items;
  }

  async getTvDetail(
    tmdbId: number,
    options: RequestOptions = {},
  ): Promise<TmdbWorkEnrichment> {
    if (!Number.isSafeInteger(tmdbId) || tmdbId <= 0) {
      throw new TmdbApiError('TMDB 作品 ID 无效。', 'invalidResponse');
    }
    const raw = await this.requestJson(
      `/3/tv/${tmdbId}`,
      {
        language: options.language ?? 'zh-CN',
        append_to_response: 'images,content_ratings,aggregate_credits,credits,external_ids',
        include_image_language: 'zh,en,null',
      },
      options.signal,
    );
    const obj = asObject(raw);
    if (!obj || asPositiveInt(obj.id) !== tmdbId) {
      throw new TmdbApiError('TMDB 返回的剧集详情无效。', 'invalidResponse');
    }
    const title = asString(obj.name, 500) || asString(obj.original_name, 500);
    if (!title) {
      throw new TmdbApiError('TMDB 剧集缺少标题字段。', 'invalidResponse');
    }
    const genres = Array.isArray(obj.genres)
      ? obj.genres
          .map(asObject)
          .filter((row): row is Record<string, unknown> => row !== null)
          .map(row => asString(row.name, 64))
          .filter(Boolean)
      : [];
    const originCountries = Array.isArray(obj.origin_country)
      ? obj.origin_country.filter((c): c is string => typeof c === 'string' && c.trim().length > 0)
      : [];
    const runtimes = Array.isArray(obj.episode_run_time)
      ? obj.episode_run_time.map(asPositiveInt).filter((v): v is number => v !== null)
      : [];
    const seasons: TmdbSeasonSummary[] = Array.isArray(obj.seasons)
      ? obj.seasons
          .map(asObject)
          .filter((row): row is Record<string, unknown> => row !== null)
          .map(row => ({
            seasonNumber: asNonNegativeInt(row.season_number) ?? 0,
            name: asString(row.name, 200),
            episodeCount: asNonNegativeInt(row.episode_count) ?? 0,
            airDate: asString(row.air_date, 32),
            posterUrl: buildTmdbImageUrl(row.poster_path, 'w500', this.imageBaseUrl),
          }))
      : [];
    const externalIds = asObject(obj.external_ids);
    const imdbRaw = asString(externalIds?.imdb_id, 32);
    const imdbId = /^tt\d+$/.test(imdbRaw) ? imdbRaw : null;
    const score = normalizeScore(obj.vote_average);
    const voteCount = asNonNegativeInt(obj.vote_count) ?? undefined;
    const nowMs = Date.now();

    return {
      tmdbId,
      mediaType: 'tv',
      title,
      originalTitle: asString(obj.original_name, 500),
      overview: asString(obj.overview, 5000),
      firstAirDate: asString(obj.first_air_date, 32),
      originCountries,
      genres,
      contentRating: pickContentRating(obj.content_ratings),
      totalEpisodes: asPositiveInt(obj.number_of_episodes),
      episodeRuntimeMinutes: runtimes[0] ?? null,
      posterUrl: buildTmdbImageUrl(obj.poster_path, 'w500', this.imageBaseUrl),
      backdropUrl: buildTmdbImageUrl(obj.backdrop_path, 'w1280', this.imageBaseUrl),
      clearlogoUrl: pickClearlogoUrl(obj.images, this.imageBaseUrl),
      imdbId,
      seasons,
      episodesBySeason: {},
      cast: extractCast(obj, this.imageBaseUrl),
      ratings: {
        ...(score !== null ? {tmdb: {score, ...(voteCount !== undefined ? {voteCount} : {})}} : {}),
        fetchedAtMs: nowMs,
      },
      fetchedAtMs: nowMs,
    };
  }

  async searchMovie(
    query: string,
    options: RequestOptions & {year?: number} = {},
  ): Promise<TmdbSearchResult[]> {
    const trimmed = query.trim();
    if (!trimmed) return [];
    const params: Record<string, string> = {
      query: trimmed,
      language: options.language ?? 'zh-CN',
      include_adult: 'false',
    };
    if (options.year !== undefined && Number.isSafeInteger(options.year) && options.year > 1900) {
      params.primary_release_year = String(options.year);
    }
    const raw = await this.requestJson('/3/search/movie', params, options.signal);
    const obj = asObject(raw);
    if (!obj || !Array.isArray(obj.results)) {
      throw new TmdbApiError('TMDB 电影搜索响应格式无效。', 'invalidResponse');
    }
    const items: TmdbSearchResult[] = [];
    for (const rowRaw of obj.results) {
      const row = asObject(rowRaw);
      if (!row) continue;
      const id = asPositiveInt(row.id);
      const title = asString(row.title, 500);
      if (id === null || !title) continue;
      const originalLanguage = asString(row.original_language, 16).toLowerCase();
      items.push({
        id,
        mediaType: 'movie',
        name: title,
        originalName: asString(row.original_title, 500),
        firstAirDate: asString(row.release_date, 32),
        overview: asString(row.overview, 2000),
        posterUrl: buildTmdbImageUrl(row.poster_path, 'w500', this.imageBaseUrl),
        backdropUrl: buildTmdbImageUrl(row.backdrop_path, 'w780', this.imageBaseUrl),
        voteAverage: normalizeScore(row.vote_average),
        originCountries: originalLanguage === 'ja' ? ['JP'] : [],
      });
    }
    return items;
  }

  async getMovieDetail(
    tmdbId: number,
    options: RequestOptions = {},
  ): Promise<TmdbWorkEnrichment> {
    if (!Number.isSafeInteger(tmdbId) || tmdbId <= 0) {
      throw new TmdbApiError('TMDB 电影 ID 无效。', 'invalidResponse');
    }
    const raw = await this.requestJson(
      `/3/movie/${tmdbId}`,
      {
        language: options.language ?? 'zh-CN',
        append_to_response: 'images,release_dates,credits,external_ids',
        include_image_language: 'zh,ja,en,null',
      },
      options.signal,
    );
    const obj = asObject(raw);
    if (!obj || asPositiveInt(obj.id) !== tmdbId) {
      throw new TmdbApiError('TMDB 返回的电影详情无效。', 'invalidResponse');
    }
    const title = asString(obj.title, 500) || asString(obj.original_title, 500);
    if (!title) {
      throw new TmdbApiError('TMDB 电影缺少标题字段。', 'invalidResponse');
    }
    const genres = Array.isArray(obj.genres)
      ? obj.genres
          .map(asObject)
          .filter((row): row is Record<string, unknown> => row !== null)
          .map(row => asString(row.name, 64))
          .filter(Boolean)
      : [];
    const prodCountries = Array.isArray(obj.production_countries)
      ? obj.production_countries
          .map(asObject)
          .filter((row): row is Record<string, unknown> => row !== null)
          .map(row => asString(row.iso_3166_1, 8).toUpperCase())
          .filter(Boolean)
      : [];
    const originCountries = Array.isArray(obj.origin_country)
      ? obj.origin_country.filter((c): c is string => typeof c === 'string' && c.trim().length > 0)
      : prodCountries;
    const externalIds = asObject(obj.external_ids);
    const imdbRaw = asString(externalIds?.imdb_id, 32);
    const imdbId = /^tt\d+$/.test(imdbRaw) ? imdbRaw : null;
    const score = normalizeScore(obj.vote_average);
    const voteCount = asNonNegativeInt(obj.vote_count) ?? undefined;
    const nowMs = Date.now();

    return {
      tmdbId,
      mediaType: 'movie',
      title,
      originalTitle: asString(obj.original_title, 500),
      overview: asString(obj.overview, 5000),
      firstAirDate: asString(obj.release_date, 32),
      originCountries,
      genres,
      contentRating: pickMovieContentRating(obj.release_dates),
      totalEpisodes: null,
      episodeRuntimeMinutes: asPositiveInt(obj.runtime),
      posterUrl: buildTmdbImageUrl(obj.poster_path, 'w500', this.imageBaseUrl),
      backdropUrl: buildTmdbImageUrl(obj.backdrop_path, 'w1280', this.imageBaseUrl),
      clearlogoUrl: pickClearlogoUrl(obj.images, this.imageBaseUrl),
      imdbId,
      seasons: [],
      episodesBySeason: {},
      cast: extractCast(obj, this.imageBaseUrl),
      ratings: {
        ...(score !== null ? {tmdb: {score, ...(voteCount !== undefined ? {voteCount} : {})}} : {}),
        fetchedAtMs: nowMs,
      },
      fetchedAtMs: nowMs,
    };
  }

  async getTvSeason(
    tmdbId: number,
    seasonNumber: number,
    options: RequestOptions = {},
  ): Promise<TmdbEpisodeDetail[]> {
    if (!Number.isSafeInteger(tmdbId) || tmdbId <= 0 || !Number.isSafeInteger(seasonNumber) || seasonNumber < 0) {
      throw new TmdbApiError('TMDB 分季参数无效。', 'invalidResponse');
    }
    const raw = await this.requestJson(
      `/3/tv/${tmdbId}/season/${seasonNumber}`,
      {language: options.language ?? 'zh-CN'},
      options.signal,
    );
    const obj = asObject(raw);
    if (!obj || !Array.isArray(obj.episodes)) {
      throw new TmdbApiError('TMDB 分季剧集数据格式无效。', 'invalidResponse');
    }
    const episodes: TmdbEpisodeDetail[] = [];
    for (const rowRaw of obj.episodes) {
      const row = asObject(rowRaw);
      if (!row) continue;
      const episodeNumber = asPositiveInt(row.episode_number);
      if (episodeNumber === null) continue;
      episodes.push({
        seasonNumber: asNonNegativeInt(row.season_number) ?? seasonNumber,
        episodeNumber,
        name: asString(row.name, 500),
        overview: asString(row.overview, 5000),
        airDate: asString(row.air_date, 32),
        runtimeMinutes: asPositiveInt(row.runtime),
        stillUrl: buildTmdbImageUrl(row.still_path, 'w500', this.imageBaseUrl),
        voteAverage: normalizeScore(row.vote_average),
      });
    }
    return episodes;
  }

  private async requestJson(
    path: string,
    params: Record<string, string>,
    signal?: AbortSignal,
  ): Promise<unknown> {
    if (!this.apiKey) {
      throw new TmdbApiError('尚未配置 TMDB API Key。', 'missingCredentials');
    }
    if (signal?.aborted) throw cancelledError();
    const url = new URL(`${this.baseUrl}${path}`);
    for (const [key, value] of Object.entries(params)) {
      url.searchParams.set(key, value);
    }
    const headers: Record<string, string> = {
      Accept: 'application/json',
    };
    if (isBearerToken(this.apiKey)) {
      headers.Authorization = `Bearer ${this.apiKey}`;
    } else {
      url.searchParams.set('api_key', this.apiKey);
    }

    const controller = new AbortController();
    let timedOut = false;
    const onAbort = () => controller.abort();
    signal?.addEventListener('abort', onAbort, {once: true});
    const timer = setTimeout(() => {
      timedOut = true;
      controller.abort();
    }, this.timeoutMs);

    try {
      const response = await this.fetcher(url.toString(), {
        method: 'GET',
        headers,
        signal: controller.signal,
      });
      if (response.status === 401 || response.status === 403) {
        throw new TmdbApiError('TMDB API Key 无效或无访问权限。', 'authorization');
      }
      if (response.status === 404) {
        throw new TmdbApiError('TMDB 未找到对应条目。', 'notFound');
      }
      if (response.status === 429) {
        throw new TmdbApiError('TMDB 请求过于频繁，请稍后重试。', 'rateLimited');
      }
      if (!response.ok) {
        throw new TmdbApiError(`TMDB 服务暂不可用（${response.status}）。`, 'unavailable');
      }
      try {
        return await response.json() as unknown;
      } catch {
        throw new TmdbApiError('TMDB 返回内容不是有效 JSON。', 'invalidResponse');
      }
    } catch (error) {
      if (error instanceof TmdbApiError) throw error;
      if (signal?.aborted) throw cancelledError();
      if (timedOut) throw new TmdbApiError('TMDB 请求超时。', 'timeout');
      throw new TmdbApiError('无法连接 TMDB，请检查网络或反代地址。', 'network');
    } finally {
      clearTimeout(timer);
      signal?.removeEventListener('abort', onAbort);
    }
  }
}

export function pickBestTvMatch(
  query: string,
  candidates: TmdbSearchResult[],
  year?: number,
): TmdbSearchResult | null {
  if (candidates.length === 0) return null;
  const target = normalizedAnimeTitle(query);
  const scored = candidates.map((candidate, index) => {
    let score = 0;
    const normName = normalizedAnimeTitle(candidate.name);
    const normOriginal = normalizedAnimeTitle(candidate.originalName);
    if (target && (normName === target || normOriginal === target)) score += 100;
    else if (target && (normName.includes(target) || target.includes(normName))) score += 40;
    if (year !== undefined && candidate.firstAirDate.startsWith(String(year))) score += 30;
    if (candidate.originCountries.includes('JP')) score += 15;
    if (candidate.backdropUrl) score += 5;
    return {candidate, score, index};
  });
  scored.sort((left, right) => right.score - left.score || left.index - right.index);
  return scored[0]?.candidate ?? candidates[0];
}
