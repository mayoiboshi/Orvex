import type {ExternalRatings} from './tmdbModels';

const DEFAULT_TIMEOUT_MS = 10_000;

export type FetchExternalRatingsParams = {
  tmdbId?: number | null;
  imdbId?: string | null;
  mediaType?: 'tv' | 'movie';
  tmdbScore?: number | null;
  tmdbVoteCount?: number;
  bangumiScore?: number | null;
  bangumiRank?: number | null;
  mdblistApiKey?: string;
  omdbApiKey?: string;
  fetcher?: typeof fetch;
  signal?: AbortSignal;
  timeoutMs?: number;
};

function asObject(value: unknown): Record<string, unknown> | null {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
    ? value as Record<string, unknown>
    : null;
}

function asFiniteNumber(value: unknown): number | null {
  return typeof value === 'number' && Number.isFinite(value) ? value : null;
}

async function fetchJsonWithTimeout(
  url: string,
  fetcher: typeof fetch,
  timeoutMs: number,
  signal?: AbortSignal,
): Promise<unknown> {
  if (signal?.aborted) return null;
  const controller = new AbortController();
  const onAbort = () => controller.abort();
  signal?.addEventListener('abort', onAbort, {once: true});
  const timer = setTimeout(() => controller.abort(), timeoutMs);
  try {
    const response = await fetcher(url, {
      method: 'GET',
      headers: {Accept: 'application/json'},
      signal: controller.signal,
    });
    if (!response.ok) return null;
    return await response.json() as unknown;
  } catch {
    return null;
  } finally {
    clearTimeout(timer);
    signal?.removeEventListener('abort', onAbort);
  }
}

function applyMdblistRatings(raw: unknown, ratings: ExternalRatings, fallbackImdbId?: string | null): void {
  const obj = asObject(raw);
  if (!obj) return;
  const list = Array.isArray(obj.ratings) ? obj.ratings : [];
  for (const item of list) {
    const row = asObject(item);
    if (!row) continue;
    const source = typeof row.source === 'string' ? row.source.trim().toLowerCase() : '';
    const value = asFiniteNumber(row.value);
    const votes = asFiniteNumber(row.votes) ?? undefined;
    if (value === null || value <= 0) continue;
    if (source === 'imdb') {
      ratings.imdb = {
        score: Number(value.toFixed(1)),
        ...(votes !== undefined ? {votes} : {}),
        ...(fallbackImdbId ? {id: fallbackImdbId} : {}),
      };
    } else if (source === 'trakt') {
      const normalized = value > 10 ? Number((value / 10).toFixed(1)) : Number(value.toFixed(1));
      ratings.trakt = {
        score: normalized,
        ...(votes !== undefined ? {votes} : {}),
      };
    } else if (source === 'tomatoes') {
      ratings.rottenTomatoes = {
        ...ratings.rottenTomatoes,
        criticsScore: Math.round(value),
      };
    } else if (source === 'popcorn') {
      ratings.rottenTomatoes = {
        ...ratings.rottenTomatoes,
        audienceScore: Math.round(value),
      };
    } else if (source === 'metacritic') {
      ratings.metacritic = {score: Math.round(value)};
    }
  }
}

function applyOmdbRatings(raw: unknown, ratings: ExternalRatings, imdbId: string): void {
  const obj = asObject(raw);
  if (!obj || obj.Response === 'False') return;
  if (!ratings.imdb && typeof obj.imdbRating === 'string') {
    const parsed = Number.parseFloat(obj.imdbRating);
    if (Number.isFinite(parsed) && parsed > 0 && parsed <= 10) {
      const votes = typeof obj.imdbVotes === 'string'
        ? Number.parseInt(obj.imdbVotes.replace(/,/g, ''), 10)
        : Number.NaN;
      ratings.imdb = {
        score: Number(parsed.toFixed(1)),
        ...(Number.isFinite(votes) && votes > 0 ? {votes} : {}),
        id: imdbId,
      };
    }
  }
  const items = Array.isArray(obj.Ratings) ? obj.Ratings : [];
  for (const item of items) {
    const row = asObject(item);
    if (!row) continue;
    const source = typeof row.Source === 'string' ? row.Source.trim() : '';
    const value = typeof row.Value === 'string' ? row.Value.trim() : '';
    if (source === 'Rotten Tomatoes' && ratings.rottenTomatoes?.criticsScore === undefined) {
      const match = /^(\d{1,3})%$/.exec(value);
      if (match) {
        ratings.rottenTomatoes = {
          ...ratings.rottenTomatoes,
          criticsScore: Number(match[1]),
        };
      }
    } else if (source === 'Metacritic' && !ratings.metacritic) {
      const match = /^(\d{1,3})\s*\/\s*100$/.exec(value);
      if (match) {
        ratings.metacritic = {score: Number(match[1])};
      }
    }
  }
}

export async function fetchExternalRatings(
  params: FetchExternalRatingsParams,
): Promise<ExternalRatings> {
  const fetcher = params.fetcher ?? fetch;
  const timeoutMs = Math.max(1, params.timeoutMs ?? DEFAULT_TIMEOUT_MS);
  const ratings: ExternalRatings = {
    fetchedAtMs: Date.now(),
  };

  if (typeof params.tmdbScore === 'number' && Number.isFinite(params.tmdbScore) && params.tmdbScore > 0) {
    ratings.tmdb = {
      score: Number(params.tmdbScore.toFixed(1)),
      ...(params.tmdbVoteCount !== undefined ? {voteCount: params.tmdbVoteCount} : {}),
    };
  }
  if (typeof params.bangumiScore === 'number' && Number.isFinite(params.bangumiScore) && params.bangumiScore > 0) {
    ratings.bangumi = {
      score: Number(params.bangumiScore.toFixed(1)),
      ...(params.bangumiRank !== undefined ? {rank: params.bangumiRank} : {}),
    };
  }

  const mdblistKey = (params.mdblistApiKey ?? '').trim();
  const omdbKey = (params.omdbApiKey ?? '').trim();
  const imdbId = typeof params.imdbId === 'string' && /^tt\d+$/.test(params.imdbId.trim())
    ? params.imdbId.trim()
    : null;
  const mediaType = params.mediaType === 'movie' ? 'movie' : 'show';

  if (mdblistKey && (params.tmdbId || imdbId)) {
    const endpoint = params.tmdbId
      ? `https://api.mdblist.com/tmdb/${mediaType}/${params.tmdbId}?apikey=${encodeURIComponent(mdblistKey)}`
      : `https://api.mdblist.com/imdb/${encodeURIComponent(imdbId!)}?apikey=${encodeURIComponent(mdblistKey)}`;
    const mdblistRaw = await fetchJsonWithTimeout(endpoint, fetcher, timeoutMs, params.signal);
    applyMdblistRatings(mdblistRaw, ratings, imdbId);
  }

  const needsOmdb =
    !ratings.imdb ||
    ratings.rottenTomatoes?.criticsScore === undefined ||
    !ratings.metacritic;
  if (omdbKey && imdbId && needsOmdb) {
    const omdbUrl = `https://www.omdbapi.com/?i=${encodeURIComponent(imdbId)}&apikey=${encodeURIComponent(omdbKey)}`;
    const omdbRaw = await fetchJsonWithTimeout(omdbUrl, fetcher, timeoutMs, params.signal);
    applyOmdbRatings(omdbRaw, ratings, imdbId);
  }

  return ratings;
}
