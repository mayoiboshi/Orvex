import AsyncStorage from '@react-native-async-storage/async-storage';

import {
  emptyAnimeMetadataState,
  isRecord,
  metadataQueryKey,
  parseAnimeMetadataState,
  type AnimeMetadataStateV1,
} from './animeModels';

export const ANIME_METADATA_STORAGE_KEY = '@orvex/metadata/anime/v1';
const QUERY_CACHE_LIMIT = 200;
const QUERY_CACHE_TTL_MS = 7 * 24 * 60 * 60 * 1000;
export const ANIME_METADATA_QUERY_CACHE_MAX_BYTES = 512 * 1024;
export const ANIME_METADATA_STATE_MAX_BYTES = 4 * 1024 * 1024;
let writes: Promise<void> = Promise.resolve();

export type AnimeMetadataSaveWarning =
  | 'queryCachePruned'
  | 'reviewCandidatesPruned'
  | 'unmatchedRecordsPruned';
export type AnimeMetadataSaveResult = {
  state: AnimeMetadataStateV1;
  warning: AnimeMetadataSaveWarning | null;
};

export type AnimeMetadataLoad = {
  state: AnimeMetadataStateV1;
  warning: 'unsupportedSchema' | 'corruptSnapshot' | null;
};

/** Metadata remains fully separate from @orvex/library/v1 and playback history. */
export async function loadAnimeMetadataSnapshot(): Promise<AnimeMetadataLoad> {
  await writes.catch(() => undefined);
  const raw = await AsyncStorage.getItem(ANIME_METADATA_STORAGE_KEY);
  if (raw === null) {
    return {state: emptyAnimeMetadataState(), warning: null};
  }
  let parsed: unknown;
  try {
    parsed = JSON.parse(raw) as unknown;
  } catch {
    return {state: emptyAnimeMetadataState(), warning: 'corruptSnapshot'};
  }
  if (!isRecord(parsed) || parsed.schemaVersion !== 1) {
    return {state: emptyAnimeMetadataState(), warning: 'unsupportedSchema'};
  }
  return {state: parseAnimeMetadataState(parsed), warning: null};
}

export async function loadAnimeMetadata(): Promise<AnimeMetadataStateV1> {
  return (await loadAnimeMetadataSnapshot()).state;
}

/** Serializes writes and bounds only rebuildable query results, never confirmed records. */
export async function saveAnimeMetadata(state: AnimeMetadataStateV1): Promise<AnimeMetadataSaveResult> {
  let result: AnimeMetadataSaveResult | null = null;
  const write = writes.catch(() => undefined).then(async () => {
    // Inspect storage inside the write queue on every write. An in-memory flag
    // would race with concurrent readers and could allow a future schema blob
    // to be overwritten by an older screen snapshot.
    const raw = await AsyncStorage.getItem(ANIME_METADATA_STORAGE_KEY);
    if (raw !== null) {
      let existing: unknown;
      try {
        existing = JSON.parse(raw) as unknown;
      } catch {
        existing = null; // A corrupt v1 snapshot is replaceable.
      }
      if (isRecord(existing) && existing.schemaVersion !== 1) {
        throw new Error('Anime metadata uses an unsupported schema; refusing to overwrite it.');
      }
    }
    const now = Date.now();
    const normalized = parseAnimeMetadataState(state);
    const cacheEntries = Object.entries(normalized.queryCache)
      .filter(([, entry]) => entry.expiresAtMs > now && entry.expiresAtMs - entry.fetchedAtMs <= QUERY_CACHE_TTL_MS)
      .sort((a, b) => b[1].fetchedAtMs - a[1].fetchedAtMs)
      .slice(0, QUERY_CACHE_LIMIT);
    // Keep the newest cache entries and trim from the oldest end until the
    // serialized UTF-8 payload fits the single AsyncStorage value budget.
    if (cacheEntries.length > 0) {
      const entryBytes = cacheEntries.map(
        ([key, entry]) =>
          utf8ByteLength(JSON.stringify(key)) + 1 + utf8ByteLength(JSON.stringify(entry)),
      );
      let totalBytes = 2 + Math.max(0, cacheEntries.length - 1);
      for (const size of entryBytes) totalBytes += size;
      while (cacheEntries.length > 0 && totalBytes > ANIME_METADATA_QUERY_CACHE_MAX_BYTES) {
        const dropped = entryBytes.pop() ?? 0;
        cacheEntries.pop();
        totalBytes -= dropped + (cacheEntries.length > 0 ? 1 : 0);
      }
      // Re-verify once in case key ordering differs (e.g., array-index-like keys).
      while (
        cacheEntries.length > 0 &&
        utf8ByteLength(JSON.stringify(Object.fromEntries(cacheEntries))) > ANIME_METADATA_QUERY_CACHE_MAX_BYTES
      ) {
        cacheEntries.pop();
      }
    }
    let snapshot: AnimeMetadataStateV1 = {
      schemaVersion: 1,
      automatic: normalized.automatic,
      records: normalized.records,
      queryCache: Object.fromEntries(cacheEntries),
    };
    let warning: AnimeMetadataSaveWarning | null = null;
    let serialized = JSON.stringify(snapshot);
    if (utf8ByteLength(serialized) > ANIME_METADATA_STATE_MAX_BYTES) {
      if (Object.keys(snapshot.queryCache).length > 0) {
        snapshot = {...snapshot, queryCache: {}};
        warning = 'queryCachePruned';
        serialized = JSON.stringify(snapshot);
      }
      if (utf8ByteLength(serialized) > ANIME_METADATA_STATE_MAX_BYTES) {
        const reviewRows = Object.values(snapshot.records)
          .filter(record => !record.manual && record.status === 'needsReview' && record.candidates.length > 0)
          .sort((a, b) => a.updatedAtMs - b.updatedAtMs);
        if (reviewRows.length > 0) {
          const records = {...snapshot.records};
          for (const record of reviewRows) {
            records[record.mediaId] = {...record, candidates: []};
          }
          snapshot = {...snapshot, records};
          warning = 'reviewCandidatesPruned';
          serialized = JSON.stringify(snapshot);
        }
      }
      if (utf8ByteLength(serialized) > ANIME_METADATA_STATE_MAX_BYTES) {
        const rebuildableRows = Object.values(snapshot.records)
          .filter(record => !record.manual && record.status !== 'matched')
          .sort((a, b) => a.updatedAtMs - b.updatedAtMs);
        if (rebuildableRows.length > 0) {
          const records = {...snapshot.records};
          for (const record of rebuildableRows) delete records[record.mediaId];
          snapshot = {...snapshot, records};
          warning = 'unmatchedRecordsPruned';
          serialized = JSON.stringify(snapshot);
        }
      }
    }
    if (utf8ByteLength(serialized) > ANIME_METADATA_STATE_MAX_BYTES) {
      throw new Error('确认的 Bangumi 资料已超出本地存储上限；为保护人工关联，未保存此次修改。');
    }
    await AsyncStorage.setItem(ANIME_METADATA_STORAGE_KEY, serialized);
    result = {state: snapshot, warning};
  });
  writes = write;
  await write;
  if (result === null) throw new Error('Bangumi 资料缓存没有完成写入。');
  return result;
}

export function getCachedAnimeQuery(
  state: AnimeMetadataStateV1,
  query: string,
  nowMs = Date.now(),
) {
  const entry = state.queryCache[metadataQueryKey(query)];
  return entry && entry.expiresAtMs > nowMs ? entry : null;
}

export const ANIME_METADATA_QUERY_CACHE_TTL_MS = QUERY_CACHE_TTL_MS;

const TextEncoderCtor = (globalThis as {TextEncoder?: new () => {encode(value: string): Uint8Array}}).TextEncoder;
const utf8Encoder = typeof TextEncoderCtor === 'function' ? new TextEncoderCtor() : null;

function utf8ByteLength(value: string): number {
  if (utf8Encoder) {
    return utf8Encoder.encode(value).byteLength;
  }
  let bytes = 0;
  for (const character of value) {
    const point = character.codePointAt(0) ?? 0;
    bytes += point <= 0x7f ? 1 : point <= 0x7ff ? 2 : point <= 0xffff ? 3 : 4;
  }
  return bytes;
}
