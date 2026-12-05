import React from 'react';
import TestRenderer, {act} from 'react-test-renderer';
import {RemoteWorkDetailModal} from './RemoteWorkDetailModal';
import type {EmbyJellyfinClient} from './embyJellyfinClient';
import type {MediaServerConfig, RemoteMediaItem} from './mediaServerTypes';

jest.mock('react-native-safe-area-context', () => ({
  useSafeAreaInsets: () => ({top: 0, bottom: 0, left: 0, right: 0}),
}));
jest.mock('../native/OrvexGlassSurface', () => ({
  OrvexGlassSurface: () => null,
}));

const server: MediaServerConfig = {
  id: 'jf-1',
  kind: 'jellyfin',
  name: '工作室 JF',
  baseUrl: 'https://jf.example.com',
  userId: 'u-1',
  enabled: true,
  accessToken: 'tok-1',
};

const seriesItem: RemoteMediaItem = {
  compositeId: 'jellyfin:jf-1:ser-1',
  serverId: 'jf-1',
  kind: 'jellyfin',
  serverName: '工作室 JF',
  itemId: 'ser-1',
  itemType: 'Series',
  name: '葬送的芙莉莲',
  overview: '勇者一行打倒魔王之后的故事。',
  durationMs: 0,
  positionMs: 0,
  played: false,
  audioStreams: [],
  subtitleStreams: [],
};

const ep1: RemoteMediaItem = {
  ...seriesItem,
  compositeId: 'jellyfin:jf-1:ep-1',
  itemId: 'ep-1',
  itemType: 'Episode',
  name: '冒险的终结',
  seriesName: '葬送的芙莉莲',
  seasonNumber: 1,
  episodeNumber: 1,
  durationMs: 1_440_000,
  positionMs: 320_000,
  directStreamUrl: 'https://jf.example.com/Videos/ep-1/stream?Static=true&api_key=tok-1',
};

describe('RemoteWorkDetailModal', () => {
  it('fetches episodes and latest resume position before launching direct playback', async () => {
    const getItemDetail = jest.fn(async (_srv, id: string) =>
      id === 'ser-1' ? seriesItem : {...ep1, positionMs: 500_000},
    );
    const getShowEpisodes = jest.fn(async () => [ep1]);
    const client = {getItemDetail, getShowEpisodes} as unknown as EmbyJellyfinClient;
    const onPlayRemote = jest.fn();
    const onClose = jest.fn();

    let tree!: TestRenderer.ReactTestRenderer;
    await act(async () => {
      tree = TestRenderer.create(
        <RemoteWorkDetailModal
          visible
          item={seriesItem}
          server={server}
          client={client}
          dark={false}
          foreground="#111"
          secondary="#555"
          accent="#36C"
          onClose={onClose}
          onPlayRemote={onPlayRemote}
        />,
      );
      await Promise.resolve();
      await Promise.resolve();
    });

    await act(async () => {
      await tree.root.findByProps({accessibilityLabel: '继续第 1 集'}).props.onPress();
      await Promise.resolve();
    });

    expect(onClose).toHaveBeenCalledTimes(1);
    expect(onPlayRemote).toHaveBeenCalledWith(
      expect.objectContaining({
        id: 'jellyfin:jf-1:ep-1',
        sourceKind: 'remote',
        relativePath: ep1.directStreamUrl,
      }),
      500_000,
      undefined,
      undefined,
    );

    await act(async () => {
      tree.unmount();
    });
  });
});
