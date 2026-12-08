import AsyncStorage from '@react-native-async-storage/async-storage';

import {
  formatRemoteCompositeId,
  type MediaServerConfig,
  type MediaServerStorageWarning,
  type RemoteMediaItem,
  type RemotePlaybackHistoryEntry,
} from './mediaServerTypes';

export const REMOTE_PLAYBACK_HISTORY_STORAGE_KEY = '@orvex/remote-playback-history/v1';
const SUPPORTED_SCHEMA_VERSION = 1;
const MAX_HISTORY_ENTRIES = 100;
let writes: Promise<void> = Promise.resolve();

function normalizeTreePath(raw: string): string {
  const segments = raw
    .trim()
    .replace(/\\/g, '/')
    .split('/')
    .filter(seg => seg.length > 0 && seg !== '.' && seg !== '..');
  return segments.length === 0 ? '/' : `/${segments.join('/')}`;
}

export function validateRemotePlaybackHistoryEntry(raw: unknown): RemotePlaybackHistoryEntry | null {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return null;
  const obj = raw as Record<string, unknown>;
  const serverId = typeof obj.serverId === 'string' ? obj.serverId.trim() : '';
  const kind = obj.kind;
  const serverName = typeof obj.serverName === 'string' ? obj.serverName.trim() : '';
  const rawPath = typeof obj.path === 'string' ? obj.path : '';
  const name = typeof obj.name === 'string' ? obj.name.trim() : '';
  if (
    !serverId ||
    (kind !== 'openlist' && kind !== 'webdav' && kind !== 'thunder') ||
    !serverName ||
    !rawPath.trim() ||
    !name
  ) {
    return null;
  }
  const path = normalizeTreePath(rawPath);
  const compositeId =
    typeof obj.compositeId === 'string' && obj.compositeId.trim()
      ? obj.compositeId.trim()
      : formatRemoteCompositeId(kind, serverId, path);
  const positionMs =
    typeof obj.positionMs === 'number' && Number.isFinite(obj.positionMs) && obj.positionMs >= 0
      ? Math.round(obj.positionMs)
      : 0;
  const durationMs =
    typeof obj.durationMs === 'number' && Number.isFinite(obj.durationMs) && obj.durationMs >= 0
      ? Math.round(obj.durationMs)
      : 0;
  const updatedAtMs =
    typeof obj.updatedAtMs === 'number' && Number.isFinite(obj.updatedAtMs) && obj.updatedAtMs >= 0
      ? Math.round(obj.updatedAtMs)
      : 0;
  const completed =
    obj.completed === true || (durationMs > 0 && positionMs / durationMs >= 0.9);
  return {
    compositeId,
    serverId,
    kind,
    serverName: serverName.slice(0, 64),
    path,
    name: name.slice(0, 260),
    positionMs,
    durationMs,
    updatedAtMs,
    ...(completed ? {completed: true} : {}),
  };
}

function parsePayload(raw: string): {
  entries: RemotePlaybackHistoryEntry[];
  storageWarning: MediaServerStorageWarning;
} {
  let parsed: unknown;
  try {
    parsed = JSON.parse(raw);
  } catch {
    return {
      entries: [],
      storageWarning: {kind: 'corrupt', message: '远端播放记录损坏，已保护原存储不被覆盖。'},
    };
  }
  if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
    return {
      entries: [],
      storageWarning: {kind: 'corrupt', message: '远端播放记录格式异常，已保护原存储。'},
    };
  }
  const record = parsed as Record<string, unknown>;
  if (record.schemaVersion !== SUPPORTED_SCHEMA_VERSION) {
    return {
      entries: [],
      storageWarning: {kind: 'unsupportedSchema', message: '检测到更新版本的远端播放记录结构，请升级应用后再写入。'},
    };
  }
  if (!Array.isArray(record.entries)) {
    return {
      entries: [],
      storageWarning: {kind: 'corrupt', message: '远端播放记录条目字段无效，已保护原存储。'},
    };
  }
  const entries = record.entries
    .map(validateRemotePlaybackHistoryEntry)
    .filter((item): item is RemotePlaybackHistoryEntry => item !== null)
    .sort((a, b) => b.updatedAtMs - a.updatedAtMs)
    .slice(0, MAX_HISTORY_ENTRIES);
  return {entries, storageWarning: null};
}

export async function loadRemotePlaybackHistoryWithStatus(): Promise<{
  entries: RemotePlaybackHistoryEntry[];
  storageWarning: MediaServerStorageWarning;
}> {
  await writes.catch(() => undefined);
  const raw = await AsyncStorage.getItem(REMOTE_PLAYBACK_HISTORY_STORAGE_KEY);
  if (!raw) return {entries: [], storageWarning: null};
  return parsePayload(raw);
}

export async function loadRemotePlaybackHistory(): Promise<RemotePlaybackHistoryEntry[]> {
  const result = await loadRemotePlaybackHistoryWithStatus();
  return result.entries;
}

async function commitEntries(
  transform: (prev: RemotePlaybackHistoryEntry[]) => RemotePlaybackHistoryEntry[],
): Promise<RemotePlaybackHistoryEntry[]> {
  const write = writes.catch(() => undefined).then(async () => {
    const rawPrev = await AsyncStorage.getItem(REMOTE_PLAYBACK_HISTORY_STORAGE_KEY);
    let current: RemotePlaybackHistoryEntry[] = [];
    if (rawPrev) {
      const parsed = parsePayload(rawPrev);
      if (parsed.storageWarning) {
        throw new Error(parsed.storageWarning.message);
      }
      current = parsed.entries;
    }
    const next = transform(current)
      .map(validateRemotePlaybackHistoryEntry)
      .filter((item): item is RemotePlaybackHistoryEntry => item !== null)
      .sort((a, b) => b.updatedAtMs - a.updatedAtMs)
      .slice(0, MAX_HISTORY_ENTRIES);
    await AsyncStorage.setItem(
      REMOTE_PLAYBACK_HISTORY_STORAGE_KEY,
      JSON.stringify({
        schemaVersion: SUPPORTED_SCHEMA_VERSION,
        entries: next,
      }),
    );
    return next;
  });
  writes = write.then(
    () => undefined,
    () => undefined,
  );
  return write;
}

export async function upsertRemotePlaybackHistoryEntry(
  entry: RemotePlaybackHistoryEntry,
): Promise<RemotePlaybackHistoryEntry[]> {
  const valid = validateRemotePlaybackHistoryEntry(entry);
  if (!valid) return loadRemotePlaybackHistory();
  return commitEntries(prev => [
    valid,
    ...prev.filter(item => item.compositeId !== valid.compositeId),
  ]);
}

export async function removeRemotePlaybackHistoryForServer(
  serverId: string,
): Promise<RemotePlaybackHistoryEntry[]> {
  const cleanId = serverId.trim();
  if (!cleanId) return loadRemotePlaybackHistory();
  return commitEntries(prev => prev.filter(item => item.serverId !== cleanId));
}

export async function clearRemotePlaybackHistory(): Promise<void> {
  await commitEntries(() => []);
}

export function isContinuingRemoteHistory(entry: RemotePlaybackHistoryEntry): boolean {
  if (entry.completed) return false;
  if (entry.durationMs > 0) {
    const tail = Math.min(1000, entry.durationMs * 0.01);
    return entry.positionMs > 0 && entry.positionMs < entry.durationMs - tail;
  }
  return entry.positionMs > 0;
}

/** Convert a persisted OpenList/WebDAV history record into a Home Resume `RemoteMediaItem`. */
export function remoteHistoryEntryToResumeItem(
  entry: RemotePlaybackHistoryEntry,
  server?: MediaServerConfig,
): RemoteMediaItem {
  return {
    compositeId: entry.compositeId,
    serverId: entry.serverId,
    kind: entry.kind,
    serverName: server?.name ?? entry.serverName,
    itemId: entry.path,
    itemType: 'Video',
    name: entry.name,
    durationMs: entry.durationMs,
    positionMs: entry.positionMs,
    played: Boolean(entry.completed),
    lastPlayedAtMs: entry.updatedAtMs,
    audioStreams: [],
    subtitleStreams: [],
  };
}
