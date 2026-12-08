import AsyncStorage from '@react-native-async-storage/async-storage';
import {
  RemotePlaybackSyncController,
  isRemotePlaybackMedia,
  remoteMediaItemToImportedMedia,
  remoteTreeEntryToImportedMedia,
} from './remotePlaybackSync';
import {loadRemotePlaybackHistory} from './remotePlaybackHistoryStore';
import type {EmbyJellyfinClient} from './embyJellyfinClient';
import type {MediaServerConfig, RemoteMediaItem} from './mediaServerTypes';
import {attachReferenceAccess, attachReferenceAccessIndexed, createReferenceAccessIndex} from '../media/referenceAccess';
import {emptyLibraryState} from '../media/libraryState';
import {emptyFolderLibrary} from '../media/folderLibrary';

const server: MediaServerConfig = {
  id: 'emby-1',
  kind: 'emby',
  name: '客厅 Emby',
  baseUrl: 'http://192.168.1.20:8096',
  userId: 'u-1',
  enabled: true,
  accessToken: 'tok-1',
};

const sampleRemoteItem: RemoteMediaItem = {
  compositeId: 'emby:emby-1:ep-18',
  serverId: 'emby-1',
  kind: 'emby',
  serverName: '客厅 Emby',
  itemId: 'ep-18',
  itemType: 'Episode',
  name: '一级魔法使选拔',
  seriesName: '葬送的芙莉莲',
  episodeNumber: 18,
  durationMs: 1_440_000,
  positionMs: 600_000,
  played: false,
  mediaSourceId: 'ms-18',
  directStreamUrl: 'http://192.168.1.20:8096/Videos/ep-18/stream?Static=true&api_key=tok-1',
  audioStreams: [],
  subtitleStreams: [
    {
      index: 2,
      displayTitle: '简繁特效',
      isExternal: true,
      isDefault: true,
      deliveryUrl: 'http://192.168.1.20:8096/Videos/ep-18/ms-18/Subtitles/2/Stream.ass?api_key=tok-1',
    },
    {
      index: 3,
      displayTitle: '内嵌字幕',
      isExternal: false,
      isDefault: false,
    },
  ],
};

describe('RemotePlaybackSyncController', () => {
  it('converts RemoteMediaItem into transient ImportedMedia with external subtitles only', () => {
    const media = remoteMediaItemToImportedMedia(sampleRemoteItem);
    expect(media).not.toBeNull();
    expect(isRemotePlaybackMedia(media)).toBe(true);
    expect(media).toMatchObject({
      id: 'emby:emby-1:ep-18',
      sourceKind: 'remote',
      relativePath: 'http://192.168.1.20:8096/Videos/ep-18/stream?Static=true&api_key=tok-1',
      remoteServerId: 'emby-1',
      remoteItemId: 'ep-18',
      remoteMediaSourceId: 'ms-18',
      remoteSubtitles: [
        {
          url: 'http://192.168.1.20:8096/Videos/ep-18/ms-18/Subtitles/2/Stream.ass?api_key=tok-1',
          title: '简繁特效',
          isDefault: true,
        },
      ],
    });
  });

  it('reports start, throttles progress, and notifies settlement when stopped or ended', async () => {
    const reportPlaybackStart = jest.fn(async () => undefined);
    const reportPlaybackProgress = jest.fn(async () => undefined);
    const reportPlaybackStopped = jest.fn(async () => undefined);
    const client = {
      reportPlaybackStart,
      reportPlaybackProgress,
      reportPlaybackStopped,
    } as unknown as EmbyJellyfinClient;

    const onSessionSettled = jest.fn();
    const sync = new RemotePlaybackSyncController(client, {onSessionSettled});
    const media = remoteMediaItemToImportedMedia(sampleRemoteItem)!;

    const nowSpy = jest.spyOn(Date, 'now');
    nowSpy.mockReturnValue(100_000);

    sync.beginSession('sess-1', media, server, 600_000);
    expect(reportPlaybackStart).toHaveBeenCalledWith(server, {
      itemId: 'ep-18',
      mediaSourceId: 'ms-18',
      playSessionId: 'orvex-sess-1',
      positionMs: 600_000,
      isPaused: false,
    });

    // Throttled within 10s
    sync.handlePlaybackEvent({type: 'progress', sessionId: 'sess-1', mediaId: media.id, positionMs: 602_000, durationMs: 1_440_000, isPlaying: true});
    nowSpy.mockReturnValue(103_000);
    sync.handlePlaybackEvent({type: 'progress', sessionId: 'sess-1', mediaId: media.id, positionMs: 605_000, durationMs: 1_440_000, isPlaying: true});
    expect(reportPlaybackProgress).toHaveBeenCalledTimes(1);

    // Pause transitions report immediately
    nowSpy.mockReturnValue(104_000);
    sync.handlePlaybackEvent({type: 'paused', sessionId: 'sess-1', mediaId: media.id, positionMs: 606_000, durationMs: 1_440_000, isPlaying: false});
    expect(reportPlaybackProgress).toHaveBeenCalledTimes(2);
    expect(reportPlaybackProgress).toHaveBeenLastCalledWith(server, expect.objectContaining({positionMs: 606_000, isPaused: true}));

    // End session reports stopped and triggers settled callback
    sync.endSession('sess-1', 610_000);
    await Promise.resolve();
    expect(reportPlaybackStopped).toHaveBeenCalledWith(server, expect.objectContaining({positionMs: 610_000}));
    expect(onSessionSettled).toHaveBeenCalledTimes(1);

    nowSpy.mockRestore();
  });

  it('preserves remote stream media untouched in attachReferenceAccess helpers', () => {
    const media = remoteMediaItemToImportedMedia(sampleRemoteItem)!;
    const library = emptyLibraryState();
    const folders = emptyFolderLibrary();
    const viaDirect = attachReferenceAccess(media, library, folders, {});
    const viaIndexed = attachReferenceAccessIndexed(
      media,
      createReferenceAccessIndex(library.catalogSources, folders),
      {},
    );
    expect(viaDirect).toBe(media);
    expect(viaIndexed).toBe(media);
    expect(viaDirect.available).not.toBe(false);
  });

  it('persists OpenList and WebDAV checkpoints into isolated local remote history and builds Keychain-tagged media', async () => {
    await AsyncStorage.clear();
    const webdavServer: MediaServerConfig = {
      id: 'wd-1',
      kind: 'webdav',
      name: '极空间',
      baseUrl: 'https://nas.example.com/dav',
      username: 'alex',
      accessToken: 'secret-pass',
      enabled: true,
    };
    const media = remoteTreeEntryToImportedMedia(
      webdavServer,
      {name: 'EVA.01.mkv', path: '/Anime/EVA.01.mkv'},
      'https://nas.example.com/dav/Anime/EVA.01.mkv',
      [{url: 'https://nas.example.com/dav/Anime/EVA.01.ass', title: 'EVA.01.ass', isDefault: true}],
    );
    expect(media.remoteHttpAuthKey).toBe('mediaServer.token.wd-1');
    expect(media.remoteHttpAuthUser).toBe('alex');
    expect(media.relativePath).not.toContain('secret-pass');

    const onSessionSettled = jest.fn();
    const sync = new RemotePlaybackSyncController({} as unknown as EmbyJellyfinClient, {onSessionSettled});
    sync.beginSession('sess-wd', media, webdavServer, 10_000);
    sync.handlePlaybackEvent({
      type: 'paused',
      sessionId: 'sess-wd',
      mediaId: media.id,
      positionMs: 320_000,
      durationMs: 1_440_000,
      isPlaying: false,
    });
    await Promise.resolve();
    sync.endSession('sess-wd', 330_000);
    await new Promise<void>(resolve => { setTimeout(resolve, 10); });

    const history = await loadRemotePlaybackHistory();
    expect(history).toHaveLength(1);
    expect(history[0]).toMatchObject({
      compositeId: 'webdav:wd-1:/Anime/EVA.01.mkv',
      positionMs: 330_000,
      durationMs: 1_440_000,
    });
    expect(onSessionSettled).toHaveBeenCalledTimes(1);
  });
});
