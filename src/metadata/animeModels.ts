/** Bangumi metadata models and defensive parsers. Local media IDs remain UUIDs. */
export type AnimeSubject = {
  id: number;
  type: number;
  name: string;
  nameCn: string;
  summary: string;
  date: string;
  platform: string;
  totalEpisodes: number | null;
  score: number | null;
  rank: number | null;
  aliases: string[];
  posterUrl: string | null;
};

export type AnimeEpisode = {
  id: number;
  subjectId: number;
  type: number;
  sort: number | null;
  ep: number | null;
  name: string;
  nameCn: string;
  summary: string;
  airdate: string;
  duration: string;
};

export type MetadataMatchStatus =
  | 'queued'
  | 'matched'
  | 'needsReview'
  | 'notFound'
  | 'failed'
  | 'ignored';

export type AnimeMetadataRecord = {
  mediaId: string;
  query: string;
  status: MetadataMatchStatus;
  updatedAtMs: number;
  /** Increment when candidate/matching semantics change; 0 means not yet matched. */
  matcherVersion: number;
  /** Parsed title/season/year/episode identity for invalidating automatic results. */
  mediaFingerprint?: string;
  subject: AnimeSubject | null;
  candidates: AnimeSubject[];
  manual: boolean;
  error?: string;
};

export type AnimeQueryCacheEntry = {
  query: string;
  subjects: AnimeSubject[];
  /** Null means the saved search was from an older/unknown response shape. */
  total: number | null;
  offset: number | null;
  fetchedAtMs: number;
  expiresAtMs: number;
};

export type AnimeMetadataStateV1 = {
  schemaVersion: 1;
  automatic: boolean;
  records: Record<string, AnimeMetadataRecord>;
  queryCache: Record<string, AnimeQueryCacheEntry>;
};

export const ANIME_MATCH_STATUSES: readonly MetadataMatchStatus[] = [
  'queued', 'matched', 'needsReview', 'notFound', 'failed', 'ignored',
];
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export const emptyAnimeMetadataState = (): AnimeMetadataStateV1 => ({
  schemaVersion: 1,
  automatic: true,
  records: {},
  queryCache: {},
});

export function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

function positiveInt(value: unknown): number | null {
  return typeof value === 'number' && Number.isSafeInteger(value) && value > 0
    ? value : null;
}

function finiteNumber(value: unknown): number | null {
  return typeof value === 'number' && Number.isFinite(value) ? value : null;
}

function text(value: unknown, max = 20000): string {
  return typeof value === 'string' ? value.slice(0, max) : '';
}

function strings(values: unknown): string[] {
  if (!Array.isArray(values)) return [];
  return [...new Set(values.filter((item): item is string =>
    typeof item === 'string' && item.trim().length > 0,
  ).map(item => item.trim().slice(0, 200)))].slice(0, 20);
}

function securePoster(value: unknown): string | null {
  if (typeof value !== 'string' || value.length > 2000) return null;
  try {
    const parsed = new URL(value);
    return parsed.protocol === 'https:' && parsed.hostname ? parsed.toString() : null;
  } catch {
    return null;
  }
}

function infoboxAliases(value: unknown): string[] {
  if (!Array.isArray(value)) return [];
  const result: string[] = [];
  for (const row of value) {
    if (!isRecord(row) || row.key !== '别名') continue;
    if (typeof row.value === 'string') result.push(row.value);
    else if (Array.isArray(row.value)) {
      for (const alias of row.value) {
        if (isRecord(alias) && typeof alias.v === 'string') result.push(alias.v);
      }
    }
  }
  return strings(result);
}

/** Return null for an invalid required subject identity/name; optional fields degrade safely. */
export function parseAnimeSubject(value: unknown): AnimeSubject | null {
  if (!isRecord(value)) return null;
  const id = positiveInt(value.id);
  const name = text(value.name, 1000).trim();
  if (id === null || name.length === 0) return null;
  const images = isRecord(value.images) ? value.images : {};
  const rating = isRecord(value.rating) ? value.rating : {};
  const score = finiteNumber(rating.score) ?? finiteNumber(value.score);
  const totalEpisodes = positiveInt(value.totalEpisodes) ?? positiveInt(value.total_episodes) ?? positiveInt(value.eps);
  return {
    id,
    type: positiveInt(value.type) ?? 0,
    name,
    nameCn: text(value.nameCn ?? value.name_cn, 1000).trim(),
    summary: text(value.summary, 2000),
    date: text(value.date, 100),
    platform: text(value.platform, 200),
    totalEpisodes,
    score: score !== null && score >= 0 && score <= 10 ? score : null,
    rank: positiveInt(value.rank) ?? positiveInt(rating.rank),
    aliases: [...new Set([...strings(value.aliases), ...infoboxAliases(value.infobox)])],
    posterUrl: securePoster(value.posterUrl ?? images.common ?? images.large),
  };
}

export function parseAnimeEpisode(value: unknown): AnimeEpisode | null {
  if (!isRecord(value)) return null;
  const id = positiveInt(value.id);
  const subjectId = positiveInt(value.subject_id ?? value.subjectId);
  if (id === null || subjectId === null) return null;
  const sort = finiteNumber(value.sort);
  const ep = finiteNumber(value.ep);
  const durationSeconds = finiteNumber(value.duration_seconds);
  const duration = typeof value.duration === 'string'
    ? value.duration.slice(0, 100)
    : durationSeconds !== null && durationSeconds >= 0
      ? String(durationSeconds) : '';
  return {
    id,
    subjectId,
    type: positiveInt(value.type) ?? 0,
    sort: sort !== null && sort >= 0 ? sort : null,
    ep: ep !== null && ep >= 0 ? ep : null,
    name: text(value.name, 1000),
    nameCn: text(value.name_cn, 1000),
    summary: text(value.desc ?? value.summary),
    airdate: text(value.airdate, 100),
    duration,
  };
}

export function parseAnimeMetadataRecord(value: unknown): AnimeMetadataRecord | null {
  if (!isRecord(value) || typeof value.mediaId !== 'string' || !UUID.test(value.mediaId)) return null;
  if (typeof value.query !== 'string' || !ANIME_MATCH_STATUSES.includes(value.status as MetadataMatchStatus)) return null;
  if (typeof value.updatedAtMs !== 'number' || !Number.isFinite(value.updatedAtMs) || value.updatedAtMs < 0) return null;
  const subject = value.subject === null || value.subject === undefined ? null : parseAnimeSubject(value.subject);
  if (value.subject != null && (subject === null || subject.type !== 2)) return null;
  const candidates = Array.isArray(value.candidates)
    ? value.candidates.map(parseAnimeSubject).filter((item): item is AnimeSubject => item !== null && item.type === 2).slice(0, 10)
    : [];
  const matcherVersion = value.matcherVersion === undefined ? 0 : value.matcherVersion;
  if (typeof matcherVersion !== 'number' || !Number.isSafeInteger(matcherVersion) || matcherVersion < 0) return null;
  const mediaFingerprint = value.mediaFingerprint;
  if (mediaFingerprint !== undefined && (typeof mediaFingerprint !== 'string' || mediaFingerprint.length > 200)) return null;
  return {
    mediaId: value.mediaId,
    query: value.query.slice(0, 1000),
    status: value.status as MetadataMatchStatus,
    updatedAtMs: Math.floor(value.updatedAtMs),
    matcherVersion,
    ...(typeof mediaFingerprint === 'string' ? {mediaFingerprint} : {}),
    subject,
    candidates,
    manual: value.manual === true,
    ...(typeof value.error === 'string' && value.error.trim()
      ? {error: value.error.trim().slice(0, 500)}
      : {}),
  };
}

export function parseAnimeQueryCacheEntry(value: unknown): AnimeQueryCacheEntry | null {
  if (!isRecord(value) || typeof value.query !== 'string' ||
      typeof value.fetchedAtMs !== 'number' || !Number.isFinite(value.fetchedAtMs) ||
      typeof value.expiresAtMs !== 'number' || !Number.isFinite(value.expiresAtMs) ||
      value.fetchedAtMs < 0 || value.expiresAtMs < value.fetchedAtMs ||
      !Array.isArray(value.subjects)) return null;
  const total = value.total;
  const validTotal = typeof total === 'number' && Number.isSafeInteger(total) && total >= 0
    ? total : null;
  const offset = value.offset;
  const validOffset = typeof offset === 'number' && Number.isSafeInteger(offset) && offset >= 0
    ? offset : null;
  return {
    query: value.query.slice(0, 1000),
    subjects: value.subjects.map(parseAnimeSubject).filter((item): item is AnimeSubject => item !== null).slice(0, 20),
    total: validTotal,
    offset: validOffset,
    fetchedAtMs: Math.floor(value.fetchedAtMs),
    expiresAtMs: Math.floor(value.expiresAtMs),
  };
}

/** Invalid records/cache rows are isolated; an unsupported top-level schema is reported separately. */
export function parseAnimeMetadataState(value: unknown): AnimeMetadataStateV1 {
  if (!isRecord(value) || value.schemaVersion !== 1) return emptyAnimeMetadataState();
  const records: Record<string, AnimeMetadataRecord> = {};
  if (isRecord(value.records)) {
    for (const [key, raw] of Object.entries(value.records)) {
      const row = parseAnimeMetadataRecord(raw);
      if (row && row.mediaId === key) records[key] = row;
    }
  }
  const queryCache: Record<string, AnimeQueryCacheEntry> = {};
  if (isRecord(value.queryCache)) {
    for (const [key, raw] of Object.entries(value.queryCache)) {
      const row = parseAnimeQueryCacheEntry(raw);
      if (row && metadataQueryKey(row.query) === key) queryCache[key] = row;
    }
  }
  return {schemaVersion: 1, automatic: value.automatic !== false, records, queryCache};
}

export function metadataQueryKey(query: string): string {
  return query.trim().toLowerCase().replace(/\s+/g, ' ');
}
