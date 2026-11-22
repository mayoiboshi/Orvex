import React from 'react';
import TestRenderer, {act} from 'react-test-renderer';
import {Text} from 'react-native';
import type {ImportedMedia} from '../media/libraryState';
import {AnimeMetadataSheet} from './AnimeMetadataSheet';
import type {AnimeSubject} from './animeModels';
import {MetadataSettingsControls} from './MetadataSettingsControls';
import {emptyAnimeMetadataState} from './animeModels';

jest.mock('react-native-safe-area-context', () => ({useSafeAreaInsets: () => ({top: 0, bottom: 0, left: 0, right: 0})}));
jest.mock('../native/OrvexGlassSurface', () => ({OrvexGlassSurface: () => null}));

const first: ImportedMedia = {id: '8fa2e557-9ff1-44c3-8c51-520f99ccfa3d', relativePath: 'Imports/a/Show - 01.mkv', name: 'Show - 01.mkv', importedAtMs: 1};
const second: ImportedMedia = {...first, id: '5268b1a8-7c2b-4052-a7a5-3c5ef806cc64', relativePath: 'Imports/b/Show - 02.mkv', name: 'Show - 02.mkv'};
const candidate: AnimeSubject = {id: 42, type: 2, name: 'Show', nameCn: '作品', summary: '', date: '2024-01-01', platform: 'TV', totalEpisodes: 12, score: null, rank: null, aliases: [], posterUrl: null};

describe('Bangumi metadata UI', () => {
  it('discloses grouped scope and confirms the selected candidate for all files', async () => {
    const controller = {
      searchSubjects: jest.fn(async () => [candidate]),
      getSubject: jest.fn(async () => candidate),
      confirmMany: jest.fn(async () => ({appliedCount: 2, preservedManualCount: 0})),
      ignoreMany: jest.fn(),
    };
    const close = jest.fn();
    let tree!: TestRenderer.ReactTestRenderer;
    await act(async () => {
      tree = TestRenderer.create(<AnimeMetadataSheet visible media={[first, second]} records={{}} controller={controller as never} dark={false} foreground="#111" secondary="#555" accent="#36C" onClose={close} />);
    });
    expect(tree.root.findAllByType(Text).some(node => String(node.props.children).includes('作用于这个分组内的文件'))).toBe(true);
    expect(tree.root.findAllByType(Text).some(node => String(node.props.children).includes('不上传视频、字幕或文件路径'))).toBe(true);
    await act(async () => { await tree.root.findByProps({accessibilityLabel: '搜索 Bangumi'}).props.onPress(); });
    await act(async () => { tree.root.findByProps({accessibilityLabel: '选择 作品'}).props.onPress(); });
    expect(controller.searchSubjects).toHaveBeenCalledWith('Show', expect.any(AbortSignal));
    expect(controller.getSubject).toHaveBeenCalledWith(42, expect.any(AbortSignal));
    expect(controller.confirmMany).toHaveBeenCalledWith([first.id, second.id], candidate);
    expect(close).not.toHaveBeenCalled();
    expect(tree.root.findAllByType(Text).some(node => String(node.props.children).includes('已将 2 个视频关联到此作品'))).toBe(true);
    act(() => tree.unmount());
  });

  it('wires automatic matching and retry settings to user actions', () => {
    const record = {mediaId: first.id, query: 'Show', status: 'failed' as const, updatedAtMs: 1, matcherVersion: 1, subject: null, candidates: [], manual: false};
    const snapshot = {state: {...emptyAnimeMetadataState(), records: {[first.id]: record}}, queueCount: 0, processingMediaId: null, storageWarning: null, actionError: null};
    const automatic = jest.fn();
    const retry = jest.fn();
    let tree!: TestRenderer.ReactTestRenderer;
    act(() => { tree = TestRenderer.create(<MetadataSettingsControls snapshot={snapshot} ready initializationError="" dark={false} foreground="#111" secondary="#555" accent="#36C" onAutomaticChange={automatic} onRetry={retry} onRetryInitialization={jest.fn()} />); });
    act(() => {
      tree.root.findByProps({accessibilityLabel: '自动匹配番剧'}).props.onValueChange(false);
      tree.root.findByProps({accessibilityLabel: '重试 1 项番剧匹配'}).props.onPress();
    });
    expect(automatic).toHaveBeenCalledWith(false);
    expect(retry).toHaveBeenCalledTimes(1);
    act(() => tree.unmount());
  });

  it('does not display an older title search after the user edits the query', async () => {
    let resolveSearch: ((value: AnimeSubject[]) => void) | undefined;
    const controller = {
      searchSubjects: jest.fn(() => new Promise<AnimeSubject[]>(resolve => { resolveSearch = resolve; })),
      getSubject: jest.fn(async () => candidate), confirmMany: jest.fn(), ignoreMany: jest.fn(),
    };
    let tree!: TestRenderer.ReactTestRenderer;
    await act(async () => {
      tree = TestRenderer.create(<AnimeMetadataSheet visible media={[first]} records={{}} controller={controller as never} dark={false} foreground="#111" secondary="#555" accent="#36C" onClose={jest.fn()} />);
    });
    await act(async () => { tree.root.findByProps({accessibilityLabel: '搜索 Bangumi'}).props.onPress(); });
    act(() => { tree.root.findByProps({accessibilityLabel: 'Bangumi 作品标题'}).props.onChangeText('Other title'); });
    await act(async () => { resolveSearch?.([candidate]); });
    expect(tree.root.findAllByProps({accessibilityLabel: '选择 作品'})).toHaveLength(0);
    act(() => tree.unmount());
  });

  it('keeps edited query and visible results when metadata records change underneath the sheet', async () => {
    const controller = {searchSubjects: jest.fn(async () => [candidate]), getSubject: jest.fn(async () => candidate), confirmMany: jest.fn(), ignoreMany: jest.fn()};
    const props = {visible: true, media: [first], records: {}, controller: controller as never, dark: false, foreground: '#111', secondary: '#555', accent: '#36C', onClose: jest.fn()};
    let tree!: TestRenderer.ReactTestRenderer;
    act(() => { tree = TestRenderer.create(<AnimeMetadataSheet {...props} />); });
    act(() => { tree.root.findByProps({accessibilityLabel: 'Bangumi 作品标题'}).props.onChangeText('Custom title'); });
    const updatedRecord = {mediaId: first.id, query: 'Show', status: 'needsReview' as const, updatedAtMs: 2, matcherVersion: 1, subject: null, candidates: [candidate], manual: false};
    act(() => { tree.update(<AnimeMetadataSheet {...props} records={{[first.id]: updatedRecord}} />); });
    expect(tree.root.findByProps({accessibilityLabel: 'Bangumi 作品标题'}).props.value).toBe('Custom title');
    expect(tree.root.findAllByProps({accessibilityLabel: '选择 作品'})).toHaveLength(0);
    act(() => tree.unmount());
  });

  it('resets loading on close and reopen without allowing the old query to affect a new request', async () => {
    const resolvers: Array<(value: AnimeSubject[]) => void> = [];
    const controller = {
      searchSubjects: jest.fn(() => new Promise<AnimeSubject[]>(resolve => { resolvers.push(resolve); })),
      getSubject: jest.fn(async () => candidate), confirmMany: jest.fn(), ignoreMany: jest.fn(),
    };
    const props = {media: [first], records: {}, controller: controller as never, dark: false, foreground: '#111', secondary: '#555', accent: '#36C', onClose: jest.fn()};
    let tree!: TestRenderer.ReactTestRenderer;
    act(() => { tree = TestRenderer.create(<AnimeMetadataSheet {...props} visible />); });
    act(() => { tree.root.findByProps({accessibilityLabel: '搜索 Bangumi'}).props.onPress(); });
    expect(tree.root.findByProps({accessibilityLabel: '正在读取 Bangumi 资料'})).toBeTruthy();
    act(() => { tree.update(<AnimeMetadataSheet {...props} visible={false} />); });
    act(() => { tree.update(<AnimeMetadataSheet {...props} visible />); });
    expect(tree.root.findAllByProps({accessibilityLabel: '正在读取 Bangumi 资料'})).toHaveLength(0);
    act(() => { tree.root.findByProps({accessibilityLabel: '搜索 Bangumi'}).props.onPress(); });
    expect(controller.searchSubjects).toHaveBeenCalledTimes(2);
    expect(tree.root.findByProps({accessibilityLabel: '正在读取 Bangumi 资料'})).toBeTruthy();
    await act(async () => { resolvers[0]([candidate]); });
    expect(tree.root.findAllByProps({accessibilityLabel: '选择 作品'})).toHaveLength(0);
    expect(tree.root.findByProps({accessibilityLabel: '正在读取 Bangumi 资料'})).toBeTruthy();
    await act(async () => { resolvers[1]([candidate]); });
    expect(tree.root.findByProps({accessibilityLabel: '选择 作品'})).toBeTruthy();
    expect(tree.root.findAllByProps({accessibilityLabel: '正在读取 Bangumi 资料'})).toHaveLength(0);
    act(() => tree.unmount());
  });

  it('supports loading more paginated Bangumi search results', async () => {
    const secondPageItem: AnimeSubject = {...candidate, id: 43, name: 'Conan Movie', nameCn: '柯南剧场版'};
    const thirdPageItem: AnimeSubject = {...candidate, id: 44, name: 'Conan Special', nameCn: '柯南特别篇'};
    const controller = {
      searchSubjects: jest.fn(),
      searchSubjectsPage: jest.fn(async (_query: string, page: {limit?: number; offset?: number}) => (
        page.offset === 0
          ? {total: 3, limit: 2, offset: 0, data: [candidate, secondPageItem]}
          : {total: 3, limit: 2, offset: 2, data: [secondPageItem, thirdPageItem]}
      )),
      getSubject: jest.fn(async () => thirdPageItem),
      confirmMany: jest.fn(),
      ignoreMany: jest.fn(),
    };
    let tree!: TestRenderer.ReactTestRenderer;
    await act(async () => {
      tree = TestRenderer.create(<AnimeMetadataSheet visible media={[first]} records={{}} controller={controller as never} dark={false} foreground="#111" secondary="#555" accent="#36C" onClose={jest.fn()} />);
    });
    await act(async () => { await tree.root.findByProps({accessibilityLabel: '搜索 Bangumi'}).props.onPress(); });
    const loadMoreButton = () => tree.root.findAllByProps({accessibilityLabel: '加载更多搜索结果'}).find(node => typeof node.props.onPress === 'function');
    expect(loadMoreButton()).toBeDefined();
    await act(async () => { await loadMoreButton()!.props.onPress(); });
    expect(controller.searchSubjectsPage).toHaveBeenLastCalledWith('Show', {limit: 20, offset: 2}, expect.any(AbortSignal));
    expect(tree.root.findAllByProps({accessibilityLabel: '选择 柯南特别篇'}).length).toBeGreaterThan(0);
    expect(tree.root.findAllByProps({accessibilityLabel: '选择 柯南剧场版'}).some(node => typeof node.props.onPress === 'function')).toBe(true);
    expect(tree.root.findAllByProps({accessibilityLabel: '加载更多搜索结果'})).toHaveLength(0);
    act(() => tree.unmount());
  });
});
