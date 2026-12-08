export type MediaServerKind = 'emby' | 'jellyfin' | 'openlist' | 'webdav' | 'thunder';

export type OpenListTransportMode = 'proxy' | 'direct';

export function isTreeMediaServerKind(
  kind: MediaServerKind,
): kind is 'openlist' | 'webdav' | 'thunder' {
  return kind === 'openlist' || kind === 'webdav' || kind === 'thunder';
}

export type MediaServerConfig = {
  id: string;
  kind: MediaServerKind;
  name: string;
  baseUrl: string;
  userId?: string;
  username?: string;
  enabled: boolean;
  serverVersion?: string;
  /** Hydrated from iOS Keychain (OrvexSecureStore) at runtime; never persisted in AsyncStorage. */
  accessToken?: string;
  /** Optional root subpath for tree-based sources (OpenList / WebDAV), normalized with leading `/`. */
  rootPath?: string;
  /** OpenList stream/download mode; defaults to `proxy` (`/p/...`) to preserve Thunder UA & Range support. */
  transportMode?: OpenListTransportMode;
  /** Default OpenList offline download tool (e.g. `Thunder`, `ThunderBrowser`, `aria2`). */
  offlineTool?: string;
  /** Authentication credential type for OpenList (`password` exchanges JWT; `token` uses permanent token). */
  authMode?: 'password' | 'token';
};

export type MediaServerConnectionStatus =
  | 'idle'
  | 'syncing'
  | 'online'
  | 'unauthorized'
  | 'offline';

export type MediaServerRuntimeState = {
  status: MediaServerConnectionStatus;
  error?: string;
  lastSyncedAtMs?: number;
  serverVersion?: string;
};

export type MediaServerStorageWarning =
  | null
  | {kind: 'corrupt' | 'unsupportedSchema'; message: string};

export type RemoteLibraryView = {
  id: string;
  serverId: string;
  name: string;
  collectionType?: string;
};

export type RemoteAudioStream = {
  index: number;
  language?: string;
  displayTitle: string;
  codec?: string;
  isDefault: boolean;
};

export type RemoteSubtitleStream = {
  index: number;
  language?: string;
  displayTitle: string;
  codec?: string;
  isExternal: boolean;
  isDefault: boolean;
  deliveryUrl?: string;
};

export type RemoteMediaItemType = 'Movie' | 'Series' | 'Episode' | 'Video';

export type RemoteMediaItem = {
  compositeId: string;
  serverId: string;
  kind: MediaServerKind;
  serverName: string;
  itemId: string;
  itemType: RemoteMediaItemType;
  name: string;
  originalTitle?: string;
  overview?: string;
  productionYear?: number;
  communityRating?: number;
  seriesId?: string;
  seriesName?: string;
  seasonId?: string;
  seasonNumber?: number;
  episodeNumber?: number;
  durationMs: number;
  positionMs: number;
  played: boolean;
  lastPlayedAtMs?: number;
  posterUrl?: string;
  backdropUrl?: string;
  mediaSourceId?: string;
  directStreamUrl?: string;
  audioStreams: RemoteAudioStream[];
  subtitleStreams: RemoteSubtitleStream[];
};

export type RemoteTreeSubtitleEntry = {
  name: string;
  path: string;
  sign?: string;
  url?: string;
};

export type RemoteTreeEntry = {
  id: string;
  name: string;
  path: string;
  isDir: boolean;
  size: number;
  modifiedMs?: number;
  sign?: string;
  isVideo: boolean;
  subtitleEntries?: RemoteTreeSubtitleEntry[];
};

export type RemotePlaybackHistoryEntry = {
  compositeId: string;
  serverId: string;
  kind: 'openlist' | 'webdav' | 'thunder';
  serverName: string;
  path: string;
  name: string;
  positionMs: number;
  durationMs: number;
  updatedAtMs: number;
  completed?: boolean;
};

export type RemotePlaybackProgressPayload = {
  itemId: string;
  mediaSourceId?: string;
  playSessionId: string;
  positionMs: number;
  isPaused: boolean;
};

/** Format a collision-free composite identifier isolated from local media UUIDs. */
export function formatRemoteCompositeId(kind: MediaServerKind, serverId: string, itemId: string): string {
  return `${kind}:${serverId}:${itemId}`;
}

/** Parse a composite remote identifier back into `{kind, serverId, itemId}`, or null when invalid. */
export function parseRemoteCompositeId(
  compositeId: string,
): {kind: MediaServerKind; serverId: string; itemId: string} | null {
  const parts = compositeId.split(':');
  if (parts.length < 3) return null;
  const [kind, serverId, ...rest] = parts;
  const itemId = rest.join(':');
  if (
    (kind !== 'emby' &&
      kind !== 'jellyfin' &&
      kind !== 'openlist' &&
      kind !== 'webdav' &&
      kind !== 'thunder') ||
    !serverId ||
    !itemId
  ) {
    return null;
  }
  return {kind, serverId, itemId};
}
