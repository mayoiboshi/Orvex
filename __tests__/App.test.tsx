import {MediaCover} from '../src/ui/mediaComponents';
import NativeEdgeBackView from '../specs/OrvexEdgeBackViewNativeComponent';
import {HomeGlassButton} from '../src/ui/HomeGlassButton';
import NativeSystemTabs from '../specs/OrvexSystemTabsNativeComponent';
import {ThumbnailVisibilityProvider, ThumbnailVisibilityViewport} from '../src/native/thumbnailVisibility';
/**
 * @format
 */

import React from 'react';
import { AccessibilityInfo, Alert, Dimensions, Platform as NativePlatform, StyleSheet } from 'react-native';
import ReactTestRenderer from 'react-test-renderer';
import AsyncStorage from '@react-native-async-storage/async-storage';
import App from '../App';
import {ANIME_MATCHER_VERSION, animeMediaFingerprint} from '../src/metadata/metadataMatcher';
import {folderAccess} from '../src/media/folderAccess';
import {loadFolderLibrary} from '../src/media/folderLibrary';

// Exercise the real fallback menu actions here; native SwiftUI contracts have their own tests.
jest.mock('../src/ui/LibraryOptionsMenu', () => jest.requireActual('../src/ui/LibraryOptionsMenu.tsx'));

async function chooseLibraryMenu(renderer: ReactTestRenderer.ReactTestRenderer, path: string[]) {
  const wasMocked = jest.isMockFunction(Alert.alert);
  const priorImplementation = wasMocked ? jest.mocked(Alert.alert).getMockImplementation() : undefined;
  const alert = jest.spyOn(Alert, 'alert').mockImplementation(() => {});
  try {
    const trigger = renderer.root.findAllByProps({accessibilityLabel: '媒体库选项'})
      .find(node => typeof node.props.onPress === 'function');
    expect(trigger).toBeDefined();
    await ReactTestRenderer.act(() => {trigger!.props.onPress();});
    for (const label of path) {
      const actions = alert.mock.calls.at(-1)?.[2] ?? [];
      const action = actions.find(item => item.text?.replace(/^✓ /, '') === label || item.text?.startsWith(`${label} · `));
      if (!action?.onPress) throw new Error(`Missing library menu action ${label}; available: ${actions.map(item => item.text).join(', ')}`);
      await ReactTestRenderer.act(async () => {action.onPress!(); await new Promise<void>(resolve => setImmediate(resolve));});
    }
    return alert.mock.calls.at(-1)?.[2]?.map(item => item.text) ?? [];
  } finally {
    if (wasMocked) alert.mockImplementation(priorImplementation ?? (() => {}));
    else alert.mockRestore();
  }
}

jest.mock('../src/media/folderAccess', () => ({
  folderAccess: {
    pick: jest.fn(),
    pickFileReference: jest.fn(),
    inspectFileReference: jest.fn(),
    acquire: jest.fn(),
    list: jest.fn(),
    release: jest.fn(),
  },
}));

jest.mock('react-native-safe-area-context', () => {
  return {
    SafeAreaProvider: ({ children }: { children: React.ReactNode }) => children,
    useSafeAreaInsets: () => ({ top: 0, right: 0, bottom: 0, left: 0 }),
  };
});

jest.mock('../src/native/OrvexVLCPlayer', () => {
  const ReactModule = require('react');
  const { View } = require('react-native');
  return {
    OrvexVLCPlayer: (props: Record<string, unknown>) =>
      ReactModule.createElement(View, {
        ...props,
        testID: 'mock-orvex-vlc-player',
      }),
  };
});

jest.mock('@react-native-community/slider', () => {
  const ReactModule = require('react');
  const {View} = require('react-native');
  return (props: Record<string, unknown>) =>
    ReactModule.createElement(View, {...props, testID: props.testID ?? 'mock-subtitle-delay-slider'});
});

const initialTestWindow = Dimensions.get('window');
afterEach(async () => {await ReactTestRenderer.act(async () => {Dimensions.set({window: initialTestWindow});});});

beforeEach(async () => {
  await AsyncStorage.clear();
  jest.clearAllMocks();
  jest.mocked(folderAccess.pick).mockResolvedValue(null);
  jest.mocked(folderAccess.pickFileReference).mockResolvedValue(null);
  jest.mocked(folderAccess.inspectFileReference).mockImplementation(async (grant, canonicalIdentity) => ({name: 'Show.mkv', grant, canonicalIdentity}));
  jest.mocked(folderAccess.acquire).mockResolvedValue({handle: 'folder-lease'});
  jest.mocked(folderAccess.list).mockResolvedValue([]);
  jest.mocked(folderAccess.release).mockResolvedValue(undefined);
  await AsyncStorage.setItem('@orvex/metadata/anime/v1', JSON.stringify({
    schemaVersion: 1,
    automatic: false,
    records: {},
    queryCache: {},
  }));
});

const folderRoot = {
  id: '00000000-0000-4000-8000-000000000101',
  name: 'Video Archive',
  grant: 'opaque-root-bookmark',
  identity: 'volume:archive',
};

test('legacy landscape: folder videos use synthetic identities and transient bookmarks through browsing, sibling queue and history', async () => {
  await ReactTestRenderer.act(async () => {const window = Dimensions.get('window'); Dimensions.set({window: {...window, height: window.width - 1}});});
  jest.mocked(folderAccess.pick).mockResolvedValue({
    name: folderRoot.name,
    grant: folderRoot.grant,
    identity: folderRoot.identity,
  });
  jest.mocked(folderAccess.acquire)
    .mockResolvedValueOnce({handle: 'folder-lease', identity: folderRoot.identity})
    .mockResolvedValue({handle: 'folder-lease-refreshed', identity: folderRoot.identity, grant: 'refreshed-root-bookmark'});
  jest.mocked(folderAccess.list).mockImplementation(async (_handle, path) => {
    if (path === '') return [{name: 'Season 1', directory: true, size: 0, modifiedAtMs: 10}];
    if (path === 'Season 1') return [
      ...[1, 2].map(episode => ({
        name: `Show S01E0${episode}.mkv`,
        directory: false,
        identity: `volume:episode-${episode}`,
        size: episode * 100,
        modifiedAtMs: episode * 1000,
      })),
      {name: 'Extras', directory: true, identity: 'volume:extras', size: 0, modifiedAtMs: 3000},
    ];
    if (path === 'Season 1/Extras') return [{name: 'Preview.mkv', directory: false, identity: 'volume:preview', size: 300, modifiedAtMs: 4000}];
    return [];
  });

  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async () => {
    renderer = ReactTestRenderer.create(<App />);
    await new Promise<void>(resolve => setImmediate(resolve));
  });
  const pressLabel = async (label: string) => {
    const target = renderer.root.findAllByProps({accessibilityLabel: label})
      .find(item => typeof item.props.onPress === 'function');
    if (!target) throw new Error(`No pressable found for ${label}`);
    await ReactTestRenderer.act(async () => { await target.props.onPress(); });
  };
  const player = () => renderer.root.findByProps({testID: 'mock-orvex-vlc-player'});

  await pressLabel('媒体库');
  await pressLabel('导入文件夹');
  await ReactTestRenderer.act(async () => {
    await new Promise<void>(resolve => setTimeout(resolve, 20));
  });
  const index = JSON.parse(await AsyncStorage.getItem('@orvex/folders/v1') ?? '{}');
  expect(index.roots).toHaveLength(1);
  expect(index.entries.filter((entry: {directory: boolean}) => !entry.directory)).toHaveLength(3);
  const rootId = index.roots[0].id as string;
  const videoRows = index.entries.filter((entry: {directory: boolean}) => !entry.directory);
  const selectedVideoId = videoRows.find((row: {path: string}) => row.path.endsWith('E02.mkv')).id as string;
  const expectedRelativeId = `Folders/${rootId}/${selectedVideoId}`;
  await chooseLibraryMenu(renderer, ['已授权文件夹', folderRoot.name, '浏览文件夹']);
  await pressLabel('打开文件夹 Season 1');
  await pressLabel('播放 Show S01E02.mkv');

  expect(player().props.sourcePath).toBe(expectedRelativeId);
  expect(player().props.sourceFolderGrant).toBe(folderRoot.grant);
  expect(player().props.sourceFolderPath).toBe('Season 1/Show S01E02.mkv');
  expect(player().props.sourceFolderRootId).toBe(index.roots[0].id);
  expect(player().props.sourceFolderEntryId).toBe(index.entries.find((entry: {path: string; id: string}) => entry.path === 'Season 1/Show S01E02.mkv').id);
  const queue = JSON.parse(player().props.episodeQueueJson as string);
  expect(queue.items).toHaveLength(2);
  expect(queue.items[1]).toMatchObject({title: 'Show', episodeLabel: '第 1 季 · 第 2 集'});
  expect(queue.items.map((item: {folderPath: string}) => item.folderPath)).toEqual([
    'Season 1/Show S01E01.mkv',
    'Season 1/Show S01E02.mkv',
  ]);
  const bookmarkLeak = JSON.parse(await AsyncStorage.getItem('@orvex/library/v1') ?? '{}');
  expect(bookmarkLeak.media.every((item: {folderGrant?: string}) => !item.folderGrant)).toBe(true);
  const sessionId = player().props.sessionId as string;
  await ReactTestRenderer.act(() => player().props.onPlaybackEvent({
    type: 'paused',
    sessionId,
    mediaId: selectedVideoId,
    positionMs: 1200,
    durationMs: 5000,
    isPlaying: false,
  }));
  // New subtitle scan uses only this video's authorized immediate directory.
  await ReactTestRenderer.act(() => player().props.onPlaybackEvent({type: 'paused', sessionId,
    mediaId: selectedVideoId, generation: '1', positionMs: 1200, durationMs: 5000, isPlaying: false}));
  jest.mocked(folderAccess.list).mockResolvedValueOnce([
    {name: 'Show S01E02.mkv', directory: false, size: 200, modifiedAtMs: 1},
    {name: 'Show S01E02.chs.ass', directory: false, size: 20, modifiedAtMs: 1},
    {name: 'Show S01E01.ass', directory: false, size: 20, modifiedAtMs: 1},
    {name: '../bad.ass', directory: false, size: 20, modifiedAtMs: 1},
    {name: 'nested', directory: true, size: 0, modifiedAtMs: 1},
  ]);
  await ReactTestRenderer.act(async () => {
    player().props.onPlaybackEvent({type: 'controlRequested', sessionId, mediaId: selectedVideoId,
      generation: '1', controlType: 'subtitleDirectoryScan', controlValue: JSON.stringify({token: 'scan-proof', smartEnabled: true, explicitIntent: 'none'})});
    await new Promise<void>(resolve => setImmediate(resolve));
  });
  const scanCommand = JSON.parse(player().props.controlCommand);
  expect(scanCommand.type).toBe('subtitleDirectoryResult');
  const scanResult = JSON.parse(scanCommand.value);
  expect(scanResult.token).toBe('scan-proof');
  expect(scanResult.automaticId).toBe('Show S01E02.chs.ass');
  expect(scanResult.items[0]).toMatchObject({recommended: true, rank: 2, reason: '名称匹配（语言后缀）'});
  expect(scanResult.trust).toBeUndefined(); // Work confirmation is no longer a scan prerequisite.
  expect(scanResult.items.map((item: {name: string}) => item.name)).toEqual(['Show S01E02.chs.ass', 'Show S01E01.ass']);
  expect(scanCommand.value).not.toContain('bookmark');
  expect(folderAccess.list).toHaveBeenLastCalledWith('folder-lease-refreshed', 'Season 1');
  expect(folderAccess.release).toHaveBeenCalledWith('folder-lease-refreshed');
  await ReactTestRenderer.act(() => player().props.onPlaybackEvent({type: 'controlApplied', sessionId,
    mediaId: selectedVideoId, generation: '1', controlType: 'subtitleDirectoryResult', controlRequestId: scanCommand.requestId, controlValue: 'received'}));

  const requestScan = async (token: string) => {
    await ReactTestRenderer.act(async () => {
      player().props.onPlaybackEvent({type: 'controlRequested', sessionId, mediaId: selectedVideoId,
        generation: '1', controlType: 'subtitleDirectoryScan', controlValue: token});
      await new Promise<void>(resolve => setImmediate(resolve));
    });
    return JSON.parse(player().props.controlCommand);
  };
  const acknowledgeScan = async (command: {requestId: string}) => {
    await ReactTestRenderer.act(() => player().props.onPlaybackEvent({type: 'controlApplied', sessionId,
      mediaId: selectedVideoId, generation: '1', controlType: 'subtitleDirectoryResult', controlRequestId: command.requestId, controlValue: 'received'}));
  };
  jest.mocked(folderAccess.acquire).mockRejectedValueOnce(new Error('expired permission'));
  const failedScan = await requestScan('expired');
  expect(JSON.parse(failedScan.value)).toMatchObject({token: 'expired', items: [], error: expect.stringContaining('授权已失效')});
  await acknowledgeScan(failedScan);
  const tooMany = Array.from({length: 1001}, (_, candidateIndex) => ({name: `Other ${candidateIndex}.ass`, directory: false, size: 20, modifiedAtMs: 1}));
  tooMany[0].name = 'Show S01E02.ass'; tooMany[1000].name = 'Show S01E02.srt';
  jest.mocked(folderAccess.list).mockResolvedValueOnce([...tooMany, {name: 'Show S01E02.mkv', directory: false, size: 200, modifiedAtMs: 1}]);
  const cappedScan = await requestScan('capped');
  expect(JSON.parse(cappedScan.value).automaticId).toBeUndefined();
  expect(JSON.parse(cappedScan.value).error).toContain('仅显示前 1000');
  await acknowledgeScan(cappedScan);
  let finishOldScan!: (value: Array<{name: string; directory: boolean; size: number; modifiedAtMs: number}>) => void;
  jest.mocked(folderAccess.list).mockImplementationOnce(() => new Promise(resolve => {finishOldScan = resolve;}));
  await requestScan('older');
  jest.mocked(folderAccess.list).mockResolvedValueOnce([]);
  const newerScan = await requestScan('newer');
  expect(JSON.parse(newerScan.value).token).toBe('newer');
  await acknowledgeScan(newerScan);
  await ReactTestRenderer.act(async () => {
    finishOldScan([{name: 'Show S01E02.ass', directory: false, size: 20, modifiedAtMs: 1}]);
    await new Promise<void>(resolve => setImmediate(resolve));
  });
  expect(JSON.parse(player().props.controlCommand).requestId).toBe(newerScan.requestId);
  // Real App bridge: native close/Off invalidates an async scan, not just its rendering.
  let finishClosedScan!: (value: Array<{name: string; directory: boolean; size: number; modifiedAtMs: number}>) => void;
  jest.mocked(folderAccess.list).mockImplementationOnce(() => new Promise(resolve => {finishClosedScan = resolve;}));
  await requestScan('closed');
  await ReactTestRenderer.act(() => player().props.onPlaybackEvent({type: 'controlRequested', sessionId,
    mediaId: selectedVideoId, generation: '1', controlType: 'subtitleDirectoryInvalidate', controlValue: ''}));
  await ReactTestRenderer.act(async () => {
    finishClosedScan([{name: 'Show S01E02.mkv', directory: false, size: 200, modifiedAtMs: 1},
      {name: 'Show S01E02.ass', directory: false, size: 20, modifiedAtMs: 1}]);
    await new Promise<void>(resolve => setImmediate(resolve));
  });
  expect(JSON.parse(player().props.controlCommand).requestId).toBe(newerScan.requestId);


  const afterFolderPlayback = JSON.parse(await AsyncStorage.getItem('@orvex/library/v1') ?? '{}');
  expect(afterFolderPlayback.media.map((item: {id: string}) => item.id).sort()).toEqual(
    videoRows.map((row: {id: string}) => row.id).sort(),
  );
  expect(afterFolderPlayback.history).toContainEqual(expect.objectContaining({mediaId: selectedVideoId, positionMs: 1200}));
  expect(renderer.root.findByProps({testID: 'player-detail-folder-browser'})).toBeTruthy();
  expect(renderer.root.findByProps({testID: `player-detail-entry-${selectedVideoId}`}).props.accessibilityState.selected).toBe(true);
  const extras = index.entries.find((row: {path: string; directory: boolean}) => row.directory && row.path.endsWith('/Extras'));
  const sessionBeforeDirectoryNavigation = player().props.sessionId;
  const hostBeforeDirectoryNavigation = player().instance;
  const playerTools = renderer.root.findByProps({testID: 'player-browser-tools'});
  const playerSearchField = playerTools.findByProps({testID: 'player-browser-search-field'});
  const playerUnplayedSwitch = playerTools.findByProps({testID: 'player-browser-unplayed'});
  expect(StyleSheet.flatten(playerTools.props.style)).toMatchObject({flexDirection: 'row', alignItems: 'stretch'});
  for (const control of [playerSearchField, playerUnplayedSwitch]) {
    expect(StyleSheet.flatten(control.props.style)).toMatchObject({minHeight: 44, borderRadius: 22});
  }
  const browserSearch = () => renderer.root.findByProps({testID: 'player-browser-search'});
  await ReactTestRenderer.act(() => browserSearch().props.onChangeText('Preview'));
  expect(renderer.root.findByProps({testID: 'player-browser-empty'})).toBeTruthy();
  expect(renderer.root.findAllByProps({testID: `player-detail-entry-${videoRows.find((row: {path: string}) => row.path.endsWith('Preview.mkv')).id}`})).toHaveLength(0);
  expect(renderer.root.findByProps({testID: `player-detail-directory-${extras.id}`})).toBeTruthy();
  await ReactTestRenderer.act(() => playerSearchField.findByProps({testID: 'player-browser-clear-search'}).props.onPress());
  expect(browserSearch().props.value).toBe('');
  await ReactTestRenderer.act(() => renderer.root.findByProps({testID: 'player-browser-unplayed'}).props.onPress());
  expect(renderer.root.findAllByProps({testID: `player-detail-entry-${selectedVideoId}`})).toHaveLength(0);
  await ReactTestRenderer.act(() => browserSearch().props.onChangeText('no matching filename'));
  expect(renderer.root.findByProps({testID: 'player-browser-empty'})).toBeTruthy();
  await ReactTestRenderer.act(() => renderer.root.findByProps({testID: 'player-browser-reset'}).props.onPress());
  expect(browserSearch().props.value).toBe('');
  expect(renderer.root.findByProps({testID: 'player-browser-unplayed'}).props.accessibilityState.checked).toBe(false);
  expect(renderer.root.findByProps({testID: `player-detail-entry-${selectedVideoId}`})).toBeTruthy();
  await ReactTestRenderer.act(() => renderer.root.findByProps({testID: 'player-browser-unplayed'}).props.onPress());
  await ReactTestRenderer.act(() => browserSearch().props.onChangeText('no matching filename'));
  expect(player().props.sessionId).toBe(sessionBeforeDirectoryNavigation);
  expect(JSON.parse(player().props.episodeQueueJson).items).toHaveLength(2);
  const extrasDirectory = renderer.root.findByProps({testID: `player-detail-directory-${extras.id}`});
  await ReactTestRenderer.act(() => extrasDirectory.props.onPress());
  expect(browserSearch().props.value).toBe('');
  expect(renderer.root.findByProps({testID: 'player-browser-unplayed'}).props.accessibilityState.checked).toBe(true);
  const preview = index.entries.find((row: {path: string}) => row.path.endsWith('/Preview.mkv'));
  expect(renderer.root.findByProps({testID: `player-detail-entry-${preview.id}`})).toBeTruthy();
  expect(player().props.sessionId).toBe(sessionBeforeDirectoryNavigation);
  expect(player().instance).toBe(hostBeforeDirectoryNavigation);
  await pressLabel('返回播放器目录根列表');
  await ReactTestRenderer.act(() => browserSearch().props.onChangeText('no matching filename'));
  expect(renderer.root.findByProps({testID: `player-detail-root-${rootId}`})).toBeTruthy();
  await pressLabel(`打开媒体文件夹 ${folderRoot.name}`);
  expect(browserSearch().props.value).toBe('');
  expect(renderer.root.findByProps({testID: 'player-browser-unplayed'}).props.accessibilityState.checked).toBe(true);
  await pressLabel('打开文件夹 Season 1');
  const firstEpisode = index.entries.find((row: {path: string}) => row.path.endsWith('E01.mkv'));
  const folderEpisodeRow = renderer.root.findByProps({testID: `player-detail-entry-${firstEpisode.id}`});
  expect(StyleSheet.flatten(folderEpisodeRow.props.style).minHeight).toBe(112);
  const phoneArtwork = StyleSheet.flatten(renderer.root.findByProps({testID: `player-detail-artwork-${firstEpisode.id}`}).props.style);
  expect(phoneArtwork.width / phoneArtwork.height).toBeCloseTo(16 / 9, 2);
  await ReactTestRenderer.act(() => folderEpisodeRow.props.onPress());
  const sessionAfterFolderPick = player().props.sessionId as string;
  expect(player().props.sourceMediaId).toBe(firstEpisode.id);
  expect(JSON.parse(player().props.episodeQueueJson as string).currentIndex).toBe(0);
  expect(sessionAfterFolderPick).not.toBe(sessionId);
  await ReactTestRenderer.act(() => player().props.onPlaybackEvent({
    type: 'progress',
    sessionId,
    mediaId: selectedVideoId,
    positionMs: 4000,
    durationMs: 5000,
    isPlaying: false,
  }));
  const historyAfterOldSession = JSON.parse(await AsyncStorage.getItem('@orvex/library/v1') ?? '{}').history;
  expect(historyAfterOldSession.find((row: {mediaId: string}) => row.mediaId === selectedVideoId)?.positionMs).toBe(1200);

  await pressLabel('返回');
  await chooseLibraryMenu(renderer, ['已授权文件夹', folderRoot.name, '重新扫描']);
  const refreshedIndex = JSON.parse(await AsyncStorage.getItem('@orvex/folders/v1') ?? '{}');
  expect(refreshedIndex.roots[0].grant).toBe('refreshed-root-bookmark');
  await ReactTestRenderer.act(() => player().props.onPlaybackEvent({
    type: 'fullscreenChanged',
    sessionId: sessionAfterFolderPick,
    mediaId: firstEpisode.id,
    controlType: 'fullscreen',
    controlValue: 'true',
    generation: '1',
  }));
  await ReactTestRenderer.act(() => player().props.onPlaybackEvent({
    type: 'episodeSelected',
    sessionId: sessionAfterFolderPick,
    mediaId: firstEpisode.id,
    positionMs: 1200,
    durationMs: 5000,
    controlType: 'episodeSelection',
    controlValue: '1',
    generation: '1',
  }));
  const secondEpisode = refreshedIndex.entries.find((row: {path: string}) => row.path.endsWith('E02.mkv'));
  expect(player().props.sourceMediaId).toBe(secondEpisode.id);
  expect(player().props.sourceFolderGrant).toBe('refreshed-root-bookmark');
  const refreshedQueue = JSON.parse(player().props.episodeQueueJson as string);
  expect(player().props.sessionId).not.toBe(sessionAfterFolderPick);
  expect(refreshedQueue).toMatchObject({sessionId: player().props.sessionId, currentIndex: 1});
  expect(refreshedQueue.items.every(
    (item: {folderGrant: string}) => item.folderGrant === 'refreshed-root-bookmark',
  )).toBe(true);
  await ReactTestRenderer.act(() => player().props.onPlaybackEvent({
    type: 'progress',
    sessionId: sessionAfterFolderPick,
    mediaId: firstEpisode.id,
    positionMs: 4000,
    durationMs: 5000,
    isPlaying: false,
  }));
  const historyAfterStaleEvent = JSON.parse(await AsyncStorage.getItem('@orvex/library/v1') ?? '{}').history;
  expect(historyAfterStaleEvent.find((row: {mediaId: string}) => row.mediaId === selectedVideoId)?.positionMs).toBe(1200);
  expect(historyAfterStaleEvent.some((row: {mediaId: string}) => row.mediaId === firstEpisode.id)).toBe(false);
  await ReactTestRenderer.act(() => renderer.unmount());
});

test('wide player detail keeps the VLC host in the left column and shows a 16:9 folder sidebar', async () => {
  const rootId = '00000000-0000-4000-8000-000000000111';
  const directoryId = '00000000-0000-4000-8000-000000000112';
  const mediaId = '00000000-0000-4000-8000-000000000113';
  const root = {...folderRoot, id: rootId};
  const window = Dimensions.get('window');
  const screen = Dimensions.get('screen');
  const landscape = {...window, width: 1194, height: 834};
  Dimensions.set({window: landscape, screen: {...screen, width: 1194, height: 834}});
  await AsyncStorage.setItem('@orvex/folders/v1', JSON.stringify({schemaVersion: 1, roots: [root], entries: [
    {id: directoryId, rootId, path: 'Showcase', directory: true, size: 0, modifiedAtMs: 10, available: true},
    {id: mediaId, rootId, path: 'Showcase/Show.mkv', directory: false, size: 100, modifiedAtMs: 20, available: true},
    {id: '00000000-0000-4000-8000-000000000114', rootId, path: 'Showcase/Missing.mkv', directory: false, size: 100, modifiedAtMs: 20, available: false},
  ]}));
  await AsyncStorage.setItem('@orvex/library/v1', JSON.stringify({schemaVersion: 1, media: [
    {id: mediaId, relativePath: `Folders/${rootId}/${mediaId}`, name: 'Show.mkv', importedAtMs: 20, sourceKind: 'folder', folderRootId: rootId, folderPath: 'Showcase/Show.mkv', available: true},
  ], history: []}));
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  let unmounted = false;
  try {
    await ReactTestRenderer.act(async () => {
      renderer = ReactTestRenderer.create(<App />);
      await new Promise<void>(resolve => setImmediate(resolve));
    });
    const pressLabel = async (label: string) => {
      const target = renderer.root.findAllByProps({accessibilityLabel: label})
        .find(item => typeof item.props.onPress === 'function');
      if (!target) throw new Error(`No pressable found for ${label}`);
      await ReactTestRenderer.act(() => target.props.onPress());
    };
    await pressLabel('媒体库');
    await chooseLibraryMenu(renderer, ['已授权文件夹', root.name, '浏览文件夹']);
    await pressLabel('打开文件夹 Showcase');
    await pressLabel('播放 Show.mkv');
    const player = () => renderer.root.findByProps({testID: 'mock-orvex-vlc-player'});
    const nativeInstance = player().instance;
    const layout = StyleSheet.flatten(renderer.root.findByProps({testID: 'player-detail-layout'}).props.style);
    const panel = StyleSheet.flatten(renderer.root.findByProps({testID: 'player-detail-folder-browser'}).props.style);
    const artwork = StyleSheet.flatten(renderer.root.findByProps({testID: `player-detail-artwork-${mediaId}`}).props.style);
    expect(layout.flexDirection).toBe('row');
    expect(panel.width).toBe(360);
    expect(artwork.width / artwork.height).toBeCloseTo(16 / 9, 2);
    expect(renderer.root.findByProps({testID: 'player-detail-folder-list'})).toBeTruthy();
    await ReactTestRenderer.act(() => renderer.root.findByProps({testID: 'player-browser-search'}).props.onChangeText('missing'));
    const unavailable = renderer.root.findByProps({testID: 'player-detail-entry-00000000-0000-4000-8000-000000000114'});
    expect(unavailable.props.disabled).toBe(true);
    await ReactTestRenderer.act(() => renderer.root.findByProps({testID: 'player-browser-unplayed'}).props.onPress());
    expect(renderer.root.findByProps({testID: 'player-detail-entry-00000000-0000-4000-8000-000000000114'}).props.disabled).toBe(true);
    await pressLabel('返回播放器目录根列表');
    expect(player().instance).toBe(nativeInstance);
    await ReactTestRenderer.act(() => renderer.unmount());
    unmounted = true;
  } finally {
    if (renderer && !unmounted) {
      await ReactTestRenderer.act(() => renderer.unmount());
    }
    await ReactTestRenderer.act(() => Dimensions.set({window, screen}));
  }
});

test('cancelling a recursive scan keeps partial discoveries and leaves unseen rows available', async () => {
  const existingEntry = {
    id: '00000000-0000-4000-8000-000000000102',
    rootId: folderRoot.id,
    path: 'Season 1/Existing.mkv',
    directory: false,
    identity: 'volume:existing',
    size: 10,
    modifiedAtMs: 20,
    available: true,
  };
  const priorIndex = {schemaVersion: 1, roots: [{...folderRoot, scannedAtMs: 1234}], entries: [existingEntry]};
  await AsyncStorage.setItem('@orvex/folders/v1', JSON.stringify(priorIndex));
  await AsyncStorage.setItem('@orvex/library/v1', JSON.stringify({
    schemaVersion: 1,
    media: [{
      id: existingEntry.id,
      relativePath: `Folders/${folderRoot.id}/${existingEntry.id}`,
      name: 'Existing.mkv',
      importedAtMs: 20,
      sourceKind: 'folder',
      folderRootId: folderRoot.id,
      folderPath: existingEntry.path,
      available: true,
    }],
    history: [{mediaId: existingEntry.id, positionMs: 100, durationMs: 1000, updatedAtMs: 30}],
  }));
  let releaseChildren!: (rows: Array<{name: string; directory: boolean; size: number; modifiedAtMs: number}>) => void;
  jest.mocked(folderAccess.list).mockImplementation((_handle, path) => path === ''
    ? Promise.resolve([
      {name: 'Season 1', directory: true, size: 0, modifiedAtMs: 1},
      {name: 'NewAtRoot.mkv', directory: false, identity: 'volume:new-root', size: 5, modifiedAtMs: 5},
    ])
    : new Promise(resolve => { releaseChildren = resolve; }));

  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async () => {
    renderer = ReactTestRenderer.create(<App />);
    await new Promise<void>(resolve => setImmediate(resolve));
  });
  const pressLabel = async (label: string) => {
    const target = renderer.root.findAllByProps({accessibilityLabel: label})
      .find(item => typeof item.props.onPress === 'function');
    if (!target) throw new Error(`No pressable found for ${label}`);
    await ReactTestRenderer.act(() => { target.props.onPress(); });
  };
  await pressLabel('媒体库');
  await chooseLibraryMenu(renderer, ['已授权文件夹', folderRoot.name, '重新扫描']);
  await ReactTestRenderer.act(async () => new Promise<void>(resolve => setTimeout(resolve, 5)));
  expect(await chooseLibraryMenu(renderer, ['已授权文件夹', folderRoot.name])).toEqual(expect.arrayContaining(['浏览文件夹', '文件夹操作进行中']));
  expect(await chooseLibraryMenu(renderer, ['已授权文件夹', folderRoot.name])).not.toEqual(expect.arrayContaining(['重新扫描', '重新授权']));
  await pressLabel('取消文件夹扫描');
  await ReactTestRenderer.act(async () => {
    releaseChildren([{name: 'NewInside.mkv', directory: false, size: 6, modifiedAtMs: 6}]);
    await new Promise<void>(resolve => setTimeout(resolve, 5));
  });
  const partialIndex = JSON.parse(await AsyncStorage.getItem('@orvex/folders/v1') ?? '{}');
  expect(partialIndex.roots[0].scannedAtMs).toBe(1234);
  expect(partialIndex.roots[0].issue).toBe('扫描已取消；已保留已发现条目和未访问条目。');
  expect(partialIndex.entries.find((row: {id: string}) => row.id === existingEntry.id).available).toBe(true);
  expect(partialIndex.entries.some((row: {path: string}) => row.path === 'NewAtRoot.mkv')).toBe(true);
  expect(partialIndex.entries.some((row: {path: string}) => row.path.endsWith('NewInside.mkv'))).toBe(false);
  expect(JSON.parse(await AsyncStorage.getItem('@orvex/library/v1') ?? '{}').history).toHaveLength(1);
  expect((await loadFolderLibrary()).roots[0].issue).toBe('扫描已取消；已保留已发现条目和未访问条目。');
  expect(renderer.root.findAll(node => node.props.children === '扫描已取消；已保留已发现条目和未访问条目。').length).toBeGreaterThan(0);
  await ReactTestRenderer.act(() => renderer.unmount());
});

test('folder authorization failure keeps existing entries and playback history', async () => {
  const entry = {
    id: '00000000-0000-4000-8000-000000000103',
    rootId: folderRoot.id,
    path: 'Show.mkv',
    directory: false,
    identity: 'volume:show',
    size: 10,
    modifiedAtMs: 20,
    available: true,
  };
  await AsyncStorage.setItem('@orvex/folders/v1', JSON.stringify({schemaVersion: 1, roots: [folderRoot], entries: [entry]}));
  const priorHistory = [{mediaId: entry.id, positionMs: 100, durationMs: 1000, updatedAtMs: 30}];
  await AsyncStorage.setItem('@orvex/library/v1', JSON.stringify({
    schemaVersion: 1,
    media: [{id: entry.id, relativePath: `Folders/${folderRoot.id}/${entry.id}`, name: 'Show.mkv', importedAtMs: 20, sourceKind: 'folder', folderRootId: folderRoot.id, folderPath: entry.path, available: true}],
    history: priorHistory,
  }));
  jest.mocked(folderAccess.acquire).mockRejectedValue(new Error('bookmark revoked'));
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async () => {
    renderer = ReactTestRenderer.create(<App />);
    await new Promise<void>(resolve => setImmediate(resolve));
  });
  const pressLabel = async (label: string) => {
    const target = renderer.root.findAllByProps({accessibilityLabel: label})
      .find(item => typeof item.props.onPress === 'function');
    if (!target) throw new Error(`No pressable found for ${label}`);
    await ReactTestRenderer.act(async () => { await target.props.onPress(); });
  };
  await pressLabel('媒体库');
  await chooseLibraryMenu(renderer, ['已授权文件夹', folderRoot.name, '重新扫描']);
  await ReactTestRenderer.act(async () => new Promise<void>(resolve => setImmediate(resolve)));
  const persistedIndex = JSON.parse(await AsyncStorage.getItem('@orvex/folders/v1') ?? '{}');
  expect(persistedIndex.entries[0].available).toBe(true);
  expect(persistedIndex.roots[0].issue).toBe('bookmark revoked');
  expect(JSON.parse(await AsyncStorage.getItem('@orvex/library/v1') ?? '{}').history).toEqual(priorHistory);
  await ReactTestRenderer.act(() => renderer.unmount());
});

test('a cancelled scan that resolves after a newer scan cannot overwrite its index or state', async () => {
  const existingEntry = {
    id: '00000000-0000-4000-8000-000000000104',
    rootId: folderRoot.id,
    path: 'Season 1/Existing.mkv',
    directory: false,
    identity: 'volume:existing-race',
    size: 10,
    modifiedAtMs: 20,
    available: true,
  };
  await AsyncStorage.setItem('@orvex/folders/v1', JSON.stringify({schemaVersion: 1, roots: [folderRoot], entries: [existingEntry]}));
  await AsyncStorage.setItem('@orvex/library/v1', JSON.stringify({
    schemaVersion: 1,
    media: [{id: existingEntry.id, relativePath: `Folders/${folderRoot.id}/${existingEntry.id}`, name: 'Existing.mkv', importedAtMs: 20, sourceKind: 'folder', folderRootId: folderRoot.id, folderPath: existingEntry.path, available: true}],
    history: [{mediaId: existingEntry.id, positionMs: 100, durationMs: 1000, updatedAtMs: 30}],
  }));
  jest.mocked(folderAccess.acquire)
    .mockResolvedValueOnce({handle: 'old-scan'})
    .mockResolvedValueOnce({handle: 'new-scan'});
  let signalOldChildren!: () => void;
  let signalNewReleased!: () => void;
  let signalOldReleased!: () => void;
  const oldChildrenStarted = new Promise<void>(resolve => {signalOldChildren = resolve;});
  const newScanReleased = new Promise<void>(resolve => {signalNewReleased = resolve;});
  const oldScanReleased = new Promise<void>(resolve => {signalOldReleased = resolve;});
  jest.mocked(folderAccess.release).mockImplementation(async handle => {
    if (handle === 'new-scan') signalNewReleased();
    if (handle === 'old-scan') signalOldReleased();
  });
  let releaseOldChildren!: (rows: Array<{name: string; directory: boolean; identity?: string; size: number; modifiedAtMs: number}>) => void;
  jest.mocked(folderAccess.list).mockImplementation((handle, path) => {
    if (handle === 'old-scan' && path === '') {
      return Promise.resolve([
        {name: 'Season 1', directory: true, size: 0, modifiedAtMs: 1},
        {name: 'OldPartial.mkv', directory: false, identity: 'volume:old-partial', size: 1, modifiedAtMs: 1},
      ]);
    }
    if (handle === 'old-scan') return new Promise(resolve => { releaseOldChildren = resolve; signalOldChildren(); });
    if (path === '') return Promise.resolve([
      {name: 'NewResult.mkv', directory: false, identity: 'volume:new-result', size: 2, modifiedAtMs: 2},
    ]);
    return Promise.resolve([]);
  });

  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async () => {
    renderer = ReactTestRenderer.create(<App />);
    await new Promise<void>(resolve => setImmediate(resolve));
  });
  const pressLabel = async (label: string, awaitHandler = true) => {
    const target = renderer.root.findAllByProps({accessibilityLabel: label})
      .find(item => typeof item.props.onPress === 'function');
    if (!target) throw new Error(`No pressable found for ${label}`);
    if (awaitHandler) await ReactTestRenderer.act(async () => { await target.props.onPress(); });
    else await ReactTestRenderer.act(() => { target.props.onPress(); });
  };
  await pressLabel('媒体库');
  await chooseLibraryMenu(renderer, ['已授权文件夹', folderRoot.name, '重新扫描']);
  await ReactTestRenderer.act(async () => {await oldChildrenStarted;});
  expect(releaseOldChildren).toBeDefined();
  await pressLabel('取消文件夹扫描', false);
  await chooseLibraryMenu(renderer, ['已授权文件夹', folderRoot.name, '重新扫描']);
  await ReactTestRenderer.act(async () => {await newScanReleased;});
  const committedIndex = JSON.parse(await AsyncStorage.getItem('@orvex/folders/v1') ?? '{}');
  expect(committedIndex.entries.some((row: {path: string}) => row.path === 'NewResult.mkv')).toBe(true);

  await ReactTestRenderer.act(async () => {
    releaseOldChildren([{name: 'LateStale.mkv', directory: false, identity: 'volume:stale', size: 3, modifiedAtMs: 3}]);
    await oldScanReleased;
  });
  const afterOldCompletion = JSON.parse(await AsyncStorage.getItem('@orvex/folders/v1') ?? '{}');
  expect(afterOldCompletion).toEqual(committedIndex);
  expect(afterOldCompletion.entries.some((row: {path: string}) => row.path === 'OldPartial.mkv' || row.path === 'Season 1/LateStale.mkv')).toBe(false);
  expect(JSON.parse(await AsyncStorage.getItem('@orvex/library/v1') ?? '{}').history).toHaveLength(1);
  await ReactTestRenderer.act(() => renderer.unmount());
});

test('reauthorization without matching identity or exact bookmark does not replace a folder root', async () => {
  await AsyncStorage.setItem('@orvex/folders/v1', JSON.stringify({schemaVersion: 1, roots: [folderRoot], entries: []}));
  jest.mocked(folderAccess.pick).mockResolvedValue({name: 'Other Folder', grant: 'different-bookmark'});
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async () => {
    renderer = ReactTestRenderer.create(<App />);
    await new Promise<void>(resolve => setImmediate(resolve));
  });
  const pressLabel = async (label: string) => {
    const target = renderer.root.findAllByProps({accessibilityLabel: label})
      .find(item => typeof item.props.onPress === 'function');
    if (!target) throw new Error(`No pressable found for ${label}`);
    await ReactTestRenderer.act(async () => { await target.props.onPress(); });
  };
  await pressLabel('媒体库');
  await chooseLibraryMenu(renderer, ['已授权文件夹', folderRoot.name, '重新授权']);
  const persisted = JSON.parse(await AsyncStorage.getItem('@orvex/folders/v1') ?? '{}');
  expect(persisted.roots[0]).toMatchObject({id: folderRoot.id, grant: folderRoot.grant, identity: folderRoot.identity});
  expect(folderAccess.acquire).not.toHaveBeenCalled();
  await ReactTestRenderer.act(() => renderer.unmount());
});

test('renders correctly', async () => {
  await ReactTestRenderer.act(() => {
    ReactTestRenderer.create(<App />);
  });
});

test('bottom navigation floats above the scroll viewport and switches tabs', async () => {
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async () => {
    renderer = ReactTestRenderer.create(<App />);
    await new Promise<void>(resolve => setImmediate(resolve));
  });
  const tabBar = renderer.root.findByProps({testID: 'bottom-tab-bar'});
  expect(StyleSheet.flatten(tabBar.props.style).zIndex).toBeGreaterThan(1);
  const libraryTab = renderer.root.findByProps({accessibilityLabel: '媒体库'});
  await ReactTestRenderer.act(() => libraryTab.props.onPress());
  expect(renderer.root.findAll(node => node.props.children === '媒体库').length).toBeGreaterThan(0);
  await ReactTestRenderer.act(() => renderer.unmount());
});

test('content tabs use V2 page headers and iPhone settings uses its native title', async () => {
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async () => {
    renderer = ReactTestRenderer.create(<App />);
    await new Promise<void>(resolve => setImmediate(resolve));
  });
  for (const [tab, title] of [['home', 'Orvex'], ['library', '媒体库'], ['explore', '探索'], ['history', '播放记录'], ['settings', '设置']]) {
    await ReactTestRenderer.act(() => renderer.root.findByProps({testID: `tab-${tab}`}).props.onPress());
    if (tab === 'settings') {expect(renderer.root.findAllByProps({testID: 'native-settings'}).length).toBeGreaterThan(0); continue;}
    const style = (testID: string) => StyleSheet.flatten(renderer.root.findByProps({testID}).props.style);
    const titleNode = renderer.root.findByProps({testID: `${tab}-page-title`});
    expect(titleNode.props.accessibilityRole).toBe('header');
    expect(titleNode.props.children).toBe(title);
    expect(style(`${tab}-page-title`)).toMatchObject({fontSize: 34, fontWeight: '700'});
    expect(renderer.root.findAllByProps({accessibilityLabel: '自定义首页'}).length > 0).toBe(tab === 'home');
  }
  await ReactTestRenderer.act(() => renderer.unmount());
});

test('legacy landscape: minimizing and expanding keeps the same VLC session and episode queue', async () => {
  await ReactTestRenderer.act(async () => {const window = Dimensions.get('window'); Dimensions.set({window: {...window, height: window.width - 1}});});
  const media = [1, 2].map((episode, index) => {
    const id = `00000000-0000-4000-8000-${String(episode).padStart(12, '0')}`;
    const name = `Show S01E0${episode}.mkv`;
    return {
      id,
      relativePath: `Imports/${id}/${name}`,
      name,
      importedAtMs: index + 1,
    };
  });
  const subject = {
    id: 42,
    type: 2,
    name: 'Show',
    nameCn: '',
    summary: '',
    date: '2024-01-01',
    platform: 'TV',
    totalEpisodes: 12,
    score: null,
    rank: null,
    aliases: [],
    posterUrl: null,
  };
  await AsyncStorage.setItem('@orvex/library/v1', JSON.stringify({
    schemaVersion: 1,
    media,
    history: [],
  }));
  await AsyncStorage.setItem('@orvex/metadata/anime/v1', JSON.stringify({
    schemaVersion: 1,
    automatic: false,
    queryCache: {},
    records: Object.fromEntries(media.map(item => [item.id, {
      mediaId: item.id,
      query: 'Show',
      status: 'matched',
      updatedAtMs: item.importedAtMs,
      matcherVersion: ANIME_MATCHER_VERSION,
      mediaFingerprint: animeMediaFingerprint(item),
      subject,
      candidates: [],
      manual: false,
    }])),
  }));

  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async () => {
    renderer = ReactTestRenderer.create(<App />);
    await new Promise<void>(resolve => setImmediate(resolve));
  });
  const pressLabel = async (label: string) => {
    const target = renderer.root.findAllByProps({accessibilityLabel: label})
      .find(item => typeof item.props.onPress === 'function');
    if (!target) throw new Error(`No pressable found for ${label}`);
    await ReactTestRenderer.act(() => target.props.onPress());
  };
  const player = () => renderer.root.findByProps({testID: 'mock-orvex-vlc-player'});

  if (renderer.root.findAllByProps({accessibilityLabel: '返回设置'}).length) await pressLabel('返回设置');
  await pressLabel('媒体库');
  await chooseLibraryMenu(renderer, ['浏览方式', '作品']);
  await pressLabel('打开作品 Show');
  await pressLabel('播放第一集');
  const nativePlayerInstance = player().instance;
  expect(nativePlayerInstance).toBeTruthy();
  const original = player().props;
  const sessionId = original.sessionId as string;
  expect(original.sourceMediaId).toBe(media[0].id);
  expect(renderer.root.findByProps({testID: 'playback-episode-queue'})).toBeTruthy();
  expect(JSON.parse(original.episodeQueueJson as string)).toMatchObject({
    sessionId,
    currentIndex: 0,
    items: [{index: 0, mediaId: media[0].id}, {index: 1, mediaId: media[1].id}],
  });

  await pressLabel('返回');
  expect(renderer.root.findByProps({testID: 'mini-player-overlay'})).toBeTruthy();
  expect(renderer.root.findByProps({accessibilityLabel: '媒体库'})).toBeTruthy();
  expect(renderer.root.findByProps({testID: 'playback-episode-queue'})).toBeTruthy();
  expect(player().instance).toBe(nativePlayerInstance);
  expect(player().props.sessionId).toBe(sessionId);
  expect(player().props.sourceMediaId).toBe(media[0].id);

  await ReactTestRenderer.act(() => player().props.onPlaybackEvent({
    type: 'playing',
    sessionId,
    mediaId: media[0].id,
    relativePath: media[0].relativePath,
    positionMs: 10_000,
    durationMs: 60_000,
    isPlaying: true,
    generation: '1',
  }));
  const pauseRequest = JSON.parse(player().props.controlCommand as string);
  expect(pauseRequest).toMatchObject({type: 'playPause', value: false, sessionId, generation: '1'});

  await ReactTestRenderer.act(() => player().props.onPlaybackEvent({
    type: 'controlApplied',
    sessionId,
    mediaId: media[0].id,
    positionMs: 10_000,
    durationMs: 60_000,
    isPlaying: true,
    controlRequestId: pauseRequest.requestId,
    controlType: 'playPause',
    controlValue: 'paused',
    generation: '1',
  }));
  await ReactTestRenderer.act(() => player().props.onPlaybackEvent({
    type: 'paused',
    sessionId,
    mediaId: media[0].id,
    relativePath: media[0].relativePath,
    positionMs: 10_000,
    durationMs: 60_000,
    isPlaying: false,
    generation: '1',
  }));
  expect(renderer.root.findByProps({testID: 'mini-player-status'}).props.children.join('')).toBe('已暂停 · 0:10 / 1:00');
  expect(player().props.touchGestures).toBe(true);
  await pressLabel('设置');
  await pressLabel('播放');
  const gestureSwitch = renderer.root.findByProps({accessibilityLabel: '触控手势'});
  await ReactTestRenderer.act(() => gestureSwitch.props.onValueChange(false));
  expect(player().props.touchGestures).toBe(false);
  await ReactTestRenderer.act(() => player().props.onPlaybackEvent({
    type: 'displayLevelChanged',
    sessionId,
    mediaId: media[0].id,
    positionMs: 10_000,
    durationMs: 60_000,
    isPlaying: false,
    controlType: 'systemVolume',
    controlValue: '42',
    generation: '1',
  }));
  const volumeSlider = renderer.root.findByProps({testID: 'player-volume-slider'});
  expect(volumeSlider.props.value).toBe(42);
  await ReactTestRenderer.act(() => volumeSlider.props.onValueChange(56));
  const volumeRequest = JSON.parse(player().props.controlCommand as string);
  expect(volumeRequest).toMatchObject({type: 'systemVolume', value: 56, sessionId, generation: '1'});
  await ReactTestRenderer.act(() => volumeSlider.props.onValueChange(58));
  await ReactTestRenderer.act(() => volumeSlider.props.onValueChange(60));
  await ReactTestRenderer.act(() => volumeSlider.props.onSlidingComplete(60));
  await ReactTestRenderer.act(() => player().props.onPlaybackEvent({
    type: 'controlApplied',
    sessionId,
    mediaId: media[0].id,
    positionMs: 10_000,
    durationMs: 60_000,
    isPlaying: false,
    controlRequestId: volumeRequest.requestId,
    controlType: 'systemVolume',
    controlValue: '56',
    generation: '1',
  }));
  const coalescedVolumeRequest = JSON.parse(player().props.controlCommand as string);
  expect(coalescedVolumeRequest).toMatchObject({type: 'systemVolume', value: 60, sessionId, generation: '1'});
  await ReactTestRenderer.act(() => player().props.onPlaybackEvent({
    type: 'controlApplied',
    sessionId,
    mediaId: media[0].id,
    positionMs: 10_000,
    durationMs: 60_000,
    isPlaying: false,
    controlRequestId: coalescedVolumeRequest.requestId,
    controlType: 'systemVolume',
    controlValue: '60',
    generation: '1',
  }));
  expect(renderer.root.findByProps({testID: 'player-control-status'}).props.children).not.toBe('正在应用…');
  await ReactTestRenderer.act(() => volumeSlider.props.onSlidingComplete(60));
  expect(JSON.parse(player().props.controlCommand as string).requestId).toBe(coalescedVolumeRequest.requestId);
  await ReactTestRenderer.act(() => volumeSlider.props.onSlidingComplete(63));
  const rejectedVolumeRequest = JSON.parse(player().props.controlCommand as string);
  await ReactTestRenderer.act(() => player().props.onPlaybackEvent({
    type: 'controlFailed',
    sessionId,
    mediaId: media[0].id,
    positionMs: 10_000,
    durationMs: 60_000,
    isPlaying: false,
    controlRequestId: rejectedVolumeRequest.requestId,
    controlType: 'systemVolume',
    controlError: '系统音量调节不可用，请使用系统控制',
    generation: '1',
  }));
  expect(renderer.root.findByProps({testID: 'player-volume-slider'}).props.value).toBe(60);
  await ReactTestRenderer.act(() => player().props.onPlaybackEvent({
    type: 'displayLevelChanged',
    sessionId,
    mediaId: media[0].id,
    positionMs: 10_000,
    durationMs: 60_000,
    isPlaying: false,
    controlType: 'brightness',
    controlValue: '72',
    generation: '1',
  }));
  const brightnessSlider = renderer.root.findByProps({testID: 'player-brightness-slider'});
  expect(brightnessSlider.props.value).toBe(72);
  await ReactTestRenderer.act(() => brightnessSlider.props.onValueChange(80));
  const brightnessRequest = JSON.parse(player().props.controlCommand as string);
  expect(brightnessRequest).toMatchObject({type: 'brightness', value: 80, sessionId, generation: '1'});
  await ReactTestRenderer.act(() => brightnessSlider.props.onSlidingComplete(80));
  await ReactTestRenderer.act(() => player().props.onPlaybackEvent({
    type: 'controlApplied',
    sessionId,
    mediaId: media[0].id,
    positionMs: 10_000,
    durationMs: 60_000,
    isPlaying: false,
    controlRequestId: brightnessRequest.requestId,
    controlType: 'brightness',
    controlValue: '80',
    generation: '1',
  }));
  expect(renderer.root.findByProps({testID: 'player-control-status'}).props.children).not.toBe('正在应用…');
  await ReactTestRenderer.act(() => brightnessSlider.props.onSlidingComplete(80));
  expect(JSON.parse(player().props.controlCommand as string).requestId).toBe(brightnessRequest.requestId);
  await ReactTestRenderer.act(() => brightnessSlider.props.onSlidingComplete(85));
  const rejectedBrightnessRequest = JSON.parse(player().props.controlCommand as string);
  await ReactTestRenderer.act(() => player().props.onPlaybackEvent({
    type: 'controlFailed',
    sessionId,
    mediaId: media[0].id,
    positionMs: 10_000,
    durationMs: 60_000,
    isPlaying: false,
    controlRequestId: rejectedBrightnessRequest.requestId,
    controlType: 'brightness',
    controlError: '当前设备不提供应用内屏幕亮度调节',
    generation: '1',
  }));
  expect(renderer.root.findByProps({testID: 'player-brightness-slider'}).props.value).toBe(80);
  await pressLabel('1.25×');
  const rateRequest = JSON.parse(player().props.controlCommand as string);
  expect(rateRequest).toMatchObject({type: 'rate', value: 1.25, sessionId, generation: '1'});
  await ReactTestRenderer.act(async () => {
    player().props.onPlaybackEvent({
      type: 'controlApplied',
      sessionId,
      mediaId: media[0].id,
      positionMs: 10_000,
      durationMs: 60_000,
      isPlaying: false,
      controlRequestId: rateRequest.requestId,
      controlType: 'rate',
      controlValue: '1.25',
      generation: '1',
    });
    await new Promise<void>(resolve => setImmediate(resolve));
  });
  expect(JSON.parse(await AsyncStorage.getItem('@orvex/settings/player-controls/v1') ?? '{}').touchGestures).toBe(false);
  await ReactTestRenderer.act(() => renderer.root.findByProps({accessibilityLabel: '触控手势'}).props.onValueChange(true));
  expect(player().props.touchGestures).toBe(true);
  await ReactTestRenderer.act(() => player().props.onPlaybackEvent({type:'playing',sessionId,generation:'1',mediaId:media[0].id,positionMs:10000,durationMs:60000,isPlaying:true}));
  await ReactTestRenderer.act(() => player().props.onPlaybackEvent({type:'paused',sessionId,generation:'1',mediaId:media[0].id,positionMs:0,durationMs:0,isPlaying:false}));
  // Non-checkpointable pause still updates transport state; Home must request play.
  if (renderer.root.findAllByProps({accessibilityLabel: '返回设置'}).length) await pressLabel('返回设置');
  await pressLabel('媒体库');
  await pressLabel('首页');
  expect(renderer.root.findByProps({testID: 'mini-player-overlay'})).toBeTruthy();
  expect(player().instance).toBe(nativePlayerInstance);
  await pressLabel('继续播放');
  const homeResumeRequest = JSON.parse(player().props.controlCommand as string);
  expect(homeResumeRequest).toMatchObject({type: 'playPause', value: true, sessionId, generation: '1'});
  expect(player().props.sessionId).toBe(sessionId);
  expect(player().instance).toBe(nativePlayerInstance);
  await pressLabel('返回');
  if (renderer.root.findAllByProps({accessibilityLabel: '返回设置'}).length) await pressLabel('返回设置');
  await pressLabel('媒体库');
  expect(renderer.root.findByProps({testID: 'mini-player-overlay'})).toBeTruthy();
  expect(player().instance).toBe(nativePlayerInstance);
  await pressLabel('继续播放');
  const resumeRequest = JSON.parse(player().props.controlCommand as string);
  expect(resumeRequest).toMatchObject({type: 'playPause', value: true, sessionId, generation: '1'});

  const expand = renderer.root.findAll(node =>
    typeof node.props.accessibilityLabel === 'string' &&
    node.props.accessibilityLabel.startsWith('展开播放器 ') &&
    typeof node.props.onPress === 'function',
  )[0];
  await ReactTestRenderer.act(() => expand.props.onPress());
  expect(renderer.root.findAllByProps({testID: 'mini-player-overlay'})).toHaveLength(0);
  expect(renderer.root.findByProps({testID: 'playback-episode-queue'})).toBeTruthy();
  expect(player().instance).toBe(nativePlayerInstance);
  expect(player().props.sessionId).toBe(sessionId);
  expect(player().props.sourceMediaId).toBe(media[0].id);
  expect(player().props.startPositionMs).toBe(original.startPositionMs);

  await ReactTestRenderer.act(() => player().props.onPlaybackEvent({
    type: 'fullscreenChanged',
    sessionId,
    mediaId: media[0].id,
    positionMs: 10_000,
    durationMs: 60_000,
    isPlaying: false,
    controlType: 'fullscreen',
    controlValue: 'true',
    generation: '1',
  }));
  await ReactTestRenderer.act(() => player().props.onPlaybackEvent({
    type: 'episodeSelected',
    sessionId,
    mediaId: media[0].id,
    positionMs: 10_000,
    durationMs: 60_000,
    isPlaying: false,
    controlType: 'episodeSelection',
    controlValue: '1',
    generation: '0',
  }));
  expect(player().props.sourceMediaId).toBe(media[0].id);
  await ReactTestRenderer.act(() => player().props.onPlaybackEvent({
    type: 'episodeSelected',
    sessionId,
    mediaId: media[0].id,
    positionMs: 10_000,
    durationMs: 60_000,
    isPlaying: false,
    controlType: 'episodeSelection',
    controlValue: '99',
    generation: '1',
  }));
  expect(player().props.sessionId).toBe(sessionId);
  expect(player().props.sourceMediaId).toBe(media[0].id);
  await ReactTestRenderer.act(() => player().props.onPlaybackEvent({
    type: 'episodeSelected',
    sessionId,
    mediaId: media[0].id,
    positionMs: 10_000,
    durationMs: 60_000,
    isPlaying: false,
    controlType: 'episodeSelection',
    controlValue: '1',
    generation: '1',
  }));
  const selectedEpisode = player().props;
  expect(player().instance).toBe(nativePlayerInstance);
  expect(selectedEpisode.sessionId).not.toBe(sessionId);
  expect(selectedEpisode.sourceMediaId).toBe(media[1].id);
  expect(JSON.parse(selectedEpisode.episodeQueueJson as string).currentIndex).toBe(1);

  await pressLabel('关闭视频');
  await pressLabel('关闭迷你播放器');
  expect(renderer.root.findAllByProps({testID: 'mock-orvex-vlc-player'})).toHaveLength(0);
  await ReactTestRenderer.act(() => renderer.unmount());
});

test('legacy landscape: persists the reduce-transparency setting and applies it to native glass and VLC controls', async () => {
  await ReactTestRenderer.act(async () => {const window = Dimensions.get('window'); Dimensions.set({window: {...window, height: window.width - 1}});});
  let systemChange: ((enabled: boolean) => void) | undefined;
  jest
    .spyOn(AccessibilityInfo, 'isReduceTransparencyEnabled')
    .mockResolvedValue(false);
  jest
    .spyOn(AccessibilityInfo, 'addEventListener')
    .mockImplementation((eventName, handler) => {
      if (eventName === 'reduceTransparencyChanged') {
        systemChange = handler as (enabled: boolean) => void;
      }
      return { remove: jest.fn() };
    });

  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async () => {
    renderer = ReactTestRenderer.create(<App />);
    await new Promise<void>(resolve => setImmediate(() => resolve()));
  });

  const pressLabel = async (label: string) => {
    const target = renderer.root
      .findAllByProps({ accessibilityLabel: label })
      .find(item => typeof item.props.onPress === 'function');
    if (!target) throw new Error(`No pressable found for ${label}`);
    await ReactTestRenderer.act(() => target.props.onPress());
  };

  jest.mocked(folderAccess.pickFileReference).mockResolvedValue({name: 'Transparency.mkv', grant: 'test-transparency-bookmark'});
  await pressLabel('设置');
  await pressLabel('外观');
  const settingSwitch = renderer.root.findByProps({
    accessibilityLabel: '减少透明效果',
  });
  expect(settingSwitch.props.value).toBe(false);
  await ReactTestRenderer.act(() => settingSwitch.props.onValueChange(true));
  await ReactTestRenderer.act(async () => {
    await new Promise<void>(resolve => setImmediate(() => resolve()));
  });
  expect(
    renderer.root.findByProps({ accessibilityLabel: '减少透明效果' }).props.value,
  ).toBe(true);
  expect(await AsyncStorage.getItem('@orvex/settings/reduce-transparency/v1')).toBe(
    'true',
  );
  expect(
    renderer.root.findAll(node => node.props.reduceTransparency === true).length,
  ).toBeGreaterThan(0);

  if (renderer.root.findAllByProps({accessibilityLabel: '返回设置'}).length) await pressLabel('返回设置');
  await pressLabel('媒体库');
  await pressLabel('导入视频');
  await pressLabel('播放 Transparency.mkv');
  expect(
    renderer.root.findByProps({ testID: 'mock-orvex-vlc-player' }).props
      .reduceTransparency,
  ).toBe(true);
  await pressLabel('返回');

  await pressLabel('设置');
  await pressLabel('外观');
  const updatedSwitch = renderer.root.findByProps({
    accessibilityLabel: '减少透明效果',
  });
  await ReactTestRenderer.act(() => updatedSwitch.props.onValueChange(false));
  if (renderer.root.findAllByProps({accessibilityLabel: '返回设置'}).length) await pressLabel('返回设置');
  await pressLabel('媒体库');
  await pressLabel('播放 Transparency.mkv');
  expect(
    renderer.root.findByProps({ testID: 'mock-orvex-vlc-player' }).props
      .reduceTransparency,
  ).toBe(false);

  await ReactTestRenderer.act(() => systemChange?.(true));
  expect(
    renderer.root.findByProps({ testID: 'mock-orvex-vlc-player' }).props
      .reduceTransparency,
  ).toBe(true);
  await ReactTestRenderer.act(() => renderer.unmount());
  jest.restoreAllMocks();
});

test('sorts, switches media layout across tabs, and plays the selected file', async () => {
  const media = [
    {
      id: 'bd9a9fd9-0da7-4b51-8f23-24a54834afe7',
      relativePath: 'Imports/bd9a9fd9-0da7-4b51-8f23-24a54834afe7/Show 10.mkv',
      name: 'Show 10.mkv',
      importedAtMs: 100,
    },
    {
      id: '62a63d58-d247-4cf2-9691-668d7c0fd720',
      relativePath: 'Imports/62a63d58-d247-4cf2-9691-668d7c0fd720/Show 2.mkv',
      name: 'Show 2.mkv',
      importedAtMs: 300,
    },
    {
      id: '7d21de9f-99e1-4ef0-97f7-fd7f15145046',
      relativePath: 'Imports/7d21de9f-99e1-4ef0-97f7-fd7f15145046/Other 1.mkv',
      name: 'Other 1.mkv',
      importedAtMs: 200,
    },
  ];
  await AsyncStorage.setItem(
    '@orvex/library/v1',
    JSON.stringify({ schemaVersion: 1, media, history: [] }),
  );

  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async () => {
    renderer = ReactTestRenderer.create(<App />);
    await new Promise<void>(resolve => setImmediate(() => resolve()));
  });

  const pressLabel = async (label: string) => {
    const target = renderer.root
      .findAllByProps({ accessibilityLabel: label })
      .find(item => typeof item.props.onPress === 'function');
    if (!target) throw new Error(`No pressable found for ${label}`);
    await ReactTestRenderer.act(() => {
      target.props.onPress();
    });
  };
  const getMediaButtonLabels = () =>
    renderer.root
      .findAll(
        item =>
          typeof item.props.onPress === 'function' &&
          typeof item.props.accessibilityLabel === 'string' &&
          item.props.accessibilityLabel.startsWith('播放 '),
      )
      .map(item => item.props.accessibilityLabel as string);

  await pressLabel('媒体库');
  expect(
    renderer.root.findAllByProps({ testID: 'library-media-grid' }).length,
  ).toBeGreaterThan(0);
  expect(getMediaButtonLabels()).toEqual([
    '播放 Show 2.mkv',
    '播放 Other 1.mkv',
    '播放 Show 10.mkv',
  ]);

  await chooseLibraryMenu(renderer, ['排序', '名称']);
  expect(getMediaButtonLabels()).toEqual([
    '播放 Other 1.mkv',
    '播放 Show 2.mkv',
    '播放 Show 10.mkv',
  ]);
  await chooseLibraryMenu(renderer, ['排序', '降序']);
  expect(getMediaButtonLabels()).toEqual([
    '播放 Show 10.mkv',
    '播放 Show 2.mkv',
    '播放 Other 1.mkv',
  ]);
  await chooseLibraryMenu(renderer, ['排序', '名称']);
  expect(await chooseLibraryMenu(renderer, ['排序'])).toEqual(expect.arrayContaining(['✓ 名称', '✓ 降序']));

  await chooseLibraryMenu(renderer, ['显示方式', '紧凑列表']);
  expect(
    renderer.root.findAllByProps({ testID: 'library-media-list' }).length,
  ).toBeGreaterThan(0);
  expect(
    renderer.root.findAllByProps({ testID: 'library-media-grid' }),
  ).toHaveLength(0);
  const compactPoster = renderer.root
    .findAllByProps({ testID: 'library-row-poster' })
    .find(item => item.props.style !== undefined);
  expect(StyleSheet.flatten(compactPoster?.props.style)).toMatchObject({
    width: 42,
    height: 63,
    aspectRatio: 2 / 3,
  });

  await pressLabel('首页');
  await pressLabel('媒体库');
  expect(
    renderer.root.findAllByProps({ testID: 'library-media-list' }).length,
  ).toBeGreaterThan(0);

  await ReactTestRenderer.act(async () => {await new Promise<void>(resolve => setImmediate(resolve));});
  expect(await AsyncStorage.getItem('@orvex/settings/library-sort/v1')).toBe('name:desc');
  expect(await chooseLibraryMenu(renderer, ['排序'])).toContain('✓ 降序');

  await pressLabel('播放 Show 2.mkv');
  expect(
    renderer.root.findByProps({ testID: 'mock-orvex-vlc-player' }).props
      .sourceMediaId,
  ).toBe(media[1].id);
});

test('history actions choose resume or restart positions at progress boundaries', async () => {
  const media = {
    id: 'bd9a9fd9-0da7-4b51-8f23-24a54834afe7',
    relativePath:
      'Imports/bd9a9fd9-0da7-4b51-8f23-24a54834afe7/History item.mkv',
    name: 'History item.mkv',
    importedAtMs: 100,
  };
  const cases = [
    {
      positionMs: 2_500,
      actionLabel: '继续播放',
      activateRow: true,
      expectedStart: 2_500,
    },
    {
      positionMs: 2_500,
      actionLabel: '继续播放',
      activateRow: false,
      expectedStart: 2_500,
    },
    {
      positionMs: 0,
      actionLabel: '从头播放',
      activateRow: false,
      expectedStart: 0,
    },
    {
      positionMs: 10_000,
      actionLabel: '从头播放',
      activateRow: true,
      expectedStart: 0,
    },
  ];

  for (const [index, row] of cases.entries()) {
    await AsyncStorage.clear();
    await AsyncStorage.setItem(
      '@orvex/library/v1',
      JSON.stringify({
        schemaVersion: 1,
        media: [media],
        history: [
          {
            mediaId: media.id,
            positionMs: row.positionMs,
            durationMs: 10_000,
            updatedAtMs: index + 1,
          },
        ],
      }),
    );

    let renderer!: ReactTestRenderer.ReactTestRenderer;
    await ReactTestRenderer.act(async () => {
      renderer = ReactTestRenderer.create(<App />);
      await new Promise<void>(resolve => setImmediate(() => resolve()));
    });

    const pressLabel = async (label: string) => {
      const target = renderer.root
        .findAllByProps({ accessibilityLabel: label })
        .find(item => typeof item.props.onPress === 'function');
      if (!target) throw new Error(`No pressable found for ${label}`);
      await ReactTestRenderer.act(() => target.props.onPress());
    };

    await pressLabel('播放记录');
    expect(
      renderer.root.findAllByProps({ accessibilityLabel: row.actionLabel })
        .length,
    ).toBeGreaterThan(0);
    await pressLabel(row.activateRow ? `播放 ${media.name}` : row.actionLabel);
    const player = renderer.root.findByProps({
      testID: 'mock-orvex-vlc-player',
    });
    expect(player.props.sourceMediaId).toBe(media.id);
    expect(player.props.startPositionMs).toBe(row.expectedStart);
    await ReactTestRenderer.act(() => renderer.unmount());
  }
});

test('legacy landscape: confirmed subject groups drive Home recent works and library episode playback retains UUIDs', async () => {
  await ReactTestRenderer.act(async () => {const window = Dimensions.get('window'); Dimensions.set({window: {...window, height: window.width - 1}});});
  const media = [
    {
      id: 'bd9a9fd9-0da7-4b51-8f23-24a54834afe7',
      relativePath: 'Imports/bd9a9fd9-0da7-4b51-8f23-24a54834afe7/Show - 01.mkv',
      name: 'Show - 01.mkv',
      importedAtMs: 100,
    },
    {
      id: '62a63d58-d247-4cf2-9691-668d7c0fd720',
      relativePath: 'Imports/62a63d58-d247-4cf2-9691-668d7c0fd720/Show - 02.mkv',
      name: 'Show - 02.mkv',
      importedAtMs: 200,
    },
    {
      id: '84179c3e-7bd1-4f3a-8a4f-637a2a26edaf',
      relativePath: 'Imports/84179c3e-7bd1-4f3a-8a4f-637a2a26edaf/Show - 03.mkv',
      name: 'Show - 03.mkv',
      importedAtMs: 250,
    },
    {
      id: '7d21de9f-99e1-4ef0-97f7-fd7f15145046',
      relativePath: 'Imports/7d21de9f-99e1-4ef0-97f7-fd7f15145046/Standalone.mkv',
      name: 'Standalone.mkv',
      importedAtMs: 300,
    },
  ];
  await AsyncStorage.setItem(
    '@orvex/library/v1',
    JSON.stringify({
      schemaVersion: 1,
      media,
      history: [
        {mediaId: media[0].id, positionMs: 500, durationMs: 1_000, updatedAtMs: 1},
        {mediaId: media[2].id, positionMs: 500, durationMs: 1_000, updatedAtMs: 2},
      ],
    }),
  );
  const bangumiSubject = {
    id: 42, type: 2, name: 'Show', nameCn: '', summary: '', date: '2024-01-01', platform: 'TV',
    totalEpisodes: 12, score: null, rank: null, aliases: [], posterUrl: null,
  };
  await AsyncStorage.setItem('@orvex/metadata/anime/v1', JSON.stringify({
    schemaVersion: 1, automatic: false, queryCache: {},
    records: Object.fromEntries(media.slice(0, 3).map(item => [item.id, {
      mediaId: item.id, query: 'Show', status: 'matched', updatedAtMs: 1, matcherVersion: 2,
      mediaFingerprint: animeMediaFingerprint(item), subject: bangumiSubject, candidates: [], manual: false,
    }])),
  }));

  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async () => {
    renderer = ReactTestRenderer.create(<App />);
    await new Promise<void>(resolve => setImmediate(() => resolve()));
  });

  const pressLabel = async (label: string) => {
    const target = renderer.root
      .findAllByProps({accessibilityLabel: label})
      .find(item => typeof item.props.onPress === 'function');
    if (!target) throw new Error(`No pressable found for ${label}`);
    await ReactTestRenderer.act(() => target.props.onPress());
  };

  const showPoster = renderer.root
    .findAllByProps({accessibilityLabel: '打开作品 Show'})
    .find(item => typeof item.props.onLongPress === 'function');
  expect(showPoster).toBeDefined();
  await ReactTestRenderer.act(() => showPoster!.props.onLongPress());
  expect(renderer.root.findAll(node => node.props.children === '此分组（3 个视频）').length).toBeGreaterThan(0);
  await pressLabel('关闭番剧资料');
  await pressLabel('打开作品 Show');
  expect(renderer.root.findAllByProps({testID: 'work-episode-list'}).length).toBeGreaterThan(0);
  expect(renderer.root.findAllByProps({accessibilityLabel: '继续第 3 集'}).length).toBeGreaterThan(0);
  await pressLabel('播放 Show - 01.mkv');
  expect(renderer.root.findByProps({testID: 'mock-orvex-vlc-player'}).props.sourceMediaId).toBe(media[0].id);
  await pressLabel('返回');
  await pressLabel('返回');
  await pressLabel('媒体库');
  await chooseLibraryMenu(renderer, ['浏览方式', '作品']);
  await chooseLibraryMenu(renderer, ['仅看未播放']);
  expect(renderer.root.findAllByProps({testID: 'library-work-grid'}).length).toBeGreaterThan(0);
  await pressLabel('打开作品 Show');
  expect(renderer.root.findAllByProps({testID: 'work-episode-list'}).length).toBeGreaterThan(0);
  expect(renderer.root.findAllByProps({accessibilityLabel: '播放 Show - 01.mkv'}).length).toBeGreaterThan(0);
  expect(renderer.root.findAllByProps({accessibilityLabel: '播放 Show - 03.mkv'}).length).toBeGreaterThan(0);
  await pressLabel('播放 Show - 01.mkv');
  expect(renderer.root.findByProps({testID: 'mock-orvex-vlc-player'}).props.sourceMediaId).toBe(media[0].id);
  await pressLabel('返回');
  await pressLabel('返回');

  const search = renderer.root.findByProps({accessibilityLabel: '搜索作品或文件名'});
  await ReactTestRenderer.act(() => search.props.onChangeText('Show - 02'));
  await pressLabel('打开作品 Show');
  expect(renderer.root.findAllByProps({accessibilityLabel: '播放 Show - 01.mkv'}).length).toBeGreaterThan(0);
  expect(renderer.root.findAllByProps({accessibilityLabel: '播放 Show - 03.mkv'}).length).toBeGreaterThan(0);
  await pressLabel('播放 Show - 01.mkv');
  expect(renderer.root.findByProps({testID: 'mock-orvex-vlc-player'}).props.sourceMediaId).toBe(media[0].id);
  await pressLabel('返回');
  await pressLabel('查看或更正 Show 番剧资料');
  await pressLabel('取消关联 / 忽略自动匹配');
  await pressLabel('关闭番剧资料');
  expect(renderer.root.findAllByProps({testID: 'work-episode-list'})).toHaveLength(0);
  expect(renderer.root.findAllByProps({testID: 'library-work-grid'}).length).toBeGreaterThan(0);
  await ReactTestRenderer.act(() => renderer.unmount());
});

test('legacy landscape: confirmed work playback keeps its ordered queue and auto-advances with session guards', async () => {
  await AsyncStorage.setItem('@orvex/settings/mini-player/v1', 'false');
  await ReactTestRenderer.act(async () => {const window = Dimensions.get('window'); Dimensions.set({window: {...window, height: window.width - 1}});});
  const media = [1, 2, 3].map((episode, index) => {
    const id = `00000000-0000-4000-8000-${String(episode).padStart(12, '0')}`;
    const name = `Show S01E0${episode}.mkv`;
    return {
      id,
      relativePath: `Imports/${id}/${name}`,
      name,
      importedAtMs: index + 1,
    };
  });
  const subject = {
    id: 42,
    type: 2,
    name: 'Show',
    nameCn: '示例作品',
    summary: '',
    date: '2024-01-01',
    platform: 'TV',
    totalEpisodes: 12,
    score: null,
    rank: null,
    aliases: [],
    posterUrl: null,
  };
  const records = Object.fromEntries(media.map(item => [item.id, {
    mediaId: item.id,
    query: 'Show',
    status: 'matched',
    updatedAtMs: item.importedAtMs,
    matcherVersion: ANIME_MATCHER_VERSION,
    mediaFingerprint: animeMediaFingerprint(item),
    subject,
    candidates: [],
    manual: true,
  }]));
  await AsyncStorage.setItem('@orvex/library/v1', JSON.stringify({
    schemaVersion: 1,
    media,
    history: [{mediaId: media[0].id, positionMs: 15000, durationMs: 60000, updatedAtMs: 1}],
  }));
  await AsyncStorage.setItem('@orvex/settings/player-controls/v1', JSON.stringify({
    rate: 1, fit: 'full', reopen: 'ask', autoNext: false,
  }));
  await AsyncStorage.setItem('@orvex/metadata/anime/v1', JSON.stringify({
    schemaVersion: 1,
    automatic: false,
    records,
    queryCache: {},
  }));
  const alertSpy = jest.spyOn(Alert, 'alert').mockImplementation(() => {});

  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async () => {
    renderer = ReactTestRenderer.create(<App />);
    await new Promise<void>(resolve => setImmediate(resolve));
  });
  const pressLabel = async (label: string) => {
    const target = renderer.root.findAllByProps({accessibilityLabel: label})
      .find(item => typeof item.props.onPress === 'function');
    if (!target) throw new Error(`No pressable found for ${label}`);
    await ReactTestRenderer.act(() => target.props.onPress());
  };

  await pressLabel('设置');
  await pressLabel('播放');
  const NativeSettingsView = require('../specs/OrvexSettingsNativeComponent').default;
  const nativeSettingsView = renderer.root.findByType(NativeSettingsView);
  await ReactTestRenderer.act(() =>
    nativeSettingsView.props.onSettingsEvent({nativeEvent: {type: 'select', id: 'endMode:next', value: true, depth: 1}}),
  );
  await ReactTestRenderer.act(async () => new Promise<void>(resolve => setImmediate(resolve)));
  expect(JSON.parse(await AsyncStorage.getItem('@orvex/settings/player-controls/v1') ?? '{}')).toMatchObject({autoNext: true, endMode: 'next'});

  if (renderer.root.findAllByProps({accessibilityLabel: '返回设置'}).length) await pressLabel('返回设置');
  await pressLabel('媒体库');
  await chooseLibraryMenu(renderer, ['浏览方式', '作品']);
  await pressLabel('打开作品 示例作品');
  await pressLabel('继续第 1 集');
  const nativePlayer = () => renderer.root.findByProps({testID: 'mock-orvex-vlc-player'});
  expect(alertSpy).toHaveBeenCalled();
  const resumeAction = alertSpy.mock.calls.at(-1)?.[2]?.find(action => action.text === '继续播放');
  expect(resumeAction?.onPress).toBeTruthy();
  await ReactTestRenderer.act(() => resumeAction?.onPress?.());
  expect(nativePlayer().props.sourceMediaId).toBe(media[0].id);
  expect(nativePlayer().props.startPositionMs).toBe(15000);
  expect(renderer.root.findByProps({testID: 'playback-episode-queue'})).toBeTruthy();
  expect(renderer.root.findByProps({testID: 'player-detail-folder-browser'})).toBeTruthy();
  const browserQuery = () => renderer.root.findByProps({testID: 'player-browser-search'});
  await ReactTestRenderer.act(() => browserQuery().props.onChangeText('示例作品'));
  expect(renderer.root.findByProps({testID: `player-detail-collection-${media[2].id}`})).toBeTruthy();
  await ReactTestRenderer.act(() => renderer.root.findByProps({testID: 'player-browser-unplayed'}).props.onPress());
  await ReactTestRenderer.act(() => browserQuery().props.onChangeText('S01E03'));
  await pressLabel('浏览文件夹');
  expect(browserQuery().props.value).toBe('S01E03');
  expect(renderer.root.findAllByProps({accessibilityLabel: '播放导入视频 Show S01E01.mkv'})).toHaveLength(0);
  await pressLabel('浏览同一剧集');
  expect(browserQuery().props.value).toBe('S01E03');
  expect(renderer.root.findByProps({testID: 'player-browser-unplayed'}).props.accessibilityState.checked).toBe(true);
  expect(renderer.root.findAllByProps({testID: `player-detail-collection-${media[0].id}`})).toHaveLength(0);
  await ReactTestRenderer.act(() => renderer.root.findByProps({testID: `player-detail-collection-${media[2].id}`} ).props.onPress());
  expect(nativePlayer().props.sourceMediaId).toBe(media[2].id);
  expect(JSON.parse(nativePlayer().props.episodeQueueJson).currentIndex).toBe(2);
  expect(JSON.parse(nativePlayer().props.episodeQueueJson).items).toHaveLength(3);
  expect(browserQuery().props.value).toBe('');
  expect(renderer.root.findByProps({testID: 'player-browser-unplayed'}).props.accessibilityState.checked).toBe(false);
  await pressLabel('上一集');
  await pressLabel('上一集');
  await pressLabel('浏览文件夹');
  expect(renderer.root.findAllByProps({accessibilityLabel: '播放导入视频 Show S01E01.mkv'}).length).toBeGreaterThan(0);
  await pressLabel('浏览同一剧集');
  expect(renderer.root.findByProps({testID: `player-detail-collection-${media[0].id}`})).toBeTruthy();
  expect(renderer.root.findByProps({accessibilityLabel: '上一集'}).props.disabled).toBe(true);

  await pressLabel('下一集');
  expect(nativePlayer().props.sourceMediaId).toBe(media[1].id);
  await pressLabel('上一集');
  expect(nativePlayer().props.sourceMediaId).toBe(media[0].id);
  await pressLabel('选集');
  const thirdEpisode = renderer.root.findAll(node =>
    typeof node.props.accessibilityLabel === 'string' &&
    node.props.accessibilityLabel.startsWith('第 3 集，') &&
    typeof node.props.onPress === 'function',
  )[0];
  expect(thirdEpisode).toBeTruthy();
  await ReactTestRenderer.act(() => thirdEpisode.props.onPress());
  expect(nativePlayer().props.sourceMediaId).toBe(media[2].id);
  await pressLabel('上一集');
  expect(nativePlayer().props.sourceMediaId).toBe(media[1].id);
  const preSwitchSessionId = nativePlayer().props.sessionId as string;
  const dateNowSpy = jest.spyOn(Date, 'now').mockReturnValue(1_000_000);
  await ReactTestRenderer.act(() => nativePlayer().props.onPlaybackEvent({
    type: 'time', sessionId: preSwitchSessionId, mediaId: media[1].id,
    positionMs: 30000, durationMs: 60000,
  }));
  await ReactTestRenderer.act(() => nativePlayer().props.onPlaybackEvent({
    type: 'time', sessionId: preSwitchSessionId, mediaId: media[1].id,
    positionMs: 42000, durationMs: 60000,
  }));
  await pressLabel('下一集');
  expect(nativePlayer().props.sourceMediaId).toBe(media[2].id);
  await ReactTestRenderer.act(async () => new Promise<void>(resolve => setImmediate(resolve)));
  const savedLibrary = JSON.parse(await AsyncStorage.getItem('@orvex/library/v1') ?? '{}');
  expect(savedLibrary.history.find((record: {mediaId: string}) => record.mediaId === media[1].id)).toMatchObject({
    positionMs: 42000,
    durationMs: 60000,
  });

  await pressLabel('上一集');
  expect(nativePlayer().props.sourceMediaId).toBe(media[1].id);
  const secondSessionId = nativePlayer().props.sessionId as string;
  await ReactTestRenderer.act(() => nativePlayer().props.onPlaybackEvent({
    type: 'ended', sessionId: secondSessionId, mediaId: media[1].id,
    positionMs: 60000, durationMs: 60000,
  }));
  expect(nativePlayer().props.sourceMediaId).toBe(media[2].id);
  const thirdSessionId = nativePlayer().props.sessionId as string;
  expect(thirdSessionId).not.toBe(secondSessionId);
  await ReactTestRenderer.act(async () => new Promise<void>(resolve => setImmediate(resolve)));
  const endedLibrary = JSON.parse(await AsyncStorage.getItem('@orvex/library/v1') ?? '{}');
  expect(endedLibrary.history.find((record: {mediaId: string}) => record.mediaId === media[1].id)).toMatchObject({
    positionMs: 0,
    durationMs: 60000,
  });

  await ReactTestRenderer.act(() => nativePlayer().props.onPlaybackEvent({
    type: 'ended', sessionId: secondSessionId, mediaId: media[1].id,
    positionMs: 60000, durationMs: 60000,
  }));
  expect(nativePlayer().props.sessionId).toBe(thirdSessionId);
  expect(nativePlayer().props.sourceMediaId).toBe(media[2].id);

  const finalEndedCallback = nativePlayer().props.onPlaybackEvent as (event: object) => void;
  await ReactTestRenderer.act(() => finalEndedCallback({
    type: 'ended', sessionId: thirdSessionId, mediaId: media[2].id,
    positionMs: 60000, durationMs: 60000,
  }));
  await pressLabel('返回');
  expect(renderer.root.findAllByProps({testID: 'mock-orvex-vlc-player'})).toHaveLength(0);
  await ReactTestRenderer.act(async () => new Promise<void>(resolve => setImmediate(resolve)));
  const finalEndedLibrary = JSON.parse(await AsyncStorage.getItem('@orvex/library/v1') ?? '{}');
  expect(finalEndedLibrary.history.find((record: {mediaId: string}) => record.mediaId === media[2].id)).toMatchObject({
    positionMs: 0,
    durationMs: 60000,
  });
  await ReactTestRenderer.act(() => finalEndedCallback({
    type: 'ended', sessionId: thirdSessionId, mediaId: media[2].id,
    positionMs: 60000, durationMs: 60000,
  }));
  expect(renderer.root.findAllByProps({testID: 'mock-orvex-vlc-player'})).toHaveLength(0);

  await pressLabel('播放 Show S01E02.mkv');
  const closedSessionId = nativePlayer().props.sessionId as string;
  const staleCallback = nativePlayer().props.onPlaybackEvent as (event: object) => void;
  await ReactTestRenderer.act(() => staleCallback({
    type: 'time', sessionId: closedSessionId, mediaId: media[1].id,
    positionMs: 20000, durationMs: 60000,
  }));
  await pressLabel('返回');
  expect(renderer.root.findAllByProps({testID: 'mock-orvex-vlc-player'})).toHaveLength(0);
  await ReactTestRenderer.act(async () => new Promise<void>(resolve => setImmediate(resolve)));
  const closedLibrary = JSON.parse(await AsyncStorage.getItem('@orvex/library/v1') ?? '{}');
  expect(closedLibrary.history.find((record: {mediaId: string}) => record.mediaId === media[1].id)).toMatchObject({
    positionMs: 20000,
    durationMs: 60000,
  });
  await ReactTestRenderer.act(() => staleCallback({
    type: 'ended', sessionId: closedSessionId, mediaId: media[1].id,
    positionMs: 60000, durationMs: 60000,
  }));
  expect(renderer.root.findAllByProps({testID: 'mock-orvex-vlc-player'})).toHaveLength(0);

  await ReactTestRenderer.act(() => renderer.unmount());
  dateNowSpy.mockRestore();
  alertSpy.mockRestore();
});

test('work view keeps trailing numeric titles in standalone card labels', async () => {
  const media = [
    {
      id: 'bd9a9fd9-0da7-4b51-8f23-24a54834afe7',
      relativePath: 'Imports/bd9a9fd9-0da7-4b51-8f23-24a54834afe7/The 100.mkv',
      name: 'The 100.mkv',
      importedAtMs: 100,
    },
    {
      id: '62a63d58-d247-4cf2-9691-668d7c0fd720',
      relativePath: 'Imports/62a63d58-d247-4cf2-9691-668d7c0fd720/Show 07.mkv',
      name: 'Show 07.mkv',
      importedAtMs: 200,
    },
  ];
  await AsyncStorage.setItem(
    '@orvex/library/v1',
    JSON.stringify({schemaVersion: 1, media, history: []}),
  );

  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async () => {
    renderer = ReactTestRenderer.create(<App />);
    await new Promise<void>(resolve => setImmediate(resolve));
  });
  const pressLabel = async (label: string) => {
    const target = renderer.root
      .findAllByProps({accessibilityLabel: label})
      .find(item => typeof item.props.onPress === 'function');
    if (!target) throw new Error(`No pressable found for ${label}`);
    await ReactTestRenderer.act(() => target.props.onPress());
  };

  await pressLabel('媒体库');
  await chooseLibraryMenu(renderer, ['浏览方式', '作品']);
  expect(renderer.root.findAllByProps({testID: 'library-work-grid'}).length).toBeGreaterThan(0);
  expect(renderer.root.findAll(node => node.props.children === 'The 100').length).toBeGreaterThan(0);
  expect(renderer.root.findAll(node => node.props.children === 'Show 07').length).toBeGreaterThan(0);
  await chooseLibraryMenu(renderer, ['显示方式', '紧凑列表']);
  expect(renderer.root.findAllByProps({testID: 'library-work-list'}).length).toBeGreaterThan(0);
  expect(renderer.root.findAll(node => node.props.children === 'The 100').length).toBeGreaterThan(0);
  expect(renderer.root.findAll(node => node.props.children === 'Show 07').length).toBeGreaterThan(0);
  await ReactTestRenderer.act(() => renderer.unmount());
});

test('confirmed nonseries work cards open their dedicated detail page and play their single source UUID', async () => {
  const movie = {
    id: 'bd9a9fd9-0da7-4b51-8f23-24a54834afe7',
    relativePath: 'Imports/bd9a9fd9-0da7-4b51-8f23-24a54834afe7/Movie.mkv',
    name: 'Movie.mkv',
    importedAtMs: 100,
  };
  await AsyncStorage.setItem('@orvex/library/v1', JSON.stringify({schemaVersion: 1, media: [movie], history: []}));
  await AsyncStorage.setItem('@orvex/metadata/anime/v1', JSON.stringify({
    schemaVersion: 1,
    automatic: false,
    queryCache: {},
    records: {
      [movie.id]: {
        mediaId: movie.id, query: 'Movie', status: 'matched', updatedAtMs: 1, matcherVersion: 1,
        subject: {id: 42, type: 2, name: 'Movie', nameCn: '电影中文名', summary: '', date: '2024-01-01', platform: '剧场版', totalEpisodes: 1, score: 8.2, rank: null, aliases: [], posterUrl: 'https://lain.bgm.tv/pic/cover.jpg'},
        candidates: [], manual: true,
      },
    },
  }));

  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async () => {
    renderer = ReactTestRenderer.create(<App />);
    await new Promise<void>(resolve => setImmediate(resolve));
  });
  const pressLabel = async (label: string) => {
    const target = renderer.root.findAllByProps({accessibilityLabel: label})
      .find(item => typeof item.props.onPress === 'function');
    if (!target) throw new Error(`No pressable found for ${label}`);
    await ReactTestRenderer.act(() => target.props.onPress());
  };
  await pressLabel('媒体库');
  await chooseLibraryMenu(renderer, ['浏览方式', '作品']);
  await pressLabel('打开作品 电影中文名');
  expect(renderer.root.findAllByProps({testID: 'work-episode-detail'}).length).toBeGreaterThan(0);
  await pressLabel('立即播放');
  expect(renderer.root.findByProps({testID: 'mock-orvex-vlc-player'}).props.sourceMediaId).toBe(movie.id);
  await ReactTestRenderer.act(() => renderer.unmount());
});

test('tapping confirmed single-file movie card on Home opens its dedicated WorkDetailPage', async () => {
  const movie = {
    id: 'bd9a9fd9-0da7-4b51-8f23-24a54834afe7',
    relativePath: 'Imports/bd9a9fd9-0da7-4b51-8f23-24a54834afe7/MyGOMovie.mkv',
    name: 'MyGOMovie.mkv',
    importedAtMs: 100,
  };
  await AsyncStorage.setItem('@orvex/library/v1', JSON.stringify({schemaVersion: 1, media: [movie], history: []}));
  await AsyncStorage.setItem('@orvex/metadata/anime/v1', JSON.stringify({
    schemaVersion: 1,
    automatic: false,
    queryCache: {},
    records: {
      [movie.id]: {
        mediaId: movie.id, query: 'MyGO Movie', status: 'matched', updatedAtMs: 1, matcherVersion: 1,
        subject: {id: 420, type: 2, name: 'BanG Dream! It’s MyGO!!!!! Movie', nameCn: '剧场版 MyGO', summary: '', date: '2024-09-27', platform: '剧场版', totalEpisodes: 1, score: 8.5, rank: null, aliases: [], posterUrl: 'https://lain.bgm.tv/pic/cover.jpg'},
        candidates: [], manual: true,
      },
    },
  }));

  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async () => {
    renderer = ReactTestRenderer.create(<App />);
    await new Promise<void>(resolve => setImmediate(resolve));
  });
  const target = renderer.root.findAllByProps({accessibilityLabel: '打开作品 剧场版 MyGO'})
    .find(item => typeof item.props.onPress === 'function');
  if (!target) throw new Error('No pressable found for 打开作品 剧场版 MyGO on Home');
  await ReactTestRenderer.act(() => target.props.onPress());
  expect(renderer.root.findAllByProps({testID: 'work-episode-detail'}).length).toBeGreaterThan(0);
  await ReactTestRenderer.act(() => renderer.unmount());
});

test('legacy landscape: player controls issue session commands, persist only VLC confirmations, and select embedded tracks', async () => {
  await ReactTestRenderer.act(async () => {const window = Dimensions.get('window'); Dimensions.set({window: {...window, height: window.width - 1}});});
  const media = {
    id: 'bd9a9fd9-0da7-4b51-8f23-24a54834afe7',
    relativePath: 'Imports/bd9a9fd9-0da7-4b51-8f23-24a54834afe7/Control.mkv',
    name: 'Control.mkv',
    importedAtMs: 100,
  };
  await AsyncStorage.setItem(
    '@orvex/library/v1',
    JSON.stringify({schemaVersion: 1, media: [media], history: []}),
  );

  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async () => {
    renderer = ReactTestRenderer.create(<App />);
    await new Promise<void>(resolve => setImmediate(resolve));
  });
  const pressLabel = async (label: string) => {
    const target = renderer.root
      .findAllByProps({accessibilityLabel: label})
      .find(item => typeof item.props.onPress === 'function');
    if (!target) throw new Error(`No pressable found for ${label}`);
    await ReactTestRenderer.act(() => target.props.onPress());
  };
  await pressLabel('媒体库');
  await pressLabel(`播放 ${media.name}`);
  const nativePlayer = () =>
    renderer.root.findByProps({testID: 'mock-orvex-vlc-player'});
  const sessionId = nativePlayer().props.sessionId as string;
  await ReactTestRenderer.act(() => nativePlayer().props.onPlaybackEvent({
    type: 'opened', sessionId, mediaId: media.id, generation: '1',
  }));
  await ReactTestRenderer.act(() => nativePlayer().props.onPlaybackEvent({
    type: 'fullscreenChanged', sessionId, mediaId: media.id,
    controlType: 'fullscreen', controlValue: 'true', generation: '1',
  }));
  expect(nativePlayer().props.accessibilityLabel).toBe('全屏播放');
  await ReactTestRenderer.act(() => nativePlayer().props.onPlaybackEvent({
    type: 'fullscreenChanged', sessionId, mediaId: media.id,
    controlType: 'fullscreen', controlValue: 'false', generation: '1',
  }));
  expect(nativePlayer().props.accessibilityLabel).toBe('播放器播放');
  await ReactTestRenderer.act(() => nativePlayer().props.onPlaybackEvent({
    type: 'tracks', sessionId, generation: '1',
    tracksJson: JSON.stringify({
      audio: [], subtitles: [], selectedAudio: -1, selectedSubtitle: -1,
      defaultAudio: -1, defaultSubtitle: -1,
      audioReady: false, subtitleReady: false,
      audioDefaultReady: false, subtitleDefaultReady: false,
    }),
  }));
  expect(renderer.root.findByProps({accessibilityLabel: '自动选择（VLC 默认音轨）'}).props.disabled).toBe(true);
  expect(renderer.root.findAllByProps({children: '正在读取音轨…'}).length).toBeGreaterThan(0);

  await pressLabel('2×');
  let command = JSON.parse(nativePlayer().props.controlCommand as string) as {
    sessionId: string; requestId: string; type: string; value: number | string;
  };
  expect(command).toMatchObject({sessionId, type: 'rate', value: 2});
  expect(await AsyncStorage.getItem('@orvex/settings/player-controls/v1')).toBeNull();
  await ReactTestRenderer.act(() => nativePlayer().props.onPlaybackEvent({
    type: 'controlApplied', sessionId: 'old-session', mediaId: media.id,
    controlRequestId: command.requestId, controlType: 'rate', controlValue: '2',
    generation: '1',
  }));
  expect(await AsyncStorage.getItem('@orvex/settings/player-controls/v1')).toBeNull();
  await ReactTestRenderer.act(() => nativePlayer().props.onPlaybackEvent({
    type: 'controlFailed', sessionId, mediaId: media.id,
    controlRequestId: command.requestId, controlType: 'rate', controlError: 'VLC 未应用',
    generation: '1',
  }));
  expect(await AsyncStorage.getItem('@orvex/settings/player-controls/v1')).toBeNull();
  await pressLabel('2×');
  command = JSON.parse(nativePlayer().props.controlCommand as string);
  await ReactTestRenderer.act(() => nativePlayer().props.onPlaybackEvent({
    type: 'controlApplied', sessionId, mediaId: media.id,
    controlRequestId: command.requestId, controlType: 'rate', controlValue: '2',
    generation: '1',
  }));
  expect(await AsyncStorage.getItem('@orvex/settings/player-controls/v1')).toBe(
    JSON.stringify({rate: 2, fit: 'full', reopen: 'resume', autoNext: false, touchGestures: true}),
  );

  await ReactTestRenderer.act(() => nativePlayer().props.onPlaybackEvent({
    type: 'tracks', sessionId, generation: '1',
    tracksJson: JSON.stringify({
      audio: [{id: 11, name: '中文音轨'}],
      subtitles: [{id: 21, name: '中文字幕'}],
      selectedAudio: 11,
      selectedSubtitle: -1,
      defaultAudio: 11,
      defaultSubtitle: -1,
      audioReady: true,
      subtitleReady: true,
      audioDefaultReady: true,
      subtitleDefaultReady: true,
    }),
  }));
  command = JSON.parse(nativePlayer().props.controlCommand as string);
  expect(command).toMatchObject({sessionId, generation: '1', type: 'subtitleDelay', value: 0});
  await ReactTestRenderer.act(() => nativePlayer().props.onPlaybackEvent({
    type: 'controlApplied', sessionId, mediaId: media.id,
    controlRequestId: command.requestId, controlType: 'subtitleDelay', controlValue: '0.0',
    generation: '1',
  }));
  await pressLabel('字幕设置…');
  const delaySlider = renderer.root.findByProps({testID: 'subtitle-delay-slider'});
  expect(delaySlider.props.minimumValue).toBe(-10);
  expect(delaySlider.props.maximumValue).toBe(10);
  expect(delaySlider.props.step).toBe(0.1);
  await ReactTestRenderer.act(() => delaySlider.props.onSlidingComplete(1.24));
  command = JSON.parse(nativePlayer().props.controlCommand as string);
  expect(command).toMatchObject({sessionId, generation: '1', type: 'subtitleDelay', value: 1.2});
  await ReactTestRenderer.act(() => nativePlayer().props.onPlaybackEvent({
    type: 'controlApplied', sessionId, mediaId: media.id,
    controlRequestId: command.requestId, controlType: 'subtitleDelay', controlValue: '1.2',
    generation: '1',
  }));
  expect(await AsyncStorage.getItem('@orvex/settings/subtitle-delay/v1')).toBe(
    JSON.stringify({delaySeconds: 1.2}),
  );
  await pressLabel('关闭字幕设置');
  await pressLabel('自动选择（VLC 默认音轨）');
  command = JSON.parse(nativePlayer().props.controlCommand as string);
  expect(command).toMatchObject({sessionId, type: 'audioAuto', value: 0});
  await ReactTestRenderer.act(() => nativePlayer().props.onPlaybackEvent({
    type: 'controlApplied', sessionId, controlRequestId: command.requestId,
    controlType: 'audioAuto', controlValue: '11', generation: '1',
  }));
  expect(renderer.root.findByProps({accessibilityLabel: '自动选择（VLC 默认字幕）'}).props.disabled).toBe(true);
  await pressLabel('中文音轨');
  command = JSON.parse(nativePlayer().props.controlCommand as string);
  expect(command).toMatchObject({sessionId, type: 'audioTrack', value: 11});
  await ReactTestRenderer.act(() => nativePlayer().props.onPlaybackEvent({
    type: 'controlApplied', sessionId, controlRequestId: command.requestId,
    controlType: 'audioTrack', controlValue: '11', generation: '1',
  }));
  await pressLabel('中文字幕');
  command = JSON.parse(nativePlayer().props.controlCommand as string);
  expect(command).toMatchObject({sessionId, type: 'subtitleTrack', value: 21});
  await ReactTestRenderer.act(() => nativePlayer().props.onPlaybackEvent({
    type: 'controlApplied', sessionId, mediaId: media.id,
    controlRequestId: command.requestId, controlType: 'subtitleTrack', controlValue: '21',
    generation: '1',
  }));
  await pressLabel('选择外置字幕');
  command = JSON.parse(nativePlayer().props.controlCommand as string);
  expect(command).toMatchObject({sessionId, generation: '1', type: 'externalSubtitlePick', value: ''});
  await ReactTestRenderer.act(() => nativePlayer().props.onPlaybackEvent({
    type: 'controlApplied', sessionId, mediaId: media.id,
    controlRequestId: command.requestId, controlType: 'externalSubtitlePick',
    controlValue: 'external.srt', generation: '1',
  }));
  expect(renderer.root.findAllByProps({children: '已加载外置字幕：external.srt'}).length).toBeGreaterThan(0);
  await pressLabel('选择外置字幕');
  command = JSON.parse(nativePlayer().props.controlCommand as string);
  await ReactTestRenderer.act(() => nativePlayer().props.onPlaybackEvent({
    type: 'controlFailed', sessionId, mediaId: media.id,
    controlRequestId: command.requestId, controlType: 'externalSubtitlePick',
    controlError: 'stale response', generation: '0',
  }));
  expect(renderer.root.findAllByProps({children: '正在应用…'}).length).toBeGreaterThan(0);
  await ReactTestRenderer.act(() => nativePlayer().props.onPlaybackEvent({
    type: 'controlFailed', sessionId, mediaId: media.id,
    controlRequestId: command.requestId, controlType: 'externalSubtitlePick',
    controlError: 'VLC 未能加载外置字幕，当前字幕保持不变', generation: '1',
  }));
  expect(renderer.root.findAllByProps({children: 'VLC 未能加载外置字幕，当前字幕保持不变'}).length).toBeGreaterThan(0);

  await pressLabel('填充');
  command = JSON.parse(nativePlayer().props.controlCommand as string);
  expect(command).toMatchObject({sessionId, type: 'fit', value: 'fill'});
  await ReactTestRenderer.act(() => nativePlayer().props.onPlaybackEvent({
    type: 'controlApplied', sessionId, controlRequestId: command.requestId,
    controlType: 'fit', controlValue: 'fill', generation: '1',
  }));
  expect(await AsyncStorage.getItem('@orvex/settings/player-controls/v1')).toBe(
    JSON.stringify({rate: 2, fit: 'fill', reopen: 'resume', autoNext: false, touchGestures: true}),
  );
  const previousCommand = nativePlayer().props.controlCommand;
  await ReactTestRenderer.act(() => nativePlayer().props.onPlaybackEvent({
    type: 'opened', sessionId, mediaId: media.id, generation: '2',
  }));
  expect(nativePlayer().props.controlCommand).toBe(previousCommand);
  await ReactTestRenderer.act(() => nativePlayer().props.onPlaybackEvent({
    type: 'tracks', sessionId, generation: '2',
    tracksJson: JSON.stringify({
      audio: [], subtitles: [], selectedAudio: -1, selectedSubtitle: -1,
      defaultAudio: -1, defaultSubtitle: -1,
      audioReady: false, subtitleReady: true,
      audioDefaultReady: false, subtitleDefaultReady: true,
    }),
  }));
  command = JSON.parse(nativePlayer().props.controlCommand as string);
  expect(command).toMatchObject({sessionId, generation: '2', type: 'subtitleDelay', value: 1.2});
  await ReactTestRenderer.act(() => nativePlayer().props.onPlaybackEvent({
    type: 'controlApplied', sessionId, mediaId: media.id,
    controlRequestId: command.requestId, controlType: 'subtitleDelay', controlValue: '1.2',
    generation: '2',
  }));
  await ReactTestRenderer.act(() => renderer.unmount());
});


test('measured bottom navigation height controls content and thumbnail occlusion', async () => {
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async () => {
    renderer = ReactTestRenderer.create(<App />);
    await new Promise<void>(resolve => setImmediate(resolve));
  });
  try {
    const bar = renderer.root.findByType(NativeSystemTabs);
    await ReactTestRenderer.act(() => bar.props.onTabEvent({nativeEvent: {type: 'layout', index: 0, bottomInset: 140}}));
    const viewport = renderer.root.findAllByType(ThumbnailVisibilityViewport).find(node => node.props.root);
    expect(viewport?.props.rootBottomInset).toBe(140);
    expect(StyleSheet.flatten(viewport?.props.contentContainerStyle).paddingBottom).toBe(164);
  } finally {await ReactTestRenderer.act(() => renderer.unmount());}
});

test('native history tab keeps full accessibility title without RN forced wrapping', async () => {
  const original = Dimensions.get('window');
  await ReactTestRenderer.act(async () => {Dimensions.set({window: {...original, width: 393, fontScale: 2.14}});});
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  try {
    await ReactTestRenderer.act(async () => {
      renderer = ReactTestRenderer.create(<App />);
      await new Promise<void>(resolve => setImmediate(resolve));
    });
    expect(renderer.root.findByProps({testID: 'tab-history'}).props.accessibilityLabel).toBe('播放记录');
    expect(JSON.parse(renderer.root.findByType(NativeSystemTabs).props.itemsJson)[2].title).toBe('探索');
    expect(JSON.parse(renderer.root.findByType(NativeSystemTabs).props.itemsJson)[3].title).toBe('播放记录');
    expect(renderer.root.findAllByProps({children: '播放\n记录'})).toHaveLength(0);
  } finally {
    if (renderer) await ReactTestRenderer.act(() => renderer.unmount());
    await ReactTestRenderer.act(async () => {Dimensions.set({window: original});});
  }
});


test('legacy landscape: player detail uses a scrolling viewport so safe-area content padding applies', async () => {
  await ReactTestRenderer.act(async () => {const window = Dimensions.get('window'); Dimensions.set({window: {...window, height: window.width - 1}});});
  jest.mocked(folderAccess.pickFileReference).mockResolvedValue({name: 'Viewport.mkv', grant: 'test-viewport-bookmark'});
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async () => {
    renderer = ReactTestRenderer.create(<App />);
    await new Promise<void>(resolve => setImmediate(resolve));
  });
  try {
    const entry = renderer.root.findAllByProps({accessibilityLabel: '导入视频'}).find(node => node.props.onPress);
    await ReactTestRenderer.act(() => entry!.props.onPress());
    for (const label of ['媒体库', '播放 Viewport.mkv']) {
      const button = renderer.root.findAllByProps({accessibilityLabel: label}).find(node => node.props.onPress)!;
      await ReactTestRenderer.act(() => button.props.onPress());
    }
    const viewport = renderer.root.findAllByType(ThumbnailVisibilityViewport).find(node => node.props.testID === 'player-scroll-viewport');
    expect(viewport?.props.scrollable).toBe(true);
    expect(viewport?.props.root).toBe(true);
    expect(StyleSheet.flatten(viewport?.props.contentContainerStyle).paddingTop).toBeGreaterThanOrEqual(18);
  } finally {await ReactTestRenderer.act(() => renderer.unmount());}
});

test('legacy landscape: reference player keeps settings collapsed and routes native overlay requests through guarded acknowledgements', async () => {
  await ReactTestRenderer.act(async () => {const window = Dimensions.get('window'); Dimensions.set({window: {...window, height: window.width - 1}});});
  const media = {id: 'bd9a9fd9-0da7-4b51-8f23-24a54834afe9', relativePath: 'Imports/bd9a9fd9-0da7-4b51-8f23-24a54834afe9/Test.mkv', name: 'Test.mkv', importedAtMs: 1};
  await AsyncStorage.setItem('@orvex/library/v1', JSON.stringify({schemaVersion: 1, media: [media], history: []}));
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async () => {
    renderer = ReactTestRenderer.create(<App />);
    await new Promise<void>(resolve => setImmediate(resolve));
  });
  const press = async (label: string) => {
    const target = renderer.root.findAllByProps({accessibilityLabel: label}).find(item => typeof item.props.onPress === 'function');
    if (!target) throw new Error(`Missing ${label}`);
    await ReactTestRenderer.act(() => target.props.onPress());
  };
  await press('媒体库');
  await press('播放 Test.mkv');
  const player = () => renderer.root.findByProps({testID: 'mock-orvex-vlc-player'});
  const sessionId = player().props.sessionId;
  expect(StyleSheet.flatten(renderer.root.findByProps({testID: 'player-video-stage'}).props.style).backgroundColor).toBe('#000000');
  expect(renderer.root.findByProps({testID: 'player-advanced-controls'}).props.accessibilityElementsHidden).toBe(true);
  await press('更多播放设置');
  expect(renderer.root.findByProps({testID: 'player-advanced-controls'}).props.accessibilityElementsHidden).toBe(false);
  await press('更多播放设置');
  await ReactTestRenderer.act(() => player().props.onPlaybackEvent({type: 'opened', sessionId, generation: '1', mediaId: media.id}));
  const request = async (changes: Record<string, string>) => ReactTestRenderer.act(() => player().props.onPlaybackEvent({type: 'controlRequested', sessionId, generation: '1', controlType: 'rate', controlValue: '1.5', ...changes}));
  await request({sessionId: 'stale'});
  expect(player().props.controlCommand).toBe('');
  await request({controlType: 'unknown'});
  expect(player().props.controlCommand).toBe('');
  await request({});
  const command = JSON.parse(player().props.controlCommand);
  expect(command).toMatchObject({sessionId, generation: '1', type: 'rate', value: 1.5});
  expect(await AsyncStorage.getItem('@orvex/settings/player-controls/v1')).toBeNull();
  await ReactTestRenderer.act(() => player().props.onPlaybackEvent({type: 'controlApplied', sessionId, generation: '1', controlRequestId: command.requestId, controlType: 'rate', controlValue: '1.5'}));
  const preference = JSON.parse((await AsyncStorage.getItem('@orvex/settings/player-controls/v1'))!);
  expect(preference.rate).toBe(1.5);
  await ReactTestRenderer.act(() => renderer.unmount());
});

test('legacy landscape: system tabs hide under player and measured bar keeps mini-player independently above it', async () => {
  await ReactTestRenderer.act(async () => {const window = Dimensions.get('window'); Dimensions.set({window: {...window, height: window.width - 1}});});
  const media = {id: '00000000-0000-4000-8000-000000000601', name: 'Tabs fixture.mp4', relativePath: 'Imports/00000000-0000-4000-8000-000000000601/video.mp4', importedAtMs: 1};
  await AsyncStorage.setItem('@orvex/library/v1', JSON.stringify({schemaVersion: 1, media: [media], history: []}));
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async () => {renderer = ReactTestRenderer.create(<App />); await new Promise<void>(resolve => setImmediate(resolve));});
  const press = async (label: string) => {const node = renderer.root.findAllByProps({accessibilityLabel: label}).find(x => typeof x.props.onPress === 'function'); if (!node) throw new Error(label); await ReactTestRenderer.act(async () => node.props.onPress());};
  const tabs = () => renderer.root.findByType(NativeSystemTabs);
  await press('媒体库');
  expect(tabs().props.selectedIndex).toBe(1);
  await press('播放 Tabs fixture.mp4');
  expect(tabs().props.barHidden).toBe(true);
  await press('返回');
  expect(tabs().props.barHidden).toBe(false);
  await ReactTestRenderer.act(() => tabs().props.onTabEvent({nativeEvent: {type: 'layout', index: 1, bottomInset: 94}}));
  const mini = renderer.root.findByProps({testID: 'mini-player-overlay'});
  expect(StyleSheet.flatten(mini.props.style).bottom).toBe(104);
  const viewport = renderer.root.findAllByType(ThumbnailVisibilityViewport).find(node => node.props.root)!;
  expect(viewport.props.rootBottomInset).toBe(160);
  await ReactTestRenderer.act(() => mini.props.onLayout({nativeEvent: {layout: {height: 110}}}));
  expect(renderer.root.findAllByType(ThumbnailVisibilityViewport).find(node => node.props.root)?.props.rootBottomInset).toBe(214);
  await press('播放记录');
  expect(tabs().props.selectedIndex).toBe(3);
  expect(renderer.root.findByProps({testID: 'mini-player-overlay'})).toBeTruthy();
  await ReactTestRenderer.act(() => renderer.unmount());
});

test('iPad retains legacy navigation rather than creating a system tab controller', async () => {
  const {Platform} = require('react-native');
  const descriptor = Object.getOwnPropertyDescriptor(Platform, 'isPad');
  Object.defineProperty(Platform, 'isPad', {configurable: true, value: true});
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  try {
    await ReactTestRenderer.act(async () => {renderer = ReactTestRenderer.create(<App />); await new Promise<void>(resolve => setImmediate(resolve));});
    expect(renderer.root.findAllByType(NativeSystemTabs)).toHaveLength(0);
    expect(renderer.root.findByProps({testID: 'bottom-tab-bar'}).props.onLayout).toBeDefined();
  } finally {
    if (renderer) await ReactTestRenderer.act(() => renderer.unmount());
    if (descriptor) Object.defineProperty(Platform, 'isPad', descriptor); else delete Platform.isPad;
  }
});

test('home keeps customization and the library has one header import menu', async () => {
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async () => {
    renderer = ReactTestRenderer.create(<App />);
    await new Promise<void>(resolve => setImmediate(resolve));
  });
  const press = async (label: string) => {
    const target = renderer.root.findAllByProps({accessibilityLabel: label}).find(node => typeof node.props.onPress === 'function');
    expect(target).toBeDefined();
    await ReactTestRenderer.act(async () => {target!.props.onPress();});
  };
  try {
    expect(renderer.root.findAllByProps({accessibilityLabel: '搜索媒体'})).toHaveLength(0);
    expect(renderer.root.findAllByProps({accessibilityLabel: '自定义首页'}).length).toBeGreaterThan(0);
    expect(renderer.root.findAllByProps({testID: 'home-section-rated'}).length).toBeGreaterThan(0);
    await press('最受好评');
    expect(renderer.root.findAllByProps({testID: 'home-section-rated'})).toHaveLength(0);
    await press('最受好评');
    expect(renderer.root.findAllByProps({testID: 'home-section-rated'}).length).toBeGreaterThan(0);
    expect(renderer.root.findAllByType(HomeGlassButton).map(node => node.props.label)).toEqual([]);
    await press('排序与智能分类…');
    expect(renderer.root.findAllByType(HomeGlassButton).map(node => node.props.label)).toEqual(['取消', '保存首页']);
    expect(renderer.root.findAll(node => node.props.children === '最受好评').length).toBeGreaterThan(0);
    await press('保存首页');
    await press('媒体库');
    const menu = renderer.root.findByProps({testID: 'library-import-menu'});
    expect(menu.findAllByProps({accessibilityLabel: '导入媒体'})).not.toHaveLength(0);
    for (const label of ['导入视频', '导入文件夹']) {
      expect(menu.findAllByProps({accessibilityLabel: label}).some(node => typeof node.props.onPress === 'function')).toBe(true);
    }
    expect(renderer.root.findAllByProps({testID: 'library-import-actions'})).toHaveLength(0);
    expect(renderer.root.findAllByProps({accessibilityLabel: '导入本地视频'})).toHaveLength(0);
    expect(renderer.root.findAllByProps({accessibilityLabel: '自定义首页'})).toHaveLength(0);
    expect(renderer.root.findAllByType(HomeGlassButton)).toHaveLength(0);
    expect(renderer.root.findByType(NativeSystemTabs).props.barHidden).toBe(false);
  } finally {await ReactTestRenderer.act(() => renderer.unmount());}
});

test('phone portrait has edge-to-edge measured stage and sequenced settings without replacing VLC session', async () => {
  const media = {id: '00000000-0000-4000-8000-000000009801', name: 'Portrait S01E01.mkv', relativePath: 'Imports/00000000-0000-4000-8000-000000009801/Portrait.mkv', importedAtMs: 1};
  await AsyncStorage.setItem('@orvex/library/v1', JSON.stringify({schemaVersion: 1, media: [media], history: []}));
  await ReactTestRenderer.act(async () => {Dimensions.set({window: {...initialTestWindow, width: 393, height: 852}});});
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async () => {renderer = ReactTestRenderer.create(<App />); await new Promise<void>(resolve => setImmediate(resolve));});
  const press = async (label: string) => {const n = renderer.root.findAllByProps({accessibilityLabel: label}).find(x => typeof x.props.onPress === 'function'); expect(n).toBeDefined(); await ReactTestRenderer.act(async () => n!.props.onPress());};
  const player = () => renderer.root.findByProps({testID: 'mock-orvex-vlc-player'});
  try {
    await press('媒体库'); await press('播放 Portrait S01E01.mkv');
    const sessionId = player().props.sessionId; const instance = player().instance;
    const emit = async (event: object) => ReactTestRenderer.act(async () => player().props.onPlaybackEvent({sessionId, generation: '1', mediaId: media.id, ...event}));
    expect(player().props.portraitChrome).toBe(true);
    expect(renderer.root.findAllByProps({accessibilityLabel: '关闭视频'})).toHaveLength(0);
    const viewport = renderer.root.findAllByType(ThumbnailVisibilityViewport).find(x => x.props.testID === 'player-scroll-viewport')!;
    expect(viewport.props.root).toBe(true);
    const providers = renderer.root.findAllByType(ThumbnailVisibilityProvider);
    expect(providers).toHaveLength(2);
    // Independent root scope: the source retains its own tab-bar inset for back.
    expect(providers[1].findAllByType(ThumbnailVisibilityViewport)).toContain(viewport);
    expect(providers[1].findAllByType(ThumbnailVisibilityViewport).filter(x => x.props.root)).toEqual([viewport]);

    expect(viewport.props.nativeID).toBe('orvex-player-projection-scroll');
    expect(viewport.props.collapsable).toBe(false);
    const projectionStage = renderer.root.findByProps({testID: 'player-video-stage'}).instance;
    expect(renderer.root.findByProps({testID: 'player-video-stage'}).props.nativeID).toBe('orvex-player-projection-stage');
    expect(StyleSheet.flatten(viewport.props.contentContainerStyle)).toMatchObject({paddingHorizontal: 0, paddingTop: 0});
    await ReactTestRenderer.act(() => renderer.root.findByProps({testID: 'player-video-stage'}).props.onLayout({nativeEvent: {layout: {width: 393}}}));
    expect(StyleSheet.flatten(player().props.style).height).toBe(393 * 9 / 16);
    await emit({type: 'opened'});
    await emit({type: 'playing', isPlaying: true, positionMs: 1000, durationMs: 60000});
    expect(renderer.root.findByProps({testID: 'portrait-playback-state'}).props.children.join('')).toContain('正在播放');
    const browserMarker = () => renderer.root.findByProps({testID: 'player-detail-folder-browser'}).props.nativeID;
    const committedMarker = browserMarker();
    expect(committedMarker).toMatch(/^orvex-player-projection-model:\d+:\d+$/);
    await emit({type: 'playing', isPlaying: true, positionMs: 2000, durationMs: 60000});
    expect(browserMarker()).toBe(committedMarker); // elapsed ticks are not semantic changes
    await ReactTestRenderer.act(() => renderer.root.findByProps({testID: 'player-browser-search'}).props.onChangeText('no match'));
    expect(browserMarker()).not.toBe(committedMarker);
    await ReactTestRenderer.act(() => renderer.root.findByProps({testID: 'player-browser-search'}).props.onChangeText(''));
    expect(browserMarker()).not.toBe(committedMarker); // change then restore still invalidates old snapshot

    await emit({type: 'portraitActionRequested', controlType: 'portraitNavigation', controlValue: 'settings', sessionId: 'stale'});
    expect(player().props.portraitSettingsOpen).toBe(false);
    await emit({type: 'portraitActionRequested', controlType: 'portraitNavigation', controlValue: 'settings'});
    expect(player().props.portraitSettingsOpen).toBe(true);
    await press('字幕设置…');
    expect(renderer.root.findByProps({testID: 'portrait-settings-modal'}).props.visible).toBe(false);
    expect(renderer.root.findByProps({testID: 'player-subtitle-modal'}).props.visible).toBe(false);
    const modalBeforeRotation = renderer.root.findByProps({testID: 'portrait-settings-modal'});
    await ReactTestRenderer.act(async () => {Dimensions.set({window: {...initialTestWindow, width: 852, height: 393}});});
    expect(renderer.root.findByProps({testID: 'portrait-settings-modal'})).toBe(modalBeforeRotation);
    await ReactTestRenderer.act(() => renderer.root.findByProps({testID: 'portrait-settings-modal'}).props.onDismiss());
    expect(renderer.root.findByProps({testID: 'player-subtitle-modal'}).props.visible).toBe(true);
    await ReactTestRenderer.act(async () => {Dimensions.set({window: {...initialTestWindow, width: 393, height: 852}});});
    await ReactTestRenderer.act(() => renderer.root.findByProps({testID: 'player-subtitle-modal'}).props.onRequestClose());
    await ReactTestRenderer.act(() => renderer.root.findByProps({testID: 'player-subtitle-modal'}).props.onDismiss());
    expect(renderer.root.findByProps({testID: 'portrait-settings-modal'}).props.visible).toBe(true);
    expect(renderer.root.findAllByProps({accessibilityLabel: '最小化播放器'})).toHaveLength(0);
    await press('关闭播放设置');
    await emit({type: 'portraitActionRequested', controlType: 'portraitNavigation', controlValue: 'close'});
    expect(player().props.sessionId).toBe(sessionId); expect(player().instance).toBe(instance);
    expect(renderer.root.findAllByType(NativeEdgeBackView).find(node => node.props.testID === 'player-edge-back-host')!.props.enabled).toBe(false);
    expect(renderer.root.findByProps({testID: 'mini-player-overlay'})).toBeTruthy();
    const expand = renderer.root.findAll(node => typeof node.props.accessibilityLabel === 'string' && node.props.accessibilityLabel.startsWith('展开播放器 ') && typeof node.props.onPress === 'function')[0];
    await ReactTestRenderer.act(async () => expand.props.onPress());
    await emit({type: 'fullscreenChanged', controlType: 'fullscreen', controlValue: 'true'});
    await emit({type: 'portraitActionRequested', controlType: 'portraitNavigation', controlValue: 'close'});
    expect(player().props.sessionId).toBe(sessionId);
    await emit({type: 'fullscreenChanged', controlType: 'fullscreen', controlValue: 'false'});
    await ReactTestRenderer.act(async () => {Dimensions.set({window: {...initialTestWindow, width: 852, height: 393}});});
    expect(player().props.portraitChrome).toBe(false); expect(player().instance).toBe(instance);
    expect(renderer.root.findAllByType(NativeEdgeBackView).find(node => node.props.testID === 'player-edge-back-host')!.props.enabled).toBe(false);
    expect(renderer.root.findAllByType(ThumbnailVisibilityViewport).find(x => x.props.testID === 'player-scroll-viewport')).toBe(viewport);
    expect(renderer.root.findByProps({testID: 'player-video-stage'}).instance).toBe(projectionStage);
    await ReactTestRenderer.act(async () => {Dimensions.set({window: {...initialTestWindow, width: 393, height: 852}});});
    expect(player().props.portraitChrome).toBe(true); expect(player().instance).toBe(instance);
    await emit({type: 'portraitActionRequested', controlType: 'portraitNavigation', controlValue: 'settings'});
    await press('字幕设置…');
    const delayedDismiss = renderer.root.findByProps({testID: 'portrait-settings-modal'}).props.onDismiss;
    await emit({type: 'portraitActionRequested', controlType: 'portraitNavigation', controlValue: 'close'});
    await ReactTestRenderer.act(() => delayedDismiss());
    expect(player().props.playerVisible).toBe(false);
    expect(renderer.root.findByProps({testID: 'portrait-settings-modal'}).props.visible).toBe(false);
    await press('关闭迷你播放器');
    expect(renderer.root.findAllByProps({testID: 'mock-orvex-vlc-player'})).toHaveLength(0);
  } finally {await ReactTestRenderer.act(() => renderer.unmount());}
});

test('portrait imported video can close and narrow iPad never selects phone chrome', async () => {
  await AsyncStorage.setItem('@orvex/settings/mini-player/v1', 'false');
  const {Platform, StatusBar} = require('react-native');
  jest.mocked(folderAccess.pickFileReference).mockResolvedValue({name: 'Portrait.mkv', grant: 'test-portrait-bookmark'});
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async () => {Dimensions.set({window: {...initialTestWindow, width: 393, height: 852}}); renderer = ReactTestRenderer.create(<App />); await new Promise<void>(resolve => setImmediate(resolve));});
  const pressImport = async () => {const target = renderer.root.findAllByProps({accessibilityLabel: '导入视频'}).find(x => x.props.onPress); await ReactTestRenderer.act(() => target!.props.onPress());};
  const pressPlay = async () => {
    const target = renderer.root.findAllByProps({accessibilityLabel: '播放 Portrait.mkv'}).find(x => x.props.onPress)!;
    await ReactTestRenderer.act(() => target.props.onPress());
  };
  const descriptor = Object.getOwnPropertyDescriptor(Platform, 'isPad');
  try {
    await pressImport();
    expect(renderer.root.findAllByProps({testID: 'mock-orvex-vlc-player'})).toHaveLength(0);
    const library = renderer.root.findByProps({testID: 'tab-library'});
    await ReactTestRenderer.act(() => library.props.onPress());
    await pressPlay();
    let player = renderer.root.findByProps({testID: 'mock-orvex-vlc-player'});
    expect(player.props.portraitChrome).toBe(true);
    expect(renderer.root.findByType(StatusBar).props.barStyle).toBe('light-content');
    await ReactTestRenderer.act(() => player.props.onPlaybackEvent({type: 'portraitActionRequested', controlType: 'portraitNavigation', controlValue: 'close', sessionId: player.props.sessionId, generation: '1'}));
    expect(renderer.root.findAllByProps({testID: 'mock-orvex-vlc-player'})).toHaveLength(0);
    Object.defineProperty(Platform, 'isPad', {configurable: true, value: true});
    await pressPlay(); player = renderer.root.findByProps({testID: 'mock-orvex-vlc-player'});
    expect(player.props.portraitChrome).toBe(false);
    expect(renderer.root.findAllByProps({accessibilityLabel: '关闭视频'}).length).toBeGreaterThan(0);
  } finally {await ReactTestRenderer.act(() => renderer.unmount()); if(descriptor) Object.defineProperty(Platform,'isPad',descriptor); else delete Platform.isPad;}
});

test.each(['resume', 'restart', 'ask'])('closing current playback then Home continue uses latest position, not %s default', async reopen => {
  await AsyncStorage.setItem('@orvex/settings/mini-player/v1', 'false');
  const media = {id:'00000000-0000-4000-8000-000000009901',name:'Resume proof.mkv',relativePath:'Imports/00000000-0000-4000-8000-000000009901/Resume proof.mkv',importedAtMs:1};
  await AsyncStorage.setItem('@orvex/library/v1',JSON.stringify({schemaVersion:1,media:[media],history:[]}));
  await AsyncStorage.setItem('@orvex/settings/player-controls/v1',JSON.stringify({rate:1,fit:'full',reopen,autoNext:false,touchGestures:true}));
  await ReactTestRenderer.act(async()=>{Dimensions.set({window:{...initialTestWindow,width:393,height:852}});});
  let r!:ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async()=>{r=ReactTestRenderer.create(<App/>);await new Promise<void>(resolve=>setImmediate(resolve));});
  const press=async(label:string)=>{const n=r.root.findAllByProps({accessibilityLabel:label}).find(item=>typeof item.props.onPress==='function');expect(n).toBeDefined();await ReactTestRenderer.act(async()=>n!.props.onPress());};
  const player=()=>r.root.findByProps({testID:'mock-orvex-vlc-player'});
  const alert=jest.spyOn(Alert,'alert').mockImplementation(()=>{});
  try {
    await press('媒体库');
    const sourceViewport = r.root.findAllByType(ThumbnailVisibilityViewport).find(node => node.props.root)!;
    const sourceLayout = StyleSheet.flatten(sourceViewport.props.contentContainerStyle);
    const sourceBottomInset = sourceViewport.props.rootBottomInset;
    await press('播放 Resume proof.mkv');
    const firstSession=player().props.sessionId;
    const edgeHost=r.root.findAllByType(NativeEdgeBackView).find(node=>node.props.testID==='player-edge-back-host')!;
    expect(edgeHost.props.enabled).toBe(true);expect(edgeHost.props.playerClose).toBe(true);
    expect(edgeHost.props.nativeID).toBe('orvex-player-projection-surface');
    expect(edgeHost.props.collapsable).toBe(false);
    // Component wiring only, not a claim that native touch/animation has run.
    const sourceHost = r.root.findByProps({testID: 'tab-root-edge-backdrop'});
    expect(edgeHost.props.edgeBackdropNativeId).toBe(sourceHost.props.nativeID);
    expect(sourceHost.props.nativeID).toBe('orvex-player-edge-backdrop');
    expect(sourceHost.props.collapsable).toBe(false);
    expect(sourceHost.props.edgeBackdropNativeId).toBeUndefined(); // root itself never navigates
    expect(r.root.findAllByType(ThumbnailVisibilityViewport).find(node => node.props.root)).toBe(sourceViewport);
    expect(sourceViewport.props.pointerEvents).toBe('none');
    expect(sourceViewport.props.accessibilityElementsHidden).toBe(true);
    expect(StyleSheet.flatten(sourceViewport.props.style).opacity ?? 1).toBe(1);
    expect(StyleSheet.flatten(sourceViewport.props.contentContainerStyle)).toEqual(sourceLayout);
    expect(sourceViewport.props.rootBottomInset).toBe(sourceBottomInset);
    expect(edgeHost.props.pointerEvents).toBe('auto');
    await ReactTestRenderer.act(()=>edgeHost.props.onBackRequest({nativeEvent:{routeToken:edgeHost.props.routeToken,gestureId:1}}));
    expect(player().props.sessionId).toBe(firstSession); // generic back event must never bypass VLC's fresh close payload
    const firstToken=edgeHost.props.routeToken;
    const oldHandler=player().props.onPlaybackEvent;
    const emit=async(event:object)=>ReactTestRenderer.act(async()=>player().props.onPlaybackEvent({sessionId:firstSession,generation:'1',mediaId:media.id,...event}));
    await emit({type:'opened',positionMs:0,durationMs:0});
    await emit({type:'playing',positionMs:15000,durationMs:120000,isPlaying:true});
    await emit({type:'time',positionMs:34750,durationMs:120000,isPlaying:true});
    await emit({type:'portraitActionRequested',generation:'0',controlType:'portraitNavigation',controlValue:'close',positionMs:99999,durationMs:120000});
    expect(player().props.sessionId).toBe(firstSession); // stale-generation close cannot exit or checkpoint
    // Exercise the same native return action routed by the actual JS close handler.
    await emit({type:'portraitActionRequested',controlType:'portraitNavigation',controlValue:'close',positionMs:38990,durationMs:120000});
    expect(r.root.findAllByProps({testID:'mock-orvex-vlc-player'})).toHaveLength(0);
    await ReactTestRenderer.act(async()=>{oldHandler({type:'time',sessionId:firstSession,generation:'1',mediaId:media.id,positionMs:0,durationMs:120000});});
    expect(sourceViewport.props.pointerEvents).toBe('auto');
    expect(sourceViewport.props.accessibilityElementsHidden).toBe(false);
    await press('首页');await press('继续播放');
    expect(player().props.sourceMediaId).toBe(media.id);
    expect(player().props.startPositionMs).toBe(38990);
    expect(player().props.sessionId).not.toBe(firstSession);
    expect(r.root.findAllByType(NativeEdgeBackView).find(node=>node.props.testID==='player-edge-back-host')!.props.routeToken).not.toBe(firstToken);
    expect(alert).not.toHaveBeenCalled(); // explicit Continue is not the implicit reopen preference
    const resumedSession=player().props.sessionId;
    await ReactTestRenderer.act(async()=>player().props.onPlaybackEvent({type:'playing',sessionId:resumedSession,generation:'1',mediaId:media.id,positionMs:0,durationMs:0,isPlaying:true}));
    await ReactTestRenderer.act(async()=>player().props.onPlaybackEvent({type:'portraitActionRequested',sessionId:resumedSession,generation:'1',mediaId:media.id,positionMs:200,durationMs:0,controlType:'portraitNavigation',controlValue:'close'}));
    await press('继续播放');
    expect(player().props.startPositionMs).toBe(38990); // pending native seek cannot destroy prior bookmark

    await ReactTestRenderer.act(async()=>{await new Promise<void>(resolve=>setImmediate(resolve));});
    const saved=JSON.parse((await AsyncStorage.getItem('@orvex/library/v1'))!);
    expect(saved.history.find((row:{mediaId:string})=>row.mediaId===media.id).positionMs).toBe(38990);
  } finally {alert.mockRestore();await ReactTestRenderer.act(()=>r.unmount());}
});

test('Home direct picker adds without autoplay and manual playback can resume', async () => {
  await AsyncStorage.setItem('@orvex/settings/mini-player/v1', 'false');
  await ReactTestRenderer.act(async()=>{Dimensions.set({window:{...initialTestWindow,width:393,height:852}});});
  let r!:ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async()=>{r=ReactTestRenderer.create(<App/>);await new Promise<void>(resolve=>setImmediate(resolve));});
  const press=async(label:string)=>{const n=r.root.findAllByProps({accessibilityLabel:label}).find(item=>typeof item.props.onPress==='function');expect(n).toBeDefined();await ReactTestRenderer.act(async()=>n!.props.onPress());};
  const player=()=>r.root.findByProps({testID:'mock-orvex-vlc-player'});
  let select!: (value: {name: string; grant: string}) => void;
  jest.mocked(folderAccess.pickFileReference).mockImplementationOnce(() => new Promise(resolve => {select = resolve;}));
  try {
    await press('导入视频');
    expect(folderAccess.pickFileReference).toHaveBeenCalledTimes(1);
    expect(r.root.findAllByProps({testID: 'mock-orvex-vlc-player'})).toHaveLength(0);
    await ReactTestRenderer.act(async () => select({name: 'Picker proof.mkv', grant: 'test-home-bookmark'}));
    expect(r.root.findByProps({testID: 'home-page-title'}).props.children).toBe('Orvex');
    expect(r.root.findAllByProps({testID: 'mock-orvex-vlc-player'})).toHaveLength(0);
    expect(r.root.findByProps({testID: 'media-import-toast'}).props.accessibilityLabel).toBe('已添加 1 个视频');
    const tabs = r.root.findByType(NativeSystemTabs);
    await ReactTestRenderer.act(() => tabs.props.onTabEvent({nativeEvent: {type: 'layout', index: 0, bottomInset: 96}}));
    const toastPosition = r.root.findByProps({testID: 'media-import-toast-position'});
    expect(StyleSheet.flatten(toastPosition.props.style).bottom).toBe(104);
    await press('媒体库');
    await press('播放 Picker proof.mkv');
    const mediaId = player().props.sourceMediaId;
    const sessionId = player().props.sessionId;
    expect(mediaId).toBeTruthy();
    await ReactTestRenderer.act(async()=>player().props.onPlaybackEvent({type:'playing',sessionId,generation:'1',mediaId,positionMs:28000,durationMs:90000,isPlaying:true}));
    await ReactTestRenderer.act(async()=>player().props.onPlaybackEvent({type:'time',sessionId,generation:'1',mediaId,positionMs:0,durationMs:0}));
    await ReactTestRenderer.act(async()=>player().props.onPlaybackEvent({type:'portraitActionRequested',sessionId,generation:'1',controlType:'portraitNavigation',controlValue:'close'}));
    await press('首页');
    await press('继续播放');
    expect(player().props.sourceMediaId).toBe(mediaId);
    expect(player().props.startPositionMs).toBe(28000);
    expect(player().props.sessionId).not.toBe(sessionId);
  } finally {await ReactTestRenderer.act(()=>r.unmount());}
});

test('work edge completion returns only current portrait visit and preserves root host/tab/filter', async () => {
  const media=[1,2].map(index=>({id:`00000000-0000-4000-8000-00000000991${index}`,name:`Edge Show - 0${index}.mkv`,relativePath:`Imports/00000000-0000-4000-8000-00000000991${index}/Edge.mkv`,importedAtMs:index}));
  const subject={id:991,type:2,name:'Edge Show',nameCn:'',summary:'',date:'2024-01-01',platform:'TV',totalEpisodes:2,score:null,rank:null,aliases:[],posterUrl:null};
  await AsyncStorage.setItem('@orvex/library/v1',JSON.stringify({schemaVersion:1,media,history:[]}));
  await AsyncStorage.setItem('@orvex/metadata/anime/v1',JSON.stringify({schemaVersion:1,automatic:false,queryCache:{},records:Object.fromEntries(media.map(item=>[item.id,{mediaId:item.id,query:'Edge Show',status:'matched',updatedAtMs:1,matcherVersion:ANIME_MATCHER_VERSION,mediaFingerprint:animeMediaFingerprint(item),subject,candidates:[],manual:true}]))}));
  await ReactTestRenderer.act(async()=>{Dimensions.set({window:{...initialTestWindow,width:393,height:852}});});
  let r!:ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async()=>{r=ReactTestRenderer.create(<App/>);await new Promise<void>(resolve=>setImmediate(resolve));});
  const host=()=>r.root.findAllByType(NativeEdgeBackView).find(node=>node.props.testID==='work-detail-edge-host')!;
  const press=async(label:string)=>{const n=r.root.findAllByProps({accessibilityLabel:label}).find(x=>typeof x.props.onPress==='function');expect(n).toBeDefined();await ReactTestRenderer.act(async()=>n!.props.onPress());};
  const send=async(token:string,id=1)=>ReactTestRenderer.act(()=>host().props.onBackRequest({nativeEvent:{routeToken:token,gestureId:id}}));
  const isDetail=()=>r.root.findAllByProps({testID:'work-episode-list'}).length>0;
  try {
    const viewport=r.root.findAllByType(ThumbnailVisibilityViewport).find(node=>node.props.root)!;
    const rootHost=r.root.findByProps({testID:'tab-root-edge-backdrop'});
    const homeLayout=StyleSheet.flatten(viewport.props.contentContainerStyle);
    const homeTitle=r.root.findByProps({testID:'home-page-title'});
    expect(host()).toBeUndefined();
    await press('打开作品 Edge Show');expect(host().props.enabled).toBe(true);
    expect(host().props.edgeBackdropNativeId).toBe(rootHost.props.nativeID);
    expect(host().props.nativeID).toBe('orvex-work-detail-surface');
    expect(host().props.collapsable).toBe(false);
    expect(host().props.playerClose).not.toBe(true);
    expect(r.root.findAllByType(ThumbnailVisibilityViewport).filter(node=>node.props.root)).toHaveLength(1); // one scheduler root, not competing frames
    expect(r.root.findByProps({testID:'home-page-title'})).toBe(homeTitle);
    expect(r.root.findAllByType(ThumbnailVisibilityViewport).find(node=>node.props.root)).toBe(viewport);
    expect(StyleSheet.flatten(viewport.props.contentContainerStyle)).toEqual(homeLayout);
    expect(rootHost.props.pointerEvents).toBe('none');
    expect(rootHost.props.accessibilityElementsHidden).toBe(true);
    expect(rootHost.props.importantForAccessibility).toBe('no-hide-descendants');
    const first=host().props.routeToken;
    await send('stale');expect(isDetail()).toBe(true);
    await send(first,0);expect(isDetail()).toBe(true);
    await send(first);expect(isDetail()).toBe(false);
    expect(host()).toBeUndefined();
    expect(rootHost.props.pointerEvents).toBe('auto');
    expect(rootHost.props.accessibilityElementsHidden).toBe(false);
    expect(r.root.findAllByType(ThumbnailVisibilityViewport).find(node=>node.props.root)).toBe(viewport);
    await press('打开作品 Edge Show');const second=host().props.routeToken;expect(second).not.toBe(first);
    await send(first,2);expect(isDetail()).toBe(true);
    await press('查看或更正 Edge Show 番剧资料');expect(host().props.enabled).toBe(false);
    await send(second,2);expect(isDetail()).toBe(true);
    await press('关闭番剧资料');expect(host().props.enabled).toBe(true);
    await send(second,3);expect(isDetail()).toBe(true); // disabling sheet invalidates in-flight gesture
    const detailHost=host();
    await press('播放第一集');expect(host().props.enabled).toBe(false);
    const playerHost=r.root.findAllByType(NativeEdgeBackView).find(node=>node.props.testID==='player-edge-back-host')!;
    expect(playerHost.props.playerClose).toBe(true);
    expect(playerHost.props.edgeBackdropNativeId).toBe(detailHost.props.nativeID);
    expect(host()).toBe(detailHost);
    expect(detailHost.props.pointerEvents).toBe('none');
    expect(detailHost.props.accessibilityElementsHidden).toBe(true);
    expect(rootHost.props.pointerEvents).toBe('none');
    await send(host().props.routeToken);expect(isDetail()).toBe(true);
    const player=r.root.findByProps({testID:'mock-orvex-vlc-player'});
    await ReactTestRenderer.act(()=>player.props.onPlaybackEvent({type:'portraitActionRequested',sessionId:player.props.sessionId,generation:'1',controlType:'portraitNavigation',controlValue:'close'}));
    expect(host().props.enabled).toBe(true);
    expect(host()).toBe(detailHost);
    expect(detailHost.props.pointerEvents).toBe('auto');
    expect(detailHost.props.accessibilityElementsHidden).toBe(false);
    expect(rootHost.props.pointerEvents).toBe('none'); // closing player reveals detail, not root
    await ReactTestRenderer.act(()=>Dimensions.set({window:{...initialTestWindow,width:852,height:393}}));expect(host().props.enabled).toBe(false);
    await ReactTestRenderer.act(()=>Dimensions.set({window:{...initialTestWindow,width:393,height:852}}));
    await send(host().props.routeToken);expect(isDetail()).toBe(false);
    await press('媒体库');await chooseLibraryMenu(r, ['浏览方式', '作品']);
    await ReactTestRenderer.act(()=>r.root.findByProps({accessibilityLabel:'搜索作品或文件名'}).props.onChangeText('Edge'));
    const librarySearch=r.root.findByProps({accessibilityLabel:'搜索作品或文件名'});
    const libraryLayout=StyleSheet.flatten(viewport.props.contentContainerStyle);
    await press('打开作品 Edge Show');
    expect(r.root.findByProps({accessibilityLabel:'搜索作品或文件名'})).toBe(librarySearch);
    expect(librarySearch.props.value).toBe('Edge');
    expect(StyleSheet.flatten(viewport.props.contentContainerStyle)).toEqual(libraryLayout);
    expect(r.root.findAllByType(ThumbnailVisibilityViewport).find(node=>node.props.root)).toBe(viewport);
    expect(host().props.excludedBottomInset).toBeGreaterThan(0);
    await send(host().props.routeToken);
    expect(r.root.findByProps({accessibilityLabel:'搜索作品或文件名'}).props.value).toBe('Edge');
    expect(r.root.findByType(NativeSystemTabs).props.selectedIndex).toBe(1);
    await press('打开作品 Edge Show');
    const {Platform}=require('react-native');const descriptor=Object.getOwnPropertyDescriptor(Platform,'isPad');
    try {
      Object.defineProperty(Platform,'isPad',{configurable:true,value:true});
      await ReactTestRenderer.act(()=>Dimensions.set({window:{...initialTestWindow,width:500,height:800}}));
      expect(host().props.enabled).toBe(false);
      await send(host().props.routeToken);expect(isDetail()).toBe(true);
    } finally {
      if(descriptor) Object.defineProperty(Platform,'isPad',descriptor);else delete Platform.isPad;
    }
  } finally {await ReactTestRenderer.act(()=>r.unmount());}
});

test('records reset requires destructive confirmation, preserves preferences, and rejects delayed folder picker',async()=>{
  const media={id:'00000000-0000-4000-8000-000000009999',name:'Keep video.mkv',relativePath:'Imports/00000000-0000-4000-8000-000000009999/Keep video.mkv',importedAtMs:1};
  const original=JSON.stringify({schemaVersion:1,media:[media],history:[{mediaId:media.id,positionMs:1000,durationMs:10000,updatedAtMs:1}]});
  await AsyncStorage.setItem('@orvex/library/v1',original);
  await AsyncStorage.setItem('@orvex/settings/untouched-reset-proof','keep');
  let resolvePick!:(value:{name:string;grant:string})=>void;
  jest.mocked(folderAccess.pick).mockImplementationOnce(()=>new Promise(resolve=>{resolvePick=resolve;}));
  const alert=jest.spyOn(Alert,'alert').mockImplementation(()=>{});
  let r!:ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async()=>{r=ReactTestRenderer.create(<App/>);await new Promise<void>(resolve=>setImmediate(resolve));});
  const button=(label:string)=>r.root.findAllByProps({accessibilityLabel:label}).find(n=>typeof n.props.onPress==='function')!;
  const press=async(label:string)=>ReactTestRenderer.act(async()=>button(label).props.onPress());
  try {
    await press('媒体库');
    await ReactTestRenderer.act(()=>{button('导入文件夹').props.onPress();});
    await press('设置');await press('媒体记录');await press('清空媒体记录（保留视频）');
    expect(alert.mock.calls.at(-1)?.[1]).toContain('不创建备份');
    expect(await AsyncStorage.getItem('@orvex/library/v1')).toBe(original);
    const cancel=alert.mock.calls.at(-1)?.[2]?.find(a=>a.style==='cancel');
    await ReactTestRenderer.act(()=>cancel?.onPress?.());
    expect(await AsyncStorage.getItem('@orvex/library/v1')).toBe(original);
    await press('清空媒体记录（保留视频）');
    const confirm=alert.mock.calls.at(-1)?.[2]?.find(a=>a.style==='destructive');expect(confirm).toBeDefined();
    await ReactTestRenderer.act(async()=>{confirm!.onPress?.();await new Promise<void>(resolve=>setImmediate(resolve));});
    await ReactTestRenderer.act(async()=>{resolvePick({name:'Late old source',grant:'opaque-old'});await new Promise<void>(resolve=>setImmediate(resolve));});
    expect(JSON.parse((await AsyncStorage.getItem('@orvex/library/v1'))!).media).toEqual([]);
    expect(JSON.parse((await AsyncStorage.getItem('@orvex/library/v1'))!).history).toEqual([]);
    expect(JSON.parse((await AsyncStorage.getItem('@orvex/folders/v1'))!).roots).toEqual([]);
    expect(await AsyncStorage.getItem('@orvex/folders/v1.backup')).toBeNull();
    expect(await AsyncStorage.getItem('@orvex/settings/untouched-reset-proof')).toBe('keep');
    expect(JSON.stringify(r.toJSON())).toContain('所有视频文件与其他设置均保留');
  } finally {alert.mockRestore();await ReactTestRenderer.act(()=>r.unmount());}
});


test('reference picker reuses folder canonical id and history; grants stay private and survive remount', async () => {
  await AsyncStorage.setItem('@orvex/settings/mini-player/v1', 'false');
  const id = '00000000-0000-4000-8000-000000000701';
  const canonicalIdentity = 'v1:document:00000000-0000-4000-8000-000000000799:701';
  await AsyncStorage.setItem('@orvex/folders/v1', JSON.stringify({schemaVersion: 1, roots: [folderRoot], entries: [
    {id, rootId: folderRoot.id, path: 'Show.mkv', directory: false, identity: '00000000-0000-4000-8000-000000000799:701', size: 42, modifiedAtMs: 1, available: true},
  ]}));
  await AsyncStorage.setItem('@orvex/library/v1', JSON.stringify({schemaVersion: 1, media: [{id, relativePath: `Folders/${folderRoot.id}/${id}`, sourceKind: 'folder', folderRootId: folderRoot.id, folderPath: 'Show.mkv', name: 'Show.mkv', importedAtMs: 1}], history: [{mediaId: id, positionMs: 42000, durationMs: 120000, updatedAtMs: 2}]}));
  jest.mocked(folderAccess.list).mockResolvedValue([{name: 'Show.mkv', directory: false, canonicalIdentity, size: 42, modifiedAtMs: 1}]);
  jest.mocked(folderAccess.pickFileReference).mockResolvedValue({name: 'Show.mkv', grant: 'private-file-bookmark', canonicalIdentity});
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  const tick = () => new Promise<void>(resolve => setTimeout(resolve, 10));
  await ReactTestRenderer.act(async () => {renderer = ReactTestRenderer.create(<App />); await tick();});
  const press = async (label: string) => {await ReactTestRenderer.act(async () => {
    renderer.root.findAllByProps({accessibilityLabel: label}).find(row => row.props.onPress)!.props.onPress(); await tick();
  });};
  await press('媒体库'); await press('导入视频');
  expect(renderer.root.findAllByProps({testID: 'mock-orvex-vlc-player'})).toHaveLength(0);
  expect(renderer.root.findByProps({testID: 'library-page-title'}).props.children).toBe('媒体库');
  await press('播放 Show.mkv');
  const player = () => renderer.root.findByProps({testID: 'mock-orvex-vlc-player'});
  expect(player().props.sourceMediaId).toBe(id);
  expect(player().props.startPositionMs).toBe(42000);
  expect(renderer.root.findByProps({testID: 'media-import-toast'}).props.accessibilityLabel).toBe('已添加 0 个视频。1 个已导入，不会重复导入');
  expect(player().props.sourceFileGrant).toBe('private-file-bookmark');
  const raw = (await AsyncStorage.getItem('@orvex/library/v1'))!;
  const saved = JSON.parse(raw);
  expect(saved.media).toHaveLength(1); expect(saved.history[0].mediaId).toBe(id);
  expect(raw).not.toContain('private-file-bookmark');
  const source = saved.catalogSources.find((row: {kind: string}) => row.kind === 'reference');
  expect(source.mediaId).toBe(id);
  await ReactTestRenderer.act(async () => {player().props.onPlaybackEvent({type: 'portraitActionRequested', controlType: 'portraitNavigation', controlValue: 'close', sessionId: player().props.sessionId, generation: '1'}); await tick();});
  await press('导入视频');
  expect(renderer.root.findAllByProps({testID: 'mock-orvex-vlc-player'})).toHaveLength(0);
  expect(JSON.parse((await AsyncStorage.getItem('@orvex/library/v1'))!).catalogSources.filter((row: {kind: string}) => row.kind === 'reference')).toHaveLength(1);
  await ReactTestRenderer.act(async () => {renderer.unmount();});
  await ReactTestRenderer.act(async () => {renderer = ReactTestRenderer.create(<App />); await tick();});
  expect(JSON.parse((await AsyncStorage.getItem('@orvex/library/v1'))!).media).toHaveLength(1);
  await ReactTestRenderer.act(async () => {renderer.unmount();});
});

test('reference-first folder scan aliases entry id, directory play and queue keep original history', async () => {
  const id = '00000000-0000-4000-8000-000000000711';
  const sourceId = '00000000-0000-4000-8000-000000000712';
  const canonicalIdentity = 'v1:document:volume-test:711';
  await AsyncStorage.setItem('@orvex/library/v1', JSON.stringify({schemaVersion: 1,
    media: [{id, relativePath: `References/${id}`, sourceKind: 'reference', referenceSourceId: sourceId, name: 'Show.mkv', importedAtMs: 1}],
    history: [{mediaId: id, positionMs: 33000, durationMs: 120000, updatedAtMs: 2}],
    catalogSources: [{kind: 'reference', sourceId, mediaId: id, canonicalIdentity}]}));
  await AsyncStorage.setItem('@orvex/file-reference-grants/v1', JSON.stringify({schemaVersion: 1, grants: {[sourceId]: {grant: 'single-bookmark', canonicalIdentity}}}));
  jest.mocked(folderAccess.pick).mockResolvedValue(folderRoot);
  jest.mocked(folderAccess.list).mockResolvedValue([{name: 'Show.mkv', directory: false, canonicalIdentity, identity: 'legacy:711', size: 42, modifiedAtMs: 1}]);
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  const tick = () => new Promise<void>(resolve => setTimeout(resolve, 10));
  await ReactTestRenderer.act(async () => {renderer = ReactTestRenderer.create(<App />); await tick();});
  const press = async (label: string) => {await ReactTestRenderer.act(async () => {
    renderer.root.findAllByProps({accessibilityLabel: label}).find(row => row.props.onPress)!.props.onPress(); await tick();
  });};
  await press('媒体库'); await press('导入文件夹');
  const saved = JSON.parse((await AsyncStorage.getItem('@orvex/library/v1'))!);
  const folders = JSON.parse((await AsyncStorage.getItem('@orvex/folders/v1'))!);
  expect(saved.media).toHaveLength(1); expect(saved.media[0].id).toBe(id);
  expect(folders.entries[0].id).not.toBe(id);
  expect(saved.catalogSources.find((row: {kind: string}) => row.kind === 'folder').mediaId).toBe(id);
  await chooseLibraryMenu(renderer, ['已授权文件夹', folderRoot.name, '浏览文件夹']); await press('播放 Show.mkv');
  const player = renderer.root.findByProps({testID: 'mock-orvex-vlc-player'});
  expect(player.props.sourceMediaId).toBe(id); expect(player.props.startPositionMs).toBe(33000);
  expect(player.props.sourceFileGrant).toBe('single-bookmark');
  await ReactTestRenderer.act(async () => {renderer.unmount();});
});

test('corrupt private grants do not hide or rewrite legacy library/history', async () => {
  const id = '00000000-0000-4000-8000-000000000721';
  const snapshot = {schemaVersion: 1, media: [{id, relativePath: `Imports/${id}/Old.mp4`, name: 'Old.mp4', importedAtMs: 1}], history: [{mediaId: id, positionMs: 12000, durationMs: 120000, updatedAtMs: 2}]};
  await AsyncStorage.setItem('@orvex/library/v1', JSON.stringify(snapshot));
  await AsyncStorage.setItem('@orvex/file-reference-grants/v1', 'corrupt');
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async () => {renderer = ReactTestRenderer.create(<App />); await new Promise<void>(resolve => setTimeout(resolve, 10));});
  expect(JSON.parse((await AsyncStorage.getItem('@orvex/library/v1'))!)).toEqual(snapshot);
  expect(renderer.root.findAllByProps({accessibilityLabel: '继续播放'}).length).toBeGreaterThan(0);
  expect(await AsyncStorage.getItem('@orvex/file-reference-grants/v1')).toBe('corrupt');
  await ReactTestRenderer.act(async () => {renderer.unmount();});
});

test('library direct video picker keeps the library visible while waiting and after cancellation', async () => {
  let resolvePicker!: (result: null) => void;
  jest.mocked(folderAccess.pickFileReference).mockImplementationOnce(() => new Promise(resolve => {resolvePicker = resolve;}));
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async () => {renderer = ReactTestRenderer.create(<App />); await new Promise<void>(resolve => setImmediate(resolve));});
  try {
    const press = async (label: string) => {
      const row = renderer.root.findAllByProps({accessibilityLabel: label}).find(node => typeof node.props.onPress === 'function')!;
      await ReactTestRenderer.act(() => {row.props.onPress();});
    };
    await press('媒体库');
    const before = await AsyncStorage.getItem('@orvex/library/v1');
    await press('导入视频');
    await press('导入视频');
    expect(folderAccess.pickFileReference).toHaveBeenCalledTimes(1);
    expect(folderAccess.pick).not.toHaveBeenCalled();
    expect(renderer.root.findByType(NativeSystemTabs).props.barHidden).toBe(false);
    expect(renderer.root.findAllByProps({testID: 'mock-orvex-vlc-player'})).toHaveLength(0);
    await ReactTestRenderer.act(async () => resolvePicker(null));
    expect(renderer.root.findByProps({testID: 'library-page-title'}).props.children).toBe('媒体库');
    expect(renderer.root.findByType(NativeSystemTabs).props.barHidden).toBe(false);
    expect(renderer.root.findAllByProps({testID: 'mock-orvex-vlc-player'})).toHaveLength(0);
    expect(renderer.root.findAllByProps({testID: 'media-import-toast'})).toHaveLength(0);
    expect(await AsyncStorage.getItem('@orvex/library/v1')).toBe(before);
    expect(await AsyncStorage.getItem('@orvex/file-reference-grants/v1')).toBeNull();
    await press('导入视频');
    expect(folderAccess.pickFileReference).toHaveBeenCalledTimes(2);
  } finally {await ReactTestRenderer.act(() => renderer.unmount());}
});

test('a late direct picker result cannot interrupt a newer playback request', async () => {
  const existing = {id: '00000000-0000-4000-8000-000000000755', name: 'Newer playback.mkv',
    relativePath: 'Imports/00000000-0000-4000-8000-000000000755/Newer playback.mkv', importedAtMs: 1};
  const original = JSON.stringify({schemaVersion: 1, media: [existing], history: []});
  await AsyncStorage.setItem('@orvex/library/v1', original);
  let resolvePicker!: (result: {name: string; grant: string}) => void;
  jest.mocked(folderAccess.pickFileReference).mockImplementationOnce(() => new Promise(resolve => {resolvePicker = resolve;}));
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async () => {renderer = ReactTestRenderer.create(<App />); await new Promise<void>(resolve => setImmediate(resolve));});
  try {
    const press = async (label: string) => {
      const row = renderer.root.findAllByProps({accessibilityLabel: label}).find(node => typeof node.props.onPress === 'function')!;
      await ReactTestRenderer.act(() => {row.props.onPress();});
    };
    await press('媒体库');
    await press('导入视频');
    await press('播放 Newer playback.mkv');
    const player = () => renderer.root.findByProps({testID: 'mock-orvex-vlc-player'}).props;
    const sessionId = player().sessionId;
    await ReactTestRenderer.act(async () => resolvePicker({name: 'Superseded.mkv', grant: 'test-superseded-bookmark'}));
    expect(player().sourceMediaId).toBe(existing.id);
    expect(player().sessionId).toBe(sessionId);
    expect(await AsyncStorage.getItem('@orvex/library/v1')).toBe(original);
  } finally {await ReactTestRenderer.act(() => renderer.unmount());}
});

test('folder import reports committed new and existing videos, not folders, text or missing old videos', async () => {
  jest.mocked(folderAccess.pick).mockResolvedValue(folderRoot);
  const video = (name: string) => ({name, directory: false, identity: `sample:${name}`, size: 42, modifiedAtMs: 1});
  let scanRound = 0;
  jest.mocked(folderAccess.list).mockImplementation(async (_handle, path) => {
    if (path !== '') return [];
    return [{name: 'Nested', directory: true, size: 0, modifiedAtMs: 0}, video('Old.mp4'), video('notes.txt'),
      scanRound === 0 ? video('Removed.mkv') : video('New.mkv')];
  });
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async () => {renderer = ReactTestRenderer.create(<App />); await new Promise<void>(resolve => setImmediate(resolve));});
  try {
    const press = async (label: string) => {
      const row = renderer.root.findAllByProps({accessibilityLabel: label}).find(node => typeof node.props.onPress === 'function')!;
      await ReactTestRenderer.act(async () => {await row.props.onPress();});
    };
    const toast = () => renderer.root.findByProps({testID: 'media-import-toast'}).props.accessibilityLabel;
    await press('媒体库');
    await press('导入文件夹');
    expect(toast()).toBe('已添加 2 个视频');
    scanRound = 1;
    await press('导入文件夹');
    expect(toast()).toBe('已添加 1 个视频。1 个已导入，不会重复导入');
    const savedFolders = JSON.parse((await AsyncStorage.getItem('@orvex/folders/v1')) ?? '{}');
    expect(savedFolders.entries.some((entry: {path: string}) => entry.path === 'Removed.mkv')).toBe(false);
    expect(savedFolders.entries.some((entry: {path: string}) => entry.path === 'New.mkv')).toBe(true);
    const savedLibrary = JSON.parse((await AsyncStorage.getItem('@orvex/library/v1')) ?? '{}');
    expect(savedLibrary.media.some((item: {name: string}) => item.name === 'Removed.mkv')).toBe(false);
    expect(savedLibrary.media.some((item: {name: string}) => item.name === 'New.mkv')).toBe(true);
  } finally {await ReactTestRenderer.act(() => renderer.unmount());}
});

test('a folder selection with a failed scan does not present a success toast', async () => {
  jest.mocked(folderAccess.pick).mockResolvedValue(folderRoot);
  jest.mocked(folderAccess.list).mockRejectedValue(new Error('Provider unavailable'));
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async () => {renderer = ReactTestRenderer.create(<App />); await new Promise<void>(resolve => setImmediate(resolve));});
  try {
    const press = async (label: string) => {
      const row = renderer.root.findAllByProps({accessibilityLabel: label}).find(node => typeof node.props.onPress === 'function')!;
      await ReactTestRenderer.act(async () => {await row.props.onPress();});
    };
    await press('媒体库');
    await press('导入文件夹');
    expect(renderer.root.findAllByProps({testID: 'media-import-toast'})).toHaveLength(0);
    expect(renderer.root.findAllByProps({children: '扫描完成，但 1 个目录读取失败。'})).not.toHaveLength(0);
  } finally {await ReactTestRenderer.act(() => renderer.unmount());}
});

test('library Works groups unmatched Conan episodes with a generic cover while Files keeps individual video cards', async () => {
  const files = ['0615', '0614'].map((episode, index) => {
    const id = `00000000-0000-4000-8000-00000000882${index}`;
    const name = `[Fabre–RAW] Detective Conan ${episode} [NetflixJP] [1080p].mkv`;
    return {id, name, relativePath: `Imports/${id}/${name}`, importedAtMs: index + 1};
  });
  await AsyncStorage.setItem('@orvex/library/v1', JSON.stringify({schemaVersion: 1, media: files, history: []}));
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async () => {renderer = ReactTestRenderer.create(<App />); await new Promise<void>(resolve => setImmediate(resolve));});
  try {
    const buttons = (label: string) => renderer.root.findAllByProps({accessibilityLabel: label})
      .filter(node => typeof node.props.onPress === 'function');
    const press = async (label: string) => {
      expect(buttons(label).length).toBeGreaterThan(0);
      await ReactTestRenderer.act(() => {buttons(label)[0].props.onPress();});
    };
    await press('媒体库');
    const placeholder = () => renderer.root.findAllByProps({testID: 'library-default-work-cover'});
    expect(placeholder()).toHaveLength(0);
    expect(files.every(file => buttons(`播放 ${file.name}`).length > 0)).toBe(true);
    await chooseLibraryMenu(renderer, ['浏览方式', '作品']);
    expect(renderer.root.findAllByProps({children: '2 集 · 未匹配'}).length).toBeGreaterThan(0);
    expect(placeholder().length).toBeGreaterThan(0);
    expect(files.every(file => buttons(`播放 ${file.name}`).length === 0)).toBe(true);
    await chooseLibraryMenu(renderer, ['显示方式', '紧凑列表']);
    expect(placeholder().length).toBeGreaterThan(0);
    await press('打开作品 Detective Conan');
    expect(renderer.root.findAllByProps({testID: 'work-episode-detail'}).length).toBeGreaterThan(0);
    const detail = renderer.root.findAllByType(NativeEdgeBackView).find(node => node.props.testID === 'work-detail-edge-host')!;
    expect(detail.findAllByProps({testID: 'library-default-work-cover'})).toHaveLength(0);
    // Works cover stays mounted only in the now-inert real previous page.
    expect(placeholder().length).toBeGreaterThan(0);
    expect(renderer.root.findByProps({testID: 'tab-root-edge-backdrop'}).props.pointerEvents).toBe('none');
    expect(files.every(file => buttons(`播放 ${file.name}`).length > 0)).toBe(true);
    await press(`播放 ${files[0].name}`);
    expect(renderer.root.findByProps({testID: 'mock-orvex-vlc-player'}).props.sourceMediaId).toBe(files[0].id);
    expect(JSON.parse((await AsyncStorage.getItem('@orvex/library/v1'))!).media.map((file: {id: string}) => file.id)).toEqual(files.map(file => file.id));
  } finally {await ReactTestRenderer.act(() => renderer.unmount());}
});


test('Library Files shows distinct matched episodes with native frames in grid and list, Works keeps poster', async () => {
  const files = [1, 2].map(episode => ({id: `00000000-0000-4000-8000-00000000080${episode}`, name: `Frieren S01E0${episode}.mkv`, relativePath: `Imports/00000000-0000-4000-8000-00000000080${episode}/Frieren.mkv`, importedAtMs: episode}));
  const subject = {id: 888, type: 2, name: 'Frieren', nameCn: '葬送的芙莉莲', platform: 'TV', summary: '', date: '2023-01-01', totalEpisodes: 28, score: 8, rank: null, aliases: [], posterUrl: 'https://lain.bgm.tv/pic/cover.jpg'};
  await AsyncStorage.setItem('@orvex/library/v1', JSON.stringify({schemaVersion: 1, media: files, history: []}));
  await AsyncStorage.setItem('@orvex/metadata/anime/v1', JSON.stringify({schemaVersion: 1, automatic: false, queryCache: {}, records: Object.fromEntries(files.map(item => [item.id, {mediaId: item.id, query: 'Frieren', status: 'matched', manual: true, updatedAtMs: 1, subject, candidates: []}]))}));
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async () => {renderer = ReactTestRenderer.create(<App />); await new Promise<void>(resolve => setImmediate(resolve));});
  await ReactTestRenderer.act(() => renderer.root.findByProps({testID: 'tab-library'}).props.onPress());
  for (const mode of ['grid', 'list']) {
    const scope = renderer.root.findByProps({testID: `library-media-${mode}`});
    const covers = scope.findAllByType(MediaCover);
    expect(covers).toHaveLength(2);
    expect(new Set(covers.map(cover => cover.props.media.id))).toEqual(new Set(files.map(item => item.id)));
    for (const cover of covers) {expect(cover.props.posterUri).toBeUndefined(); expect(cover.props.defaultWorkCover).toBeFalsy();}
    for (const episode of [1, 2]) expect(scope.findAll(node => node.props.children === `葬送的芙莉莲 · 第 ${episode} 集`).length).toBeGreaterThan(0);
    if (mode === 'grid') await chooseLibraryMenu(renderer, ['显示方式', '紧凑列表']);
  }
  await chooseLibraryMenu(renderer, ['浏览方式', '作品']);
  const works = renderer.root.findByProps({testID: 'library-work-list'});
  expect(works.findAllByType(MediaCover)[0].props.posterUri).toBe(subject.posterUrl);
  await ReactTestRenderer.act(async () => {renderer.unmount();});
});


test('library ellipsis consolidates controls without changing search or import entry; folder browser closes independently', async () => {
  const id = '00000000-0000-4000-8000-000000007701';
  const media = {id, name: 'Options proof.mkv', relativePath: `Imports/${id}/Options proof.mkv`, importedAtMs: 1};
  await AsyncStorage.setItem('@orvex/library/v1', JSON.stringify({schemaVersion: 1, media: [media], history: []}));
  await AsyncStorage.setItem('@orvex/folders/v1', JSON.stringify({schemaVersion: 1, roots: [folderRoot], entries: []}));
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  const press = async (label: string) => {
    const button = renderer.root.findAllByProps({accessibilityLabel: label}).find(node => typeof node.props.onPress === 'function');
    expect(button).toBeDefined();
    await ReactTestRenderer.act(async () => {button!.props.onPress(); await new Promise<void>(resolve => setImmediate(resolve));});
  };
  await ReactTestRenderer.act(async () => {renderer = ReactTestRenderer.create(<App />); await new Promise<void>(resolve => setImmediate(resolve));});
  try {
    await press('媒体库');
    const searchRow = renderer.root.findByProps({testID: 'library-search-options-row'});
    expect(searchRow.findAllByProps({accessibilityLabel: '搜索作品或文件名'}).length).toBeGreaterThan(0);
    expect(searchRow.findAllByProps({accessibilityLabel: '媒体库选项'}).length).toBeGreaterThan(0);
    const searchField = searchRow.findByProps({testID: 'library-search-field'});
    const optionsSize = () => StyleSheet.flatten(searchRow.findAllByProps({testID: 'library-options-trigger'})
      .find(node => typeof node.props.style !== 'function' && node.props.style != null)!.props.style).height;
    expect(optionsSize()).toBe(48);
    await ReactTestRenderer.act(() => {
      searchField.props.onLayout({nativeEvent: {layout: {height: 56}}});
    });
    expect(optionsSize()).toBe(56);
    expect(renderer.root.findAllByProps({testID: 'library-import-menu'}).length).toBeGreaterThan(0);
    expect(renderer.root.findAllByProps({testID: 'library-active-folder-browser'})).toHaveLength(0);
    for (const oldControl of ['library-view-toggle', 'library-work-view-toggle']) expect(renderer.root.findAllByProps({testID: oldControl})).toHaveLength(0);
    await ReactTestRenderer.act(() => renderer.root.findByProps({accessibilityLabel: '搜索作品或文件名'}).props.onChangeText('not present'));
    expect(renderer.root.findAllByProps({accessibilityLabel: '播放 Options proof.mkv'})).toHaveLength(0);
    await press('清空搜索');
    expect(renderer.root.findAllByProps({accessibilityLabel: '播放 Options proof.mkv'}).length).toBeGreaterThan(0);
    await chooseLibraryMenu(renderer, ['浏览方式', '作品']);
    await chooseLibraryMenu(renderer, ['显示方式', '紧凑列表']);
    await chooseLibraryMenu(renderer, ['仅看未播放']);
    await chooseLibraryMenu(renderer, ['排序', '名称']);
    await chooseLibraryMenu(renderer, ['排序', '降序']);
    await press('首页'); await press('媒体库');
    expect(await chooseLibraryMenu(renderer, ['浏览方式'])).toContain('✓ 作品');
    expect(await chooseLibraryMenu(renderer, ['显示方式'])).toContain('✓ 紧凑列表');
    expect(await chooseLibraryMenu(renderer, [])).toContain('✓ 仅看未播放');
    expect(await chooseLibraryMenu(renderer, ['排序'])).toEqual(expect.arrayContaining(['✓ 名称', '✓ 降序']));
    await chooseLibraryMenu(renderer, ['已授权文件夹', folderRoot.name, '浏览文件夹']);
    expect(renderer.root.findAllByProps({testID: 'library-active-folder-browser'}).length).toBeGreaterThan(0);
    await press('关闭文件夹浏览');
    expect(renderer.root.findAllByProps({testID: 'library-active-folder-browser'})).toHaveLength(0);
    expect(await chooseLibraryMenu(renderer, ['浏览方式'])).toContain('✓ 作品');
    await press('导入视频'); expect(folderAccess.pickFileReference).toHaveBeenCalledTimes(1);
    await press('导入文件夹'); expect(folderAccess.pick).toHaveBeenCalledTimes(1);
    expect(await AsyncStorage.getItem('@orvex/settings/library-sort/v1')).toBe('name:desc');
    await ReactTestRenderer.act(async () => {renderer.unmount(); renderer = ReactTestRenderer.create(<App />); await new Promise<void>(resolve => setImmediate(resolve));});
    await press('媒体库');
    expect(await chooseLibraryMenu(renderer, ['排序'])).toEqual(expect.arrayContaining(['✓ 名称', '✓ 降序']));
  } finally {await ReactTestRenderer.act(() => renderer.unmount());}
});

test('landscape picker offers only the current work on a queue-less resume, then guards selection', async () => {
  const files = ['Show S01E01.mkv', 'Show S01E02.mkv', 'Different S01E01.mkv'].map((name, index) => {
    const id = `00000000-0000-4000-8000-00000000992${index}`;
    return {id, name, relativePath: `Imports/${id}/${name}`, importedAtMs: index + 1};
  });
  await AsyncStorage.setItem('@orvex/library/v1', JSON.stringify({schemaVersion: 1, media: files,
    history: [{mediaId: files[0].id, positionMs: 12000, durationMs: 90000, updatedAtMs: Date.now()}]}));
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async () => {renderer = ReactTestRenderer.create(<App />); await new Promise<void>(resolve => setImmediate(resolve));});
  try {
    const resume = renderer.root.findAllByProps({accessibilityLabel: '继续播放'}).find(node => typeof node.props.onPress === 'function');
    expect(resume).toBeDefined();
    await ReactTestRenderer.act(() => resume!.props.onPress());
    const player = () => renderer.root.findByProps({testID: 'mock-orvex-vlc-player'});
    const sessionId = player().props.sessionId;
    const queue = JSON.parse(player().props.episodeQueueJson);
    expect(queue.currentIndex).toBe(0);
    expect(queue.items.map((item: {mediaId: string}) => item.mediaId)).toEqual(files.slice(0, 2).map(item => item.id));
    expect(queue.items[1]).toMatchObject({title: 'Show', episodeLabel: '第 1 季 · 第 2 集'});
    const event = {sessionId, generation: '1', mediaId: files[0].id, positionMs: 12000, durationMs: 90000};
    await ReactTestRenderer.act(() => player().props.onPlaybackEvent({...event, type: 'playing', isPlaying: true}));
    for (const controlValue of ['0', '99']) {
      await ReactTestRenderer.act(() => player().props.onPlaybackEvent({...event, type: 'episodeSelected', controlType: 'episodeSelection', controlValue}));
      expect(player().props.sessionId).toBe(sessionId);
    }
    await ReactTestRenderer.act(() => player().props.onPlaybackEvent({...event, type: 'episodeSelected', controlType: 'episodeSelection', controlValue: '1'}));
    expect(player().props.sourceMediaId).toBe(files[1].id);
    expect(player().props.sessionId).not.toBe(sessionId);
    expect(JSON.parse(player().props.episodeQueueJson).items).toHaveLength(2);
    await ReactTestRenderer.act(() => player().props.onPlaybackEvent({...event, type: 'episodeSelected', controlType: 'episodeSelection', controlValue: '0'}));
    expect(player().props.sourceMediaId).toBe(files[1].id);
  } finally {await ReactTestRenderer.act(() => renderer.unmount());}
});


test('iPad settings uses NativeSettings with AI subtitles and hides floating bottom bar on detail push', async () => {
  const descriptor = Object.getOwnPropertyDescriptor(NativePlatform, 'isPad');
  Object.defineProperty(NativePlatform, 'isPad', {configurable: true, get: () => true});
  let renderer!: ReactTestRenderer.ReactTestRenderer;
  try {
    await ReactTestRenderer.act(async () => {renderer = ReactTestRenderer.create(<App/>); await new Promise<void>(resolve => setImmediate(resolve));});
    const settings = renderer.root.findAllByProps({accessibilityLabel: '设置'}).find(node => typeof node.props.onPress === 'function')!;
    await ReactTestRenderer.act(() => settings.props.onPress());
    const nativeSettings = renderer.root.findByProps({testID: 'native-settings'});
    const categories = JSON.parse(nativeSettings.props.modelJson) as Array<{id: string; title: string}>;
    expect(categories.some(cat => cat.id === 'aiSubtitles' && cat.title === 'AI 字幕')).toBe(true);
    expect(renderer.root.findByProps({testID: 'bottom-tab-bar'})).toBeTruthy();
    await ReactTestRenderer.act(() => {
      nativeSettings.props.onSettingsEvent({nativeEvent: {type: 'navigation', id: '', value: false, depth: 1}});
    });
    expect(renderer.root.findAllByProps({testID: 'bottom-tab-bar'})).toHaveLength(0);
    await ReactTestRenderer.act(() => {
      nativeSettings.props.onSettingsEvent({nativeEvent: {type: 'navigation', id: '', value: false, depth: 0}});
    });
    expect(renderer.root.findByProps({testID: 'bottom-tab-bar'})).toBeTruthy();
  } finally {
    if (renderer) await ReactTestRenderer.act(() => renderer.unmount());
    if (descriptor) Object.defineProperty(NativePlatform, 'isPad', descriptor); else delete (NativePlatform as unknown as {isPad?: boolean}).isPad;
  }
});

test('natural EOF is terminal despite late progress; replay creates a zero-start session and normal resume survives', async () => {
  const media = {id:'00000000-0000-4000-8000-000000009902',name:'EOF proof.mkv',relativePath:'Imports/00000000-0000-4000-8000-000000009902/EOF proof.mkv',importedAtMs:1};
  await AsyncStorage.setItem('@orvex/library/v1',JSON.stringify({schemaVersion:1,media:[media],history:[{mediaId:media.id,positionMs:59999,durationMs:60000,updatedAtMs:1}]}));
  await AsyncStorage.setItem('@orvex/settings/player-controls/v1',JSON.stringify({rate:1,fit:'full',reopen:'resume',autoNext:false,touchGestures:true}));
  await ReactTestRenderer.act(async()=>{Dimensions.set({window:{...initialTestWindow,width:393,height:852}});});
  let r!:ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async()=>{r=ReactTestRenderer.create(<App/>);await new Promise<void>(resolve=>setImmediate(resolve));});
  const press=async(label:string)=>{const n=r.root.findAllByProps({accessibilityLabel:label}).find(item=>typeof item.props.onPress==='function');expect(n).toBeDefined();await ReactTestRenderer.act(async()=>n!.props.onPress());};
  const player=()=>r.root.findByProps({testID:'mock-orvex-vlc-player'});
  const emit=async(event:object)=>ReactTestRenderer.act(async()=>player().props.onPlaybackEvent({sessionId:player().props.sessionId,generation:'1',mediaId:media.id,...event}));
  try {
    await press('媒体库');await press('播放 EOF proof.mkv');
    expect(player().props.startPositionMs).toBe(0); // legacy duration-1 checkpoint cannot trap reopen
    const first=player().props.sessionId;
    await emit({type:'opened',positionMs:0,durationMs:0});
    await emit({type:'playing',positionMs:30000,durationMs:60000,isPlaying:true});
    await emit({type:'ended',positionMs:59999,durationMs:0,isPlaying:false}); // duration not required
    await emit({type:'progress',positionMs:59999,durationMs:60000,isPlaying:false});
    await emit({type:'ended',positionMs:59999,durationMs:60000,isPlaying:false});
    expect(player().props.sessionId).toBe(first); // autoNext disabled, no surprise navigation
    await ReactTestRenderer.act(async()=>{await new Promise<void>(resolve=>setImmediate(resolve));});
    expect(JSON.parse((await AsyncStorage.getItem('@orvex/library/v1'))!).history[0]).toMatchObject({completed:true,positionMs:0,durationMs:60000});
    await emit({type:'controlRequested',controlType:'replay',controlValue:'',positionMs:0,durationMs:60000});
    expect(player().props.sessionId).not.toBe(first);expect(player().props.startPositionMs).toBe(0);
    await emit({type:'opened',positionMs:0,durationMs:0});
    await emit({type:'playing',positionMs:12345,durationMs:60000,isPlaying:true});
    await emit({type:'portraitActionRequested',controlType:'portraitNavigation',controlValue:'close',positionMs:12345,durationMs:60000});
    await press('播放 EOF proof.mkv');expect(player().props.startPositionMs).toBe(12345);
    await emit({type:'opened',positionMs:0,durationMs:0});
    await emit({type:'ended',positionMs:60000,durationMs:60000});
    await emit({type:'controlRequested',controlType:'replay',controlValue:'10000',positionMs:0,durationMs:60000});
    expect(player().props.startPositionMs).toBe(10000); // deliberate post-EOF seek preserved
  } finally {await ReactTestRenderer.act(()=>r.unmount());}
});

test('auto-next advances to the next episode even when playback started from Home continue watching', async () => {
  const files = [
    {id: '00000000-0000-4000-8000-000000009911', name: 'Continue Show S01E01.mkv', relativePath: 'Imports/00000000-0000-4000-8000-000000009911/Continue Show S01E01.mkv', importedAtMs: 1},
    {id: '00000000-0000-4000-8000-000000009912', name: 'Continue Show S01E02.mkv', relativePath: 'Imports/00000000-0000-4000-8000-000000009912/Continue Show S01E02.mkv', importedAtMs: 2},
  ];
  await AsyncStorage.setItem('@orvex/library/v1', JSON.stringify({
    schemaVersion: 1,
    media: files,
    history: [{mediaId: files[0].id, positionMs: 15000, durationMs: 90000, updatedAtMs: 10}],
  }));
  await AsyncStorage.setItem('@orvex/settings/player-controls/v1', JSON.stringify({
    rate: 1, fit: 'full', reopen: 'resume', autoNext: true, endMode: 'next', touchGestures: true,
  }));
  await ReactTestRenderer.act(async () => {Dimensions.set({window: {...initialTestWindow, width: 1024, height: 768}});});
  let r!: ReactTestRenderer.ReactTestRenderer;
  await ReactTestRenderer.act(async () => {r = ReactTestRenderer.create(<App />); await new Promise<void>(resolve => setImmediate(resolve));});
  const player = () => r.root.findByProps({testID: 'mock-orvex-vlc-player'});
  try {
    const resumeBtn = r.root.findAllByProps({accessibilityLabel: '继续播放'}).find(node => typeof node.props.onPress === 'function');
    expect(resumeBtn).toBeDefined();
    await ReactTestRenderer.act(async () => {resumeBtn!.props.onPress();});
    const firstSession = player().props.sessionId;
    expect(player().props.sourceMediaId).toBe(files[0].id);
    await ReactTestRenderer.act(async () => {
      player().props.onPlaybackEvent({
        sessionId: firstSession,
        generation: '1',
        mediaId: files[0].id,
        type: 'ended',
        positionMs: 90000,
        durationMs: 90000,
        isPlaying: false,
      });
    });
    expect(player().props.sourceMediaId).toBe(files[1].id);
    expect(player().props.sessionId).not.toBe(firstSession);
  } finally {await ReactTestRenderer.act(() => r.unmount());}
});

test.each([true, false])('mini player default-on exit preserves session, then closes safely (playing=%s)', async playing => {
  const NativeSettingsView = require('../specs/OrvexSettingsNativeComponent').default;
  const media = {id: '00000000-0000-4000-8000-000000004101', name: 'Mini session.mkv', relativePath: 'Imports/00000000-0000-4000-8000-000000004101/Mini session.mkv', importedAtMs: 1};
  await AsyncStorage.setItem('@orvex/library/v1', JSON.stringify({schemaVersion: 1, media: [media], history: []}));
  await ReactTestRenderer.act(async () => {Dimensions.set({window: {...initialTestWindow, width: 393, height: 852}});});
  let r!: ReactTestRenderer.ReactTestRenderer;
  const tick = () => new Promise<void>(resolve => setImmediate(resolve));
  await ReactTestRenderer.act(async () => {r = ReactTestRenderer.create(<App/>); await tick();});
  const press = async (label: string) => {const n = r.root.findAllByProps({accessibilityLabel: label}).find(x => typeof x.props.onPress === 'function'); expect(n).toBeDefined(); await ReactTestRenderer.act(async () => {n!.props.onPress(); await tick();});};
  const player = () => r.root.findByProps({testID: 'mock-orvex-vlc-player'});
  try {
    await press('媒体库'); await press('播放 Mini session.mkv');
    const session = player().props.sessionId;
    const emit = async (event: object) => ReactTestRenderer.act(async () => {player().props.onPlaybackEvent({sessionId: session, generation: '1', mediaId: media.id, ...event}); await tick();});
    await emit({type: 'opened', positionMs: 0, durationMs: 60000});
    await emit({type: playing ? 'playing' : 'paused', positionMs: 17000, durationMs: 60000, isPlaying: playing});
    const edge = r.root.findAllByType(NativeEdgeBackView).find(n => n.props.testID === 'player-edge-back-host')!;
    const source = r.root.findAllByType(ThumbnailVisibilityViewport).find(n => n.props.testID !== 'player-scroll-viewport')!;
    const destinationInset = source.props.rootBottomInset;
    // A generic/cancelled gesture cannot commit navigation; native validated close does.
    await ReactTestRenderer.act(() => edge.props.onBackRequest({nativeEvent: {routeToken: edge.props.routeToken, gestureId: 1}}));
    expect(player().props.playerVisible).toBe(true);
    await emit({type: 'fullscreenChanged', controlValue: 'true'});
    await emit({type: 'fullscreenChanged', controlValue: 'false'});
    expect(player().props.playerVisible).toBe(true);
    await emit({type: 'portraitActionRequested', controlType: 'portraitNavigation', controlValue: 'close', positionMs: 18000, durationMs: 60000});
    expect(player().props.sessionId).toBe(session);
    expect(player().props.playerVisible).toBe(false);
    expect(source.props.rootBottomInset).toBe(destinationInset);
    expect(JSON.parse(player().props.controlCommand)).toMatchObject({type: 'playPause', value: false});
    expect(r.root.findByProps({testID: 'mini-player-overlay'})).toBeTruthy();
    await press('首页');
    expect(r.root.findByProps({testID: 'mini-player-overlay'})).toBeTruthy();
    expect(r.root.findAllByProps({accessibilityLabel: '最小化播放器'})).toHaveLength(0);
    // Repeated native host visibility retains the same mounted player/session.
    for (let cycle = 0; cycle < 3; cycle++) {
      const hiddenHost = r.root.findAllByType(NativeEdgeBackView).find(n => n.props.testID === 'player-edge-back-host')!;
      expect(hiddenHost.props.glassVisible).toBe(false);
      expect(hiddenHost.props.pointerEvents).toBe('none');
      expect(hiddenHost.props.accessibilityElementsHidden).toBe(true);
      const expand = r.root.findAll(node => typeof node.props.accessibilityLabel === 'string' && node.props.accessibilityLabel.startsWith('展开播放器 ') && typeof node.props.onPress === 'function')[0];
      await ReactTestRenderer.act(async () => {expand.props.onPress(); await tick();});
      expect(player().props.sessionId).toBe(session);
      expect(player().props.playerVisible).toBe(true);
      const shownHost = r.root.findAllByType(NativeEdgeBackView).find(n => n.props.testID === 'player-edge-back-host')!;
      expect(shownHost.props.glassVisible).toBe(true);
      expect(shownHost.props.pointerEvents).toBe('auto');
      expect(shownHost.props.accessibilityElementsHidden).toBe(false);
      await emit({type: 'portraitActionRequested', controlType: 'portraitNavigation', controlValue: 'close', positionMs: 18000, durationMs: 60000});
      expect(player().props.sessionId).toBe(session);
    }
    const oldHandler = player().props.onPlaybackEvent;
    await press('关闭迷你播放器');
    expect(r.root.findAllByProps({testID: 'mini-player-overlay'})).toHaveLength(0);
    expect(r.root.findAllByProps({testID: 'mock-orvex-vlc-player'})).toHaveLength(0);
    await ReactTestRenderer.act(async () => {oldHandler({type: 'ended', sessionId: session, generation: '1', mediaId: media.id, positionMs: 60000, durationMs: 60000}); await tick();});
    expect(JSON.parse((await AsyncStorage.getItem('@orvex/library/v1'))!).history[0].positionMs).toBe(18000);
    await press('设置');
    const toggle = async (value: boolean) => ReactTestRenderer.act(async () => {r.root.findByType(NativeSettingsView).props.onSettingsEvent({nativeEvent: {type: 'toggle', id: 'miniPlayer', value}}); await tick();});
    await toggle(false); await toggle(true);
    expect(r.root.findAllByProps({testID: 'mini-player-overlay'})).toHaveLength(0); // no resurrection
    await press('媒体库'); await press('播放 Mini session.mkv');
    const nextSession = player().props.sessionId;
    await ReactTestRenderer.act(async () => {player().props.onPlaybackEvent({type: 'opened', sessionId: nextSession, generation: '1', mediaId: media.id, positionMs: 18000, durationMs: 60000}); await tick();});
    await ReactTestRenderer.act(async () => {player().props.onPlaybackEvent({type: 'portraitActionRequested', controlType: 'portraitNavigation', controlValue: 'close', sessionId: nextSession, generation: '1', mediaId: media.id}); await tick();});
    await press('设置'); await toggle(false);
    expect(r.root.findAllByProps({testID: 'mock-orvex-vlc-player'})).toHaveLength(0);
    expect(await AsyncStorage.getItem('@orvex/settings/mini-player/v1')).toBe('false');
  } finally {await ReactTestRenderer.act(() => r.unmount());}
});

test('unresolved mini preference cannot leave an invisible retained session', async () => {
  const media = {id: '00000000-0000-4000-8000-000000004102', name: 'Mini loading.mkv', relativePath: 'Imports/00000000-0000-4000-8000-000000004102/Mini loading.mkv', importedAtMs: 1};
  await AsyncStorage.setItem('@orvex/library/v1', JSON.stringify({schemaVersion: 1, media: [media], history: []}));
  const original = jest.mocked(AsyncStorage.getItem).getMockImplementation()!;
  let resolvePreference!: (value: string) => void;
  jest.mocked(AsyncStorage.getItem).mockImplementation(key => key === '@orvex/settings/mini-player/v1'
    ? new Promise(resolve => {resolvePreference = resolve;}) : original(key));
  let r!: ReactTestRenderer.ReactTestRenderer;
  const tick = () => new Promise<void>(resolve => setImmediate(resolve));
  try {
    await ReactTestRenderer.act(async () => {Dimensions.set({window: {...initialTestWindow, width: 393, height: 852}}); r = ReactTestRenderer.create(<App/>); await tick();});
    const press = async (label: string) => ReactTestRenderer.act(async () => {r.root.findAllByProps({accessibilityLabel: label}).find(n => typeof n.props.onPress === 'function')!.props.onPress(); await tick();});
    await press('媒体库'); await press('播放 Mini loading.mkv');
    const player = r.root.findByProps({testID: 'mock-orvex-vlc-player'});
    await ReactTestRenderer.act(async () => {player.props.onPlaybackEvent({type: 'portraitActionRequested', controlType: 'portraitNavigation', controlValue: 'close', sessionId: player.props.sessionId, generation: '1', mediaId: media.id}); await tick();});
    expect(r.root.findAllByProps({testID: 'mock-orvex-vlc-player'})).toHaveLength(0);
    await ReactTestRenderer.act(async () => {resolvePreference('false'); await tick();});
    expect(r.root.findAllByProps({testID: 'mini-player-overlay'})).toHaveLength(0);
  } finally {
    jest.mocked(AsyncStorage.getItem).mockImplementation(original);
    if (r) await ReactTestRenderer.act(() => r.unmount());
  }
});
