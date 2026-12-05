import {
  DEFAULT_TMDB_IMAGE_BASE_URL,
  validateHttpsBaseUrl,
} from './metadataProviderStore';

export type ExternalRatings = {
  tmdb?: {score: number; voteCount?: number};
  bangumi?: {score: number; rank?: number | null};
  imdb?: {score: number; votes?: number; id?: string};
  trakt?: {score: number; votes?: number};
  rottenTomatoes?: {criticsScore?: number; audienceScore?: number};
  metacritic?: {score: number};
  fetchedAtMs: number;
};

export type TmdbSearchResult = {
  id: number;
  mediaType: 'tv' | 'movie';
  name: string;
  originalName: string;
  firstAirDate: string;
  overview: string;
  posterUrl: string | null;
  backdropUrl: string | null;
  voteAverage: number | null;
  originCountries: string[];
};

export type TmdbSeasonSummary = {
  seasonNumber: number;
  name: string;
  episodeCount: number;
  airDate: string;
  posterUrl: string | null;
};

export type TmdbEpisodeDetail = {
  seasonNumber: number;
  episodeNumber: number;
  name: string;
  overview: string;
  airDate: string;
  runtimeMinutes: number | null;
  stillUrl: string | null;
  voteAverage: number | null;
};

export type TmdbCastMember = {
  id: number;
  name: string;
  character: string;
  profileUrl: string | null;
};

export type TmdbWorkEnrichment = {
  tmdbId: number;
  bangumiSubjectId?: number | null;
  mediaType: 'tv' | 'movie';
  title: string;
  originalTitle: string;
  overview: string;
  firstAirDate: string;
  originCountries: string[];
  genres: string[];
  contentRating: string;
  totalEpisodes: number | null;
  episodeRuntimeMinutes: number | null;
  posterUrl: string | null;
  backdropUrl: string | null;
  clearlogoUrl: string | null;
  imdbId: string | null;
  seasons: TmdbSeasonSummary[];
  episodesBySeason: Record<number, TmdbEpisodeDetail[]>;
  cast: TmdbCastMember[];
  ratings: ExternalRatings;
  fetchedAtMs: number;
};

export type TmdbImageSize = 'w300' | 'w500' | 'w780' | 'w1280' | 'original';

const COUNTRY_NAMES: Record<string, string> = {
  JP: '日本',
  US: '美国',
  CN: '中国大陆',
  TW: '中国台湾',
  HK: '中国香港',
  KR: '韩国',
  GB: '英国',
  FR: '法国',
  DE: '德国',
  CA: '加拿大',
  AU: '澳大利亚',
};

export function buildTmdbImageUrl(
  path: unknown,
  size: TmdbImageSize,
  imageBaseUrl = DEFAULT_TMDB_IMAGE_BASE_URL,
): string | null {
  if (typeof path !== 'string') return null;
  const trimmed = path.trim();
  if (!trimmed.startsWith('/') || trimmed.length < 2 || trimmed.length > 500 || /[\s?#]/.test(trimmed)) {
    return null;
  }
  const safeBase = validateHttpsBaseUrl(imageBaseUrl, DEFAULT_TMDB_IMAGE_BASE_URL);
  try {
    const resolved = new URL(`${safeBase}/t/p/${size}${trimmed}`);
    return resolved.protocol === 'https:' ? resolved.toString() : null;
  } catch {
    return null;
  }
}

export function formatOriginCountry(code: string): string {
  const normalized = code.trim().toUpperCase();
  if (!normalized) return '';
  return COUNTRY_NAMES[normalized] ?? normalized;
}
