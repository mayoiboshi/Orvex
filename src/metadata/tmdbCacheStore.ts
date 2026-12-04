import AsyncStorage from '@react-native-async-storage/async-storage';

import type {TmdbWorkEnrichment} from './tmdbModels';

export const WORK_ENRICHMENT_CACHE_KEY = '@orvex/metadata/enrichment/v1';
export const WORK_ENRICHMENT_CACHE_TTL_MS = 7 * 24 * 60 * 60 * 1000;
const WORK_ENRICHMENT_CACHE_MAX_ENTRIES = 60;

type WorkEnrichmentCacheStoreV1 = {
  schemaVersion: 1;
  entries: Record<string, TmdbWorkEnrichment>;
};

let writes: Promise<void> = Promise.resolve();

function isValidEntry(entry: unknown, nowMs: number): entry is TmdbWorkEnrichment {
  if (typeof entry !== 'object' || entry === null || Array.isArray(entry)) return false;
  const record = entry as Record<string, unknown>;
  return (
    typeof record.tmdbId === 'number' &&
    Number.isSafeInteger(record.tmdbId) &&
    record.tmdbId > 0 &&
    typeof record.fetchedAtMs === 'number' &&
    Number.isFinite(record.fetchedAtMs) &&
    nowMs - record.fetchedAtMs <= WORK_ENRICHMENT_CACHE_TTL_MS &&
    typeof record.episodesBySeason === 'object' &&
    record.episodesBySeason !== null
  );
}

function readStore(raw: string | null, nowMs: number): WorkEnrichmentCacheStoreV1 {
  if (raw === null) return {schemaVersion: 1, entries: {}};
  try {
    const parsed = JSON.parse(raw) as unknown;
    if (
      typeof parsed !== 'object' ||
      parsed === null ||
      Array.isArray(parsed) ||
      (parsed as Record<string, unknown>).schemaVersion !== 1
    ) {
      return {schemaVersion: 1, entries: {}};
    }
    const entriesRaw = (parsed as {entries?: unknown}).entries;
    if (typeof entriesRaw !== 'object' || entriesRaw === null || Array.isArray(entriesRaw)) {
      return {schemaVersion: 1, entries: {}};
    }
    const entries: Record<string, TmdbWorkEnrichment> = {};
    for (const [key, value] of Object.entries(entriesRaw)) {
      if (isValidEntry(value, nowMs)) {
        entries[key] = value;
      }
    }
    return {schemaVersion: 1, entries};
  } catch {
    return {schemaVersion: 1, entries: {}};
  }
}

export async function loadWorkEnrichmentCache(
  workKey: string,
  nowMs = Date.now(),
): Promise<TmdbWorkEnrichment | null> {
  await writes.catch(() => undefined);
  const store = readStore(await AsyncStorage.getItem(WORK_ENRICHMENT_CACHE_KEY), nowMs);
  return store.entries[workKey] ?? null;
}

export async function saveWorkEnrichmentCache(
  workKey: string,
  enrichment: TmdbWorkEnrichment,
  nowMs = Date.now(),
): Promise<void> {
  const write = writes.catch(() => undefined).then(async () => {
    const raw = await AsyncStorage.getItem(WORK_ENRICHMENT_CACHE_KEY);
    if (raw !== null) {
      let existing: unknown;
      try {
        existing = JSON.parse(raw) as unknown;
      } catch {
        existing = null;
      }
      if (
        typeof existing === 'object' &&
        existing !== null &&
        !Array.isArray(existing) &&
        (existing as Record<string, unknown>).schemaVersion !== 1
      ) {
        throw new Error('Work enrichment cache uses an unsupported schema; refusing to overwrite it.');
      }
    }
    const store = readStore(raw, nowMs);
    store.entries[workKey] = enrichment;
    const pruned = Object.entries(store.entries)
      .sort((left, right) => right[1].fetchedAtMs - left[1].fetchedAtMs)
      .slice(0, WORK_ENRICHMENT_CACHE_MAX_ENTRIES);
    const next: WorkEnrichmentCacheStoreV1 = {
      schemaVersion: 1,
      entries: Object.fromEntries(pruned),
    };
    await AsyncStorage.setItem(WORK_ENRICHMENT_CACHE_KEY, JSON.stringify(next));
  });
  writes = write;
  await write;
}

export async function clearWorkEnrichmentCache(): Promise<void> {
  const write = writes.catch(() => undefined).then(async () => {
    await AsyncStorage.removeItem(WORK_ENRICHMENT_CACHE_KEY);
  });
  writes = write;
  await write;
}
