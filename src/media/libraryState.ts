export type RemoteSubtitleEntry = {
  url: string;
  title: string;
  isDefault?: boolean;
};

export type ImportedMedia = {
  id: string;
  relativePath: string;
  name: string;
  importedAtMs: number;
  /** Additive marker for rows backed by a separately persisted folder bookmark or transient remote stream. */
  sourceKind?: 'folder' | 'reference' | 'remote';
  folderEntryId?: string;
  referenceSourceId?: string;
  /** Transient only: remote media server playback fields are never persisted into @orvex/library/v1. */
  remoteServerKind?: 'emby' | 'jellyfin' | 'openlist' | 'webdav' | 'thunder';
  remoteServerId?: string;
  remoteItemId?: string;
  remoteMediaSourceId?: string;
  remoteSubtitles?: RemoteSubtitleEntry[];
  /** Transient Keychain key & username for WebDAV HTTP Basic Auth (never persisted or logged). */
  remoteHttpAuthKey?: string;
  remoteHttpAuthUser?: string;
  remoteHttpUserAgent?: string;
  /** Transient only: private reference grants are never serialized here. */
  fileGrant?: string;
  fileIdentity?: string;
  folderRootId?: string;
  /** Root-relative path. The bookmark itself is never stored in the library row. */
  folderPath?: string;
  /** Transient UI/native handoff only; folder bookmarks remain in folders/v1. */
  folderGrant?: string;
  available?: boolean;
};

export type PlaybackRecord = {
  mediaId: string;
  positionMs: number;
  durationMs: number;
  updatedAtMs: number;
  /** Definitive natural EOF, not inferred from progress or a stop. */
  completed?: boolean;
};

export function hasStartedPlayback(record: PlaybackRecord): boolean {
  return Boolean(record.completed) || (Number.isFinite(record.positionMs) && record.positionMs > 0);
}

export function isCompletedPlayback(record: PlaybackRecord): boolean {
  return Boolean(record.completed) ||
    (Number.isFinite(record.durationMs) && record.durationMs > 0 &&
      Number.isFinite(record.positionMs) && record.positionMs / record.durationMs >= 0.9);
}

export function playbackProgressRatio(record: PlaybackRecord): number {
  if (record.completed) return 1;
  if (!Number.isFinite(record.durationMs) || record.durationMs <= 0 || !Number.isFinite(record.positionMs)) {
    return 0;
  }
  return Math.max(0, Math.min(1, record.positionMs / record.durationMs));
}

export function isContinuingPlayback(record: PlaybackRecord): boolean {
  const tail = Math.min(1000, record.durationMs * 0.01);
  return !record.completed && record.positionMs > 0 && record.positionMs < record.durationMs - tail;
}

export type CatalogSource =
  | {kind: 'reference'; sourceId: string; mediaId: string; canonicalIdentity?: string}
  | {kind: 'folder'; rootId: string; entryId: string; mediaId: string; canonicalIdentity?: string};

export function validCanonicalIdentity(value: unknown): value is string {
  return typeof value === 'string' && /^v1:document:[^:\s]+:[0-9]+$/.test(value);
}

export type LibraryStateV1 = {
  schemaVersion: 1;
  media: ImportedMedia[];
  history: PlaybackRecord[];
  catalogSources?: CatalogSource[];
};

export const emptyLibraryState = (): LibraryStateV1 => ({
  schemaVersion: 1,
  media: [],
  history: [],
});

function isObject(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

function validRelativePath(value: unknown): value is string {
  if (typeof value !== 'string') return false;
  const parts = value.split('/');
  return (
    parts.length === 3 &&
    parts[0] === 'Imports' &&
    /^[0-9a-f-]{36}$/i.test(parts[1]) &&
    parts[2].length > 0 &&
    !/[\\/\p{Cc}]/u.test(parts[2]) &&
    parts[2] !== '.' &&
    parts[2] !== '..'
  );
}

function validFolderMedia(value: unknown): value is ImportedMedia {
  if (!isObject(value)) return false;
  const parts = typeof value.relativePath === 'string' ? value.relativePath.split('/') : [];
  const validPath = parts.length === 3 && parts[0] === 'Folders' &&
    /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(parts[1]) &&
    /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(parts[2]);
  const folderPathValid = typeof value.folderPath === 'string' && value.folderPath.length > 0 &&
    value.folderPath.length <= 4096 && !value.folderPath.startsWith('/') &&
    !value.folderPath.includes('\\') && value.folderPath.split('/').every(part =>
      part.length > 0 && part !== '.' && part !== '..' && !/[\p{Cc}]/u.test(part),
    );
  return value.sourceKind === 'folder' && validPath && parts[2].toLowerCase() === String(value.folderEntryId ?? value.id).toLowerCase() &&
    typeof value.id === 'string' && /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(value.id) && typeof value.name === 'string' && value.name.length > 0 &&
    Number.isFinite(value.importedAtMs) && folderPathValid &&
    (value.available === undefined || typeof value.available === 'boolean') &&
    (value.folderRootId === undefined || value.folderRootId === parts[1]);
}

function validMedia(value: unknown): value is ImportedMedia {
  if (validFolderMedia(value)) return true;
  if (isObject(value) && value.sourceKind === 'reference') {
    return typeof value.id === 'string' && /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(value.id) &&
      value.relativePath === `References/${value.id}` && typeof value.referenceSourceId === 'string' && value.referenceSourceId.length > 0 &&
      typeof value.name === 'string' && value.name.length > 0 && Number.isFinite(value.importedAtMs);
  }
  const relativeParts = isObject(value) && typeof value.relativePath === 'string'
    ? value.relativePath.split('/')
    : [];
  return (
    isObject(value) &&
    typeof value.id === 'string' &&
    /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(value.id) &&
    validRelativePath(value.relativePath) &&
    relativeParts[1].toLowerCase() === value.id.toLowerCase() &&
    typeof value.name === 'string' &&
    value.name.length > 0 &&
    Number.isFinite(value.importedAtMs)
  );
}

function validHistory(value: unknown): value is PlaybackRecord {
  return (
    isObject(value) &&
    typeof value.mediaId === 'string' &&
    value.mediaId.length > 0 &&
    Number.isFinite(value.positionMs) &&
    Number.isFinite(value.durationMs) &&
    Number.isFinite(value.updatedAtMs) &&
    (value.positionMs as number) >= 0 &&
    ((value.durationMs as number) > 0 || (value.completed === true && value.durationMs === 0 && value.positionMs === 0)) &&
    (value.positionMs as number) <= (value.durationMs as number)
  );
}

/**
 * Parses the versioned local catalog. Invalid rows are isolated so one damaged
 * media or checkpoint cannot hide the remaining library.
 */
export function parseLibraryState(value: unknown): LibraryStateV1 {
  if (!isObject(value) || value.schemaVersion !== 1) {
    return emptyLibraryState();
  }

  const mediaById = new Map<string, ImportedMedia>();
  if (Array.isArray(value.media)) {
    for (const row of value.media) {
      if (!validMedia(row)) continue;
      if (row.sourceKind === 'folder') {
        mediaById.set(row.id, {
          id: row.id,
          relativePath: row.relativePath,
          name: row.name,
          importedAtMs: row.importedAtMs,
          sourceKind: 'folder',
          ...(row.folderEntryId ? {folderEntryId: row.folderEntryId} : {}),
          folderRootId: row.folderRootId ?? row.relativePath.split('/')[1],
          folderPath: row.folderPath,
          available: row.available ?? true,
        });
      } else if (row.sourceKind === 'reference') {
        mediaById.set(row.id, {id: row.id, relativePath: row.relativePath, name: row.name,
          importedAtMs: row.importedAtMs, sourceKind: 'reference', referenceSourceId: row.referenceSourceId,
          ...(row.available === undefined ? {} : {available: row.available})});
      } else {
        mediaById.set(row.id, {
          id: row.id,
          relativePath: row.relativePath,
          name: row.name,
          importedAtMs: row.importedAtMs,
        });
      }
    }
  }

  const sources: CatalogSource[] = [];
  const sourceKeys = new Set<string>();
  if (Array.isArray(value.catalogSources)) {
    for (const row of value.catalogSources) {
      if (!isObject(row) || typeof row.mediaId !== 'string' || !mediaById.has(row.mediaId) || !mediaById.get(row.mediaId)?.sourceKind) continue;
      const identity = validCanonicalIdentity(row.canonicalIdentity) ? {canonicalIdentity: row.canonicalIdentity} : {};
      let source: CatalogSource;
      if (row.kind === 'reference' && typeof row.sourceId === 'string' && row.sourceId.length > 0) {
        source = {kind: 'reference', sourceId: row.sourceId, mediaId: row.mediaId, ...identity};
      } else if (row.kind === 'folder' && typeof row.rootId === 'string' && typeof row.entryId === 'string' &&
        /^[0-9a-f-]{36}$/i.test(row.rootId) && /^[0-9a-f-]{36}$/i.test(row.entryId)) {
        source = {kind: 'folder', rootId: row.rootId, entryId: row.entryId, mediaId: row.mediaId, ...identity};
      } else continue;
      const key = source.kind === 'reference' ? `reference:${source.sourceId}` : `folder:${source.rootId}:${source.entryId}`;
      if (sourceKeys.has(key)) continue;
      sourceKeys.add(key); sources.push(source);
    }
  }

  const historyById = new Map<string, PlaybackRecord>();
  if (Array.isArray(value.history)) {
    for (const row of value.history) {
      if (!validHistory(row) || !mediaById.has(row.mediaId)) continue;
      const current = historyById.get(row.mediaId);
      if (!current || row.updatedAtMs > current.updatedAtMs) {
        historyById.set(row.mediaId, {
          mediaId: row.mediaId,
          positionMs: Math.floor(row.positionMs),
          durationMs: Math.floor(row.durationMs),
          updatedAtMs: Math.floor(row.updatedAtMs),
          ...(row.completed === true ? {completed: true} : {}),
        });
      }
    }
  }

  return {
    schemaVersion: 1,
    media: [...mediaById.values()].sort(
      (a, b) => b.importedAtMs - a.importedAtMs,
    ),
    ...(sources.length ? {catalogSources: sources} : {}),
    history: [...historyById.values()]
      .sort((a, b) => b.updatedAtMs - a.updatedAtMs)
      .slice(0, 100),
  };
}

export function addImportedMedia(
  state: LibraryStateV1,
  media: ImportedMedia,
): LibraryStateV1 {
  const existing = state.media.filter(item => item.id !== media.id);
  return parseLibraryState({
    ...state,
    schemaVersion: 1,
    media: [media, ...existing],
    history: state.history,
  });
}

export function checkpointPlayback(
  state: LibraryStateV1,
  input: {
    mediaId: string;
    positionMs: number;
    durationMs: number;
    updatedAtMs: number;
    ended?: boolean;
  },
): LibraryStateV1 {
  if (!state.media.some(item => item.id === input.mediaId)) return state;
  if (
    !Number.isFinite(input.positionMs) ||
    !Number.isFinite(input.durationMs) ||
    !Number.isFinite(input.updatedAtMs) ||
    (input.durationMs <= 0 && !(input.ended && input.durationMs === 0))
  ) {
    return state;
  }

  const record: PlaybackRecord = {
    mediaId: input.mediaId,
    positionMs: input.ended
      ? 0
      : Math.max(0, Math.min(Math.floor(input.positionMs), Math.floor(input.durationMs))),
    durationMs: Math.floor(input.durationMs),
    updatedAtMs: Math.floor(input.updatedAtMs),
    ...(input.ended ? {completed: true} : {}),
  };
  // Fast path: media and catalogSources were already validated; avoid re-running full parseLibraryState on every tick.
  const history = [record, ...state.history.filter(row => row.mediaId !== record.mediaId)]
    .sort((a, b) => b.updatedAtMs - a.updatedAtMs)
    .slice(0, 100);
  return {
    ...state,
    schemaVersion: 1,
    history,
  };
}
