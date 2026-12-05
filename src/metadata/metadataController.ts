import type {ImportedMedia} from '../media/libraryState';
import {parseAnimeFilename} from '../media/animeFilename';
import {BangumiApiError, BangumiClient, type BangumiPage} from './bangumiClient';
import {
  emptyAnimeMetadataState,
  metadataQueryKey,
  type AnimeMetadataRecord,
  type AnimeMetadataStateV1,
  type AnimeQueryCacheEntry,
  type AnimeSubject,
} from './animeModels';
import {animeMediaFingerprint, exactAnimeMatches, ANIME_MATCHER_VERSION} from './metadataMatcher';
import {
  type AnimeMetadataSaveWarning,
  ANIME_METADATA_QUERY_CACHE_TTL_MS,
  loadAnimeMetadataSnapshot,
  saveAnimeMetadata,
} from './metadataStore';

type MetadataClient = Pick<BangumiClient, 'searchSubjects' | 'getSubject'>;
type QueuedMedia = {media: ImportedMedia; manual: boolean; bypassNegativeCache?: boolean};
type InterruptedWork = {work: QueuedMedia; index: number};
type ControllerDependencies = {
  client?: MetadataClient;
  load?: typeof loadAnimeMetadataSnapshot;
  save?: (state: AnimeMetadataStateV1) => ReturnType<typeof saveAnimeMetadata>;
  now?: () => number;
};

export type MetadataControllerSnapshot = {
  state: AnimeMetadataStateV1;
  queueCount: number;
  processingMediaId: string | null;
  storageWarning: string | null;
  actionError: string | null;
};

export type MetadataBatchResult = {appliedCount: number; preservedManualCount: number};

type MetadataStorageWarningKind = 'unsupportedSchema' | 'corruptSnapshot' | 'compaction' | null;

const UNSUPPORTED_SCHEMA_WARNING = '资料缓存版本不受支持；为保护现有数据，当前无法保存资料。';
const CORRUPT_SNAPSHOT_WARNING = '资料缓存损坏；可重新建立本地匹配资料。';
const DRAIN_PERSIST_BATCH_SIZE = 10;

const emptySnapshot = (): MetadataControllerSnapshot => ({
  state: emptyAnimeMetadataState(),
  queueCount: 0,
  processingMediaId: null,
  storageWarning: null,
  actionError: null,
});

/** Coordinates conservative, serial Bangumi matching without owning media identity/playback. */
export class MetadataController {
  private readonly client: MetadataClient;
  private readonly load: typeof loadAnimeMetadataSnapshot;
  private readonly save: typeof saveAnimeMetadata;
  private readonly now: () => number;
  private snapshot = emptySnapshot();
  private storageWarningKind: MetadataStorageWarningKind = null;
  private listeners = new Set<() => void>();
  private media: ImportedMedia[] = [];
  private mediaSignature = '';
  private queue: QueuedMedia[] = [];
  private running = false;
  private disposed = false;
  private initialized = false;
  private initializing = false;
  private generation = 0;
  private activeRequest: AbortController | null = null;
  private activeMediaId: string | null = null;
  private activeWork: QueuedMedia | null = null;
  private mediaRequestRevisions = new Map<string, number>();
  private stateRevision = 0;
  private manualSearch: AbortController | null = null;
  private writeQueue: Promise<void> = Promise.resolve();

  constructor(dependencies: ControllerDependencies = {}) {
    this.client = dependencies.client ?? new BangumiClient({});
    this.load = dependencies.load ?? loadAnimeMetadataSnapshot;
    this.save = dependencies.save ?? saveAnimeMetadata;
    this.now = dependencies.now ?? Date.now;
  }

  getSnapshot = (): MetadataControllerSnapshot => this.snapshot;

  subscribe = (listener: () => void): (() => void) => {
    this.listeners.add(listener);
    return () => this.listeners.delete(listener);
  };

  async initialize(media: ImportedMedia[]): Promise<void> {
    if (this.initialized) return this.updateMedia(media);
    if (this.initializing) throw new Error('本地番剧资料正在初始化，请稍后重试。');
    this.initializing = true;
    try {
      const loaded = await this.load();
      if (this.disposed) return;
      this.storageWarningKind = loaded.warning;
      this.snapshot = {
        ...this.snapshot,
        state: loaded.state,
        storageWarning: loaded.warning === 'unsupportedSchema'
          ? UNSUPPORTED_SCHEMA_WARNING
          : loaded.warning === 'corruptSnapshot'
            ? CORRUPT_SNAPSHOT_WARNING
            : null,
      };
      this.publish();
      await this.updateMediaInternal(media);
      this.initialized = true;
    } finally {
      this.initializing = false;
    }
  }

  async updateMedia(media: ImportedMedia[]): Promise<void> {
    this.assertInitialized();
    return this.updateMediaInternal(media);
  }

  private async updateMediaInternal(media: ImportedMedia[]): Promise<void> {
    const signature = media.map(item => `${item.id}\0${item.name}`).sort().join('\n');
    if (signature === this.mediaSignature) return;
    this.mediaSignature = signature;
    this.media = media.slice();
    this.generation += 1;
    this.activeRequest?.abort();
    this.activeRequest = null;
    this.activeMediaId = null;
    this.queue = [];

    const validIds = new Set(media.map(item => item.id));
    const records = Object.fromEntries(
      Object.entries(this.snapshot.state.records).filter(([id, record]) => validIds.has(id) || record.manual),
    );
    const state = {...this.snapshot.state, records};
    const changed = Object.keys(records).length !== Object.keys(this.snapshot.state.records).length;
    if (changed) this.stateRevision += 1;
    this.snapshot = {...this.snapshot, state, processingMediaId: null};
    if (changed) await this.persist();
    if (this.snapshot.state.automatic) this.enqueueEligible(media);
    this.publish();
    this.drainQueue().catch(() => undefined);
  }

  async setAutomatic(enabled: boolean): Promise<void> {
    this.assertInitialized();
    if (this.snapshot.state.automatic === enabled) return;
    const previous = this.snapshot.state.automatic;
    this.generation += 1;
    this.activeRequest?.abort();
    this.activeRequest = null;
    this.activeMediaId = null;
    this.queue = [];
    this.snapshot = {
      ...this.snapshot,
      state: {...this.snapshot.state, automatic: enabled},
      processingMediaId: null,
      queueCount: 0,
      actionError: null,
    };
    this.stateRevision += 1;
    try {
      await this.persist(true);
    } catch (error) {
      this.snapshot = {
        ...this.snapshot,
        state: {...this.snapshot.state, automatic: previous},
      };
      this.publish();
      if (previous) {
        this.enqueueEligible(this.media);
        this.drainQueue().catch(() => undefined);
      }
      throw error;
    }
    if (enabled) this.enqueueEligible(this.media);
    this.publish();
    this.drainQueue().catch(() => undefined);
  }

  async retry(mediaId: string): Promise<void> {
    this.assertInitialized();
    const media = this.media.find(item => item.id === mediaId);
    const record = this.snapshot.state.records[mediaId];
    if (!media || record?.manual) return;
    if (record && record.status !== 'failed' && record.status !== 'notFound') return;
    this.queue = this.queue.filter(item => item.media.id !== mediaId);
    this.queue.push({media, manual: true, bypassNegativeCache: true});
    this.publish();
    this.drainQueue().catch(() => undefined);
  }

  async retryFailed(): Promise<void> {
    this.assertInitialized();
    for (const record of Object.values(this.snapshot.state.records)) {
      if (record.status === 'failed' || record.status === 'notFound') {
        await this.retry(record.mediaId);
      }
    }
  }

  async searchSubjects(query: string, signal?: AbortSignal): Promise<AnimeSubject[]> {
    const page = await this.searchSubjectsPage(query, {limit: 20, offset: 0}, signal);
    return page.data;
  }

  async searchSubjectsPage(
    query: string,
    page: {limit?: number; offset?: number} = {},
    signal?: AbortSignal,
  ): Promise<BangumiPage<AnimeSubject>> {
    this.assertInitialized();
    const normalized = query.trim();
    const limit = Math.max(1, Math.min(20, Math.floor(page.limit ?? 20)));
    const offset = Math.max(0, Math.floor(page.offset ?? 0));
    if (normalized.length < 2) return {total: 0, limit: 0, offset: 0, data: []};
    if (signal?.aborted) throw new BangumiApiError('Bangumi 请求已取消。', 'cancelled');
    this.manualSearch?.abort();
    const controller = new AbortController();
    this.manualSearch = controller;
    const forwardAbort = () => controller.abort();
    signal?.addEventListener('abort', forwardAbort, {once: true});
    try {
      if (offset === 0) {
        const cached = this.cachedQuery(normalized);
        if (cached) return {total: cached.total, limit, offset: 0, data: cached.subjects};
      }
      const response = await this.client.searchSubjects(normalized, {limit, offset}, {signal: controller.signal});
      if (controller.signal.aborted || this.disposed) return {total: response.total, limit, offset, data: []};
      if (offset === 0) {
        this.cacheQuery(normalized, response.data, response.total, response.offset);
        await this.persist();
      }
      return response;
    } finally {
      signal?.removeEventListener('abort', forwardAbort);
      if (this.manualSearch === controller) this.manualSearch = null;
    }
  }

  cancelManualSearch(): void {
    this.manualSearch?.abort();
    this.manualSearch = null;
  }

  async getSubject(subjectId: number, signal?: AbortSignal): Promise<AnimeSubject> {
    const subject = await this.client.getSubject(subjectId, {signal});
    if (subject.type !== 2) throw new Error('只支持关联 Bangumi 动画作品。');
    return subject;
  }

  async confirm(mediaId: string, subject: AnimeSubject): Promise<void> {
    const media = this.media.find(item => item.id === mediaId);
    if (!media) throw new Error('本地媒体已不存在，请刷新后重试。');
    if (this.storageWarningKind === 'unsupportedSchema') {
      throw new Error(this.snapshot.storageWarning ?? UNSUPPORTED_SCHEMA_WARNING);
    }
    if (!Number.isSafeInteger(subject.id) || subject.id <= 0 || subject.type !== 2) {
      throw new Error('只支持关联 Bangumi 动画作品。');
    }
    await this.confirmMany([mediaId], subject);
  }

  async ignore(mediaId: string): Promise<void> {
    const media = this.media.find(item => item.id === mediaId);
    if (!media) return;
    if (this.storageWarningKind === 'unsupportedSchema') {
      throw new Error(this.snapshot.storageWarning ?? UNSUPPORTED_SCHEMA_WARNING);
    }
    await this.ignoreMany([mediaId]);
  }

  /** Apply one confirmed subject to a group in one persistence transaction. Existing per-file manual choices win. */
  async confirmMany(mediaIds: string[], subject: AnimeSubject): Promise<MetadataBatchResult> {
    this.assertWritable();
    this.assertSubject(subject);
    const ids = [...new Set(mediaIds)];
    const groupAction = ids.length > 1;
    const targets = ids.map(mediaId => {
      const media = this.media.find(item => item.id === mediaId);
      if (!media) throw new Error('本地媒体已不存在，请刷新后重试。');
      return {media, previous: this.snapshot.state.records[mediaId]};
    }).filter(({previous}) => !(groupAction && previous?.manual));
    if (targets.length === 0) return {appliedCount: 0, preservedManualCount: ids.length};
    const interrupted = this.capturePendingWork(new Set(targets.map(({media}) => media.id)));
    targets.forEach(({media}) => this.invalidateMediaWork(media.id, false));
    const records = {...this.snapshot.state.records};
    const applied = targets.map(({media, previous}) => {
      const record = this.makeRecord(media, 'matched', subject, [], true);
      records[media.id] = record;
      return {mediaId: media.id, record, previous};
    });
    this.replaceRecords(records);
    try {
      await this.persist(true);
    } catch (error) {
      this.restoreRecords(applied);
      this.restoreInterruptedWork(interrupted);
      throw error;
    }
    return {appliedCount: applied.length, preservedManualCount: ids.length - applied.length};
  }

  /** Ignore a group in one persistence transaction while preserving prior per-file manual decisions. */
  async ignoreMany(mediaIds: string[]): Promise<MetadataBatchResult> {
    this.assertWritable();
    const ids = [...new Set(mediaIds)];
    const groupAction = ids.length > 1;
    const targets = ids.map(mediaId => {
      const media = this.media.find(item => item.id === mediaId);
      if (!media) throw new Error('本地媒体已不存在，请刷新后重试。');
      return {media, previous: this.snapshot.state.records[mediaId]};
    }).filter(({previous}) => !(groupAction && previous?.manual));
    if (targets.length === 0) return {appliedCount: 0, preservedManualCount: ids.length};
    const interrupted = this.capturePendingWork(new Set(targets.map(({media}) => media.id)));
    targets.forEach(({media}) => this.invalidateMediaWork(media.id, false));
    const records = {...this.snapshot.state.records};
    const applied = targets.map(({media, previous}) => {
      const record = this.makeRecord(media, 'ignored', null, [], true);
      records[media.id] = record;
      return {mediaId: media.id, record, previous};
    });
    this.replaceRecords(records);
    try {
      await this.persist(true);
    } catch (error) {
      this.restoreRecords(applied);
      this.restoreInterruptedWork(interrupted);
      throw error;
    }
    return {appliedCount: applied.length, preservedManualCount: ids.length - applied.length};
  }

  cancel(): void {
    this.disposed = true;
    this.generation += 1;
    this.activeRequest?.abort();
    this.manualSearch?.abort();
    this.activeRequest = null;
    this.activeMediaId = null;
    this.activeWork = null;
    this.manualSearch = null;
    this.queue = [];
    this.listeners.clear();
  }

  private enqueueEligible(media: ImportedMedia[]): void {
    if (!this.snapshot.state.automatic || this.storageWarningKind === 'unsupportedSchema') return;
    const records = this.snapshot.state.records;
    for (const item of media) {
      const query = parseAnimeFilename(item.name).title.trim();
      if (!query) continue;
      const current = records[item.id];
      const identityMatches = current?.mediaFingerprint === animeMediaFingerprint(item);
      if (current?.manual) continue;
      if (current?.status === 'needsReview' && current.query === query && current.matcherVersion === ANIME_MATCHER_VERSION && identityMatches) continue;
      if (current?.status === 'failed' && current.query === query && identityMatches) continue;
      if (current?.status === 'notFound' && current.query === query && current.matcherVersion === ANIME_MATCHER_VERSION && identityMatches) continue;
      if (current?.status === 'matched' && current.query === query && current.matcherVersion === ANIME_MATCHER_VERSION && identityMatches) continue;
      if (!this.queue.some(queued => queued.media.id === item.id)) this.queue.push({media: item, manual: false});
    }
    this.snapshot = {...this.snapshot, queueCount: this.queue.length};
  }

  private async drainQueue(): Promise<void> {
    if (this.running || this.disposed) return;
    this.running = true;
    let pendingPersistCount = 0;
    try {
      while (this.queue.length > 0 && !this.disposed) {
        const queued = this.queue[0];
        if (!queued.manual && !this.snapshot.state.automatic) break;
        const currentWork = this.queue.shift();
        const item = currentWork?.media;
        if (!item || !this.media.some(current => current.id === item.id && current.name === item.name)) continue;
        const generation = this.generation;
        const mediaRevision = this.mediaRequestRevisions.get(item.id) ?? 0;
        const controller = new AbortController();
        this.activeRequest = controller;
        this.activeMediaId = item.id;
        this.activeWork = currentWork ?? null;
        this.snapshot = {
          ...this.snapshot,
          queueCount: this.queue.length,
          processingMediaId: item.id,
        };
        this.publish();
        const query = parseAnimeFilename(item.name).title.trim();
        try {
          const cached = this.cachedQuery(query);
          const skipCachedNegative = Boolean(currentWork?.bypassNegativeCache && cached && cached.subjects.length === 0);
          const page = cached && !skipCachedNegative
            ? {total: cached.total, offset: cached.offset, data: cached.subjects}
            : await this.client.searchSubjects(query, {limit: 20, offset: 0}, {signal: controller.signal});
          const results = page.data;
          if (!this.isCurrent(generation, mediaRevision, item, controller)) continue;
          if (!cached || skipCachedNegative) this.cacheQuery(query, results, page.total, page.offset);
          const exact = exactAnimeMatches(item, results);
          const complete = page.offset === 0 && page.total !== null && page.total === results.length;
          let record: AnimeMetadataRecord;
          if (complete && exact.subjects.length === 1 && exact.eligibleSubjects.length === 1) {
            record = this.makeRecord(item, 'matched', exact.eligibleSubjects[0], [], false);
          } else if (results.length > 0) {
            record = this.makeRecord(
              item, 'needsReview', null, results.filter(value => value.type === 2), false,
              complete ? undefined : '搜索结果未完整加载，需要手动确认候选。',
            );
          } else if (!complete && page.total !== 0) {
            record = this.makeRecord(item, 'needsReview', null, [], false, '搜索结果未完整加载，需要手动搜索或确认。');
          } else {
            record = this.makeRecord(item, 'notFound', null, [], false);
          }
          this.setRecord(record);
          pendingPersistCount += 1;
          if (pendingPersistCount >= DRAIN_PERSIST_BATCH_SIZE) {
            pendingPersistCount = 0;
            await this.persist();
          }
        } catch (error) {
          if (!this.isCurrent(generation, mediaRevision, item, controller)) continue;
          if (error instanceof BangumiApiError && error.kind === 'cancelled') continue;
          this.setRecord(this.makeRecord(
            item,
            'failed',
            null,
            [],
            false,
            error instanceof Error ? error.message : 'Bangumi 资料读取失败。',
          ));
          pendingPersistCount += 1;
          if (pendingPersistCount >= DRAIN_PERSIST_BATCH_SIZE) {
            pendingPersistCount = 0;
            await this.persist();
          }
        } finally {
          if (this.activeRequest === controller) this.activeRequest = null;
          if (this.activeMediaId === item.id) {
            this.activeMediaId = null;
            this.activeWork = null;
          }
          if (this.snapshot.processingMediaId === item.id) {
            this.snapshot = {...this.snapshot, processingMediaId: null};
            this.publish();
          }
        }
      }
      if (pendingPersistCount > 0 && !this.disposed) {
        pendingPersistCount = 0;
        await this.persist();
      }
    } finally {
      this.running = false;
      this.snapshot = {...this.snapshot, queueCount: this.queue.length, processingMediaId: null};
      this.publish();
      if (this.queue.length > 0 && (this.snapshot.state.automatic || this.queue[0].manual) && !this.disposed) {
        this.drainQueue().catch(() => undefined);
      }
    }
  }

  private isCurrent(generation: number, mediaRevision: number, item: ImportedMedia, controller: AbortController): boolean {
    const record = this.snapshot.state.records[item.id];
    return !this.disposed && !controller.signal.aborted && generation === this.generation &&
      mediaRevision === (this.mediaRequestRevisions.get(item.id) ?? 0) && !record?.manual &&
      this.media.some(current => current.id === item.id && current.name === item.name);
  }

  private assertWritable(): void {
    this.assertInitialized();
    if (this.storageWarningKind === 'unsupportedSchema') {
      throw new Error(this.snapshot.storageWarning ?? UNSUPPORTED_SCHEMA_WARNING);
    }
  }

  private assertInitialized(): void {
    if (!this.initialized) throw new Error('本地番剧资料尚未初始化完成，请稍后重试。');
  }

  private assertSubject(subject: AnimeSubject): void {
    if (!Number.isSafeInteger(subject.id) || subject.id <= 0 || subject.type !== 2) {
      throw new Error('只支持关联 Bangumi 动画作品。');
    }
  }

  private capturePendingWork(mediaIds: Set<string>): InterruptedWork[] {
    const captured = this.queue.flatMap((work, index) => mediaIds.has(work.media.id) ? [{work, index}] : []);
    if (this.activeWork && mediaIds.has(this.activeWork.media.id)) captured.unshift({work: this.activeWork, index: -1});
    return captured;
  }

  private restoreInterruptedWork(interrupted: InterruptedWork[]): void {
    if (interrupted.length === 0 || this.disposed) return;
    const recovered = interrupted
      .filter(({work}) => work.manual || this.snapshot.state.automatic)
      .filter(({work}) => this.media.some(item => item.id === work.media.id && item.name === work.media.name))
      .sort((left, right) => left.index - right.index);
    const active = recovered.filter(item => item.index < 0);
    const queued = recovered.filter(item => item.index >= 0);
    for (const {work} of active) {
      if (!this.queue.some(queuedWork => queuedWork.media.id === work.media.id)) this.queue.unshift(work);
    }
    for (const {work, index} of queued) {
      if (this.queue.some(queuedWork => queuedWork.media.id === work.media.id)) continue;
      const adjustedIndex = index + active.length;
      this.queue.splice(Math.max(0, Math.min(adjustedIndex, this.queue.length)), 0, work);
    }
    this.snapshot = {...this.snapshot, queueCount: this.queue.length};
    this.publish();
    this.drainQueue().catch(() => undefined);
  }

  private invalidateMediaWork(mediaId: string, publish = true): void {
    this.mediaRequestRevisions.set(mediaId, (this.mediaRequestRevisions.get(mediaId) ?? 0) + 1);
    this.queue = this.queue.filter(item => item.media.id !== mediaId);
    const activeForMedia = this.activeMediaId === mediaId;
    if (activeForMedia) this.activeRequest?.abort();
    this.snapshot = {
      ...this.snapshot,
      queueCount: this.queue.length,
      ...(activeForMedia ? {processingMediaId: null} : {}),
    };
    if (publish) this.publish();
  }

  private makeRecord(
    media: ImportedMedia,
    status: AnimeMetadataRecord['status'],
    subject: AnimeSubject | null,
    candidates: AnimeSubject[],
    manual: boolean,
    error?: string,
  ): AnimeMetadataRecord {
    return {
      mediaId: media.id,
      query: parseAnimeFilename(media.name).title.trim(),
      status,
      updatedAtMs: this.now(),
      matcherVersion: ANIME_MATCHER_VERSION,
      mediaFingerprint: animeMediaFingerprint(media),
      subject,
      candidates: candidates.slice(0, 10),
      manual,
      ...(error ? {error: error.slice(0, 500)} : {}),
    };
  }

  private setRecord(record: AnimeMetadataRecord): void {
    this.snapshot = {
      ...this.snapshot,
      state: {
        ...this.snapshot.state,
        records: {...this.snapshot.state.records, [record.mediaId]: record},
      },
      actionError: null,
    };
    this.stateRevision += 1;
    this.publish();
  }

  private replaceRecords(records: Record<string, AnimeMetadataRecord>): void {
    this.snapshot = {
      ...this.snapshot,
      state: {...this.snapshot.state, records},
      queueCount: this.queue.length,
      actionError: null,
    };
    this.stateRevision += 1;
    this.publish();
  }

  private restoreRecords(applied: Array<{mediaId: string; record: AnimeMetadataRecord; previous: AnimeMetadataRecord | undefined}>): void {
    const records = {...this.snapshot.state.records};
    let changed = false;
    for (const {mediaId, record, previous} of applied) {
      if (records[mediaId] !== record) continue;
      if (previous) records[mediaId] = previous;
      else delete records[mediaId];
      changed = true;
    }
    if (changed) {
      this.snapshot = {...this.snapshot, state: {...this.snapshot.state, records}};
      this.stateRevision += 1;
      this.publish();
    }
  }

  private cachedQuery(query: string): AnimeQueryCacheEntry | null {
    const entry = this.snapshot.state.queryCache[metadataQueryKey(query)];
    return entry && entry.expiresAtMs > this.now() ? entry : null;
  }

  private cacheQuery(query: string, subjects: AnimeSubject[], total: number | null, offset: number | null): void {
    const now = this.now();
    const key = metadataQueryKey(query);
    const entry: AnimeQueryCacheEntry = {
      query: key,
      subjects: subjects.filter(subject => subject.type === 2).slice(0, 20),
      total,
      offset,
      fetchedAtMs: now,
      expiresAtMs: now + ANIME_METADATA_QUERY_CACHE_TTL_MS,
    };
    this.snapshot = {
      ...this.snapshot,
      state: {...this.snapshot.state, queryCache: {...this.snapshot.state.queryCache, [key]: entry}},
    };
    this.stateRevision += 1;
  }

  private async persist(rejectOnError = false): Promise<void> {
    if (this.storageWarningKind === 'unsupportedSchema') {
      const error = new Error(this.snapshot.storageWarning ?? UNSUPPORTED_SCHEMA_WARNING);
      this.snapshot = {...this.snapshot, actionError: error.message};
      this.publish();
      if (rejectOnError) throw error;
      return;
    }
    this.writeQueue = this.writeQueue
      .catch(() => undefined)
      .then(async () => {
        const savingState = this.snapshot.state;
        const savingRevision = this.stateRevision;
        const result = await this.save(savingState);
        const warning = saveWarningMessage(result.warning);
        const previousWarning = this.snapshot.storageWarning;
        const previousKind = this.storageWarningKind;
        this.storageWarningKind = result.warning
          ? 'compaction'
          : previousKind === 'corruptSnapshot'
            ? null
            : previousKind;
        this.snapshot = {
          ...this.snapshot,
          state: this.stateRevision === savingRevision
            ? result.state
            : mergeCompactedSnapshot(savingState, result.state, this.snapshot.state),
          storageWarning: warning ?? (previousKind === 'corruptSnapshot' ? null : previousWarning),
          actionError: null,
        };
        this.publish();
      })
      .catch(error => {
        this.snapshot = {
          ...this.snapshot,
          actionError: error instanceof Error ? error.message : '资料缓存保存失败。',
        };
        this.publish();
        throw error;
      });
    try {
      await this.writeQueue;
    } catch (error) {
      if (rejectOnError) throw error;
    }
  }

  private publish(): void {
    for (const listener of this.listeners) listener();
  }
}

function saveWarningMessage(warning: AnimeMetadataSaveWarning | null): string | null {
  switch (warning) {
    case 'queryCachePruned':
      return '本地缓存接近上限，已清理可重建的查询缓存；作品关联保留。';
    case 'reviewCandidatesPruned':
      return '本地缓存接近上限，已清理部分待确认候选快照；需要时可重新搜索。人工及已匹配关联保留。';
    case 'unmatchedRecordsPruned':
      return '本地缓存空间不足，已清理部分未确认状态；人工及已匹配关联保留。';
    default:
      return null;
  }
}

function mergeCompactedSnapshot(
  submitted: AnimeMetadataStateV1,
  persisted: AnimeMetadataStateV1,
  current: AnimeMetadataStateV1,
): AnimeMetadataStateV1 {
  const records = {...current.records};
  for (const [mediaId, submittedRecord] of Object.entries(submitted.records)) {
    if (current.records[mediaId] !== submittedRecord) continue;
    const persistedRecord = persisted.records[mediaId];
    if (persistedRecord) records[mediaId] = persistedRecord;
    else delete records[mediaId];
  }
  return {...current, records};
}
