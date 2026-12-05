import type {ImportedMedia} from '../media/libraryState';
import {
  emptyAnimeMetadataState,
  type AnimeMetadataStateV1,
  type AnimeSubject,
} from './animeModels';
import {MetadataController} from './metadataController';
import {animeMediaFingerprint} from './metadataMatcher';
import type {AnimeMetadataSaveResult} from './metadataStore';

const media: ImportedMedia = {
  id: '8fa2e557-9ff1-44c3-8c51-520f99ccfa3d',
  relativePath: 'Imports/8fa2e557-9ff1-44c3-8c51-520f99ccfa3d/Show - 03 (2024).mkv',
  name: 'Show - 03 (2024).mkv',
  importedAtMs: 100,
};

function subject(id = 42, name = 'Show', overrides: Partial<AnimeSubject> = {}): AnimeSubject {
  return {
    id, type: 2, name, nameCn: '', summary: '', date: '2024-01-01', platform: 'TV',
    totalEpisodes: 12, score: null, rank: null, aliases: [], posterUrl: null, ...overrides,
  };
}

function createController(options: {
  subjects?: AnimeSubject[];
  total?: number;
  state?: AnimeMetadataStateV1;
  save?: (state: AnimeMetadataStateV1) => Promise<AnimeMetadataSaveResult>;
  searchSubjects?: (signal?: AbortSignal, query?: string) => Promise<{total: number; limit: number; offset: number; data: AnimeSubject[]}>;
} = {}) {
  const defaultSave: (state: AnimeMetadataStateV1) => Promise<AnimeMetadataSaveResult> =
    async state => ({state, warning: null});
  const save = jest.fn(options.save ?? defaultSave);
  const client = {
    searchSubjects: jest.fn(async (query: string, _page?: unknown, request?: {signal?: AbortSignal}) => {
      return options.searchSubjects
        ? options.searchSubjects(request?.signal, query)
        : {total: options.total ?? options.subjects?.length ?? 0, limit: 20, offset: 0, data: options.subjects ?? []};
    }),
    getSubject: jest.fn(async (id: number) => subject(id)),
  };
  const controller = new MetadataController({
    client,
    load: async () => ({state: options.state ?? emptyAnimeMetadataState(), warning: null}),
    save,
  });
  return {controller, client, save};
}

async function waitUntil(predicate: () => boolean): Promise<void> {
  for (let attempt = 0; attempt < 100; attempt += 1) {
    if (predicate()) return;
    await new Promise<void>(resolve => setTimeout(() => resolve(), 0));
  }
  throw new Error('controller did not settle in time');
}

describe('MetadataController', () => {
  it('does not permit metadata writes or searches before initialization finishes', async () => {
    const {controller, save, client} = createController();
    await expect(controller.confirmMany([media.id], subject())).rejects.toThrow('尚未初始化完成');
    await expect(controller.ignoreMany([media.id])).rejects.toThrow('尚未初始化完成');
    await expect(controller.searchSubjects('Show')).rejects.toThrow('尚未初始化完成');
    expect(save).not.toHaveBeenCalled();
    expect(client.searchSubjects).not.toHaveBeenCalled();
    controller.cancel();
  });

  it('serially auto-matches a unique exact result and leaves ambiguous results for review', async () => {
    const unique = createController({subjects: [subject()]});
    await unique.controller.initialize([media]);
    await waitUntil(() => unique.controller.getSnapshot().state.records[media.id]?.status === 'matched');
    expect(unique.controller.getSnapshot().state.records[media.id]).toMatchObject({status: 'matched', manual: false, subject: {id: 42}});
    unique.controller.cancel();

    const ambiguous = createController({subjects: [subject(42), subject(43, 'Different', {aliases: ['Show']})]});
    await ambiguous.controller.initialize([media]);
    await waitUntil(() => ambiguous.controller.getSnapshot().state.records[media.id]?.status === 'needsReview');
    expect(ambiguous.controller.getSnapshot().state.records[media.id]).toMatchObject({status: 'needsReview', subject: null});
    expect(ambiguous.controller.getSnapshot().state.records[media.id].candidates).toHaveLength(2);
    ambiguous.controller.cancel();
  });

  it('does not auto-confirm a unique first-page title when Bangumi reports more results', async () => {
    const {controller} = createController({subjects: [subject()], total: 21});
    await controller.initialize([media]);
    await waitUntil(() => controller.getSnapshot().state.records[media.id]?.status === 'needsReview');
    expect(controller.getSnapshot().state.records[media.id]).toMatchObject({
      status: 'needsReview', subject: null, error: '搜索结果未完整加载，需要手动确认候选。',
    });
    controller.cancel();
  });

  it('does not auto-confirm when the reported total is smaller than the returned candidate list', async () => {
    const {controller} = createController({subjects: [subject()], total: 0});
    await controller.initialize([media]);
    await waitUntil(() => controller.getSnapshot().state.records[media.id]?.status === 'needsReview');
    expect(controller.getSnapshot().state.records[media.id].subject).toBeNull();
    controller.cancel();
  });

  it('treats cached search results without a saved total as incomplete', async () => {
    const now = Date.now();
    const state: AnimeMetadataStateV1 = {
      ...emptyAnimeMetadataState(),
      queryCache: {
        show: {query: 'show', subjects: [subject()], total: null, offset: null, fetchedAtMs: now, expiresAtMs: now + 100_000},
      },
    };
    const {controller, client} = createController({state});
    await controller.initialize([media]);
    await waitUntil(() => controller.getSnapshot().state.records[media.id]?.status === 'needsReview');
    expect(controller.getSnapshot().state.records[media.id].subject).toBeNull();
    expect(client.searchSubjects).not.toHaveBeenCalled();
    controller.cancel();
  });

  it('processes multiple new media items one request at a time', async () => {
    const second: ImportedMedia = {
      ...media,
      id: '5268b1a8-7c2b-4052-a7a5-3c5ef806cc64',
      relativePath: 'Imports/5268b1a8-7c2b-4052-a7a5-3c5ef806cc64/Other - 01.mkv',
      name: 'Other - 01.mkv',
    };
    let active = 0;
    let maxActive = 0;
    const {controller} = createController({
      searchSubjects: async () => {
        active += 1;
        maxActive = Math.max(maxActive, active);
        await new Promise<void>(resolve => setTimeout(resolve, 5));
        active -= 1;
        return {total: 0, limit: 20, offset: 0, data: []};
      },
    });
    await controller.initialize([media, second]);
    await waitUntil(() => Object.keys(controller.getSnapshot().state.records).length === 2);
    expect(maxActive).toBe(1);
    controller.cancel();
  });

  it('keeps manually confirmed records when library filenames change or automatic matching is re-enabled', async () => {
    const {controller, client} = createController({state: {...emptyAnimeMetadataState(), automatic: false}});
    await controller.initialize([media]);
    await controller.confirm(media.id, subject(99, 'Manual choice'));
    const confirmed = controller.getSnapshot().state.records[media.id];
    await controller.updateMedia([{...media, name: 'Renamed - 03.mkv'}]);
    await controller.setAutomatic(true);
    expect(controller.getSnapshot().state.records[media.id]).toEqual(confirmed);
    expect(client.searchSubjects).not.toHaveBeenCalled();
    controller.cancel();
  });

  it('requeues an old matcher-version review record while preserving manual records', async () => {
    const stale: AnimeMetadataStateV1 = {
      ...emptyAnimeMetadataState(),
      records: {
        [media.id]: {
          mediaId: media.id, query: 'Show', status: 'needsReview', updatedAtMs: 1,
          matcherVersion: 0, subject: null, candidates: [], manual: false,
        },
      },
    };
    const {controller, client} = createController({state: stale, subjects: [subject()]});
    await controller.initialize([media]);
    await waitUntil(() => controller.getSnapshot().state.records[media.id]?.status === 'matched');
    expect(client.searchSubjects).toHaveBeenCalledTimes(1);
    controller.cancel();
  });

  it('invalidates an automatic result when parsed season, year or episode changes under the same title', async () => {
    const renamed = {...media, name: 'Show S02E02 (2025).mkv'};
    const priorState: AnimeMetadataStateV1 = {
      ...emptyAnimeMetadataState(),
      records: {[media.id]: {
        mediaId: media.id, query: 'Show', status: 'matched', updatedAtMs: 1,
        matcherVersion: 1, mediaFingerprint: animeMediaFingerprint(media), subject: subject(),
        candidates: [], manual: false,
      }},
    };
    const {controller, client} = createController({state: priorState, subjects: [subject()]});
    await controller.initialize([renamed]);
    await waitUntil(() => client.searchSubjects.mock.calls.length === 1 && controller.getSnapshot().processingMediaId === null);
    expect(controller.getSnapshot().state.records[media.id]).toMatchObject({
      status: 'needsReview', manual: false, mediaFingerprint: animeMediaFingerprint(renamed), subject: null,
    });
    controller.cancel();
  });

  it('cancels queued work on auto-off and discards late responses', async () => {
    const deferred: {resolve?: (page: {total: number; limit: number; offset: number; data: AnimeSubject[]}) => void} = {};
    let requestSignal: AbortSignal | undefined;
    const {controller, client} = createController({
      searchSubjects: signal => new Promise(resolve => {
        requestSignal = signal;
        deferred.resolve = resolve;
      }),
    });
    await controller.initialize([media]);
    await waitUntil(() => deferred.resolve !== undefined);
    await controller.setAutomatic(false);
    expect(requestSignal?.aborted).toBe(true);
    deferred.resolve?.({total: 1, limit: 20, offset: 0, data: [subject()]});
    await waitUntil(() => controller.getSnapshot().processingMediaId === null);
    expect(controller.getSnapshot().state.records[media.id]).toBeUndefined();
    expect(controller.getSnapshot().state.queryCache).toEqual({});
    expect(client.searchSubjects).toHaveBeenCalledTimes(1);
    controller.cancel();
  });

  it('manual confirm/ignore invalidate matching work for active and queued media', async () => {
    const second: ImportedMedia = {
      ...media,
      id: '5268b1a8-7c2b-4052-a7a5-3c5ef806cc64',
      relativePath: 'Imports/5268b1a8-7c2b-4052-a7a5-3c5ef806cc64/Other - 01.mkv',
      name: 'Other - 01.mkv',
    };
    const deferred: {resolve?: (page: {total: number; limit: number; offset: number; data: AnimeSubject[]}) => void} = {};
    const {controller, client} = createController({
      searchSubjects: (_signal, query) => query === 'Show'
        ? new Promise(resolve => { deferred.resolve = resolve; })
        : Promise.resolve({total: 0, limit: 20, offset: 0, data: []}),
    });
    await controller.initialize([media, second]);
    await waitUntil(() => deferred.resolve !== undefined);
    await controller.confirm(media.id, subject(99, 'Manual choice'));
    await controller.ignore(second.id);
    deferred.resolve?.({total: 1, limit: 20, offset: 0, data: [subject()]});
    await waitUntil(() => controller.getSnapshot().processingMediaId === null && controller.getSnapshot().queueCount === 0);
    expect(controller.getSnapshot().state.records[media.id]).toMatchObject({status: 'matched', manual: true, subject: {id: 99}});
    expect(controller.getSnapshot().state.records[second.id]).toMatchObject({status: 'ignored', manual: true});
    expect(controller.getSnapshot().state.queryCache).toEqual({});
    expect(client.searchSubjects).toHaveBeenCalledTimes(1);
    controller.cancel();
  });

  it('rejects an already-aborted manual search signal before making a request', async () => {
    const {controller, client} = createController();
    await controller.initialize([]);
    const request = new AbortController();
    request.abort();
    await expect(controller.searchSubjects('query', request.signal)).rejects.toMatchObject({kind: 'cancelled'});
    expect(client.searchSubjects).not.toHaveBeenCalled();
    controller.cancel();
  });

  it('permits a user-triggered retry when automatic matching is off', async () => {
    const failedMedia: AnimeMetadataStateV1 = {
      ...emptyAnimeMetadataState(),
      automatic: false,
      records: {
        [media.id]: {
          mediaId: media.id, query: 'Show', status: 'failed', updatedAtMs: 1,
          matcherVersion: 1, subject: null, candidates: [], manual: false, error: 'offline',
        },
      },
    };
    const {controller, client} = createController({state: failedMedia, subjects: [subject()]});
    await controller.initialize([media]);
    await controller.retry(media.id);
    await waitUntil(() => controller.getSnapshot().state.records[media.id]?.status === 'matched');
    expect(client.searchSubjects).toHaveBeenCalledTimes(1);
    controller.cancel();
  });

  it('rejects manual confirmation when metadata persistence fails and does not claim it was saved', async () => {
    const {controller} = createController({
      state: {...emptyAnimeMetadataState(), automatic: false},
      save: async () => { throw new Error('disk full'); },
    });
    await controller.initialize([media]);
    await expect(controller.confirm(media.id, subject())).rejects.toThrow('disk full');
    expect(controller.getSnapshot().state.records[media.id]).toBeUndefined();
    expect(controller.getSnapshot().actionError).toBe('disk full');
    controller.cancel();
  });

  it('surfaces metadata compaction warnings and adopts the compacted store snapshot', async () => {
    const {controller} = createController({
      state: {...emptyAnimeMetadataState(), automatic: false},
      save: async state => ({state: {...state, queryCache: {}}, warning: 'reviewCandidatesPruned'}),
    });
    await controller.initialize([media]);
    await controller.confirm(media.id, subject());
    expect(controller.getSnapshot().storageWarning).toContain('已清理部分待确认候选快照');
    expect(controller.getSnapshot().state.records[media.id].manual).toBe(true);
    controller.cancel();
  });

  it('does not let an earlier async write clobber a later manual confirmation', async () => {
    const second: ImportedMedia = {
      ...media,
      id: '5268b1a8-7c2b-4052-a7a5-3c5ef806cc64',
      relativePath: 'Imports/5268b1a8-7c2b-4052-a7a5-3c5ef806cc64/Other.mkv',
      name: 'Other.mkv',
    };
    const pending: Array<{
      state: AnimeMetadataStateV1;
      resolve: (result: {state: AnimeMetadataStateV1; warning: null}) => void;
    }> = [];
    const {controller} = createController({
      state: {...emptyAnimeMetadataState(), automatic: false},
      save: state => new Promise(resolve => pending.push({state, resolve})),
    });
    await controller.initialize([media, second]);
    const firstWrite = controller.confirm(media.id, subject(99, 'First confirmation'));
    await waitUntil(() => pending.length === 1);
    const secondWrite = controller.confirm(second.id, subject(100, 'Second confirmation'));
    pending[0].resolve({state: pending[0].state, warning: null});
    await firstWrite;
    await waitUntil(() => pending.length === 2);
    pending[1].resolve({state: pending[1].state, warning: null});
    await secondWrite;
    expect(controller.getSnapshot().state.records[media.id].subject?.id).toBe(99);
    expect(controller.getSnapshot().state.records[second.id].subject?.id).toBe(100);
    controller.cancel();
  });

  it('confirms a group with one save and preserves per-file manual choices', async () => {
    const second: ImportedMedia = {...media, id: '5268b1a8-7c2b-4052-a7a5-3c5ef806cc64', name: 'Show - 04.mkv'};
    const state: AnimeMetadataStateV1 = {
      ...emptyAnimeMetadataState(), automatic: false,
      records: {[media.id]: {
        mediaId: media.id, query: 'Show', status: 'matched', updatedAtMs: 1, matcherVersion: 1,
        subject: subject(90, 'Personal choice'), candidates: [], manual: true,
      }},
    };
    const {controller, save} = createController({state});
    await controller.initialize([media, second]);
    const result = await controller.confirmMany([media.id, second.id], subject(99, 'Group choice'));
    expect(result).toEqual({appliedCount: 1, preservedManualCount: 1});
    expect(save).toHaveBeenCalledTimes(1);
    expect(controller.getSnapshot().state.records[media.id].subject?.id).toBe(90);
    expect(controller.getSnapshot().state.records[second.id]).toMatchObject({manual: true, subject: {id: 99}});
    controller.cancel();
  });

  it('rolls back an entire group decision when its single save fails', async () => {
    const second: ImportedMedia = {...media, id: '5268b1a8-7c2b-4052-a7a5-3c5ef806cc64', name: 'Show - 04.mkv'};
    const {controller, save} = createController({
      state: {...emptyAnimeMetadataState(), automatic: false},
      save: async () => { throw new Error('disk full'); },
    });
    await controller.initialize([media, second]);
    await expect(controller.ignoreMany([media.id, second.id])).rejects.toThrow('disk full');
    expect(save).toHaveBeenCalledTimes(1);
    expect(controller.getSnapshot().state.records).toEqual({});
    expect(controller.getSnapshot().actionError).toBe('disk full');
    controller.cancel();
  });

  it('restores an interrupted manual retry queue entry after a failed group action', async () => {
    const failedState: AnimeMetadataStateV1 = {
      ...emptyAnimeMetadataState(), automatic: false,
      records: {[media.id]: {
        mediaId: media.id, query: 'Show', status: 'failed', updatedAtMs: 1, matcherVersion: 1,
        subject: null, candidates: [], manual: false, error: 'offline',
      }},
    };
    let firstResolve: ((page: {total: number; limit: number; offset: number; data: AnimeSubject[]}) => void) | undefined;
    let requestCount = 0;
    const {controller, client} = createController({
      state: failedState,
      searchSubjects: async () => {
        requestCount += 1;
        if (requestCount === 1) return new Promise(resolve => { firstResolve = resolve; });
        return {total: 0, limit: 20, offset: 0, data: []};
      },
      save: async () => { throw new Error('disk full'); },
    });
    await controller.initialize([media]);
    await controller.retry(media.id);
    await waitUntil(() => firstResolve !== undefined);
    await expect(controller.ignoreMany([media.id])).rejects.toThrow('disk full');
    firstResolve?.({total: 0, limit: 20, offset: 0, data: []});
    await waitUntil(() => requestCount === 2 && controller.getSnapshot().processingMediaId === null);
    expect(client.searchSubjects).toHaveBeenCalledTimes(2);
    expect(controller.getSnapshot().state.records[media.id]).toMatchObject({status: 'notFound', manual: false});
    controller.cancel();
  });

  it('bypasses cached empty negative query results on manual retry', async () => {
    const now = Date.now();
    const state: AnimeMetadataStateV1 = {
      ...emptyAnimeMetadataState(),
      automatic: false,
      records: {[media.id]: {
        mediaId: media.id, query: 'Show', status: 'notFound', updatedAtMs: 1, matcherVersion: 2,
        subject: null, candidates: [], manual: false,
      }},
      queryCache: {
        show: {query: 'show', subjects: [], total: 0, offset: 0, fetchedAtMs: now, expiresAtMs: now + 100_000},
      },
    };
    const {controller, client} = createController({state, subjects: [subject()]});
    await controller.initialize([media]);
    await controller.retry(media.id);
    await waitUntil(() => controller.getSnapshot().state.records[media.id]?.status === 'matched');
    expect(client.searchSubjects).toHaveBeenCalledTimes(1);
    controller.cancel();
  });

  it('preserves manual Bangumi matches and ignore decisions across media catalog clears while pruning automatic records', async () => {
    const manualIgnored: ImportedMedia = {...media, id: '5268b1a8-7c2b-4052-a7a5-3c5ef806cc64', name: 'Ignored.mkv'};
    const autoMatched: ImportedMedia = {...media, id: 'c8f4b211-8d3e-4b2a-91d2-6b9011223344', name: 'Auto.mkv'};
    const now = Date.now();
    const state: AnimeMetadataStateV1 = {
      ...emptyAnimeMetadataState(),
      automatic: false,
      records: {
        [media.id]: {
          mediaId: media.id, query: 'Show', status: 'matched', updatedAtMs: now, matcherVersion: 2,
          subject: subject(90, 'Manual match'), candidates: [], manual: true,
        },
        [manualIgnored.id]: {
          mediaId: manualIgnored.id, query: 'Ignored', status: 'ignored', updatedAtMs: now, matcherVersion: 2,
          subject: null, candidates: [], manual: true,
        },
        [autoMatched.id]: {
          mediaId: autoMatched.id, query: 'Auto', status: 'matched', updatedAtMs: now, matcherVersion: 2,
          subject: subject(12, 'Auto match'), candidates: [], manual: false,
        },
      },
    };
    const {controller} = createController({state});
    await controller.initialize([media, manualIgnored, autoMatched]);
    await controller.updateMedia([]);
    const records = controller.getSnapshot().state.records;
    expect(records[media.id]?.manual).toBe(true);
    expect(records[media.id]?.subject?.id).toBe(90);
    expect(records[manualIgnored.id]?.status).toBe('ignored');
    expect(records[autoMatched.id]).toBeUndefined();
    controller.cancel();
  });
});
