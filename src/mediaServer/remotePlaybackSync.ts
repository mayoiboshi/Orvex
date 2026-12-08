import type {ImportedMedia} from '../media/libraryState';
import type {PlaybackEvent} from '../native/OrvexVLCPlayer';
import type {EmbyJellyfinClient} from './embyJellyfinClient';
import {mediaServerTokenKey} from './mediaServerStore';
import {
  formatRemoteCompositeId,
  isTreeMediaServerKind,
  type MediaServerConfig,
  type RemoteMediaItem,
  type RemoteTreeEntry,
} from './mediaServerTypes';
import {upsertRemotePlaybackHistoryEntry} from './remotePlaybackHistoryStore';

const EMBY_PROGRESS_THROTTLE_MS = 10_000;
const TREE_PROGRESS_THROTTLE_MS = 5_000;

export function isRemotePlaybackMedia(media?: ImportedMedia | null): boolean {
  return media?.sourceKind === 'remote';
}

export function remoteMediaItemToImportedMedia(
  item: RemoteMediaItem,
  server?: MediaServerConfig,
): ImportedMedia | null {
  if (!item.directStreamUrl) return null;
  const episodeTag =
    item.episodeNumber !== undefined ? `E${String(item.episodeNumber).padStart(2, '0')} ` : '';
  const displayName = item.seriesName
    ? `${item.seriesName} ${episodeTag}${item.name}`.trim()
    : item.name;
  const remoteSubtitles = item.subtitleStreams
    .filter(stream => stream.isExternal && Boolean(stream.deliveryUrl))
    .map(stream => ({
      url: stream.deliveryUrl!,
      title: stream.displayTitle,
      isDefault: stream.isDefault,
    }));

  const effectiveKind = server?.kind ?? item.kind;
  const isWebdav = effectiveKind === 'webdav';
  return {
    id: item.compositeId,
    relativePath: item.directStreamUrl,
    name: displayName,
    importedAtMs: item.lastPlayedAtMs ?? 0,
    sourceKind: 'remote',
    remoteServerKind: effectiveKind,
    remoteServerId: item.serverId,
    remoteItemId: item.itemId,
    remoteMediaSourceId: item.mediaSourceId,
    ...(remoteSubtitles.length > 0 ? {remoteSubtitles} : {}),
    ...(isWebdav && server?.accessToken ? {remoteHttpAuthKey: mediaServerTokenKey(server.id)} : {}),
    ...(isWebdav && server?.username ? {remoteHttpAuthUser: server.username} : {}),
  };
}

/** Build a transient `ImportedMedia` for OpenList/WebDAV/Thunder directory entries (never persisted to library/v1). */
export function remoteTreeEntryToImportedMedia(
  server: MediaServerConfig,
  entry: Pick<RemoteTreeEntry, 'name' | 'path' | 'modifiedMs'>,
  streamUrl: string,
  subtitles: Array<{url: string; title: string; isDefault?: boolean}> = [],
  options: {userAgent?: string} = {},
): ImportedMedia {
  const isWebdav = server.kind === 'webdav';
  return {
    id: formatRemoteCompositeId(server.kind, server.id, entry.path),
    relativePath: streamUrl,
    name: entry.name,
    importedAtMs: entry.modifiedMs ?? 0,
    sourceKind: 'remote',
    remoteServerKind: server.kind,
    remoteServerId: server.id,
    remoteItemId: entry.path,
    ...(subtitles.length > 0 ? {remoteSubtitles: subtitles} : {}),
    ...(isWebdav && server.accessToken ? {remoteHttpAuthKey: mediaServerTokenKey(server.id)} : {}),
    ...(isWebdav && server.username ? {remoteHttpAuthUser: server.username} : {}),
    ...(options.userAgent ? {remoteHttpUserAgent: options.userAgent} : {}),
  };
}

type EmbySessionState = {
  mode: 'server';
  sessionId: string;
  playSessionId: string;
  server: MediaServerConfig;
  itemId: string;
  mediaSourceId?: string;
  lastPositionMs: number;
  lastReportedAtMs: number;
  lastPaused: boolean;
  stopped: boolean;
};

type TreeSessionState = {
  mode: 'local-history';
  sessionId: string;
  server: MediaServerConfig;
  compositeId: string;
  path: string;
  name: string;
  lastPositionMs: number;
  durationMs: number;
  lastSavedAtMs: number;
  lastPaused: boolean;
  stopped: boolean;
};

type RemoteSessionState = EmbySessionState | TreeSessionState;

/**
 * Tracks active remote playback sessions across Emby/Jellyfin (server Sessions/Playing sync)
 * and OpenList/WebDAV (isolated local `@orvex/remote-playback-history/v1` checkpoints).
 */
export class RemotePlaybackSyncController {
  private readonly sessions = new Map<string, RemoteSessionState>();
  private readonly onSessionSettled?: () => void;

  constructor(
    private readonly client: EmbyJellyfinClient,
    options: {onSessionSettled?: () => void} = {},
  ) {
    this.onSessionSettled = options.onSessionSettled;
  }

  beginSession(
    sessionId: string,
    media: ImportedMedia,
    server: MediaServerConfig,
    initialPositionMs = 0,
  ): void {
    if (!isRemotePlaybackMedia(media) || !media.remoteItemId) return;
    if (isTreeMediaServerKind(server.kind)) {
      const state: TreeSessionState = {
        mode: 'local-history',
        sessionId,
        server,
        compositeId: media.id,
        path: media.remoteItemId,
        name: media.name,
        lastPositionMs: Math.max(0, Math.round(initialPositionMs)),
        durationMs: 0,
        lastSavedAtMs: 0,
        lastPaused: false,
        stopped: false,
      };
      this.sessions.set(sessionId, state);
      return;
    }

    const state: EmbySessionState = {
      mode: 'server',
      sessionId,
      playSessionId: `orvex-${sessionId}`,
      server,
      itemId: media.remoteItemId,
      mediaSourceId: media.remoteMediaSourceId,
      lastPositionMs: Math.max(0, Math.round(initialPositionMs)),
      lastReportedAtMs: 0,
      lastPaused: false,
      stopped: false,
    };
    this.sessions.set(sessionId, state);
    this.client
      .reportPlaybackStart(server, {
        itemId: state.itemId,
        mediaSourceId: state.mediaSourceId,
        playSessionId: state.playSessionId,
        positionMs: state.lastPositionMs,
        isPaused: false,
      })
      .catch(() => undefined);
  }

  handlePlaybackEvent(event: PlaybackEvent): void {
    const state = this.sessions.get(event.sessionId);
    if (!state || state.stopped) return;

    if (Number.isFinite(event.positionMs) && (event.positionMs ?? -1) >= 0) {
      state.lastPositionMs = Math.round(event.positionMs!);
    }
    if (state.mode === 'local-history' && Number.isFinite(event.durationMs) && (event.durationMs ?? 0) > 0) {
      state.durationMs = Math.round(event.durationMs!);
    }

    if (event.type === 'ended') {
      const eofPos =
        Number.isFinite(event.durationMs) && (event.durationMs ?? 0) > 0
          ? Math.round(event.durationMs!)
          : state.lastPositionMs;
      state.lastPositionMs = eofPos;
      this.finishSession(state, true);
      return;
    }

    if (event.type !== 'playing' && event.type !== 'progress' && event.type !== 'paused') {
      return;
    }

    const isPaused = event.type === 'paused' || event.isPlaying === false;
    const now = Date.now();
    const pauseChanged = isPaused !== state.lastPaused;

    if (state.mode === 'local-history') {
      if (!pauseChanged && now - state.lastSavedAtMs < TREE_PROGRESS_THROTTLE_MS) {
        return;
      }
      state.lastPaused = isPaused;
      state.lastSavedAtMs = now;
      this.persistTreeHistory(state, false).catch(() => undefined);
      return;
    }

    if (!pauseChanged && now - state.lastReportedAtMs < EMBY_PROGRESS_THROTTLE_MS) {
      return;
    }

    state.lastPaused = isPaused;
    state.lastReportedAtMs = now;
    this.client
      .reportPlaybackProgress(state.server, {
        itemId: state.itemId,
        mediaSourceId: state.mediaSourceId,
        playSessionId: state.playSessionId,
        positionMs: state.lastPositionMs,
        isPaused,
      })
      .catch(() => undefined);
  }

  endSession(sessionId: string, finalPositionMs?: number): void {
    const state = this.sessions.get(sessionId);
    if (!state) return;
    if (typeof finalPositionMs === 'number' && Number.isFinite(finalPositionMs) && finalPositionMs >= 0) {
      state.lastPositionMs = Math.round(finalPositionMs);
    }
    this.finishSession(state, false);
  }

  private persistTreeHistory(state: TreeSessionState, completed: boolean): Promise<unknown> {
    if (state.lastPositionMs <= 0 && !completed) return Promise.resolve();
    const kind =
      state.server.kind === 'webdav'
        ? 'webdav'
        : state.server.kind === 'thunder'
          ? 'thunder'
          : 'openlist';
    return upsertRemotePlaybackHistoryEntry({
      compositeId: state.compositeId,
      serverId: state.server.id,
      kind,
      serverName: state.server.name,
      path: state.path,
      name: state.name,
      positionMs: state.lastPositionMs,
      durationMs: state.durationMs,
      updatedAtMs: Date.now(),
      ...(completed ? {completed: true} : {}),
    });
  }

  private finishSession(state: RemoteSessionState, completed: boolean): void {
    if (state.stopped) return;
    state.stopped = true;
    this.sessions.delete(state.sessionId);
    if (state.mode === 'local-history') {
      this.persistTreeHistory(state, completed)
        .then(() => {
          this.onSessionSettled?.();
        })
        .catch(() => undefined);
      return;
    }
    this.client
      .reportPlaybackStopped(state.server, {
        itemId: state.itemId,
        mediaSourceId: state.mediaSourceId,
        playSessionId: state.playSessionId,
        positionMs: state.lastPositionMs,
        isPaused: true,
      })
      .then(() => {
        this.onSessionSettled?.();
      })
      .catch(() => undefined);
  }
}
