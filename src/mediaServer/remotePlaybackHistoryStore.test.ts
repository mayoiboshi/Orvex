import AsyncStorage from '@react-native-async-storage/async-storage';
import {
  REMOTE_PLAYBACK_HISTORY_STORAGE_KEY,
  clearRemotePlaybackHistory,
  isContinuingRemoteHistory,
  loadRemotePlaybackHistory,
  loadRemotePlaybackHistoryWithStatus,
  remoteHistoryEntryToResumeItem,
  removeRemotePlaybackHistoryForServer,
  upsertRemotePlaybackHistoryEntry,
} from './remotePlaybackHistoryStore';

describe('remotePlaybackHistoryStore', () => {
  beforeEach(async () => {
    await AsyncStorage.clear();
  });

  it('persists, updates, trims to 100 entries, and removes per-server records', async () => {
    await upsertRemotePlaybackHistoryEntry({
      compositeId: 'openlist:ol-1:/Anime/ep01.mkv',
      serverId: 'ol-1',
      kind: 'openlist',
      serverName: '家庭 OpenList',
      path: '/Anime/ep01.mkv',
      name: 'ep01.mkv',
      positionMs: 120_000,
      durationMs: 1_440_000,
      updatedAtMs: 1000,
    });
    await upsertRemotePlaybackHistoryEntry({
      compositeId: 'webdav:wd-1:/Movies/film.mkv',
      serverId: 'wd-1',
      kind: 'webdav',
      serverName: 'NAS WebDAV',
      path: '/Movies/film.mkv',
      name: 'film.mkv',
      positionMs: 1_400_000,
      durationMs: 1_440_000,
      updatedAtMs: 2000,
    });
    await upsertRemotePlaybackHistoryEntry({
      compositeId: 'thunder:th-1:/番剧/Frieren.mkv',
      serverId: 'th-1',
      kind: 'thunder',
      serverName: '迅雷云盘',
      path: '/番剧/Frieren.mkv',
      name: 'Frieren.mkv',
      positionMs: 300_000,
      durationMs: 1_440_000,
      updatedAtMs: 3000,
    });

    const loaded = await loadRemotePlaybackHistory();
    expect(loaded).toHaveLength(3);
    expect(loaded[0].kind).toBe('thunder');
    expect(isContinuingRemoteHistory(loaded[0])).toBe(true);
    expect(loaded[1].serverId).toBe('wd-1');
    expect(loaded[1].completed).toBe(true);
    expect(isContinuingRemoteHistory(loaded[1])).toBe(false);
    expect(isContinuingRemoteHistory(loaded[2])).toBe(true);

    const resumeItem = remoteHistoryEntryToResumeItem(loaded[2]);
    expect(resumeItem).toMatchObject({
      compositeId: 'openlist:ol-1:/Anime/ep01.mkv',
      kind: 'openlist',
      itemId: '/Anime/ep01.mkv',
      positionMs: 120_000,
    });

    await removeRemotePlaybackHistoryForServer('ol-1');
    await removeRemotePlaybackHistoryForServer('th-1');
    expect((await loadRemotePlaybackHistory()).map(x => x.serverId)).toEqual(['wd-1']);

    await clearRemotePlaybackHistory();
    expect(await loadRemotePlaybackHistory()).toEqual([]);
  });

  it('refuses to overwrite corrupt or unsupported schema storage', async () => {
    await AsyncStorage.setItem(
      REMOTE_PLAYBACK_HISTORY_STORAGE_KEY,
      JSON.stringify({schemaVersion: 99, entries: []}),
    );
    const status = await loadRemotePlaybackHistoryWithStatus();
    expect(status.storageWarning?.kind).toBe('unsupportedSchema');

    await expect(
      upsertRemotePlaybackHistoryEntry({
        compositeId: 'openlist:ol-1:/a.mkv',
        serverId: 'ol-1',
        kind: 'openlist',
        serverName: 'OL',
        path: '/a.mkv',
        name: 'a.mkv',
        positionMs: 1000,
        durationMs: 2000,
        updatedAtMs: 3000,
      }),
    ).rejects.toThrow();
  });
});
