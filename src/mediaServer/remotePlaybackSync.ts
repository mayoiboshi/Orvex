import type {ImportedMedia} from '../media/libraryState';
import type {PlaybackEvent} from '../native/OrvexVLCPlayer';
import type {EmbyJellyfinClient} from './embyJellyfinClient';
import type {MediaServerConfig, RemoteMediaItem} from './mediaServerTypes';

const PROGRESS_THROTTLE_MS = 10_000;

export function isRemotePlaybackMedia(media?: ImportedMedia | null): boolean {
  return media?.sourceKind === 'remote';
}

export function remoteMediaItemToImportedMedia(item: RemoteMediaItem): ImportedMedia | null {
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

  return {
    id: item.compositeId,
    relativePath: item.directStreamUrl,
    name: displayName,
    importedAtMs: item.lastPlayedAtMs ?? 0,
    sourceKind: 'remote',
    remoteServerId: item.serverId,
    remoteItemId: item.itemId,
    remoteMediaSourceId: item.mediaSourceId,
    ...(remoteSubtitles.length > 0 ? {remoteSubtitles} : {}),
  };
}

type RemoteSessionState = {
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

/**
 * Tracks active remote Emby/Jellyfin playback sessions and throttles bi-directional
 * Sessions/Playing progress reporting while isolating errors from blocking playback.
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
    const state: RemoteSessionState = {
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

    if (event.type === 'ended') {
      const eofPos =
        Number.isFinite(event.durationMs) && (event.durationMs ?? 0) > 0
          ? Math.round(event.durationMs!)
          : state.lastPositionMs;
      state.lastPositionMs = eofPos;
      this.finishSession(state);
      return;
    }

    if (event.type !== 'playing' && event.type !== 'progress' && event.type !== 'paused') {
      return;
    }

    const isPaused = event.type === 'paused' || event.isPlaying === false;
    const now = Date.now();
    const pauseChanged = isPaused !== state.lastPaused;
    if (!pauseChanged && now - state.lastReportedAtMs < PROGRESS_THROTTLE_MS) {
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
    this.finishSession(state);
  }

  private finishSession(state: RemoteSessionState): void {
    if (state.stopped) return;
    state.stopped = true;
    this.sessions.delete(state.sessionId);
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
