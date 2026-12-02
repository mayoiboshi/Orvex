import {NativeModules} from 'react-native';

import {downloadBridge} from './downloadBridge';

describe('downloadBridge', () => {
  const originalBridge = NativeModules.OrvexDownloadBridge;

  afterEach(() => {
    NativeModules.OrvexDownloadBridge = originalBridge;
    jest.restoreAllMocks();
  });

  test('falls back safely when native module is absent', async () => {
    delete NativeModules.OrvexDownloadBridge;
    expect(downloadBridge.isSupported()).toBe(false);
    expect(await downloadBridge.getStateSnapshot()).toMatchObject({supported: false, tasks: []});
    expect(await downloadBridge.ensureManagedDownloadsBookmark()).toBeNull();
    expect(await downloadBridge.pauseTask('t1')).toBe(false);
    await expect(downloadBridge.addMagnet('magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567'))
      .rejects.toThrow('当前环境不支持原生磁力下载');
  });

  test('delegates magnet, torrent, file priority, Relink, and config commands to native bridge', async () => {
    const mockNative = {
      getStateSnapshot: jest.fn(async () => ({
        supported: true,
        tasks: [],
        config: {downloadLimitKbps: 2048, uploadLimitKbps: 512, keepAwake: true},
      })),
      addMagnet: jest.fn(async (uri: string, title: string | null, seq: boolean, metaOnly: boolean) => ({
        taskId: 't1',
        engineKind: 'local-libtorrent',
        kind: 'magnet',
        title: title ?? 'Magnet',
        sourceURI: uri,
        savePath: '/tmp/t1',
        state: 'metadata',
        progress: 0,
        totalBytes: 0,
        downloadedBytes: 0,
        downloadRateBps: 0,
        uploadRateBps: 0,
        numPeers: 0,
        numSeeds: 0,
        hasMetadata: false,
        sequential: seq,
        keepAwake: metaOnly,
        files: [],
        createdAtMs: 1,
        updatedAtMs: 1,
      })),
      relinkHttpDownload: jest.fn(async () => true),
      addHlsDownload: jest.fn(async (uri: string, title: string | null) => ({
        taskId: 'hls-1',
        engineKind: 'local-hls',
        kind: 'hls',
        title: title ?? 'Stream.ts',
        sourceURI: uri,
        savePath: '/tmp/Stream.ts',
        state: 'downloading',
        progress: 0,
        totalBytes: 0,
        downloadedBytes: 0,
        downloadRateBps: 0,
        uploadRateBps: 0,
        numPeers: 0,
        numSeeds: 0,
        hasMetadata: true,
        sequential: false,
        keepAwake: false,
        files: [],
        createdAtMs: 1,
        updatedAtMs: 1,
      })),
      setFilePriorities: jest.fn(async () => true),
      setConfig: jest.fn(async (cfg: unknown) => ({supported: true, tasks: [], config: cfg})),
    };
    NativeModules.OrvexDownloadBridge = mockNative;

    expect(downloadBridge.isSupported()).toBe(true);
    const task = await downloadBridge.addMagnet('magnet:?xt=urn:btih:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa', {
      title: 'Test',
      sequential: true,
      metadataOnly: true,
    });
    expect(task.taskId).toBe('t1');
    expect(mockNative.addMagnet).toHaveBeenCalledWith(
      'magnet:?xt=urn:btih:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      'Test',
      true,
      true,
    );
    const hls = await downloadBridge.addHlsDownload('https://cdn.example.com/ep1.m3u8', {
      title: 'ep1.ts',
      headers: {Referer: 'https://video.example.com'},
    });
    expect(hls.taskId).toBe('hls-1');
    expect(await downloadBridge.relinkHttpDownload('http-1', 'https://cdn.example.com/fresh.mp4', {
      headers: {Referer: 'https://pan.example.com'},
    })).toBe(true);
    expect(mockNative.relinkHttpDownload).toHaveBeenCalledWith(
      'http-1',
      'https://cdn.example.com/fresh.mp4',
      {Referer: 'https://pan.example.com'},
    );
    expect(await downloadBridge.setFilePriorities('t1', [4, 0, 4])).toBe(true);
    expect(await downloadBridge.setConfig({
      downloadLimitKbps: 2048,
      uploadLimitKbps: 512,
      keepAwake: true,
      httpMaxSegments: 8,
    })).toMatchObject({supported: true});
  });
});
