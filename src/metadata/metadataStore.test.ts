import AsyncStorage from '@react-native-async-storage/async-storage';

import {
  ANIME_METADATA_STORAGE_KEY,
  ANIME_METADATA_QUERY_CACHE_TTL_MS,
  ANIME_METADATA_QUERY_CACHE_MAX_BYTES,
  ANIME_METADATA_STATE_MAX_BYTES,
  getCachedAnimeQuery,
  loadAnimeMetadataSnapshot,
  saveAnimeMetadata,
} from './metadataStore';
import {emptyAnimeMetadataState, type AnimeMetadataStateV1} from './animeModels';

const storage = AsyncStorage as unknown as {
  clear: () => Promise<void>;
  getItem: jest.Mock<Promise<string | null>, [string]>;
  setItem: jest.Mock<Promise<void>, [string, string]>;
};

describe('anime metadata store', () => {
  beforeEach(async () => {
    await storage.clear();
    jest.clearAllMocks();
  });

  it('uses its own versioned key, serializes, and prunes expired/excess query cache only', async () => {
    const now = Date.now();
    const state: AnimeMetadataStateV1 = {
      ...emptyAnimeMetadataState(),
      records: {
        '8fa2e557-9ff1-44c3-8c51-520f99ccfa3d': {
          mediaId: '8fa2e557-9ff1-44c3-8c51-520f99ccfa3d', query: 'title',
          status: 'ignored', updatedAtMs: now, matcherVersion: 0,
          subject: null, candidates: [], manual: false,
        },
      },
      queryCache: {
        expired: {query: 'expired', subjects: [], total: 0, offset: 0, fetchedAtMs: now - 10_000, expiresAtMs: now - 1},
        valid: {query: 'valid', subjects: [], total: 0, offset: 0, fetchedAtMs: now, expiresAtMs: now + ANIME_METADATA_QUERY_CACHE_TTL_MS},
      },
    };
    await saveAnimeMetadata(state);
    expect(storage.setItem).toHaveBeenCalledWith(ANIME_METADATA_STORAGE_KEY, expect.any(String));
    expect(storage.setItem).not.toHaveBeenCalledWith('@orvex/library/v1', expect.anything());
    const stored = JSON.parse((await storage.getItem(ANIME_METADATA_STORAGE_KEY)) ?? '{}') as AnimeMetadataStateV1;
    expect(stored.records).toEqual(state.records);
    expect(Object.keys(stored.queryCache)).toEqual(['valid']);
    expect(getCachedAnimeQuery(stored, ' VALID ')).toEqual(stored.queryCache.valid);
  });

  it('caps the persisted query cache at the 200 freshest valid entries', async () => {
    const now = Date.now();
    const queryCache = Object.fromEntries(Array.from({length: 205}, (_, index) => {
      const query = `q-${String(index).padStart(3, '0')}`;
      const fetchedAtMs = now - (205 - index) * 1000;
      return [query, {
        query, subjects: [], total: 0, offset: 0, fetchedAtMs,
        expiresAtMs: fetchedAtMs + ANIME_METADATA_QUERY_CACHE_TTL_MS,
      }];
    }));
    await saveAnimeMetadata({...emptyAnimeMetadataState(), queryCache});

    const stored = JSON.parse((await storage.getItem(ANIME_METADATA_STORAGE_KEY)) ?? '{}') as AnimeMetadataStateV1;
    const keys = Object.keys(stored.queryCache);
    expect(keys).toHaveLength(200);
    expect(keys).not.toContain('q-000');
    expect(keys).toContain('q-005');
    expect(keys).toContain('q-204');
  });

  it('trims the query cache to its JSON byte budget without deleting confirmed records', async () => {
    const now = Date.now();
    const queryCache = Object.fromEntries(Array.from({length: 30}, (_, index) => {
      const query = `bulk-${String(index).padStart(3, '0')}`;
      const fetchedAtMs = now - (30 - index) * 1000;
      const firstId = index * 20 + 1;
      return [query, {
        query,
        subjects: Array.from({length: 20}, (_unused, offset) => ({
          id: firstId + offset, type: 2, name: `Subject ${firstId + offset}`,
          nameCn: '', summary: 'x'.repeat(2000), date: '', platform: '',
          totalEpisodes: null, score: null, rank: null, aliases: [], posterUrl: null,
        })),
        total: 20,
        offset: 0,
        fetchedAtMs,
        expiresAtMs: fetchedAtMs + ANIME_METADATA_QUERY_CACHE_TTL_MS,
      }];
    }));
    const recordId = '8fa2e557-9ff1-44c3-8c51-520f99ccfa3d';
    const state: AnimeMetadataStateV1 = {
      ...emptyAnimeMetadataState(),
      records: {
        [recordId]: {
          mediaId: recordId, query: 'confirmed', status: 'matched', updatedAtMs: now,
          matcherVersion: 1,
          subject: {id: 5000, type: 2, name: 'Confirmed', nameCn: '', summary: '', date: '',
            platform: '', totalEpisodes: null, score: null, rank: null, aliases: [], posterUrl: null},
          candidates: [], manual: true,
        },
      },
      queryCache,
    };
    await saveAnimeMetadata(state);

    const stored = JSON.parse((await storage.getItem(ANIME_METADATA_STORAGE_KEY)) ?? '{}') as AnimeMetadataStateV1;
    const serializedCache = JSON.stringify(stored.queryCache);
    expect(serializedCache.length).toBeLessThanOrEqual(ANIME_METADATA_QUERY_CACHE_MAX_BYTES);
    expect(Object.keys(stored.queryCache).length).toBeLessThan(30);
    expect(stored.queryCache['bulk-029']).toBeDefined();
    expect(stored.queryCache['bulk-000']).toBeUndefined();
    expect(stored.records[recordId]).toEqual(state.records[recordId]);
  });

  it('compacts rebuildable review candidates to the total state budget and preserves manual/matched rows', async () => {
    const now = Date.now();
    const animeSubject = (id: number) => ({
      id, type: 2, name: `Subject ${id}`, nameCn: '', summary: 'x'.repeat(2000),
      date: '', platform: '', totalEpisodes: null, score: null, rank: null, aliases: [], posterUrl: null,
    });
    const records: AnimeMetadataStateV1['records'] = {};
    for (let index = 0; index < 260; index += 1) {
      const mediaId = `00000000-0000-4000-8000-${String(index + 1).padStart(12, '0')}`;
      records[mediaId] = {
        mediaId, query: `Review ${index}`, status: 'needsReview', updatedAtMs: index,
        matcherVersion: 1, subject: null,
        candidates: Array.from({length: 10}, (_unused, candidate) => animeSubject(index * 10 + candidate + 1)),
        manual: false,
      };
    }
    const manualId = '10000000-0000-4000-8000-000000000001';
    records[manualId] = {
      mediaId: manualId, query: 'Manual', status: 'matched', updatedAtMs: now, matcherVersion: 1,
      subject: animeSubject(9001), candidates: [], manual: true,
    };
    const matchedId = '10000000-0000-4000-8000-000000000002';
    records[matchedId] = {
      mediaId: matchedId, query: 'Matched', status: 'matched', updatedAtMs: now, matcherVersion: 1,
      subject: animeSubject(9002), candidates: [], manual: false,
    };

    const result = await saveAnimeMetadata({...emptyAnimeMetadataState(), records});
    expect(result.warning).toBe('reviewCandidatesPruned');
    expect(Object.keys(result.state.records)).toHaveLength(262);
    expect(Object.values(result.state.records).filter(record => record.status === 'needsReview')
      .every(record => record.candidates.length === 0)).toBe(true);
    expect(result.state.records[manualId]).toEqual(records[manualId]);
    expect(result.state.records[matchedId]).toEqual(records[matchedId]);
    expect(JSON.stringify(result.state).length).toBeLessThanOrEqual(ANIME_METADATA_STATE_MAX_BYTES);
  });

  it('fails instead of overwriting when confirmed/matched rows alone exceed the state budget', async () => {
    const records: AnimeMetadataStateV1['records'] = {};
    for (let index = 0; index < 1800; index += 1) {
      const mediaId = `20000000-0000-4000-8000-${String(index + 1).padStart(12, '0')}`;
      records[mediaId] = {
        mediaId, query: `Confirmed ${index}`, status: 'matched', updatedAtMs: index,
        matcherVersion: 1, subject: {
          id: index + 1, type: 2, name: `Subject ${index}`, nameCn: '', summary: 'x'.repeat(2000),
          date: '', platform: '', totalEpisodes: null, score: null, rank: null, aliases: [], posterUrl: null,
        },
        candidates: [], manual: true,
      };
    }
    await expect(saveAnimeMetadata({...emptyAnimeMetadataState(), records}))
      .rejects.toThrow('为保护人工关联，未保存此次修改');
    expect(storage.setItem).not.toHaveBeenCalled();
  });

  it('isolates corrupt snapshots and refuses to overwrite unsupported schema versions', async () => {
    await storage.setItem(ANIME_METADATA_STORAGE_KEY, '{broken');
    expect((await loadAnimeMetadataSnapshot()).warning).toBe('corruptSnapshot');
    await saveAnimeMetadata(emptyAnimeMetadataState());

    await storage.setItem(ANIME_METADATA_STORAGE_KEY, JSON.stringify({schemaVersion: 2, opaque: true}));
    const loaded = await loadAnimeMetadataSnapshot();
    expect(loaded.warning).toBe('unsupportedSchema');
    await expect(saveAnimeMetadata(emptyAnimeMetadataState())).rejects.toThrow('refusing to overwrite');
    expect(await storage.getItem(ANIME_METADATA_STORAGE_KEY)).toBe(JSON.stringify({schemaVersion: 2, opaque: true}));
  });
});
