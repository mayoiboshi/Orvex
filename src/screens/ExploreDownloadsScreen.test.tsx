import React from 'react';
import {Alert} from 'react-native';
import ReactTestRenderer from 'react-test-renderer';

import {ExploreDownloadsPage} from './ExploreDownloadsScreen';
import type {DownloadTaskSnapshot, SearchResultItem} from '../downloads/downloadTypes';
import type {useDownloadController} from '../downloads/useDownloadController';

function makeController(overrides: Partial<ReturnType<typeof useDownloadController>> = {}): ReturnType<typeof useDownloadController> {
  return {
    segment: 'search',
    setSegment: jest.fn(),
    searchQuery: '',
    setSearchQuery: jest.fn(),
    sortMode: 'seeders',
    changeSortMode: jest.fn(),
    sources: [{id: 'mikan', name: 'Mikan', protocol: 'rss', urlTemplate: 'https://mikanani.me/RSS/Search?searchstr={query}', enabled: true}],
    sourcesReady: true,
    updateSources: jest.fn(async s => s),
    restoreDefaultSources: jest.fn(async () => []),
    remoteBackends: [],
    updateRemoteBackends: jest.fn(async b => b),
    dispatchTarget: 'local',
    setDispatchTarget: jest.fn(),
    activeRemoteBackend: null,
    searching: false,
    startingResultId: null,
    searchResults: [],
    searchStatuses: [],
    runSearch: jest.fn(async () => undefined),
    searchForTitle: jest.fn(),
    snapshot: {
      supported: true,
      tasks: [],
      config: {downloadLimitKbps: 0, uploadLimitKbps: 0, keepAwake: false, httpMaxSegments: 8},
    },
    filePickerTask: null,
    setFilePickerTaskId: jest.fn(),
    pendingTorrentDraft: null,
    setPendingTorrentDraft: jest.fn(),
    manualImportVisible: false,
    setManualImportVisible: jest.fn(),
    sourcesModalVisible: false,
    setSourcesModalVisible: jest.fn(),
    backendsModalVisible: false,
    setBackendsModalVisible: jest.fn(),
    startSearchResultDownload: jest.fn(async () => undefined),
    submitManualLink: jest.fn(async () => true),
    pullOpenListFileToLocal: jest.fn(async () => undefined),
    pickLocalTorrentFile: jest.fn(async () => undefined),
    confirmTorrentDraft: jest.fn(async () => undefined),
    applyTaskFilePriorities: jest.fn(async () => undefined),
    pauseTask: jest.fn(async () => true),
    resumeTask: jest.fn(async () => true),
    removeTask: jest.fn(async () => true),
    setSequential: jest.fn(async () => true),
    updateConfig: jest.fn(async () => undefined),
    relinkTask: jest.fn(async () => true),
    autoRelinkTask: jest.fn(async () => true),
    ...overrides,
  };
}

describe('ExploreDownloadsPage', () => {
  it('renders search results and starts download on tap', async () => {
    const startSearchResultDownload = jest.fn(async () => undefined);
    const resultItem: SearchResultItem = {
      id: 'res-1',
      sourceId: 'mikan',
      sourceName: 'Mikan',
      title: '[ANi] 葬送的芙莉莲 - 01 [1080P]',
      fansub: 'ANi',
      resolution: '1080P',
      downloadUrl: 'magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567',
      downloadKind: 'magnet',
      sizeBytes: 512 * 1024 * 1024,
      seeders: 42,
      leechers: 3,
    };
    const controller = makeController({
      segment: 'search',
      searchQuery: '芙莉莲',
      searchResults: [resultItem],
      searchStatuses: [{sourceId: 'mikan', sourceName: 'Mikan', ok: true, count: 1}],
      startSearchResultDownload,
    });

    let renderer!: ReactTestRenderer.ReactTestRenderer;
    await ReactTestRenderer.act(async () => {
      renderer = ReactTestRenderer.create(
        <ExploreDownloadsPage
          dark={false}
          foreground="#111827"
          secondary="#6B7280"
          accent="#2563EB"
          wide={false}
          controller={controller}
          onPlayDownloadedTask={jest.fn()}
        />,
      );
    });

    const downloadBtn = renderer.root.findByProps({testID: 'download-result-res-1'});
    await ReactTestRenderer.act(async () => {
      downloadBtn.props.onPress();
    });
    expect(startSearchResultDownload).toHaveBeenCalledWith(resultItem);
    await ReactTestRenderer.act(() => renderer.unmount());
  });

  it('renders queue controls including Revive file picker, Relink, Remove, and Play Now', async () => {
    const alertSpy = jest.spyOn(Alert, 'alert').mockImplementation(() => {});
    const setFilePickerTaskId = jest.fn();
    const relinkTask = jest.fn(async () => true);
    const onPlayDownloadedTask = jest.fn();

    const completedBtTask: DownloadTaskSnapshot = {
      taskId: 'bt-1',
      engineKind: 'local-libtorrent',
      kind: 'magnet',
      title: 'Frieren Batch',
      sourceURI: 'magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567',
      savePath: '/tmp/OrvexDownloads/Frieren Batch',
      state: 'completed',
      progress: 1,
      totalBytes: 1024 * 1024 * 100,
      downloadedBytes: 1024 * 1024 * 100,
      downloadRateBps: 0,
      uploadRateBps: 0,
      numPeers: 0,
      numSeeds: 0,
      hasMetadata: true,
      sequential: true,
      keepAwake: false,
      files: [{index: 0, path: '01.mkv', size: 1024 * 1024 * 100, progress: 1, priority: 4, isVideo: true, isSideFile: false}],
      createdAtMs: 1,
      updatedAtMs: 1,
    };

    const expiredHttpTask: DownloadTaskSnapshot = {
      taskId: 'http-1',
      engineKind: 'local-http',
      kind: 'http',
      title: 'Episode 02.mkv',
      sourceURI: 'https://cdn.example.com/old.mkv',
      savePath: '/tmp/OrvexDownloads/Episode 02.mkv',
      partPath: '/tmp/OrvexDownloads/Episode 02.mkv.orvexpart',
      state: 'expired',
      progress: 0.4,
      totalBytes: 1000,
      downloadedBytes: 400,
      downloadRateBps: 0,
      uploadRateBps: 0,
      numPeers: 0,
      numSeeds: 0,
      hasMetadata: true,
      sequential: true,
      keepAwake: false,
      files: [],
      createdAtMs: 2,
      updatedAtMs: 2,
    };

    const controller = makeController({
      segment: 'queue',
      snapshot: {
        supported: true,
        tasks: [completedBtTask, expiredHttpTask],
        config: {downloadLimitKbps: 0, uploadLimitKbps: 0, keepAwake: true},
      },
      setFilePickerTaskId,
      relinkTask,
    });

    let renderer!: ReactTestRenderer.ReactTestRenderer;
    await ReactTestRenderer.act(async () => {
      renderer = ReactTestRenderer.create(
        <ExploreDownloadsPage
          dark
          foreground="#F8FAFC"
          secondary="#94A3B8"
          accent="#60A5FA"
          wide
          controller={controller}
          onPlayDownloadedTask={onPlayDownloadedTask}
        />,
      );
    });

    await ReactTestRenderer.act(async () => {
      renderer.root.findByProps({testID: 'files-task-bt-1'}).props.onPress();
      renderer.root.findByProps({testID: 'play-task-bt-1'}).props.onPress();
    });
    expect(setFilePickerTaskId).toHaveBeenCalledWith('bt-1');
    expect(onPlayDownloadedTask).toHaveBeenCalledWith(completedBtTask);

    await ReactTestRenderer.act(async () => {
      renderer.root.findByProps({testID: 'relink-input-http-1'}).props.onChangeText('https://cdn.example.com/new.mkv');
    });
    await ReactTestRenderer.act(async () => {
      renderer.root.findByProps({testID: 'relink-submit-http-1'}).props.onPress();
    });
    expect(relinkTask).toHaveBeenCalledWith('http-1', 'https://cdn.example.com/new.mkv');

    await ReactTestRenderer.act(async () => {
      renderer.root.findByProps({testID: 'remove-task-bt-1'}).props.onPress();
    });
    expect(alertSpy).toHaveBeenCalled();

    expect(renderer.root.findAllByProps({testID: 'explore-keep-awake-switch'})).toHaveLength(0);
    await ReactTestRenderer.act(async () => {
      renderer.root.findByProps({testID: 'explore-queue-settings-toggle'}).props.onPress();
    });
    expect(renderer.root.findAllByProps({testID: 'explore-keep-awake-switch'}).length).toBeGreaterThan(0);

    alertSpy.mockRestore();
    await ReactTestRenderer.act(() => renderer.unmount());
  });
});
