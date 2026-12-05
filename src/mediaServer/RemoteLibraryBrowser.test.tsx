import React from 'react';
import TestRenderer, {act} from 'react-test-renderer';
import {Text} from 'react-native';
import {RemoteLibraryBrowser} from './RemoteLibraryBrowser';
import type {EmbyJellyfinClient} from './embyJellyfinClient';
import type {MediaServerConfig, RemoteMediaItem} from './mediaServerTypes';

const server: MediaServerConfig = {
  id: 'emby-1',
  kind: 'emby',
  name: '客厅 Emby',
  baseUrl: 'http://192.168.1.20:8096',
  userId: 'u-1',
  enabled: true,
  accessToken: 'tok-1',
};

const sampleItems: RemoteMediaItem[] = [
  {
    compositeId: 'emby:emby-1:ser-1',
    serverId: 'emby-1',
    kind: 'emby',
    serverName: '客厅 Emby',
    itemId: 'ser-1',
    itemType: 'Series',
    name: '葬送的芙莉莲',
    productionYear: 2023,
    communityRating: 9.4,
    durationMs: 0,
    positionMs: 0,
    played: false,
    audioStreams: [],
    subtitleStreams: [],
  },
  {
    compositeId: 'emby:emby-1:mov-2',
    serverId: 'emby-1',
    kind: 'emby',
    serverName: '客厅 Emby',
    itemId: 'mov-2',
    itemType: 'Movie',
    name: '剧场版 MyGO!!!!!',
    productionYear: 2024,
    durationMs: 7_080_000,
    positionMs: 2_400_000,
    played: false,
    audioStreams: [],
    subtitleStreams: [],
  },
];

describe('RemoteLibraryBrowser', () => {
  it('loads server views, filters by category, and handles item taps', async () => {
    const getLibraryItems = jest.fn(async (_srv, opts: {parentId?: string; startIndex?: number}) => {
      if (opts.parentId === 'view-anime') {
        return {items: [sampleItems[0]], totalRecordCount: 1};
      }
      return {items: sampleItems, totalRecordCount: 3};
    });
    const client = {getLibraryItems} as unknown as EmbyJellyfinClient;
    const onSelectItem = jest.fn();

    let tree!: TestRenderer.ReactTestRenderer;
    await act(async () => {
      tree = TestRenderer.create(
        <RemoteLibraryBrowser
          server={server}
          views={[{id: 'view-anime', serverId: 'emby-1', name: '番剧'}]}
          runtimeState={{status: 'online'}}
          client={client}
          query=""
          width={390}
          dark={false}
          foreground="#111"
          secondary="#555"
          accent="#36C"
          onSelectItem={onSelectItem}
          onOpenServerSettings={jest.fn()}
        />,
      );
      await Promise.resolve();
    });

    expect(getLibraryItems).toHaveBeenCalledWith(
      server,
      expect.objectContaining({startIndex: 0, limit: 40}),
      expect.any(AbortSignal),
    );
    expect(
      tree.root.findAllByType(Text).some(node => String(node.props.children).includes('加载更多（2 / 3）')),
    ).toBe(true);

    await act(async () => {
      tree.root.findByProps({accessibilityLabel: '打开远端作品 剧场版 MyGO!!!!!'}).props.onPress();
    });
    expect(onSelectItem).toHaveBeenCalledWith(sampleItems[1]);

    await act(async () => {
      tree.root.findByProps({accessibilityLabel: '番剧'}).props.onPress();
      await Promise.resolve();
    });

    expect(getLibraryItems).toHaveBeenLastCalledWith(
      server,
      expect.objectContaining({parentId: 'view-anime', startIndex: 0}),
      expect.any(AbortSignal),
    );
    expect(tree.root.findAllByProps({accessibilityLabel: '打开远端作品 剧场版 MyGO!!!!!'})).toHaveLength(0);

    await act(async () => {
      tree.unmount();
    });
  });

  it('renders offline error banner with retry and server settings actions', async () => {
    const client = {
      getLibraryItems: jest.fn(async () => {
        throw new Error('网络超时');
      }),
    } as unknown as EmbyJellyfinClient;
    const onOpenServerSettings = jest.fn();

    let tree!: TestRenderer.ReactTestRenderer;
    await act(async () => {
      tree = TestRenderer.create(
        <RemoteLibraryBrowser
          server={server}
          views={[]}
          runtimeState={{status: 'offline', error: '网络超时'}}
          client={client}
          query=""
          width={390}
          dark
          foreground="#FFF"
          secondary="#999"
          accent="#60A5FA"
          onSelectItem={jest.fn()}
          onOpenServerSettings={onOpenServerSettings}
        />,
      );
      await Promise.resolve();
    });

    expect(
      tree.root.findAllByType(Text).some(node => String(node.props.children).includes('网络超时')),
    ).toBe(true);

    await act(async () => {
      tree.root.findByProps({accessibilityLabel: '打开服务器管理'}).props.onPress();
    });
    expect(onOpenServerSettings).toHaveBeenCalledTimes(1);

    await act(async () => {
      tree.unmount();
    });
  });
});
