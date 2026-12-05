export type MediaServerKind = 'emby' | 'jellyfin';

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
  if ((kind !== 'emby' && kind !== 'jellyfin') || !serverId || !itemId) return null;
  return {kind, serverId, itemId};
}
