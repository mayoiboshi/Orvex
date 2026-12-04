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
    expect(tree.root.findByProps({testID: 'metadata-action-toast'})).toBeTruthy();
    expect(tree.root.findAllByType(Text).some(node => String(node.props.children).includes('已关联：作品'))).toBe(true);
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

  it('pages Bangumi search results at 3 items per page and keeps subject ID lookup in the top search area', async () => {
    const item2: AnimeSubject = {...candidate, id: 43, name: 'Conan Movie 2', nameCn: '柯南剧场版 2'};
    const item3: AnimeSubject = {...candidate, id: 44, name: 'Conan Movie 3', nameCn: '柯南剧场版 3'};
    const item4: AnimeSubject = {...candidate, id: 45, name: 'Conan Special 4', nameCn: '柯南特别篇 4'};
    const controller = {
      searchSubjects: jest.fn(),
      searchSubjectsPage: jest.fn(async (_query: string, page: {limit?: number; offset?: number}) => (
        page.offset === 0
          ? {total: 4, limit: 3, offset: 0, data: [candidate, item2, item3]}
          : {total: 4, limit: 3, offset: 3, data: [item4]}
      )),
      getSubject: jest.fn(async () => item4),
      confirmMany: jest.fn(async () => ({appliedCount: 1, preservedManualCount: 0})),
      ignoreMany: jest.fn(),
    };
    let tree!: TestRenderer.ReactTestRenderer;
    await act(async () => {
      tree = TestRenderer.create(<AnimeMetadataSheet visible media={[first]} records={{}} controller={controller as never} dark={false} foreground="#111" secondary="#555" accent="#36C" onClose={jest.fn()} />);
    });
    const labelsInOrder = tree.root.findAll(node => typeof node.props.accessibilityLabel === 'string')
      .map(node => node.props.accessibilityLabel as string);
    expect(labelsInOrder.indexOf('Bangumi subject ID')).toBeLessThan(labelsInOrder.indexOf('正在读取 Bangumi 资料') === -1 ? labelsInOrder.indexOf('取消关联 / 忽略自动匹配') : labelsInOrder.length);
    await act(async () => { await tree.root.findByProps({accessibilityLabel: '搜索 Bangumi'}).props.onPress(); });
    expect(controller.searchSubjectsPage).toHaveBeenNthCalledWith(1, 'Show', {limit: 3, offset: 0}, expect.any(AbortSignal));
    expect(tree.root.findAllByProps({accessibilityLabel: '选择 作品'}).length).toBeGreaterThan(0);
    expect(tree.root.findAllByProps({accessibilityLabel: '选择 柯南剧场版 3'}).length).toBeGreaterThan(0);
    expect(tree.root.findAllByProps({accessibilityLabel: '选择 柯南特别篇 4'})).toHaveLength(0);

    const nextPageButton = () => tree.root.findAllByProps({accessibilityLabel: '下一页搜索结果'}).find(node => typeof node.props.onPress === 'function');
    const prevPageButton = () => tree.root.findAllByProps({accessibilityLabel: '上一页搜索结果'}).find(node => typeof node.props.onPress === 'function');
    expect(nextPageButton()?.props.disabled).toBe(false);
    expect(prevPageButton()?.props.disabled).toBe(true);

    await act(async () => { await nextPageButton()!.props.onPress(); });
    expect(controller.searchSubjectsPage).toHaveBeenNthCalledWith(2, 'Show', {limit: 3, offset: 3}, expect.any(AbortSignal));
    expect(tree.root.findAllByProps({accessibilityLabel: '选择 柯南特别篇 4'}).length).toBeGreaterThan(0);
    expect(tree.root.findAllByProps({accessibilityLabel: '选择 作品'})).toHaveLength(0);
    expect(nextPageButton()?.props.disabled).toBe(true);
    expect(prevPageButton()?.props.disabled).toBe(false);

    // Going back to page 1 uses cached page without re-fetching
    await act(async () => { await prevPageButton()!.props.onPress(); });
    expect(controller.searchSubjectsPage).toHaveBeenCalledTimes(2);
    expect(tree.root.findAllByProps({accessibilityLabel: '选择 作品'}).length).toBeGreaterThan(0);

    // Direct subject ID lookup from top section works immediately
    const postSearchLabels = tree.root.findAll(node => typeof node.props.accessibilityLabel === 'string')
      .map(node => node.props.accessibilityLabel as string);
    expect(postSearchLabels.indexOf('Bangumi subject ID')).toBeLessThan(postSearchLabels.indexOf('选择 作品'));
    act(() => { tree.root.findByProps({accessibilityLabel: 'Bangumi subject ID'}).props.onChangeText('45'); });
    await act(async () => { await tree.root.findByProps({accessibilityLabel: '读取 subject ID'}).props.onPress(); });
    expect(controller.getSubject).toHaveBeenCalledWith(45, expect.any(AbortSignal));
    expect(controller.confirmMany).toHaveBeenCalledWith([first.id], item4);
    act(() => tree.unmount());
  });

  it('chunks cached search responses exceeding 3 items into 3-per-page slices', async () => {
    const items: AnimeSubject[] = [1, 2, 3, 4, 5, 6].map(index => ({
      ...candidate,
      id: 100 + index,
      name: `Show ${index}`,
      nameCn: `动画 ${index}`,
    }));
    const controller = {
      searchSubjects: jest.fn(),
      searchSubjectsPage: jest.fn(async () => ({total: 6, limit: 3, offset: 0, data: items})),
      getSubject: jest.fn(async (id: number) => items.find(item => item.id === id) ?? items[0]),
      confirmMany: jest.fn(),
      ignoreMany: jest.fn(),
    };
    let tree!: TestRenderer.ReactTestRenderer;
    await act(async () => {
      tree = TestRenderer.create(<AnimeMetadataSheet visible media={[first]} records={{}} controller={controller as never} dark={false} foreground="#111" secondary="#555" accent="#36C" onClose={jest.fn()} />);
    });
    await act(async () => { await tree.root.findByProps({accessibilityLabel: '搜索 Bangumi'}).props.onPress(); });
    expect(tree.root.findAllByProps({accessibilityLabel: '选择 动画 1'}).length).toBeGreaterThan(0);
    expect(tree.root.findAllByProps({accessibilityLabel: '选择 动画 3'}).length).toBeGreaterThan(0);
    expect(tree.root.findAllByProps({accessibilityLabel: '选择 动画 4'})).toHaveLength(0);

    const nextPageButton = () => tree.root.findAllByProps({accessibilityLabel: '下一页搜索结果'}).find(node => typeof node.props.onPress === 'function');
    await act(async () => { await nextPageButton()!.props.onPress(); });
    expect(controller.searchSubjectsPage).toHaveBeenCalledTimes(1);
    expect(tree.root.findAllByProps({accessibilityLabel: '选择 动画 4'}).length).toBeGreaterThan(0);
    expect(tree.root.findAllByProps({accessibilityLabel: '选择 动画 6'}).length).toBeGreaterThan(0);
    expect(tree.root.findAllByProps({accessibilityLabel: '选择 动画 1'})).toHaveLength(0);
    expect(nextPageButton()?.props.disabled).toBe(true);
    act(() => tree.unmount());
  });

  it('marks the currently matched subject card with a selected checkmark badge', async () => {
    const secondCandidate: AnimeSubject = {...candidate, id: 473832, name: 'MyGO Movie', nameCn: '剧场版 MyGO'};
    const record = {
      mediaId: first.id,
      query: 'MyGO',
      status: 'matched' as const,
      updatedAtMs: 1,
      matcherVersion: 1,
      subject: secondCandidate,
      candidates: [candidate, secondCandidate],
      manual: true,
    };
    const controller = {
      searchSubjects: jest.fn(),
      searchSubjectsPage: jest.fn(async () => ({total: 2, limit: 3, offset: 0, data: [candidate, secondCandidate]})),
      getSubject: jest.fn(async () => secondCandidate),
      confirmMany: jest.fn(),
      ignoreMany: jest.fn(),
    };
    let tree!: TestRenderer.ReactTestRenderer;
    await act(async () => {
      tree = TestRenderer.create(
        <AnimeMetadataSheet
          visible
          media={[first]}
          records={{[first.id]: record}}
          controller={controller as never}
          dark={false}
          foreground="#111"
          secondary="#555"
          accent="#36C"
          onClose={jest.fn()}
        />,
      );
    });
    expect(tree.root.findByProps({accessibilityLabel: '选择 剧场版 MyGO'}).props.accessibilityState).toEqual({selected: true});
    expect(tree.root.findByProps({accessibilityLabel: '选择 作品'}).props.accessibilityState).toEqual({selected: false});
    expect(tree.root.findAllByProps({accessibilityLabel: '当前已关联 剧场版 MyGO'}).length).toBeGreaterThan(0);
    expect(tree.root.findAllByProps({accessibilityLabel: '当前已关联 作品'})).toHaveLength(0);
    act(() => tree.unmount());
  });
});
